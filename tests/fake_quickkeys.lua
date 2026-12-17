-- Blizzard_QuickKeybind/QuickKeybind.lua and XML, Blizzard_SharedXML/BindingUtil.lua,
-- Blizzard_Settings_Shared/Blizzard_Keybindings.lua. Both clients.
local st,installed,era=...
if not rawget(_G,"QuickKeybindFrameMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_quickkeys.lua"
            installed[#installed+1]=path
        end
    end
end
local function multiEffects(show)
    for _,page in ipairs({6,5,3,4,13,14,15}) do
        local bar=MultiActionBar_GetBarForPage(page)
        if bar then bar.QuickKeybindGlow:SetShown(show) end
    end
end
local function mainEffects(self,show)
    self.QuickKeybindBottomShadow:SetShown(show)
    self.QuickKeybindGlowSmall:SetShown(show)
    self.QuickKeybindGlowLarge:SetShown(show)
    self.QuickKeybindRightShadow:SetShown(MultiBarRight:IsShown() and show)
end
bind(nil,{KeybindFrames_InQuickKeybindMode=function() return QuickKeybindFrame and QuickKeybindFrame:IsShown() end,
    MultiActionBar_SetAllQuickKeybindModeEffectsShown=multiEffects})
bind("MainActionBarMixin",{SetQuickKeybindModeEffectsShown=mainEffects})

-- KeybindListener is a frame. Its pending action survives ignored inputs and
-- screenshot keys. Accepted inputs restore the other slot before reporting.
local listener={}
function listener:OnKeyDown(key) self:ProcessInput(key) end
listener.OnGamePadButtonDown=listener.OnKeyDown
function listener:OnClick() end
function listener:OnMouseWheel(delta) self:OnKeyDown(delta>0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end
function listener:OnForwardMouseWheel(delta)
    if not self:IsListening() then return false end
    self:OnMouseWheel(delta)
    return true
end
function listener:SetListening(active)
    for _,script in ipairs({"OnKeyDown","OnGamePadButtonDown","OnClick","OnMouseWheel"}) do
        self:SetScript(script,active and self[script] or nil)
    end
end
function listener:IsListening() return self.pending~=nil end
function listener:StartListening(action,slot)
    self.pending={action=action,slotIndex=slot}
    self:SetListening(true)
    EventRegistry:TriggerEvent("KeybindListener.StartedListening",action,slot)
end
function listener:StopListening()
    local pending=self.pending
    if not pending then return end
    self.pending=nil
    self:SetListening(false)
    EventRegistry:TriggerEvent("KeybindListener.StoppedListening",pending.action,pending.slotIndex)
end
function listener:UnbindKey(key,action)
    local context=C_KeyBindings.GetBindingContextForAction(action)
    local old=GetBindingAction(key,nil,context)
    local conflict
    if old~="" and old~=action then
        local a,b=GetBindingKey(old,nil,context)
        if a==key and b then conflict=1
        elseif (not a or a==key) and (not b or b==key) then conflict=2 end
    end
    SetBinding(key,nil,context)
    return conflict==nil,conflict,old
end
function listener:ClearActionPrimaryBinding()
    if not self.pending then return end
    local action=self.pending.action
    local context=C_KeyBindings.GetBindingContextForAction(action)
    local a,b=GetBindingKey(action,nil,context)
    if a then SetBinding(a,nil,context) end
    if b then SetBinding(b,action,context) end
end
function listener:SetBinding(key,action,previous)
    local context=C_KeyBindings.GetBindingContextForAction(action)
    if SetBinding(key,action,context) then return true end
    if previous then SetBinding(previous,action,context) end
    return false
end
function listener:RebindKeysInOrder(key,slot,action,...)
    local success=true
    for i=1,select("#",...) do
        local previous=select(i,...)
        local nextKey=i==slot and key or previous
        if nextKey and not self:SetBinding(nextKey,action,previous) then success=false end
    end
    return success
end
function listener:ProcessInput(input)
    local pending=self.pending
    if not pending then return false end
    local current=GetBindingFromClick(input)
    if current=="SCREENSHOT" then RunBinding(current); return false end
    if input=="ESCAPE" and current=="TOGGLEGAMEMENU" then self:StopListening();return false end
    local key=GetConvertedKeyOrButton(input)
    if IsKeyPressIgnoredForBinding(key) then return false end
    self:StopListening()
    local action=pending.action
    local context=C_KeyBindings.GetBindingContextForAction(action)
    local a,b=GetBindingKey(action,nil,context)
    if a then SetBinding(a,nil,context) end
    if b then SetBinding(b,nil,context) end
    local chord=CreateKeyChordStringUsingMetaKeyState(key)
    local clear,slot,old=self:UnbindKey(chord,action)
    local bound=self:RebindKeysInOrder(chord,pending.slotIndex,action,a,b)
    if not clear then EventRegistry:TriggerEvent("KeybindListener.UnbindFailed",action,old,slot)
    elseif bound then EventRegistry:TriggerEvent("KeybindListener.RebindSuccess",action)
    else EventRegistry:TriggerEvent("KeybindListener.RebindFailed",action) end
    return true
end
function listener:Commit() SaveBindings(GetCurrentBindingSet()) end
function listener:ResetBindingsToDefault()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    self:StopListening()
    LoadBindings(Enum.BindingSet.Default)
    self:Commit()
end

local button,panel={},{}
local enabled,disabled="QuickKeybindFrame.QuickKeybindModeEnabled","QuickKeybindFrame.QuickKeybindModeDisabled"
function button:QuickKeybindButtonOnShow()
    EventRegistry:RegisterCallback(enabled,self.UpdateMouseWheelHandler,self)
    EventRegistry:RegisterCallback(disabled,self.UpdateMouseWheelHandler,self)
    self:UpdateMouseWheelHandler()
end
function button:QuickKeybindButtonOnHide()
    -- Both clients pass the method rather than the owner on hide.
    EventRegistry:UnregisterCallback(enabled,self.UpdateMouseWheelHandler)
    EventRegistry:UnregisterCallback(disabled,self.UpdateMouseWheelHandler)
end
function button:QuickKeybindButtonOnClick(key)
    if KeybindFrames_InQuickKeybindMode() and key~="LeftButton" and key~="RightButton" then QuickKeybindFrame:OnKeyDown(key) end
end
function button:QuickKeybindButtonOnEnter()
    if not KeybindFrames_InQuickKeybindMode() then return end
    QuickKeybindFrame:SetSelected(self.commandName,self)
    self:QuickKeybindButtonSetTooltip()
    self.oldUpdateScript=self:GetScript("OnUpdate")
    self:SetScript("OnUpdate",self.QuickKeybindButtonOnUpdate)
    self.changedUpdateScript=true
    self.QuickKeybindHighlightTexture:SetAlpha(1)
end
function button:QuickKeybindButtonOnLeave()
    if KeybindFrames_InQuickKeybindMode() then
        QuickKeybindFrame:SetSelected(nil,nil)
        self.QuickKeybindHighlightTexture:SetAlpha(.5)
    end
    QuickKeybindTooltip:Hide()
    if self.changedUpdateScript then
        self:SetScript("OnUpdate",self.oldUpdateScript)
        self.changedUpdateScript=nil
    end
end
function button:QuickKeybindButtonOnMouseWheel(delta)
    if KeybindFrames_InQuickKeybindMode() then QuickKeybindFrame:OnMouseWheel(delta) end
end
function button:UpdateMouseWheelHandler()
    local wheel=self:GetScript("OnMouseWheel")
    if KeybindFrames_InQuickKeybindMode() then
        if not wheel then self:SetScript("OnMouseWheel",self.QuickKeybindButtonOnMouseWheel) end
    elseif wheel==self.QuickKeybindButtonOnMouseWheel then self:SetScript("OnMouseWheel",nil) end
end
function button:DoModeChange(active)
    self.QuickKeybindHighlightTexture:SetShown(active)
    if active then self.QuickKeybindHighlightTexture:SetAtlas(self.quickKeybindHighlightAtlas or "UI-HUD-ActionBar-IconFrame-Mouseover") end
end
-- Measured GetBindingName has no row for most commands. BindingUtil falls
-- back to the localized label and then to the command name itself.
local function bindingName(command)
    return GetBindingName(command) or _G["BINDING_NAME_"..command] or command
end
function button:QuickKeybindButtonSetTooltip(above)
    if not self.commandName or not KeybindFrames_InQuickKeybindMode() then return end
    local t,p=QuickKeybindTooltip,self:GetParent()
    if above then t:SetOwner(GameTooltip,"ANCHOR_TOP",0,10)
    elseif p==MultiBarBottomRight or p==MultiBarLeft or p==MultiBarRight then t:SetOwner(self,"ANCHOR_LEFT")
    else t:SetOwner(self,"ANCHOR_RIGHT") end
    GameTooltip_AddHighlightLine(t,bindingName(self.commandName))
    local key=GetBindingKeyForAction(self.commandName)
    if key then GameTooltip_AddInstructionLine(t,key)
    else GameTooltip_AddErrorLine(t,NOT_BOUND) end
    GameTooltip_AddNormalLine(t,key and ESCAPE_TO_UNBIND or PRESS_KEY_TO_BIND)
    t:Show()
end
function button:QuickKeybindButtonOnUpdate()
    local p=self:GetParent()
    if (p==MultiBarLeft or p==MultiBarRight) and QuickKeybindTooltip:IsShown() and GameTooltip:IsShown()
        and QuickKeybindTooltip:GetBottom()<GameTooltip:GetTop()+10 then self:QuickKeybindButtonSetTooltip(true) end
end
bind("QuickKeybindButtonTemplateMixin",button)

function panel:OnLoad()
    self.CancelButton:SetText(CANCEL)
    self.CancelButton:SetScript("OnClick",function() self:CancelBinding() end)
    self.OkayButton:SetText(OKAY)
    self.OkayButton:SetScript("OnClick",function() KeybindListener:Commit();HideUIPanel(self) end)
    self.DefaultsButton:SetText(RESET_TO_DEFAULT)
    self.DefaultsButton:SetScript("OnClick",function() StaticPopup_Show("CONFIRM_RESET_TO_DEFAULT_KEYBINDINGS") end)
    local check=self.UseCharacterBindingsButton
    check.Text:SetText(HIGHLIGHT_FONT_COLOR_CODE..CHARACTER_SPECIFIC_KEYBINDINGS..FONT_COLOR_CODE_CLOSE)
    check:SetScript("OnClick",function(b) Settings.TryChangeBindingSet(b) end)
    Settings.SetOnValueChangedCallback("PROXY_CHARACTER_SPECIFIC_BINDINGS",self.OnCharacterBindingsChanged,self)
    for _,event in ipairs({"UnbindFailed","RebindFailed","RebindSuccess"}) do
        EventRegistry:RegisterCallback("KeybindListener."..event,self["OnKeybind"..event],self)
    end
end
function panel:OnCharacterBindingsChanged(_,value) self.UseCharacterBindingsButton:SetChecked(value) end
function panel:OnShow()
    self.UseCharacterBindingsButton:SetChecked(GetCurrentBindingSet()==Enum.BindingSet.Character)
    self:ClearOutputText()
    self.mouseOverButton=nil
    if not era then EventRegistry:TriggerEvent(enabled) end
    ActionButtonUtil.ShowAllActionButtonGrids()
    ActionButtonUtil.ShowAllQuickKeybindButtonHighlights()
    ExtraActionBar_ForceShowIfNeeded()
end
function panel:OnHide()
    EventRegistry:TriggerEvent(disabled)
    if not EditModeManagerFrame:ShowIfActive() and not GameMenuFrame:IsShown() then SettingsPanel:Open() end
    ActionButtonUtil.HideAllActionButtonGrids()
    ActionButtonUtil.HideAllQuickKeybindButtonHighlights()
    ExtraActionBar_CancelForceShow()
end
function panel:CancelBinding()
    LoadBindings(GetCurrentBindingSet())
    KeybindListener:StopListening()
    HideUIPanel(self)
end
function panel:SetSelected(command,b)
    self.mouseOverButton=b
    if command==nil then KeybindListener:StopListening() else KeybindListener:StartListening(command,1) end
end
local function reselect(self)
    local b=self.mouseOverButton
    if b then
        b:QuickKeybindButtonSetTooltip()
        KeybindListener:StartListening(b.commandName,1)
    end
end
function panel:OnKeyDown(key)
    local active=KeybindListener:IsListening()
    -- Both client scripts test only the first menu key.
    if key==GetBindingKey("TOGGLEGAMEMENU") and not active then self:CancelBinding()
    elseif key=="ESCAPE" and active then KeybindListener:ClearActionPrimaryBinding()
    else KeybindListener:OnKeyDown(key) end
    reselect(self)
end
function panel:OnMouseWheel(delta) KeybindListener:OnMouseWheel(delta); reselect(self) end
function panel:SetOutputText(text) self.OutputText:SetText(text) end
function panel:ClearOutputText() self.OutputText:SetText(nil) end
function panel:OnKeybindUnbindFailed(_,old,slot)
    local fmt=slot==1 and PRIMARY_KEY_UNBOUND_ERROR or KEY_UNBOUND_ERROR
    self:SetOutputText(fmt:format(bindingName(old)))
end
function panel:OnKeybindRebindFailed() self:SetOutputText(KEYBINDINGFRAME_MOUSEWHEEL_ERROR) end
function panel:OnKeybindRebindSuccess() self:SetOutputText(KEY_BOUND) end
function panel:OnDragStart() self:StartMoving() end
function panel:OnDragStop() self:StopMovingOrSizing() end
bind("QuickKeybindFrameMixin",panel)
-- Census frames lack the XML script links and initial hidden state.
if KeybindListener then Mixin(KeybindListener,listener) end
if MainActionBar then MainActionBar.SetQuickKeybindModeEffectsShown=MainActionBarMixin.SetQuickKeybindModeEffectsShown end
local frame=QuickKeybindFrame
if frame and rawget(frame,"CancelButton") then
    frame:Hide()
    Mixin(frame,QuickKeybindFrameMixin)
    frame:OnLoad()
    for _,script in ipairs({"OnShow","OnHide","OnKeyDown","OnMouseWheel","OnDragStart","OnDragStop"}) do
        frame:SetScript(script,frame[script])
    end
    frame:SetScript("OnGamePadButtonDown",frame.OnKeyDown)
end

-- Blizzard_Settings_Shared/Blizzard_SettingsPanel.lua. Quick mode temporarily
-- closes the settings panel and reopens it when neither other panel owns focus.
local settings={}
function settings:Open()
    self:WipeModifiedTable()
    ShowUIPanel(SettingsPanel)
    if not SettingsAddonLoaded then C_AddOns.LoadAddOn("Blizzard_Settings") end
end
function settings:Close(skip)
    if self:HasUnappliedSettings() then StaticPopup_Show("GAME_SETTINGS_CONFIRM_DISCARD")
    else self:ExitWithCommit(skip) end
end
function settings:ExitWithCommit(skip)
    self:Commit(true)
    if skip then HideUIPanel(self) else self:TransitionBackOpeningPanel() end
end
function settings:TransitionBackOpeningPanel()
    HideUIPanel(self)
    if not C_Glue.IsOnGlueScreen() and not EditModeManagerFrame:ShowIfActive() then ToggleGameMenu() end
end
bind("SettingsPanelMixin",settings)
if SettingsPanel then
    for k in pairs(settings) do
        if not rawget(SettingsPanel,k) then SettingsPanel[k]=SettingsPanelMixin[k] end
    end
end
