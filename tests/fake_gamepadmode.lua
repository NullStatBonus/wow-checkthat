-- Forever Blizzard_StaticPopup/StaticPopupGamepad.lua and Blizzard_GamepadSharedUtility/FrameControlsManager.lua.
local st,installed,era=...
if era or not GamepadMode or not GamepadFrameControlsManagerMixin or not GamepadPopupHandler then return end
local function bind(name,target,methods,previous)
    for k,v in pairs(methods) do
        local path=name.."."..k
        if st.generated[path] and (previous or target)[k]==st.generated[path] then
            if not previous then target[k]=v end
            st.generated[path],st.installedFrom[path]=nil,"fake_gamepadmode.lua"
            installed[#installed+1]=path
        end
    end
end
local mode,p,m=GamepadMode,{},{}
local function index(list,f)
    for i,v in ipairs(list) do if v==f then return i end end
end
local function call(f,key,...)
    if f and f[key] then return f[key](f,...) end
end
local keys={GAMEPAD_FACE_BOTTOM,GAMEPAD_FACE_RIGHT,GAMEPAD_FACE_LEFT,GAMEPAD_FACE_TOP,GAMEPAD_DPAD_BOTTOM}
local function click(d,key)
    local i=index(keys,key)
    local b=i and call(d,i==5 and "GetExtraButton" or "GetButton"..i)
    if b and b:IsShown() and b:IsEnabled() then b:Click() end
end
local function update(d)
    local shown=InputUtil.IsGamepadUIEnabled() and d:IsShown()
    d:SetAlpha(shown and not d.gamepadFocused and .5 or 1)
    for _,icon in pairs(d.gamepadIcons) do mode.SetGamepadIconShown(icon,shown and d.gamepadFocused or false) end
end
function p:UpdateVisiblePopups() for _,d in ipairs(self.visiblePopups) do update(d) end end
function p:IsStaticPopupShowing() return #self.visiblePopups>0 end
function p:EnableBindings() mode.ActivateBindingGroup(self.gamepadBindings) end
function p:DisablePopupBindings() mode.DeactivateBindingGroup(self.gamepadBindings) end
function p:FocusPopup(d)
    if not self:IsStaticPopupShowing() or not d then return end
    self.activePopup,d.gamepadFocused=d,true
    self:UpdateVisiblePopups()
    self:EnableBindings()
    d:OnGainGamepadFocus()
end
function p:ClearFocus()
    if self.activePopup then
        self.activePopup.gamepadFocused=false
        if self.activePopup.hideOnEscape then StaticPopup_EscapePressed() end
        call(self.activePopup,"OnLoseGamepadFocus")
        self.activePopup=nil
    end
    self:UpdateVisiblePopups()
    self:DisablePopupBindings()
end
function p:TryClickOrHoldButton(key,down)
    -- This build has an empty hold map.
    if self.activePopup and down then click(self.activePopup,key) end
end
function p:InitializeBindings()
    local g=mode.CreateBindingGroup("GamepadPopupHandlerBindings")
    g:BlockEverything()
    for _,key in ipairs(keys) do
        g:AddFunctionBinding(key,function(down) self:TryClickOrHoldButton(key,down) end,GAMEPAD_BUTTON_ANY_DOWN_OR_UP)
    end
    self.gamepadBindings=g
end
local function onUpdate(d,elapsed)
    for k,v in pairs(d.gamepadHoldButtons or {}) do
        v.holdTimeLeft=v.holdTimeLeft-elapsed
        if v.holdTimeLeft<=0 then d.gamepadHoldButtons[k]=nil click(d,k)
        else d.gamepadIcons[k]:SetAlpha(v.holdTimeLeft/v.holdTime) end
    end
end
function p:InitializePopup(d)
    if not d.gamepadPopupInitialized then
        d.gamepadIcons=d.gamepadIcons or {}
        for i,k in ipairs(keys) do
            if not d.gamepadIcons[k] then
                d.gamepadIcons[k]=mode.AddGamepadIconToButton(i==5 and d.ExtraButton or d["GetButton"..i](d),k)
            end
        end
        d.useCustomNavigation,d.gamepadPopupInitialized,d.gamepadHoldButtons=true,true,{}
        d.FocusGamepad=function() self:FocusPopup(d) end
        d.UnfocusGamepad=function() self:ClearFocus() end
    end
    local info=d.dialogInfo
    if not info.gamepadPopupInitialized then
        if info.OnUpdate then hooksecurefunc(info,"OnUpdate",onUpdate) else info.OnUpdate=onUpdate end
        info.gamepadPopupInitialized=true
    end
end
local deleting={DELETE_ITEM=true,DELETE_QUEST_ITEM=true,DELETE_GOOD_ITEM=true,DELETE_GOOD_QUEST_ITEM=true}
function p:TrackPopupFrames()
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterGamepadInit(self,function()
        PopupEventManager:RegisterCallback("PopupOpened",function(_,d)
            self:InitializePopup(d)
            table.insert(self.visiblePopups,d)
            for _,icon in pairs(d.gamepadIcons) do icon:SetAlpha(1) end
            if deleting[d.which] then SmartNavigation:SetItemToBeDeleted(GetCursorInfo()) end
            mode.FrameControlsManager:HandlePopupShown(d)
            self:UpdateVisiblePopups()
        end,self)
        PopupEventManager:RegisterCallback("PopupClosed",function(_,d)
            local i=index(self.visiblePopups,d)
            if i then update(d) table.remove(self.visiblePopups,i) end
            if deleting[d.which] then SmartNavigation:ClearItemToBeDeleted() end
            if self.activePopup==d then self:ClearFocus() end
            self:UpdateVisiblePopups()
            local manager=mode.FrameControlsManager
            if manager:IsFrameSuspended() then manager:UnsuspendFrame() end
            manager:HandlePopupHide(d)
        end,self)
    end)
    InputUtil.RegisterGamepadUninit(self,function()
        PopupEventManager:UnregisterCallback("PopupOpened",self)
        PopupEventManager:UnregisterCallback("PopupClosed",self)
    end)
end
function p:Init()
    self.visiblePopups,self.activePopup={},nil
    self:TrackPopupFrames()
    mode.PopupHandler=self
    self:InitializeBindings()
end

for _,row in ipairs({
    {"SkipFrameDeactivation","ReenableFrameDeactivation","skipFrameDeactivation"},
    {"SkipGamepadAutoFocus","ReenableGamepadAutoFocus","skipGamepadAutoFocus"},
    {"DisableFrameFocusPagingWhenFocused","ReenableFrameFocusPagingWhenFocused","disableFrameFocusPagingWhenFocused"},
    {"DismissOnUnfocus","DisableDismissOnUnfocus","dismissOnUnfocus"},
    {"ReturnToPlayerControl","DisableReturnToPlayerControl","returnToPlayerControl"},
    {"UseCustomNavigation","DisableCustomNavigation","useCustomNavigation"},
}) do
    m[row[1]]=function(_,f) f[row[3]]=true end
    m[row[2]]=function(_,f) f[row[3]]=nil end
end
function m:AddToFrameGroup(f,key) f.FrameControlManagerGroup=key end
function m:ClearFromAllFrameGroups(f) f.FrameControlManagerGroup=nil end
function m:ResetVars()
    self.shownFrames,self.isPopupFrame,self.popupReturnFrames={},{},{}
    self.focusedFrame,self.prevFrame,self.nextFrame,self.topSuspendedFrame,self.isUIFocused=nil,nil,nil,nil,false
end
function m:UninitializeGamepad() self:ResetVars() end
function m:RegisterForTransitions()
    InputUtil.RegisterForHighPrioInterfaceTransitions(self,nil)
    InputUtil.RegisterGamepadUninit(self,function() self:UninitializeGamepad() end)
end
function m:GetShownFrameCount() return #self.shownFrames end
function m:GetActiveFrame() return self.focusedFrame end
function m:ToggleFrameControls(enable)
    local toggle=enable and mode.ActivateBindingGroup or mode.DeactivateBindingGroup
    toggle(self.gamepadBindings)
end
local function check(self)
    self:ToggleFrameControls(self.isUIFocused and #self.shownFrames>0 and self.focusedFrame
        and not self.focusedFrame.disableFrameFocusPagingWhenFocused)
end
function m:SetFallThroughCatcherActive(active)
    if self.fallThroughCatcherActive==active then return end
    local toggle=active and mode.ActivateBindingGroup or mode.DeactivateBindingGroup
    toggle(self.gamepadFallthroughCatcherBindings)
    self.fallThroughCatcherActive=active
end
function m:ClearAllJumpHints()
    for _,f in ipairs(self.shownFrames) do
        call(f,"HideLeftJumpHint")
        call(f,"HideRightJumpHint")
        call(f,"HideFocusJumpHint")
    end
end
function m:RefreshJumpHints()
    self:ClearAllJumpHints()
    if call(GamepadRadial,"IsShown") then return end
    local f=not self.isUIFocused and mode.PopupHandler.visiblePopups[1] or self.focusedFrame
    if not f or f.disableFrameFocusPagingWhenFocused then return end
    if not self.isUIFocused then call(f,"ShowFocusJumpHint") end
    local i=assert(index(self.shownFrames,f),"Frame is not tracked by FrameControlsManager")
    call(self.shownFrames[i-1],self.isUIFocused and "ShowLeftJumpHint" or "HideLeftJumpHint")
    call(self.shownFrames[i+1],self.isUIFocused and "ShowRightJumpHint" or "HideRightJumpHint")
end
function m:RefreshGamepadCursorHovering() C_GamePad.SetAllowHoverEventsWithFreeLook(not self.isUIFocused) end
function m:RefreshFocus()
    self:RefreshGamepadCursorHovering()
    self:RefreshJumpHints()
    EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
end
local function unfocus(self,clear)
    local f=self.focusedFrame
    call(f,"UnfocusGamepad")
    call(f,"EndFocus")
    if clear and f==self.focusedFrame then self.focusedFrame=nil end
end
local function activate(f)
    if f.useCustomNavigation then SmartNavigation:Hide()
    else SmartNavigation:ActivateBinding() SmartNavigation:HandlePanelOpen(f) end
    call(f,"FocusGamepad")
    call(f,"StartFocus")
end
function m:FocusFrame(f)
    if not index(self.shownFrames,f) or not f:IsShown() then return false end
    if f==self.focusedFrame then
        if not self.isUIFocused then self:SetUIFocusState(true) end
        return true
    end
    if not f.skipFrameDeactivation then unfocus(self,true) end
    if mode.ResetModifiers then mode.ResetModifiers() end
    self.isUIFocused,self.focusedFrame=true,f
    activate(f)
    self:RefreshFocus()
    return true
end
local function move(self,delta)
    local i=index(self.shownFrames,self.focusedFrame)
    if not i or not self.shownFrames[i+delta] then return false end
    self.focusedFrame.returnToPlayerControl=false
    return self:FocusFrame(self.shownFrames[i+delta])
end
function m:FocusNextFrame() return move(self,1) end
function m:FocusPreviousFrame() return move(self,-1) end
function m:FocusFirstFrameShown()
    if self.focusedFrame and self.focusedFrame.useCustomNavigation then return end
    if self.isUIFocused and self.shownFrames[1] then self:FocusFrame(self.shownFrames[1]) end
end
local function less(a,b)
    local x,y=GetScaledCenter(a)
    local u,v=GetScaledCenter(b)
    return x<u or x==u and y>v
end
function m:FrameShown(f,popup,focus)
    if not InputUtil.IsGamepadUIEnabled() then return end
    call(RaidTargetingFreeSelection,"SetActive",false)
    if not f then return false end
    assert(type(f)=="table","Param frame is of wrong type")
    if index(self.shownFrames,f) then return false end
    table.insert(self.shownFrames,f)
    table.sort(self.shownFrames,less)
    if popup then self.isPopupFrame[f]=true end
    self.isUIFocused=self.isUIFocused or not popup or not f.skipGamepadAutoFocus
    if self.isUIFocused then
        if focus==nil then focus=true end
        if type(focus)=="function" then focus=focus() end
        if popup then
            focus=not f.skipGamepadAutoFocus
            if focus then self:UnsuspendAllFrames() end
        end
        if focus then self:SetFallThroughCatcherActive(true) self:FocusFrame(f) end
        check(self)
    else self.focusedFrame=f end
    self.focusedFrame=self.focusedFrame or f
    self:RefreshFocus()
    return true
end
local function restore(self,f,prior)
    if self.isUIFocused and not f.returnToPlayerControl and prior and self:FocusFrame(prior) then return end
    if f.FrameControlManagerGroup then
        for _,v in ipairs(self.shownFrames) do
            if v.FrameControlManagerGroup==f.FrameControlManagerGroup and self:FocusFrame(v) then return end
        end
    end
    local first=self.shownFrames[1]
    if f.returnToPlayerControl and self.isUIFocused then
        unfocus(self,true)
        if first then self.focusedFrame=first end
        self:SetUIFocusState(false)
    elseif first and not self.isUIFocused then self.focusedFrame=first
    elseif not first or not self:FocusFrame(first) then unfocus(self,true) end
end
function m:FrameHidden(f)
    if not InputUtil.IsGamepadUIEnabled() then return end
    if not f then return false end
    assert(type(f)=="table","Param frame is of wrong type")
    local i=index(self.shownFrames,f)
    if not i then return false end
    local prior=self.popupReturnFrames[f]
    self.popupReturnFrames[f],self.isPopupFrame[f]=nil,nil
    table.remove(self.shownFrames,i)
    if f==self.focusedFrame then restore(self,f,prior) end
    if #self.shownFrames==0 then
        self:SetFallThroughCatcherActive(false)
        SmartNavigation:Hide()
        self.isUIFocused=false
    end
    check(self)
    self:RefreshFocus()
    if #self.shownFrames==0 and SpellCanTargetItem() then SpellStopTargeting() end
    return true
end
function m:HandlePopupShown(f)
    local prior
    if self.isUIFocused and not f.skipGamepadAutoFocus then
        prior=self.focusedFrame
        if prior and Menu.IsMenuProxy(prior) then prior=self.topSuspendedFrame or prior end
    end
    if self:FrameShown(f,true) then self.popupReturnFrames[f]=prior end
    if self.isUIFocused then check(self) end
end
function m:HandlePopupHide(f) self:FrameHidden(f) end
function m:HideActiveFrames()
    for _,f in ipairs({unpack(self.shownFrames)}) do if not self.isPopupFrame[f] then HideUIPanel(f) end end
end
function m:SetUIFocusState(on)
    if on and not self.isUIFocused then
        if #self.shownFrames==0 then UIErrorsFrame:AddExternalErrorMessage(ERROR_NO_FRAME_TO_FOCUS) return end
        call(GamepadRadial,"Hide")
        self:SetFallThroughCatcherActive(true)
        self.isUIFocused=true
        self.focusedFrame=mode.PopupHandler.visiblePopups[1] or self.focusedFrame
        activate(self.focusedFrame)
        check(self)
    elseif not on and self.isUIFocused then
        local f=self.focusedFrame
        if f then
            local top,parent=GetAppropriateTopLevelParent(),f
            while parent do
                if parent==top and parent.disallowGamepadUnfocus then return end
                parent=parent:GetParent()
            end
            if f.dismissOnUnfocus then
                if not call(f,"SmartNavigationCloseHandler") then HideUIPanel(f) end
                if self:IsFrameSuspended() then self:UnsuspendFrame() end
            end
        end
        self.isUIFocused=on
        mode.PopupHandler:UpdateVisiblePopups()
        unfocus(self,false)
        check(self)
        self:SetFallThroughCatcherActive(false)
        SmartNavigation:Hide()
    end
    self:RefreshFocus()
end
function m:ToggleUIFocus() self:SetUIFocusState(not self.isUIFocused) end
function m:OnGlobalRegionMouseDown(region)
    if not region and self.isUIFocused and not GetCursorInfo() then self:SetUIFocusState(false) end
    local f=region
    while f do
        if self:FocusFrame(f) then SmartNavigation:TrySelectButton(region) break end
        f=f:GetParent()
    end
end
function m:SuspendFrame()
    local f=self.focusedFrame
    if not f then return false end
    f.suspendedButton=SmartNavigation:GetCurrentButton()
    local top=self.topSuspendedFrame
    local prior=top
    while prior and prior~=f do prior=prior.unsuspendToFrame end
    if prior then
        while top~=f do top.unsuspendToFrame,top=nil,top.unsuspendToFrame end
    else f.unsuspendToFrame=top end
    self.topSuspendedFrame=f
    return true
end
function m:SuspendFrameWithFooter()
    if self:SuspendFrame() and not GamepadSharedUtility.IsSuspendFooterShown() then
        GamepadSharedUtility.ShowSuspendFooterOnFrame(self.topSuspendedFrame)
    end
end
function m:UnsuspendFrame()
    local f=self.topSuspendedFrame
    if not f then return end
    local button,prior=f.suspendedButton,f.unsuspendToFrame
    if GamepadSharedUtility.IsSuspendFooterShown() and not prior and not GamepadSharedUtility.IsSuspendFooterLocked() then
        GamepadSharedUtility.HideSuspendFooter()
    end
    call(f,"LockInFocus",false)
    local focused=self.isUIFocused and self:FocusFrame(f) or false
    if focused then SmartNavigation:SelectButton(button) end
    self.topSuspendedFrame=prior
    return focused
end
function m:UnsuspendAllFrames() while self:IsFrameSuspended() do self:UnsuspendFrame() end end
function m:IsFrameSuspended() return self.topSuspendedFrame~=nil end
function m:GetSuspendedFrame() return self.topSuspendedFrame end
function m:IsSuspendedFrame(f) return self.topSuspendedFrame==f end
function m:GetSuspendedButton() return self.topSuspendedFrame and self.topSuspendedFrame.suspendedButton end
function m:Init()
    GamepadPopupHandler:Init()
    self:ResetVars()
    self.gamepadBindings=mode.CreateBindingGroup("FrameControlsManagerBindings")
    self.gamepadBindings:AddFunctionBinding(GAMEPAD_TRIGGER_RIGHT,function() self:FocusNextFrame() check(self) end)
    self.gamepadBindings:AddFunctionBinding(GAMEPAD_TRIGGER_LEFT,function() self:FocusPreviousFrame() check(self) end)
    self.gamepadFallthroughCatcherBindings=mode.CreateBindingGroup("FrameControlsManagerFallthroughCatcherBindings")
    self.gamepadFallthroughCatcherBindings:BlockDpadAndFaceButtons()
    for _,key in ipairs({"ShowUIPanel","HideUIPanel","ForcePanelHide"}) do
        EventRegistry:RegisterCallback("UIParentPanelManager."..key,function(_,f)
            if f then
                if key=="ShowUIPanel" then self:FrameShown(f) else self:FrameHidden(f) end
            end
        end,self)
    end
    EventRegistry:RegisterCallback("ContainerFrame.OpenBag",function() self:FrameShown(ContainerFrameCombinedBags) end,self)
    EventRegistry:RegisterCallback("ContainerFrame.CloseBag",function() self:FrameHidden(ContainerFrameCombinedBags) end,self)
    EventRegistry:RegisterFrameEventAndCallback("GLOBAL_REGION_MOUSE_DOWN",self.OnGlobalRegionMouseDown,self)
    EventRegistry:RegisterCallback("MenuProxy.OnShow",function(_,menu)
        if not InputUtil.IsGamepadUIEnabled() then return end
        menu.SmartNavigationCloseHandler=function() menu:Close() return true end
        self:SkipGamepadAutoFocus(menu)
        self:DismissOnUnfocus(menu)
        self:SuspendFrame()
        SmartNavigation:SuspendCursor(false)
        self:FrameShown(menu)
    end,self)
    EventRegistry:RegisterCallback("MenuProxy.OnClose",function(_,menu)
        if not InputUtil.IsGamepadUIEnabled() then return end
        if self.focusedFrame==menu then self:UnsuspendFrame() end
        self:FrameHidden(menu)
        SmartNavigation:HandlePanelClose(menu)
    end,self)
    self:RegisterForTransitions()
    self:RefreshFocus()
    return self
end
bind("GamepadPopupHandler",GamepadPopupHandler,p)
bind("GamepadFrameControlsManagerMixin",GamepadFrameControlsManagerMixin,m)
bind("GamepadMode.FrameControlsManager",mode.FrameControlsManager,m)
local popup,bindings=mode.PopupHandler,GamepadPopupHandler.gamepadBindings
mode.FrameControlsManager:Init()
-- Init publishes aliases for the popup handler and its shared binding group.
bind("GamepadMode.PopupHandler",mode.PopupHandler,p,popup)
bind("GamepadPopupHandler.gamepadBindings",GamepadPopupHandler.gamepadBindings,GamepadPopupHandler.gamepadBindings,bindings)
