-- Offline level 10: the windows of the game that addons use most, each in the flow an addon runs: the world map (#1115), the error text (#1116),
-- the Era spell book (#1117), edit mode (#1118), the player frame (#1119), the chat window (#1120) and the cast bar (#1121). Blizzard's own code
-- answers here. Places and sizes that the engine or the server decides are not measured, so no test reads them.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function near(got, want, what) T.ok(math.abs(got - want) < 0.05, ("%s: %s is not near %s"):format(what or "value", tostring(got), want)) end
for _, entry in ipairs(W.BOTH) do
    local client, toc = unpack(entry)
    local source = H.uiSourceDir(client)
    local era = client == "era"
    local function with(name, fn)
        test(client .. ": " .. name, function()
            if not source then return end
            W.withState(10, fn, toc, nil, source)
        end)
    end

    with("the login builds every window without an error", function(ctx, st)
        local first = st.stockErrors[1]
        T.eq(first and first.what .. ": " .. tostring(first.err) or nil, nil)
        for _, name in ipairs({ "WorldMapFrame", "UIErrorsFrame", "EditModeManagerFrame", "PlayerFrame", "ChatFrame1", "PlayerCastingBarFrame" }) do
            T.ok(type(_G[name]) == "table", name)
        end
        for _, name in ipairs({ "ToggleWorldMap", "PlayerFrame_UpdateStatus", "FCF_SelectDockFrame", "EditModeManagerFrameMixin.EnterEditMode" }) do
            T.ok(ctx.uiSourceInstalled(name), "Blizzard's " .. name)
        end
    end)

    with("a frame of the login exists once, and nothing answers for a key that it lacks", function(_, st)
        for f in pairs(st.frames.built10) do
            for _, c in ipairs(f.GetChildren and { f:GetChildren() } or {}) do
                local name = H.widgetName(c)
                -- Blizzard's files give some names to two frames. Both come from the login then, never from the recording.
                if name then T.ok(_G[name] == c or st.frames.built10[c], "an old " .. name) end
            end
        end
        for _, name in ipairs({ "PlayerFrame", "KeybindListener", not era and "CurrencyCallbackRegistry" or nil, not era and "InputDeviceIconSetManager" or nil }) do
            T.eq(_G[name].GetMadeUpStuff, nil, name)
            T.eq(_G[name].Decoration, nil, name)
        end
    end)

    test(client .. ": an addon that does nothing gets no guess and no warning from the login", function()
        if not source then return end
        local _, r = W.withState(10, function(ctx) ctx.advance(1) end, toc, nil, source)
        T.same(r.guessedKeys or {}, {})
        T.same(r.warnings or {}, {})
    end)

    with("only a changed level sends the level events", function(ctx)
        local got = W.watch("PLAYER_LEVEL_CHANGED", "PLAYER_LEVEL_UP")
        ctx.character({ player = { health = 40, level = 60 } })
        T.eq(#got, 0, "the first fixture is the state at login")
        ctx.character({ player = { health = 30, level = 60 } })
        T.eq(#got, 0, "only the health changed")
        ctx.character({ player = { health = 30, level = 61 } })
        T.eq(#got, 2)
    end)

    if not era then with("only the main tooltip has GetItem", function()
        T.eq(type(GameTooltip.GetItem), "function")
        T.eq(ShoppingTooltip1.GetItem, nil)
    end) end

    with("a frame that Blizzard's Lua makes keeps its events", function()
        KeybindListener:RegisterEvent("PLAYER_REGEN_ENABLED")
        T.eq(KeybindListener:IsEventRegistered("PLAYER_REGEN_ENABLED"), true)
        if not era then
            T.eq(EquipmentManager:IsEventRegistered("ITEM_UNLOCKED"), true)
            T.eq(EquipmentManager:IsEventRegistered("BANKFRAME_OPENED"), true)
        end
    end)

    with("a quest POI refresh inside its own event ends there", function()
        local count = 0
        local f = CreateFrame("Frame")
        f:RegisterEvent("QUEST_POI_UPDATE")
        f:SetScript("OnEvent", function() count = count + 1; if count < 5 then QuestPOIUpdateIcons() end end)
        QuestPOIUpdateIcons()
        T.eq(count, 1)
        QuestPOIUpdateIcons()
        T.eq(count, 2, "a later refresh still fires")
    end)

    test(client .. ": a window that the login could not finish is a warning", function()
        if not source then return end
        local _, r = W.withState(10, function(_, st)
            table.insert(st.stockErrors, { what = "WorldMapFrame", at = "Interface/AddOns/Blizzard_WorldMap/X.lua:7", err = "private text" })
        end, toc, nil, source)
        local text = table.concat(r.warnings or {}, "\n")
        T.ok(text:find("failed at Interface/AddOns/Blizzard_WorldMap/X.lua:7 while the login built WorldMapFrame", 1, true), text)
        T.ok(not text:find("private text", 1, true), "the error text stays out")
    end)

    with("a hook hears the calls that Blizzard's code makes", function(ctx)
        local heard = {}
        for _, name in ipairs({ "PlayerFrame_UpdateStatus", "FCF_SelectDockFrame", "HideUIPanel" }) do
            hooksecurefunc(name, function() heard[name] = true end)
        end
        ChatFrame2Tab:Click("LeftButton")
        ToggleWorldMap(); ToggleWorldMap()
        ctx.combat(true); ctx.advance(0.1); ctx.combat(false)
        if era then ctx.fire("PLAYER_UPDATE_RESTING") end
        T.eq(heard.FCF_SelectDockFrame, true, "the click on a chat tab")
        T.eq(heard.HideUIPanel, true, "closing the map")
        T.eq(heard.PlayerFrame_UpdateStatus, true, "the player frame's event")
    end)

    with("the world map opens, changes its map and closes", function(ctx)
        local seen = {}
        WorldMapFrame:HookScript("OnShow", function() seen[#seen + 1] = "show" end)
        WorldMapFrame:HookScript("OnHide", function() seen[#seen + 1] = "hide" end)
        T.eq(WorldMapFrame:IsShown(), false)
        ToggleWorldMap(); ctx.advance(0.1)
        T.eq(WorldMapFrame:IsShown(), true)
        T.ok(WorldMapFrame:GetWidth() > 0 and WorldMapFrame:GetHeight() > 0, "the map has a size")
        hooksecurefunc(WorldMapFrame, "OnMapChanged", function(self) seen[#seen + 1] = self:GetMapID() end)
        WorldMapFrame:SetMapID(1453); ctx.advance(0.1)
        T.eq(WorldMapFrame:GetMapID(), 1453)
        T.eq(WorldMapFrame:GetCanvas():GetWidth(), 1002)
        T.ok(WorldMapFrame:GetCanvasScale() > 0, "the canvas has a scale")
        WorldMapFrame:NavigateToParentMap(); ctx.advance(0.1)
        T.eq(WorldMapFrame:GetMapID(), 1415)
        ToggleWorldMap(); ctx.advance(0.1)
        T.eq(WorldMapFrame:IsShown(), false)
        T.same(seen, { "show", 1453, 1415, "hide" })
    end)

    with("the error text shows messages and stops with its event", function(ctx)
        local seen = {}
        hooksecurefunc(UIErrorsFrame, "AddMessage", function(_, text, r, g) seen[#seen + 1] = { text, r > g } end)
        ctx.fire("UI_ERROR_MESSAGE", 51, "Not enough mana")
        ctx.fire("UI_INFO_MESSAGE", 300, "Quest done")
        UIErrorsFrame:AddExternalErrorMessage("From the addon")
        T.same(seen, { { "Not enough mana", true }, { "Quest done", false }, { "From the addon", true } }, "red errors, yellow information")
        T.eq(UIErrorsFrame:IsShown(), true)
        UIErrorsFrame:UnregisterEvent("UI_ERROR_MESSAGE")
        ctx.fire("UI_ERROR_MESSAGE", 51, "Quiet")
        T.eq(#seen, 3, "an addon that takes the event away gets silence")
    end)

    if era then with("the spell book opens, turns to a school and closes", function(ctx)
        ctx.character({ spellbook = { tabs = {
            { name = "General", spells = { { id = 6603, name = "Attack", icon = 135641 } } },
            { name = "Fire", spells = { { id = 133, name = "Fireball", icon = 135812 } } } } } })
        ToggleSpellBook("spell"); ctx.advance(0.1)
        T.eq(SpellBookFrame:IsShown(), true)
        T.eq(SpellButton1:IsShown(), true)
        T.eq(SpellButton1SpellName:GetText(), "Attack")
        SpellBookSkillLineTab2:Click(); ctx.advance(0.1)
        T.eq(SpellBookFrame.selectedSkillLine, 2)
        T.eq(SpellButton1SpellName:GetText(), "Fireball")
        ToggleSpellBook("spell")
        T.eq(SpellBookFrame:IsShown(), false)
    end) end

    with("edit mode moves a frame and takes the move back", function(ctx)
        local seen, owner = {}, {}
        EventRegistry:RegisterCallback("EditMode.Enter", function() seen[#seen + 1] = "enter" end, owner)
        EventRegistry:RegisterCallback("EditMode.Exit", function() seen[#seen + 1] = "exit" end, owner)
        local function place() local point, to, other, x, y = PlayerFrame:GetPoint(); return { point, to and to:GetName(), other, x, y } end
        local before = place()
        ShowUIPanel(EditModeManagerFrame); ctx.advance(0.1)
        T.eq(EditModeManagerFrame:IsEditModeActive(), true)
        T.ok(EditModeManagerFrame:GetActiveLayoutInfo().layoutName, "a layout is active")
        EditModeManagerFrame:SelectSystem(PlayerFrame)
        T.eq(PlayerFrame.isSelected and EditModeSystemSettingsDialog:IsShown(), true, "the settings of the frame")
        PlayerFrame:ClearAllPoints(); PlayerFrame:SetPoint("CENTER", UIParent, "CENTER", 50, 60)
        EditModeManagerFrame:OnSystemPositionChange(PlayerFrame)
        T.eq(EditModeManagerFrame:HasActiveChanges(), true)
        EditModeManagerFrame:RevertAllChanges()
        T.eq(EditModeManagerFrame:HasActiveChanges(), false)
        T.same(place(), before, "the old place")
        HideUIPanel(EditModeManagerFrame); ctx.advance(0.1)
        T.eq(EditModeManagerFrame:IsEditModeActive(), false)
        T.same(seen, { "enter", "exit" })
    end)

    with("the player frame follows health, power, level and combat", function(ctx)
        T.eq(PlayerFrame:IsShown(), true); T.eq(PlayerFrame.unit, "player")
        ctx.character({ player = { health = 40, maxHealth = 120, power = 30, maxPower = 90, level = 61 } }); ctx.advance(0.5)
        T.same({ PlayerFrame.healthbar:GetValue(), (select(2, PlayerFrame.healthbar:GetMinMaxValues())) }, { 40, 120 })
        T.same({ PlayerFrame.manabar:GetValue(), (select(2, PlayerFrame.manabar:GetMinMaxValues())) }, { 30, 90 })
        T.eq(tonumber(PlayerLevelText:GetText()), 61)
        ctx.combat(true); ctx.advance(0.1)
        T.ok(PlayerFrame.onHateList, "in combat")
        ctx.combat(false); ctx.advance(0.1)
        T.ok(not PlayerFrame.onHateList, "out of combat")
    end)

    with("the chat window prints, filters, turns tabs and sends", function(ctx)
        local count = ChatFrame1:GetNumMessages()
        print("hello")
        T.eq(ChatFrame1:GetNumMessages(), count + 1)
        T.eq((ChatFrame1:GetMessageInfo(count + 1)), "hello")
        ChatFrame2Tab:Click("LeftButton"); ctx.advance(0.1)
        T.same({ ChatFrame1:IsShown(), ChatFrame2:IsShown() }, { false, true })
        ChatFrame1Tab:Click("LeftButton"); ctx.advance(0.1)
        T.same({ ChatFrame1:IsShown(), ChatFrame2:IsShown() }, { true, false })

        local seen = {}
        ChatFrame_AddMessageEventFilter("CHAT_MSG_SAY", function(_, _, text) seen[#seen + 1] = "filter " .. text; return text == "drop" end)
        hooksecurefunc(ChatFrame1, "AddMessage", function(_, text) seen[#seen + 1] = "add " .. text:match("%a+$") end)
        for _, text in ipairs({ "drop", "keep" }) do
            local values = { text, "Bob-R", "Common", "", "Bob", "", 0, 0, "", 0, 1, "Player-1-00000002", 0, false, false, false, false, { userID = 0 } }
            ctx.fire("CHAT_MSG_SAY", unpack(values, 1, era and 17 or 18))
        end
        T.eq(seen[#seen], "add keep", "the filter runs before the text")
        for _, step in ipairs(seen) do T.ok(step ~= "add drop", "a dropped message") end

        ChatFrame_OpenChat("hi there")
        T.same({ ChatFrame1EditBox:IsShown(), ChatFrame1EditBox:HasFocus(), ChatFrame1EditBox:GetText() }, { true, true, "hi there" })
        local sent
        hooksecurefunc(C_ChatInfo and C_ChatInfo.SendChatMessage and C_ChatInfo or _G, "SendChatMessage", function(text, kind) sent = kind .. " " .. text end)
        ChatFrame1EditBox:GetScript("OnEnterPressed")(ChatFrame1EditBox)
        T.eq(sent, "SAY hi there")
        T.eq(ChatFrame1EditBox:GetText(), "")
    end)

    with("the cast bar shows a cast, its delay and its end", function(ctx)
        local bar = PlayerCastingBarFrame or CastingBarFrame
        local function text() return (bar.Text or CastingBarFrameText):GetText() end
        local function cast(id, seconds)
            ctx.character({ casting = { player = { spellID = 133, name = "Fireball", castID = id, duration = seconds } } })
        end
        local function result(id, outcome, by) ctx.character({ castResult = { unit = "player", castID = id, outcome = outcome, interruptedBy = by } }) end
        ctx.advance(3) -- the Era bar fades at login
        T.eq(bar:IsShown(), false)
        cast("Cast-1", 3); ctx.advance(1)
        T.eq(bar:IsShown(), true); T.eq(text(), "Fireball")
        near(bar:GetValue(), 1); near((select(2, bar:GetMinMaxValues())), 3)
        cast("Cast-1", 3.5); ctx.advance(0.5)
        near((select(2, bar:GetMinMaxValues())), 3.5, "a hit makes the cast longer"); near(bar:GetValue(), 1.5)
        result("Cast-1", "succeeded"); ctx.advance(3)
        T.eq(bar:IsShown(), false, "the bar fades away")

        cast("Cast-2", 3); ctx.advance(1); result("Cast-2", "interrupted", "Creature-0-1-0-1-1-0000000001")
        T.eq(text(), INTERRUPTED); T.eq(bar:IsShown(), true, "the player can read why it stopped")
        ctx.advance(4)
        T.eq(bar:IsShown(), false)

        ctx.character({ casting = { player = { spellID = 5143, name = "Arcane Missiles", castID = "Cast-3", duration = 5, channel = true } } })
        ctx.advance(1)
        T.eq(bar:IsShown(), true); T.eq(text(), "Arcane Missiles")
        near(bar:GetValue(), 4, "a channel runs down")
    end)
end
finish()
