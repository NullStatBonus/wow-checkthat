local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " spell queries distinguish missing spells, costs and recharges", function()
        W.withRealData()
        W.ok(9, function(ctx)
            local s = C_Spell
            for _, id in ipairs({ 2, "player", "target" }) do
                assert(select("#", s.GetSpellIDForSpellIdentifier(id)) == 0)
                assert(select("#", s.GetSpellCooldown(id)) == 0)
                assert(select("#", s.GetSpellLossOfControlCooldownInfo(id)) == 0)
                assert(select("#", s.GetSpellPowerCost(id)) == 0)
            end
            assert(select("#", s.GetSpellChargeDuration(133)) == 0)
            assert(select("#", s.GetSpellPowerCost(6603)) == 0)
            assert(s.GetSpellIDForSpellIdentifier(1) == 1 and s.GetSpellCooldown(133, "player"))
            ctx.character({ cooldowns = { spells = { [2] = { start = 5, duration = 8,
                charges = { start = 10, duration = 3 }, lossOfControl = { duration = 4 } } } },
                player = { spellCosts = { [6603] = { { cost = 7 } } } } })
            assert(s.GetSpellIDForSpellIdentifier(2) == 2 and s.GetSpellCooldown(2).duration == 8)
            assert(s.GetSpellLossOfControlCooldownInfo(2).duration == 4)
            assert(s.GetSpellChargeDuration(2):GetTotalDuration() == 3 and s.GetSpellPowerCost(6603)[1].cost == 7)
        end, client[2])
    end)
end

test("Era global spell queries preserve legacy tuples", function()
    W.withRealData()
    W.ok(9, function()
        for _, f in ipairs({ GetSpellSubtext, IsPassiveSpell, IsUsableSpell, IsCurrentSpell, GetSpellPowerCost }) do
            assert(select("#", f()) == 0)
        end
        assert(C_Spell.GetSpellLink(1, 2) and select("#", C_Spell.GetSpellCooldown(0)) == 0)
        assert(select("#", GetSpellCooldown(133, "player")) == 0)
        assert(select("#", GetSpellCooldown("target")) == 0)
        assert(select("#", GetSpellCooldown(1, "spell")) == 4 and select("#", GetSpellCooldown(2)) == 4)
        assert(select("#", GetSpellPowerCost(2)) == 0 and #GetSpellPowerCost(6603) == 0)
        assert(select("#", IsUsableSpell(0)) == 2 and select("#", IsCurrentSpell("target")) == 1)
    end, W.ERA)
end)

test("Forever missing glyph links and flyouts have no results", function()
    W.withRealData()
    W.ok(9, function(ctx)
        assert(C_Spell.GetSpellLink(1) and select("#", C_Spell.GetSpellLink(1, 2)) == 0)
        assert(select("#", GetFlyoutInfo(1)) == 0 and select("#", GetFlyoutSlotInfo(1, 1)) == 0)
        ctx.character({ flyouts = { [1] = { name = "Travel", slots = { 133 } } } })
        assert(select("#", GetFlyoutInfo(1)) == 4 and GetFlyoutSlotInfo(1, 1) == 133)
    end, W.FOREVER)
end)

W.finish()
