import os, subprocess, sys, tempfile, textwrap, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import run_py_tests as runner


def run_in(files, *args):
    """Run the shard runner over a folder that holds these test files; (exit code, output)."""
    with tempfile.TemporaryDirectory() as d:
        for name, body in files.items():
            with open(os.path.join(d, name), "w") as fh:
                fh.write(textwrap.dedent(body))
        env = dict(os.environ, CT_PY_TEST_DIR=d, PYTHONDONTWRITEBYTECODE="1")
        p = subprocess.run([sys.executable, os.path.join(HERE, "run_py_tests.py"), "-j", "2"] + list(args), env=env, capture_output=True, text=True)
        return p.returncode, p.stdout + p.stderr


PASSING = "import unittest\nclass A(unittest.TestCase):\n    def test_a(self): pass\n    def test_b(self): pass\n"
FAILING = "import unittest\nclass B(unittest.TestCase):\n    def test_c(self): self.assertEqual(1, 2)\n"
RUNS_LUAJIT = ("import subprocess, unittest\nclass C(unittest.TestCase):\n"
               "    def test_d(self): subprocess.run(['luajit', '-v'])\n    def test_e(self): pass\n")


class ShardRunner(unittest.TestCase):
    def test_classes_are_dealt_to_the_lightest_shard_longest_first(self):
        weights = {"a": 5, "b": 4, "c": 3, "d": 3, "e": 1}
        shards = runner.deal(list(weights), weights.get, 2)
        self.assertEqual(sorted(sorted(s) for s in shards), [["a", "d"], ["b", "c", "e"]])
        self.assertEqual(sorted(c for s in shards for c in s), sorted(weights), "every class runs once")
        self.assertEqual(runner.deal(["a"], weights.get, 4), [["a"]], "no empty shard")

    def test_a_failing_test_makes_the_run_fail_and_its_output_is_printed(self):
        code, out = run_in({"test_one.py": PASSING, "test_two.py": FAILING})
        self.assertEqual(code, 1, out)
        self.assertIn("FAILED (failures=1)", out)
        self.assertIn("Ran 3 tests", out)
        self.assertIn("AssertionError: 1 != 2", out)

    def test_every_test_runs_once_and_a_passing_run_exits_0(self):
        code, out = run_in({"test_one.py": PASSING})
        self.assertEqual(code, 0, out)
        self.assertIn("Ran 2 tests", out)
        self.assertIn("OK", out)

    def test_fast_skips_a_test_that_starts_luajit_and_keeps_the_rest(self):
        code, out = run_in({"test_slow.py": RUNS_LUAJIT}, "--fast")
        self.assertEqual(code, 0, out)
        self.assertIn("Ran 2 tests", out)
        self.assertIn("OK (skipped=1)", out)

    def test_a_test_id_runs_that_test_only(self):
        code, out = run_in({"test_one.py": PASSING}, "test_one.A.test_a")
        self.assertEqual(code, 0, out)
        self.assertIn("Ran 1 tests", out)
        code, out = run_in({"test_one.py": PASSING}, "test_one.Nope")
        self.assertEqual(code, 1, out)


if __name__ == "__main__":
    unittest.main()
