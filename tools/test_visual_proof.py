"""Proof inventory tests never launch Chromium."""
from pathlib import Path
import shutil
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

import plan_check
from plan_check import steps
from visual.assets import Assets
from visual.proof import Proof as BrowserProof, obligations, reconcile, junit


class Proof(unittest.TestCase):
    def setUp(self):
        self.visual = {"target":"banner", "at":"after", "checks":[{"id":"title","kind":"fits"}]}
        self.cards = {"era":[{"id":"show","scenario":"demo","check":"text"}]}
        self.plan = {"ct":2, "sections":[{"steps":[{"id":"show","visual":self.visual}]}]}

    def test_junit_never_reports_an_empty_or_unfinished_run_as_green(self):
        for plan in ({}, {"visual":{"cases":[]}}):
            suite = ET.fromstring(junit(dict(ready=False,plans=[plan])))
            self.assertEqual(suite.get("failures"),"1")
        case = dict(client="era", scenario="demo", card="show", status="incomplete",
                    detail="a private label", checks=[])
        report = dict(ready=False, plans=[dict(visual={"cases":[case],"complete":True,"expected":1})])
        suite = ET.fromstring(junit(report))
        self.assertEqual(suite.get("failures"), "1")
        self.assertNotIn("private label", junit(report))
        case["status"] = "pass"
        self.assertEqual(ET.fromstring(junit(report)).get("failures"), "1")
        report["ready"] = True
        self.assertEqual(ET.fromstring(junit(report)).get("failures"), "0")

    def test_each_client_requires_evidence(self):
        self.cards["forever"] = []
        with self.assertRaisesRegex(ValueError, "forever"):
            obligations(self.plan, self.cards)
        del self.cards["forever"]
        self.plan["sections"][0]["steps"][0]["visual"] = {"exclude":"nonvisual"}
        with self.assertRaisesRegex(ValueError, "era"):
            obligations(self.plan, self.cards)

    def test_card_inventory_matches_compiled_route(self):
        second = dict(id="second", clients=["classic-era"], visual=self.visual)
        self.plan["sections"][0].update(id="demo")
        self.plan["sections"][0]["steps"].append(second)
        review = {sid: {"place":"here","scenario":"demo","check":"text"} for sid in ("show", "second")}
        rows = {client: steps(self.plan, review, client) for client in ("era", "forever")}
        self.assertEqual(len(obligations(self.plan, rows)), 3)
        for altered in (rows["era"][:1], rows["era"] + [dict(rows["era"][0], scenario="other")]):
            with self.assertRaisesRegex(ValueError, "era"):
                obligations(self.plan, dict(rows, era=altered))

    def test_junit_rejects_missing_or_repeated_card_inventory(self):
        case = dict(client="era", scenario="demo", card="show", status="pass")
        good = dict(visual=dict(complete=True, expected=1, cases=[case]))
        for visual in ({}, dict(complete=False, expected=1, cases=[case]),
                       dict(complete=True, expected=2, cases=[case]),
                       dict(complete=True, expected=2, cases=[case,case])):
            with self.subTest(visual=visual):
                receipt = dict(ready=True, plans=[good, dict(visual=visual)])
                self.assertGreater(int(ET.fromstring(junit(receipt)).get("failures")), 0)

    def test_editing_only_the_addon_xml_invalidates_a_run(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name in ("plan.yaml", "plan.review.json", "plan.ct", "Panel.xml"):
                (root / name).write_text("original")
            args = SimpleNamespace(addon=root, visual_profile="synthetic", hooks=None, scenarios=None, faults=None)
            item = dict(plan=root / "plan.yaml", artifact=root / "plan.ct")
            proof = BrowserProof(args, obligations(self.plan, self.cards), item, ())
            (root / "Panel.xml").write_text("changed")
            with self.assertRaisesRegex(ValueError, "input changed"):
                proof.finish()
            self.assertFalse(item["visual"]["complete"])

    def project(self, directory):
        root = Path(directory) / "Demo"
        root.mkdir()
        for name in ("plan.yaml", "plan.review.json", "plan.ct"):
            (root / name).write_text("original")
        args = SimpleNamespace(addon=root, visual_profile="local", hooks=None, scenarios=None,
                               faults=None, art=Path(directory) / "extract", wow=None, out=None)
        def start():
            item = dict(plan=root / "plan.yaml", artifact=root / "plan.ct")
            return BrowserProof(args, obligations(self.plan, self.cards), item, ())
        return args, start

    @unittest.skipUnless(shutil.which("luajit"), "needs the TOC reader")
    def test_only_active_dependencies_and_shared_sources_affect_the_proof(self):
        with tempfile.TemporaryDirectory() as directory:
            args, start = self.project(directory)
            (args.addon / "Demo.toc").write_text("## Interface: 11509\n## OptionalDeps: A, Absent\n")
            a, b = Path(directory) / "A", Path(directory) / "B"
            a.mkdir()
            b.mkdir()
            (a / "A_Vanilla.toc").write_text("## Dependencies: B\n")
            other = a / "A_Camelot.toc"
            other.write_text("## Dependencies: Other\n")
            (b / "B.toc").write_text("## Dependencies: A\nPanel.xml\n")
            xml, lua, shared = b / "Panel.xml", b / "Style.lua", Path(directory) / "Shared.lua"
            xml.write_text('<Ui><Script file="Style.lua"/><Script file="../Shared.lua"/></Ui>')
            for path in (lua, shared):
                path.write_text("local width = 55")
            proof = start()
            other.write_text("## Dependencies: SomethingElse")
            for path in (lua, xml, shared):
                with self.subTest(path=path.name):
                    original = path.read_text()
                    path.write_text(original + "\n")
                    with self.assertRaisesRegex(ValueError, "input changed"):
                        proof.finish()
                    path.write_text(original)
            self.assertEqual(start().item["visual"]["inputs"], proof.item["visual"]["inputs"])
            (a / "A_Vanilla.toc").write_text("## Dependencies: B\n## OptionalDeps: C\n")
            with self.assertRaisesRegex(ValueError, "input changed"):
                proof.finish()

    def test_inputs_must_stay_fixed_from_flow_through_final_controls(self):
        for phase in ("flow", "controls"):
            with self.subTest(phase=phase), tempfile.TemporaryDirectory() as directory:
                args, _ = self.project(directory)
                args.visual, args.ui_source = True, False
                args.plans, args.jobs = [args.addon / "plan.yaml"], 1
                item = dict(plan=str(args.plans[0]), artifact=str(args.addon / "compiled.ct"),
                            clients={"era": {"version": "1"}})
                review = ({}, self.plan, {}, self.cards, item)
                path = args.addon / "Panel.xml"
                path.write_text("<Ui/>")
                def update(stage):
                    if phase == stage:
                        path.write_text("<Ui> </Ui>")
                    return 0, ""
                with patch.object(plan_check, "prepare", return_value=review), \
                     patch.object(plan_check, "check_routes"), \
                     patch.object(plan_check.ct, "replay_flow", side_effect=lambda *a, **kw: update("flow")), \
                     patch.object(plan_check, "verify_behavior", side_effect=lambda *a, **kw: update("controls")):
                    with self.assertRaisesRegex(ValueError, "input changed"):
                        plan_check.run(args, {"problems":[]})

    def test_external_font_invalidates_the_final_result(self):
        with tempfile.TemporaryDirectory() as directory:
            args, start = self.project(directory)
            font = args.art / "Fonts" / "Demo.ttf"
            font.parent.mkdir(parents=True)
            font.write_bytes(b"first")
            row = dict(scenario="demo", label="show", name="test", build="71313", time=0,
                       scene={"nodes":[dict(font="Fonts/Demo.ttf")]}, targetId=1)
            def observe_font():
                proof = start()
                assets = Assets(args.addon, art=args.art)
                self.addCleanup(assets.close)
                with patch("visual.proof.subprocess.run") as run, patch("visual.assets._cached", return_value=("font/ttf", b"converted")):
                    run.return_value.returncode = 0
                    run.return_value.stdout = '{"checks":[{"id":"title","status":"pass"}]}'
                    proof.observe(dict(client="era",file="test.lua"), row, assets)
                return proof
            proof = observe_font()
            self.assertEqual(proof.observations[0]["card"], "show")
            self.assertEqual(proof.observations[0]["scenario"], "demo")
            font.write_bytes(b"other")
            with self.assertRaisesRegex(ValueError, "input changed"):
                proof.finish()
            self.assertFalse(proof.item["visual"]["complete"])
            other = observe_font()
            other.finish()
            font.write_bytes(b"first")
            proof.finish()
            self.assertNotEqual(proof.item["visual"]["inputs"], other.item["visual"]["inputs"])

    def test_dynamic_dependency_names_cannot_supply_paths(self):
        with tempfile.TemporaryDirectory() as directory:
            _, start = self.project(directory)
            proof = start()
            for name in ("", None, "./Hidden", r"..\Unrelated", "C:Outside", "Bad\0File"):
                with self.subTest(name=name), self.assertRaisesRegex(ValueError, "Invalid load-on-demand"):
                    proof.dependency("era", name)

    def test_one_observation_cannot_pass_twice(self):
        expected = obligations(self.plan, self.cards)
        seen = dict(client="era", scenario="demo", card="show", name="t", targetId=44,
                    checks=[dict(id="title", status="pass", detail="fits")])
        trace = dict(kind="verified", label="show", scenario="demo", targetId=44)
        run = dict(client="era", name="t", steps=[trace, dict(kind="end")])
        self.assertEqual(reconcile(expected,[seen],[run])[0]["status"],"pass")
        for received, runs in (([],[run]),([seen,seen],[run]),([seen],[]),([seen],[run,run]),
                               ([seen],[run,dict(run,name="duplicate test")]),
                               ([dict(seen,targetId=45)],[run]),([dict(seen,checks=[])],[run])):
            self.assertNotEqual(reconcile(expected,received,runs)[0]["status"],"pass")

    def test_checkpoint_does_not_certify_interrupted_or_wrong_build_run(self):
        expected = obligations(self.plan, self.cards)
        seen = dict(client="era", scenario="demo", card="show", name="t", build="71313", targetId=44,
                    checks=[dict(id="title", status="pass", detail="fits")])
        ack = dict(kind="verified", label="show", scenario="demo", targetId=44)
        end = dict(kind="end")
        run = dict(client="era", name="t", build="71313", steps=[ack, end])
        for invalid in (dict(run, steps=[ack]), dict(run, steps=[ack, dict(kind="failure")]),
                        dict(run, steps=[end, ack]), dict(run, build="old")):
            with self.subTest(run=invalid):
                self.assertEqual(reconcile(expected, [seen], [invalid])[0]["status"], "incomplete")
        self.assertEqual(reconcile(expected, [seen], [run])[0]["status"], "pass")

    def test_no_implied_click_or_callback(self):
        self.visual["input"]={"id":"hit","callbacks":1}
        expected = obligations(self.plan, self.cards)
        seen = dict(client="era", scenario="demo", card="show", name="t", targetId=44,
                    checks=[dict(id="title", status="pass", detail="fits")])
        trace = dict(kind="verified",label="show",scenario="demo",targetId=44,callbacks=1)
        def status():
            return reconcile(expected,[seen],[dict(client="era",name="t",steps=[trace,dict(kind="end")])])[0]["status"]
        self.assertNotEqual(status(),"pass")
        seen["event"]={"op":"click","id":44,"x":6,"y":8,"button":"LeftButton"}
        self.assertEqual(status(),"pass")
        trace["callbacks"]=2
        self.assertNotEqual(status(),"pass")

    def test_render_fault_stays_visible_after_lua_aborts(self):
        expected=obligations(self.plan,self.cards)
        seen=dict(client="era",scenario="demo",card="show",name="t",targetId=44,
                  checks=[dict(id="title",status="fail",detail="clipped")])
        self.assertEqual(reconcile(expected,[seen],[])[0]["status"],"fail")
        seen["checks"][0]["status"]="incomplete"
        self.assertEqual(reconcile(expected,[seen],[])[0]["status"],"incomplete")
