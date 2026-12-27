-- Offline level 10: every window of the game that 2 or more addon families use opens, shows its controls, closes and opens again (#1143).
-- The rows are in tests/window_rows.lua, and tests/window_checks.lua opens the windows that need a parent, data or an event first. Each run also
-- hides the window and each control and empties each text, and the check must see every one of these faults. The two frames that hold all others get their own tests at the end.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Checks = dofile("tests/window_checks.lua")
local BATCH = 40 -- windows for each login: a login costs more than a window, and the windows must not disturb each other

for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    local source = H.uiSourceDir(client)
    local rows, results = Checks.rows(client), {}
    local function result(at)
        local first = at - (at - 1) % BATCH
        if results[at] == nil then
            W.withState(10, function(ctx, st)
                for i = first, math.min(#rows, first + BATCH - 1) do results[i] = Checks.run(ctx, st, rows[i]) end
            end, toc, nil, source)
        end
        return results[at]
    end
    for i, row in ipairs(rows) do
        test(("%s: %s %s"):format(client, row.name, row.limit and "stays closed" or "opens, shows its controls, closes and opens again"), function()
            if source then T.eq(table.concat(result(i), "; "), "") end
        end)
    end
    test(client .. ": every written limit names a window of the rows", function()
        local names = {}
        for _, row in ipairs(rows) do T.ok(not names[row.name], "twice: " .. row.name); names[row.name] = true end
        for name in pairs(Checks.limits[client]) do T.ok(names[name], name) end
    end)

    local function with(name, fn)
        test(client .. ": " .. name, function() if source then W.withState(10, fn, toc, nil, source) end end)
    end
    -- UIParent holds every window and has none of its own. What it does is answer the server's questions with a popup.
    with("UIParent opens the popup for each question of the server", function(ctx)
        local function asks(which, ask, stop)
            T.eq(StaticPopup_Visible(which), nil, which .. " before")
            ask()
            ctx.advance(0.1)
            local name = StaticPopup_Visible(which)
            T.ok(name and _G[name]:IsVisible(), which)
            T.ok((_G[name .. "Text"] or _G[name].Text or _G[name].text):GetText() ~= nil, which .. " text")
            stop()
            ctx.advance(0.1)
            T.eq(StaticPopup_Visible(which), nil, which .. " after")
        end
        local function hide() StaticPopup_HideAll() end
        asks("DUEL_REQUESTED", function() ctx.fire("DUEL_REQUESTED", "Ann") end, function() ctx.fire("DUEL_FINISHED") end)
        asks("PARTY_INVITE", function() ctx.character({ invitation = { name = "Ann" } }) end, function() ctx.fire("PARTY_INVITE_CANCEL") end)
        asks("CHAT_CHANNEL_PASSWORD", function() ctx.fire("CHANNEL_PASSWORD_REQUEST", "Club") end, hide)
        asks("DEATH", function() ctx.character({ player = { dead = true } }); ctx.fire("PLAYER_DEAD") end, function() ctx.character({ player = {} }); hide() end)
    end)
    with("the client's own widget sets are ready when the login builds their containers", function(ctx)
        local container, kind = UIWidgetTopCenterContainerFrame, Enum.UIWidgetVisualizationType.StatusBar
        T.eq(container.widgetSetID, C_UIWidgetManager.GetTopCenterWidgetSetID())
        T.eq(container:GetNumWidgetsShowing(), 0)
        T.eq(C_UIWidgetManager.GetWidgetSetInfo(987654), nil, "a set that nothing names")
        ctx.state({ uiWidgets = { { widgetID = 12, widgetType = kind, widgetSetID = container.widgetSetID, visualization = { shownState = 1, orderIndex = 1,
            widgetSizeSetting = 0, layoutDirection = 0, text = "Progress", textFontType = 0, textSizeType = 0, barMin = 0, barMax = 100, barValue = 35,
            barValueTextType = 0, fillMinOpacity = 0, fillMaxOpacity = 0, colorTint = 0 } } } })
        T.eq(container:GetNumWidgetsShowing(), 1)
        for _, name in ipairs({ "TextWithState", "IconAndText", "DoubleStatusBar" }) do
            T.ok(UIWidgetManager:GetWidgetTypeInfo(Enum.UIWidgetVisualizationType[name]), name .. " has the template that its Blizzard file registered")
        end
        ctx.state({ uiWidgets = false })
        T.eq(container:GetNumWidgetsShowing(), 0)
    end)
    with("the quest window closes when the quest giver goes away", function(ctx)
        local got = W.watch("QUEST_GREETING", "QUEST_FINISHED")
        ctx.character({ questgiver = { name = "Marshal", available = { { id = 9101, title = "One" }, { id = 9102, title = "Two" } } } })
        T.ok(QuestFrame:IsVisible(), "the giver opens it")
        ctx.character({ questgiver = false })
        T.eq(got[#got], "QUEST_FINISHED")
        T.ok(not QuestFrame:IsVisible(), "and it closes")
        local n = #got
        ctx.character({ questgiver = false })
        T.eq(#got, n, "a giver that is gone already has no event")
    end)
    with("a banker sends the interaction event before the bank event, and both again at the end", function(ctx)
        local got, kind = W.watch("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "BANKFRAME_OPENED", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "BANKFRAME_CLOSED"), Enum.PlayerInteractionType.Banker
        ctx.state({ bank = { open = true, [0] = { canView = true, tabs = {} } } })
        T.same(got, { "PLAYER_INTERACTION_MANAGER_FRAME_SHOW|" .. kind, "BANKFRAME_OPENED" })
        ctx.state({ bank = { open = false } })
        T.eq(got[3], "PLAYER_INTERACTION_MANAGER_FRAME_HIDE|" .. kind)
        T.eq(got[4], "BANKFRAME_CLOSED")
        T.eq(#got, 4)
    end)
    with("the world frame fills the screen under every window", function()
        T.eq(WorldFrame:IsVisible(), true)
        T.eq(WorldFrame:GetParent(), nil)
        T.ok(math.abs(WorldFrame:GetWidth() * WorldFrame:GetEffectiveScale() - GetScreenWidth() * UIParent:GetEffectiveScale()) < 1, "width")
    end)
    -- The kinds of the game's own XML tags (<ContainedAlertFrame>, <DropDownToggleButton>) are the kind of their base, as GetObjectType answers in the game.
    with("a window built from one of the game's own XML tags has the kind of its base", function()
        T.eq(BNToastFrame:GetObjectType(), "Button")
        T.eq(TextToSpeechButtonFrame:GetObjectType(), "Button")
        T.eq(GossipFrame:GetObjectType(), "Frame")
    end)
    with("a pet shows the pet frame, and a pet that uses none does not", function(ctx)
        ctx.character({ pet = { name = "Paws", level = 10 } })
        T.eq(PetFrame:IsVisible(), true)
        ctx.character({ pet = { name = "Paws", level = 10, usesPetFrame = false } })
        T.eq(PetUsesPetFrame(), false)
        T.eq(PetFrame:IsVisible(), false)
        ctx.character({ pet = { name = "Paws", level = 10 } })
        T.eq(PetFrame:IsVisible(), true)
        ctx.character({ pet = false })
        T.eq(PetFrame:IsVisible(), false)
    end)
    test(client .. ": level 9 keeps its answers for a pet and for combo points", function()
        W.withState(9, function(ctx)
            ctx.character({ pet = { name = "Paws", level = 10 }, player = { class = "ROGUE", powerType = 3, comboPoints = 3 } })
            T.eq(PetUsesPetFrame(), false)
            T.eq(UnitPower("player", Enum.PowerType.ComboPoints), 0)
            T.eq(UnitPowerMax("player", Enum.PowerType.ComboPoints), 0)
        end, toc)
    end)
    with("a rogue has room for the combo points that GetComboPoints counts", function(ctx)
        local kind = Enum.PowerType.ComboPoints
        ctx.character({ player = { class = "ROGUE", powerType = 3, comboPoints = 3 }, target = { name = "Boar", hostile = true, canAttack = true } })
        T.eq(GetComboPoints("player", "target"), 3)
        T.eq(UnitPower("player", kind), 3)
        T.eq(UnitPowerMax("player", kind), 5)
        ctx.character({ player = { class = "ROGUE", powerType = 3, comboPoints = 3, comboTargetGUID = "Creature-0-0-0-0-1-0000000099" } })
        T.eq(UnitPower("player", kind), 0, "the points are on another target")
        ctx.character({ player = { class = "MAGE", comboPoints = 0 } })
        T.eq(UnitPowerMax("player", kind), 0)
    end)
end
finish()
