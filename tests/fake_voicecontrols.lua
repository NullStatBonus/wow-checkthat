-- SharedXML property controls and Blizzard_UnitPopup/UnitPopupCustomControls.lua
local st,installed,era=...
local function bind(name,methods)
    local owner=rawget(_G,name)
    if not owner then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and owner[key]==st.generated[path] then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_voicecontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local p,slider,button={},{},{}
local function subscribe(self,field,key,callback)
    self[field]=self[field] or {}
    self[field][key]=callback or self.UpdateVisibleState
end
function p:RegisterStateUpdateEvent(key,callback)
    subscribe(self,"stateUpdateEvents",key,callback)
    self:RegisterEvent(key)
end
function p:UnregisterStateUpdateEvent(key)
    if self.stateUpdateEvents then
        self.stateUpdateEvents[key]=nil
        self:UnregisterEvent(key)
    end
end
function p:RegisterPropertyChangeHandler(key,callback) subscribe(self,"propertyChangeEvents",key,callback) end
function p:UnregisterPropertyChangeHandler(key)
    if self.propertyChangeEvents then self.propertyChangeEvents[key]=nil end
end
function p:OnEvent(event,...)
    local fn=self.stateUpdateEvents and self.stateUpdateEvents[event]
    if fn then fn(self,...) end
end
function p:OnPropertyChanged(key,...)
    local fn=self.propertyChangeEvents and self.propertyChangeEvents[key]
    if fn then fn(self,...) end
end
for _,kind in ipairs({"Accessor","Mutator"}) do
    local key,pass=kind:lower(),"shouldPassSelfTo"..kind
    p["Set"..kind.."Function"]=function(self,fn) self[key],self[pass]=fn,false end
    p["Set"..kind.."FunctionThroughSelf"]=function(self,fn) self[key],self[pass]=fn,true end
    p["Call"..kind]=function(self,...)
        if self[pass] then return self[key](self,...) end
        return self[key](...)
    end
end
function p:SetVisibilityQueryFunction(fn) assert(type(fn)=="function") self.isVisible=fn end
function p:CallVisibilityQuery()
    if self.isVisible then return self:isVisible() end
    return true
end
function p:UpdateVisibleState()
    local visible=self:CallVisibilityQuery()
    self:SetShown(visible)
    return visible
end
function p:AddStateTooltipString(state,text)
    self.tooltipStrings=self.tooltipStrings or {}
    self.tooltipStrings[state]=text
end
function p:GetStateTooltipString(state) return self.tooltipStrings and self.tooltipStrings[state] or "" end
function p:SetTooltipFunction(fn) self.tooltipFunction=fn end
function p:GetTooltipFunction() return self.tooltipFunction end
function p:SetTooltip(state)
    local tip=self.tooltipFrame
    tip:ClearLines()
    tip:SetOwner(self,self.tooltipPoint or "ANCHOR_RIGHT")
    local fn=self:GetTooltipFunction()
    GameTooltip_SetTitle(tip,fn and fn(state) or self:GetStateTooltipString(state))
    tip:Show()
end
function p:UpdateTooltipForState(state)
    if self.tooltipFrame and self.tooltipFrame:GetOwner()==self then self:SetTooltip(state) end
end
function p:OnEnter() if self.tooltipFrame then self:SetTooltip(self:CallAccessor()) end end
function p:OnLeave() if self.tooltipFrame then self.tooltipFrame:Hide() end end
bind("PropertyBindingMixin",p)
function slider:OnValueChanged(value,mouse)
    if mouse then self:CallMutator(value) end
    self:OnPropertyChanged("OnValueChanged",value,mouse)
end
function slider:UpdateVisibleState()
    if not PropertyBindingMixin.UpdateVisibleState(self) then return end
    local value=self:CallAccessor()
    self:SetEnabled(value~=nil)
    if value~=nil then self:SetValue(value) end
end
bind("PropertySliderMixin",slider)
function button:OnLoad()
    if self.fixedWidth then self:SetWidth(self.fixedWidth) end
    if self.fixedHeight then self:SetHeight(self.fixedHeight) end
    if self.iconKey then
        self.Icon=self:CreateTexture(nil,"OVERLAY")
        if self.fixedIconWidth and self.fixedIconHeight then self.Icon:SetSize(self.fixedIconWidth,self.fixedIconHeight) end
        self.Icon:SetPoint("CENTER")
    end
    if self.normalAtlas then self:SetNormalAtlas(self.normalAtlas) end
    if self.pushedAtlas then self:SetPushedAtlas(self.pushedAtlas) end
    self:UpdateHighlight()
end
function button:OnClick()
    local key=self.customToggleFunctionName
    if key then self[key](self) else self:CallMutator(not self:CallAccessor()) end
end
function button:SetIconStateQueryFunction(fn) self.iconStateQuery=fn end
function button:AddStateAtlas(state,atlas)
    self.stateAtlases=self.stateAtlases or {}
    self.stateAtlases[state]=atlas
end
function button:AddStateAtlasFallback(atlas) self.stateAtlasFallback=atlas end
function button:GetStateAtlas(state) return self.stateAtlases and self.stateAtlases[state] or self.stateAtlasFallback or "" end
function button:SetUseIconAsHighlight(value)
    if value~=self.useIconAsHighlight then self.useIconAsHighlight,self.needsHighlightAnchorUpdate=value,true end
end
function button:IsUsingIconAsHighlight() return self.useIconAsHighlight end
function button:HasHighlightAtlas() return self.highlightAtlas~=nil and self.highlightAtlas~="" end
function button:ClearHighlight() self:ClearHighlightTexture() end
function button:SetHighlight(atlas)
    if atlas then self:SetHighlightAtlas(atlas,"ADD") else self:ClearHighlight() end
end
function button:UpdateHighlight(state)
    local icon=self:IsUsingIconAsHighlight()
    if self:HasHighlightAtlas() then self:SetHighlight(self.highlightAtlas)
    elseif icon then
        self:SetHighlight(self:GetStateAtlas(state))
        self:GetHighlightTexture():SetAlpha(.7)
    else self:ClearHighlight() end
    if self.needsHighlightAnchorUpdate then
        self.needsHighlightAnchorUpdate=nil
        local tex=self:GetHighlightTexture()
        if tex then tex:ClearAllPoints() tex:SetAllPoints(icon and self.Icon or self) end
    end
end
function button:SetIconToState(state)
    if self.Icon then self.Icon:SetAtlas(self:GetStateAtlas(state)) end
    self:UpdateHighlight(state)
end
function button:UpdateVisibleState()
    if PropertyBindingMixin.UpdateVisibleState(self) then
        local state=self:CallAccessor()
        self:SetIconToState(state)
        self:UpdateTooltipForState(state)
    end
end
function button:OnMouseDown()
    if self.Icon then
        self.Icon:SetAlpha(self.iconPushedAlpha or 1)
        self.Icon:SetPoint("CENTER",self,"CENTER",self.iconPushedOffsetX or -1,self.iconPushedOffsetY or -1)
    end
end
function button:OnMouseUp()
    if self.Icon then self.Icon:SetAlpha(self.iconNormalAlpha or 1) self.Icon:SetPoint("CENTER",self,"CENTER",0,0) end
end
bind("PropertyButtonMixin",button)
bind("VoiceToggleButtonMixin",{OnLoad=function(self) PropertyButtonMixin.OnLoad(self) end})

local base,levels,member={},{},{}
function base:GetDesiredSize() return self:GetSize() end
function base:SetContextData(context) self.contextData=context end
function base:GetContextData() return self.contextData end
bind("UnitPopupAttachableFrameMixin",base)
function member:GetPlayerLocation() return self:GetParent():GetContextData().playerLocation end
function member:CallAccessor(...) return self.accessor(self:GetPlayerLocation(),...) end
function member:CallMutator(...) return self.mutator(self:GetPlayerLocation(),...) end
bind("UnitPopupVoiceMemberInfoMixin",member)
function levels:GetVoiceChannelID() return self:GetContextData().voiceChannelID end
function levels:GetVoiceMemberID() return self:GetContextData().voiceMemberID end
function levels:GetVoiceChannel() return self:GetContextData().voiceChannel end
function levels:OnShow() self.Toggle:RegisterEvents() end
function levels:OnHide() self.Toggle:UnregisterEvents() end
function levels:OnAttach()
    self.Toggle:UpdateVisibleState()
    self.Slider:UpdateVisibleState()
end
function levels:OnLoad()
    self.Slider:RegisterPropertyChangeHandler("OnValueChanged",function(_,value)
        self.Text:SetText(FormatPercentage(value/100,true))
    end)
    if not era and InputUtil.IsGamepadUIEnabled() then
        local group=GamepadMode.CreateBindingGroup("VoiceLevelsBindings")
        self.bindings=group
        group:AddFunctionBinding(GAMEPAD_FACE_BOTTOM,function() self.Toggle:Click() end)
        group:AddFunctionBinding(GAMEPAD_DPAD_LEFT,function() self.Slider:SetValue(self.Slider:GetValue()-5) end)
        group:AddFunctionBinding(GAMEPAD_DPAD_RIGHT,function() self.Slider:SetValue(self.Slider:GetValue()+5) end)
    end
end
function levels:OnEnter() if self.bindings then GamepadMode.ActivateBindingGroup(self.bindings) end end
function levels:OnLeave() if self.bindings then GamepadMode.DeactivateBindingGroup(self.bindings) end end
bind("UnitPopupVoiceLevelsMixin",levels)
for key,kind in pairs({Speaker="Output",Microphone="Input",User="Member"}) do
    bind("UnitPopupVoice"..key.."VolumeSliderMixin",{OnLoad=function(self)
        self:SetAccessorFunction(C_VoiceChat["Get"..kind.."Volume"])
        self:SetMutatorFunction(C_VoiceChat["Set"..kind.."Volume"])
    end})
end
local deafen={}
function deafen:OnLoad()
    VoiceToggleButtonMixin.OnLoad(self)
    self:SetAccessorFunction(C_VoiceChat.IsDeafened)
    self:SetMutatorFunction(C_VoiceChat.SetDeafened)
    self:AddStateAtlas(false,"voicechat-icon-speaker")
    self:AddStateAtlas(true,"voicechat-icon-speaker-mute")
    self:AddStateTooltipString(false,VOICE_TOOLTIP_DEAFEN)
    self:AddStateTooltipString(true,VOICE_TOOLTIP_UNDEAFEN)
    self:SetUseIconAsHighlight(true)
end
function deafen:RegisterEvents() self:RegisterStateUpdateEvent("VOICE_CHAT_DEAFENED_CHANGED") end
function deafen:UnregisterEvents() self:UnregisterStateUpdateEvent("VOICE_CHAT_DEAFENED_CHANGED") end
bind("UnitPopupToggleDeafenMixin",deafen)
local function readOnly() error("PropertyFontStringMixin cannot change a property, only read it.") end
bind("PropertyFontStringMixin",{SetMutator=readOnly,SetMutatorFunctionThroughSelf=readOnly,
    SetText=function(self,...) self.Text:SetText(...) end})
local toggle={}
function toggle:OnClick()
    PropertyButtonMixin.OnClick(self)
    self:UpdateVisibleState()
end
function toggle:UpdateTooltipForState(state)
    if self.tooltipFrame and (self.tooltipFrame:GetOwner()==self or self:IsMouseOver()) then self:SetTooltip(state) end
end
for _,event in ipairs({"OnEnter","OnLeave"}) do
    toggle[event]=function(self)
        PropertyBindingMixin[event](self)
        ExecuteFrameScript(self:GetParent():GetParent(),event)
    end
end
bind("UnitPopupVoiceToggleButtonMixin",toggle)
