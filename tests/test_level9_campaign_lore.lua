local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever campaign lore distinguishes empty replies from unknown campaigns and isolates listeners", function()
    T.eq(W.ok(9, function() return type(C_LoreText) end, W.ERA), "returned [nil]")
    T.eq(W.ok(9, function(ctx)
        local calls = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("LORE_TEXT_UPDATED_CAMPAIGN")
        f:SetScript("OnEvent", function(_, _, id, entries)
            calls[#calls+1] = W.J(id, #entries, entries[1] and entries[1].text, entries[2] and entries[2].isHeader)
            if entries[1] then entries[1].text = "edited" end
        end)
        ctx.character({ quests = { campaigns = {
            [3] = { lore = { { text = "Title", isHeader = true }, { text = "Story", isHeader = false } } },
            [4] = { lore = {} }, [5] = {},
        } } })
        local valid = pcall(ctx.character, { quests = { campaigns = { [3] = { lore = { { text = "Bad" } } } } } })
        for _, id in ipairs({3,4,5,6,3}) do C_LoreText.RequestLoreTextForCampaignID(id) end
        return W.J(valid, table.concat(calls, ","))
    end, W.FOREVER), "returned [false|3|2|Title|false,4|0|nil|nil,3|2|Title|false]")
end)

test("barber opens once per visit and cancellation permits reopening", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local events = W.watch("BARBER_SHOP_OPEN", "BARBER_SHOP_CLOSE")
            local visit = { barber = { open = true } }
            ctx.state(visit)
            ctx.state(visit)
            C_BarberShop.Cancel()
            ctx.advance(0)
            ctx.state(visit)
            ctx.state({ barber = false })
            return table.concat(events, ",")
        end, toc), "returned [BARBER_SHOP_OPEN,BARBER_SHOP_CLOSE,BARBER_SHOP_OPEN,BARBER_SHOP_CLOSE]")
    end
end)

W.finish()
