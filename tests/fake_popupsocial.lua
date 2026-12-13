-- Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins and Classic/Mainline overrides.
local st,installed,era=...
local U=rawget(_G,"UnitPopupSharedUtil")
if not U then return end
local function bind(name,methods)
    name="UnitPopup"..name
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_popupsocial.lua"
            installed[#installed+1]=path
        end
    end
end
local function button(name,methods) bind(name.."ButtonMixin",methods) end
button("ChatOwner",{OnClick=function(_,c) SetChannelOwner(c.channelName,U.GetFullPlayerName(c)) end})
button("ChatDemote",{OnClick=function(_,c) ChannelUnmoderator(c.channelName,U.GetFullPlayerName(c)) end})
button("ChatPromote",{OnClick=function(_,c) ChannelModerator(c.channelName,c.name) end})
button("CopyCharacterName",{OnClick=function(_,c)
    if era then CopyToClipboard(c.name)
    else CopyToClipboard(NameUtil.GetFullNameWithoutRealm(c.name,c.surname)) end
end})
button("Ignore",{OnClick=function(_,c) C_FriendList.AddOrDelIgnore(U.GetFullPlayerName(c)) end})
button("ViewBnetFriends",{OnClick=function(_,c) FriendsFriendsFrame_Show(c.bnetIDAccount) end})
button("PopoutChat",{
    CanShow=function(_,c)
        return (c.chatType=="WHISPER" or c.chatType=="BN_WHISPER") and c.chatTarget~=UnitNameUnmodified("player")
            and FCFManager_GetNumDedicatedFrames(c.chatType,c.chatTarget)==0
    end,
    OnClick=function(_,c) FCF_OpenTemporaryWindow(c.chatType,c.chatTarget,c.chatFrame,true) end,
})
button("Whisper",{
    CanShow=function(_,c)
        if not era and c.isMobile or U.GetIsLocalPlayer(c) then return false end
        if era then
            local name,server=UnitName("player")
            if c.name==name and c.server==server then return false end
        elseif NameUtil.IsPlayerMe(c.name,c.surname) then return false end
        if c.bnetIDAccount then
            if not U.IsBNetFriend(c) then return false end
        elseif U.IsPlayerOffline(c) then return false end
        return not c.unit or not not (U.CanCooperate(c) and U.IsPlayer(c))
    end,
    OnClick=function(_,c)
        local bnet=c.bnetIDAccount or c.playerLocation and c.playerLocation:IsBattleNetGUID()
        if c.unit and not UnitIsHumanPlayer(c.unit) then return end
        if bnet then ChatFrameUtil.SendBNetTell(c.name)
        else ChatFrameUtil.SendTell(U.GetFullPlayerName(c),c.chatFrame) end
    end,
})
button("BnetBlock",{OnClick=function(_,c)
    local a=c.accountInfo
    if a and a.bnetAccountID then
        StaticPopup_Show("CONFIRM_BLOCK_FRIEND",string.format(BLOCK_FRIEND_CONFIRMATION,a.accountName),nil,a.bnetAccountID)
    end
end})
button("BnetUnblock",{OnClick=function(_,c)
    local id=c.accountInfo and c.accountInfo.bnetAccountID
    if not id then return end
    if era then BNSetBlocked(id,false) else C_BattleNet.SetBlocked(id,false) end
end})
button("BnetTarget",{
    CanShow=function(_,c)
        if c.isMobile or not issecure() or not U.IsBNetFriend(c) then return false end
        return not InCombatLockdown()
    end,
    IsEnabled=function(_,c)
        if not c.bnetIDAccount or not c.accountInfo then return false end
        local game=c.accountInfo.gameAccountInfo
        return game.clientProgram==BNET_CLIENT_WOW and game.wowProjectID==WOW_PROJECT_ID
    end,
    OnClick=function(_,c)
        local name=c.accountInfo and c.accountInfo.gameAccountInfo.characterName
        if name then TargetUnit(name) end
    end,
})
button("AddFriend",{
    CanShow=function(_,c)
        if not era and not C_FriendList.IsLegacyFriendSystemEnabled() then return false end
        if U.HasBattleTag() or not U.CanCooperate(c) or not U.IsPlayer(c) or not U.IsSameServerFromSelf(c) then return false end
        local name=UnitNameUnmodified(c.unit)
        return not C_FriendList.GetFriendInfo(name)
    end,
    OnClick=function(_,c) C_FriendList.AddFriend(U.GetFullPlayerName(c)) end,
})
button("AddFriendMenu",{CanShow=function(_,c)
    if U.GetIsLocalPlayer(c) or not U.HasBattleTag() then return false end
    if c.isRafRecruit or c.clubInfo and c.clubMemberInfo then return true end
    return U.IsPlayer(c)
end})
button("AddCharacterFriend",{
    IsEnabled=function(_,c)
        if c.unit~=nil then
            if not UnitCanCooperate("player",c.unit) or not UnitIsSameServer(c.unit) then return false end
            local name=UnitNameUnmodified(c.unit)
            return not C_FriendList.GetFriendInfo(name)
        end
        if not U.IsSameServerFromSelf(c) then return false end
        if c.clubMemberInfo then return not C_FriendList.GetFriendInfo(c.clubMemberInfo.name) end
        -- Shared source reads a global here, not accountInfo.gameAccountInfo.
        local game=rawget(_G,"gameAccountInfo")
        if not c.accountInfo or not game or not game.characterName or C_FriendList.GetFriendInfo(game.characterName) then return false end
        return not not game.factionName and game.factionName==UnitFactionGroup("player")
    end,
    OnClick=function(_,c) C_FriendList.AddFriend(U.GetFullPlayerName(c)) return MenuResponse.Close end,
})
button("AddBtagFriend",{
    IsEnabled=function(_,c)
        local own,tag,player=U.GetIsLocalPlayer(c),U.HasBattleTag(),U.IsPlayer(c)
        if era then
            if not U.CanAddBNetFriend(c,own,tag,player) then return false end
        elseif not U.CanAddBNetFriend(c,own,tag,player,Enum.BattleNetFriendLevel.BattleTag) then return false end
        return BNFeaturesEnabledAndConnected()
    end,
    OnClick=function(_,c)
        if not select(2,BNGetInfo()) then StaticPopupSpecial_Show(CreateBattleTagFrame)
        elseif c.clubInfo and c.clubMemberInfo then C_Club.SendBattleTagFriendRequest(c.clubInfo.clubId,c.clubMemberInfo.memberId)
        elseif c.accountInfo and (era or c.accountInfo.battleTag and c.accountInfo.battleTag~="") then BNSendFriendInvite(c.accountInfo.battleTag)
        else BNCheckBattleTagInviteToUnit(c.unit) end
        return MenuResponse.Close
    end,
})
button("AddRecentAllyBattleTagFriend",{
    IsEnabled=function() return BNFeaturesEnabledAndConnected() end,
    OnClick=function(_,c) C_BattleNet.BNCheckBattleTagInviteToRecentAlly(c.recentAllyData.characterData.guid) end,
})
button("RecentAllyNote",{
    CanShow=function(_,c) return c.recentAllyData and C_RecentAllies.CanSetRecentAllyNote(c.recentAllyData.characterData.guid) end,
    OnClick=function(_,c)
        local char=c.recentAllyData.characterData
        StaticPopup_Show("SET_RECENT_ALLY_NOTE",not era and RegionalUniqueNamesEnabled() and char.fullName or char.name,nil,c.recentAllyData)
    end,
})
button("RecentAllyPin",{
    CanShow=function(_,c) return c.recentAllyData~=nil end,
    GetText=function(_,c)
        return C_RecentAllies.IsRecentAllyPinned(c.recentAllyData.characterData.guid)
            and RECENT_ALLIES_MENU_BUTTON_LABEL_UNPIN or RECENT_ALLIES_MENU_BUTTON_LABEL_PIN
    end,
    OnClick=function(_,c)
        local guid=c.recentAllyData.characterData.guid
        C_RecentAllies.SetRecentAllyPinned(guid,not C_RecentAllies.IsRecentAllyPinned(guid))
    end,
})
bind("SharedUtil",{
    CreateUnitPopupReport=function(kind,name,guid,location)
        local info=ReportInfo:CreateReportInfoFromType(kind)
        if not info then return end
        info:SetReportTarget(guid)
        ReportFrame:InitiateReport(info,name,location)
    end,
    CreateUnitPopupReportPet=function(kind,name,guid)
        local info=ReportInfo:CreatePetReportInfo(kind,guid)
        if info then ReportFrame:InitiateReport(info,name,rawget(_G,"playerLocation")) end
    end,
})
local function report(self,c)
    local location=U.TryCreatePlayerLocation(c)
    local info=ReportInfo:CreateReportInfoFromType(self:GetReportType())
    ReportFrame:InitiateReport(info,U.GetFullPlayerName(c),location,c.bnetIDAccount~=nil)
end
for _,suffix in ipairs({"","Chat","ClubMember","Friend","InWorld","PvpScoreboard","RecentAlly"}) do
    button("Report"..suffix,{OnClick=report})
end
bind("ReportNeighborhoodRosterMixin",{OnClick=report})
local function reportPet(self,c)
    local guid=U.GetGUID(c)
    local info=ReportInfo:CreatePetReportInfo(self:GetReportType(),guid)
    ReportFrame:InitiateReport(info,U.GetFullPlayerName(c))
end
button("ReportPet",{OnClick=reportPet})
button("ReportBattlePet",{OnClick=reportPet})

-- Blizzard_UnitPopup/UnitPopupCustomControls and attached volume sliders.
button("VoiceChatSettings",{OnClick=function() ChannelFrame:ToggleVoiceSettings() end})
local function volume(self,root,c)
    local desc=root:CreateFrame()
    desc:AddInitializer(function(frame)
        local attached=frame:AttachTemplate(self:GetFrameTemplate())
        attached:SetPoint("TOPLEFT",frame,"TOPLEFT")
        attached:SetContextData(c)
        attached:OnAttach()
        if not era then
            for _,key in ipairs({"OnEnter","OnLeave"}) do
                if attached[key] then frame[key]=GenerateClosure(attached[key],attached) end
            end
        end
        return attached:GetDesiredSize()
    end)
    return desc
end
for _,name in ipairs({"Microphone","Speaker","User"}) do
    button("VoiceChat"..name.."Volume",{CreateMenuDescription=volume})
end
local function muteControls(remote,events,methods)
    function methods:OnLoad()
        VoiceToggleButtonMixin.OnLoad(self)
        local setup=remote and RosterMemberMuteButtonMixin or VoiceToggleMuteMixin
        setup.SetupMuteButton(self)
        local base=remote and "voicechat-icon-speaker" or "voicechat-icon-mic"
        self:AddStateAtlas(0,base)
        self:AddStateAtlas(1,base.."-mute")
        self:AddStateAtlas(2,base.."-silenced")
        self:AddStateAtlas(3,base.."-mutesilenced")
        if not remote then
            self:AddStateAtlas(4,base.."-silenced")
            self:AddStateAtlas(5,base.."-mutesilenced")
        end
        self:SetUseIconAsHighlight(true)
    end
    function methods:RegisterEvents()
        for _,event in ipairs(events) do self:RegisterStateUpdateEvent(event) end
    end
    function methods:UnregisterEvents()
        for _,event in ipairs(events) do self:UnregisterStateUpdateEvent(event) end
    end
    bind(remote and "ToggleUserMuteMixin" or "ToggleMuteMixin",methods)
end
muteControls(false,{"VOICE_CHAT_MUTED_CHANGED","VOICE_CHAT_SILENCED_CHANGED"},{
    IsForPublicChannel=function(self)
        local channel=self:GetParent():GetVoiceChannel()
        return channel and IsPublicVoiceChannel(channel)
    end,
})
muteControls(true,{"VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED","VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ALL_CHANGED",
    "VOICE_CHAT_CHANNEL_MEMBER_SILENCED_CHANGED"},{
    IsMuted=function(self)
        local location=self:GetParent():GetContextData().playerLocation
        if location then return C_VoiceChat.IsMemberMuted(location) end
        return false
    end,
    IsSilenced=function(self)
        local parent=self:GetParent()
        local channel=parent:GetVoiceChannelID()
        if channel then return C_VoiceChat.IsMemberSilenced(channel,parent:GetVoiceMemberID()) end
        return false
    end,
    ToggleMuted=function(self)
        local location=self:GetParent():GetContextData().playerLocation
        if location then C_VoiceChat.ToggleMemberMuted(location) end
    end,
})
