local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever scenario spell updates include the visible tiered entrance list", function()
    T.eq(W.ok(9, function(ctx)
        local scenario = { scenarioID = 12, tieredEntrance = true, tieredEntranceSpells = { 41 } }
        ctx.state({ scenario = scenario })
        local changes = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("SCENARIO_SPELL_UPDATE")
        frame:SetScript("OnEvent", function()
            local spells = C_ScenarioInfo.GetTieredEntranceActiveSpells()
            changes[#changes + 1] = spells and table.concat(spells, ",") or "none"
        end)
        scenario.tieredEntranceSpells[2] = 42
        ctx.state({ scenario = scenario })
        ctx.state({ scenario = scenario })
        scenario.tieredEntrance = false
        ctx.state({ scenario = scenario })
        scenario.tieredEntranceSpells[2] = 43
        ctx.state({ scenario = scenario })
        scenario.tieredEntrance = true
        ctx.state({ scenario = scenario })
        return table.concat(changes, "/")
    end, W.FOREVER), "returned [41,42/none/41,43]")
end)

W.finish()
