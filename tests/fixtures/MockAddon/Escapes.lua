-- Fixture (#375, #372): the game loads this file; LuaJIT alone would reject the unknown escape \M.
local _, ns = ...
ns.path = "Interface\Minimap\Border"
ns.hex = "\x41"
ns.zoom = GetCVar("minimapZoom")
ns.zoom2 = GetCVar("minimapZoom")
ns.map = C_Map.GetMapInfo(1415)
CheckThat.Entry("MockAddon", "escapes", function() return ns.path, ns.hex end)
CheckThat.Entry("MockAddon", "zoom", function() return IsInGroup() end)
CheckThat.Entry("MockAddon", "inf", function() return GetNumGroupMembers(math.huge) end)
