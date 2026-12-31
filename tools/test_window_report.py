"""Small offline tests of the report's evidence and drift gates."""
import contextlib
import copy
import io
import json
import shutil
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import window_report as report


def row(name, **changes):
    base = dict(name=name, addon="Blizzard_Test", kind="window",
                source="Interface/AddOns/Blizzard_Test/Frame.xml:7",
                load="startup", controls=[], parent="UIParent")
    return {**base, **changes}


def observation(catalog="listed", kind="nil", dialog="-", after="-"):
    return catalog, kind, dialog, after


def classified(name, **changes):
    fields = dict(client="era", catalog="listed", startup="nil", status="Unknown",
                  proof="", missing="Needs an actual stock control.", trigger="No verified trigger",
                  test="", family="Interface", issue=1045, uses=0, childUses={}, census=False)
    return {**row(name), **fields, **changes}


def data(*rows):
    return {"era": dict(build="1.15.9.71313", pin="a" * 40, families=1, rows=list(rows))}


def stock_rows(client):
    auction = "AuctionFrame" if client == "era" else "AuctionHouseFrame"
    hosts = {"ClassTrainerFrame", "MacroFrame", "ColorPickerFrame", "MailFrame", "MerchantFrame", auction}
    startup = {"ColorPickerFrame", "MailFrame", "MerchantFrame"}
    rows = [row(name, kind="panel", load="startup" if name in startup else "lod") for name in sorted(hosts)]
    tabs = {
        "MailFrame": ("MailFrameTab1", "MailFrameTab2"),
        "MerchantFrame": ("MerchantFrameTab1", "MerchantFrameTab2"),
        auction: (("AuctionFrameTab1", "AuctionFrameTab2", "AuctionFrameTab3") if client == "era"
                  else ("AuctionHouseFrame.BuyTab", "AuctionHouseFrame.SellTab", "AuctionHouseFrame.AuctionsTab")),
    }
    for parent, names in tabs.items():
        load = "startup" if parent in startup else "lod"
        rows.extend(row(name, kind="tab", parent=parent, load=load) for name in names)
    return rows


class WindowReport(unittest.TestCase):
    def test_a_reviewed_row_names_its_test_and_level(self):
        rows = [row("PlayerFrame", load="startup"), row("SpellBookFrame", load="unavailable")]
        seen = {r["name"]: observation(kind="table") for r in rows}
        player, book = report.evidence("era", rows, seen, {}, {})
        self.assertEqual(player["proof"], "Tested flow at level 10.")
        self.assertEqual(player["test"], "tests/test_level10_windows.lua")
        self.assertEqual((book["status"], book["trigger"], book["test"]), ("Off track", "No verified trigger", ""))

    def test_a_window_check_gives_its_own_status_and_a_limit_or_a_model_does_not(self):
        checks = {name: dict(how="panel", controls=2, limit="", model=False, way=False, stays=False) for name in ("PlainFrame", "PlayerFrame", "ModelFrame", "ShutFrame")}
        checks["ModelFrame"]["model"] = True
        checks["ShutFrame"]["limit"] = "nothing shows it"
        rows = [row(name, load="startup") for name in checks]
        seen = {r["name"]: observation(kind="table") for r in rows}
        plain, player, model, shut = report.evidence("era", rows, seen, {}, {}, checks)
        self.assertEqual((plain["status"], plain["trigger"], plain["test"]),
                         ("Checked window", "ShowUIPanel(PlainFrame)", report.WINDOW_CHECKS))
        self.assertEqual(plain["proof"], "Opens with 2 named controls, closes and opens again at level 10.")
        self.assertEqual((player["status"], player["test"]), ("Checked window", "tests/test_level10_windows.lua"))
        self.assertTrue(player["proof"].startswith("Tested flow at level 10. Opens"))
        self.assertEqual(model["status"], "Partial")
        self.assertIn("recorded model", model["missing"])
        self.assertEqual((shut["status"], shut["proof"]), ("Partial", ""))
        self.assertIn("nothing shows it", shut["missing"])
        checks["ShutFrame"]["way"] = True
        self.assertIn("Stays closed", report.evidence("era", rows, seen, {}, {}, checks)[3]["proof"])

    def test_a_reviewed_trigger_needs_a_test_that_runs_it(self):
        check = dict(how="panel", controls=0, limit="", model=False, way=False, stays=False)
        self.assertEqual(report.check_trigger("BankFrame", check), "ShowUIPanel(BankFrame)")
        self.assertEqual(report.check_trigger("BankFrame", dict(check, how="way")), report.COMMON["BankFrame"][0])
        self.assertEqual(report.check_trigger("PlayerFrame", check), report.COMMON["PlayerFrame"][0])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_the_window_rows_name_windows_of_both_clients(self):
        checks = report.window_checks()
        for client in ("era", "forever"):
            self.assertGreater(len(checks[client]), 150)
            self.assertTrue(all(c["how"] in ("login", "panel", "show", "way") for c in checks[client].values()))
        self.assertEqual(checks["era"]["TokenFrame"]["controls"], 0)
        self.assertTrue(checks["era"]["TokenFrame"]["limit"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_every_window_that_two_families_use_has_a_check_or_a_limit(self):
        # The reviewed report counts the uses. A new name in it needs a row in tests/window_rows.lua, or its own host test.
        checks, missing = report.window_checks(), []
        for line in report.REPORT.read_text(encoding="utf-8").splitlines():
            if line.startswith('{"addon":'):
                r = json.loads(line.rstrip(","))
                if (r["uses"] >= 2 and r["status"] not in ("Off track", "Unavailable", "Restricted", "Stock host", "Stock tab", "Dialog model")
                        and r["name"] not in checks[r["client"]]):
                    missing.append((r["client"], r["name"]))
        self.assertEqual(missing, [])

    def test_the_window_checks_run_with_the_code_of_one_client(self):
        env = {"CT_UI_SOURCE_ERA": "a", "CT_UI_SOURCE_FOREVER": "b"}
        with patch.object(report.subprocess, "run") as run:
            report.exercise_windows("era", env)
        self.assertEqual(run.call_args.kwargs["env"], {"CT_UI_SOURCE_ERA": "a"})
        self.assertTrue(run.call_args.kwargs["check"])

    def test_classification_distinguishes_unavailable_restricted_and_unknown(self):
        cases = [
            (row("AuctionFrame", load="unavailable"), observation(), "Off track"),
            (row("AuctionFrame"), observation("WRONG_GAME_TYPE"), "Unavailable"),
            (row("AuctionFrame"), observation("DISABLED"), "Restricted"),
            (row("AuctionFrame"), observation("BANNED"), "Restricted"),
            (row("AuctionFrame", basis="registration-only"), observation(), "Unknown"),
            (row("ProfessionsCustomerOrdersFrame"), observation(), "Supplied host"),
            (row("UnprobedFrame"), observation(kind="Frame"), "Unknown"),
            (row("UnprobedFrame", load="lod"), observation(), "Unknown"),
            (row("UnprobedTab", kind="tab", parent="UnprobedFrame"), observation(), "Unknown"),
            (row("StaticPopupDialogs.EXAMPLE", kind="dialog"), observation(dialog="registry"), "Partial"),
            (row("StaticPopupDialogs.EXAMPLE", kind="dialog"), observation(dialog="reopened0"), "Dialog model"),
        ]
        for candidate, seen, expected in cases:
            with self.subTest(name=candidate["name"], expected=expected):
                status, _, remaining = report.classify(candidate, seen)
                self.assertEqual(status, expected)
                self.assertTrue(remaining)

    def test_alias_usage_uses_max_and_child_usage_is_separate(self):
        root = row("Canonical", aliases=["LegacyName"], controls=["Canonical.Tab"],
                   control_aliases={"LegacyTab": "Canonical.Tab"})
        uses = {"Canonical": [3, 2, 1], "LegacyName": [5, 4, 2],
                "Canonical.Tab": [7, 6, 1], "LegacyTab": [9, 6, 2]}
        result, = report.evidence("era", [root], {"Canonical": observation()}, uses, {"LegacyName"})
        self.assertEqual(result["uses"], 5)
        self.assertEqual(result["childUses"], {"Canonical.Tab": 7, "LegacyTab": 9})
        self.assertTrue(result["census"])
        self.assertEqual(result["status"], "Unknown")

    def test_report_drift_requires_review_and_preserves_published_file(self):
        original = data(classified("First"), classified("Second"))
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "report.html"
            md_path = Path(temp) / "report.md"
            with patch.object(report, "REPORT", path), patch.object(report, "SUMMARY", md_path), contextlib.redirect_stdout(io.StringIO()):
                with patch.object(report, "collect", return_value=original):
                    report.verify({"era": "pin"}, write=True)
                    report.verify({"era": "pin"})
                published = path.read_bytes()
                for change in ("removed", "added", "availability", "interaction"):
                    current = copy.deepcopy(original)
                    rows = current["era"]["rows"]
                    if change == "removed":
                        rows.pop()
                    elif change == "added":
                        rows.append(classified("NewUnreviewedWindow"))
                    elif change == "availability":
                        rows[0].update(load="unavailable", status="Off track")
                    else:
                        rows[0].update(proof="Changed interaction", missing="New scope")
                    with self.subTest(change=change), patch.object(report, "collect", return_value=current):
                        with self.assertRaisesRegex(ValueError, "Review 1 changed window records"):
                            report.verify({"era": "pin"})
                        self.assertEqual(path.read_bytes(), published)

    def test_rejects_empty_duplicate_and_unclassified_inventory(self):
        bad = [
            {},
            data(),
            data(classified("First"), classified("First")),
            data(classified("First", status="")),
            data(classified("First", status="UnreviewedStatus")),
            data(classified("First", missing="")),
            data(classified("First", issue=None)),
            data(classified("First", client="forever")),
        ]
        for inventory in bad:
            with self.subTest(inventory=inventory), self.assertRaises(ValueError):
                report.render(inventory)

    def test_script_safe_json_round_trip(self):
        payload = "</script><script>throw Error('untrusted data')</script>"
        inventory = data(classified("First", proof=payload))
        inventory["era"]["note"] = payload
        page = report.render(inventory)
        self.assertNotIn(payload, page)
        records = re.search(r'<script id="records" type="application/json">\s*(.*?)\s*</script>', page, re.S)
        self.assertIsNotNone(records)
        self.assertEqual(json.loads(records[1]), inventory["era"]["rows"])
        builds = re.search(r"const builds=(.*?)\n", page)
        self.assertIsNotNone(builds)
        self.assertEqual(json.loads(builds[1])["era"]["note"], payload)

    def test_startup_rejects_duplicate_and_missing_observations(self):
        rows = [row("First"), row("Second")]
        good = "First\tlisted\tnil\t-\t-\nSecond\tlisted\tnil\t-\t-\n"
        with patch.object(report.subprocess, "check_output", return_value=good):
            self.assertEqual(report.startup("era", Path("/fake"), 11509, rows),
                             {"First": observation(), "Second": observation()})
        for output in (good.splitlines()[0], good + good.splitlines()[0] + "\n"):
            with self.subTest(output=output), patch.object(report.subprocess, "check_output", return_value=output):
                with self.assertRaises(ValueError):
                    report.startup("era", Path("/fake"), 11509, rows)

    def test_missing_host_or_tab_cannot_credit_panel(self):
        for client in ("era", "forever"):
            rows = stock_rows(client)
            for missing in ("MacroFrame", "MailFrameTab1"):
                without = [candidate for candidate in rows if candidate["name"] != missing]
                with self.subTest(client=client, missing=missing), patch.object(report.subprocess, "run") as run:
                    with self.assertRaises(ValueError):
                        report.exercise(client, without, {})
                    run.assert_not_called()
            wrong = [{**candidate, "parent": "WrongRoot"} if candidate["name"] == "MailFrameTab1" else candidate
                     for candidate in rows]
            with self.subTest(client=client, wrong_parent=True), patch.object(report.subprocess, "run") as run:
                with self.assertRaises(ValueError):
                    report.exercise(client, wrong, {})
                run.assert_not_called()

    def test_opposite_track_active_host_or_tab_requires_review(self):
        for client, host, tab in (("era", "AuctionHouseFrame", "AuctionHouseFrame.BuyTab"),
                                  ("forever", "AuctionFrame", "AuctionFrameTab1")):
            additions = (row(host, kind="panel", load="lod"),
                         row(tab, kind="tab", parent=host, load="lod"))
            for candidate in additions:
                rows = stock_rows(client) + [candidate]
                with self.subTest(client=client, unexpected=candidate["name"]), patch.object(report.subprocess, "run") as run:
                    with self.assertRaises(ValueError):
                        report.exercise(client, rows, {})
                    run.assert_not_called()

    def test_wrong_load_projection_requires_review(self):
        for client in ("era", "forever"):
            for name, load in (("MacroFrame", "startup"), ("MailFrameTab1", "lod")):
                rows = [{**candidate, "load": load} if candidate["name"] == name else candidate
                        for candidate in stock_rows(client)]
                with self.subTest(client=client, name=name), patch.object(report.subprocess, "run") as run:
                    with self.assertRaises(ValueError):
                        report.exercise(client, rows, {})
                    run.assert_not_called()

    def test_exercise_runs_all_scoped_client_proofs(self):
        cases = {"pinned stock macro", "pinned auction host", "pinned trainer",
                 "pinned stock color picker", "pinned mail", "pinned merchant"}
        for client in ("era", "forever"):
            with self.subTest(client=client), patch.object(report.subprocess, "run") as run:
                report.exercise(client, stock_rows(client), {})
                checked = {call.args[0][-1] for call in run.call_args_list}
                expected = {client + " " + case for case in cases}
                if client == "forever":
                    expected.add("Forever profession entry points open the selected skill and customer panel")
                self.assertEqual(checked, expected)
                self.assertEqual(run.call_count, len(expected))
                self.assertTrue(all(call.kwargs["check"] for call in run.call_args_list))

    def test_failed_real_panel_proof_propagates_and_requires_check(self):
        for client in ("era", "forever"):
            with self.subTest(client=client), patch.object(report.subprocess, "run") as run:
                run.side_effect = subprocess.CalledProcessError(1, ["luajit"])
                with self.assertRaises(subprocess.CalledProcessError):
                    report.exercise(client, stock_rows(client), {})
                self.assertTrue(run.call_args.kwargs["check"])
                self.assertTrue(run.call_args.args[0][-1].startswith(client + " "))

    def test_failed_collection_leaves_reviewed_report(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "report.html"
            md_path = Path(temp) / "report.md"
            path.write_text("prior review")
            md_path.write_text("prior summary")
            with patch.object(report, "REPORT", path), patch.object(report, "SUMMARY", md_path), patch.object(
                    report, "collect", side_effect=subprocess.CalledProcessError(1, ["luajit"])):
                with self.assertRaises(subprocess.CalledProcessError):
                    report.verify({"era": "pin"}, write=True)
            self.assertEqual(path.read_text(), "prior review")
            self.assertEqual(md_path.read_text(), "prior summary")

    def test_markdown_summary_matches_reviewed_html_report(self):
        parsed = report.load_report(report.REPORT.read_text(encoding="utf-8"))
        self.assertEqual(report.SUMMARY.read_text(encoding="utf-8"), report.render_markdown(parsed))
        self.assertIn("AuctionFrame", report.SUMMARY.read_text(encoding="utf-8"))
        self.assertIn("AuctionHouseFrame", report.SUMMARY.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
