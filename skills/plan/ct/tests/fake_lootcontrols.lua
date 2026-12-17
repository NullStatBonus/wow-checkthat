-- Blizzard_Settings_Shared/Blizzard_SettingControls.lua and
-- Blizzard_SettingsDefinitions_Frame/Controls.lua, both clients.
local st,installed,era=...
if not rawget(_G,"AutoLootDropdownControlMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_lootcontrols.lua"
            installed[#installed+1]=path
        end
    end
end

local list={}
function list:OnLoad() self.cbrHandles=Settings.CreateCallbackHandleContainer() end
function list:DisplayEnabled(enabled)
    self.Text:SetTextColor((enabled and NORMAL_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
    self:DesaturateHierarchy(enabled and 0 or 1)
    if not era then
        if enabled then SmartNavigation_ClearIgnoreStatus(self)
        else SmartNavigation_MarkFrameIgnored(self) end
    end
end
function list:GetIndent() return self:GetElementData():GetIndent() end
function list:SetTooltipFunc(fn) DefaultTooltipMixin.SetTooltipFunc(self.Tooltip,fn) end
function list:Init(i)
    local handles=self.cbrHandles
    assert(handles:IsEmpty())
    self.data=i.data
    local parent=i:GetParentInitializer()
    local setting=parent and parent:GetSetting()
    if setting then handles:SetOnValueChangedCallback(setting:GetVariable(),self.OnParentSettingValueChanged,self) end
    for _,event in ipairs(i:GetEvaluateStateFrameEvents() or {}) do
        handles:AddHandle(EventRegistry:RegisterFrameEventAndCallbackWithHandle(event,self.EvaluateState,self))
    end
    for _,cvar in ipairs(i:GetEvaluateStateCVars() or {}) do
        handles:SetOnValueChangedCallback(cvar,self.EvaluateState,self)
    end
    local text=self.Text
    text:SetFontObject(i:IsParentInitializerInLayout() and "GameFontNormalSmall" or "GameFontNormal")
    text:SetText(i:GetName())
    text:SetPoint("LEFT",self:GetIndent()+37,0)
    text:SetPoint("RIGHT",self,"CENTER",-85,0)
    if i.hideText then text:Hide() end
    self:SetTooltipFunc(function() Settings.InitTooltip(i:GetName(),i:GetTooltip()) end)
    local new=i:IsNewTagShown()
    self.NewFeature:SetShown(new)
    if new then i:MarkSettingAsSeen() end
    if not era then
        SmartNavigation_SetButtonFrame(self.Tooltip,self)
        SmartNavigation_MarkFrameIgnored(self.Tooltip)
    end
end
function list:Release()
    if not era then SmartNavigation_ResetData(self,true) end
    self.cbrHandles:Unregister()
    self.data=nil
end
function list:OnSettingValueChanged() end
function list:OnParentSettingValueChanged() self:EvaluateState() end
function list:GetSettings() return nil end
function list:IsEnabled()
    if Kiosk.IsEnabled() then
        if self:GetElementData():IsKioskProtected() then return false end
        for _,setting in pairs(self:GetSettings() or {}) do
            if setting:HasCommitFlag(Settings.CommitFlag.KioskProtected) then return false end
        end
    end
    return true
end
function list:EvaluateState() self:SetShown(self:GetElementData():ShouldShow()) end
if not era then
    function list:NarrationNavigationShouldSkipTooltips() return true end
    function list:NarrationGetName()
        local i=self:GetElementData()
        if i and i.GetName then return i:GetName() end
        return nil
    end
    function list:NarrationGetDescription()
        local i=self:GetElementData()
        if i and i.GetTooltip then return i:GetTooltip() end
        return nil
    end
    function list:NarrationGetIndexInfo() return nil end
    function list:GetNarrationIndexString()
        local provider=SettingsPanel:GetSettingsList().ScrollBox:GetDataProvider()
        if not provider then return nil end
        local index,total,current=0,0,self:GetElementData()
        for _,row in provider:Enumerate() do
            if row.isSettingElement then
                total=total+1
                if row==current then index=total end
            end
        end
        if index==0 then return nil end
        return NarrationUtil.MakeNarrationStringFromIndexInfo(NarrationUtil.MakeIndexInfo(index,total))
    end
    function list:SetSmartNavCursorAnchor(control)
        SmartNavigation_SetCustomCursorAnchorPointForFrame(control,CreateAnchor("RIGHT",self,"LEFT",30))
    end
end
bind("SettingsListElementMixin",list)

local control={}
function control:Init(i)
    SettingsListElementMixin.Init(self,i)
    self.cbrHandles:SetOnValueChangedCallback(self:GetSetting():GetVariable(),self.OnSettingValueChanged,self)
end
function control:GetSetting() return self.data.setting end
function control:GetSettings()
    local setting=self:GetSetting()
    return setting and {setting} or nil
end
function control:SetValue() end
function control:OnSettingValueChanged(_,value) self:SetValue(value) end
function control:IsEnabled()
    return SettingsListElementMixin.IsEnabled(self) and self:GetElementData():EvaluateModifyPredicates()
end
function control:ShouldInterceptSetting(value)
    local fn=self:GetElementData():GetSettingIntercept()
    if not fn then return false end
    local result=fn(value)
    assert(result~=nil)
    return result
end
st.clientHooks=st.clientHooks or {}
st.clientHooks["SettingsListElementMixin.OnSettingValueChanged"]=true
st.clientHooks["SettingsControlMixin.SetValue"]=true
bind("SettingsControlMixin",control)
bind("SettingsControlMixin",list)
local drop,auto={},{}
function drop:OnLoad()
    SettingsControlMixin.OnLoad(self)
    if not era then self:RegisterEvent("SETTINGS_HEADER_TEXT_UPDATE") end
    local c=CreateFrame("Frame",nil,self,self.dropdownType or "SettingsDropdownWithButtonsTemplate")
    self.Control=c
    c:SetPoint("LEFT",self,"CENTER",-48,3)
    if not era then
        Mixin(c,NarrationForwardNameToParentMixin,NarrationForwardDescriptionToParentMixin,
            SettingsDropdownNarrationContextMixin,NarrationSkipTooltipsMixin)
        Mixin(self.Tooltip,NarrationForwardToParentMixin)
        Mixin(c.Dropdown,NarrationForwardToParentMixin)
        NarrationUtil.SetStaticName(c.DecrementButton,NARRATION_DROPDOWN_PREVIOUS_OPTION)
        NarrationUtil.SetStaticName(c.IncrementButton,NARRATION_DROPDOWN_NEXT_OPTION)
    end
    -- Packaged XML children do not run DropdownSelectionTextMixin.OnLoad.
    if not c.Dropdown.selectionTranslator then c.Dropdown:SetSelectionTranslator(MenuUtil.GetElementText) end
    c.Dropdown:SetWidth(220)
    for event,key in pairs({OnMenuOpen="OnShow",OnMenuClose="OnHide"}) do
        c.Dropdown:RegisterCallback(DropdownButtonMixin.Event[event],function()
            local fn=self:GetElementData()[key]
            if fn then fn() end
        end)
    end
    Mixin(c.Dropdown,DefaultTooltipMixin)
end
function drop:Init(i)
    SettingsControlMixin.Init(self,i)
    if not era then
        SmartNavigation_MarkFrameIgnored(self.Control)
        SmartNavigation_MarkFrameFocusable(self)
        self:SetSmartNavCursorAnchor(self)
    end
    self:InitDropdown()
    self:EvaluateState()
end
function drop:InitDropdown()
    local i,s=self:GetElementData(),self:GetSetting()
    local opts=i:GetOptions()
    local d=self.Control.Dropdown
    local init=not era and i or nil
    local tooltip=Settings.CreateOptionsInitTooltip(s,i:GetName(),i:GetTooltip(),opts,init)
    self:SetupDropdownMenu(d,s,opts,tooltip,init)
    if self.forceSteppersHidden or (not era and i.data and i.data.forceSteppersHidden) then self.Control:HideSteppers()
    elseif era then self.Control:SetSteppersShown(d:HasAnyRadioDescriptions())
    else self.Control:SetSteppersShown(d:HasOnlyRadioDescriptions()) end
    if not era or i.getSelectionTextFunc then
        d:SetSelectionText(i.getSelectionTextFunc)
        d:UpdateToMenuSelections(d:GetMenuDescription())
    end
end
function drop:SetupDropdownMenu(_,s,opts,tooltip,i)
    Settings.InitDropdown(self.Control.Dropdown,s,Settings.CreateDropdownOptionInserter(s,opts,i),tooltip,i)
end
function drop:OnSettingValueChanged(s,value)
    SettingsControlMixin.OnSettingValueChanged(self,s,value)
    if self:GetElementData().reinitializeOnValueChanged then self:InitDropdown() end
end
function drop:SetValue() self:InitDropdown() end
function drop:EvaluateState()
    SettingsListElementMixin.EvaluateState(self)
    local enabled=self:IsEnabled()
    self.Control:SetEnabled(enabled)
    self:DisplayEnabled(enabled)
    return enabled
end
function drop:OnEvent(event)
    if event=="SETTINGS_HEADER_TEXT_UPDATE" then
        local d=self.Control.Dropdown
        d:SetSelectionText(self.getSelectionTextFunc)
        d:UpdateToMenuSelections(d:GetMenuDescription())
    end
end
function drop:NarrationGetContext() return self.Control:NarrationGetContext() end
function drop:OnSmartNavSelect() self.settingsDropdownControlFooter:ShowAndActivateBindings() end
function drop:OnSmartNavDeselect() self.settingsDropdownControlFooter:HideAndDeactivateBindings() end
function auto:Init(i)
    SettingsDropdownControlMixin.Init(self,i)
    self.autoLootSetting=Settings.GetSetting("autoLootDefault")
    self:UpdateLabel()
    self.cbrHandles:SetOnValueChangedCallback("autoLootDefault",self.OnAutoLootChanged,self)
end
function auto:UpdateLabel() self.Text:SetText(self.autoLootSetting:GetValue() and LOOT_KEY_TEXT or AUTO_LOOT_KEY_TEXT) end
function auto:OnAutoLootChanged() self:UpdateLabel() end
bind("AutoLootDropdownControlMixin",auto)
for _,name in ipairs({"SettingsDropdownControlMixin","AutoLootDropdownControlMixin"}) do
    bind(name,drop)
    bind(name,control)
    bind(name,list)
end
bind(nil,{CreateAutoLootInitializer=function(setting)
    local opts=Settings.CreateModifiedClickOptions({OPTION_TOOLTIP_AUTO_LOOT_ALT_KEY,OPTION_TOOLTIP_AUTO_LOOT_CTRL_KEY,
        OPTION_TOOLTIP_AUTO_LOOT_SHIFT_KEY,OPTION_TOOLTIP_AUTO_LOOT_NONE_KEY})
    local data=Settings.CreateSettingInitializerData(setting,opts,OPTION_TOOLTIP_AUTO_LOOT_KEY)
    local i=Settings.CreateSettingInitializer("AutoLootDropdownControlTemplate",data)
    i:AddSearchTags(LOOT_KEY_TEXT)
    return i
end})

-- CreateFromMixins shares the dropdown footer across derived control types.
if not era and SettingsDropdownControlMixin.settingsDropdownControlFooter then
    local footer=SettingsDropdownControlMixin.settingsDropdownControlFooter
    local source="blizzard-ui"
    if not footer.promptedBindings then
        source="fake_lootcontrols.lua"
        footer=GamepadSharedUtility.CreatePromptedBindingFooter(UIParent,"SettingsDropdownControl")
        local function current() return SmartNavigation:GetCurrentButton().Control end
        local function open()
            local d=current().Dropdown
            d:MouseDown()
            d:MouseUp()
        end
        footer:AddFunctionBinding(GAMEPAD_DPAD_RIGHT,function() current().IncrementButton:Click() end)
        footer:AddFunctionBinding(GAMEPAD_DPAD_LEFT,function() current().DecrementButton:Click() end)
        footer:AddFunctionBinding(GAMEPAD_FACE_TOP,open)
        footer:AddFunctionBinding(GAMEPAD_FACE_BOTTOM,open)
        footer:Finalize()
    end
    for _,name in ipairs({"SettingsDropdownControlMixin","AutoLootDropdownControlMixin","RTTSMixin"}) do
        local t=rawget(_G,name)
        if t and t.settingsDropdownControlFooter then
            t.settingsDropdownControlFooter=footer
            for k,fn in pairs(footer) do
                local path=name..".settingsDropdownControlFooter."..k
                if type(fn)=="function" and st.generated[path] and fn~=st.generated[path] then
                    st.generated[path],st.installedFrom[path]=nil,source
                    installed[#installed+1]=path
                end
            end
        end
    end
end

-- AudioAssist.lua uses the same base dropdown and adds a sample button.
local speech={}
function speech:OnLoad()
    SettingsDropdownControlMixin.OnLoad(self)
    self.Button:ClearAllPoints()
    self.Button:SetPoint("TOPLEFT",self.Dropdown,"BOTTOMLEFT")
end
function speech:Init(i)
    SettingsDropdownControlMixin.Init(self,i)
    if #i.data.options()==0 then
        EventUtil.RegisterOnceFrameEventAndCallback("VOICE_CHAT_TTS_VOICES_UPDATE",function()
            self.Dropdown:SetValue(self:GetSetting():GetValue())
            self:UnregisterEvent("VOICE_CHAT_TTS_VOICES_UPDATE")
        end)
    end
    self.Button:SetText(TEXT_TO_SPEECH_PLAY_SAMPLE)
    self.Button:SetScript("OnClick",function() C_VoiceChat.SpeakRemoteTextSample(TEXT_TO_SPEECH_SAMPLE_TEXT) end)
end
function speech:EvaluateState() self:SetButtonState(SettingsDropdownControlMixin.EvaluateState(self)) end
function speech:SetButtonState(enabled) self.Button:SetEnabled(enabled) end
function speech:OnSettingValueChanged(setting,value)
    SettingsDropdownControlMixin.OnSettingValueChanged(self,setting,value)
    self:SetButtonState(value)
end
function speech:Release()
    SettingsDropdownControlMixin.Release(self)
    self.Button:SetScript("OnClick",nil)
end
bind("RTTSMixin",speech)
bind("RTTSMixin",drop)
bind("RTTSMixin",control)
bind("RTTSMixin",list)
