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
USAGE = {"api": {"Echo": [5], "Busy": [3], "Rare": [1], "Stock": [4], "Both": [1]}, "cApi": {}, "widgetMethods": {"SetWidth": [9]}, "tableCalls": {},
         "events": {"MAIL_SHOW": [4]}, "frames": {"MailFrame": [6], "SendMailButton": [2], "LostFrame": [2], "FoundFrame": [2]},
         "hooks": {"OnlyHooked": [2], "Both": [1], "RareHook": [1], "Echo": [2], "C_X.Hooked": [3], "Util.Hooked": [2]}}
WINDOW = ('{"addon":"Blizzard_MailFrame","name":"MailFrame","client":"era","status":"Stock host","controls":["SendMailButton"],'
          '"aliases":[]},\n'
          '{"addon":"Blizzard_Gone","name":"GoneFrame","client":"era","status":"Off track","controls":["SendMailButton","LostFrame","FoundFrame"],'
          '"aliases":[]},')


def fixture(root, build, readings, match, gaps, compared=None):
    """A small repository: one client on build, with its readings {name: {argument: (build, value)}}, compared answers and probe captures."""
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
    put("tools/clients/measured-gaps.json", both({"gaps": {gap: {"MAGE-Gnome-1": {"sourceBuild": NEW, "v": v}} for gap, v in gaps.items()}}))
    put("tests/fixtures/CTProbe/uncompared-getters.json", {"uncompared": ["*.SetWidth"]})
    put("tools/clients/compared-readings.json", both({"match": compared or {}}))
    put("tools/clients/situations.json", {"situations": {"mail": "Open the mailbox."}, "rules": [["mail", "Mail"]]})
    put("tools/ctprobe/CTProbe/ProbeLists.lua", "local VALUE_NAMES = [[\nEcho\n]]\n")
    put("docs/stock-windows.html", WINDOW + "\n")


WHO = {("api", "Echo"): ("ours", []), ("api", "Both"): ("ours", []), ("api", "Busy"): ("ours", []), ("api", "Stock"): ("blizzard", ["Echo"]),
       ("api", "OnlyHooked"): ("nothing", []), ("cApi", "C_X.Hooked"): ("absent", []), ("tableMethods", "Util.Hooked"): ("lua", []),
       ("widgetMethods", "SetWidth"): ("ours", [])}


class Evidence(unittest.TestCase):
    def rows(self, build=NEW, readings=None, match=None, who=WHO, gaps=None, compared=None):
        with tempfile.TemporaryDirectory() as tmp:
            fixture(Path(tmp), build, readings or {}, match or {}, gaps or {}, compared)
            with patch.object(evidence, "ROOT", Path(tmp)):
                return {row[2]: dict(zip(evidence.COLUMNS, row)) for row in evidence.build_rows("era", who)}

    def test_a_compared_model_counts_for_its_build_only(self):
        read = {"Echo": {"1": (NEW, 5)}, "Busy": {"1": (NEW, 5)}}
        rows = self.rows(readings=read, compared={NEW: ["Echo"], OLD: ["Busy"]})
        self.assertEqual((rows["Echo"]["state"], rows["Busy"]["state"]), ("match", "read"))

    def test_every_used_name_has_a_row(self):
        rows = self.rows()
        self.assertEqual(set(rows), {"Echo", "Busy", "Stock", "Both", "OnlyHooked", "C_X.Hooked", "Util.Hooked", "SetWidth", "MAIL_SHOW",
                                     "MailFrame", "SendMailButton", "LostFrame", "FoundFrame"})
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
        self.assertEqual(state(match={"Echo": [0]}, a=(NEW, 0)), "idle")
        self.assertEqual(state(match={"Echo": [False, 0]}, a=(NEW, 5)), "read")
        self.assertEqual(state(match={"Echo": ["string"]}), "read", "the inventory saved only the type")
        self.assertEqual(state(match={"Echo": [False, 5]}, a=(NEW, 5)), "match")

    def test_only_probe_entries_that_name_the_call_count(self):
        def state(name, **gaps):
            row = self.rows(gaps=gaps)[name]
            return row["state"], row["evidence"]
        self.assertEqual(state("Echo", W18={"box": {"Echo": "function"}}), ("none", ""))
        self.assertEqual(state("Echo", M15={"Echo(player)": {"n": 1, "v": [0]}}), ("idle", "M15"))
        self.assertEqual(state("Echo", M15={"Echo(player)": {"n": 1, "v": [7]}}), ("read", "M15"))
        fired = lambda count: {"events": {"MAIL_SHOW": {"count": count, "registered": True, "registerMs": 1}}}
        self.assertEqual(state("MAIL_SHOW", P9=fired(0)), ("none", ""))
        self.assertEqual(state("MAIL_SHOW", P9=fired(2)), ("read", "P9"))
        widget = lambda **row: {"types": {"Button": row}}
        self.assertEqual(state("Echo", W23=widget(getters={"Echo": 5})), ("none", ""), "a widget method is not the global function")
        self.assertEqual(state("SetWidth", W23=widget(getters={"SetWidth": 5})), ("read", "W23"), "the calibration test skips it")
        self.assertEqual(state("SetWidth", W23=widget(setters={"SetWidth": {"before": 0, "after": 5}})), ("match", "W23"))
        self.assertEqual(state("SetWidth", W23=widget(setters={"SetWidth": {"before": 0, "after": 0}})), ("idle", "W23"))

    def test_a_frame_is_absent_only_when_the_game_never_showed_it(self):
        rows = self.rows(gaps={"W13": {"frames": {"FoundFrame": {"type": "Frame"}}}})
        self.assertEqual([(rows[n]["state"], rows[n]["evidence"]) for n in ("LostFrame", "FoundFrame")], [("absent", ""), ("none", "W13")])
        self.assertEqual(rows["SendMailButton"]["rests"], "in MailFrame", "a window that the client uses wins")

    def test_blizzards_code_counts_only_on_verified_answers(self):
        self.assertEqual(self.rows()["Stock"]["state"], "blizzard-open")
        self.assertEqual(self.rows()["Stock"]["rests"], "Echo")
        verified = self.rows(match={"Echo": [5]})["Stock"]
        self.assertEqual((verified["state"], verified["rests"]), ("blizzard", "Echo"), "the list keeps a verified answer, so a new build can take it away")
        alone = {**WHO, ("api", "Stock"): ("blizzard", [])}
        self.assertEqual(self.rows(who=alone)["Stock"]["state"], "blizzard")

    def test_a_new_build_takes_credit_only_from_old_readings(self):
        readings = {"Echo": {"a": (OLD, 5)}, "Busy": {"a": (NEW, 5)}}
        rows = self.rows(readings=readings)
        self.assertEqual([rows[n]["state"] for n in ("Echo", "Busy")], ["old", "read"])
        moved = self.rows(build="1.0.0.3", readings=readings, match={"Busy": [5]})
        self.assertEqual({moved[n]["state"] for n in ("Echo", "Busy")}, {"old"})
        self.assertEqual(moved["Busy"]["builds"], NEW)

    def test_empty_answers(self):
        for value in (None, False, 0, "", [], {}, {"1": 0, "2": False}, {"isNil": True}, {"n": 2, "v": {}}, [0], [False, [0, ""]], ["nil", "false"]):
            self.assertTrue(evidence.empty(value), value)
        for value in (True, 1, "x", [0, 1], {"1": 0, "2": "x"}, {"n": 1, "v": [3]}):
            self.assertFalse(evidence.empty(value), value)

    def test_situations_have_rules_that_compile(self):
        data = evidence.load("tools/clients/situations.json")
        for place, pattern in data["rules"]:
            self.assertIn(place, data["situations"])
            re.compile(pattern)
        rules = [(place, re.compile(pattern)) for place, pattern in data["rules"]]
        for kind, name, place in (("events", "MAIL_SHOW", "mail"), ("events", "AUCTION_HOUSE_SHOW", "auction"), ("events", "PARTY_KILL", "combat"),
                                  ("events", "ACTIVE_TALENT_GROUP_CHANGED", "talents"), ("events", "CHAT_MSG_RAID", "chat"),
                                  ("api", "GetInventoryItemTexture", "character"), ("api", "GetTotemInfo", "spells"), ("api", "GetCursorPosition", "input"),
                                  ("events", "MAP_EXPLORATION_UPDATED", "map"), ("events", "UNIT_SPELLCAST_CHANNEL_START", "spells"),
                                  ("events", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "gossip"), ("events", "GUILDBANKFRAME_CLOSED", "guild"),
                                  ("cApi", "C_UnitAuras.GetAuraDataByAuraInstanceID", "auras"), ("api", "GameTooltip_SetTitle", "probe"), ("api", "UnitHealth", "combat"),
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
            stale.write_text(evidence.LIST.read_text(encoding="utf-8").replace("# Written by", "# Copied by", 1), encoding="utf-8")
            with patch.object(evidence, "LIST", stale), self.assertRaisesRegex(ValueError, "only the header"):
                evidence.verify(source=False)

    @unittest.skipUnless(shutil.which("luajit") and os.environ.get("CT_UI_SOURCE_ERA"), "needs luajit and Blizzard's UI source")
    def test_live_walk_names_what_blizzards_code_rests_on(self):
        names = [("api", name) for name in ("ToggleAllBags", "CompactUnitFrame_SetUnit", "GetValueOrCallFunction", "UIFrameFadeIn", "floor",
                                            "UnitHealth", "tCompare", "CommunitiesGuildFinderFrameFindAGuildButton_OnClick")] + [("tableMethods", "AuraUtil.FindAura")]
        got = evidence.answers("era", names)
        self.assertEqual(got["tableMethods", "AuraUtil.FindAura"], ("blizzard", ["?call", "C_UnitAuras.GetAuraDataByIndex"]))
        self.assertIn("C_Container.GetContainerItemInfo", got["api", "ToggleAllBags"][1])
        self.assertEqual(got["api", "GetValueOrCallFunction"], ("blizzard", ["?call"]), "a call through an argument blocks the credit")
        self.assertIn("tDeleteItem", got["api", "UIFrameFadeIn"][1], "our function that Blizzard's code holds as a local")
        self.assertIn("?ToggleGuildFinder", got["api", "CommunitiesGuildFinderFrameFindAGuildButton_OnClick"][1], "the client lacks this function")
        self.assertEqual([got["api", n] for n in ("floor", "UnitHealth", "tCompare")], [("lua", []), ("ours", []), ("blizzard", [])])
        self.assertEqual(evidence.answers("era", names), got, "a second process gives the same answer")


if __name__ == "__main__":
    unittest.main()
