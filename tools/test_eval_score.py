import glob
import importlib.util
import os
import tempfile
import unittest
import yaml

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SCORE_PATH = os.path.join(ROOT, "evals", "ct-test-plan", "score.py")
spec = importlib.util.spec_from_file_location("ct_eval_score", SCORE_PATH)
score = importlib.util.module_from_spec(spec)
spec.loader.exec_module(score)


class EvalScoreTests(unittest.TestCase):
    def test_bundled_skill_examples_pass_scorer(self):
        plans = sorted(glob.glob(os.path.join(ROOT, "skills", "ct-test-plan", "*.yaml")))
        self.assertTrue(plans)
        for p in plans:
            res = score.score_plan(p, run_replay=True)
            self.assertTrue(res["pass"], res)
            self.assertEqual(res["errors"], [], p)
            self.assertEqual(res["warnings"], [], p)
            self.assertLessEqual(res["max_sentence_words"], 25, p)
        ex = score.score_plan(os.path.join(ROOT, "skills", "ct-test-plan", "example.yaml"), run_replay=False)
        self.assertGreaterEqual(ex["auto_ratio"], 0.75)
        self.assertGreaterEqual(ex["checklist_steps"], 1)
        self.assertTrue(ex["has_offline"])

    def test_sloppy_plan_fails_with_quality_metrics(self):
        sloppy = {
            "ct": 1,
            "kind": "plan",
            "purpose": "feature",
            "addon": "SampleAddon",
            "title": "Sloppy plan",
            "commands": ["/sample"],
            "logs": {"debug": {"global": "SampleAddonDB", "path": "log.entries", "format": "entries"}},
            "sections": [{
                "id": "s1",
                "title": "Checks",
                "steps": [{
                    "id": "sa.1",
                    "title": "Do everything",
                    "action": {
                        "kind": "manual",
                        "text": "Open your bags and move an item to another slot. Then press Run to trigger the alert right away.",
                        "commands": ["/sample alert"],
                    },
                    "expect": "An alert appears on screen and stays visible for several seconds while everything keeps working smoothly without any problem at all in the whole user interface right now.",
                    "verify": ["player", "assertions"],
                    "assertions": [{"kind": "log", "source": "debug", "contains": "[sample] alert shown"}],
                }],
            }],
        }
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "sloppy.yaml")
            with open(p, "w", encoding="utf-8") as f:
                yaml.safe_dump(sloppy, f)
            res = score.score_plan(p, run_replay=False)
        self.assertFalse(res["pass"])
        self.assertEqual(res["steps_auto"], 0)
        self.assertEqual(res["checklist_steps"], 0)
        self.assertGreater(res["max_sentence_words"], 25)
        self.assertGreaterEqual(len(res["quality_warnings"]), 3, res["quality_warnings"])

    def test_scenarios_and_fixtures_are_valid(self):
        with open(os.path.join(ROOT, "evals", "ct-test-plan", "scenarios.yaml"), encoding="utf-8") as f:
            data = yaml.safe_load(f)
        self.assertEqual(len(data["scenarios"]), 4)
        for sc in data["scenarios"]:
            self.assertTrue(os.path.isdir(os.path.join(ROOT, "evals", "ct-test-plan", sc["fixture_addon"])))


if __name__ == "__main__":
    unittest.main()
