local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("reincarnation passes a character snapshot between dialogs without logging out", function()
    local r = C_Reincarnation
    local idle = r.IsReincarnating()
    r.StartReincarnation("Player-1-2", "Hero", "Mage", 42)
    local active = W.J(r.IsReincarnating(), r.GetReincarnatingCharacter())
    r.StopReincarnation()
    return W.J(idle, active, r.IsReincarnating(), select("#", r.GetReincarnatingCharacter()))
end, "returned [false|true|Player-1-2|Hero|Mage|42|false|0]")

W.both("account export requires enablement and consumes an explicit result once", function(ctx)
    local a, e = C_AccountServices, Enum.AccountExportResult
    local events = W.watch("ACCOUNT_SAVE_RESULT")
    local ok, reason = a.SaveAccountData()
    local disabled = W.J(ok, reason == e.Unavailable)
    ctx.state({account={save={enabled=true}}})
    local started = a.SaveAccountData()
    local again, busy = a.SaveAccountData()
    local running = W.J(started, a.IsAccountSaveInProgress(), again, busy == e.AlreadyInProgress)
    T.raises(function() ctx.state({account={save={result=e.Success}}}) end, "output")
    local done = {account={save={enabled=true, result=e.Success, outputFolderPath="out", outputFilePath="out/result"}}}
    ctx.state(done)
    ctx.state(done)
    local finished = W.J(a.IsAccountSaveInProgress(), #events, events[1])
    a.SaveAccountData()
    ctx.state({account={save={result=e.TimedOut}}})
    return W.J(disabled, running, finished, events[2])
end, "returned [false|true|true|true|false|true|false|1|ACCOUNT_SAVE_RESULT|0|out|out/result|ACCOUNT_SAVE_RESULT|4|nil|nil]")

test("Forever name links preserve the realm and return only one value", function()
    T.eq(W.ok(9, function()
        local replace = C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator
        return W.J(replace("Hero"), replace("Hero-Realm"), replace("Hero Light-Realm"))
    end, W.FOREVER), "returned [Hero|Hero-Realm|Hero-Light-Realm]")
end)

test("Forever sort keys preserve bytes by locale, text and strength", function()
    T.eq(W.ok(9, function(ctx)
        local i, primary = C_Intl, Enum.CollationStrength.Primary
        local ctxLocale = i.CreateLocaleContext("de_DE")
        ctx.state({locale={intl="en_US", sortKeys={
            en_US = { [primary] = { Hero = "\1\255" } },
            de_DE = { [primary] = { Hero = "B", Scout = "A" } },
        }}})
        local key = i.GetSortKey("Hero", primary)
        local german = ctxLocale:GetSortKey("Hero", primary)
        local order = ctxLocale:CompareStrings("Hero", "Scout", primary)
        ctxLocale:SetLocale("en_US")
        T.raises(function() ctx.state({locale={sortKeys={en_US={[primary]={ Hero="a\0" }}}}}) end, "sortKeys")
        return W.J(key:byte(1), key:byte(2), german, order, ctxLocale:GetSortKey("Hero", primary)==key,
            i.GetSortKey("Hero", Enum.CollationStrength.Secondary)==nil)
    end, W.FOREVER), "returned [1|255|B|1|true|true]")
end)

test("Forever active timerunning season is independent of the player's season", function()
    T.eq(W.ok(9, function(ctx)
        local active = C_TimerunningUI.GetActiveTimerunningSeasonID
        local initial = W.J(active(), PlayerGetTimerunningSeasonID(), PlayerIsTimerunning())
        ctx.state({ progression = { activeTimerunningSeasonID = 2 } })
        local realmOnly = W.J(active(), PlayerGetTimerunningSeasonID(), PlayerIsTimerunning())
        ctx.state({ progression = { activeTimerunningSeasonID = 2, timerunningSeasonID = 1 } })
        local distinct = W.J(active(), PlayerGetTimerunningSeasonID(), PlayerIsTimerunning())
        local rejected = not pcall(ctx.state, { progression = { activeTimerunningSeasonID = "2" } })
        return W.J(initial, realmOnly, distinct, rejected, active())
    end, W.FOREVER), "returned [0|nil|false|2|nil|false|2|1|true|true|2]")
end)

test("Forever scrapping queue publishes its status after successful changes", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { { id = 90, scrappable = true }, { id = 91, scrappable = true } } } } })
        local api = C_ScrappingMachineUI
        local states = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("SCRAPPING_MACHINE_PENDING_ITEM_CHANGED")
        frame:SetScript("OnEvent", function(_, _, ...)
            states[#states + 1] = W.J(select("#", ...), api.HasScrappableItems())
        end)
        C_Container.PickupContainerItem(0, 1)
        api.DropPendingScrapItemFromCursor(9)
        api.DropPendingScrapItemFromCursor(0)
        C_Container.PickupContainerItem(0, 2)
        api.DropPendingScrapItemFromCursor(1)
        api.RemoveItemToScrap(7)
        api.RemoveAllScrapItems()
        api.RemoveAllScrapItems()
        C_Container.PickupContainerItem(0, 1)
        api.DropPendingScrapItemFromCursor(0)
        ctx.character({ bags = { [0] = { slots = { { id = 90, scrappable = true }, { id = 91, scrappable = true } } } } })
        api.ValidateScrappingList()
        api.ValidateScrappingList()
        return W.J(table.concat(states, ","), C_Item.GetItemCount(90), C_Item.GetItemCount(91))
    end, W.FOREVER), "returned [0|true,0|true,0|false,0|true,0|false|1|1]")
end)

W.finish()
