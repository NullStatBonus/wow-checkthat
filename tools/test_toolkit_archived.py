"""An offline toolkit pilot may use reviewed archived fixtures without live credit."""
import copy
import json
from pathlib import Path
import unittest
from unittest.mock import patch

import corpus_scan
import ct
import verify_addon
import verify_toolkit


class ArchivedPilot(unittest.TestCase):
    def setUp(self):
        self.plan = ct.merge_sections(ct.load_yaml(Path(ct.ROOT) / "examples/RowCheck/plans/row.yaml"))
        self.builds = {"era": dict.fromkeys(("census", "values", "gaps"), "1.15.9.71313"),
                       "forever": dict(census="1.60.1.71619", values="1.60.1.71427", gaps="1.60.1.71427")}
        self.inventory = {"era": dict(apis=1, allCurrent=1, someCurrent=0, noneCurrent=0,
                                      templates=2, current=2, stale=0, unknown=0, invalid=0),
                          "forever": dict(apis=1, allCurrent=0, someCurrent=0, noneCurrent=1,
                                          templates=2, current=0, stale=2, unknown=0, invalid=0)}
        self.report = dict(format=verify_addon.REPORT_FORMAT, addon="RowCheck", version="0.1.0", verified=False,
                           offlinePassed=True, replayPassed=True, seededControlsPassed=True, strictFailures=0,
                           conflictingRevisions=0, unreadableRevisions=0, clients={})
        steps = ["row.select", "row.reload", "row.saved", "row.restore"]

        def clean(names):
            return dict(level="HIGH", passed=len(names), failed=0, scenarios=sorted(names), interactions=2,
                        unmodeledStubs=[], typedDefaults=[], guessedKeys=[], nilReads=[], freshSavedReads=[], handledErrors=0)

        for client, builds in self.builds.items():
            case = dict(client=client, scenario="row.restore", status="verified", missingChecks=[], missingEvents=[],
                        matchedEvents=[dict(event="ADDON_LOADED", source="simulator")] * 2)
            seeds = dict(source="skipped", build=builds["census"], expected=len(corpus_scan.SEEDS),
                         executed=len(corpus_scan.SEEDS), detected=len(corpus_scan.SEEDS), missed=[],
                         confidence=clean(corpus_scan.SEEDS), cases=dict.fromkeys(corpus_scan.SEEDS, "detected"))
            self.report["clients"][client] = dict(
                verified=False, offlinePassed=True, confidence=clean(["row.restore"]), strictFailures=0,
                unlinked=[], unknownSteps=[], openConflicts=[], pendingEnd=[], pendingSteps=[], pendingCalibration=[],
                completeRunWriters=[], probe={"status": "missing"}, evidence={sid: ["missing"] for sid in steps},
                observations={sid: [] for sid in steps}, measurementInventory=self.inventory[client].copy(),
                builds=builds.copy(), alignedBuilds=client=="era", attributedCalls=True, measuredCalls={},
                workflow=dict(executed=1, checked=1, conditional=[], blocked=[], matchedSteps=0, corroboratedSteps=0,
                              controls=dict.fromkeys(corpus_scan.ROW_FAULTS, "detected")),
                required=1, exercised=1, scenarios=[case], seeds=seeds, unresolved=steps, categories=["rows"], offlineBlock=None)

    def check(self, report=None):
        with patch.object(verify_addon, "calibration_sources", return_value=(self.builds, self.inventory)):
            verify_toolkit.check_pilot(report or self.report, self.plan)

    def test_reviewed_archive_only_supports_unaligned_offline_pilot(self):
        self.check()
        for field, value in (("verified", True), ("alignedBuilds", True), ("attributedCalls", False),
                             ("unresolved", []), ("measuredCalls", {"Read": {"exact": 1, "current": 1}}),
                             ("measuredCalls", {"Read": {"exact": 1, "stale": 1}})):
            broken = copy.deepcopy(self.report)
            broken["clients"]["forever"][field] = value
            with self.subTest(field=field, value=value), self.assertRaisesRegex(SystemExit, "RowCheck"):
                self.check(broken)

    def test_invalid_archives_rejected_even_if_report_agrees(self):
        for field, value in (("values", "1.60.1.71346"), ("gaps", "missing"), ("gaps", "mismatch"),
                             ("census", "1.60.1.99999")):
            with self.subTest(field=field, value=value), patch.dict(self.builds["forever"], {field: value}):
                broken = copy.deepcopy(self.report)
                broken["clients"]["forever"]["builds"] = self.builds["forever"].copy()
                broken["clients"]["forever"]["seeds"]["build"] = self.builds["forever"]["census"]
                with self.assertRaisesRegex(SystemExit, "build provenance"):
                    self.check(broken)
        for field in ("invalid", "unknown", "current"):
            with self.subTest(field=field), patch.dict(self.inventory["forever"], {field: 1, "stale": 1}):
                broken = copy.deepcopy(self.report)
                broken["clients"]["forever"]["measurementInventory"] = self.inventory["forever"].copy()
                with self.assertRaisesRegex(SystemExit, "RowCheck"):
                    self.check(broken)

    def test_live_claim_cannot_reuse_the_archive(self):
        report = copy.deepcopy(self.report)
        report["verified"] = True
        for row in report["clients"].values():
            row["verified"] = True
            row["probe"] = dict(status="matched", build=row["builds"]["census"], differences=[], provenanceDifferences=[])
            row["evidence"] = {sid: ["matched"] for sid in row["unresolved"]}
            row["workflow"].update(matchedSteps=len(row["unresolved"]), corroboratedSteps=len(row["unresolved"]))
            row.update(categories=[], unresolved=[], observations={})
        with patch.object(verify_addon, "calibration_sources", return_value=(self.builds, self.inventory)):
            with self.assertRaisesRegex(SystemExit, "forever build provenance"):
                verify_toolkit.check_pilot(report, self.plan, live=True)

    def test_archived_rule_inventory_still_detects_corruption(self):
        clients = Path(ct.ROOT) / "tools/clients"
        gaps = json.loads((clients / "measured-gaps.json").read_text())
        expected, _ = verify_addon.calibration_sources(clients=["forever"], gap_data=gaps)
        if expected["forever"] != self.builds["forever"]:
            self.skipTest("The archived calibration is no longer the bundled reference")
        for issue in ("missing", "mismatch"):
            broken = copy.deepcopy(gaps)
            variants = broken["clients"]["forever"]["gaps"]["M4"]
            for row in variants.values():
                if row.get("sourceBuild", "1.60.1.71427") == "1.60.1.71427":
                    data = row["v"]
                    first = next(iter(data["rules"]))
                    if issue == "missing":
                        data["rules"].pop(first)
                        data["n"] -= 1
                    else:
                        rule = data["rules"][first]
                        rule["active"] = not rule["active"]
            builds, _ = verify_addon.calibration_sources(clients=["forever"], gap_data=broken)
            self.assertEqual(builds["forever"]["gaps"], issue)
