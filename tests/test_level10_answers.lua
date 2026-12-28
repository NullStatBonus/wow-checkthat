-- Offline level 10: answers that the comparison with the game (#1108) showed to be wrong. Level 9 is released and keeps its answers.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function range(place)
    local p = CreateFrame("Frame", nil, UIParent); p:SetSize(100, 60); p:SetPoint("CENTER")
    local s, c = CreateFrame("ScrollFrame", nil, p), CreateFrame("Frame")
    place(s); c:SetSize(130, 200); s:SetScrollChild(c)
    return s
end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": the scroll range uses the size that anchors give", function()
        for level, want in pairs({ [9] = { 200, 130 }, [10] = { 140, 30 } }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function(ctx)
                local corners = range(function(s) s:SetPoint("TOPLEFT"); s:SetPoint("BOTTOMRIGHT") end)
                local sized = range(function(s) s:SetSize(100, 60); s:SetPoint("CENTER") end)
                ctx.advance(0.1)
                local stretched = range(function(s) s:SetSize(100, 60); s:SetPoint("CENTER") end)
                local child, tall = stretched:GetScrollChild(), CreateFrame("Frame", nil, UIParent)
                tall:SetSize(130, 200); tall:SetPoint("CENTER"); child:SetSize(0, 0); child:SetAllPoints(tall); ctx.advance(0.1)
                T.same({ stretched:GetVerticalScrollRange(), stretched:GetHorizontalScrollRange() }, level < 10 and { 0, 0 } or { 140, 30 }, "a child that anchors size, level " .. level)
                T.same({ corners:GetVerticalScrollRange(), corners:GetHorizontalScrollRange() }, want, "corners, level " .. level)
                T.same({ sized:GetVerticalScrollRange(), sized:GetHorizontalScrollRange() }, { 140, 30 }, "its own size, level " .. level)
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": a disabled button says so, and RegisterEvent answers", function()
        for level, want in pairs({ [9] = { "NORMAL" }, [10] = { "DISABLED", true, false, true, false } }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function()
                local b, f = CreateFrame("Button"), CreateFrame("Frame")
                b:Disable()
                T.same({ b:GetButtonState(), f:RegisterEvent("BAG_UPDATE"), f:RegisterEvent("BAG_UPDATE"), f:RegisterUnitEvent("UNIT_HEALTH", "player"),
                    f:RegisterUnitEvent("UNIT_HEALTH", "player") }, want, "level " .. level)
                b:Enable(); T.eq(b:GetButtonState(), "NORMAL")
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
-- The first play session on WoW Forever 1.60.1.71619 (#1108) answered these. Level 9 keeps what it answered.
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    test(client .. ": the answers that the first comparison with the game corrected", function()
        for level, want in pairs({
            [9] = { place = true, slider = 5, free = 5, number = 0, text = "number", ticker = true, stop = "stop,end", late = "stop,end", name = 1, item = 1, again = "first,after,again" },
            [10] = { place = false, slider = 6, free = 5, number = 12, text = "string", ticker = false, stop = "stop", late = "stop,end",
                name = client == "forever" and 2 or 1, item = client == "forever" and 0 or 1, again = client == "forever" and "first,again,after" or "first,after,again" },
        }) do
            if level < 10 or H.uiSourceDir(client) then W.withState(level, function(ctx)
                local got = {}
                local f = CreateFrame("Frame", nil, UIParent); f:SetPoint("CENTER"); got.place = f:GetLeft() ~= nil
                f:SetWidth(4); T.ok(f:GetLeft() ~= nil, "one side is enough")
                local s = CreateFrame("Slider"); s:SetMinMaxValues(0, 10); s:SetValueStep(2); s:SetValue(5); got.free = s:GetValue()
                s:SetValue(0); s:SetObeyStepOnDrag(true); s:SetValue(5); got.slider = s:GetValue()
                local e = CreateFrame("EditBox"); e:SetFontObject(GameFontNormal); e:SetText("12abc"); got.number = e:GetNumber()
                e:SetText("abc"); T.eq(e:GetNumber(), 0)
                local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetText(12.5); got.text = type(t:GetText())
                local k = C_Timer.NewTicker(0.05, function() end, 2)
                local function stops(wait)
                    local g, log = CreateFrame("Frame"):CreateAnimationGroup(), {}
                    g:CreateAnimation("Alpha"):SetDuration(1)
                    g:SetScript("OnStop", function() log[#log + 1] = "stop" end); g:SetScript("OnFinished", function() log[#log + 1] = "end" end)
                    g:Play(); if wait then ctx.advance(wait) end; g:Stop()
                    return table.concat(log, ",")
                end
                got.stop, got.late = stops(), stops(0.1)
                got.name = select("#", UnitName("ctnobody"))
                local tip = CreateFrame("GameTooltip", "CTAnswersTip", UIParent, "GameTooltipTemplate"); tip:SetOwner(UIParent, "ANCHOR_NONE"); got.item = select("#", tip:GetItem())
                local log, item = {}, Item:CreateFromItemID(6948)
                item:ContinueOnItemLoad(function() log[#log + 1] = "first"; item:ContinueOnItemLoad(function() log[#log + 1] = "again" end); log[#log + 1] = "after" end)
                ctx.advance(0.5); got.ticker = k:IsCancelled(); got.again = table.concat(log, ",")
                T.same(got, want, "level " .. level)
            end, toc, nil, level >= 10 and H.uiSourceDir(client) or nil) end
        end
    end)
end
test("a handler that always asks for its item again cannot hang the test", function()
    if not H.uiSourceDir("forever") then return end
    W.withState(10, function(ctx)
        local n, f = 0, CreateFrame("Frame"); f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        f:SetScript("OnEvent", function(_, _, id) n = n + 1; C_Item.RequestLoadItemDataByID(id) end)
        C_Item.RequestLoadItemDataByID(6948); ctx.advance(0.1)
        T.ok(n > 1 and n < 50, n)
    end, W.BOTH[1][1] == "forever" and W.BOTH[1][2] or W.BOTH[2][2], nil, H.uiSourceDir("forever"))
end)
-- GetItemInfoInstant names the type of an item instead of a placeholder: test_the_simulator_still_gives_these_answers in tools/test_compare.py.
finish()
