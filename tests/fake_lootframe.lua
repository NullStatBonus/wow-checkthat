-- Level 9. Blizzard_UIPanels_Game/{Classic/LootFrame,Mainline/GroupLootFrame}.lua and XML.
local st, installed, era = ...
local master, loot = MasterLooterFrame, LootFrame
if not master or not loot then return end
local function api(key, fn, replace)
    if st.generated[key] and _G[key] == st.generated[key] then
        installed[#installed+1] = key
    elseif not (replace and st.installedFrom[key] == "blizzard-ui") then return end
    _G[key] = fn
    st.generated[key], st.installedFrom[key] = nil, "fake_lootframe.lua"
end

local function quality()
    if era then return ITEM_QUALITY_COLORS[loot.selectedQuality] end
    return ColorManager.GetColorDataForItemQuality(loot.selectedQuality)
end
api("MasterLooterFrame_GiveMasterLoot", function()
    GiveMasterLoot(master.slot, master.candidateId)
    master:Hide()
end)
local function selectRecipient(id, name)
    master.slot, master.candidateId = loot.selectedSlot, id
    local threshold = era and MASTER_LOOT_THREHOLD or Constants.LootConsts.MasterLootQualityThreshold
    if loot.selectedQuality < threshold then MasterLooterFrame_GiveMasterLoot(); return end
    local color, text = quality(), loot.selectedItemName
    if color then text = color.hex..text..FONT_COLOR_CODE_CLOSE end
    StaticPopup_Show("CONFIRM_LOOT_DISTRIBUTION", text, name, "LootWindow")
end
api("MasterLooterFrame_SelectLootRecipient", selectRecipient)
api("MasterLooterPlayerFrame_OnClick", function(b) selectRecipient(b.id, b.Name:GetText()) end)
api("MasterLooterPlayerButton_OnClick", function(b) MasterLooterFrame_SelectLootRecipient(b.id, b.Name:GetText()) end)
local function enter(b)
    b.Highlight:Show()
    if b.tooltip then
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(b.tooltip, HIGHLIGHT_FONT_COLOR.r, HIGHLIGHT_FONT_COLOR.g, HIGHLIGHT_FONT_COLOR.b)
    end
end
local function leave(b)
    b.Highlight:Hide()
    if era or GameTooltip:IsOwned(b) then GameTooltip_Hide() end
end
local function down(b) b.Name:SetPoint("LEFT", 11, -1) end
local function up(b) b.Name:SetPoint("LEFT", 10, 0) end
api("MasterLooterPlayerButton_OnEnter", enter)
api("MasterLooterPlayerButton_OnLeave", leave)
api("MasterLooterPlayerButton_OnMouseDown", down)
api("MasterLooterPlayerButton_OnMouseUp", up)
local function wire(b)
    b.Highlight:Hide()
    b:SetScript("OnClick", era and MasterLooterPlayerFrame_OnClick or MasterLooterPlayerButton_OnClick)
    b:SetScript("OnEnter", era and enter or MasterLooterPlayerButton_OnEnter)
    b:SetScript("OnLeave", era and leave or MasterLooterPlayerButton_OnLeave)
    b:SetScript("OnMouseDown", era and down or MasterLooterPlayerButton_OnMouseDown)
    b:SetScript("OnMouseUp", era and up or MasterLooterPlayerButton_OnMouseUp)
end

-- Older loot fixtures put the class token in the second return. Source
-- closures assume the third return and retain a private table of buttons.
-- Keep Show, UpdatePlayers and OnHide together on one compatible roster.
local shown = {}
local function hideOld()
    for button in pairs(shown) do button:Hide() end
    wipe(shown)
end
api("MasterLooterFrame_OnHide", function(self)
    hideOld()
    if not era and InputUtil.IsGamepadUIEnabled() then
        GamepadMode.FrameControlsManager:FrameHidden(self)
        if loot.contextMenu and loot.contextMenu:IsShown() then GamepadMode.FrameControlsManager:UnsuspendFrame() end
    end
end, true)
api("MasterLooterFrame_UpdatePlayers", function()
    local players = {}
    for i = 1, MAX_RAID_MEMBERS do
        local name, class, token = GetMasterLootCandidate(loot.selectedSlot, i)
        if name then players[#players+1] = {id=i, name=name, class=class, token=token} end
    end
    table.sort(players, function(a,b)
        if a.class == b.class then return a.name < b.name end
        return a.class < b.class
    end)
    local columns = math.max(2, math.ceil(#players/10))
    local rows, current = math.ceil(#players/columns), {}
    for i, player in ipairs(players) do
        -- Balance the rows but keep a ten-button stride in the XML child keys.
        local row = (i-1)%rows+1
        local index = math.floor((i-1)/rows)*10 + row
        local button = master["player"..index]
        if not button then
            button = CreateFrame("Button", nil, master, "MasterLooterPlayerTemplate")
            master["player"..index] = button
            wire(button)
            if row == 1 then button:SetPoint("LEFT",master["player"..(index-10)],"RIGHT",4,0)
            else button:SetPoint("TOP",master["player"..(index-1)],"BOTTOM",0,0) end
            if row%2 == 0 then button.Bg:SetColorTexture(0,0,0,0) end
        end
        button.id = player.id
        button.Name:SetText(player.name)
        local color = RAID_CLASS_COLORS[player.token] or RAID_CLASS_COLORS[player.class]
        button.Name:SetTextColor(color.r, color.g, color.b)
        button:Show()
        button.tooltip = button.Name:IsTruncated() and player.name or nil
        shown[button], current[button] = nil, true
    end
    master:SetWidth(columns*102+12)
    master:SetHeight(rows*23+63)
    hideOld()
    shown = current
end, true)
api("MasterLooterFrame_Show", function(selected)
    local item = master.Item
    item.ItemName:SetText(loot.selectedItemName)
    item.Icon:SetTexture(loot.selectedTexture)
    local color = quality()
    if color then
        if not era then item.IconBorder:SetVertexColor(color.r,color.g,color.b) end
        item.ItemName:SetVertexColor(color.r,color.g,color.b)
    end
    master:Show()
    MasterLooterFrame_UpdatePlayers()
    master:ClearAllPoints()
    if era then master:SetPoint("TOPLEFT", selected, "BOTTOMLEFT", 0, 0)
    elseif InputUtil.IsGamepadUIEnabled() then
        local menu = loot.contextMenu
        master:SetPoint("TOPLEFT", menu and menu:IsShown() and menu or loot.selectedLootFrame, "TOPRIGHT")
        GamepadMode.FrameControlsManager:SuspendFrame()
        GamepadMode.FrameControlsManager:FrameShown(master, false)
    else master:SetPoint("TOPLEFT", loot.selectedLootFrame, 0, 0) end
end, true)
master:Hide()
loot:Hide()
if master.player1 then wire(master.player1) end

if era then
    local function dismiss()
        StaticPopup_Hide("CONFIRM_LOOT_DISTRIBUTION")
        master:Hide()
    end
    api("LootButton_OnClick", function(b)
        dismiss()
        local name = b:GetName()
        loot.selectedLootButton, loot.selectedSlot, loot.selectedQuality = name, b.slot, b.quality
        loot.selectedItemName = _G[name.."Text"]:GetText()
        loot.selectedTexture = _G[name.."IconTexture"]:GetTexture()
        LootSlot(b.slot)
    end)
    api("LootFrame_OnHide", function(self)
        CloseLoot()
        dismiss()
        if self.AutoLootTable then
            self:SetScript("OnUpdate",nil)
            self.timeSinceUpdate, self.AutoLootTable = nil, nil
        end
    end)
    loot:SetScript("OnHide", LootFrame_OnHide)
    for i=1,LOOTFRAME_NUMBUTTONS do
        local button = _G["LootButton"..i]
        if button then button:SetScript("OnClick", LootButton_OnClick) end
    end
    loot:RegisterEvent("OPEN_MASTER_LOOT_LIST")
    loot:RegisterEvent("UPDATE_MASTER_LOOT_LIST")
    loot:HookScript("OnEvent", function(_, event)
        if event == "OPEN_MASTER_LOOT_LIST" then MasterLooterFrame_Show(loot.selectedLootButton)
        elseif event == "UPDATE_MASTER_LOOT_LIST" then MasterLooterFrame_UpdatePlayers() end
    end)
    api("LootHistoryDropdown_GiveMasterLoot", function()
        C_LootHistory.GiveMasterLoot(LootHistoryDropdown.itemIdx, LootHistoryDropdown.playerIdx)
    end)
else
    -- The configured UI closure subscribes to a private EventRegistry.
    -- Register on the public registry used by simulated LootFrame events.
    api("MasterLooterFrame_OnLoad", function(self)
        self.TitleContainer.TitleText:SetText(ASSIGN_LOOT)
        self:SetScript("OnEvent", function(_, event)
            if event == "UPDATE_MASTER_LOOT_LIST" then MasterLooterFrame_UpdatePlayers() end
        end)
        local function close() master:Hide() end
        EventRegistry:RegisterCallback("LootFrame.Hide", close, self)
        EventRegistry:RegisterCallback("LootFrame.ItemLooted", close, self)
        InputUtil.RegisterForInterfaceTransitions(self)
        InputUtil.RegisterGamepadInit(self, function() self.HighlightFrame:Show(); self.CloseButton:Hide() end)
        InputUtil.RegisterGamepadUninit(self, function() self.HighlightFrame:Hide(); self.CloseButton:Show() end)
    end, true)
    master.HighlightFrame:Hide()
    MasterLooterFrame_OnLoad(master)
end
