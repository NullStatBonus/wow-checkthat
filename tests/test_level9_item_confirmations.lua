local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("merchant trade timer waits for the matching cursor sale", function(ctx)
    local bag = C_Container
    ctx.character({ merchant = {}, money = 15, bags = { [0] = { slots = {
        { id = 101, count = 2, sellPrice = 5, bound = true, tradeable = true, name = "Hide" },
    } } } })
    local link = bag.GetContainerItemLink(0, 1)
    local got
    local listener = CreateFrame("Frame")
    listener:RegisterEvent("MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL")
    listener:SetScript("OnEvent", function(_, _, ...) got = { n = select("#", ...), ... } end)
    bag.UseContainerItem(0, 1)
    ctx.advance(0)
    assert(got and got.n == 1 and got[1] == link, "missing trade timer item link")
    assert(CursorHasItem() and GetMoney() == 15 and bag.GetContainerItemID(0, 1) == 101)

    ClearCursor()
    SellCursorItem()
    assert(GetMoney() == 15 and bag.GetContainerItemID(0, 1) == 101)
    -- Blizzard's popup closes on the frame after the cursor empties. Shown again before that, it cancels and clears the cursor.
    ctx.advance(0.1)
    got = nil
    bag.PickupContainerItem(0, 1)
    SellCursorItem()
    ctx.advance(0)
    assert(got and got[1] == link and GetMoney() == 15)
    SellCursorItem()
    SellCursorItem()
    assert(not CursorHasItem() and GetMoney() == 25 and GetNumBuybackItems() == 1)
    BuybackItem(1)
    bag.UseContainerItem(0, 1)
    assert(GetMoney() == 25 and GetNumBuybackItems() == 1 and not CursorHasItem())
end, "returned []")

W.finish()
