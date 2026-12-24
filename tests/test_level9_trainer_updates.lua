local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("an open trainer reports newly loaded service names after installing the rows", function(ctx)
    local got = W.watch("TRAINER_SHOW", "TRAINER_CLOSED", "TRAINER_SERVICE_INFO_NAME_UPDATE", "TRAINER_UPDATE")
    local notified
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("TRAINER_SERVICE_INFO_NAME_UPDATE")
    frame:SetScript("OnEvent", function(_, _, ...)
        notified = W.J(select("#", ...), (GetTrainerServiceInfo(1)), (GetTrainerServiceInfo(2)))
    end)
    local function trainer(open, a, b, c)
        ctx.character({ trainer = { open = open, services = {
            { spellID = 11, name = a, category = "available" },
            { spellID = 12, name = b, category = "available" },
            { spellID = 13, name = c, category = "available" },
        } } })
    end
    trainer(true)
    trainer(true, "First", "Second")
    trainer(true, "First", "Second")
    trainer(false, "First", "Second", "Third")
    frame:UnregisterAllEvents()
    -- Blizzard's trainer panel sets its filters as it opens, before the watcher hears TRAINER_SHOW.
    while got[1] == "TRAINER_UPDATE" do table.remove(got, 1) end
    return W.J(table.concat(got, ","), notified)
end, "returned [TRAINER_SHOW,TRAINER_SERVICE_INFO_NAME_UPDATE,TRAINER_CLOSED|0|First|Second]")

W.both("merchant links come from the visible vendor rows", function(ctx)
    local first, second = "|cffffffff|Hitem:41|h[First]|h|r", "|cffffffff|Hitem:42|h[Second]|h|r"
    ctx.character({ merchant = { items = {
        { id = 41, name = "First", link = first },
        { id = 42, name = "Second", link = second, filters = {} },
        { name = "No link" },
    } } })
    local initial = W.J(GetMerchantItemLink(1) == first, GetMerchantItemLink(2) == second,
        GetMerchantItemLink(3) == nil, GetMerchantItemLink(4) == nil)
    if SetMerchantFilter then SetMerchantFilter(LE_LOOT_FILTER_BOE) end
    local filtered = not SetMerchantFilter or GetMerchantItemLink(2) == nil
    CloseMerchant()
    return W.J(initial, filtered, GetMerchantItemLink(1) == nil)
end, "returned [true|true|true|true|true|true]")

test("Era stops pending recasts without closing or resetting the trade skill", function()
    T.eq(W.withState(9, function(ctx, st)
        ctx.character({ tradeskill = { open = true, name = "Alchemy", remainingRecasts = 3, repeatCount = 5 } })
        local got = W.watch("TRADE_SKILL_CLOSE", "TRADE_SKILL_UPDATE")
        local state = st.character.state().tradeskill
        StopTradeSkillRepeat()
        StopTradeSkillRepeat()
        return W.J(state.remainingRecasts, GetTradeskillRepeatCount(), (GetTradeSkillLine()), #got)
    end, W.ERA), "returned [0|5|Alchemy|0]")
end)

test("Forever retains only the namespaced stop recipe repeat", function()
    T.eq(W.ok(9, function()
        return W.J(StopTradeSkillRepeat == nil, type(C_TradeSkillUI.StopRecipeRepeat))
    end, W.FOREVER), "returned [true|function]")
end)

W.finish()
