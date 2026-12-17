local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era reports changed queue groups without exposing Quick Join APIs", function()
    T.eq(W.ok(9, function(ctx)
        local seen = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("SOCIAL_QUEUE_UPDATE")
        frame:SetScript("OnEvent", function(_, _, guid, added)
            seen[#seen + 1] = W.J(guid, added)
        end)
        local function set(ids)
            local groups, queues = {}, {}
            if ids then
                for i, id in ipairs(ids) do queues[i] = { clientID = id } end
                groups[1] = { groupGUID = "Party-1-1", queues = queues }
            end
            ctx.character({ social = { quickJoinSupported = true, quickJoinEnabled = true, groups = groups } })
        end
        set({0})
        set({0})
        set({0, 3, 4})
        set({3})
        set(nil)
        return W.J(table.concat(seen, ","), C_SocialQueue and C_SocialQueue.GetAllGroups)
    end, W.ERA), "returned [Party-1-1|1,Party-1-1|2,Party-1-1|nil,Party-1-1|nil|nil]")
end)

W.finish()
