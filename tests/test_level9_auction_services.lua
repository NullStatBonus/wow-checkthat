local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("cursor modes change the visual cursor and preserve held items", function(ctx)
    local mode = Enum.Cursormode
    ctx.character({ cursor = { type = "item", id = 2589 } })
    local applied = SetCursorByMode(mode.BuyCursor)
    local invalid = SetCursorByMode(-1)
    local buy = ctx.character().cursorShape
    local noCursor = SetCursorByMode(mode.NoCursor)
    local hidden = ctx.character().cursorShape

    local previousWorld = WorldFrame
    local world = CreateFrame("Frame", nil, UIParent)
    world:SetSize(20, 20)
    world:SetPoint("CENTER")
    world:EnableMouse(true)
    WorldFrame = world
    ctx.moveCursor(world)
    local worldIgnored = SetCursorByMode(mode.BuyCursor)
    local worldShape = ctx.character().cursorShape
    WorldFrame = previousWorld
    world:Hide()

    ResetCursor()
    return W.J(applied, invalid, buy == mode.BuyCursor, noCursor, hidden == mode.NoCursor,
        worldIgnored, worldShape == mode.NoCursor, ctx.character().cursorShape, CursorHasItem())
end, "returned [true|false|true|true|true|false|true|nil|true]")

test("Era inventory portrait follows the equipped slot", function()
    T.eq(W.ok(9, function(ctx)
        local texture = CreateFrame("Frame"):CreateTexture()
        ctx.character({ equipment = { [5] = { id = 2589, texture = 134400 } } })
        SetInventoryPortraitTexture(texture, "player", 5)
        local equipped = texture:GetTexture()
        SetInventoryPortraitTexture(texture, "player", 6)
        return W.J(equipped, texture:GetTexture())
    end, W.ERA), "returned [134400|nil]")
end)

test("Era inventory sell cursor uses the occupied merchant slot and preserves another cursor", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ equipment = { [5] = { id = 2589, sellPrice = 10 } } })
        ShowInventorySellCursor(5)
        local closed = ctx.character().cursorShape
        ctx.character({ merchant = {} })
        ShowInventorySellCursor(6)
        local empty = ctx.character().cursorShape
        ShowInventorySellCursor(5)
        local selling = ctx.character().cursorShape
        SetCursor("INSPECT_CURSOR")
        ShowInventorySellCursor(5)
        return W.J(closed, empty, selling, ctx.character().cursorShape, (GetInventoryItemID("player", 5)))
    end, W.ERA), "returned [nil|nil|BUY_CURSOR|INSPECT_CURSOR|2589]")
end)

W.finish()
