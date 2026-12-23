"""tools/slots.py: the test slots that all runs on this computer share. Memory and load are given, never produced."""
import json, os, shutil, subprocess, sys, tempfile, unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import slots  # noqa: E402

GB = slots.GB


class Slots(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.dir = work.name
        env = mock.patch.dict(os.environ, {"CT_SLOT_DIR": self.dir})
        env.start()
        self.addCleanup(env.stop)
        for name in ("CI", "CT_SLOTS", slots.HELD, slots.NOTICE):
            os.environ.pop(name, None)

    def machine(self, cpus=10, total=16, free=12, pressure=False, load=1.0):
        for name, value in (("cpus", cpus), ("memory", (total * GB, free * GB, pressure)), ("load", load)):
            patch = mock.patch.object(slots, name, return_value=value)
            patch.start()
            self.addCleanup(patch.stop)

    def test_the_limit_comes_from_cpus_and_memory(self):
        for cpus, total, expected in ((10, 16, 5), (16, 16, 8), (16, 8, 4), (2, 4, 1), (1, 1, 1)):
            with self.subTest(cpus=cpus, total=total):
                self.machine(cpus=cpus, total=total)
                self.assertEqual(slots.limit(), expected)

    def test_a_setting_replaces_the_limit_and_ci_has_no_slots(self):
        with mock.patch.dict(os.environ, {"CT_SLOTS": "3"}):
            self.assertEqual(slots.limit(), 3)
        for env in ({"CT_SLOTS": "off"}, {"CI": "true"}):
            with self.subTest(env=env), mock.patch.dict(os.environ, env), slots.slot() as held:
                self.assertEqual(held, {})

    def test_this_computer_reports_its_memory(self):
        total, free, _ = slots.memory()
        self.assertGreater(total, 0)
        self.assertTrue(0 <= free <= total)

    def test_a_free_computer_fills_every_slot_and_then_waits(self):
        self.machine()
        taken = [slots._take() for _ in range(6)]
        self.addCleanup(lambda: [os.close(t[0]) for t in taken if t[0] is not None])
        self.assertEqual([t[0] is not None for t in taken], [True] * 5 + [False])
        self.assertEqual(taken[5][2], "5 of 5 test slots are in use")

    def test_a_busy_computer_runs_one_test_at_a_time(self):
        for state, why in (({"free": 6}, "memory is free"), ({"pressure": True}, "low on memory"), ({"load": 9.0}, "load is 9.0")):
            with self.subTest(state=state):
                self.machine(**state)
                fd, _, _ = slots._take()
                self.assertIsNotNone(fd)
                self.assertIn(why, slots._take()[2])
                os.close(fd)

    def test_a_run_inside_a_slot_uses_that_slot(self):
        self.machine()
        with mock.patch.dict(os.environ, {"CT_SLOTS": "1"}), slots.slot() as held:
            with mock.patch.dict(os.environ, held), slots.slot() as inner:
                self.assertEqual(inner[slots.HELD], held[slots.HELD] + ".child")

    def test_exec_keeps_the_slot_until_the_command_ends_and_status_shows_it(self):
        out = os.path.join(self.dir, "out.txt")
        code = "import sys; print('ran', flush=True); sys.stdin.read()"
        env = dict(os.environ, CT_SLOTS="1")
        p = subprocess.Popen([sys.executable, os.path.join(HERE, "slots.py"), "exec", out, sys.executable, "-c", code, "test_x.lua"],
                             stdin=subprocess.PIPE, env=env, text=True)
        try:
            while not (os.path.exists(out) and os.path.getsize(out)):
                self.assertIsNone(p.poll())
            with mock.patch.dict(os.environ, {"CT_SLOTS": "1"}):
                self.assertIsNone(slots._take()[0])
                text = slots.status()
                self.assertIn("process %d, test_x.lua" % p.pid, text)
                self.assertIn("In use: 1", text)
        finally:
            p.communicate("")
        self.assertEqual(p.returncode, 0)
        with open(out) as f:
            self.assertEqual(f.read(), "ran\n")
        self.assertIn("In use: 0", slots.status())

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_the_lua_runner_and_ct_run_their_tests_in_slots(self):
        env = dict(os.environ, CT_SLOTS="2")
        p = subprocess.run(["luajit", "tests/run.lua", "test_json.lua"], cwd=ROOT, env=env, capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        with open(os.path.join(self.dir, "slot-0")) as f:
            self.assertEqual(json.load(f)["what"], "tests/test_json.lua")
        p = subprocess.run([sys.executable, os.path.join(HERE, "ct.py"), "test", "examples/HelloCT"], cwd=ROOT, env=env, capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        with open(os.path.join(self.dir, "slot-0")) as f:
            self.assertEqual(json.load(f)["what"], "addon_test.lua")


if __name__ == "__main__":
    unittest.main()
