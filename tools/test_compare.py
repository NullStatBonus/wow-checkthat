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

class Compare(unittest.TestCase):
    def setUp(self):
        self.plan = yaml.safe_load(gen.PLAN.read_text(encoding="utf-8"))
        self.steps = [st for s in self.plan["sections"] for st in s["steps"]]
        self.want = {st["id"]: st["assertions"][0]["value"] for st in self.steps}

    def test_every_check_is_a_step_and_a_prediction(self):
        self.assertEqual([st["id"] for st in self.steps], [i for i, _ in gen.checks()])
        self.assertGreaterEqual(len(self.steps), 100)
        # The files say the same: the expectation of the plan is the answer that the offline test checks.
        self.assertEqual(gen.TEST.read_text(encoding="utf-8"), gen.test_text(self.want))
        self.assertEqual(gen.PLAN.read_text(encoding="utf-8"), gen.plan_text(self.want))

    def test_a_different_answer_fails_the_step(self):
        for st in self.steps:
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

    @unittest.skipUnless(os.environ.get("CT_UI_SOURCE_FOREVER"), "needs Blizzard's code for Forever")
    def test_the_simulator_still_gives_these_answers(self):
        self.assertEqual(gen.answers(), self.want)

    def test_forever_only(self):
        # Collection on Classic Era is passive, and these checks call the game.
        self.assertEqual([p.name for p in gen.ADDON.glob("*.toc")], ["CTCompare_Camelot.toc"])
        self.assertTrue(all(st["clients"] == ["forever"] for st in self.steps))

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
