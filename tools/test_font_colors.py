#!/usr/bin/env python3
"""tools/font_colors.py: the text colors of the stock fonts."""
import json
import os
import tempfile
import unittest
from pathlib import Path

import font_colors as fc

XML = """<Ui xmlns="http://www.blizzard.com/wow/ui/">
  <Font name="Base"><Shadow><Color r="1" g="0" b="0"/></Shadow></Font>
  <Font name="Named" inherits="Base"><Color color="NORMAL_FONT_COLOR"/></Font>
  <Font name="Child" inherits="Named"/>
  <Font name="Own" inherits="Named"><Color r="0.1" g="1" b="0.1"/></Font>
  <FontFamily name="Family"><Member alphabet="roman"><Font><Color r="0" g="0" b="0"/></Font></Member></FontFamily>
</Ui>"""


class FontColors(unittest.TestCase):
    def test_own_color_then_inherited_then_none(self):
        with tempfile.TemporaryDirectory() as d:
            Path(d, "Fonts.xml").write_text(XML, encoding="utf-8")
            Path(d, "GlueFonts.xml").write_text(XML.replace('r="0.1"', 'r="1"'), encoding="utf-8")
            fonts = fc.stock_fonts(d)
        names = {"NORMAL_FONT_COLOR": {"r": 1, "g": 0.82, "b": 0}}
        got = {name: fc.color_of(name, fonts, names) for name in fonts}
        self.assertEqual(got, {"Base": None, "Named": (255, 209, 0), "Child": (255, 209, 0), "Own": (26, 255, 26), "Family": (0, 0, 0)})

    def test_a_source_without_the_fonts_is_an_error(self):
        with tempfile.TemporaryDirectory() as d, self.assertRaisesRegex(SystemExit, "era: .* of the census fonts"):
            fc.resolve("era", d)

    def test_the_kept_colors(self):
        clients = json.loads(fc.TARGET.read_text(encoding="utf-8"))["clients"]
        for client, gold in (("era", "ffd100"), ("forever", "ffd200")):
            self.assertIn("GameFontNormal", clients[client]["colors"][gold].split())
            census = json.loads((fc.ROOT / f"tools/clients/{client}.json").read_text(encoding="utf-8"))
            names = " ".join(clients[client]["colors"].values()).split()
            self.assertEqual(len(names), len(set(names)))
            self.assertLessEqual(set(names), set(census["fonts"]))
            self.assertEqual(clients[client]["build"], census["build"])

    @unittest.skipUnless(os.environ.get("CT_UI_SOURCE_ERA") and os.environ.get("CT_UI_SOURCE_FOREVER"), "needs Blizzard's UI source")
    def test_the_sources_give_the_kept_colors(self):
        self.assertEqual(fc.main([]), 0)


if __name__ == "__main__":
    unittest.main()
