-- Blizzard_UnitPopupShared and Classic / Mainline UnitPopupUtils.
local st,installed,era=...
if not rawget(_G,"UnitPopupSharedUtil") then return end
local function bind(name,methods,live)
    local t=name and _G[name] or _G
    if not t then return end
    for k,fn in pairs(methods) do
        local path=name and name.."."..k or k
        if st.generated[path] and st.generated[path]==t[k] or live and st.installedFrom[path]=="blizzard-ui" then
            t[k]=fn
            st.installedFrom[path],st.generated[path]="fake_unitactions.lua",nil
            installed[#installed+1]=path
        end
    end
end
local function button(name,methods,live) bind("UnitPopup"..name.."ButtonMixin",methods,live) end
local function constant(v) return function() return v end end
local U=UnitPopupSharedUtil
local util={}
function util.GetGUID(c)
    if c.guid then return c.guid end
    if c.unit then return UnitGUID(c.unit) end
    if c.accountInfo then return c.accountInfo.gameAccountInfo.playerGuid end
    return nil
end
function util.GetBNetIDAccount(c)
    if c.bnetIDAccount then return c.bnetIDAccount end
    if c.guid and C_AccountInfo and C_AccountInfo.IsGUIDBattleNetAccountType(c.guid) then
        return C_AccountInfo.GetIDFromBattleNetAccountGUID(c.guid)
    end
    if era then return false end
    return nil
end
function util.GetBNetAccountInfo(c)
    local id=U.GetBNetIDAccount(c)
    if id then return C_BattleNet.GetAccountInfoByID(id) end
    local guid=U.GetGUID(c)
    if guid then return C_BattleNet.GetAccountInfoByGUID(guid) end
    return nil
end
function util.GetIsMobile(c)
    if c.isMobile~=nil then return c.isMobile end
    local game=c.accountInfo and c.accountInfo.gameAccountInfo
    if not game then return false end
    return game.isWowMobile
end
function util.TryCreatePlayerLocation(c)
    if c.battlefieldScoreIndex then return PlayerLocation:CreateFromBattlefieldScoreIndex(c.battlefieldScoreIndex) end
    local club,stream=c.communityClubID,c.communityStreamID
    if club and stream and c.communityEpoch and c.communityPosition then
        return PlayerLocation:CreateFromCommunityChatData(club,stream,c.communityEpoch,c.communityPosition)
    end
    local guid=U.GetGUID(c)
    if club and not stream then return PlayerLocation:CreateFromCommunityInvitation(club,guid) end
    if C_ChatInfo.IsValidChatLine(c.lineID) then return PlayerLocation:CreateFromChatLineID(c.lineID) end
    if guid then return PlayerLocation:CreateFromGUID(guid) end
    if c.unit then return PlayerLocation:CreateFromUnit(c.unit) end
    if era and c.whoIndex then return PlayerLocation:CreateFromWhoIndex(c.whoIndex) end
    return nil
end
function util.IsValidPlayerLocation(location) return location and location:IsValid() end
function util.IsSameServer(c,location)
    if location then return C_PlayerInfo.UnitIsSameServer(location) end
    if not c.accountInfo then return false end
    local game=c.accountInfo.gameAccountInfo
    if era then return game.realmName~=nil and game.realmName==GetRealmName() end
    return C_BattleNet.IsGameAccountOnSameRealm(game.gameAccountID)
end
function util.IsSameServerFromSelf(c) return U.IsSameServer(c,U.TryCreatePlayerLocation(c)) end
function util.HasBattleTag() return BNFeaturesEnabledAndConnected() and select(2,BNGetInfo())~=nil or false end
function util.CanCooperate(c) return c.unit and UnitCanCooperate("player",c.unit) end
function util.IsPlayer(c) return c.unit and UnitIsHumanPlayer(c.unit) end
function util.IsPlayerMobile(c)
    if not c.clubMemberInfo then return false end
    local state=c.clubMemberInfo.presence
    return state==Enum.ClubMemberPresence.Offline or state==Enum.ClubMemberPresence.Unknown
end
function util.IsPlayerOffline(c)
    if c.isOffline then return true end
    if c.clubMemberInfo then return util.IsPlayerMobile(c) end
    return c.accountInfo~=nil and not c.accountInfo.gameAccountInfo.isOnline
end
function util.IsPlayerFavorite(c) return c.accountInfo and c.accountInfo.isFavorite end
function util.GetIsLocalPlayer(c)
    if c.isSelf or c.clubMemberInfo and c.clubMemberInfo.isSelf then return true end
    local guid=U.GetGUID(c)
    return guid and C_AccountInfo.IsGUIDRelatedToLocalAccount(guid) or false
end
function util.IsInGroupWithPlayer(c)
    local name=c.accountInfo and c.accountInfo.gameAccountInfo.characterName
    if name then return UnitInParty(name) or UnitInRaid(name) end
    if c.guid then return C_PartyInfo.IsGUIDInGroup(c.guid) end
    return false
end
function util.IsBNetFriend(c) return c.accountInfo and c.accountInfo.isFriend end
function util.IsFriendshipUpgrade(c,level)
    local current=c.accountInfo and c.accountInfo.friendLevel
    return current~=nil and not BNet_IsFriendLevelEqualOrHigher(current,level)
end
function util.CanAddBNetFriend(c,isSelf,hasTag,isPlayer,level)
    if isSelf or not hasTag or not (isPlayer or c.accountInfo or c.clubInfo and c.clubMemberInfo) then return false end
    if not U.IsBNetFriend(c) then return true end
    if not era and level then return U.IsFriendshipUpgrade(c,level) end
    return false
end
function util.IsEnabled(c,b)
    assertsafe(c)
    if not b or b:IsUninteractable() then return false end
    if c.unit then
        local distance=b:GetInteractDistance()
        if distance and not CheckInteractDistance(c.unit,distance) then return false end
    end
    if Kiosk.IsEnabled() and b:IsDisabledInKioskMode() then return false end
    return not b:IsDisabled(c) and not not b:IsEnabled(c)
end
function util.GetFullPlayerName(c)
    if era then
        if (not c.unit and c.server and GetNormalizedRealmName()~=c.server)
            or (c.unit and UnitRealmRelationship(c.unit)~=LE_REALM_RELATION_SAME) then return c.name.."-"..c.server end
    else
        local game=c.isRafRecruit and c.accountInfo and c.accountInfo.gameAccountInfo
        if game and game.characterName and game.realmName then return game.characterName.."-"..game.realmName end
        if c.surname then
            local sep=Constants.CharacterNameSeparatorConsts
            if c.unit and RegionalUniqueNamesEnabled() then return c.name..sep.CHARACTERNAME_SURNAME_SEPARATOR..c.surname end
            if not c.unit and GetNormalizedRealmName()~=c.surname or c.unit and UnitRealmRelationship(c.unit)~=LE_REALM_RELATION_SAME then
                return c.name..sep.CHARACTERNAME_REALMNAME_SEPARATOR..c.surname
            end
        end
    end
    return c.name
end
function util.HasLFGRestrictions() return HasLFGRestrictions() end
function util.IsInWarModeState()
    if TALENT_WAR_MODE_BUTTON and TALENT_WAR_MODE_BUTTON:GetWarModeDesired() then return true end
    return C_PvP.IsWarModeActive()
end
function util.TryBNInvite(c)
    local game=c.accountInfo and c.accountInfo.gameAccountInfo
    if not game or not game.playerGuid or not game.gameAccountID then return false end
    FriendsFrame_InviteOrRequestToJoin(game.playerGuid,game.gameAccountID)
    return true
end
function util.TryInvite(c,kind,name)
    if kind=="SUGGEST_INVITE" and C_PartyInfo.IsPartyFull() and not UnitIsGroupLeader("player") then
        ChatFrameUtil.DisplaySystemMessageInPrimary(ERR_GROUP_FULL)
    elseif era or not U.TryBNInvite(c) then
        if kind=="INVITE" or kind=="SUGGEST_INVITE" then
            if era then InviteToGroup(name) else C_PartyInfo.InviteUnit(name) end
        elseif kind=="REQUEST_INVITE" then
            if era then RequestInviteFromUnit(name) else C_PartyInfo.RequestInviteFromUnit(name) end
        end
    end
end
bind("UnitPopupSharedUtil",util)
-- Source tables close over isolated party and chat services.
bind("UnitPopupSharedUtil",{TryInvite=util.TryInvite,TryBNInvite=util.TryBNInvite},true)
button("ViewHouses",{OnClick=function(_,c)
    local name,guid=U.GetFullPlayerName(c),U.GetGUID(c)
    U.IsBNetFriend(c)
    if not UnitInParty(name) then UnitInRaid(name) end
    if not HouseListFrame then C_AddOns.LoadAddOn("Blizzard_HouseList") end
    ShowUIPanel(HouseListFrame)
    HouseListFrame:InitWithContextData(name,guid,c.bnetIDAccount,c.isGuildMember)
end},true)
local function canInvite(self,c)
    if U.GetIsLocalPlayer(c) or U.IsPlayerOffline(c) then return false end
    if c.unit then
        if not U.CanCooperate(c) or not era and not UnitIsHumanPlayer(c.unit) or UnitIsUnit("player",c.unit) then return false end
    elseif c.fromRosterFrame then
        if UnitInRaid(c.name)~=nil then return false end
    elseif c.isMobile and (not era or c.fromFriendFrame) then return false
    elseif era then
        for i=1,4 do if UnitName("party"..i)==c.name then return false end end
        if UnitName("player")==c.name then return false end
    end
    local request=not era and c.unit and not IsInGroup() and UnitInAnyGroup(c.unit,LE_PARTY_CATEGORY_HOME)
    return self:GetInviteName()==(request and "REQUEST_INVITE" or GetDisplayedInviteType(U.GetGUID(c)))
end
local function canBN(self,c)
    local guid
    if era then
        local game=select(6,BNGetFriendInfoByID(c.bnetIDAccount))
        if not game then return false end
        guid=select(20,BNGetGameAccountInfo(game))
    else
        if c.isMobile or not c.accountInfo then return false end
        guid=c.accountInfo.gameAccountInfo.playerGuid
        if not guid then return false end
    end
    if self:GetInviteName()~="BN_"..GetDisplayedInviteType(guid) or not c.bnetIDAccount then return false end
    if era then return not not BNFeaturesEnabledAndConnected() and not U.IsInGroupWithPlayer(c) end
    return BNFeaturesEnabledAndConnected()
end
local invite={
    CanShow=canInvite,IsEnabled=function(_,c) return not U.IsInGroupWithPlayer(c) end,
    OnClick=function(self,c) U.TryInvite(c,self:GetInviteName(),U.GetFullPlayerName(c)) end,
}
local bn={
    CanShow=canBN,OnClick=function(_,c) U.TryBNInvite(c) end,
    IsEnabled=function(_,c) return c.bnetIDAccount~=nil and not not CanGroupWithAccount(c.bnetIDAccount) and not U.IsInGroupWithPlayer(c) end,
}
for name,id in pairs({Invite="INVITE",SuggestInvite="SUGGEST_INVITE",RequestInvite="REQUEST_INVITE"}) do
    button(name,{GetInviteName=constant(id)})
    button(name,invite)
    button(name,{OnClick=invite.OnClick},true)
    button("Bnet"..name,{GetInviteName=constant("BN_"..id)})
    button("Bnet"..name,bn)
    button("Bnet"..name,{OnClick=bn.OnClick},true)
end
button("BnetBlock",{GetInviteName=constant("BN_BLOCK")})
button("BnetUnblock",{GetInviteName=constant("BN_UNBLOCK")})
for name,key in pairs({ReportGroupMember="GroupMember",ReportPvpScoreboard="PvPScoreboard",ReportInWorld="InWorld",
    PvpReportGroupMember="PvPGroupMember",ReportFriend="Friend",ReportClubMember="ClubMember",ReportChat="Chat",
    ReportPet="Pet",ReportBattlePet="BattlePet",ReportRecentAlly="RecentAlly"}) do
    button(name,{GetReportType=function() return Enum.ReportType[key] end})
end
bind("UnitPopupReportNeighborhoodRosterMixin",{GetReportType=function() return Enum.ReportType.NeighborhoodRoster end})

-- Shared raid marker radio entries use a separate right-aligned texture.
bind(nil,{SetRaidTargetIcon=function(unit,index)
    SetRaidTarget(unit,GetRaidTargetIndex(unit)==index and 0 or index)
end})
if era then
    button("RaidTarget",{
        CanShow=function() return not IsInRaid() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") end,
        IsEnabled=function() return not Kiosk.IsEnabled() end,
    })
end
local atlas=[[Interface\TargetingFrame\UI-RaidTargetingIcons]]
local marker={}
function marker:IsChecked(c) return (GetRaidTargetIndex(c.unit) or 0)==self:GetRaidTargetIndex() end
function marker:OnClick(c)
    SetRaidTargetIcon(c.unit,self:GetRaidTargetIndex())
    return MenuResponse.Close
end
function marker:GetIcon() return nil end
function marker:CreateMenuDescription(root,c)
    local desc=root:CreateRadio(self:GetText(c),GenerateClosure(self.IsChecked,self,c),GenerateClosure(self.OnClick,self,c))
    desc:AddInitializer(function(b)
        local label=b.fontString
        label:SetTextColor(self:GetColor())
        label:SetText(self:GetText(c))
        local h=self:GetTextHeight()
        if h then label:SetHeight(h) end
        local icon=b:AttachTexture()
        icon:SetPoint("RIGHT")
        icon:SetSize(16,16)
        local index=self:GetRaidTargetIndex()
        icon:SetTexture(index>0 and atlas or "")
        if index>0 then icon:SetSpriteSheetCell(index,RAID_TARGET_TEXTURE_ROWS,RAID_TARGET_TEXTURE_COLUMNS) end
        label:SetPoint("RIGHT",icon,"LEFT")
        return label:GetUnboundedStringWidth()+60,20
    end)
    return desc
end
bind("UnitPopupRaidTargetBaseMixin",marker)
button("RaidTargetNone",{GetRaidTargetIndex=constant(0)})
local colors={{1,.92,0},{.98,.57,0},{.83,.22,.9},{.04,.95,0},{.7,.82,.875},{0,.71,1},{1,.24,.168},{.98,.98,.98}}
for i,rgb in ipairs(colors) do
    button("RaidTarget"..i,{GetRaidTargetIndex=constant(i),GetColor=function() return unpack(rgb) end})
end
button("RaidTarget1",{GetIcon=constant(atlas)})
button("SelectRole",{CanShow=function(_,c)
    if not CanShowSetRoleButton() or C_Scenario.IsInScenario() or not IsInGroup() or HasLFGRestrictions() or UnitInPartyIsAI(c.unit) then return false end
    return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") or UnitIsUnit(c.unit,"player")
end})
bind("UnitPopupSetRoleNoneButton",{
    GetRole=constant(nil),
    OnClick=function(self,c) UnitSetRoleEnum(c.unit,self:GetRole()) return MenuResponse.Close end,
    IsChecked=function(self,c) return UnitGroupRolesAssignedEnum(c.unit)==self:GetRole() end,
})
for i,row in ipairs({{"Tank","TANK","Tank"},{"Healer","HEALER","Healer"},{"Dps","DAMAGER","Damage"}}) do
    bind("UnitPopupSetRole"..row[1].."Button",{
        GetText=function() return _G["INLINE_"..row[2].."_ICON"].." ".._G[row[2]] end,
        GetRole=function() return Enum.LFGRole[row[3]] end,
        IsEnabled=function(_,c)
            if AreClassRolesSoftSuggestions() then return true end
            local allowed=select(i,UnitGetAvailableRoles(c.unit))
            return allowed
        end,
    })
end

-- Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins.lua. Menu actions
-- dispatch to the current club service or request a confirmation.
button("CommunitiesRole",{CanShow=function(_,c)
    return c.clubAssignableRoles and #c.clubAssignableRoles>0
end})
for _,key in ipairs({"Owner","Leader","Moderator","Member"}) do
    button("CommunitiesRole"..key,{
        GetRoleIdentifier=function() return Enum.ClubRoleIdentifier[key] end,
        IsChecked=function(self,c) return c.clubMemberInfo.role==self:GetRoleIdentifier() end,
        CanShow=function(self,c) return c.clubAssignableRoles and tContains(c.clubAssignableRoles,self:GetRoleIdentifier()) end,
        OnClick=function(self,c)
            C_Club.AssignMemberRole(c.clubInfo.clubId,c.clubMemberInfo.memberId,self:GetRoleIdentifier())
            return MenuResponse.Close
        end,
    })
end
button("CommunitiesLeave",{
    CanShow=function(_,c)
        if not c.clubInfo then return false end
        return c.clubMemberInfo and c.clubMemberInfo.isSelf
    end,
    OnClick=function(_,c)
        local info,member=c.clubInfo,c.clubMemberInfo
        if #C_Club.GetClubMembers(info.clubId)==1 then
            StaticPopup_Show("CONFIRM_LEAVE_AND_DESTROY_COMMUNITY",nil,nil,info)
        elseif member.isSelf and member.role==Enum.ClubRoleIdentifier.Owner then
            UIErrorsFrame:AddMessage(COMMUNITIES_LIST_TRANSFER_OWNERSHIP_FIRST,RED_FONT_COLOR:GetRGBA())
        else
            StaticPopup_Show("CONFIRM_LEAVE_COMMUNITY",nil,nil,info)
        end
    end,
})
button("CommunitiesBtagFriend",{
    CanShow=function(_,c)
        local util=UnitPopupSharedUtil
        local tag=util.HasBattleTag()
        if not tag or not c.clubInfo or not c.clubMemberInfo or c.clubMemberInfo.isSelf then return false end
        local own,player=util.GetIsLocalPlayer(c),util.IsPlayer(c)
        if era then return util.CanAddBNetFriend(c,own,tag,player) end
        return util.CanAddBNetFriend(c,own,tag,player,Enum.BattleNetFriendLevel.BattleTag)
    end,
    OnClick=function(_,c) C_Club.SendBattleTagFriendRequest(c.clubInfo.clubId,c.clubMemberInfo.memberId) end,
})
button("CommunitiesKickFriend",{
    CanShow=function(_,c)
        if not c.clubInfo or not c.clubMemberInfo or c.clubMemberInfo.isSelf then return false end
        return CommunitiesUtil.CanKickClubMember(c.clubPrivileges,c.clubMemberInfo)
    end,
    OnClick=function(_,c)
        local club,m=c.clubInfo,c.clubMemberInfo
        StaticPopup_Show("CONFIRM_REMOVE_COMMUNITY_MEMBER",nil,nil,
            {clubType=club.clubType,clubId=club.clubId,name=m.name,memberId=m.memberId})
    end,
})
button("CommunitiesMemberNote",{
    CanShow=function(_,c)
        if GetCurrentRegionName()=="CN" or not c.clubInfo or not c.clubMemberInfo then return false end
        local key=c.clubMemberInfo.isSelf and "canSetOwnMemberNote" or "canSetOtherMemberNote"
        return not not c.clubPrivileges[key]
    end,
    OnClick=function(_,c)
        StaticPopup_Show("SET_COMMUNITY_MEMBER_NOTE",c.clubMemberInfo.name,nil,
            {clubId=c.clubInfo.clubId,memberId=c.clubMemberInfo.memberId})
    end,
})
button("CommunitiesFavorite",{
    GetText=function(_,c)
        return c.clubInfo.favoriteTimeStamp and COMMUNITIES_LIST_DROP_DOWN_UNFAVORITE or COMMUNITIES_LIST_DROP_DOWN_FAVORITE
    end,
    OnClick=function(_,c) CommunitiesFrame.CommunitiesList:SetFavorite(c.clubInfo.clubId,c.clubInfo.favoriteTimeStamp==nil) end,
})
button("CommunitiesSetting",{
    CanShow=function(_,c)
        if not c.clubInfo then return false end
        local p=C_Club.GetClubPrivileges(c.clubInfo.clubId)
        return p.canSetName or p.canSetDescription or p.canSetAvatar or p.canSetBroadcast
    end,
    OnClick=function(_,c) OpenCommunitiesSettingsDialog(c.clubInfo.clubId) end,
})
button("CommunityNotification",{OnClick=function(_,c) CommunitiesFrame:ShowNotificationSettingsDialog(c.clubInfo.clubId) end})
button("ClearCommunityNotification",{OnClick=function(_,c) CommunitiesUtil.ClearAllUnreadNotifications(c.clubInfo.clubId) end})
local function inviteStream(c,guild)
    local id=c.clubInfo.clubId
    local rows=C_Club.GetStreams(id)
    -- The guild menu passes the first row itself if neither preferred type exists.
    local stream=rows[1]
    if stream and not guild then stream=stream.streamId end
    for _,row in ipairs(rows) do
        if row.streamType==Enum.ClubStreamType.General or row.streamType==Enum.ClubStreamType.Guild then
            stream=row.streamId
            break
        end
    end
    if stream then CommunitiesUtil.OpenInviteDialog(id,stream) end
end
button("CommunityInvite",{
    CanShow=function(_,c)
        if not c.clubInfo then return false end
        return C_Club.GetClubPrivileges(c.clubInfo.clubId).canSendInvitation
    end,
    OnClick=function(_,c) inviteStream(c,false) end,
})
button("GuildInvite",{
    CanShow=function() return CanGuildInvite() end,
    OnClick=function(_,c) inviteStream(c,true) end,
})
button("GuildSetting",{
    CanShow=function() return IsGuildLeader() end,
    OnClick=function()
        if not era then GuildControlUI_Show(); return end
        if not GuildControlUI then UIParentLoadAddOn("Blizzard_GuildControlUI") end
        if not GuildControlUI:IsShown() then ShowUIPanel(GuildControlUI) end
    end,
})
button("GuildPromote",{
    CanShow=function(_,c)
        if not IsGuildLeader() then return false end
        local name,realm=UnitFullName("player")
        return name~=c.name or realm~=c[era and "server" or "surname"]
    end,
    OnClick=function(_,c)
        local name=U.GetFullPlayerName(c)
        StaticPopup_Show("CONFIRM_GUILD_PROMOTE",name,nil,name)
    end,
})
local function leaveGuild()
    local name=GetGuildInfo("player")
    StaticPopup_Show("CONFIRM_GUILD_LEAVE",name)
end
button("GuildLeave",{
    CanShow=function(_,c) return c.name==UnitNameUnmodified("player") end,
    OnClick=leaveGuild,
})
button("GuildGuildsLeave",{
    CanShow=function(_,c)
        if not (c.clubInfo and c.clubMemberInfo and c.clubMemberInfo.isSelf) then return false end
        return not IsGuildLeader()
    end,
    OnClick=leaveGuild,
})
button("AddGuildBtagFriend",{
    CanShow=function(_,c)
        local own,tag,player=U.GetIsLocalPlayer(c),U.HasBattleTag(),U.IsPlayer(c)
        if era then return U.CanAddBNetFriend(c,own,tag,player) end
        return U.CanAddBNetFriend(c,own,tag,player,Enum.BattleNetFriendLevel.BattleTag)
    end,
    IsEnabled=function() return BNFeaturesEnabledAndConnected() end,
    OnClick=function(_,c)
        if select(2,BNGetInfo()) then BNCheckBattleTagInviteToGuildMember(U.GetFullPlayerName(c))
        else StaticPopupSpecial_Show(CreateBattleTagFrame) end
    end,
})
local function messageId(c) return {epoch=c.communityEpoch,position=c.communityPosition} end
button("DeleteCommunityMessage",{
    CanShow=function(_,c)
        if not (c.communityClubID and c.communityStreamID and c.communityEpoch and c.communityPosition) then return false end
        local m=C_Club.GetMessageInfo(c.communityClubID,c.communityStreamID,messageId(c))
        if not m or m.destroyed then return false end
        local p=C_Club.GetClubPrivileges(c.communityClubID)
        return not not p[m.author.isSelf and "canDestroyOwnMessage" or "canDestroyOtherMessage"]
    end,
    OnClick=function(_,c) C_Club.DestroyMessage(c.communityClubID,c.communityStreamID,messageId(c)) end,
})

-- The two note dialogs share the frame but address different friend lists.
local function fromFriends(_,c) return c.friendsList~=nil end
button("Friends",{CanShow=fromFriends})
for _,kind in ipairs({"SetNote","SetBNetNote"}) do
    button(kind,{
        CanShow=fromFriends,
        OnClick=function(_,c)
            local name=U.GetFullPlayerName(c)
            if kind=="SetBNetNote" then
                FriendsFrame.NotesID=c.bnetIDAccount
                StaticPopup_Show("SET_BNFRIENDNOTE",name)
            else
                FriendsFrame.NotesID=name
                StaticPopup_Show("SET_FRIENDNOTE",name)
            end
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
        end,
    })
end
button("RemoveFriend",{
    CanShow=fromFriends,
    OnClick=function(_,c) StaticPopup_Show("CONFIRM_REMOVE_WOW_FRIEND",nil,nil,c) end,
})
button("RemoveBnetFriend",{
    CanShow=fromFriends,
    OnClick=function(_,c)
        local a=c.accountInfo
        if C_Glue.IsOnGlueScreen() then
            StaticPopup_Show("CONFIRM_REMOVE_BN_FRIEND",BATTLETAG_REMOVE_FRIEND_CONFIRMATION:format(c.battleTag),nil,c.bnetIDAccount)
        elseif a then
            local fmt=a.isBattleTagFriend and BATTLETAG_REMOVE_FRIEND_CONFIRMATION or REMOVE_FRIEND_CONFIRMATION
            if not era and a.friendLevel==Enum.BattleNetFriendLevel.Title then fmt=REMOVE_TITLE_FRIEND_CONFIRMATION end
            StaticPopup_Show("CONFIRM_REMOVE_BN_FRIEND",fmt:format(a.accountName),nil,a.bnetAccountID)
        end
    end,
})
