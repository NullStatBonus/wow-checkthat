-- One manifest for the original direct entry point and tests/run.lua.
local parts = { "units", "inventory", "services", "panels" }
for i, name in ipairs(parts) do
    parts[i] = "tests/character/test_level9_character_" .. name .. ".lua"
end
function parts.suite()
    local _, test, T, finish, H = dofile("tests/harness.lua")()
    local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
    return { W = W, test = test, T = T, H = H }
end
return parts
