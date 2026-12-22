"""Anchored dimensions reach AceGUI Fill before the capture uses the same geometry."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

import ct


ROOT = Path(__file__).resolve().parents[1]
TEST = r'''
local ct = ...
ct.test("anchored Ace fill", function(ctx)
    local parent = CreateFrame("Frame", "FillParent", UIParent)
    parent:SetSize(716, 556)
    parent:SetPoint("CENTER")
    local pane = CreateFrame("Frame", "FillPane", parent)
    pane:SetAllPoints(parent)
    local content = CreateFrame("Frame", "FillContent", pane)
    content:SetAllPoints(pane)
    content.obj = { LayoutFinished = function() end }
    local gui = LibStub("AceGUI-3.0")
    local child = gui:Create("ScrollFrame")
    child.frame:SetParent(content)
    gui:GetLayout("Fill")(content, { child })
    ctx.eq(child.content.original_width, 716, "AceGUI Fill uses the resolved width")
    ctx.eq(child.content.height, 556, "AceGUI Fill uses the resolved height")
    ctx.eq(child.frame:GetWidth(), 716)
    ctx.eq(child.scrollframe:GetWidth(), 716)
    if ctx.capture then ctx.capture("fill") end
end)
'''


@unittest.skipUnless(shutil.which("luajit"), "needs LuaJIT")
class VisualAnchorDimensions(unittest.TestCase):
    def test_fill_uses_resolved_dimensions_before_capture(self):
        with tempfile.TemporaryDirectory(prefix="ct-anchor-dimensions-") as directory:
            root = Path(directory)
            addon = root / "FillTest"
            addon.mkdir()
            # Keep this real third-party layout regression independent of CheckThat's renderer.
            shutil.copy(ROOT / "CheckThat/Libs/LibStub/LibStub.lua", addon)
            for file in ("AceGUI-3.0.lua", "AceGUIContainer-ScrollFrame.lua"):
                shutil.copy(ROOT / "tests/fixtures/AceFill" / file, addon)
            toc = "LibStub.lua\nAceGUI-3.0.lua\nAceGUIContainer-ScrollFrame.lua\n"
            (addon / "FillTest_Vanilla.toc").write_text("## Interface: 11509\n" + toc)
            (addon / "FillTest_Camelot.toc").write_text("## Interface: 16001\n" + toc)
            tests = root / "tests"
            tests.mkdir()
            (tests / "test_fill.lua").write_text(TEST)

            def exercise(client):
                out = root / client
                cmd = [sys.executable, "tools/ct.py", "test", str(addon), "--tests", str(tests),
                       "--client", client, "--name", "anchored Ace fill"]
                if os.environ.get("CT_UI_SOURCE_" + client.upper()):
                    cmd.append("--ui-source")
                for options in ([], ["--render", str(out)]):
                    result = subprocess.run(cmd + options, cwd=ROOT, capture_output=True, text=True, timeout=60)
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                run = json.loads((out / "scenes.json").read_bytes())["runs"][0]
                step = next(s for s in run["steps"] if s.get("label") == "fill")
                nodes = run["scenes"][step["scene"]]["nodes"]
                pane = next(n for n in nodes if n.get("name") == "FillPane")
                content = next(n for n in nodes if n.get("name") == "FillContent")
                frame = next(n for n in nodes if n.get("parent") == content["id"])
                scroll = next(n for n in nodes if n.get("kind") == "ScrollFrame"
                              and n.get("parent") == frame["id"])
                self.assertEqual((pane["w"], pane["h"]), (716, 556))
                self.assertEqual(scroll["w"], pane["w"])

            ct.by_client(("era", "forever"), exercise)
