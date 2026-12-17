local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever garrison snapshots expose the new mission before announcing it and coalesce receipts", function()
    T.eq(W.ok(9, function(ctx)
        local g = C_Garrison
        local events = W.watch("GARRISON_SHOW_LANDING_PAGE", "GARRISON_HIDE_LANDING_PAGE",
            "GARRISON_MISSION_NPC_OPENED", "GARRISON_MISSION_NPC_CLOSED",
            "GARRISON_SHIPMENT_RECEIVED", "GARRISON_RANDOM_MISSION_ADDED")
        local state = { landingPageShown = true, atMissionNPC = true, missionNPCFollowerTypeID = 1,
            missions = { { missionID = 3, followerTypeID = 1 } }, shipmentsReceived = 4 }
        ctx.state({ garrison = state })
        local observed
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("GARRISON_RANDOM_MISSION_ADDED")
        frame:SetScript("OnEvent", function(_, _, kind, id)
            observed = g.GetAvailableMissions(kind)[2].missionID == id and g.IsAtGarrisonMissionNPC()
        end)
        state.missions[2] = { missionID = 7, followerTypeID = 1, isRandom = true }
        state.shipmentsReceived = 6
        ctx.state({ garrison = state })
        ctx.state({ garrison = state })
        state.shipmentsReceived = 0
        ctx.state({ garrison = state })
        g.CloseMissionNPC()
        ctx.advance(0)
        ctx.state({ garrison = false })
        return W.J(observed, table.concat(events, ","))
    end, W.FOREVER), "returned [true|GARRISON_SHOW_LANDING_PAGE,GARRISON_MISSION_NPC_OPENED|1,"
        .. "GARRISON_SHIPMENT_RECEIVED,GARRISON_RANDOM_MISSION_ADDED|1|7,GARRISON_MISSION_NPC_CLOSED,GARRISON_HIDE_LANDING_PAGE]")
end)

test("Forever rejects malformed garrison transitions before replacing the snapshot", function()
    T.eq(W.ok(9, function(ctx)
        ctx.state({ garrison = { atMissionNPC = true } })
        for _, row in ipairs({ { shipmentsReceived = -1 }, { missionNPCFollowerTypeID = "x" },
            { landingPageShown = 1 }, { missions = { { isRandom = true } } } }) do
            T.raises(function() ctx.state({ garrison = row }) end, "garrison")
        end
        return C_Garrison.IsAtGarrisonMissionNPC()
    end, W.FOREVER), "returned [true]")
end)

W.finish()
