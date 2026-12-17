local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("banked trial experience announces the player and exposes the new value", function(ctx)
    local xp = {}
    local frame = CreateFrame("Frame")
    frame:RegisterUnitEvent("PLAYER_TRIAL_XP_UPDATE", "player")
    frame:SetScript("OnEvent", function(_, _, ...)
        xp[#xp + 1] = W.J(...)
        xp[#xp + 1] = UnitTrialXP("player")
    end)
    ctx.character({ player = { trial = true, trialXP = 25 } })
    ctx.character({ player = { trial = true, trialXP = 25 } })
    ctx.character({ player = { trial = true, trialXP = 0 } })
    T.raises(function() ctx.character({ player = { trial = true, trialXP = -1 } }) end, "player.trialXP")
    return table.concat(xp, ",")
end, "returned [player,25,player,0]")

W.both("trial money cap fires when a restricted balance crosses its configured limit", function(ctx)
    local player = { trial = true, restrictedAccount = { maxMoney = 100 } }
    ctx.character({ player = player, money = 90 })
    local seen = W.watch("TRIAL_CAP_REACHED_MONEY")
    ctx.character({ money = 100 })
    ctx.character({ money = 110 })
    ctx.character({ money = 90 })
    ctx.character({ money = 110 })
    ctx.character({ player = { restrictedAccount = { maxMoney = 100 } }, money = 90 })
    ctx.character({ money = 100 })
    return table.concat(seen, ",")
end, "returned [TRIAL_CAP_REACHED_MONEY,TRIAL_CAP_REACHED_MONEY]")

W.both("a completed soft interaction belongs to the current target", function(ctx)
    local target = { name = "Guide", guid = "Creature-0-0-0-0-1-1", interactions = 0 }
    local seen = W.watch("PLAYER_SOFT_TARGET_INTERACTION")
    ctx.character({ softinteract = target })
    target.interactions = 1
    ctx.character({ softinteract = target })
    ctx.character({ softinteract = target })
    target.interactions = 0
    ctx.character({ softinteract = target })
    target.guid, target.interactions = "Creature-0-0-0-0-2-1", 1
    ctx.character({ softinteract = target })
    target.interactions, target.interactable = 2, false
    ctx.character({ softinteract = target })
    target.interactions = -1
    T.raises(function() ctx.character({ softinteract = target }) end, "softinteract.interactions")
    return table.concat(seen, ",")
end, "returned [PLAYER_SOFT_TARGET_INTERACTION]")

test("Forever area updates follow stable unit identities", function()
    T.eq(W.ok(9, function(ctx)
        local target = { name = "Guide", guid = "Creature-0-0-0-0-1-1", areaID = 10 }
        local member = { name = "Scout", guid = "Player-1-00000002", areaID = 10 }
        local seen = W.watch("UNIT_AREA_CHANGED")
        local patch = { target = target, group = { type = "party", members = { member } } }
        ctx.character(patch)
        target.areaID, member.areaID = 11, 11
        ctx.character(patch)
        ctx.character(patch)
        target.guid, target.areaID = "Creature-0-0-0-0-2-1", 12
        ctx.character(patch)
        return table.concat(seen, ",")
    end, W.FOREVER), "returned [UNIT_AREA_CHANGED|party1,UNIT_AREA_CHANGED|target]")
end)

W.finish()
