"""Candidate claims require a new two-client comparison, never a prior report."""
import copy
import json
import os
import shutil
from pathlib import Path
import sys
import contextlib
import io
import subprocess
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import corpus_scan
import ct
import verify_addon
import verify_candidate as live


class Candidate(unittest.TestCase):
    def setUp(self):
        self.plan = ct.merge_sections(ct.load_yaml(Path(ct.ROOT) / "examples/RowCheck/plans/row.yaml"))
        self.builds, self.inventories = verify_addon.calibration_sources()
        for client, row in self.builds.items():
            row["gaps"] = row["values"] = row["census"]  # Synthetic aligned control.
            counts = self.inventories[client]
            counts.update(current=counts["templates"], stale=0, allCurrent=counts["apis"], noneCurrent=0, someCurrent=0)
        mocked = patch.object(verify_addon, "calibration_sources", return_value=(self.builds, self.inventories))
        mocked.start()
        self.addCleanup(mocked.stop)
        self.data = dict(format=20, verified=True, offlinePassed=True, addon="RowCheck", version="0.1.0", replayPassed=True,
                         strictFailures=0, seededControlsPassed=True, conflictingRevisions=0, unreadableRevisions=0,
                         planDigest=ct.encode(self.plan).split("!")[2], clients={}, private="sensitive")
        for client, builds in self.builds.items():
            steps = [step["id"] for section in self.plan["sections"] for step in section["steps"]]
            evidence = dict.fromkeys(steps, ["matched"])
            scenario = dict(client=client, scenario="row.restore", status="verified", missingChecks=[], missingEvents=[],
                            matchedEvents=[dict(event="ADDON_LOADED", source="simulator")] * 2)
            cases = dict.fromkeys(corpus_scan.SEEDS, "detected")
            def clean(names):
                return dict(level="HIGH", passed=len(names), failed=0, scenarios=sorted(names), interactions=2,
                            unmodeledStubs=[], typedDefaults=[], guessedKeys=[], nilReads=[], freshSavedReads=[], handledErrors=0)
            seeds = dict(source="skipped", build=builds["census"], expected=len(cases), executed=len(cases), detected=len(cases),
                         missed=[], cases=cases, confidence=clean(cases))
            self.data["clients"][client] = dict(verified=True, offlinePassed=True, strictFailures=0, unresolved=[], categories=[], offlineBlock=None,
                completeRunWriters=["1.4.0"], pendingSteps=[], openConflicts=[], pendingEnd=[], pendingCalibration=[], unlinked=[], unknownSteps=[],
                alignedBuilds=True, attributedCalls=True, measuredCalls={}, measurementInventory=dict(self.inventories[client]), builds=dict(builds), evidence=evidence, observations={},
                workflow=dict(executed=1, checked=1, conditional=[], blocked=[], matchedSteps=len(steps),
                              corroboratedSteps=len(steps), controls=dict.fromkeys(corpus_scan.ROW_FAULTS, "detected")),
                required=1, exercised=1, scenarios=[scenario], confidence=clean(["row.restore"]), seeds=seeds,
                probe=dict(build=builds["census"], status="matched", differences=[], provenanceDifferences=[], note="sensitive"))

    def test_release_requires_critical_controls_and_consistent_outcomes(self):
        for pinned in (False, True):
            for change in ({"controls": {}}, {"executed": True}, {"checked": 0},
                           {"conditional": ["row.restore"]}, {"blocked": ["row.restore"]},
                           {"matchedSteps": 1}, {"corroboratedSteps": 1},
                           {"controls": dict.fromkeys(corpus_scan.ROW_FAULTS, "survived")}):
                with self.subTest(pinned=pinned, change=change), self.assertRaises(SystemExit):
                    data = self.pinned_report() if pinned else copy.deepcopy(self.data)
                    data["clients"]["era"]["workflow"].update(change)
                    live.check_report(data, pins=self.pins if pinned else None)

    def test_claim_includes_tree_and_only_reviewed_fields(self):
        self.data["clients"]["era"]["measuredCalls"] = {
            "sensitive": dict(exact=2, derived=1, current=3), "Other": dict(derived=2, current=2)}
        era = self.data["clients"]["era"]
        era["scenarios"][0]["fidelity"] = {"measuredCalls": era["measuredCalls"]}
        result = live.summary(self.data, "a" * 40)
        self.assertEqual(result["clients"]["era"]["measuredCalls"], dict(apis=2, exact=2, derived=3))
        self.assertEqual(result["clients"]["forever"]["measuredCalls"], dict(apis=0, exact=0, derived=0))
        for client, expected in self.inventories.items():
            self.assertEqual(result["clients"][client]["measurementInventory"], expected)
        self.assertEqual(result["tree"], "a" * 40)
        self.assertEqual(result["planDigest"], self.data["planDigest"])
        self.assertEqual(set(result["clients"]), set(ct.CLIENT_ALIAS))
        self.assertNotIn("sensitive", json.dumps(result))
        for row in result["clients"].values():
            self.assertEqual(row["completeRunWriters"], ["1.4.0"])
            self.assertEqual(row["steps"], 4)
            self.assertEqual(row["corroboratedSteps"], 4)
            self.assertEqual(row["workflowFaults"], 11)
            self.assertEqual(row["conditional"], 0)
            self.assertEqual(row["required"], row["scenarios"])
            self.assertEqual(row["unmodeledStubs"], 0)
            self.assertEqual(row["typedDefaults"], 0)
            self.assertEqual(row["unresolved"], 0)
            self.assertEqual(row["detected"], len(corpus_scan.SEEDS))

    def test_current_writer_evidence_requires_both_clients(self):
        with patch.object(ct, "toc_version_raw", return_value="1.5.0"):
            self.data["clients"]["forever"]["completeRunWriters"] = ["1.5.0"]
            result = live.summary(self.data, "tree")
            self.assertTrue(result["verified"])
            self.assertFalse(result["currentWriterEvidence"])
            self.assertFalse(result["clients"]["era"]["currentWriterEvidence"])
            self.assertTrue(result["clients"]["forever"]["currentWriterEvidence"])
            self.data["clients"]["era"]["completeRunWriters"].append("1.5.0")
            self.assertTrue(live.summary(self.data, "tree")["currentWriterEvidence"])

    def pinned_report(self):
        data = copy.deepcopy(self.data)
        data["verified"] = False
        self.pins = {"era": "a" * 40, "forever": "b" * 40}
        for client, row in data["clients"].items():
            row["workflow"].update(matchedSteps=0, corroboratedSteps=0)
            row.update(verified=False, uiSourcePin=self.pins[client], unresolved=list(row["evidence"]), categories=["rows"])
            row.update(probe={"status": "missing"}, completeRunWriters=[],
                       evidence={sid: ["missing"] for sid in row["unresolved"]},
                       observations={sid: [] for sid in row["unresolved"]})
            row["confidence"]["uiSourceProviders"] = 42
            row["seeds"]["source"] = "enabled"
            row["seeds"]["confidence"]["uiSourceProviders"] = 40
        return data

    def test_pinned_comparison_requires_same_plan_clients_controls_and_outcomes(self):
        data = self.pinned_report()
        proof = live.pinned_summary(data, self.pins)
        self.assertNotIn("sensitive", json.dumps(proof))
        for client, row in proof.items():
            self.assertEqual(row["commit"], self.pins[client])
            self.assertEqual(row["providers"], 42)
            self.assertEqual(row["workflowFaults"], 11)
            self.assertEqual(row["controlProviders"], 40)
            self.assertEqual(row["detected"], len(corpus_scan.SEEDS))
        for path, value in (("planDigest", "old"), ("offlinePassed", False),
                            ("clients.era.offlinePassed", False), ("clients.era.uiSourcePin", self.pins["forever"]),
                            ("clients.forever.confidence.uiSourceProviders", 0),
                            ("clients.era.confidence.uiSourcePin", self.pins["forever"]),
                            ("clients.forever.seeds.confidence.uiSourcePin", self.pins["era"]),
                            ("clients.forever.seeds.detected", 0), ("clients.era.scenarios", []),
                            ("clients.era.strictFailures", 1), ("clients.forever.verified", True),
                            ("clients.other", {})):
            with self.subTest(path=path), self.assertRaises(SystemExit):
                broken = copy.deepcopy(data)
                row = broken
                *parts, key = path.split(".")
                for part in parts:
                    row = row[part]
                row[key] = value
                live.pinned_summary(broken, self.pins)

    @patch.object(live, "calibrate")
    def test_live_success_waits_for_independent_pinned_replay(self, calibrate):
        pinned = self.pinned_report()
        seen = []
        def run(cmd, **kwargs):
            if cmd[0] == "git":
                return subprocess.CompletedProcess(cmd, 0)
            pin = "--ui-source" in cmd
            seen.append(pin)
            self.assertEqual("--offline-only" in cmd, pin)
            self.assertEqual("--probe" in cmd, not pin)
            self.assertEqual("--dest" in cmd, not pin)
            output = Path(cmd[cmd.index("--out") + 1])
            self.assertFalse(output.exists())
            if not pin or mode != "missing":
                output.write_text(json.dumps(pinned if pin else self.data))
            return subprocess.CompletedProcess(cmd, int(pin and mode == "failed"))
        args = ["verify_candidate", "--dest", "private", "--probe", "a", "--probe", "b"]
        with patch.object(live, "candidate_tree", return_value="a" * 40), \
                patch.object(live.verify_toolkit, "pinned_env", return_value=({}, self.pins)), \
                patch.object(sys, "argv", args), patch.object(subprocess, "run", side_effect=run), \
                patch.object(live.zipfile, "ZipFile"):
            for mode in ("missing", "failed", "complete"):
                seen.clear()
                with contextlib.redirect_stdout(io.StringIO()) as out:
                    if mode == "complete":
                        live.main()
                        self.assertEqual(json.loads(out.getvalue())["pinnedUI"], live.pinned_summary(pinned, self.pins))
                        self.assertNotIn("sensitive", out.getvalue())
                    else:
                        with self.assertRaisesRegex(SystemExit, "pinned"):
                            live.main()
                        self.assertEqual(out.getvalue(), "")
                self.assertEqual(seen, [False, True])
            args.append("--require-current-writers")
            with patch.object(ct, "toc_version_raw", return_value="1.5.0"), \
                    contextlib.redirect_stdout(io.StringIO()) as out:
                with self.assertRaisesRegex(SystemExit, "current writer"):
                    live.main()
                self.assertEqual(out.getvalue(), "")
                for row in self.data["clients"].values():
                    row["completeRunWriters"] = ["1.5.0"]
                live.main()
                self.assertTrue(json.loads(out.getvalue())["currentWriterEvidence"])

    def test_candidate_rejects_scenario_calls_inconsistent_with_totals(self):
        era = self.data["clients"]["era"]
        row = era["scenarios"][0]
        for trace in ({"chosenDefaults": ["GetNumDisplayChannels"]}, {"mockAnswers": {"Read": {"matched": 1}}},
                      {"measuredCalls": {"Read": {"derived": 1, "current": 1}}}):
            with self.subTest(trace=trace), patch.dict(row, fidelity=trace), self.assertRaises(SystemExit):
                live.summary(self.data, "a" * 40)
        era["measuredCalls"] = {"Read": {"derived": 1, "current": 1}}
        with self.assertRaises(SystemExit):
            live.summary(self.data, "a" * 40)

    def test_invalid_measurement_counts_cannot_support_a_claim(self):
        for counts in (None, {}, dict(current=0), dict(exact=True, current=1), dict(current=1, derived=1.0),
                       dict(exact=2, derived=-1, current=1), dict(exact="1", current=1),
                       dict(current=1, exact=1, unexpected=1), dict(current=1, nearest=1)):
            with self.subTest(counts=counts), self.assertRaisesRegex(SystemExit, "measured calls"):
                self.data["clients"]["era"]["measuredCalls"] = {"Read": counts}
                live.summary(self.data, "a" * 40)

    def test_historical_regressions_cannot_back_a_live_claim(self):
        self.builds["forever"]["gaps"] = "mixed"
        self.data["clients"]["forever"]["builds"]["gaps"] = "mixed"
        self.data["clients"]["forever"]["alignedBuilds"] = False
        with self.assertRaisesRegex(SystemExit, "build provenance"):
            live.summary(self.data, "a" * 40)

    def test_missing_calibration_stops_before_archive(self):
        self.builds["forever"]["gaps"] = "mixed"
        args = ["verify_candidate", "--dest", "private", "--probe", "a", "--probe", "b"]
        with patch.object(live, "candidate_tree", return_value="a" * 40), patch.object(sys, "argv", args), \
                patch.object(subprocess, "run") as run:
            with self.assertRaisesRegex(SystemExit, "forever.*mixed"):
                live.main()
            run.assert_not_called()

    def test_live_claim_requires_consistent_step_evidence(self):
        row = self.data["clients"]["era"]
        for states in (["matched", "missing"], ["matched", "stale-unknown"], {"matched": False}):
            with self.subTest(states=states), self.assertRaises(SystemExit):
                row["evidence"]["row.restore"] = states
                live.summary(self.data, "a" * 40)
        row["evidence"]["row.restore"] = ["stale-plan", "stale-version", "stale-build", "open-matched", "matched"]
        live.summary(self.data, "a" * 40)
        row["observations"] = {"row.restore": [{"verdict": "fail"}]}
        with self.assertRaises(SystemExit):
            live.summary(self.data, "a" * 40)

    def test_pilot_refuses_stale_formats_conflicts_and_missing_event_results(self):
        for pinned in (False, True):
            for change in ("missing", "previous", "float", "conflict", "session", "missingEvents", "failedCheck",
                           "unexpectedBlock", "wrongCategory", "unexpectedFault"):
                with self.subTest(pinned=pinned, change=change), self.assertRaises(SystemExit):
                    data = self.pinned_report() if pinned else copy.deepcopy(self.data)
                    row = data["clients"]["forever"]
                    if change == "missing":
                        del data["format"]
                    elif change == "previous":
                        data["format"] = 19
                    elif change == "float":
                        data["format"] = 20.0
                    elif change == "conflict":
                        row["probeConflicts"] = {"row.restore": ["open-fail"]}
                    elif change == "session":
                        row["probe"]["sessionBuild"] = "1.60.1.71427"
                    elif change == "missingEvents":
                        del row["scenarios"][0]["missingEvents"]
                    elif change == "unexpectedBlock":
                        row["offlineBlock"] = {"passed": 0, "total": 1}
                    elif change == "unexpectedFault":
                        row["workflow"]["authorFaults"] = {"missed": "survived"}
                    elif change == "wrongCategory":
                        row["categories"] = [] if pinned else ["rows"]
                    else:
                        row["scenarios"][0]["failedCheck"] = "background restore"
                    if pinned:
                        live.pinned_summary(data, self.pins)
                    else:
                        live.summary(data, "a" * 40)

    def test_false_passes(self):
        for path, value in (("verified", False), ("planDigest", "old"), ("version", "0"), ("conflictingRevisions", 1),
                            ("unreadableRevisions", 1), ("clients.era.evidence.row.restore", ["open-matched"]),
                            ("clients.forever.evidence.row.restore", ["matched", "open-partial"]),
                            ("clients.forever.probe.build", "old"), ("clients.era.probe.differences", ["dragAnchor"]),
                            ("clients.era.pendingSteps", ["row.saved"]), ("clients.forever.seeds.detected", 0),
                            ("clients.era.confidence.uiSourceProviders", 0),
                            ("clients.forever.seeds.confidence.uiSourceProviders", 42),
                            ("clients.era.confidence.uiSourcePin", "a" * 40),
                            ("clients.forever.seeds.source", "enabled"),
                            ("clients.era.completeRunWriters", []), ("clients.forever.completeRunWriters", ["sensitive"]),
                            ("clients.era.completeRunWriters", ["unknown"]),
                            ("clients.forever.completeRunWriters", ["1.4.0", "unknown"]),
                            ("clients.forever.completeRunWriters", ["1.4.0", "99.0.0"]),
                            ("clients.era.measurementInventory.invalid", False),
                            ("clients.forever.measurementInventory.current", 0),
                            ("clients.forever.measurementInventory.extra", "sensitive"),
                            ("clients.era.required", True), ("clients.forever.exercised", 1.0),
                            ("clients.era.strictFailures", False), ("clients.forever.confidence.passed", True),
                            ("clients.forever.seeds.detected", float(len(corpus_scan.SEEDS))),
                            ("clients.era.strictFailures", 1), ("clients.era.builds.census", "old")):
            with self.subTest(path=path), self.assertRaises(SystemExit):
                data = copy.deepcopy(self.data)
                row = data
                *parts, key = path.split(".", 3 if ".evidence." in path else -1)
                for part in parts:
                    row = row[part]
                row[key] = value
                live.summary(data, "a" * 40)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_calibration_requires_both_clients_and_successful_replay(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "tests").mkdir()
            runner = root / "tests/run.lua"
            runner.write_text('os.exit(1)')
            with self.assertRaisesRegex(SystemExit, "failed"):
                live.calibrate(root)
            runner.write_text('''local f = assert(io.open(os.getenv("CT_CALIBRATION_LOG"), "a"))
f:write("era W24\\n")
f:close()
''')
            with patch.dict(verify_addon.CALIBRATION_FIELDS, {"W24": ()}, clear=True):
                with self.assertRaisesRegex(SystemExit, "forever W24"):
                    live.calibrate(root)
                runner.write_text(runner.read_text().replace("era W24", "era W24\\nforever W24"))
                with self.assertRaisesRegex(SystemExit, "era query-fields"):
                    live.calibrate(root)
                runner.write_text(runner.read_text().replace("era W24", "era W24\\nera query-fields"))
                with self.assertRaisesRegex(SystemExit, "forever query-fields"):
                    live.calibrate(root)
                runner.write_text(runner.read_text().replace("era W24", "era W24\\nforever query-fields"))
                live.calibrate(root)
                verify_addon.CALIBRATION_FIELDS["M3"] = ()
                with self.assertRaisesRegex(SystemExit, "forever M3"):
                    live.calibrate(root)
                runner.write_text(runner.read_text().replace("forever W24", "forever W24\\nforever M3"))
                live.calibrate(root)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_calibration_ignores_caller_runner_settings(self):
        inherited = dict(CT_TEST_DIR="stale-tests", CT_CALIBRATION_DIR="stale-snapshot",
                         CT_RUN_TESTNAME="stale-filter", CT_JOBS="1",
                         CT_UI_SOURCE_ALLOW_TESTS="1", CT_CALIBRATION_LOG="stale-log")
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, inherited), \
                patch.dict(verify_addon.CALIBRATION_FIELDS, {"W24": ()}, clear=True):
            root = Path(tmp)
            (root / "tests").mkdir()
            (root / "tests/run.lua").write_text('''for _, key in ipairs({
    "CT_TEST_DIR", "CT_CALIBRATION_DIR", "CT_RUN_TESTNAME", "CT_UI_SOURCE_ALLOW_TESTS",
}) do
    assert(os.getenv(key) == nil, key)
end
assert(os.getenv("CT_JOBS") == "1")
local log = assert(os.getenv("CT_CALIBRATION_LOG"))
assert(log ~= "stale-log")
local f = assert(io.open(log, "a"))
assert(f:write("era W24\\nforever W24\\nera query-fields\\nforever query-fields\\n"))
assert(f:close())
''')
            live.calibrate(root)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_calibration_credits_only_current_default_source(self):
        build, previous = "1.60.1.71346", "1.60.1.71309"
        historical = dict(v="historical", sourceBuild=previous)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for group, rows in {
                "W24": {"old": historical, "new": {"v": "current"}},
                "W25": {"old": historical},
                "W26": {"new": {"v": "explicit"}},
                "W27": {"new": {"v": "future", "sourceBuild": "1.60.1.71427"}},
            }.items():
                snapshot = {"forever": dict(build=build, gaps={group: rows})}
                if group == "W27":
                    snapshot["forever"]["build"] = "1.60.1.71427"
                (root / f"{group}.json").write_text(json.dumps(snapshot))
            log = root / "replay.log"
            env = live.verify_toolkit.packaged_env()
            env.update(CT_CALIBRATION_DIR=tmp, CT_CALIBRATION_LOG=str(log))
            result = ct.run_luajit(["-e", '''
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local st = { surface = { client = "forever", build = "1.60.1.71346" } }
local calls = 0
package.loaded["checkthat.preview"] = os.getenv("CT_CALIBRATION_LOG")
local sample = W.calibration()
local ok, err = pcall(sample, st, "W27")
assert(not ok and err:find("calibration build mismatch"))
sample(st, "W24", function(value)
    assert(value == "current")
    calls = calls + 1
end)
assert(calls == 1)
assert(sample(st, "W25") == "historical")
local explicit = W.calibration("tools/clients/measured-gaps.json")
assert(explicit(st, "W26") == "explicit")
'''], cwd=ct.ROOT, env=env)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(log.read_text().splitlines(), ["forever W24"])

    @patch.object(live, "calibrate")
    def test_changed_tree_and_substituted_reports_cannot_issue_claims(self, calibrate):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            subprocess.run(["git", "init", "-q", root], check=True)
            def commit():
                subprocess.run(["git", "-C", root, "add", "."], check=True)
                subprocess.run(["git", "-C", root, "-c", "user.name=Test", "-c", "user.email=test@example.com",
                                "commit", "-qm", "fixture"], check=True)
            (root / "tools").mkdir()
            runner = root / "tools/ct.py"
            runner.write_text("print('sensitive')\n")
            commit()
            args = ["verify_candidate", "--dest", tmp, "--probe", "a", "--probe", "b"]
            with patch.object(ct, "ROOT", str(root)), patch.object(sys, "argv", args), contextlib.redirect_stdout(io.StringIO()) as out:
                (root / "private.json").write_text(json.dumps(self.data))
                with self.assertRaisesRegex(SystemExit, "clean"):
                    live.main()
                commit()
                with self.assertRaisesRegex(SystemExit, "No live claim"):
                    live.main()
                runner.write_text("import pathlib,sys\npathlib.Path(sys.argv[sys.argv.index('--out') + 1]).write_text('{}')\n")
                commit()
                with patch.object(live, "summary", return_value={"verified": True}) as summarize:
                    tree = live.candidate_tree()
                    with patch.object(live, "candidate_tree", side_effect=[tree, "changed"]):
                        with self.assertRaisesRegex(SystemExit, "changed"):
                            live.main()
                    summarize.assert_called_once_with({}, tree)
                    calibrate.assert_called_with(unittest.mock.ANY)
                self.assertEqual(out.getvalue(), "")
