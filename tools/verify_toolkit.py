"""Run the two-client offline gate from the trusted ZIP built by this checkout."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

import corpus_scan
import ct


def packaged_env():
    # ct.load_env fills absent keys from settings files. Empty strings disable both trees.
    return {**os.environ, **{name: "" for name, _ in ct.UI_SOURCE_VARS}}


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


def check_pilot(data, plan):
    """Compare the offline claim to the pilot and fault inventory in the checkout."""
    pilot = Path(ct.ROOT) / "examples" / "RowCheck"
    expected = ct.merge_sections(ct.load_yaml(str(pilot / "plans" / "row.yaml")))
    if (plan != expected or data.get("addon") != "RowCheck" or data.get("version") != "0.1.0"
            or data.get("verified") is not False or data.get("replayPassed") is not True
            or data.get("seededControlsPassed") is not True or data.get("strictFailures") != 0):
        sys.exit("Invalid RowCheck offline claim or pilot")
    required = ct.scenario_requirements(str(pilot / "tests" / "scenarios.json"))
    faults = {name: "detected" for name in corpus_scan.SEEDS}
    for client, flavor in ct.CLIENT_ALIAS.items():
        result = data["clients"][client]
        steps = [s["id"] for section in plan["sections"] for s in section["steps"]
                 if not s.get("clients") or flavor in s["clients"]]
        if result.get("verified") is not False or result.get("unresolved") != steps:
            sys.exit(f"RowCheck {client} must leave all live checks unresolved")
        rows = result.get("scenarios", [])
        cases = required[client]
        if (result.get("confidence", {}).get("level") != "HIGH"
                or result.get("required") != len(cases) or result.get("exercised") != len(cases)
                or len(rows) != len(cases) or {r.get("scenario") for r in rows} != set(cases)):
            sys.exit(f"Incomplete RowCheck {client} scenario coverage")
        for row in rows:
            case = cases[row["scenario"]]
            sequence = case["eventSequence"] if isinstance(case, dict) else []
            if (row.get("client") != client or row.get("status") != "verified" or row.get("missingChecks") != []
                    or row.get("missingEvents") or row.get("matchedEvents", []) != sequence):
                sys.exit(f"Invalid RowCheck {client} scenario evidence")
        seeds = result.get("seeds", {})
        if (not faults or seeds.get("cases") != faults or seeds.get("missed") != []
                or any(seeds.get(k) != len(faults) for k in ("expected", "executed", "detected"))):
            sys.exit(f"Incomplete RowCheck {client} seeded controls")


def main(archives):
    if len(archives) != 1:
        sys.exit("Expected exactly one toolkit ZIP")
    out = Path.cwd() / "build" / "row-offline"
    # Never pair a failed run with an earlier guide or report.
    for name in ("report.json", "plan.ct", "guide.txt"):
        (out / name).unlink(missing_ok=True)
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
        # Ignore PYTHONPATH so a missing module cannot come from the checkout.
        report = Path(tmp) / "report.json"
        guide = Path(tmp) / "guide.txt"
        env = packaged_env()
        code = subprocess.call([sys.executable, "-E", root / "tools" / "ct.py", "verify-addon",
                                addon, addon / "plans" / "row.yaml", "--expect-version", "0.1.0",
                                "--offline-only", "--out", report, "--handoff", tmp], cwd=tmp, env=env)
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
        if digest != data.get("planDigest") or guide.read_text(encoding="utf-8").splitlines()[0].split()[-1:] != [digest]:
            sys.exit("Guide or import digest differs from the report")
        check_pilot(data, decoded)
        behavior = subprocess.check_output([sys.executable, "-E", "tools/ct.py", "test", "tools/ctprobe/CTProbe",
                                            "--tests", "tools/ctprobe/behavior", "--format", "json"], cwd=root, env=env)
        check_widgets(json.loads(behavior)["outputs"], {cl: r["builds"]["census"] for cl, r in clients.items()})
        shutil.copyfile(plan, out / plan.name)
        shutil.copyfile(guide, out / guide.name)
        return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
