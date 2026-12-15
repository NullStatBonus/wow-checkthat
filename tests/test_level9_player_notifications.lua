local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("portrait refreshes are distinct from per-unit model changes", function(ctx)
    local seen = W.watch("PORTRAITS_UPDATED", "UNIT_PORTRAIT_UPDATE")
    ctx.character({ player = { portraitRevision = 0 } })
    ctx.character({ player = { portraitRevision = 0, displayID = 123 } })
    ctx.character({ player = { portraitRevision = 1, displayID = 123 } })
    ctx.character({ player = { portraitRevision = 1, displayID = 123 } })
    T.raises(function() ctx.character({ player = { portraitRevision = -1 } }) end, "player.portraitRevision")
    return table.concat(seen, ",")
end, "returned [UNIT_PORTRAIT_UPDATE|player,PORTRAITS_UPDATED]")

W.both("reputation updates report the committed standing by faction ID", function(ctx)
    local frame = CreateFrame("Frame")
    local seen = {}
    frame:RegisterEvent("FACTION_STANDING_CHANGED")
    frame:SetScript("OnEvent", function(_, _, id, standing)
        local value
        if C_Reputation.GetFactionDataByID then
            local data = C_Reputation.GetFactionDataByID(id)
            value = data.currentStanding
        else
            local _, _, _, _, _, current, _, _, _, _, _, _, _, factionID = GetFactionInfo(1)
            T.eq(factionID, id)
            value = current
        end
        seen[#seen + 1] = W.J(id, standing, value)
    end)
    local first = { id = 21, name = "Town", standingID = 4, value = 0 }
    local second = { id = 22, name = "Camp", standingID = 4, value = 100 }
    ctx.character({ reputation = { factions = { first, second } } })
    ctx.character({ reputation = { factions = { second, first } } })
    second.value = 125
    ctx.character({ reputation = { factions = { second, first } } })
    ctx.character({ reputation = { factions = { second } } })
    return table.concat(seen, ",")
end, "returned [22|125|125]")

W.both("spellbook use updates identify the override and expose the cast count", function(ctx)
    local seen = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("SPELL_UPDATE_USES")
    frame:SetScript("OnEvent", function(_, _, id, base)
        seen[#seen + 1] = W.J(id, base, C_Spell.GetSpellCastCount(id))
    end)
    T.eq(C_Spell.GetSpellCastCount(987654), 0)
    local spell = { id = 100, useCount = 2 }
    local patch = { spellbook = { tabs = { { spells = { spell } } }, overrides = { [78] = 100 } } }
    ctx.character(patch)
    ctx.character(patch)
    spell.useCount = 1
    ctx.character(patch)
    patch.spellbook.overrides = nil
    spell.useCount = 0
    ctx.character(patch)
    return table.concat(seen, ",")
end, "returned [100|78|1,100|nil|0]")

W.finish()
