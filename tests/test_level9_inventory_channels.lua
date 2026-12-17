local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ "era", "forever" }) do
    local data = W.inventory(client)
    test(client .. " inventory separates joined channels from the local General index", function()
        W.ok(9, function(ctx)
            local c = C_ChatInfo
            local channels = { { name = "General", zoneChannelID = 1 }, { name = "Trade" }, { name = "Local" } }
            if client == "forever" then
                channels[4], channels[5] = { name = "Group" }, { name = "Custom" }
            end
            ctx.character({ channels = channels })
            T.same({ c.GetNumActiveChannels() }, data.value["C_ChatInfo.GetNumActiveChannels"])
            if client == "forever" then
                T.same({ c.GetGeneralChannelLocalID() }, data.type["C_ChatInfo.GetGeneralChannelLocalID"])
                channels[1], channels[2] = channels[2], channels[1]
                ctx.character({ channels = channels })
                T.eq(c.GetGeneralChannelLocalID(), 2)
                T.eq(c.GetGeneralChannelID(), 1)
            else
                T.eq(c.GetGeneralChannelLocalID, nil)
            end
            LeaveChannelByName("General")
            T.eq(c.GetNumActiveChannels(), #channels - 1)
            if client == "forever" then T.eq(select("#", c.GetGeneralChannelLocalID()), 1); T.eq(c.GetGeneralChannelLocalID(), nil) end
        end, client == "era" and W.ERA or W.FOREVER)
    end)
end
W.finish()
