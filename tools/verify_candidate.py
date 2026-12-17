"""Run the RowCheck live pilot from a clean candidate. Only a sanitized success goes to stdout."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

import ct
import verify_addon
import verify_toolkit


def check_report(report, *, pins=None):
    plan = ct.merge_sections(ct.load_yaml(Path(ct.ROOT) / "examples/RowCheck/plans/row.yaml"))
    digest = ct.encode(plan).split("!")[2]
    if (report.get("offlinePassed") is not True or report.get("planDigest") != digest
            or not verify_toolkit.counts_match(report, conflictingRevisions=0, unreadableRevisions=0)
            or set(report.get("clients", {})) != set(ct.CLIENT_ALIAS)):
        sys.exit("Incomplete or conflicting candidate evidence")
    if any(r.get("offlinePassed") is not True or not verify_toolkit.counts_match(r, strictFailures=0)
           for r in report["clients"].values()):
        sys.exit("Incomplete per-client offline verification")
    verify_toolkit.check_pilot(report, plan, live=pins is None, pins=pins)
    return digest


def pinned_summary(report, pins):
    check_report(report, pins=pins)
    return {client: dict(commit=pins[client], providers=row["confidence"]["uiSourceProviders"],
                         workflowFaults=len(row["workflow"]["controls"]),
                         controlProviders=row["seeds"]["confidence"]["uiSourceProviders"],
                         detected=row["seeds"]["detected"], expected=row["seeds"]["expected"])
            for client, row in report["clients"].items()}


def summary(report, tree):
    digest = check_report(report)
    versions = {ct.toc_version_raw(Path(ct.ROOT) / "CheckThat" / f"CheckThat_{suffix}.toc")
                for suffix in ("Vanilla", "Camelot")}
    if len(versions) != 1 or None in versions:
        sys.exit("Candidate TOC versions differ or are missing")
    version = versions.pop()
    if verify_addon.writer_version(version) == "unknown":
        sys.exit("Invalid candidate TOC version")
    candidate = tuple(map(int, version.split(".")))
    clients = {}
    for client, result in report["clients"].items():
        writers = result.get("completeRunWriters")
        if not isinstance(writers, list) or not writers or any(verify_addon.writer_version(v) == "unknown" for v in writers):
            sys.exit(f"No valid complete RowCheck run provenance for {client}")
        if any(tuple(map(int, v.split("."))) > candidate for v in writers):
            sys.exit(f"RowCheck run writer newer than the candidate for {client}")
        calls = result["measuredCalls"]
        totals = {key: sum(c.get(key, 0) for c in calls.values()) for key in ("exact", "derived")}
        clients[client] = dict(completeRunWriters=writers, currentWriterEvidence=version in writers,
                               build=result["builds"]["census"], steps=len(result["evidence"]),
                               required=result["required"], scenarios=result["exercised"],
                               checked=result["workflow"]["checked"], conditional=len(result["workflow"]["conditional"]),
                               corroboratedSteps=result["workflow"]["corroboratedSteps"],
                               workflowFaults=len(result["workflow"]["controls"]),
                               measurementInventory=result["measurementInventory"],
                               measuredCalls=dict(apis=len(calls), **totals), unresolved=len(result["unresolved"]),
                               unmodeledStubs=len(result["confidence"]["unmodeledStubs"]),
                               typedDefaults=len(result["confidence"]["typedDefaults"]),
                               detected=result["seeds"]["detected"],
                               expected=result["seeds"]["expected"])
    return dict(tree=tree, checkThat=version, pilot="RowCheck", version=report["version"],
                planDigest=digest, clients=clients, verified=True,
                currentWriterEvidence=all(row["currentWriterEvidence"] for row in clients.values()))


def candidate_tree():
    def git(*args):
        return subprocess.check_output(["git", "-C", ct.ROOT, *args], text=True).strip()
    if git("status", "--porcelain", "--untracked-files=normal"):
        sys.exit("Use a clean candidate checkout")
    return git("rev-parse", "HEAD^{tree}")


def calibrate(root):
    with tempfile.TemporaryDirectory() as tmp:
        log = Path(tmp) / "samples"
        log.touch()
        env = verify_toolkit.packaged_env()
        for key in ("CT_TEST_DIR", "CT_CALIBRATION_DIR", "CT_RUN_TESTNAME", "CT_UI_SOURCE_ALLOW_TESTS"):
            env.pop(key, None)
        env["CT_CALIBRATION_LOG"] = str(log)
        result = subprocess.run(["luajit", "tests/run.lua", "_calibration.lua"], cwd=root,
                                env=env, capture_output=True)
        if result.returncode:
            sys.exit("Calibration failed. Run luajit tests/run.lua _calibration.lua for details.")
        required = {f"{client} {key}" for client in ct.CLIENT_ALIAS for key in verify_addon.calibration_groups(client)}
        required.update(f"{client} query-fields" for client in ct.CLIENT_ALIAS)
        missing = required.difference(log.read_text().splitlines())
        if missing:
            sys.exit("Missing calibration replay for " + ", ".join(sorted(missing)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dest", type=Path, required=True, help="private collected evidence")
    parser.add_argument("--probe", type=Path, action="append", required=True, help="one CTProbe.lua per client")
    parser.add_argument("--require-current-writers", action="store_true",
                        help="require a complete run saved by this CheckThat version on each client")
    args = parser.parse_args()
    if len(args.probe) != 2:
        parser.error("supply both client probes")
    tree = candidate_tree()
    builds, _ = verify_addon.calibration_sources(diagnose=True)
    for client, sources in builds.items():
        for key in ("gaps", "values"):
            if sources[key] != sources["census"]:
                sys.exit(f"No live claim. {client} {key}: {sources[key]} (expected {sources['census']})")
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        archive = folder / "candidate.zip"
        subprocess.run(["git", "-C", ct.ROOT, "archive", "--format=zip", "-o", archive, tree], check=True)
        root = folder / "candidate"
        with zipfile.ZipFile(archive) as source:
            source.extractall(root)
        calibrate(root)
        cmd = [sys.executable, "-Es", "tools/ct.py", "verify-addon", "examples/RowCheck",
               "examples/RowCheck/plans/row.yaml", "--expect-version", "0.1.0"]
        report = folder / "private.json"
        private = [*cmd, "--dest", args.dest.resolve(), "--out", report]
        for probe in args.probe:
            private.extend(["--probe", probe.resolve()])
        result = subprocess.run(private, cwd=root, env=verify_toolkit.packaged_env(), capture_output=True)
        if result.returncode or not report.is_file():
            sys.exit("No live claim. Inspect the private verify-addon report and handoff locally.")
        claim = summary(json.loads(report.read_text(encoding="utf-8")), tree)
        if args.require_current_writers and not claim["currentWriterEvidence"]:
            missing = [c for c, row in claim["clients"].items() if not row["currentWriterEvidence"]]
            sys.exit("No complete matching run from the current writer for " + ", ".join(missing))
        if candidate_tree() != tree:
            sys.exit("Candidate changed during verification")
        # Run from the same candidate, without passing the evidence paths to the source comparison.
        env, pins = verify_toolkit.pinned_env()
        pinned = folder / "pinned.json"
        result = subprocess.run([*cmd, "--offline-only", "--ui-source", "--out", pinned],
                                cwd=root, env=env, capture_output=True)
        if result.returncode or not pinned.is_file():
            sys.exit("No live claim. Check the pinned UI comparison with verify-addon --offline-only --ui-source.")
        claim["pinnedUI"] = pinned_summary(json.loads(pinned.read_text(encoding="utf-8")), pins)
    if candidate_tree() != tree:
        sys.exit("Candidate changed during verification")
    print(json.dumps(claim, sort_keys=True))


if __name__ == "__main__":
    main()
