"""ct check --report: one page with the offline, browser and game results."""
import os
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_report  # noqa: E402
import ct  # noqa: E402

PLAN = {"addon": "One", "title": "First | plan"}
TOCS = {"era": {"toc": "e.toc"}, "forever": {"toc": "f.toc"}}
TESTS = {"clients": ["era", "forever"], "confidence": {
    "era": {"passed": 3, "failed": 1, "level": "LOW", "unmodeledStubs": ["GetThing"]},
    "forever": {"passed": 4, "failed": 0, "level": "HIGH"}}}


def run(**changes):
    done = {"verdict": "pass", "attempts": [{"verdict": "pass"}]}
    return dict({"addon": "One", "client": "classic-era", "planDigest": "d1", "targetVersion": "1.0.0", "build": "1.15.9.1", "started": 5,
                 "character": "Secret-Realm", "order": ["a", "b"], "steps": {"a": done, "b": done, "other": {"verdict": "inapplicable"}}}, **changes)


class Page(unittest.TestCase):
    def page(self, runs=None, review=None, tests=TESTS, stopped=None):
        with mock.patch.object(ct, "toc_version_raw", return_value="1.0.0"):
            return check_report.page("/x/One", [(PLAN, "d1")], TOCS, tests, review, runs or {}, stopped)

    def test_the_three_stages(self):
        review = {"plans": [{"visual": {"cases": [{"client": "era", "card": "a", "status": "pass"}, {"client": "era", "card": "b", "status": "fail", "detail": "clipped"}]}}]}
        text = self.page({"r": run()}, review)
        self.assertIn("| Offline | 3 of 4 tests passed, confidence LOW | 4 of 4 tests passed, confidence HIGH |", text)
        self.assertIn("| Browser | 1 of 2 checks passed | not run |", text)
        self.assertIn("| In game: First \\| plan | 2 of 2 cards passed on build 1.15.9.1 | not run |", text)
        self.assertIn("- Classic Era: answers from stubs: GetThing", text)
        self.assertIn("- Classic Era: browser, b: clipped", text)
        self.assertNotIn("Secret", text)

    def test_only_a_run_of_this_plan_and_version_counts(self):
        for change in ({"planDigest": "old"}, {"targetVersion": "0.9.0"}, {"targetVersion": None}):
            with self.subTest(change=change):
                self.assertIn("not run (a run of another plan or addon version exists)", self.page({"r": run(**change)}))

    def test_the_newest_run_counts(self):
        failed = run(started=9, steps={"a": {"verdict": "fail", "attempts": [{"verdict": "fail"}]}, "b": {"verdict": "pending"}})
        text = self.page({"old": run(), "new": failed})
        self.assertIn("0 of 2 cards passed", text)
        self.assertIn("- Classic Era: game, a: fail", text)

    def test_a_stopped_check_says_so(self):
        text = self.page(tests=None, stopped="test")
        self.assertIn("**ct check stopped at test.**", text)
        self.assertIn("| Offline | not run | not run |", text)


class Command(unittest.TestCase):
    def test_a_review_of_an_earlier_check_is_left_out_and_the_exit_code_stays(self):
        with tempfile.TemporaryDirectory() as folder:
            here = os.getcwd()
            os.chdir(folder)
            self.addCleanup(os.chdir, here)
            os.makedirs("build")
            with open("build/review.json", "w", encoding="utf-8") as f:
                f.write("{}")

            def stopped(a):
                a.ran = {"validate": 0, "test": 0, "check-plan": 1}  # it failed before it wrote a review
                return 1
            with mock.patch.object(ct, "run_check", side_effect=stopped), mock.patch.object(ct, "run_stage", return_value=(0, "")), \
                    mock.patch.object(ct, "addon_tocs", return_value=TOCS), mock.patch.object(check_report, "page", return_value="page") as page, \
                    mock.patch("sys.stdout"):
                self.assertEqual(ct.main(["check", "One", "--report", "out/r.md", "--dest", folder]), 1)
            self.assertIsNone(page.call_args[0][4])
            with open("out/r.md", encoding="utf-8") as f:
                self.assertEqual(f.read(), "page")
            os.chdir(here)

    def test_a_broken_plan_gives_a_report_and_runs_no_addon_code(self):
        for text in ("a: [", ""):
            with self.subTest(text=text), tempfile.TemporaryDirectory() as folder:
                plan, report = os.path.join(folder, "p.yaml"), os.path.join(folder, "r.md")
                with open(plan, "w", encoding="utf-8") as f:
                    f.write(text)
                with mock.patch.object(ct, "run_stage", wraps=ct.run_stage) as ran, mock.patch.object(ct, "addon_tocs", return_value=TOCS), \
                        mock.patch.object(ct, "toc_version_raw", return_value="1.0.0"), mock.patch("sys.stdout"):
                    self.assertNotEqual(ct.main(["check", "One", plan, "--report", report, "--dest", folder]), 0)
                self.assertEqual([c[0][0][0] for c in ran.call_args_list], ["validate"])
                with open(report, encoding="utf-8") as f:
                    text = f.read()
                self.assertIn("ct check stopped at validate", text)
                self.assertIn("| Offline | not run | not run |", text)


if __name__ == "__main__":
    unittest.main()
