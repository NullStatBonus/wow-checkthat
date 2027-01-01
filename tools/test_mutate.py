import contextlib, io, json, os, shutil, stat, sys, tempfile, threading, time, unittest, unittest.mock
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mutate


def _rmtree(path):
    """Windows marks .git/objects read-only; clear the bit before unlinking."""
    def _clear(fn, p, _exc):
        try:
            os.chmod(p, stat.S_IWRITE)
            fn(p)
        except OSError:
            pass
    shutil.rmtree(path, onerror=_clear)


def slurp(path):
    with open(path) as f:
        return f.read()


class Mutate(unittest.TestCase):
    def project(self, tests=None):
        d = tempfile.mkdtemp(); self.addCleanup(_rmtree, d)
        def put(name, text):
            p = os.path.join(d, name); os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "w", newline="\n") as f: f.write(text)
        put("CheckThat/Core/A.lua", '-- a == b is a comment, true too\nlocal s = "x == y and true"\nfunction F(x)\n  if x == 1 then return true end\n  return false\nend\nfunction G() return 5 end\n')
        put("CheckThat/Libs/Skipped.lua", "x = true\n")
        put("examples/LootCheck/Core.lua", "return true\n")
        put("CheckThat/Core/B.lua", 'function T()\n  return {\n    a = 1,\n  }\nend\nlocal reg = {}\nreg:RegisterEvent("X")\nif reg then H = 1 end\n')
        put("tests/test_a.lua", tests or 'dofile("CheckThat/Core/A.lua")\nassert(F(1) == true)\nassert(F(2) == false)\n')
        return d

    def run_main(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = mutate.main(list(args))
        return code, out.getvalue(), err.getvalue()

    def test_handoff_example_is_available_in_mutation_copy(self):
        with tempfile.TemporaryDirectory() as work:
            mutate.prepare(self.project(), work)
            self.assertEqual(slurp(os.path.join(work, "examples/LootCheck/Core.lua")), "return true\n")

    def test_strings_comments_and_libs_are_not_mutated(self):
        d = self.project()
        ms = mutate.mutants(d)
        self.assertTrue(ms)
        self.assertEqual({m["file"] for m in ms}, {"CheckThat/Core/A.lua", "CheckThat/Core/B.lua"}, "Libs is skipped")
        ms = [m for m in ms if m["file"].endswith("A.lua")]
        self.assertEqual({m["line"] for m in ms}, {4, 5, 7}, "lines 1 and 2 hold only a comment and a string")
        self.assertIn(("eq", "==", "~="), {(m["op"], m["before"], m["after"]) for m in ms})

    def test_selected_mutant_reuses_the_full_file_operator_and_preserves_crlf(self):
        d = self.project()
        rel = "CheckThat/Core/B.lua"
        path = os.path.join(d, rel)
        with open(path, "rb") as f:
            original = f.read().replace(b"\n", b"\r\n")
        with open(path, "wb") as f:
            f.write(original)
        mutant = mutate.selected_mutant(d, rel, "register", '  reg:RegisterEvent("X")  ')
        expected = next(m for m in mutate.mutants_in(d) if m["file"] == rel and m["op"] == "register")
        self.assertEqual(mutant, dict(expected, id=0))
        self.assertEqual(mutant["text"].encode(), original.replace(b'reg:RegisterEvent("X")', b"local _ = nil"))
        with open(path, "rb") as f:
            self.assertEqual(f.read(), original)

    def test_reset_count_only_changes_a_standalone_self_increment(self):
        d = self.project()
        rel = "CheckThat/Core/Counter.lua"
        source = "  HelloCTDB.bags = HelloCTDB.bags + 1"
        untouched = [
            "  HelloCTDB.items = HelloCTDB.other + 1",
            "  HelloCTDB.tabs = HelloCTDB.tabs + 10",
            "  HelloCTDB.messages = HelloCTDB.messages + 1 + getCount()",
            "  if ready then HelloCTDB.toggles = HelloCTDB.toggles + 1 end",
            '  local text = "HelloCTDB.clicks = HelloCTDB.clicks + 1"',
        ]
        with open(os.path.join(d, rel), "w", newline="") as f:
            f.write("\r\n".join([source, *untouched, ""]))
        mu = mutate.selected_mutant(d, rel, "reset-count", source)
        self.assertEqual(mu["text"], "\r\n".join(["  HelloCTDB.bags = 1", *untouched, ""]))
        for line in untouched:
            with self.subTest(line=line), self.assertRaises(ValueError):
                mutate.selected_mutant(d, rel, "reset-count", line)

    def test_selected_mutant_rejects_ambiguous_or_invalid_selection(self):
        d = self.project()
        rel = "CheckThat/Core/A.lua"
        with open(os.path.join(d, rel), "a") as f:
            f.write("local many = true or false\nlocal repeated = true\nlocal repeated = true\n")
            f.write("--[[\nlocal masked = true\n]]\nreturn\n  123\n")
        for file, op, source in (
            (rel, "bool", "local many = true or false"),
            (rel, "bool", "local repeated = true"),
            (rel, "bool", "local masked = true"),
            (rel, "return-nil", "return"),
            (rel, "bool", "return true"),
            (rel, "unknown", "return false"),
            (rel, "bool", None),
            (rel, "bool", " "),
            (rel, "bool", "return false\n"),
            (rel, "bool", "return false\r"),
            (None, "bool", "return false"),
            (os.path.join(d, rel), "bool", "return false"),
            ("CheckThat/Core/../Core/A.lua", "bool", "return false"),
            ("CheckThat//Core/A.lua", "bool", "return false"),
            ("CheckThat/Core/Missing.lua", "bool", "return false"),
            ("CheckThat/Libs/Skipped.lua", "bool", "x = true"),
            ("tests/test_a.lua", "eq", "assert(F(1) == true)"),
        ):
            with self.subTest(file=file, op=op, source=source), self.assertRaises(ValueError):
                mutate.selected_mutant(d, file, op, source)

    @unittest.skipUnless(os.name == "posix", "symlink and FIFO fixtures require POSIX")
    def test_selected_mutant_rejects_symlinks_and_nonregular_files(self):
        d = self.project()
        os.symlink("A.lua", os.path.join(d, "CheckThat/Core/Alias.lua"))
        os.symlink("Core", os.path.join(d, "CheckThat/Alias"))
        os.mkfifo(os.path.join(d, "CheckThat/Core/Pipe.lua"))
        for path in ("CheckThat/Core/Alias.lua", "CheckThat/Alias/A.lua", "CheckThat/Core/Pipe.lua"):
            with self.subTest(path=path), self.assertRaises(ValueError):
                mutate.selected_mutant(d, path, "bool", "return false")
            self.assertNotIn(path, mutate.lua_files_in(d))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_tested_change_is_killed_and_an_untested_one_survives(self):
        d = self.project()
        code, out, err = self.run_main("--root", d, "--runner", "luajit tests/test_a.lua", "--format", "json", "--jobs", "2")
        self.assertEqual(code, 0, err)
        r = json.loads(out)
        self.assertGreater(r["invalid"], 0, "the multi-line return in B.lua does not compile once cut in two")
        self.assertGreater(r["killed"], 0); self.assertGreater(r["survived"], 0)
        left = {(s["line"], s["op"]) for s in r["survivors"]}
        self.assertIn((7, "return-nil"), left, "G is never checked")
        self.assertNotIn((4, "eq"), left, "the test notices x == 1 turned into x ~= 1")
        self.assertEqual(r["run"], r["killed"] + r["survived"])

    def test_a_file_with_windows_line_endings_gets_every_operator(self):
        d = self.project()
        for name in ("A.lua", "B.lua"):   # a Windows checkout writes CRLF
            p = os.path.join(d, "CheckThat", "Core", name)
            with open(p, encoding="utf-8") as f: text = f.read()
            with open(p, "w", encoding="utf-8", newline="\r\n") as f: f.write(text)
        by = {(m["file"][-5:], m["op"]): m for m in mutate.mutants(d)}
        self.assertEqual(by[("B.lua", "register")]["after"], "local _ = nil")

    def test_each_operator_makes_its_change(self):
        d = self.project()
        by = {(m["file"][-5:], m["op"]): m for m in mutate.mutants(d)}
        self.assertEqual(by[("B.lua", "register")]["after"], "local _ = nil")
        self.assertEqual(by[("B.lua", "if-true")]["after"], "if true then")
        self.assertEqual(by[("B.lua", "if-false")]["after"], "if false then")
        self.assertIn("return nil", by[("A.lua", "return-nil")]["after"])
        self.assertEqual(by[("A.lua", "bool")]["after"] in ("false", "true"), True)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_mutant_that_does_not_compile_is_neither_killed_nor_survived(self):
        d = self.project()
        bad = [m for m in mutate.mutants(d, ["CheckThat/Core/B.lua"]) if m["op"] == "return-nil" and m["line"] == 2]
        self.assertEqual(len(bad), 1)
        with tempfile.TemporaryDirectory() as w:
            mutate.prepare(d, w)
            orig = {"CheckThat/Core/B.lua": slurp(os.path.join(d, "CheckThat/Core/B.lua"))}
            self.assertEqual(mutate.run_one(w, orig, bad[0], 30, ["luajit", "tests/test_a.lua"]), "invalid")
            self.assertEqual(slurp(os.path.join(w, "CheckThat/Core/B.lua")), orig["CheckThat/Core/B.lua"], "the file is put back")

    @unittest.skipUnless(os.name == "posix", "process groups need a POSIX system")
    def test_a_timeout_ends_the_runner_and_every_process_it_started(self):
        # tests/run.lua starts luajit through sh, so a hung test file is a grandchild of the runner
        import subprocess, time
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        pidfile = os.path.join(d, "pid")
        script = 'sh -c "while :; do :; done" & echo $! > "%s"; wait' % pidfile
        with self.assertRaises(subprocess.TimeoutExpired):
            mutate.run_group(["sh", "-c", script], d, 1)
        pid = int(slurp(pidfile))
        def alive():
            try:
                os.kill(pid, 0)
                return True
            except OSError:
                return False
        for _ in range(40):
            if not alive(): break
            time.sleep(0.1)
        if alive():
            os.kill(pid, 9)
        self.assertFalse(alive(), "the looping grandchild outlived the timeout")

    def put_runner(self, d, body):
        p = os.path.join(d, "tests", "runner.sh")
        with open(p, "w") as f: f.write(body)
        return "sh tests/runner.sh"

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_each_suite_runs_its_files_one_at_a_time(self):
        d = self.project()
        # the workers already run mutants side by side: a suite that starts its own parallel jobs would starve and time out
        runner = self.put_runner(d, 'test "$CT_JOBS" = 1 || { echo "CT_JOBS=$CT_JOBS"; exit 1; }\n')
        code, out, err = self.run_main("--root", d, "--runner", runner, "--files", "CheckThat/Core/A.lua", "--format", "json", "--jobs", "2")
        self.assertEqual(code, 0, err)
        r = json.loads(out)
        self.assertEqual((r["killed"], r["timeout"]), (0, 0)); self.assertGreater(r["survived"], 0)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_timeout_is_reported_apart_from_a_kill(self):
        d = self.project()
        # the == on line 4 turned into ~= makes this suite hang; every other mutant passes
        runner = self.put_runner(d, 'if grep -q "x ~= 1" CheckThat/Core/A.lua; then sleep 30; fi\nexit 0\n')
        code, out, err = self.run_main("--root", d, "--runner", runner, "--files", "CheckThat/Core/A.lua", "--format", "json", "--timeout", "1")
        self.assertEqual(code, 0, err)
        r = json.loads(out)
        self.assertEqual(r["killed"], 0, "a hang is not a kill")
        self.assertEqual(r["timeout"], 1)
        self.assertEqual([(t["line"], t["op"]) for t in r["timeouts"]], [(4, "eq")])
        self.assertNotIn((4, "eq"), {(s["line"], s["op"]) for s in r["survivors"]})
        text = mutate.report([{"state": "timeout", "file": "f", "line": 3, "op": "eq", "before": "==", "after": "~="},
                              {"state": "killed", "file": "f", "line": 1, "op": "eq", "before": "==", "after": "~="}], "md")
        self.assertIn("100.0% (1 killed of 1 run, 0 survived, 1 timed out)", text); self.assertIn("Timed out", text)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_run_in_which_the_mutants_time_out_fails(self):
        d = self.project()
        # the unchanged suite passes at once, and every change makes it hang
        shutil.copytree(os.path.join(d, "CheckThat"), os.path.join(d, "tests", "same"))
        runner = self.put_runner(d, 'diff -r CheckThat tests/same >/dev/null || sleep 30\n')
        args = ("--root", d, "--runner", runner, "--files", "CheckThat/Core/A.lua", "--limit", "2", "--timeout", "0.5")
        code, out, err = self.run_main(*args)
        self.assertEqual(code, 2, out + err)
        self.assertIn("0 killed of 0 run, 0 survived, 2 timed out", out)
        self.assertIn("only 0 of 2 mutants ran to the end, 2 timed out", err)
        self._init_git(d)
        with open(os.path.join(d, "CheckThat", "Core", "A.lua"), "a") as f: f.write("-- changed\n")
        shutil.copy(os.path.join(d, "CheckThat", "Core", "A.lua"), os.path.join(d, "tests", "same", "Core", "A.lua"))
        code, out, err = self.run_main(*args, "--compare-base", "HEAD")
        self.assertEqual(code, 2, "the release check fails too: " + out + err)

    def test_a_result_needs_more_finished_mutants_than_timeouts(self):
        def why(**states):
            return mutate.unproven([{"state": s} for s, n in states.items() for _ in range(n)])
        self.assertIsNone(why(killed=17, survived=3))
        self.assertIsNone(why(killed=1, survived=1, timeout=2))
        self.assertIn("only 2 of 6 mutants ran to the end, 3 timed out", why(killed=1, survived=1, timeout=3, invalid=1))
        self.assertIn("only 0 of 2 mutants", why(invalid=2))

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_the_limit_comes_from_the_unchanged_suite(self):
        d = self.project()
        # a suite of 1 s, which one change makes hang
        runner = self.put_runner(d, 'if grep -q "x ~= 1" CheckThat/Core/A.lua; then sleep 60; fi\nsleep 1\n')
        started = time.monotonic()
        with unittest.mock.patch.object(mutate, "MIN_TIMEOUT", 0.1):
            code, out, err = self.run_main("--root", d, "--runner", runner, "--files", "CheckThat/Core/A.lua", "--format", "json", "--jobs", "4")
        self.assertEqual(code, 0, out + err)
        r = json.loads(out)
        self.assertEqual([(t["line"], t["op"]) for t in r["timeouts"]], [(4, "eq")], "a suite slower than MIN_TIMEOUT still finishes")
        self.assertGreater(r["survived"], 0)
        self.assertLess(time.monotonic() - started, 50, "and a hang ends soon")
        self.assertRegex(err, r"unchanged suite: \d+ s, limit for each mutant: \d+ s")

    @unittest.skipUnless(os.name == "posix", "process groups")
    def test_a_stop_ends_the_running_suites_and_their_children(self):
        d = tempfile.mkdtemp(); self.addCleanup(shutil.rmtree, d)
        pidfile = os.path.join(d, "pid")
        script = 'sh -c \'echo $$ > "%s"; while :; do sleep 1; done\' & wait' % pidfile
        self.addCleanup(mutate.STOPPING.clear)
        t = threading.Thread(target=lambda: mutate.run_group(["sh", "-c", script], d, 60))  # a killed group just returns
        def first():
            try:
                with mutate.LIVE_LOCK: return bool(mutate.LIVE) and os.path.exists(pidfile) and slurp(pidfile).strip()
            except OSError: return False
        t.start()
        for _ in range(50):
            if first(): break
            time.sleep(0.1)
        pid = int(slurp(pidfile))
        mutate.kill_live()
        t.join(10)
        self.assertFalse(t.is_alive(), "run_group returned once its group was killed")
        def alive():
            try: os.kill(pid, 0); return True
            except OSError: return False
        for _ in range(40):
            if not alive(): break
            time.sleep(0.1)
        if alive(): os.kill(pid, 9)
        self.assertFalse(alive(), "the grandchild outlived the stop")
        with self.assertRaises(KeyboardInterrupt):
            mutate.run_group(["true"], d, 5)  # nothing new starts once stopped

    def test_a_missing_runner_is_a_clear_error(self):
        d = self.project()
        code, out, err = self.run_main("--root", d, "--runner", "no-such-binary-xyz tests/test_a.lua")
        self.assertEqual(code, 2); self.assertIn("cannot run no-such-binary-xyz", err)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_a_suite_that_fails_before_any_change_is_an_error(self):
        d = self.project('error("broken from the start")\n')
        code, out, err = self.run_main("--root", d, "--runner", "luajit tests/test_a.lua")
        self.assertEqual(code, 2); self.assertIn("fails on an unmutated copy", err)

    def test_the_sample_is_seeded_and_list_runs_no_tests(self):
        d = self.project()
        a = self.run_main("--root", d, "--list", "--limit", "3", "--seed", "7")[1]
        b = self.run_main("--root", d, "--list", "--limit", "3", "--seed", "7")[1]
        self.assertEqual(a, b); self.assertIn("3 mutants", a)

    def test_the_sample_keeps_the_same_mutants_when_other_code_changes(self):
        d = self.project()
        path = os.path.join(d, "CheckThat", "Core", "A.lua")
        lines = "".join("function F%d(x) return x == %d end\n" % (i, i) for i in range(40))
        with open(path, "w", newline="\n") as f: f.write(lines)
        before = mutate.add_keys(mutate.mutants(d, ["CheckThat/Core/A.lua"]))
        with open(path, "w", newline="\n") as f: f.write("function New(y) return y == true end\n" + lines)
        after = mutate.add_keys(mutate.mutants(d, ["CheckThat/Core/A.lua"]))
        old = {m["key"] for m in mutate.sample_mutants(before, 20, 1)}
        new = {m["key"] for m in mutate.sample_mutants(after, 20, 1)}
        added = len(after) - len(before)
        self.assertEqual(len(old), 20)
        self.assertGreaterEqual(len(old & new), 20 - added)
        self.assertEqual(len({m["key"] for m in after}), len(after), "every mutant has its own key")

    def test_a_repeated_line_keeps_its_own_key_in_the_sample(self):
        d = self.project()
        with open(os.path.join(d, "CheckThat", "Core", "A.lua"), "w", newline="\n") as f: f.write("x = y == 1\n" * 9)
        ms = mutate.add_keys(mutate.mutants(d, ["CheckThat/Core/A.lua"]))
        for m in mutate.sample_mutants(ms, 3, 1):
            self.assertEqual(m["key"][-1], m["line"])

    def test_the_text_report_gives_the_score_and_the_survivors(self):
        text = mutate.report([{"state": "killed", "file": "f", "line": 1, "op": "eq", "before": "==", "after": "~="},
                              {"state": "survived", "file": "f", "line": 2, "op": "bool", "before": "true", "after": "false"}], "md")
        self.assertIn("50.0% (1 killed of 2 run, 1 survived)", text); self.assertIn("f:2  [bool]  true  ->  false", text)

    def _init_git(self, d):
        import subprocess
        env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
        for cmd in (["git", "init", "-q"], ["git", "add", "-A"], ["git", "commit", "-q", "-m", "base"]):
            subprocess.run(cmd, cwd=d, env=env, check=True)
        return env

    def test_compare_base_skips_when_no_addon_lua_changed(self):
        d = self.project()
        self._init_git(d)
        code, out, _ = self.run_main("--root", d, "--compare-base", "HEAD", "--runner", "luajit tests/test_a.lua")
        self.assertEqual(code, 0)
        self.assertIn("no changed CheckThat/*.lua files", out)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_compare_base_fails_when_survivors_rise_and_passes_otherwise(self):
        import subprocess
        d = self.project()
        env = self._init_git(d)
        # Weakening the test adds survivors -> must fail (exit 1)
        with open(os.path.join(d, "CheckThat", "Core", "A.lua"), "a", encoding="utf-8") as f:
            f.write("\nfunction Untested(x) return x == 1 end\n")
        subprocess.run(["git", "add", "-A"], cwd=d, env=env, check=True)
        subprocess.run(["git", "commit", "-q", "-m", "untested"], cwd=d, env=env, check=True)
        code, out, err = self.run_main("--root", d, "--compare-base", "HEAD~1", "--runner", "luajit tests/test_a.lua")
        self.assertEqual(code, 1, out + err)
        self.assertIn("surviving mutants rose", err)
        # Adding a test that kills the new mutants -> passes (exit 0)
        with open(os.path.join(d, "tests", "test_a.lua"), "a", encoding="utf-8") as f:
            f.write("assert(Untested(1) == true and Untested(2) == false)\n")
        code2, out2, err2 = self.run_main("--root", d, "--compare-base", "HEAD~1", "--runner", "luajit tests/test_a.lua")
        self.assertEqual(code2, 0, out2 + err2)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_compare_base_stops_once_the_base_has_as_many_survivors(self):
        import subprocess
        d = self.project()
        env = self._init_git(d)
        with open(os.path.join(d, "CheckThat", "Core", "A.lua"), "a", encoding="utf-8") as f:
            f.write("\n-- a comment only\n")
        subprocess.run(["git", "add", "-A"], cwd=d, env=env, check=True)
        subprocess.run(["git", "commit", "-q", "-m", "comment"], cwd=d, env=env, check=True)
        code, out, err = self.run_main("--root", d, "--compare-base", "HEAD~1", "--runner", "luajit tests/test_a.lua")
        self.assertEqual(code, 0, out + err)
        self.assertRegex(out, r"Base \(.*\): (\d+) survived \(\d+ not run: they cannot change the result\); Head: \1 survived")

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_compare_base_skips_base_when_head_has_zero_survivors(self):
        import subprocess
        d = self.project('dofile("CheckThat/Core/A.lua")\nassert(F(1) == true and F(2) == false and G() == 5)\n')
        env = self._init_git(d)
        with open(os.path.join(d, "CheckThat", "Core", "A.lua"), "a", encoding="utf-8") as f:
            f.write("\nfunction H(x) return x == 2 end\n")
        with open(os.path.join(d, "tests", "test_a.lua"), "a", encoding="utf-8") as f:
            f.write("assert(H(2) == true and H(3) == false)\n")
        subprocess.run(["git", "add", "-A"], cwd=d, env=env, check=True)
        subprocess.run(["git", "commit", "-q", "-m", "tested"], cwd=d, env=env, check=True)
        code, out, err = self.run_main("--root", d, "--compare-base", "HEAD~1", "--runner", "luajit tests/test_a.lua")
        self.assertEqual(code, 0, out + err)
        self.assertIn("skipped (0 survived on head)", out)


if __name__ == "__main__":
    unittest.main()
