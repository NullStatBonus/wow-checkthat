-- Blizzard_WorldMap/Blizzard_WorldMap.lua and Vanilla, Camelot overrides.
local st, installed, era = ...

local function bind(key, fn, name)
    name = name or "WorldMapMixin"
    local mixin = rawget(_G, name)
    local path = name .. "." .. key
    if mixin and st.generated[path] and mixin[key] == st.generated[path] then
        mixin[key] = fn
        st.generated[path], st.installedFrom[path] = nil, "fake_worldmapcontrols.lua"
        installed[#installed + 1] = path
    end
end

-- WM_InvasionDataProvider (Era) and WM_EventOverlayDataProvider (Forever).
local function provider(name, methods)
    for key, fn in pairs(methods) do bind(key, fn, name) end
end
local overlay = {}
if era then
    function overlay:OnAdded(map)
        MapCanvasDataProviderMixin.OnAdded(self, map)
        self.InvasionOverlay = self.InvasionOverlay or CreateFrame("Frame", nil, nil, "WorldMapInvasionOverlayTemplate")
        self.InvasionOverlay:SetParent(map:GetCanvas())
        self.InvasionOverlay:SetAllPoints(map)
    end
    function overlay:OnRemoved(map)
        MapCanvasDataProviderMixin.OnRemoved(self, map)
        self.InvasionOverlay:SetParent(nil)
    end
    function overlay:ShowOverlay() self.InvasionOverlay:Show() end
    function overlay:HideOverlay() self.InvasionOverlay:Hide() end
    function overlay:RemoveAllData() self:HideOverlay() end
    function overlay:RefreshAllData()
        local id = self:GetMap():GetMapID()
        local info = C_Map.GetMapInfo(id)
        if info and info.mapType ~= Enum.UIMapType.Continent and C_InvasionInfo.GetInvasionForUiMapID(id) ~= nil then
            self:ShowOverlay()
        else
            self:HideOverlay()
        end
    end
    provider("WorldMap_InvasionDataProviderMixin", overlay)
else
    local invasion, threat = "WorldMapInvasionOverlayPinTemplate", "WorldMapThreatOverlayPinTemplate"
    function overlay:RemoveAllData()
        self:GetMap():RemoveAllPinsByTemplate(invasion)
        self:GetMap():RemoveAllPinsByTemplate(threat)
    end
    function overlay:RefreshAllData()
        self:RemoveAllData()
        local id = self:GetMap():GetMapID()
        local info = C_Map.GetMapInfo(id)
        if info and info.mapType == Enum.UIMapType.Zone and not self:CheckShowInvasionOverlay(id) then
            self:CheckShowThreatOverlay(id)
        end
    end
    function overlay:CheckShowInvasionOverlay(id)
        if not C_InvasionInfo.GetInvasionForUiMapID(id) then return false end
        self:GetMap():AcquirePin(invasion):SetPosition(.5, .5)
        return true
    end
    function overlay:CheckShowThreatOverlay(id)
        for _, mapID in ipairs(C_QuestLog.GetActiveThreatMaps() or {}) do
            if id == mapID then
                self:GetMap():AcquirePin(threat):SetPosition(.5, .5)
                return true
            end
        end
        return false
    end
    provider("WorldMap_EventOverlayDataProviderMixin", overlay)
    local function size(pin)
        local map = pin:GetMap()
        pin:SetSize(map:DenormalizeHorizontalSize(1), map:DenormalizeVerticalSize(1))
    end
    provider("WorldMap_EventOverlayPinMixin", {
        OnLoad = function(pin)
            pin:SetIgnoreGlobalPinScale(true)
            pin:UseFrameLevelType("PIN_FRAME_LEVEL_EVENT_OVERLAY")
        end,
        OnAcquired = size, OnCanvasSizeChanged = size,
    })
end

-- WorldQuestDataProvider methods inherited by WM_WorldQuestDataProvider.
local quest = {}
local tracking = era and "SUPER_TRACKED_QUEST_CHANGED" or "SUPER_TRACKING_CHANGED"
function quest:OnEvent(event)
    if event == tracking or event == "QUEST_LOG_UPDATE" then self:RefreshAllData() end
end
function quest:OnShow()
    assert(self.ticker == nil)
    self.ticker = C_Timer.NewTicker(.5, function() self:RefreshAllData() end)
    self:RegisterEvent("QUEST_LOG_UPDATE")
    if not era then EventRegistry:RegisterCallback("Supertracking.OnChanged", self.OnSuperTrackingChanged, self) end
end
function quest:OnHide()
    self.ticker:Cancel()
    self.ticker = nil
    self:UnregisterEvent("QUEST_LOG_UPDATE")
    if not era then EventRegistry:UnregisterCallback("Supertracking.OnChanged", self) end
end
function quest:RemoveAllData()
    wipe(self.activePins)
    self:GetMap():RemoveAllPinsByTemplate(self:GetPinTemplate())
end
function quest:PingQuestID(id)
    if not era then
        self:PingPin("questID", id, "PIN_FRAME_LEVEL_QUEST_PING")
        return
    end
    if self.pingPin then
        self.pingPin:Stop()
    else
        self.pingPin = self:GetMap():AcquirePin("WorldQuestPingPinTemplate")
        self.pingPin.dataProvider = self
    end
    self.pingPin:Play(id)
end
function quest:DoesWorldQuestInfoPassFilters(info)
    return WorldMap_DoesWorldQuestInfoPassFilters(info, not self:IsMatchingWorldMapFilters())
end
function quest:ShouldMapShowQuest(id, info)
    local map = C_Map.GetMapInfo(id)
    if info.childDepth and map.mapType == Enum.UIMapType.Zone then return true end
    return info.questID == C_SuperTrack.GetSuperTrackedQuestID() and map.mapType == Enum.UIMapType.Continent
end
function quest:ShouldShowQuest(info)
    if era then return not self.focusedQuestID and not self:IsQuestSuppressed(info.questID) end
    if self:IsQuestSuppressed(info.questID) then return false end
    if self.focusedQuestID then
        return C_QuestLog.IsQuestCalling(self.focusedQuestID) and self:ShouldSupertrackHighlightInfo(info.questID)
    end
    return true
end
provider("WorldQuestDataProviderMixin", quest)
function quest:GetPinTemplate() return "WorldMap_WorldQuestPinTemplate" end
function quest:ShouldShowQuest(info)
    if not WorldQuestDataProviderMixin.ShouldShowQuest(self, info) then return false end
    return self:GetMap():GetMapID() == info.mapID
end
function quest:OnCanvasSizeChanged()
    local map = self:GetMap()
    local ratio = map:DenormalizeHorizontalSize(1) / map:DenormalizeVerticalSize(1)
    local size = self.poiQuantizer.size
    self.poiQuantizer:Resize(math.ceil(size * ratio), size)
end
provider("WorldMap_WorldQuestDataProviderMixin", quest)

if not rawget(_G, "WorldMapMixin") then return end
bind("SetupMinimizeMaximizeButton", function(self)
    local buttons
    if era then
        self.minimizedWidth, self.minimizedHeight = 610, 438
        self.maximizedWidth, self.maximizedHeight = 1024, 768
        buttons = self.MaximizeMinimizeFrame
    else
        self.minimizedWidth, self.minimizedHeight, self.questLogWidth = 702, 534, 333
        buttons = self.BorderFrame.MaximizeMinimizeFrame
    end
    buttons:SetOnMaximizedCallback(function() self:HandleUserActionMaximizeSelf() end)
    buttons:SetOnMinimizedCallback(function() self:HandleUserActionMinimizeSelf() end)
    if not era and C_GameRules.IsGameRuleActive(Enum.GameRule.MaximizeWorldMapDisabled) then buttons:Hide() end
end)
bind("IsMaximized", function(self)
    if era then return self.isMaximized end
    return self.isMaximized == true
end)
local function resize(self, full)
    self.isMaximized = full
    if era then
        UpdateUIPanelPositions(self)
    else
        EventRegistry:TriggerEvent(full and "WorldMapMaximized" or "WorldMapMinimized")
        if not full then
            self:SetSize(self.minimizedWidth, self.minimizedHeight)
            SetUIPanelAttribute(self, "bottomClampOverride", nil)
            UpdateUIPanelPositions(self)
        end
        self.BorderFrame:SetBorder(full and "ButtonFrameTemplateNoPortraitMinimizable" or "PortraitFrameTemplateMinimizable")
        self.BorderFrame:SetPortraitShown(not full)
        self:SetTutorialButtonShown(not full)
        self.NavBar:SetPoint("TOPLEFT", self.TitleCanvasSpacerFrame, "TOPLEFT", full and 8 or 64, -25)
        if full then self:UpdateMaximizedSize() end
    end
    self:SynchronizeDisplayState()
    self:OnFrameSizeChanged()
end
bind("Maximize", function(self) resize(self, true) end)
bind("Minimize", function(self) resize(self, false) end)
bind("OnEvent", function(self, event, ...)
    MapCanvasMixin.OnEvent(self, event, ...)
    if event == "VARIABLES_LOADED" then
        if era then WorldMapZoneMinimapDropdown:GenerateMenu() else self.needUpdateDisplayState = true end
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        if era then
            UpdateUIPanelPositions(self)
            self:SynchronizeDisplayState()
        elseif self:IsMaximized() then self:UpdateMaximizedSize() end
    elseif not era and event == "PLAYER_ENTERING_WORLD" then
        C_WowLabsDataManager.QuerySelectedWoWLabsArea()
        C_WowLabsDataManager.QueryWoWLabsAreaInfo()
    elseif not era and event == "WORLD_MAP_OPEN" then
        OpenWorldMap((...))
    end
end)
bind("OnMapChanged", function(self)
    MapCanvasMixin.OnMapChanged(self)
    if not era then
        self:RefreshOverlayFrames()
        self:RefreshQuestLog()
        if InputUtil.IsGamepadUIEnabled() then self.worldMapFooter:Refresh() end
    end
    if C_MapInternal then C_MapInternal.SetDebugMap(self:GetMapID()) end
    if era then
        self.continentInfo = self:GetCurrentMapContinent()
        if self.continentInfo then WorldMapZoomOutButton:Enable() else WorldMapZoomOutButton:Disable() end
        WorldMapContinentDropdown:GenerateMenu()
        WorldMapZoneDropdown:GenerateMenu()
        WorldMapFrame_SetMapName()
    end
end)

if era then
    bind("HandleUserActionToggleSelf", function(self)
        if self:IsShown() then
            if self:IsMaximized() and GetCVarBool("miniWorldMap") then
                ShowUIPanel(self)
                self:Minimize()
            else HideUIPanel(self) end
        else
            ShowUIPanel(self)
            if GetCVarBool("miniWorldMap") then self:Minimize() else self:Maximize() end
        end
        if OpacityFrame:IsShown() then OpacityFrame:Hide() end
    end)
    bind("HandleUserActionMaximizeSelf", function(self)
        SetCVar("miniWorldMap", 0)
        if not self:IsMaximized() then ShowUIPanel(self); self:Maximize() end
    end)
    bind("HandleUserActionMinimizeSelf", function(self)
        SetCVar("miniWorldMap", 1)
        if self:IsMaximized() then HideUIPanel(self); ShowUIPanel(self); self:Minimize() end
    end)
    bind("GetCurrentMapContinent", function(self)
        local id = self:GetMapID()
        local info = id and C_Map.GetMapInfo(id)
        if not info or info.mapType <= Enum.UIMapType.World then return nil end
        if info.mapType == Enum.UIMapType.Continent then return info end
        return (MapUtil.GetMapParentInfo(id, Enum.UIMapType.Continent))
    end)
    bind("OnShow", function(self)
        self:SetMapID(MapUtil.GetDisplayableMapForPlayer())
        MapCanvasMixin.OnShow(self)
        self:ResetZoom()
        PlaySound(SOUNDKIT.IG_QUEST_LOG_OPEN)
        local mini = GetCVarBool("miniWorldMap")
        if mini ~= self:IsMaximized() then
            if mini then self.MaximizeMinimizeFrame:Minimize() else self.MaximizeMinimizeFrame:Maximize() end
        end
    end)
    bind("OnHide", function(self)
        MapCanvasMixin.OnHide(self)
        PlaySound(SOUNDKIT.IG_QUEST_LOG_CLOSE)
    end)
    return
end

bind("IsMinimized", function(self) return self.isMaximized == false end)
bind("UpdateMaximizedSize", function(self)
    assert(self:IsMaximized())
    local width, height = self:GetParent():GetSize()
    local ideal = (height - 67) * self.minimizedWidth / (self.minimizedHeight - 67)
    local w = math.min(width - 30, ideal)
    local h = (height - 67) * (w / ideal) + 67
    self:SetSize(math.floor(w), math.floor(h))
    SetUIPanelAttribute(self, "bottomClampOverride", (height - h) / 2)
    UpdateUIPanelPositions(self)
    self:OnFrameSizeChanged()
end)
bind("UpdateSpacerFrameAnchoring", function(self)
    local width = self.QuestLog and self.QuestLog:IsShown() and self.questLogWidth or 0
    self.TitleCanvasSpacerFrame:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", -3 - width, -67)
    self:OnFrameSizeChanged()
end)
bind("SynchronizeDisplayState", function(self)
    if self:IsMaximized() then
        self.BorderFrame:SetTitle(WORLD_MAP)
        GameTooltip:Hide()
        self.BlackoutFrame:Show()
        MaximizeUIPanel(self)
    else
        self.BorderFrame:SetTitle(MAP_AND_QUEST_LOG)
        self.BlackoutFrame:Hide()
        RestoreUIPanelArea(self)
    end
    if InputUtil.IsGamepadUIEnabled() then
        self:UpdateStateChangeIndicators()
        self.ScrollContainer:RefreshGamepadScrollSpeed()
    end
end)
bind("SetupTitle", function(self)
    self.BorderFrame:SetTitle(MAP_AND_QUEST_LOG)
    self.BorderFrame.Bg:SetParent(self)
    self.BorderFrame.TopTileStreaks:Hide()
    self.BorderFrame:SetPortraitToAsset([[Interface\QuestFrame\UI-QuestLog-BookIcon]])
end)
local function tutorialEnabled()
    return not C_GameRules.IsGameRuleActive(Enum.GameRule.WorldMapHelpPlateDisabled)
end
bind("SetTutorialButtonShown", function(self, shown)
    if tutorialEnabled() and not InputUtil.IsGamepadUIEnabled() then self.BorderFrame.Tutorial:SetShown(shown) end
end)
bind("CheckAndShowTutorialTooltip", function(self)
    if tutorialEnabled() then self.BorderFrame.Tutorial:CheckAndShowTooltip() end
end)
bind("CheckAndHideTutorialHelpInfo", function(self)
    if tutorialEnabled() then self.BorderFrame.Tutorial:CheckAndHideHelpInfo() end
end)
bind("AddOverlayFrame", function(self, template, kind, point, relative, ...)
    local frame = CreateFrame(kind, nil, self, template)
    if point then frame:SetPoint(point, relative, ...) end
    frame.relativeFrame = relative or self
    self.overlayFrames = self.overlayFrames or {}
    table.insert(self.overlayFrames, frame)
    return frame
end)
bind("RefreshOverlayFrames", function(self)
    if not self.overlayFrames then return end
    for _, frame in ipairs(self.overlayFrames) do frame:Refresh() end
    for _, frame in ipairs(self.overlayFrames) do if frame.PostRefresh then frame:PostRefresh() end end
end)
bind("SetOverlayFrameLocation", function(self, frame, location)
    frame:ClearAllPoints()
    local loc = Enum.MapOverlayDisplayLocation
    if location == loc.BottomLeft then frame:SetPoint("BOTTOMLEFT", frame.relativeFrame, 15, 15)
    elseif location == loc.TopLeft then frame:SetPoint("TOPLEFT", frame.relativeFrame, 15, -15)
    elseif location == loc.BottomRight then frame:SetPoint("BOTTOMRIGHT", frame.relativeFrame, -18, 15)
    elseif location == loc.TopRight then frame:SetPoint("TOPRIGHT", frame.relativeFrame, -15, -15) end
end)
bind("AdjustOverlayFrames", function(self)
    local options, pin = self.WorldMapTrackingOptionsButton, self.WorldMapTrackingPinButton
    if options then
        options:ClearAllPoints()
        options:SetPoint("LEFT", self.NavBar, "RIGHT", 10, -2)
    end
    if pin then
        pin:ClearAllPoints()
        pin:SetPoint("TOPLEFT", self:GetCanvasContainer(), "TOPLEFT", 3, 0)
    end
end)

for _, event in ipairs({"SetFocusedQuestID", "SetHighlightedQuestID", "ClearFocusedQuestID", "ClearHighlightedQuestID"}) do
    bind(event, function(self, ...)
        if event:sub(1,3) == "Set" then self:TriggerEvent(event, (...)) else self:TriggerEvent(event) end
    end)
end
bind("GamepadPanSpeed", function(self, x, y)
    self.ScrollContainer:SetGamepadPanMagnitude(math.min(math.sqrt(x*x + y*y), 1))
end)
bind("GetZoomVelocityFromMagnitude", function(self, magnitude) return magnitude ^ 1.8 end)
bind("GamepadZoom", function(self, x, y)
    local velocity = self:GetZoomVelocityFromMagnitude(math.abs(y))
    self.ScrollContainer:SetGamepadZoom(y >= 0 and velocity or -velocity)
end)
bind("GamepadMapClick", function(self)
    self:ClickHoveredPins()
    self:NavigateToGamepadCursor()
end)

bind("AttachQuestLog", function(self)
    QuestMapFrame:SetParent(self)
    QuestMapFrame:SetFrameStrata("HIGH")
    QuestMapFrame:ClearAllPoints()
    QuestMapFrame:SetPoint("TOPRIGHT", -3, -25)
    QuestMapFrame:SetPoint("BOTTOMRIGHT", -3, 3)
    QuestMapFrame:Hide()
    self.QuestLog = QuestMapFrame
end)
bind("ShowQuests", function(self)
    if self.SidePanelToggle and not self.QuestLog:IsShown() then self.SidePanelToggle:OnClick() end
end)
bind("HideQuests", function(self)
    if self.SidePanelToggle and self.QuestLog:IsShown() then self.SidePanelToggle:OnClick() end
end)
bind("IsQuestLogEmpty", function() return C_QuestLog.GetNumQuestLogEntries() == 0 end)
bind("IsQuestFocused", function(self) return self.currentFocus == "Quest" end)
bind("IsQuestDetailsFocused", function(self) return self.currentFocus == "Details" end)
bind("IsMapFocused", function(self) return self.currentFocus == "Map" end)
bind("ShouldCombineMapAndQuestMenu", function() return InputUtil.IsGamepadUIEnabled() end)
bind("IsCanvasGamepadFocus", function(self)
    if not InputUtil.IsGamepadUIEnabled() then return false end
    return self:IsMapFocused()
end)
bind("IsCanvasMouseFocus", function(self)
    local mouse = MapCanvasMixin.IsCanvasMouseFocus(self)
    return mouse or (InputUtil.IsGamepadUIEnabled() and self:IsMapFocused() or false)
end)
bind("FocusQuestLog", function(self)
    if QuestMapFrame.DetailsFrame:IsShown() then self:FocusDetails() else self:FocusQuests() end
end)
bind("FocusQuestLogFromMap", function(self)
    if not self:IsMaximized() and not self:IsQuestLogEmpty() then self:FocusQuestLog() end
end)
bind("OnOpenQuestDetails", function(self)
    if InputUtil.IsGamepadUIEnabled() then self:FocusDetails() end
end)
bind("SelectQuestButton", function()
    if InputUtil.IsGamepadUIEnabled() then SmartNavigation:SelectFirstButton() end
end)
bind("CloseQuestDetails", function(self)
    if not InputUtil.IsGamepadUIEnabled() then return end
    QuestMapFrame.QuestsFrame.DetailsFrame.BackFrame.BackButton:Click()
    SmartNavigation:RefreshButtonGroups()
    self:SelectQuestButton()
end)
bind("OnCloseQuestDetails", function(self)
    if InputUtil.IsGamepadUIEnabled() and self:IsShown() and self.currentFocus == "Details" then
        self:FocusQuests()
        self:SelectQuestButton()
    end
end)
bind("GamepadBack", function(self)
    if self:IsMaximized() then self:Minimize()
    elseif QuestMapFrame.DetailsFrame:IsShown() then self:CloseQuestDetails()
    else SmartNavigation:AttemptClose() end
end)
bind("ToggleFullMap", function(self)
    local buttons = self.BorderFrame.MaximizeMinimizeFrame
    if self:IsMaximized() then buttons:Minimize() else buttons:Maximize() end
    if InputUtil.IsGamepadUIEnabled() then
        GamepadMode.FrameControlsManager:ToggleFrameControls(not self:IsMaximized())
        self:UpdateStateChangeIndicators()
    end
end)
bind("GetActiveFooter", function(self)
    if self.currentFocus == "Quest" then return self.questLogFooter end
    if self.currentFocus == "Details" then return self.questDetailsFooter end
    if self.currentFocus == "Map" then return self.worldMapFooter end
    return nil
end)
bind("OnQuestLogUpdate", function(self)
    local footer = InputUtil.IsGamepadUIEnabled() and self:GetActiveFooter()
    if footer then footer:Refresh() end
end)
bind("OnButtonSelected", function(self, button) self.QuestLog:OnButtonSelected(button) end)
bind("IsTrackFocusContextActionValid", function() return not not SmartNavigation:GetCurrentButton().questID end)
local function selectedQuest(self)
    if self.currentFocus ~= "Quest" then return QuestMapFrame.DetailsFrame.questID end
    local button = SmartNavigation:GetCurrentButton()
    if button then return button.questID end
end
bind("TrackSelectedQuest", function(self)
    local id = selectedQuest(self)
    if id then QuestMapQuestOptions_TrackQuest(id) end
end)
bind("FocusSelectedQuest", function(self)
    local id = selectedQuest(self)
    if id == C_SuperTrack.GetSuperTrackedQuestID() then C_SuperTrack.ClearAllSuperTracked()
    elseif id ~= nil then C_SuperTrack.SetSuperTrackedQuestID(id) end
end)
bind("SelectArea", function()
    local button = SmartNavigation:GetCurrentButton()
    if button then button:Click() end
end)
bind("SelectFilters", function()
    local button = SmartNavigation:GetCurrentButton()
    if button and button.OpenMenu then button:OpenMenu() end
end)
bind("ResetMapFilters", function()
    local button = SmartNavigation:GetCurrentButton()
    if button and button.ResetButton then button.ResetButton:Click() end
end)
bind("FocusSearchBox", function(self)
    local box = QuestScrollFrame.SearchBox
    if box:HasFocus() then
        box:ClearFocus()
        self:SelectQuestButton()
    else
        SmartNavigation:SelectButton(box)
        box:SetFocus()
    end
end)
bind("QuestLogHandleBack", function(self)
    if QuestScrollFrame.SearchBox:HasFocus() then
        QuestScrollFrameClearButton:Click()
        self:SelectQuestButton()
    else WorldMapFrameCloseButton:Click() end
end)
bind("TryOpenFilter", function(self)
    local filter
    if self.currentFocus == "Map" then filter = self.WorldMapTrackingOptionsButton
    elseif self.currentFocus == "Quest" then filter = QuestScrollFrame.SettingsDropdown end
    if filter and not filter:IsMenuOpen() then
        filter:MouseDown()
        filter:MouseUp()
        return true
    end
end)
bind("HandleMainMenu", function(self)
    if self:TryOpenFilter() then return end
    if self:IsMaximized() then self:ToggleFullMap() end
    RunBinding("OPENRADIAL")
end)
bind("HandleUnfocus", function(self)
    if self:IsMaximized() then self:ToggleFullMap() end
    RunBinding("TOGGLEUIFOCUS")
end)

bind("UpdateNavBarGamepadIconAnchors", function(self)
    local bar = self.NavBar
    local count = NavBar_GetNumButtons(bar)
    if count == 0 then return end
    bar.GamepadPreviousAreaIcon:ClearAllPoints()
    bar.GamepadPreviousAreaIcon:SetPoint("RIGHT", NavBar_GetButton(bar, 1), "LEFT", 0, -9)
    bar.GamepadNextAreaIcon:ClearAllPoints()
    bar.GamepadNextAreaIcon:SetPoint("LEFT", NavBar_GetButton(bar, count), "RIGHT", 15, -9)
end)
bind("UpdateNavBarGamepadIconState", function(self)
    local bar, index = self.NavBar, self.currentNavBarIndex
    bar.GamepadPreviousAreaIcon:Show()
    bar.GamepadNextAreaIcon:Show()
    bar.GamepadPreviousAreaIcon:SetEnabled(index > 2)
    bar.GamepadNextAreaIcon:SetEnabled(index < NavBar_GetNumButtons(bar))
end)
bind("OpenAreaDropdownList", function(self, index)
    local button = NavBar_GetButton(self.NavBar, index)
    local arrow = button and button.MenuArrowButton
    if not arrow or not arrow.OpenMenu then return end
    if not button.gamepadCloseCallbackRegistered then
        arrow:RegisterCallback(arrow.Event.OnMenuClose, self.OnAreaDropdownClosed, self)
        button.gamepadCloseCallbackRegistered = true
    end
    arrow:OpenMenu()
    self.currentNavBarIndex = index
    GamepadMode.ActivateBindingGroup(self.navBarBindings)
    self:UpdateNavBarGamepadIconState()
end)
bind("OpenCurrentAreaDropdownList", function(self)
    self:UpdateNavBarGamepadIconAnchors()
    self:OpenAreaDropdownList(NavBar_GetNumButtons(self.NavBar))
end)
bind("OpenPreviousDropdownList", function(self)
    local index = self.currentNavBarIndex
    if index and index > 1 then self:OpenAreaDropdownList(index - 1) end
end)
bind("OpenNextDropdownList", function(self)
    local index = self.currentNavBarIndex
    if index and index < NavBar_GetNumButtons(self.NavBar) then self:OpenAreaDropdownList(index + 1) end
end)
bind("OnAreaDropdownClosed", function(self)
    self.currentNavBarIndex = nil
    GamepadMode.DeactivateBindingGroup(self.navBarBindings)
    self.NavBar.GamepadPreviousAreaIcon:Hide()
    self.NavBar.GamepadNextAreaIcon:Hide()
end)
bind("IsCurrentAreaDropdownContextValid", function(self)
    local button = NavBar_GetButton(self.NavBar, NavBar_GetNumButtons(self.NavBar))
    return button and button.MenuArrowButton
end)
