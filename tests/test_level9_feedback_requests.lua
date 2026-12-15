local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("survey accept records a local open request on " .. client, function()
        T.eq(W.ok(9, function(ctx)
            local idle = ctx.state().surveyOpenRequested == nil
            local results = select("#", C_WowSurvey.OpenSurvey())
            return W.J(idle, results, ctx.state().surveyOpenRequested)
        end, client), "returned [true|0|true]")
    end)
end

test("Forever records an extra action for an eligible party pose", function()
    T.eq(W.ok(9, function(ctx)
        ctx.state({ progression = { partyPoses = {
            { partyPoseID = 12, mapID = 1, hasExtraAction = true },
            { partyPoseID = 13, mapID = 2, hasExtraAction = false },
        } } })
        C_PartyPose.ExtraAction(13)
        local idle = ctx.state().partyPoseExtraActionRequest == nil
        local results = select("#", C_PartyPose.ExtraAction(12))
        C_PartyPose.ExtraAction(99)
        return W.J(idle, results, ctx.state().partyPoseExtraActionRequest)
    end, W.FOREVER), "returned [true|0|12]")
end)

finish()
