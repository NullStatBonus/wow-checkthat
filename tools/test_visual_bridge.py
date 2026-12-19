"""Real RowCheck scenario with local replies in place of Chromium."""
import json
from pathlib import Path
import shutil
import tempfile
from types import SimpleNamespace
import unittest

import ct
from visual.proof import Proof


class Replies(Proof):
    def __init__(self, addon):
        self.args = SimpleNamespace(addon=addon, wow=None, art=None)
        self.results = {}
        self.dynamic = {}

    def observe(self, job, row, assets):
        if row["label"] != "row.select":
            return {"op": "resume"}
        node = next(n for n in row["scene"]["nodes"] if n["id"] == row["targetId"])
        return dict(op="click", button="LeftButton", id=node["id"],
                    x=node["x"] + node["w"]/2, y=node["y"] + node["h"]/2)


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class Bridge(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.addon = shutil.copytree(Path(ct.ROOT) / "examples/RowCheck", Path(temp.name) / "RowCheck")
        self.core = self.addon / "Core.lua"
        self.test_file = self.addon / "tests/test_selection.lua"
        self.plan = ct.merge_sections(ct.load_yaml(self.addon / "plans/rendered.yaml"))

    def run_row(self, error=None, client="era"):
        review = json.loads((self.addon / "plans/rendered.review.json").read_text())["cards"]
        cards = [dict(step=s, check=review[s["id"]]["check"]) for s in self.plan["sections"][0]["steps"]]
        watch = {client: {"row.restore": dict(plan=self.plan, cards=cards)}}
        proof = Replies(self.addon)
        got = ct.addon_tests(str(self.addon), client=client, jobs=1, checkpoints=watch,
                             check_scenarios=watch, visual=proof)
        result, = got["results"]
        if error:
            self.assertFalse(result["ok"], error)
            self.assertIn(error, result["detail"])
        else:
            self.assertTrue(result["ok"], result.get("detail"))
        return proof

    def test_loaded_sibling_is_rechecked_even_without_a_toc_dependency(self):
        sibling = self.addon.parent / "Late"
        sibling.mkdir()
        (sibling / "Late_Vanilla.toc").write_text("## Interface: 11509\n## LoadOnDemand: 1\nPanel.lua\n")
        panel = sibling / "Panel.lua"
        panel.write_text('local _, ns = ...; ns.loaded = true')
        self.test_file.write_text(self.test_file.read_text().replace(
            '    ctx.run("start"', '    assert(C_AddOns.LoadAddOn("Late"))\n    ctx.run("start"', 1))
        proof = self.run_row()
        self.assertIn(("era", "Late"), proof.dynamic)
        proof.check_dynamic()
        panel.write_text('local _, ns = ...; ns.loaded = false')
        with self.assertRaisesRegex(ValueError, "input changed"):
            proof.check_dynamic()

    def test_hook_alone(self):
        # HookScript on an empty slot becomes the primary. Drop an existing
        # primary during dispatch while retaining its separately registered hook.
        self.core.write_text(self.core.read_text().replace('ns.selectLast:SetScript("OnClick", function()',
            '''ns.selectLast:SetScript("OnClick", function() end)
ns.selectLast:SetScript("OnMouseDown", function(self) self.scripts.OnClick = nil end)
ns.selectLast:HookScript("OnClick", function()'''))
        self.run_row("primary OnClick")

    def test_handler_replaced_on_down(self):
        with self.core.open("a") as f:
            f.write('''\nns.selectLast:SetScript("OnMouseDown", function(self)
    local old = self:GetScript("OnClick")
    self:SetScript("OnClick", function(...) old(...) end)
end)
''')
        self.run_row("primary OnClick")

    def test_nested_native_click(self):
        self.core.write_text(self.core.read_text().replace('    RowCheckDB.selected = 12',
            '    ns.check:Click()\n    RowCheckDB.selected = 12', 1)
            .replace('ns.check:SetScript("OnClick", reportPosition)',
                     'ns.check:SetScript("OnClick", function() end)'))
        self.run_row("uncorrelated click")

    def test_nested_native_click_on_bound_frame(self):
        self.core.write_text(self.core.read_text().replace('    RowCheckDB.selected = 12',
            '''    local old = ns.selectLast:GetScript("OnClick")
    ns.selectLast:SetScript("OnClick", function() end)
    ns.selectLast:Click()
    ns.selectLast:SetScript("OnClick", old)
    RowCheckDB.selected = 12''', 1))
        self.run_row("uncorrelated click")

    def test_native_click_before_checkpoint(self):
        self.test_file.write_text(self.test_file.read_text().replace('    local driven =',
            '''    local click = ctx.ns.selectLast:GetScript("OnClick")
    ctx.ns.selectLast:SetScript("OnClick", function() end)
    ctx.ns.selectLast:Click()
    ctx.ns.selectLast:SetScript("OnClick", click)
    local driven ='''))
        self.run_row("direct click before reviewed input")

    def test_already_selected(self):
        self.core.write_text(self.core.read_text().replace('    RowCheckDB.selected = 12',
            'end)\nlocal function alreadySelected()\n    RowCheckDB.selected = 12', 1)
            .replace('end)\nlocal function reportPosition', 'end\nlocal function reportPosition')
            .replace('panel:Show()', 'panel:Show()\n            if not RowCheckDB.selected then alreadySelected() end'))
        self.run_row("no observed effect")

    def test_facts_only(self):
        self.core.write_text(self.core.read_text().replace("RowCheckDB or {}", "RowCheckDB or { selected = 12 }"))
        self.run_row()

    def test_visible_only(self):
        core = self.core.read_text()
        facts = core[core.index('    CheckThat.Report(addon, "version"'):core.index('end)\nlocal function reportPosition')]
        self.core.write_text(core.replace(facts, '').replace('panel:Show()',
            'panel:Show()\nif not RowCheckDB.selected then RowCheckDB.selected = 12\n' + facts + 'RowCheckDB.selected = nil end'))
        self.run_row()

    def test_inset_overlap(self):
        with self.core.open("a") as f:
            f.write('''\nlocal blocker = CreateFrame("Frame", nil, panel)
blocker:SetSize(20, 20)
blocker:SetFrameLevel(99)
blocker:SetPoint("CENTER", ns.selectLast, "CENTER", 30, 0)
blocker:EnableMouse(true)
blocker:SetHitRectInsets(-25, 0, 0, 0)
''')
        self.run_row("Pointer target is obscured", client="forever")

    def test_forever_alpha_cover_blocks_pointer(self):
        with self.core.open("a") as f:
            f.write("""
local cover = CreateFrame("Frame", nil, panel)
cover:SetAllPoints(ns.selectLast)
cover:SetFrameLevel(99)
cover:EnableMouse(true)
cover:SetAlpha(0)
""")
        self.run_row("Pointer target is obscured", client="forever")

    def test_forever_passive_cover_passes_pointer(self):
        with self.core.open("a") as f:
            f.write("""
local cover = CreateFrame("Frame", nil, panel)
cover:SetAllPoints(ns.selectLast)
cover:SetFrameLevel(99)
cover:EnableMouse(false)
""")
        self.run_row(client="forever")

    def test_forever_positive_inset_passes_pointer(self):
        with self.core.open("a") as f:
            f.write("""
local cover = CreateFrame("Frame", nil, panel)
cover:SetSize(100, 20)
cover:SetPoint("CENTER", ns.selectLast, "CENTER", 40, 0)
cover:SetFrameLevel(99)
cover:EnableMouse(true)
cover:SetHitRectInsets(36, 0, 0, 0)
""")
        self.run_row(client="forever")

    def test_read_only_before(self):
        self.plan["sections"][0]["steps"][-1]["visual"]["at"] = "before"
        lines = self.test_file.read_text().splitlines()
        capture = next(line for line in lines if 'capture("row.restore"' in line)
        lines.remove(capture)
        index = next(i for i, line in enumerate(lines) if '"selection facts"' in line)
        lines.insert(index, capture)
        self.test_file.write_text("\n".join(lines))
        self.run_row()
        lines.insert(index+1, '    ctx.ns.last:Hide()')
        self.test_file.write_text("\n".join(lines))
        self.run_row("before checkpoint must match")
