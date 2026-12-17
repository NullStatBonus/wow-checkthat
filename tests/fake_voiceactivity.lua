-- Blizzard_Channels/{VoiceActivityManager,VoiceActivityNotification}.lua.
-- Mainline uses unsecured pools, Classic uses ordinary frame pools.
local st,installed,era=...
if not rawget(_G,"VoiceActivityManagerMixin") then return end
local function bind(name,methods)
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and _G[name][key]==st.generated[path] then
            _G[name][key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_voiceactivity.lua"
            installed[#installed+1]=path
        end
    end
end
local voice=C_VoiceChat
local base,alert,volume={},{},{}
function volume:SetVolume(energy)
    self.Level1:SetShown(energy>0)
    self.Level2:SetShown(energy>.5)
    self.Level3:SetShown(energy>.8)
end
bind("VoiceActivityVolumeMixin",volume)
function base:IsAnAlert() return self.alertSystem~=nil end
function base:GetAlertSystem() return self.alertSystem end
function base:GetMemberID() return self.memberID end
function base:GetChannelID() return self.channelID end
function base:GetIsLocalPlayer() return self.isLocalPlayer end
function base:SetMemberID(id) self.memberID=id end
function base:SetChannelID(id) self.channelID=id end
function base:SetIsLocalPlayer(value) self.isLocalPlayer=value end
function base:SetSpeakingEnergy(energy)
    if self.Volume then self.Volume:SetVolume(energy) end
end
function base:MatchesUser(member,channel)
    return self:GetChannelID()==channel and (member=="*" or self:GetMemberID()==member)
end
function base:Setup(member,channel,player)
    self:SetMemberID(member)
    self:SetChannelID(channel)
    self:SetIsLocalPlayer(player)
    self:SetSpeakingEnergy(0)
end
bind("VoiceActivityNotificationBaseMixin",base)
for _,method in ipairs({"OnLoad","OnEvent","OnClick","OnEnter","OnLeave"}) do
    st.clientHooks["VoiceActivityNotificationBaseMixin."..method]=true
    if method~="OnLoad" then st.clientHooks["VoiceActivityNotificationMixin."..method]=true end
end
function alert:OnLoad()
    VoiceActivityNotificationBaseMixin.OnLoad(self)
    self:EnableMouse(false)
    self.alertSystem=ChatAlertFrame:AddAutoAnchoredSubSystem(self)
end
function alert:SetCushions(x,y) self.cushionX,self.cushionY=x,y end
function alert:ClearCushions() self:SetCushions(0,0) end
function alert:UpdateSize()
    local right,left=self.Name:GetRight(),self:GetLeft()
    self:SetWidth((right and left and right-left or 120)+self.cushionX)
    self:SetHeight(29+self.cushionY)
end
function alert:OnAlertAnchorUpdated() self:UpdateSize() end
function alert:Setup(member,channel,player)
    VoiceActivityNotificationBaseMixin.Setup(self,member,channel,player)
    self:ClearCushions()
    voice.SetPortraitTexture(self.Portrait,member,channel)
    local r,g,b=Voice_GetVoiceChannelNotificationColor(channel)
    self.Name:SetText(VOICE_CHAT_CHAT_NOTIFICATION:format(voice.GetMemberName(member,channel) or ""))
    self.Name:SetVertexColor(r,g,b,1)
end
bind("VoiceActivityNotificationMixin",alert)
bind("VoiceActivityNotificationMixin",base)
-- Named frames and the ContainedAlertFrame XML intrinsic need their inherited
-- methods before either the packaged or locally sourced OnLoad runs.
local onLoad=VoiceActivityNotificationMixin.OnLoad
function VoiceActivityNotificationMixin:OnLoad()
    if not rawget(ChatAlertFrame,"AddAutoAnchoredSubSystem") then
        Mixin(ChatAlertFrame,AlertContainerMixin,ChatAlertFrameMixin)
        ChatAlertFrame:OnLoad()
        if era then ChatAlertFrame:SetScript("OnEvent",ChatAlertFrame.OnEvent) end
    end
    if not rawget(self,"SetAlertContainer") then Mixin(self,ContainedAlertFrameMixin) end
    onLoad(self)
end

local manager={}
local events={
    VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED="OnVoiceChannelMemberSpeakingStateChanged",
    VOICE_CHAT_CHANNEL_MEMBER_ENERGY_CHANGED="OnVoiceChatChannelMemberEnergyChanged",
    VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED="OnVoiceChatChannelTransmitChanged",
    VOICE_CHAT_COMMUNICATION_MODE_CHANGED="OnVoiceChatCommunicationModeChanged",
    VOICE_CHAT_CHANNEL_MEMBER_REMOVED="OnMemberRemoved",
    VOICE_CHAT_CHANNEL_REMOVED="OnChannelRemoved",
    VOICE_CHAT_CHANNEL_DEACTIVATED="OnChannelDeactivated",
}
function manager:OnLoad()
    for event in pairs(events) do self:RegisterEvent(event) end
    self.releaseTimers,self.notificationMembers={},{}
    self.alertNotificationList=CreateFromMixins(DoublyLinkedListMixin)
    self.guidToExternalNotificationInfo,self.externalNotificationOwnerToGuid={},{}
    self.parentFrameNotificationFrames,self.notificationFrameToParentFrame={},{}
    self.notificationTemplates={"VoiceActivityNotificationTemplate"}
    self.externalNotificationTemplates={}
    self.notificationPools=era and CreateFramePoolCollection() or CreateUnsecuredFramePoolCollection()
    self.notificationPools:CreatePool("ContainedAlertFrame",self,self.notificationTemplates[1])
end
function manager:OnEvent(event,...)
    if events[event] then self[events[event]](self,...) end
end
function manager:OnVoiceChannelMemberSpeakingStateChanged(member,channel,speaking)
    if speaking then self:ShowNotifications(member,channel)
    elseif not (voice.IsMemberLocalPlayer(member,channel) and voice.GetCommunicationMode()==Enum.CommunicationMode.PushToTalk
        and self.localPlayerTransmittingInfo) then self:StartReleaseTimer(member,channel) end
end
function manager:OnVoiceChatChannelMemberEnergyChanged(member,channel,energy)
    for n in self.notificationPools:EnumerateActive() do
        if n:MatchesUser(member,channel) then n:SetSpeakingEnergy(energy) end
    end
end
function manager:OnVoiceChatChannelTransmitChanged(channel,transmitting)
    local id=voice.GetLocalPlayerMemberID(channel)
    if not id then return end
    if voice.GetCommunicationMode()==Enum.CommunicationMode.PushToTalk then
        if transmitting then self:ShowNotifications(id,channel) else self:ReleaseNotifications(id,channel) end
    end
    self.localPlayerTransmittingInfo=transmitting and {memberID=id,channelID=channel} or nil
end
function manager:OnVoiceChatCommunicationModeChanged(mode)
    local info=self.localPlayerTransmittingInfo
    if not info then return end
    if mode==Enum.CommunicationMode.OpenMic then
        local member=voice.GetLocalPlayerActiveChannelMemberInfo()
        if member and not member.isSpeaking then self:ReleaseNotifications(info.memberID,info.channelID) end
    elseif voice.GetPTTButtonPressedState() then self:ShowNotifications(info.memberID,info.channelID)
    else self:ReleaseNotifications(info.memberID,info.channelID) end
end
function manager:OnMemberRemoved(member,channel) self:ReleaseNotifications(member,channel) end
function manager:OnChannelRemoved(channel) self:ReleaseNotifications("*",channel) end
manager.OnChannelDeactivated=manager.OnChannelRemoved
function manager:CheckForAlertOnAdd(n)
    if not n:IsAnAlert() then return false end
    if n:GetIsLocalPlayer() then self.alertNotificationList:PushFront(n) else self.alertNotificationList:PushBack(n) end
    return true
end
function manager:CheckForAlertOnRemove(n)
    if not n:IsAnAlert() then return false end
    self.alertNotificationList:Remove(n)
    return true
end
function manager:UpdateAlertNotificationVisibility()
    for index,n in self.alertNotificationList:EnumerateNodes() do
        if index==1 then n:SetCushions(0,14) else n:ClearCushions() end
        ChatAlertFrame:SetSubSystemAnchorPriority(n:GetAlertSystem(),19+index)
        n:SetShown(index<=3)
    end
    ChatAlertFrame:UpdateAnchors()
end
function manager:LinkFrameNotificationAndGuid(frame,n,guid)
    self.notificationFrameToParentFrame[n]=frame
    local frames=self.parentFrameNotificationFrames
    frames[frame]=frames[frame] or {}
    frames[frame][n]=guid
end
function manager:GetShowingInternalNotificationForGuid(guid)
    for n,id in pairs(self.parentFrameNotificationFrames[self] or {}) do
        if id==guid then return n end
    end
    return nil
end
function manager:CreateNotification(member,channel,template,player,parent)
    local guid=voice.GetMemberGUID(member,channel)
    local n=self.notificationPools:Acquire(template)
    n:Setup(member,channel,player)
    self:LinkFrameNotificationAndGuid(parent,n,guid)
    return n,self:CheckForAlertOnAdd(n)
end
function manager:ShowInternalNotifications(member,channel,player)
    local added=false
    for _,template in pairs(self.notificationTemplates) do
        local _,isAlert=self:CreateNotification(member,channel,template,player,self)
        added=added or isAlert
    end
    return added
end
function manager:ShowExternalNotifications(member,channel,player)
    local added=false
    local owners=self.guidToExternalNotificationInfo[voice.GetMemberGUID(member,channel)]
    for frame,info in pairs(owners or {}) do
        if not info.channelID or info.channelID==channel then
            local n,isAlert=self:CreateNotification(member,channel,info.template,player,frame)
            info.callback(frame,n)
            added=added or isAlert
        end
    end
    return added
end
function manager:ShowNotifications(member,channel)
    if self:MemberHasExistingNotification(member,channel) then self:ClearReleaseTimer(member,channel) return end
    local player=voice.IsMemberLocalPlayer(member,channel)
    local internal=self:ShowInternalNotifications(member,channel,player)
    local external=self:ShowExternalNotifications(member,channel,player)
    if internal or external then self:UpdateAlertNotificationVisibility() end
    self:SetMemberHasExistingNotification(member,channel)
end
function manager:MemberHasExistingNotification(member,channel)
    local members=self.notificationMembers[channel]
    return members and (members[member] or member=="*")
end
function manager:SetMemberHasExistingNotification(member,channel)
    self.notificationMembers[channel]=self.notificationMembers[channel] or {}
    self.notificationMembers[channel][member]=true
end
function manager:ClearMemberHasExistingNotification(member,channel)
    if self.notificationMembers[channel] then self.notificationMembers[channel][member]=nil end
end
function manager:ClearChannelExistingNotifications(channel) self.notificationMembers[channel]=nil end
function manager:ReleaseNotification(n)
    local parent=self.notificationFrameToParentFrame[n]
    if parent then
        self.parentFrameNotificationFrames[parent][n]=nil
        self.notificationFrameToParentFrame[n]=nil
    end
    self.notificationPools:Release(n)
end
function manager:ReleaseNotifications(member,channel)
    if not self:MemberHasExistingNotification(member,channel) then return end
    local removed=false
    for n in self.notificationPools:EnumerateActive() do
        if n:MatchesUser(member,channel) then
            self:ClearReleaseTimer(n:GetMemberID(),n:GetChannelID())
            if self:CheckForAlertOnRemove(n) then removed=true end
            self:ReleaseNotification(n)
        end
    end
    if removed then self:UpdateAlertNotificationVisibility() end
    if member=="*" then self:ClearChannelExistingNotifications(channel)
    else self:ClearMemberHasExistingNotification(member,channel) end
end
function manager:ClearReleaseTimer(member,channel)
    local timers=self.releaseTimers[channel]
    if not timers or not timers[member] then return false end
    timers[member]:Cancel()
    timers[member]=nil
    return true
end
function manager:StartReleaseTimer(member,channel)
    if not self:MemberHasExistingNotification(member,channel) then return end
    if self.releaseTimers[channel] then self:ClearReleaseTimer(member,channel) else self.releaseTimers[channel]={} end
    self.releaseTimers[channel][member]=C_Timer.NewTimer(1,function()
        self:ClearReleaseTimer(member,channel)
        self:ReleaseNotifications(member,channel)
    end)
end
function manager:RegisterExternalNotificationTemplate(template,frameType)
    if not template then return false end
    if not self.externalNotificationTemplates[template] then
        self.notificationPools:CreatePool(frameType,self,template)
        self.externalNotificationTemplates[template]=true
    end
    return true
end
function manager:RegisterFrameForVoiceActivityNotifications(frame,guid,channel,template,frameType,callback)
    if not (frame and guid and template and callback and self:RegisterExternalNotificationTemplate(template,frameType)) then return end
    self:UnregisterFrameForVoiceActivityNotifications(frame)
    local owners=self.guidToExternalNotificationInfo
    owners[guid]=owners[guid] or {}
    owners[guid][frame]={channelID=channel,template=template,callback=callback}
    self.externalNotificationOwnerToGuid[frame]=guid
    -- Both clients immediately attach to an already speaking GUID.
    local n=self:GetShowingInternalNotificationForGuid(guid)
    if n then
        local notice=self:CreateNotification(n:GetMemberID(),n:GetChannelID(),template,n:GetIsLocalPlayer(),frame)
        callback(frame,notice)
    end
end
function manager:UnregisterFrameForVoiceActivityNotifications(frame)
    local guid=self.externalNotificationOwnerToGuid[frame]
    if not guid then return end
    for n in pairs(self.parentFrameNotificationFrames[frame] or {}) do self:ReleaseNotification(n) end
    self.parentFrameNotificationFrames[frame]=nil
    local owners=self.guidToExternalNotificationInfo[guid]
    owners[frame]=nil
    if not next(owners) then self.guidToExternalNotificationInfo[guid]=nil end
    self.externalNotificationOwnerToGuid[frame]=nil
end
bind("VoiceActivityManagerMixin",manager)
Mixin(VoiceActivityManager,VoiceActivityManagerMixin)
VoiceActivityManager:OnLoad()
VoiceActivityManager:SetScript("OnEvent",VoiceActivityManager.OnEvent)
