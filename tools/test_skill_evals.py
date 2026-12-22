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
        self.assertIn("True", log)

    def test_bad_input_exits_2(self):
        for argv in (["ct-write-tests/nope", "--", "x"], ["ct-write-tests/kill-counter"],
                     ["ct-write-tests/kill-counter", "--workdir", str(ROOT / "build" / "w"), "--", "x"]):
            self.assertEqual(self.run_main(*argv)[0], 2, argv)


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
