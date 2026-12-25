"""ct test runs the compartment functions that a Forever TOC names (#1114)."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOC = """## Interface: 16001
## Title: Comp
## AddonCompartmentFunc: Comp_Click
## AddonCompartmentFuncOnEnter: Comp_Enter
## AddonCompartmentFuncOnLeave: Comp_Leave
Comp.lua
"""
ADDON = """Seen = {}
function Comp_Click(name, button) Seen[#Seen + 1] = "click " .. name .. " " .. tostring(button) end
function Comp_Enter(name, row) Seen[#Seen + 1] = "enter " .. name .. " " .. type(row) end
function Comp_Leave(name, row) Seen[#Seen + 1] = "leave " .. name .. " " .. type(row) end
"""
TESTS = """local ct = ...
ct.test("the TOC functions", function(ctx)
    ctx.eq(AddonCompartmentFrame:IsShown(), true)
    ctx.eq(tostring(AddonCompartmentFrame.Text:GetText()), "1")
    ctx.click("AddonCompartmentFrame")
    local row = AddonCompartmentFrame.menu.rows[1]
    ctx.eq(row.fontString:GetText(), "Comp")
    ctx.hover(row)
    ctx.leave(row)
    ctx.click(row, "RightButton")
    ctx.eq(table.concat(Seen, "|"), "enter Comp table|leave Comp table|click Comp RightButton")
end)
ct.test("the TOC functions run as insecure code", function(ctx)
    Comp_Click = function() Secure = issecure() end
    AddonCompartmentFrame:OpenMenu()
    AddonCompartmentFrame.menu.rows[1]:Click("LeftButton")
    ctx.eq(Secure, false)
end)
ct.test("closing the menu leaves the entry under the mouse, once", function(ctx)
    ctx.click("AddonCompartmentFrame")
    local row = AddonCompartmentFrame.menu.rows[1]
    ctx.hover(row)
    ctx.click(row)
    ctx.eq(AddonCompartmentFrame:IsMenuOpen(), false)
    ctx.eq(table.concat(Seen, "|"), "enter Comp table|click Comp LeftButton|leave Comp table")
end)
ct.test("SetOnEnter replaces the callback of a highlight button", function(ctx)
    local seen, entry = {}, nil
    MenuUtil.CreateContextMenu(UIParent, function(_, root)
        entry = root:CreateHighlightButton("x", function() end, "data", function(data) seen[#seen + 1] = data end)
    end)
    ctx.hover(entry.menu.rows[1])
    entry:SetOnEnter(function() seen[#seen + 1] = "second" end)
    ctx.hover(entry.menu.rows[1])
    ctx.eq(table.concat(seen, " "), "data second")
end)
"""


@unittest.skipUnless(shutil.which("luajit"), "luajit needed")
class AddonCompartment(unittest.TestCase):
    def test_toc_functions_get_the_addon_name(self):
        with tempfile.TemporaryDirectory() as d:
            addon = os.path.join(d, "Comp")
            os.makedirs(os.path.join(addon, "tests"))
            for name, text in (("Comp_Camelot.toc", TOC), ("Comp.lua", ADDON), ("tests/test_comp.lua", TESTS)):
                with open(os.path.join(addon, name), "w", encoding="utf-8") as f:
                    f.write(text)
            env = dict(os.environ, CT_UI_SOURCE_ERA="", CT_UI_SOURCE_FOREVER="")
            got = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "test", addon],
                                 capture_output=True, text=True, encoding="utf-8", env=env)
        self.assertEqual(got.returncode, 0, got.stdout + got.stderr)
        self.assertIn("4 passed, 0 failed", got.stdout)


if __name__ == "__main__":
    unittest.main()
