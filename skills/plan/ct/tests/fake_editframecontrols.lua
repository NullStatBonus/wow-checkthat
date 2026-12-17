-- Blizzard_EditMode/Shared/EditModeSystemTemplates.lua
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_editframecontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local base=EditModeSystemMixin
if not (base and Enum and Enum.EditModeAuraFrameSetting) then return end
local function dispatch(keys,methods,after,unconditional)
    local handlers={}
    for name in pairs(methods) do
        local suffix=name:match("^UpdateSystemSetting(.+)$")
        if suffix and keys[suffix] then handlers[keys[suffix]]=name end
        if keys==Enum.EditModeChatFrameSetting and (suffix=="Width" or suffix=="Height") then
            handlers[keys[suffix.."Hundreds"]]=name
            handlers[keys[suffix.."TensAndOnes"]]=name
        elseif suffix=="IconLimit" then
            handlers[keys.IconLimitBuffFrame],handlers[keys.IconLimitDebuffFrame]=name,name
        end
    end
    return function(self,key,entire)
        base.UpdateSystemSetting(self,key,entire)
        if not self:IsSettingDirty(key) then return end
        local method=handlers[key]
        if method and (unconditional or self:HasSetting(key)) then
            if method=="UpdateSystemSettingOrientation" then self[method](self,entire)
            else self[method](self) end
            if method=="UpdateSystemSettingShowDispelType" then self:UpdateAuraButtons() end
        end
        if after and not entire then self[after](self) end
        self:ClearDirtySetting(key)
    end
end
local function selection(self,left,right,top,bottom)
    self.Selection:ClearAllPoints()
    self.Selection:SetPoint("TOPLEFT",self,"TOPLEFT",left,top or 0)
    self.Selection:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",right,bottom or 0)
end

local chat,ck={},Enum.EditModeChatFrameSetting
function chat:UpdateSystem(info)
    base.UpdateSystem(self,info)
    self:RefreshSystemPosition()
end
function chat:MarkSystemPositionDirty() self.systemPositionDirty=true end
function chat:RefreshSystemPosition()
    if self.systemPositionDirty then
        self:OnSystemPositionChange()
        self.systemPositionDirty=false
    end
end
function chat:OnEditModeEnter()
    base.OnEditModeEnter(self)
    FCF_SelectDockFrame(self)
    FCF_SetLocked(self,false)
    self.EditModeResizeButton:Show()
end
function chat:OnEditModeExit()
    base.OnEditModeExit(self)
    FCF_SetLocked(self,true)
    self.EditModeResizeButton:Hide()
end
function chat:EditMode_OnResized()
    local k=Enum.EditModeChatFrameDisplayOnlySetting
    local w,h=math.floor(self:GetWidth()),math.floor(self:GetHeight())
    EditModeManagerFrame:OnSystemSettingChange(self,k.Width,w)
    EditModeManagerFrame:OnSystemSettingChange(self,k.Height,h)
end
for _,axis in ipairs({"Width","Height"}) do
    local hundreds,rest=axis.."Hundreds",axis.."TensAndOnes"
    chat["UpdateSystemSetting"..axis]=function(self)
        local size
        if self:HasSetting(ck[hundreds]) and self:HasSetting(ck[rest]) then
            size=self:GetSettingValue(ck[hundreds],true)*100+self:GetSettingValue(ck[rest],true)
        else size=self["Get"..axis](self) end
        if axis=="Width" then self:SetSize(math.floor(size),self:GetHeight())
        else self:SetSize(self:GetWidth(),math.floor(size)) end
        self:MarkSystemPositionDirty()
    end
end
chat.UpdateSystemSetting=dispatch(ck,chat,"RefreshSystemPosition")
bind("EditModeChatFrameSystemMixin",chat)
local resize={}
function resize:OnMouseDown()
    self:SetButtonState("PUSHED",true)
    self:GetHighlightTexture():Hide()
    self:GetParent():StartSizing("BOTTOMRIGHT")
end
function resize:OnMouseUp()
    self:SetButtonState("NORMAL",false)
    self:GetHighlightTexture():Show()
    local frame=self:GetParent()
    frame:StopMovingOrSizing()
    frame:EditMode_OnResized()
end
bind("EditModeChatFrameResizeButtonMixin",resize)

local cast,k={},Enum.EditModeCastBarSetting
for _,name in ipairs({"OnDragStart","ResetToDefaultPosition"}) do
    cast[name]=function(self)
        EditModeManagerFrame:OnSystemSettingChange(self,k.LockToPlayerFrame,0)
        base[name](self)
    end
end
function cast:OnEditModeExit()
    base.OnEditModeExit(self)
    self.isInEditMode=false
    self:UpdateShownState()
end
function cast:ApplySystemAnchor()
    if self:GetSettingValueBool(k.LockToPlayerFrame) then PlayerFrame_AttachCastBar()
    else
        PlayerFrame_DetachCastBar()
        base.ApplySystemAnchor(self)
    end
    self:UpdateSystemSettingBarSize()
end
function cast:ShouldResetSettingsDialogAnchors() return true end
function cast:ShouldShowSetting(key) return not not base.ShouldShowSetting(self,key) end
function cast:SetupSettingsDialogAnchor()
    self.settingsDialogAnchor=AnchorUtil.CreateAnchor("LEFT",UIParent,"CENTER",100)
end
function cast:AnchorSelectionFrame()
    local locked=self:GetSettingValueBool(k.LockToPlayerFrame)
    if locked~=self.lockedToPlayerFrame then
        self.lockedToPlayerFrame=locked
        selection(self,locked and -20 or 0,0,self.editModeSelectionTopOffset,self.editModeSelectionBottomOffset)
    end
    self:UpdateClampOffsets()
end
function cast:UpdateSystemSettingLockToPlayerFrame()
    if self:GetSettingValueBool(k.LockToPlayerFrame) then
        PlayerFrame_AttachCastBar()
        self:UpdateSystemSettingBarSize()
        self:OnSystemPositionChange()
    elseif not self:IsInDefaultPosition() and self.attachedToPlayerFrame then
        self:SetParent(UIParent)
        self:UpdateSystemSettingBarSize()
        PlayerFrame_DetachCastBar()
        self:BreakFrameSnap()
    end
end
function cast:UpdateSystemSettingShowCastTime()
    self:SetCastTimeTextShown(self:GetSettingValueBool(k.ShowCastTime))
end
function cast:UpdateSystemSettingBarSize()
    local scale=self:GetSettingValue(k.BarSize)/100
    if self:GetSettingValueBool(k.LockToPlayerFrame) then
        self:SetScale(scale/PlayerFrame:GetScale())
        PlayerFrame_AttachCastBar()
    else self:SetScale(scale) end
end
cast.UpdateSystemSetting=dispatch(k,cast,nil,true)
bind("EditModeCastBarSystemMixin",cast)

local tracker,tk={},Enum.EditModeObjectiveTrackerSetting
function tracker:OnEditModeEnter()
    base.OnEditModeEnter(self)
    self.wascollapsedOnEditModeEnter=self.collapsed
    if self.collapsed then ObjectiveTrackerFrame:Expand() end
end
function tracker:OnEditModeExit()
    base.OnEditModeExit(self)
    if self.wascollapsedOnEditModeEnter and not self.collapsed then ObjectiveTrackerFrame:Collapse() end
end
for _,name in ipairs({"OnDragStop","ResetToDefaultPosition"}) do
    tracker[name]=function(self)
        base[name](self)
        ObjectiveTrackerFrame:UpdateHeight()
    end
end
function tracker:AnchorSelectionFrame()
    if not self.selectedAnchored then
        self.selectedAnchored=true
        selection(self,-30,0)
    end
end
function tracker:ShouldShowSetting(key)
    return base.ShouldShowSetting(self,key) and (key~=tk.Height or not self:IsInDefaultPosition())
end
function tracker:UpdateSystemSettingHeight()
    self.editModeHeight=self:GetSettingValue(tk.Height)
    ObjectiveTrackerFrame:UpdateHeight()
end
function tracker:UpdateSystemSettingOpacity() ObjectiveTrackerManager:SetOpacity(self:GetSettingValue(tk.Opacity)) end
function tracker:UpdateSystemSettingTextSize() ObjectiveTrackerManager:SetTextSize(self:GetSettingValue(tk.TextSize)) end
function tracker:OnAnyEditModeSystemAnchorChanged()
    base.OnAnyEditModeSystemAnchorChanged(self)
    ObjectiveTrackerFrame:Update(OBJECTIVE_TRACKER_UPDATE_MOVED)
end
tracker.UpdateSystemSetting=dispatch(tk,tracker)
bind("EditModeObjectiveTrackerSystemMixin",tracker)

local aura,ak={},Enum.EditModeAuraFrameSetting
local function horizontal(self)
    return self:DoesSettingValueEqual(ak.Orientation,Enum.AuraFrameOrientation.Horizontal)
end
function aura:OnEditModeExit()
    base.OnEditModeExit(self)
    self:SetIsEditing(false)
    self:Update()
end
function aura:AnchorSelectionFrame()
    if self.systemIndex==Enum.EditModeAuraFrameSystemIndices.BuffFrame then selection(self,0,-15) end
    self:UpdateClampOffsets()
end
function aura:UpdateDisplayInfoOptions(info)
    local wrap=info.setting==ak.IconWrap
    if not wrap and info.setting~=ak.IconDirection then return info end
    local copy=CopyTable(info)
    local prefix="HUD_EDIT_MODE_SETTING_AURA_FRAME_ICON_"..(wrap and "WRAP_" or "DIRECTION_")
    local vertical=wrap==horizontal(self)
    copy.options[1].text=_G[prefix..(vertical and "DOWN" or "LEFT")]
    copy.options[2].text=_G[prefix..(vertical and "UP" or "RIGHT")]
    return copy
end
function aura:UpdateSystem(info)
    base.UpdateSystem(self,info)
    self:UpdateGridLayout()
end
function aura:UpdateSystemSettingOrientation(entire)
    self.AuraContainer.isHorizontal=horizontal(self)
    if entire then return end
    -- Both clients alias Left/Down to 0 and Right/Up to 1 on both axes.
    local wrap,dir=self:GetSettingValue(ak.IconWrap),self:GetSettingValue(ak.IconDirection)
    local newDir=(wrap==0 or wrap==1) and wrap or nil
    local newWrap=(dir==0 or dir==1) and dir or nil
    if newWrap then EditModeManagerFrame:OnSystemSettingChange(self,ak.IconDirection,newDir) end
    if newDir then EditModeManagerFrame:OnSystemSettingChange(self,ak.IconWrap,newWrap) end
end
function aura:UpdateSystemSettingIconWrap()
    local wrap=self:GetSettingValue(ak.IconWrap)
    if horizontal(self) then self.AuraContainer.addIconsToTop=wrap~=Enum.AuraFrameIconWrap.Down
    else self.AuraContainer.addIconsToRight=wrap~=Enum.AuraFrameIconWrap.Left end
end
function aura:UpdateSystemSettingIconDirection()
    local dir=self:GetSettingValue(ak.IconDirection)
    if horizontal(self) then self.AuraContainer.addIconsToRight=dir~=Enum.AuraFrameIconDirection.Left
    else self.AuraContainer.addIconsToTop=dir~=Enum.AuraFrameIconDirection.Down end
end
function aura:UpdateSystemSettingIconLimit()
    self.AuraContainer.iconStride=self:GetSettingValue(self:GetIconLimitSettingEnum())
end
function aura:UpdateSystemSettingIconSize() self.AuraContainer.iconScale=self:GetSettingValue(ak.IconSize)/100 end
function aura:UpdateSystemSettingIconPadding() self.AuraContainer.iconPadding=self:GetSettingValue(ak.IconPadding) end
function aura:UpdateSystemSettingVisibleSetting()
    self.visibleSetting=self:GetSettingValue(ak.VisibleSetting)
    self:UpdateShownState()
end
function aura:UpdateSystemSettingOpacity() self:SetAlpha(self:GetSettingValue(ak.Opacity)/100) end
function aura:UpdateSystemSettingShowDispelType()
    self.AuraContainer.showDispelType=self:GetSettingValueBool(ak.ShowDispelType)
    if era then C_UnitAuras.TriggerPrivateAuraShowDispelType(self.AuraContainer.showDispelType)
    else self:UpdatePrivateAuraAnchors() end
end
aura.UpdateSystemSetting=dispatch(ak,aura,"UpdateGridLayout")
bind("EditModeAuraFrameSystemMixin",aura)
