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

test("a current bundle cannot certify a stale or ambiguous observation", function()
    local file = os.tmpname()
    T.finally(function() os.remove(file) end)
    local out = assert(io.open(file, "w"))
    out:write([[{"clients":{"era":{"build":"1.15.9.2","gaps":{
        "T2":{"old":{"sourceBuild":"1.15.9.1","v":{}}},
        "H3":{"one":{"v":{}},"two":{"sourceBuild":"1.15.9.1","v":{}}},
        "W6":{"one":{"v":{}},"two":{"v":{}}}
    }}}}]])
    out:close()
    local read = W.calibration(file)
    local st = { surface = { client = "era", build = "1.15.9.2" } }
    T.raises(function() read(st, "T2") end, "observation build mismatch")
    T.raises(function() read(st, "H3", function() end) end, "observation build mismatch")
    T.raises(function() read(st, "W6") end, "one unambiguous measurement")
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
    test(client[1] .. " I4 lookup arity and availability match each recorded input", function()
        W.final(function(_, st)
            local answers = sample(st, "I4").answers
            local inputs = { big = 999999999, zero = 0, negative = -1, link = "item:999999999", text = "notanitem" }
            local lookup = { info = C_Item.GetItemInfo, instant = C_Item.GetItemInfoInstant,
                globalInfo = _G.GetItemInfo, globalInstant = _G.GetItemInfoInstant }
            for label, rows in pairs(answers) do
                for name, result in pairs(rows) do
                    local fn = lookup[name]
                    if result.missing then
                        T.eq(fn, nil, name)
                    elseif result.err then
                        T.raises(function() fn(inputs[label]) end, "Usage")
                    else
                        T.eq(select("#", fn(inputs[label])), result.n, label .. " " .. name)
                    end
                end
            end
        end, client[2])
    end)
    test(client[1] .. " I4 failed item requests preserve event order and stay uncached", function()
        W.final(function(ctx, st)
            local expected = sample(st, "I4")
            local id = 999999999
            local events, wanted = {}, {}
            local f = CreateFrame("Frame")
            for i, row in ipairs(expected.events) do
                f:RegisterEvent(row.event)
                wanted[i] = { row.event, id, row.success, row.time - expected.events[1].time }
            end
            local start = GetTime()
            f:SetScript("OnEvent", function(_, event, item, success)
                events[#events + 1] = { event, item, success, GetTime() - start }
            end)
            T.eq(select("#", C_Item.GetItemInfo(id)), expected.answers.big.info.n)
            T.eq(select("#", C_Item.GetItemInfo("item:" .. id)), expected.answers.link.info.n)
            T.eq(select("#", C_Item.RequestLoadItemDataByID(id)), expected.request.n)
            T.same(events, {})
            ctx.advance(0)
            T.same(events, wanted)
            T.eq(C_Item.IsItemDataCachedByID(id), false)
            T.eq(C_Item.DoesItemExistByID(id), false)
            T.eq(select("#", C_Item.GetItemInfo(id)), 0)
        end, client[2])
    end)
    test(client[1] .. " failed loads notify only eligible continuations and leave other IDs alone", function()
        W.final(function(ctx)
            local bad, good = 10000000, 1006948
            local item = Item:CreateFromItemID(bad)
            T.eq(item:IsItemDataCached(), false)
            local seen = {}
            local f = CreateFrame("Frame")
            f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
            f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
            f:SetScript("OnEvent", function(_, ...) seen[#seen + 1] = { ... } end)
            item:ContinueOnItemLoad(function(...) seen[#seen + 1] = { "callback", ... } end)
            C_Item.RequestLoadItemDataByID(good)
            ctx.advance(0)
            local expected = { { "ITEM_DATA_LOAD_RESULT", bad, false }, { "ITEM_DATA_LOAD_RESULT", good, true } }
            if client[1] == "forever" then table.insert(expected, 1, { "callback", bad, false }) end
            T.same(seen, expected)
            T.eq(item:IsItemDataCached(), false)
            T.eq(C_Item.IsItemDataCachedByID(good), true)
            seen = {}
            f:RegisterEvent("TOOLTIP_DATA_UPDATE")
            GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
            GameTooltip:SetItemByID(bad)
            ctx.advance(0)
            T.same(seen, { { "GET_ITEM_INFO_RECEIVED", bad, false } })
        end, client[2])
    end)
    check(client[1], client[2], "uncachedLink", "SetHyperlink", "item:9999999")
    check(client[1], client[2], "uncachedItemId", "SetItemByID", 9999999)
end

finish()
