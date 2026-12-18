"""An offline rehearsal can succeed while the addon or the route is wrong."""
import argparse
import contextlib
import io
import json
import shutil
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, os.path.dirname(__file__))
import ct
import plan_check as pc
import verify_toolkit


def fixture(*places):
    steps = [{"id": key} for key in "abcdefgh"[:len(places)]]
    cards = {s["id"]: {"place": p, "scenario": "flow"} for s, p in zip(steps, places)}
    return {"sections": [{"id": "all", "steps": steps}]}, cards


class Route(unittest.TestCase):
    def test_bank_trip_and_required_return(self):
        plan, cards = fixture("bank", "vendor", "bank")
        cards["a"]["window"] = cards["c"]["window"] = "vault"
        cards["b"]["window"] = "shop"
        rows = pc.steps(plan, cards, "era")
        bad = pc.route(rows)
        self.assertEqual((bad["actions"], bad["changes"], bad["reopens"], bad["reloads"]), (3, 2, 1, 0))
        self.assertIn("c", bad["problems"][0])
        self.assertIn("bank", bad["problems"][0])
        plan["sections"][0]["steps"].sort(key=lambda s: cards[s["id"]]["place"])
        good = pc.route(pc.steps(plan, cards, "era"))
        self.assertEqual((good["actions"], good["changes"], good["reopens"], good["reloads"]), (3, 1, 0, 0))
        self.assertFalse(good["problems"])
        cards["c"].update(after=["b"], reason="Deposit the item the vendor supplied.")
        with self.assertRaisesRegex(ValueError, "c.*b"):
            pc.steps(plan, cards, "era")
        plan["sections"][0]["steps"].sort(key=lambda s: s["id"])
        required = pc.route(pc.steps(plan, cards, "era"))
        self.assertFalse(required["problems"])
        self.assertIn("vendor supplied", str(required["repeats"]))

    def test_clients_background_and_minimal_retry(self):
        plan, cards = fixture("bank", "vendor", "bank", "vendor")
        a, b, c, d = plan["sections"][0]["steps"]
        b["clients"] = ["forever-camelot"]
        d["background"] = True
        cards["c"]["after"] = ["a"]
        rows = pc.steps(plan, cards, "era")
        self.assertEqual(pc.route(rows)["actions"], 2)
        self.assertEqual(pc.route(rows)["changes"], 0)
        self.assertEqual(pc.route(rows, retry=["c"])["order"], ["a", "c"])
        self.assertEqual(pc.route(rows, retry=["c"], done=["a"])["order"], ["c"])
        self.assertTrue(pc.route(pc.steps(plan, cards, "forever"))["problems"])
        cards["c"]["after"] = ["b"]
        with self.assertRaisesRegex(ValueError, "c.*b"):
            pc.steps(plan, cards, "era")

    def test_capture_and_category_dependencies(self):
        plan, cards = fixture("here", "bank", "here")
        a, b, c = plan["sections"][0]["steps"]
        a.update(category="first", assertions=[{"kind": "fact", "capture": "amount"}])
        b["category"] = "optional"
        c.update(category="last", assertions=[{"kind": "log", "contains": "received {amount}"}])
        rows = pc.steps(plan, cards, "era")
        self.assertEqual(pc.route(rows, categories=["last"])["order"], ["a", "c"])
        with self.assertRaises(ValueError):
            pc.route(rows, categories=["wrong"])

    def test_repeated_setup_panels_characters_and_reloads(self):
        plan, cards = fixture("city", "city", "city")
        a, b, c = plan["sections"][0]["steps"]
        for st in (a, c):
            cards[st["id"]].update(window="mail", setup="profiles")
            st["reload"] = "after_action"
        cards["b"]["window"] = "bags"
        result = pc.route(pc.steps(plan, cards, "era"))
        self.assertEqual((result["reloads"], result["reopens"]), (2, 1))
        for text in ["setup", "window", "reload"]:
            self.assertIn(text, str(result["problems"]))
        cards["b"]["character"] = "alt"
        result = pc.route(pc.steps(plan, cards, "era"))
        self.assertEqual(result["swaps"], 2)
        self.assertIn("character", str(result["problems"]))

    def test_unknown_context_missing_proof_and_typos(self):
        for card in [{}, {"place": "?"}, {"place": "bank", "aftre": ["b"]},
                     {"place": "bank", "live": "tests missing"}]:
            plan, cards = fixture("bank")
            with self.subTest(card=card), self.assertRaises(ValueError):
                pc.steps(plan, {"a": card}, "era")

    def test_set_preserves_import_order_and_detects_backtracking_across_plans(self):
        args = argparse.Namespace(retry=None, category=None, done=None, hooks=None)
        report = dict(routes={}, problems=[])
        reviews = []
        for name, places in (("first", ("bank", "vendor")), ("second", ("bank",))):
            rows = pc.steps(*fixture(*places), "era")
            reviews.append((None, None, None, {"era": rows}, {"plan": name, "clients": {"era": {}}}))
        pc.check_routes(args, reviews, report)
        self.assertIn("second/a: repeat place bank from first/a", report["problems"][0])


ROOT = Path(ct.ROOT)
HELLO = ROOT / "examples/HelloCT"


class Evidence(unittest.TestCase):
    def test_client_filter_cannot_turn_an_empty_report_into_success(self):
        for clients in ([], ["missing"]):
            with self.assertRaisesRegex(ValueError, "supported client"):
                pc.verify.assess({}, "", {}, {}, {}, {}, {}, {}, clients=clients)

    @contextlib.contextmanager
    def handoff(self):
        with tempfile.TemporaryDirectory() as folder, contextlib.redirect_stdout(io.StringIO()):
            addon = shutil.copytree(HELLO, Path(folder, "HelloCT"))
            plan = addon / "plans/hello.yaml"
            report = Path(folder) / "report.json"
            args = ["check-plan", str(addon), str(plan), "--out", str(report), "--build-dir", folder]
            report.write_text('{"ready":true}')
            yield plan, report, args

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_handoff_rejects_assumed_fact_after_successful_replay(self):
        with self.handoff() as (plan, report, args):
            plan.write_text(plan.read_text().replace("value: 1\n", "value: 2\n"))
            self.assertNotEqual(ct.main(args), 0)
            data = json.loads(report.read_text())
            self.assertFalse(data["ready"])
            self.assertTrue(data["plans"][0]["flow"], data["problems"])
            self.assertIn("hello.bags: actual assertion", str(data["problems"]))

    def test_handoff_rejects_missing_luajit_stale_import_and_missing_review(self):
        with self.handoff() as (plan, report, args):
            with patch.dict(os.environ, {"PATH": ""}):
                self.assertNotEqual(ct.main(args), 0)
            data = json.loads(report.read_text())
            self.assertFalse(data["ready"])
            self.assertIn("needs luajit", str(data["problems"]))
            report.with_name("hello.ct").write_text("stale")
            self.assertNotEqual(ct.main(args), 0)
            self.assertIn("stale import", report.read_text())
            review = plan.with_suffix(".review.json")
            content = review.read_text()
            self.assertNotEqual(ct.main(args + ["--out", str(review)]), 0)
            self.assertEqual(content, review.read_text())
            review.unlink()
            self.assertNotEqual(ct.main(args), 0)
            self.assertIn("hello.review.json", report.read_text())

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_background_can_finish_before_focus_without_consuming_foreground_evidence(self):
        with tempfile.TemporaryDirectory() as folder:
            addon = shutil.copytree(HELLO, Path(folder, "HelloCT"))
            tests = addon / "tests/test_bags.lua"
            tests.write_text(tests.read_text().replace('    ctx.slash("/hello")', '''
    ctx.eq(HelloCTDB.bags, 1, "early")
    ctx.slash("/hello")'''))
            core = addon / "Core.lua"
            core.write_text(core.read_text().replace('    print("HelloCT:',
                '    CheckThat.Snapshot("HelloCT", "last", {count=count})\n    print("HelloCT:'))
            plan = ct.merge_sections(ct.load_yaml(addon / "plans/hello.yaml"))
            first, last = plan["sections"][0]["steps"]
            background = dict(id="early", background=True, auto=True, action={"kind": "manual"},
                              assertions=first["assertions"])
            cards = [dict(step=first, check="reset facts"), dict(step=last, check="facts"),
                     dict(step=background, check="early")]
            requirements = ct.scenario_requirements(str(addon / "tests/scenarios.json"))
            requirements["era"]["report"].append("early")
            def run():
                got = ct.addon_tests(str(addon), client="era", check_scenarios=requirements,
                                     checkpoints={"era": {"report": dict(plan=plan, cards=cards)}})
                return next(r for r in got["results"] if r.get("scenario") == "report")
            result = run()
            self.assertTrue(result["ok"], result["detail"])
            last["assertions"].append(dict(kind="snapshot", addon="HelloCT", key="last", path="count", op="eq", value=1))
            result = run()
            self.assertTrue(result["ok"], result["detail"])
            last["assertions"][-1]["value"] = 2
            self.assertIn("hello.bags", run()["detail"])

    def test_package_policy_requires_each_client_card_and_detected_control(self):
        def check():
            verify_toolkit.check_plan_receipt(receipt, "abc", ["a"], ["counter"], (1, 0), "a")
        def client():
            return dict(cards=[dict(id="a", observed=True, test="a test", live="Review clipping")],
                        offline=True, controls={"counter": "detected"},
                        route=dict(actions=1, reloads=0, changes=0, swaps=0, reopens=0, problems=[]))
        item = dict(flow=True, digest="abc", clients={"era": client(), "forever": client()})
        receipt = dict(ready=True, problems=[], plans=[item])
        check()
        for change in (dict(cards=[]), dict(cards=[dict(id="a", test="a test", live="Review clipping")]),
                       dict(controls={"counter": "survived"}), dict(route=dict(reopens=1)), dict(offline=False)):
            item["clients"]["era"] = dict(client(), **change)
            with self.subTest(change=change), self.assertRaises(SystemExit):
                check()
        del item["clients"]["era"]
        with self.assertRaises(SystemExit):
            check()

    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_actual_facts_are_checked_in_action_windows(self):
        plan = ct.merge_sections(ct.load_yaml(HELLO / "plans/hello.yaml"))
        requirements = ct.scenario_requirements(HELLO / "tests/scenarios.json")
        steps = plan["sections"][0]["steps"]
        def run():
            watch = {"era": {"report": dict(plan=plan, cards=[
                dict(step=steps[0], check="reset facts"), dict(step=steps[1], check="facts")])}}
            got = ct.addon_tests(str(HELLO), client="era", check_scenarios=requirements, checkpoints=watch)
            return next(r for r in got["results"] if r.get("scenario") == "report")
        self.assertEqual(run()["observed"], ["hello.version", "hello.bags"])
        assertion = steps[1]["assertions"][0]
        for patch in ({"value": 2}, {"addon": "OtherAddon"}, {"op": "eq", "value": 0}):
            with self.subTest(patch=patch):
                original = dict(assertion)
                assertion.update(patch)
                result = run()
                self.assertFalse(result["ok"])
                self.assertIn("hello.bags", result["detail"])
                assertion.update(original)
        steps[1]["action"]["commands"] = ["/hello reset"]
        self.assertIn("hello.bags: expected command", run()["detail"])

    def test_missing_client_replay(self):
        source = ct.load_yaml(HELLO / "plans/hello.yaml")
        with tempfile.TemporaryDirectory() as folder:
            artifact = Path(folder) / "hello.ct"
            pc.artifact(artifact, ct.encode(ct.merge_sections(source)))
            missing = argparse.Namespace(returncode=0, stdout="replay ok\n", stderr="")
            with patch.object(ct, "run_luajit", return_value=missing):
                status, trace = ct.replay_flow(source, verify_version="0.1.0", artifact=artifact)
            self.assertIn("hello.bags", trace)
            self.assertNotEqual(status, 0)

    def test_stale_import_is_never_silently_replaced(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d, "hello.ct")
            pc.artifact(path, "first")
            with self.assertRaisesRegex(ValueError, "stale"):
                pc.artifact(path, "second")
            self.assertEqual(path.read_text().strip(), "first")

    def test_step_requires_a_named_checked_boundary(self):
        plan, cards = fixture("here")
        row = {"scenario": "flow", "check": "measured", "place": "here"}
        requirements = {"flow": ["measured"]}
        with self.assertRaisesRegex(ValueError, "a.*check"):
            pc.bind(plan, pc.steps(plan, cards, "era"), requirements, set())
        cards["a"] = row
        with self.assertRaisesRegex(ValueError, "negative control"):
            pc.bind(plan, pc.steps(plan, cards, "era"), requirements, set())
        self.assertIn("flow", pc.bind(plan, pc.steps(plan, cards, "era"), requirements, {"flow"}))
