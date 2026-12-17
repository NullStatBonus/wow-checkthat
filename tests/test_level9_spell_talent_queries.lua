local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("level 9 spell specialization names follow the requested book and slot", function(ctx)
    ctx.character({ spellbook = { tabs = {
        { spells = { { id = 101, name = "Stance", specializationNames = { "First", "Second" } }, 102 } },
    } }, pet = { name = "Pet", actions = { { name = "Claw", specializationNames = { "Ferocity" } } } } })
    assert(W.J(GetSpecsForSpell(1, "spell")) == "First|Second")
    assert(W.J(GetSpecsForSpell("Stance", "spell")) == "First|Second")
    assert(W.J(GetSpecsForSpell(1, "pet")) == "Ferocity")
    assert(W.J(GetSpecsForSpell("Claw", "pet")) == "Ferocity")
    assert(select("#", GetSpecsForSpell(2, "spell")) == 0)
    assert(select("#", GetSpecsForSpell(1, "INVALID")) == 0)
    assert(select("#", GetSpecsForSpell("Claw", "spell")) == 0)
end, "returned []")

test("level 9 equipment and ability targets follow the pending garrison spell", function()
    W.ok(9, function(ctx)
        ctx.character({ known = { 101, 102 }, spellbook = { tabs = { { spells = {
            { id = 101, garrisonTarget = { followerTypeID = 1, equipmentName = "Gear",
                followerAbilities = { ["0x01"] = { 7, 8 } } } },
            { id = 102, garrisonTarget = { mission = true } },
        } } } } })
        assert(GetEquipmentNameFromSpell() == nil)
        CastSpellByID(101)
        assert(SpellIsTargeting() and GetEquipmentNameFromSpell() == "Gear")
        assert(GetFollowerTypeIDFromSpell() == 1)
        assert(SpellCanTargetGarrisonFollowerAbility(0, 0))
        assert(SpellCanTargetGarrisonFollowerAbility("0x01", 7))
        assert(not SpellCanTargetGarrisonFollowerAbility("0x01", 9))
        assert(not SpellCanTargetGarrisonFollowerAbility("0x02", 7))
        assert(not SpellCanTargetGarrisonMission())
        SpellStopTargeting()
        assert(not SpellCanTargetGarrisonFollowerAbility(0, 0) and GetEquipmentNameFromSpell() == nil)
        CastSpellByID(102)
        assert(SpellIsTargeting() and SpellCanTargetGarrisonMission())
        assert(GetFollowerTypeIDFromSpell() == nil and GetEquipmentNameFromSpell() == nil)
        SpellStopTargeting()
        assert(not SpellCanTargetGarrisonMission())
    end, W.FOREVER)
end)

test("level 9 rejects a nonstring spell specialization", function()
    W.charError({ spellbook = { tabs = { { spells = { { id = 101, specializationNames = { 2 } } } } } } },
        "spell.specializationNames")
end)

test("level 9 Era talent clear info returns the recorded resource and cost", function()
    W.ok(9, function(ctx)
        ctx.character({ talents = { clearInfo = { resourceName = "Dust", count = 3, texture = 456, spellID = 123, cost = 2 } } })
        assert(W.J(GetTalentClearInfo()) == "Dust|3|456|123|2")
        ctx.character({ talents = { clearInfo = { cost = 0 } } })
        assert(W.J(GetTalentClearInfo()) == "nil|nil|nil|nil|0")
        ctx.character({ talents = false })
        assert(GetTalentClearInfo() == nil)
    end, W.ERA)
end)

W.finish()
