-- Blizzard_UIPanels_Game/Classic/FriendsFrame.lua, guild roster and detail panels.
local st,installed,era=...
if not era or not rawget(_G,"GuildStatus_Update") then return end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_guildstatus.lua"
            installed[#installed+1]=path
        end
    end
end
local api={}
function api.GuildFrame_GetLastOnline(index)
    local year,month,day,hour=GetGuildRosterLastOnline(index)
    local function label(key,n) return format(GetText(key,nil,n),n) end
    if year and year~=0 then return label("LASTONLINE_YEARS",year) end
    if month and month~=0 then return label("LASTONLINE_MONTHS",month) end
    if day and day~=0 then return label("LASTONLINE_DAYS",day) end
    if hour and hour~=0 then return label("LASTONLINE_HOURS",hour) end
    return LASTONLINE_MINS
end
function api.GuildFramePopup_Show(frame)
    local name=frame:GetName()
    for _,other in ipairs(GUILDFRAME_POPUPS) do if name~=other then _G[other]:Hide() end end
    frame:Show()
end
function api.GuildFramePopup_HideAll()
    for _,name in ipairs(GUILDFRAME_POPUPS) do _G[name]:Hide() end
end
function api.ToggleGuildInfoFrame()
    if GuildInfoFrame:IsShown() then GuildInfoFrame:Hide() else GuildFramePopup_Show(GuildInfoFrame) end
end
function api.ToggleGuildEventLog()
    if GuildEventLogFrame:IsShown() then GuildEventLogFrame:Hide() else GuildFramePopup_Show(GuildEventLogFrame) end
end
function api.GuildEventLog_Update()
    local limit=GuildEventMessage:GetFieldSize()
    local stamp=C_CVar.GetCVarBool("useClassicGuildUI") and GUILD_BANK_LOG_TIME_CLASSIC or GUILD_BANK_LOG_TIME
    local parts,length,text={},0
    for i=GetNumGuildEvents(),1,-1 do
        local kind,a,b,rank,year,month,day,hour=GetGuildEventInfo(i)
        a,b=a or UNKNOWN,b or UNKNOWN
        if kind=="invite" then text=format(GUILDEVENT_TYPE_INVITE,a,b)
        elseif kind=="join" then text=format(GUILDEVENT_TYPE_JOIN,a)
        elseif kind=="promote" then text=format(GUILDEVENT_TYPE_PROMOTE,a,b,rank)
        elseif kind=="demote" then text=format(GUILDEVENT_TYPE_DEMOTE,a,b,rank)
        elseif kind=="remove" then text=format(GUILDEVENT_TYPE_REMOVE,a,b)
        elseif kind=="quit" then text=format(GUILDEVENT_TYPE_QUIT,a) end
        if text then
            text=text..stamp:format(RecentTimeDate(year,month,day,hour)).."|n"
            length=length+#text
            if length<=limit then parts[#parts+1]=text end
        end
    end
    GuildEventMessage:SetText(table.concat(parts))
end
function api.FriendsFrameGuildStatusButton_OnClick(self,button)
    local index=self.guildIndex
    if button~="LeftButton" then
        local name,_,_,_,_,_,_,_,online=GetGuildRosterInfo(index)
        FriendsFrame_ShowDropdown(name,online)
        return
    end
    GuildFrame.previousSelectedGuildMember=GuildFrame.selectedGuildMember
    GuildFrame.selectedGuildMember=index
    GuildFrame.selectedName=_G[self:GetName().."Name"]:GetText()
    SetGuildRosterSelection(index)
    if GuildMemberDetailFrame:IsVisible() and GuildFrame.previousSelectedGuildMember and GuildFrame.previousSelectedGuildMember==index then
        GuildMemberDetailFrame:Hide()
        GuildFrame.selectedGuildMember=0
        SetGuildRosterSelection(0)
    else GuildFramePopup_Show(GuildMemberDetailFrame) end
    GuildStatus_Update()
end
function api.FriendsFrame_ShowDropdown(name,online,lineID,chatType,chatFrame,list,mobile,club,stream,epoch,position,guid,who)
    if online or list then
        UnitPopup_OpenMenu(online and "FRIEND" or "FRIEND_OFFLINE",{name=name,fromFriendFrame=true,friendsList=list,
            lineID=lineID,communityClubID=club,communityStreamID=stream,communityEpoch=epoch,communityPosition=position,
            chatType=chatType,chatTarget=name,chatFrame=chatFrame,isMobile=mobile,guid=guid,whoIndex=who})
    end
end
function api.FriendsFrame_CheckDethroneStatus()
    local replace=CanReplaceGuildMaster()
    GuildFrameImpeachButton:SetShown(replace)
    GuildFrameControlButton:SetShown(not replace)
end
function api.InGuildCheck(frame)
    frame=frame or FriendsFrame
    if IsInGuild() then PanelTemplates_EnableTab(frame,FRIEND_TAB_GUILD)
    else
        PanelTemplates_DisableTab(frame,FRIEND_TAB_GUILD)
        if frame.selectedTab==FRIEND_TAB_GUILD then frame.selectedTab=1 end
    end
end
function api.GuildFrameControlButton_OnUpdate()
    if FriendsFrame.guildControlShow==1 then GuildFrameControlButton:LockHighlight() else GuildFrameControlButton:UnlockHighlight() end
    if GuildControlPopupFrame.update==1 then GuildControlPopupFrame.update=2
    elseif GuildControlPopupFrame.update==2 then
        C_GuildInfo.GuildRoster()
        GuildControlPopupFrame.update=nil
    end
end
function api.GuildFrameGuildListToggleButton_OnClick()
    FriendsFrame.playerStatusFrame=not FriendsFrame.playerStatusFrame and 1 or nil
    GuildStatus_Update()
end
function api.FriendsFrame_ShouldShowGuildTab() return C_CVar.GetCVarBool("useClassicGuildUI") end
function api.FriendsFrame_UpdateGuildTabVisibility()
    local guild=_G["FriendsFrameTab"..FRIEND_TAB_GUILD]
    local raid=_G["FriendsFrameTab"..FRIEND_TAB_RAID]
    if FriendsFrame_ShouldShowGuildTab() then
        guild:Show()
        raid:SetPoint("LEFT",guild,"RIGHT",-14,0)
    else
        guild:Hide()
        raid:SetPoint("LEFT",_G["FriendsFrameTab"..FRIEND_TAB_WHO],"RIGHT",-14,0)
        if PanelTemplates_GetSelectedTab(FriendsFrame)==FRIEND_TAB_GUILD then PanelTemplates_SetTab(FriendsFrame,FRIEND_TAB_FRIENDS) end
    end
    return guild:IsShown()
end
function api.FriendsFrame_UpdateVisibleTabs() FriendsFrame_UpdateGuildTabVisibility() end
function api.GuildFrame_CheckName()
    local alert,dialog=GuildNameChangeAlertFrame,GuildNameChangeFrame
    if not GuildFrame.hasForcedNameChange then alert:Hide() dialog:Hide() return end
    alert:Show()
    local leader=IsGuildLeader()
    local help=not leader and alert.topAnchored
    dialog.gmText:SetShown(leader)
    dialog.memberText:SetShown(not leader)
    dialog.button:SetText(leader and ACCEPT or OKAY)
    dialog.button:SetPoint("TOP",leader and dialog.editBox or dialog.memberText,"BOTTOM",0,leader and -10 or -30)
    dialog.renameText:SetShown(leader)
    dialog.editBox:SetShown(leader)
    alert.alert:SetFontObject(help and GameFontHighlight or GameFontHighlightMedium)
    alert.alert:ClearAllPoints()
    alert.alert:SetPoint(help and "BOTTOM" or "CENTER",alert,"CENTER",0,0)
    alert.alert:SetWidth(help and 190 or 220)
    if help then alert:ClearAllPoints() alert:SetPoint("CENTER",0,30)
    else alert:SetPoint("TOP",0,-82) end
    alert:SetSize(help and 256 or 300,help and 60 or 40)
    alert:SetEnabled(not not help)
    alert.clickText:SetShown(help)
    dialog:SetShown(not help)
end
local note={}
function note:IsPublicNote() return self.isPublicNote end
function note:GetStaticPopupDialog() return self:IsPublicNote() and "SET_GUILDPLAYERNOTE" or "SET_GUILDOFFICERNOTE" end
function note:OnMouseUp()
    local member={GetGuildRosterInfo(GetGuildRosterSelection())}
    local which=self:GetStaticPopupDialog()
    if which and member[17] then
        StaticPopup_Show(which,nil,nil,{currentNote=self:IsPublicNote() and member[7] or member[8],guid=member[17]})
    end
end
bind("GuildFrameMemberNoteMixin",note)

local function noteText(text,value,editable,placeholder)
    local color=editable and 1 or .65
    text:SetTextColor(color,color,color)
    if editable and (not value or value=="") then value=placeholder end
    text:SetText(value)
end
local function detail(selected,myRank,bottom)
    local name,rank,index,level,class,zone,public,officer,online=GetGuildRosterInfo(selected)
    GuildFrame.selectedName=name
    if selected<=0 then return end
    local display=Ambiguate(name,"guild")
    GuildMemberDetailName:SetText(display)
    GuildMemberDetailLevel:SetText(format(FRIENDS_LEVEL_TEMPLATE,level,class))
    GuildMemberDetailZoneText:SetText(zone)
    GuildMemberDetailRankText:SetText(rank)
    GuildMemberDetailOnlineText:SetText(online and GUILD_ONLINE_LABEL or GuildFrame_GetLastOnline(selected))
    noteText(PersonalNoteText,public,CanEditPublicNote(),GUILD_NOTE_EDITLABEL)
    GuildMemberNoteBackground:EnableMouse(CanEditPublicNote())
    local canSee=C_GuildInfo.CanViewOfficerNote()
    if canSee then
        noteText(OfficerNoteText,officer,C_GuildInfo.CanEditOfficerNote(),GUILD_OFFICERNOTE_EDITLABEL)
        GuildMemberOfficerNoteBackground:EnableMouse(C_GuildInfo.CanEditOfficerNote())
    end
    GuildMemberDetailOfficerNoteLabel:SetShown(canSee)
    GuildMemberOfficerNoteBackground:SetShown(canSee)
    GuildMemberDetailFrame:SetHeight(canSee and GUILD_DETAIL_OFFICER_HEIGHT or GUILD_DETAIL_NORM_HEIGHT)
    GuildFramePromoteButton:SetEnabled(CanGuildPromote() and index>1 and index>myRank+1)
    GuildFrameDemoteButton:SetEnabled(CanGuildDemote() and index>=1 and index>myRank and index~=bottom)
    local move=GuildFramePromoteButton:IsEnabled() or GuildFrameDemoteButton:IsEnabled()
    GuildFramePromoteButton:SetShown(move)
    GuildFrameDemoteButton:SetShown(move)
    if move then GuildMemberDetailRankText:SetPoint("RIGHT","GuildFramePromoteButton","LEFT",3,0)
    else GuildMemberDetailRankText:SetPoint("RIGHT","GuildMemberDetailFrame","RIGHT",-10,0) end
    GuildMemberRemoveButton:SetEnabled(CanGuildRemove() and index>=1 and index>myRank)
    GuildMemberGroupInviteButton:SetEnabled(online and UnitName("player")~=display)
    GuildFrame.selectedName=GetGuildRosterInfo(selected)
end
local playerColumns={"Name","Zone","Level","Class"}
local statusColumns={"Name","Rank","Note","Online"}
local function row(i,index,players,total,showOffline,scroll)
    local prefix=(players and "GuildFrameButton" or "GuildFrameGuildStatusButton")..i
    local button=_G[prefix]
    button.guildIndex=index
    local name,rank,_,level,class,zone,public,_,online,status=GetGuildRosterInfo(index)
    local valid=name and (showOffline or online)
    local values={}
    if valid then
        values[1]=Ambiguate(name,"guild")
        if players then values[2],values[3],values[4]=zone,level,class
        else
            values[2],values[3]=rank,public
            if not online then values[4]=GuildFrame_GetLastOnline(index)
            elseif status==2 then values[4]=CHAT_FLAG_DND
            elseif status==1 then values[4]=CHAT_FLAG_AFK
            else values[4]=GUILD_ONLINE_LABEL end
        end
    end
    for col,key in ipairs(players and playerColumns or statusColumns) do
        local text=_G[prefix..key]
        text:SetText(values[col])
        if valid then
            if not online then text:SetTextColor(.5,.5,.5)
            elseif col==1 then text:SetTextColor(1,.82,0)
            else text:SetTextColor(1,1,1) end
        end
    end
    if players then
        _G[prefix.."Zone"]:SetWidth(scroll and 95 or 110)
        if scroll then _G[prefix.."Class"]:SetWidth(80) end
    else _G[prefix.."Note"]:SetWidth(scroll and 70 or 85) end
    if GetGuildRosterSelection()==index then button:LockHighlight() else button:UnlockHighlight() end
    button:SetShown(index<=total)
end
function api.GuildStatus_Update()
    PanelTemplates_SetTab(FriendsFrame,FRIEND_TAB_GUILD)
    ShowUIPanel(FriendsFrame)
    FriendsFrame.playersInBotRank=0
    local count,online=GetNumGuildMembers()
    local offline=GetGuildRosterShowOffline()
    local total=offline and count or online
    local _,_,myRank=GetGuildInfo("player")
    local bottom=GuildControlGetNumRanks()-1
    detail(GetGuildRosterSelection(),myRank,bottom)
    local editable=CanEditMOTD()
    noteText(GuildFrameNotesText,C_GuildInfo.GetMOTD(),editable,"")
    GuildMOTDEditButton:SetEnabled(editable)
    for i=1,total do
        local _,_,rank=GetGuildRosterInfo(i)
        if rank==bottom then FriendsFrame.playersInBotRank=FriendsFrame.playersInBotRank+1 end
    end
    GuildFrameTotals:SetText(format(GetText("GUILD_TOTAL",nil,total),total))
    GuildFrameOnlineTotals:SetText(format(GUILD_TOTALONLINE,online))
    GuildFrameControlButton:SetEnabled(IsGuildLeader())
    GuildFrameAddMemberButton:SetEnabled(CanGuildInvite())
    local players=FriendsFrame.playerStatusFrame
    local scroll=total>GUILDMEMBERS_TO_DISPLAY
    local offset=FauxScrollFrame_GetOffset(GuildListScrollFrame)
    for i=1,GUILDMEMBERS_TO_DISPLAY do row(i,offset+i,players,total,offline,scroll) end
    if players then WhoFrameColumn_SetWidth(GuildFrameColumnHeader2,scroll and 105 or 120)
    else WhoFrameColumn_SetWidth(GuildFrameGuildStatusColumnHeader3,scroll and 75 or 90) end
    GuildFrameGuildListToggleButton:SetPoint("LEFT","GuildFrame","LEFT",scroll and 272 or 295,-98)
    FauxScrollFrame_Update(GuildListScrollFrame,total,GUILDMEMBERS_TO_DISPLAY,FRIENDS_FRAME_GUILD_HEIGHT)
    GuildPlayerStatusFrame:SetShown(not not players)
    GuildStatusFrame:SetShown(not players)
end
function api.FriendsFrame_ShowSubFrame(name)
    for _,value in pairs(FRIENDSFRAME_SUBFRAMES) do
        if value==name then _G[value]:Show()
        elseif value~="RaidFrame" or RaidFrame:GetParent()==FriendsFrame then _G[value]:Hide() end
    end
end
function api.FriendsFrame_Update()
    local tab=PanelTemplates_GetSelectedTab(FriendsFrame) or FRIEND_TAB_FRIENDS
    FriendsTabHeader:SetShown(tab==FRIEND_TAB_FRIENDS)
    if tab==FRIEND_TAB_FRIENDS then
        local header=PanelTemplates_GetSelectedTab(FriendsTabHeader) or FRIEND_HEADER_TAB_FRIENDS
        ButtonFrameTemplate_ShowButtonBar(FriendsFrame)
        FriendsFrameInset:SetPoint("TOPLEFT",4,-83)
        if header==FRIEND_HEADER_TAB_FRIENDS then
            C_FriendList.ShowFriends()
            FriendsFrameTitleText:SetText(FRIENDS_LIST)
            FriendsFrame_ShowSubFrame("FriendsListFrame")
        elseif header==FRIEND_HEADER_TAB_QUICK_JOIN then
            FriendsFrameTitleText:SetText(QUICK_JOIN)
            FriendsFrame_ShowSubFrame("QuickJoinFrame")
        elseif header==FRIEND_HEADER_TAB_IGNORE then
            FriendsFrameIgnorePlayerButton:SetWidth(131)
            FriendsFrameUnsquelchButton:SetWidth(134)
            FriendsFrameTitleText:SetText(IGNORE_LIST)
            FriendsFrame_ShowSubFrame("IgnoreListFrame")
            IgnoreList_Update()
        end
    elseif tab==FRIEND_TAB_WHO then
        ButtonFrameTemplate_ShowButtonBar(FriendsFrame)
        FriendsFrameInset:SetPoint("TOPLEFT",4,-80)
        FriendsFrameTitleText:SetText(WHO_LIST)
        FriendsFrame_ShowSubFrame("WhoFrame")
        WhoList_Update()
    elseif tab==FRIEND_TAB_GUILD then
        FriendsFrameInset:SetPoint("TOPLEFT",4,-80)
        local name=GetGuildInfo("player")
        if name then FriendsFrameTitleText:SetText(name) end
        FriendsFrame_ShowSubFrame("GuildFrame")
        GuildStatus_Update()
        GuildFrame.hasForcedNameChange=GetGuildRenameRequired()
        GuildFrame_CheckName()
    elseif tab==FRIEND_TAB_RAID then
        ButtonFrameTemplate_ShowButtonBar(FriendsFrame)
        FriendsFrameInset:SetPoint("TOPLEFT",4,-60)
        FriendsFrameTitleText:SetText(RAID)
        ClaimRaidFrame(FriendsFrame)
        FriendsFrame_ShowSubFrame("RaidFrame")
    end
end
function api.FriendsFrame_OnShow()
    FriendsFrame_UpdateVisibleTabs()
    FriendsList_Update(true)
    FriendsFrame_Update()
    UpdateMicroButtons()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
    C_GuildInfo.GuildRoster()
    InGuildCheck()
    FriendsFrame_CheckDethroneStatus()
end
bind(nil,api)

-- Classic/FriendsFrame.xml. Resolve scripts at call time so late source
-- replacements are used by the existing stock buttons too.
local function rowClick(self,button) FriendsFrameGuildStatusButton_OnClick(self,button) end
local function wireRows()
    for i=1,GUILDMEMBERS_TO_DISPLAY do
        for _,prefix in ipairs({"GuildFrameButton","GuildFrameGuildStatusButton"}) do
            local b=_G[prefix..i]
            b:SetID(i)
            b:RegisterForClicks("LeftButtonUp","RightButtonUp")
            b:SetScript("OnClick",rowClick)
        end
    end
    GuildListScrollFrame:SetScript("OnVerticalScroll",function(self,value)
        FauxScrollFrame_OnVerticalScroll(self,value,FRIENDS_FRAME_GUILD_HEIGHT,GuildStatus_Update)
    end)
    GuildFrameGuildListToggleButton:SetScript("OnClick",function()
        GuildFrameGuildListToggleButton_OnClick()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        GameTooltip:SetText(FriendsFrame.playerStatusFrame and PLAYER_STATUS or GUILD_STATUS,1,1,1)
    end)
    for i,region in ipairs({GuildMemberNoteBackground,GuildMemberOfficerNoteBackground}) do
        Mixin(region,GuildFrameMemberNoteMixin)
        region.isPublicNote=i==1
        region:SetScript("OnMouseUp",region.OnMouseUp)
    end
    GuildFrameControlButton:SetScript("OnClick",function()
        if GuildControlPopupFrame:IsVisible() then GuildControlPopupFrame:Hide()
        else GuildFramePopup_Show(GuildControlPopupFrame) end
    end)
    GuildFrameControlButton:SetScript("OnUpdate",function() GuildFrameControlButton_OnUpdate() end)
    GuildMemberRemoveButton:SetScript("OnClick",function()
        StaticPopup_Show("REMOVE_GUILDMEMBER",nil,nil,{name=GuildFrame.selectedName})
    end)
    GuildMemberGroupInviteButton:SetScript("OnClick",function() InviteToGroup(GuildFrame.selectedName) end)
    GuildFramePromoteButton:SetScript("OnClick",function(self)
        C_GuildInfo.Promote(GuildFrame.selectedName)
        PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
        self:Disable()
    end)
    GuildFrameDemoteButton:SetScript("OnClick",function(self)
        C_GuildInfo.Demote(GuildFrame.selectedName)
        PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
        self:Disable()
    end)
    GuildFrameImpeachButton:SetScript("OnClick",function() StaticPopup_Show("GUILD_IMPEACH") end)
    GuildMOTDEditButton:SetScript("OnClick",function() StaticPopup_Show("SET_GUILDMOTD") end)
    GuildEventLogFrame:SetScript("OnShow",function() QueryGuildEventLog() end)
end
function st.setupGuildStatus(f)
    if not f.numTabs then PanelTemplates_SetNumTabs(f,FRIEND_TAB_COUNT) end
    f.selectedTab=f.selectedTab or FRIEND_TAB_FRIENDS
    f.playerStatusFrame=1
    f.guildStatus=0
    f.playersInBotRank=0
    GuildFrame.notesToggle=1
    GuildFrame.selectedGuildMember=0
    GuildFrame.hasForcedNameChange=GetGuildRenameRequired()
    GuildMemberDetailFrame:Hide()
    GuildInfoFrame:Hide()
    GuildEventLogFrame:Hide()
    GuildFrame:Hide()
    local wired=false
    GuildFrame:HookScript("OnShow",function()
        if not wired then wireRows() wired=true end
        C_GuildInfo.GuildRoster()
    end)
    f:HookScript("OnShow",function()
        -- FriendsFrame_OnLoad and FriendsFrame.xml. Refreshing an open pane also updates the Friends list.
        local scroll=FriendsFrameFriendsScrollFrame
        if not scroll.buttons then
            scroll.update=FriendsFrame_UpdateFriends
            scroll.dynamic=FriendsList_GetScrollFrameTopButton
            scroll.dividerPool=CreateFramePool("FRAME",f,"FriendsFrameFriendDividerTemplate")
            scroll.invitePool=CreateFramePool("FRAME",f,"FriendsFrameFriendInviteTemplate")
            scroll.PendingInvitesHeaderButton:SetParent(scroll.ScrollChild)
            FriendsFrameFriendsScrollFrameScrollBarTrack:Hide()
            FriendsFrameFriendsScrollFrameScrollBar.doNotHide=true
            scroll:SetSize(302,307)
            local row=CreateFrame("Button","FriendsFrameFriendsScrollFrameButton1",scroll.scrollChild,"FriendsFrameButtonTemplate")
            row:SetSize(298,34)
            row:SetPoint("TOPLEFT",scroll.scrollChild,"TOPLEFT")
            scroll.buttons={row}
            HybridScrollFrame_CreateButtons(scroll,"FriendsFrameButtonTemplate")
            for _,button in ipairs(scroll.buttons) do button:SetSize(298,34) end
        end
        if f.selectedTab==FRIEND_TAB_GUILD then FriendsFrame_Update() end
    end)
    f:HookScript("OnHide",function()
        if GuildFrame:IsShown() then
            GuildFrame:Hide()
            GuildFramePopup_HideAll()
        end
    end)
end
local friends=rawget(_G,"FriendsFrame")
if friends then st.setupGuildStatus(friends) end
