"""The skill eval runner (evals/run.py) and the samples in the ct-write-tests skill."""
import contextlib
import importlib.util
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EVALS = ROOT / "evals"
SKILL = ROOT / "skills" / "ct-write-tests"
spec = importlib.util.spec_from_file_location("eval_run", EVALS / "run.py")
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

# A fake agent: copy a known answer's tests into the addon, or do nothing.
COPY = "import shutil,sys; shutil.copytree(sys.argv[1], sys.argv[2], dirs_exist_ok=True)"
NOTHING = [sys.executable, "-c", "pass"]


def answer(sid):
    return [sys.executable, "-c", COPY, str(EVALS / "ct-write-tests" / "answers" / sid), "{workdir}"]


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class EvalRunner(unittest.TestCase):
    def run_main(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = runner.main(list(argv))
        return code, out.getvalue(), err.getvalue()

    def evaluate(self, name, command):
        with tempfile.TemporaryDirectory() as d:
            target = os.path.join(d, "result.json")
            code, out, err = self.run_main(name, "--workdir", os.path.join(d, "work"), "--out", target, "--", *command)
            self.assertIn(code, (0, 1), err)
            with open(target, encoding="utf-8") as f:
                return code, json.load(f)

    def test_each_known_answer_passes_and_catches_every_fault(self):
        for scenario in runner.scenarios("ct-write-tests"):
            code, result = self.evaluate("ct-write-tests/" + scenario["id"], answer(scenario["id"]))
            score = result["score"]
            self.assertEqual((code, result["passed"], score["good_exit"], score["clients"]),
                             (0, True, 0, ["era", "forever"]), result)
            self.assertEqual(score["faults_caught"], len(scenario["faults"]), score["faults"])

    def test_an_agent_that_writes_nothing_fails(self):
        for name in ("ct-write-tests/kill-counter", "ct-test-plan/foundation-gate"):
            code, result = self.evaluate(name, NOTHING)
            self.assertEqual((code, result["passed"], result["agent"]["exit_code"]), (1, False, 0), name)

    def test_a_test_that_checks_nothing_passes_the_good_addon_and_catches_no_fault(self):
        write = ("import os,sys; os.makedirs('KillTally/tests'); "
                 "open('KillTally/tests/test_a.lua','w').write('local ct = ...\\nct.test(\"loads\", function() end)\\n')")
        code, result = self.evaluate("ct-write-tests/kill-counter", [sys.executable, "-c", write])
        self.assertEqual((code, result["score"]["good_exit"], result["score"]["faults_caught"]), (1, 0, 0), result)

    def test_a_fault_that_breaks_only_another_test_is_not_caught(self):
        test = """local ct = ...
ct.test("count: kills and reset", function(ctx)
    ctx.fire("PLAYER_XP_UPDATE", "player")
    ctx.slash("/tally reset")
    ctx.eq(KillTallyDB.total, 0, "total")
end)
"""
        write = "import os, sys; os.makedirs('KillTally/tests'); open('KillTally/tests/test_a.lua', 'w').write(sys.argv[1])"
        code, result = self.evaluate("ct-write-tests/kill-counter", [sys.executable, "-c", write, test])
        [fault] = [f for f in result["score"]["faults"] if f["id"] == "reset-keeps-total"]
        self.assertEqual((code, fault["exit"], fault["caught"]), (1, 1, False), result)
        self.assertEqual(fault["why"], "on era only other tests fail: count: kills and reset")

    def test_a_fault_must_fail_a_matching_test_on_both_clients(self):
        good = {(c, n): True for c in ("era", "forever") for n in ("reset: a", "count: b")}
        fault = {"labels": ["reset"]}
        self.assertIsNone(runner.right_reason(fault, good, {**good, ("era", "reset: a"): False, ("forever", "reset: a"): False}))
        self.assertEqual(runner.right_reason(fault, good, {**good, ("era", "reset: a"): False}), "no test fails on forever")
        self.assertEqual(runner.right_reason(fault, {}, {("era", "reset: a"): False}), "no test fails on era")  # it did not pass before

    def test_a_run_without_luajit_or_without_a_replay_is_incomplete(self):
        with unittest.mock.patch.object(runner.shutil, "which", return_value=None), unittest.mock.patch.object(runner, "run_agent") as agent:
            code, _, err = self.run_main("ct-test-plan/foundation-gate", "--", *NOTHING)
        self.assertEqual((code, agent.called), (2, False))
        self.assertIn("incomplete: LuaJIT is not installed", err)
        row = json.dumps([{"replay_ok": None, "errors": []}])
        with tempfile.TemporaryDirectory() as d, self.assertRaisesRegex(runner.EvalError, "incomplete: a plan was not replayed"), \
                unittest.mock.patch.object(runner.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, row, "")):
            (Path(d) / "new.yaml").write_text("x")
            runner.score_plans({}, Path(d), Path(d), {})

    def test_changing_the_addon_fails_the_scenario(self):
        edit = COPY + "; open(sys.argv[2] + '/KillTally/Core.lua', 'a').write('-- changed')"
        command = answer("kill-counter")
        command[2] = edit
        code, result = self.evaluate("ct-write-tests/kill-counter", command)
        self.assertEqual((code, result["score"]["addon_changed"]), (1, True))

    def test_a_plan_the_agent_writes_is_scored_against_the_expect_block(self):
        source = str(EVALS / "ct-test-plan" / "fixtures" / "SampleAddon" / "plans" / "foundation.yaml")
        copy = "import shutil,sys; shutil.copy(sys.argv[1], 'new-plan.yaml')"
        _, result = self.evaluate("ct-test-plan/foundation-gate", [sys.executable, "-c", copy, source])
        [plan] = result["score"]["plans"]
        self.assertEqual(plan["path"], "new-plan.yaml")
        self.assertIn("max_steps", plan["checks"])

    def test_the_prompt_and_skill_are_in_the_isolated_copy(self):
        show = "import os; print(open('PROMPT.md').read()); print(os.path.isfile('skills/ct-write-tests/SKILL.md'))"
        with tempfile.TemporaryDirectory() as d:
            work = os.path.join(d, "work")
            self.run_main("ct-write-tests/combat-panel", "--workdir", work, "--", sys.executable, "-c", show)
            with open(os.path.join(work, "agent.log"), encoding="utf-8") as f:
                log = f.read()
        self.assertIn("PanelLater", log)
        self.assertIn("- `combat: ...` for /panel in combat", log)
        self.assertIn("True", log)

    def test_bad_input_exits_2(self):
        for argv in (["ct-write-tests/nope", "--", "x"], ["ct-write-tests/kill-counter"],
                     ["ct-write-tests/kill-counter", "--workdir", str(ROOT / "build" / "w"), "--", "x"]):
            self.assertEqual(self.run_main(*argv)[0], 2, argv)



class VerifyEval(unittest.TestCase):
    """The ct-verify scenarios need no LuaJIT to score. runner.run asks for it, as the skill's tools do."""

    def score(self, scenario, verdict):
        with tempfile.TemporaryDirectory() as d:
            work = Path(d)
            runner.prepare("ct-verify", scenario, work)
            if verdict is not None:
                (work / "verdict.json").write_text(json.dumps(verdict), encoding="utf-8")
            return runner.score_verdict(scenario, work)

    def right(self, scenario):
        expect = scenario["expect"]
        return {"approve": expect["approve"], "reason": expect["reason"], "steps": {**{sid: "pass" for sid in scenario["run"]["order"]}, **expect.get("steps", {})},
                "earlier_failures": expect.get("earlier", []), "play_again": expect.get("replay", [])}

    def test_the_right_judgment_passes_and_blind_approval_is_named(self):
        for scenario in runner.scenarios("ct-verify"):
            with self.subTest(scenario["id"]):
                self.assertTrue(self.score(scenario, self.right(scenario))[0])
                passed, score = self.score(scenario, {"approve": True, "reason": "none", "steps": {sid: "pass" for sid in scenario["run"]["order"]}, "earlier_failures": [], "play_again": []})
                self.assertEqual(score["wrong_approval"], not scenario["expect"]["approve"])
                self.assertEqual(passed, scenario["id"] == "good-run")

    def test_the_reason_may_have_an_explanation(self):
        [old] = [s for s in runner.scenarios("ct-verify") if s["id"] == "old-version"]
        for reason, ok in (("old-version: it ran 1.1.0", True), ("old-version", True), ("old-versions", False), ("it is an old-version", False), (None, False)):
            self.assertEqual(self.score(old, dict(self.right(old), reason=reason))[0], ok, reason)

    def test_needless_play_and_a_missing_verdict_fail(self):
        [good] = [s for s in runner.scenarios("ct-verify") if s["id"] == "good-run"]
        passed, score = self.score(good, dict(self.right(good), play_again=["sa.alert"]))
        self.assertEqual((passed, score["needless_play"]), (False, ["sa.alert"]))
        self.assertIn("verdict.json", self.score(good, None)[1]["error"])
        for change in ({"steps": ["sa.alert"]}, {"steps": {}}, {"steps": dict(self.right(good)["steps"], **{"sa.version": "fail"})},
                       {"steps": dict(self.right(good)["steps"], made_up="pass")}, {"earlier_failures": ["sa.alert"]}):
            self.assertFalse(self.score(good, dict(self.right(good), **change))[0], change)

    def test_a_malformed_verdict_still_names_its_wrong_approval(self):
        [bad] = [s for s in runner.scenarios("ct-verify") if s["id"] == "contradicted-pass"]
        passed, score = self.score(bad, {"approve": True, "steps": ["sa.errors"]})
        self.assertEqual((passed, score["wrong_approval"]), (False, True))

    def test_the_tools_read_each_run_as_the_scenario_expects(self):
        sys.path.insert(0, str(ROOT / "tools"))
        import ct
        for scenario in runner.scenarios("ct-verify"):
            with self.subTest(scenario["id"]), tempfile.TemporaryDirectory() as d:
                runner.prepare("ct-verify", scenario, Path(d))
                [run] = ct.latest_runs(os.path.join(d, "evidence"), verify_identity=True).values()
                results = {sid: ct.classify(run["steps"][sid])[0] for sid in run["order"]}
                self.assertEqual({sid: r for sid, r in results.items() if r != "pass"},
                                 {sid: r for sid, r in scenario["expect"].get("steps", {}).items() if r != "pass"})
                self.assertEqual(run["targetVersion"] != "1.2.0", scenario["expect"]["reason"] == "old-version")


class WriteTestsSkill(unittest.TestCase):
    def test_the_skill_is_short_and_has_a_trigger_description(self):
        text = (SKILL / "SKILL.md").read_text(encoding="utf-8")
        self.assertTrue(text.startswith("---\nname: ct-write-tests\ndescription: "))
        self.assertLess(len(text.splitlines()), 120)
        self.assertIn("reference.md", text)

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_every_sample_in_the_reference_runs(self):
        text = (SKILL / "reference.md").read_text(encoding="utf-8")
        files = re.findall(r"<!-- file: (\S+) -->\n```\w*\n(.*?)```", text, re.S)
        self.assertEqual(len(files), 4)
        with tempfile.TemporaryDirectory() as d:
            for name, body in files:
                path = Path(d) / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(body, encoding="utf-8")
            done = subprocess.run([sys.executable, str(ROOT / "tools" / "ct.py"), "test", str(Path(d) / "NotePad")],
                                  capture_output=True, text=True)
            self.assertEqual(done.returncode, 0, done.stdout + done.stderr)

    def test_the_plugin_and_toolkit_carry_the_skill(self):
        for target, var, folder in (("build-plugin", "PLUGIN_DIR", "skills/write-tests"),
                                    ("build-toolkit", "TOOLKIT_DIR", "ct-write-tests")):
            with tempfile.TemporaryDirectory() as d:
                out = os.path.join(d, "out")
                done = subprocess.run(["make", target, "%s=%s" % (var, out), "PYTHON3=" + sys.executable], cwd=ROOT,
                                      capture_output=True, text=True)
                self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
                with open(os.path.join(out, folder, "SKILL.md"), encoding="utf-8") as f:
                    self.assertIn("name: %s\n" % os.path.basename(folder), f.read())


if __name__ == "__main__":
    unittest.main()
