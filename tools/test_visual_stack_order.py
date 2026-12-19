"""Match captured paint order to the fake client's overlapping frame order."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
TEST = '''
local ct = ...
ct.test("stack order", function(ctx)
    local function branch(name, sub)
        local f = CreateFrame("Frame", name, UIParent)
        f:SetFrameStrata("DIALOG")
        f:SetSize(260,140)
        f:SetPoint("CENTER")
        local t = f:CreateTexture(nil,"BACKGROUND")
        t:SetAllPoints(f)
        t:SetColorTexture(sub/2,0,0,1)
        local child = CreateFrame("Button",name.."Child",f)
        child:SetAllPoints(f)
        child:EnableMouse(true)
        local texture = child:CreateTexture(nil,"ARTWORK")
        texture:SetDrawLayer("ARTWORK",sub)
        texture:SetAllPoints(child)
        texture:SetColorTexture(0,sub/2,0,1)
        local upper = child:CreateTexture(nil,"ARTWORK")
        upper:SetDrawLayer("ARTWORK",sub+2)
        upper:SetAllPoints(child)
        upper:SetColorTexture(0,0,sub/2,1)
        return f,child
    end
    local a,ac = branch("OrderA",1)
    local b,bc = branch("OrderB",2)
    ctx.moveCursor(ac)
    ctx.ok(bc:IsMouseMotionFocus(),"newer child is on top")
    ctx.capture("initial")
    ctx.capture("unchanged")
    a:Raise()
    ctx.ok(ac:IsMouseMotionFocus(),"raised parent moves branch")
    ctx.capture("raised")
    a:Lower()
    ctx.ok(bc:IsMouseMotionFocus(),"lowered parent moves branch")
    ctx.capture("lowered")
    ac:SetFrameLevel(bc:GetFrameLevel()+1)
    b:Raise()
    ctx.ok(ac:IsMouseMotionFocus(),"explicit level precedes stack")
    ctx.capture("higher level")
    bc:SetFrameStrata("TOOLTIP")
    a:Raise()
    ctx.ok(bc:IsMouseMotionFocus(),"explicit strata precedes stack")
    ctx.capture("higher strata")
end)
'''


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class VisualStackOrder(unittest.TestCase):
    def test_owner_order_and_capture_deduplication(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "test_stack_order.lua").write_text(TEST)
            out = root / "rendered"
            env = dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
            result = subprocess.run([sys.executable, "tools/ct.py", "test", "examples/HelloCT",
                                     "--tests", root, "--client", "both", "--strict", "--render", out],
                                    capture_output=True, text=True, cwd=ROOT, env=env, timeout=45)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            runs = json.loads((out / "scenes.json").read_bytes())["runs"]
            self.assertEqual({r["client"] for r in runs}, {"era", "forever"})
            for run in runs:
                with self.subTest(client=run["client"]):
                    steps = {s["label"]: s["scene"] for s in run["steps"]}
                    self.assertEqual(steps["initial"], steps["unchanged"])
                    self.assertNotEqual(steps["initial"], steps["raised"])
                    self.assertNotEqual(steps["raised"], steps["lowered"])
                    def state(label):
                        return run["scenes"][steps[label]]["nodes"]
                    def named(scene, name):
                        return next(n for n in scene if n.get("name") == name)
                    before = state("initial")
                    self.assertLess(named(before, "OrderAChild")["stack"], named(before, "OrderBChild")["stack"])
                    for label, front in (("raised", "A"), ("lowered", "B")):
                        scene = state(label)
                        back = "B" if front == "A" else "A"
                        for suffix in ("", "Child"):
                            a = named(scene, "Order"+front+suffix)
                            b = named(scene, "Order"+back+suffix)
                            self.assertGreater(a["stack"], b["stack"])
                            self.assertEqual(a["id"], named(before, a["name"])["id"])
                            for owner in (a,b):
                                regions = [n for n in scene if n.get("parent")==owner["id"] and n["kind"]=="Texture"]
                                self.assertTrue(regions)
                                self.assertEqual({r["stack"] for r in regions}, {owner["stack"]})
                                self.assertEqual({r["layer"] for r in regions}, {"ARTWORK" if suffix else "BACKGROUND"})
                                if suffix:
                                    sub = 1 if "OrderA" in owner["name"] else 2
                                    self.assertEqual(sorted(r["sub"] for r in regions), [sub,sub+2])
                    scene = state("higher level")
                    self.assertGreater(named(scene, "OrderAChild")["level"], named(scene, "OrderBChild")["level"])
                    scene = state("higher strata")
                    self.assertEqual(named(scene, "OrderBChild")["strata"], "TOOLTIP")
