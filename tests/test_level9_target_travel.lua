local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("level 9 Forever graveyard availability is independent of ghost status", function()
    W.ok(9, function(ctx)
        assert(CanPortGraveyard() == false)
        GameEvent.InitEvents()
        ctx.character({ player = { canPortGraveyard = true, dead = true } })
        assert(CanPortGraveyard() and not UnitIsGhost("player"))
        RepopMe()
        assert(UnitIsGhost("player") and GhostFrame:IsShown())
        ctx.character({ player = { canPortGraveyard = false, dead = true } })
        RepopMe()
        assert(UnitIsGhost("player") and not GhostFrame:IsShown())
    end, W.FOREVER)
end)

test("level 9 rejects a nonboolean graveyard availability", function()
    W.ok(9, function(ctx)
        T.raises(function()
            ctx.character({ player = { canPortGraveyard = "yes" } })
        end, "player.canPortGraveyard")
    end, W.FOREVER)
end)

test("level 9 Forever map action click starts the configured quest spell", function()
    W.ok(9, function(ctx)
        ctx.character({ known = { 92 }, spellbook = { tabs = { { spells = {
            { id = 92, name = "Complete", targetQuestIDs = { [17] = true } },
        } } } } })
        ClickWorldMapActionButton()
        assert(not SpellCanTargetQuest())
        ctx.character({ quests = { mapActionSpell = { spellID = 92, spellVisualKitID = 72 } } })
        local casts = W.watch("UNIT_SPELLCAST_SUCCEEDED")
        ClickWorldMapActionButton()
        assert(SpellCanTargetQuest() and IsQuestIDValidSpellTarget(17) and #casts == 0)
        UseWorldMapActionButtonSpellOnQuest(18)
        assert(SpellCanTargetQuest() and #casts == 0)
        UseWorldMapActionButtonSpellOnQuest(17)
        assert(not SpellCanTargetQuest() and #casts == 1)
    end, W.FOREVER)
end)

test("level 9 rejects an invalid follower cast result", function()
    W.ok(9, function(ctx)
        T.raises(function()
            ctx.character({ spellbook = { tabs = { { spells = {
                { id = 93, garrisonTarget = { followerTypeID = 1, followerCastResults = { ["0x01"] = 15 } } },
            } } } } })
        end, "spell.garrisonTarget.followerCastResults")
    end, W.FOREVER)
end)

test("level 9 Forever garrison target reads follow the pending spell", function()
    W.ok(9, function(ctx)
        local results = Enum.FollowerAbilityCastResult
        ctx.character({ known = { 93 }, spellbook = { tabs = { { spells = {
            { id = 93, garrisonTarget = { followerTypeID = 1, followerCastResults = {
                ["0x01"] = results.Success,
                ["0x02"] = results.InvalidFollowerType,
            } } },
        } } } } })
        assert(SpellCanTargetGarrisonFollower(0) == false)
        CastSpellByID(93)
        assert(SpellCanTargetGarrisonFollower(0))
        local accepted, failure = SpellCanTargetGarrisonFollower("0x01")
        assert(accepted and failure == results.Success)
        local denied, reason = SpellCanTargetGarrisonFollower("0x02")
        assert(denied == false and reason == results.InvalidFollowerType)
        assert(SpellCanTargetGarrisonFollower("0x03") == false)
        SpellStopTargeting()
        assert(SpellCanTargetGarrisonFollower(0) == false)
        assert(SpellCanTargetGarrisonFollower("0x01") == false)
    end, W.FOREVER)
end)

W.finish()
