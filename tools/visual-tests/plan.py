"""Opt-in end-to-end browser negative controls for the reviewed sample plan."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import yaml

ROOT = Path(__file__).resolve().parents[2]
SAMPLE = ROOT / "evals/ct-test-plan/fixtures/SampleAddon"
CLIENTS = {"era": "classic-era", "forever": "forever-camelot"}


def check(addon, plan, folder, *, visual, expected, case_status=None, root=ROOT):
    folder.mkdir()
    report_path = folder / "report.json"
    command = [
        sys.executable, str(root / "tools/ct.py"), "check-plan",
        str(addon), str(plan), "--out", str(report_path),
        "--build-dir", str(folder), "--jobs", "2",
    ]
    if visual:
        command.extend(("--visual", "--visual-profile", "synthetic"))
    result = subprocess.run(command, cwd=root, capture_output=True, text=True, timeout=180)
    if not report_path.is_file():
        raise AssertionError(result.stdout + result.stderr)
    report = json.loads(report_path.read_text(encoding="utf-8"))
    if expected:
        assert result.returncode == 0 and report["ready"], report["problems"]
    else:
        assert result.returncode != 0 and not report["ready"], result.stdout
        assert any("display" in issue and "browser" in issue for issue in report["problems"]), report["problems"]
    if visual:
        cases = report["plans"][0]["visual"]["cases"]
        assert len(cases) == 1 and cases[0]["card"] == "display", cases
        assert cases[0]["status"] == case_status, cases
        if case_status == "fail":
            assert any(c["id"] == "fit" and c["status"] == "fail" for c in cases[0]["checks"]), cases
    return report


def one_client(addon, client):
    for name in ("foundation", "rendered"):
        path = addon / "plans" / (name + ".yaml")
        plan = yaml.safe_load(path.read_text(encoding="utf-8"))
        for section in plan["sections"]:
            section["clients"] = [CLIENTS[client]]
        path.write_text(yaml.safe_dump(plan, sort_keys=False), encoding="utf-8")
    scenarios_path = addon / "tests/scenarios.json"
    scenarios = json.loads(scenarios_path.read_text(encoding="utf-8"))
    scenarios_path.write_text(json.dumps({client: scenarios[client]}), encoding="utf-8")
    faults_path = addon / "tests/faults.json"
    faults = json.loads(faults_path.read_text(encoding="utf-8"))
    for fault in faults["faults"].values():
        fault["clients"] = [client]
    faults_path.write_text(json.dumps(faults), encoding="utf-8")
    return addon / "plans/foundation.yaml", addon / "plans/rendered.yaml"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--client", choices=CLIENTS, required=True)
    parser.add_argument("--toolkit", type=Path, help="Compare the repaired case with a built ct-test-plan/ct folder")
    args = parser.parse_args()
    if args.toolkit:
        args.toolkit = args.toolkit.resolve()
        if args.toolkit == ROOT or not (args.toolkit / "tools/ct.py").is_file():
            parser.error("--toolkit must point to a separate built ct-test-plan/ct folder")
    with tempfile.TemporaryDirectory(prefix="ct-rendered-plan-") as directory:
        folder = Path(directory)
        addon = shutil.copytree(SAMPLE, folder / "SampleAddon")
        foundation, rendered = one_client(addon, args.client)
        source = addon / "Core.lua"
        original = source.read_text(encoding="utf-8")
        clipped = original.replace("label:SetSize(180, 24)", "label:SetSize(4, 24)")
        assert clipped != original, "Clipping mutation no longer matches the fixture"
        source.write_text(clipped, encoding="utf-8")
        check(addon, foundation, folder / "native", visual=False, expected=True)
        check(addon, rendered, folder / "clipped", visual=True, expected=False, case_status="fail")
        source.write_text(original, encoding="utf-8")

        test = addon / "tests/test_foundation.lua"
        original = test.read_text(encoding="utf-8")
        unbound = original.replace(
            'ctx.capture("display", { banner = ctx.ns.banner })',
            'ctx.capture("display", {})',
        )
        assert unbound != original, "Binding mutation no longer matches the fixture"
        test.write_text(unbound, encoding="utf-8")
        check(addon, rendered, folder / "unbound", visual=True, expected=False, case_status="incomplete")
        test.write_text(original, encoding="utf-8")
        def repaired(root):
            output = folder / ("repaired" if root == ROOT else "packaged")
            report = check(addon, rendered, output, visual=True, expected=True, case_status="pass", root=root)
            return report["plans"][0]["visual"]["cases"]

        if args.toolkit:
            with ThreadPoolExecutor(max_workers=2) as pool:
                source_cases, packaged_cases = pool.map(repaired, [ROOT, args.toolkit])
            assert source_cases == packaged_cases, (source_cases, packaged_cases)
            print(args.client + ": packaged and source visual cases match")
        else:
            repaired(ROOT)
    print(args.client + ": native control, clipped and unbound rejections, repaired browser check passed")


if __name__ == "__main__":
    main()
