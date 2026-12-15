-- Forever's PartyPose queries use the explicit progression snapshot.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local J, ok = W.J, W.ok

test("Forever PartyPose queries select and copy their own records", function()
    T.eq(ok(9, function(ctx)
        local pose = C_PartyPose
        local before = J(pose.GetPartyPoseInfoByID(11), pose.GetPartyPoseInfoByMapID(22), pose.HasExtraAction(11))
        local input = {
            {partyPoseID = 11, mapID = 22, titleText = "Victory", extraButtonText = "Continue",
                widgetSetID = 6, victoryModelSceneID = 31, defeatModelSceneID = 32,
                victorySoundKitID = 41, defeatSoundKitID = 42, uiTextureKit = "test", flags = 0, hasExtraAction = false},
            {partyPoseID = 22, mapID = 33, titleText = "Ready", hasExtraAction = true},
        }
        ctx.state({progression = {partyPoses = input}})
        input[1].titleText = "Changed input"
        local row = pose.GetPartyPoseInfoByMapID(22)
        local map = J(row.partyPoseID, row.mapID, row.titleText, row.widgetSetID, row.victoryModelSceneID,
            row.defeatModelSceneID, row.victorySoundKitID, row.defeatSoundKitID, row.uiTextureKit,
            row.flags, row.extraButtonText, row.hasExtraAction)
        row.titleText = "Changed output"
        local byID = J(pose.GetPartyPoseInfoByID(11).titleText, pose.GetPartyPoseInfoByID(22).titleText)
        local extra = J(pose.HasExtraAction(11), pose.HasExtraAction(22), pose.HasExtraAction(99))
        ctx.state({progression = false})
        return J(before, map, byID, extra, pose.GetPartyPoseInfoByMapID(22), pose.HasExtraAction(22))
    end, W.FOREVER), "returned [nil|nil|false|11|22|Victory|6|31|32|41|42|test|0|Continue|nil|Victory|Ready|false|true|false|nil|false]")
end)

test("Forever PartyPose avoids choosing between ambiguous map records", function()
    T.eq(ok(9, function(ctx)
        ctx.state({progression = {partyPoses = {
            {partyPoseID = 11, mapID = 22, titleText = "First", hasExtraAction = false},
            {partyPoseID = 12, mapID = 22, titleText = "Second", hasExtraAction = true},
        }}})
        return J(C_PartyPose.GetPartyPoseInfoByMapID(22), C_PartyPose.GetPartyPoseInfoByID(12).titleText,
            C_PartyPose.HasExtraAction(12))
    end, W.FOREVER), "returned [nil|Second|true]")
end)

test("Era omits the PartyPose namespace", function()
    T.eq(ok(9, function() return J(type(C_PartyPose)) end, W.ERA), "returned [nil]")
end)

W.finish()
