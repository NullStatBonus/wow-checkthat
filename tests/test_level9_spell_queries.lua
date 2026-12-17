local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("level 9 specialization spells distinguish player, pet, and completed inspect", function(ctx)
    ctx.character({
        talents = { tabs = {
            { spells = { { spellID = 101, level = 10 }, { spellID = 102, level = 12 } } },
            { spells = { { spellID = 103, level = 14 } } },
        } },
        pet = { name = "Companion", specializations = { { spells = { { spellID = 201, level = 16 } } } } },
        target = { name = "Inspectee", guid = "Player-1-00000501", class = "WARRIOR",
            specializations = { { spells = { { spellID = 301, level = 18 } } } },
            pet = { specializations = { { spells = { { spellID = 401, level = 20 } } } } },
        },
    })
    assert(W.J(GetSpecializationSpells(1)) == "101|10|102|12")
    assert(W.J(GetSpecializationSpells(2)) == "103|14")
    assert(W.J(GetSpecializationSpells(1, false, true)) == "201|16")
    assert(select("#", GetSpecializationSpells(3)) == 0)
    NotifyInspect("target")
    assert(select("#", GetSpecializationSpells(1, true)) == 0)
    local data
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("INSPECT_READY")
    frame:SetScript("OnEvent", function()
        data = W.J(GetSpecializationSpells(1, true))
    end)
    ctx.advance(0.01)
    assert(data == "301|18")
    assert(W.J(GetSpecializationSpells(1, true, true)) == "401|20")
    ctx.character({ target = { name = "New target", class = "WARRIOR" } })
    assert(select("#", GetSpecializationSpells(1, true)) == 0)
    ClearInspectPlayer()
    assert(select("#", GetSpecializationSpells(1, true)) == 0)
end, "returned []")

W.both("level 9 pet spell pickup resolves a spell ID against the pet book", function(ctx)
    ctx.character({ known = { 101, 201 },
        spellbook = { tabs = { { spells = { 101, 201 } } } },
        pet = { name = "Companion", spells = 2, actions = {
            { name = "Follow", spellID = 1, isToken = true },
            { name = "Claw", spellID = 201 },
        } },
    })
    if PickupSpell then PickupSpell(101) else C_SpellBook.PickupSpellBookItem(1, Enum.SpellBookSpellBank.Player) end
    PickupPetSpell(101)
    PickupPetSpell(1)
    assert(W.J(GetCursorInfo()) == "spell|1|spell|101")
    PickupPetSpell(201)
    assert(W.J(GetCursorInfo()) == "petaction|201|2")
    ClearCursor()
    if C_SpellBook.PickupSpellBookItem then
        C_SpellBook.PickupSpellBookItem(2, Enum.SpellBookSpellBank.Pet)
    else
        PickupSpellBookItem(2, BOOKTYPE_PET)
    end
    assert(W.J(GetCursorInfo()) == "petaction|201|2")
    ClearCursor()
    ctx.character({ pet = false })
    PickupPetSpell(201)
    assert(GetCursorInfo() == nil)
end, "returned []")

W.both("level 9 empower minimum hold is read from the live empowered channel", function(ctx)
    ctx.character({ casting = { player = { name = "Empower", channel = true,
        duration = 2, empower = { stages = { 1 }, hold = 1, minHoldTime = 375 } } } })
    assert(GetUnitEmpowerMinHoldTime("player") == 375)
    assert(GetUnitEmpowerStageDuration("player", 0) == 1000)
    assert(GetUnitEmpowerHoldAtMaxTime("player") == 1000)
    assert(GetUnitEmpowerMinHoldTime("target") == 0)
    ctx.advance(2.01)
    assert(GetUnitEmpowerMinHoldTime("player") == 0)
end, "returned []")

test("level 9 rejects a negative empower minimum hold", function()
    W.charError({ casting = { player = { name = "Empower", channel = true,
        empower = { stages = { 1 }, minHoldTime = -1 } } } }, "casting: empower.minHoldTime")
end)

W.finish()
