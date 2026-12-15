local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " I15 nameplate sizes and CVars", function()
        W.final(function(_, st)
            local read = readers()
            if name == "forever" then
                -- Recreate the observed profile's settings that differ numerically from defaults.
                SetCVar("nameplateMinScale", "1")
                SetCVar("nameplateSelectedScale", "1")
                SetCVar("nameplateShowEnemies", "1")
            end
            sample(st, "I15", function(expected)
                local actual = read("I15")
                for cvar, row in pairs(expected.cvars) do
                    local result = actual.cvars[cvar]
                    T.eq(select("#", C_CVar.GetCVarDefault(cvar)), row.default.n, cvar)
                    -- Current values can use shorter numeric spellings in the capture.
                    local value = row.value.v[1]
                    if tonumber(value) and tonumber(result.value.v[1]) == tonumber(value) then
                        result.value.v[1] = value
                    end
                end
                T.same(actual, expected)
            end)
        end, toc)
    end)
    test(name .. " level 8 nameplate CVar defaults keep their earlier shape", function()
        W.ok(8, function()
            T.eq(GetCVarDefault("nameplateShowFriends"), "0")
            T.eq(select("#", GetCVarDefault("unusedNameplateCalibrationCVar")), 1)
        end, toc)
    end)
end

W.finish()
