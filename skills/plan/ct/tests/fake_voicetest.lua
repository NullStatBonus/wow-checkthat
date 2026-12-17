-- Blizzard_SettingsDefinitions_Shared/Audio and Blizzard_Settings_Shared/Blizzard_Keybindings.
-- Blizzard_FrameXML/CustomBinding{Handler,Manager} and Blizzard_SharedXML/{CustomBindingButtonMixin,BindingUtil}.
local st,installed,era=...
if not rawget(_G,"VoiceTestMicrophoneMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_voicetest.lua"
            installed[#installed+1]=path
        end
    end
end
local mic,push={},{}
function mic:OnLoad()
    SettingsListElementMixin.OnLoad(self)
    Mixin(self.Tooltip,DefaultTooltipMixin)
    self.Tooltip:SetScript("OnEnter",self.Tooltip.OnEnter)
    self.Tooltip:SetScript("OnLeave",self.Tooltip.OnLeave)
    self.VUMeter.Status:SetMinMaxValues(0,1)
    self.VUMeter.Status:SetValue(0)
    self.ToggleTest:SetScript("OnClick",function() self:ToggleTesting(); self:UpdateTestButton() end)
end
local events={"ADDONS_UNLOADING","VOICE_CHAT_AUDIO_CAPTURE_ENERGY"}
if not era then events[3]="VOICE_CHAT_AUDIO_CAPTURE_STOPPED" end
function mic:Init(i)
    SettingsListElementMixin.Init(self,i)
    for _,event in ipairs(events) do self:RegisterEvent(event) end
end
function mic:Release()
    SettingsListElementMixin.Release(self)
    for _,event in ipairs(events) do self:UnregisterEvent(event) end
end
function mic:EvaluateState() end
st.clientHooks["VoiceTestMicrophoneMixin.EvaluateState"]=true
function mic:ReactivateChannel()
    if self.data.currentActiveChannel then C_VoiceChat.ActivateChannel(self.data.currentActiveChannel) end
end
function mic:BeginInputDeviceTest()
    if self.data.isTesting then return end
    self.data.isTesting=true
    self.data.currentActiveChannel=C_VoiceChat.GetActiveChannelID()
    C_VoiceChat.BeginLocalCapture(true)
end
function mic:EndInputDeviceTest()
    if not self.data.isTesting then return end
    self.data.isTesting=false
    C_VoiceChat.EndLocalCapture()
    self:ReactivateChannel()
    self.VUMeter.Status:SetValue(0)
end
function mic:ToggleTesting()
    if self.data.isTesting then self:EndInputDeviceTest() else self:BeginInputDeviceTest() end
end
function mic:UpdateTestButton()
    self.ToggleTest.Texture:SetTexture("Interface\\OptionsFrame\\VoiceChat-"..(self.data.isTesting and "Record" or "Play"))
end
function mic:OnEvent(event,...)
    if event=="ADDONS_UNLOADING" then self:EndInputDeviceTest()
    elseif not era and event=="VOICE_CHAT_AUDIO_CAPTURE_STOPPED" then self:EndInputDeviceTest(); self:UpdateTestButton()
    elseif event=="VOICE_CHAT_AUDIO_CAPTURE_ENERGY" then self:UpdateVUMeter(...) end
end
function mic:UpdateVUMeter(speaking,energy)
    local v=self.VUMeter
    v.Status:SetValue(self.data.isTesting and energy or 0)
    if v.isSpeaking~=speaking then
        v.isSpeaking=speaking
        v.Status:SetStatusBarColor(speaking and 0 or 1,1,speaking and 0 or 1,1)
    end
end
function push:Init(i)
    SettingsListElementMixin.Init(self,i)
    if not self.PushToTalkKeybindButton then
        local b=CustomBindingManager:RegisterHandlerAndCreateButton(CreateVoicePushToTalkBindingHandler(),"CustomBindingButtonTemplate",self)
        self.PushToTalkKeybindButton=b
        b:SetPoint("LEFT",self,"CENTER",-80,0)
        b:SetWidth(140)
        b.selectedHighlight:SetWidth(b:GetWidth())
    end
    if era then BindingButtonTemplate_SetupBindingButton(nil,self.PushToTalkKeybindButton)
    else self:EvaluateState() end
end
if not era then
    function push:EvaluateState()
        SettingsListElementMixin.EvaluateState(self)
        local enabled=self:IsEnabled() and self:GetElementData():EvaluateModifyPredicates()
        self.PushToTalkKeybindButton:SetBindingEnabled(enabled)
        self:DisplayEnabled(enabled)
        BindingButtonTemplate_SetupBindingButton(nil,self.PushToTalkKeybindButton)
    end
end
bind("VoicePushToTalkMixin",push)
bind("VoiceTestMicrophoneMixin",mic)
for _,name in ipairs({"VoicePushToTalkMixin","VoiceTestMicrophoneMixin"}) do
    bind(name,SettingsListElementMixin)
    st.clientHooks[name..".OnSettingValueChanged"]=true
end
bind("MacMicrophoneAccessWarningMixin",{OnLoad=function(self)
    self.OpenAccessButton:SetScript("OnClick",function() C_MacOptions.OpenMicrophoneRequestDialogue() end)
    self.Label:SetFormattedText(MAC_MIC_PREMISSIONS_NOTIFICATION,C_MacOptions.GetGameBundleName())
end})

local handler,manager,button={},{},{}
local id=Enum.CustomBindingType.VoicePushToTalk
function handler:OnLoad(kind) self.customBindingType=kind end
function handler:GetCustomBindingType() return self.customBindingType end
function handler:SetOnBindingModeActivatedCallback(fn) self.bindingModeActivatedCallback=fn end
function handler:SetOnBindingCompletedCallback(fn) self.bindingCompletedCallback=fn end
function handler:CallOnBindingModeActivatedCallback(active)
    if self.bindingModeActivatedCallback then self.bindingModeActivatedCallback(active) end
end
function handler:CallOnBindingCompletedCallback(ok,keys)
    if self.bindingCompletedCallback then self.bindingCompletedCallback(ok,keys) end
end
bind("CustomBindingHandlerMixin",handler)
bind("CustomBindingHandler",{CreateHandler=function(_,kind)
    local h=CreateFromMixins(CustomBindingHandlerMixin)
    h:OnLoad(kind)
    return h
end})
local function voiceHandler()
    local h=CustomBindingHandler:CreateHandler(id)
    local key="TOGGLE_VOICE_PUSH_TO_TALK"
    h:SetOnBindingModeActivatedCallback(function(active)
        if active then SettingsPanel:OnKeybindStartedListening(key,1) end
    end)
    h:SetOnBindingCompletedCallback(function(ok,keys)
        SettingsPanel:OnKeybindStoppedListening(key)
        if ok then SettingsPanel:OnKeybindRebindSuccess(key) else SettingsPanel:ClearOutputText() end
        if ok and keys then DisplayUniversalAccessDialogIfRequiredForVoiceChatKeybind(keys) end
        CustomBindingManager:OnDismissed(id,true)
    end)
    return h
end
function manager:RegisterHandlerAndCreateButton(h,template,parent)
    local b=CreateFrame("Button",nil,parent,template)
    b:SetCustomBindingHandler(h)
    local kind=h:GetCustomBindingType()
    b:SetCustomBindingType(kind)
    self:RegisterHandler(kind,h,b)
    return b
end
function manager:SetHandlerRegistered(b,value)
    local kind,h=b:GetCustomBindingType(),b:GetCustomBindingHandler()
    if value then self:RegisterHandler(kind,h,b) else self:UnregisterHandler(kind,h) end
end
function manager:RegisterHandler(kind,h,b)
    self.handlers=self.handlers or {}
    self.handlers[kind]=self.handlers[kind] or {}
    self.handlers[kind][h]=b
    if not era then b:UpdateEnabledState() end
end
function manager:UnregisterHandler(kind,h)
    if self.handlers and self.handlers[kind] then self.handlers[kind][h]=nil end
end
function manager:EnumerateHandlers(kind) return pairs(self.handlers[kind]) end
function manager:OnBindingModeActive(frame,active)
    for h in self:EnumerateHandlers(frame:GetCustomBindingType()) do h:CallOnBindingModeActivatedCallback(active) end
end
function manager:OnBindingCompleted(frame,ok,keys)
    for h in self:EnumerateHandlers(frame:GetCustomBindingType()) do h:CallOnBindingCompletedCallback(ok,keys) end
end
function manager:SetPendingBind(kind,keys)
    local text=GetBindingText(CreateKeyChordStringFromTable(keys))
    self.pendingBinds=self.pendingBinds or {}
    self.pendingBinds[kind]={keys=keys,text=text}
    for _,b in self:EnumerateHandlers(kind) do b:OnBindingTextChanged(text) end
end
function manager:GetPendingBind(kind) if self.pendingBinds then return self.pendingBinds[kind] end end
function manager:ClearPendingBind(kind) if self.pendingBinds then self.pendingBinds[kind]=nil end end
function manager:AddSystem(kind,get,set)
    self.systems=self.systems or {}
    self.systems[kind]={accessor=get,mutator=set}
end
function manager:QueryAccessor(kind) return self.systems[kind].accessor() end
function manager:MutateValue(kind,v) return self.systems[kind].mutator(v) end
function manager:SetLockedPredicate(kind,fn) self.systems[kind].isLocked=fn;self:RefreshButtons(kind) end
function manager:IsLocked(kind)
    local sys=self.systems[kind]
    return sys~=nil and sys.isLocked~=nil and sys.isLocked()
end
function manager:RefreshButtons(kind)
    if not self.handlers or not self.handlers[kind] then return end
    for _,b in self:EnumerateHandlers(kind) do
        b:UpdateEnabledState()
        BindingButtonTemplate_SetupBindingButton(nil,b)
    end
end
function manager:GetBindingText(kind)
    local pending=self:GetPendingBind(kind)
    if pending then return pending.text~="" and pending.text end
    local keys=self:QueryAccessor(kind)
    if keys then
        local text=GetBindingText(table.concat(keys,"-"))
        return text~="" and text
    end
end
function manager:OnDismissed(kind,apply)
    local pending=self:GetPendingBind(kind)
    if apply and pending then self:MutateValue(kind,pending.keys) end
    self:ClearPendingBind(kind)
end
function manager:Unbind(kind) self:SetPendingBind(kind,{}) end
bind("CustomBindingManager",manager)
if CustomBindingManager.AddSystem==manager.AddSystem then
    CustomBindingManager:AddSystem(id,C_VoiceChat.GetPushToTalkBinding,C_VoiceChat.SetPushToTalkBinding)
end
local function listen(self,value)
    self:EnableGamePadButton(value)
    self:EnableKeyboard(value)
end
function button:OnLoad() self:SetBindingModeActive(false,true);listen(self,false) end
function button:GetCustomBindingType() return self.customBindingType end
function button:SetCustomBindingType(kind) self.customBindingType=kind end
function button:GetCustomBindingHandler() return self.handler end
function button:SetCustomBindingHandler(h) self.handler=h end
function button:OnBindingTextChanged(text) self:SetText(text) end
function button:IsBindingModeActive() return self.isBindingModeActive end
function button:GetKeys() return self.keys end
function button:IsBindingModeButton(key) return IsLeftMouseButton(key) or IsRightMouseButton(key) end
function button:SetBindingModeActive(active,silent)
    self.isBindingModeActive,self.receivedNonMetaKeyInput,self.keys=active,false,{}
    BindingButtonTemplate_SetSelected(self,active)
    if active then self:RegisterForClicks("AnyDown","AnyUp");listen(self,true)
    else self:RegisterForClicks("LeftButtonUp","RightButtonUp") end
    if not silent then CustomBindingManager:OnBindingModeActive(self,active) end
end
function button:NotifyBindingCompleted(ok,keys)
    CustomBindingManager:OnBindingCompleted(self,ok,keys)
    self:SetBindingModeActive(false)
end
function button:CancelBinding() self:NotifyBindingCompleted(false);listen(self,false) end
function button:SetBindingEnabled(enabled) self.isBindingEnabled=enabled;self:UpdateEnabledState() end
function button:UpdateEnabledState()
    local kind=self:GetCustomBindingType()
    local enabled=self.isBindingEnabled~=false and not CustomBindingManager:IsLocked(kind)
    if not enabled and self:IsBindingModeActive() then
        CustomBindingManager:OnDismissed(kind,false)
        self:CancelBinding()
    end
    self:SetEnabled(enabled)
end
function button:OnClick(key,down)
    local mouse=self:IsBindingModeButton(key)
    if not down and mouse and self.cancelBindingModeOnRelease then
        self.cancelBindingModeOnRelease=false
        self:CancelBinding()
    elseif self:IsBindingModeActive() then
        if mouse then self.cancelBindingModeOnRelease=true else self:OnInput(key,down) end
    elseif not down then
        if mouse and not self.cancelBindingModeOnRelease then self:SetBindingModeActive(true) end
        self.cancelBindingModeOnRelease=nil
    end
end
function button:OnKeyDown(key) self:OnInput(key,true) end
function button:OnKeyUp(key) self:OnInput(key,false) end
function button:OnMouseWheel() end
st.clientHooks["CustomBindingButtonMixin.OnMouseWheel"]=true
function button:OnInput(key,down)
    if not self:IsBindingModeActive() then
        if not down then listen(self,false) end
        return
    end
    key=GetConvertedKeyOrButton(key)
    if down then
        if key=="ESCAPE" then self:CancelBinding(); return end
        if not IsMetaKey(key) then self.receivedNonMetaKeyInput=true end
        table.insert(self.keys,key)
    end
    CustomBindingManager:SetPendingBind(self:GetCustomBindingType(),self.keys)
    if self.receivedNonMetaKeyInput or not down then
        self:NotifyBindingCompleted(true,self.keys)
        if not down then listen(self,false) end
    end
end
bind("CustomBindingButtonMixin",button)
local function selected(b,active)
    b.selectedHighlight:SetShown(active)
    b.isSelected=active
    b:GetHighlightTexture():SetAlpha(active and 0 or 1)
    return active
end
local function setup(binding,b)
    local text
    if b.GetCustomBindingType and b:GetCustomBindingType()~=nil then text=CustomBindingManager:GetBindingText(b:GetCustomBindingType())
    elseif binding then text=GetBindingText(binding) end
    b:SetText(text or GRAY_FONT_COLOR:WrapTextInColorCode(NOT_BOUND))
    b:SetAlpha(text and 1 or .8)
    return text
end
bind(nil,{CreateVoicePushToTalkBindingHandler=voiceHandler,BindingButtonTemplate_SetSelected=selected,
    BindingButtonTemplate_IsSelected=function(b) return b.isSelected end,
    BindingButtonTemplate_ToggleSelected=function(b) return BindingButtonTemplate_SetSelected(b,not b.isSelected) end,
    BindingButtonTemplate_SetupBindingButton=setup})
