-- Offline level 10: what only Blizzard's own UI code answers right in an addon's scroll list and in the game menu (#1126, #1127).
-- Without the pinned code (CT_UI_SOURCE_ERA, CT_UI_SOURCE_FOREVER) level 10 stops, and the first test checks that.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner = dofile("tools/entry_runner.lua")

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    local source = H.uiSourceDir(client)
    test(client .. ": level 10 stops without the code", function()
        local ran = false
        local r = Runner.run({ toc = toc, level = 10, steps = { { hook = "test" } } }, { uiSource = false, hooks = { test = function() ran = true end } })
        T.eq(r.ok, false); T.eq(ran, false)
        T.ok(r.steps[1].detail:find("ct setup --ui-source " .. client, 1, true), r.steps[1].detail)
    end)
    local function with(name, fn)
        test(client .. ": " .. name, function()
            if source then W.withState(10, fn, toc, nil, source) end
        end)
    end
    -- A list of 50 rows, 20 high, in a box of 100, as an addon builds it.
    local function list(ctx)
        local made, data = {}, CreateDataProvider()
        for i = 1, 50 do data:Insert({ id = i }) end
        local box = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
        box:SetSize(200, 100); box:SetPoint("CENTER")
        local bar = CreateFrame("EventFrame", nil, UIParent, "MinimalScrollBar")
        bar:SetPoint("TOPLEFT", box, "TOPRIGHT"); bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT")
        local view = CreateScrollBoxListLinearView()
        view:SetElementExtent(20)
        view:SetElementInitializer("Button", function(row, item) made[#made + 1] = { id = item.id, own = row:GetElementData(), data = row:GetData(), order = row:GetOrderIndex() } end)
        ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
        box:SetDataProvider(data); ctx.advance(0.1)
        return box, bar, view, data, made
    end
    with("a scroll list makes only the rows in view, and scrolling moves them", function(ctx)
        local box, bar, _, _, made = list(ctx)
        T.ok(ctx.uiSourceInstalled("CreateScrollBoxListLinearView"), "Blizzard's code answers")
        for _, m in ipairs(made) do T.same({ m.own.id, m.data.id, m.order }, { m.id, m.id, m.id }, "a row knows its data while its initializer runs") end
        T.ok(#made <= 7, #made .. " rows made")
        local shown = #box:GetFrames()
        T.ok(shown >= 5 and shown <= 7, shown .. " rows")
        T.eq(box:FindFrameByPredicate(function(_, item) return item.id == 30 end), nil, "row 30 is out of view")
        local first = box:FindFrameByPredicate(function(_, item) return item.id == 1 end)
        T.eq(math.floor(box:GetTop() - first:GetTop() + 0.5), 0, "row 1 at the top")
        T.eq(bar:HasScrollableExtent(), true)
        bar:SetScrollPercentage(1); ctx.advance(1)
        T.eq(box:GetScrollPercentage(), 1, "the list follows the bar")
        local last = box:FindFrameByPredicate(function(_, item) return item.id == 50 end)
        T.eq(math.floor(last:GetBottom() - box:GetBottom() + 0.5), 0, "row 50 at the bottom")
        T.eq(box:FindFrameByPredicate(function(_, item) return item.id == 1 end), nil, "row 1 is gone")
        box:SetScrollPercentage(0); ctx.advance(1)
        T.eq(bar:GetScrollPercentage(), 0, "the bar follows the list")
    end)
    with("the login leaves no taint, and a table that the addon replaces is tainted", function(ctx)
        ctx.assertClean()
        local name = client == "era" and "QUEST_WATCH_LIST" or "FOLLOWER_QUALITY_COLORS"
        _G[name] = {}
        ctx.fire("VARIABLES_LOADED") -- on Forever, Blizzard's code writes its own table over it: the taint stays
        T.raises(ctx.assertClean, "tainted global " .. name)
    end)
    with("a number that Blizzard's code writes is the one that an addon reads, and it is tainted only when an addon called that code", function(ctx)
        T.eq(STREAMING_CURRENT_STATUS, 0); T.eq(MINIMAP_RECORDING_INDICATOR_ON, false)
        if client == "forever" then ctx.fire("QUEST_ACCEPTED", 783); T.eq(TUTORIAL_QUEST_ACCEPTED, 783) end
        ctx.fire("STREAMING_ICON", 1)
        T.eq(STREAMING_CURRENT_STATUS, 1, "the event")
        T.eq((issecurevariable("STREAMING_CURRENT_STATUS")), true); ctx.assertClean()
        StreamingIcon:GetScript("OnEvent")(StreamingIcon, "STREAMING_ICON", 2)
        T.eq(STREAMING_CURRENT_STATUS, 2, "the call")
        T.raises(ctx.assertClean, "tainted global STREAMING_CURRENT_STATUS")
    end)
    with("a script in Blizzard's XML writes the client's global too", function(ctx)
        FCF_OpenNewWindow("Trade")
        local id
        for i = 3, 10 do if _G["ChatFrame" .. i]:IsShown() or _G["ChatFrame" .. i].isDocked then id = i end end
        local tab = _G["ChatFrame" .. id .. "Tab"]
        ctx.drag(tab, 5, 5)
        T.eq(SELECTED_CHAT_FRAME, _G["ChatFrame" .. id])
        T.eq((issecurevariable("SELECTED_CHAT_FRAME")), true)
    end)
    with("an addon's tooltip line comes once, from a setter and from Blizzard's own code", function(ctx)
        if client == "era" then return end -- no TooltipDataProcessor there
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip) tip:AddLine("ADDON") end)
        TooltipDataProcessor.AddTooltipPostCall(TooltipDataProcessor.AllTypes, function(tip) tip:AddLine("ALL") end)
        local function count(fn)
            GameTooltip:SetOwner(UIParent, "ANCHOR_NONE"); fn()
            local n = { ADDON = 0, ALL = 0 }
            for i = 1, GameTooltip:NumLines() do local t = _G["GameTooltipTextLeft" .. i]:GetText(); if n[t] then n[t] = n[t] + 1 end end
            return n.ADDON .. " " .. n.ALL
        end
        T.eq(count(function() GameTooltip:SetHyperlink("item:2589") end), "1 1", "SetHyperlink")
        T.eq(count(function()
            GameTooltip:ProcessInfo({ tooltipData = { type = Enum.TooltipDataType.Item, id = 2589, lines = { { type = 0, leftText = "Linen Cloth" } } } })
        end), "1 1", "ProcessInfo")
    end)
    with("ctx.said() hears the chat windows that the login built", function(ctx)
        local n = #ctx.said()
        print("one"); DEFAULT_CHAT_FRAME:AddMessage("two", 1, 0, 0); ChatFrame2:AddMessage("three")
        local said = ctx.said()
        T.eq(table.concat(said, " ", n + 1), "one two three", "each line once")
        T.eq((DEFAULT_CHAT_FRAME:GetMessageInfo(DEFAULT_CHAT_FRAME:GetNumMessages())), "two", "and the window holds it")
    end)
    with("a change of the data keeps the rows that stay in view", function(ctx)
        local box, _, _, data, made = list(ctx)
        local held = box:FindFrameByPredicate(function(_, item) return item.id == 2 end)
        local count = #made
        data:Insert({ id = 51 }); ctx.advance(0.1)
        T.eq(box:FindFrameByPredicate(function(_, item) return item.id == 2 end), held, "the same row")
        T.eq(held:IsShown(), true)
        T.eq(#made, count, "no row in view was made again")
    end)
    with("a managed scroll bar hides when there is nothing to scroll", function(ctx)
        local box, bar, _, data = list(ctx)
        ScrollUtil.AddManagedScrollBarVisibilityBehavior(box, bar, { CreateAnchor("CENTER", UIParent, "CENTER", 1, 0) }, { CreateAnchor("CENTER", UIParent, "CENTER", 2, 0) })
        ctx.advance(0.1)
        T.eq(bar:IsShown(), true)
        T.eq((select(4, box:GetPoint(1))), 1, "the anchors beside a bar")
        data:Flush(); data:Insert({ id = 1 }); ctx.advance(0.1)
        T.eq(bar:IsShown(), false)
        T.eq((select(4, box:GetPoint(1))), 2, "the anchors without a bar")
    end)
    with("the game menu has its size and places its buttons", function(ctx)
        ShowUIPanel(GameMenuFrame); ctx.advance(0.1)
        T.eq(GameMenuFrame:IsShown(), true)
        T.eq(math.floor(GameMenuFrame:GetHeight() + 0.5), client == "era" and 288 or 430, "height") -- what Blizzard's layout gives; not read in the game
        local tops, count = {}, 0
        for _, b in ipairs({ GameMenuFrame:GetChildren() }) do
            if b:GetObjectType() == "Button" and b:IsShown() and b:GetTop() then
                T.ok(b:GetTop() <= GameMenuFrame:GetTop() and b:GetBottom() >= GameMenuFrame:GetBottom(), "a button inside the menu")
                T.eq(tops[b:GetTop()], nil, "one button on each line"); tops[b:GetTop()], count = true, count + 1
            end
        end
        T.eq(count, 8, "buttons with a place")
        HideUIPanel(GameMenuFrame)
        T.eq(GameMenuFrame:IsShown(), false)
    end)
    with("bag events do not make new frames each time", function(ctx)
        local frames = rawget(CreateFrame("Frame"), "_frames8")
        local function events() for _ = 1, 10 do ctx.fire("BAG_UPDATE_DELAYED") end; ctx.advance(0.1); return #frames end
        local first = events() -- each method answers for the first time
        T.eq(events() - first, 0)
    end)
    with("a method that sets something answers one object, a method that makes something a new one", function()
        local frame = AchievementAlertSystem -- a placeholder: it takes any method
        local set, setup = frame.SetNoSuchThing, frame.SetUpNoSuchThing
        T.ok(set and setup, "a placeholder takes any method")
        T.ok(rawequal(set(frame), set(frame)), "Set")
        T.ok(not rawequal(setup(frame), setup(frame)), "SetUp")
    end)
    with("each alert system is an object of its own", function()
        local heard = 0
        T.ok(AchievementAlertSystem ~= LootAlertSystem)
        hooksecurefunc(LootAlertSystem, "AddAlert", function() heard = heard + 1 end)
        AchievementAlertSystem:AddAlert(1)
        T.eq(heard, 0, "a hook on another alert system")
    end)
    with("closing the settings opens the game menu", function(ctx)
        SettingsPanel:Open(); ctx.advance(0.1)
        T.eq(SettingsPanel:IsShown(), true)
        T.eq(GameMenuFrame:IsShown(), false)
        SettingsPanel:Close(); ctx.advance(0.1)
        T.eq(SettingsPanel:IsShown(), false)
        T.eq(GameMenuFrame:IsShown(), true)
        HideUIPanel(GameMenuFrame)
    end)
end
finish()
