local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era scenario reads use explicitly configured icons and tiered entrance spells", function()
    W.ok(9, function(ctx)
        local api = C_ScenarioInfo
        T.same(api.GetScenarioIconInfo(11), {})
        T.eq(api.IsTieredEntranceScenario(), false)
        T.eq(api.GetTieredEntranceActiveSpells(), nil)
        local icons = { { x = .4, y = .6, atlas = "Icon", description = "Place" } }
        local fixture = { iconsByMap = { [11] = icons }, tieredEntrance = true, tieredEntranceSpells = { 41 } }
        ctx.state({ scenario = fixture })
        T.same(api.GetScenarioIconInfo(11), icons)
        local returned = api.GetScenarioIconInfo(11)
        returned[1].description = "Changed"
        T.same(api.GetScenarioIconInfo(11), icons)
        T.eq(api.IsTieredEntranceScenario(), true)
        local spells = api.GetTieredEntranceActiveSpells()
        T.same(spells, { 41 })
        spells[1] = 42
        T.same(api.GetTieredEntranceActiveSpells(), { 41 })
        T.same(api.GetScenarioIconInfo(12), {})
        local events = W.watch("SCENARIO_SPELL_UPDATE")
        fixture.tieredEntrance = false
        ctx.state({ scenario = fixture })
        T.same(events, { "SCENARIO_SPELL_UPDATE" })
        T.eq(api.IsTieredEntranceScenario(), false)
        T.eq(api.GetTieredEntranceActiveSpells(), nil)
        ctx.state({ scenario = false })
        T.same(api.GetScenarioIconInfo(11), {})
    end, W.ERA)
end)

finish()
