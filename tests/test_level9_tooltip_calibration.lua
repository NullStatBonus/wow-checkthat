local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
-- Companion evidence only. Reading T3 here must never earn a T3 calibration pass.
local companion = W.calibration("tools/clients/measured-gaps.json")

local function hasSharedFooter(scene)
    for _, group in ipairs({ "bags", "gear", "spells" }) do
        local rows = scene[group]
        if not rows or not next(rows) then return false end
        for _, row in pairs(rows) do
            local lines = row.lines or {}
            for i = #lines - 1, #lines do
                local line = lines[i]
                if not (line and line.left and line.right) then return false end
                for _, color in ipairs({ "leftColour", "rightColour" }) do
                    local rgb = line[color]
                    if not rgb or rgb[1] ~= 1 or rgb[2] ~= 1 or rgb[3] ~= 1 then return false end
                end
            end
        end
    end
    return true
end

test("T4 requires consistent two-column footer evidence across all T3 groups", function()
    local white = { 1, 1, 1 }
    local line = { left = true, right = true, leftColour = white, rightColour = white }
    local row = { lines = { {}, line, line } }
    local scene = { bags = { row }, gear = { row }, spells = { row } }
    T.eq(hasSharedFooter(scene), true)
    scene.gear[2] = { lines = { {}, {}, line } }
    T.eq(hasSharedFooter(scene), false)
    scene.gear = {}
    T.eq(hasSharedFooter(scene), false)
end)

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
        W.withRealData()
        W.final(function(ctx, st)
            local expected, sourceBuild = sample(st, "T1")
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
            if sourceBuild == "1.60.1.71309" then
                -- The concurrent T4 reader reused the same tooltip before T1 sampled it again.
                tip:SetOwner(UIParent, "ANCHOR_NONE")
                tip:SetHyperlink("item:6948")
                ctx.advance(1.5)
                tip:RefreshData()
                ctx.advance(.5)
            else
                ctx.advance(2)
            end
            observed.later = visibility(tip)
            T.same(observed, expected, "T1 visibility and anchors")
        end, client[2])
    end)

    test(client[1] .. " CTProbe T4 item tooltip refresh", function()
        W.withRealData()
        W.final(function(ctx, st)
            local expected, sourceBuild, profile = sample(st, "T4")
            local footer = false
            if sourceBuild == "1.60.1.71427" then
                companion(st, "T3", function(scene, build, key)
                    if build == sourceBuild and key == profile then footer = hasSharedFooter(scene) end
                end)
            end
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
                    if tooltip ~= tip then return end
                    postCalls = postCalls + 1
                    -- Model the observed environment without assuming who added the rows.
                    if footer then
                        for i = 1, 2 do tooltip:AddDoubleLine("Fixture " .. i, "Value", 1, 1, 1, 1, 1, 1) end
                    end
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

test("Forever private tooltip fade hides by two seconds unless reused", function()
    W.withState(9, function(ctx)
        local tip = CreateFrame("GameTooltip", "PrivateFadeTip", UIParent, "GameTooltipTemplate")
        local hides = 0
        tip:HookScript("OnHide", function() hides = hides + 1 end)
        tip:SetOwner(UIParent, "ANCHOR_RIGHT")
        tip:AddLine("First")
        tip:Show()
        T.eq(select("#", tip:FadeOut()), 0)
        T.ok(tip:IsShown())
        T.eq(tip:GetAlpha(), 1)
        ctx.advance(2)
        T.eq(tip:IsShown(), false)
        T.eq(tip:GetAlpha(), 1)
        T.eq(hides, 1)
        tip:SetOwner(UIParent, "ANCHOR_RIGHT")
        tip:AddLine("Second")
        tip:Show()
        tip:FadeOut()
        tip:Hide()
        tip:SetOwner(UIParent, "ANCHOR_NONE")
        tip:AddLine("Replacement")
        tip:Show()
        ctx.advance(2)
        T.ok(tip:IsShown())
        T.eq(hides, 2)
        tip:FadeOut()
        tip:Show()
        ctx.advance(2)
        T.ok(tip:IsShown())
        T.eq(hides, 2)
    end, W.FOREVER, nil, H.uiSourceDir("forever"))
end)

W.finish()
