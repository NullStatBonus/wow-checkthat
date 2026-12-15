local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("translated books send their delay and ignore replies for replaced or closed books", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local events = W.watch("ITEM_TEXT_BEGIN", "ITEM_TEXT_TRANSLATION", "ITEM_TEXT_READY", "ITEM_TEXT_CLOSED")
            ctx.state({ itemText = { pages = { "Old" }, translationDelay = 2 } })
            ctx.advance(1)
            local elapsed = #events
            ctx.state({ itemText = { pages = { "New", "Next" }, translationDelay = 3 } })
            ItemTextNextPage()
            ctx.advance(1)
            local stale = W.J(#events, ItemTextGetPage())
            ctx.advance(2)
            local ready = W.J(#events, ItemTextGetText())
            ctx.state({ itemText = { pages = { "Closed" }, translationDelay = 2 } })
            CloseItemText()
            ctx.advance(2)
            return W.J(elapsed, stale, ready, table.concat(events, ","))
        end, toc), "returned [2|4|1|5|New|ITEM_TEXT_BEGIN,ITEM_TEXT_TRANSLATION|2,ITEM_TEXT_BEGIN,"
            .. "ITEM_TEXT_TRANSLATION|3,ITEM_TEXT_READY,ITEM_TEXT_BEGIN,ITEM_TEXT_TRANSLATION|2,ITEM_TEXT_CLOSED]")
    end
end)

test("guild challenge completion updates the known challenge before notifying on both clients", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            ctx.character({ guild = { name = "Guild", challenges = { { id = 2, current = 1, max = 3, description = "Runs" } } } })
            local events = W.watch("GUILD_CHALLENGE_COMPLETED", "GUILD_CHALLENGE_UPDATED")
            ctx.state({ guildChallenge = { challengeType = 2, currentCount = 2, maxCount = 3, goldAwarded = 500 } })
            local id, count, max, desc = GetGuildChallengeInfo(1)
            local duplicate = pcall(ctx.state, { guildChallenge = { challengeType = 2, currentCount = 2, maxCount = 3, goldAwarded = 500 } })
            return W.J(id, count, max, desc, duplicate, table.concat(events, ","))
        end, toc), "returned [2|2|3|Runs|true|GUILD_CHALLENGE_COMPLETED|2|2|3|500,GUILD_CHALLENGE_UPDATED]")
    end
end)

W.finish()
