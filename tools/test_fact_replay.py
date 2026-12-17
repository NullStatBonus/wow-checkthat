"""Only the selected numeric failure can become a portable replay fixture."""
import contextlib
import io
import json
import tempfile
import sys
import shutil
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ct


class FactReplay(unittest.TestCase):
    def setUp(self):
        root = Path(ct.ROOT)
        self.plan = ct.merge_sections(ct.load_yaml(root / "examples/RowCheck/plans/row.yaml"))
        build = json.loads((root / "tools/clients/era.json").read_text())["build"]
        self.hit = dict(n=2, value="190", line="[RowCheck] offset=190")
        self.outcome = dict(kind="fact", source="facts", result="fail", hits=[self.hit])
        self.attempt = dict(n=1, verdict="fail", outcomes=[dict(result="pass"), self.outcome])
        self.record = dict(verdict="fail", attempts=[self.attempt])
        self.run = dict(addon="RowCheck", planTitle=self.plan["title"], runId="case", revision=1, build=build,
                        client="classic-era", targetVersion="0.1.0", planDigest=ct.encode(self.plan).split("!")[2],
                        endedAt=2, steps={"row.restore": self.record})

    def extract(self):
        with tempfile.TemporaryDirectory() as dest:
            ct.write_revision(dest, self.run)
            return ct.failed_fact(self.plan, dest, "case", "0.1.0", ("row.restore", "offset"))

    def test_fixture_requires_consistent_step_selection_when_recorded(self):
        sid = "row.restore"
        self.assertEqual(self.extract(), "[RowCheck] offset=190")  # Older export.
        self.run.update(order=[sid], cat={sid: "rows"}, selected={"rows": True})
        self.assertEqual(self.extract(), "[RowCheck] offset=190")
        for change in (dict(order=[]), dict(order=[sid, sid]), dict(cat={sid: "unrelated"}),
                       dict(selected={}), dict(selected={"rows": False}), dict(selected={"rows": 1})):
            with self.subTest(change=change), patch.dict(self.run, change), self.assertRaisesRegex(ValueError, "selection"):
                self.extract()

    def test_failed_fact_cannot_postdate_run(self):
        self.attempt.update(started=1, finished=3)
        with self.assertRaisesRegex(ValueError, "ordered attempt"):
            self.extract()

    def test_reordered_failure_cannot_supply_a_regression(self):
        later_pass = dict(n=2, verdict="pass")
        with patch.dict(self.record, attempts=[later_pass, self.attempt]), self.assertRaises(ValueError):
            self.extract()
        self.record["attempts"] = [dict(later_pass, n=1), dict(self.attempt, n=2)]
        self.assertEqual(self.extract(), "[RowCheck] offset=190")

    def test_complete_failure_is_replayable_before_manual_closure(self):
        del self.run["endedAt"]
        for sid, verdict in zip(("row.select", "row.reload", "row.saved"), ("pass", "partial", "skip")):
            self.run["steps"][sid] = dict(verdict=verdict, attempts=[dict(n=1, verdict=verdict)])
        self.assertEqual(self.extract(), "[RowCheck] offset=190")
        self.run["steps"]["row.saved"] = dict(verdict="pending", attempts=[])
        with self.assertRaisesRegex(ValueError, "finished run"):
            self.extract()

    def test_refuse_unrelated_private_or_incomplete_evidence(self):
        self.assertEqual(self.extract(), "[RowCheck] offset=190")
        for obj, change in [
            (self.run, dict(planDigest="old")), (self.run, dict(build="old")),
            (self.run, dict(endedAt=None)), (self.run, dict(targetVersion="old")),
            (self.attempt, dict(finishedBuild="newer")), (self.attempt, dict(build="older")), (self.record, dict(verdict="pending")),
            (self.attempt, dict(outcomes=[self.outcome])), (self.outcome, dict(diagnostic=True)),
            (self.outcome, dict(result="pass")), (self.outcome, dict(hits=[self.hit, self.hit])),
            (self.outcome, dict(label="Saved row is 12")), (self.outcome, dict(scope="session")),
            (self.hit, dict(line="[RowCheck] other=190")), (self.hit, dict(line="[RowCheck] offset=191")),
            (self.hit, dict(value="private", line="[RowCheck] offset=private")),
            (self.hit, dict(value="1e999", line="[RowCheck] offset=1e999")),
        ]:
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(ValueError):
                self.extract()

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_wrong_or_missing_fact_is_not_a_reproduced_failure(self):
        plan = ct.load_yaml(Path(ct.ROOT) / "examples/RowCheck/plans/row.yaml")
        with tempfile.TemporaryDirectory() as dest:
            source = Path(dest) / "CheckThat.lua"
            for data in ("", "other=190", "offset=private"):
                source.write_text('CheckThatDB = {global = {facts = {"[RowCheck] ' + data + '"}}}')
                with self.subTest(data=data), self.assertRaises(ValueError):
                    ct.replay_plan(plan, dest, fact=("row.restore", "offset"))
            source.write_text('CheckThatDB = {global = {facts = {"[RowCheck] offset=192"}}}')
            items, _ = ct.replay_plan(plan, dest, fact=("row.restore", "offset"))
            self.assertEqual([item["result"] for item in items], ["pass"])

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_a_passing_value_in_a_failed_record_cannot_create_a_fixture(self):
        from types import SimpleNamespace
        plan = ct.load_yaml(Path(ct.ROOT) / "examples/RowCheck/plans/row.yaml")
        self.hit.update(line="[RowCheck] offset=192", value="192")
        with tempfile.TemporaryDirectory() as dest:
            ct.write_revision(dest, self.run)
            target = Path(dest) / "fixture"
            args = SimpleNamespace(dest=dest, run="case", expect_version="0.1.0",
                                   fact=("row.restore", "offset"), save_fixture=target)
            with self.assertRaisesRegex(ValueError, "did not reproduce"):
                ct.replay_failed_fact(plan, args)
            self.assertFalse(target.exists())

    def test_unsupported_fact_rules_cannot_be_reduced_to_one_number(self):
        checks = self.plan["sections"][0]["steps"][-1]["assertions"]
        for change in (dict(count={"min": 2}), dict(which="any"), dict(which="all"),
                       dict(op="missing"), dict(value="{previous}"), dict(diagnostic=True)):
            with self.subTest(change=change), patch.dict(checks[-1], change), self.assertRaises(ValueError):
                ct.replay_fact(self.plan, ("row.restore", "offset"))
        checks.append(checks[-1])
        with self.assertRaises(ValueError):
            ct.replay_fact(self.plan, ("row.restore", "offset"))

    def test_junit_output_cannot_replace_the_selected_fact(self):
        plan = Path(ct.ROOT) / "examples/RowCheck/plans/row.yaml"
        with tempfile.TemporaryDirectory() as dest, contextlib.redirect_stderr(io.StringIO()):
            saved = Path(dest) / "CheckThat.lua"
            text = 'CheckThatDB = {global = {facts = {"[RowCheck] offset=190"}}}'
            saved.write_text(text)
            self.assertEqual(ct.main(["replay", str(plan), "--sv", dest, "--fact", "row.restore",
                                      "offset", "-o", str(saved)]), 2)
            self.assertEqual(saved.read_text(), text)
