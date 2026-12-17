-- Forever Blizzard_RaidFrame/Mainline/RaidInfoFrameSocialView.lua.
local st,installed,era=...
if era or not rawget(_G,"SocialUIRaidInfoFrameMixin") then return end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_socialraid.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_SharedXML/SecureUIPanelTemplates.lua.
local fit={}
function fit:SetTextToFit(text)
    self:SetText(text)
    self:FitToText()
end
function fit:FitToText()
    local minWidth=self.fitTextCanWidthDecrease and 0 or self:GetWidth()
    self:SetWidth(math.max(minWidth,self:GetTextWidth()+(self.fitTextWidthPadding or 0)))
end
bind("UIButtonFitToTextBehaviorMixin",fit)
bind("SocialUIRaidInfoExtendMixin",fit)
local extend={}
function extend:OnShow() self:FitToText() end
function extend:OnClick()
    local f=self:GetParent()
    if f.selectedIndex and f.selectedIndex<=GetNumSavedInstances() then
        SetSavedInstanceExtend(f.selectedIndex,self.doExtend)
        RequestRaidInfo()
        f:UpdateScrollAndButtons()
    end
end
bind("SocialUIRaidInfoExtendMixin",extend)

local panel={}
local events={"PLAYER_ENTERING_WORLD","UPDATE_INSTANCE_INFO"}
function panel:OnLoad()
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("SocialUIRaidInfoContentFrameTemplate",GenerateClosure(self.InitButton,self))
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    NineSliceUtil.ApplyLayoutByName(self.Border,"Dialog")
    self.CloseButton:SetScript("OnClick",function()
        self:SocialUIRequestHideSideWindow(SocialUISideWindowType.RaidInfoFrame)
    end)
end
function panel:OnEvent(event)
    if event=="PLAYER_ENTERING_WORLD" then RequestRaidInfo()
    elseif event=="UPDATE_INSTANCE_INFO" then self:UpdateScrollAndButtons() end
end
function panel:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
    RequestRaidInfo()
    self:UpdateScrollAndButtons()
end
function panel:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,events)
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end
function panel:UpdateButtons()
    local b=self.ExtendButton
    if not C_RaidLocks.IsRaidLockExtendFeatureSupported() then b:Hide() return end
    if not self.selectedIndex or not self.selectedIsInstance then
        b:SetTextToFit(EXTEND_RAID_LOCK)
        b:Disable()
        return
    end
    local _,_,_,_,locked,extended,_,_,_,_,_,_,disabled=GetSavedInstanceInfo(self.selectedIndex)
    b:SetEnabled(not disabled)
    b.doExtend=not extended
    b:SetTextToFit(extended and UNEXTEND_RAID_LOCK or locked and EXTEND_RAID_LOCK or REACTIVATE_RAID_LOCK)
end
function panel:UpdateScrollAndButtons()
    local provider=CreateDataProvider()
    for i=1,GetNumSavedInstances() do provider:Insert({index=i,isInstance=true}) end
    for i=1,GetNumSavedWorldBosses() do provider:Insert({index=i}) end
    self.ScrollBox:SetDataProvider(provider,ScrollBoxConstants.RetainScrollPosition)
    self:UpdateButtons()
end
function panel:InitButton(b,data)
    local name,id,reset,locked,extended,difficulty
    if data.isInstance then
        local _
        name,id,reset,_,locked,extended,_,_,_,difficulty=GetSavedInstanceInfo(data.index)
    else
        local _
        name,_,reset=GetSavedWorldBossInfo(data.index)
        locked,extended,difficulty=true,false,RAID_INFO_WORLD_BOSS
    end
    if extended or locked then
        b.reset:SetText(SecondsToTime(reset,true,nil,3))
        b.name:SetText(name)
    else
        b.reset:SetText(DISABLED_FONT_COLOR:WrapTextInColorCode(RAID_INSTANCE_EXPIRES_EXPIRED))
        b.name:SetText(DISABLED_FONT_COLOR:WrapTextInColorCode(name))
    end
    b.difficulty:SetText(difficulty)
    b.extended:SetShown(extended)
    b.parent,b.instanceID=self,id
    self:SetButtonSelected(b,self.selectedIndex==data.index and self.selectedIsInstance==data.isInstance)
end
function panel:SetButtonSelected(b,selected) b:SetHighlightLocked(selected) end
bind("SocialUIRaidInfoFrameMixin",panel)

local row={}
function row:OnMouseDown()
    self.name:SetPoint("BOTTOMLEFT",self,"LEFT",7,-2)
    self.reset:SetPoint("BOTTOMRIGHT",self,"RIGHT",-3,-2)
end
function row:OnMouseUp()
    self.name:SetPoint("BOTTOMLEFT",self,"LEFT",5,0)
    self.reset:SetPoint("BOTTOMRIGHT",self,"RIGHT",-5,0)
end
function row:OnClick()
    if self.instanceID and IsModifiedClick("CHATLINK") then
        ChatFrameUtil.InsertLink(GetSavedInstanceChatLink(self:GetElementData().index))
        return
    end
    local f=self.parent
    local function highlight(index,instance,value)
        if not index then return end
        local b=f.ScrollBox:FindFrameByPredicate(function(_,data)
            return data.index==index and data.isInstance==instance
        end)
        if b then f:SetButtonSelected(b,value) end
    end
    local oldIndex,oldInstance=f.selectedIndex,f.selectedIsInstance
    local data=self:GetElementData()
    f.selectedIndex,f.selectedIsInstance=data.index,data.isInstance
    highlight(oldIndex,oldInstance,false)
    highlight(data.index,data.isInstance,true)
    f:UpdateButtons()
end
function row:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    local i=self:GetElementData().index
    if self.instanceID then GameTooltip:SetInstanceLockEncountersComplete(i)
    else GameTooltip:SetText((GetSavedWorldBossInfo(i))) end
    GameTooltip:Show()
end
function row:OnLeave() GameTooltip:Hide() end
bind("SocialUIRaidInfoContentFrameMixin",row)

-- Blizzard_FrameXMLUtil/PartyUtil.lua counts players without a role as damage.
bind(nil,{GetGroupMemberCountsForDisplay=function()
    local roles=GetGroupMemberCounts()
    roles.DAMAGER,roles.NOROLE=roles.DAMAGER+roles.NOROLE,0
    return roles
end})

-- Blizzard_RaidFrame/Mainline/RaidFrameSocialView.lua.
bind("RaidFrameSocialClassTypeMixin",{OnLoad=function(self) self.Icon:SetAtlas(self.iconAtlas) end})
local assistEvents={"GROUP_ROSTER_UPDATE","PARTY_LEADER_CHANGED"}
local assist={}
function assist:OnClick()
    PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    C_PartyInfo.SetEveryoneIsAssistant(self:GetChecked())
end
function assist:OnShow()
    FrameUtil.RegisterFrameForEvents(self,assistEvents)
    self:UpdateAvailable()
end
function assist:OnHide() FrameUtil.UnregisterFrameForEvents(self,assistEvents) end
function assist:OnEvent() self:UpdateAvailable() end
function assist:UpdateAvailable()
    self:SetChecked(IsEveryoneAssistant())
    self:SetEnabled(UnitIsGroupLeader("player"))
    local color=self:IsEnabled() and NORMAL_FONT_COLOR or GRAY_FONT_COLOR
    self.AllText:SetText(color:WrapTextInColorCode(ALL_ASSIST_LABEL_SHORT))
end
function assist:OnEnter() self:ShowTooltip() end
function assist:ShowTooltip()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_AddNormalLine(GameTooltip,ALL_ASSIST_DESCRIPTION,true)
    if not self:IsEnabled() then GameTooltip_AddErrorLine(GameTooltip,ALL_ASSIST_NOT_LEADER_ERROR,true) end
    GameTooltip:Show()
end
function assist:OnLeave() self:HideTooltip() end
assist.HideTooltip=row.OnLeave
bind("RaidFrameSocialAllAssistMixin",assist)
local info={}
function info:OnShow()
    self:RegisterEvent("UPDATE_INSTANCE_INFO")
    self:UpdateEnabledState()
end
function info:OnHide() self:UnregisterEvent("UPDATE_INSTANCE_INFO") end
function info:OnEvent() self:UpdateEnabledState() end
function info:UpdateEnabledState() self:SetEnabled(GetNumSavedInstances()+GetNumSavedWorldBosses()>0) end
function info:OnClick() self:SocialUIRequestToggleSideWindow(SocialUISideWindowType.RaidInfoFrame) end
bind("SocialRaidInfoMixin",info)

local group={}
function group:CreatePlayer(owner,i,rank,role,name,level,class,file,subgroup,online,dead)
    local p=self.playerPool:Acquire()
    owner.players[#owner.players+1]=p
    p.layoutIndex=#owner.players
    self.numPlayers=self.numPlayers+1
    p.LeaderIcon.Icon:SetAtlas(rank==1 and "friends-icon-raidAssist" or "friends-icon-raidLead",TextureKitConstants.UseAtlasSize)
    p.LeaderIcon:SetShown(rank>0)
    p.LeaderIcon.tooltipText=rank==1 and RAID_ASSISTANT or RAID_LEADER
    p.hasRoleIcon=role=="MAINTANK" or role=="MAINASSIST"
    if p.hasRoleIcon then
        p.RoleIcon.Icon:SetAtlas(role=="MAINTANK" and "RaidFrame-Icon-MainTank" or "RaidFrame-Icon-MainAssist")
        p.RoleIcon.tooltipText=role=="MAINTANK" and MAIN_TANK or MAIN_ASSIST
    else p.RoleIcon.tooltipText=nil end
    p.CharacterName:SetText(name or UNKNOWN)
    p.CharacterLevel:SetText(level and level>0 and level or "")
    p.CharacterClass:SetText(class or "")
    local color=not online and GRAY_FONT_COLOR or dead and RED_FONT_COLOR or RAID_CLASS_COLORS[file] or NORMAL_FONT_COLOR
    for _,label in ipairs({p.CharacterName,p.CharacterLevel,p.CharacterClass}) do label:SetTextColor(color:GetRGB()) end
    p.id,p.unit,p.name,p.subgroup,p.raidFrame=i,"raid"..i,name,subgroup,owner
    p:UpdateReadyCheck()
    p:Show()
end
bind("RaidFrameSocialGroupMixin",group)

local roster={}
local rosterEvents={"RAID_ROSTER_UPDATE","GROUP_ROSTER_UPDATE","PARTY_LEADER_CHANGED","PARTY_LFG_RESTRICTED",
    "PLAYER_ROLES_ASSIGNED","UNIT_CONNECTION","UNIT_LEVEL","READY_CHECK","READY_CHECK_CONFIRM","READY_CHECK_FINISHED"}
local availability="SOCIAL_UI_RAID_LIST_SYSTEM_STATUS_UPDATED"
function roster:OnLoad()
    self.groupPool=CreateFramePool("Frame",self.GroupsFrame,"RaidFrameSocialGroupTemplate")
    self.groups={}
    self:RegisterEvent(availability)
    self.ConvertToRaidButton:SetScript("OnClick",function() C_PartyInfo.ConvertToRaid() end)
end
function roster:OnShow()
    FrameUtil.RegisterFrameForEvents(self,rosterEvents)
    RequestRaidInfo()
    self:UpdateContents()
end
function roster:OnHide() FrameUtil.UnregisterFrameForEvents(self,rosterEvents) end
function roster:OnEvent(event)
    if event=="READY_CHECK" or event=="READY_CHECK_CONFIRM" then self:UpdateReadyChecks()
    elseif event=="READY_CHECK_FINISHED" then self:FinishReadyChecks()
    elseif event==availability then self:TriggerSocialUIEvent(SocialUIFrameMixin.Event.FeatureAvailabilityChanged)
    else
        for _,e in ipairs(rosterEvents) do if event==e then self:UpdateContents() return end end
    end
end
local function resetPlayer(pool,p)
    Pool_HideAndClearAnchors(pool,p)
    p.ReadyCheck:SetScript("OnUpdate",nil)
    p.ReadyCheck:SetAlpha(1)
    p.ReadyCheck:Hide()
    p:RefreshDragVisual()
end
function roster:MakeGroupFactoryFunction()
    return function(i)
        local g=self.groupPool:Acquire()
        g.id=i
        g.GroupNumberText:SetText(GROUP_NUMBER:format(i))
        if not g.playerPool then
            g.playerPool=CreateSecureFramePool("BUTTON",g.PlayersFrame,"RaidFrameSocialPlayerTemplate",resetPlayer)
        end
        g.numPlayers=0
        self.groups[#self.groups+1]=g
        g:Show()
        return g
    end
end
function roster:UpdateContents()
    self.players={}
    for _,g in ipairs(self.groups) do g.playerPool:ReleaseAll() end
    self.groupPool:ReleaseAll()
    self.groups={}
    local raid=IsInRaid()
    for _,f in ipairs(self.NoRaid) do f:SetShown(not raid) end
    for _,f in ipairs(self.YesRaid) do f:SetShown(raid) end
    if not raid then
        local allowed=C_PartyInfo.AllowedToDoPartyConversion(true)
        self.ConvertToRaidButton:SetEnabled(allowed)
        return
    end
    local layout=AnchorUtil.CreateGridLayout(GridLayoutMixin.Direction.TopLeftToBottomRight,2,5,6)
    local start=AnchorUtil.CreateAnchor("TOPLEFT",self.GroupsFrame,"TOPLEFT",9,-7)
    AnchorUtil.GridLayoutFactoryByCount(self:MakeGroupFactoryFunction(),NUM_RAID_GROUPS,start,layout)
    for i=1,math.min(MAX_RAID_MEMBERS,GetNumGroupMembers()) do
        local name,rank,id,level,class,file,_,online,dead,role=GetRaidRosterInfo(i)
        local g=self.groups[id]
        if g and g.numPlayers<5 then g:CreatePlayer(self,i,rank,role,name,level,class,file,id,online,dead) end
    end
    for _,g in ipairs(self.groups) do g.PlayersFrame:Layout() end
    local roles=GetGroupMemberCountsForDisplay()
    self.TankFrame.Count:SetText(roles.TANK)
    self.HealerFrame.Count:SetText(roles.HEALER)
    self.DamagerFrame.Count:SetText(roles.DAMAGER)
end
function roster:UpdateReadyChecks()
    for _,p in ipairs(self.players) do p:UpdateReadyCheck() end
end
function roster:FinishReadyChecks()
    for _,p in ipairs(self.players) do p:FinishReadyCheck() end
end
bind("RaidFrameSocialMixin",roster)

local player={OnLeave=row.OnLeave}
function player:OnEnter() UnitFrame_UpdateTooltip(self) end
function player:OnClick(button,down)
    if button=="RightButton" then
        if self.id and self.name then UnitPopup_OpenMenu("RAID",{unit=self.unit,name=self.name}) end
    else SecureUnitButton_OnClick(self,button,down) end
end
function player:RefreshDragVisual()
    local moving=self:IsDragging()
    self.Background:SetShown(not moving)
    self.DragBackground:SetShown(moving)
end
function player:UpdateReadyCheck()
    local status=GetReadyCheckStatus(self.unit)
    if not status then
        self.ReadyCheck:Hide()
        self.RoleIcon:SetShown(self.hasRoleIcon)
        return
    end
    self.RoleIcon:Hide()
    if status=="ready" or status=="notready" then ReadyCheck_Confirm(self.ReadyCheck,status=="ready" and 1 or 0)
    else ReadyCheck_Start(self.ReadyCheck) end
end
function player:FinishReadyCheck()
    if self.ReadyCheck:IsShown() then
        ReadyCheck_Finish(self.ReadyCheck,DEFAULT_READY_CHECK_STAY_TIME,1.5,self.UpdateReadyCheck,self)
    end
end
local function canMove() return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") end
function player:OnDragStart()
    if not canMove() then return end
    self:StartMoving()
    self:RefreshDragVisual()
end
function player:OnDragStop()
    if not canMove() then return end
    self:StopMovingOrSizing()
    self:RefreshDragVisual()
    for _,other in ipairs(self.raidFrame.players) do
        if other:IsMouseOver() and self.id~=other.id and self.subgroup~=other.subgroup then
            SwapRaidSubgroup(self.id,other.id)
            return
        end
    end
    for _,g in ipairs(self.raidFrame.groups) do
        if g:IsMouseOver() and self.subgroup~=g.id and g.numPlayers<5 then
            SetRaidSubgroup(self.id,g.id)
            return
        end
    end
    C_Timer.After(.1,function() self.raidFrame:UpdateContents() end)
end
bind("RaidFrameSocialPlayerMixin",player)
local icon={OnLeave=assist.OnLeave,HideTooltip=row.OnLeave}
function icon:OnEnter() self:TryShowTooltip() end
function icon:TryShowTooltip()
    if not self.tooltipText then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_AddNormalLine(GameTooltip,self.tooltipText)
    GameTooltip:Show()
end
bind("RaidFrameSocialPlayerRoleIconMixin",icon)
