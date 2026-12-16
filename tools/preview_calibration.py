"""Run a single private Forever comparison without updating fixtures or earning credit."""
import argparse
import json
from pathlib import Path
import re
import tempfile

import ct
import verify_addon
import verify_toolkit


def replay(data, group, area, name, *, static=False):
    if not re.fullmatch(r"[A-Z]+[0-9]+", group) or not re.fullmatch(r"[a-z0-9_]+", area):
        raise ValueError("invalid group or calibration area")
    if static and group not in ("I6", "S4", "S13"):
        raise ValueError("static preview supports I6, S4 and S13 only")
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
            snapshot = {"forever": {"build": data["build"], "gaps": {gid: rows}}}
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
        return result.returncode == 0 and log.exists() and "preview forever " + group in log.read_text().splitlines()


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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source")
    parser.add_argument("group")
    parser.add_argument("area")
    parser.add_argument("name")
    parser.add_argument("--static", action="store_true", help="test ingestion of captured item or trait data")
    args = parser.parse_args()
    try:
        db = ct.sv_json(args.source).get("CTProbeDB")
        data = ct.probe_db_gaps(db, args.source).get("forever")
        if not data:
            raise ValueError("no Forever observations")
        pairs = {}
        if args.group == "U6":
            pairs = friendly_results(db.get("friendlySelection", {}), data["build"])
            if not pairs:
                print("No current friendly selection diagnostics.")
            for key, matched in sorted(pairs.items()):
                print(f"Diagnostic only. Reverse reaction {key[0]}, type {key[2]}", "matched" if matched else "failed")
        ok = replay(data, args.group, args.area, args.name, static=args.static)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print("Static round trip, no credit. Forever" if args.static else "Diagnostic only, no credit. Forever", data["build"], args.group, "matched" if ok else "failed")
    return 0 if ok and all(pairs.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
