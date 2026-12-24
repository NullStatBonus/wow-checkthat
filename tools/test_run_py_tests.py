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
BROKEN_IMPORT = "import unittest\nimport no_such_module_xyz\nclass D(unittest.TestCase):\n    def test_f(self): pass\n"
UNEXPECTED = "import unittest\nclass E(unittest.TestCase):\n    @unittest.expectedFailure\n    def test_g(self): pass\n"
EXITS_LATE = ("import atexit, os, unittest\n"
              "class F(unittest.TestCase):\n    def test_h(self): atexit.register(lambda: os._exit(3))\n")
HIDDEN_SLOW = ("import os, subprocess, sys, unittest\nclass G(unittest.TestCase):\n"
               "    def test_shell(self): self.assertEqual(subprocess.run('cd . && luajit -v', shell=True).returncode, 0)\n"
               "    def test_caught(self):\n"
               "        try: subprocess.run(['luajit', '-v'])\n"
               "        except Exception: pass\n"
               "    def test_child(self):\n"
               "        r = subprocess.run([sys.executable, '-c', 'import subprocess; raise SystemExit(subprocess.run([\"make\", \"-v\"]).returncode)'])\n"
               "        self.assertEqual(r.returncode, 0)\n"
               "    def test_plain(self): pass\n")
RUNS_LUAJIT = ("import subprocess, unittest\nclass C(unittest.TestCase):\n"
               "    def test_d(self): subprocess.run(['luajit', '-v'])\n    def test_e(self): pass\n")


class ShardRunner(unittest.TestCase):
    def test_skip_identifies_case_and_reason(self):
        code, out = run_in({"test_one.py": PASSING.replace("pass", "self.skipTest('requires LuaJIT')", 1)})
        self.assertEqual(code, 0, out)
        self.assertIn("test_one.A.test_a", out)
        self.assertIn("requires LuaJIT", out)
        self.assertIn("OK (skipped=1)", out)

    @unittest.skipUnless(os.name == "posix", "CI runs make on Linux")
    def test_ci_python_rejects_stale_missing_and_empty_lua_inputs(self):
        from pathlib import Path
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "build").mkdir()
            producer = root / "luajit"
            producer.write_text("""#!/bin/sh
case "$1" in
  *export_schema.lua) file=export-runs ;;
  *hits.lua) file=hits-run ;;
  *ctprobe_gaps.lua) file=ctprobe-gaps-run ;;
  *) exit 1 ;;
esac
if [ "$file" = "$OMIT" ]; then exit 0; fi
if [ "$file" = "$EMPTY" ]; then touch "build/$file.json"; else echo ok > "build/$file.json"; fi
""")
            producer.chmod(0o755)
            env = dict(os.environ, PATH=d + os.pathsep + os.environ["PATH"])
            command = ["make", "-f", os.path.join(HERE, "../Makefile"), "ci-python", "BUILT_PLANS=", "SHARD=1/2", "PY=echo"]
            for missing in ("export-runs", "hits-run", "ctprobe-gaps-run"):
                with self.subTest(missing=missing):
                    file = root / "build" / (missing + ".json")
                    file.write_text("stale")
                    bad = subprocess.run(command, cwd=d, env=dict(env, OMIT=missing), capture_output=True, text=True)
                    self.assertNotEqual(bad.returncode, 0)
                    self.assertNotIn("run_py_tests.py", bad.stdout)
            empty = subprocess.run(command, cwd=d, env=dict(env, EMPTY="hits-run"), capture_output=True)
            self.assertNotEqual(empty.returncode, 0)
            good = subprocess.run(command, cwd=d, env=env, capture_output=True, text=True)
            self.assertEqual(good.returncode, 0, good.stderr)
            self.assertIn("run_py_tests.py --shard 1/2", good.stdout)

    def test_ci_partitions_are_disjoint_complete_and_reject_empty_shards(self):
        source = PASSING.replace("class A(unittest.TestCase):", "class A(unittest.TestCase):\n    parallel_methods = True")
        with tempfile.TemporaryDirectory() as d:
            source = source.replace("pass", f"open({d!r} + '/' + self.id(), 'x').close()")
            for part in (1, 2):
                code, out = run_in({"test_one.py": source}, "--shard", f"{part}/2", "-j", str(part))
                self.assertEqual(code, 0, out)
                self.assertIn("Ran 1 tests", out)
            self.assertEqual(sorted(os.listdir(d)), ["test_one.A.test_a", "test_one.A.test_b"])
        for invalid in ("3/3", "0/1", "bogus", "2/1"):
            self.assertNotEqual(run_in({"test_one.py": PASSING}, "--shard", invalid)[0], 0)

    def test_missing_worker_test_fails_even_on_exit_zero(self):
        source = PASSING + "\nif __name__ == 'test_one':\n    import sys\n    if '--worker' in sys.argv: del A.test_b\n"
        code, out = run_in({"test_one.py": source})
        self.assertNotEqual(code, 0, out)
        self.assertIn("test_one.A.test_b", out)

    def test_gate_module_restores_the_worker_after_selecting_git(self):
        import test_gates
        from unittest import mock
        with mock.patch.object(test_gates, "selected_git_path", return_value="/selected/git"), \
                mock.patch.object(subprocess, "run") as run:
            test_gates.setUpModule()
            try:
                subprocess.run(["git", "status"])
                run.assert_called_once_with(["/selected/git", "status"])
                subprocess.run(["other", "git"])
                run.assert_called_with(["other", "git"])
            finally:
                test_gates.tearDownModule()
            self.assertIs(subprocess.run, run)

    def test_classes_are_dealt_to_the_lightest_shard_longest_first(self):
        weights = {"a": 5, "b": 4, "c": 3, "d": 3, "e": 1}
        shards = runner.deal(list(weights), weights.get, 2)
        self.assertEqual(sorted(sorted(s) for s in shards), [["a", "d"], ["b", "c", "e"]])
        self.assertEqual(sorted(c for s in shards for c in s), sorted(weights), "every class runs once")
        self.assertEqual(runner.deal(["a"], weights.get, 4), [["a"]], "no empty shard")

    def test_only_independent_classes_split_and_selected_ids_still_run_once(self):
        independent = PASSING.replace("class A(unittest.TestCase):", "class A(unittest.TestCase):\n    parallel_methods = True")
        for source, count in ((PASSING, 1), (independent, 2)):
            code, out = run_in({"test_one.py": source}, "--list")
            self.assertEqual(code, 0, out)
            self.assertEqual(out.count("shard "), count, out)
        for args, count in (([], 2), (["test_one.A"], 2), (["test_one.A.test_b"], 1)):
            code, out = run_in({"test_one.py": independent}, *args)
            self.assertEqual(code, 0, out)
            self.assertIn("Ran %d tests" % count, out)

    def test_a_good_name_does_not_hide_a_broken_or_unknown_one(self):
        files = {"test_one.py": PASSING, "test_two.py": BROKEN_IMPORT}
        self.assertEqual(run_in(files, "test_one")[0], 0)
        code, out = run_in(files, "test_one", "test_two.D")
        self.assertEqual(code, 1, out)
        self.assertIn("no_such_module_xyz", out)
        code, out = run_in(files, "test_one", "test_three")
        self.assertEqual(code, 1, out)
        self.assertIn("no tests match test_three", out)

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


    def test_a_module_that_fails_to_import_fails_the_run_as_unittest_discover_does(self):
        code, out = run_in({"test_one.py": PASSING, "test_bad.py": BROKEN_IMPORT})
        self.assertEqual(code, 1, out)
        self.assertIn("FAILED (errors=1)", out)
        self.assertIn("no_such_module_xyz", out)
        self.assertIn("Ran 3 tests", out, "the broken module counts as one test, as in unittest discover")

    def test_an_unexpected_success_fails_the_run(self):
        code, out = run_in({"test_one.py": PASSING, "test_unexpected.py": UNEXPECTED})
        self.assertEqual(code, 1, out)
        self.assertIn("FAILED (unexpected successes=1)", out)

    def test_a_shard_that_exits_with_an_error_after_its_tests_fails_the_run(self):
        code, out = run_in({"test_late.py": EXITS_LATE})
        self.assertEqual(code, 1, out)
        self.assertIn("exited 3 after its tests", out)
        self.assertIn("FAILED", out)

    @unittest.skipUnless(os.name == "posix", "the luajit and make stand-ins on PATH are POSIX shell scripts")
    def test_fast_skips_luajit_or_make_started_through_a_shell_a_child_or_a_caught_error(self):
        code, out = run_in({"test_hidden.py": HIDDEN_SLOW}, "--fast")
        self.assertEqual(code, 0, out)
        self.assertIn("Ran 4 tests", out)
        self.assertIn("OK (skipped=3)", out)


if __name__ == "__main__":
    unittest.main()
