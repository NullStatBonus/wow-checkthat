"""Run private Era or Forever comparisons without updating fixtures or earning credit."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import math
from pathlib import Path
import re
import sys
import tempfile

import ct
import verify_addon
import verify_toolkit


def replay(data, group, area, name, *, client="forever", static=False):
    if not re.fullmatch(r"[A-Z]+[0-9]+", group) or not re.fullmatch(r"[a-z0-9_]+", area):
        raise ValueError("invalid group or calibration area")
    if static and (client != "forever" or group not in ("I6", "S4", "S13")):
        raise ValueError("static preview supports Forever I6, S4 and S13 only")
    with tempfile.TemporaryDirectory() as tmp:
        log = Path(tmp) / "preview.log"
        # T4 needs the same profile's tooltip footer. The companion earns no receipt.
        groups = [group, "T3"] if group == "T4" and data["build"] == "1.60.1.71427" else [group]
        if static and group != "I6":
            groups = ["S3", "S4", "S13"]
        current = {}
        for gid in groups:
            rows = {key: row for key, row in data["gaps"].get(gid, {}).items()
                    if row.get("sourceBuild") == data["build"]}
            if not rows:
                raise ValueError("no current readings for " + gid)
            if gid == "T3" and "T4" in current and current["T4"].keys() - rows.keys():
                raise ValueError("missing T3 for the T4 profile")
            current[gid] = rows
            snapshot = {client: {"build": data["build"], "gaps": {gid: rows}}}
            (Path(tmp) / (gid + ".json")).write_text(json.dumps(snapshot, allow_nan=False))
        env = verify_toolkit.packaged_env()
        env.pop("CT_CALIBRATION_LOG", None)
        env["CT_CALIBRATION_DIR"] = tmp
        setup = 'local dir = os.getenv("CT_CALIBRATION_DIR"); package.loaded["checkthat.preview"] = dir .. "/preview.log"'
        if static:
            bundle = {"clients": {"forever": {"build": data["build"], "gaps": current}}}
            (Path(tmp) / "static.json").write_text(json.dumps(bundle, allow_nan=False))
            env["CT_PREVIEW_BUILD"] = data["build"]
            setup += ('; package.loaded["checkthat.staticSnapshot"] = dir .. "/static.json"'
                      '; package.loaded["checkthat.previewBuild"] = os.getenv("CT_PREVIEW_BUILD")')
        result = ct.run_luajit(["-e", setup,
                                f"tests/test_level9_{area}_calibration.lua", name], cwd=ct.ROOT, env=env)
        return result.returncode == 0 and log.exists() and f"preview {client} {group}" in log.read_text().splitlines()


def static_conflicts(current, issues):
    """Check frozen 71427 observations before accepting any replay result."""
    frozen = json.loads((Path(ct.ROOT) / "tests/fixtures/CTProbe/forever-71427-static.json").read_text())
    conflicts = set()
    if "I6" not in issues:
        for row in current.get("I6", {}).values():
            items = {key: json.dumps(value, sort_keys=True, separators=(",", ":"))
                     for key, value in ct.item_field_rows(row["v"]["items"])}
            packed = json.dumps(items, sort_keys=True, separators=(",", ":")).encode()
            if hashlib.sha256(packed).hexdigest() != frozen["I6"]["sha256"]:
                conflicts.add("I6")

    # S4 identifies the class through its companion profile. Tree IDs also
    # identify overlapping evidence when profiles have different names.
    class_id = frozen["S13"]["classID"]
    specs = {s["specID"]: s["treeID"] for s in frozen["S4"]["specs"]}
    for gid, read in (("S4", verify_addon.tree_node_lists), ("S13", verify_addon.tree_hashes)):
        if gid in issues:
            continue
        expected = read(frozen[gid])
        for profile, row in current.get(gid, {}).items():
            value = row["v"]
            samples = read(value)
            companion = current.get("S3", {}).get(profile, {}).get("v")
            owner = value.get("classID") if gid == "S13" else (
                companion.get("classID") if isinstance(companion, dict) else None)
            mapping = {s["specID"]: s["treeID"] for s in value["specs"]} if gid == "S4" else {}
            if owner == class_id or samples.keys() & expected.keys() or mapping.keys() & specs.keys():
                if samples != expected or owner not in (None, class_id) or (mapping and mapping != specs):
                    conflicts.add(gid)
    return conflicts


def batch(data, areas=None, *, client="forever", diagnose=False):
    """Replay each test file once. A failed case vetoes all successes for the same group."""
    required = set(verify_addon.calibration_groups(client))
    current = {gid: {k: row for k, row in data["gaps"].get(gid, {}).items()
                     if row.get("sourceBuild") == data["build"]} for gid in required}
    issues = {}
    verify_addon.gap_build(dict(build=data["build"], gaps=current), client, issues=issues)
    if data["build"] == "1.60.1.71427" and current.get("T4", {}).keys() - current.get("T3", {}).keys():
        issues["T4"] = "missing companion"
    tests = Path(ct.ROOT) / "tests"
    files = (sorted(tests.glob("test_level9_*_calibration.lua")) if areas is None else
             [tests / f"test_level9_{area}_calibration.lua" for area in areas])
    matched, failed, static = set(), set(issues), set()
    with tempfile.TemporaryDirectory() as tmp:
        for gid, rows in current.items():
            if rows:
                snapshot = {client: {"build": data["build"], "gaps": {gid: rows}}}
                (Path(tmp) / (gid + ".json")).write_text(json.dumps(snapshot, allow_nan=False))
        env = verify_toolkit.packaged_env()
        env.pop("CT_CALIBRATION_LOG", None)
        env.update(CT_CALIBRATION_DIR=tmp, CT_PREVIEW_CLIENT=client)

        def run(path):
            log = Path(tmp) / (path.name + ".log")
            setup = ('package.loaded["checkthat.preview"] = os.getenv("CT_PREVIEW_LOG"); '
                     'package.loaded["checkthat.previewBatch"] = {}')
            result = ct.run_luajit(["-e", setup, str(path)], cwd=ct.ROOT, env=dict(env, CT_PREVIEW_LOG=str(log)))
            lines = log.read_text().splitlines() if log.exists() else []
            if result.returncode not in (0, 1) or not lines or lines.pop() != "done":
                raise ValueError(f"incomplete diagnostic for {path.name}")
            if "unknown failed" in lines:
                raise ValueError(f"test failed before reading a sample in {path.name}")
            return lines

        jobs = int(env["CT_JOBS"]) if env.get("CT_JOBS") else None
        with ThreadPoolExecutor(max_workers=ct.test_workers(jobs, files)) as pool:
            for lines in pool.map(run, files):
                for line in lines:
                    gid, outcome = line.split()
                    if gid in required:
                        (matched if outcome == "matched" else failed).add(gid)
    conflicts = set()
    if client == "forever" and data["build"] == "1.60.1.71427":
        conflicts = static_conflicts(current, issues)
        failed.update(conflicts)
    matched -= failed
    for gid, area, name in (("I6", "item_fields", "forever I6 all"), ("S4", "tree", "Forever S4"),
                            ("S13", "tree", "Forever S13")):
        if client != "forever" or gid not in failed or gid in issues or gid in conflicts:
            continue
        if gid != "I6" and issues.keys() & {"S3", "S4", "S13"}:
            continue
        if replay(data, gid, area, name, static=True):
            static.add(gid)
    unresolved = required - matched - static
    if diagnose:
        reasons = {}
        for gid in sorted(unresolved):
            reason = "static mismatch" if gid in conflicts else issues.get(gid)
            if not current[gid]:
                reason = "no current reading"
            elif reason == "missing" and gid in ct.REQUIRED_SCENES:
                scenes = ct.missing_scenes(client, gid, current[gid].values())
                if scenes:
                    print(f"{gid} missing scenes: " + ", ".join(scenes), file=sys.stderr)
                    continue
            if not reason:
                reason = "replay failed" if gid in failed else "no replay result"
            reasons.setdefault(reason, []).append(gid)
        for reason, groups in sorted(reasons.items()):
            print(f"{reason}: " + ", ".join(groups), file=sys.stderr)
    return {"matched": matched, "static": static, "unresolved": unresolved}


def friendly_results(samples, build):
    """Compare each reverse reaction independently, even when the same inputs disagree."""
    if not isinstance(samples, dict) or not isinstance(samples.get(build, {}), dict):
        raise ValueError("invalid friendly selection history")
    results = {}
    for key, row in samples.get(build, {}).items():
        reading = {"sourceBuild": build, "v": {"friendly": ct._gap_value(row)}}
        if (not isinstance(key, str) or not re.fullmatch(r"[1-8]-[23]", key)
                or verify_addon.selection_gap({"pair": reading}, "forever", build)
                or row["isPlayer"] or row["reaction"]["v"] != [5]
                or "targetReaction" not in row or row["targetReaction"]["v"] != [int(key[0])]
                or row["selectionType"]["v"] != [int(key[2])]):
            raise ValueError("invalid friendly selection observation")
        data = {"build": build, "gaps": {"U6": {"pair": reading}}}
        results[key] = replay(data, "U6", "selection", "forever U6")
    return results


def quick_models():
    env = verify_toolkit.packaged_env()
    for key in ("CT_CALIBRATION_LOG", "CT_CALIBRATION_DIR", "CT_RUN_TESTNAME"):
        env.pop(key, None)
    result = ct.run_luajit(["tools/preview_widgets.lua"], cwd=ct.ROOT, env=env)
    if result.returncode or not result.stdout:
        raise ValueError("quick widget simulation failed")
    return json.loads(result.stdout.splitlines()[0])


def quick(db):
    samples = db.get("quickWidgets") if isinstance(db, dict) else None
    if not isinstance(samples, dict) or not samples:
        raise ValueError("missing /ctp quick readings")
    versions = {ct._gap_build(build)[:2] for build in samples}
    models = quick_models()
    clients = [c for c, m in models.items() if versions == {ct._gap_build(m["build"])[:2]}]
    if len(clients) != 1:
        raise ValueError("supply quick readings from one supported client")
    client = clients[0]
    model = models[client]
    build = max(samples, key=ct._gap_build)
    differences = []

    def compare(saved, simulated, path):
        if isinstance(simulated, dict) and isinstance(saved, dict) and saved.keys() == simulated.keys():
            keys = ("SetText", "SetMaxLetters", "SetNumeric", "SetMultiLine", "SetEnabled",
                    "SetCursorPosition") if path == "cursor" else simulated
            for key in keys:
                compare(saved[key], simulated[key], f"{path}.{key}" if path else key)
        elif isinstance(simulated, list) and isinstance(saved, list) and len(saved) == len(simulated):
            for i, value in enumerate(simulated):
                compare(saved[i], value, f"{path}[{i+1}]")
        elif type(simulated) in (int, float) and type(saved) in (int, float) and math.isfinite(saved):
            if not math.isclose(saved, simulated, rel_tol=2**-23):
                differences.append(f"{path} observed {saved} simulated {simulated}")
        else:
            raise ValueError("invalid quick widget readings")

    compare(samples[build], model["row"], "")
    print("Diagnostic only, no credit.", client, "observed", build, "simulated", model["build"])
    print("\n".join(differences) or "All quick widget readings matched.")
    return int(bool(differences))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source")
    parser.add_argument("group")
    parser.add_argument("area", nargs="?")
    parser.add_argument("name", nargs="?")
    parser.add_argument("--static", action="store_true", help="test ingestion of captured item or trait data")
    parser.add_argument("--selection-pair", action="store_true", help="use the explicit Forever 71427 selection capture")
    args = parser.parse_args()
    if args.selection_pair and args.group not in ("all", "U6"):
        parser.error("--selection-pair requires all or U6")
    if args.group in ("all", "quick"):
        if args.area or args.name or args.static:
            parser.error(args.group + " takes only the saved file")
    elif not args.area or not args.name:
        parser.error("supply a group, area and test name, all or quick")
    try:
        db = ct.sv_json(args.source).get("CTProbeDB")
        if args.group == "quick":
            return quick(db)
        captures = ct.probe_db_gaps(db, args.source, selection_pair=args.selection_pair)
        if len(captures) != 1:
            raise ValueError("supply observations from exactly one client")
        client, data = next(iter(captures.items()))
        label = "Era" if client == "era" else "Forever"
        pairs = {}
        if client == "forever" and args.group in ("U6", "all"):
            pairs = friendly_results(db.get("friendlySelection", {}), data["build"])
            if not pairs:
                print("No current friendly selection diagnostics.")
            for key, matched in sorted(pairs.items()):
                print(f"Diagnostic only. Reverse reaction {key[0]}, type {key[2]}", "matched" if matched else "failed")
        if args.group == "all":
            groups = batch(data, client=client, diagnose=True)
            if not all(pairs.values()):
                groups["matched"].discard("U6")
                groups["unresolved"].add("U6")
            print("Diagnostic only, no credit.", label, data["build"])
            for kind, ids in groups.items():
                print(kind, len(ids), *([] if kind == "matched" else sorted(ids)))
            return int(bool(groups["static"] or groups["unresolved"]))
        ok = replay(data, args.group, args.area, args.name, client=client, static=args.static)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print("Static round trip, no credit." if args.static else "Diagnostic only, no credit.",
          label, data["build"], args.group, "matched" if ok else "failed")
    return 0 if ok and all(pairs.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
