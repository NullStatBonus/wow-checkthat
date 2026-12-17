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

-- Blizzard_ChatFrame/{Classic,Mainline}/VoiceChatHeadsetButton and
-- Shared/VoiceChatTranscriptionButton. Both share Blizzard_Channels/VoiceUtils.
if st.generated.Voice_IsConnectionError and Voice_IsConnectionError==st.generated.Voice_IsConnectionError then
    function Voice_IsConnectionError(code)
        local status=Enum.VoiceChatStatusCode
        return code==status.ProxyConnectionTimeOut or code==status.ProxyConnectionUnexpectedDisconnect
    end
    st.generated.Voice_IsConnectionError=nil
    st.installedFrom.Voice_IsConnectionError="fake_voicecontrols.lua"
    installed[#installed+1]="Voice_IsConnectionError"
end
local dots,headset,transcription={},{},{}
local function resetDots(self)
    self.Dot1:SetAlpha(0)
    self.Dot2:SetAlpha(0)
    self.Dot3:SetAlpha(0)
end
function dots:OnLoad() self:StopAnimation() end
function dots:PlayAnimation() resetDots(self) self.PendingAnim:Play() end
function dots:StopAnimation() self.PendingAnim:Stop() resetDots(self) end
bind("VoiceChatDotsMixin",dots)
function transcription:SetPendingState(pending)
    if pending then self.PendingDots:PlayAnimation() else self.PendingDots:StopAnimation() end
end
function transcription:SetVoiceChannel(...) self.Button:SetVoiceChannel(...) end
bind("VoiceChatTranscriptionMixin",transcription)
headset.SetPendingState=transcription.SetPendingState
function headset:SetVoiceChannel(...)
    self.Button:SetVoiceChannel(...)
    self.Transcription:SetVoiceChannel(...)
end
for _,method in ipairs({"SetCommunityInfo","SetChannelType","SetChannelName","SetOnClickCallback"}) do
    headset[method]=function(self,...) self.Button[method](self.Button,...) end
end
bind("VoiceChatHeadsetMixin",headset)

local voice,kind=C_VoiceChat,Enum.ChatChannelType
local common,h,t={},{},{}
local events={
    VOICE_CHAT_CHANNEL_REMOVED="OnVoiceChannelRemoved", VOICE_CHAT_CHANNEL_ACTIVATED="OnVoiceChannelActivated",
    VOICE_CHAT_CHANNEL_DEACTIVATED="OnVoiceChannelDeactivated", VOICE_CHAT_LOGOUT="ClearPendingState",
    VOICE_CHAT_ERROR="OnVoiceChatError",
}
local joinEvents={VOICE_CHAT_CHANNEL_JOINED="OnVoiceChannelJoined",VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE="OnVoiceChatPendingChannelJoinState"}
local speechEvents={VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED="OnVoiceChannelTranscribingChanged",VARIABLES_LOADED="Update",CVAR_UPDATE="Update"}
if not era then speechEvents.VOICE_CHAT_ACTIVE_VOICE_PROVIDER_CHANGED="Update" end
local completion="ChannelFrame.VoiceChannelRequestCompleted"
for methods,extra in pairs({[h]=joinEvents,[t]=speechEvents}) do
    function methods:OnLoad()
        for event in pairs(events) do self:RegisterEvent(event) end
        for event in pairs(extra) do self:RegisterEvent(event) end
        if not era and methods==h then EventRegistry:RegisterCallback(completion,self.OnVoiceChannelRequestCompleted,self) end
    end
    function methods:OnEvent(event,...)
        local action=events[event] or extra[event]
        if event=="CVAR_UPDATE" and (...)~="ENABLE_TEXT_TO_SPEECH" and (...)~="speechToText" then return end
        if action then self[action](self,...) end
    end
end
function common:SetOnClickCallback(fn) self.onClickFn=fn end
function common:GetVoiceChannel() return self.linkedVoiceChannel end
function common:GetVoiceChannelID() return self.linkedVoiceChannel and self.linkedVoiceChannel.channelID end
function common:VoiceChannelIDMatches(id) return id==self:GetVoiceChannelID() end
function common:SetVoiceActive(active) self.voiceActive=active self:Update() end
function common:IsVoiceActive() return self.voiceActive end
function common:SetVoiceChannel(channel)
    self.linkedVoiceChannel=channel
    if channel then self:SetVoiceActive(channel.isActive) else self:SetVoiceActive(false) end
end
function common:ClearPendingState() self:GetParent():SetPendingState(false) end
function common:OnVoiceChannelRemoved(id) if self:VoiceChannelIDMatches(id) then self:ClearVoiceChannel() end end
function common:OnVoiceChannelActivated(id) if self:VoiceChannelIDMatches(id) then self:SetVoiceActive(true) end end
function common:OnVoiceChannelDeactivated(id) if self:VoiceChannelIDMatches(id) then self:SetVoiceActive(false) end end
function common:OnVoiceChatError(_,status)
    if Voice_IsConnectionError(status) then self:ClearPendingState() self:ClearVoiceChannel() end
end
function common:OnEnter() self:ShowTooltip() end
function common:OnLeave() GameTooltip:Hide() end
local function paint(self,show,icon,active,disable)
    self:SetShown(show)
    if show then
        local atlas="voicechat-channellist-icon-"..icon..(active and "-on" or "-off")
        if disable then self:SetEnabled(self:ShouldEnable()) self:SetDisabledAtlas(atlas) end
        self:SetNormalAtlas(atlas)
        self:SetHighlightAtlas(atlas)
    end
    if GameTooltip:GetOwner()==self then
        if show then self:ShowTooltip() else GameTooltip:Hide() end
    end
end
function h:ClearVoiceChannel() self:GetParent():SetVoiceChannel(nil) end
function h:SetChannelName(name) self.name=name end
function h:GetChannelName() return self.name or "" end
function h:GetClubID() return self.clubId end
function h:GetStreamID() return self.streamId end
function h:GetChannelType() return self.channelType end
function h:SetChannelType(channelType)
    self.channelType=channelType
    if channelType~=kind.Communities then
        self:GetParent():SetVoiceChannel(voice.GetChannelForChannelType(channelType))
        self:GetParent():SetPendingState(voice.IsChannelJoinPending(channelType))
    end
end
function h:SetCommunityInfo(club,stream)
    self.clubId,self.streamId=club,stream.streamId
    self:SetChannelName(stream.name)
    self:SetChannelType(kind.Communities)
    self:GetParent():SetVoiceChannel(voice.GetChannelForCommunityStream(club,self.streamId))
    self:GetParent():SetPendingState(voice.IsChannelJoinPending(kind.Communities,club,self.streamId))
    if not era then self:SetEnabled(self:ShouldEnable()) end
end
function h:IsCommunityChannel() return (era or self.channelType==kind.Communities) and self.clubId and self.streamId end
function h:VoiceChannelInfoMatches(channelType,club,stream)
    if channelType~=self:GetChannelType() then return false end
    if club and stream then return club==self:GetClubID() and stream==self:GetStreamID() end
    return true
end
function h:OnVoiceChannelJoined(code,id,...)
    if code==Enum.VoiceChatStatusCode.Success and (self:VoiceChannelIDMatches(id) or self:VoiceChannelInfoMatches(...)) then
        self:GetParent():SetVoiceChannel(voice.GetChannel(id))
    end
end
function h:OnVoiceChatPendingChannelJoinState(channelType,club,stream,pending)
    if self:VoiceChannelInfoMatches(channelType,club,stream) then self:GetParent():SetPendingState(pending)
    elseif channelType==kind.None then self:ClearPendingState() end
end
function h:OnVoiceChannelRequestCompleted()
    if self.awaitingVoiceChannelRequest then
        self.awaitingVoiceChannelRequest=nil
        if not self:GetVoiceChannel() then self:ClearPendingState() end
    end
end
function h:OnClick()
    local channel,requested=self:GetVoiceChannel(),true
    if channel then
        if voice.GetActiveChannelID()==channel.channelID then voice.DeactivateChannel(channel.channelID)
        else voice.ActivateChannel(channel.channelID) end
    elseif not era and ChannelFrame:IsVoiceChannelRequestInProgress() then
        self.awaitingVoiceChannelRequest,requested=true,false
    elseif self:IsCommunityChannel() then requested=ChannelFrame:TryJoinCommunityStreamChannel(self.clubId,self.streamId)
    else requested=ChannelFrame:TryJoinVoiceChannelByType(self:GetChannelType(),true) end
    if not era and not requested then self:GetParent():SetPendingState(true) end
    if self.onClickFn then self:onClickFn() end
end
function h:GetClubErrorReason()
    if self.clubId then return voice.GetJoinClubVoiceChannelError(self.clubId) end
    return nil
end
function h:ShowTooltip()
    local tip,message,color=GameTooltip,self:IsVoiceActive() and VOICE_CHAT_LEAVE or VOICE_CHAT_JOIN
    tip:SetOwner(self,"ANCHOR_RIGHT")
    if not era then
        local reason=self:GetClubErrorReason()
        color=RED_FONT_COLOR
        if C_SocialRestrictions.IsAgeVerificationRestricted() then
            message=C_SocialRestrictions.IsAgeVerificationRestrictedMinor() and AGE_RESTRICTED_VOICE_CHAT_MINOR_TOOLTIP or AGE_RESTRICTED_VOICE_CHAT_UNVERIFIED_TOOLTIP
        elseif reason then
            message=reason==Enum.VoiceChannelErrorReason.IsBattleNetChannel and ERR_GROUPS_VOICE_CHAT_DISABLED or VOICECHAT_DISABLED
        elseif not self:IsEnabled() then
            message=voice.IsParentalDisabled() and COMMUNITY_FEATURE_UNAVAILABLE_MUTED or VOICECHAT_DISABLED
        else color=nil end
    end
    GameTooltip_SetTitle(tip,message,color)
    if not era and self:GetChannelType()==kind.DiscordParty and (GetCVarBool("remoteTextToSpeech") or GetCVarBool("speechToText")) then
        GameTooltip_AddErrorLine(tip,DISCORD_VOICE_TTS_STT_UNSUPPORTED,true)
    end
    tip:Show()
end
function h:ShouldShow()
    local channelType=self:GetChannelType()
    if not era then
        if not voice.IsEnabled() then return false end
        if voice.GetActiveVoiceProviderID()==Enum.VoiceProviderID.Discord and channelType==kind.DiscordParty then return true end
    end
    if self:GetVoiceChannel() or self:IsCommunityChannel() and (not era or voice.CanPlayerUseVoiceChat()) then return true end
    if channelType then return C_ChatInfo.IsPartyChannelType(channelType) end
    return false
end
function h:ShouldEnable()
    if era then return h.ShouldShow(self) end
    if not voice.CanPlayerUseVoiceChat() or C_SocialRestrictions.IsAgeVerificationRestricted() then return false end
    if self:IsCommunityChannel() and voice.GetJoinClubVoiceChannelError(self.clubId)~=nil then return false end
    return true
end
function h:Update()
    local show
    if era then show=self:ShouldEnable() else show=self:ShouldShow() end
    paint(self,show,"headphone",self:IsVoiceActive(),not era)
end

function t:SetVoiceChannel(channel)
    common.SetVoiceChannel(self,channel)
    if channel then self:SetTranscriptionActive(channel.isTranscribing) else self:SetTranscriptionActive(false) end
end
function t:ClearVoiceChannel() self:SetVoiceChannel(nil) end
function t:IsTranscriptionActive() return self.transcriptionActive end
function t:SetTranscriptionActive(active) self.transcriptionActive=active self:Update() end
function t:OnVoiceChannelTranscribingChanged(id,active)
    if self:VoiceChannelIDMatches(id) then self:SetTranscriptionActive(active) self:ClearPendingState() end
end
function t:OnClick()
    local channel=self:GetVoiceChannel()
    if channel then
        if self:IsTranscriptionActive() then
            voice.DeactivateChannelTranscription(channel.channelID)
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        else
            voice.ActivateChannelTranscription(channel.channelID)
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            self:GetParent():SetPendingState(true)
        end
    end
    if self.onClickFn then self:onClickFn() end
end
function t:ShouldEnable()
    if not era and voice.GetActiveVoiceProviderID()==Enum.VoiceProviderID.Discord then return false end
    return voice.IsTranscriptionAllowed() and GetCVarBool("speechToText") and self:IsVoiceActive() and self:GetVoiceChannel()~=nil or false
end
function t:ShowTooltip()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip,self:IsTranscriptionActive() and VOICE_CHAT_TRANSCRIPTION_DISABLE or VOICE_CHAT_TRANSCRIPTION_ENABLE)
    GameTooltip:Show()
end
function t:OnShow() self:Update() end
function t:OnHide()
    if HelpTip and SPEECH_TO_TEXT_TUTORIAL then
        SetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_SPEECH_TO_TEXT,true)
        HelpTip:Hide(UIParent,SPEECH_TO_TEXT_TUTORIAL)
    end
end
function t:Update()
    local show=self:ShouldEnable()
    paint(self,show,"STT",self:IsTranscriptionActive())
    if show then
        if HelpTip and SPEECH_TO_TEXT_TUTORIAL and self:IsVisible() and not GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_SPEECH_TO_TEXT) then
            HelpTip:Show(UIParent,{text=SPEECH_TO_TEXT_TUTORIAL,buttonStyle=HelpTip.ButtonStyle.Close,
                cvarBitfield="closedInfoFrames",bitfieldFlag=LE_FRAME_TUTORIAL_SPEECH_TO_TEXT,targetPoint=HelpTip.Point.TopEdgeCenter},self)
        end
    elseif self:IsTranscriptionActive() and self:GetVoiceChannel() then
        voice.DeactivateChannelTranscription(self:GetVoiceChannel().channelID)
    end
end
bind("VoiceChatHeadsetButtonMixin",h)
bind("VoiceChatTranscriptionButtonMixin",t)
bind("VoiceChatHeadsetButtonMixin",common)
bind("VoiceChatTranscriptionButtonMixin",common)
-- Era's census lacks the tutorial string. The source passes nil into
-- HelpTip:Show, which rejects it. Keep the control available without a tip.
if era and not rawget(_G,"SPEECH_TO_TEXT_TUTORIAL") then
    for _,method in ipairs({"Update","OnHide"}) do
        local path="VoiceChatTranscriptionButtonMixin."..method
        if st.installedFrom[path]=="blizzard-ui" then
            VoiceChatTranscriptionButtonMixin[method]=t[method]
            st.installedFrom[path]="fake_voicecontrols.lua"
        end
    end
end

-- Named XML children exist in the census without the virtual template scripts.
function st.setupVoiceHeadset(frame)
    Mixin(frame,VoiceChatHeadsetMixin)
    Mixin(frame.Transcription,VoiceChatTranscriptionMixin)
    for _,owner in ipairs({frame,frame.Transcription}) do
        local pending,b=owner.PendingDots,owner.Button
        Mixin(pending,VoiceChatDotsMixin)
        pending.PendingAnim=pending:CreateAnimationGroup()
        pending:OnLoad()
        if owner==frame then
            Mixin(b,VoiceChatHeadsetButtonMixin)
        else
            b:Hide()
            Mixin(b,VoiceChatTranscriptionButtonMixin)
            b:SetScript("OnShow",b.OnShow)
            b:SetScript("OnHide",b.OnHide)
        end
        for _,script in ipairs({"OnEvent","OnClick","OnEnter","OnLeave"}) do b:SetScript(script,b[script]) end
        b:OnLoad()
    end
end
