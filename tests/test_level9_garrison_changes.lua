local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever garrison interaction snapshots announce NPC openings and shipyard closure", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("GARRISON_ARCHITECT_OPENED", "GARRISON_RECRUITMENT_NPC_OPENED",
            "GARRISON_SHIPYARD_NPC_OPENED", "GARRISON_SHIPYARD_NPC_CLOSED",
            "GARRISON_TALENT_NPC_OPENED", "GARRISON_TALENT_NPC_CLOSED")
        local garrison = {
            architectOpen = true, architectFollowerTypeID = 1, shipyardNPCFollowerTypeID = 2,
            recruiter = { open = true, followerTypeID = 1 }, currentTreeID = 40, talentGarrisonTypeID = 3,
        }
        ctx.state({ garrison = garrison })
        ctx.state({ garrison = garrison })
        C_Garrison.CloseTalentNPC()
        ctx.advance(0)
        ctx.state({ garrison = false })
        return table.concat(events, ",")
    end, W.FOREVER), "returned [GARRISON_ARCHITECT_OPENED|1,GARRISON_RECRUITMENT_NPC_OPENED|1,"
        .. "GARRISON_SHIPYARD_NPC_OPENED|2,GARRISON_TALENT_NPC_OPENED|3|40,"
        .. "GARRISON_TALENT_NPC_CLOSED,GARRISON_SHIPYARD_NPC_CLOSED]")
end)

test("Forever garrison site announces invasion availability after it changes", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("GARRISON_INVASION_AVAILABLE", "GARRISON_INVASION_UNAVAILABLE")
        local frame = CreateFrame("Frame")
        local seen
        frame:RegisterEvent("GARRISON_INVASION_AVAILABLE")
        frame:SetScript("OnEvent", function() seen = C_Garrison.IsInvasionAvailable() end)
        local garrison = { sites = { [2] = { invasionAvailable = true } } }
        ctx.state({ garrison = garrison })
        ctx.state({ garrison = garrison })
        ctx.state({ garrison = false })
        return W.J(seen, C_Garrison.IsInvasionAvailable(), table.concat(events, ","))
    end, W.FOREVER), "returned [true|false|GARRISON_INVASION_AVAILABLE,GARRISON_INVASION_UNAVAILABLE]")
end)

test("Forever garrison follower updates announce durability and XP with old progression fields", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("GARRISON_FOLLOWER_DURABILITY_CHANGED", "GARRISON_FOLLOWER_XP_CHANGED")
        local follower = { followerID = "A", followerTypeID = 1, durability = 3,
            xp = 90, level = 99, quality = 2, xpEarned = 100 }
        local function seed() ctx.state({ garrison = { followers = { follower } } }) end
        seed()
        follower.durability, follower.xp, follower.level, follower.xpEarned = 2, 10, 100, 120
        seed()
        seed()
        follower.xpEarned = -1
        T.raises(seed, "garrison")
        return W.J(C_Garrison.GetFollowerXP("A"), table.concat(events, ","))
    end, W.FOREVER), "returned [10|GARRISON_FOLLOWER_DURABILITY_CHANGED|1|A|2,GARRISON_FOLLOWER_XP_CHANGED|1|A|20|90|99|2]")
end)

test("Forever garrison mission reward info announces the changed database ID", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("GARRISON_MISSION_REWARD_INFO")
        local frame = CreateFrame("Frame")
        local amount
        frame:RegisterEvent("GARRISON_MISSION_REWARD_INFO")
        frame:SetScript("OnEvent", function(_, _, id, dbID)
            amount = C_Garrison.GetMissionRewardInfo(id, dbID)[1].quantity
        end)
        local garrison = { missions = { { missionID = 7, rewardsByID = {} } } }
        ctx.state({ garrison = garrison })
        garrison.missions[1].rewardsByID["M-1"] = { { itemID = 42, quantity = 3 } }
        ctx.state({ garrison = garrison })
        ctx.state({ garrison = garrison })
        ctx.state({ garrison = false })
        return W.J(amount, table.concat(events, ","))
    end, W.FOREVER), "returned [3|GARRISON_MISSION_REWARD_INFO|7|M-1]")
end)

W.finish()
