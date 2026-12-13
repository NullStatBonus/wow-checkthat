-- Blizzard_Communities/CommunitiesChatFrame.lua and CommunitiesStreams.lua.
local st,installed,era=...
if not rawget(_G,"CommunitiesChatMixin") then return end
local function empty() end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_communitychat.lua"
            installed[#installed+1]=path
            if fn==empty then
                st.clientHooks=st.clientHooks or {}
                st.clientHooks[path]=true
            end
        end
    end
end
local function parent(self) return self:GetParent() end
local function selected(self)
    local f=self:GetCommunitiesFrame()
    return f:GetSelectedClubId(),f:GetSelectedStreamId()
end
local function discord(stream)
    return not era and stream.streamType==Enum.ClubStreamType.Discord
end
local events={"CLUB_MESSAGE_ADDED","CLUB_MESSAGE_UPDATED","CLUB_MESSAGE_HISTORY_RECEIVED","CLUB_UPDATED"}
local maxLines,pageSize=5000,100
local chat={GetCommunitiesFrame=parent}
function chat:OnLoad()
    local log=self.MessageFrame
    log:SetMaxLines(maxLines)
    log:SetFont(DEFAULT_CHAT_FRAME:GetFont())
    self.pendingMemberInfo,self.broadcastSent,self.eventsSent={},{},{}
    log:SetOnScrollChangedCallback(function(frame,offset)
        local count=frame:GetNumMessages()
        if count<maxLines and count-offset<=30 then self:RequestMoreHistory() end
    end)
    ScrollUtil.InitScrollingMessageFrameWithScrollBar(log,self.ScrollBar)
end
function chat:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    self:GetCommunitiesFrame():RegisterCallback(CommunitiesFrameMixin.Event.StreamSelected,self.OnStreamSelected,self)
    self:UpdateChatColor()
    self:DisplayChat()
end
function chat:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,events)
    self:GetCommunitiesFrame():UnregisterCallback(CommunitiesFrameMixin.Event.StreamSelected,self)
end
function chat:OnStreamSelected() self:DisplayChat() end
function chat:OnEvent(event,id,sid,key)
    if event=="CLUB_MESSAGE_ADDED" or event=="CLUB_MESSAGE_HISTORY_RECEIVED" then
        local club,stream=selected(self)
        if id==club and sid==stream then
            if event=="CLUB_MESSAGE_ADDED" then self:AddMessage(id,sid,C_Club.GetMessageInfo(id,sid,key))
            elseif self.MessageFrame:GetNumMessages()>0 then self:BackfillMessages(pageSize)
            else self:DisplayChat() end
        end
        if event=="CLUB_MESSAGE_HISTORY_RECEIVED" then self.requestedMoreHistory=false end
    elseif event=="CLUB_MESSAGE_UPDATED" then
        self:RefreshMessages(function(_,_,_,_,club,stream,msg)
            return club==id and stream==sid and msg.epoch==key.epoch and msg.position==key.position
        end)
    elseif event=="CLUB_MEMBER_UPDATED" then
        local pending=self.pendingMemberInfo[id]
        if not pending or not tContains(pending,sid) then return end
        self:RefreshMessages(function(_,_,_,_,club,_,_,member) return club==id and member==sid end)
        tDeleteItem(pending,sid)
        if #pending==0 then self.pendingMemberInfo[id]=nil end
        if not next(self.pendingMemberInfo) then self:UnregisterEvent("CLUB_MEMBER_UPDATED") end
    elseif event=="CLUB_UPDATED" and id==self:GetCommunitiesFrame():GetSelectedClubId() then
        self:AddBroadcastMessage(id)
    end
end
function chat:SendMessage(text)
    local id,sid=selected(self)
    if id and sid and C_Club.IsSubscribedToStream(id,sid) then
        local stream=C_Club.GetStreamInfo(id,sid)
        if not stream then return end
        if (stream.streamType==Enum.ClubStreamType.Guild or discord(stream)) and not C_GuildInfo.CanSpeakInGuildChat() then
            self.MessageFrame:AddMessage(ERR_GUILD_PERMISSIONS,YELLOW_FONT_COLOR:GetRGB())
            ChatFrameUtil.DisplaySystemMessageInPrimary(ERR_GUILD_PERMISSIONS)
            return
        end
        C_Club.SendMessage(id,sid,text)
    elseif id and C_Club.IsAccountMuted(id) then UIErrorsFrame:AddExternalErrorMessage(ERR_PARENTAL_CONTROLS_CHAT_MUTED) end
end
local function lastRange(id,sid)
    local ranges=C_Club.GetMessageRanges(id,sid)
    if ranges and #ranges>0 then return ranges[#ranges] end
end
function chat:GetMessagesToDisplay()
    local id,sid=selected(self)
    if not id or not sid then return nil end
    local range=lastRange(id,sid)
    if not range or range.newestMessageId.epoch<range.oldestMessageId.epoch then return nil end
    return C_Club.GetMessagesBefore(id,sid,range.newestMessageId,pageSize)
end
function chat:HasAllMessages(id,sid)
    return self.messageRangeOldest and C_Club.IsBeginningOfStream(id,sid,self.messageRangeOldest)
end
function chat:RequestInitialMessages(id,sid)
    local range=lastRange(id,sid)
    local first,last=range and range.oldestMessageId,range and range.newestMessageId
    if not range or last.epoch<first.epoch or last.epoch==first.epoch and last.position<first.position then
        C_Club.RequestMoreMessagesBefore(id,sid,nil)
        self.requestedMoreHistory=true
    else self.requestedMoreHistory=false end
end
function chat:RequestMoreHistory()
    local id,sid=selected(self)
    if not id or not sid or self.requestedMoreHistory or self:HasAllMessages(id,sid) then return end
    if C_Club.RequestMoreMessagesBefore(id,sid,self.messageRangeOldest,pageSize) then self:BackfillMessages(pageSize)
    else self.requestedMoreHistory=true end
end
function chat:BackfillMessages(limit)
    local id,sid=selected(self)
    if not id or not sid or not self.messageRangeOldest then return end
    local rows=C_Club.GetMessagesBefore(id,sid,self.messageRangeOldest,limit)
    if #rows==0 then return end
    -- Both clients compare the last position with itself in MessageIsEqual.
    local last=#rows
    if rows[last].messageId.epoch==self.messageRangeOldest.epoch then last=last-1 end
    for i=last,1,-1 do self:AddMessage(id,sid,rows[i],true) end
    self.messageRangeOldest=rows[1].messageId
end
function chat:DisplayChat()
    self.MessageFrame:Clear()
    local rows=self:GetMessagesToDisplay()
    if not rows or #rows==0 then return end
    local id,sid=selected(self)
    if not id or not sid then return end
    local marker=C_Club.GetStreamViewMarker(id,sid)
    for _,m in ipairs(rows) do
        if marker and m.messageId.epoch>marker then self:AddUnreadNotification() marker=nil end
        self:AddMessage(id,sid,m)
    end
    self.messageRangeOldest=rows[1].messageId
    self:AddBroadcastMessage(id)
    self:AddUpcomingEventMessages(id)
    self:AddOngoingEventMessages(id)
    C_Club.AdvanceStreamViewMarker(id,sid)
end
function chat:UpdateChatColor()
    local r,g,b=self:GetChatColor()
    if r then self.MessageFrame:AdjustMessageColors(function() return true,r,g,b end) end
end
function chat:GetChatColor()
    local f=self:GetCommunitiesFrame()
    local id=f:GetSelectedClubId()
    if not id or not C_Club.GetClubInfo(id) then return nil end
    local sid=f:GetSelectedStreamId()
    if not sid then return nil end
    return ChatFrameUtil.GetCommunitiesChannelColor(id,sid)
end
function chat:FormatMessage(id,sid,m)
    local author,key=m.author,m.messageId
    local name=author.name or " "
    local display=author.timerunningSeasonID and TimerunningUtil.AddSmallIcon(name) or name
    local fromDiscord=not era and author.discordInfo and author.discordInfo.fromDiscord
    local link
    if author.clubType==Enum.ClubType.BattleNet then
        link=GetBNPlayerCommunityLink(name,display,author.bnetAccountId,id,sid,key.epoch,key.position)
    elseif fromDiscord then
        local user=ChatFrameUtil.GetNameForDiscordMessage(author.discordInfo)
        link=GetDiscordUserCommunityLink(user,author.bnetAccountId,author.discordInfo.userID,id,sid,key.epoch,key.position)
    elseif author.clubType==Enum.ClubType.Character or author.clubType==Enum.ClubType.Guild then
        local class=author.classID and C_CreatureInfo.GetClassInfo(author.classID)
        if class then display=WrapTextInColorCode(display,RAID_CLASS_COLORS[class.classFile].colorStr) end
        link=GetPlayerCommunityLink(name,display,id,sid,key.epoch,key.position)
    end
    local text=m.content
    if m.destroyed then
        local by=m.destroyer and m.destroyer.name
        text=GRAY_FONT_COLOR:WrapTextInColorCode(by and COMMUNITIES_CHAT_MESSAGE_DESTROYED_BY:format(by) or COMMUNITIES_CHAT_MESSAGE_DESTROYED)
    elseif m.edited then
        text=COMMUNITIES_CHAT_MESSAGE_EDITED_FMT:format(text,GRAY_FONT_COLOR:WrapTextInColorCode(COMMUNITIES_CHAT_MESSAGE_EDITED))
    end
    if fromDiscord and not m.destroyed then text=ChatFrameUtil.FormatDiscordMessage(author.discordInfo,text) end
    local fmt=ChatFrameUtil.GetTimestampFormat()
    local out=COMMUNITIES_CHAT_MESSAGE_FORMAT:format(link or name,text)
    if fmt then out=(era and BetterDate or TimeUtil.BetterDate)(fmt,key.epoch/1000000)..out end
    if fromDiscord then out=CreateAtlasMarkup("UI-ChatIcon-Discord").." "..out end
    return out
end
function chat:AddDateNotification(date,backfill)
    local today=C_DateAndTime.GetCurrentCalendarTime()
    local yesterday=C_DateAndTime.AdjustTimeByDays(today,-1)
    local label
    if CalendarUtil.AreDatesEqual(today,date) then label=COMMUNITIES_CHAT_FRAME_TODAY_NOTIFICATION
    elseif CalendarUtil.AreDatesEqual(yesterday,date) then label=COMMUNITIES_CHAT_FRAME_YESTERDAY_NOTIFICATION
    else label=CalendarUtil.FormatCalendarTimeWeekday(date) end
    self:AddNotification(label,"communities-chat-date-line",.4,.4,.4,backfill)
end
function chat:AddUnreadNotification(backfill)
    local r,g,b=ORANGE_FONT_COLOR:GetRGB()
    self:AddNotification(COMMUNITIES_CHAT_FRAME_UNREAD_MESSAGES_NOTIFICATION,"communities-chat-date-line-orange",r,g,b,backfill)
end
function chat:AddNotification(text,atlas,r,g,b,backfill)
    local divider=CreateAtlasMarkup(atlas,165,8,0,3)
    local log=self.MessageFrame
    if backfill then
        log:BackFillMessage(divider,1,1,1)
        log:BackFillMessage(text,r,g,b)
        log:BackFillMessage(" ")
        log:BackFillMessage(" ")
    else
        log:AddMessage(" ")
        log:AddMessage(" ")
        log:AddMessage(text,r,g,b)
        log:AddMessage(divider,1,1,1)
    end
end
function chat:AddBroadcastMessage(id)
    local club=C_Club.GetClubInfo(id)
    if not club or club.broadcast=="" or self.broadcastSent[id]==club.broadcast then return end
    self.MessageFrame:AddMessage(" ")
    self.MessageFrame:AddMessage(COMMUNITIES_MESSAGE_OF_THE_DAY_FORMAT:format(club.broadcast),YELLOW_FONT_COLOR:GetRGB())
    self.broadcastSent[id]=club.broadcast
end
local function postEvents(self,id,first,last,format)
    self.eventsSent[id]=self.eventsSent[id] or {}
    local sent=self.eventsSent[id]
    for _,event in ipairs(C_Calendar.GetClubCalendarEvents(id,first,last)) do
        local text=format(event)
        if sent[event.eventID]~=text then
            self.MessageFrame:AddMessage(text)
            sent[event.eventID]=text
        end
    end
end
function chat:AddUpcomingEventMessages(id)
    local now=C_DateAndTime.GetCurrentCalendarTime()
    now.minute=now.minute+1
    postEvents(self,id,now,C_DateAndTime.AdjustTimeByDays(now,4),CalendarUtil.GetEventBroadcastText)
end
function chat:AddOngoingEventMessages(id)
    local now=C_DateAndTime.GetCurrentCalendarTime()
    postEvents(self,id,C_DateAndTime.AdjustTimeByMinutes(now,-30),now,CalendarUtil.GetOngoingEventBroadcastText)
end
function chat:AddMessage(id,sid,m,backfill)
    local r,g,b=self:GetChatColor()
    if not r then r,g,b=DEFAULT_CHAT_CHANNEL_COLOR:GetRGB() end
    if not m.author.name then self:RegisterForMemberUpdate(id,m.author.memberId) end
    local log=self.MessageFrame
    local date=C_DateAndTime.GetCalendarTimeFromEpoch(m.messageId.epoch)
    local key=select(7,log:GetMessageInfo(backfill and 1 or log:GetNumMessages()))
    local previous=key and C_DateAndTime.GetCalendarTimeFromEpoch(key.epoch)
    if previous and (date.monthDay~=previous.monthDay or date.month~=previous.month) then
        self:AddDateNotification(backfill and previous or date,backfill)
    end
    local add=backfill and log.BackFillMessage or log.AddMessage
    add(log,self:FormatMessage(id,sid,m),r,g,b,id,sid,m.messageId,m.author.memberId)
end
function chat:RegisterForMemberUpdate(id,member)
    local pending=self.pendingMemberInfo[id] or {}
    if tContains(pending,member) then return end
    if not self:IsEventRegistered("CLUB_MEMBER_UPDATED") then self:RegisterEvent("CLUB_MEMBER_UPDATED") end
    self.pendingMemberInfo[id]=pending
    pending[#pending+1]=member
end
function chat:RefreshMessages(predicate)
    self.MessageFrame:TransformMessages(predicate,function(_,r,g,b,id,sid,key,member,...)
        local m=C_Club.GetMessageInfo(id,sid,key)
        return self:FormatMessage(id,sid,m),r,g,b,id,sid,key,member,...
    end)
end
bind("CommunitiesChatMixin",chat)
bind(nil,{
    GetCommunitiesChatPermissionOptions=function()
        return {{text=COMMUNITIES_ALL_MEMBERS,value=false},{text=COMMUNITIES_CHAT_PERMISSIONS_LEADERS_AND_MODERATORS,value=true}}
    end,
    CommunitiesChatEditBox_OnFocusGained=function(self)
        EditBox_HighlightText(self)
        ChatFrameUtil.SetChatFocusOverride(self)
    end,
    CommunitiesChatEditBox_OnEnterPressed=function(self)
        local text=self:GetText()
        if text~="" then
            self:GetParent().Chat:SendMessage(text)
            self:SetText("")
        end
        self:ClearFocus()
    end,
    CommunitiesChatEditBox_OnHide=function(self)
        if ChatFrameUtil.GetChatFocusOverride()==self then ChatFrameUtil.ClearChatFocusOverride() end
    end,
    CommunitiesJumpToUnreadButton_OnClick=empty,
})

-- Stream chooser and settings.
local function streamName(id,stream)
    local sid=stream.streamId
    local name=stream.leadersAndModeratorsOnly and COMMUNITIES_STREAM_FORMAT_LEADERS_AND_MODERATORS_ONLY:format(stream.name) or stream.name
    local r,g,b=ChatFrameUtil.GetCommunitiesChannelColor(id,sid)
    name=CreateColor(r,g,b):WrapTextInColorCode(name)
    if discord(stream) then name=name.." "..CreateAtlasMarkup("UI-ChatIcon-Discord") end
    local channel=ChatFrameUtil.GetCommunitiesChannelLocalID(id,sid)
    if channel and channel~=0 then
        name=name.." "..GRAY_FONT_COLOR:WrapTextInColorCode(COMMUNITIES_STREAM0_CHAT_SHORTCUT_FORMAT:format(channel))
    end
    return name
end
local function menuIcon(button,add)
    local t=button:AttachTexture()
    t:SetSize(16,16)
    t:SetPoint("LEFT")
    if add then t:SetAtlas("communities-icon-addchannelplus")
    else t:SetTexture([[Interface\WorldMap\GEAR_64GREY]]) end
    button.fontString:SetPoint("LEFT",t,"RIGHT",3,0)
end
local dropdown={GetCommunitiesFrame=parent}
function dropdown:OnLoad()
    WowStyle1DropdownMixin.OnLoad(self)
    self:SetSelectionTranslator(function(selection) return selection.data.dropdownText end)
end
function dropdown:SetupMenu()
    DropdownButtonMixin.SetupMenu(self,function(_,root)
        root:SetTag("MENU_COMMUNITIES_STREAM")
        local f=self:GetCommunitiesFrame()
        local id=f:GetSelectedClubId()
        if not f:GetSelectedStreamForClub(id) then return end
        local streams=C_Club.GetStreams(id)
        CommunitiesUtil.SortStreams(streams)
        local filters=CommunitiesUtil.GetStreamNotificationSettingsLookup(id)
        local function checked(s) return f:GetSelectedStreamForClub(id).streamId==s.streamId end
        local function choose(s) f:SelectStream(id,s.streamId) end
        for _,stream in ipairs(streams) do
            local sid=stream.streamId
            local text=streamName(id,stream)
            stream.dropdownText=text
            if filters[sid]==Enum.ClubStreamNotificationFilter.All and CommunitiesUtil.DoesCommunityStreamHaveUnreadMessages(id,sid) then
                text=CreateCommunitiesIconNotificationMarkup(text)
            end
            local radio=root:CreateRadio(text,checked,choose,stream)
            radio:AddInitializer(function(button,_,menu)
                if f:GetPrivilegesForClub(id).canDestroyStream and stream.streamType==Enum.ClubStreamType.Other then
                    local gear=MenuTemplates.AttachAutoHideGearButton(button)
                    gear:SetPoint("RIGHT")
                    gear:SetScript("OnClick",function()
                        f:ShowEditStreamDialog(id,sid)
                        if not era then menu:Close() end
                    end)
                end
            end)
        end
        local club=C_Club.GetClubInfo(id)
        local limit=C_Club.GetClubLimits(club and club.clubType or Enum.ClubType.Character).maximumNumberOfStreams
        if f:GetPrivilegesForClub(id).canCreateStream and #streams<limit then
            local text=GREEN_FONT_COLOR:WrapTextInColorCode(COMMUNITIES_CREATE_CHANNEL)
            root:CreateButton(text,function() f:ShowCreateChannelDialog() end):AddInitializer(function(b) menuIcon(b,true) end)
        end
        root:CreateButton(COMMUNITIES_NOTIFICATION_SETTINGS,function() f:ShowNotificationSettingsDialog(id) end)
            :AddInitializer(function(b) menuIcon(b,false) end)
    end)
end
function dropdown:UpdateUnreadNotification()
    local f=self:GetCommunitiesFrame()
    local id=f:GetSelectedClubId()
    self.NotificationOverlay:SetShown(id and CommunitiesUtil.DoesCommunityHaveOtherUnreadMessages(id,f:GetSelectedStreamId()) or false)
end
bind("CommunitiesStreamDropdownMixin",dropdown)
local function dialogShown(self) self:GetCommunitiesFrame():RegisterDialogShown(self) end
local edit={GetCommunitiesFrame=parent,OnShow=dialogShown}
function edit:OnLoad()
    self.Description.EditBox:SetScript("OnTabPressed",function() self.NameEdit:SetFocus() end)
    self.Cancel:SetScript("OnClick",function()
        self:Hide()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end)
    self.NameEdit:SetScript("OnTextChanged",function() self:UpdateAcceptButton() end)
end
function edit:SmartNavigationCloseHandler() self.Cancel:Click() return true end
function edit:ValidateText(id)
    local name=self.NameEdit:GetText()
    local club=C_Club.GetClubInfo(id)
    local kind=club and club.clubType or Enum.ClubType.Character
    -- Both clients pass the stream name to the subject validator too.
    local function validate(field) return C_Club.GetCommunityNameResultText(C_Club.ValidateText(kind,name,field)) end
    local invalidName,invalidSubject=validate(Enum.ClubFieldType.ClubStreamName),validate(Enum.ClubFieldType.ClubStreamSubject)
    if invalidName or invalidSubject then
        UIErrorsFrame:AddExternalErrorMessage(invalidName or invalidSubject)
        return false
    end
    return true
end
local function openDialog(d,id,stream)
    local offset=stream and 111 or 56
    d:SetWidth(stream and 400 or 350)
    d.Description.EditBox:SetWidth(stream and 333 or 283)
    d.Delete:SetShown(stream~=nil)
    d.Accept:SetPoint("BOTTOM",-offset,20)
    d.Cancel:SetPoint("BOTTOM",offset,20)
    d.TitleLabel:SetText(stream and COMMUNITIES_EDIT_CHANNEL or COMMUNITIES_CREATE_CHANNEL)
    d.NameEdit:SetText(stream and stream.name or "")
    d.Description.EditBox:SetText(stream and stream.subject or "")
    if stream then
        d.TypeCheckbox:SetChecked(stream.leadersAndModeratorsOnly)
        d.Delete:SetScript("OnClick",function(button)
            StaticPopup_Show("CONFIRM_DESTROY_COMMUNITY_STREAM",nil,nil,{clubId=id,streamId=stream.streamId})
            button:GetParent():Hide()
        end)
    end
    d.Accept:SetScript("OnClick",function(button)
        local dialog=button:GetParent()
        local restricted=dialog.TypeCheckbox:GetChecked()
        if dialog:ValidateText(id) then
            local name,subject=dialog.NameEdit:GetText(),dialog.Description.EditBox:GetText()
            if stream then C_Club.EditStream(id,stream.streamId,name,subject,restricted)
            else C_Club.CreateStream(id,name,subject,restricted) end
            dialog:Hide()
        end
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end)
    d:Show()
    if not stream then d.NameEdit:SetFocus() end
end
function edit:ShowEditDialog(id,stream) openDialog(self,id,stream) end
function edit:ShowCreateDialog(id) openDialog(self,id) end
function edit:UpdateAcceptButton() self.Accept:SetEnabled(self.NameEdit:GetText()~="") end
bind("CommunitiesEditStreamDialogMixin",edit)

local settings={GetCommunitiesFrame=parent,OnShow=dialogShown}
function settings:OnLoad()
    self.buttonPool=CreateFramePool("BUTTON",self.ScrollFrame.Child,"CommunitiesNotificationSettingsStreamEntryTemplate")
    self.CommunitiesListDropdown:SetWidth(160)
end
function settings:SmartNavigationCloseHandler() self.Selector.CancelButton:Click() return true end
function settings:GetSelectedClubId() return self.clubId end
function settings:SelectClub(id)
    self.clubId=id
    local club=C_Club.GetClubInfo(id)
    local quick=club and club.clubType~=Enum.ClubType.BattleNet
    local child=self.ScrollFrame.Child
    child.QuickJoinButton:SetShown(quick)
    child.SettingsLabel:SetPoint("TOP",0,quick and -79 or -19)
    self.CommunitiesListDropdown:OnClubSelected()
    self:Refresh()
end
function settings:Refresh()
    self.buttonPool:ReleaseAll()
    local id=self:GetSelectedClubId()
    if not id then return end
    local club=C_Club.GetClubInfo(id)
    local child=self.ScrollFrame.Child
    child.QuickJoinButton:SetChecked(club and club.socialQueueingEnabled)
    local filters={}
    for _,data in ipairs(C_Club.GetClubStreamNotificationSettings(id)) do filters[data.streamId]=data.filter end
    local streams=C_Club.GetStreams(id)
    CommunitiesUtil.SortStreams(streams)
    local previous,height=child.Separator,105
    for _,stream in ipairs(streams) do
        local b=self.buttonPool:Acquire()
        b:SetStream(id,stream.streamId)
        b.StreamName:SetText(stream.name)
        b:SetPoint("TOPLEFT",previous,"BOTTOMLEFT")
        b:SetFilter(filters[stream.streamId])
        b:Show()
        previous,height=b,height+b:GetHeight()
    end
    child:SetHeight(height)
end
function settings:SaveSettings()
    local id=self:GetSelectedClubId()
    if not id then return end
    C_Club.SetSocialQueueingEnabled(id,self.ScrollFrame.Child.QuickJoinButton:GetChecked())
    local filters={}
    for b in self.buttonPool:EnumerateActive() do filters[#filters+1]={streamId=b:GetStreamId(),filter=b:GetFilter()} end
    C_Club.SetClubStreamNotificationSettings(id,filters)
end
function settings:SetAll(filter)
    for b in self.buttonPool:EnumerateActive() do b:SetFilter(filter) end
end
function settings:Cancel() self:Hide() end
bind("CommunitiesNotificationSettingsDialogMixin",settings)
bind(nil,{
    CommunitiesMassNotificationsSettingsButton_OnClick=function(self)
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        self:GetParent():GetParent():GetParent():SetAll(self.filter)
    end,
    CommunitiesNotificationSettingsDialogOkayButton_OnClick=function()
        CommunitiesFrame.NotificationSettingsDialog:SaveSettings()
        CommunitiesFrame.NotificationSettingsDialog:Hide()
    end,
    CommunitiesNotificationSettingsDialogCancelButton_OnClick=function() CommunitiesFrame.NotificationSettingsDialog:Cancel() end,
})

local add={GetCommunitiesFrame=parent}
function add:SetClubId(id) self.clubId=id end
function add:GetClubId() return self.clubId end
function add:SetStreamId(id) self.streamId=id end
function add:GetStreamId() return self.streamId end
function add:OnShow()
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_COMMUNITIES_ADD_TO_CHAT")
        local f=self:GetParent()
        local id,sid=f:GetSelectedClubId(),f:GetSelectedStreamId()
        local stream=C_Club.GetStreamInfo(id,sid)
        local channel=ChatFrameUtil.GetCommunitiesChannelName(id,sid)
        if not stream then return end
        local group
        if stream.streamType==Enum.ClubStreamType.Guild then group="GUILD"
        elseif stream.streamType==Enum.ClubStreamType.Officer then group="OFFICER"
        elseif discord(stream) then group="GUILD_DISCORD" end
        root:CreateTitle(COMMUNITIES_ADD_TO_CHAT_DROP_DOWN_TITLE)
        FCF_IterateActiveChatWindows(function(window,index)
            if FCF_IsChatWindowIndexReserved(index) and index~=1 then return end
            local tab=_G["ChatFrame"..index.."Tab"]
            local function checked()
                if group then return window:ContainsMessageGroup(group) end
                return window:ContainsChannel(channel)
            end
            local function toggle(i)
                if group then
                    if checked() then window:RemoveMessageGroup(group) else window:AddMessageGroup(group) end
                elseif checked() then ChatFrameUtil.RemoveCommunitiesChannel(window,id,sid)
                else ChatFrameUtil.AddNewCommunitiesChannel(i,id,sid) end
                tab:Click()
            end
            root:CreateCheckbox(tab.Text:GetText(),checked,toggle,index)
        end)
        if FCF_CanOpenNewWindow() then
            root:CreateButton(COMMUNITIES_ADD_TO_CHAT_DROP_DOWN_NEW_CHAT_WINDOW,function()
                if group then
                    local window=FCF_OpenNewWindow(stream.name,true)
                    window:AddMessageGroup(group)
                else
                    local club=C_Club.GetClubInfo(id)
                    if not club then return end
                    local name=ChatFrameUtil.TruncateToMaxLength(club.name,ChatFrameConstants.TruncatedCommunityNameLength)
                    local suffix=ChatFrameUtil.TruncateToMaxLength(stream.name,50)
                    local _,index=FCF_OpenNewWindow(COMMUNITIES_NAME_AND_STREAM_NAME:format(name,suffix),true)
                    ChatFrameUtil.AddNewCommunitiesChannel(index,id,sid,true)
                end
            end)
        end
        root:CreateDivider()
        root:CreateButton(COMMUNITIES_ADD_TO_CHAT_DROP_DOWN_CHAT_SETTINGS,function()
            CURRENT_CHAT_FRAME_ID=SELECTED_CHAT_FRAME:GetID()
            ShowUIPanel(ChatConfigFrame)
            if not group then ChatConfigCategory_OnClick(ChatConfigCategoryFrameButton3) end
        end)
    end)
end
bind("CommunitiesAddToChatMixin",add)

-- Blizzard_UIPanels_Game/Mainline/ItemRef.lua. Only Forever exposes these links.
local function linkId(value) return type(value)=="number" and ("%.f"):format(value) or value end
bind(nil,{
    GetDiscordUserCommunityLink=function(text,account,user,id,sid,epoch,position)
        return LinkUtil.FormatLink(LinkTypes.DiscordUserCommunity,text,account,user,linkId(id),linkId(sid),
            ("%.f"):format(epoch),("%.f"):format(position))
    end,
    GetCalendarEventLink=function(offset,day,index)
        local event=C_Calendar.GetDayEvent(offset,day,index)
        if event then return LinkUtil.FormatLink(LinkTypes.CalendarEvent,event.title,offset,day,index) end
        return nil
    end,
})

-- Blizzard_FrameXMLBase/Shared/Constants.lua. The census keeps the names but
-- omits the ColorMixin references used by Blizzard_FrameXMLUtil/CalendarUtil.lua.
local statuses=CALENDAR_INVITESTATUS_INFO
if statuses then
    for key,color in pairs({UNKNOWN=NORMAL_FONT_COLOR,Confirmed=GREEN_FONT_COLOR,Available=GREEN_FONT_COLOR,
        Declined=RED_FONT_COLOR,Out=RED_FONT_COLOR,Standby=ORANGE_FONT_COLOR,Invited=NORMAL_FONT_COLOR,
        Signedup=GREEN_FONT_COLOR,NotSignedup=GRAY_FONT_COLOR,Tentative=ORANGE_FONT_COLOR}) do
        local info=statuses[Enum.CalendarStatus[key] or key]
        if info and not info.color then info.color=color end
    end
end
local function broadcast(event,ongoing)
    local date=event.startTime
    local time=GameTime_GetFormattedTime(date.hour,date.minute,true)
    local status=CalendarUtil.GetCalendarInviteStatusInfo(event.inviteStatus)
    local loc=C_Calendar.GetEventIndexInfo(event.eventID,nil,event.monthDay)
    local link=GetCalendarEventLink(loc.offsetMonths,loc.monthDay,loc.eventIndex)
    local title=LINK_FONT_COLOR:WrapTextInColorCode(COMMUNITIES_CALENDAR_CHAT_EVENT_TITLE_FORMAT:format(link))
    local invitation=status.color:WrapTextInColorCode(status.name)
    local prefix=COMMUNITIES_CALENDAR_ONGOING_EVENT_PREFIX
    if not ongoing then
        local now=C_DateAndTime.GetCurrentCalendarTime()
        local day=now.weekday==date.weekday and COMMUNITIES_CALENDAR_TODAY or CALENDAR_WEEKDAY_NAMES[date.weekday]
        prefix=COMMUNITIES_CALENDAR_EVENT_FORMAT:format(day,time)
    end
    return COMMUNITIES_CALENDAR_CHAT_EVENT_BROADCAST_FORMAT:format(YELLOW_FONT_COLOR:WrapTextInColorCode(prefix),title,invitation)
end
bind("CalendarUtil",{
    GetCalendarInviteStatusInfo=function(status) return CALENDAR_INVITESTATUS_INFO[status] or CALENDAR_INVITESTATUS_INFO.UNKNOWN end,
    GetEventBroadcastText=function(event) return broadcast(event,false) end,
    GetOngoingEventBroadcastText=function(event) return broadcast(event,true) end,
    FormatCalendarTimeWeekday=function(date)
        return FULLDATE_NO_YEAR:format(CALENDAR_WEEKDAY_NAMES[date.weekday],CALENDAR_FULLDATE_MONTH_NAMES[date.month],date.monthDay)
    end,
    AreDatesEqual=function(a,b) return a.month==b.month and a.monthDay==b.monthDay and a.year==b.year end,
})
