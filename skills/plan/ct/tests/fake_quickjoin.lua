local st,installed=...
if not rawget(_G,"QuickJoinMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_quickjoin.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_QuickJoin/QuickJoin.lua, QuickJoinSocialView.lua (Forever).
local panel,entries,entry,row={},{},{},{}
local dynamic={"GROUP_JOINED","GROUP_LEFT","LFG_LIST_SEARCH_RESULT_UPDATED","PVP_BRAWL_INFO_UPDATED","GUILD_ROSTER_UPDATE"}
local function scroll(self,social)
    local view
    if social then view=CreateScrollBoxListLinearView(10,10,6,6,3)
    else view=CreateScrollBoxListLinearView(0,0,0,0,0) end
    view:SetElementInitializer(social and "QuickJoinSocialViewButtonTemplate" or "QuickJoinButtonTemplate",
        function(b,data) b:Init(data,self) end)
    view:SetElementExtentCalculator(function(_,data) return data:CalculateHeight() end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
end
function panel:InitializeScrollBox() scroll(self,false) end
function panel:OnLoad()
    self:RegisterEvent("SOCIAL_QUEUE_UPDATE")
    self:InitializeScrollBox()
    self.entries=CreateAndInitFromMixin(QuickJoinEntriesMixin)
    self:UpdateScrollFrame()
end
function panel:OnShow()
    EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated",function() self:UpdateScrollFrame() end)
    FrameUtil.RegisterFrameForEvents(self,dynamic)
    self.entries:UpdateAll()
    self:SelectGroup(nil)
    self:UpdateScrollFrame()
    self:TryAcknowledgeQuickJoinHelpTip()
end
function panel:OnHide()
    EventRegistry:UnregisterCallback("TextSizeManager.OnTextScaleUpdated",self)
    FrameUtil.UnregisterFrameForEvents(self,dynamic)
end
function panel:TryAcknowledgeQuickJoinHelpTip()
    if HelpTip:IsShowingAnyInSystem("quickJoinIntroduction") or #C_SocialQueue.GetAllGroups(false)>1 then
        SetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_FRIENDS_LIST_QUICK_JOIN,true)
    end
    HelpTip:HideAllSystem("quickJoinIntroduction")
end
function panel:OnEvent(event,first,second)
    if event=="SOCIAL_QUEUE_UPDATE" then
        if self:IsShown() then self:UpdateEntry(first) end
    elseif event=="LFG_LIST_SEARCH_RESULT_UPDATED" then
        local guid=self.entries:GetEntryGUIDByLFGListID(first)
        if guid then self:UpdateEntry(guid) end
    elseif event=="GROUP_JOINED" or event=="GROUP_LEFT" then
        if event=="GROUP_JOINED" then first=second end
        self.entries:UpdateEntry(first)
        self:UpdateScrollFrame()
        self:UpdateJoinButtonState()
    elseif event=="PVP_BRAWL_INFO_UPDATED" then self:RefreshEntries()
    elseif event=="GUILD_ROSTER_UPDATE" then
        if first then C_GuildInfo.GuildRoster() end
        self:UpdateScrollFrame()
    end
end
function panel:RefreshEntries()
    for guid in pairs(self.entries.entriesByGUID) do self:UpdateEntry(guid) end
end
function panel:UpdateEntry(guid)
    self.entries:UpdateEntry(guid)
    if guid==self:GetSelectedGroup() then
        local selected=self.entries:GetEntry(guid)
        if selected and not selected:CanJoin() then self:SelectGroup(nil) end
    end
    self:UpdateScrollFrame()
end
function panel:UpdateScrollFrame()
    self.ScrollBox:SetDataProvider(CreateDataProvider(self.entries:GetEntries()),ScrollBoxConstants.RetainScrollPosition)
end
function panel:SelectGroup(guid)
    local old=self.selectedGUID
    self.selectedGUID=guid
    self:UpdateScrollFrame()
    self:UpdateJoinButtonState()
    local function update(id,state)
        if not id then return end
        local b=self.ScrollBox:FindFrameByPredicate(function(_,data) return data.guid==id end)
        if b then b:SetSelected(state) end
    end
    update(old,false)
    update(guid,true)
end
function panel:ScrollToGroup(guid)
    self.ScrollBox:ScrollToElementData(function(data) return data.guid==guid end)
end
function panel:GetSelectedGroup() return self.selectedGUID end
function panel:JoinQueue()
    local selected=self.entries:GetEntry(self.selectedGUID)
    if selected then selected:AttemptJoin() end
end
function panel:GetJoinButton() return self.JoinQueueButton end
function panel:UpdateJoinButtonState()
    local b=self:GetJoinButton()
    b:SetText(JOIN_QUEUE)
    b.tooltip=nil
    if IsInGroup(LE_PARTY_CATEGORY_HOME) then
        b:Disable()
        b.tooltip=QUICK_JOIN_ALREADY_IN_PARTY
    elseif self:GetSelectedGroup()==nil then b:Disable()
    else
        b:Enable()
        local queues=C_SocialQueue.GetGroupQueues(self:GetSelectedGroup())
        if queues and queues[1] and queues[1].queueData.queueType=="lfglist" then b:SetText(SIGN_UP) end
    end
end
function panel:OpenContextMenu(button,member)
    member=member or button.Members[1]
    if not member.playerLink then return end
    MenuUtil.CreateContextMenu(self,function(_,root)
        root:SetTag("MENU_QUICK_JOIN")
        root:CreateTitle(member.name)
        root:CreateButton(WHISPER,function()
            local link,text=LinkUtil.SplitLink(member.playerLink)
            SetItemRef(link,text,"LeftButton")
        end)
    end)
end
bind("QuickJoinMixin",panel)

function row:OnLoad() self:RegisterForClicks("LeftButtonUp","RightButtonUp") end
function row:SetEntry(data)
    data:ApplyToFrame(self)
    self.entry=data
end
function row:GetEntry() return self.entry end
function row:Init(data,owner)
    self.mainPanel,self.fontObject=owner,data.fontObject
    self:SetEntry(data)
    self:SetSelected(self:GetEntry():GetGUID()==owner:GetSelectedGroup())
end
function row:SetSelected(selected)
    self.Selected:SetShown(selected)
    self.Highlight:SetAlpha(selected and 0 or .5)
end
function row:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    self:GetEntry():ApplyToTooltip(GameTooltip)
    GameTooltip:Show()
    if self:GetEntry():CanJoin() then self.Highlight:Show() end
end
function row:OnLeave()
    GameTooltip:Hide()
    self.Highlight:Hide()
end
function row:OnClick(button)
    if button=="LeftButton" and self:GetEntry():CanJoin() then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        self.mainPanel:SelectGroup(self:GetEntry():GetGUID())
    elseif button=="RightButton" then self:OpenContextMenu() end
end
function row:FindMemberInfoForLink(link)
    for _,member in ipairs(self.Members) do if member.playerLink:find(link,1,true) then return member end end
end
function row:OnHyperlinkClick(link,text,button)
    if button=="RightButton" then self:OpenContextMenu(self:FindMemberInfoForLink(link))
    else self:OnClick(button) end
end
function row:OpenContextMenu(member) self.mainPanel:OpenContextMenu(self,member) end
bind("QuickJoinButtonMixin",row)

function entries:Init() self:UpdateAll() end
function entries:GetEntries() return self.entries end
function entries:GetEntry(guid) return self.entriesByGUID[guid] end
function entries:GetEntryGUIDByLFGListID(id)
    for guid,item in pairs(self.entriesByGUID) do
        local info=item:GetActiveLFGListInfo()
        if info and info.clientID==id then return guid end
    end
end
local function add(list,guid)
    local item=CreateAndInitFromMixin(QuickJoinEntryMixin,guid)
    list.entries[#list.entries+1]=item
    list.entriesByGUID[guid]=item
end
function entries:UpdateAll()
    local groups=C_SocialQueue.GetAllGroups()
    self.entries,self.entriesByGUID={},{}
    for _,guid in ipairs(groups) do add(self,guid) end
end
function entries:UpdateEntry(guid)
    local item=self.entriesByGUID[guid]
    if item then item:Update()
    else
        local allowed,count=C_SocialQueue.GetGroupInfo(guid)
        if allowed and count and count>0 then add(self,guid) end
    end
end
bind("QuickJoinEntriesMixin",entries)

function entry:Init(guid)
    self.fontObject,self.guid=UserScaledFontGameNormalLarge,guid
    self:UpdateAll()
end
function entry:GetGUID() return self.guid end
function entry:UpdateAll()
    self.displayedMembers,self.displayedQueues={},{}
    self:Update()
    SocialQueueUtil_SortGroupMembers(self.displayedMembers)
end
function entry:BackfillAndUpdateFields(new,old,id)
    local pending,slots={},{}
    for _,v in pairs(new) do pending[id(v)]=v end
    for i=#old,1,-1 do
        local k=id(old[i])
        if pending[k] then old[i],pending[k]=pending[k],nil
        else slots[#slots+1]=i end
    end
    for _,v in pairs(pending) do
        local slot=table.remove(slots)
        old[slot or #old+1]=v
    end
    return tInvert(slots)
end
local function memberID(m) return m.guid end
local function queueID(q) return q.clientID end
function entry:Update()
    local members=C_SocialQueue.GetGroupMembers(self.guid) or {}
    local queues=C_SocialQueue.GetGroupQueues(self.guid) or {}
    self.zombieMemberIndices=self:BackfillAndUpdateFields(members,self.displayedMembers,memberID)
    self.zombieQueueIndices=self:BackfillAndUpdateFields(queues,self.displayedQueues,queueID)
    for i,q in ipairs(self.displayedQueues) do q.isZombie=not not self.zombieQueueIndices[i] end
    local allowed,count=C_SocialQueue.GetGroupInfo(self.guid)
    self.canJoin=allowed and count and count>0
    self:UpdateLeader()
    for _,q in ipairs(self.displayedQueues) do
        q.cachedQueueName=SocialQueueUtil_GetQueueName(q.queueData) or q.cachedQueueName
    end
end
function entry:CanJoin() return self.canJoin end
function entry:UpdateLeader() self.hasRelationshipWithLeader=SocialQueueUtil_HasRelationshipWithLeader(self.guid) end
function entry:HasLocalRelationshipWithLeader() return self.hasRelationshipWithLeader end
function entry:GetActiveLFGListInfo()
    for i,q in ipairs(self.displayedQueues) do
        if not self.zombieQueueIndices[i] and q.queueData.queueType=="lfglist" then return q end
    end
end
function entry:AttemptJoin()
    local queue=self:GetActiveLFGListInfo()
    if queue then LFGListApplicationDialog_Show(LFGListApplicationDialog,queue.queueData.lfgListID)
    else QuickJoinRoleSelectionFrame:ShowForGroup(self:GetGUID()) end
end
function entry:ApplyToTooltip(tooltip)
    if not self.displayedMembers then GMError("Applying quick join entry to tooltip with no members.") return end
    SocialQueueUtil_SetTooltip(tooltip,SocialQueueUtil_GetHeaderName(self.guid),self.displayedQueues,self:CanJoin(),self:HasLocalRelationshipWithLeader())
end
function entry:CalculateHeight()
    local lines=math.max(#self.displayedMembers,math.min(#self.displayedQueues,6))
    return lines*TextSizeManager:GetScaledValue(16)+math.max(lines-1,0)*QUICK_JOIN_NAME_SEPARATION+2*TextSizeManager:GetScaledValue(10)
end
local function line(frame,lines,i,template)
    if not lines[i] then
        local text=frame:CreateFontString(nil,"ARTWORK",template)
        text:SetPoint("TOPLEFT",lines[i-1],"BOTTOMLEFT",0,-QUICK_JOIN_NAME_SEPARATION)
        text:SetPoint("TOPRIGHT",lines[i-1],"BOTTOMRIGHT",0,-QUICK_JOIN_NAME_SEPARATION)
        lines[i]=text
    end
    return lines[i]
end
function entry:ApplyToFrame(frame)
    local point,to,relative,x=frame.MemberName:GetPoint(1)
    frame.MemberName:SetPoint(point,to,relative,x,-TextSizeManager:GetScaledValue(10))
    for i,m in ipairs(self.displayedMembers) do
        local name,color,_,link=SocialQueueUtil_GetRelationshipInfo(m.guid,nil,m.clubId)
        local text=line(frame,frame.Members,i,"QuickJoinButtonMemberTemplate")
        text.name,text.playerLink=name,link
        if i<#self.displayedMembers then name=name.."," end
        if self.zombieMemberIndices[i] or not self:CanJoin() then color=DISABLED_FONT_COLOR_CODE end
        text:SetText(("%s%s|r"):format(color,link or name))
        text:Show()
    end
    for i=#self.displayedMembers+1,#frame.Members do frame.Members[i]:Hide() end
    local queues=self.displayedQueues
    local group=queues[1] and queues[1].queueData.queueType=="lfglist"
    frame.Icon:SetAtlas(group and "socialqueuing-icon-group" or "friends-icon-eye")
    frame.Icon:SetSize(TextSizeManager:GetScaledValue(20),TextSizeManager:GetScaledValue(group and 18 or 20))
    frame.QueueName:ClearAllPoints()
    frame.QueueName:SetPoint("LEFT",frame.MemberName,"RIGHT",frame.Icon:GetWidth()+6,0)
    frame.QueueName:SetPoint("RIGHT",frame,"RIGHT",-7,0)
    for i,q in ipairs(queues) do
        local text=line(frame,frame.Queues,i,"QuickJoinButtonQueueTemplate")
        if i==6 and #queues>6 then
            text:SetText((self:CanJoin() and "|cffcccccc" or DISABLED_FONT_COLOR_CODE).."+"..(#queues-5)..FONT_COLOR_CODE_CLOSE)
            text:Show()
            break
        end
        local name=q.cachedQueueName
        if not name then GMError("No queue name found")
        else
            if q.queueData.queueType=="lfglist" then name=string.format(LFG_LIST_IN_QUOTES,name) end
            if i<#queues then name=name..PLAYER_LIST_DELIMITER end
            if self.zombieQueueIndices[i] or not self:CanJoin() then name=DISABLED_FONT_COLOR_CODE..name..FONT_COLOR_CODE_CLOSE end
        end
        text:SetText(name)
        text:Show()
    end
    frame.Icon:SetDesaturation(self:CanJoin() and 0 or 1)
    frame.Icon:SetAlpha(self:CanJoin() and .9 or .3)
    for i=#queues+1,#frame.Queues do frame.Queues[i]:Hide() end
    frame:SetHeight(self:CalculateHeight())
end
bind("QuickJoinEntryMixin",entry)
bind("QuickJoinRoleSelectionMixin",{
    ShowForGroup=function(self,guid)
        self.guid=guid
        local _,_,tank,heal,damage=C_SocialQueue.GetGroupInfo(guid)
        local reason=QUICK_JOIN_ROLE_NOT_NEEDED
        self:SetDisabledRoles(not tank and reason,not heal and reason,not damage and reason)
        local warning=WillAcceptInviteRemoveQueues()
        self.QueueWarningText:SetShown(warning)
        self:SetHeight(ROLE_SELECTION_PROMPT_DEFAULT_HEIGHT+(warning and self.QueueWarningText:GetHeight()+8 or 0))
        StaticPopupSpecial_Show(self)
    end,
    OnAccept=function(self)
        if not C_SocialQueue.RequestToJoin(self.guid,self:GetSelectedRoles()) then UIErrorsFrame:AddMessage(QUICK_JOIN_FAILED,1,.1,.1,1) end
        StaticPopupSpecial_Hide(self)
    end,
    OnCancel=function(self) StaticPopupSpecial_Hide(self) end,
})
bind("JoinQueueButtonMixin",{
    OnClick=function(self) self:GetParent():JoinQueue() end,
    OnEnter=function(self)
        if not self.tooltip then return end
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        local color=NORMAL_FONT_COLOR
        GameTooltip:SetText(self.tooltip,color.r,color.g,color.b,1,true)
        GameTooltip:Show()
    end,
    OnLeave=function() GameTooltip:Hide() end,
})

-- SocialUISharedTemplates.lua provides the inherited action button behavior.
local action={}
function action:OnEnter() self:TryShowTooltip() end
function action:TryShowTooltip()
    if self:IsEnabled() then self:ShowTooltip() else self:ShowDisabledTooltip() end
end
function action:ShowDisabledTooltip() end
function action:ShowTooltip() TruncatedTooltipScript_OnEnter(self) end
function action:OnLeave() self:TryHideTooltip() end
function action:OnClick(...)
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    self:PerformClickAction(...)
end
function action:PerformClickAction() end
function action:TryHideTooltip()
    local tip=GetAppropriateTooltip()
    if tip:IsOwned(self) then tip:Hide() end
end
function action:RefreshEnabledState() self:SetEnabled(self:IsActionEnabled()) end
function action:IsActionEnabled() return true end
bind("SocialUIActionButtonMixin",action)
function action:ShowDisabledTooltip()
    if not self.tooltip then return end
    local tip=GetAppropriateTooltip()
    tip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_AddErrorLine(tip,self.tooltip,true)
    tip:Show()
end
bind("QuickJoinSocialViewJoinButtonMixin",action)
st.clientHooks=st.clientHooks or {}
for _,path in ipairs({"SocialUIActionButtonMixin.ShowDisabledTooltip","SocialUIActionButtonMixin.PerformClickAction",
    "QuickJoinSocialViewJoinButtonMixin.PerformClickAction"}) do st.clientHooks[path]=true end
local social={}
for k,v in pairs(panel) do social[k]=v end
for _,key in ipairs({"GetSocialUI","TriggerSocialUIEvent","SocialUIRequestToggleSideWindow","SocialUIRequestHideSideWindow"}) do
    social[key]=function(...) return SocialUISystemMixin[key](...) end
end
function social:OnLoad()
    QuickJoinMixin.OnLoad(self)
    self:RegisterEvent("SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED")
    self:InitializeActionButton()
    self:InitializeFilterBar()
end
function social:InitializeScrollBox() scroll(self,true) end
function social:InitializeActionButton()
    Mixin(self.ActionButton,QuickJoinSocialViewJoinButtonMixin)
    self.ActionButton.PerformClickAction=function() self:JoinQueue() end
    self.ActionButton:SetText(JOIN_QUEUE)
end
function social:InitializeFilterBar() self:SetFilterBarShown(false) end
function social:GetJoinButton() return self.ActionButton end
function social:OnEvent(event,...)
    QuickJoinMixin.OnEvent(self,event,...)
    if event=="SOCIAL_QUEUE_UPDATE" then self:RefreshCounter()
    elseif event=="SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED" then
        self:TriggerSocialUIEvent(SocialUIFrameMixin.Event.FeatureAvailabilityChanged)
    end
end
function social:RefreshCounter()
    self:TriggerSocialUIEvent(SocialUIFrameMixin.Event.TabCounterRefreshRequested,SocialUITabType.QuickJoin)
end
bind("QuickJoinSocialViewMixin",social)

-- QuickJoinToast.lua assigns GetConfig() directly to QUICK_JOIN_CONFIG on
-- load and config updates. Copy the captured values for unconfigured runs.
local captured=QUICK_JOIN_CONFIG
if captured then
    bind("C_SocialQueue",{GetConfig=function()
        local result={}
        for key,value in pairs(captured) do result[key]=value end
        return result
    end})
end
local function pvpPriority(c)
    if UnitHonorLevel("player")<c.THROTTLE_PVP_HONOR_THRESHOLD then return c.THROTTLE_PVP_PRIORITY_LOW end
    return c.THROTTLE_PVP_PRIORITY_NORMAL
end
local function queuePriority(queue)
    if not queue.eligible then return 0 end
    local data,c=queue.queueData,QUICK_JOIN_CONFIG
    local level=GetAverageItemLevel()
    if data.queueType=="lfglist" then
        local info=C_LFGList.GetSearchResultInfo(data.lfgListID)
        local activity=C_LFGList.GetActivityInfoTable(info.activityIDs[1],nil,info.isWarMode)
        if not activity or not activity.showQuickJoinToast then return 0 end
        if activity.ilvlSuggestion==0 then return c.THROTTLE_LFGLIST_PRIORITY_DEFAULT end
        local diff=level-activity.ilvlSuggestion
        if diff>=0 then return math.max(1,c.THROTTLE_LFGLIST_PRIORITY_ABOVE-diff*c.THROTTLE_LFGLIST_ILVL_SCALING_ABOVE) end
        return math.max(1,c.THROTTLE_LFGLIST_PRIORITY_BELOW+diff*c.THROTTLE_LFGLIST_ILVL_SCALING_BELOW)
    elseif data.queueType=="lfg" then
        local id=data.lfgIDs[1]
        local info={GetLFGDungeonInfo(id)}
        if not info[1] or info[15] then return 0 end
        if info[2]==TYPEID_RANDOM_DUNGEON then
            if GetRandomDungeonBestChoice()~=id or level>c.THROTTLE_DF_MAX_ITEM_LEVEL then return 1 end
            return c.THROTTLE_DF_BEST_PRIORITY
        elseif info[3]==LFG_SUBTYPEID_RAID then
            if level<info[20] then return 0 end
            return math.max(1,c.THROTTLE_RF_PRIORITY_ABOVE-(level-info[20])*c.THROTTLE_RF_ILVL_SCALING_ABOVE)
        elseif info[3]==LFG_SUBTYPEID_WORLDPVP then return pvpPriority(c) end
        return 1
    elseif data.queueType=="pvp" then return pvpPriority(c) end
end
bind(nil,{
    QuickJoinToast_GetPriorityFromQueue=queuePriority,
    QuickJoinToast_GetPriorityFromPlayers=function(players)
        local score=0
        for _,member in ipairs(players) do
            local guid=member.guid
            if C_BattleNet.GetGameAccountInfoByGUID(guid) or (C_FriendList.IsLegacyFriendSystemEnabled() and C_FriendList.IsFriend(guid)) then
                score=score+QUICK_JOIN_CONFIG.PLAYER_FRIEND_VALUE
            end
            if IsGuildMember(guid) then score=score+QUICK_JOIN_CONFIG.PLAYER_GUILD_VALUE end
        end
        return score
    end,
    QuickJoinToast_GetPriority=function(group,queues,players)
        local best=0
        for _,q in ipairs(queues) do
            if not group.displayedQueues[q.clientID] then best=math.max(best,QuickJoinToast_GetPriorityFromQueue(q)) end
        end
        if best==0 then return 0 end
        return best*QUICK_JOIN_CONFIG.QUEUE_MULTIPLIER+QuickJoinToast_GetPriorityFromPlayers(players)*QUICK_JOIN_CONFIG.PLAYER_MULTIPLIER
    end,
})
local group,throttle,toast={},{},{}
function group:Init(guid)
    self.guid,self.displayedQueues=guid,{}
    self:Update()
end
function group:DelayUntil(t) self.delayUntil=t end
function group:GetDelayUntil() return self.delayUntil end
function group:MarkAllAsDisplayed()
    self.displayedQueues={}
    for _,q in ipairs(C_SocialQueue.GetGroupQueues(self.guid) or {}) do self.displayedQueues[q.clientID]=true end
    self:Update()
end
function group:GetNewQueues()
    local fresh={}
    for index,q in ipairs(C_SocialQueue.GetGroupQueues(self.guid)) do
        if not self.displayedQueues[q.clientID] then
            q.tableIndex=index
            fresh[#fresh+1]=q
        end
    end
    table.sort(fresh,function(a,b)
        local x,y=QuickJoinToast_GetPriorityFromQueue(a),QuickJoinToast_GetPriorityFromQueue(b)
        if x==y then return a.tableIndex<b.tableIndex end
        return x>y
    end)
    return fresh
end
function group:Update()
    local allowed=C_SocialQueue.GetGroupInfo(self.guid)
    local queues=C_SocialQueue.GetGroupQueues(self.guid)
    local members=C_SocialQueue.GetGroupMembers(self.guid)
    self.suppressToast=true
    for _,m in ipairs(members or {}) do
        local club=m.clubId and C_Club.GetClubInfo(m.clubId)
        if not m.clubId or (club and club.socialQueueingEnabled) then self.suppressToast=false break end
    end
    self.priority=queues and members and allowed and QuickJoinToast_GetPriority(self,queues,members) or 0
    local seen={}
    if self.displayedQueues then
        for _,q in ipairs(queues or {}) do if self.displayedQueues[q.clientID] then seen[q.clientID]=true end end
    end
    self.displayedQueues=seen
end
function group:ShouldSuppressToast() return self.suppressToast end
function group:GetPriority() return self.priority end
bind("QuickJoinToastGroupMixin",group)
function throttle:Init()
    self.lastThreshold,self.lastUpdateTime=QUICK_JOIN_CONFIG.THROTTLE_INITIAL_THRESHOLD,GetTime()
end
function throttle:OnToastShown()
    self.lastThreshold=self:GetThresholdAtTime(GetTime())+QUICK_JOIN_CONFIG.THROTTLE_PRIORITY_SPIKE
    self.lastUpdateTime=GetTime()
end
function throttle:GetThresholdAtTime(t)
    local c=QUICK_JOIN_CONFIG
    return math.max(0,self.lastThreshold-(t-self.lastUpdateTime)*c.THROTTLE_PRIORITY_SPIKE/c.THROTTLE_DECAY_TIME)
end
function throttle:GetTimeOfThreshold(value)
    local c=QUICK_JOIN_CONFIG
    return self.lastUpdateTime+(self.lastThreshold-value)*c.THROTTLE_DECAY_TIME/c.THROTTLE_PRIORITY_SPIKE
end
bind("QuickJoinToastThrottleMixin",throttle)
function toast:OnLoad()
    QUICK_JOIN_CONFIG=C_SocialQueue.GetConfig()
    self.groups,self.groupsAwaitingDisplay,self.queuedUpdates={},{},{}
    if QUICK_JOIN_CONFIG then self.throttle=CreateAndInitFromMixin(QuickJoinToastThrottleMixin) end
    local system=ChatAlertFrame:AddAutoAnchoredSubSystem(self)
    ChatAlertFrame:SetSubSystemAnchorPriority(system,0)
    self.FriendCount:SetShadowOffset(1,1)
    self:UpdateDisplayedFriendCount()
    for _,guid in ipairs(C_SocialQueue.GetAllGroups(true)) do
        local item=CreateAndInitFromMixin(QuickJoinToastGroupMixin,guid)
        item:MarkAllAsDisplayed()
        self.groups[guid]=item
    end
    self:RegisterForInterfaceTransitions()
end
local events={"PVP_BRAWL_INFO_UPDATED","SOCIAL_QUEUE_UPDATE","SOCIAL_QUEUE_CONFIG_UPDATED","GROUP_JOINED","GROUP_LEFT"}
function toast:OnShow()
    for _,event in ipairs(events) do self:RegisterEvent(event) end
    self:RegisterForClicks("AnyUp")
    EventRegistry:TriggerEvent("QuickJoinToastButtonShown")
end
function toast:OnHide()
    for _,event in ipairs(events) do self:UnregisterEvent(event) end
    self:RegisterForClicks()
    self:ClearCachedQueueData()
end
function toast:OnEvent(event,first,second)
    if event=="SOCIAL_QUEUE_UPDATE" then self:ProcessOrQueueUpdate(first)
    elseif event=="SOCIAL_QUEUE_CONFIG_UPDATED" then
        QUICK_JOIN_CONFIG=C_SocialQueue.GetConfig()
        self.throttle=CreateAndInitFromMixin(QuickJoinToastThrottleMixin)
        self:ProcessQueuedUpdates()
        self:CheckShowToast()
    elseif event=="GROUP_JOINED" or event=="GROUP_LEFT" then
        self:ProcessOrQueueUpdate(second)
        if event=="GROUP_LEFT" then self:CheckShowToast() end
    elseif event=="PVP_BRAWL_INFO_UPDATED" and self.displayedToast and self:HasCachedQueueData() then
        local text=self:GetCurrentText(false)
        if self.ToastToToastAnim:IsPlaying() then
            self.pendingText=text
            self.Toast2.Text:SetText(text)
        else self.Toast.Text:SetText(text) end
    end
end
function toast:RegisterForInterfaceTransitions()
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterMKBInit(self,GenerateClosure(self.InitMKB,self))
    InputUtil.RegisterMKBUninit(self,GenerateClosure(self.UninitMKB,self))
end
function toast:InitMKB() self:SetShown(not C_GameRules.IsGameRuleActive(Enum.GameRule.IngameFriendsListDisabled)) end
function toast:UninitMKB() self:Hide() end
function toast:ProcessOrQueueUpdate(guid)
    if QUICK_JOIN_CONFIG then self:ProcessUpdate(guid) else self:QueueUpdate(guid) end
end
function toast:QueueUpdate(guid) self.queuedUpdates[#self.queuedUpdates+1]=guid end
function toast:ProcessQueuedUpdates()
    for _,guid in ipairs(self.queuedUpdates) do self:ProcessUpdate(guid) end
    self.queuedUpdates={}
end
function toast:ProcessUpdate(guid)
    local _,count=C_SocialQueue.GetGroupInfo(guid)
    if not count or count==0 then
        self.groups[guid],self.groupsAwaitingDisplay[guid]=nil,nil
        return
    end
    local item=self.groups[guid]
    if item then item:Update()
    else
        item=CreateAndInitFromMixin(QuickJoinToastGroupMixin,guid)
        self.groups[guid]=item
    end
    if item:GetPriority()>0 and not item:ShouldSuppressToast() then
        if not self.groupsAwaitingDisplay[guid] then
            self.groupsAwaitingDisplay[guid]=true
            C_GuildInfo.GuildRoster()
            item:DelayUntil(GetTime()+QUICK_JOIN_CONFIG.DELAY_DURATION)
        end
    else self.groupsAwaitingDisplay[guid]=nil end
    self:CheckShowToast()
    self.QueueCount:SetText(#C_SocialQueue.GetAllGroups(false))
end
function toast:SetToastDirection(right)
    self.isOnRight=right
    self:ModifyToastDirection(self.Toast,right)
    self:ModifyToastDirection(self.Toast2,right)
end
function toast:ModifyToastDirection(frame,right)
    local side,opposite,sign=right and "RIGHT" or "LEFT",right and "LEFT" or "RIGHT",right and -1 or 1
    frame:ClearAllPoints()
    if right then frame.Background:SetTexCoord(1,0,0,1) else frame.Background:SetTexCoord(0,1,0,1) end
    frame:SetPoint(side,self,opposite,-13*sign,-1)
    frame.Text:SetPoint(side,frame,side,15*sign,2)
end
function toast:UpdateDisplayedFriendCount()
    local _,online=BNGetNumFriends()
    local legacy=C_FriendList.IsLegacyFriendSystemEnabled() and C_FriendList.GetNumOnlineFriends() or 0
    self.FriendCount:SetText(online+legacy)
end
function toast:SetTimerFor(t)
    if not t then
        self.nextToastUpdateTime=nil
        if self.updateTimer then self.updateTimer:Cancel() self.updateTimer=nil end
    elseif not self.nextToastUpdateTime or t<=self.nextToastUpdateTime then
        if self.updateTimer then self.updateTimer:Cancel() end
        self.nextToastUpdateTime=t
        self.updateTimer=C_Timer.NewTimer(math.max(t-GetTime(),.001),function()
            self.nextToastUpdateTime=nil
            self:CheckShowToast()
        end)
    end
end
function toast:CheckShowToast()
    if not self.displayedToast then self:CheckDisplayToast() end
end
function toast:CheckDisplayToast(hide)
    local item,priority=self:GetHighestPriorityGroup()
    if item and self:ShouldDisplayGroup(item) then
        self:ShowToast(item,priority)
        self:SetTimerFor(nil)
        return
    end
    if hide and self.displayedToast then self:HideToast() end
    self:SetTimerFor(self:GetNextToastTime())
end
function toast:GetHighestPriorityGroup()
    local best,score,now=nil,0,GetTime()
    for guid in pairs(self.groupsAwaitingDisplay) do
        local item=self.groups[guid]
        if not item then GMError("Have a group guid, but not group?")
        elseif not item:GetDelayUntil() or item:GetDelayUntil()<=now then
            local value=item:GetPriority()
            if value>score then best,score=item,value end
        end
    end
    return best,score
end
function toast:ShouldSuppressAllToasts() return IsInGroup() or QUICK_JOIN_CONFIG.TOASTS_DISABLED end
function toast:GetNextToastTime()
    if self:ShouldSuppressAllToasts() then return nil end
    local nextTime
    for guid in pairs(self.groupsAwaitingDisplay) do
        local item=self.groups[guid]
        if not item then GMError("Have a group guid, but not group?")
        else
            local t=math.max(self.throttle:GetTimeOfThreshold(item:GetPriority()),item:GetDelayUntil() or 0)
            if not nextTime or t<nextTime then nextTime=t end
        end
    end
    return nextTime
end
function toast:ShouldDisplayGroup(item)
    if self:ShouldSuppressAllToasts() then return false end
    local score=item:GetPriority()
    return score>=self.throttle:GetThresholdAtTime(GetTime()) and score>=QUICK_JOIN_CONFIG.THROTTLE_MIN_THRESHOLD
end
function toast:ShowToast(item,priority)
    self.throttle:OnToastShown()
    self.ToastActiveAnim:Stop()
    self.oldToast,self.displayedToast=self.displayedToast,item
    local queues=C_SocialQueue.GetGroupQueues(item.guid)
    self.isLFGList=queues and queues[1] and queues[1].queueData.queueType=="lfglist"
    local text=self:GetCurrentText(true)
    if self.oldToast then
        self.Toast2.Text:SetText(text)
        self.pendingText=text
        self.ToastToToastAnim:Play()
    else
        self.Toast.Text:SetText(text)
        self.FriendToToastAnim:Play()
    end
    local width=self.Toast:GetWidth()
    self:SetHitRectInsets(self.isOnRight and -width or 0,self.isOnRight and 0 or -width,0,0)
    self:UpdateQueueIcon()
    PlaySound(SOUNDKIT.UI_71_SOCIAL_QUEUEING_TOAST)
    C_SocialQueue.SignalToastDisplayed(item.guid,priority)
end
function toast:HideToast()
    self:SetHitRectInsets(0,0,0,0)
    self.ToastActiveAnim:Stop()
    self.ToastToFriendAnim:Play()
end
function toast:OnClick(button)
    if KeybindFrames_InQuickKeybindMode() then self:QuickKeybindButtonOnClick(button)
    elseif self.displayedToast then
        ToggleQuickJoinPanel()
        local view=SocialUIControl and SocialUIControl.IsEnabled() and SocialUIFrame and SocialUIFrame.QuickJoinFrame or QuickJoinFrame
        view:SelectGroup(self.displayedToast.guid)
        view:ScrollToGroup(self.displayedToast.guid)
    elseif C_RecruitAFriend.IsSystemEnabled() and HelpTip:IsShowing(self,RAF_REWARD_TUTORIAL_TEXT) then ToggleRAFPanel()
    else ToggleFriendsFrame(FRIEND_TAB_FRIENDS) end
end
function toast:OnMouseDown()
    self.FriendsButton:SetAtlas("quickjoin-button-friendslist-down")
    self:UpdateQueueIcon()
end
function toast:OnMouseUp()
    self.FriendsButton:SetAtlas("quickjoin-button-friendslist-up")
    self:UpdateQueueIcon()
end
function toast:UpdateQueueIcon()
    if not self.displayedToast then return end
    local atlas="quickjoin-button-"..(self.isLFGList and "group" or "quickjoin")..(self:GetButtonState()=="PUSHED" and "-down" or "-up")
    self.QueueButton:SetAtlas(atlas)
    self.FlashingLayer:SetAtlas(atlas)
end
function toast:OnEnter()
    if KeybindFrames_InQuickKeybindMode() then return end
    if self.displayedToast then
        local guid=self.displayedToast.guid
        local queues=C_SocialQueue.GetGroupQueues(guid)
        if not queues then return end
        local known=SocialQueueUtil_HasRelationshipWithLeader(guid)
        GameTooltip:SetOwner(self.Toast,self.isOnRight and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
        SocialQueueUtil_SetTooltip(GameTooltip,SocialQueueUtil_GetHeaderName(guid),queues,true,known)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(SOCIAL_QUEUE_CLICK_TO_JOIN,GREEN_FONT_COLOR.r,GREEN_FONT_COLOR.g,GREEN_FONT_COLOR.b)
        GameTooltip:Show()
    elseif self:IsEnabled() then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip,MicroButtonTooltipText(SOCIAL_BUTTON,"TOGGLESOCIAL"))
        GameTooltip:Show()
    elseif self.disabledTooltip then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:AddLine(self.disabledTooltip,ERROR_COLOR.r,ERROR_COLOR.g,ERROR_COLOR.b)
        GameTooltip:Show()
    end
end
function toast:OnLeave() GameTooltip:Hide() end
function toast:HasCachedQueueData() return self.queues~=nil end
function toast:CachedQueueData() return self.queues end
function toast:SetCachedQueueData(queues) self.queues=queues end
function toast:ClearCachedQueueData() self:SetCachedQueueData(nil) end
function toast:GetCurrentText(update)
    local queues
    if update then
        queues=self.displayedToast:GetNewQueues()
        self:SetCachedQueueData(queues)
    else queues=self:CachedQueueData() end
    local data=queues[1].queueData
    local name=SocialQueueUtil_GetQueueName(data)
    local extra=#queues-1
    if extra==0 and data.lfgIDs then extra=#data.lfgIDs-1 end
    if extra>0 then name=string.format(QUICK_JOIN_TOAST_EXTRA_QUEUES,name,extra) end
    local pattern=data.queueType=="lfglist" and QUICK_JOIN_TOAST_LFGLIST_MESSAGE or QUICK_JOIN_TOAST_MESSAGE
    return string.format(pattern,SocialQueueUtil_GetHeaderName(self.displayedToast.guid),name)
end
function toast:ToastPulse()
    if GetTime()-self.displayedTime>QUICK_JOIN_CONFIG.TOAST_DURATION then self:CheckDisplayToast(true)
    else self.ToastActiveAnim:Play() end
end
function toast:FriendToToastFinished()
    self.displayedTime=GetTime()
    self.ToastActiveAnim:Play()
    self.displayedToast:MarkAllAsDisplayed()
end
function toast:ToastToToastFinished()
    self.displayedTime=GetTime()
    self.ToastActiveAnim:Play()
    self.Toast.Text:SetText(self.pendingText)
    self.Toast2.Text:SetText(nil)
    self.displayedToast:MarkAllAsDisplayed()
end
function toast:ToastToFriendFinished()
    self.displayedToast=nil
    self:CheckDisplayToast()
end
bind("QuickJoinToastMixin",toast)
