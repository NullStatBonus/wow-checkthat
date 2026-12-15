"""Measured answers through client helpers still belong to the addon caller."""

import shutil
import subprocess
import unittest

import ct


class MeasurementAttribution(unittest.TestCase):
    @unittest.skipUnless(shutil.which("luajit"), "needs luajit")
    def test_client_helpers_require_an_addon_frame(self):
        script = """
local _, _, _, _, H = dofile("tests/harness.lua")()
local install = dofile("tests/fake_measured.lua")
local st = {
    installedFrom = { UnitHasPowerType = "fake_typed.lua" },
    surface = { build = "1.15.9.71313" },
    uiSource = { folder = "/stock" },
}
UnitHasPowerType = function() end
install(st, { UnitHasPowerType = { ["player,1"] = {
    build = "1.15.9.70576", n = 1, v = { ["1"] = 42 },
} } })
local counts = {}
local ns = {}
local stop = H.recordEmptyCalls(st, { "@/addon/" }, { "/tests/" }, counts, nil, ns)

local function reader(source)
    return assert(loadstring([[
        return function()
            local value = UnitHasPowerType("player", 1)
            return value
        end
    ]], source))()
end
local function caller(source)
    return assert(loadstring([[
        return function(read)
            local value = read()
            return value
        end
    ]], source))()
end
local model = reader("@tests/fake_character.lua")
local stock = reader("@/stock/Interface/AddOns/Blizzard_SharedXML/Test.lua")
local unrelated = reader("@/other/Blizzard_SharedXML/Test.lua")
local addon = caller("@/addon/Core.lua")
local test = caller("@/addon/tests/test_read.lua")
local runner = caller("@tools/entry_runner.lua")
ns.weekly = assert(loadstring("return function(read) return read() end", "@/addon/Core.lua"))()
local via = assert(loadstring("return function(t, read) local x = t.weekly(read); return x end",
    "@/addon/tests/test_read.lua"))()
assert(via(ns, stock) == 42)
assert(via(ns, model) == 42)
assert(via(ns, unrelated) == 42)
assert(addon(model) == 42)
assert(addon(stock) == 42)
assert(addon(unrelated) == 42)
assert(test(model) == 42)
assert(test(stock) == 42)
assert(runner(model) == 42)
assert(runner(stock) == 42)
assert(reader("@/addon/Core.lua")() == 42)
assert(reader("@/addon/tests/test_read.lua")() == 42)
stop()
local read = counts.UnitHasPowerType
assert(read and read.exact == 5 and read.stale == 5,
    "expected five stale exact addon answers, got " .. tostring(read and read.stale))
"""
        run = subprocess.run(
            ["luajit", "-"], input=script, text=True, capture_output=True, cwd=ct.ROOT, check=False
        )
        self.assertEqual(run.returncode, 0, run.stderr)
