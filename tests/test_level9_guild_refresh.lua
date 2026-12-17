local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    local function guildTest(name, fn)
        test(client .. " guild: " .. name, function()
            T.finally(H.snapshot())
            local st = H.stubClient({client=assert(H.clientSurface(client, ".")), widgets=true,
                gameData=true, level8=true, level9=true})
            local function events(update, name)
                local matching = {}
                for _, event in ipairs(st.character.set({guild=update})) do
                    if event[1] == name then matching[#matching + 1] = event end
                end
                return matching
            end
            fn(st, events)
        end)
    end

    guildTest("reward catalog changes publish the updated list", function(st, events)
        local guild = {name="Survey", rewards={{itemID=42}}}
        local event = "GUILD_REWARDS_LIST_UPDATE"
        T.same(events(guild, event), {{event, n=1}})
        T.eq(GetNumGuildRewards(), 1)
        T.eq(select(2, GetGuildRewardInfo(1)), 42)
        T.same(events(guild, event), {})
        guild.rewards[1].itemID = 43
        T.same(events(guild, event), {{event, n=1}})
        T.eq(select(2, GetGuildRewardInfo(1)), 43)
        guild.rewards = {}
        T.same(events(guild, event), {{event, n=1}})
        T.eq(GetNumGuildRewards(), 0)
        local replies = {}
        st.fireEvent = function(...) replies[#replies + 1] = {...} end
        RequestGuildRewards()
        T.same(replies, {{"GUILD_REWARDS_LIST"}})
    end)

    guildTest("required rename flags publish each boolean edge", function(_, events)
        local guild = {name="Survey"}
        local event = "GUILD_RENAME_REQUIRED"
        T.same(events(guild, event), {})
        guild.renameRequired = true
        T.same(events(guild, event), {{event, true, n=2}})
        T.eq(GetGuildRenameRequired(), true)
        T.same(events(guild, event), {})
        guild.renameRequired = false
        T.same(events(guild, event), {{event, false, n=2}})
        T.eq(GetGuildRenameRequired(), false)
    end)
end

finish()
