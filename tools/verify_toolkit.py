"""Verify a toolkit ZIP or compare an installed runtime with this trusted checkout."""
import argparse
from collections import Counter
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

import bundle
import corpus_scan
from corpus_scan import counts_match
import ct
import verify_addon


def packaged_env():
    # ct.load_env fills absent keys. Empty values disable local inputs.
    env = dict(os.environ, CT_ENV="", CT_TEST_MANIFESTS="", LUA_INIT="", LUA_PATH=";;", LUA_CPATH=";;")
    env.update(dict.fromkeys((name for name, _ in ct.UI_SOURCE_VARS), ""), CT_TEST_LEVEL="9")  # the package holds none of the code level 10 needs
    return env


def pinned_env():
    """Only pass validated, absolute UI paths to the isolated runner."""
    import ui_source
    env = packaged_env()
    ct.load_env()
    try:
        pins = ui_source.verified_pins()
    except ValueError as exc:
        sys.exit(str(exc))
    for key, _ in ct.UI_SOURCE_VARS:
        env[key] = os.path.realpath(os.environ[key])
    return env, pins


def check_widgets(outputs, builds):
    """Captured fields are regression targets only. They cannot supply live release evidence."""
    samples = json.loads((Path(ct.ROOT) / "tests/fixtures/CTProbe/behavior.json").read_text(encoding="utf-8"))
    for client in ct.CLIENT_ALIAS:
        rows = [text for name, text in outputs.items() if name.startswith(client + ":")]
        if len(rows) != 1:
            sys.exit(f"{client}: expected one packaged behavior reading")
        offline = json.loads(rows[0])
        trace = samples[client]
        provenance, fields = ct.compare_behavior(trace, offline)
        if ct.toc_client(trace["interface"]) != client or "interface" in provenance or offline["build"] != builds[client]:
            sys.exit(f"{client}: packaged behavior client differs from pilot")
        if fields:
            sys.exit(f"{client}: widget regression in " + ", ".join(fields))
        if "build" in provenance:
            print(f"{client}: historical widget match across builds, no live credit", file=sys.stderr)


def check_pilot(data, plan, *, live=False, pins=None):
    """Compare the claim to the pilot and fault inventory in the checkout."""
    pilot = Path(ct.ROOT) / "examples" / "RowCheck"
    expected = ct.merge_sections(ct.load_yaml(str(pilot / "plans" / "row.yaml")))
    if (plan != expected or data.get("addon") != "RowCheck" or data.get("version") != "0.1.0"
            or data.get("verified") is not live or data.get("replayPassed") is not True
            or data.get("seededControlsPassed") is not True
            or not counts_match(data, format=verify_addon.REPORT_FORMAT, strictFailures=0,
                                conflictingRevisions=0, unreadableRevisions=0)):
        sys.exit("Invalid RowCheck claim or pilot")
    required = ct.scenario_requirements(str(pilot / "tests" / "scenarios.json"))
    categories = ct.step_categories(plan)
    builds, inventories = verify_addon.calibration_sources()
    for client, flavor in ct.CLIENT_ALIAS.items():
        result = data["clients"][client]
        seeds = result.get("seeds", {})
        checks = (result.get("confidence", {}), seeds.get("confidence", {}))
        if pins is None:
            if ("uiSourcePin" in result or seeds.get("source") != "skipped"
                    or any("uiSourcePin" in row or "uiSourceProviders" in row for row in checks)):
                sys.exit(f"Unexpected RowCheck {client} UI source")
        elif (result.get("uiSourcePin") != pins[client] or seeds.get("source") != "enabled"
              or any(not ct._pos(row.get("uiSourceProviders"))
                     or row.get("uiSourcePin", pins[client]) != pins[client] for row in checks)):
            sys.exit(f"Missing or incorrect RowCheck {client} UI source")
        expected_build = builds[client]["census"]
        # Offline packages can replay historical fixtures only with an explicit
        # unaligned result. A live claim requires every source to match.
        aligned = all(b == expected_build for b in builds[client].values())
        historical = builds[client]["gaps"] == "mixed" and builds[client]["values"] == expected_build
        archived = builds[client] == verify_addon.ARCHIVED_PILOT_BUILDS.get(client)
        if (not expected_build or result.get("builds") != builds[client]
                or (not aligned and (live or not (historical or archived)))
                or result.get("seeds", {}).get("build") != expected_build
                or result.get("alignedBuilds") is not aligned or result.get("attributedCalls") is not True):
            sys.exit(f"Invalid RowCheck {client} build provenance")
        inventory = result.get("measurementInventory")
        if (not isinstance(inventory, dict) or inventory.keys() != inventories[client].keys()
                or not counts_match(inventory, **inventories[client])):
            sys.exit(f"Invalid RowCheck {client} measurement inventory")
        calls = result.get("measuredCalls")
        if not verify_addon.current_calls(calls) or verify_addon.approximate_calls(calls):
            sys.exit(f"Invalid RowCheck {client} measured calls")
        if archived:
            # This pilot can test modeled behavior without consuming archived measured answers.
            if (calls or not ct._pos(inventory.get("templates"))
                    or not counts_match(inventory, current=0, stale=inventory["templates"], unknown=0, invalid=0)):
                sys.exit(f"Invalid RowCheck {client} archived measurements")
        steps = [s["id"] for section in plan["sections"] for s in section["steps"]
                 if not s.get("clients") or flavor in s["clients"]]
        expected_categories = [] if live else list(dict.fromkeys(categories[sid] for sid in steps))
        if ("probeConflicts" in result or result.get("verified") is not live
                or result.get("categories") != expected_categories or result.get("offlineBlock") is not None
                or result.get("unresolved") != ([] if live else steps)):
            sys.exit(f"Invalid RowCheck {client} live check status")
        if (result.get("offlinePassed") is not True or not counts_match(result, strictFailures=0)
                or any(result.get(k) != [] for k in ("openConflicts", "pendingSteps", "pendingEnd",
                                                     "pendingCalibration", "unlinked", "unknownSteps"))):
            sys.exit(f"Incomplete RowCheck {client} offline evidence")
        evidence = result.get("evidence", {})
        probe = result.get("probe", {})
        if live:
            allowed = ("matched", "open-matched", "stale-plan", "stale-version", "stale-build")
            if ("sessionBuild" in probe or probe.get("status") != "matched" or probe.get("build") != expected_build
                    or probe.get("differences") != [] or probe.get("provenanceDifferences") != []
                    or result.get("observations") != {} or not isinstance(evidence, dict) or set(evidence) != set(steps)
                    or any(not isinstance(states, list) or "matched" not in states
                           or any(s not in allowed for s in states) for states in evidence.values())):
                sys.exit(f"Incomplete RowCheck {client} live evidence")
        elif (probe != {"status": "missing"} or result.get("completeRunWriters") != []
              or evidence != {sid: ["missing"] for sid in steps}
              or result.get("observations") != {sid: [] for sid in steps}):
            sys.exit(f"Unexpected RowCheck {client} live evidence in offline report")
        rows = result.get("scenarios", [])
        cases = required[client]
        if (not corpus_scan.clean_controls(result.get("confidence", {}), cases)
                or not counts_match(result, required=len(cases), exercised=len(cases))
                or len(rows) != len(cases) or {r.get("scenario") for r in rows} != set(cases)):
            sys.exit(f"Incomplete RowCheck {client} scenario coverage")
        workflow = result.get("workflow")
        matched = len(steps) if live else 0
        if (not isinstance(workflow, dict) or workflow.get("blocked") != [] or workflow.get("conditional") != []
                or "authorFaults" in workflow or "scenariosWithoutAuthorFaults" in workflow
                or not counts_match(workflow, executed=len(cases), checked=len(cases),
                                    matchedSteps=matched, corroboratedSteps=matched)
                or not corpus_scan.complete_row_controls(workflow.get("controls"))):
            sys.exit(f"Incomplete RowCheck {client} workflow evidence")
        # The pilot has only required tests and no offline block. Every measured
        # answer must come from one of these scenarios.
        observed = {}
        for row in rows:
            trace = row.get("fidelity", {})
            if not verify_addon.supported_trace(trace):
                sys.exit(f"Invalid RowCheck {client} scenario fidelity")
            for api, counts in trace.get("measuredCalls", {}).items():
                observed.setdefault(api, Counter()).update(counts)
            case = cases[row["scenario"]]
            sequence = case.get("eventSequence", []) if isinstance(case, dict) else []
            if (row.get("client") != client or row.get("status") != "verified" or row.get("missingChecks") != []
                    or "failedCheck" in row or row.get("missingEvents", None if sequence else []) != []
                    or row.get("matchedEvents", []) != sequence):
                sys.exit(f"Invalid RowCheck {client} scenario evidence")
        if observed != calls:
            sys.exit(f"Inconsistent RowCheck {client} scenario measurements")
        if not corpus_scan.complete_seeds(seeds):
            sys.exit(f"Incomplete RowCheck {client} seeded controls")
        if archived:
            print(f"{client}: archived calibration, model-only offline pilot; no live credit", file=sys.stderr)


def check_guide(guide, data, plan):
    """Validate the player handoff against the independently checked pilot."""
    lines = [line.strip() for line in guide.splitlines() if line.strip()]
    header = [plan["addon"], data["version"], data["planDigest"]]
    flavors = set(ct.CLIENT_ALIAS.values())
    headings = [i for i, line in enumerate(lines) if line in flavors]
    if (not lines or lines[0].split() != header or len(headings) != len(flavors)
            or headings[0] != 1 or {lines[i] for i in headings} != flavors):
        sys.exit("Invalid RowCheck guide header or client sections")

    for start, end in zip(headings, headings[1:] + [len(lines)]):
        flavor = lines[start]
        client = ct.FLAVOR[flavor]
        section = lines[start + 1:end]
        steps = [(s.get("category", sec["id"]), s) for sec in plan["sections"] for s in sec["steps"]
                 if not s.get("clients") or flavor in s["clients"]]
        categories = list(dict.fromkeys(category for category, _ in steps))
        command = " ".join(["/ct focus", plan["addon"], client, data["version"], *categories, data["planDigest"]])
        # Check all player directions independently of the packaged writer.
        expected = ["Client calibration is incomplete. See builds and probe in the report.",
                    "Before starting  " + plan["preamble"],
                    "Reload after updating the addon. Use /ct import to paste plan.ct.",
                    command, "Open /ct tracker to see progress."]
        for i, (_, step) in enumerate(steps):
            mode = "Background" if step.get("background") else "Automatic" if step.get("auto") else "Player decision"
            expected.append(" · ".join(["Needed", mode, step["id"], " ".join(step["title"].split()), "row.restore"]))
            if i == 0:
                expected.extend("Requires  " + plan["requirements"][key]["text"] for key in step["requires"])
            expected.append("Action  " + step["action"]["text"])
            if step["action"]["kind"] == "reload":
                expected.append("Card command  /reload")
            expected.append("Check  " + step["expect"])
            expected.append("Automatic checks  " + ", ".join(a["label"] for a in step["assertions"]))
        expected.extend(["Let automatic checks finish. For player decisions, use Pass only if the result matches.",
                         "Use Partial for a small problem, Fail for a wrong result or Skip if you cannot check it.",
                         "Use Undo to retry the last result.",
                         "When every selected card has a result, use /reload and collect the saved results."])
        if section != expected:
            sys.exit(f"Invalid RowCheck {client} guide steps or instructions")


def check_bundle(root, *, installed=False):
    """Check the actual files, including same-version builds with different simulation data."""
    source = Path(ct.ROOT)
    inputs = subprocess.check_output(["make", "--no-print-directory", "-s", "toolkit-inputs"],
                                     cwd=source, text=True).splitlines()
    files = bundle.layout(source, inputs)
    expected = set(files)
    packed = {p.relative_to(root) for p in root.rglob("*") if p.is_file()
              and not (installed and p.parent.name == "__pycache__" and p.suffix == ".pyc")}
    version = Path("VERSION")
    expected.add(version)
    made = {version: ct.tools_version()}
    commit, source_file = bundle.source_commit(source, files.values()), Path(bundle.COMMIT)
    if installed:  # the same files can come from another commit, or from a toolkit without this file
        packed.discard(source_file)
    elif commit:
        expected.add(source_file)
        made[source_file] = commit
    for name in sorted(packed & expected):
        content = (made[name] + "\n").encode() if name in made else files[name].read_bytes()
        if (root / name).read_bytes() != content:
            sys.exit(f"Packaged file differs from checkout: {name}")
    if packed - expected:
        sys.exit(f"Unexpected packaged file: {min(packed - expected)}")
    if expected - packed:
        sys.exit("Missing packaged files: " + ", ".join(map(str, sorted(expected - packed))))


def check_mutation(root):
    result = subprocess.run([sys.executable, "-Es", "tools/ct.py", "mutate", "examples/HelloCT", "--list"],
                            cwd=root, env=packaged_env(), text=True, stdout=subprocess.PIPE)
    if result.returncode or not any(line.startswith("Core.lua:") and " -> " in line
                                    for line in result.stdout.splitlines()):
        sys.exit("Packaged ct mutate must list at least one HelloCT mutant")


def check_plan_receipt(data, digest, ids, controls, cost, live):
    """Hold the shipped examples to independently specified outcomes on both clients."""
    if data.get("ready") is not True or data.get("problems") != [] or len(data.get("plans", [])) != 1:
        sys.exit("Expected one ready plan")
    plan = data["plans"][0]
    if plan.get("digest") != digest or plan.get("flow") is not True or set(plan.get("clients", {})) != {"era", "forever"}:
        sys.exit("Missing exact two-client plan replay")
    for cl, result in plan["clients"].items():
        cards = result.get("cards", [])
        route = result.get("route", {})
        if (result.get("offline") is not True or result.get("controls") != dict.fromkeys(controls, "detected")
                or [c.get("id") for c in cards] != ids or [c["id"] for c in cards if c.get("live")] != [live]
                or any(c.get("observed") is not True or not c.get("test") for c in cards)
                or (route.get("actions"), route.get("reloads")) != cost or route.get("problems") != []
                or any(route.get(k) != 0 for k in ("changes", "swaps", "reopens"))):
            sys.exit(f"{cl}: unexpected evidence, controls or route for {digest}")


def check_plans(root, tmp):
    for folder, name, ids, controls, cost, live in (
            ("evals/ct-test-plan/fixtures/SampleAddon", "foundation",
             "version enable loaded alert display dismiss restore errors", "alert-handler", (6, 1), "display"),
            ("examples/HelloCT", "hello", "hello.version hello.bags", "stuck-count wrong-reset", (2, 0), "hello.bags")):
        addon = root / folder
        path = addon / "plans" / (name + ".yaml")
        report = Path(tmp) / (name + ".json")
        subprocess.run([sys.executable, "-Es", root / "tools/ct.py", "check-plan", addon, path, "--out", report],
                       cwd=tmp, env=packaged_env(), check=True)
        text = (Path(tmp) / "build" / (name + ".ct")).read_text(encoding="ascii").strip()
        if text != ct.encode(ct.merge_sections(ct.load_yaml(path))):
            sys.exit(f"{name}: packaged import differs from the reviewed plan")
        check_plan_receipt(json.loads(report.read_text(encoding="utf-8")), text.split("!")[2],
                           ids.split(), controls.split(), cost, live)


def check_default_level(root, tmp, pins=None):
    """An author's tests run at the default level, and at level 10 when they ask for it. The package must run them with the pinned code on both clients, and stop without it."""
    command = [sys.executable, "-Es", "tools/ct.py", "test", "examples/HelloCT", "--format", "json", "--confidence"]
    env = dict(pinned_env()[0] if pins else packaged_env(), CT_TEST_LEVEL="", CT_UI_CACHE=os.path.join(tmp, "no-code"))
    if pins:
        for level in ("", "10"):
            check_pinned_level(command, root, dict(env, CT_TEST_LEVEL=level), pins, f"level {level or ct.default_level()}")
    else:
        result = subprocess.run(command, cwd=root, env=env, text=True, encoding="utf-8", capture_output=True)
        if result.returncode != 2 or "ct setup --ui-source" not in result.stderr:
            sys.exit(f"Level {ct.default_level()} did not stop without Blizzard's UI code (exit {result.returncode}): {result.stderr}")


def check_pinned_level(command, root, env, pins, level):
    result = subprocess.run(command, cwd=root, env=env, text=True, encoding="utf-8", capture_output=True)
    if result.returncode:
        sys.exit(f"The packaged {level} tests failed: {result.stdout}{result.stderr}")
    clients = json.loads(result.stdout)["confidence"]
    for client, pin in pins.items():
        row = clients.get(client, {})
        if (row.get("uiSourcePin") != pin or not ct._pos(row.get("uiSourceProviders")) or not ct._pos(row.get("passed"))
                or row.get("failed") or row.get("withoutUiSource")):
            sys.exit(f"{client}: no packaged {level} test ran with the pinned UI code")
    print(f"The package ran {level} on " + ", ".join(pins), file=sys.stderr)


def main(archives, *, ui_source=False, plans=False):
    out = Path.cwd() / "build" / ("row-pinned" if ui_source else "row-offline")
    # Never pair a failed run with an earlier guide or report.
    if not plans:
        for name in ("report.json", "plan.ct", "guide.txt"):
            (out / name).unlink(missing_ok=True)
    if len(archives) != 1:
        sys.exit("Expected exactly one toolkit ZIP")
    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(archives[0]) as archive:
            archive.extractall(tmp)
        try:
            changed = ct.compare_skills(tmp)
        except (OSError, ValueError) as e:
            sys.exit(f"Cannot verify packaged skills: {e}")
        if changed:
            sys.exit("Packaged guidance differs from checkout: " + ", ".join(changed))
        root = Path(tmp) / "ct-test-plan" / "ct"
        addon = root / "examples" / "RowCheck"
        check_bundle(root)
        if plans:
            return check_plans(root, tmp)
        check_mutation(root)
        # Ignore Python environment overrides and user site packages.
        report = Path(tmp) / "report.json"
        guide = Path(tmp) / "guide.txt"
        env, pins = pinned_env() if ui_source else (packaged_env(), None)
        code = subprocess.call([sys.executable, "-Es", root / "tools" / "ct.py", "verify-addon",
                                addon, addon / "plans" / "row.yaml", "--expect-version", "0.1.0",
                                "--offline-only", "--out", report, "--handoff", tmp, *(["--ui-source"] if pins else [])], cwd=tmp, env=env)
        if report.is_file():
            out.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(report, out / report.name)
        if code:
            return code
        data = json.loads(report.read_text(encoding="utf-8")) if report.is_file() else {}
        clients = data.get("clients", {})
        if (data.get("offlinePassed") is not True or set(clients) != {"era", "forever"}
                or any(c.get("offlinePassed") is not True for c in clients.values())):
            sys.exit("Missing or failed two-client offline report")
        if not guide.is_file() or not guide.stat().st_size:
            sys.exit("Missing offline guide")
        plan = Path(tmp) / "plan.ct"
        encoded = plan.read_text(encoding="ascii").strip()
        decoded = ct.decode(encoded)  # Independently verify the import checksum.
        digest = encoded.split("!")[2]
        if digest != data.get("planDigest"):
            sys.exit("Import digest differs from the report")
        check_pilot(data, decoded, pins=pins)
        check_guide(guide.read_text(encoding="utf-8"), data, decoded)
        check_default_level(root, tmp, pins)
        behavior = subprocess.check_output([sys.executable, "-Es", "tools/ct.py", "test", "tools/ctprobe/CTProbe",
                                            "--tests", "tools/ctprobe/behavior", "--format", "json"], cwd=root, env=packaged_env())
        check_widgets(json.loads(behavior)["outputs"], {cl: r["builds"]["census"] for cl, r in clients.items()})
        shutil.copyfile(plan, out / plan.name)
        shutil.copyfile(guide, out / guide.name)
        return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--ui-source", action="store_true", help="require both pinned source trees for the pilot")
    mode.add_argument("--plans", action="store_true", help="exercise the foundation and feature examples in the ZIP")
    parser.add_argument("--installed", type=Path, metavar="DIR", help="compare an installed ct directory without running it")
    parser.add_argument("archives", nargs="*")
    args = parser.parse_args()
    if args.installed is not None:
        if args.archives or args.ui_source or args.plans:
            parser.error("--installed cannot be combined with ZIP verification")
        if not (args.installed / "VERSION").is_file():
            parser.error("--installed needs the ct directory containing VERSION")
        try:
            check_bundle(args.installed, installed=True)
        except (OSError, subprocess.CalledProcessError) as error:
            parser.error(str(error))
        print("Installed toolkit files match the checkout.")
        sys.exit(0)
    sys.exit(main(args.archives, ui_source=args.ui_source, plans=args.plans))
