-- Blizzard_Channels/{ChannelList,ChannelRoster,RosterButton,ChannelFrame}.lua
-- and the Forever Mainline variants.
local st,installed,era=...
if not rawget(_G,"ChannelListMixin") then return end
local function bind(name,methods,live)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] or
            live and live[key] and st.installedFrom[path]=="blizzard-ui" then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_channelcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local frame,list,roster,row={},{},{},{}
function frame:GetList() return self.ChannelList end
function frame:GetRoster() return self.ChannelRoster end
function frame:SetFocusedClub(id)
    if self.focusedClubId==id then return end
    if self.focusedClubId then
        C_Club.UnfocusMembers(self.focusedClubId)
        C_Club.ClearClubPresenceSubscription()
    end
    if id then
        C_Club.FocusMembers(id)
        C_Club.SetClubPresenceSubscription(id)
    end
    self.focusedClubId=id
end
function frame:OnUpdate() self:Update() end
function frame:Update()
    local flags=self.DirtyFlags
    if not flags:IsDirty() then return end
    if flags:IsDirty(flags.UpdateChannelList) then
        self:GetList():Update()
        if not era then self:FocusInitialElement() end
    end
    if flags:IsDirty(flags.UpdateRoster) then
        self:GetRoster():Update()
        if not era then self:FocusInitialElement() end
    end
    if flags:IsDirty(flags.CheckShowTutorial) then self:CheckShowTutorial() end
    if not era and flags:IsDirty(flags.RefreshFooter) and self.footer then self.footer:Refresh() end
    flags:MarkClean()
end
local function selected(f) return f:GetList():GetSelectedChannelButton() end
function frame:OnUserSelectedChannel()
    self:GetRoster():ResetScrollPosition()
    self:MarkDirty("UpdateRoster")
end
function frame:OnChannelLeft(id,name) self:GetList():OnChannelLeft(id,name) end
function frame:UpdateChannelIfSelected(id)
    local b=selected(self)
    if b and b:ChannelSupportsText() and b:GetChannelID()==id then self:MarkDirty("UpdateRoster") end
end
function frame:UpdateChannelByNameIfSelected(name)
    local b=selected(self)
    if b and b:ChannelSupportsText() and b:GetChannelName()==name then self:MarkDirty("UpdateRoster") end
end
function frame:UpdateVoiceChannelIfSelected(id)
    local b=selected(self)
    if b and b:ChannelSupportsVoice() and b:GetVoiceChannelID()==id then self:MarkDirty("UpdateRoster") end
end
function frame:UpdatePartyChannelIfSelected()
    local b=selected(self)
    if b and C_ChatInfo.IsPartyChannelType(b:GetChannelType()) then self:MarkDirty("UpdateRoster") end
end
function frame:UpdateCommunityChannelIfSelected(id)
    local b=selected(self)
    if b and b:ChannelIsCommunity() and b.clubId==id then self:MarkDirty("UpdateRoster") end
end
local function dirtyList(self) self:MarkDirty("UpdateChannelList") end
for _,key in ipairs({"OnClubAdded","OnClubRemoved","OnClubStreamsLoaded","OnClubStreamAdded","OnClubStreamRemoved","OnCommunityFavoriteChanged"}) do
    frame[key]=dirtyList
end
function frame:SetVoiceChannelActiveState(id,active)
    local b=self:GetList():GetButtonForVoiceChannelID(id)
    if b then b:SetVoiceActive(active); b:Update() end
    self:UpdateVoiceChannelIfSelected(id)
end
function frame:OnVoiceChannelDisplayNameChanged(id,name)
    local b=self:GetList():GetButtonForVoiceChannelID(id)
    if b then b:SetChannelName(name); b:Update() end
end
function frame:OnVoiceChannelRemoved(id)
    local b=self:GetList():GetButtonForVoiceChannelID(id)
    if b then
        if b:ChannelIsCommunity() then b:ClearVoiceChannel()
        elseif era or not b:ChannelSupportsText() then
            b:SetActive(false)
            b:SetRemoved(true)
            b:Update()
        end
    end
    if not era then self:MarkDirty("RefreshFooter") end
end
function frame:OnCountUpdate(id)
    local _,_,_,_,count,_,category=GetChannelDisplayInfo(id)
    local group
    if era then group=self:IsCategoryGroup(category) else group=ChannelFrame_IsCategoryGroup(category) end
    if group and count then
        local b=self:GetList():GetButtonForTextChannelID(id)
        if b then b:SetMemberCount(count); b:Update() end
    end
    self:UpdateChannelIfSelected(id)
end
function frame:OnMemberMuted(member,id,muted)
    PlaySound(muted and SOUNDKIT.UI_VOICECHAT_MUTEOTHERON or SOUNDKIT.UI_VOICECHAT_MUTEOTHEROFF)
end
function frame:OnChatChannelTransmitChanged(id,sending)
    PlaySound(sending and SOUNDKIT.UI_VOICECHAT_TALKSTART or SOUNDKIT.UI_VOICECHAT_STOPTALK)
end
if era then
    function frame:IsCategoryGroup(c) return c=="CHANNEL_CATEGORY_GROUP" end
    function frame:IsCategoryGlobal(c) return c=="CHANNEL_CATEGORY_WORLD" end
    function frame:IsCategoryCustom(c) return c=="CHANNEL_CATEGORY_CUSTOM" end
    function frame:UpdateScrolling() self:GetRoster():UpdateRosterWidth() end
else
    bind(nil,{ChannelFrame_IsCategoryGlobal=function(c) return c=="CHANNEL_CATEGORY_WORLD" end,
        ChannelFrame_IsCategoryCustom=function(c) return c=="CHANNEL_CATEGORY_CUSTOM" end})
    function frame:OnVoiceChannelTranscribingChanged() self:MarkDirty("RefreshFooter") end
    frame.OnTextToSpeechChanged=frame.OnVoiceChannelTranscribingChanged
    function frame:GetNavRightTarget() return self:GetRoster():ResetScrollAndGetTopEntry() end
    function frame:GetNavLeftTarget()
        local b=selected(self)
        if b then SmartNavigation:HandleScroll(b,self:GetList()); b:GetRect() end
        return b
    end
    function frame:FocusInitialElement()
        if InputUtil.IsGamepadUIEnabled() and SmartNavigation:GetCurrentButton()==nil and self==GamepadMode.FrameControlsManager:GetActiveFrame() then
            local b=selected(self)
            if b then SmartNavigation:SelectButton(b) else SmartNavigation:SelectFirstButton() end
        end
    end
end
bind(nil,{
    ChannelFrame_Desaturate=function(texture,value,alpha)
        texture:SetDesaturated(value)
        if alpha then texture:SetAlpha(alpha) end
    end,
    ChannelFrame_GetIdealChannelName=function(c)
        if c.name=="" then
            if c.channelType==Enum.ChatChannelType.PrivateParty then return VOICE_CHANNEL_NAME_PARTY or "" end
            if c.channelType==Enum.ChatChannelType.PublicParty then return VOICE_CHANNEL_NAME_INSTANCE or "" end
        end
        return c.name or ""
    end,
})
bind("ChannelFrameMixin",frame)

local pools={"textChannelButtonPool","voiceChannelButtonPool","communityChannelButtonPool"}
function list:GetChannelFrame() return self:GetParent() end
function list:OnLoad()
    if not era then ScrollFrame_OnLoad(self) end
    local function reset(_,button) button:Reset() end
    for kind,key in pairs({Text=pools[1],Voice=pools[2],Community=pools[3],Header="headerButtonPool"}) do
        self[key]=CreateFramePool("Button",self.Child,"ChannelButton"..kind.."Template",reset)
    end
    self.collapsedStates={}
    if era then self.ScrollBar.Background:Hide() end
end
function list:ResetChannelButtonAnchors() self.previousChannelButton=nil; self.buttons={} end
function list:AnchorChannelButton(b)
    local prev=self.previousChannelButton
    if prev then b:SetPoint("TOPLEFT",prev,"BOTTOMLEFT",0,-b:GetVerticalPadding(prev))
    else b:SetPoint("TOPLEFT",self:GetScrollChild(),"TOPLEFT") end
    self.previousChannelButton=b
    self.buttons[#self.buttons+1]=b
end
function list:AddChannelButtonInternal(b,...)
    self:AnchorChannelButton(b)
    b:Setup(...)
end
function list:AddHeaderButton(...) self:AddChannelButtonInternal(self.headerButtonPool:Acquire(),...) end
function list:AddTextChannelButton(...) self:AddChannelButtonInternal(self.textChannelButtonPool:Acquire(),...) end
function list:AddVoiceChannelButton(channel,category)
    if not self:IsCollapsed(category) then self:AddChannelButtonInternal(self.voiceChannelButtonPool:Acquire(),channel.channelID,category) end
end
function list:AddCommunityChannelButton(id,club,stream)
    if not self:IsCollapsed(club) then self:AddChannelButtonInternal(self.communityChannelButtonPool:Acquire(),id,club,stream) end
end
function list:AddChatSystemButton(id)
    local name,header,_,number,count,active,category,kind=GetChannelDisplayInfo(id)
    if not era and C_VoiceChat.GetActiveVoiceProviderID()==Enum.VoiceProviderID.Discord and kind==Enum.ChatChannelType.PrivateParty then
        kind=Enum.ChatChannelType.DiscordParty
    end
    if header then self:AddHeaderButton(id,name,header,number,count,active,category)
    elseif not self:IsCollapsed(category) then self:AddTextChannelButton(id,name,header,number,count,active,category,kind) end
end
function list:GetButtonForPredicate(fn,...)
    for _,key in ipairs(pools) do
        for b in self[key]:EnumerateActive() do if fn(b,...) then return b end end
    end
end
local predicates={
    Name=function(b,name) return b:GetChannelName()==name end,
    VoiceChannelID=function(b,id) return b:ChannelSupportsVoice() and b:GetVoiceChannelID()==id end,
    TextChannelID=function(b,id) return not b:ChannelSupportsVoice() and b:GetChannelID()==id end,
    ChannelID=function(b,id) return b:GetChannelID()==id end,
    ChannelType=function(b,kind) return b:GetChannelType()==kind end,
    AnyVoiceChannel=function(b) return b:ChannelSupportsVoice() end,
    ActiveVoiceChannel=function(b) return b:ChannelSupportsVoice() and b:IsVoiceActive() end,
    CommunityStream=function(b,club,stream) return b:ChannelIsCommunity() and b.clubId==club and b.streamId==stream end,
}
for key,predicate in pairs(predicates) do
    list["GetButtonFor"..key]=function(self,...) return self:GetButtonForPredicate(predicate,...) end
end
function list:HasChannel(name) return self:GetButtonForName(name)~=nil end
function list:GetHeightFromActiveButtons()
    local height,prev=0
    for _,b in ipairs(self.buttons or {}) do
        height=height+b:GetHeight()+(prev and b:GetVerticalPadding(prev) or 0)
        prev=b
    end
    return height
end
function list:UpdateScrollBar()
    local h=self:GetHeightFromActiveButtons()
    self.Child:SetHeight(h)
    self.scrolling=h>self:GetHeight()
    self.ScrollBar:SetShown(self.scrolling)
    if era then self:GetChannelFrame():UpdateScrolling()
    else self:GetParent().LeftInset:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",self.scrolling and 20 or 0,-2) end
end
function list:IsScrolling() return self.scrolling end
function list:SetSelectedChannel(b)
    local old=self.selectedChannelButton
    if old==b then return end
    if b and b:ChannelSupportsText() then SetSelectedDisplayChannel(b:GetChannelID()) end
    self.selectedChannelButton=b
    if old then old:SetIsSelectedChannel(false) end
    if b then
        self.selectedChannelID,self.selectedChannelSupportsText=b:GetChannelID(),b:ChannelSupportsText()
        b:SetIsSelectedChannel(true)
    else self.selectedChannelID,self.selectedChannelSupportsText=nil,nil end
    self:GetChannelFrame():OnUserSelectedChannel()
end
function list:GetSelectedChannelButton() return self.selectedChannelButton end
function list:GetSelectedChannelIDAndSupportsText() return self.selectedChannelID,self.selectedChannelSupportsText end
local function neighbor(buttons,start,step,exclude)
    for i=start,step>0 and #buttons or 1,step do
        local b=buttons[i]
        if not b:IsHeader() and b:IsEnabled() and (not exclude or b:GetChannelID()~=exclude) then return b end
    end
end
function list:GetClosestNeighboringChannelButton(button)
    for i,b in ipairs(self.buttons) do
        if b==button then return neighbor(self.buttons,i+1,1) or neighbor(self.buttons,i-1,-1) end
    end
end
function list:GetFirstAvailableChannelButton(exclude) return neighbor(self.buttons,1,1,exclude) end
function list:SelectChannelByID(id) self:SetSelectedChannel(self:GetButtonForChannelID(id)) end
function list:SelectChannelByName(name) self:SetSelectedChannel(self:GetButtonForName(name)) end
function list:OnChannelLeft(id,name)
    local old=self:GetSelectedChannelButton()
    if old and old:FuzzyIsMatchingChannel(id,name) then
        local b=self:GetClosestNeighboringChannelButton(old) or self:GetFirstAvailableChannelButton(old:GetChannelID())
        local nextID=b and b:GetChannelID()
        self:SetSelectedChannel(nil)
        if nextID then self:SelectChannelByID(nextID) end
    end
end
if not era then
    function list:GetChannelListNavRightTarget() return self:GetChannelFrame():GetNavRightTarget() end
    function list:UpdateSmartNavJumps()
        if not InputUtil.IsGamepadUIEnabled() then return end
        for _,b in ipairs(self.buttons) do
            SmartNavigation_ClearJumpNavigationOverrides(b)
            SmartNavigation_AddJumpNavigationOverride(b,SMART_NAV_INPUT_DIRECTION.RIGHT,GenerateClosure(self.GetChannelListNavRightTarget,self))
        end
    end
end
bind("ChannelListMixin",list)

function roster:GetChannelFrame() return self:GetParent() end
function roster:OnVoiceChannelMemberStateUpdate(method,id,channel,value)
    local b=selected(self:GetChannelFrame())
    if b and b:GetVoiceChannelID()==channel and b:ChannelSupportsVoice() then
        local r=self:GetRosterButtonForVoiceMemberID(id)
        if r then r[method](r,value); r:Update() end
    end
end
function roster:OnVoiceChannelMemberActiveStateChanged(id,channel,active)
    self:OnVoiceChannelMemberStateUpdate("SetVoiceActive",id,channel,active)
end
function roster:OnUnitConnection() self:Update() end
function roster:GetRosterButtonForVoiceMemberID(id)
    if era then
        for _,r in ipairs(HybridScrollFrame_GetButtons(self.ScrollFrame)) do if r:GetVoiceMemberID()==id then return r end end
    else return self.ScrollBox:FindFrameByPredicate(function(r) return r:GetVoiceMemberID()==id end) end
end
function roster:ResetScrollPosition()
    if era then self.ScrollFrame.scrollBar:SetValue(0) else self.ScrollBox:ScrollToBegin() end
end
function roster:GetChannelCountText(count,c)
    if count>0 and (era and self:GetChannelFrame():IsCategoryGroup(c) or not era and ChannelFrame_IsCategoryGroup(c)) then
        return ("(%d)"):format(count)
    end
    return ""
end
function roster:GetChannelNameText(count,name) return count>0 and name or "" end
if era then
    function roster:UpdateRosterWidth()
        local f=self:GetChannelFrame()
        local bar=f:GetList().ScrollBar
        local width=self.ScrollFrame.scrollBar:GetLeft()-(bar:IsShown() and bar or f.LeftInset):GetRight()
        self:SetWidth(width)
        self.ScrollFrame.scrollChild:SetWidth(width-9)
    end
else
    function roster:ResetScrollAndGetTopEntry()
        self:ResetScrollPosition()
        if self.ScrollBox:GetDataProviderSize()<=0 then return nil end
        return self.ScrollBox:FindFrame(self.ScrollBox:FindElementData(1))
    end
end
bind("ChannelRosterMixin",roster)

function row:OnLoad() self:RegisterForClicks("LeftButtonUp","RightButtonUp") end
function row:GetRoster() return self:GetParent():GetParent():GetParent() end
function row:IsChannelActive()
    local b=selected(self:GetRoster():GetChannelFrame())
    return b and b:IsVoiceActive()
end
function row:IsChannelPublic()
    local b=selected(self:GetRoster():GetChannelFrame())
    return b and IsPublicVoiceChannel(b:GetVoiceChannel())
end
function row:GetMemberPlayerLocation() return self.playerLocation end
function row:SetMemberPlayerLocationFromGuid(guid)
    if not guid then self.playerLocation=nil
    elseif self.playerLocation then self.playerLocation:SetGUID(guid)
    else self.playerLocation=PlayerLocation:CreateFromGUID(guid) end
end
for _,name in ipairs({"MemberID","MemberName","VoiceMemberID","VoiceChannelID"}) do
    local field=name:sub(1,1):lower()..name:sub(2)
    row["Get"..name]=function(self) return self[field] end
    row["Set"..name]=function(self,value) self[field]=value end
end
for _,name in ipairs({"Enabled","Active","Muted"}) do
    local field="voice"..name
    row["IsVoice"..name]=function(self) return self[field] end
    row["SetVoice"..name]=function(self,value) self[field]=value end
end
function row:IsConnected() return self.isConnected end
function row:SetIsConnected(v) self.isConnected=v end
function row:SetMemberIsOwner(v) self.isOwner=v end
function row:IsMemberOwner() return self.isOwner end
function row:SetMemberIsModerator(v) self.isModerator=v end
function row:IsMemberModerator() return self.isModerator end
function row:IsMemberLeadership() return self:IsMemberOwner() or self:IsMemberModerator() end
function row:IsLocalPlayer()
    local location=self:GetMemberPlayerLocation()
    local guid=location and location:GetGUID()
    if guid then return C_AccountInfo.IsGUIDRelatedToLocalAccount(guid) end
    local id,channel=self:GetVoiceMemberID(),self:GetVoiceChannelID()
    if id and channel then return C_VoiceChat.IsMemberLocalPlayer(id,channel) end
end
function row:ClearVoiceInfo()
    self:SetVoiceEnabled(false)
    self:SetVoiceChannelID(nil)
    self:SetVoiceMemberID(nil)
    self:SetVoiceActive(nil)
    self:SetVoiceMuted(nil)
end
function row:ClearData()
    self:SetMemberID(nil)
    self:SetVoiceChannelID(nil)
    self:SetVoiceMemberID(nil)
    self:SetMemberName(nil)
end
function row:OnHide() self:ClearData() end
local function rightClick(self)
    local b=selected(ChannelFrame)
    if not b then return end
    local location=self:GetMemberPlayerLocation()
    local guid=location and location:GetGUID()
    local data={name=self:GetMemberName(),fromRosterFrame=true,owner=self:IsMemberOwner(),moderator=self:IsMemberModerator(),
        channelName=b:GetChannelName(),category=b:GetCategory(),channelType=b:GetChannelType(),guid=guid,isSelf=self:IsLocalPlayer(),
        isOffline=self:IsConnected()==false,voiceChannel=b:GetVoiceChannel()}
    if not era then data.ownerFrame=self end
    local id=b:GetVoiceChannelID()
    if id and guid then data.voiceMemberID=C_VoiceChat.GetMemberID(id,guid) end
    UnitPopup_OpenMenu("CHAT_ROSTER",data)
end
if not era then row.HandleRightClick=rightClick end
function row:OnClick(button)
    if button=="RightButton" then
        if era then rightClick(self) else self:HandleRightClick() end
    end
end
function row:OnEnter()
    if self.Name:IsTruncated() then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(self:GetMemberName() or VOICE_CHAT_AWAITING_MEMBER_NAME,HIGHLIGHT_FONT_COLOR:GetRGB())
        GameTooltip:Show()
    end
end
function row:OnLeave() GameTooltip:Hide() end
function row:UpdateName()
    self.Name:SetText(self:GetMemberName())
    local r,g,b
    if self:IsConnected()==false then r,g,b=DISABLED_FONT_COLOR:GetRGB()
    elseif self.playerLocation then
        local _,class=C_PlayerInfo.GetClass(self.playerLocation)
        if class then r,g,b=GetClassColor(class) end
    end
    if not r then r,g,b=FRIENDS_WOW_NAME_COLOR:GetRGB() end
    self.Name:SetTextColor(r,g,b)
end
function row:UpdateNameSize()
    if self.SelfMuteButton:IsShown() then self.Name:SetWidth(self.showRank and 98 or 113)
    elseif self.MemberMuteButton:IsShown() then self.Name:SetWidth(self.showRank and 113 or 128)
    else self.Name:SetWidth(140) end
end
if not era then
    function row:GetMemberChannelRank()
        local b=selected(ChannelFrame)
        if b and b:GetChannelRuleset()==Enum.ChatChannelRuleset.Mentor then
            local status=Enum.PlayerMentorshipStatus
            local role=ChatFrameUtil.GetMentorChannelStatus(self:IsMemberModerator() and status.Mentor or status.Newcomer,Enum.ChatChannelRuleset.Mentor)
            if role==status.Mentor then return "mentor" end
            if role==status.Newcomer then return "newcomer" end
            return nil
        end
        if self:IsMemberOwner() then return "owner" end
        if self:IsMemberModerator() then return "moderator" end
    end
end
function row:UpdateRankVisibleState()
    local rank
    if era then
        self.showRank=self:IsMemberLeadership()
        rank=self:IsMemberOwner() and "owner" or "moderator"
    else
        rank=self:GetMemberChannelRank()
        self.showRank=rank~=nil
    end
    self.Rank:SetShown(self.showRank)
    if not self.showRank then return end
    if rank=="mentor" then self.Rank:SetAtlas("newplayerchat-chaticon-guide"); self.Rank:SetSize(15,13)
    elseif rank=="newcomer" then self.Rank:SetAtlas("newplayerchat-chaticon-newcomer"); self.Rank:SetSize(14,14)
    else
        self.Rank:SetTexture("Interface\\GroupFrame\\UI-Group-"..(rank=="owner" and "Leader" or "Assistant").."Icon")
        if not era then self.Rank:SetSize(12,12) end
    end
end
function row:UpdateRankPosition()
    if not self.showRank then return end
    local name=self.Name
    if era then
        local width=name:IsTruncated() and name:GetWidth() or name:GetStringWidth()+4
        self.Rank:SetPoint("LEFT",self,"LEFT",width+name:GetLeft()-self:GetLeft(),0)
    elseif name:IsTruncated() then self.Rank:SetPoint("LEFT",self,"LEFT",160,0)
    else self.Rank:SetPoint("LEFT",name,"LEFT",name:GetStringWidth()+4,0) end
end
local function showNotification(self,icon)
    icon:SetParent(self)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT",self,"RIGHT",0,0)
    icon:Show()
end
function row:UpdateVoiceActivityNotification()
    local guid
    if self:IsVoiceEnabled() and self:IsChannelActive() then guid=self.playerLocation and self.playerLocation:GetGUID() end
    if self.registeredGuid==guid then return end
    if self.registeredGuid then VoiceActivityManager:UnregisterFrameForVoiceActivityNotifications(self) end
    if guid then VoiceActivityManager:RegisterFrameForVoiceActivityNotifications(self,guid,self:GetVoiceChannelID(),
        "VoiceActivityNotificationRosterTemplate","Button",showNotification) end
    self.registeredGuid=guid
end
function row:Update()
    self:UpdateRankVisibleState()
    self.SelfDeafenButton:UpdateVisibleState()
    self.SelfMuteButton:UpdateVisibleState()
    self.MemberMuteButton:UpdateVisibleState()
    self:UpdateName()
    self:UpdateNameSize()
    self:UpdateRankPosition()
    self:UpdateVoiceActivityNotification()
    self:Show()
end
-- The configured source captures its private ChannelFrame and popup globals.
bind("ChannelRosterButtonMixin",row,{OnClick=era,HandleRightClick=true,GetMemberChannelRank=true})

-- The stock roster reads selection from the XML children, including on rank refresh.
local function expose(owner,mixin,keys)
    if type(owner)~="table" then return end
    for _,key in ipairs(keys) do
        if rawget(owner,key)==nil then owner[key]=mixin[key] end
    end
end
local stock=rawget(_G,"ChannelFrame")
if stock then
    expose(stock,ChannelFrameMixin,{"GetList","GetRoster"})
    expose(rawget(stock,"ChannelList"),ChannelListMixin,{"GetChannelFrame","GetSelectedChannelButton","GetSelectedChannelIDAndSupportsText"})
    expose(rawget(stock,"ChannelRoster"),ChannelRosterMixin,{"GetChannelFrame"})
end
