"""Tests for tools/ctprobe/gen_compare.py and the files it wrote (#1108)."""
import importlib.util
import os
from pathlib import Path
import re
import sys
import unittest

import yaml

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("gen_compare", ROOT / "tools/ctprobe/gen_compare.py")
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)

def plan_path(client):
    return ROOT / ("plans/compare-%s.yaml" % client)

def steps_of(client):
    return [st for s in yaml.safe_load(plan_path(client).read_text(encoding="utf-8"))["sections"] for st in s["steps"]]

def want_of(client):
    return {st["id"]: st["assertions"][0]["value"] for st in steps_of(client)}

class Compare(unittest.TestCase):
    def setUp(self):
        self.steps = steps_of("forever")
        self.want = want_of("forever")

    def test_every_check_is_a_step_and_a_prediction(self):
        self.assertEqual([st["id"] for st in self.steps], [i for i, _ in gen.checks()])
        want = {client: want_of(client) for client in gen.CLIENTS}
        for client in gen.CLIENTS:
            self.assertEqual(list(want[client]), [i for i, _ in gen.checks_of(client)])
            self.assertGreaterEqual(len(want[client]), 100)
            self.assertTrue(all(st["clients"] == [client] for st in steps_of(client)))
            self.assertEqual(plan_path(client).read_text(encoding="utf-8"), gen.plan_text(client, want[client]))
        # The files say the same: the expectation of the plan is the answer that the offline test checks.
        self.assertEqual(gen.TEST.read_text(encoding="utf-8"), gen.test_text(want))

    def test_a_different_answer_fails_the_step(self):
        for st in self.steps + steps_of("era"):
            a = st["assertions"][0]
            # A missing log line would be unverified, and ct drift would leave the step out. A fact with another value is a fail.
            self.assertEqual((a["kind"], a["op"], a["key"], st["auto"]), ("fact", "eq", st["id"], True))
            self.assertRegex(a["value"], r"^\(.*\)$")

    def test_known_answers(self):
        # Written by hand, so a new --write cannot bless a wrong answer that was fixed once (#1108).
        for i, answer in {"item.type": "(Trade Goods Cloth)", "scroll.range": "(140 0 50 true)", "button.disabled": "(1 false DISABLED)",
                          "event.register": "(true false true false false nil)", "layout.nosize": "(0 0 false)", "slider.step": "(10 6 2 VERTICAL)",
                          "edit.number": "(12 0 42)", "text.number": "(12.5 string 3 of x)", "timer.ticker": "(3 false)", "timer.zero": "(code,frame,timer,frame)",
                          "item.object": "(Wool Cloth,1,again,full)", "unit.wrong": "(false nil nil)", "tip.clear": "(0)",
                          "item.letter": "(A Dusty Unsent Letter This dusty letter from long ago was never sent.)"}.items():
            self.assertEqual(self.want[i], answer)

    def test_the_simulator_still_gives_these_answers(self):
        for client in gen.CLIENTS:
            with self.subTest(client):
                if not os.environ.get("CT_UI_SOURCE_" + client.upper()):
                    self.skipTest("needs Blizzard's code for " + client)
                self.assertEqual(gen.answers(client), want_of(client))

    def test_era_leaves_out_the_calls_for_entries_that_do_not_exist(self):
        # Classic Era has crashed on a wrong number, and pcall does not catch that (docs/contracts.md, Client crash evidence).
        left = set(want_of("forever")) - set(want_of("era"))
        self.assertEqual(left, {"item.missing", "spell.name", "bag.size", "map.info"})
        code = (gen.ADDON / "Checks.lua").read_text(encoding="utf-8")
        blocks = re.split(r"(?m)^(?=(?:check|later)\(|function ns\.notes)", code)
        for block in blocks:
            if re.search(r"\b9{5,}\b", block):
                name = re.match(r'(?:check|later)\("([^"]+)"', block)
                self.assertTrue(block.startswith("function ns.notes") or name and name.group(1) in left, block[:80])
        self.assertIn("if ns.notes and not ERA then", (gen.ADDON / "Core.lua").read_text(encoding="utf-8"))

    def test_both_tocs_agree(self):
        texts = [re.sub(r"(?m)^## Interface: .*$", "", (gen.ADDON / ("CTCompare_%s.toc" % c)).read_text(encoding="utf-8")) for c in ("Camelot", "Vanilla")]
        self.assertEqual(texts[0], texts[1])

    def test_no_protected_or_personal_calls(self):
        code = (gen.ADDON / "Checks.lua").read_text(encoding="utf-8")
        for name in ("CastSpell", "UseItem", "UseAction", "UseContainerItem", "PickupContainerItem", "BuyMerchantItem", "SendChatMessage", "GetRealmName",
                     "RunMacroText", "AcceptQuest", "DeleteCursorItem", "GetMoney", "UnitFullName", "SetCVar(", '"party', '"target', '"raid'):
            self.assertNotIn(name, code)
        self.assertIsNone(re.search(r'UnitName\("player"\)', code))
        # An index 0 where the game expects a real one can stop the client (docs/contracts.md, Client crash evidence).
        self.assertIsNone(re.search(r"GetQuestLog\w*\(0|GetCombatRatingBonus\(0", code))

if __name__ == "__main__":
    unittest.main()
