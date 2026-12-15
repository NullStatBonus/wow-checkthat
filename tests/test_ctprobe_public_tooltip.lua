local _, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")

local function fixture()
    local _, _, ns = CP.probe(H, T, { client = "forever", widgets = true, gameData = true,
        level8 = true, level9 = true })
    local calls = {}
    local name = "CTProbeGapTip"
    local tip = {
        SetOwner = function() end,
        ClearLines = function() end,
        Hide = function() calls[#calls + 1] = "hide" end,
        GetName = function() return name end,
        NumLines = function() return 1 end,
    }
    for _, method in ipairs({ "SetInventoryItem", "SetBagItem", "SetUnitAura", "SetUnitBuff", "SetSpellByID" }) do
        tip[method] = function(_, ...)
            calls[#calls + 1] = { method, ... }
            return true, "private return"
        end
    end
    H.stub(_G, name .. "TextLeft1", {
        GetText = function() return "private maker and personalized text" end,
        GetTextColor = function() return 0.1181, 1, 0 end,
    })
    H.stub(_G, name .. "TextRight1", {
        GetText = function() return "private right column" end,
        GetTextColor = function() return 1, 1, 1 end,
    })
    H.stub(_G, "CreateFrame", function() return tip end)
    H.stub(_G, "GetInventoryItemID", function() return 123456 end)
    H.stub(_G, "GetInventoryItemQuality", function() return 2 end)
    H.stub(C_Container, "GetContainerNumSlots", function() return 2 end)
    H.stub(C_Container, "GetContainerItemInfo", function() return { itemID = 123456, quality = 2, hyperlink = "private link" } end)
    H.stub(C_UnitAuras, "GetAuraDataByIndex", function() return { spellId = 123456, dispelName = "Magic" } end)
    return ns.gaps, calls, tip
end

test("T3 saves only bounded anonymous tooltip shapes and public spell IDs", function()
    local G, calls = fixture()
    local row = { numLines = 1, ret = true, lines = {
        { left = true, right = true, leftColour = { 0.118, 1, 0 }, rightColour = { 1, 1, 1 } },
    } }
    local item = { numLines = row.numLines, ret = row.ret, lines = row.lines, quality = 2 }
    local aura = { numLines = row.numLines, ret = row.ret, lines = row.lines, hasDispel = true }
    T.same(G.publicTooltip(), {
        gear = { ["1"] = item, ["2"] = item, ["3"] = item, ["4"] = item },
        bags = { ["0:1"] = item, ["0:2"] = item },
        aura = { unitAura = aura, unitBuff = aura },
        spells = { ["1459"] = row, ["2061"] = row },
    })
    T.same(calls, {
        { "SetInventoryItem", "player", 1 }, { "SetInventoryItem", "player", 2 },
        { "SetInventoryItem", "player", 3 }, { "SetInventoryItem", "player", 4 },
        { "SetBagItem", 0, 1 }, { "SetBagItem", 0, 2 },
        { "SetSpellByID", 1459 }, { "SetSpellByID", 2061 },
        { "SetUnitAura", "player", 1, "HELPFUL" }, { "SetUnitBuff", "player", 1 }, "hide",
    })
end)

test("T3 drops partial observations and cleans up if a tooltip setter fails", function()
    local G, calls, tip = fixture()
    tip.SetUnitBuff = function() error("private error") end
    T.eq(G.publicTooltip(), G.WAIT)
    T.eq(calls[#calls], "hide")
end)

test("T3 waits for gear, bag and aura samples before querying tooltips", function()
    local G, calls = fixture()
    H.stub(C_UnitAuras, "GetAuraDataByIndex", function() return nil end)
    T.eq(G.publicTooltip(), G.WAIT)
    T.same(calls, { "hide" })
end)

test("T3 searches only the first sixteen backpack slots", function()
    local G, calls = fixture()
    local slots = {}
    H.stub(C_Container, "GetContainerNumSlots", function() return 32 end)
    H.stub(C_Container, "GetContainerItemInfo", function(bag, slot)
        slots[#slots + 1] = { bag, slot }
    end)
    T.eq(G.publicTooltip(), G.WAIT)
    T.eq(#slots, 16)
    for i, slot in ipairs(slots) do T.same(slot, { 0, i }) end
    T.same(calls, { "hide" })
end)

finish()
