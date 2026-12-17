-- Blizzard_VoiceToggleButton/VoiceToggleButton.lua and VoiceToggleButton.xml,
-- shared by both clients. Use the current roster row each time a button is read.
local st,installed=...
if not rawget(_G,"RosterToggleButtonMixin") then return end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_rosterbuttons.lua"
            installed[#installed+1]=path
        end
    end
end
local function toggleMute()
    PlaySound(C_VoiceChat.IsMuted() and SOUNDKIT.UI_VOICECHAT_MUTEOFF or SOUNDKIT.UI_VOICECHAT_MUTEON)
    C_VoiceChat.ToggleMuted()
end
local function toggleDeafen()
    PlaySound(C_VoiceChat.IsDeafened() and SOUNDKIT.UI_VOICECHAT_DEAFENOFF or SOUNDKIT.UI_VOICECHAT_DEAFENON)
    C_VoiceChat.ToggleDeafened()
end
bind(nil,{VoiceChat_ToggleMutedFromUserAction=toggleMute,VoiceChat_ToggleDeafenedFromUserAction=toggleDeafen})

local function always(self)
    VoiceToggleButtonMixin.OnLoad(self)
    self:SetVisibilityQueryFunction(function() return true end)
end
local function signedIn(self)
    VoiceToggleButtonMixin.OnLoad(self)
    self:RegisterStateUpdateEvent("VOICE_CHAT_LOGIN")
    self:RegisterStateUpdateEvent("VOICE_CHAT_LOGOUT")
    self:SetVisibilityQueryFunction(function() return C_VoiceChat.IsLoggedIn() end)
end
bind("VoiceToggleButtonAlwaysVisibileMixin",{OnLoad=always})
bind("VoiceToggleButtonOnlyVisibleWhenLoggedInMixin",{OnLoad=signedIn})
local function deafenTip(deaf)
    return MicroButtonTooltipText(deaf and VOICE_TOOLTIP_UNDEAFEN or VOICE_TOOLTIP_DEAFEN,"TOGGLE_VOICE_SELF_DEAFEN")
end
local function muteTip(state)
    local labels={[0]=VOICE_TOOLTIP_MUTE_MIC,VOICE_TOOLTIP_UNMUTE_MIC,VOICE_TOOLTIP_SILENCED_MUTE_MIC,
        VOICE_TOOLTIP_SILENCED_UNMUTE_MIC,VOICE_TOOLTIP_PARENTAL_MUTE_MIC,VOICE_TOOLTIP_PARENTAL_UNMUTE_MIC}
    if labels[state] then return MicroButtonTooltipText(labels[state],"TOGGLE_VOICE_SELF_MUTE") end
end
local function finish(self,...)
    for i=1,select("#",...) do self:RegisterStateUpdateEvent((select(i,...))) end
    self:UpdateVisibleState()
end
local function muteEvents(self)
    finish(self,"VOICE_CHAT_MUTED_CHANGED","VOICE_CHAT_SILENCED_CHANGED")
end
local mute={}
function mute:IsForPublicChannel() return true end
function mute:SetupMuteButton()
    self.stateFlags=CreateFromMixins(FlagsMixin)
    self:SetAccessorFunction(function()
        local flags=self.stateFlags
        flags:ClearAll()
        flags:SetOrClear(MUTE_SILENCE_STATE_MUTE,C_VoiceChat.IsMuted())
        flags:SetOrClear(MUTE_SILENCE_STATE_SILENCE,self:IsForPublicChannel() and C_VoiceChat.IsSilenced())
        flags:SetOrClear(MUTE_SILENCE_STATE_PARENTAL_MUTE,C_VoiceChat.IsParentalMuted())
        return flags:GetFlags()
    end)
    self:SetMutatorFunction(VoiceChat_ToggleMutedFromUserAction)
    self:SetTooltipFunction(muteTip)
end
function mute:OnLoad()
    VoiceToggleButtonOnlyVisibleWhenLoggedInMixin.OnLoad(self)
    self:SetupMuteButton()
    self:AddStateAtlas(0,"chatframe-button-icon-mic-on")
    self:AddStateAtlas(1,"chatframe-button-icon-mic-off")
    self:AddStateAtlas(2,"chatframe-button-icon-mic-silenced")
    self:AddStateAtlas(3,"chatframe-button-icon-mic-silenced-off")
    self:AddStateAtlas(4,"voicechat-icon-mic-silenced")
    self:AddStateAtlas(5,"voicechat-icon-mic-mutesilenced")
    self:AddStateAtlasFallback("chatframe-button-icon-mic-on")
    muteEvents(self)
end
bind("VoiceToggleMuteMixin",mute)
bind("VoiceToggleDeafenMixin",{OnLoad=function(self)
    VoiceToggleButtonOnlyVisibleWhenLoggedInMixin.OnLoad(self)
    self:SetAccessorFunction(C_VoiceChat.IsDeafened)
    self:SetMutatorFunction(VoiceChat_ToggleDeafenedFromUserAction)
    self:AddStateAtlas(false,"chatframe-button-icon-speaker-on")
    self:AddStateAtlas(true,"chatframe-button-icon-speaker-off")
    self:AddStateAtlasFallback("chatframe-button-icon-speaker-on")
    self:SetTooltipFunction(deafenTip)
    finish(self,"VOICE_CHAT_DEAFENED_CHANGED")
end})

local row={OnLoad=VoiceToggleButtonMixin.OnLoad}
for _,key in ipairs({"IsLocalPlayer","GetVoiceMemberID","GetVoiceChannelID","GetMemberPlayerLocation"}) do
    row[key]=function(self)
        local parent=self:GetParent()
        return parent[key](parent)
    end
end
function row:ShouldShowVoiceActiveOnly() return self:GetParent():IsChannelActive() and self:GetParent():IsVoiceActive() end
function row:ShouldShow()
    return self:ShouldShowVoiceActiveOnly() and self:GetVoiceMemberID()~=nil and self:GetVoiceChannelID()~=nil
end
function row:ShouldShowLocalPlayerOnly() return self:ShouldShow() and self:IsLocalPlayer() end
function row:ShouldShowRemotePlayerOnly() return self:ShouldShow() and not self:IsLocalPlayer() end
bind("RosterToggleButtonMixin",row)

local deafen,localMute,remote={},{},{}
function deafen:IsDeafened() return self:IsLocalPlayer() and C_VoiceChat.IsDeafened() end
function deafen:OnLoad()
    RosterToggleButtonMixin.OnLoad(self)
    self:SetVisibilityQueryFunction(self.ShouldShowLocalPlayerOnly)
    self:SetAccessorFunction(C_VoiceChat.IsDeafened)
    self:SetMutatorFunction(C_VoiceChat.SetDeafened)
    self:AddStateAtlas(false,"voicechat-icon-speaker")
    self:AddStateAtlas(true,"voicechat-icon-speaker-mute")
    self:SetUseIconAsHighlight(true)
    self:SetTooltipFunction(deafenTip)
    finish(self,"VOICE_CHAT_DEAFENED_CHANGED")
end
local function rosterIcons(self,base)
    self:AddStateAtlas(0,base)
    self:AddStateAtlas(1,base.."-mute")
    self:AddStateAtlas(2,base.."-silenced")
    self:AddStateAtlas(3,base.."-mutesilenced")
    self:SetUseIconAsHighlight(true)
end
function localMute:IsForPublicChannel() return self:GetParent():IsChannelPublic() end
function localMute:IsMuted() return self:IsLocalPlayer() and C_VoiceChat.IsMuted() end
function localMute:OnLoad()
    RosterToggleButtonMixin.OnLoad(self)
    VoiceToggleMuteMixin.SetupMuteButton(self)
    self:SetVisibilityQueryFunction(self.ShouldShowLocalPlayerOnly)
    rosterIcons(self,"voicechat-icon-mic")
    self:AddStateAtlas(4,"voicechat-icon-mic-silenced")
    self:AddStateAtlas(5,"voicechat-icon-mic-mutesilenced")
    muteEvents(self)
end
function remote:IsMuted()
    local location=self:GetMemberPlayerLocation()
    if location then return C_VoiceChat.IsMemberMuted(location) end
    return false
end
function remote:IsSilenced() return C_VoiceChat.IsMemberSilenced(self:GetVoiceMemberID(),self:GetVoiceChannelID()) end
function remote:ToggleMuted()
    local location=self:GetMemberPlayerLocation()
    if location then C_VoiceChat.ToggleMemberMuted(location) end
end
function remote:SetupMuteButton()
    self.stateFlags=CreateFromMixins(FlagsMixin)
    self:SetAccessorFunction(function()
        local flags=self.stateFlags
        flags:ClearAll()
        flags:SetOrClear(MUTE_SILENCE_STATE_MUTE,self:IsMuted())
        flags:SetOrClear(MUTE_SILENCE_STATE_SILENCE,self:IsSilenced())
        return flags:GetFlags()
    end)
    self:SetMutatorFunctionThroughSelf(self.ToggleMuted)
    self:AddStateTooltipString(0,MUTE)
    self:AddStateTooltipString(1,UNMUTE)
    self:AddStateTooltipString(2,MUTE_SILENCED)
    self:AddStateTooltipString(3,UNMUTE_SILENCED)
end
function remote:OnLoad()
    RosterToggleButtonMixin.OnLoad(self)
    self:SetupMuteButton()
    self:SetVisibilityQueryFunction(self.ShouldShowRemotePlayerOnly)
    rosterIcons(self,"voicechat-icon-speaker")
    finish(self,"VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED","VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED",
        "VOICE_CHAT_CHANNEL_MEMBER_SILENCED_CHANGED")
end
for name,methods in pairs({RosterMemberMuteButtonMixin=remote,RosterSelfMuteButtonMixin=localMute,RosterSelfDeafenButtonMixin=deafen}) do
    bind(name,methods)
    bind(name,row)
end
