"""What the browser preview is told about gradients, backdrops, image colors, edit boxes without a template and text shadows
(examples/PaintCheck)."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class VisualPaint(unittest.TestCase):
    def nodes(self, client, addon="examples/PaintCheck"):
        with tempfile.TemporaryDirectory() as out:
            p = subprocess.run([sys.executable, "tools/ct.py", "test", str(addon), "--client", client, "--render", out],
                               capture_output=True, text=True, cwd=ROOT, timeout=90)
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
            data = json.loads((Path(out) / "scenes.json").read_text())
        run, = data["runs"]
        return run["scenes"][-1]["nodes"]

    def close(self, got, want):
        self.assertEqual(len(got), len(want), got)
        for a, b in zip(got, want):
            self.assertAlmostEqual(a, b, delta=0.01, msg=str(got))

    def test_both_clients_send_what_the_addon_set(self):
        for client in ("era", "forever"):
            with self.subTest(client=client):
                nodes = self.nodes(client)
                text = {n["text"]: n for n in nodes if n.get("text")}
                # The texture with a later SetVertexColor has no gradient.
                gradient, across = sorted((n for n in nodes if n.get("gradient")), key=lambda n: n["y"])
                self.assertEqual(across["gradient"], ["HORIZONTAL", [0, 0, 1, 1], [0, 1, 0, 1]])
                self.assertEqual(gradient["gradient"][0], "VERTICAL")
                self.close(gradient["gradient"][1], [0.2, 0.1, 0, 1])
                self.close(gradient["gradient"][2], [1, 0.5, 0, 1])
                self.assertIs(text["Own art"].get("plain"), True)
                self.assertNotIn("plain", text["Stock art"])
                self.assertIs(text["No shadow"]["shadow"], False)
                scale = text["Red shadow"]["h"] / 16
                if client == "era":  # measured: Era draws no shadow on a text without a font object
                    self.assertIs(text["Red shadow"]["shadow"], False)
                else:
                    self.close(text["Red shadow"]["shadow"], [2 * scale, 3 * scale, 1, 0, 0, 0.5])
                self.close(text["Red on game font"]["shadow"], [2 * scale, 3 * scale, 1, 0, 0, 1])
                self.close(text["Font shadow"]["shadow"], [scale, 2 * scale, 0, 0, 1, 1])
                self.close(text["Game font"]["shadow"], [scale, scale, 0, 0, 0, 1])
                self.assertIs(text["Tooltip font"]["shadow"], False)
                moved = text["Moved shadow"]["shadow"]
                self.close(moved[:2], [2 * scale, 2 * scale])
                self.assertGreater(moved[2], moved[4])  # the brown of QuestTitleFont, not black

    def test_backdrops_and_image_colors(self):
        for client in ("era", "forever"):
            with self.subTest(client=client):
                nodes = self.nodes(client)
                named = {n["name"]: n for n in nodes if n.get("name")}
                panel, z = named["PaintCheckPanel"], named["PaintCheckPanel"]["w"] / 320

                def pieces(name):
                    return [n for n in nodes if n.get("parent") == named[name]["id"]]

                def place(n):
                    return [(n["x"] - panel["x"]) / z, (n["y"] - panel["y"]) / z, n["w"] / z, n["h"] / z]

                framed = pieces("PaintCheckBackdrop")
                self.assertEqual(len(framed), 9)
                self.assertEqual({n["texture"] for n in framed}, {"Interface\\Buttons\\WHITE8X8"})
                self.assertTrue(all(n.get("asset") and not n.get("approx") for n in framed), framed)  # no game files needed
                center, = (n for n in framed if n["layer"] == "BACKGROUND")
                self.close(place(center), [237, 12, 66, 36])
                self.close(center["color"], [0, 0, 0.4, 1])
                edges = sorted((n for n in framed if n["layer"] == "BORDER"), key=lambda n: (-n["w"], -n["h"], n["y"], n["x"]))
                self.close(place(edges[0]), [237, 10, 66, 2])
                self.close(place(edges[1]), [237, 48, 66, 2])
                self.close(edges[0]["color"], [1, 0.8, 0, 1])
                self.assertEqual(edges[0]["uv"][0], edges[0]["uv"][1])  # turned: four values cannot describe it
                self.assertEqual(len(edges[0]["uv8"]), 8)
                self.assertNotIn("uv8", center)

                plain = pieces("PaintCheckBackground")
                self.assertEqual(len(plain), 9)
                shown, = (n for n in plain if n.get("texture"))
                self.close(shown["color"], [0.4, 0, 0, 1])
                self.assertFalse([n for n in plain if n is not shown and ("color" in n or "gradient" in n)])

                dots = sorted((n for n in nodes if n.get("parent") == panel["id"] and n.get("texture")), key=lambda n: n["x"])
                self.assertEqual([n["texture"] for n in dots], ["Interface\\Buttons\\WHITE8X8"] * 2)
                self.close(dots[0]["color"], [0, 0.8, 0, 1])
                self.close(dots[1]["color"], [1, 0.8, 0, 1])  # not the black that the image replaced

    def test_the_last_paint_wins_and_skewed_coordinates_are_marked(self):
        with tempfile.TemporaryDirectory() as tmp:
            addon = Path(tmp) / "LastPaint"
            (addon / "tests").mkdir(parents=True)
            for name, interface in (("Vanilla", 11509), ("Camelot", 16001)):
                (addon / f"LastPaint_{name}.toc").write_text(f"## Interface: {interface}\nCore.lua\n")
            (addon / "Core.lua").write_text(LAST_PAINT)
            (addon / "tests/test_paint.lua").write_text(
                'local ct = ...\nct.test("paint", function(ctx) ctx.capture("paint") end)\n')
            for client in ("era", "forever"):
                with self.subTest(client=client):
                    named = {n["name"]: n for n in self.nodes(client, addon) if n.get("name")}
                    self.assertNotIn("texture", named["LPFileThenColor"])
                    self.close(named["LPFileThenColor"]["color"], [0, 0, 1, 1])
                    self.assertEqual(named["LPColorThenAtlas"]["atlas"], "unknown-atlas")
                    self.assertNotIn("color", named["LPColorThenAtlas"])
                    self.close(named["LPColoredColor"]["color"], [0.5, 0, 0, 1])
                    self.assertNotIn("color", named["LPCleared"])
                    for key in ("atlas", "color", "texture"):
                        self.assertNotIn(key, named.get("LPAtlasCleared", {}))
                    self.assertNotIn("atlas", named["LPAtlasThenFile"])
                    self.assertIn("WHITE8X8", named["LPAtlasThenFile"]["texture"])
                    fill = [n for n in self.nodes(client, addon) if n.get("parent") == named["LPBar"]["id"]]
                    self.assertEqual([(n.get("atlas"), n.get("texture")) for n in fill], [("unknown-atlas", None)])
                    self.assertIn("Skewed", named["LPSkewed"]["approx"])
                    self.assertNotIn("approx", named["LPTurned"])
                    self.assertEqual(len(named["LPTurned"]["uv8"]), 8)


LAST_PAINT = r'''
local white = "Interface\\Buttons\\WHITE8X8"
local function tex(name)
    local t = UIParent:CreateTexture(name)
    t:SetSize(10, 10)
    t:SetPoint("CENTER")
    return t
end
local t = tex("LPFileThenColor") t:SetTexture(white) t:SetColorTexture(0, 0, 1, 1)
t = tex("LPColorThenAtlas") t:SetColorTexture(0, 0, 0, 1) t:SetAtlas("unknown-atlas")
t = tex("LPColoredColor") t:SetColorTexture(0.5, 0.5, 0.5, 1) t:SetVertexColor(1, 0, 0, 1)
t = tex("LPCleared") t:SetColorTexture(1, 1, 1, 1) t:SetVertexColor(1, 0, 0, 1) t:SetTexture(nil)
t = tex("LPAtlasCleared") t:SetAtlas("unknown-atlas") t:SetColorTexture(1, 0, 0, 1) t:SetTexture(nil)
t = tex("LPAtlasThenFile") t:SetAtlas("unknown-atlas") t:SetTexture(white)
local bar = CreateFrame("StatusBar", "LPBar", UIParent) bar:SetSize(10, 10) bar:SetPoint("CENTER") bar:SetStatusBarTexture("unknown-atlas")
t = tex("LPSkewed") t:SetTexture(white) t:SetTexCoord(0, 0, 0, 1, 1, 0, 0.5, 1)
t = tex("LPTurned") t:SetTexture(white) t:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
'''


if __name__ == "__main__":
    unittest.main()
