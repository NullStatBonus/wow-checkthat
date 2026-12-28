"""Exercise the opt-in runner on real Lua tests without requiring Chromium."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from visual.live import scene_hash, validate
from visual.session import Session

ROOT = Path(__file__).resolve().parents[1]
needs_luajit = unittest.skipUnless(shutil.which("luajit"), "needs luajit")
TEST = r'''
local ct = ...
ct.test("scene", function(ctx)
    local b=CreateFrame("Button","VisualTestButton",UIParent)
    b:SetSize(100,30)
    b:SetPoint("TOPLEFT",UIParent,"TOPLEFT",40,-60)
    b:SetText("Press </script><script>bad()</script>")
    b:SetScript("OnClick",function() b:SetText("clicked") end)
    local f=b:CreateTexture(nil,"BACKGROUND")
    f:SetAllPoints(b)
    f:SetColorTexture(1,0.5,0,0.25)
    local icon=b:CreateTexture(nil,"ARTWORK")
    icon:SetAllPoints(b)
    icon:SetAtlas("128-RedButton-ArrowDown")
    local line=b:CreateLine(nil,"OVERLAY")
    line:SetStartPoint("TOPLEFT",b,2,-4)
    line:SetEndPoint("BOTTOMRIGHT",b,-2,4)
    line:SetThickness(2)
    line:SetColorTexture(1,1,1,1)
    local fired=0
    C_Timer.After(0.1,function() fired=fired+1 end)
    local handled=ctx.capture and ctx.capture("ready")
    if not handled then ctx.click(b) end
    ctx.eq(b:GetText(),"clicked","same tick")
    ctx.advance(0.25)
    ctx.eq(fired,1,"timers")
    b:Hide()
    ctx.ok(not b:IsVisible(),"hidden")
end)
'''


class VisualSession(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.temp = Path(tmp.name)
        self.test = self.temp / "test_scene.lua"
        self.test.write_text(TEST)
        self.out = self.temp / "output"

    def cli(self, *options, code=0):
        result = subprocess.run([sys.executable, "tools/ct.py", "test", "examples/HelloCT", "--tests", self.temp,
                                 "--client", "era", "--name", "scene", *options],
                                capture_output=True, text=True, cwd=ROOT, timeout=45)
        self.assertEqual(result.returncode, code, result.stdout + result.stderr)
        return result.stdout

    def capture(self, *options, code=0):
        self.cli("--render", self.out, *options, code=code)
        return json.loads((self.out / "scenes.json").read_bytes())["runs"][0]

    @needs_luajit
    def test_timeline(self):
        ordinary = self.cli("--format", "json")
        self.assertFalse(self.out.exists())
        rendered = self.cli("--format", "json", "--render", self.out, "--capture-interval", "125")
        self.assertEqual(json.loads(ordinary)["tests"], json.loads(rendered)["tests"])
        data = json.loads((self.out / "scenes.json").read_bytes())
        self.assertEqual(data["format"], 1)
        self.assertNotIn("</script><script>bad()", (self.out / "index.html").read_text())
        run = data["runs"][0]
        self.assertEqual([s["kind"] for s in run["steps"]],
                         ["checkpoint","assert","interval","interval","assert","assert","end"])
        self.assertEqual(len(run["scenes"]), 3)
        def button(scene):
            return next(n for n in scene["nodes"] if n.get("name") == "VisualTestButton")
        for scene in run["scenes"]:
            ids = {n["id"] for n in scene["nodes"]}
            self.assertTrue(all(n["parent"] in ids for n in scene["nodes"] if "parent" in n))
        a,b,c = map(button, run["scenes"])
        self.assertEqual(a.get("parentName"), "UIParent")
        self.assertEqual((a["x"], a["y"], a["w"], a["h"]), (40,60,100,30))
        self.assertEqual(a["id"], b["id"])
        self.assertTrue(any(n.get("line") == [2,2,98,24,2] for n in run["scenes"][0]["nodes"]))
        self.assertEqual(b["text"], "clicked")
        self.assertFalse(c["shown"])
        self.assertTrue(any(n.get("atlas") == "128-RedButton-ArrowDown" and "uv" in n
                            for n in run["scenes"][0]["nodes"]))
        self.assertTrue(any(n.get("color") == [1,0.5,0,0.25] and n.get("parent")==a["id"]
                            for n in run["scenes"][0]["nodes"]))

    @needs_luajit
    def test_forever_scroll_text_preserves_both_lines(self):
        # In the native panel the scroll offset hides most of line one, leaving line two visible.
        result = subprocess.run([sys.executable, "tools/ct.py", "test", "tests/visual-calibration",
                                 "--client", "forever", "--strict", "--render", self.out],
                                capture_output=True, text=True, cwd=ROOT, timeout=45)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        run = json.loads((self.out / "scenes.json").read_bytes())["runs"][0]
        step = next(s for s in run["steps"] if s.get("label") == "ready")
        scene = run["scenes"][step["scene"]]
        self.assertAlmostEqual(scene["pixelScale"], 1440 / 768)
        text = next(n for n in scene["nodes"] if n.get("text") == "Top edge\nLower edge")
        self.assertAlmostEqual(text["clip"][1] - text["y"], 8 * 0.64)
        self.assertAlmostEqual(text["h"], 2 * text["size"])
        self.assertIn("Estimated", text["approx"])
        tab = next(n for n in scene["nodes"] if n.get("text") == "Sample tab")
        self.assertIn("tab artwork", tab.get("approx", ""))
        if os.environ.get("CT_UI_SOURCE_FOREVER"):
            self.assertAlmostEqual(tab["size"], 10 * 0.64)  # NormalFont uses GameFontNormalSmall
            self.assertEqual([round(c * 255) for c in text["color"]], [255, 210, 0, 255])
            button = next(n for n in scene["nodes"] if n.get("text") == "Plain")
            parts = sorted((n for n in scene["nodes"] if n.get("parent") == button["id"]
                            and n.get("texture")), key=lambda n: n["x"])
            self.assertEqual([n.get("uv") for n in parts],
                             [[0, .09375, 0, .6875], [.09375, .53125, 0, .6875], [.53125, .625, 0, .6875]])

    @unittest.skipUnless(os.environ.get("CT_UI_SOURCE_ERA"), "pinned Era source required")
    @needs_luajit
    def test_era_tab_strips_follow_stock_sides_and_respect_replacement(self):
        self.test.write_text(r"""
local ct = ...
ct.test("scene", function(ctx)
    local tab = CreateFrame("Button", "EraTab", UIParent, "PanelTabButtonTemplate")
    tab:SetPoint("CENTER")
    tab:SetText("Sample tab")
    tab:Hide(); tab:Show()
    ctx.capture("initial")
    tab.Middle:SetAtlas("128-RedButton-ArrowDown", true)
    tab.Middle:SetSize(17, 18)
    ctx.capture("custom")
    ctx.eq(tab.Middle:GetHeight(), 18)
end)
""")
        run = self.capture("--strict")

        def parts(label):
            step = next(s for s in run["steps"] if s.get("label") == label)
            nodes = run["scenes"][step["scene"]]["nodes"]
            tab = next(n for n in nodes if n.get("name") == "EraTab")
            return [n for n in nodes if n.get("parent") == tab["id"] and n.get("atlas") and n["shown"]]

        initial = parts("initial")
        self.assertEqual(len(initial), 6)
        by_atlas = {n["atlas"]: n for n in initial}
        for state, y, height in (("tab", 45, 36), ("activetab", 1, 42)):
            center = by_atlas[f"_uiframe-{state}-center"]
            left = by_atlas[f"uiframe-{state}-left"]
            self.assertTrue(left["panelSlice"])
            self.assertAlmostEqual(center["h"], left["h"])
            self.assertAlmostEqual(center["x"], left["x"] + left["w"])
            self.assertEqual(center["uv"], [0, 1/64, y/256, (y+height)/256])
            self.assertIn("Inferred", center["approx"])
        custom = next(n for n in parts("custom") if n["atlas"] == "128-RedButton-ArrowDown")
        self.assertAlmostEqual(custom["h"], by_atlas["uiframe-tab-left"]["h"] / 2)
        self.assertNotIn("Inferred", custom.get("approx", ""))

    @unittest.skipUnless(os.environ.get("CT_UI_SOURCE_FOREVER"), "pinned Forever source required")
    @needs_luajit
    def test_forever_tab_artwork_observes_stock_visibility(self):
        self.test.write_text(r'''
local ct = ...
ct.test("scene", function(ctx)
    local p = CreateFrame("Frame", nil, UIParent)
    p:SetSize(520,402)
    p:SetPoint("CENTER")
    local tab = CreateFrame("Button", "VisualStockTab", p, "PanelTabButtonTemplate")
    tab:SetPoint("TOPLEFT", p, "TOPLEFT", 20,-20)
    tab:SetWidth(116)
    tab:SetText("Sample tab")
    p:Hide(); p:Show()
    ctx.capture("initial")
    PanelTemplates_DeselectTab(tab)
    local function unchanged()
        ctx.eq(tab.Left:GetAtlas(), nil)
        ctx.eq(tab.Left:GetHeight(), 0)
    end
    ctx.capture("inactive")
    unchanged()
    PanelTemplates_SelectTab(tab)
    ctx.capture("active")
    unchanged()
    tab.LeftActive:SetAtlas("128-RedButton-ArrowDown", true)
    tab.LeftActive:SetSize(17,18)
    tab:Enable()
    tab:SetNormalFontObject(GameFontNormal)
    ctx.capture("overridden")
    ctx.eq(tab.LeftActive:GetWidth(), 17)
end)
''')
        result = subprocess.run([sys.executable, "tools/ct.py", "test", "examples/HelloCT",
                                 "--tests", self.temp, "--client", "forever", "--strict",
                                 "--render", self.out], capture_output=True, text=True, cwd=ROOT, timeout=45)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        run = json.loads((self.out / "scenes.json").read_bytes())["runs"][0]
        def scene_parts(label):
            step = next(s for s in run["steps"] if s.get("label") == label)
            scene = run["scenes"][step["scene"]]
            tab = next(n for n in scene["nodes"] if n.get("name") == "VisualStockTab")
            return tab, [n for n in scene["nodes"] if n.get("parent") == tab["id"] and n.get("atlas") and n["shown"]]
        _, parts = scene_parts("initial")
        self.assertEqual(len(parts), 6)
        self.assertEqual({n["atlas"] for n in parts if n.get("tabFront")},
                         {"uiframe-activetab-left", "uiframe-activetab-right"})
        _, parts = scene_parts("inactive")
        self.assertFalse(any(n.get("tabFront") for n in parts))
        self.assertEqual({n["atlas"] for n in parts}, {"uiframe-tab-left", "uiframe-tab-right", "_uiframe-tab-center"})
        by_atlas = {n["atlas"]: n for n in parts}
        left, right, center = (by_atlas[n] for n in ("uiframe-tab-left", "uiframe-tab-right", "_uiframe-tab-center"))
        self.assertTrue(left["panelSlice"] and right["panelSlice"])
        self.assertAlmostEqual(left["w"] / left["h"], 35 / 36)
        self.assertAlmostEqual(right["w"] / right["h"], 37 / 36)
        self.assertAlmostEqual(center["x"], left["x"] + left["w"])
        self.assertAlmostEqual(center["x"] + center["w"], right["x"])
        self.assertAlmostEqual(center["h"], left["h"])
        self.assertAlmostEqual(center["y"], left["y"])
        self.assertEqual(center["uv"], [0, 1/64, 1/128, 37/128])
        self.assertNotIn("missing atlas", center["approx"].lower())
        _, parts = scene_parts("active")
        self.assertFalse(any(n.get("tabFront") for n in parts))
        self.assertEqual({n["atlas"] for n in parts}, {"uiframe-activetab-left", "uiframe-activetab-right", "_uiframe-activetab-center"})
        active = {n["atlas"]: n for n in parts}
        self.assertAlmostEqual(active["uiframe-activetab-left"]["w"] / active["uiframe-activetab-left"]["h"], 35 / 42)
        self.assertAlmostEqual(active["uiframe-activetab-right"]["w"] / active["uiframe-activetab-right"]["h"], 37 / 42)
        middle = active["_uiframe-activetab-center"]
        self.assertAlmostEqual(middle["h"], active["uiframe-activetab-left"]["h"])
        self.assertAlmostEqual(middle["x"] + middle["w"], active["uiframe-activetab-right"]["x"])
        self.assertEqual(middle["uv"], [0, 1/64, 1/256, 43/256])
        tab, parts = scene_parts("overridden")
        self.assertAlmostEqual(tab["size"] / tab["h"], 12 / 32)
        overridden = next(n for n in parts if n["atlas"] == "128-RedButton-ArrowDown")
        self.assertAlmostEqual(overridden["w"] / overridden["h"], 17 / 18)
        self.assertNotIn("uiframe-activetab-left", {n["atlas"] for n in parts})

    @needs_luajit
    def test_button_highlight_follows_hover_and_lock(self):
        self.test.write_text(r"""
local ct = ...
ct.test("scene", function(ctx)
    local button = CreateFrame("BUTTON", "VisualHighlightButton", UIParent)
    button:SetPoint("CENTER"); button:SetSize(100, 30)
    button:EnableMouse(true)
    local highlight = button:CreateTexture("VisualHighlightTexture", "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(1, 1, 1, 0.5)
    button:SetHighlightTexture(highlight)
    ctx.capture("idle")
    ctx.hover(button); ctx.capture("hovered")
    ctx.leave(button); ctx.capture("unhovered")
    button:LockHighlight(); ctx.capture("locked")
    button:UnlockHighlight(); ctx.capture("unlocked")
    ctx.hover(button); highlight:Hide(); ctx.capture("explicitly hidden")
end)
""")
        run = self.capture()
        def visible(label):
            step = next(s for s in run["steps"] if s.get("label") == label)
            scene = run["scenes"][step["scene"]]
            return any(n.get("name") == "VisualHighlightTexture" and n["shown"] for n in scene["nodes"])
        button = next(n for n in run["scenes"][0]["nodes"] if n.get("name") == "VisualHighlightButton")
        self.assertEqual(button["kind"], "Button")
        self.assertFalse(visible("idle"))
        self.assertTrue(visible("hovered"))
        self.assertFalse(visible("unhovered"))
        self.assertTrue(visible("locked"))
        self.assertFalse(visible("unlocked"))
        self.assertFalse(visible("explicitly hidden"))

    @needs_luajit
    def test_highlight_layer_follows_the_mouse(self):
        self.test.write_text("""local ct = ...
ct.test("scene", function(ctx)
    for _, kind in ipairs({ "Frame", "Button" }) do
        local box = CreateFrame(kind, "Layer" .. kind, UIParent)
        box:SetSize(100, 30); box:SetPoint("CENTER"); box:EnableMouse(true)
        local back = box:CreateTexture("LayerBack" .. kind, "BACKGROUND")
        back:SetAllPoints(); back:SetColorTexture(0, 0, 0)
        local glow = box:CreateTexture("LayerGlow" .. kind, "HIGHLIGHT")
        glow:SetAllPoints(); glow:SetColorTexture(0.64, 0.85, 1, 0.21)
        local text = box:CreateFontString("LayerText" .. kind, "HIGHLIGHT", "GameFontNormal")
        text:SetPoint("CENTER"); text:SetText("Over")
        ctx.capture(kind .. " idle")
        ctx.hover(box); ctx.capture(kind .. " hovered")
        ctx.leave(box); ctx.capture(kind .. " left")
        glow:SetDrawLayer("OVERLAY"); ctx.capture(kind .. " moved")
        glow:SetDrawLayer("HIGHLIGHT")
        ctx.moveCursor(box); ctx.capture(kind .. " cursor")
        ctx.moveCursor(nil, 1, 1); ctx.capture(kind .. " cursor away")
        ctx.hover(box); ctx.moveCursor(nil, 1, 1); ctx.capture(kind .. " cursor after hover")
        ctx.leave(box)
        local child = CreateFrame("Button", nil, box)
        child:SetAllPoints(); child:EnableMouse(true)
        ctx.hover(child); ctx.capture(kind .. " child")
        child:SetPropagateMouseMotion(true); ctx.capture(kind .. " child passes")
        ctx.leave(child); child:Hide()
        box:EnableDrawLayer("HIGHLIGHT"); ctx.capture(kind .. " layer on")
        box:DisableDrawLayer("HIGHLIGHT"); ctx.capture(kind .. " layer off")
        if box.LockHighlight then box:LockHighlight(); ctx.capture(kind .. " locked") end
        ctx.eq(glow:IsShown(), true)
    end
end)
""")
        run = self.capture()
        def shown(label):
            step = next(s for s in run["steps"] if s.get("label") == label)
            kind = label.split()[0]
            nodes = {n.get("name"): n["shown"] for n in run["scenes"][step["scene"]]["nodes"]}
            self.assertTrue(nodes["LayerBack" + kind])
            return nodes["LayerGlow" + kind], nodes["LayerText" + kind]
        for kind in ("Frame", "Button"):
            self.assertEqual(shown(kind + " idle"), (False, False))
            self.assertEqual(shown(kind + " hovered"), (True, True))
            self.assertEqual(shown(kind + " left"), (False, False))
            self.assertEqual(shown(kind + " moved"), (True, False))
            for label, want in (("cursor", True), ("cursor away", False), ("cursor after hover", False),
                                ("child", False), ("child passes", True),
                                ("layer on", True), ("layer off", False)):
                self.assertEqual(shown(f"{kind} {label}"), (want, want), label)
        self.assertEqual(shown("Button locked"), (True, True))

    @needs_luajit
    def test_replay(self):
        run = self.capture()
        widget = next(n for n in run["scenes"][0]["nodes"] if n.get("name") == "VisualTestButton")
        spec = {k:run[k] for k in ("name","client","file","build")}
        click = dict(op="click", id=widget["id"], x=45, y=70, button="LeftButton",
                     sequence=0, sceneHash=scene_hash(run["scenes"][0]))
        resume = dict(op="resume", sequence=1, sceneHash=scene_hash(run["scenes"][1]))
        rec = self.temp / "input.json"
        record = dict(spec, format=2, label="ready", occurrence=1, checkpoint=0,
                      events=[click, resume])
        def replay(code):
            rec.write_text(json.dumps(record))
            return self.cli("--render", self.out, "--replay-input", rec, "--pause-at", "ready", code=code)
        replay(0)
        new = json.loads((self.out / "scenes.json").read_bytes())["runs"][0]
        self.assertEqual(new["steps"][1]["kind"], "input")
        self.assertEqual(new["scenes"], run["scenes"])
        for field, value in [("format",1), ("client","forever"), ("build",0),
                             ("file","other.lua"), ("name","other"), ("label","other"),
                             ("occurrence",2), ("checkpoint",1)]:
            original = record[field]
            record[field] = value
            replay(2)
            record[field] = original
        for field, value in [("sequence",1), ("sceneHash","0"*64), ("x",500)]:
            original = click[field]
            click[field] = value
            replay(2)
            click[field] = original
        self.test.write_text(TEST.replace("VisualTestButton", "OtherButton"))
        replay(2)

    @needs_luajit
    def test_rejects_large_recording_before_execution(self):
        self.capture()
        rec = self.temp / "input.json"
        rec.write_bytes(b" " * (1024 * 1024 + 1))
        self.cli("--render", self.out, "--replay-input", rec, "--pause-at", "ready", code=2)

    @needs_luajit
    def test_failed_assertion_keeps_scene(self):
        self.test.write_text(TEST.replace("fired,1", "fired,2"))
        run = self.capture(code=1)
        self.assertEqual(run["steps"][-1]["kind"], "failure")

    def test_visual_job_omits_missing_sources_instead_of_sending_null_to_lua(self):
        session = Session(SimpleNamespace(watch=False, render=self.out, live=False, replay_input=None,
                                          pause_at=None, capture_interval=None, folder=self.temp,
                                          tests=self.temp, art=None, wow=None))
        self.addCleanup(session.assets.close)
        with patch.dict(os.environ):
            os.environ.pop("CT_UI_SOURCE_ERA", None)
            os.environ["CT_UI_SOURCE_FOREVER"] = ""
            for client in ("era", "forever"):
                self.assertNotIn("source", session.job(0, client, self.test, self.temp))
            os.environ["CT_UI_SOURCE_ERA"] = str(self.temp)
            self.assertEqual(session.job(0, "era", self.test, self.temp)["source"], str(self.temp))

    def test_lua_success_cannot_hide_dropped_visual_result(self):
        session = Session(SimpleNamespace(watch=False, render=self.out, live=False, replay_input=None,
                                          pause_at=None, capture_interval=None, folder=self.temp, art=None, wow=None))
        self.addCleanup(session.assets.close)
        session.results[0] = [dict(name="scene", client="forever", scenes=[dict(nodes=[])],
                                   steps=[dict(kind="end", scene=0)])]
        results = [dict(name="scene", client="forever", ok=True), dict(name="other", client="forever", ok=True)]
        with self.assertRaisesRegex(ValueError, "incomplete"):
            session.finish(results)
        self.assertFalse(json.loads((self.out / "scenes.json").read_bytes())["complete"])

    def test_unrelated_output_is_preserved(self):
        self.out.mkdir()
        index = self.out / "index.html"
        index.write_text("unrelated document")
        self.cli("--render", self.out, code=2)
        self.assertEqual(index.read_text(), "unrelated document")
        self.assertFalse((self.out / "scenes.json").exists())

    def test_invalid_commands(self):
        for event in [{"op":"eval"}, {"op":"advance","seconds":float("nan")}, {"op":"resume","args":[]},
                      {"op":"type","id":1,"text":""}, {}, [], {"op":"click","id":True}]:
            with self.assertRaises(ValueError):
                validate(event)
        self.cli("--live", code=2)
        self.cli("--render", self.out, "--capture-interval", "0", code=2)


if __name__ == "__main__":
    unittest.main()
