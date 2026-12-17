local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever world loot records only requests for attached objects", function()
    T.eq(W.ok(9, function(ctx)
        local click = C_WorldLootObject.OnWorldLootObjectClick
        click("target", true)
        local idle = ctx.character().worldLootRequest == nil
        ctx.character({ target = { name = "Chest", worldLootObject = {
            inventoryType = Enum.InventoryType.IndexWeaponType, inRange = true } } })
        local results = select("#", click("target", false))
        local right = ctx.character().worldLootRequest or {}
        click("target", 1)
        local unchanged = ctx.character().worldLootRequest or {}
        click("target", true)
        local left = ctx.character().worldLootRequest or {}
        local exists = C_WorldLootObject.IsWorldLootObject("target")
        ctx.character({ reset = true })
        return W.J(idle, results, right.unitToken, right.isLeftClick, unchanged.isLeftClick,
            left.isLeftClick, exists, ctx.character().worldLootRequest == nil)
    end, W.FOREVER), "returned [true|0|target|false|false|true|true|true]")
end)

test("stock spell display forwards both world loot buttons", function()
    if not H.uiSourceDir("forever") then return end
    T.eq(W.ok(9, function(ctx)
        ctx.character({ target = { name = "Chest", worldLootObject = {
            inventoryType = Enum.InventoryType.IndexWeaponType, inRange = true } } })
        local function pressed(button)
            UIWidgetTemplateSpellDisplayMixin.OnMouseDown({attachedUnit = "target"}, button)
            return (ctx.character().worldLootRequest or {}).isLeftClick
        end
        return W.J(pressed("LeftButton"), pressed("RightButton"))
    end, W.FOREVER), "returned [true|false]")
end)

finish()
