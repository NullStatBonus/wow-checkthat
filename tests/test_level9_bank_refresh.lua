local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever bank purchase refreshes the addon once with the new tab", function()
    T.eq(W.withState(9, function(ctx)
        local kind = Enum.BankType.Character
        local id = Enum.BagIndex.CharacterBankTab_1
        ctx.state({ bank = { open = true, [kind] = {
            canPurchase = true, tabs = {}, offers = { { tabCost = 0, size = 4, tab = { ID = id } } },
        } } })

        local events, visibleTabs = {}, {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("BANK_TABS_CHANGED")
        frame:RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED")
        frame:SetScript("OnEvent", function(_, event, bankType)
            if event == "BANK_TABS_CHANGED" and bankType ~= kind then return end
            events[#events + 1] = event
            visibleTabs = C_Bank.FetchPurchasedBankTabIDs(kind)
        end)

        C_Bank.PurchaseBankTab(kind)
        ctx.advance(0.02)
        local purchaseRefreshes, purchaseEvent, tabCount, purchasedTab = #events, events[1], #visibleTabs, visibleTabs[1]
        visibleTabs = {}
        ctx.fire("PLAYERBANKBAGSLOTS_CHANGED")
        return W.J(purchaseRefreshes, purchaseEvent, tabCount, purchasedTab == id,
            #events, events[2], visibleTabs[1] == id)
    end, W.FOREVER, nil, H.uiSourceDir("forever")), "returned [1|BANK_TABS_CHANGED|1|true|2|PLAYERBANKBAGSLOTS_CHANGED|true]")
end)

W.finish()
