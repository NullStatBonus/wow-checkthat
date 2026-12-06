"""Tests for tools/corpus_scan.py and tools/coverage.py (#395, #394)."""
import os
import shutil
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import corpus_scan as cs  # noqa: E402
import coverage as cov  # noqa: E402

CENSUS = {
    "functions": {"CreateFrame", "GetItemInfo", "max", "UnitName"},
    "namespaces": {"C_Timer": {"After"}},
    "frames": {"UIParent"}, "tables": {"BackdropTemplateMixin"}, "values": {"WOW_PROJECT_ID"},
    "strings": {"CANCEL"}, "enums": {"PowerType"}, "events": {"PLAYER_LOGIN"},
    "templates": {"BackdropTemplate"}, "methods": {"SetPoint"}, "scripts": {"OnEvent"},
}


def write(root, rel, text):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(text)


class LexTest(unittest.TestCase):
    def test_comments_drop_and_strings_become_placeholders(self):
        code, strings = cs.lex_lua('a("x") -- GetItemInfo()\n--[[ UnitName() ]] b([[long]]) c(\'y\\\'z\')')
        self.assertNotIn("GetItemInfo", code)
        self.assertNotIn("UnitName", code)
        self.assertEqual(strings, ["x", "long", "y\\'z"])


class ScanTest(unittest.TestCase):
    def scan(self, src):
        found = {}
        cs.scan_lua(src, CENSUS, found)
        return found

    def test_names_by_category(self):
        f = self.scan('local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")\n'
                      'f:SetPoint("CENTER") f:SetScript("OnEvent", h) f:RegisterEvent("PLAYER_LOGIN")\n'
                      'C_Timer.After(0, g) print(CANCEL, WOW_PROJECT_ID, Enum.PowerType, "%1$s")\n'
                      'Mixin(f, BackdropTemplateMixin)')
        self.assertEqual(f["api"], {"CreateFrame"})
        self.assertEqual(f["cApi"], {"C_Timer.After"})
        self.assertEqual(f["templates"], {"BackdropTemplate"})
        self.assertEqual(f["widgetMethods"], {"SetPoint"})
        self.assertEqual(f["scripts"], {"OnEvent"})
        self.assertEqual(f["events"], {"PLAYER_LOGIN"})
        self.assertEqual(f["frames"], {"UIParent"})
        self.assertEqual(f["tables"], {"BackdropTemplateMixin"})
        self.assertEqual(f["strings"], {"CANCEL"})
        self.assertEqual(f["values"], {"WOW_PROJECT_ID"})
        self.assertEqual(f["enums"], {"PowerType"})
        self.assertIn("format positional %n$", f["lua"])

    def test_a_hooked_global_is_a_hook_not_a_call(self):
        f = self.scan('hooksecurefunc("GetItemInfo", function() end)')
        self.assertEqual(f["hooks"], {"GetItemInfo"})
        self.assertNotIn("api", f)

    def test_own_locals_params_and_loop_names_are_not_game_names(self):
        f = self.scan("local max = math.max\nlocal function g(UnitName) return UnitName end\nfor GetItemInfo in x do end")
        self.assertNotIn("api", f)

    def test_a_table_key_is_not_a_game_name(self):
        self.assertNotIn("api", self.scan("local t = { UnitName = 1 }"))
        self.assertEqual(self.scan("if a == UnitName then end")["api"], {"UnitName"})

    def test_a_local_hides_the_global_only_in_its_own_scope(self):
        f = self.scan("local function f(UnitName) return UnitName end\nlocal x = UnitName('player')")
        self.assertEqual(f["api"], {"UnitName"}, "a parameter of one function does not hide the global elsewhere")
        f = self.scan("local function f()\n local GetItemInfo = 1\n return GetItemInfo\nend\nGetItemInfo(1)")
        self.assertEqual(f["api"], {"GetItemInfo"}, "a local inside a function ends with it")
        f = self.scan("for UnitName in x do y(UnitName) end\nz(UnitName)")
        self.assertEqual(f["api"], {"UnitName"}, "a loop name ends with the loop")
        self.assertNotIn("api", self.scan("local UnitName = 1\nif a then z(UnitName) end"), "a file-level local hides the global below it")
        self.assertNotIn("api", self.scan("do\n local function UnitName() end\n h.f = UnitName\nend"), "a local function is visible after its own body")
        self.assertNotIn("api", self.scan("local function f(UnitName) if UnitName then return UnitName end end"), "a name inside the function's own blocks stays hidden")

    def test_an_alias_of_the_global_counts(self):
        self.assertEqual(self.scan("local GetItemInfo = GetItemInfo")["api"], {"GetItemInfo"})


class RankTest(unittest.TestCase):
    def test_a_bundled_library_counts_for_each_addon_and_once_as_a_library(self):
        with tempfile.TemporaryDirectory() as d:
            for name in ("A", "B"):
                write(d, name + "/" + name + ".toc", "## Interface: 11509\ncore.lua\n")
                write(d, name + "/core.lua", "CreateFrame('Frame')")
                write(d, name + "/Libs/LibX-1.0/LibX.lua", "C_Timer.After(1, f)")
            write(d, "R/R.toc", "## Interface: 110100\n")  # a retail-only family is left out
            write(d, "R/core.lua", "GetItemInfo(1)")
            census = {"era": CENSUS}
            fams, libs = cs.collect([(os.path.join(d, n), False) for n in ("A", "B", "R")], census)
            usage, counts = cs.rank(fams, libs, census)
        self.assertEqual(counts, {"era": 2})
        self.assertEqual(usage["era"]["api"]["CreateFrame"], [2, 2, 0])
        self.assertEqual(usage["era"]["cApi"]["C_Timer.After"], [2, 0, 1])
        self.assertNotIn("GetItemInfo", usage["era"]["api"])

    def test_toc_clients(self):
        self.assertEqual(cs.toc_clients([("X.toc", "## Interface: 11509, 16001")]), {"era", "forever"})
        self.assertEqual(cs.toc_clients([("X_Camelot.toc", "## Interface: 1")]), {"forever"})


class CoverageTest(unittest.TestCase):
    def test_weighted_by_use(self):
        usage = {"api": {"A": [3, 3, 0], "B": [1, 1, 0]}, "events": {"E": [5, 5, 0]}}
        classes = {("api", "A"): ("modeled", ""), ("api", "B"): ("stub", ""), ("events", "E"): ("measured", "")}
        m = cov.measure(usage, "era", classes)
        self.assertEqual(m["categories"]["api"]["answered"], 0.75)
        self.assertEqual(m["headline"]["answered"], 0.75)  # events are not in the headline
        self.assertEqual(cov.uncovered(usage, classes, 5), [(1, "api", "B", "stub", "")])

    def test_classifier_failure_is_unanswered(self):
        usage = {"api": {"A": [1, 1, 0], "B": [1, 1, 0], "C": [2, 2, 0]}}
        classes = {("api", "A"): ("modeled", ""), ("api", "B"): ("error", "boom"), ("api", "C"): ("unknown", "")}
        m = cov.measure(usage, "era", classes)
        self.assertEqual(m["headline"]["weight"], 4)
        self.assertEqual(m["headline"]["answered"], 0.25)
        self.assertEqual(m["headline"]["classes"]["stub"], 3)
        self.assertEqual(m["unclassified"], 1)  # only the failure is a warning; an unknown name is a stub

    def test_three_shares(self):
        usage = {"api": {"A": [4, 4, 0], "B": [2, 2, 0], "C": [2, 2, 0], "D": [2, 2, 0]}}
        classes = {("api", "A"): ("modeled", "fake_blizzard.lua"), ("api", "B"): ("defaulted", "fake_defaults.lua"),
                   ("api", "C"): ("defaulted", "fake_defaults.lua (nothing)"), ("api", "D"): ("stub", "census name")}
        m = cov.measure(usage, "era", classes)
        self.assertEqual(m["calls"]["substantive"], 0.4)
        self.assertEqual(m["calls"]["defaultedOnly"], 0.2)
        self.assertEqual(m["calls"]["emptyOnPurpose"], 0.2)

    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_probe_counts_a_nothing_source_as_defaulted(self):
        # C_TooltipInfo.GetUnit and GetPlayerFacing are modeled from the character state since feat/bar-defaults
        got = cov.probe("forever", [("cApi", "C_DeathInfo.GetCorpseMapPosition"), ("api", "GetNumDisplayChannels")])
        self.assertEqual(got[("cApi", "C_DeathInfo.GetCorpseMapPosition")], ("defaulted", "fake_defaults.lua (nothing)"))
        self.assertEqual(got[("api", "GetNumDisplayChannels")][0], "defaulted")


class ProbeTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which("luajit"), "luajit is not installed")
    def test_goto_is_missing_because_the_client_lua_rejects_it(self):
        import subprocess
        with tempfile.TemporaryDirectory() as d:
            names = os.path.join(d, "names.tsv")
            with open(names, "w") as f:
                f.write("lua\tgoto\nlua\tcoroutine\n")
            out = subprocess.run(["luajit", "tools/coverage_probe.lua", "era", names], cwd=os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                                 check=True, capture_output=True, text=True).stdout
        rows = {l.split("\t")[1]: l.split("\t")[2] for l in out.splitlines() if l.startswith("lua\t")}
        self.assertEqual(rows["goto"], "missing")
        self.assertEqual(rows["coroutine"], "modeled")


class ProbeSourceTest(unittest.TestCase):
    def test_an_unclassified_source_tag_is_never_counted_as_modeled(self):
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "coverage_probe.lua"), encoding="utf-8") as f:
            text = f.read()
        self.assertNotIn('sourceClass(src) or "modeled"', text)
        self.assertNotIn('sourceClass(from[name]) or "modeled"', text)


class TargetTest(unittest.TestCase):
    def test_release_bar_counts_names_used_by_enough_families_and_only_modeled_or_measured(self):
        usage = {"api": {"A": [5, 5, 0], "B": [3, 3, 0], "C": [2, 2, 0]}, "events": {"E": [9, 9, 0]}}
        classes = {("api", "A"): ("modeled", ""), ("api", "B"): ("defaulted", "fake_typed.lua"), ("api", "C"): ("stub", "")}
        t = cov.target(usage, classes, 3)
        self.assertEqual(t["names"], 2)  # C is below the bar; events are not in the headline
        self.assertEqual(t["substantive"], 0.5)
        self.assertEqual([g[2] for g in t["gaps"]], ["B"])


if __name__ == "__main__":
    unittest.main()
