-- Offline level 10: how each window that 2 or more addon families use opens and closes, and which of its controls must be on the screen then (#1143).
-- tests/test_level10_window_checks.lua runs the rows, and tools/window_report.py names them in docs/stock-windows.html.
local M = {}
-- A page of the character window: its button or key runs this function.
local function character(page)
    return { open = function() ToggleCharacter(page) end, close = function() HideUIPanel(CharacterFrame) end }
end
local function friends(tab)
    return { open = function() if not FriendsFrame:IsShown() then ToggleFriendsFrame(tab()) end end, close = function() HideUIPanel(FriendsFrame) end }
end
local function tooltip(name)
    return { open = function() _G[name]:SetOwner(UIParent, "ANCHOR_CURSOR"); _G[name]:SetText("A tip"); _G[name]:Show() end }
end
local function finder(tab)
    return { open = function() (ShowLFGParentFrame or LFGVanilla_ShowFrame)(tab) end, close = function() HideUIPanel(LFGParentFrame) end }
end
local function part(open, close) return { open = open, close = close } end
local QUEST = { id = 7, title = "The Lost Tools", level = 12, watched = true, objectives = { { text = "Tools found: 0/4", type = "item", numRequired = 4 } } }
M.open = {
    PaperDollFrame = character("PaperDollFrame"), ReputationFrame = character("ReputationFrame"), SkillFrame = character("SkillFrame"),
    HonorFrame = character("HonorFrame"), TokenFrame = character("TokenFrame"), SkillsFrame = character("SkillsFrame"),
    PVPRankFrame = character("PVPRankFrame"), StatisticsFrame = character("StatisticsFrame"), CharacterFrameTab1 = character("PaperDollFrame"),
    CharacterFrame = character("PaperDollFrame"),
    PetPaperDollFrame = part(function(ctx) ctx.character({ pet = { name = "Paws", level = 10 } }); ToggleCharacter("PetPaperDollFrame") end, function(ctx)
        HideUIPanel(CharacterFrame); ctx.character({ pet = false })
    end),
    BagItemSearchBox = part(function() OpenAllBags() end, function() CloseAllBags() end),
    BagItemAutoSortButton = part(function() OpenAllBags() end, function() CloseAllBags() end),
    RaidFrame = friends(function() return FRIEND_TAB_RAID end), QuickJoinFrame = friends(function() return FRIEND_TAB_QUICK_JOIN end),
    LFGParentFrame = finder(), LFGListingFrame = finder(1), LFGBrowseFrame = finder(2), LFGWhoListFrame = finder(3), ["LFGParentFrame.Tab1"] = finder(), ["LFGParentFrame.Tab2"] = finder(),
    PetFrame = part(function(ctx) ctx.character({ pet = { name = "Paws", level = 10 } }) end, function(ctx) ctx.character({ pet = false }) end),
    StanceBar = part(function(ctx) ctx.character({ player = { forms = { { name = "Bear Form", spellID = 5487, formID = 5, icon = 132276 } } } }) end,
        function(ctx) ctx.character({ player = {} }) end),
    BasicMessageDialog = part(function() SetBasicMessageDialogText("The addon did not load") end, function() BasicMessageDialog:Hide() end),
    StaticPopup1 = part(function(ctx) ctx.fire("DUEL_REQUESTED", "Ann") end, function() StaticPopup_HideAll() end),
    StaticPopup2 = part(function(ctx) ctx.fire("DUEL_REQUESTED", "Ann"); ctx.fire("CHANNEL_PASSWORD_REQUEST", "Club") end, function() StaticPopup_HideAll() end),
    RaidWarningFrame = part(function() RaidNotice_AddMessage(RaidWarningFrame, "Move out", ChatTypeInfo.RAID_WARNING) end),
    RaidBossEmoteFrame = part(function() RaidNotice_AddMessage(RaidBossEmoteFrame, "The boss roars", ChatTypeInfo.RAID_BOSS_EMOTE) end),
    GroupLootFrame1 = part(function(ctx) ctx.character({ lootRolls = { { item = 2589, timeLeft = 60000, duration = 60000 } } }) end, function() GroupLootFrame1:Hide() end),
    LossOfControlFrame = part(function(ctx) ctx.state({ lossOfControl = { { spellID = 853, locType = "STUN", displayText = "Stunned", displayType = 2, priority = 5, iconTexture = 135963, duration = 4 } } }) end, function(ctx) ctx.state({ lossOfControl = false }) end),
    MirrorTimerContainer = part(function(ctx) ctx.fire("MIRROR_TIMER_START", "BREATH", 5000, 10000, -1, 0, "Breath") end, function(ctx) ctx.fire("MIRROR_TIMER_STOP", "BREATH") end),
    BankFrame = part(function(ctx) ctx.state({ bank = { open = true, [0] = { canView = true, tabs = {} } } }) end, function(ctx) ctx.state({ bank = { open = false } }) end),
    GossipFrame = part(function(ctx) ctx.character({ gossip = { text = "Hello", options = { { name = "Train me", gossipOptionID = 40 } } } }) end,
        function(ctx) ctx.character({ gossip = false }) end),
    QuestFrame = part(function(ctx) ctx.character({ questgiver = { greeting = "Hello", available = { { id = 77, title = "Return" }, { id = 78, title = "Again" } } } }) end,
        function(ctx) ctx.character({ questgiver = false }) end),
    ContainerFrame1 = part(function() ToggleBackpack() end, function() ToggleBackpack() end),
    FriendsFrame = part(function() ToggleFriendsFrame() end, function() ToggleFriendsFrame() end),
    ObjectiveTrackerFrame = part(function(ctx) ctx.character({ quests = { QUEST } }) end, function(ctx) ctx.character({ quests = false }) end),
    QuestMapFrame = part(function() ToggleQuestLog() end, function() HideUIPanel(WorldMapFrame) end),
    SpellBookFrameTabButton2 = part(function(ctx) ctx.character({ pet = { name = "Paws", level = 10, spells = 1, actions = { { name = "Bite", spellID = 17253 } } } }); ToggleSpellBook("spell") end,
        function(ctx) HideUIPanel(SpellBookFrame); ctx.character({ pet = false }) end),
    SpellBookSkillLineTab1 = part(function() ToggleSpellBook("spell") end, function() HideUIPanel(SpellBookFrame) end),
    TaxiFrame = part(function(ctx)
        ctx.character({ money = 100, location = { mapID = 1, taxiMapID = 1, maps = { [1] = { taxiNodes = {
            { slotIndex = 1, type = "CURRENT", name = "A" }, { slotIndex = 2, type = "REACHABLE", name = "B", cost = 50 } } } } } })
        ctx.fire("TAXIMAP_OPENED", 1)
    end, function() HideUIPanel(TaxiFrame) end),
    DropDownList1 = part(function()
        local menu = CreateFrame("Frame", "ChecksMenu", UIParent, "UIDropDownMenuTemplate")
        UIDropDownMenu_Initialize(menu, function() local info = UIDropDownMenu_CreateInfo(); info.text = "First"; UIDropDownMenu_AddButton(info) end)
        ToggleDropDownMenu(1, nil, menu, UIParent, 100, 200)
    end, function() CloseDropDownMenus() end),
}
local open = M.open
-- The container stays on the screen, so the check reads the bar that the event shows and hides.
open.MirrorTimerContainer.content = function() return MirrorTimerContainer.mirrorTimers[1] end
open.QuestObjectiveTracker = open.ObjectiveTrackerFrame
local function onPaperDoll(show, hide)
    return { open = function(ctx) ToggleCharacter("PaperDollFrame"); show(ctx) end, close = function() hide(); HideUIPanel(CharacterFrame) end }
end
open.EquipmentFlyoutFrame = onPaperDoll(function(ctx)
    ctx.character({ bags = { [0] = { slots = { { id = 9002, name = "Worn Hood", equipLoc = "INVTYPE_HEAD", count = 1, link = "|cffffffff|Hitem:9002::::::::12:::::|h[Worn Hood]|h|r" } } } } })
    EquipmentFlyout_Show(CharacterHeadSlot)
end, function() EquipmentFlyoutFrame:Hide() end)
open.EquipmentFlyoutFrame.now = true -- it closes by itself once the mouse is not over it
open.GearManagerPopupFrame = onPaperDoll(function() GearManagerPopupFrame.mode = IconSelectorPopupFrameModes.New; GearManagerPopupFrame:Show() end, function() GearManagerPopupFrame:Hide() end)
for _, name in ipairs({ "CooldownViewerSettingsEditAlert", "GroupBuffFilterEditVisualAlert" }) do
    open[name] = part(function() ShowUIPanel(CooldownViewerSettings); _G[name]:Show() end, function() _G[name]:Hide(); HideUIPanel(CooldownViewerSettings) end)
end
open.ZoneTextFrame = part(function(ctx) ctx.character({ location = { zone = "Westfall", subzone = "" } }); ctx.fire("ZONE_CHANGED_NEW_AREA") end)
open.LFGInvitePopup = part(function() StaticPopupSpecial_Show(LFGInvitePopup); LFGInvitePopup_Update("Ann", true, true, true, false) end, function() StaticPopupSpecial_Hide(LFGInvitePopup) end)
open.Boss1TargetFrame = part(function(ctx)
    ctx.character({ encounters = { bosses = { [1] = { name = "Keeper", guid = "Creature-0-0-0-0-300-0000000001", health = 100, healthMax = 100 } } } })
    -- Era gives the boss event to OnLoad, which takes no event there (Classic/TargetFrame.xml): only a login or a reload in the fight shows the frame.
    if select(4, GetBuildInfo()) < 20000 then ctx.fire("PLAYER_ENTERING_WORLD", false, true) end
end, function(ctx)
    ctx.character({ encounters = { bosses = {} } })
    if select(4, GetBuildInfo()) < 20000 then ctx.fire("PLAYER_ENTERING_WORLD", false, true) end
end)
open.ComboFrame = part(function(ctx)
    ctx.character({ player = { class = "ROGUE", powerType = 3, comboPoints = 2 }, target = { name = "Boar", hostile = true, canAttack = true } })
    ctx.fire("UNIT_MAXPOWER", "player", "COMBO_POINTS")
end, function(ctx) ctx.character({ player = {}, target = false }) end)
open.QuestTimerFrame = part(function(ctx)
    ctx.character({ quests = { { id = 8, title = "A Hurry", level = 12, objectives = {}, watched = true, expiresAt = GetTime() + 90 } } })
end, function(ctx) ctx.character({ quests = false }) end)
open.CompactRaidFrameContainer = part(function(ctx)
    local members = {}
    for i = 1, 6 do members[i] = { name = "Raider" .. i, class = "MAGE", subgroup = i < 4 and 1 or 2 } end
    ctx.character({ group = { type = "raid", members = members } })
    if CompactRaidFrameManager_SetSetting then CompactRaidFrameManager_SetSetting("IsShown", true) end
end, function(ctx) ctx.character({ group = false }) end)
local function quests(...)
    local list = { ... }
    return part(function(ctx) ctx.character({ location = { mapID = 4 }, quests = list }); ctx.fire("QUEST_LOG_UPDATE") end, function(ctx)
        ctx.character({ quests = false, location = false })
        ctx.advance(4) -- the row ends its first animation and then fades out
    end)
end
local function task(id, field)
    return { id = id, title = "Near work", mapID = 4, x = .5, y = .6, inArea = true, [field] = true, objectives = { { text = "Work: 0/1", type = "object", numRequired = 1 } } }
end
open.BonusObjectiveTracker, open.WorldQuestObjectiveTracker = quests(task(12, "isTask")), quests(task(13, "isWorldQuest"))
open.CampaignQuestObjectiveTracker = part(function(ctx)
    local kind = Enum.QuestClassification.Campaign
    ctx.character({ quests = { { header = true, title = "Campaign", campaignID = 41, classification = kind },
        { id = 711, title = "An errand", level = 10, campaignID = 41, classification = kind, watched = true, objectives = { { text = "Do: 0/1", type = "item", numRequired = 1 } } } } })
end, function(ctx) ctx.character({ quests = false }) end)
open.ScenarioObjectiveTracker = part(function(ctx)
    ctx.state({ scenario = { scenarioID = 12, name = "The Hall", currentStage = 1, stepID = 9, numStages = 2,
        steps = { [9] = { title = "Enter", description = "Go in", criteria = { { criteriaID = 70, quantity = 0, totalQuantity = 3, description = "Foes" } } } } } })
end, function(ctx) ctx.state({ scenario = false }) end)
open.AchievementObjectiveTracker = part(function(ctx)
    ctx.character({ achievements = { available = true, [7] = { name = "Win", description = "Win once", points = 10, criteria = { { name = "Race", completed = false } } } } })
    C_ContentTracking.StartTracking(Enum.ContentTrackingType.Achievement, 7)
end, function() C_ContentTracking.StopTracking(Enum.ContentTrackingType.Achievement, 7, Enum.ContentTrackingStopType.Manual) end)
open.MonthlyActivitiesObjectiveTracker = part(function(ctx)
    ctx.state({ perksActivities = { activities = { { ID = 17, activityName = "Fish", completed = false, requirementsList = { { completed = false, requirementText = "Catch 3" } } } } } })
    C_PerksActivities.AddTrackedPerksActivity(17)
end, function() C_PerksActivities.RemoveTrackedPerksActivity(17) end)
open.InitiativeTasksObjectiveTracker = part(function(ctx)
    local tasks = { { ID = 3, taskName = "Gather", requirementsList = { { completed = false, requirementText = "Gather 3" } } } }
    ctx.state({ housing = { enabled = true, initiative = { enabled = true, active = "N", level = 20, requiredLevel = 15, neighborhoods = { N = { title = "Build", tasks = tasks } } } } })
    C_NeighborhoodInitiative.AddTrackedInitiativeTask(3)
end, function() C_NeighborhoodInitiative.RemoveTrackedInitiativeTask(3) end)
open.UIWidgetObjectiveTracker = part(function(ctx)
    ctx.state({ uiWidgets = { { widgetID = 12, widgetType = Enum.UIWidgetVisualizationType.StatusBar, widgetSetID = C_UIWidgetManager.GetObjectiveTrackerWidgetSetID(),
        visualization = { shownState = 1, orderIndex = 1, widgetSizeSetting = 0, layoutDirection = Enum.UIWidgetLayoutDirection.Vertical, text = "Progress",
            textFontType = Enum.UIWidgetFontType.Normal, textSizeType = Enum.UIWidgetTextSizeType.Standard14Pt, barMin = 0, barMax = 100, barValue = 35,
            barValueTextType = Enum.StatusBarValueTextType.ValueOverMaxNormalized, fillMinOpacity = Enum.WidgetOpacityType.Zero,
            fillMaxOpacity = Enum.WidgetOpacityType.OneHundred, colorTint = Enum.StatusBarColorTintValue.Green } } } })
end, function(ctx) ctx.state({ uiWidgets = false }) end)
open.AlternatePowerBar = part(function(ctx) ctx.character({ player = { class = "DRUID", powerType = 8, powerByType = { [0] = { power = 50, maxPower = 80 } } } }) end,
    function(ctx) ctx.character({ player = {} }); ctx.fire("UNIT_DISPLAYPOWER", "player") end)
open.ProfessionsRecipeTracker = part(function(ctx)
    ctx.character({ tradeskill = { name = "Craft", rank = 12, max = 75, recipes = { { recipeID = 2963, name = "Bolt of Linen", learned = true, reagents = { { id = 2589, count = 2 } } } } } })
    C_TradeSkillUI.SetRecipeTracked(2963, true, false)
end, function(ctx) C_TradeSkillUI.SetRecipeTracked(2963, false, false); ctx.character({ tradeskill = false }) end)
open.AdventureObjectiveTracker = part(function(ctx)
    local decor, vendor = Enum.ContentTrackingType.Decor, Enum.ContentTrackingTargetType.Vendor
    ctx.state({ contentTracking = { entries = { [decor] = { [3] = { title = "Chair", targetType = vendor, targetID = 41 } } },
        targets = { [vendor] = { [41] = { text = "Buy" } } }, vendors = { [3] = { creatureName = "Smith" } } } })
    C_ContentTracking.StartTracking(decor, 3)
end, function() C_ContentTracking.StopTracking(Enum.ContentTrackingType.Decor, 3, Enum.ContentTrackingStopType.Manual) end)
open.CurrencyTransferMenu = part(function(ctx)
    ctx.character({ currencies = { accountReady = true, list = { { id = 1, name = "Marks", count = 5, isAccountTransferable = true } },
        account = { { currencyID = 1, characterName = "Ann", fullCharacterName = "Ann-Realm", quantity = 9, characterGUID = "Player-0000-00000201" } } } })
    CurrencyTransferMenu:TriggerEvent(CurrencyTransferMenuMixin.Event.CurrencyTransferRequested, 1)
end, function() HideUIPanel(CurrencyTransferMenu) end)
open.CompactRaidFrameManager = open.CompactRaidFrameContainer
open.RecruitAFriendFrame = part(function(ctx)
    ctx.state({ account = { raf = { enabled = true } } })
    ToggleFriendsFrame(FRIEND_TAB_FRIENDS)
    FriendsTabHeader:SetTab(FriendsTabHeader.recruitAFriendTabID)
    FriendsFrame_Update()
end, function(ctx) HideUIPanel(FriendsFrame); ctx.state({ account = false }) end)
open.SocialUIFrame = part(function(ctx) ctx.character({ social = { socialUIEnabled = true } }); ToggleSocialUI() end, function(ctx)
    HideUIPanel(SocialUIFrame); ctx.character({ social = false })
end)
open.SuperTrackedFrame = part(function(ctx)
    if not ChecksNavigation then CreateFrame("Frame", "ChecksNavigation", UIParent):SetPoint("CENTER"); ChecksNavigation:SetSize(20, 20) end
    ctx.character({ location = { navigation = { frameName = "ChecksNavigation", valid = true, distance = 40 } } })
end, function(ctx) ctx.character({ location = false }) end)
open.MasterLooterFrame = part(function(ctx)
    ctx.character({ loot = { { id = 2589, name = "Linen Cloth", count = 1 } } })
    LootFrame.selectedItemName, LootFrame.selectedQuality, LootFrame.selectedTexture = "Linen Cloth", 1, 132889
    MasterLooterFrame_Show()
end, function(ctx) MasterLooterFrame:Hide(); HideUIPanel(LootFrame); ctx.character({ loot = false }) end)
for _, name in ipairs({ "ChatFrameChannelButton", "ChatFrameMenuButton" }) do
    open[name] = part(function() FCF_SelectDockFrame(ChatFrame1); ChatFrame1:Show(); ChatFrame1ButtonFrame:Show(); _G[name]:Show() end)
end
for name in ("GameTooltip ItemRefShoppingTooltip1 ItemRefShoppingTooltip2 ShoppingTooltip1 ShoppingTooltip2 SettingsTooltip EmbeddedItemTooltip WorldMapTooltip"):gmatch("%S+") do
    M.open[name] = tooltip(name)
end
-- Why a window has no check. Each reason was read in Blizzard's own files. With an opener in M.open the test also proves that the window stays closed
-- after the player's action. Without one nothing here tries to open it.
local MODERN = "Forever uses the modern style of the group finder, which hides this tab (Mainline/LFGVanilla_Constants.lua)"
local CHOICE = "the load-on-demand player choice addon is still a model, which does not build this button (#1184)"
M.limits = {
    era = {
        BagItemSearchBox = "Era's own bag code has an empty search box update, so nothing shows the box",
        TokenFrame = "Era's character window has no currency page",
        TokenFramePopup = "Era's character window has no currency page, so its options never open",
    },
    forever = {
        ["LFGParentFrame.Tab1"] = MODERN, ["LFGParentFrame.Tab2"] = MODERN,
        ProfessionsRecipeTracker = "its code shows a tracked recipe only when the item data answers inside the request (Blizzard_ProfessionsRecipeTracker.lua), and the readings of the game have a later answer. No game example shows which one holds here",
        GenericPlayerChoiceToggleButton = CHOICE, TorghastPlayerChoiceToggleButton = CHOICE,
    },
}

-- Load-on-demand addons whose windows still come from the recording and hand-written models, not from Blizzard's XML (#1184).
M.models = { Blizzard_CombatLog = true, Blizzard_GroupFinder_VanillaStyle = true, Blizzard_GuildControlUI = true, Blizzard_PlayerChoice = true, Blizzard_TimeManager = true }

-- tests/window_rows.lua: one row for each window: name | how it opens | addon to load first | notes | controls.
--   how: login (on the screen after the login), panel (ShowUIPanel), show (Show), way (M.open).
--   notes: "nosize" for a frame that has no size of its own, "stays" for a container that stays on the screen when its content ends.
--   a control is path:type, or path:type= when it must show a text; @name is a global name.
function M.rows(client)
    local out = {}
    for line in dofile("tests/window_rows.lua")[client]:gmatch("[^\n]+") do
        local name, how, addon, notes, list = line:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
        local row = { name = name, how = how, addon = addon ~= "" and addon or nil, nosize = notes:find("nosize") ~= nil, stays = notes:find("stays") ~= nil,
            controls = {}, limit = M.limits[client][name], model = M.models[addon] == true }
        for path, kind, text in list:gmatch("([^:;]+):(%a+)(=?)") do row.controls[#row.controls + 1] = { path = path, kind = kind, text = text == "=" } end
        out[#out + 1] = row
    end
    return out
end
local function find(owner, path)
    if path:sub(1, 1) == "@" then return rawget(_G, path:sub(2)) end
    for key in path:gmatch("[^.]+") do owner = type(owner) == "table" and owner[key] or nil end
    return owner
end
local function sized(region)
    local w, h = region:GetSize()
    return w and h and w > 0.5 and h > 0.5
end
-- In a window without a size, a side between two opposite edges has no length either. Every other side must have one.
local function stretched(region)
    local x, y = {}, {}
    for i = 1, region:GetNumPoints() do
        local p = region:GetPoint(i)
        x[p:match("LEFT") or p:match("RIGHT") or ""], y[p:match("TOP") or p:match("BOTTOM") or ""] = true, true
    end
    return x.LEFT and x.RIGHT, y.TOP and y.BOTTOM
end
local function sizedByWindow(region)
    local w, h = region:GetSize()
    local wide, high = stretched(region)
    return (wide or w and w > 0.5) and (high or h and h > 0.5)
end
-- What is wrong with an open window: a list of texts, empty when the window is right.
function M.look(row)
    local bad, frame = {}, find(_G, row.name)
    local function no(text) bad[#bad + 1] = text end
    if type(frame) ~= "table" then return { "the window does not exist" } end
    if not frame:IsVisible() then return { "the window is not on the screen" } end
    if not row.nosize and not sized(frame) then no("the window has no size") end
    for _, c in ipairs(row.controls) do
        local region = find(frame, c.path)
        if type(region) ~= "table" or not region.GetObjectType then no(c.path .. " does not exist")
        elseif region:GetObjectType() ~= c.kind then no(c.path .. " is a " .. region:GetObjectType())
        elseif not region:IsVisible() then no(c.path .. " is not on the screen")
        elseif not (row.nosize and not sized(frame) and sizedByWindow or sized)(region) then no(c.path .. " has no size")
        elseif c.text and (region:GetText() or "") == "" then no(c.path .. " has no text") end
    end
    return bad
end
-- Plants faults in an open window that passed: the window and each of its controls hidden, and each text empty. M.look must see every one.
function M.plant(row, frame, no)
    local function fault(what, make, undo)
        make()
        if #M.look(row) == 0 then no("the check does not see " .. what) end
        undo()
    end
    fault("a hidden window", function() frame:Hide() end, function() frame:Show() end)
    for _, c in ipairs(row.controls) do
        local region = find(frame, c.path)
        fault("a hidden " .. c.path, function() region:Hide() end, function() region:Show() end)
        if row.nosize and c.kind == "Button" and not stretched(region) and not select(2, stretched(region)) then
            local w, h = region:GetSize()
            fault("no size of " .. c.path, function() region:SetSize(0, 0) end, function() region:SetSize(w, h) end)
        end
        if c.text then
            local text = region:GetText()
            fault("an empty " .. c.path, function() region:SetText("") end, function() region:SetText(text) end)
        end
    end
end
-- Opens, closes and opens a window again, and then plants faults, which the check must see. Returns a list of texts, empty when all is right.
function M.run(ctx, st, row)
    local bad, errors = {}, #st.stockErrors
    local function no(text) bad[#bad + 1] = text end
    local function try(what, fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then no(what .. " raised " .. tostring(err)) end
    end
    if row.addon then try("loading", C_AddOns.LoadAddOn, row.addon) end
    local frame, way = find(_G, row.name), M.open[row.name]
    local function open()
        if way then try("opening", way.open, ctx, st)
        elseif row.how == "panel" then try("opening", ShowUIPanel, frame)
        else try("opening", frame.Show, frame) end
        if not (way and way.now) then try("waiting", ctx.advance, 0.1) end
    end
    local function close(anyhow)
        if way and way.close then try("closing", way.close, ctx, st)
        elseif row.how == "panel" then try("closing", HideUIPanel, frame)
        else try("closing", frame.Hide, frame) end
        try("waiting", ctx.advance, 0.1)
        if frame:IsVisible() and not row.stays and not anyhow then no("the window stays open") end
    end
    if row.limit then
        if type(frame) ~= "table" and row.limit ~= CHOICE then no("the window does not exist") end
        if type(frame) == "table" then
            if way then open() end
            if frame:IsVisible() then no("the window opens now: write its check") end
            if way then close() end
        end
        return bad
    end
    if type(frame) ~= "table" then return { "the window does not exist" } end
    if row.model == (st.frames.built10[frame] == true) then no(row.model and "Blizzard's XML builds it now: take its addon off M.models" or "Blizzard's XML does not build it") end
    if row.how == "login" and not frame:IsVisible() then no("the login does not show it") end
    for _, turn in ipairs({ "", " (second time)" }) do
        open()
        for _, text in ipairs(M.look(row)) do no(text .. turn) end
        local content = way and way.content and way.content()
        if way and way.content and not (content and content:IsVisible() and (content.Text:GetText() or "") ~= "") then no("its content is not on the screen" .. turn) end
        close()
        if content and content:IsVisible() then no("its content stays on the screen" .. turn) end
    end
    if #bad == 0 then -- in an opening of its own: a window that this hides and shows is no longer the one that the game opened
        open()
        M.plant(row, frame, no)
        frame:Hide()
        close(true)
    end
    if row.how == "login" then frame:Show() end
    for i = errors + 1, #st.stockErrors do no("an error in the game's code: " .. tostring(st.stockErrors[i].err):gsub("[\n\t].*", "")) end
    return bad
end
return M
