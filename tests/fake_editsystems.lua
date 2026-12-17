-- Blizzard_EditMode/Shared/EditModeSystemTemplates.lua on both tracks.
local st,installed,era=...
local viewer,meter,resource={},{},{}
local function install(system,methods,settings)
    local name="EditMode"..system.."SystemMixin"
    local mixin=rawget(_G,name)
    if not mixin then return end
    local enum="EditMode"..system.."Setting"
    for key,apply in pairs(settings) do
        local method="UpdateSystemSetting"..(key=="Numbers" and "NumberDisplayType" or key)
        methods[method]=function(self) apply(self,Enum[enum][key]) end
    end
    function methods:UpdateSystemSetting(setting,entire)
        EditModeSystemMixin.UpdateSystemSetting(self,setting,entire)
        if not self:IsSettingDirty(setting) then return end
        if methods==resource or self:HasSetting(setting) then
            for key in pairs(settings) do
                if Enum[enum][key]==setting then
                    if key=="Orientation" then self:UpdateSystemSettingOrientation(entire)
                    elseif key=="Numbers" then self:UpdateSystemSettingNumberDisplayType()
                    elseif methods~=resource or self:HasSetting(setting) then self["UpdateSystemSetting"..key](self) end
                    break
                end
            end
        end
        if methods~=resource and not entire then self:RefreshLayout() end
        self:ClearDirtySetting(setting)
    end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and mixin[key]==st.generated[path] then
            mixin[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_editsystems.lua"
            installed[#installed+1]=path
        end
    end
end
local function field(key)
    return function(self,k) self[key]=self:GetSettingValue(k) end
end
local function setter(key)
    return function(self,k) self[key](self,self:GetSettingValue(k)) end
end
local function boolean(key)
    return function(self,k) self[key](self,self:GetSettingValueBool(k)) end
end
local function toggle(key)
    return function(self,k) self[key](self,self:GetSettingValue(k)==1) end
end
local function opacity(self,k) self:SetAlpha(self:GetSettingValue(k)/100) end
function viewer:OnUpdateSystem(dirty)
    EditModeSystemMixin.OnUpdateSystem(self,dirty)
    if dirty then self:RefreshLayout() end
end
meter.OnUpdateSystem=viewer.OnUpdateSystem
function viewer:OnEditModeExit()
    EditModeSystemMixin.OnEditModeExit(self)
    self:SetIsEditing(false)
end
function viewer:ShouldShowSetting(k)
    if not EditModeSystemMixin.ShouldShowSetting(self,k) then return false end
    local i,s=Enum.EditModeCooldownViewerSystemIndices,Enum.EditModeCooldownViewerSetting
    if self.systemIndex==i.Essential or self.systemIndex==i.Utility then
        return k~=s.BarContent and k~=s.HideWhenInactive
    elseif self.systemIndex==i.BuffIcon then return k~=s.IconLimit and k~=s.BarContent
    elseif self.systemIndex==i.BuffBar then return k~=s.Orientation and k~=s.IconLimit and k~=s.IconDirection end
    return true
end
function viewer:UseSettingAltName(k)
    local s=Enum.EditModeCooldownViewerSetting
    return k==s.IconLimit and not self:DoesSettingValueEqual(s.Orientation,Enum.CooldownViewerOrientation.Vertical)
end
function viewer:UpdateDisplayInfoOptions(info)
    local s=Enum.EditModeCooldownViewerSetting
    if info.setting~=s.IconDirection then return info end
    local copy=CopyTable(info)
    local horizontal=self:DoesSettingValueEqual(s.Orientation,Enum.CooldownViewerOrientation.Horizontal)
    local prefix="HUD_EDIT_MODE_SETTING_COOLDOWN_VIEWER_ICON_DIRECTION_"
    copy.options[1].text=_G[prefix..(horizontal and "LEFT" or "DOWN")]
    copy.options[2].text=_G[prefix..(horizontal and "RIGHT" or "UP")]
    return copy
end
function viewer:AddExtraButtons(pool)
    EditModeSystemMixin.AddExtraButtons(self,pool)
    if not Kiosk.IsEnabled() then
        local b=pool:Acquire()
        b.layoutIndex=5
        b:SetText(HUD_EDIT_MODE_COOLDOWN_VIEWER_SETTINGS)
        b:SetOnClickHandler(function() CooldownViewerSettings:ShowUIPanel(true) end)
        if not era then b:SetNewTagID("ADVANCED_COOLDOWN_SETTINGS1") end
        b:Show()
    end
    local b=pool:Acquire()
    b.layoutIndex=6
    b:SetText(HUD_EDIT_MODE_COOLDOWN_VIEWER_OPTIONS)
    b:SetOnClickHandler(function() CooldownViewerSettings:ShowOptionsPanel(true) end)
    b:Show()
    return true
end
install("CooldownViewer",viewer,{
    Orientation=field("orientationSetting"),IconLimit=field("iconLimit"),IconDirection=field("iconDirection"),
    IconSize=function(self,k) self.iconScale=self:GetSettingValue(k)/100 end,
    IconPadding=field("iconPadding"),Opacity=opacity,
    VisibleSetting=function(self,k) self.visibleSetting=self:GetSettingValue(k) self:UpdateShownState() end,
    BarContent=setter("SetBarContent"),HideWhenInactive=toggle("SetHideWhenInactive"),
    ShowTimer=toggle("SetTimerShown"),ShowTooltips=toggle("SetTooltipsShown"),
    BarWidthScale=function(self,k) self:SetBarWidthScale(self:GetSettingValue(k)/100) end,
})
function meter:OnSystemLoad()
    EditModeSystemMixin.OnSystemLoad(self)
    self.EditModeResizeButton:SetScript("OnMouseDown",function(b)
        b:SetButtonState("PUSHED",true)
        b:GetHighlightTexture():Hide()
        self:StartSizing("BOTTOMRIGHT")
    end)
    self.EditModeResizeButton:SetScript("OnMouseUp",function(b)
        b:SetButtonState("NORMAL",false)
        b:GetHighlightTexture():Show()
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        EditModeManagerFrame:OnSystemSettingChange(self,Enum.EditModeDamageMeterSetting.FrameWidth,self:GetWidth())
        EditModeManagerFrame:OnSystemSettingChange(self,Enum.EditModeDamageMeterSetting.FrameHeight,self:GetHeight())
    end)
    local s=Enum.EditModeDamageMeterSetting
    local w,h=self.settingDisplayInfoMap[s.FrameWidth],self.settingDisplayInfoMap[s.FrameHeight]
    self:SetResizeBounds(w.minValue,h.minValue,w.maxValue,h.maxValue)
end
function meter:OnEditModeEnter()
    EditModeSystemMixin.OnEditModeEnter(self)
    self.EditModeResizeButton:Show()
    self:SetResizable(true)
end
function meter:OnEditModeExit()
    EditModeSystemMixin.OnEditModeExit(self)
    self.EditModeResizeButton:Hide()
    self:SetResizable(false)
    self:SetIsEditing(false)
end
function meter:ShouldShowSetting(k) return not not EditModeSystemMixin.ShouldShowSetting(self,k) end
install("DamageMeter",meter,{
    Visibility=function(self,k) self.visibility=self:GetSettingValue(k) self:UpdateShownState() end,
    Style=setter("SetStyle"),Numbers=setter("SetNumberDisplayType"),
    FrameWidth=function(self,k) self:SetSize(self:GetSettingValue(k),self:GetHeight()) end,
    FrameHeight=function(self,k) local h=self:GetSettingValue(k) self:SetSize(self:GetWidth(),h) end,
    BarHeight=setter("SetBarHeight"),Padding=setter("SetBarSpacing"),Transparency=setter("SetWindowTransparency"),
    ShowSpecIcon=boolean("SetShowBarIcons"),ShowClassColor=boolean("SetUseClassColor"),
    TextSize=setter("SetTextSize"),BackgroundTransparency=setter("SetBackgroundTransparency"),
})
-- Camelot/EditModeSystemTemplates.lua overrides the shared visibility rule.
if not era then
    function resource:ShouldShowSetting(k)
        if k==Enum.EditModePersonalResourceDisplaySetting.HideClassInfoOnPlayerFrame then return false end
        return EditModeSystemMixin.ShouldShowSetting(self,k)
    end
end
function resource:OnEditModeExit()
    EditModeSystemMixin.OnEditModeExit(self)
    self:SetIsInEditMode(false)
end
function resource:UpdateDisplayInfoOptions(info)
    local k,s=info.setting,Enum.EditModePersonalResourceDisplaySetting
    local tooltip
    if (k==s.HideClassInfo or k==s.HideClassInfoOnPlayerFrame) and not self:HasClassInfo() then
        tooltip=HUD_EDIT_MODE_PERSONAL_RESOURCE_DISPLAY_NO_CLASS_RESOURCES_TOOLTIP
    elseif k==s.HideAltPower and not self:HasAlternatePowerBar() then
        tooltip=HUD_EDIT_MODE_PERSONAL_RESOURCE_DISPLAY_NO_ALT_POWER_BAR_TOOLTIP
    else return info end
    local copy=CopyTable(info)
    copy.disabled,copy.disabledTooltipText=true,tooltip
    return copy
end
install("PersonalResourceDisplay",resource,{
    HideHealth=boolean("SetHideHealth"),HidePower=boolean("SetHidePower"),HideAltPower=boolean("SetHideAltPower"),
    HideClassInfo=boolean("SetHideClassInfo"),HideClassInfoOnPlayerFrame=boolean("SetHideClassInfoOnPlayerFrame"),
    VisibleSetting=setter("SetVisibleSetting"),HealthBarHeight=setter("SetHealthBarHeight"),
    PowerBarHeight=setter("SetPowerBarHeight"),Padding=setter("SetBarPadding"),Opacity=opacity,
    Size=setter("SetSize"),ShowClassColor=boolean("SetShowClassColor"),BarWidth=setter("SetBarWidth"),
    ShowBarText=boolean("SetShowBarText"),
})
