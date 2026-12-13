-- Blizzard_Communities/CommunitiesMemberList.lua on Era and Forever.
local st,installed,era=...
if not rawget(_G,"CommunitiesMemberListMixin") then return end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name=="_G" and key or name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_communitymembers.lua"
            installed[#installed+1]=path
        end
    end
end
local club,role,presence=Enum.ClubType,Enum.ClubRoleIdentifier,Enum.ClubMemberPresence
local listEvents={"CLUB_MEMBER_ADDED","CLUB_MEMBER_REMOVED","CLUB_MEMBER_UPDATED","CLUB_MEMBERS_UPDATED",
    "CLUB_MEMBER_PRESENCE_UPDATED","CLUB_STREAMS_LOADED","VOICE_CHAT_CHANNEL_ACTIVATED","VOICE_CHAT_CHANNEL_DEACTIVATED",
    "VOICE_CHAT_CHANNEL_JOINED","VOICE_CHAT_CHANNEL_REMOVED","VOICE_CHAT_CHANNEL_MEMBER_ADDED","VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED",
    "CLUB_INVITATIONS_RECEIVED_FOR_CLUB","CLUB_MEMBER_ROLE_UPDATED","GUILD_ROSTER_UPDATE"}
local rowEvents={"CLUB_MEMBER_ROLE_UPDATED","VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED","GUILD_ROSTER_UPDATE"}
local function column(title,width,attribute)
    return {title=_G["COMMUNITIES_ROSTER_COLUMN_TITLE_"..title],width=width,attribute=attribute}
end
local function columns(guild)
    return {column("LEVEL",40,"level"),column("CLASS",45,"classID"),column("NAME",100,"name"),
        column("ZONE",100,"zone"),column("RANK",85,guild and "guildRankOrder" or "role"),column("NOTE",0,"memberNote")}
end
local guildColumns,characterColumns=columns(true),columns(false)
local bnetColumns={column("NAME",145,"name"),column("RANK",85,"role"),column("NOTE",0,"memberNote")}
local function achievements()
    return CanShowAchievementUI() and (era or CommunitiesFrame_ShouldDisplayPersonalAchievements())
end
local function finder()
    return CanGuildInvite() and (C_GuildInfo.IsGuildOfficer() or IsGuildLeader()) and C_ClubFinder.IsEnabled()
end
local function dungeonScore()
    if era then return ClassicExpansionAtLeast(LE_EXPANSION_LEGION) end
    return C_MythicPlus.IsMythicPlusActive()
end
local function extra(text,title,attribute,show)
    return {text=text,title=title,attribute=attribute,width=115,CanShow=show}
end
local extras={
    extra(GUILD_ROSTER_DROPDOWN_ACHIEVEMENT_POINTS,COMMUNITIES_ROSTER_COLUMN_TITLE_ACHIEVEMENT,"achievementPoints",achievements),
    extra(GUILD_ROSTER_DROPDOWN_PROFESSION,COMMUNITIES_ROSTER_COLUMN_TITLE_PROFESSION,"profession",function() return C_TradeSkillUI.IsGuildTradeSkillsEnabled() end),
    extra(CLUB_FINDER_APPLICANTS,CLUB_FINDER_APPLICANTS,"applicants",finder),
    extra(CLUB_FINDER_APPLICANT_HISTORY,CLUB_FINDER_APPLICANT_HISTORY,"pending",finder),
    extra(DUNGEON_SCORE,DUNGEON_SCORE,"dungeonScore",dungeonScore),
}

local list={}
function list:GetCommunitiesFrame() return self:GetParent() end
function list:GetSelectedClubId() return self:GetCommunitiesFrame():GetSelectedClubId() end
function list:GetSelectedClubInfo() return self:GetCommunitiesFrame():GetSelectedClubInfo() end
function list:GetSelectedStreamId() return self:GetCommunitiesFrame():GetSelectedStreamId() end
function list:ResetColumnSort() self.activeColumnSortIndex,self.reverseActiveColumnSort=nil,nil end
function list:SetVoiceChannel(channel) self.linkedVoiceChannel=channel end
function list:GetVoiceChannel() return not self.expandedDisplay and self.linkedVoiceChannel or nil end
function list:GetVoiceChannelID() return self.linkedVoiceChannel and self.linkedVoiceChannel.channelID or nil end
function list:UpdateVoiceChannel()
    local id,stream=self:GetSelectedClubId(),self:GetSelectedStreamId()
    self:SetVoiceChannel(id and stream and C_VoiceChat.GetChannelForCommunityStream(id,stream) or nil)
end
function list:UpdateProfessionDisplay()
    if not self.sortedMemberList then return end
    local groups=self.professionDisplay
    for _,group in pairs(groups) do wipe(group.memberList) end
    local function add(member,id,name)
        if not id then return end
        groups[id]=groups[id] or {memberList={},collapsed=true,professionName=name}
        table.insert(groups[id].memberList,member)
    end
    for _,m in ipairs(self.sortedMemberList) do
        add(m,m.profession1ID,m.profession1Name)
        add(m,m.profession2ID,m.profession2Name)
    end
    self:UpdateSortedProfessionList()
end
function list:UpdateSortedProfessionList()
    local result={}
    for id,group in pairs(self.professionDisplay) do
        result[#result+1]={professionHeaderId=id,professionHeaderName=group.professionName,professionHeaderCollapsed=group.collapsed}
        if not group.collapsed then
            for _,m in ipairs(group.memberList) do result[#result+1]=m end
        end
    end
    self.sortedProfessionList=result
end
function list:SetProfessionCollapsed(id,value)
    self.professionDisplay[id].collapsed=value
    if self:IsDisplayingProfessions() then self:UpdateSortedProfessionList(); self:RefreshListDisplay() end
end
function list:IsDisplayingProfessions()
    local info=self:GetSelectedClubInfo()
    if not info then return false end
    return info.clubType==club.Guild and self.expandedDisplay and self.extraGuildColumnIndex==2
end
function list:RefreshListDisplay()
    local professions=self:IsDisplayingProfessions()
    local data=CreateDataProvider()
    local rows=professions and self.sortedProfessionList or self.sortedMemberList
    local profession
    for _,m in ipairs(rows or {}) do
        profession=m.professionHeaderId or profession
        m.professionId=profession
        data:Insert({memberInfo=m})
    end
    if self.expandedDisplay and not professions and #self.invitations>0 then
        data:Insert({invitationHeaderCount=#self.invitations})
        for _,invite in ipairs(self.invitations) do data:Insert({invitationInfo=invite}) end
    end
    self.ScrollBox:SetDataProvider(data,ScrollBoxConstants.RetainScrollPosition)
    self.ScrollBox:ForEachFrame(function(b) b:SetExpanded(self.expandedDisplay) end)
end
local function online(self)
    self.sortedMemberList=CommunitiesUtil.GetOnlineMembers(self.allMemberList)
    self.sortedMemberLookup=CommunitiesUtil.GetMemberInfoLookup(self.sortedMemberList)
end
function list:UpdateMemberList()
    local id,stream=self:GetSelectedClubId()
    if not self.expandedDisplay then stream=self:GetSelectedStreamId() end
    self.memberIds=CommunitiesUtil.GetMemberIdsSortedByName(id,stream)
    self.allMemberList=CommunitiesUtil.GetMemberInfo(id,self.memberIds)
    self.allMemberInfoLookup=CommunitiesUtil.GetMemberInfoLookup(self.allMemberList)
    self.allMemberList=CommunitiesUtil.SortMemberInfo(id,self.allMemberList)
    if self:ShouldShowOfflinePlayers() then self.sortedMemberList,self.sortedMemberLookup=self.allMemberList,self.allMemberInfoLookup
    else online(self) end
    if self.activeColumnSortIndex then self:SortByColumnIndex(self.activeColumnSortIndex,true) end
    if self:IsDisplayingProfessions() then self:UpdateProfessionDisplay() end
    self:UpdateMemberCount()
    self:Update()
end
function list:UpdateWatermark()
    local info=self:GetSelectedClubInfo()
    self.WatermarkFrame:SetShown(info~=nil)
    if not info then return end
    local w=self.WatermarkFrame.Watermark
    if info.clubType==club.Guild then
        SetLargeGuildTabardTextures("player",w,nil,nil)
        w:SetVertexColor(1,1,1)
        w:SetAlpha(0.15)
        w:SetSize(160,160)
        w:SetPoint("BOTTOMLEFT",self.WatermarkFrame,"BOTTOMRIGHT",-95,-10)
    else
        C_Club.SetAvatarTexture(w,info.avatarId,info.clubType)
        w:SetTexCoord(0,1,0,1)
        w:SetAlpha(0.1)
        w:SetSize(128,128)
        w:SetPoint("BOTTOMLEFT",self.WatermarkFrame,"BOTTOMRIGHT",-84,3)
    end
end
function list:UpdateMemberCount()
    local count=0
    for _,m in ipairs(self.allMemberList) do
        if m.presence==presence.Online or m.presence==presence.Away or m.presence==presence.Busy then count=count+1 end
    end
    self.MemberCount:SetText(COMMUNITIES_MEMBER_LIST_MEMBER_COUNT_FORMAT:format(AbbreviateNumbers(count),AbbreviateNumbers(#self.allMemberList)))
end
function list:Update()
    self:UpdateVoiceChannel()
    self:RefreshLayout()
    self:RefreshListDisplay()
end
function list:MarkSortDirty() self.sortDirty=true end
function list:MarkMemberListDirty() self.memberListDirty=true end
function list:IsSortDirty() return self.sortDirty end
function list:IsMemberListDirty() return self.memberListDirty end
function list:ClearSortDirty() self.sortDirty=nil end
function list:ClearMemberListDirty() self.memberListDirty=nil end
function list:SortList()
    if self.activeColumnSortIndex then self:SortByColumnIndex(self.activeColumnSortIndex,true)
    else CommunitiesUtil.SortMemberInfo(self:GetSelectedClubId(),self.sortedMemberList) end
    if self:IsDisplayingProfessions() then self:UpdateProfessionDisplay() end
    self:RefreshListDisplay()
end
function list:OnLoad()
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("CommunitiesMemberListEntryTemplate",function(button,data) button:Init(data,self.expandedDisplay) end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    self.invitations,self.professionDisplay={},{}
    self.showOfflinePlayers=GetCVarBool("communitiesShowOffline")
    self.ShowOfflineButton:SetChecked(self.showOfflinePlayers)
    self:SetExpandedDisplay(false)
    self:SetGuildColumnIndex(achievements() and 1 or nil)
end
function list:OnShow()
    FrameUtil.RegisterFrameForEvents(self,listEvents)
    local frame,event=self:GetCommunitiesFrame(),CommunitiesFrameMixin.Event
    self:SetExpandedDisplay(frame:GetDisplayMode()==COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER)
    local id=self:GetSelectedClubId()
    self:UpdateMemberList()
    frame:RegisterCallback(event.StreamSelected,self.OnStreamSelected,self)
    frame:RegisterCallback(event.ClubSelected,self.OnClubSelected,self)
    frame:RegisterCallback(event.DisplayModeChanged,self.OnCommunitiesDisplayModeChanged,self)
    frame:RegisterCallback(event.SelectedClubInfoUpdated,self.OnSelectedClubInfoChanged,self)
    if id~=nil and id==C_Club.GetGuildClubId() then C_GuildInfo.GuildRoster(); QueryGuildRecipes() end
end
function list:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,listEvents)
    local frame,event=self:GetCommunitiesFrame(),CommunitiesFrameMixin.Event
    -- Both client files repeat DisplayModeChanged and leave SelectedClubInfoUpdated registered.
    frame:UnregisterCallback(event.DisplayModeChanged,self)
    frame:UnregisterCallback(event.StreamSelected,self)
    frame:UnregisterCallback(event.ClubSelected,self)
    frame:UnregisterCallback(event.DisplayModeChanged,self)
end
function list:OnStreamSelected() self:UpdateMemberList() end
local function readiness(self,id)
    local ready=C_Club.AreMembersReady(id)
    self.ScrollBox:SetShown(ready)
    self.Spinner:SetShown(not ready)
end
function list:OnClubSelected(id)
    self:ResetColumnSort()
    self:UpdateInvitations()
    self:UpdateMemberList()
    self:UpdateWatermark()
    if id then
        C_Club.FocusMembers(id)
        readiness(self,id)
        self:MarkSortDirty()
    end
end
function list:OnCommunitiesDisplayModeChanged(mode) self:SetExpandedDisplay(mode==COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER) end
function list:OnSelectedClubInfoChanged() self:UpdateWatermark() end
function list:OnUpdate()
    if self:IsMemberListDirty() then
        self:UpdateMemberList()
        self:ClearMemberListDirty()
        self:MarkSortDirty()
    end
    if self:IsSortDirty() then
        if not self:ShouldShowOfflinePlayers() then online(self) end
        self:SortList()
        self:ClearSortDirty()
        self:UpdateMemberCount()
    end
end
function list:UpdateInvitations()
    self.invitations={}
    local id=self:GetSelectedClubId()
    if self:GetCommunitiesFrame():GetPrivilegesForClub(id).canGetInvitation then C_Club.RequestInvitationsForClub(id) end
end
function list:OnInvitationsUpdated()
    self.invitations=C_Club.GetInvitationsForClub(self:GetSelectedClubId())
    self:RefreshListDisplay()
end
function list:SetExpandedDisplay(value)
    self.expandedDisplay=value
    self.MemberCount:SetShown(not value)
    self.WatermarkFrame:SetShown(not value)
    self:ResetColumnSort()
    self:UpdateMemberList()
    if value then
        if self:IsDisplayingProfessions() then self:UpdateProfessionDisplay() else self:UpdateInvitations() end
    end
    self:RefreshLayout()
    self:RefreshListDisplay()
    self.ShowOfflineButton:SetShown(value)
end
function list:ShouldShowOfflinePlayers() return self.showOfflinePlayers or not self.expandedDisplay end
function list:SetShowOfflinePlayers(value)
    self.showOfflinePlayers=value
    SetCVar("communitiesShowOffline",value and "1" or "0")
    self:UpdateMemberList()
end
function list:RefreshLayout()
    local frame=self:GetCommunitiesFrame()
    if self.expandedDisplay then self:SetPoint("TOPLEFT",frame.CommunitiesList,"TOPRIGHT",26,-60)
    else self:SetPoint("TOPLEFT",frame,"TOPRIGHT",-165,-63) end
    self.ColumnDisplay:Hide()
    local index
    local info=self.expandedDisplay and self:GetSelectedClubInfo()
    if info then
        if info.clubType==club.Guild then
            index=self:GetGuildColumnIndex()
            self.columnInfo=guildColumns
        else self.columnInfo=info.clubType==club.Character and characterColumns or bnetColumns end
        if index then self.ColumnDisplay:LayoutColumns(self.columnInfo,extras[index])
        else self.ColumnDisplay:LayoutColumns(self.columnInfo) end
        self.ColumnDisplay:Show()
    end
    if not era then
        for _,button in ipairs({self.ColumnDisplay:GetChildren()}) do
            SmartNavigation_AddJumpNavigationOverride(button,SMART_NAV_INPUT_DIRECTION.DOWN,function()
                SmartNavigation_SelectScrollBoxCurrentOrTop(self.ScrollBox)
                return true
            end)
        end
    end
    self.ScrollBox:ForEachFrame(function(b) b:SetExpanded(self.expandedDisplay); b:SetGuildColumnIndex(index) end)
end
function list:OnEvent(event,a,b,c,d,e)
    if event=="CLUB_MEMBERS_UPDATED" then
        if a==self:GetSelectedClubId() then self:MarkMemberListDirty(); readiness(self,a) end
    elseif event=="CLUB_MEMBER_ADDED" or event=="CLUB_MEMBER_REMOVED" or event=="CLUB_MEMBER_UPDATED" or event=="CLUB_STREAMS_LOADED" then
        if a==self:GetSelectedClubId() then
            self:MarkMemberListDirty()
            if event=="CLUB_MEMBER_ADDED" then self:RemoveInvitation(b) end
        end
    elseif event=="VOICE_CHAT_CHANNEL_JOINED" then
        if c==Enum.ChatChannelType.Communities and d==self:GetSelectedClubId() and e==self:GetSelectedStreamId() then self:MarkMemberListDirty() end
    elseif event=="VOICE_CHAT_CHANNEL_REMOVED" then
        if a==self:GetVoiceChannelID() then self:MarkMemberListDirty() end
    elseif event=="VOICE_CHAT_CHANNEL_ACTIVATED" or event=="VOICE_CHAT_CHANNEL_DEACTIVATED" then
        if a==self:GetVoiceChannelID() then self:Update() end
    elseif event=="VOICE_CHAT_CHANNEL_MEMBER_ADDED" or event=="VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED" then
        if b==self:GetVoiceChannelID() then self:Update() end
    elseif event=="CLUB_INVITATIONS_RECEIVED_FOR_CLUB" then
        if self.expandedDisplay and a==self:GetSelectedClubId() then self:OnInvitationsUpdated() end
    elseif event=="CLUB_MEMBER_PRESENCE_UPDATED" or event=="CLUB_MEMBER_ROLE_UPDATED" then
        if a==self:GetSelectedClubId() and self.allMemberInfoLookup[b] then
            self.allMemberInfoLookup[b][event=="CLUB_MEMBER_PRESENCE_UPDATED" and "presence" or "role"]=c
            self:MarkSortDirty()
        end
    elseif event=="GUILD_ROSTER_UPDATE" then
        if a then C_GuildInfo.GuildRoster() end
        if C_Club.GetGuildClubId()==self:GetSelectedClubId() then self:MarkMemberListDirty(); self:MarkSortDirty() end
    end
end
function list:RemoveInvitation(id)
    for i,invitation in ipairs(self.invitations) do
        if invitation.invitee.memberId==id then table.remove(self.invitations,i); break end
    end
    self:RefreshListDisplay()
end
function list:CancelInvitation(id)
    C_Club.RevokeInvitation(self:GetSelectedClubId(),id)
    self:RemoveInvitation(id)
end
function list:OnClubMemberButtonClicked(entry,button)
    if button=="RightButton" and not entry then return end
    local info=self:GetSelectedClubInfo()
    if not info then return end
    if button=="RightButton" then
        local m=entry:GetMemberInfo()
        if not m or not m.name then return end
        local context={name=m.name,clubMemberInfo=m,clubInfo=info,clubPrivileges=self:GetCommunitiesFrame():GetPrivilegesForClub(info.clubId),
            clubAssignableRoles=C_Club.GetAssignableRoles(info.clubId,m.memberId),isSelf=m.isSelf,guid=m.guid,
            isMobile=m.presence==presence.OnlineMobile,isGuildMember=info.clubType==club.Guild}
        if not era then context.ownerFrame=self end
        local menus={[club.BattleNet]="COMMUNITIES_MEMBER",[club.Character]="COMMUNITIES_WOW_MEMBER",[club.Guild]="COMMUNITIES_GUILD_MEMBER"}
        UnitPopup_OpenMenu(menus[info.clubType],context)
    elseif info.clubType==club.Guild then
        local profession,m=entry:GetProfessionId(),entry:GetMemberInfo()
        if not m then return end
        if profession then C_GuildInfo.QueryGuildMemberRecipes(m.guid,profession)
        else CommunitiesFrame:OpenGuildMemberDetailFrame(info.clubId,m) end
    end
end
function list:SetGuildColumnIndex(index)
    self.extraGuildColumnIndex=index
    if self.expandedDisplay then
        if self:IsDisplayingProfessions() then self:UpdateProfessionDisplay() end
        self:RefreshLayout()
        self:RefreshListDisplay()
    end
end
function list:GetGuildColumnIndex() return self.extraGuildColumnIndex end
local function compare(a,b,key)
    local x,y=a[key],b[key]
    if x==nil and y==nil then return nil end
    if x==nil then return false end
    if y==nil then return true end
    if type(x)=="number" then return x>y end
    if type(x)=="string" then
        local order=strcmputf8i(x,y)
        if order~=0 then return order<0 end
    end
    return nil
end
local timeKeys={"lastOnlineYear","lastOnlineMonth","lastOnlineDay","lastOnlineHour"}
local function zoneOrder(a,b)
    if a.lastOnlineYear and b.lastOnlineYear then
        for _,key in ipairs(timeKeys) do if a[key]~=b[key] then return a[key]>b[key] end end
        return false
    end
    if a.lastOnlineYear then return true end
    if b.lastOnlineYear then return false end
    return compare(a,b,"zone")
end
function list:SortByColumnIndex(index,keep)
    local column=self.columnInfo[index]
    if index>#self.columnInfo and self.extraGuildColumnIndex then column=extras[self.extraGuildColumnIndex] end
    if not column or not column.attribute then return end
    if not keep or self.reverseActiveColumnSort==nil then
        self.reverseActiveColumnSort=not self.reverseActiveColumnSort
    end
    self.activeColumnSortIndex=index
    local reverse,key=self.reverseActiveColumnSort,column.attribute
    if key=="name" then
        local rows=CommunitiesUtil.SortMembersByList(self.sortedMemberLookup,self.memberIds)
        self.sortedMemberList=rows
        if reverse then
            for i=1,#rows/2 do local j=#rows+1-i; rows[i],rows[j]=rows[j],rows[i] end
        end
    elseif key=="profession" then
        for id,group in pairs(self.professionDisplay) do
            local function rank(m) return m.profession1ID==id and m.profession1Rank or m.profession2Rank end
            table.sort(group.memberList,function(a,b)
                if reverse then a,b=b,a end
                return rank(a)<rank(b)
            end)
        end
        self:UpdateSortedProfessionList()
        return
    elseif key=="zone" or key=="dungeonScore" then
        table.sort(self.sortedMemberList,function(a,b)
            if reverse then a,b=b,a end
            if key=="zone" then return zoneOrder(a,b) end
            return (a.overallDungeonScore or 0)<(b.overallDungeonScore or 0)
        end)
        if key=="dungeonScore" then return end
    else
        CommunitiesUtil.SortMemberInfoWithOverride(self:GetSelectedClubId(),self.sortedMemberList,function(a,b)
            if not reverse then a,b=b,a end
            return compare(a,b,key)
        end)
    end
    if self:IsDisplayingProfessions() then self:UpdateProfessionDisplay() end
end
bind("CommunitiesMemberListMixin",list)
bind("_G",{
    CommunitiesMemberListColumnDisplay_OnClick=function(self,index)
        self:GetParent():SortByColumnIndex(index)
        self:GetParent():RefreshListDisplay()
    end,
    CommunitiesMemberListEntry_VoiceActivityNotificationCreatedCallback=function(self,notification)
        notification:SetParent(self)
        notification:ClearAllPoints()
        notification:SetPoint("RIGHT",self,"RIGHT",-5,0)
        notification:Show()
    end,
})

local row={}
function row:OnShow() FrameUtil.RegisterFrameForEvents(self,rowEvents) end
function row:OnHide() FrameUtil.UnregisterFrameForEvents(self,rowEvents) end
function row:OnEvent(event,id,member,value)
    if event=="CLUB_MEMBER_ROLE_UPDATED" then
        if id==self:GetMemberList():GetSelectedClubId() and member==self:GetMemberId() then
            self.memberInfo.role=value
            self:UpdateRank()
            self:UpdateNameFrame()
        end
    elseif event=="VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED" then
        if member==self:GetVoiceChannelID() and id==self:GetVoiceMemberID() then
            self:SetVoiceActive(value)
            self:UpdateVoiceButtons()
            self:UpdateNameFrame()
        end
    elseif event=="GUILD_ROSTER_UPDATE" then
        local info=self:GetMemberList():GetSelectedClubInfo()
        if info and info.clubType==club.Guild and self.memberInfo then
            self.memberInfo=C_Club.GetMemberInfo(info.clubId,self.memberInfo.memberId)
            if self.memberInfo then self:RefreshExpandedColumns() end
        end
    end
end
function row:GetMemberList() return self:GetParent():GetParent():GetParent() end
function row:GetMemberInfo() return self.memberInfo end
function row:GetMemberId() return self.memberInfo and self.memberInfo.memberId or nil end
function row:GetFaction() return self.memberInfo and self.memberInfo.faction or nil end
function row:UpdateRank()
    local icon=self.NameFrame.RankIcon
    local m=not self.isInvitation and self:GetMemberInfo()
    if not m then icon:Hide(); return end
    icon:Show()
    if m.role==role.Owner or m.role==role.Leader then icon:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    elseif m.role==role.Moderator then icon:SetTexture("Interface\\GroupFrame\\UI-Group-AssistantIcon")
    else icon:Hide() end
end
local function colorColumns(self,color)
    for _,text in ipairs({self.Level,self.Zone,self.Rank,self.Note,self.GuildInfo}) do text:SetTextColor(color:GetRGB()) end
end
function row:UpdatePresence()
    local name,icon=self.NameFrame.Name,self.NameFrame.PresenceIcon
    icon:Show()
    local m=self:GetMemberInfo()
    if not m then icon:Hide(); name:SetTextColor(DISABLED_FONT_COLOR:GetRGB()); return end
    if m.classID then
        local class=C_CreatureInfo.GetClassInfo(m.classID)
        local color=class and RAID_CLASS_COLORS[class.classFile] or NORMAL_FONT_COLOR
        name:SetTextColor(color.r,color.g,color.b)
    else name:SetTextColor(BATTLENET_FONT_COLOR:GetRGB()) end
    colorColumns(self,HIGHLIGHT_FONT_COLOR)
    icon:SetPoint("LEFT",0,0)
    if m.presence==presence.Away then icon:SetTexture(FRIENDS_TEXTURE_AFK)
    elseif m.presence==presence.Busy then icon:SetTexture(FRIENDS_TEXTURE_DND)
    elseif m.presence==presence.OnlineMobile then
        icon:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ArmoryChat")
        icon:SetPoint("LEFT",-2,0)
    else
        icon:Hide()
        if m.presence==presence.Offline then
            name:SetTextColor(DISABLED_FONT_COLOR:GetRGB())
            colorColumns(self,DISABLED_FONT_COLOR)
        end
    end
end
function row:SetHeader(text) self:SetMember(nil); self.NameFrame.Name:SetText(text) end
function row:SetProfessionId(id) self.professionId=id end
function row:GetProfessionId() return self.professionId end
function row:SetProfessionHeader(id,_,collapsed)
    self:SetMember(nil,nil,id)
    local header=self.ProfessionHeader
    header.AllRecipes:SetShown(CanViewGuildRecipes(id))
    header.Icon:SetTexture(C_TradeSkillUI.GetTradeSkillTexture(id))
    header.Name:SetText(C_TradeSkillUI.GetTradeSkillDisplayName(id))
    self:SetCollapsed(collapsed)
    header:Show()
end
function row:OnProfessionHeaderClicked()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    self:SetCollapsed(not self.isCollapsed)
    self:GetMemberList():SetProfessionCollapsed(self:GetProfessionId(),self.isCollapsed)
end
function row:SetCollapsed(value)
    self.isCollapsed=value
    self.ProfessionHeader.CollapsedIcon:SetShown(value)
    self.ProfessionHeader.ExpandedIcon:SetShown(not value)
end
function row:SetMember(m,invite,profession)
    self.isInvitation=invite
    self:SetProfessionId(profession)
    self.ProfessionHeader:Hide()
    self.memberInfo=m
    self:SetMemberPlayerLocationFromGuid(m and m.guid)
    local name=m and m.name
    if name and m.timerunningSeasonID then name=TimerunningUtil.AddTinyIcon(name) end
    if m and era and not name then name="" end
    self.NameFrame.Name:SetText(name)
    self:UpdateRank()
    self:UpdatePresence()
    self:RefreshExpandedColumns()
    self.CancelInvitationButton:SetShown(invite)
    self:UpdateVoiceMemberInfo(self:GetMemberList():GetVoiceChannelID())
    self:UpdateVoiceButtons()
    self:UpdateNameFrame()
end
function row:Init(data,expanded)
    self:SetExpanded(expanded)
    local m=data.memberInfo
    if data.invitationHeaderCount then self:SetHeader(COMMUNITIES_MEMBER_LIST_PENDING_INVITE_HEADER:format(data.invitationHeaderCount))
    elseif m then
        if m.professionHeaderId then self:SetProfessionHeader(m.professionHeaderId,m.professionHeaderName,m.professionHeaderCollapsed)
        else self:SetMember(m,false,m.professionId) end
    elseif data.invitationInfo then self:SetMember(data.invitationInfo.invitee,true) end
end
function row:UpdateVoiceMemberInfo(id)
    self.voiceChannelID=id
    if id and self.memberInfo and self.memberInfo.guid then
        self.voiceMemberID=C_VoiceChat.GetMemberID(id,self.memberInfo.guid)
        self.voiceMemberInfo=self.voiceMemberID and C_VoiceChat.GetMemberInfo(self.voiceMemberID,id)
    else self.voiceMemberID,self.voiceMemberInfo=nil,nil end
    if self.voiceMemberInfo then self:SetVoiceActive(self.voiceMemberInfo.isActive) else self:SetVoiceActive(false) end
end
function row:UpdateVoiceButtons()
    self.SelfDeafenButton:UpdateVisibleState()
    self.SelfMuteButton:UpdateVisibleState()
    self.MemberMuteButton:UpdateVisibleState()
    self:UpdateVoiceActivityNotification()
end
function row:IsLocalPlayer() return self.memberInfo and self.memberInfo.isSelf or false end
function row:GetVoiceMemberID() return self.voiceMemberID end
function row:GetVoiceChannelID() return self.voiceChannelID end
function row:GetMemberPlayerLocation() return self.playerLocation end
function row:SetMemberPlayerLocationFromGuid(guid)
    if not guid then self.playerLocation=nil
    elseif self.playerLocation then self.playerLocation:SetGUID(guid)
    else self.playerLocation=PlayerLocation:CreateFromGUID(guid) end
end
function row:IsChannelActive()
    local channel=self:GetMemberList():GetVoiceChannel()
    if channel then return channel.isActive end
    return false
end
function row:IsChannelPublic() return false end
function row:IsVoiceActive() return self.voiceActive end
function row:SetVoiceActive(active) self.voiceActive=active end
function row:UpdateVoiceActivityNotification()
    local guid
    if self:IsVoiceActive() and self:IsChannelActive() then guid=self.playerLocation and self.playerLocation:GetGUID() end
    if guid==self.registeredGuid then return end
    if self.registeredGuid then VoiceActivityManager:UnregisterFrameForVoiceActivityNotifications(self) end
    if guid then
        VoiceActivityManager:RegisterFrameForVoiceActivityNotifications(self,guid,self:GetVoiceChannelID(),
            "VoiceActivityNotificationRosterTemplate","Button",CommunitiesMemberListEntry_VoiceActivityNotificationCreatedCallback)
    end
    self.registeredGuid=guid
end
local function crossFaction(info,m)
    return info and info.clubType~=club.BattleNet and m.faction and UnitFactionGroup("player")~=PLAYER_FACTION_GROUP[m.faction]
end
function row:OnEnter()
    if self.expanded and not self.NameFrame.Name:IsTruncated() and not self.Rank:IsTruncated()
        and not self.Note:IsTruncated() and not self.Zone:IsTruncated() then return end
    local m=self:GetMemberInfo()
    if not m then return end
    GameTooltip:SetOwner(self)
    local function line(text,color) GameTooltip:AddLine(text,color.r,color.g,color.b,true) end
    local name=m.name
    if name and m.timerunningSeasonID then name=TimerunningUtil.AddSmallIcon(name) end
    GameTooltip:AddLine(name)
    local info=self:GetMemberList():GetSelectedClubInfo()
    if not info or info.clubType==club.Guild then GameTooltip:AddLine(m.guildRank or "")
    elseif m.role then GameTooltip:AddLine(COMMUNITY_MEMBER_ROLE_NAMES[m.role],HIGHLIGHT_FONT_COLOR:GetRGB()) end
    if m.level and m.race and m.classID then
        local race,class=C_CreatureInfo.GetRaceInfo(m.race),C_CreatureInfo.GetClassInfo(m.classID)
        if race and class then line(COMMUNITY_MEMBER_CHARACTER_INFO_FORMAT:format(m.level,race.raceName,class.className),HIGHLIGHT_FONT_COLOR) end
    end
    if m.presence==presence.OnlineMobile then line(COMMUNITIES_PRESENCE_MOBILE_CHAT,HIGHLIGHT_FONT_COLOR)
    elseif m.zone then line(m.zone,HIGHLIGHT_FONT_COLOR) end
    if m.memberNote then line(COMMUNITY_MEMBER_NOTE_FORMAT:format(m.memberNote),NORMAL_FONT_COLOR) end
    if crossFaction(info,m) then
        GameTooltip_AddBlankLineToTooltip(GameTooltip)
        line(COMMUNITY_MEMBER_LIST_CROSS_FACTION:format(PLAYER_FACTION_BRIGHT_COLORS[m.faction]:GenerateHexColorMarkup()..FACTION_LABELS[m.faction]),NORMAL_FONT_COLOR)
    end
    GameTooltip:Show()
end
function row:OnLeave() GameTooltip:Hide() end
function row:CancelInvitation()
    if self.isInvitation and self:GetMemberInfo() then self:GetMemberList():CancelInvitation(self:GetMemberInfo().memberId) end
end
function row:OnClick(button)
    if not self.isInvitation then self:GetMemberList():OnClubMemberButtonClicked(self,button) end
end
local function showColumns(self,value)
    for _,field in ipairs({self.Level,self.Class,self.Zone,self.Rank,self.Note}) do field:SetShown(value) end
end
local function zone(m)
    if m.presence==presence.OnlineMobile then return COMMUNITIES_PRESENCE_MOBILE_CHAT end
    if m.presence~=presence.Offline then return m.zone or "" end
    if not m.lastOnlineYear then return COMMUNITIES_PRESENCE_OFFLINE end
    local date=era and RecentTimeDate or TimeUtil.GetRecentTimeDate
    return date(m.lastOnlineYear,m.lastOnlineMonth,m.lastOnlineDay,m.lastOnlineHour)
end
function row:RefreshExpandedColumns()
    if not self.expanded then self.FactionButton:SetShown(false); return end
    local m=self:GetMemberInfo()
    showColumns(self,m~=nil)
    self.GuildInfo:SetShown(m~=nil and self.guildColumnIndex~=nil)
    if not m then return end
    local info=self:GetMemberList():GetSelectedClubInfo()
    if not info then return end
    self.FactionButton:SetShown(crossFaction(info,m) and not self.isInvitation)
    local bnet=info.clubType==club.BattleNet
    if bnet then self.Level:Hide(); self.Class:Hide(); self.Zone:Hide()
    else
        self.Level:SetText(m.level or "")
        self.Class:Hide()
        local class=m.classID and C_CreatureInfo.GetClassInfo(m.classID)
        if class then self.Class:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class.classFile])); self.Class:Show() end
        self.Zone:SetText(zone(m))
    end
    self.Rank:SetSize(75,0)
    self.Rank:ClearAllPoints()
    self.Rank:SetPoint("LEFT",bnet and self.NameFrame or self.Zone,"RIGHT",bnet and 10 or 7,0)
    if info.clubType==club.Guild then self.Rank:SetText(m.guildRank or "")
    elseif m.role then self.Rank:SetText(COMMUNITY_MEMBER_ROLE_NAMES[m.role])
    else self.Rank:SetText("") end
    self.Note:SetText(m.memberNote or "")
    if self.guildColumnIndex==1 then self.GuildInfo:SetText(m.achievementPoints or NO_ROSTER_ACHIEVEMENT_POINTS)
    elseif self.guildColumnIndex==2 then self.GuildInfo:SetText(GUILD_VIEW_RECIPES_LINK)
    elseif self.guildColumnIndex==5 then
        local score=m.overallDungeonScore
        local color=score and C_ChallengeMode.GetDungeonScoreRarityColor(score) or HIGHLIGHT_FONT_COLOR
        self.GuildInfo:SetText(score and color:WrapTextInColorCode(score) or NO_ROSTER_ACHIEVEMENT_POINTS)
    end
end
function row:SetExpanded(value)
    self.expanded=value
    self:SetWidth(self:GetMemberList():GetWidth())
    showColumns(self,value)
    self:RefreshExpandedColumns()
    self:UpdateNameFrame()
end
function row:SetGuildColumnIndex(index)
    if self.guildColumnIndex==index then return end
    self.guildColumnIndex=index
    self.Note:ClearAllPoints()
    self.Note:SetPoint("LEFT",self.Rank,"RIGHT",8,0)
    if self.expanded and index~=nil then self.GuildInfo:Show(); self.Note:SetWidth(93)
    else self.Note:SetPoint("RIGHT",self,"RIGHT",-4,0); self.GuildInfo:Hide() end
    self:RefreshExpandedColumns()
end
function row:UpdateNameFrame()
    local frame=self.NameFrame
    local width,icons,offset=130,0,0
    if self.expanded then width=self.Class:IsShown() and 95 or 140
    elseif self.SelfMuteButton:IsShown() then icons=40
    elseif self.MemberMuteButton:IsShown() then icons=20 end
    local voice,status=icons>0,frame.PresenceIcon:IsShown()
    frame.Name:ClearAllPoints()
    if status then
        icons=icons+20
        frame.Name:SetPoint("LEFT",frame.PresenceIcon,"RIGHT")
        offset=frame.PresenceIcon:GetWidth()
    else frame.Name:SetPoint("LEFT",frame,"LEFT",0,0) end
    if frame.RankIcon:IsShown() then icons=icons+(voice and status and 15 or (voice or status) and 20 or 25) end
    frame.Name:SetWidth(width-icons)
    frame:ClearAllPoints()
    if self.Class:IsShown() then frame:SetPoint("LEFT",self.Class,"RIGHT",18,0) else frame:SetPoint("LEFT",4,0) end
    frame:SetWidth(width)
    local textWidth=frame.Name:GetStringWidth()
    local x=(frame.Name:IsTruncated() and width-icons or textWidth)+offset
    frame.RankIcon:ClearAllPoints()
    frame.RankIcon:SetPoint("LEFT",frame,"LEFT",x,0)
end
bind("CommunitiesMemberListEntryMixin",row)

local factionButton={}
function factionButton:OnShow()
    local faction=self:GetParent():GetFaction()
    if faction then self:SetNormalAtlas(PLAYER_FACTION_GROUP[faction]=="Horde" and "communities-icon-faction-horde" or "communities-icon-faction-alliance") end
end
function factionButton:OnEnter()
    local faction=self:GetParent():GetFaction()
    if not faction then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip,COMMUNITIES_CROSS_FACTION_BUTTON_TOOLTIP_TITLE:format(FACTION_LABELS[faction]))
    GameTooltip_AddNormalLine(GameTooltip,CROSS_FACTION_INVITE_TOOLTIP:format(FACTION_LABELS[faction]))
    GameTooltip:Show()
end
bind("CommunitiesMemberListFactionButtonMixin",factionButton)

local dropdown={GetCommunitiesFrame=list.GetCommunitiesFrame}
function dropdown:OnLoad()
    self:SetSelectionTranslator(function(selection) return selection.data.dropdownText end)
    self.listFrameOnShow=function() self:GetCommunitiesFrame():TriggerEvent(CommunitiesFrameMixin.Event.MemberListDropdownShown) end
end
function dropdown:OnHide()
    self:GetCommunitiesFrame():UnregisterCallback(CommunitiesFrameMixin.Event.ClubSelected,self)
end
function dropdown:UpdateNotificationFlash(show)
    self.NotificationOverlay:SetShown(show)
    self.NotificationOverlay.UnreadNotificationIcon:SetShown(show)
    self.NotificationOverlay.Flash:SetShown(show)
end
bind("CommunitiesFrameMemberListDropdownMixin",dropdown)
local function onClubSelected(self,id,kind,other)
    if not id or not self:IsVisible() then return end
    local frame=self:GetCommunitiesFrame()
    local info=frame:GetSelectedClubInfo()
    if info and info.clubType~=kind then self:Hide() else frame[other]:Hide() end
end
local function showApplicants(frame,pending,mode)
    frame.ApplicantList.isPendingList=pending
    frame.ApplicantList:BuildList()
    frame:SetDisplayMode(mode)
end
local guild={}
function guild:OnShow()
    self:ResetGuildColumnIndex()
    self:SetupMenu()
    local frame=self:GetCommunitiesFrame()
    frame.MemberList:SetGuildColumnIndex(achievements() and 1 or nil)
    frame:RegisterCallback(CommunitiesFrameMixin.Event.ClubSelected,self.OnCommunitiesClubSelected,self)
end
function guild:ResetGuildColumnIndex()
    self:GetCommunitiesFrame().MemberList:SetGuildColumnIndex((era or achievements()) and 1 or nil)
    if not self.hasApplicants then self.NotificationOverlay:Hide() end
end
function guild:SetupMenu()
    DropdownButtonMixin.SetupMenu(self,function(button,root)
        root:SetTag("MENU_COMMUNITIES_GUILD_MEMBER_LIST")
        local frame=self:GetCommunitiesFrame()
        local members=frame.MemberList
        if self.shouldResetDropdown and members:GetGuildColumnIndex()==3 and frame:IsShowingApplicantList() then self:ResetGuildColumnIndex() end
        local function checked(data) return data.index==members:GetGuildColumnIndex() end
        local function selectColumn(data)
            if data.index==3 or data.index==4 then
                showApplicants(frame,data.index==4,COMMUNITIES_FRAME_DISPLAY_MODES.GUILD_APPLICANT_LIST)
            else frame:SetDisplayMode(COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER) end
            members:SetGuildColumnIndex(data.index)
        end
        local canModify,count=finder(),0
        for i,info in ipairs(extras) do
            if info:CanShow() then
                count=count+1
                if (i~=3 and i~=4) or canModify then
                    local text=info.text
                    if i==3 and self.hasApplicants then text=CreateCommunitiesIconNotificationMarkup(text) end
                    local radio=root:CreateRadio(text,checked,selectColumn,{index=i,dropdownText=info.text})
                    if i==3 then radio:SetEnabled(self.hasApplicants)
                    elseif i==4 then radio:SetEnabled(self.hasPendingApplicants) end
                end
            end
        end
        if not era then button:SetShown(count>1) end
    end)
end
function guild:OnCommunitiesClubSelected(id) onClubSelected(self,id,club.Guild,"CommunityMemberListDropdown") end
function guild:ResetDisplayMode() self:ResetGuildColumnIndex(); self:SetupMenu() end
bind("GuildMemberListDropdownMixin",dropdown)
bind("GuildMemberListDropdownMixin",guild)

local community={}
function community:OnShow()
    self:ResetCurrentIndex()
    self:SetupMenu()
    self:GetCommunitiesFrame():RegisterCallback(CommunitiesFrameMixin.Event.ClubSelected,self.OnCommunitiesClubSelected,self)
end
function community:ResetCurrentIndex()
    self.currentIndex=1
    if not self.hasApplicants then self.NotificationOverlay:Hide() end
end
function community:SetupMenu()
    DropdownButtonMixin.SetupMenu(self,function(_,root)
        root:SetTag("MENU_COMMUNITIES_MEMBER_LIST")
        local frame=self:GetCommunitiesFrame()
        if self.shouldResetDropdown and self.currentIndex==2 and frame:IsShowingApplicantList() then self:ResetCurrentIndex() end
        local info=frame:GetSelectedClubInfo()
        local canManage=false
        if info then
            local me=C_Club.GetMemberInfoForSelf(info.clubId)
            canManage=me.role==role.Owner or me.role==role.Leader
        end
        local function checked(data) return data.index==self.currentIndex end
        local function selectMode(data)
            self.currentIndex=data.index
            if data.index==1 then frame:SetDisplayMode(COMMUNITIES_FRAME_DISPLAY_MODES.ROSTER)
            else showApplicants(frame,data.index==3,COMMUNITIES_FRAME_DISPLAY_MODES.COMMUNITY_APPLICANT_LIST) end
        end
        local function radio(index,text)
            local label=text
            if index==2 and self.hasApplicants and canManage then label=CreateCommunitiesIconNotificationMarkup(text) end
            return root:CreateRadio(label,checked,selectMode,{index=index,dropdownText=text})
        end
        radio(1,CLUB_FINDER_COMMUNITY_ROSTER_DROPDOWN)
        radio(2,CLUB_FINDER_APPLICANTS):SetEnabled(self.hasApplicants)
        radio(3,CLUB_FINDER_APPLICANT_HISTORY):SetEnabled(self.hasPendingApplicants)
        self:UpdateNotificationFlash(frame:HasNewClubApplications(frame.MemberList:GetSelectedClubId()) and canManage)
    end)
end
function community:OnCommunitiesClubSelected(id) onClubSelected(self,id,club.Character,"GuildMemberListDropdown") end
function community:ResetDisplayMode() self:ResetCurrentIndex(); self:SetupMenu() end
bind("CommunityMemberListDropdownMixin",dropdown)
bind("CommunityMemberListDropdownMixin",community)
