"""Tests of the comparison between our models and the game's readings (#1132)."""
import json
from pathlib import Path
import shutil
import tempfile
import unittest

import compare_readings as cr

NEW, OLD = "1.0.0.2", "1.0.0.1"


def row(result, source="model", build=NEW, key="1"):
    return (key, build, result, "1: ours 2, game 1", source)


class Sort(unittest.TestCase):
    def test_only_a_full_agreement_counts(self):
        match, placeholder, differs = cr.sort({
            "Good": [row("same"), row("empty"), row("type")], "Idle": [row("empty")], "Hidden": [row("type")], "Bad": [row("same"), row("value")],
            "NoModel": [row("value", "default")], "Copied": [row("same")], "Old": [row("same", build=OLD), row("empty")]}, {"Copied"})
        self.assertEqual(match, {OLD: ["Old"], NEW: ["Good"]})
        self.assertEqual(placeholder, ["NoModel"])
        self.assertEqual(list(differs), ["Bad"])

    def test_every_difference_needs_one_true_reason(self):
        found = "\n".join(cr.problems("era", {"A": "why", "B": "why"}, {"B": "moment: clock", "C": "moment: clock", "D": "because", "E": "moment", "F": "model: wrong", "G": "model: see #1"},
                                      {"moment": "", "model": ""}))
        self.assertIn("era A: our model differs", found)
        self.assertNotIn("era B", found)
        self.assertIn("era C: the reason is no longer needed", found)
        self.assertIn("era D: start the reason", found)
        self.assertIn("era E: start the reason", found)
        self.assertIn("era F: name the issue", found)
        self.assertNotIn("era G: name", found)

    def test_the_list_holds_no_credit_for_a_difference(self):
        data = json.loads(cr.LIST.read_text(encoding="utf-8"))
        for client in cr.CLIENTS:
            mine = data["clients"][client]
            names = {name for group in mine["match"].values() for name in group}
            self.assertFalse(names & (set(mine["differs"]) | set(mine["placeholder"])))


@unittest.skipUnless(shutil.which("luajit"), "luajit needed")
class Compare(unittest.TestCase):
    def test_the_list_is_current(self):
        cr.verify()

    def test_a_planted_wrong_answer_fails(self):
        path = cr.ROOT / "tools/clients/measured-values.json"
        data = json.loads(path.read_text(encoding="utf-8"))
        functions = data["clients"]["era"]["functions"]
        planted = {"UnitExists": ("player", "1", False), "GetClassInfo": ("2", "3", 9), "C_Spell.GetSpellName": ("0", None, None),
                   "GetPlayerInfoByGUID": ("guid:player", "3", {"redacted": True, "len": 99})}
        for name, (key, index, value) in planted.items():
            if index:
                functions[name][key]["v"][index] = value
            else:
                functions[name][key]["n"] = 1  # one nil instead of nothing
        kept = {name: functions[name] for name in (*planted, "UnitIsConnected", "C_Container.GetContainerItemQuestInfo")}
        data["clients"]["era"]["functions"] = kept
        with tempfile.TemporaryDirectory() as tmp:
            changed = Path(tmp) / "readings.json"
            changed.write_text(json.dumps(data), encoding="utf-8")
            match, _, differs = cr.sort(*cr.run("era", changed))
        self.assertEqual(set(differs), set(planted))
        self.assertEqual(sum(match.values(), []), ["UnitIsConnected"])  # a table of false values earns nothing

    def test_a_stopped_comparison_is_an_error(self):
        with self.assertRaisesRegex(ValueError, "did not finish"):
            cr.run("era", "no such file")


if __name__ == "__main__":
    unittest.main()
