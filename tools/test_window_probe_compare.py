from pathlib import Path
import tempfile
import unittest

import window_probe_compare as compare

GAME = """
CTProbeWindowsDB = {
  ["client"] = "era", ["build"] = "1.0.1", ["ui"] = { ["width"] = 1024, ["height"] = 768, ["scale"] = 1 },
  ["login"] = { ["Closed"] = false, ["Open"] = false, ["Gone"] = "missing" },
  ["windows"] = {
    ["character"] = { ["frames"] = {
      ["A"] = { ["shown"] = true, ["size"] = { 384, 512 }, ["rect"] = { 0, 0, 384, 512 },
                ["points"] = { { "TOPLEFT", "UIParent", "TOPLEFT", 0, -104 } } },
      ["A.Gone"] = { ["shown"] = true },
      ["A.New"] = { ["missing"] = true },
      ["A.Hidden"] = { ["shown"] = false, ["visible"] = false },
      ["A.Big"] = { ["size"] = { 100, 20 } },
      ["A.Near"] = { ["size"] = { 100, 20 } },
      ["A.Point"] = { ["points"] = { { "TOP", "A", "TOP", 0, 0 } } },
      ["A.Off"] = { ["points"] = { { "TOP", "A", "TOP", 0, 0 } } },
    } },
    ["macros"] = { ["frames"] = {} },
  },
}
"""
SIM = """
window probe era: noise
--- CTProbeWindows era
CTProbeWindowsDB = {["client"]="era",
["ui"]={["width"]=1024,
["height"]=768,
["scale"]=1,
},
["login"]={["Closed"]=false,
["Open"]=true,
["Gone"]="missing",
},
["windows"]={["character"]={["frames"]={
["A"]={["shown"]=true,["size"]={384,512},["rect"]={10,0,384,512},["points"]={{"TOPLEFT","UIParent","TOPLEFT",0,-104}}},
["A.Gone"]={["missing"]=true},
["A.New"]={["shown"]=true},
["A.Hidden"]={["shown"]=true,["visible"]=true},
["A.Big"]={["size"]={130,20}},
["A.Near"]={["size"]={100.5,21}},
["A.Point"]={["points"]={{"TOP","UIParent","TOP",0,0}}},
["A.Off"]={["points"]={{"TOP","A","TOP",0,5}}},
},
},
},
}
2 passed, 0 failed
"""


class WindowProbeCompare(unittest.TestCase):
    def run_compare(self):
        with tempfile.TemporaryDirectory() as tmp:
            game, sim = Path(tmp) / "game.lua", Path(tmp) / "dump.txt"
            game.write_text(GAME, encoding="utf-8")
            sim.write_text(SIM, encoding="utf-8")
            a = compare.read_game(game)
            b = compare.read_sim(sim, "era")
            with self.assertRaises(ValueError):
                compare.read_sim(sim, "forever")
        return a, b

    def test_each_kind_of_difference(self):
        rows, game_only, sim_only, same = compare.compare(*self.run_compare())
        self.assertEqual({(path, kind) for _, path, kind, _ in rows}, {
            ("A", "offset"), ("A.Gone", "missing frame"), ("A.New", "extra frame"), ("A.Hidden", "shown state"),
            ("A.Big", "size"), ("A.Point", "anchor"), ("A.Off", "offset")})
        self.assertEqual((game_only, sim_only, same), (["macros"], [], True))

    def test_other_screen_skips_rectangles(self):
        game, sim = self.run_compare()
        sim["ui"]["width"] = 1365
        rows = compare.compare(game, sim)[0]
        self.assertNotIn("A", [r[1] for r in rows])
        text = compare.report(game, sim)
        self.assertIn("screen differs", text)
        self.assertIn("total 7 differences", text)

    def test_a_window_read_at_another_scale_keeps_its_own_screen(self):
        game, sim = self.run_compare()
        for window in game["windows"].values():
            window["ui"] = dict(game["ui"], scale=0.8)  # the login screen still matches
        self.assertNotIn("A", [r[1] for r in compare.compare(game, sim)[0]])

    def test_login_state(self):
        game, sim = self.run_compare()
        self.assertEqual(compare.login_diffs(game, sim), [("Open", False, True)])
        self.assertIn("Open  game False, sim True", compare.report(game, sim))


if __name__ == "__main__":
    unittest.main()
