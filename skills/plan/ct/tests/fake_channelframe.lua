-- Blizzard_Channels/{ChannelFrame,ChannelList,ChannelButton,ChannelRoster}.lua.
-- Classic uses a hybrid roster, Mainline uses a ScrollBox.
local st,installed,era=...
if not rawget(_G,"ChannelFrameMixin") then return end
local function bind(name,methods)
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and _G[name][key]==st.generated[path] then
            _G[name][key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_channelframe.lua"
            installed[#installed+1]=path
        end
    end
end
local voice=C_VoiceChat
local kind=Enum.ChatChannelType
local frame,list,roster={},{},{}
local button,text,community,spoken={},{},{},{}
function button:OnLoad() ChannelButtonBaseMixin.OnLoad(self) end
function button:HandleRightClick() self:GetChannelList():ShowDropdown(self) end
function button:OnClick(mouse)
    ChannelButtonBaseMixin.OnClick(self,mouse)
    self:GetChannelList():SetSelectedChannel(self)
    if mouse=="RightButton" then
        if era then self:GetChannelList():ShowDropdown(self) else self:HandleRightClick() end
    end
end
local function speakerClick()
    SetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_CHAT_CHANNELS,true)
    ChannelFrame:HideTutorial()
end
function button:Update()
    ChannelButtonBaseMixin.Update(self)
    local id,hasText=self:GetChannelList():GetSelectedChannelIDAndSupportsText()
    self:SetIsSelectedChannel(self:GetChannelID()==id and self:ChannelSupportsText()==hasText)
    self.NormalTexture:SetAlpha(1)
    local hasVoice=self:ChannelSupportsVoice()
    self.Text:ClearAllPoints()
    self.Text:SetPoint("LEFT",self,"LEFT",6,0)
    if hasVoice then self.Text:SetPoint("RIGHT",self.Speaker,"LEFT",-2,0)
    else self.Text:SetPoint("RIGHT",self,"RIGHT",-6,0) end
    local name=self:GetChannelName()
    local active=hasVoice and not self:IsRemoved()
    if self:ChannelSupportsText() then
        active=self:IsActive()
        name=("%s %s %s"):format(self:GetChannelNumberText(),name,self:GetMemberCountText())
        self:SetEnabled(active or hasVoice)
    else self:SetEnabled(active) end
    self.Text:SetText((active and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR):WrapTextInColorCode(name))
    self.Speaker:SetOnClickCallback(speakerClick)
end
function button:Setup(id,name,header,number,count,active,category,channelType)
    self:SetChannelNumber(number)
    self:SetActive(active)
    self:SetChannelType(channelType)
    self:SetRemoved(false)
    self:SetChannelID(id)
    ChannelButtonBaseMixin.Setup(self,id,name,header,number,count,active,category)
end
function text:ChannelSupportsText() return true end
function text:ChannelSupportsVoice() return C_ChatInfo.IsPartyChannelType(self:GetChannelType()) end
function spoken:Setup(id,category)
    local channel=voice.GetChannel(id)
    self:SetVoiceActive(channel.isActive)
    ChannelButtonMixin.Setup(self,id,ChannelFrame_GetIdealChannelName(channel),false,nil,#channel.members,
        channel.isActive,category,channel.channelType)
end
function spoken:ChannelSupportsVoice() return true end
function spoken:IsUserCreatedChannel() return self:GetChannelType()==kind.Custom end
function community:OnClick(mouse)
    self:GetChannelList():GetChannelFrame():SetFocusedClub(self.clubId)
    ChannelButtonMixin.OnClick(self,mouse)
end
function community:SetCommunityInfo(id,stream)
    self.clubId,self.streamId,self.streamInfo=id,stream.streamId,stream
    self.Speaker:SetCommunityInfo(id,stream)
    self:SetVoiceChannel(voice.GetChannelForCommunityStream(id,stream.streamId))
end
function community:Setup(id,club,stream)
    self:SetCommunityInfo(club,stream)
    ChannelButtonMixin.Setup(self,id,stream.name,false,nil,0,true,club,kind.Communities)
end
community.ChannelSupportsVoice=spoken.ChannelSupportsVoice
bind("ChannelButtonMixin",button)
bind("ChannelButtonVoiceMixin",CreateFromMixins(button,spoken))
bind("ChannelButtonTextMixin",CreateFromMixins(button,text))
bind("ChannelButtonCommunityMixin",CreateFromMixins(button,community))

function list:Update()
    local old=self:GetSelectedChannelButton()
    local selected=old and old:GetChannelID()
    local focused=not era and SmartNavigation and SmartNavigation:GetCurrentButton()
    local target=focused and focused.GetChannelID and focused:GetChannelID()
    self:SetSelectedChannel(nil)
    for _,pool in ipairs({self.textChannelButtonPool,self.voiceChannelButtonPool,self.communityChannelButtonPool,self.headerButtonPool}) do
        pool:ReleaseAll()
    end
    self:ResetChannelButtonAnchors()
    local total,groups=GetNumDisplayChannels(),GetNumGroupChannels()
    for i=1,groups do self:AddChatSystemButton(i) end
    local clubs=C_Club.GetSubscribedClubs()
    CommunitiesFrame.CommunitiesList:PredictFavorites(clubs)
    CommunitiesUtil.SortClubs(clubs)
    local index=total+1
    for _,club in ipairs(clubs) do
        local streams=C_Club.GetStreams(club.clubId)
        if #streams>0 then
            self:AddHeaderButton(index,club.name,true,nil,#streams,true,club.clubId)
            index=index+1
            for _,stream in ipairs(streams) do
                self:AddCommunityChannelButton(index,club.clubId,stream)
                index=index+1
            end
        end
    end
    for i=groups+1,total do self:AddChatSystemButton(i) end
    self:UpdateScrollBar()
    if selected then self:SelectChannelByID(selected) end
    if not self:GetSelectedChannelButton() then self:SetSelectedChannel(self:GetFirstAvailableChannelButton()) end
    if target then SmartNavigation:SelectButton(self:GetButtonForChannelID(target) or self:GetSelectedChannelButton(),true) end
    if not era then self:UpdateSmartNavJumps() end
end
function list:ShowDropdown(channel)
    if not channel then return end
    MenuUtil.CreateContextMenu(self,function(_,root)
        root:SetTag("MENU_CHANNEL_LIST")
        local name=channel:GetChannelName()
        local id=channel:ChannelSupportsVoice() and channel:GetVoiceChannelID()
        if channel:ChannelSupportsText() then
            local category=channel:GetCategory()
            local f=self:GetChannelFrame()
            if era and f:IsCategoryCustom(category) then
                if IsChannelOwner(name) then
                    root:CreateButton(CHAT_PASSWORD,function() StaticPopup_Show("CHANNEL_PASSWORD",name,nil,name) end)
                end
                if IsChannelModerator(name) or IsChannelOwner(name) then
                    root:CreateButton(PARTY_INVITE,function() StaticPopup_Show("CHANNEL_INVITE",name,nil,name) end)
                end
            end
            local global=era and f:IsCategoryGlobal(category) or not era and ChannelFrame_IsCategoryGlobal(category)
            if global and not channel:IsActive() then root:CreateButton(CHAT_JOIN,function() JoinPermanentChannel(name) end) end
            if era and not f:IsCategoryGroup(category) and channel:IsActive() or not era and channel:AllowedToLeave() then
                root:CreateButton(CHAT_LEAVE,function()
                    LeaveChannelByName(name)
                    if id then voice.LeaveChannel(id) end
                end)
            end
        end
        if id and channel:IsUserCreatedChannel() then root:CreateButton(CHAT_LEAVE,function() voice.LeaveChannel(id) end) end
    end)
end
bind("ChannelListMixin",list)

function roster:OnLoad()
    if era then self:InitializeScrollFrame() else self:InitializeScrollBox() end
end
local rosterEvents={"VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED","UNIT_CONNECTION"}
function roster:OnShow() FrameUtil.RegisterFrameForEvents(self,rosterEvents) end
function roster:OnHide() FrameUtil.UnregisterFrameForEvents(self,rosterEvents) end
function roster:OnEvent(event,...)
    if event==rosterEvents[1] then self:OnVoiceChannelMemberActiveStateChanged(...)
    elseif event=="UNIT_CONNECTION" then self:OnUnitConnection(...) end
end
function roster:Update()
    local previous=not era and self:GetGamepadSelectionData()
    local selected=self:GetChannelFrame():GetList():GetSelectedChannelButton()
    if selected then
        if selected:ChannelIsCommunity() then self:UpdateFromCommunityStream(selected)
        elseif selected:ChannelSupportsText() then self:UpdateFromTextChannelID(selected:GetChannelID())
        else self:UpdateFromVoiceChannelID(selected:GetVoiceChannelID()) end
    end
    if not era then self:UpdateSmartNavJumps(); self:RestorePreviousSelectionData(previous) end
end
function roster:UpdateFromOpaqueChannel(channel,info,update)
    self.opaqueChannel,self.updateChannelRosterEntryFn=channel,update
    local name,_,_,_,count,_,category=info(channel)
    self.count=count or 0
    self.ChannelCount:SetText(self:GetChannelCountText(self.count,category))
    self.ChannelName:SetText(self:GetChannelNameText(self.count,name))
    if era then self:UpdateRosterList()
    else self.ScrollBox:SetDataProvider(CreateIndexRangeDataProvider(self.count),ScrollBoxConstants.RetainScrollPosition) end
end
function roster:InitializeScrollBox()
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("ChannelRosterButtonTemplate",function(row,i)
        self.updateChannelRosterEntryFn(self.opaqueChannel,i,self.voiceChannelID,row)
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
end
function roster:InitializeScrollFrame()
    local scroll=self.ScrollFrame
    scroll.update=function() self:UpdateRosterList() end
    HybridScrollFrame_SetDoNotHideScrollBar(scroll,true)
    -- The census omits the 22px row height in Classic RosterButton.xml.
    if not scroll.buttons then
        local first=CreateFrame("Button",nil,scroll.scrollChild,"ChannelRosterButtonTemplate")
        first:SetSize(160,22)
        first:SetPoint("TOPLEFT",scroll.scrollChild)
        scroll.buttons={first}
    end
    HybridScrollFrame_CreateButtons(scroll,"ChannelRosterButtonTemplate",0,0)
    local rows=HybridScrollFrame_GetButtons(scroll)
    for i,row in ipairs(rows) do
        row:SetPoint("TOPRIGHT",rows[i-1] or scroll.scrollChild,i==1 and "TOPRIGHT" or "BOTTOMRIGHT")
    end
    self:UpdateRosterWidth()
end
function roster:UpdateRosterList()
    local scroll=self.ScrollFrame
    local count=self.count or 0
    local rows=HybridScrollFrame_GetButtons(scroll)
    if self.opaqueChannel then
        local offset=HybridScrollFrame_GetOffset(scroll)
        for i,row in ipairs(rows) do
            if i+offset<=count then self.updateChannelRosterEntryFn(self.opaqueChannel,i+offset,self.voiceChannelID,row)
            else row:Hide() end
        end
    end
    HybridScrollFrame_Update(scroll,rows[1] and count*rows[1]:GetHeight() or 0,scroll:GetHeight())
end
function roster:SetSpinnerShown(show)
    self.Spinner:SetShown(show)
    local scroll=era and self.ScrollFrame or self.ScrollBox
    scroll:SetShown(not show)
end
local function member(row,id,guid,name,owner,moderator)
    row:SetMemberID(id)
    row:SetMemberPlayerLocationFromGuid(guid)
    row:SetMemberName(name)
    row:SetMemberIsOwner(owner)
    row:SetMemberIsModerator(moderator)
    row:ClearVoiceInfo()
end
local function voiceState(row,channel,id,info)
    row:SetVoiceEnabled(true)
    row:SetVoiceChannelID(channel)
    row:SetVoiceMemberID(id)
    row:SetVoiceActive(info.isActive)
    row:SetVoiceMuted(info.isMutedForMe)
end
local function finish(row,channel,guid)
    local id=channel and guid and voice.GetMemberID(channel,guid)
    local info=id and voice.GetMemberInfo(id,channel)
    if info then voiceState(row,channel,id,info) end
    row:Update()
end
local function textEntry(channel,i,voiceID,row)
    local name,owner,moderator,guid=C_ChatInfo.GetChannelRosterInfo(channel,i)
    if not name then return end
    if not era and UnitTreatAsPlayerForDisplay(guid) then name=LFG_FOLLOWER_NAME_PREFIX:format(name) end
    member(row,i,guid,name,owner,moderator)
    row:SetIsConnected(C_PlayerInfo.IsConnected(row:GetMemberPlayerLocation()))
    finish(row,voiceID,guid)
end
function roster:UpdateFromTextChannelID(id)
    self:SetSpinnerShown(false)
    local channel=voice.GetChannelForChannelType(select(8,GetChannelDisplayInfo(id)))
    self.voiceChannelID=channel and channel.channelID
    self:UpdateFromOpaqueChannel(id,GetChannelDisplayInfo,textEntry)
end
local function voiceInfo(channel)
    if channel then return ChannelFrame_GetIdealChannelName(channel),false,false,channel.channelID,#channel.members,true,"CHANNEL_CATEGORY_CUSTOM" end
end
local function voiceEntry(channel,i,voiceID,row)
    local info=channel and channel.members[i]
    if not info then return end
    member(row,i,voice.GetMemberGUID(info.memberID,voiceID),info.name,false,false)
    voiceState(row,voiceID,info.memberID,info)
    row:SetIsConnected(C_PlayerInfo.IsConnected(row:GetMemberPlayerLocation()))
    row:Update()
end
function roster:UpdateFromVoiceChannelID(id)
    self:SetSpinnerShown(false)
    self.voiceChannelID=id
    self:UpdateFromOpaqueChannel(voice.GetChannel(id),voiceInfo,voiceEntry)
end
local function streamInfo(channel)
    return channel.name,false,false,0,#channel.members,true,"CHANNEL_CATEGORY_CUSTOM"
end
local function streamEntry(channel,i,voiceID,row)
    local info,role=channel.members[i],Enum.ClubRoleIdentifier
    member(row,info.memberId,info.guid,info.name,info.role==role.Owner or info.role==role.Leader,info.role==role.Moderator)
    row:SetIsConnected(info.presence~=Enum.ClubMemberPresence.Offline)
    finish(row,voiceID,info.guid)
end
function roster:UpdateFromCommunityStream(channel)
    local club,stream=channel.clubId,channel.streamId
    self:SetSpinnerShown(not C_Club.AreMembersReady(club))
    local linked=voice.GetChannelForCommunityStream(club,stream)
    self.voiceChannelID=linked and linked.channelID
    self:UpdateFromOpaqueChannel({clubId=club,streamId=stream,name=channel.streamInfo.name,
        members=CommunitiesUtil.GetAndSortMemberInfo(club,stream)},streamInfo,streamEntry)
end
bind("ChannelRosterMixin",roster)

local dynamic={"PARTY_LEADER_CHANGED","GROUP_ROSTER_UPDATE","CHANNEL_UI_UPDATE","CHANNEL_LEFT","CHAT_MSG_CHANNEL_NOTICE_USER"}
local events={
    CHANNEL_LEFT="OnChannelLeft",PARTY_LEADER_CHANGED="UpdatePartyChannelIfSelected",GROUP_ROSTER_UPDATE="UpdatePartyChannelIfSelected",
    CHANNEL_COUNT_UPDATE="OnCountUpdate",CHANNEL_ROSTER_UPDATE="UpdateChannelIfSelected",
    VOICE_CHAT_LOGIN="OnVoiceChatLogin",VOICE_CHAT_LOGOUT="OnVoiceChatLogout",VOICE_CHAT_CHANNEL_JOINED="OnVoiceChannelJoined",
    VOICE_CHAT_CHANNEL_ACTIVATED="OnVoiceChannelActivated",VOICE_CHAT_CHANNEL_DEACTIVATED="OnVoiceChannelDeactivated",
    VOICE_CHAT_CHANNEL_REMOVED="OnVoiceChannelRemoved",VOICE_CHAT_CHANNEL_DISPLAY_NAME_CHANGED="OnVoiceChannelDisplayNameChanged",
    VOICE_CHAT_CONNECTION_SUCCESS="OnVoiceChatConnectionSuccess",VOICE_CHAT_ERROR="OnVoiceChatError",
    GROUP_FORMED="OnGroupFormed",GROUP_LEFT="OnGroupLeft",CLUB_ADDED="OnClubAdded",CLUB_REMOVED="OnClubRemoved",
    CLUB_STREAMS_LOADED="OnClubStreamsLoaded",CLUB_STREAM_ADDED="OnClubStreamAdded",CLUB_STREAM_REMOVED="OnClubStreamRemoved",
    CLUB_MEMBER_UPDATED="UpdateCommunityChannelIfSelected",CLUB_MEMBERS_UPDATED="UpdateCommunityChannelIfSelected",
    CLUB_MEMBER_PRESENCE_UPDATED="UpdateCommunityChannelIfSelected",CLUB_MEMBER_ROLE_UPDATED="UpdateCommunityChannelIfSelected",
    VOICE_CHAT_CHANNEL_MEMBER_ACTIVE_STATE_CHANGED="OnMemberActiveStateChanged",
    VOICE_CHAT_CHANNEL_TRANSMIT_CHANGED="OnChatChannelTransmitChanged",VOICE_CHAT_CHANNEL_MEMBER_MUTE_FOR_ME_CHANGED="OnMemberMuted",
}
local always={"MUTELIST_UPDATE","IGNORELIST_UPDATE","VOICE_CHAT_CHANNEL_MEMBER_ADDED","VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED"}
if not era then
    events.VOICE_CHAT_CHANNEL_TRANSCRIBING_CHANGED="OnVoiceChannelTranscribingChanged"
    events.VOICE_CHAT_ACTIVE_VOICE_PROVIDER_CHANGED="OnActiveVoiceProviderChanged"
    events.CHAT_MSG_CHANNEL_LEAVE_PREVENTED="OnChannelLeavePrevented"
    events.CHAT_MSG_CHANNEL_NOTICE="OnChannelNotice"
    table.insert(always,"VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE")
    table.insert(always,"VOICE_CHAT_VOICE_PROVIDER_CHANGED")
end
function frame:OnLoad()
    local flags=CreateFromMixins(DirtyFlagsMixin)
    self.DirtyFlags=flags
    flags:OnLoad()
    flags:AddNamedFlagsFromTable({UpdateChannelList=1,UpdateRoster=2})
    flags:AddNamedMask("UpdateAll",3)
    flags:AddNamedMask("CheckShowTutorial",4)
    if not era then
        flags:AddNamedMask("RefreshFooter",8)
        self:SetTitle(CHAT_CHANNELS)
        CVarCallbackRegistry:RegisterCallback("ENABLE_TEXT_TO_SPEECH",self.OnTextToSpeechChanged,self)
        CVarCallbackRegistry:RegisterCallback("speechToText",self.OnTextToSpeechChanged,self)
    end
    self:MarkDirty("UpdateAll")
    FrameUtil.RegisterFrameForEvents(self,always)
    for event in pairs(events) do if not tContains(dynamic,event) then self:RegisterEvent(event) end end
end
function frame:OnShow()
    if CommunitiesFrame and CommunitiesFrame:IsShown() then HideUIPanel(CommunitiesFrame) end
    ChatFrameChannelButton:HideTutorial()
    local selected=self:GetList():GetSelectedChannelButton()
    if selected and selected:ChannelIsCommunity() then self:SetFocusedClub(selected.clubId) end
    FrameUtil.RegisterFrameForEvents(self,dynamic)
    self:MarkDirty("UpdateAll")
    self:MarkDirty("CheckShowTutorial")
end
function frame:OnHide()
    self:SetFocusedClub(nil)
    FrameUtil.UnregisterFrameForEvents(self,dynamic)
    StaticPopupSpecial_Hide(CreateChannelPopup)
    if not era then
        self:SetShouldReturnToChat(false)
        self:SetIgnoreNextUnfocusForChatFlow(false)
    end
end
function frame:OnEvent(event,...)
    if events[event] then self[events[event]](self,...)
    elseif event=="CHANNEL_UI_UPDATE" then self:MarkDirty("UpdateAll")
    elseif event=="IGNORELIST_UPDATE" or event=="MUTELIST_UPDATE" then self:MarkDirty("UpdateRoster")
    elseif event=="CHAT_MSG_CHANNEL_NOTICE_USER" then self:UpdateChannelByNameIfSelected(select(9,...))
    elseif event=="VOICE_CHAT_CHANNEL_MEMBER_ADDED" or event=="VOICE_CHAT_CHANNEL_MEMBER_GUID_UPDATED" then
        self:UpdateVoiceChannelIfSelected(select(2,...))
    elseif not era then
        if event=="VOICE_CHAT_PENDING_CHANNEL_JOIN_STATE" then
            self.voiceChannelJoinPending=select(4,...)
            self:CheckVoiceChannelRequestCompleted()
        elseif event=="VOICE_CHAT_VOICE_PROVIDER_CHANGED" then
            self.queuedVoiceChannelCommands=nil
            self:CheckVoiceChannelRequestCompleted()
            self:MarkDirty("UpdateAll")
        elseif event=="CHAT_REGIONAL_STATUS_CHANGED" then self:MarkDirty("UpdateChannelList")
        elseif event=="MENTORSHIP_STATUS_CHANGED" then self:OnMentorshipStatusChanged() end
    end
end
function frame:SetShouldReturnToChat(value) self.shouldReturnToChat=value end
function frame:SetIgnoreNextUnfocusForChatFlow(value) self.shouldIgnoreNextUnfocusForChatFlow=value end
function frame:CheckShowTutorial()
    if not self:ShouldShowTutorial() then return end
    local b=self:GetList():GetButtonForAnyVoiceChannel()
    if not b then return end
    if era then
        self.Tutorial:ClearAllPoints()
        self.Tutorial:SetPoint("LEFT",b,"RIGHT",20,-1)
        self.Tutorial:Show()
    else
        HelpTip:Show(self,{text=TUTORIAL_VOICE,buttonStyle=HelpTip.ButtonStyle.Close,cvarBitfield="closedInfoFrames",
            bitfieldFlag=LE_FRAME_TUTORIAL_CHAT_CHANNELS,targetPoint=HelpTip.Point.RightEdgeCenter,offsetX=-4},b)
    end
end
function frame:HideTutorial()
    if era then self.Tutorial:Hide() else HelpTip:Hide(self,TUTORIAL_VOICE) end
end
function frame:TryCreateChannelFromPopup(name,password)
    local chat=DEFAULT_CHAT_FRAME
    local zone,actual=JoinPermanentChannel(name,password,chat:GetID(),1)
    if not zone then
        local c=ChatTypeInfo.CHANNEL
        chat:AddMessage(CHAT_INVALID_NAME_NOTICE,c.r,c.g,c.b,c.id)
    else
        local i=1
        while chat.channelList[i] do i=i+1 end
        chat.channelList[i],chat.zoneChannelList[i]=actual or name,zone
    end
end
function frame:ToggleCreateChannel()
    if not era and not CreateChannelPopup:IsShown() then self:SetIgnoreNextUnfocusForChatFlow(true) end
    CreateChannelPopup:SetCallback(self,self.TryCreateChannelFromPopup)
    StaticPopupSpecial_Toggle(CreateChannelPopup)
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end
function frame:ToggleVoiceSettings() Settings.OpenToCategory(Settings.AUDIO_CATEGORY_ID) end

local status=Enum.VoiceChatStatusCode
function frame:IsVoiceChannelRequestInProgress() return self.voiceChannelJoinPending or self.queuedVoiceChannelCommands~=nil end
function frame:CheckVoiceChannelRequestCompleted()
    if not self:IsVoiceChannelRequestInProgress() then EventRegistry:TriggerEvent("ChannelFrame.VoiceChannelRequestCompleted") end
end
function frame:QueueVoiceChannelCommand(command,channelType)
    local result
    if era then
        self.queuedVoiceChannelCommands=self.queuedVoiceChannelCommands or {}
        result=voice.Login()
    else result=voice.Login(channelType) end
    if result==status.OperationPending then
        self.queuedVoiceChannelCommands=self.queuedVoiceChannelCommands or {}
        table.insert(self.queuedVoiceChannelCommands,command)
    end
end
function frame:TryExecuteCommand(command,channelType)
    if not era and self:IsVoiceChannelRequestInProgress() then return false end
    if voice.IsLoggedIn() then
        command()
        if not era then return true end
    else
        self:QueueVoiceChannelCommand(command,channelType)
        if not era then return false end
    end
end
function frame:TryCreateVoiceChannel(name)
    return self:TryExecuteCommand(function() self:CreateVoiceChannel(name) end)
end
-- Both clients explicitly disable custom-channel voice creation.
function frame:CreateVoiceChannel() end
st.clientHooks["ChannelFrameMixin.CreateVoiceChannel"]=true
function frame:TryJoinVoiceChannelByType(channelType,activate)
    if not era then
        if self:IsVoiceChannelRequestInProgress() then return false end
        if channelType==kind.PublicParty then
            voice.SetActiveVoiceProvider(Enum.VoiceProviderID.Legacy)
            voice.RequestJoinChannelByChannelType(channelType,activate)
            return true
        elseif channelType==kind.PrivateParty or channelType==kind.DiscordParty then
            voice.RestoreActiveVoiceProvider()
            channelType=voice.GetActiveVoiceProviderID()==Enum.VoiceProviderID.Discord and kind.DiscordParty or kind.PrivateParty
        end
    end
    return self:TryExecuteCommand(function() voice.RequestJoinChannelByChannelType(channelType,activate) end,channelType)
end
function frame:TryJoinCommunityStreamChannel(club,stream)
    if era then
        self:TryExecuteCommand(function() voice.RequestJoinAndActivateCommunityStreamChannel(club,stream) end)
    else
        if self:IsVoiceChannelRequestInProgress() then return false end
        voice.SetActiveVoiceProvider(Enum.VoiceProviderID.Legacy)
        voice.RequestJoinAndActivateCommunityStreamChannel(club,stream)
        return true
    end
end
function frame:OnVoiceChatLogin(code)
    local pending=self.queuedVoiceChannelCommands
    if not era then self.queuedVoiceChannelCommands=nil end
    if code==status.Success then for _,command in ipairs(pending or {}) do command() end end
    if era then self.queuedVoiceChannelCommands=nil else self:CheckVoiceChannelRequestCompleted() end
end
function frame:OnVoiceChatLogout()
    self.queuedVoiceChannelCommands=nil
    if not era then self:CheckVoiceChannelRequestCompleted() end
end
function frame:OnVoiceChannelJoined(code,id,channelType,club,stream)
    if code==status.Success then
        local channels=self:GetList()
        local b
        if channelType==kind.Communities then b=channels:GetButtonForCommunityStream(club,stream)
        else b=channels:GetButtonForChannelType(channelType) end
        if b then b:SetVoiceChannel(voice.GetChannel(id)) end
        if channelType~=kind.Communities then
            self:CheckActivateChannel(id)
            self:CheckChannelAnnounceState(id,"joined")
        end
    end
    if not era then self:MarkDirty("RefreshFooter") end
end
function frame:CheckActivateChannel(id)
    local channel=voice.GetChannel(id)
    if channel and not channel.isActive then
        if voice.GetActiveChannelType()==channel.channelType then voice.ActivateChannel(id)
        else VoiceChatPromptActivateChannel:CheckActivateChannel(channel) end
    end
end
function frame:OnVoiceChannelActivated(id)
    self:SetVoiceChannelActiveState(id,true)
    self:CheckChannelAnnounceState(id,"active")
    PlaySound(SOUNDKIT.UI_VOICECHAT_JOINCHANNEL)
    if not era then self:MarkDirty("RefreshFooter") end
end
function frame:OnVoiceChannelDeactivated(id)
    ChatFrameUtil.DisplaySystemMessageInPrimary(VOICE_CHAT_CHANNEL_ANNOUNCE_PLAYER_LEFT)
    self:SetVoiceChannelActiveState(id,false)
    self:CheckChannelAnnounceState(id,"inactive")
    PlaySound(SOUNDKIT.UI_VOICECHAT_LEAVECHANNEL)
end
function frame:OnVoiceChatError(_,code)
    local alert=Voice_GetGameAlertStringFromStatusCode(code)
    if alert then
        ChatFrameUtil.DisplayUsageError(alert)
        self.lastError=code
        local err=Voice_GetGameErrorFromStatusCode(code)
        if err then UIErrorsFrame:TryDisplayMessage(err,tostring(alert),RED_FONT_COLOR:GetRGB()) end
    end
end
function frame:OnVoiceChatConnectionSuccess()
    if self.lastError then
        ChatFrameUtil.DisplayUsageError(VOICE_CHAT_SERVICE_CONNECTION_RESTORED)
        self.lastError=nil
    end
end
function frame:OnMemberActiveStateChanged(member,id,active)
    if voice.IsMemberLocalPlayer(member,id) then return end
    local channel=voice.GetChannel(id)
    if channel and channel.isActive then
        local message=active and VOICE_CHAT_CHANNEL_ANNOUNCE_MEMBER_ACTIVE or VOICE_CHAT_CHANNEL_ANNOUNCE_MEMBER_LEFT
        ChatFrameUtil.DisplaySystemMessageInPrimary(message:format(voice.GetMemberName(member,id) or ""))
        PlaySound(active and SOUNDKIT.UI_VOICECHAT_MEMBERJOINCHANNEL or SOUNDKIT.UI_VOICECHAT_MEMBERLEAVECHANNEL)
    end
end
bind("ChannelFrameMixin",frame)

-- The stock frame already exists in the census. Restore its omitted XML
-- children and defer roster allocation until the panel first opens.
local f=ChannelFrame
local l,r=f.ChannelList,f.ChannelRoster
Mixin(f,ChannelFrameMixin)
Mixin(l,ChannelListMixin)
Mixin(r,ChannelRosterMixin)
if not era and type(rawget(f,"SetTitle"))~="function" then
    function f:SetTitle(text) self.TitleContainer.TitleText:SetText(text) end
end
f:Hide()
r:Hide()
l:SetScrollChild(l.Child)
l:OnLoad()
f:OnLoad()
r:SetScript("OnEvent",r.OnEvent)
r:SetScript("OnShow",r.OnShow)
r:SetScript("OnHide",r.OnHide)
f:SetScript("OnEvent",f.OnEvent)
f:SetScript("OnUpdate",f.OnUpdate)
f:SetScript("OnShow",function(self)
    if not r.rosterInitialized then
        if era then
            local scroll=r.ScrollFrame
            f:SetSize(402,423)
            f:SetPoint("TOPLEFT",UIParent)
            l:SetSize(178,328)
            l:SetPoint("TOPLEFT",f,7,-67)
            f.LeftInset:SetPoint("TOPRIGHT",l)
            l.ScrollBar:SetPoint("TOPLEFT",l,"TOPRIGHT")
            r:SetPoint("TOPRIGHT",f,-26,-64)
            scroll:SetPoint("TOPRIGHT",r,-3,0)
            scroll:SetHeight(328)
            scroll.scrollChild=CreateFrame("Frame",nil,scroll)
            scroll:SetScrollChild(scroll.scrollChild)
            scroll.scrollChild:SetPoint("TOPLEFT",scroll)
            -- Give the source hybrid factory a nonzero template height too.
            local first=CreateFrame("Button",nil,scroll.scrollChild,"ChannelRosterButtonTemplate")
            first:SetSize(160,22)
            first:SetPoint("TOPLEFT",scroll.scrollChild)
            scroll.buttons={first}
            scroll.scrollBar=CreateFrame("Slider",nil,scroll,"HybridScrollBarTemplate")
            scroll.scrollBar:SetPoint("TOPLEFT",scroll,"TOPRIGHT",3,-13)
            scroll.scrollUp=CreateFrame("Button",nil,scroll.scrollBar)
            scroll.scrollDown=CreateFrame("Button",nil,scroll.scrollBar)
            scroll.scrollBar.thumbTexture=scroll.scrollBar:CreateTexture()
        else
            r.ScrollBox=CreateFrame("Frame",nil,r,"WowScrollBoxList")
            r.ScrollBar=CreateFrame("EventFrame",nil,r,"MinimalScrollBar")
        end
        r:OnLoad()
        if era then
            for _,row in ipairs(r.ScrollFrame.buttons) do
                row:SetHeight(22)
                row.Name:SetPoint("LEFT",row,8,0)
            end
        end
        r.rosterInitialized=true
    end
    r:Show()
    self:OnShow()
end)
f:SetScript("OnHide",function(self)
    r:Hide()
    self:OnHide()
end)
