-- Blizzard_Settings_Shared/Blizzard_SettingControls.lua, Blizzard_SharedXMLBase/ColorSwatch.lua
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_settingsinputs.lua"
            installed[#installed+1]=path
        end
    end
end
local list,control=SettingsListElementMixin,SettingsControlMixin
if not control then return end
local function tooltip(i)
    return function() Settings.InitTooltip(i:GetName(),i:GetTooltip()) end
end
local function newTag(frame,i)
    local show=i:IsNewTagShown()
    frame.NewFeature:SetShown(show)
    if show then i:MarkSettingAsSeen() end
end
local header={}
function header:OnLoad()
    DefaultTooltipMixin.OnLoad(self)
    if not era then self:RegisterEvent("SETTINGS_HEADER_TEXT_UPDATE") end
end
function header:Init(i)
    local name=i:GetName()
    if not era then
        if i.customNameUpdateFunc then
            self.customNameUpdateFunc=i.customNameUpdateFunc
            name=self.customNameUpdateFunc()
        end
        NarrationUtil.SetStaticDescription(self,i:GetTooltip())
    end
    self.Title:SetText(name)
    self:SetCustomTooltipAnchoring(self.Title,"ANCHOR_RIGHT")
    self:SetTooltipFunc(tooltip(i))
    newTag(self,i)
end
function header:OnEvent(event)
    if event=="SETTINGS_HEADER_TEXT_UPDATE" and self.customNameUpdateFunc then
        self.Title:SetText(self.customNameUpdateFunc())
    end
end
function header:EvaluateState() list.EvaluateState(self) end
function header:NarrationGetName() return self.Title:GetText() end
function header:NarrationGetIndexInfo() return nil end
bind("SettingsListSectionHeaderMixin",header)

local function navigate(self,first,second)
    self:SetSmartNavCursorAnchor(first)
    local dir=SMART_NAV_INPUT_DIRECTION
    if first~=self.ColorSwatch and first~=self then SmartNavigation_SetButtonFrame(self.Tooltip,first) end
    if second then
        SmartNavigation_AddBidirectionalJumpNavigationOverride(first,dir.RIGHT,second)
        for _,key in ipairs({dir.UP,dir.DOWN}) do
            SmartNavigation_AddJumpNavigationOverride(second,key,function()
                local nextButton=SmartNavigation:GetButtonInfoInDirection(first,key)
                return nextButton and nextButton.button
            end)
        end
    end
    SmartNavigation_AddIgnoreInputNavigationOverride(second or first,dir.RIGHT)
end
local function loadCheckbox(self)
    self.Checkbox=CreateFrame("CheckButton",nil,self,"SettingsCheckboxTemplate")
    self.Checkbox:SetPoint("LEFT",self,"CENTER",-80,0)
    if not era then Mixin(self.Checkbox,NarrationForwardToParentMixin) end
    self.Tooltip:SetScript("OnMouseUp",function() if self.Checkbox:IsEnabled() then self.Checkbox:Click() end end)
end
local function initCheckbox(self,setting,tip)
    self.Checkbox:Init(setting:GetValue(),tip)
    self.cbrHandles:RegisterCallback(self.Checkbox,SettingsCheckboxMixin.Event.OnValueChanged,self.OnCheckboxValueChanged,self)
end
local function sound(v)
    PlaySound(v and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
end
local function setChecked(self,v) self.Checkbox:SetChecked(v); sound(v) end
local function changed(self,s,v)
    control.OnSettingValueChanged(self,s,v)
    self:EvaluateState()
end
local check={SetValue=setChecked}
function check:OnLoad()
    control.OnLoad(self)
    loadCheckbox(self)
    if not era then Mixin(self.Tooltip,NarrationForwardToParentMixin) end
end
function check:Init(i)
    control.Init(self,i)
    local s=self:GetSetting()
    initCheckbox(self,s,Settings.CreateOptionsInitTooltip(s,i:GetName(),i:GetTooltip(),i:GetOptions()))
    self:EvaluateState()
    if not era then navigate(self,self.Checkbox) end
end
function check:OnSettingValueChanged(s,v)
    control.OnSettingValueChanged(self,s,v)
    self.Checkbox:SetChecked(v)
end
function check:OnCheckboxValueChanged(v)
    if self:ShouldInterceptSetting(v) then self.Checkbox:SetChecked(not v)
    else self:GetSetting():SetValue(v) end
end
function check:EvaluateState()
    list.EvaluateState(self)
    local enabled=self:IsEnabled()
    local opts=self:GetElementData():GetOptions()
    if opts then
        local value=self:GetSetting():GetValue()
        for _,o in ipairs(type(opts)=="function" and opts() or opts) do
            if o.disabled and o.value~=value then enabled=false end
        end
    end
    self.Checkbox:SetEnabled(enabled)
    self:DisplayEnabled(enabled)
end
function check:Release() self.Checkbox:Release(); control.Release(self) end
bind("SettingsCheckboxControlMixin",check)

local function sliderLoad(self,combined)
    local c=CreateFrame("Frame",nil,self,"MinimalSliderWithSteppersTemplate")
    self.SliderWithSteppers=c
    c:SetWidth(combined and 214 or 250)
    if combined then c:SetPoint("LEFT",self.Checkbox,"RIGHT",5,0)
    else c:SetPoint("LEFT",self,"CENTER",-80,3) end
    if not era then
        Mixin(c,NarrationForwardNameToParentMixin,SettingsSliderNarrationContextMixin,NarrationSkipTooltipsMixin)
        if combined then
            c.NarrationGetDescription=function()
                local i=self:GetElementData()
                return i and i.data and i.data.sliderTooltip
            end
        else Mixin(c,NarrationForwardDescriptionToParentMixin) end
        Mixin(self.Tooltip,NarrationForwardToParentMixin)
        c.Slider:SetNarrationLabelRegion(self.Text)
        Mixin(c.Slider,NarrationForwardToParentMixin)
    end
    local slider=Mixin(c.Slider,DefaultTooltipMixin)
    slider:InitDefaultTooltipScriptHandlers()
    slider:SetCustomTooltipAnchoring(slider,"ANCHOR_RIGHT",20,0)
end
local function initSlider(self,s,o,tip)
    local c=self.SliderWithSteppers
    c:Init(s:GetValue(),o.minValue,o.maxValue,o.steps,o.formatters)
    c.Slider:SetTooltipFunc(tip)
    self.cbrHandles:RegisterCallback(c,MinimalSliderWithSteppersMixin.Event.OnValueChanged,self.OnSliderValueChanged,self)
end
local function sliderState(self,combined)
    list.EvaluateState(self)
    local enabled=self:IsEnabled()
    if combined then self.Checkbox:SetEnabled(enabled) end
    self.SliderWithSteppers:SetEnabled(enabled and (not combined or self.Checkbox:GetChecked()))
    self:DisplayEnabled(enabled)
end
local function sliderReady(self,combined)
    self:EvaluateState()
    if not era then
        self:SetSmartNavCursorAnchor(self)
        if combined then SmartNavigation_MarkFrameIgnored(self.Checkbox) end
        SmartNavigation_MarkFrameIgnored(self.SliderWithSteppers)
        SmartNavigation_MarkFrameFocusable(self)
    end
end
local function selectRow(self) self.bindingGroup:ShowAndActivateBindings() end
local function deselectRow(self) self.bindingGroup:HideAndDeactivateBindings() end
local slider={OnSmartNavSelect=selectRow,OnSmartNavDeselect=deselectRow}
function slider:OnLoad() control.OnLoad(self); sliderLoad(self,false) end
function slider:Init(i)
    control.Init(self,i)
    initSlider(self,self:GetSetting(),i:GetOptions(),tooltip(i))
    sliderReady(self,false)
end
function slider:OnSliderValueChanged(v) self:GetSetting():SetValue(v) end
function slider:OnSettingValueChanged(s,v)
    control.OnSettingValueChanged(self,s,v)
    if self:GetElementData().reinitializeOnValueChanged then self.SliderWithSteppers:FormatValue(self:GetSetting():GetValue()) end
end
function slider:SetValue(v) self.SliderWithSteppers:SetValue(v) end
function slider:EvaluateState() sliderState(self,false) end
function slider:Release() self.SliderWithSteppers:Release(); control.Release(self) end
function slider:NarrationGetContext() return self.SliderWithSteppers:NarrationGetContext() end
bind("SettingsSliderControlMixin",slider)

local both={OnSmartNavSelect=selectRow,OnSmartNavDeselect=deselectRow}
function both:OnLoad()
    list.OnLoad(self)
    loadCheckbox(self)
    sliderLoad(self,true)
end
function both:Init(i)
    list.Init(self,i)
    local d=i.data
    local tip=GenerateClosure(Settings.InitTooltip,d.cbLabel,d.cbTooltip)
    self:SetTooltipFunc(tip)
    initCheckbox(self,d.cbSetting,tip)
    initSlider(self,d.sliderSetting,d.sliderOptions,GenerateClosure(Settings.InitTooltip,d.sliderLabel,d.sliderTooltip))
    self.cbrHandles:SetOnValueChangedCallback(d.cbSetting:GetVariable(),function(_,_,v)
        self.Checkbox:SetValue(v)
        self:EvaluateState()
    end)
    self.cbrHandles:SetOnValueChangedCallback(d.sliderSetting:GetVariable(),function(_,_,v)
        self.SliderWithSteppers:SetValue(v)
    end)
    sliderReady(self,true)
end
function both:GetSettings()
    local d=self:GetElementData().data
    return {d.cbSetting,d.sliderSetting}
end
function both:OnCheckboxValueChanged(v)
    self:GetElementData().data.cbSetting:SetValue(v)
    sound(v)
    self:EvaluateState()
end
function both:OnSliderValueChanged(v) self:GetElementData().data.sliderSetting:SetValue(v) end
function both:EvaluateState() sliderState(self,true) end
function both:Release()
    self.Checkbox:Release()
    self.SliderWithSteppers:Release()
    list.Release(self)
end
function both:NarrationGetDescription()
    if self.Checkbox:GetChecked() then return self.SliderWithSteppers:NarrationGetDescription() end
    return list.NarrationGetDescription(self)
end
function both:NarrationGetContext()
    local context,value
    if self.Checkbox:GetChecked() then
        local s=self.SliderWithSteppers.Slider
        context,value=NarrationSliderMixin.NarrationGetContext(s),NarrationSliderMixin.NarrationGetDescription(s)
    end
    return NarrationUtil.MakeNarrationString(NarrationUtil.GetCheckboxContext(self.Checkbox),context,value,self:GetNarrationIndexString())
end
bind("SettingsCheckboxSliderControlMixin",both)

local function buttonName(self)
    local text=self.data.buttonText
    if type(text)=="function" then return text() end
    return text
end
local function loadButton(self)
    self.Button=CreateFrame("Button",nil,self,"UIPanelButtonTemplate")
    self.Button:SetWidth(200,26)
end
local button={EvaluateName=buttonName}
function button:OnLoad()
    list.OnLoad(self)
    loadButton(self)
    local b=Mixin(self.Button,DefaultTooltipMixin)
    if not era then Mixin(b,SettingsButtonNarrationContextMixin,NarrationForwardDescriptionToParentMixin) end
    DefaultTooltipMixin.OnLoad(b)
    b.New=CreateFrame("Frame",nil,self,"NewFeatureLabelTemplate")
    b.New:SetPoint("CENTER",b,"TOPRIGHT",0,-2)
    b.New:SetScale(.8)
end
function button:Init(i)
    list.Init(self,i)
    local b,d=self.Button,self.data
    if d.gameDataFunc then
        self.cbrHandles:AddHandle(EventRegistry:RegisterFrameEventAndCallbackWithHandle(d.gameDataEvent,function()
            self.data.gameDataFunc(self.Button)
        end,self))
    end
    b:SetText(self:EvaluateName())
    b:SetScript("OnClick",d.buttonClick)
    b:SetTooltipFunc(tooltip(i))
    local align=not era and d.buttonAlignment
    if align=="CENTER" then b:SetPoint("CENTER",self,"CENTER",0,0)
    elseif align=="RIGHT" then b:SetPoint("RIGHT",self,"RIGHT",-10,0)
    elseif i:GetName()=="" then b:SetPoint("LEFT",self.Text,"LEFT",0,0)
    else b:SetPoint("LEFT",self,"CENTER",-40,0) end
    self.Tooltip:SetShown(align~="CENTER" and align~="RIGHT" and i:GetName()~="")
    b.New:SetShown(i.showNew)
    newTag(self,self)
    self:EvaluateState()
    if not era then navigate(self,b) end
end
function button:Release()
    self.cbrHandles:Unregister()
    self.Button:SetScript("OnClick",nil)
    list.Release(self)
end
function button:SetButtonState(enabled) self.Button:SetEnabled(enabled) end
function button:EvaluateState()
    list.EvaluateState(self)
    local enabled=self:IsEnabled()
    local i=self:GetElementData()
    self:SetButtonState(enabled and (era or not i or i:EvaluateModifyPredicates()))
    self:DisplayEnabled(enabled)
end
bind("SettingsButtonControlMixin",button)

local paired={EvaluateName=buttonName,OnSettingValueChanged=changed,SetValue=setChecked}
function paired:OnLoad()
    control.OnLoad(self)
    loadCheckbox(self)
    loadButton(self)
    self.Button:SetPoint("LEFT",self.Checkbox,"RIGHT",5,0)
    if not era then Mixin(self.Button,SettingsButtonNarrationContextMixin,NarrationSkipTooltipsMixin) end
end
function paired:Init(i)
    control.Init(self,i)
    initCheckbox(self,self:GetSetting(),tooltip(i))
    self.Button:SetText(self:EvaluateName(self.data.buttonText))
    self.Button:SetScript("OnClick",self.data.OnButtonClick)
    self:EvaluateState()
    if not era then navigate(self,self.Checkbox,self.Button) end
end
function paired:OnCheckboxValueChanged(v) sound(v); self:GetSetting():SetValue(v) end
function paired:Release()
    self.Checkbox:Release()
    self.Button:SetScript("OnClick",nil)
    control.Release(self)
end
function paired:SetButtonState(enabled)
    self.Button:SetEnabled(enabled)
    if era then return end
    if enabled then
        SmartNavigation_ClearIgnoreStatus(self.Button)
        SmartNavigation_AddJumpNavigationOverride(self.Checkbox,SMART_NAV_INPUT_DIRECTION.RIGHT,self.Button)
    else
        SmartNavigation_MarkFrameIgnored(self.Button)
        SmartNavigation_AddIgnoreInputNavigationOverride(self.Checkbox,SMART_NAV_INPUT_DIRECTION.RIGHT)
    end
end
function paired:EvaluateState()
    list.EvaluateState(self)
    local enabled=self:IsEnabled()
    if self.data.OnEvaluateState then self.data.OnEvaluateState(self) end
    local allow=not self.data.clickRequiresSet or self:GetSetting():GetValue()
    self.Button:SetText(self:EvaluateName())
    self:SetButtonState(enabled and allow)
    self:DisplayEnabled(enabled)
end
bind("SettingsCheckboxWithButtonControlMixin",paired)

local base={}
function base:SetColor(color) self.Color:SetVertexColor(color:GetRGB()) end
function base:SetColorRGB(r,g,b) self.Color:SetVertexColor(r,g,b) end
function base:SetBorderColor(color) self.SwatchBg:SetVertexColor(color:GetRGB()) end
function base:OnEnter() self:SetBorderColor(NORMAL_FONT_COLOR) end
function base:OnLeave() self:SetBorderColor(HIGHLIGHT_FONT_COLOR) end
function base:OnShow()
    PixelUtil.SetSize(self.SwatchBg,14,14)
    PixelUtil.SetSize(self.InnerBorder,12,12)
    PixelUtil.SetSize(self.Color,10,10)
end
bind("ColorSwatchMixin",base)
local swatch={}
function swatch:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    DefaultTooltipMixin.OnLoad(self)
    self.tooltipXOffset=0
end
function swatch:Init(value,tip,initial)
    self:SetValue(value)
    self:SetTooltipFunc(tip)
    local color=CreateColor(0,0,0,0)
    local function update(r,g,b)
        color:SetRGB(r,g,b)
        self:TriggerEvent(SettingsColorSwatchMixin.Event.OnValueChanged,color:GenerateHexColor())
    end
    self:SetScript("OnClick",function(b)
        local r,g,blue=initial():GetRGB()
        ColorPickerFrame:SetupColorPickerAndShow({swatch=b,r=r,g=g,b=blue,
            swatchFunc=function() update(ColorPickerFrame:GetColorRGB()) end,
            cancelFunc=function() update(ColorPickerFrame:GetPreviousValues()) end})
    end)
    self:SetValue(value)
end
function swatch:Release() self:SetScript("OnClick",nil) end
function swatch:SetValue(v) self:SetColorValue(CreateColorFromHexString(v)) end
function swatch:SetColorValue(c) self:SetColor(c) end
function swatch:OnEnter() DefaultTooltipMixin.OnEnter(self); ColorSwatchMixin.OnEnter(self) end
function swatch:OnLeave() DefaultTooltipMixin.OnLeave(self); ColorSwatchMixin.OnLeave(self) end
bind("SettingsColorSwatchMixin",swatch)
bind("SettingsColorSwatchMixin",base)

local color={OnSettingValueChanged=changed}
function color:OnLoad()
    control.OnLoad(self)
    self.ColorSwatch=CreateFrame("Button",nil,self,"SettingsColorSwatchTemplate")
    self.ColorSwatch:SetPoint("LEFT",self,"CENTER",-73,0)
end
function color:Init(i)
    control.Init(self,i)
    local s=self:GetSetting()
    self.ColorSwatch:Init(s:GetValue(),tooltip(i),function() return CreateColorFromHexString(s:GetValue()) end)
    self.cbrHandles:RegisterCallback(self.ColorSwatch,SettingsColorSwatchMixin.Event.OnValueChanged,self.OnSwatchValueChanged,self)
    self.Tooltip:SetScript("OnMouseUp",function(_,key,inside)
        if key=="LeftButton" and inside then self.ColorSwatch:Click() end
    end)
    self:EvaluateState()
    if not era then navigate(self,self.ColorSwatch) end
end
function color:OnSwatchValueChanged(v) self:GetSetting():SetValue(v) end
function color:SetValue(v) self.ColorSwatch:SetValue(v) end
function color:Release() self.ColorSwatch:Release(); control.Release(self) end
function color:EvaluateState()
    list.EvaluateState(self)
    local enabled=self:IsEnabled()
    self:SetButtonState(enabled)
    self:DisplayEnabled(enabled)
end
bind("SettingsColorSwatchControlMixin",color)

local pairColor={OnSmartNavSelect=selectRow,OnSmartNavDeselect=deselectRow,SetValue=setChecked,OnSettingValueChanged=changed}
function pairColor:OnLoad()
    control.OnLoad(self)
    loadCheckbox(self)
    self.ColorSwatch=CreateFrame("Button",nil,self,"ColorSwatchTemplate")
    self.ColorSwatch:SetPoint("LEFT",self.Checkbox,"RIGHT",12,-2)
end
function pairColor:Init(i)
    control.Init(self,i)
    initCheckbox(self,self:GetSetting(),tooltip(i))
    local b=self.ColorSwatch
    b:SetScript("OnClick",self.data.OnSwatchClick)
    b:SetScript("OnEnter",function()
        local t=GetAppropriateTooltip()
        t:SetOwner(self.ColorSwatch,"ANCHOR_RIGHT")
        GameTooltip_SetTitle(t,self.data.swatchTooltipTitle)
        GameTooltip_AddNormalLine(t,self.data.swatchTooltipText)
        t:Show()
    end)
    b:SetScript("OnLeave",function() GetAppropriateTooltip():Hide() end)
    if self.data.initialSwatchColorFn then b:SetColor(self.data.initialSwatchColorFn()) end
    self:EvaluateState()
    if not era then
        SmartNavigation_MarkFrameIgnored(self.Checkbox)
        SmartNavigation_MarkFrameFocusable(self)
        navigate(self,self,b)
    end
end
function pairColor:OnCheckboxValueChanged(v)
    self:GetElementData():GetSetting():SetValue(v)
    sound(v)
    self:GetSetting():SetValue(v)
end
function pairColor:Release()
    self.Checkbox:Release()
    self.ColorSwatch:SetScript("OnClick",nil)
    control.Release(self)
end
function pairColor:SetButtonState(enabled) self.ColorSwatch:SetEnabled(enabled) end
function pairColor:EvaluateState()
    list.EvaluateState(self)
    local enabled=self:IsEnabled()
    self:SetButtonState(enabled and (not self.data.clickRequiresSet or self:GetSetting():GetValue()~=self.data.invertClickRequiresSet))
    self:DisplayEnabled(enabled)
end
bind("SettingsCheckboxWithColorSwatchControlMixin",pairColor)

if era then return end
bind("SettingsButtonNarrationContextMixin",{NarrationGetContext=function(self)
    return NarrationUtil.MakeNarrationString(NARRATION_OBJECT_BUTTON,self:GetParent():GetNarrationIndexString())
end})
bind("SettingsSliderNarrationContextMixin",{NarrationGetContext=function(self)
    return NarrationUtil.MakeNarrationString(NarrationSliderMixin.NarrationGetContext(self.Slider),
        NarrationSliderMixin.NarrationGetDescription(self.Slider),self:GetParent():GetNarrationIndexString())
end})
local function footer(name,combined,picker)
    local mixin=_G[name.."Mixin"]
    if not mixin or not mixin.bindingGroup or mixin.bindingGroup.promptedBindings then return end
    local group=GamepadSharedUtility.CreatePromptedBindingFooter(UIParent or GlueParent,name)
    if picker then
        group:AddFunctionBinding(GAMEPAD_FACE_TOP,function() SmartNavigation:GetCurrentButton().ColorSwatch:Click() end)
    else
        local function step(forward)
            return function()
                local r=SmartNavigation:GetCurrentButton()
                if not combined or r.Checkbox:GetChecked() then r.SliderWithSteppers:OnStepperClicked(forward) end
            end
        end
        group:AddFunctionBinding(GAMEPAD_DPAD_LEFT,step(false))
        group:AddFunctionBinding(GAMEPAD_DPAD_RIGHT,step(true))
    end
    if combined then
        group:AddFunctionBinding(GAMEPAD_FACE_BOTTOM,function() SmartNavigation:GetCurrentButton().Checkbox:Click() end)
    end
    group:Finalize()
    mixin.bindingGroup=group
    for key,fn in pairs(group) do
        local path=name.."Mixin.bindingGroup."..key
        if type(fn)=="function" and st.generated[path] and fn~=st.generated[path] then
            st.generated[path],st.installedFrom[path]=nil,"fake_settingsinputs.lua"
            installed[#installed+1]=path
        end
    end
end
footer("SettingsSliderControl",false,false)
footer("SettingsCheckboxSliderControl",true,false)
footer("SettingsCheckboxWithColorSwatchControl",true,true)
