local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("loot toast fixtures publish five documented payloads on both clients", function(ctx)
    local expected = {
        SHOW_LOOT_TOAST = { "item", "item:2589", 2, 71, 3, false, 4, true, false, true },
        SHOW_LOOT_TOAST_UPGRADE = { "item:2592", 3, 72, 2, 4, true, false },
        SHOW_PVP_FACTION_LOOT_TOAST = { "currency", "currency:1", 5, 73, 2, true, false },
        SHOW_RATED_PVP_REWARD_TOAST = { "item", "item:4306", 6, 74, 3, false, true },
        SHOW_LOOT_TOAST_LEGENDARY_LOOTED = { "item:19019" },
    }
    local frame = CreateFrame("Frame")
    for event in pairs(expected) do frame:RegisterEvent(event) end
    frame:SetScript("OnEvent", function(_, event, ...)
        T.eq(select("#", ...), #expected[event])
        T.same({ ... }, expected[event])
        expected[event] = nil
    end)
    ctx.character({ lootNotifications = {
        toast = { typeIdentifier = "item", itemLink = "item:2589", quantity = 2, specID = 71,
            sex = 3, personalLootToast = false, toastMethod = 4, lessAwesome = true, upgraded = false, corrupted = true },
        upgradeToast = { itemLink = "item:2592", quantity = 3, specID = 72,
            sex = 2, baseQuality = 4, personalLootToast = true, lessAwesome = false },
        pvpFactionToast = { typeIdentifier = "currency", itemLink = "currency:1", quantity = 5,
            specID = 73, sex = 2, personalLootToast = true, lessAwesome = false },
        ratedPvpRewardToast = { typeIdentifier = "item", itemLink = "item:4306", quantity = 6,
            specID = 74, sex = 3, personalLootToast = false, lessAwesome = true },
        legendaryToast = { itemLink = "item:19019" },
    } })
    ctx.character({ money = 25 })
    T.eq(next(expected), nil)
end, "returned []", nil, true)

W.both("malformed loot toast rejects the entire character update", function(ctx)
    local got = W.watch("SHOW_LOOT_TOAST_LEGENDARY_LOOTED")
    ctx.character({ money = 25 })
    local ok, err = pcall(ctx.character, { money = 30, lootNotifications = {
        legendaryToast = { itemLink = "item:19019" },
        ratedPvpRewardToast = { typeIdentifier = "item", itemLink = "item:4306", quantity = math.huge,
            specID = 74, sex = 3, personalLootToast = false, lessAwesome = true },
    } })
    T.eq(ok, false)
    T.eq(tostring(err):find("lootNotifications.ratedPvpRewardToast.quantity needs a number", 1, true) ~= nil, true)
    T.eq(GetMoney(), 25)
    T.eq(#got, 0)
end, "returned []", nil, true)

W.finish()
