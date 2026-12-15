local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function capture(...)
    return { n = select("#", ...), v = { ... } }
end

local function method(tip, name, ...)
    if type(tip[name]) ~= "function" then return { missing = true } end
    return capture(tip[name](tip, ...))
end

local function visibility(tip)
    return { shown = method(tip, "IsShown"), alpha = method(tip, "GetAlpha") }
end

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " CTProbe T1 tooltip anchor, padding and fade", function()
        W.final(function(ctx, st)
            local tip = CreateFrame("GameTooltip", "CalibrationFadeTip", UIParent, "GameTooltipTemplate")
            local observed = {
                gameTooltipAnchor = method(GameTooltip, "GetAnchorType"),
                gameTooltipPadding = method(GameTooltip, "GetPadding"),
                freshAnchor = method(tip, "GetAnchorType"),
                freshPadding = method(tip, "GetPadding"),
            }
            tip:SetOwner(UIParent, "ANCHOR_RIGHT")
            observed.ownedAnchor = method(tip, "GetAnchorType")
            observed.ownedPadding = method(tip, "GetPadding")
            tip:AddLine("CTProbe", 1, 1, 1)
            tip:Show()
            observed.beforeFade = visibility(tip)
            observed.fadeOut = method(tip, "FadeOut")
            observed.atOnce = visibility(tip)
            ctx.advance(2)
            observed.later = visibility(tip)
            T.same(observed, sample(st, "T1"))
        end, client[2])
    end)

    test(client[1] .. " CTProbe T4 item tooltip refresh", function()
        W.withRealData()
        W.final(function(ctx, st)
            local expected, sourceBuild = sample(st, "T4")
            local tip = CreateFrame("GameTooltip", "CalibrationRefreshTip", UIParent, "GameTooltipTemplate")
            local processor = TooltipDataProcessor
            local observed = {
                hasProcessor = type(processor) == "table",
                refreshData = type(tip.RefreshData) == "function",
                gameTooltipRefreshData = type(GameTooltip.RefreshData) == "function",
            }
            local postCalls = 0
            if observed.hasProcessor then
                observed.addPostCall = not pcall(processor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip)
                    if tooltip == tip then postCalls = postCalls + 1 end
                end)
            end
            tip:SetOwner(UIParent, "ANCHOR_NONE")
            observed.setHyperlink = method(tip, "SetHyperlink", "item:6948")
            ctx.advance(1.5)
            observed.afterSet = postCalls
            observed.linesAfterSet = tip:NumLines()
            observed.refresh = method(tip, "RefreshData")
            if sourceBuild == "1.60.1.71346" or sourceBuild == "1.60.1.71427" then
                -- The timing batch finishes T1 before it starts T4.
                ctx.advance(1.5)
            else
                -- The concurrent T1 reader hid the shared tooltip at two seconds.
                ctx.advance(0.5)
                tip:Hide()
                ctx.advance(1)
            end
            observed.afterRefresh = postCalls
            observed.linesAfterRefresh = tip:NumLines()
            T.same(observed.setHyperlink, expected.setHyperlink, "T4 SetHyperlink return")
            T.same(observed, expected)
        end, client[2])
    end)
end

W.finish()
