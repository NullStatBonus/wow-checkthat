local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("battle snapshots announce each phase once and expose the active pet to listeners", function(ctx)
    local events = W.watch("PET_BATTLE_OPENING_START", "PET_BATTLE_OPENING_DONE", "PET_BATTLE_PET_CHANGED",
        "PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", "PET_BATTLE_OVER", "PET_BATTLE_CLOSE")
    local current
    local f = CreateFrame("Frame")
    f:RegisterEvent("PET_BATTLE_PET_CHANGED")
    f:SetScript("OnEvent", function(_, _, owner) current = C_PetBattles.GetActivePet(owner) end)
    local battle = { [1] = { active = 1 }, [2] = { active = 1 } }
    ctx.state({ petBattle = battle })
    battle.openingDone = true
    ctx.state({ petBattle = battle })
    battle[2].active, battle.playbackRound = 2, 1
    ctx.state({ petBattle = battle })
    ctx.state({ petBattle = battle })
    battle.over = true
    ctx.state({ petBattle = battle })
    T.raises(function() ctx.state({ petBattle = { playbackRound = -1 } }) end, "playbackRound")
    ctx.state({ petBattle = false })
    ctx.state({ petBattle = false })
    return W.J(current, table.concat(events, ","))
end, "returned [2|PET_BATTLE_OPENING_START,PET_BATTLE_OPENING_DONE,PET_BATTLE_PET_CHANGED|2,"
    .. "PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE|1,PET_BATTLE_OVER,PET_BATTLE_CLOSE]")

test("Forever challenge history cannot complete an unrelated run", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN", "CHALLENGE_MODE_DEATH_COUNT_UPDATED",
            "CHALLENGE_MODE_COMPLETED")
        local c = { frameOpen = true }
        ctx.state({ challenge = c })
        ctx.state({ challenge = c })
        c.active = { mapID = 375, level = 8 }
        ctx.state({ challenge = c })
        c.active.deaths, c.active.timeLost = 1, 5
        ctx.state({ challenge = c })
        ctx.state({ challenge = c })
        local count = W.J(C_ChallengeMode.GetDeathCount())
        ctx.state({ challenge = { completion = { mapChallengeModeID = 20 } } })
        ctx.state({ challenge = { active = { mapID = 375, level = 10 } } })
        ctx.state({ challenge = { completion = { mapChallengeModeID = 375, level = 9 } } })
        ctx.state({ challenge = c })
        local result = { completion = { mapChallengeModeID = 375, level = 8 } }
        ctx.state({ challenge = result })
        ctx.state({ challenge = result })
        return W.J(count, C_ChallengeMode.GetChallengeCompletionInfo().level, table.concat(events, ","))
    end, W.FOREVER), "returned [1|5|8|CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN,CHALLENGE_MODE_DEATH_COUNT_UPDATED,"
        .. "CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN,CHALLENGE_MODE_COMPLETED]")
end)

W.finish()
