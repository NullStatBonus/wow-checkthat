from contextlib import redirect_stderr, redirect_stdout
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import trace_gaps


class TraceGaps(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.inventory = Path(self.tmp.name)
        self.build = trace_gaps.client_build("era")
        self.write("inventory", "client,build,category,name,class,source,deferredBy\n" + "".join(
            f"era,{self.build},{row}\n" for row in (
                "api,Example,stub,census name,",
                "api,AfterLoad,defaulted,blizzard-ui (nothing),",
                "api,StockError,defaulted,verified stock error: native,",
                "api,Deferred,stub,census name,gated",
                "widgetMethods,AdvanceTime,defaulted,widget action (nothing),",
            )
        ))
        self.write("gap-evidence", "category,name,source,verifiedAfterLoad\n"
                   "api,Example,census name,\n"
                   "api,AfterLoad,blizzard-ui (nothing),SomeAddon\n"
                   "api,StockError,verified stock error: native,\n"
                   "widgetMethods,AdvanceTime,widget action (nothing),\n")
        self.write("event-gap-evidence", "build,name,scope\n"
                   f"{self.build},TARGET_EVENT,active\n{self.build},GATED_EVENT,deferred\n")
        (self.inventory / "era.json").write_text(json.dumps({"inventoryScope": {
            "gapWork": {"unresolved": 2}, "eventGaps": {"active": ["TARGET_EVENT"]}}}))
        self.got = {
            "builds": {"era": self.build},
            "uiSourceProviders": {"era": 42},
            "results": [{"client": "era", "name": "test", "ok": True}],
            "gapTrace": {"era": []},
        }

    def write(self, name, value):
        (self.inventory / f"era-{name}.csv").write_text(value, encoding="utf-8")

    def test_finished_inventory_can_be_summarized_without_starting_an_empty_trace(self):
        self.write("inventory", "client,build,category,name,class,source,deferredBy\n"
                   f"era,{self.build},api,Example,modeled,character-state,\n")
        self.write("gap-evidence", "category,name,source,verifiedAfterLoad\n")
        self.write("event-gap-evidence", "build,name,scope\n")
        (self.inventory / "era.json").write_text(json.dumps({"inventoryScope": {
            "gapWork": {"unresolved": 0}, "eventGaps": {"active": []}}}))
        self.assertEqual(trace_gaps.candidates(self.inventory, "era", self.build, allow_empty=True), {})
        with self.assertRaisesRegex(ValueError, "empty era trace targets"):
            trace_gaps.candidates(self.inventory, "era", self.build)

    def test_inferred_models_remain_visible_without_counting_them_as_stubs(self):
        file = self.inventory / "era-inventory.csv"
        rows = file.read_text().splitlines()
        rows[0] += ",modelScope"
        self.write("inventory", "\n".join([rows[0], *(r + "," for r in rows[1:]),
                   f"era,{self.build},api,GetBattlegroundPoints,modeled,character-state,,inferred"]))
        self.assertIn("GetBattlegroundPoints", trace_gaps.candidates(self.inventory, "era", self.build))

    def run_report(self):
        with patch.object(trace_gaps.ct, "addon_tests", return_value=self.got) as run:
            report = trace_gaps.report("Addon", self.inventory, "era", tests="custom", jobs=2, name="focus")
        run.assert_called_once_with(
            "Addon", client="era", tests="custom", jobs=2, name="focus", pin_ui_source=True, fail_on_error=True,
            gap_trace={"era": {"Example": True, "widgetMethods.AdvanceTime": True, "TARGET_EVENT": True}},
        )
        return report["clients"]["era"]

    def test_groups_and_misses_exclude_test_credit_and_private_fields(self):
        self.got["gapTrace"]["era"] = [
            {"name": "TARGET_EVENT", "owner": "test", "phase": "registration"},
            {"name": "TARGET_EVENT", "owner": "addon", "phase": "injected", "event": "TARGET_EVENT"},
            {"name": "Example", "owner": "addon", "phase": "load", "file": "Addon/File.lua", "line": 1},
            {"name": "Example", "owner": "addon", "phase": "load", "file": "/private/other", "line": 2},
            {"name": "widgetMethods.AdvanceTime", "owner": "dependency", "phase": "call",
             "file": "../private/file.lua"},
        ]
        report = self.run_report()
        self.assertEqual(report["build"], self.build)
        self.assertEqual(report["missed"], ["TARGET_EVENT", "widgetMethods.AdvanceTime"])
        self.assertEqual(len(report["observed"]), 4)
        self.assertEqual(report["observed"][0]["file"], "Addon/File.lua")
        self.assertEqual(report["observed"][0]["line"], 1)
        self.assertNotIn("private", json.dumps(report))

    def test_scope_feedback_uses_distinct_attributable_evidence(self):
        targets = {name: True for name in (
            "C_Debug.ToggleWindDebugMenu", "GetAchievementReward", "ACCOUNT_MONEY",
            "HONOR_LEVEL_UPDATE", "SUPER_TRACKING_CHANGED", "Kiosk.ShutdownSession",
        )}
        def hit(name, phase="call", **fields):
            return {"name": name, "owner": "addon", "phase": phase} | fields

        self.got["gapTrace"]["era"] = [
            hit("C_Debug.ToggleWindDebugMenu", file="Addon/Private.lua"),
            hit("C_Debug.ToggleWindDebugMenu", owner="stock", via="addon"),
            hit("GetAchievementReward", owner="stock"),
            hit("ACCOUNT_MONEY", "registration"),
            hit("ACCOUNT_MONEY", "injected"),
            hit("HONOR_LEVEL_UPDATE", "injected"),
            hit("HONOR_LEVEL_UPDATE", "registration-refused"),
            hit("SUPER_TRACKING_CHANGED", "simulator", event="SUPER_TRACKING_CHANGED"),
            hit("SUPER_TRACKING_CHANGED", "registration", owner="stock", via="test"),
            hit("GetAchievementReward", mock="unmatched"),
            hit("Kiosk.ShutdownSession", mock="matched"),
        ]
        with patch.object(trace_gaps, "candidates", return_value=targets), patch.object(
            trace_gaps.ct, "addon_tests", return_value=self.got
        ):
            report = trace_gaps.report("Addon", self.inventory, "era")["clients"]["era"]
        self.assertEqual(report["scopeFeedback"], [
            {"name": "ACCOUNT_MONEY", "scope": "deferred", "evidence": ["listenerRegistration"]},
            {"name": "C_Debug.ToggleWindDebugMenu", "scope": "excluded", "evidence": ["operationReached"]},
            {"name": "GetAchievementReward", "scope": "deferred", "evidence": ["operationReached"]},
            {"name": "SUPER_TRACKING_CHANGED", "scope": "deferred", "evidence": ["simulatedDelivery"]},
        ])
        self.assertIn("ACCOUNT_MONEY", report["missed"])
        self.assertIn("HONOR_LEVEL_UPDATE", report["missed"])

    def test_scope_feedback_does_not_apply_another_build_or_clients_policy(self):
        hit = {"name": "C_Debug.ToggleWindDebugMenu", "owner": "addon", "phase": "call"}
        for client, build in (("era", "old"), ("forever", trace_gaps.client_build("forever"))):
            with self.subTest(client=client, build=build):
                self.assertEqual(trace_gaps.scope_feedback(client, build, [hit]), [
                    {"name": hit["name"], "scope": "unreviewed", "evidence": ["operationReached"]},
                ])

    def test_rejects_stale_and_mismatched_input_before_running(self):
        for name, value in (
            ("event-gap-evidence", "build,name,scope\n0,TARGET_EVENT,active\n"),
            ("event-gap-evidence", "build,name,scope\n"),
            ("gap-evidence", "category,name,source,verifiedAfterLoad\napi,Unknown,census name,\n"),
        ):
            with self.subTest(name=name), patch.object(trace_gaps.ct, "addon_tests") as run:
                path = self.inventory / f"era-{name}.csv"
                old = path.read_text()
                self.write(name, value)
                with self.assertRaises(ValueError):
                    trace_gaps.report("Addon", self.inventory, "era")
                self.write(name, old)
                run.assert_not_called()

    def test_stock_call_reached_from_test_code_is_only_diagnostic(self):
        hit = {"name": "Example", "owner": "stock", "phase": "call", "via": "test"}
        self.got["gapTrace"]["era"] = [hit]
        report = self.run_report()
        self.assertEqual(report["observed"], [hit])
        self.assertIn("Example", report["missed"])
        self.got["gapTrace"]["era"].append(dict(hit, via="addon"))
        report = self.run_report()
        self.assertEqual(len(report["observed"]), 2)
        self.assertNotIn("Example", report["missed"])

    def test_mock_status_is_observed_without_covering_the_gap(self):
        call = {"name": "Example", "owner": "addon", "phase": "call"}
        matched = dict(call, mock="matched")
        unmatched = dict(call, mock="unmatched")
        self.got["gapTrace"]["era"] = [matched, unmatched, matched]
        report = self.run_report()
        self.assertEqual(report["observed"], [matched, unmatched])
        self.assertIn("Example", report["missed"])

        self.got["gapTrace"]["era"].append(call)
        report = self.run_report()
        self.assertEqual(report["observed"], [call, matched, unmatched])
        self.assertNotIn("Example", report["missed"])

    def test_mock_status_must_be_matched_or_unmatched(self):
        for invalid in (None, False, True, 0, "", "unknown", [], {}):
            with self.subTest(mock=invalid):
                self.got["gapTrace"]["era"] = [
                    {"name": "Example", "owner": "addon", "phase": "call", "mock": invalid},
                ]
                with self.assertRaisesRegex(ValueError, "invalid mock status"):
                    self.run_report()

    def test_include_failed_keeps_diagnostics_and_exits_nonzero(self):
        gap = "C_Debug.ToggleWindDebugMenu"
        self.got["results"][0].update(ok=False, detail="/private/raw failure")
        self.got["handledErrors"] = {"era": [{"message": "raw secret"}]}
        self.got["gapTrace"]["era"] = [
            {"name": gap, "owner": "addon", "phase": "call"},
            {"name": "Example", "owner": "addon", "phase": "call", "mock": "matched"},
            {"name": "TARGET_EVENT", "owner": "addon", "phase": "injected"},
        ]
        out, err = io.StringIO(), io.StringIO()
        with patch.object(trace_gaps, "candidates", return_value=dict.fromkeys(
            (gap, "Example", "TARGET_EVENT"), True
        )), patch.object(trace_gaps.ct, "addon_tests", return_value=self.got) as run, patch.object(
            trace_gaps.ct, "load_env"
        ), redirect_stdout(out), redirect_stderr(err):
            self.assertEqual(trace_gaps.main(["Addon", "--client", "era"]), 1)
            self.assertEqual(out.getvalue(), "")
            self.assertEqual(trace_gaps.main(["Addon", "--client", "era", "--include-failed"]), 1)
        self.assertTrue(run.call_args.kwargs["fail_on_error"])
        report = json.loads(out.getvalue())["clients"]["era"]
        self.assertFalse(report["passed"])
        self.assertEqual(report["failures"], {"tests": 1, "runner": 0, "handledErrors": 1})
        self.assertEqual(len(report["observed"]), 3)
        self.assertEqual(report["missed"], [gap, "Example", "TARGET_EVENT"])
        self.assertEqual(report["scopeFeedback"], [
            {"name": gap, "scope": "excluded", "evidence": ["operationReached"]},
        ])
        self.assertNotIn("raw", out.getvalue() + err.getvalue())

    def test_include_failed_still_requires_pins_and_a_named_test(self):
        self.got["results"][0]["ok"] = False
        for changes in (
            {"builds": {"era": "old"}},
            {"results": [{"client": "era", "name": None, "ok": False}]},
            {"uiSourceProviders": {"era": 0}},
            {"gapTrace": {}},
        ):
            with self.subTest(changes=changes), patch.object(
                trace_gaps.ct, "addon_tests", return_value=self.got | changes
            ):
                with self.assertRaisesRegex(ValueError, "missing or mismatched pinned test results"):
                    trace_gaps.report("Addon", self.inventory, "era", include_failed=True)

    def test_rejects_unusable_runner_output(self):
        for changes in (
            {"builds": {"era": "old"}},
            {"results": []},
            {"results": [{"client": "era", "name": "test", "ok": False}]},
            {"gapTrace": {}},
            {"gapTrace": {"era": [{"name": "Unknown", "owner": "addon", "phase": "call"}]}},
        ):
            with self.subTest(changes=changes):
                original = self.got
                self.got = original | changes
                with self.assertRaises(ValueError):
                    self.run_report()
                self.got = original


if __name__ == "__main__":
    unittest.main()
