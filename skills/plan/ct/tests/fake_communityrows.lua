-- Blizzard_FrameXMLUtil/CommunitiesUtil.lua, Blizzard_Channels/ChannelButton.lua
-- (Mainline on Forever), Blizzard_Communities/CommunitiesList.lua.
local st,installed,era=...
local g=_G
local function bind(path,fn,live)
    local name,key=path:match("^([^.]+)%.(.+)$")
    local t=name and g[name] or g
    key=key or path
    if st.generated[path] and t[key]==st.generated[path] or live and st.installedFrom[path]=="blizzard-ui" then
        t[key]=fn
        installed[#installed+1]=path
        st.generated[path],st.installedFrom[path]=nil,"fake_communityrows.lua"
    end
end
local function mix(name,methods)
    for key,fn in pairs(methods) do
        local path=name.."."..key
        -- UI-source closures cannot see the live micro menu invitation table.
        bind(path,fn,path=="CommunitiesListEntryMixin.UpdateUnreadNotification")
    end
end
local club,types,streams=g.C_Club,g.Enum.ClubType,g.Enum.ClubStreamType
local u,U={},g.CommunitiesUtil
function u.GetMemberRGB(member)
    local info=member.classID and g.C_CreatureInfo.GetClassInfo(member.classID)
    if info then
        local color=g.RAID_CLASS_COLORS[info.classFile]
        return color.r,color.g,color.b
    end
    return g.BATTLENET_FONT_COLOR:GetRGB()
end
function u.SortClubs(clubs)
    table.sort(clubs,function(a,b)
        if a.clubType==types.Guild or b.clubType==types.Guild then return a.clubType==types.Guild end
        local x,y=a.favoriteTimeStamp,b.favoriteTimeStamp
        if x and y then return x<y end
        if x or y then return x~=nil end
        if a.clubType~=b.clubType then return a.clubType==types.Character end
        if a.joinTime and b.joinTime then return a.joinTime>b.joinTime end
        return a.joinTime~=nil
    end)
end
local streamOrder={[streams.Guild]=1,[streams.General]=2,[streams.Officer]=3,[streams.Other]=5}
if not era then streamOrder[streams.Discord]=4 end
function u.SortStreams(list)
    table.sort(list,function(a,b)
        if a.streamType~=b.streamType then return streamOrder[a.streamType]<streamOrder[b.streamType] end
        return a.creationTime<b.creationTime
    end)
end
local state=g.Enum.ClubMemberPresence
local order={[state.Online]=1,[state.OnlineMobile]=2,[state.Away]=3,[state.Busy]=4,[state.Offline]=5,[state.Unknown]=6}
local function compare(id,override)
    local info=id and club.GetClubInfo(id)
    local bnet=info and info.clubType==types.BattleNet
    return function(a,b)
        if override then
            local result=override(a,b)
            if result~=nil then return result end
        end
        if a.presence~=b.presence then return order[a.presence]<order[b.presence] end
        if not bnet then
            if a.level and b.level and a.level~=b.level then return a.level>b.level end
            if a.guildRankOrder and b.guildRankOrder and a.guildRankOrder~=b.guildRankOrder then return a.guildRankOrder<b.guildRankOrder end
        end
        if a.role~=b.role then return a.role<b.role end
        if bnet then
            local result=club.CompareBattleNetDisplayName(id,a.memberId,b.memberId)
            if result~=0 then return result<0 end
        elseif a.name and b.name then return a.name<b.name
        elseif a.name or b.name then return a.name~=nil end
        return a.memberId<b.memberId
    end
end
function u.SortMemberInfo(id,list) table.sort(list,compare(id)); return list end
function u.SortMemberInfoWithOverride(id,list,override) table.sort(list,compare(id,override)) end
function u.GetMemberIdsSortedByName(id,stream) return id and club.GetClubMembers(id,stream) or {} end
function u.GetMemberInfo(id,ids)
    local rows={}
    for _,key in ipairs(ids) do rows[#rows+1]=club.GetMemberInfo(id,key) end
    return rows
end
function u.GetMemberInfoLookup(list)
    local lookup={}
    for _,member in ipairs(list) do lookup[member.memberId]=member end
    return lookup
end
function u.GetOnlineMembers(list)
    local rows={}
    for _,member in ipairs(list) do
        if member.presence~=state.Offline and member.presence~=state.Unknown then rows[#rows+1]=member end
    end
    return rows
end
function u.SortMembersByList(lookup,ids)
    local rows={}
    for _,id in ipairs(ids) do rows[#rows+1]=lookup[id] end
    return rows
end
function u.GetAndSortMemberInfo(id,stream,online)
    local rows=U.GetMemberInfo(id,U.GetMemberIdsSortedByName(id,stream))
    return U.SortMemberInfo(id,online and U.GetOnlineMembers(rows) or rows)
end
function u.DoesAnyCommunityHaveUnreadMessages() return club.DoesAnyCommunityHaveUnreadMessages() end
function u.DoesOtherCommunityHaveUnreadMessages(ignore)
    for _,c in ipairs(club.GetSubscribedClubs()) do
        if c.clubId~=ignore and U.DoesCommunityHaveUnreadMessages(c.clubId) then return true end
    end
end
function u.DoesCommunityHaveUnreadMessages(id) return U.DoesCommunityHaveOtherUnreadMessages(id,nil) end
function u.DoesCommunityHaveOtherUnreadMessages(id,ignore)
    local settings=U.GetStreamNotificationSettingsLookup(id)
    for _,s in ipairs(club.GetStreams(id)) do
        if s.streamId~=ignore and settings[s.streamId]==g.Enum.ClubStreamNotificationFilter.All
            and U.DoesCommunityStreamHaveUnreadMessages(id,s.streamId) then return true end
    end
end
function u.GetStreamNotificationSettingsLookup(id)
    local lookup={}
    for _,row in ipairs(club.GetClubStreamNotificationSettings(id)) do lookup[row.streamId]=row.filter end
    return lookup
end
function u.DoesCommunityStreamHaveUnreadMessages(id,stream) return club.GetStreamViewMarker(id,stream)~=nil end
function u.CanKickClubMember(privileges,info) return g.tContains(privileges.kickableRoleIds,info.role) end
function u.ClearAllUnreadNotifications(id)
    for _,s in ipairs(club.GetStreams(id)) do club.AdvanceStreamViewMarker(id,s.streamId) end
end
function u.OpenInviteDialog(id,stream)
    local info=club.GetClubInfo(id)
    if not info then return end
    local privileges=club.GetClubPrivileges(id)
    if info.clubType==types.Guild then
        local listing=g.ClubFinderDoesSelectedClubHaveActiveListing(id) and g.C_ClubFinder.IsEnabled()
        g.StaticPopup_Show(listing and "ADD_GUILDMEMBER_WITH_FINDER_LINK" or "ADD_GUILDMEMBER",nil,nil,{clubId=id})
    else
        local dialog=privileges.canCreateTicket and "INVITE_COMMUNITY_MEMBER_WITH_INVITE_LINK" or "INVITE_COMMUNITY_MEMBER"
        g.StaticPopup_Show(dialog,nil,nil,{clubId=id,streamId=stream})
    end
end
function u.FindCommunityAndStreamByName(name,stream)
    if name then
        for _,c in ipairs(club.GetSubscribedClubs() or {}) do
            if c.name:lower()==name:lower() then
                for _,s in ipairs(club.GetStreams(c.clubId) or {}) do
                    if stream and s.name:lower()==stream:lower() or not stream and s.streamType==streams.General then
                        return c.clubId,s.streamId
                    end
                end
                return c.clubId,nil
            end
        end
    end
    return nil,nil
end
function u.FindGuildStreamByType(kind)
    if kind~=streams.Guild and kind~=streams.Officer and (era or kind~=streams.Discord) then return end
    local id=club.GetGuildClubId()
    if id then
        for _,s in ipairs(club.GetStreams(id) or {}) do if s.streamType==kind then return id,s.streamId end end
    end
    return id,nil
end
function u.GetRoleSpecClassLine(classID,specID)
    local name,tag=g.GetClassInfo(classID)
    local color=g.CreateColor(g.GetClassColor(tag))
    local _,spec,_,_,role=g.GetSpecializationInfoForSpecID(specID)
    local icons={TANK="tank",DAMAGER="dps",HEALER="healer"}
    local icon=icons[role] and g.CreateAtlasMarkup("roleicon-tiny-"..icons[role])
    return color:WrapTextInColorCode(g.CLUB_FINDER_LOOKING_FOR_CLASS_SPEC_WITH_ROLE:format(icon,spec,name))
end
function u.AddLookingForLines(_,ids,map,specs)
    local tip=g.GameTooltip
    g.GameTooltip_AddNormalLine(tip,g.CLUB_FINDER_LOOKING_FOR)
    if #ids==0 or #ids==g.CLUB_FINDER_MAX_NUM_SPECIALIZATIONS then
        g.GameTooltip_AddColoredLine(tip,g.CLUB_FINDER_RECRUITING_ALL_SPECS,g.HIGHLIGHT_FONT_COLOR)
        return
    end
    local matched=false
    local _,_,classID=g.UnitClass("player")
    for _,id in ipairs(specs) do
        if map[id] then g.GameTooltip_AddNormalLine(tip,U.GetRoleSpecClassLine(classID,id)); matched=true end
    end
    if not matched then g.GameTooltip_AddColoredLine(tip,g.CLUB_FINDER_APPLICANT_LIST_NO_MATCHING_SPECS,g.RED_FONT_COLOR) end
end
mix("CommunitiesUtil",u)

local base,header={},{}
local function click() g.PlaySound(g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
function base:OnLoad() self:RegisterForClicks("LeftButtonUp","RightButtonUp") end
base.OnClick=click
function base:GetChannelList() return self:GetParent():GetParent() end
function base:Reset(pool) g.Pool_HideAndClearAnchors(pool,self); self:Enable() end
function base:IsHeader() return false end
function base:ChannelSupportsVoice() return false end
function base:ChannelSupportsText() return false end
function base:ChannelIsCommunity() return self.clubId and self.streamId end
function base:FuzzyIsMatchingChannel(id,name) return self:GetChannelID()==id or self:GetChannelName()==name end
function base:GetVerticalPadding(previous) return self:IsHeader() and 5 or previous:IsHeader() and 2 or 0 end
function base:IsUserCreatedChannel() return not self:IsHeader() and self:GetCategory()=="CHANNEL_CATEGORY_CUSTOM" end
function base:SetCategory(value) self.category=value end
function base:GetCategory() return self.category end
function base:SetVoiceChannel(channel)
    self.linkedVoiceChannel=channel
    if channel then self:SetVoiceActive(channel.isActive) else self:SetVoiceActive(false) end
end
function base:ClearVoiceChannel() self:SetVoiceChannel(nil) end
function base:SetChannelType(kind)
    self.channelType=kind
    if self:ChannelSupportsText() then self:SetVoiceChannel(g.C_VoiceChat.GetChannelForChannelType(kind)) end
    if self.Speaker then self.Speaker:SetChannelType(kind) end
end
function base:GetChannelType() return self.channelType end
function base:SetChannelID(value) self.channelID=value end
function base:GetChannelID() return self.channelID end
function base:GetVoiceChannelID()
    local channel=self:GetVoiceChannel()
    return channel and channel.channelID
end
function base:GetVoiceChannel() return self.linkedVoiceChannel end
function base:SetActive(value) self.active=value end
function base:IsActive()
    if not era and self.active and self:IsRegional() then return g.C_ChatInfo.IsRegionalServiceAvailable() end
    return self.active
end
function base:SetVoiceActive(value) self.voiceActive=value end
function base:IsVoiceActive() return not self:IsRemoved() and self.voiceActive end
function base:SetRemoved(value) self.removed=value; self:SetEnabled(not value) end
function base:IsRemoved() return self.removed end
function base:GetChannelNumber() return self.channelNumber end
function base:SetChannelNumber(value) self.channelNumber=value end
function base:GetChannelNumberText()
    local n=self:GetChannelNumber()
    return n and ("%u."):format(n) or ""
end
function base:SetIsSelectedChannel(selected)
    if selected then self:SetHighlightAtlas("voicechat-channellist-row-selected"); self:LockHighlight()
    else
        self:SetHighlightAtlas("voicechat-channellist-row-highlight")
        if era or not (g.InputUtil.IsGamepadUIEnabled() and g.SmartNavigation:IsCurrentButton(self)) then self:UnlockHighlight() end
    end
end
if not era then
    bind("ChannelFrame_IsCategoryGroup",function(category) return category=="CHANNEL_CATEGORY_GROUP" end)
    function base:OnSmartNavDeselect() if self:GetChannelList():GetSelectedChannelButton()==self then self:LockHighlight() end end
    function base:SetChannelRuleset(value) self.ruleset=value end
    function base:GetChannelRuleset() return self.ruleset end
    function base:SetChannelIsRegional(value) self.isRegional=value end
    function base:IsRegional() return self.isRegional end
    function base:AllowedToLeave() return not self:IsRegional() and not g.ChannelFrame_IsCategoryGroup(self:GetCategory()) and self:IsActive() end
end
function base:GetChannelName() return self.name end
function base:SetChannelName(name)
    self.name=name
    if self.Speaker then self.Speaker:SetChannelName(name) end
end
function base:GetMemberCount() return self.count or 0 end
function base:SetMemberCount(count) self.count=count end
function base:GetMemberCountText()
    local n=self:GetMemberCount()
    return n>0 and self:GetCategory()=="CHANNEL_CATEGORY_GROUP" and ("(%u)"):format(n) or ""
end
function base:Update() self:Show() end
function base:Setup(_,name,headerFlag,number,count,active,category)
    self:SetChannelName(name)
    self:SetMemberCount(count)
    self:SetCategory(category)
    if not era and number then
        self:SetChannelRuleset(g.C_ChatInfo.GetChannelRuleset(number))
        self:SetChannelIsRegional(g.C_ChatInfo.IsChannelRegional(number))
    end
    self:Update()
end
function header:Reset(pool)
    g.ChannelButtonBaseMixin.Reset(self,pool)
    self.Collapsed:Hide()
end
function header:OnClick(button)
    g.ChannelButtonBaseMixin.OnClick(self,button)
    if button=="LeftButton" then
        self:SetCollapsed(not self:IsCollapsed())
        self:GetChannelList():Update()
    end
end
function header:IsHeader() return true end
function header:IsCollapsed() return self:GetChannelList():IsCollapsed(self:GetCategory()) end
function header:SetCollapsed(value) self:GetChannelList():SetCollapsed(self:GetCategory(),value) end
function header:Update()
    g.ChannelButtonBaseMixin.Update(self)
    self.Text:SetText(g.NORMAL_FONT_COLOR:WrapTextInColorCode(self:GetChannelName()))
    self.Collapsed:SetAtlas(self:IsCollapsed() and "voicechat-channellist-category-plus" or "voicechat-channellist-category-minus")
    local available=self:GetMemberCount()>0
    self.Collapsed:SetShown(available)
    self:SetEnabled(available)
    self.NormalTexture:SetAlpha(1)
end
mix("ChannelButtonBaseMixin",base)
mix("ChannelButtonHeaderMixin",header)
mix("ChannelButtonHeaderMixin",base)
mix("ChannelListMixin",{
    SetCollapsed=function(self,category,value) self.collapsedStates[category]=value end,
    IsCollapsed=function(self,category) return self.collapsedStates[category] end,
})

-- The micro menu owns the displayed invitations set.
g.DISPLAYED_COMMUNITIES_INVITATIONS=g.DISPLAYED_COMMUNITIES_INVITATIONS or {}
local list,row={},{}
function list:GetCommunitiesFrame() return self:GetParent() end
function list:IsClubFavorite(info)
    local pending=self.pendingFavorites[info.clubId]
    if pending then return pending~=0 end
    return info.favoriteTimeStamp~=nil
end
function list:OnNewCommunityFlashStarted() self.newCommunityFlashTime=self.newCommunityFlashTime or g.GetTime() end
function list:ShouldShowNewCommunityFlash(id)
    if self.newCommunityFlashTime and g.GetTime()-self.newCommunityFlashTime>6 then return false end
    return id==g.GuildMicroButton:GetNewClubId()
end
mix("CommunitiesListMixin",list)
local events={"STREAM_VIEW_MARKER_UPDATED","PLAYER_GUILD_UPDATE","CHAT_DISABLED_CHANGE_FAILED","CHAT_DISABLED_CHANGED"}
function row:GetClubId() return self.clubId end
function row:IsInvitation() return self.isInvitation end
function row:IsTicket() return self.isTicket end
function row:GetCommunitiesList() return self:GetParent():GetParent():GetParent() end
function row:GetCommunitiesFrame() return self:GetCommunitiesList():GetCommunitiesFrame() end
function row:SetEntryEnabled(enabled)
    self.Background:SetDesaturated(not enabled)
    self.Icon:SetDesaturated(not enabled)
    self.GuildTabardBorder:SetDesaturated(not enabled)
    self.GuildTabardBackground:SetDesaturated(not enabled)
    self.Name:SetFontObject(g.GameFontDisable)
    self:SetEnabled(enabled)
end
function row:SetDisabledTooltip(tooltip) self.disabledTooltip=tooltip end
function row:OnShow() g.FrameUtil.RegisterFrameForEvents(self,events) end
function row:OnHide() g.FrameUtil.UnregisterFrameForEvents(self,events) end
local function tabard(self)
    g.SetLargeGuildTabardTextures("player",self.GuildTabardEmblem,self.GuildTabardBackground,self.GuildTabardBorder)
end
function row:OnEvent(event,id)
    if event=="PLAYER_GUILD_UPDATE" then
        if era or self.GuildTabardEmblem:IsShown() then tabard(self) end
    elseif event=="STREAM_VIEW_MARKER_UPDATED" and id==self.clubId or event=="CHAT_DISABLED_CHANGED" or event=="CHAT_DISABLED_CHANGE_FAILED" then
        self:UpdateUnreadNotification()
    end
end
function row:UpdateUnreadNotification()
    if not g.C_SocialRestrictions.CanReceiveChat() then self.UnreadNotificationIcon:Hide(); return end
    local fresh=self.isInvitation and not g.DISPLAYED_COMMUNITIES_INVITATIONS[self.clubId]
    local unread=not self.isTicket and self.clubId and U.DoesCommunityHaveUnreadMessages(self.clubId)
    self.UnreadNotificationIcon:SetShown(fresh or unread)
end
function row:CheckForDisabledReason(kind)
    local reason=g.C_ClubFinder.GetClubFinderDisableReason()
    local disabled=reason or not club.ShouldAllowClubType(kind)
    self:SetEntryEnabled(not disabled)
    local r=g.Enum.ClubFinderDisableReason
    local message
    if disabled then
        if reason==r.Muted then message=g.COMMUNITY_FEATURE_UNAVAILABLE_MUTED
        elseif reason==r.Silenced then message=g.COMMUNITY_FEATURE_UNAVAILABLE_SILENCED
        elseif reason==r.VeteranTrial then message=g.CLUB_FINDER_DISABLE_REASON_VETERAN_TRIAL
        else message=g.COMMUNITY_TYPE_UNAVAILABLE end
    end
    self:SetDisabledTooltip(message)
    return disabled
end
function row:OnEnter()
    if not self:IsEnabled() and self.disabledTooltip then g.GameTooltip_ShowDisabledTooltip(g.GameTooltip,self,self.disabledTooltip)
    elseif self.Name:IsTruncated() then
        g.GameTooltip:SetOwner(self)
        g.GameTooltip_SetTitle(g.GameTooltip,self.Name:GetText())
        g.GameTooltip:Show()
    end
end
function row:OnClick(button)
    if self.overrideOnClick then self.overrideOnClick(self,button); return end
    if button=="LeftButton" then click(); self:GetCommunitiesFrame():SelectClub(self.clubId)
    elseif button=="RightButton" then
        local id=self:GetClubId()
        local info=id and club.GetClubInfo(id)
        local me=info and club.GetMemberInfoForSelf(id)
        if me then
            local data={name=info.name,clubMemberInfo=me,clubInfo=info}
            if not era then data.ownerFrame=self end
            g.UnitPopup_OpenMenu(info.clubType==types.Guild and "GUILDS_GUILD" or "COMMUNITIES_COMMUNITY",data)
        end
    end
end

local modes=g.COMMUNITIES_FRAME_DISPLAY_MODES
local function background(self,guild)
    if guild then
        self.Background:SetAtlas("communities-nav-button-green-normal")
        self.Selection:SetAtlas("communities-nav-button-green-pressed")
        self.Background:SetTexCoord(0,1,0,1)
        self.Selection:SetTexCoord(0,1,0,1)
    else
        self.Background:SetTexture("Interface\\Common\\bluemenu-main")
        self.Selection:SetTexture("Interface\\Common\\bluemenu-main")
        self.Background:SetTexCoord(.00390625,.87890625,.75195313,.83007813)
        self.Selection:SetTexCoord(.00390625,.87890625,.59179688,.66992188)
    end
end
local function actionRow(self,guild,disabled,name,selected,atlas)
    self.clubId=nil
    self.Name:SetText(name)
    if not disabled then self.Name:SetTextColor(g.GREEN_FONT_COLOR:GetRGB()) end
    self.Name:SetPoint("LEFT",self.Icon,"RIGHT",guild and 10 or 13,0)
    self.Selection:SetShown(selected)
    background(self,guild)
    self.FavoriteIcon:Hide()
    self.InvitationIcon:Hide()
    self.Icon:Show()
    self.CircleMask:SetShown(guild)
    self.IconRing:Hide()
    self.GuildTabardEmblem:Hide()
    self.GuildTabardBackground:SetShown(guild)
    self.GuildTabardBorder:SetShown(guild)
    self.UnreadNotificationIcon:Hide()
    if guild then
        self.Icon:SetSize(35,35)
        self.Icon:SetPoint("TOPLEFT",15,-15)
        self.GuildTabardBackground:SetVertexColor(.7,.7,.7)
        self.GuildTabardBorder:SetVertexColor(.7,.7,.7)
        local side=g.UnitFactionGroup("player")=="Alliance" and "Alliance" or "Horde"
        self.Icon:SetTexture("Interface\\FriendsFrame\\PlusManz-"..side)
    else
        self.Icon:SetAtlas(atlas)
        self.Icon:SetSize(30,30)
        self.Icon:SetPoint("TOPLEFT",17,-18)
    end
    g.UIFrameFlashStop(self.NewCommunityFlash)
end
local function finder(self,guild)
    local disabled=self:CheckForDisabledReason(guild and types.Guild or types.Character)
    local mode=guild and modes.GUILD_FINDER or modes.COMMUNITY_FINDER
    self.overrideOnClick=function()
        click()
        local frame=self:GetCommunitiesFrame()
        frame:SelectClub(nil)
        frame:SetDisplayMode(mode)
        local page=guild and frame.GuildFinderFrame or frame.CommunityFinderFrame
        page.isGuildType,page.selectedTab=guild,1
        page:UpdateType()
        if guild then frame.Inset:Hide() end
    end
    local name=guild and g.COMMUNITIES_GUILD_FINDER or g.COMMUNITY_FINDER_FIND_COMMUNITY
    actionRow(self,guild,disabled,name,self:GetCommunitiesFrame():GetDisplayMode()==mode,"communities-icon-searchmagnifyingglass")
end
function row:SetGuildFinder() finder(self,true) end
function row:SetFindCommunity() finder(self,false) end
function row:SetAddCommunity()
    self:SetEntryEnabled(true)
    self.overrideOnClick=function()
        g.PlaySound(g.SOUNDKIT.IG_CHARACTER_INFO_OPEN)
        if not g.AddCommunitiesFlow_IsShown() then self:GetCommunitiesFrame():CloseActiveDialogs() end
        g.AddCommunitiesFlow_Toggle()
    end
    actionRow(self,false,false,g.COMMUNITIES_JOIN_COMMUNITY,false,"communities-icon-addgroupplus")
end
local function inviteClick(self,button)
    if button=="LeftButton" then
        click()
        self:GetCommunitiesFrame():SelectClub(self.clubId)
        self:UpdateUnreadNotification()
    end
end
local function finderInvite(self,button)
    if button=="LeftButton" then
        click()
        local frame=self:GetCommunitiesFrame()
        frame:SetDisplayMode(modes.INVITATION)
        frame.ClubFinderInvitationFrame:DisplayInvitation(self.clubInfo)
        frame:SelectClub(nil)
    end
end
function row:Init(data)
    self:SetEntryEnabled(true)
    local info=data.clubInfo
    local invited,ticket,fromFinder=info and info.isInvitation,info and info.isTicket,info and info.isClubFinderInvitation
    self.overrideOnClick=invited and inviteClick or nil
    if ticket then info=info.clubInfo end
    local owner=self:GetCommunitiesList()
    local flash=info and owner:ShouldShowNewCommunityFlash(info.clubId)
    local active=g.UIFrameIsFlashing(self.NewCommunityFlash)
    if flash and not active then
        g.UIFrameFlash(self.NewCommunityFlash,1,1,6,false,0,0)
        owner:OnNewCommunityFlashStarted()
    elseif not flash and active then g.UIFrameFlashStop(self.NewCommunityFlash) end
    if not info then
        if data.setGuildFinder then self:SetGuildFinder()
        elseif data.setFindCommunity then self:SetFindCommunity()
        elseif data.setJoinCommunity then self:SetAddCommunity() end
        return
    end
    local guild=info.clubType==types.Guild
    local bnet=not fromFinder and info.clubType==types.BattleNet
    self.Name:SetText((fromFinder or invited) and g.COMMUNITIES_LIST_INVITATION_DISPLAY:format(info.name) or info.name)
    background(self,guild)
    local color=bnet and g.BATTLENET_FONT_COLOR or guild and g.GREEN_FONT_COLOR or invited and g.HIGHLIGHT_FONT_COLOR or g.NORMAL_FONT_COLOR
    self.Name:SetTextColor(color:GetRGB())
    self.Name:SetPoint("LEFT",self.Icon,"RIGHT",11,0)
    self.isInvitation,self.isTicket=invited,ticket
    if fromFinder then
        self.clubInfo,self.overrideOnClick=info,finderInvite
        self.Selection:Show()
        self.FavoriteIcon:Hide()
    else
        self.clubId=info.clubId
        local frame=self:GetCommunitiesFrame()
        self.Selection:SetShown(self.clubId==frame:GetSelectedClubId())
        self.FavoriteIcon:SetShown(frame.CommunitiesList:IsClubFavorite(info))
    end
    self.InvitationIcon:SetShown(fromFinder or invited or ticket)
    tabard(self)
    self.GuildTabardEmblem:SetShown(not fromFinder and guild)
    self.GuildTabardBackground:SetShown(not fromFinder and guild)
    self.GuildTabardBorder:SetShown(not fromFinder and guild)
    local icon=not fromFinder and not invited and not guild
    self.Icon:SetShown(icon and not ticket)
    self.Icon:SetSize(38,38)
    self.Icon:SetPoint("TOPLEFT",11,-15)
    self.CircleMask:SetShown(icon)
    self.IconRing:SetShown(icon and not ticket)
    if fromFinder then return end
    self.IconRing:SetAtlas(bnet and "communities-ring-blue" or "communities-ring-gold")
    club.SetAvatarTexture(self.Icon,info.avatarId,info.clubType)
    self:UpdateUnreadNotification()
end
mix("CommunitiesListEntryMixin",row)
