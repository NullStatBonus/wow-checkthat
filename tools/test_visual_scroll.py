"""Scroll-child anchors must agree with the simulator's cursor rectangle."""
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
ct.test("scroll child anchors", function(ctx)
    local function viewport(name, x)
        local f = CreateFrame("ScrollFrame", name, UIParent)
        f:SetSize(120, 60)
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -50)
        return f
    end
    local scroll = viewport("AnchoredViewport", 40)
    local edit = CreateFrame("EditBox", "AnchoredEditor", scroll)
    edit:EnableMouse(true)
    edit:SetText("Anchored")
    scroll:SetScrollChild(edit) -- it removes the anchors of the child (measured), so they come after it
    edit:SetAllPoints()
    ctx.moveCursor(edit)
    ctx.ok(edit:IsMouseMotionFocus())
    local plain = viewport("PlainViewport", 240)
    local content = CreateFrame("Frame", "PlainContent", plain)
    content:SetSize(120, 200)
    plain:SetScrollChild(content)
    plain:SetVerticalScroll(30)
    local draft = CreateFrame("EditBox", "MultilineEditor", content)
    draft:SetAllPoints()
    draft:SetMultiLine(true)
    draft:SetText(string.rep("Az19+/", 21))
    local offset = viewport("OffsetViewport", 440)
    local anchored = CreateFrame("Frame", "OffsetContent", offset)
    anchored:SetSize(200, 200)
    offset:SetScrollChild(anchored)
    anchored:ClearAllPoints()
    anchored:SetPoint("TOPLEFT", offset, "TOPLEFT", 7, -5)
    offset:SetHorizontalScroll(8)
    offset:SetVerticalScroll(30)
    if ctx.capture then ctx.capture("ready") end
end)
'''


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class ScrollCapture(unittest.TestCase):
    def test_anchored_editor_and_unanchored_scrolled_content(self):
        with tempfile.TemporaryDirectory() as directory:
            temp = Path(directory)
            (temp / "test_scroll.lua").write_text(TEST)
            result = subprocess.run([
                sys.executable, "tools/ct.py", "test", "examples/HelloCT",
                "--tests", str(temp), "--name", "scroll child anchors",
                "--client", "both", "--render", str(temp / "render"),
            ], cwd=ROOT, capture_output=True, text=True, timeout=45,
               env=dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER=""))
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            data = json.loads((temp / "render/scenes.json").read_text())
            self.assertEqual({r["client"] for r in data["runs"]}, {"era", "forever"})
            for run in data["runs"]:
                with self.subTest(client=run["client"]):
                    step = next(s for s in run["steps"] if s["label"] == "ready")
                    nodes = {n.get("name"): n for n in run["scenes"][step["scene"]]["nodes"]}
                    def rect(name):
                        return [nodes[name][k] for k in ("x", "y", "w", "h")]

                    self.assertEqual(rect("AnchoredEditor"), rect("AnchoredViewport"))
                    self.assertEqual(nodes["AnchoredEditor"]["clip"], rect("AnchoredViewport"))
                    self.assertFalse(nodes["AnchoredEditor"]["wrap"])
                    self.assertTrue(nodes["MultilineEditor"]["wrap"])
                    self.assertEqual(nodes["MultilineEditor"]["text"], "Az19+/" * 21)
                    self.assertEqual(nodes["MultilineEditor"]["clip"], rect("PlainViewport"))
                    self.assertEqual(rect("PlainContent"), [240, 20, 120, 200])
                    self.assertEqual(nodes["PlainContent"]["clip"], rect("PlainViewport"))
                    self.assertEqual(rect("OffsetContent"), [439, 25, 200, 200])
                    self.assertEqual(nodes["OffsetContent"]["clip"], rect("OffsetViewport"))


if __name__ == "__main__":
    unittest.main()
