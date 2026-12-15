local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("glyph targeting: Forever limits attachment and removal to valid spells", function()
    W.ok(9, function(ctx)
        assert(not HasPendingGlyphCast())
        local activation
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ACTIVATE_GLYPH")
        frame:SetScript("OnEvent", function(_, _, id) activation = id end)
        ctx.character({ traits = { glyphs = {
            attached = { [10] = "Original glyph", [20] = "Unrelated glyph" },
            pending = { name = "New glyph", spellIDs = { [10] = true } },
        } } })
        assert(HasPendingGlyphCast() and not IsPendingGlyphRemoval())
        assert(GetPendingGlyphName() == "New glyph" and GetCurrentGlyphNameForSpell(20) == "Unrelated glyph")
        AttachGlyphToSpell(20)
        assert(not activation and HasPendingGlyphCast() and not IsSpellValidForPendingGlyph(20))
        assert(IsSpellValidForPendingGlyph(10) and HasAttachedGlyph(10))
        AttachGlyphToSpell(10)
        assert(activation == 10 and not HasPendingGlyphCast())
        assert(HasAttachedGlyph(10) and GetCurrentGlyphNameForSpell(10) == "New glyph")
        ctx.character({ traits = { glyphs = {
            attached = { [10] = "New glyph" },
            pending = { removal = true, spellIDs = { [10] = true, [20] = true } },
        } } })
        assert(IsPendingGlyphRemoval() and not IsSpellValidForPendingGlyph(20))
        AttachGlyphToSpell(10)
        assert(not HasAttachedGlyph(10) and not IsPendingGlyphRemoval() and not IsCastingGlyph())
        ctx.character({ traits = { glyphs = { pending = true, attached = { [10] = false } } } })
        assert(not HasPendingGlyphCast() and not IsSpellValidForPendingGlyph(10))
        assert(not HasAttachedGlyph(10) and GetCurrentGlyphNameForSpell(10) == nil)
        AttachGlyphToSpell(10)
    end, W.FOREVER)
end)

test("PvP talents: Forever edits require access and an enabled matching slot", function()
    W.ok(9, function(ctx)
        local spec = C_SpecializationInfo
        local updates = 0
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("PLAYER_PVP_TALENT_UPDATE")
        frame:SetScript("OnEvent", function() updates = updates + 1 end)
        local function configure(access)
            ctx.character({ pvp = { canUseTalentUI = access }, traits = {
                pvpTalents = { 72 },
                pvpTalentSlots = {
                    { enabled = true, availableTalentIDs = { 71, 72, 73 } },
                    { enabled = false, availableTalentIDs = { 71 } },
                    { enabled = true, availableTalentIDs = { 71, 72 } },
                },
                pvpTalentInfo = { [71] = { spellID = 101 }, [72] = { spellID = 102 },
                    [73] = { spellID = 103, unlocked = false } },
            } })
        end
        configure(false)
        assert(LearnPvpTalent(71, 1) == false and updates == 0)
        configure(true)
        assert(LearnPvpTalent(71, 2) == false)
        assert(LearnPvpTalent(72, 3) == false) -- Already selected in slot one.
        assert(LearnPvpTalent(73, 1) == false)
        assert(LearnPvpTalent(71, 1) == true)
        assert(spec.GetPvpTalentSlotInfo(1).selectedTalentID == 71)
        assert(spec.GetAllSelectedPvpTalentIDs()[1] == 71)
        assert(spec.GetInspectSelectedPvpTalent("player", 1) == 71)
        LearnPvpTalent(71, 1)
        assert(updates == 1)
        PickupPvpTalent(72)
        assert(not GetCursorInfo())
        PickupPvpTalent(71)
        local kind, _, _, spellID = GetCursorInfo()
        assert(kind == "spell" and spellID == 101)
    end, W.FOREVER)
end)

test("glyph and PvP talent engine calls stay Forever-only at level 9", function()
    W.ok(9, function()
        assert(not rawget(_G, "AttachGlyphToSpell") and not rawget(_G, "LearnPvpTalent"))
    end, W.ERA)
    W.ok(8, function()
        assert(not HasPendingGlyphCast() and LearnPvpTalent(71, 1) == nil)
    end, W.FOREVER)
end)

W.finish()
