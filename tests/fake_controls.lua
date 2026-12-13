-- SharedXMLBase/ButtonStateBehavior, Blizzard_Flyout, Settings_Shared and MenuTemplates.
local st, installed, era = ...
local function hook() end
local function put(name, t, key, fn, replace)
    local path = name and name.."."..key or key
    if fn == hook then
        st.clientHooks = st.clientHooks or {}
        st.clientHooks[path] = true
    end
    if st.generated[path] and rawget(t, key) == st.generated[path] then
        installed[#installed+1] = path
    elseif not (replace and st.installedFrom[path] == "blizzard-ui") then return end
    t[key] = fn
    st.generated[path], st.installedFrom[path] = nil, "fake_controls.lua"
end
local function inherit(methods, names, overrides)
    local skip = {}
    for k in (overrides or ""):gmatch("%w+") do skip[k] = true end
    for name in names:gmatch("%w+") do
        local t = rawget(_G, name)
        if t then
            for k, fn in pairs(methods) do
                if not skip[k] then put(name, t, k, fn) end
            end
        end
    end
end

-- The shared base methods are empty in both UI trees. Only exact copies in
-- the generated hook manifest inherit this status, never a child override.
inherit({OnClick=hook}, "UnitPopupButtonBaseMixin")
inherit({InitDefaultDrag=hook}, "ScrollBoxViewMixin")
inherit({AddTooltipTitle=hook, AddTooltipDescription=hook, AddTooltipCost=hook}, "TalentButtonSelectMixin")
if not era then
    inherit({Init=hook, Populate=hook}, "TableBuilderElementMixin")
    inherit({OnLineEnter=hook, OnLineLeave=hook}, "TableBuilderCellMixin TableBuilderRowMixin")
end

local b = {OnButtonStateChanged=hook}
function b:OnLoad() self:OnButtonStateChanged() end
if not era then function b:OnShow() self.down, self.over = nil, nil end end
function b:SetDisplacedRegions(x, y, ...)
    self.displaceX, self.displaceY, self.displacedRegions = x, y, {...}
end
function b:DesaturateIfDisabled() self.desaturateIfDisabled = true end
function b:IsDown() return self.down end
function b:IsOver() return self.over end
function b:IsDownOver() return self.down and self.over end
local function change(field, state)
    return function(self)
        if not self:IsEnabled() then return false end
        self[field] = state
        if field == "down" and self.displacedRegions then
            local sign = state and 1 or -1
            for _, region in ipairs(self.displacedRegions) do
                region:AdjustPointsOffset(sign*self.displaceX, sign*self.displaceY)
            end
        end
        self:OnButtonStateChanged()
        return true
    end
end
b.OnEnter, b.OnLeave = change("over", true), change("over", nil)
b.OnMouseDown, b.OnMouseUp = change("down", true), change("down", nil)
function b:OnDisable()
    local reset = era or self.down
    self.down, self.over = nil, nil
    if reset and self.displacedRegions then
        for _, region in ipairs(self.displacedRegions) do region:ClearPointsOffset() end
    end
    if self.desaturateIfDisabled then self:DesaturateHierarchy(1) end
    self:OnButtonStateChanged()
end
function b:OnEnable()
    self:OnButtonStateChanged()
    if self.desaturateIfDisabled then self:DesaturateHierarchy(0) end
end
inherit(b, "ButtonStateBehaviorMixin")

local d = {}
function d:InitDefaultTooltipScriptHandlers()
    self:SetScript("OnEnter", self.OnEnter)
    self:SetScript("OnLeave", self.OnLeave)
end
function d:OnLoad()
    self:SetDefaultTooltipAnchors()
    self:InitDefaultTooltipScriptHandlers()
end
function d:SetCustomTooltipAnchoring(parent, point, x, y)
    self.tooltipAnchorParent, self.tooltipAnchoring, self.tooltipXOffset, self.tooltipYOffset = parent, point, x, y
end
function d:SetDefaultTooltipAnchors() d.SetCustomTooltipAnchoring(self, nil, "ANCHOR_RIGHT", -10, 0) end
function d:SetTooltipFunc(fn) self.tooltipFunc = fn end
function d:OnEnter()
    SettingsTooltip:SetOwner(self.tooltipAnchorParent or self, self.tooltipAnchoring, self.tooltipXOffset, self.tooltipYOffset)
    if self.tooltipFunc then self.tooltipFunc()
    elseif self.tooltipText then SettingsTooltip:SetText(self.tooltipText, nil, nil, nil, nil, true) end
    SettingsTooltip:Show()
    if self.HoverBackground then self.HoverBackground:Show() end
end
function d:OnLeave()
    SettingsTooltip:Hide()
    if self.HoverBackground then self.HoverBackground:Hide() end
end
if not era then
    function d:NarrationNavigationShouldSkipTooltips() return true end
    inherit({NarrationNavigationShouldSkipTooltips=d.NarrationNavigationShouldSkipTooltips}, "NarrationSkipTooltipsMixin")
end
inherit(d, "DefaultTooltipMixin")
-- Inherited method identities in the client trees, excluding each derived override.
inherit(b, "HelpTipCloseButtonMixin", "OnButtonStateChanged")
inherit(b, "MinimalScrollBarStepperScriptsMixin MinimalScrollBarThumbScriptsMixin SettingsCategoryListButtonMixin WowScrollBarThumbScriptsMixin WowStyle1ArrowDropdownMixin WowStyle2IconButtonMixin WowTrimScrollBarStepperMixin", "OnButtonStateChanged OnLoad")
if era then
    inherit(b, "WowStyle1FilterDropdownMixin", "OnButtonStateChanged OnDisable OnEnable OnLoad")
    inherit(b, "WowStyle1DropdownMixin WowStyle2DropdownMixin", "OnButtonStateChanged OnEnter OnLeave OnLoad")
    inherit(d, "SettingsColorSwatchMixin", "OnEnter OnLeave OnLoad")
    inherit(d, "KeyBindingButtonMixin SettingsCheckboxMixin SettingsListSectionHeaderMixin", "OnLoad")
else
    inherit(b, "PaperDollTertiaryButtonMixin", "OnButtonStateChanged")
    inherit(b, "WowStyle1FilterDropdownMixin", "OnButtonStateChanged OnDisable OnEnable OnLoad OnShow")
    inherit(b, "RaidFrameCountdownMixin RaidFrameHiddenModeToggleMixin RaidFrameReadyCheckMixin RaidFrameRolePollMixin RaidFrameSettingsMixin", "OnButtonStateChanged OnEnter OnLeave")
    inherit(b, "AddonCompartmentMixin MiniMapTrackingButtonMixin MinimapZoneTextButtonMixin RaidFrameEveryoneIsAssistMixin", "OnButtonStateChanged OnEnter OnLeave OnLoad")
    inherit(b, "ExternalEventURLMinimapButtonMixin GameTimeFrameMixin WowStyle1DropdownMixin WowStyle2DropdownMixin", "OnButtonStateChanged OnEnter OnLeave OnLoad OnShow")
    inherit(b, "RaidFrameEditModeMixin", "OnButtonStateChanged OnEnter OnLeave OnShow")
    inherit(b, "OribosScrollBarButtonScriptsMixin", "OnButtonStateChanged OnLoad")
    inherit(b, "SocialCardActionButtonMixin", "OnDisable OnEnable OnEnter OnLeave OnLoad OnMouseDown OnMouseUp")
    inherit(b, "FriendRequestsListSocialCardAcceptButtonMixin", "OnEnter OnLeave OnLoad OnMouseDown OnMouseUp")
    inherit(d, "SettingsColorSwatchMixin", "NarrationNavigationShouldSkipTooltips OnEnter OnLeave OnLoad")
    inherit(d, "KeyBindingButtonMixin SettingsCheckboxMixin SettingsListSectionHeaderMixin", "NarrationNavigationShouldSkipTooltips OnLoad")
end

local axes = {
    UP={"TOP", "BOTTOM", 0, 1, 0}, DOWN={"BOTTOM", "TOP", 0, -1, 180},
    LEFT={"LEFT", "RIGHT", -1, 0, 270}, RIGHT={"RIGHT", "LEFT", 1, 0, 90},
}
local event = "FlyoutPopupEvent.Hidden"
local fly = {}
function fly:OnLoad()
    ButtonStateBehaviorMixin.OnLoad(self)
    self.Arrow:SetSize(self.arrowMainAxisSize, self.arrowCrossAxisSize)
    self:UpdateArrowShown()
    self:UpdateArrowPosition()
    self:UpdateArrowRotation()
end
function fly:OnHide() self:ClosePopup() end
function fly:Flyout_OnClick() self:TogglePopup() end
for _, k in ipairs({"OnEnter","OnLeave","OnMouseDown","OnMouseUp"}) do
    fly[k] = function(self) ButtonStateBehaviorMixin[k](self) end
end
fly.OnDragStart = fly.OnMouseUp
function fly:SetPopup(popup)
    assert((not era and not popup) or (popup and popup.AttachToButton), "Popup should inherit from FlyoutPopupTemplate.")
    if self.popup == popup then return end
    self.popup = popup
    self:UpdateArrowShown()
end
function fly:ClearPopup()
    if self.popup then
        self:ClosePopup()
        self.popup = nil
        self:UpdateArrowShown()
    end
end
function fly:GetPopup() return self.popup end
function fly:HasPopup() return self.popup ~= nil end
function fly:GetPopupDirection() return self.popupDirection or "DOWN" end
function fly:SetPopupDirection(direction)
    if self.popupDirection == direction then return end
    self.popupDirection = direction
    self:UpdateArrowPosition()
    self:UpdateArrowRotation()
end
function fly:IsPopupOpen() return self.popup and self.popup:IsAttachedToButton(self) end
function fly:TogglePopup()
    if self:IsPopupOpen() then
        EventRegistry:UnregisterCallback(event, self)
        self.popup:DetatchFromButton()
    elseif self:HasPopup() then
        EventRegistry:RegisterCallback(event, function() self:OnPopupHidden() end, self)
        self.popup:AttachToButton(self)
    end
    self:OnPopupToggled()
end
function fly:ClosePopup() if self:IsPopupOpen() then self:TogglePopup() end end
function fly:OnPopupToggled()
    self:UpdateArrowRotation()
    self:UpdateArrowPosition()
    self:UpdateBorderShadow()
end
function fly:OnPopupHidden() self:ClosePopup() end
function fly:OnButtonStateChanged()
    self:UpdateArrowTexture()
    self:UpdateBorderShadow()
end
function fly:UpdateArrowShown() self.Arrow:SetShown(self:HasPopup()) end
function fly:UpdateArrowPosition()
    local axis = axes[self:GetPopupDirection()]
    local offset = self:IsPopupOpen() and self.openArrowOffset or self.closedArrowOffset
    self.Arrow:ClearAllPoints()
    if axis then self.Arrow:SetPoint(axis[1], self, axis[1], offset*axis[3], offset*axis[4]) end
end
function fly:GetArrowRotation()
    local axis = axes[self:GetPopupDirection()]
    return ((axis and axis[5] or 0) + (self:IsPopupOpen() and 180 or 0)) % 360
end
function fly:UpdateArrowRotation() SetClampedTextureRotation(self.Arrow, self:GetArrowRotation()) end
function fly:UpdateArrowTexture()
    self.Arrow:SetAtlas(self:IsDown() and self.arrowDownTexture or self:IsOver() and self.arrowOverTexture or self.arrowNormalTexture, false)
end
function fly:UpdateBorderShadow()
    self.BorderShadow:SetShown(not not (self:HasPopup() and (self:IsPopupOpen() or self:IsOver())))
end
inherit(fly, "FlyoutButtonMixin")
inherit(b, "FlyoutButtonMixin", "OnButtonStateChanged OnLoad OnEnter OnLeave OnMouseDown OnMouseUp")
local popup = {}
function popup:IsAttachedToButton(button) return self.flyoutButton == button end
function popup:AttachToButton(button)
    assert(not self.flyoutButton, "FlyoutPopup already has a button set.")
    self.flyoutButton = button
    self:SetParent(button)
    self:UpdatePosition()
    self:UpdateBackground()
    self:Show()
    for _, child in ipairs({self:GetChildren()}) do
        if child.SetPopup then child:SetPopup(self) end
    end
end
function popup:DetatchFromButton()
    assert(self.flyoutButton, "FlyoutPopup is not attached to a FlyoutButton.")
    self:Hide()
    self.flyoutButton = nil
end
function popup:Close() if self.flyoutButton then self.flyoutButton:ClosePopup() end end
function popup:GetDirection() return self.flyoutButton:GetPopupDirection() end
function popup:IsHorizontal() return self:GetDirection() == "LEFT" or self:GetDirection() == "RIGHT" end
function popup:GetCrossAxisSize() return self.flyoutButton.popupCrossAxisSize end
function popup:UpdatePosition()
    local axis, offset = axes[self:GetDirection()], self.flyoutButton.popupOffset
    self:ClearAllPoints()
    if axis then self:SetPoint(axis[2], self.flyoutButton, axis[1], offset*axis[3], offset*axis[4]) end
end
local regions = {"Start","End","HorizontalMiddle","VerticalMiddle"}
function popup:UpdateBackground()
    local bg, axis, horizontal = self.Background, axes[self:GetDirection()], self:IsHorizontal()
    for _, key in ipairs(regions) do bg[key]:ClearAllPoints() end
    bg.HorizontalMiddle:SetShown(horizontal)
    bg.VerticalMiddle:SetShown(not horizontal)
    local mid = horizontal and bg.HorizontalMiddle or bg.VerticalMiddle
    if axis then
        bg.Start:SetPoint(axis[2])
        bg.End:SetPoint(axis[1])
        local reversed = axis[1] == "BOTTOM" or axis[1] == "RIGHT"
        local first, last = horizontal and "RIGHT" or "BOTTOM", horizontal and "LEFT" or "TOP"
        mid:SetPoint(first, reversed and bg.End or bg.Start, last)
        mid:SetPoint(last, reversed and bg.Start or bg.End, first)
        SetClampedTextureRotation(bg.Start, axis[5])
        SetClampedTextureRotation(bg.End, axis[5])
        SetClampedTextureRotation(mid, horizontal and (reversed and 0 or 180) or axis[5])
    end
    local method = horizontal and "SetHeight" or "SetWidth"
    for _, region in ipairs({bg.Start, mid, bg.End}) do region[method](region, self:GetCrossAxisSize()) end
end
function popup:SetBorderColor(r,g,b)
    for _, key in ipairs(regions) do self.Background[key]:SetVertexColor(r,g,b) end
end
function popup:OnHide() if self.flyoutButton then EventRegistry:TriggerEvent(event) end end
inherit(popup, "FlyoutPopupMixin")
local child = {}
function child:SetPopup(owner) self.popup = owner end
function child:GetPopup() return self.popup end
function child:ClosePopup() if self.popup then self.popup:Close() end end
function child:OnClick() self:ClosePopup() end
inherit(child, "FlyoutPopupButtonMixin")

local dropdown = {}
function dropdown:OnEnter(...) ExecuteFrameScript(self:GetParent(), "OnEnter", ...) end
function dropdown:OnLeave(...) ExecuteFrameScript(self:GetParent(), "OnLeave", ...) end
local function open(large)
    return function(self)
        if not self:IsEnabled() then return end
        local parent = self:GetParent()
        if large then ToggleDropDownMenu(nil, nil, parent, parent, -8, 8)
        else ToggleDropDownMenu(nil, nil, parent) end
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end
dropdown.OnMouseDown = open(false)
inherit(dropdown, "DropDownMenuButtonMixin")
dropdown.OnMouseDown = open(true)
inherit(dropdown, "LargeDropDownMenuButtonMixin")
local entry = {OnSetOwningButton=hook}
function entry:GetPreferredEntryWidth() return self:GetWidth() end
function entry:GetPreferredEntryHeight() return self:GetHeight() end
function entry:SetOwningButton(button)
    self:SetParent(button:GetParent())
    self.owningButton = button
    self:OnSetOwningButton()
end
function entry:GetOwningDropdown() return self.owningButton:GetParent() end
function entry:SetContextData(data) self.contextData = data end
function entry:GetContextData() return self.contextData end
function entry:OnEnter() UIDropDownMenu_StopCounting(self:GetOwningDropdown()) end
function entry:OnLeave() UIDropDownMenu_StartCounting(self:GetOwningDropdown()) end
inherit(entry, "UIDropDownCustomMenuEntryMixin")

local padding = {width=0, height=0}
local function style(names, x, top, bottom, generate)
    local inset = {left=x, right=x, top=top, bottom=bottom}
    inherit({
        GetInset=function() return inset end,
        GetChildExtentPadding=function() return padding end,
        Generate=generate,
    }, names)
end
style("MenuStyleMixin", 0, 0, 0, function(self)
    local tex = self:AttachTexture()
    tex:SetAllPoints()
    local r,g,b = GREEN_FONT_COLOR:GetRGB()
    tex:SetColorTexture(r,g,b,.5)
end)
style("BlackColorStyleMenuMixin RandomColorStyleMenuMixin", 0, 0, 0)
if era then
    local function classic(second)
        return function(self)
            local bg, fill = self:AttachTexture(), self:AttachTexture()
            bg:SetAtlas(second and "common-dropdown-classic-b-bg" or "common-dropdown-classic-bg")
            bg:SetPoint("TOPLEFT", -3, second and 1 or 3)
            bg:SetPoint("BOTTOMRIGHT", 3, -4)
            fill:SetColorTexture(0, 0, 0, .8)
            fill:SetPoint("TOPLEFT", bg, "TOPLEFT", second and 7 or 6, second and -4 or -6)
            fill:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", second and -8 or -6, second and 8 or 6)
            local layer, sub = bg:GetDrawLayer()
            fill:SetDrawLayer(layer, sub-1)
        end
    end
    local first = classic(false)
    style("MenuStyle1Mixin", 16, 10, 10, first)
    style("MenuStyle1ThinMixin", 8, 10, 10, first)
    style("MenuStyle2Mixin", 14, 14, 14, classic(true))
else
    style("MenuStyle2Mixin", 3, 6, 7, function(self)
        local bg = self:AttachTexture()
        bg:SetAtlas("common-dropdown-c-bg")
        bg:SetPoint("TOPLEFT", -17, 12)
        bg:SetPoint("BOTTOMRIGHT", 17, -22)
    end)
end

-- ActionButton, AccountUtil, CinematicFrame and the client-specific leave prompt.
local function api(key, fn) put(nil, _G, key, fn) end
-- Blizzard_SharedXML/{Classic,Shared}/SharedUtils.lua. The Era late
-- loader catches Lua errors, including invalid roles that callers can trap.
do
    local cells = { GUIDE={1,1}, TANK={1,2}, HEALER={2,1}, DAMAGER={2,2} }
    local backgrounds = { HEALER=1, TANK=2, DAMAGER=3 }
    put(nil, _G, "GetTexCoordsForRole", function(role)
        local cell = cells[role]
        if not cell then error("Unknown role: "..tostring(role)) end
        return GetTexCoordsByGrid(cell[1], cell[2], 256, 256, 67, 67)
    end, era)
    put(nil, _G, "GetBackgroundTexCoordsForRole", function(role)
        local column = backgrounds[role]
        if not column then error("Role does not have background: "..tostring(role)) end
        return GetTexCoordsByGrid(column, 1, 256, 128, 75, 75)
    end, era)
end

-- ReadyCheck.lua and ReadyCheck.xml in Blizzard_ReadyCheck/Classic
-- and Blizzard_FrameXML/Mainline.
do
    local keys = {waiting="WAITING", ready="READY", notready="NOT_READY", afk="AFK"}
    local function state(f, status)
        f.state = status
        local key = "READY_CHECK_"..keys[status].."_TEXTURE"
        if era then f.Texture:SetTexture(_G[key])
        else f.Texture:SetAtlas(_G[f.useRaidIcons and key.."_RAID" or key], TextureKitConstants.UseAtlasSize) end
    end
    local function show(f, status)
        f:SetScript("OnUpdate", nil)
        state(f, status)
        f:SetAlpha(1)
        f:Show()
    end
    api("ReadyCheck_Start", function(f) show(f, "waiting") end)
    api("ReadyCheck_Confirm", function(f, value) show(f, value == 1 and "ready" or "notready") end)
    api("ReadyCheck_Finish", function(f, delay, fade, callback, arg)
        if f.state == "waiting" then state(f, "afk") end
        if delay > 0 then
            f:SetScript("OnUpdate", ReadyCheck_OnUpdate)
            f.finishedTimer, f.fadeTimer = delay, fade or 1.5
            f.onFinishFunc, f.onFinishFuncArg = callback, arg
        else
            f:Hide()
            f.state = nil
            if callback then callback(arg) end
        end
    end)
    api("ReadyCheck_OnUpdate", function(f, elapsed)
        if f.finishedTimer then
            f.finishedTimer = f.finishedTimer - elapsed
            if f.finishedTimer <= 0 then f.finishedTimer = nil end
        elseif f.fadeTimer then
            f.fadeTimer = f.fadeTimer - elapsed
            if f.fadeTimer > 0 then f:SetAlpha(f.fadeTimer / 1.5); return end
            if era then f:SetAlpha(0) end
            f.fadeTimer = nil
            f:Hide()
            f:SetScript("OnUpdate", nil)
            f.state = nil
            if f.onFinishFunc then
                f.onFinishFunc(f.onFinishFuncArg)
                f.onFinishFunc, f.onFinishFuncArg = nil, nil
            end
        end
    end)
    -- Blizzard_UnitFrame/Shared/CompactUnitFrame.lua uses raid atlases on both clients.
    inherit({SetStatus=function(self, status)
        if not keys[status] or status == "afk" then self:Hide(); return end
        self.Icon:SetAtlas(_G["READY_CHECK_"..keys[status].."_TEXTURE_RAID"], TextureKitConstants.IgnoreAtlasSize)
        self:Show()
    end}, "CompactUnitFrameReadyCheckMixin")
    api("CompactUnitFrame_UpdateReadyCheck", function(f)
        if not f.readyCheckIcon or f.optionTable.hideReadyCheckIcon or f.readyCheckDecay and GetReadyCheckTimeLeft() <= 0 then return end
        f.readyCheckStatus = GetReadyCheckStatus(f.unit)
        f.readyCheckIcon:SetStatus(f.readyCheckStatus)
    end)
    api("CompactUnitFrame_FinishReadyCheck", function(f)
        if not f.readyCheckIcon or f.optionTable.hideReadyCheckIcon then return end
        if not f:IsVisible() then CompactUnitFrame_UpdateReadyCheck(f); return end
        f.readyCheckDecay = CUF_READY_CHECK_DECAY_TIME
        CompactUnitFrame_CheckNeedsUpdate(f)
        if f.readyCheckStatus == "waiting" then f.readyCheckIcon:SetStatus("notready") end
    end)

    local listener = {}
    function listener:Display(initiator)
        SetPortraitTexture(self.PortraitContainer.Portrait, initiator)
        local difficulty = select(3, GetInstanceInfo())
        if not difficulty or difficulty == 0 then
            if UnitInRaid("player") then difficulty = GetRaidDifficultyID() else difficulty = GetDungeonDifficultyID() end
        end
        local message = READY_CHECK_MESSAGE
        if difficulty then
            local name, _, _, _, _, _, toggle = GetDifficultyInfo(difficulty)
            if toggle and toggle > 0 then message = message.."\n"..RAID_DIFFICULTY..": "..name end
        end
        self.Text:SetFormattedText(message, initiator)
        self:Show()
    end
    function listener:OnShow()
        PlaySound(SOUNDKIT.READY_CHECK)
        FlashClientIcon()
        if not era and InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:HandlePopupShown(self) end
    end
    function listener:OnHide()
        if self.binding then self:DeactivateBinding() end
        if InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:HandlePopupHide(self) end
    end
    function listener:OnLoad()
        self:RegisterForTransitions()
        NineSliceUtil.UpdateCornerCropping(self, self:GetHeight())
    end
    function listener:RegisterForTransitions()
        InputUtil.RegisterForInterfaceTransitions(self)
        InputUtil.RegisterGamepadSetup(self, GenerateClosure(self.SetupGamepad, self))
        InputUtil.RegisterGamepadInit(self, GenerateClosure(self.InitGamepad, self))
        InputUtil.RegisterGamepadUninit(self, GenerateClosure(self.UninitGamepad, self))
    end
    function listener:InitGamepad() self:EnableMouse(true) end
    function listener:UninitGamepad() self:EnableMouse(false) end
    local function setIcons(self, shown)
        GamepadMode.SetGamepadIconShown(self.yesIcon, shown)
        GamepadMode.SetGamepadIconShown(self.noIcon, shown)
    end
    function listener:SetupGamepad()
        self.useCustomNavigation, self.skipGamepadAutoFocus = true, true
        self.binding = GamepadMode.CreateBindingGroup("ReadyCheckBindings")
        self.binding:BlockEverything()
        self.binding:AddFunctionBinding(GAMEPAD_FACE_BOTTOM, function() self.YesButton:Click() end, GAMEPAD_BUTTON_ANY_DOWN_OR_UP)
        self.binding:AddFunctionBinding(GAMEPAD_FACE_RIGHT, function() self.NoButton:Click() end, GAMEPAD_BUTTON_ANY_DOWN_OR_UP)
        self.yesIcon = GamepadMode.AddGamepadIconToButton(self.YesButton, GAMEPAD_FACE_BOTTOM)
        self.noIcon = GamepadMode.AddGamepadIconToButton(self.NoButton, GAMEPAD_FACE_RIGHT)
        setIcons(self, false)
    end
    function listener:FocusGamepad() self:ActivateBinding() end
    function listener:UnfocusGamepad() self:DeactivateBinding() end
    function listener:ActivateBinding()
        setIcons(self, true)
        GamepadMode.ActivateBindingGroup(self.binding)
    end
    function listener:DeactivateBinding()
        GamepadMode.DeactivateBindingGroup(self.binding)
        setIcons(self, false)
    end
    -- Configured UI uses its own input registry and binding stack. Use the
    -- offline stack for transition callbacks and focus on this same prompt.
    if ReadyCheckListenerFrameMixin then
        for key, fn in pairs(listener) do
            put("ReadyCheckListenerFrameMixin", ReadyCheckListenerFrameMixin, key, fn, key ~= "Display")
        end
    end
    if not era then
        api("ShowReadyCheck", function(initiator)
            ReadyCheckFrame.initiator = initiator
            if not initiator then return end
            ReadyCheckFrame:Show()
            if UnitIsUnit("player", initiator) then ReadyCheckListenerFrame:Hide()
            else ReadyCheckListenerFrame:Display(initiator) end
        end)
    end
    api("ReadyCheckFrame_OnLoad", function(f)
        f:RegisterEvent("READY_CHECK")
        f:RegisterEvent("READY_CHECK_FINISHED")
        f:RegisterEvent("GROUP_LEFT")
        ReadyCheckFrameYesButton:SetText(GetText("READY", UnitSex("player")))
        ReadyCheckFrameNoButton:SetText(GetText("NOT_READY", UnitSex("player")))
    end)
    api("ReadyCheckFrame_OnHide", function(f) f.initiator = nil end)
    api("ReadyCheckFrame_OnEvent", function(f, event, ...)
        if event == "READY_CHECK" then ShowReadyCheck(...)
        elseif event == "READY_CHECK_FINISHED" then
            if not (...) and f.initiator and not UnitIsUnit("player", f.initiator) then
                local info = ChatTypeInfo.SYSTEM
                DEFAULT_CHAT_FRAME:AddMessage(READY_CHECK_YOU_WERE_AFK, info.r, info.g, info.b, info.id)
            end
            f:Hide()
        elseif event == "GROUP_LEFT" then f:Hide() end
    end)
    local frame, prompt = ReadyCheckFrame, ReadyCheckListenerFrame
    if frame and prompt and ReadyCheckFrameYesButton and ReadyCheckFrameNoButton and ReadyCheckFrame_OnLoad then
        frame:Hide()
        prompt:Hide()
        if era then prompt:SetScript("OnShow", listener.OnShow)
        else
            -- The XML aliases these named widgets through parentKey.
            prompt.Text = ReadyCheckFrameText
            prompt.YesButton, prompt.NoButton = ReadyCheckFrameYesButton, ReadyCheckFrameNoButton
            Mixin(prompt, ReadyCheckListenerFrameMixin)
            prompt:SetScript("OnShow", prompt.OnShow)
            prompt:SetScript("OnHide", prompt.OnHide)
            prompt:OnLoad()
        end
        frame:SetScript("OnEvent", ReadyCheckFrame_OnEvent)
        frame:SetScript("OnHide", ReadyCheckFrame_OnHide)
        ReadyCheckFrame_OnLoad(frame)
        local function reply(ready)
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            -- The offline roster dispatches FINISHED inside ConfirmReadyCheck.
            -- Mark the prompt answered first so the responder gets no AFK warning.
            frame.initiator = nil
            C_PartyInfo.ConfirmReadyCheck(ready)
            frame:Hide()
        end
        ReadyCheckFrameYesButton:SetScript("OnClick", function() reply(true) end)
        ReadyCheckFrameNoButton:SetScript("OnClick", function() reply(false) end)
    end
end

-- Blizzard_ReportFrameShared/ReportFrameShared.lua. Only four factories
-- constrain the caller's report type. Clear preserves inline chat and order ID.
do
    local info = {}
    for setter, field in pairs({
        ReportType="reportType", ReportTarget="reportTarget", ReportMajorCategory="majorCategory",
        MinorCategoryFlags="minorCategoryFlags", Comment="comment", ClubFinderGUID="clubFinderGUID",
        PetGUID="petGUID", GroupFinderSearchResultID="groupFinderSearchResultID",
        GroupFinderApplicantID="groupFinderApplicantID", CraftingOrderID="craftingOrderID",
        PlotIndex="plotIndex", NeighborhoodGUID="neighborhoodGUID", BlueprintShareCode="blueprintShareCode",
    }) do
        info["Set"..setter] = function(self, value) self[field] = value end
    end
    function info:SetMailIndex(index) self.mailIndex = index - 1 end
    function info:SetReportedChatInline() self.reportedChatInline = true end
    function info:SetBasicReportInfo(_, major, flags)
        self.majorCategory, self.minorCategoryFlags = major, flags
    end
    function info:Clear()
        self.reportType, self.majorCategory, self.minorCategoryFlags = nil, nil, nil
        self.reportTarget, self.comment, self.mailIndex = nil, nil, nil
        self.groupFinderSearchResultID, self.groupFinderApplicantID = nil, nil
        self.clubFinderGUID, self.petGUID, self.neighborhoodGUID, self.plotIndex = nil, nil, nil, nil
        if not era then self.blueprintShareCode = nil end
    end
    inherit(info, "ReportInfoMixin")
    local factory = {}
    function factory:CreateReportInfoFromType(kind)
        local report = CreateFromMixins(ReportInfoMixin)
        report:SetReportType(kind)
        return report
    end
    for name, setter in pairs({
        ClubFinder="SetClubFinderGUID", Pet="SetPetGUID", Neighborhood="SetNeighborhoodGUID",
        GroupFinderPosting="SetGroupFinderSearchResultID", GroupFinderApplicant="SetGroupFinderApplicantID",
        Mail="SetMailIndex", CraftingOrder="SetCraftingOrderID",
    }) do
        local typed = name ~= "ClubFinder" and name ~= "Pet" and name ~= "Neighborhood"
        factory["Create"..name.."ReportInfo"] = function(self, kind, value)
            if typed and kind ~= Enum.ReportType[name] then return nil end
            local report = self:CreateReportInfoFromType(kind)
            report[setter](report, value)
            return report
        end
    end
    function factory:CreateDecorReportInfo(kind, plot, neighborhood)
        local report = self:CreateReportInfoFromType(kind)
        report:SetPlotIndex(plot)
        report:SetNeighborhoodGUID(neighborhood)
        return report
    end
    inherit(factory, "ReportInfo")
end

-- Blizzard_Communities/CommunitiesStreams.lua
do
    local row = {}
    function row:SetStream(club, stream) self.clubId, self.streamId = club, stream end
    function row:GetStreamId() return self.streamId end
    function row:GetFilter() return self.filter end
    function row:SetFilter(filter)
        if not self.clubId or not self.streamId then return end
        self.filter = filter
        self.ShowNotificationsButton:SetChecked(filter == Enum.ClubStreamNotificationFilter.All)
        self.HideNotificationsButton:SetChecked(filter == Enum.ClubStreamNotificationFilter.None)
    end
    inherit(row, "CommunitiesNotificationSettingsStreamEntryMixin")
end

-- Blizzard_MoneyFrame/{Classic,Mainline}/MoneyInputFrame.lua. Classic
-- resolves named edit boxes even if an addon replaces the frame's fields.
local function moneyBoxes(frame)
    if era then
        local name = frame:GetName()
        return _G[name.."Gold"], _G[name.."Silver"], _G[name.."Copper"]
    end
    return frame.gold, frame.silver, frame.copper
end
api("MoneyInputFrame_GetCopper", function(frame)
    local gold, silver, copper = moneyBoxes(frame)
    local c, s, g = copper:GetText(), silver:GetText(), gold:GetText()
    return (c == "" and 0 or c) + (s == "" and 0 or s * COPPER_PER_SILVER) + (g == "" and 0 or g * COPPER_PER_GOLD)
end)
local function setCoin(frame, box, value)
    if box:GetNumber() ~= value then
        box:SetNumber(value)
        frame.expectChanges = frame.expectChanges + 1
    end
end
api("MoneyInputFrame_SetCopper", function(frame, amount)
    local gold, silver, copper = moneyBoxes(frame)
    local whole = math.floor(amount / COPPER_PER_GOLD)
    frame.expectChanges = 0
    if frame.goldOnly then
        copper:Hide()
        silver:Hide()
    else
        setCoin(frame, copper, math.fmod(amount, COPPER_PER_SILVER))
        setCoin(frame, silver, math.floor((amount - whole*COPPER_PER_GOLD) / COPPER_PER_SILVER))
    end
    setCoin(frame, gold, whole)
end)
api("MoneyInputFrame_SetGoldOnly", function(frame, value) frame.goldOnly = value and true or nil end)
api("MoneyInputFrame_SetCopperShown", function(frame, shown)
    frame.copper:SetShown(shown)
    frame:SetWidth(shown and 176 or 126)
end)
api("MoneyInputFrame_ResetMoney", function(frame)
    local gold, silver, copper = moneyBoxes(frame)
    gold:SetText("")
    silver:SetText("")
    copper:SetText("")
end)
api("MoneyInputFrame_SetEnabled", function(frame, enabled)
    local gold, silver, copper = moneyBoxes(frame)
    gold:SetEnabled(enabled)
    silver:SetEnabled(enabled)
    copper:SetEnabled(enabled)
end)
api("MoneyInputFrame_ClearFocus", function(frame)
    local gold, silver, copper = moneyBoxes(frame)
    gold:ClearFocus()
    silver:ClearFocus()
    copper:ClearFocus()
end)
api("MoneyInputFrame_SetPreviousFocus", function(frame, focus) frame.previousFocus = focus end)
api("MoneyInputFrame_SetNextFocus", function(frame, focus) frame.nextFocus = focus end)
if not era then
    api("MoneyFrameEditBoxGold_OnTabPressed", function(box)
        local frame = box:GetParent()
        local target = IsShiftKeyDown() and frame.previousFocus or frame.silver
        target:SetFocus()
    end)
    api("MoneyFrameEditBoxGold_OnEnterPressed", function(box) box:GetParent().silver:SetFocus() end)
    local function moveSilver(box, back)
        local frame = box:GetParent()
        if back or not frame.copper:IsShown() then frame.gold:SetFocus() else frame.copper:SetFocus() end
    end
    local function moveCopper(box, back)
        local frame = box:GetParent()
        if back then frame.silver:SetFocus()
        elseif frame.nextFocus then frame.nextFocus:SetFocus()
        else box:ClearFocus() end
    end
    api("MoneyFrameEditBoxSilver_OnTabPressed", function(box) moveSilver(box, IsShiftKeyDown()) end)
    api("MoneyFrameEditBoxSilver_OnEnterPressed", function(box) moveSilver(box) end)
    api("MoneyFrameEditBoxCopper_OnTabPressed", function(box) moveCopper(box, IsShiftKeyDown()) end)
    api("MoneyFrameEditBoxCopper_OnEnterPressed", function(box) moveCopper(box) end)
end
api("MoneyFrame_UpdateMoney", function(frame)
    assert(frame)
    if not frame.info then SetBasicMessageDialogText("Error moneyType not set"); return end
    local money = frame.info.UpdateFunc(frame)
    if money then MoneyFrame_Update(frame, money) end
end)

-- Blizzard_ActionBar/Shared/ActionButton.lua. The range dot disappears when
-- no check applies, while an actual binding keeps its previous visibility.
api("ActionButton_UpdateRangeIndicator", function(button, checks, inRange)
    local key = button.HotKey
    if key:GetText() == RANGE_INDICATOR then
        if not checks then key:Hide(); return end
        key:Show()
    end
    local color = checks and not inRange and RED_FONT_COLOR or ACTIONBAR_HOTKEY_FONT_COLOR
    key:SetVertexColor(color:GetRGB())
end)
if OverrideActionBar then OverrideActionBar:Hide() end -- OverrideActionBar.xml
api("GetActionButtonForID", function(id)
    if OverrideActionBar and OverrideActionBar:IsShown() then
        if id > NUM_OVERRIDE_BUTTONS then return end
        return _G["OverrideActionBarButton"..id]
    end
    return _G["ActionButton"..id]
end)
if st.generated.MarkNewActionHighlight then ACTION_HIGHLIGHT_MARKS = {} end
api("MarkNewActionHighlight", function(slot) ACTION_HIGHLIGHT_MARKS[slot] = true end)
api("GetNewActionHighlightMark", function(slot) return ACTION_HIGHLIGHT_MARKS[slot] end)
api("ClearNewActionHighlight", function(slot, onlyThis)
    ACTION_HIGHLIGHT_MARKS[slot] = nil
    if onlyThis then return end
    local kind, id = GetActionInfo(slot)
    for other, marked in pairs(ACTION_HIGHLIGHT_MARKS) do
        if marked then
            local k, i = GetActionInfo(other)
            if k == kind and i == id then ACTION_HIGHLIGHT_MARKS[other] = nil end
        end
    end
end)
if st.generated.ClearOnBarHighlightMarks then ON_BAR_HIGHLIGHT_MARKS = {} end
api("ClearOnBarHighlightMarks", function() ON_BAR_HIGHLIGHT_MARKS = {} end)
api("GetOnBarHighlightMark", function(slot) return ON_BAR_HIGHLIGHT_MARKS[slot] end)
for key, find in pairs({Spell="FindSpellActionButtons", Flyout="FindFlyoutActionButtons", PetAction="FindPetActionButtons"}) do
    api("UpdateOnBarHighlightMarksBy"..key, function(id)
        local slots = C_ActionBar[find](id)
        if slots then ON_BAR_HIGHLIGHT_MARKS = tInvert(slots) else ClearOnBarHighlightMarks() end
    end)
end

-- Blizzard_UIPanels_Game/Shared/ExtraAbilityContainer.lua. The census frame
-- does not inherit its XML mixin or the hidden initial state.
local container = {}
function container:OnLoad() self.frames = {}; self:Layout() end
function container:UpdateLayoutIndicies()
    for i, pair in ipairs(self.frames) do pair.frame.layoutIndex = i end
    self:MarkDirty()
end
function container:UpdateShownState() self:SetShown(self.isInEditMode or #self.frames > 0) end
function container:AddFrame(frame, priority)
    local index
    for i, entry in ipairs(self.frames) do
        if entry.frame == frame then
            if entry.priority == priority then return end
            entry.priority = priority
            table.sort(self.frames, function(a,b) return a.priority < b.priority end)
            self:UpdateLayoutIndicies()
            return
        end
        if not index and entry.priority >= priority then index = i end
    end
    frame:SetParent(self)
    table.insert(self.frames, index or #self.frames+1, {frame=frame, priority=priority})
    frame:Show()
    self:UpdateLayoutIndicies()
    self:UpdateShownState()
end
function container:RemoveFrame(frame)
    for i, entry in ipairs(self.frames) do
        if entry.frame == frame then
            frame.layoutIndex = nil
            frame:SetParent(nil)
            table.remove(self.frames, i)
            frame:Hide()
            break
        end
    end
    self:UpdateLayoutIndicies()
    self:UpdateShownState()
end
inherit(container, "ExtraAbilityContainerMixin")
if ExtraAbilityContainer and ExtraAbilityContainerMixin then
    local c = ExtraAbilityContainer
    for key in pairs(container) do c[key] = ExtraAbilityContainerMixin[key] end
    -- LayoutFrame.lua marks the container for a later layout pass. The
    -- offline frame tracks invalidation without scheduling a renderer.
    if type(rawget(c,"MarkDirty")) ~= "function" then c.MarkDirty = function(self) self.dirty = true end end
    c.frames = {}
    c:Hide()
end

-- Blizzard_ActionBar/Shared/ExtraActionBar.lua and Camelot/ExtraActionBarOverrides.lua.
if not era and ActionButtonUtil then
    put("ActionButtonUtil", ActionButtonUtil, "IsExtraActionButtonDisabled", function() return true end)
end
api("ExtraActionBar_OnLoad", function(bar)
    bar:SetFrameLevel(bar:GetFrameLevel()+2)
    bar:SetAlpha(0)
end)
if ExtraActionBarFrame and ExtraActionBar_OnLoad then
    ExtraActionBarFrame:Hide()
    ExtraActionBar_OnLoad(ExtraActionBarFrame)
end
api("ExtraActionBar_ForceEmpty", function()
    local button = ExtraActionBarFrame.button
    button.style:Hide()
    button.icon:SetAlpha(0)
end)
api("ExtraActionBar_ForceShowIfNeeded", function()
    if not era and ActionButtonUtil.IsExtraActionButtonDisabled() then return end
    local bar = ExtraActionBarFrame
    if bar:IsShown() then return end
    ExtraActionBar_ForceEmpty()
    bar.button:Show()
    bar:Show()
    bar.button:UpdateUsable()
    ExtraAbilityContainer:AddFrame(bar, ExtraActionButtonPriority)
    bar.outro:Stop()
    bar.intro:Play()
end)
api("ExtraActionBar_CancelForceShow", function()
    local bar = ExtraActionBarFrame
    if C_ActionBar.HasExtraActionBar() or not bar:IsShown() then return end
    bar.button.style:Show()
    bar.button.icon:SetAlpha(1)
    bar:Hide()
    bar:SetAlpha(0)
    bar:Hide()
    ExtraAbilityContainer:RemoveFrame(bar)
end)
api("ClearActionButtonCooldowns", function(normal, charge, control)
    normal:Clear()
    charge:Clear()
    if control then control:Clear() end
end)
api("GameLimitedMode_IsActive", function() return IsTrialAccount() or IsVeteranTrialAccount() end)
api("GameLimitedMode_IsBankedXPActive", function() return GameLimitedMode_IsActive() or GetExpansionTrialInfo() end)
api("GetClampedCurrentExpansionLevel", function()
    local display, account, level = GetClientDisplayExpansionLevel(), GetAccountExpansionLevel(), GetExpansionLevel()
    if display and account and level then return math.min(display, math.max(account, level)) end
end)
api("GameLimitedMode_GetLevelLimit", function()
    if GetExpansionTrialInfo() then
        local level = GetClampedCurrentExpansionLevel()
        if level then return (GetMaxLevelForExpansionLevel(math.max(0, level-1))) end
    elseif GameLimitedMode_IsActive() then return (GetRestrictedAccountData())
    else return (GetMaxLevelForPlayerExpansion()) end
end)
api("CinematicFrame_CancelCinematic", function()
    if CinematicFrame.isRealCinematic then StopCinematic()
    elseif CanCancelScene() then CancelScene()
    else VehicleExit() end
end)
-- Blizzard_UIParent/{Shared,Vanilla}/UIParent.lua and
-- Blizzard_LFGUtil/{Shared/LFGUtilShared,Mainline/LFGUtil}.lua.
local function partyCategory()
    local id = GetPartyLFGID()
    if id then return GetLFGCategoryForID(id) end
end
api("IsLFGModeActive", function(category) return partyCategory() == category end)
api("IsInLFDBattlefield", function() return not era and IsLFGModeActive(LE_LFG_CATEGORY_BATTLEFIELD) end)
api("LFD_IsEmpowered", function()
    if not IsInGroup() or UnitIsGroupLeader("player") then return true end
    if not era and HasLFGRestrictions() and (not IsInRaid() or UnitIsGroupAssistant("player")) then return true end
    return false
end)
api("LeaveInstanceParty", function()
    if IsInLFDBattlefield() then
        if era then LFGTeleport(true); return end
        local map, _, id = select(8, GetInstanceInfo())
        local info = {GetLFGDungeonInfo(id)}
        if map == info[22] and (info[3] == LFG_SUBTYPEID_BATTLEFIELD or info[3] == LFG_SUBTYPEID_TRAINING_GROUNDS) then
            LFGTeleport(true)
            return
        end
    end
    if era then LeaveParty() else C_PartyInfo.LeaveParty(LE_PARTY_CATEGORY_INSTANCE) end
end)
api("LeaveWalkInParty", function() C_PartyInfo.DelveTeleportOut() end)
-- In the Forever source sandbox these closures share a private popup registry
-- that does not contain the game's CONFIRM_LEAVE_INSTANCE_PARTY definition.
put(nil, _G, "ConfirmOrLeaveLFGParty", function()
    if not IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return end
    if IsPartyLFG() and not IsLFGComplete() then
        local battlefield = partyCategory() == LE_LFG_CATEGORY_WORLDPVP
        StaticPopup_Show("CONFIRM_LEAVE_INSTANCE_PARTY", battlefield and CONFIRM_LEAVE_BATTLEFIELD or CONFIRM_LEAVE_INSTANCE_PARTY)
    else
        LeaveInstanceParty()
    end
end, not era)
put(nil, _G, "ConfirmOrLeaveParty", function()
    if not IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return end
    if IsPartyLFG() then ConfirmOrLeaveLFGParty()
    elseif C_PartyInfo.IsPartyWalkIn() then LeaveWalkInParty() end
end, not era)
api("CanGroupInvite", function()
    return not IsInGroup() or UnitIsGroupLeader("player") or not not UnitIsGroupAssistant("player")
end)
api("InviteToGroup", function(name)
    if not IsInRaid() and GetNumGroupMembers() > MAX_PARTY_MEMBERS and CanGroupInvite() then
        StaticPopup_Show("CONVERT_TO_RAID", nil, nil, name)
    else
        C_PartyInfo.InviteUnit(name)
    end
end)
api("OnInviteToPartyConfirmation", function(name, convert, quest)
    if quest then HandleQuestSessionInviteToPartyConfirmation(name, convert)
    elseif convert then StaticPopup_Show("CONVERT_TO_RAID", nil, nil, name)
    else C_PartyInfo.ConfirmInviteUnit(name) end
end)
-- The source-local GetLFGMode does not read ctx.character queue state.
put(nil, _G, "WillAcceptInviteRemoveQueues", function()
    for i = 1, NUM_LE_LFG_CATEGORYS do
        local mode = GetLFGMode(i)
        if mode and mode ~= "lfgparty" then return true end
    end
    if not era then
        for _, id in ipairs(C_LFGList.GetApplications()) do
            local _, status = C_LFGList.GetApplicationInfo(id)
            if status == "applied" or status == "invited" then return true end
        end
    end
    for i = 1, GetMaxBattlefieldID() do
        local status, _, _, _, _, _, _, _, _, _, _, solo, group = GetBattlefieldStatus(i)
        if (status == "queued" or status == "confirmed") and ((era and group) or (not era and not solo)) then return true end
    end
    return false
end, true)
-- Blizzard_UIPanels_Game/Shared/SocialQueue.lua. Format each dungeon
-- separately before joining the queue's labels.
api("SocialQueueUtil_GetQueueName", function(queue, fmt)
    local names = {}
    local function add(name)
        if name then names[#names+1] = fmt and fmt:format(name) or name end
    end
    if queue.queueType == "lfg" then
        for _, id in ipairs(queue.lfgIDs) do
            local name, kind, subtype, _, _, _, _, _, _, _, _, _, _, _, holiday, _, _, timewalking = GetLFGDungeonInfo(id)
            if kind ~= TYPEID_RANDOM_DUNGEON and not holiday and not timewalking then
                if subtype == LFG_SUBTYPEID_DUNGEON then name = SOCIAL_QUEUE_FORMAT_DUNGEON:format(name)
                elseif subtype == LFG_SUBTYPEID_HEROIC then name = SOCIAL_QUEUE_FORMAT_HEROIC_DUNGEON:format(name)
                elseif subtype == LFG_SUBTYPEID_RAID or subtype == LFG_SUBTYPEID_FLEXRAID then name = SOCIAL_QUEUE_FORMAT_RAID:format(name)
                elseif subtype == LFG_SUBTYPEID_WORLDPVP then name = SOCIAL_QUEUE_FORMAT_WORLDPVP:format(name) end
            end
            add(name)
        end
    elseif queue.queueType == "pvp" then
        local name = queue.mapName
        if queue.isBrawl then
            local brawl = C_PvP.GetAvailableBrawlInfo()
            if brawl and brawl.active then name = brawl.name end
        elseif queue.battlefieldType == "BATTLEGROUND" then name = SOCIAL_QUEUE_FORMAT_BATTLEGROUND:format(name)
        elseif queue.battlefieldType == "ARENA" then name = SOCIAL_QUEUE_FORMAT_ARENA:format(queue.teamSize)
        elseif queue.battlefieldType == "ARENASKIRMISH" then name = SOCIAL_QUEUE_FORMAT_ARENA_SKIRMISH end
        add(name)
    elseif queue.queueType == "lfglist" then
        if queue.lfgListID then
            local info = C_LFGList.GetSearchResultInfo(queue.lfgListID)
            if info then add(info.name) end
        elseif queue.activityID then add(C_LFGList.GetActivityFullName(queue.activityID)) end
    end
    return #names > 0 and table.concat(names, "\n") or UNKNOWNOBJECT
end)
-- Blizzard_SharedXML/LinkUtil.lua
api("GetBNPlayerLink", function(name, text, account, line, chat, target)
    return LinkUtil.FormatLink(LinkTypes.BNPlayer, text, name, account, line or 0, chat, target)
end)
api("SocialQueueUtil_GetRelationshipInfo", function(guid, fallback, clubID)
    local account = C_BattleNet.GetAccountInfoByGUID(guid)
    if account then
        local name = account.accountName
        return name, FRIENDS_BNET_NAME_COLOR_CODE, "bnfriend", GetBNPlayerLink(name, name, account.bnetAccountID, 0, 0, 0)
    end
    local name, realm = select(6, GetPlayerInfoByGUID(guid))
    name = name or fallback
    local link
    if name then
        if realm and realm ~= "" then name = FULL_PLAYER_NAME:format(name, realm) end
        link = GetPlayerLink(name, name)
    else name = UNKNOWNOBJECT end
    if (era or C_FriendList.IsLegacyFriendSystemEnabled()) and C_FriendList.IsFriend(guid) then
        return name, FRIENDS_WOW_NAME_COLOR_CODE, "wowfriend", link
    end
    if IsGuildMember(guid) then return name, RGBTableToColorCode(ChatTypeInfo.GUILD), "guild", link end
    local club = clubID and C_Club.GetClubInfo(clubID)
    return name, FRIENDS_WOW_NAME_COLOR_CODE, club and "club" or nil, link
end)
local relationshipRank = {bnfriend=1, wowfriend=2, guild=3, club=4}
api("SocialQueueUtil_SortGroupMembers", function(members)
    table.sort(members, function(a,b)
        -- Both client implementations use the left member's club for this comparison.
        local left, _, x = SocialQueueUtil_GetRelationshipInfo(a.guid, nil, a.clubId)
        local right, _, y = SocialQueueUtil_GetRelationshipInfo(b.guid, nil, a.clubId)
        if x ~= y then return (relationshipRank[x] or 10) < (relationshipRank[y] or 10) end
        return strcmputf8i(left, right) < 0
    end)
    return members
end)
api("SocialQueueUtil_GetHeaderName", function(group)
    local members = C_SocialQueue.GetGroupMembers(group)
    if not members then return "" end
    local first = SocialQueueUtil_SortGroupMembers(members)[1]
    local name, color, relation = SocialQueueUtil_GetRelationshipInfo(first.guid, nil, first.clubId)
    if #members > 1 then name = QUICK_JOIN_TOAST_EXTRA_PLAYERS:format(name, #members-1) end
    name = color..name
    local club = relation == "club" and first.clubId and C_Club.GetClubInfo(first.clubId)
    if club then name = SOCIAL_QUEUE_COMMUNITIES_HEADER_FORMAT:format(name, club.name) end
    return name..FONT_COLOR_CODE_CLOSE
end)
api("SocialQueueUtil_HasRelationshipWithLeader", function(group)
    local guid = select(8, C_SocialQueue.GetGroupInfo(group))
    return not not guid and select(3, SocialQueueUtil_GetRelationshipInfo(guid)) ~= nil
end)
-- Classic and Camelot FriendsFrame.lua. Offline source does not run the
-- login handler that caches playerFactionGroup and playerNativeRealmID.
if era then
    local function projectRestriction(id)
        if id == WOW_PROJECT_MAINLINE then return 7 end
        if id == WOW_PROJECT_CLASSIC then return 8 end
        if id == WOW_PROJECT_BURNING_CRUSADE_CLASSIC then return 9 end
        if id == WOW_PROJECT_WRATH_CLASSIC then return 10 end
        if id == WOW_PROJECT_CATACLYSM_CLASSIC then return 11 end
        if id == WOW_PROJECT_MISTS_CLASSIC then return 12 end
        return 6
    end
    put(nil, _G, "FriendsFrame_GetInviteRestriction", function(index)
        local reason, faction, native = 0, UnitFactionGroup("player"), GetNativeRealmID()
        if not native or native == 0 then native = GetRealmID() end
        for i = 1, BNGetNumFriendGameAccounts(index) do
            local account = {BNGetFriendGameAccountInfo(index, i)}
            if account[3] ~= BNET_CLIENT_WOW then reason = math.max(reason, 1)
            elseif account[21] ~= WOW_PROJECT_ID then reason = math.max(reason, projectRestriction(account[21]))
            elseif account[6] ~= faction then reason = math.max(reason, 3)
            elseif account[5] == 0 then reason = math.max(reason, 5)
            elseif account[5] ~= native then reason = math.max(reason, 4)
            else return 13 end
        end
        return reason
    end, true)
    -- Read the public invite selector on each dispatch, not the source sandbox's copy.
    put(nil, _G, "FriendsFrame_InviteOrRequestToJoin", function(guid, account)
        local kind = GetDisplayedInviteType(guid)
        if kind == "SUGGEST_INVITE" and C_PartyInfo.IsPartyFull() then
            ChatFrameUtil.DisplaySystemMessageInPrimary(ERR_GROUP_FULL)
        elseif kind == "INVITE" or kind == "SUGGEST_INVITE" then C_BattleNet.InviteFriend(account)
        elseif kind == "REQUEST_INVITE" then BNRequestInviteFriend(account) end
    end, true)
else
    put(nil, _G, "FriendsFrame_GetDisplayedInviteTypeAndGuid", function(index)
        local guid, faction
        local player = UnitFactionGroup("player")
        for i=1,C_BattleNet.GetFriendNumGameAccounts(index) do
            local game = C_BattleNet.GetFriendGameAccountInfo(index, i)
            if game.playerGuid then
                guid, faction = game.playerGuid, game.factionName
                if faction == player then break end
            end
        end
        local kind = GetDisplayedInviteType(guid)
        if faction and faction ~= player then kind = kind.."_CROSS_FACTION" end
        return kind, guid, faction
    end, true)
end
local restrictionText = {
    "NOT_WOW", "NOT_LEADER", "NOT_ALLIED", "DIFFERENT_REALM", "NO_INFO", "WRONG_PROJECT",
    "WRONG_PROJECT_MAINLINE_OVERRIDE", "WRONG_PROJECT_CLASSIC_OVERRIDE",
    [10]="MOBILE", [11]="DIFFERENT_REGION", [12]="QUEST_SESSION", [13]="GAME_MODE",
}
if era then
    for i=9,12 do restrictionText[i] = "WRONG_PROJECT" end
    restrictionText[13] = nil
end
api("FriendsFrame_GetInviteRestrictionText", function(reason)
    local key = restrictionText[reason]
    if key then return _G["ERR_TRAVEL_PASS_"..key] end
    return ""
end)
api("FriendsFrame_GroupInvite", function()
    if not era and not C_FriendList.IsLegacyFriendSystemEnabled() then return end
    local name = C_FriendList.GetFriendInfoByIndex(FriendsFrame.selectedFriend).name
    if era then InviteToGroup(name) else C_PartyInfo.InviteUnit(name) end
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end)
api("ConfirmOrLeaveBattlefield", function()
    if GetBattlefieldWinner() then LeaveBattlefield(); return end
    if not era then
        StaticPopupDialogs.CONFIRM_LEAVE_BATTLEFIELD.acceptDelay = C_PvP.IsInRatedMatchWithDeserterPenalty() and 5 or nil
    end
    StaticPopup_Show("CONFIRM_LEAVE_BATTLEFIELD")
end)
api("ConfirmSurrenderArena", function() StaticPopup_Show("CONFIRM_SURRENDER_ARENA") end)

-- SharedXML/MixinUtil. The two diagonal orientations use different texture corners.
api("DrawLine", function(tex, parent, x, y, u, v, width, factor, anchor)
    anchor = anchor or "BOTTOMLEFT"
    local dx, dy, cx, cy = u-x, v-y, (x+u)/2, (y+v)/2
    if dx < 0 then dx, dy = -dx, -dy end
    local length = math.sqrt(dx*dx + dy*dy)
    if length == 0 then
        tex:SetTexCoord(0,0,0,0,0,0,0,0)
        tex:SetPoint("BOTTOMLEFT", parent, anchor, cx, cy)
        tex:SetPoint("TOPRIGHT", parent, anchor, cx, cy)
        return
    end
    local sin, cos = -dy/length, dx/length
    local w = (dx + width*math.abs(sin))*factor/2
    local h = (width*cos + math.abs(dy))*factor/2
    local a, b, c = width/length*sin*cos, length/width*sin*cos, sin*sin
    tex:ClearAllPoints()
    if dy >= 0 then tex:SetTexCoord(c,1-b,a,c,1-a,1-c,1-c,b)
    else tex:SetTexCoord(-a,1-c,c,-b,1-c,1+b,1+a,c) end
    tex:SetPoint("BOTTOMLEFT", parent, anchor, cx-w, cy-h)
    tex:SetPoint("TOPRIGHT", parent, anchor, cx+w, cy+h)
end)
local line = {}
function line:SetStartPoint(x,y) self.startX,self.startY = x,y end
function line:SetEndPoint(x,y) self.endX,self.endY = x,y end
function line:SetThickness(n) self.thickness = n end
function line:Draw()
    local parent = self:GetParent()
    local x,y = parent:GetLeft(), parent:GetBottom()
    self:ClearAllPoints()
    DrawLine(self, parent, self.startX-x, self.startY-y, self.endX-x, self.endY-y, self.thickness or 32, 1)
end
inherit(line, "LineMixin")
api("GameTooltip_AddColoredMoneyLine", function(tip, value, color)
    GameTooltip_AddColoredLine(tip, GetMoneyString(value, true), color)
end)
api("GameTooltip_AddMoneyLine", function(tip, value, red)
    GameTooltip_AddColoredMoneyLine(tip, value, red and RED_FONT_COLOR or HIGHLIGHT_FONT_COLOR)
end)

-- Classic and Shared TaxiFrame.lua. Reuse the character fixture's indexed legs.
local nodes = {}
local icons = {CURRENT="Green", REACHABLE="White", UNREACHABLE="White", DISTANT="Nub"}
local function taxiIcon(button, color, highlight)
    button:SetNormalTexture("Interface\\TaxiFrame\\UI-Taxi-Icon-"..color)
    local tex = button:GetHighlightTexture()
    if tex then tex:SetAlpha(highlight and 1 or 0) end
end
local function drawRoute(n, index, leg)
    local src = nodes[TaxiGetNodeSlot(index, leg, true)]
    local destID = TaxiGetNodeSlot(index, leg, false)
    local dest = nodes[destID]
    if not src or not dest then return end
    local key = "TaxiRoute"..n
    local tex = rawget(_G, key)
    if not tex then
        tex = TaxiRouteMap:CreateTexture(key, "BACKGROUND")
        tex:SetTexture("Interface\\TaxiFrame\\UI-Taxi-Line")
    end
    NUM_TAXI_ROUTES = math.max(NUM_TAXI_ROUTES or 0, n)
    DrawLine(tex, "TaxiRouteMap", src.x, src.y, dest.x, dest.y, 32, 32/30)
    tex:Show()
    return destID
end
local function trimRoutes(count)
    for i=count+1, NUM_TAXI_ROUTES or 0 do
        local tex = rawget(_G, "TaxiRoute"..i)
        if tex then tex:Hide() end
    end
end
api("DrawOneHopLines", function()
    local count = 0
    for i=1, NumTaxiNodes() do
        if TaxiNodeGetType(i) == "REACHABLE" and TaxiIsDirectFlight(i) then
            count = count+1
            drawRoute(count, i, 1)
        end
    end
    trimRoutes(count)
    if count == 0 then
        UIErrorsFrame:AddMessage(ERR_TAXINOPATHS, 1, .1, .1, 1)
        HideUIPanel(TaxiFrame)
    end
end)
api("TaxiNodeOnButtonEnter", function(button)
    local index = button:GetID()
    local kind = TaxiNodeGetType(index)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:AddLine(TaxiNodeName(index), nil,nil,nil,true)
    if kind ~= "DISTANT" then
        for i=1, NumTaxiNodes() do
            if TaxiNodeGetType(i) == "DISTANT" then _G["TaxiButton"..i]:Hide() end
        end
    end
    if kind == "REACHABLE" then
        GameTooltip_AddMoneyLine(GameTooltip, TaxiNodeCost(index))
        local count = GetNumRoutes(index)
        for i=1,count do
            local slot = drawRoute(i, index, i)
            if slot and TaxiNodeGetType(slot) == "DISTANT" then _G["TaxiButton"..slot]:Show() end
        end
        trimRoutes(count)
    elseif kind == "UNREACHABLE" then
        taxiIcon(button, "Red", false)
        trimRoutes(0)
    elseif kind == "CURRENT" then
        GameTooltip:AddLine(TAXINODEYOUAREHERE, 1,1,1,true)
        DrawOneHopLines(button.parent)
    end
    GameTooltip:Show()
end)
api("TaxiNodeOnButtonLeave", function(button)
    GameTooltip:Hide()
    local kind = TaxiNodeGetType(button:GetID())
    if icons[kind] then taxiIcon(button, icons[kind], kind=="REACHABLE") end
end)
api("TaxiFrame_OnLoad", function(frame)
    frame:RegisterEvent("TAXIMAP_CLOSED")
    if not era then frame.InsetBg:SetHorizTile(false); frame.InsetBg:SetVertTile(false) end
end)
api("TaxiFrame_OnEvent", function(frame, event) if event == "TAXIMAP_CLOSED" then HideUIPanel(frame) end end)
put(nil, _G, "ShowTaxiMapFrame", function() ShowUIPanel(TaxiFrame) end, true)
api("TaxiFrame_OnShow", function(frame)
    PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
    if era then
        TaxiMerchant:SetText(UnitName("npc"))
        SetPortraitTexture(TaxiPortrait, "npc")
    else frame.TitleText:SetText(FLIGHT_MAP) end
    local map = era and TaxiMap or frame.InsetBg
    map:SetTexCoord(0,1,0,1)
    SetTaxiMap(map)
    nodes = {}
    local count = NumTaxiNodes()
    for i=1,count do
        local kind, key = TaxiNodeGetType(i), "TaxiButton"..i
        local button = rawget(_G, key) or CreateFrame("Button", key, TaxiRouteMap, "TaxiButtonTemplate")
        button:SetID(i)
        local x,y = TaxiNodePosition(i)
        if icons[kind] and x and y then
            x, y = x*(era and 316 or 580), (1-y)*(era and 352 or 580)
            local point = {x=x, y=y}
            nodes[i] = point
            for j=1,i-1 do
                local prev = nodes[j]
                if prev and (kind == "DISTANT" or TaxiNodeGetType(j) ~= "DISTANT") then
                    local dx, dy = x-prev.x, y-prev.y
                    local distance = math.sqrt(dx*dx + dy*dy)
                    if distance > 0 and distance < 18 then
                        point.x, point.y = prev.x + dx*18/distance, prev.y + dy*18/distance
                    end
                end
            end
            button:ClearAllPoints()
            button:SetPoint("CENTER", map, "BOTTOMLEFT", math.floor(point.x+.5), math.floor(point.y+.5))
            taxiIcon(button, icons[kind], kind=="REACHABLE")
            button:SetShown(kind ~= "DISTANT")
        else button:Hide() end
    end
    for i=count+1,NUM_TAXI_BUTTONS or 0 do _G["TaxiButton"..i]:Hide() end
    NUM_TAXI_BUTTONS = math.max(count, NUM_TAXI_BUTTONS or 0)
    DrawOneHopLines()
end)

-- CharacterFrame.lua uses the live PAPERDOLL_STATINFO callbacks for recycled rows.
put(nil, _G, "PaperDollStatTooltip", function(self)
    if not self.tooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tooltip)
    local c = NORMAL_FONT_COLOR
    if self.tooltip2 then GameTooltip:AddLine(self.tooltip2, c.r, c.g, c.b, true) end
    if self.tooltip3 then GameTooltip:AddLine(self.tooltip3, c.r, c.g, c.b, true) end
    GameTooltip:Show()
end)
-- Shared/MultiActionBars.lua. Defer binding until the entire set exists.
local bars
local function multiBars()
    if bars then return bars end
    local result = {}
    for i, key in ipairs({"MultiBarBottomLeft","MultiBarBottomRight","MultiBarRight","MultiBarLeft","MultiBar5","MultiBar6","MultiBar7"}) do
        if not _G[key] then return end
        local page = ({6,5,3,4,13,14,15})[i]
        result[page] = {bar=_G[key], visible=_G["MultiBar"..i.."_IsVisible"]}
    end
    bars = result
    return result
end
for i=1,7 do
    local setting = "PROXY_SHOW_ACTIONBAR_"..(i+1)
    put(nil, _G, "MultiBar"..i.."_IsVisible", function() return Settings.GetValue(setting) end, true)
end
api("IsNormalActionBarState", function() return MainActionBar:IsShown() end)
put(nil, _G, "MultiActionBar_Update", function()
    for page, entry in pairs(multiBars() or {}) do
        local enabled = entry.visible()
        if enabled ~= nil then
            local shown = enabled and IsNormalActionBarState()
            entry.bar:SetShown(shown)
            if shown then VIEWABLE_ACTION_BAR_PAGES[page] = nil else VIEWABLE_ACTION_BAR_PAGES[page] = 1 end
        end
    end
end, true)
api("MultiActionBar_GetBarForPage", function(page)
    local entries = multiBars()
    return entries and entries[page] and entries[page].bar or nil
end)

if era then return end
-- Load-on-demand panel bootstraps. A failed load must not open the panel.
for prefix, addon in pairs({FlightMap="FlightMap", ProfessionsFrame="Professions",
    ItemSocketingFrame="ItemSocketingUI", MatchCelebrationPartyPose="MatchCelebrationPartyPoseUI"}) do
    api(prefix.."_LoadUI", function() return LoadAddOnWithErrorHandling("Blizzard_"..addon) end)
end
api("ShowFlightMapFrame", function() if FlightMap_LoadUI() then ShowUIPanel(FlightMapFrame) end end)
api("ShowProfessionsFrame", function() if ProfessionsFrame_LoadUI() then ShowUIPanel(ProfessionsFrame) end end)
api("ShowItemSocketingFrame", function()
    if ItemSocketingFrame_LoadUI() then ItemSocketingFrame_Update(); ShowUIPanel(ItemSocketingFrame) end
end)
api("ShowMatchCelebrationPartyPoseFrame", function(id, won)
    if MatchCelebrationPartyPose_LoadUI() then
        MatchCelebrationPartyPoseFrame:LoadScreenByPartyPoseID(id, won)
        ShowUIPanel(MatchCelebrationPartyPoseFrame)
    end
end)
api("WarfrontsPartyPoseFrame_TryShow", function(map, winner)
    if WarfrontsPartyPose_LoadUI() then
        WarfrontsPartyPoseFrame:LoadScreen(map, winner)
        ShowUIPanel(WarfrontsPartyPoseFrame)
    end
end)
api("OpenPlayerSpellsToGlyphTarget", function(event, ...)
    if PlayerSpellsFrame_LoadUI() then
        PlayerSpellsUtil.OpenToSpellBookTab()
        PlayerSpellsFrame.SpellBookFrame:OnEvent(event, ...)
    end
end)
api("GameTooltip_ShowEventHyperlink", function(link)
    GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    GameTooltip:SetHyperlink(link)
end)
api("GameTooltip_HideEventHyperlink", function()
    if GameTooltip.tooltipData and GameTooltip.tooltipData.getterName == "GetHyperlink" then GameTooltip:Hide() end
end)

-- TraitUtil tries an exact tree, then the first registered predicate.
local trees, predicates = {}, {}
put("TraitUtil", TraitUtil, "RegisterTraitFrameCallbackByTreeID", function(id, fn) trees[id] = fn end)
put("TraitUtil", TraitUtil, "RegisterTraitFrameCallbackByPredicate", function(test, fn)
    predicates[#predicates+1] = {test, fn}
end)
put("TraitUtil", TraitUtil, "OpenTraitFrame", function(id)
    if trees[id] then trees[id](id); return end
    if C_DelvesUI.IsTraitTreeForCompanion(id) then ShowUIPanel(DelvesCompanionConfigurationFrame); return end
    for _, pair in ipairs(predicates) do
        if pair[1](id) then pair[2](id); return end
    end
    GenericTraitUI_LoadUI()
    GenericTraitFrame:SetTreeID(id)
    ShowUIPanel(GenericTraitFrame)
end)

local stat = {}
function stat:OnLoad()
    if STATFRAME_STATTEXT_FONT_OVERRIDE then self.Value:SetFontObject(STATFRAME_STATTEXT_FONT_OVERRIDE) end
end
function stat:OnEnter()
    if self.onEnterFunc then self:onEnterFunc() else PaperDollStatTooltip(self) end
end
inherit(stat, "CharacterStatFrameMixin CharacterStatFrameScrollBoxBaseElementMixin CharacterStatFrameScrollBoxIconElementMixin")
inherit({OnLoad=function(self) self.Title:SetText(self.titleText) end}, "CharacterStatFrameCategoryMixin")
inherit({Init=function(self, data) self.Title:SetText(data.name) end}, "CharacterStatFrameCategoryScrollBoxElementMixin")
inherit({OnLoad=function(self) self.ScrollBox:SetEdgeFadeLength(45) end}, "CharacterStatsPaneScrollBoxBaseMixin")
local function init(f, data)
    f.onEnterFunc, f.UpdateTooltip = nil, nil
    f.tooltip, f.tooltip2, f.tooltip3 = data.tooltip, data.tooltip2, data.tooltip3
    f.numericValue = data.numericValue
    f.Background:SetShown(data.statIndex % 2 == 1)
    if f.Icon then f.Icon:Hide() end
    if data.labelText then f.Label:SetText(string.format(STAT_FORMAT, data.labelText)) end
    if data.valueText then f.Value:SetText(data.valueText) end
    local info = data.name and PAPERDOLL_STATINFO[data.name]
    if info then
        f.numericValue = info.updateFunc(f, data.unit, data.id)
        if data.hideAt and data.hideAt == f.numericValue then data.shouldRemove = true end
    end
end
local function iconInit(f, data)
    init(f, data)
    if data.texture then f.Icon:SetTexture(data.texture)
    elseif data.atlas then f.Icon:SetAtlas(data.atlas, true)
    else return end
    if data.texture and data.textureCoordL and data.textureCoordR and data.textureCoordT and data.textureCoordB then
        f.Icon:SetTexCoord(data.textureCoordL, data.textureCoordR, data.textureCoordT, data.textureCoordB)
    else f.Icon:SetTexCoord(0, 1, 0, 1) end
    f.Icon:Show()
end
-- The local source environment has its own stat table and misses addon registrations.
for name, fn in pairs({CharacterStatFrameScrollBoxBaseElementMixin=init, CharacterStatFrameScrollBoxIconElementMixin=iconInit}) do
    if rawget(_G, name) then put(name, _G[name], "Init", fn, true) end
end
