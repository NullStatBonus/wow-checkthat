-- Blizzard_Settings_Shared/Blizzard_SettingsRegistrar.lua and Blizzard_SettingControls.lua,
-- Blizzard_SettingsDefinitions_Shared/Graphics.lua and Languages.lua on both clients.
local st,installed,era=...
if not rawget(_G,"SettingsRegistrar") then return end
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if type(fn)=="function" and st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_settingsregistrar.lua"
            installed[#installed+1]=path
        end
    end
end

-- Keep the captured post-login state. OnLoad initializes fresh registrars only.
local registrar={}
function registrar:OnLoad()
    if C_Glue.IsOnGlueScreen() then self.allowCallRegistrants=true; return end
    self.registrants={}
    EventUtil.ContinueAfterAllEvents(function()
        self.allowCallRegistrants=true
        secureexecuterange(self.registrants,function(_,registrant) registrant() end)
        C_SettingsUtil.NotifySettingsLoaded()
    end,"VARIABLES_LOADED","PLAYER_ENTERING_WORLD")
end
function registrar:AddRegistrant(fn)
    if self.allowCallRegistrants then securecallfunction(fn)
    else table.insert(self.registrants,fn) end
end
bind("SettingsRegistrar",registrar)

local checkbox={}
function checkbox:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    DefaultTooltipMixin.OnLoad(self)
    self.tooltipXOffset=0
end
function checkbox:SetValue(value) self:SetChecked(value) end
function checkbox:Init(value,tooltip)
    self:SetValue(value)
    self:SetTooltipFunc(tooltip)
    self:SetScript("OnClick",function(b) self:TriggerEvent(SettingsCheckboxMixin.Event.OnValueChanged,b:GetChecked()) end)
end
function checkbox:Release() self:SetScript("OnClick",nil) end
bind("SettingsCheckboxMixin",checkbox)
if not era then bind("SettingsCheckboxMixin",NarrationSkipTooltipsMixin) end

local function stepperNames(c)
    NarrationUtil.SetStaticName(c.DecrementButton,NARRATION_DROPDOWN_PREVIOUS_OPTION)
    NarrationUtil.SetStaticName(c.IncrementButton,NARRATION_DROPDOWN_NEXT_OPTION)
end
local function dropdownContext(dropdown,index)
    local text=NARRATION_OBJECT_DROPDOWN
    if not dropdown:IsEnabled() then text=NARRATION_STATUS_DISABLED_FORMAT:format(text) end
    return NarrationUtil.MakeNarrationString(text,dropdown:GetText(),index)
end
local combined={}
function combined:OnLoad()
    SettingsListElementMixin.OnLoad(self)
    self.Checkbox=CreateFrame("CheckButton",nil,self,"SettingsCheckboxTemplate")
    self.Checkbox:SetPoint("LEFT",self,"CENTER",-80,0)
    self.Control=CreateFrame("Frame",nil,self,"SettingsDropdownWithButtonsTemplate")
    local c=self.Control
    c:SetPoint("LEFT",self.Checkbox,"RIGHT",32,0)
    c.Dropdown:SetWidth(220)
    if not c.Dropdown.selectionTranslator then c.Dropdown:SetSelectionTranslator(MenuUtil.GetElementText) end
    if not era then
        Mixin(self.Checkbox,NarrationForwardToParentMixin)
        Mixin(c.Dropdown,NarrationForwardToParentMixin)
        Mixin(c,NarrationForwardNameToParentMixin,SettingsDropdownNarrationContextMixin,NarrationSkipTooltipsMixin)
        c.NarrationGetDescription=function()
            local i=self:GetElementData()
            if i and i.data then return i.data.dropDownTooltip end
        end
        stepperNames(c)
    end
    Mixin(c.Dropdown,DefaultTooltipMixin)
    self.Tooltip:SetScript("OnMouseUp",function() if self.Checkbox:IsEnabled() then self.Checkbox:Click() end end)
end
function combined:Init(i)
    SettingsListElementMixin.Init(self,i)
    local d=i.data
    local cb,setting,opts=d.cbSetting,d.dropdownSetting,d.dropdownOptions
    local tooltip=GenerateClosure(Settings.InitTooltip,d.cbLabel,d.cbTooltip)
    self:SetTooltipFunc(tooltip)
    self.Checkbox:Init(cb:GetValue(),tooltip)
    self.cbrHandles:RegisterCallback(self.Checkbox,SettingsCheckboxMixin.Event.OnValueChanged,self.OnCheckboxValueChanged,self)
    local dropdown=self.Control.Dropdown
    local insert=Settings.CreateDropdownOptionInserter(setting,opts,not era and i or nil)
    Settings.InitDropdown(dropdown,setting,insert,Settings.CreateOptionsInitTooltip(setting,i:GetName(),i:GetTooltip(),opts))
    self.cbrHandles:SetOnValueChangedCallback(cb:GetVariable(),function(_,_,value)
        self.Checkbox:SetValue(value)
        self:EvaluateState()
    end)
    self.cbrHandles:SetOnValueChangedCallback(setting:GetVariable(),function() self:EvaluateState() end)
    if not era or i.getSelectionTextFunc then
        dropdown:SetSelectionText(i.getSelectionTextFunc)
        dropdown:UpdateToMenuSelections(dropdown:GetMenuDescription())
    end
    if not era then self.Control:SetSteppersShown(dropdown:HasOnlyRadioDescriptions()) end
    self:EvaluateState()
    if not era then
        self:SetSmartNavCursorAnchor(self)
        SmartNavigation_MarkFrameIgnored(self.Checkbox)
        SmartNavigation_MarkFrameIgnored(self.Control)
        SmartNavigation_MarkFrameFocusable(self)
    end
end
function combined:GetSettings()
    local data=self:GetElementData().data
    return {data.cbSetting,data.dropdownSetting}
end
function combined:OnCheckboxValueChanged(value)
    self:GetElementData().data.cbSetting:SetValue(value)
    PlaySound(value and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    self:EvaluateState()
end
function combined:Release()
    self.Checkbox:Release()
    SettingsListElementMixin.Release(self)
end
function combined:IsEnabled()
    return SettingsListElementMixin.IsEnabled(self) and self:GetElementData():EvaluateModifyPredicates()
end
function combined:EvaluateState()
    SettingsListElementMixin.EvaluateState(self)
    local enabled=self:IsEnabled()
    self.Checkbox:SetEnabled(enabled)
    self.Control.Dropdown:SetEnabled(enabled and self.Checkbox:GetChecked())
    self.Control:UpdateSteppers()
    self:DisplayEnabled(enabled)
end
if not era then
    local function checkboxContext(self)
        return NarrationUtil.MakeNarrationString(NarrationUtil.GetCheckboxContext(self.Checkbox),self:GetNarrationIndexString())
    end
    bind("SettingsCheckboxNarrationContextMixin",{NarrationGetContext=checkboxContext})
    bind("SettingsDropdownNarrationContextMixin",{NarrationGetContext=function(self)
        return dropdownContext(self.Dropdown,self:GetParent():GetNarrationIndexString())
    end})
    combined.NarrationGetContext=checkboxContext
    combined.NarrationNavigationShouldSkipTooltips=SettingsListElementMixin.NarrationNavigationShouldSkipTooltips
    function combined:OnSmartNavSelect() self.bindingGroup:ShowAndActivateBindings() end
    function combined:OnSmartNavDeselect() self.bindingGroup:HideAndDeactivateBindings() end
    local t=SettingsCheckboxDropdownControlMixin
    if t.bindingGroup and not t.bindingGroup.promptedBindings then
        local group=GamepadSharedUtility.CreatePromptedBindingFooter(UIParent or GlueParent,"SettingsCheckboxDropdownControl")
        local function whenChecked(fn)
            return function()
                local row=SmartNavigation:GetCurrentButton()
                if row.Checkbox:GetChecked() then fn(row.Control) end
            end
        end
        group:AddFunctionBinding(GAMEPAD_DPAD_RIGHT,whenChecked(function(c) c.IncrementButton:Click() end))
        group:AddFunctionBinding(GAMEPAD_DPAD_LEFT,whenChecked(function(c) c.DecrementButton:Click() end))
        group:AddFunctionBinding(GAMEPAD_FACE_TOP,whenChecked(function(c) c.Dropdown:MouseDown(); c.Dropdown:MouseUp() end))
        group:AddFunctionBinding(GAMEPAD_FACE_BOTTOM,function() SmartNavigation:GetCurrentButton().Checkbox:Click() end)
        group:Finalize()
        t.bindingGroup=group
        for key,fn in pairs(group) do
            local path="SettingsCheckboxDropdownControlMixin.bindingGroup."..key
            if type(fn)=="function" and st.generated[path] and fn~=st.generated[path] then
                st.generated[path],st.installedFrom[path]=nil,"fake_settingsregistrar.lua"
                installed[#installed+1]=path
            end
        end
    end
end
bind("SettingsCheckboxDropdownControlMixin",combined)

local advanced={}
function advanced:OnLoad()
    DefaultTooltipMixin.OnLoad(self)
    self:SetCustomTooltipAnchoring(self.Control,"ANCHOR_TOPLEFT",-40,0)
    local dropdown=Mixin(self.Control.Dropdown,DefaultTooltipMixin)
    dropdown:InitDefaultTooltipScriptHandlers()
    if not era then
        dropdown.NarrationGetName=function() return self.Text:GetText() end
        dropdown.NarrationGetContext=function() return dropdownContext(dropdown,self.settingsNarrationIndexString) end
        dropdown.NarrationGetDescription=function() return self:NarrationGetDescription() end
        stepperNames(self.Control)
    end
end
if not era then
    local narration={}
    function narration:SetNarrationDescription(description) self.narrationDescription=description end
    function narration:NarrationGetDescription() return self.narrationDescription end
    bind("NarrationStaticDescriptionMixin",narration)
    function narration:GetNarrationControlCount() return 1 end
    function narration:SetNarrationIndexInfo(group,start,total)
        self.settingsNarrationIndexString=group.." "..NARRATION_INDEX_INFO_FORMAT:format(start,total)
    end
    bind("SettingsAdvancedControlNarrationMixin",narration)
    bind("SettingsAdvancedDropdownMixin",narration)
end
bind("SettingsAdvancedDropdownMixin",advanced)
bind("SettingsAdvancedDropdownMixin",DefaultTooltipMixin)

-- Blizzard_Menu/MenuTemplates.lua. The filter must forward selection changes
-- to DropdownButtonMixin before refreshing the reset button.
local style={}
function style:OnMenuAssigned()
    DropdownButtonMixin.OnMenuAssigned(self)
    WowDropdownFilterBehaviorMixin.OnMenuAssigned(self)
end
function style:OnMenuResponse(menu,description)
    DropdownButtonMixin.OnMenuResponse(self,menu,description)
    WowDropdownFilterBehaviorMixin.OnMenuResponse(self,menu,description)
end
bind("WowFilterButtonMixin",style)
function style:OnLoad()
    ButtonStateBehaviorMixin.OnLoad(self)
    DropdownSelectionTextMixin.OnLoad(self)
    WowFilterButtonMixin.OnLoad(self)
    self:SetDisplacedRegions(2,-1,self.Text)
end
function style:OnShow()
    DropdownSelectionTextMixin.OnShow(self)
    WowFilterButtonMixin.OnShow(self)
end
function style:GetBackgroundAtlas()
    if not self:IsEnabled() then return "common-dropdown-c-button-disabled" end
    if self:IsDownOver() then return "common-dropdown-c-button-pressedhover-1" end
    if self:IsOver() then return "common-dropdown-c-button-hover-1" end
    if self:IsDown() then return "common-dropdown-c-button-pressed-1" end
    if self:IsMenuOpen() then return "common-dropdown-c-button-open" end
    return "common-dropdown-c-button"
end
function style:OnButtonStateChanged()
    local enabled=self:IsEnabled()
    self.Text:SetTextColor((enabled and NORMAL_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB())
    self.Arrow:SetShown(self:IsOver())
    self.Arrow:SetDesaturated(not enabled)
    self.Background:SetAtlas(self:GetBackgroundAtlas(),TextureKitConstants.UseAtlasSize)
end
function style:OnMenuOpened(menu)
    DropdownButtonMixin.OnMenuOpened(self,menu)
    self:OnButtonStateChanged()
end
function style:OnMenuClosed(menu,reason)
    DropdownButtonMixin.OnMenuClosed(self,menu,reason)
    self:OnButtonStateChanged()
end
bind("WowStyle2DropdownMixin",style)

local function atlas(texture,option)
    texture:SetAtlas(LocaleUtil.GetLanguageAtlas(option.value),TextureKitConstants.UseAtlasSize)
end
local language={}
function language:OnLoad()
    WowStyle2DropdownMixin.OnLoad(self)
    self:SetDisplacedRegions(2,-1,self.Language)
    self:SetSelectionText(function(selections)
        if selections[1] then atlas(self.Language,selections[1].data) end
        return nil
    end)
    self.Text:Hide()
end
bind("SettingsLanguageDropdownMixin",language)
local locale={}
function locale:SetupDropdownMenu(_,setting,options)
    local function insert(s,root)
        local function selected(o) return s:GetValue()==o.value end
        local function selectOption(o) return s:SetValue(o.value) end
        for _,option in ipairs(options()) do
            local item=Settings.CreateDropdownButton(root,option,selected,selectOption)
            item:AddInitializer(function(button)
                button.Text:Hide()
                local texture=button:AttachTexture()
                texture:SetPoint("LEFT",button,"LEFT",3,-2)
                atlas(texture,option)
            end)
        end
    end
    setting:SetCommitFlags(Settings.CommitFlag.KioskProtected)
    -- Languages.lua passes the tooltip in SetupDropdown's unused width slot.
    Settings.InitDropdown(self.Control.Dropdown,setting,insert,nil)
    self.forceSteppersHidden=true
end
local function initLocale(self,i)
    SettingsDropdownControlMixin.Init(self,i)
    if not era then
        self.Control.NarrationGetContext=function()
            local s=self:GetSetting()
            local name=s and LocaleUtil.GetLocaleDisplayName(s:GetValue()) or nil
            return NarrationUtil.MakeNarrationString(NARRATION_OBJECT_DROPDOWN,name,self:GetNarrationIndexString())
        end
    end
end
if not era then locale.Init=initLocale end
bind("SettingsLanguageDropdownControlMixin",locale)
function locale:Init(i)
    initLocale(self,i)
    self.cbrHandles:SetOnValueChangedCallback("textLocale",function()
        self:GetSetting():SetValue(GetCVar("textLocale") or "enUS")
        self:InitDropdown()
    end)
end
bind("SettingsAudioLocaleDropdownMixin",locale)
