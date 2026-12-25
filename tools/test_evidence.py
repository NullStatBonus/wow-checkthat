"""Offline tests of the evidence list (#1131): what counts as verified, how a new build takes credit away, and that the list is complete."""
import contextlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import tempfile
import unittest
from unittest.mock import patch

import evidence

NEW, OLD = "1.0.0.2", "1.0.0.1"
USAGE = {"api": {"Echo": [5], "Busy": [3], "Rare": [1], "Stock": [4]}, "cApi": {}, "widgetMethods": {"SetWidth": [9]}, "tableCalls": {},
         "events": {"MAIL_SHOW": [4]}, "frames": {"MailFrame": [6], "SendMailButton": [2]},
         "hooks": {"OnlyHooked": [2], "Echo": [2], "C_X.Hooked": [3], "Util.Hooked": [2]}}
WINDOW = ('{"addon":"Blizzard_MailFrame","name":"MailFrame","client":"era","status":"Stock host","controls":["SendMailButton"],'
          '"aliases":[]},')


def fixture(root, build, readings, match):
    """A small repository: one client on build, with its readings {name: {argument: (build, value)}} and its compared answers."""
    def put(path, data):
        path = root / path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(data if isinstance(data, str) else json.dumps(data), encoding="utf-8")
    for client in ("era", "forever"):
        put(f"tools/clients/{client}.json", {"build": build})
        put(f"tools/recordings/{client}.json", {"build": OLD, "calls": {}})
        put(f"tests/fixtures/CTProbe/{client}-inventory.json", {"build": NEW, "match": match})
    both = lambda value: {"clients": {"era": value, "forever": value}}
    put("tools/clients/usage.json", {"usage": {"era": USAGE, "forever": USAGE}})
    put("tools/clients/measured-values.json", both({"functions": {name: {arg: {"build": b, "v": {"1": v}} for arg, (b, v) in rows.items()}
                                                                 for name, rows in readings.items()}}))
    put("tools/clients/measured-shapes.json", both({}))
    put("tools/clients/measured-gaps.json", both({"gaps": {}}))
    put("tools/clients/situations.json", {"situations": {"mail": "Open the mailbox."}, "rules": [["mail", "Mail"]]})
    put("tools/ctprobe/CTProbe/ProbeLists.lua", "local VALUE_NAMES = [[\nEcho\n]]\n")
    put("docs/stock-windows.html", WINDOW + "\n")


WHO = {("api", "Echo"): ("ours", []), ("api", "Busy"): ("ours", []), ("api", "Stock"): ("blizzard", ["Echo"]),
       ("api", "OnlyHooked"): ("nothing", []), ("cApi", "C_X.Hooked"): ("absent", []), ("tableMethods", "Util.Hooked"): ("lua", []),
       ("widgetMethods", "SetWidth"): ("ours", [])}


class Evidence(unittest.TestCase):
    def rows(self, build=NEW, readings=None, match=None, who=WHO):
        with tempfile.TemporaryDirectory() as tmp:
            fixture(Path(tmp), build, readings or {}, match or {})
            with patch.object(evidence, "ROOT", Path(tmp)):
                return {row[2]: dict(zip(evidence.COLUMNS, row)) for row in evidence.build_rows("era", who)}

    def test_every_used_name_has_a_row(self):
        rows = self.rows()
        self.assertEqual(set(rows), {"Echo", "Busy", "Stock", "OnlyHooked", "C_X.Hooked", "Util.Hooked", "SetWidth", "MAIL_SHOW", "MailFrame",
                                     "SendMailButton"})
        self.assertEqual({rows[n]["kind"] for n in ("OnlyHooked", "C_X.Hooked", "Util.Hooked")}, {"api", "cApi", "tableMethods"})
        self.assertEqual([rows[n]["situation"] for n in ("MAIL_SHOW", "MailFrame", "Echo")], ["mail", "mail", "probe"])
        self.assertEqual([rows[n]["read"] for n in ("Echo", "Busy", "SetWidth", "MAIL_SHOW")], ["alone", "player", "alone", "player"])
        self.assertEqual(rows["SendMailButton"]["rests"], "in MailFrame")
        self.assertEqual([rows[n]["state"] for n in ("MailFrame", "SendMailButton")], ["blizzard-open", "none"])

    def test_a_name_without_an_answer_fails(self):
        with self.assertRaisesRegex(ValueError, "Busy has no row"):
            self.rows(who={k: v for k, v in WHO.items() if k[1] != "Busy"})

    def test_only_a_full_compared_reading_of_this_build_counts(self):
        def state(match=None, **readings):
            return self.rows(readings={"Echo": readings}, match=match)["Echo"]["state"]
        self.assertEqual(state(), "none")
        self.assertEqual(state(a=(OLD, 5)), "old")
        self.assertEqual(state(a=(NEW, 0), b=(OLD, 5)), "idle")
        self.assertEqual(state(a=(NEW, 5)), "read")
        self.assertEqual(state(match={"Echo": {"v": {"1": 0}}}, a=(NEW, 0)), "idle")
        self.assertEqual(state(match={"Echo": {"v": {"1": 5}}}, a=(NEW, 5)), "match")

    def test_blizzards_code_counts_only_on_verified_answers(self):
        self.assertEqual(self.rows()["Stock"]["state"], "blizzard-open")
        self.assertEqual(self.rows()["Stock"]["rests"], "Echo")
        verified = self.rows(match={"Echo": {"v": {"1": 5}}})["Stock"]
        self.assertEqual((verified["state"], verified["rests"]), ("blizzard", ""))
        alone = {**WHO, ("api", "Stock"): ("blizzard", [])}
        self.assertEqual(self.rows(who=alone)["Stock"]["state"], "blizzard")

    def test_a_new_build_takes_credit_only_from_old_readings(self):
        readings = {"Echo": {"a": (OLD, 5)}, "Busy": {"a": (NEW, 5)}}
        rows = self.rows(readings=readings)
        self.assertEqual([rows[n]["state"] for n in ("Echo", "Busy")], ["old", "read"])
        moved = self.rows(build="1.0.0.3", readings=readings, match={"Busy": {"v": {"1": 5}}})
        self.assertEqual({moved[n]["state"] for n in ("Echo", "Busy")}, {"old"})
        self.assertEqual(moved["Busy"]["builds"], NEW)

    def test_empty_answers(self):
        for value in (None, False, 0, "", [], {}, {"1": 0, "2": False}, {"isNil": True}, {"n": 0, "v": {}}):
            self.assertTrue(evidence.empty(value), value)
        for value in (True, 1, "x", [0], {"1": 0, "2": "x"}):
            self.assertFalse(evidence.empty(value), value)

    def test_situations_have_rules_that_compile(self):
        data = evidence.load("tools/clients/situations.json")
        for place, pattern in data["rules"]:
            self.assertIn(place, data["situations"])
            re.compile(pattern)
        rules = [(place, re.compile(pattern)) for place, pattern in data["rules"]]
        for kind, name, place in (("events", "MAIL_SHOW", "mail"), ("events", "AUCTION_HOUSE_SHOW", "auction"), ("events", "PARTY_KILL", "combat"),
                                  ("events", "ACTIVE_TALENT_GROUP_CHANGED", "talents"), ("events", "CHAT_MSG_RAID", "chat"),
                                  ("api", "GetInventoryItemTexture", "character"), ("api", "UnitHealth", "combat"),
                                  ("frames", "ColorPickerFrame", "windows"), ("api", "CreateFrame", "probe")):
            self.assertEqual(evidence.situation(rules, kind, name), place, name)

    def test_the_committed_list_is_current(self):
        with contextlib.redirect_stdout(io.StringIO()):
            rows = evidence.verify(source=False)
        self.assertEqual({row[5] for row in rows} - set(evidence.STATES), set())
        with tempfile.TemporaryDirectory() as tmp:
            stale = Path(tmp) / "evidence.tsv"
            stale.write_text(evidence.render([(*rows[0][:5], "match", *rows[0][6:]), *rows[1:]]), encoding="utf-8")
            with patch.object(evidence, "LIST", stale), self.assertRaisesRegex(ValueError, "out of date: 1 rows"):
                evidence.verify(source=False)

    @unittest.skipUnless(shutil.which("luajit") and os.environ.get("CT_UI_SOURCE_ERA"), "needs luajit and Blizzard's UI source")
    def test_live_walk_names_what_blizzards_code_rests_on(self):
        names = [("api", "ToggleAllBags"), ("tableMethods", "AuraUtil.FindAura"), ("api", "floor"), ("api", "UnitHealth")]
        got = evidence.answers("era", names)
        self.assertEqual(got["tableMethods", "AuraUtil.FindAura"], ("blizzard", ["C_UnitAuras.GetAuraDataByIndex"]))
        self.assertIn("C_Container.GetContainerItemInfo", got["api", "ToggleAllBags"][1])
        self.assertEqual([got["api", n][0] for n in ("floor", "UnitHealth")], ["lua", "ours"])


if __name__ == "__main__":
    unittest.main()
