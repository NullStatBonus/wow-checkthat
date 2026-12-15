-- CTProbe T2 distinguishes an uncached item link from the same uncached item ID.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function inspect(tip, ...)
    local name, link = tip:GetItem()
    local spell, id = tip:GetSpell()
    return {
        n = select("#", ...),
        v = { ... },
        numLines = tip:NumLines(),
        getItem = { n = select("#", tip:GetItem()), hasName = name ~= nil, hasLink = link ~= nil },
        getSpell = { n = select("#", tip:GetSpell()), hasName = spell ~= nil, hasId = id ~= nil },
    }
end

local function check(client, toc, field, setter, value)
    test(client .. " CTProbe T2 " .. field, function()
        W.final(function(_, st)
            local expected = sample(st, "T2")
            local tip = CreateFrame("GameTooltip", "CTCacheCalibrationTooltip", UIParent, "GameTooltipTemplate")
            tip:SetOwner(UIParent, "ANCHOR_NONE")
            tip:ClearLines()
            T.same(inspect(tip, tip[setter](tip, value)), expected[field])
        end, toc)
    end)
end

test("calibration rejects stale builds and missing probes", function()
    T.raises(function() sample({ surface = { client = "era", build = "wrong" } }, "T2") end, "build mismatch")
    W.final(function(_, st)
        T.raises(function() sample(st, "no-such-probe") end, "missing measurement")
    end, W.ERA)
end)

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " T2 accepts a later cache fill and preserves named links", function()
        W.final(function(ctx, st)
            local tip = GameTooltip
            tip:SetOwner(UIParent, "ANCHOR_NONE")
            T.same(inspect(tip, tip:SetItemByID(6948)), sample(st, "T2").uncachedItemId)
            ctx.advance(0)
            T.eq(tip:GetItem(), "Hearthstone")
            local link = "|Hitem:9999998|h[Sample]|h"
            tip:SetHyperlink(link)
            T.same({ tip:GetItem() }, { "Sample", link })
        end, client[2], { uncachedItems = { 6948 } })
    end)
    check(client[1], client[2], "uncachedLink", "SetHyperlink", "item:9999999")
    check(client[1], client[2], "uncachedItemId", "SetItemByID", 9999999)
end

finish()
