"""ct test with a saved variables file, ctx.quit, ctx.crash and ctx.savedText (#1060)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = """local f = CreateFrame("Frame")
Saw = {}
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ADDONS_UNLOADING", "PLAYER_LOGOUT" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", function(_, event, a, b)
    if event == "ADDON_LOADED" and a == "SavedOne" then
        SavedOneDB = SavedOneDB or { count = 0, first = true }
        SavedOneCharDB = SavedOneCharDB or {}
    elseif event == "PLAYER_ENTERING_WORLD" then Saw.initial, Saw.reloading = a, b
    elseif event == "ADDONS_UNLOADING" then SavedOneDB.closing = a
    elseif event == "PLAYER_LOGOUT" then SavedOneDB.logouts = (SavedOneDB.logouts or 0) + 1 end
end)
"""
TOC = "## Interface: %s\n## Title: SavedOne\n## SavedVariables: SavedOneDB\n## SavedVariablesPerCharacter: SavedOneCharDB\nSavedOne.lua\n"
OLD = '\r\nSavedOneDB = {\r\n["count"] = 41,\r\n["note"] = "|cffff0000old|r",\r\n}\r\n'
TESTS = """local ct = ...
local FILE = { savedVariablesFile = "old.lua" }
ct.test("starts from the file", FILE, function(ctx)
    ctx.eq(SavedOneDB.count, 41)
    ctx.eq(SavedOneDB.first, nil)
    local h = assert(io.open(HERE .. "/old.lua", "rb"))
    ctx.eq(ctx.savedText(), h:read("*a"))
    h:close()
    SavedOneDB.count = 42
    ctx.reload()
    ctx.eq(SavedOneDB.count, 42)
    ctx.ok(ctx.savedText():find('["count"] = 42,', 1, true))
    ctx.ok(ctx.savedText():find('["note"] = "|cffff0000old|r",', 1, true))
end)
ct.test("a character file", { savedVariablesFile = { account = "old.lua", character = "char.lua" } }, function(ctx)
    ctx.eq(SavedOneCharDB.who, "me")
    ctx.reload({ character = { name = "Alt" } })
    ctx.eq(SavedOneCharDB.who, nil)
    ctx.reload({ character = { name = "Tester" } })
    ctx.eq(SavedOneCharDB.who, "me")
    ctx.eq(ctx.savedText("character"), '\\r\\nSavedOneCharDB = {\\r\\n["who"] = "me",\\r\\n}\\r\\n')
end)
ct.test("quit saves and logs in again", function(ctx)
    SavedOneDB.count = 0.1 + 0.2
    SavedOneDB.keys = { [0.1 + 0.2] = "sum", [math.huge] = "endless" }
    ctx.quit()
    ctx.eq(SavedOneDB.keys[0.3], "sum")
    ctx.eq(SavedOneDB.keys[math.huge], nil)
    ctx.ok(SavedOneDB.count == 0.3, "sixteen digits")
    ctx.eq(SavedOneDB.closing, true)
    ctx.eq(SavedOneDB.logouts, 1)
    ctx.eq(Saw.initial, true)
    ctx.eq(Saw.reloading, false)
    ctx.reload()
    ctx.eq(SavedOneDB.closing, false)
    ctx.eq(Saw.initial, false)
    ctx.eq(Saw.reloading, true)
end)
ct.test("a crash loses what was not saved", FILE, function(ctx)
    SavedOneDB.count = 1
    ctx.crash()
    ctx.eq(SavedOneDB.count, 41)
    ctx.eq(SavedOneDB.logouts, nil)
    ctx.eq(Saw.initial, true)
    SavedOneDB.count = 2
    ctx.reload()
    SavedOneDB.count = 3
    ctx.crash()
    ctx.crash()
    ctx.eq(SavedOneDB.count, 2)
end)
ct.test("a crash before the first save", function(ctx)
    ctx.eq(ctx.savedText(), "\\r\\nSavedOneDB = nil\\r\\n")
    SavedOneDB.count = 5
    ctx.crash()
    ctx.eq(SavedOneDB.count, 0)
end)
ct.test("an unknown file name", function(ctx) ctx.raises(function() ctx.savedText("realm") end, "account") end)
"""


@unittest.skipUnless(shutil.which("luajit"), "needs luajit")
class SavedVariablesFile(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.addon = os.path.join(self.temp.name, "SavedOne")
        self.tests = os.path.join(self.addon, "tests")
        os.makedirs(self.tests)
        self.put("SavedOne_Vanilla.toc", TOC % "11509")
        self.put("SavedOne_Camelot.toc", TOC % "16001")
        self.put("SavedOne.lua", ADDON)
        self.put("tests/old.lua", OLD)
        self.put("tests/char.lua", '\r\nSavedOneCharDB = {\r\n["who"] = "me",\r\n}\r\n')

    def put(self, name, text):
        with open(os.path.join(self.addon, name), "w", encoding="utf-8", newline="") as f:
            f.write(text)

    def run_tests(self, tests, **env):
        self.put("tests/test_saved.lua", "local HERE = %s\n%s" % (json.dumps(self.tests.replace(os.sep, "/")), tests))
        out = os.path.join(self.temp.name, "out.json")
        p = subprocess.run([sys.executable, os.path.join(ROOT, "tools", "ct.py"), "test", self.addon, "--format", "json", "-o", out],
                           cwd=self.temp.name, capture_output=True, text=True, env=dict(os.environ, **env))
        report = ""
        if os.path.exists(out):
            with open(out, encoding="utf-8") as f:
                report = f.read()
        return p.returncode, p.stdout + p.stderr + report

    def test_file_quit_and_crash(self):
        for fork in ("1", "0"):
            with self.subTest(fork=fork):
                code, text = self.run_tests(TESTS, CT_FORK=fork)
                self.assertEqual(code, 0, text)

    def test_a_missing_file_with_a_copy_loads_the_copy_only_on_forever(self):
        """Measured, one reading for each client (#1060, #1086)."""
        self.put("tests/gone.lua.bak", OLD)
        for fork in ("1", "0"):
            with self.subTest(fork=fork):
                code, text = self.run_tests("local ct = ...\nct.test('x', { savedVariablesFile = 'gone.lua' }, function(ctx)\n"
                                            "ctx.eq(SavedOneDB.first, ct.client == 'era' or nil); ctx.reload(); ctx.eq(SavedOneDB.first, ct.client == 'era' or nil) end)\n", CT_FORK=fork)
                self.assertEqual(code, 0, text)
        code, text = self.run_tests("local ct = ...\nct.test('x', { savedVariablesFile = 'nowhere.lua' }, function() end)\n")
        self.assertEqual(code, 1, text)
        self.assertIn("savedVariablesFile:", text)

    @unittest.skipIf(os.name == "nt" or getattr(os, "geteuid", lambda: 1)() == 0, "needs file permissions")
    def test_an_unreadable_file_is_an_error_beside_a_copy(self):
        self.put("tests/locked.lua", OLD)
        self.put("tests/locked.lua.bak", OLD)
        os.chmod(os.path.join(self.addon, "tests", "locked.lua"), 0)
        code, text = self.run_tests("local ct = ...\nct.test('x', { savedVariablesFile = 'locked.lua' }, function() end)\n")
        self.assertEqual(code, 1, text)
        self.assertIn("Permission denied", text)

    def test_a_damaged_file_loads_nothing(self):
        """Measured on both clients (#1060, #1086): the addon starts as if it had no file."""
        self.put("tests/old.lua", OLD[:-10])
        for fork in ("1", "0"):
            with self.subTest(fork=fork):
                code, text = self.run_tests("local ct = ...\nct.test('x', { savedVariablesFile = 'old.lua' }, function(ctx)\n"
                                            "ctx.eq(SavedOneDB.first, true); ctx.eq(SavedOneDB.count, 0); ctx.reload(); ctx.eq(SavedOneDB.count, 0) end)\n", CT_FORK=fork)
                self.assertEqual(code, 0, text)
                self.assertIn("old.lua, line 4: a string has no end", text)
                self.assertIn("starts without saved data", text)

    def test_a_file_with_code_is_refused_and_never_runs(self):
        self.put("tests/old.lua", 'SavedOneDB = { count = error("ran") }\n')
        code, text = self.run_tests(TESTS)
        self.assertNotEqual(code, 0)
        self.assertIn("The game never writes such a file", text)
        self.assertNotIn("ran", text.replace("ran out", ""))

    def test_wrong_options(self):
        for options, want in (('{ savedVariablesFile = "none.lua" }', "none.lua"),
                              ('{ savedVariablesFile = "old.lua", savedVariables = {} }', "not both"),
                              ('{ savedVariablesFile = "old.lua", level = 8 }', "needs offline level 9"),
                              ('{ savedVariablesFile = { realm = "old.lua" } }', "takes account and character"),
                              ("{ savedVariablesFile = {} }", "is a path")):
            with self.subTest(options=options):
                code, text = self.run_tests("local ct = ...\nct.test('x', %s, function() end)\n" % options)
                self.assertNotEqual(code, 0)
                self.assertIn(want, text)

    def test_a_variable_the_toc_does_not_declare_is_left_out(self):
        self.put("tests/old.lua", OLD + "Retired = 1\r\n")
        code, text = self.run_tests("local ct = ...\nct.test('x', { savedVariablesFile = 'old.lua' }, function(ctx) ctx.eq(Retired, nil); ctx.eq(SavedOneDB.count, 41) end)\n")
        self.assertEqual(code, 0, text)
        self.assertIn("holds Retired, which the TOC does not declare", text)


if __name__ == "__main__":
    unittest.main()
