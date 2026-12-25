import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import main_report

ENV = {"GITHUB_REPOSITORY": "o/r", "GITHUB_RUN_ID": "7", "GITHUB_SHA": "abc123", "GITHUB_RUN_ATTEMPT": "2"}
STAMP = "2026-12-24T18:00:00.1234567Z "


class FakeGitHub:
    def __init__(self, jobs, issues=(), log=""):
        self.jobs, self.issues, self.log, self.writes = jobs, list(issues), log, []

    def __call__(self, *args, body=None):
        if args[0] == "api":
            if "/attempts/2/jobs" in args[1]:
                return json.dumps({"jobs": [{"id": i, "name": n, "conclusion": c} for i, (n, c) in enumerate(self.jobs)]})
            if args[-1].endswith("/logs"):
                assert "--allow-escape-sequences" in args
                if self.log is None:
                    raise RuntimeError("gh api failed: gone")
                return self.log
            if "/issues?" in args[1]:
                assert "creator=app/github-actions" in args[1]
                return json.dumps(self.issues)
            raise AssertionError(args)
        self.writes.append((args, body))
        return ""


GREEN = [("suites (lua, 1/3)", "success"), ("checks", "success"), ("test", None), ("report", None)]
RED = [("suites (lua, 1/3)", "failure"), ("checks", "success"), ("test", None), ("report", None)]
OPEN = {"number": 9, "title": "The full suite fails on main"}


class MainReport(unittest.TestCase):
    def test_reads_the_failed_tests_from_a_job_log(self):
        log = "\n".join([
            STAMP + "ok    test_a.lua 3 passed, 0 failed",
            STAMP + "FAIL  test_b.lua",
            STAMP + "      FAIL shows `code` to @someone",
            STAMP + "ERROR: test_x (test_ct.Names)",
            STAMP + "\x1b[31mFAIL: test_y\x1b[0m (test_ct.Names)\x07",
            STAMP + "FAIL  test_b.lua",
            STAMP + "FAILED (errors=1, skipped=1)",
            STAMP + "502 test file(s), 1 failed",
        ])
        self.assertEqual(main_report.failures(log), [
            "FAIL test_b.lua", "FAIL shows 'code' to @someone", "ERROR: test_x (test_ct.Names)", "FAIL: test_y (test_ct.Names)"])

    def test_a_red_main_opens_one_issue_that_names_the_test(self):
        hub = FakeGitHub(RED, log=STAMP + "FAIL  test_b.lua")
        main_report.main(ENV, hub)
        ((args, body),) = hub.writes
        self.assertEqual(args[:2], ("issue", "create"))
        for text in ("FAIL test_b.lua", "abc123", "o/r/actions/runs/7", "suites (lua, 1/3)"):
            self.assertIn(text, body)

    def test_a_red_main_says_what_test_affected_would_have_missed(self):
        import affected
        lines, answers = [], [(["py:test_ct.Names"], 1), ([], 1), ([], 0), None]
        keep, affected.missed = affected.missed, lambda base, found: lines.extend([base, *found]) or answers.pop(0)
        self.addCleanup(setattr, affected, "missed", keep)
        for text in ("would have missed: `py:test_ct.Names`", "missed no failed test", "so not compared: suites (lua, 1/3)", "not compared: no record", "not compared: IndexError"):
            hub = FakeGitHub(RED, log=STAMP + "FAIL  test_b.lua")
            main_report.main(dict(ENV, AFFECTED_BASE="def456"), hub)
            self.assertIn(text, hub.writes[0][1])
        self.assertEqual(lines[:2], ["def456", "FAIL test_b.lua"])

    def test_an_unreadable_log_still_gives_an_issue(self):
        hub = FakeGitHub(RED, log=None)
        main_report.main(ENV, hub)
        self.assertEqual(hub.writes[0][0][:2], ("issue", "create"))
        self.assertIn("No failed test found", hub.writes[0][1])

    def test_a_second_red_merge_adds_to_the_open_issue(self):
        hub = FakeGitHub(RED, [OPEN], STAMP + "FAIL  test_b.lua")
        main_report.main(ENV, hub)
        self.assertEqual([w[0][:3] for w in hub.writes], [("issue", "comment", "9")])

    def test_a_green_main_closes_the_issue_and_otherwise_writes_nothing(self):
        hub = FakeGitHub(GREEN, [{"number": 3, "title": "Other"}, OPEN])
        main_report.main(ENV, hub)
        self.assertEqual([w[0][:3] for w in hub.writes], [("issue", "close", "9")])
        hub = FakeGitHub(GREEN)
        main_report.main(ENV, hub)
        self.assertEqual(hub.writes, [])

    def test_another_workflow_keeps_its_own_issue(self):
        env = dict(ENV, REPORT_WHAT="The daily run", REPORT_JOBS="tests inventory")
        hub = FakeGitHub([("tests (1/4)", "success"), ("inventory", "failure")], [OPEN], STAMP + "FAIL: events took more")
        main_report.main(env, hub)
        ((args, body),) = hub.writes
        self.assertIn("The daily run fails on main", args)
        self.assertIn("The daily run failed on", body)
        self.assertIn("FAIL: events took more", body)
        with self.assertRaises(SystemExit):
            main_report.main(env, FakeGitHub([("inventory", "success")]))

    def test_a_job_that_did_not_finish_is_not_green(self):
        for state in ("cancelled", "timed_out", "skipped", None):
            with self.subTest(state=state):
                hub = FakeGitHub([("suites (python, 2/2)", state), ("checks", "success")], [OPEN])
                main_report.main(ENV, hub)
                self.assertEqual(hub.writes[0][0][:2], ("issue", "comment"))
                self.assertIn("No failed test found", hub.writes[0][1])
        with self.assertRaises(SystemExit):
            main_report.main(ENV, FakeGitHub([("checks", "success")], [OPEN]))


if __name__ == "__main__":
    unittest.main()
