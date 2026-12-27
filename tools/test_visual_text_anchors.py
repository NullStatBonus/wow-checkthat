"""A text without a size of its own keeps the texts anchored to it clear of it, and a long chain of anchors resolves (#1170)."""
import json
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
ct.test("text anchors", { level = 9 }, function(ctx)
    local f = CreateFrame("Frame", nil, UIParent); f:SetSize(300, 700); f:SetPoint("CENTER")
    local function label(text, font) local s = f:CreateFontString(nil, "OVERLAY", font or "GameFontNormal"); s:SetText(text); return s end
    local first = label("First", "GameFontNormalLarge"); first:SetPoint("TOPLEFT", 10, -10)
    local below = label("Below"); below:SetPoint("TOPLEFT", first, "BOTTOMLEFT", 0, -4)
    local beside = label("Beside"); beside:SetPoint("LEFT", first, "RIGHT", 6, 0)
    local wrapped = label("Wrapped text that is long enough to need more than one line in this narrow window")
    wrapped:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -4); wrapped:SetPoint("RIGHT", f, "RIGHT", -150, 0)
    local after = label("After"); after:SetPoint("TOPLEFT", wrapped, "BOTTOMLEFT", 0, -4)
    local centered = label("Centered"); centered:SetPoint("TOP", 0, -200)
    local under = label("Under"); under:SetPoint("TOP", centered, "BOTTOM", 0, -2)
    local capped = label("Capped text that would need several lines in this narrow window but may take one")
    capped:SetPoint("TOPLEFT", 10, -300); capped:SetWidth(60); capped:SetMaxLines(1)
    local next = label("Next"); next:SetPoint("TOPLEFT", capped, "BOTTOMLEFT", 0, -4)
    -- Each row hangs on the next one, so the first row needs all of them.
    local rows = {}
    for i = 1, 40 do rows[i] = label("Row " .. i) end
    rows[40]:SetPoint("TOPLEFT", 200, 0)
    for i = 39, 1, -1 do rows[i]:SetPoint("TOPLEFT", rows[i + 1], "BOTTOMLEFT", 0, -2) end
    ctx.eq(rows[1]:GetRect() ~= nil, true, "a long chain has a place")
    local deep
    for i = 1, 700 do local s = label("") ; if deep then s:SetPoint("TOP", deep, "BOTTOM") else s:SetPoint("TOP") end; deep = s end
    ctx.eq(pcall(deep.GetRect, deep), true, "a chain past the limit raises nothing")
    local one, two = CreateFrame("Frame", nil, f), CreateFrame("Frame", nil, f)
    one:SetPoint("LEFT", two, "RIGHT"); pcall(two.SetPoint, two, "LEFT", one, "RIGHT")
    ctx.eq(pcall(one.GetRect, one), true, "frames anchored to each other raise nothing")
    if ctx.capture then ctx.capture("text") end
end)
'''


@unittest.skipUnless(shutil.which("luajit"), "needs LuaJIT")
class VisualTextAnchors(unittest.TestCase):
    def test_anchored_texts_do_not_overlap(self):
        with tempfile.TemporaryDirectory(prefix="ct-text-anchors-") as directory:
            root = Path(directory)
            addon = root / "TextTest"
            addon.mkdir()
            (addon / "Core.lua").write_text("")
            for name, interface in (("Vanilla", 11509), ("Camelot", 16001)):
                (addon / f"TextTest_{name}.toc").write_text(f"## Interface: {interface}\nCore.lua\n")
            tests = root / "tests"
            tests.mkdir()
            (tests / "test_text.lua").write_text(TEST)

            def exercise(client):
                out = root / client
                result = subprocess.run([sys.executable, "tools/ct.py", "test", str(addon), "--tests", str(tests), "--client", client,
                                         "--render", str(out)], cwd=ROOT, capture_output=True, text=True, timeout=60)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                run = json.loads((out / "scenes.json").read_bytes())["runs"][0]
                step = next(s for s in run["steps"] if s.get("label") == "text")
                at = {n["text"].split(" text")[0]: n for n in run["scenes"][step["scene"]]["nodes"] if n.get("text")}
                self.assertEqual([n["text"] for n in at.values() if "Unresolved" in n.get("approx", "")], [])
                first, below, beside = at["First"], at["Below"], at["Beside"]
                self.assertAlmostEqual(below["y"], first["y"] + first["h"] + 4, 2)
                self.assertAlmostEqual(beside["x"], first["x"] + first["w"] + 6, 2)
                self.assertAlmostEqual(beside["y"] + beside["h"] / 2, first["y"] + first["h"] / 2, 2)
                wrapped = at["Wrapped"]
                self.assertGreater(wrapped["h"], 2 * wrapped["size"] - 1)
                self.assertAlmostEqual(at["After"]["y"], wrapped["y"] + wrapped["h"] + 4, 2)
                capped = at["Capped"]
                self.assertAlmostEqual(at["Next"]["y"], capped["y"] + capped["h"] + 4, 2)
                self.assertLess(capped["h"], 1.5 * capped["size"])
                self.assertAlmostEqual(at["Under"]["y"], at["Centered"]["y"] + at["Centered"]["h"] + 2, 2)
                self.assertAlmostEqual(at["Row 1"]["y"], at["Row 40"]["y"] + 39 * (at["Row 40"]["h"] + 2), 1)
                self.assertIn("Estimated", below["approx"])

            ct.by_client(("era", "forever"), exercise)


if __name__ == "__main__":
    unittest.main()
