-- Blizzard_SocialUI/Mainline and Blizzard_SocialUIShared/SocialUIControl.
local st,installed,era=...
if era or not rawget(_G,"SocialUIFrameMixin") then return end
local function bind(name,methods,dst)
    dst=dst or (name and _G[name] or _G)
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and dst[key]==st.generated[path] then
            dst[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_socialframe.lua"
            installed[#installed+1]=path
        end
    end
end
function st.setupSocialUIFrame(f)
    f:Hide()
    f:SetSize(410,675)
    f.portraitIcon="Interface\\FriendsFrame\\Battlenet-Portrait"
    Mixin(f,PortraitFrameMixin,CallbackRegistrantMixin,SocialUIFrameMixin)
    for _,script in ipairs({"OnShow","OnHide","OnEvent"}) do f:SetScript(script,f[script]) end
    -- The census also sees dynamically created children. Let the template build
    -- the queue view so its scripts and scroll bindings run on first use.
    if C_SocialQueue.IsSystemSupported() then
        local q=CreateFrame("Frame",nil,f,"QuickJoinSocialViewTemplate")
        q:SetPoint("TOPLEFT",f.BattleNetBar,"BOTTOMLEFT",0,5)
        q:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-2,2)
        q:Hide()
        f.QuickJoinFrame=q
    end
    f:OnLoad()
end

local control={}
function control.IsEnabled() return C_SocialUI.IsSystemEnabled() and SocialUIFrame~=nil end
function control.Toggle()
    if C_Glue.IsOnGlueScreen() then SocialUIFrame:SetShown(not SocialUIFrame:IsShown())
    else ToggleUIPanel(SocialUIFrame) end
end
function control.Hide()
    if not SocialUIFrame:IsShown() then return end
    if C_Glue.IsOnGlueScreen() then SocialUIFrame:Hide() else HideUIPanel(SocialUIFrame) end
end
function control.OpenToTab(id) SocialUIFrame:TriggerEvent(SocialUIFrameMixin.Event.OpenToTabRequested,id) end
local function closeInstead(id,same)
    return SocialUIFrame:IsShown() and (same or not SocialUIFrame:GetDataForAvailableTab(id))
end
function control.ToggleToTab(id)
    if closeInstead(id,SocialUIFrame:GetSelectedTab()==id) then SocialUIControl.Toggle()
    else SocialUIControl.OpenToTab(id) end
end
function control.ToggleToTabAndSideWindow(id,side)
    if closeInstead(id,SocialUIFrame:GetSelectedTab()==id and SocialUIFrame:GetActiveSideWindowType()==side) then
        SocialUIControl.Toggle()
    else SocialUIFrame:TriggerEvent(SocialUIFrameMixin.Event.OpenToTabAndSideWindowRequested,id,side) end
end
bind("SocialUIControl",control)
bind(nil,{ToggleSocialUI=function() if SocialUIControl.IsEnabled() then SocialUIControl.Toggle() end end})

local tab={}
function tab:OnLoad()
    SidePanelTabButtonMixin.OnLoad(self)
    self:InitializeCounterAnchoring()
end
function tab:InitializeCounterAnchoring()
    local x=self:GetIconAnchorOffsetsForTabArt()
    self.Count:ClearAllPoints()
    self.Count:SetPoint("BOTTOM",x,6)
end
function tab:Initialize(data)
    if not data then return end
    self.tabData=data
    self.tooltipText=HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(data.tabName)
    self.activeAtlas,self.inactiveAtlas=data.iconAtlas,data.iconInactiveAtlas or data.iconAtlas
    self:SetChecked(false)
    self:RefreshCounter()
    self:RefreshEnabledState()
end
function tab:Reset()
    self.tabData,self.tooltipText,self.activeAtlas,self.inactiveAtlas,self.activeHelpTipSystem=nil,nil,nil,nil,nil
    self:SetChecked(false)
    self:SetTabGlowAnimationPlaying(false)
    self:SetCount(nil)
    self:SetTabEnabled(true)
end
function tab:RefreshEnabledState()
    if self.tabData and self.tabData.GetEnabledState then self:SetTabEnabled(self.tabData.GetEnabledState())
    else self:SetTabEnabled(true) end
end
function tab:SetTabEnabled(enabled,reason)
    self:SetEnabled(enabled)
    self.disabledReason=not enabled and reason or nil
    self:RefreshVisualsForEnabledState()
end
function tab:RefreshVisualsForEnabledState() self.Icon:SetDesaturated(not self:IsEnabled()) end
function tab:OnEnter() self:ShowTooltip() end
function tab:ShowTooltip()
    local tip=GetAppropriateTooltip()
    tip:SetOwner(self,"ANCHOR_RIGHT",-4,-4)
    tip:SetText(self.tooltipText)
    if self.disabledReason then GameTooltip_AddErrorLine(tip,self.disabledReason) end
    tip:Show()
end
function tab:OnLeave() SidePanelTabButtonMixin.OnLeave(self) end
function tab:OnMouseDown(button) if self:IsEnabled() then SidePanelTabButtonMixin.OnMouseDown(self,button) end end
function tab:OnMouseUp(button,inside) if self:IsEnabled() then SidePanelTabButtonMixin.OnMouseUp(self,button,inside) end end
function tab:GetFinalIconAnchorOffsets()
    local x,y=self:GetIconAnchorOffsetsForTabArt()
    return x,y+(self.Count:IsShown() and 5 or 0)
end
function tab:RefreshCounter()
    local count=self.tabData and self.tabData.countGenerator
    self:SetCount(count and count())
end
function tab:SetCount(count)
    local visible=count and count>0
    self.Count:SetShown(visible)
    self.Count:SetText(visible and AbbreviateNumbers(count) or "")
    self:RefreshIconAnchoring()
end
function tab:RefreshIconAnchoring() self.Icon:SetPoint("CENTER",self:GetFinalIconAnchorOffsets()) end
bind("SocialUITabMixin",tab)

local F={}
function F:OnLoad()
    self:InitializeCallbackEventSystem()
    self:InitializeAnchoringForGameContext()
    self:InitializeFrameVisuals()
    self:InitializeTabSystem()
    self:InitializeSideWindows()
    self:TryInitializeUIPanelRegistration()
end
local event="SOCIAL_UI_SYSTEM_STATUS_UPDATED"
function F:OnShow()
    CallbackRegistrantMixin.OnShow(self)
    self:RegisterEvent(event)
    self:Reset()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
end
function F:OnHide()
    CallbackRegistrantMixin.OnHide(self)
    self:UnregisterEvent(event)
    self:CleanUp()
    PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
end
function F:OnEvent(name) if name==event then self:Reset() end end
function F:SetBestTopLevelParent() self:SetParent(GetAppropriateTopLevelParent()) end
function F:InitializeCallbackEventSystem()
    CallbackRegistryMixin.OnLoad(self)
    for _,key in ipairs({"OpenToTabAndSideWindowRequested","OpenToTabRequested","TabGlowRequested"}) do
        self:AddStaticEventMethod(self,SocialUIFrameMixin.Event[key],self["On"..key])
    end
    for _,key in ipairs({"FeatureAvailabilityChanged","SideWindowHideRequested","SideWindowShowRequested","TabCounterRefreshRequested"}) do
        self:AddDynamicEventMethod(self,SocialUIFrameMixin.Event[key],self["On"..key])
    end
end
function F:InitializeAnchoringForGameContext()
    self:SetBestTopLevelParent()
    if C_Glue.IsOnGlueScreen() then self:ClearAllPoints(); self:SetPoint("TOPLEFT",50,-50) end
end
function F:InitializeFrameVisuals()
    self.TopTileStreaks:Hide()
    self.Bg:SetColorTexture(BLACK_FONT_COLOR:GetRGBA())
    self:SetPortraitToAsset(self.portraitIcon)
end
function F:InitializeTabSystem()
    self.socialTabPool=CreateFramePool("BUTTON",self,"SocialUITabTemplate",function(pool,t)
        t:Reset()
        Pool_HideAndClearAnchors(pool,t)
    end)
    self:InitializeTabDefinitions()
    self.availableTabData,self.glowingTabTypes={},{}
    self.selectedTab,self.lastSelectedTabType,self.deferredOpenTabType,self.deferredSideWindowType=nil,nil,nil,nil
end
local function supported(data) return not data.IsSupported or data.IsSupported() end
local function enabled(data) return not data.GetEnabledState or data.GetEnabledState() end
function F:InitializeTabDefinitions()
    local ids=SocialUITabType
    self.tabDefinitions={}
    local function define(order,key,label,icon,template,parent,provider,system)
        local id=ids[key]
        local atlas="friends-icon-tab-"..icon
        local data={tabOrder=order,tabType=id,socialSystem=Enum.SocialSystemType[system or key],
            tabName=label,iconAtlas=atlas,iconInactiveAtlas=atlas.."-inactive",
            contentFrameTemplate=template,contentFrameParentKey=parent,
            IsSupported=provider.IsSystemSupported,IsAvailable=provider.IsSystemEnabled,
            contentFrameSetupCallback=SocialUIContactsFrameInitializeAADC}
        if provider==C_BattleNet then
            data.IsSupported,data.IsAvailable=provider.IsBattleNetFriendsListSupported,provider.IsBattleNetFriendsListEnabled
        end
        self.tabDefinitions[id]=data
        return data
    end
    define(1,"Friends",SOCIAL_UI_FRIENDS_TAB_NAME,"friends","FriendsListSocialViewTemplate","FriendsList",C_BattleNet)
    define(2,"RecentAllies",SOCIAL_UI_RECENT_ALLIES_TAB_NAME,"recentallies","RecentAlliesSocialViewTemplate","RecentAlliesList",C_RecentAllies)
    local quick=define(3,"QuickJoin",SOCIAL_UI_QUICK_JOIN_TAB_NAME,"quickjoin","QuickJoinSocialViewTemplate","QuickJoinFrame",C_SocialQueue)
    quick.countGenerator=function() return #C_SocialQueue.GetAllGroups() end
    quick.helpTipGenerator=function()
        local flag=LE_FRAME_TUTORIAL_FRIENDS_LIST_QUICK_JOIN
        if #C_SocialQueue.GetAllGroups(false,false)<=1 or GetCVarBitfield("closedInfoFrames",flag) then return end
        return {text=SOCIAL_QUICK_JOIN_TAB_HELP_TIP,buttonStyle=HelpTip.ButtonStyle.Close,cvarBitfield="closedInfoFrames",
            bitfieldFlag=flag,targetPoint=HelpTip.Point.RightEdgeCenter,system="quickJoinIntroduction"}
    end
    define(4,"FriendRequests",SOCIAL_UI_FRIEND_REQUESTS_TAB_NAME,"friendRequest","FriendRequestsListSocialViewTemplate","FriendRequestsList",C_BattleNet,"Friends")
    local recruit=define(5,"RecruitAFriend",SOCIAL_UI_RECRUIT_A_FRIEND_TAB_NAME,"recruitFriends","RecruitAFriendFrameSocialViewTemplate","RecruitAFriendFrame",C_RecruitAFriend)
    recruit.contentFrameSetupCallback=RecruitAFriendFrameSocialViewInitializeAADC
    local raid=define(6,"RaidList",SOCIAL_UI_RAID_TAB_NAME,"raid","RaidFrameSocialTemplate","RaidFrame",C_PartyInfo)
    raid.IsSupported,raid.IsAvailable=C_PartyInfo.IsRaidListSupported,C_PartyInfo.IsRaidListEnabled
    raid.contentFrameSetupCallback=nil
    raid.sideWindows={{sideWindowType=SocialUISideWindowType.RaidInfoFrame,template="SocialUIRaidInfoFrameTemplate",key="RaidInfoFrame"}}
    raid.GetEnabledState=function()
        if DifficultyUtil.InStoryRaid() then return false,DIFFICULTY_LOCKED_REASON_STORY_RAID end
        return true,nil
    end
    self:CreateContentFramesForSupportedTabs()
end
local function child(self,key,template,content)
    if not self[key] then
        local frame=CreateFrame("Frame",nil,self,template)
        if content then
            frame:SetPoint("TOPLEFT",self.BattleNetBar,"BOTTOMLEFT",0,5)
            frame:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",-2,2)
        end
        frame:Hide()
        self[key]=frame
    end
    return self[key]
end
function F:CreateContentFramesForSupportedTabs()
    for _,data in pairs(self.tabDefinitions) do
        if supported(data) and data.contentFrameTemplate and data.contentFrameParentKey then
            data.contentFrame=child(self,data.contentFrameParentKey,data.contentFrameTemplate,true)
        end
    end
end
function F:Reset()
    if not C_SocialUI.IsSystemEnabled() then HideUIPanel(self); return end
    self:ResetTabs()
    self:TryHideActiveSideWindowForUnavailableTab()
    local id=self:ConsumeDeferredOpenTab()
    if self:GetDataForAvailableTab(id) then self:SelectTab(id) else self:SelectBestDefaultTab() end
    local side=self:ConsumeDeferredSideWindow()
    if side then self:ShowSideWindow(side) end
    self:TryShowTabHelpTips()
end
function F:CleanUp() self:HideActiveSideWindow(); self:ClearAllTabs() end
function F:ResetTabs() self:ClearAllTabs(); self:RefreshTabs() end
function F:ClearSelectedTab() self:SelectTab(nil) end
function F:FilterAvailableTabData(source)
    local result={}
    for _,data in pairs(source) do if supported(data) and data.IsAvailable() then result[#result+1]=data end end
    return result
end
function F:SortTabData(data)
    table.sort(data,function(a,b)
        if a.tabOrder~=b.tabOrder then return a.tabOrder<b.tabOrder end
        return strcmputf8i(a.tabName,b.tabName)<0
    end)
end
function F:GenerateAvailableTabData()
    local data=self:FilterAvailableTabData(self.tabDefinitions)
    self:SortTabData(data)
    return data
end
function F:RefreshAvailableTabData() self.availableTabData=self:GenerateAvailableTabData() end
function F:RefreshTabs()
    self:RefreshAvailableTabData()
    self.socialTabPool:ReleaseAll()
    local previous
    for _,data in ipairs(self.availableTabData) do
        local t,new=self.socialTabPool:Acquire()
        t:Initialize(data)
        if new then t:SetScript("OnClick",function(button) self:SelectTab(button.tabData.tabType) end) end
        if previous then t:SetPoint("TOPLEFT",previous,"BOTTOMLEFT",0,-3)
        else t:SetPoint("TOPLEFT",self,"TOPRIGHT",0,-122) end
        t:Show()
        previous=t
    end
end
function F:ClearAllTabs()
    self:HideActiveTabHelpTips()
    self:ClearSelectedTab()
    self.socialTabPool:ReleaseAll()
    wipe(self.availableTabData)
end
function F:TryShowTabHelpTips()
    for t in self:EnumerateTabs() do
        local info=t.tabData.helpTipGenerator and t.tabData.helpTipGenerator()
        if info then HelpTip:Show(self,info,t); t.activeHelpTipSystem=info.system end
    end
end
function F:HideActiveTabHelpTips()
    for t in self:EnumerateTabs() do
        if t.activeHelpTipSystem then HelpTip:HideAllSystem(t.activeHelpTipSystem); t.activeHelpTipSystem=nil end
    end
end
function F:EnumerateTabs() return self.socialTabPool:EnumerateActive() end
function F:SetDeferredOpenTab(id) self.deferredOpenTabType=id end
function F:ConsumeDeferredOpenTab()
    local id=self.deferredOpenTabType
    self.deferredOpenTabType=nil
    return id
end
function F:SetDeferredSideWindow(id) self.deferredSideWindowType=id end
function F:ConsumeDeferredSideWindow()
    local id=self.deferredSideWindowType
    self.deferredSideWindowType=nil
    return id
end
function F:OnOpenToTabAndSideWindowRequested(id,side)
    if self:IsShown() then self:SelectTab(id); self:ShowSideWindow(side); return end
    self:SetDeferredOpenTab(id)
    self:SetDeferredSideWindow(side)
    ToggleSocialUI()
end
function F:OnFeatureAvailabilityChanged() self:Reset() end
function F:OnOpenToTabRequested(id)
    if self:IsShown() then self:SelectTab(id); return end
    self:SetDeferredOpenTab(id)
    ToggleSocialUI()
end
function F:SelectBestDefaultTab() self:SelectTab(self:GetBestDefaultTabType()) end
function F:GetBestDefaultTabType()
    local data=self:GetDataForAvailableTab(self.lastSelectedTabType)
    if data and enabled(data) then return self.lastSelectedTabType end
    return self:GetFirstEnabledTabType()
end
function F:GetFirstEnabledTabType()
    for _,data in ipairs(self.availableTabData) do if enabled(data) then return data.tabType end end
    return nil
end
function F:ClearLastSelectedTab() self.lastSelectedTabType=nil end
function F:SelectTab(id)
    if (id~=nil and not self:GetDataForAvailableTab(id)) or self.selectedTab==id then return end
    self.selectedTab=id
    if id~=nil then self.lastSelectedTabType=id end
    self:OnNewTabSelected()
end
function F:OnNewTabSelected() self:RefreshContentFrame(); self:RefreshVisuals() end
function F:RefreshContentFrame()
    local data=self:GetSelectedTabData()
    if data and data.contentFrameSetupCallback then data.contentFrameSetupCallback(data) end
    self:SetActiveContentFrame(data and data.contentFrame)
end
function F:SetActiveContentFrame(frame)
    for _,data in pairs(self.tabDefinitions) do
        if data.contentFrame then data.contentFrame:SetShown(data.contentFrame==frame) end
    end
    self.activeContentFrame=frame
end
function F:RefreshTabStates()
    for t in self:EnumerateTabs() do
        local id=t.tabData and t.tabData.tabType
        t:SetChecked(id==self.selectedTab)
        if id==self.selectedTab then self:ClearTabTypeGlowing(id) end
        t:SetTabGlowAnimationPlaying(self:IsTabTypeGlowing(id))
    end
end
function F:GetTabByType(id)
    for t in self:EnumerateTabs() do if t.tabData and t.tabData.tabType==id then return t end end
    return nil
end
function F:OnTabGlowRequested(id)
    if id==self:GetSelectedTab() then return end
    self:SetTabTypeGlowing(id)
    local t=self:GetTabByType(id)
    if t then t:SetTabGlowAnimationPlaying(true) end
end
function F:SetTabTypeGlowing(id) self.glowingTabTypes[id]=true end
function F:ClearTabTypeGlowing(id) self.glowingTabTypes[id]=nil end
function F:ClearAllTabTypeGlowing() wipe(self.glowingTabTypes) end
function F:IsTabTypeGlowing(id) return id and self.glowingTabTypes[id] or false end
function F:OnTabCounterRefreshRequested(id)
    local t=self:GetTabByType(id)
    if t then t:RefreshCounter() end
end
function F:RefreshVisuals() self:RefreshTabStates(); self:RefreshTitle() end
function F:RefreshTitle() self:SetTitle(self:GetTitleForSelectedTab() or "") end
function F:GetTitleForSelectedTab()
    local data=self:GetSelectedTabData()
    return data and data.tabName
end
function F:GetSelectedTabData() return self:GetDataForAvailableTab(self:GetSelectedTab()) end
function F:GetSelectedTab() return self.selectedTab end
function F:GetDataForAvailableTab(id)
    if not id or not self.availableTabData then return nil end
    for _,data in ipairs(self.availableTabData) do if data.tabType==id then return data end end
    return nil
end
function F:GetTabDefinition(id) return self.tabDefinitions[id] end
function F:InitializeSideWindows()
    self.activeSideWindowType=nil
    self.sideWindowFrames,self.sideWindowToLinkedTabType={},{}
    for _,key in ipairs({"BattleNetBroadcastFrame","BattleNetUnavailableNoticeFrame","IgnoreListFrame"}) do
        self.sideWindowFrames[SocialUISideWindowType[key]]=self[key]
    end
    for _,data in pairs(self.tabDefinitions) do
        if supported(data) and data.sideWindows then
            for _,spec in ipairs(data.sideWindows) do
                self.sideWindowFrames[spec.sideWindowType]=child(self,spec.key,spec.template)
                self.sideWindowToLinkedTabType[spec.sideWindowType]=data.tabType
            end
        end
    end
    self:InitializeSideWindowAnchoring()
end
function F:InitializeSideWindowAnchoring()
    local width=SocialUIFrameMixin:GetTabColumnWidth()
    for _,frame in pairs(self.sideWindowFrames) do
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT",self,"TOPRIGHT",width,0)
    end
end
function F:TryInitializeUIPanelRegistration()
    if not C_Glue.IsOnGlueScreen() then
        RegisterUIPanel(self,{area="left",pushable=1,whileDead=1,extraWidthFunc=SocialUIFrameMixin.GetPanelExtraWidth})
    end
end
function F:GetSideWindowFrame(id) return self.sideWindowFrames[id] end
function F:OnSideWindowShowRequested(id) self:ShowSideWindow(id) end
function F:OnSideWindowHideRequested() self:HideActiveSideWindow() end
function F:ShowSideWindow(id)
    if self.activeSideWindowType==id or not self:IsSideWindowAllowedByLinkedTab(id) then return end
    local frame=self:GetSideWindowFrame(id)
    if not frame then return end
    self:HideActiveSideWindow()
    self.activeSideWindowType=id
    frame:Show()
    self:TryRefreshUIPanelPositions()
end
function F:IsSideWindowAllowedByLinkedTab(id)
    local linked=self.sideWindowToLinkedTabType[id]
    return not linked or self:GetDataForAvailableTab(linked)~=nil
end
function F:TryHideActiveSideWindowForUnavailableTab()
    if not self:IsSideWindowAllowedByLinkedTab(self:GetActiveSideWindowType()) then self:HideActiveSideWindow() end
end
function F:HideActiveSideWindow()
    if not self.activeSideWindowType then return end
    local frame=self:GetSideWindowFrame(self.activeSideWindowType)
    if frame then frame:Hide() end
    self.activeSideWindowType=nil
    self:TryRefreshUIPanelPositions()
end
function F:GetActiveSideWindowType() return self.activeSideWindowType end
function F:TryRefreshUIPanelPositions()
    if not C_Glue.IsOnGlueScreen() then UpdateUIPanelPositions(self) end
end
function F:GetPanelExtraWidth() return self:GetTabColumnWidth()+self:GetActiveSideWindowWidth() end
function F:GetTabColumnWidth() return SocialUITabMixin.CalculateTabSizeBasedOnTabArt()+7 end
function F:GetActiveSideWindowWidth()
    local id=self:GetActiveSideWindowType()
    local frame=id and self:GetSideWindowFrame(id)
    return frame and frame:GetWidth() or 0
end
bind("SocialUIFrameMixin",F)
-- RegisterUIPanel preserves a census entry when the panel is already listed.
if UIPanelWindows and UIPanelWindows.SocialUIFrame then
    bind("UIPanelWindows.SocialUIFrame",{extraWidthFunc=SocialUIFrameMixin.GetPanelExtraWidth},UIPanelWindows.SocialUIFrame)
end

-- SocialUIUtil.lua. Presence flags are ordered and can overlap.
local U={}
function U.GetBlockedName(kind,i)
    if kind==Enum.SocialUIBlockType.Ignore then return C_FriendList.GetIgnoreName(i) or UNKNOWN end
    if kind==Enum.SocialUIBlockType.BattleNetInviteBlock then return select(2,BNGetBlockedInfo(i)) or UNKNOWN end
    return ""
end
local p=Enum.SocialUIPresenceType
local labels={[p.Unknown]=SOCIAL_UI_PRESENCE_TYPE_LABEL_UNKNOWN,[p.Online]=SOCIAL_UI_PRESENCE_TYPE_LABEL_ONLINE,
    [p.Offline]=SOCIAL_UI_PRESENCE_TYPE_LABEL_OFFLINE,[p.Away]=SOCIAL_UI_PRESENCE_TYPE_LABEL_AWAY,
    [p.Busy]=SOCIAL_UI_PRESENCE_TYPE_LABEL_BUSY,[p.AppearOffline]=SOCIAL_UI_PRESENCE_TYPE_LABEL_APPEAR_OFFLINE}
local icons={[p.Online]="online",[p.Away]="away",[p.Busy]="busy"}
function U.GetIconForPresenceType(id) return "friends-status-"..(icons[id] or "offline") end
function U.GetLabelForPresenceType(id) return labels[id] or labels[p.Unknown] end
function U.GetPresenceTypeSelf()
    local _,_,_,_,away,busy,_,hidden=BNGetInfo()
    return hidden and p.AppearOffline or away and p.Away or busy and p.Busy or p.Online
end
function U.GetPresenceTypeForBattleNetAccountInfo(account)
    if not account or not account.gameAccountInfo.isOnline then return p.Offline end
    if account.isAFK or account.gameAccountInfo.isGameAFK then return p.Away end
    if account.isDND or account.gameAccountInfo.isGameBusy then return p.Busy end
    return p.Online
end
function U.SetBattleNetPresenceFromSocialUIPresence(id)
    if id==p.Online then
        C_BattleNet.SetAFK(false)
        C_BattleNet.SetDND(false)
        C_BattleNet.SetAppearOffline(false)
    elseif id==p.Away then C_BattleNet.SetAFK(true)
    elseif id==p.Busy then C_BattleNet.SetDND(true)
    elseif id==p.AppearOffline then C_BattleNet.SetAppearOffline(true) end
end
local names,interests,roles={},{},{}
local suffix={Delves="DELVE",DamagerRole="DPS",HealerRole="HEALER",TankRole="TANK"}
for _,name in ipairs({"Professions","PvP","Raiding","Dungeons","Delves","Questing","Roleplaying","DamagerRole","HealerRole","TankRole"}) do
    local id=Enum.BattleNetFriendTag[name]
    names[id]=_G["SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_"..(suffix[name] or name:upper())]
    if C_BattleNet.IsFriendTagSupportedForCurrentGameType(id) then
        local group=name:match("Role$") and roles or interests
        group[#group+1]=id
    end
end
function U.GetLabelForBattleNetFriendTag(id) return names[id] or "" end
function U.GetSupportedBattleNetFriendTagInterestsForCurrentGameType() return interests end
function U.GetSupportedBattleNetFriendTagRolesForCurrentGameType() return roles end
function U.AddSeparatorToTooltip(tip)
    tip:AddLine(" ",0,0,0,true)
    tip:AddTexture("Interface\\Common\\UI-TooltipDivider-Transparent",{height=10,anchor=Enum.TooltipTextureAnchor.All,
        margin={left=0,right=0,top=-2,bottom=-2}})
end
local function scale(widget,font,target)
    widget.fontString:SetFontObject(font)
    target:SetHeight(widget.fontString:GetLineHeight()+TextSizeManager:GetScaledValue(6))
end
function U.InitializeUserScaledDropdownButton(b) scale(b,UserScaledFontGameHighlight,b) end
function U.InitializeUserScaledDropdownTitle(t) scale(t,UserScaledFontGameNormal,t.fontString) end
function U.InitializeUserScaledDropdownMainTitle(t) scale(t,UserScaledFontGameNormalMed2,t.fontString) end
bind("SocialUIUtil",U)

local contacts={}
function contacts:SetFilterBarShown(shown)
    self.FilterBar:SetShown(shown)
    self.TopDivider:ClearAllPoints()
    for _,side in ipairs({"LEFT","RIGHT"}) do
        self.TopDivider:SetPoint("TOP"..side,shown and self.FilterBar or self,(shown and "BOTTOM" or "TOP")..side,
            side=="LEFT" and 5 or -5,shown and -3 or -15)
    end
end
function contacts:RefreshActionButtonEnabledState() self.ActionButton:RefreshEnabledState() end
function contacts:SetLoadingSpinnerShown(shown)
    if self.FriendsDisabledText:IsShown() then return end
    self.LoadingSpinner:SetShown(shown)
    self.ScrollBox:SetShown(not shown)
    self.ScrollBar:SetShown(not shown)
end
bind("SocialUIContactsFrameMixin",contacts)
bind(nil,{SocialUIContactsFrameInitializeAADC=function(data)
    local f=data.contentFrame
    local disabled=C_SocialRestrictions.IsFriendsDisabled()
    f.ScrollBox:SetShown(not disabled)
    f.ScrollBar:SetShown(not disabled)
    if disabled then f.FriendsDisabledText:SetText(SOCIAL_TAB_UNAVAILABLE:format(data.tabName)) end
    f.FriendsDisabledText:SetShown(disabled)
end})

-- SharedXML/ListTemplates.lua supplies the header behavior inherited in XML.
local visual,header={},{}
bind("CollapseButtonMixin",{
    UpdatePressedState=function(self,down)
        self.Icon:AdjustPointsOffset(down and 1 or -1,down and -1 or 1)
    end,
    UpdateCollapsedState=function(self,collapsed)
        self.collapsed=collapsed
        local atlas=collapsed and "common-button-list-plus" or "common-button-list-minus"
        self.Icon:SetAtlas(atlas,true)
        self:SetHighlightAtlas(atlas)
    end,
})
function visual:GetTitleRegion() return self.ButtonText or self.Text end
function visual:AdjustTextOffset(x,y)
    local title=self:GetTitleRegion()
    if title then title:AdjustPointsOffset(x,y) end
end
function visual:GetTitleColor(highlight)
    return self.titleColors and self.titleColors[highlight] or (highlight and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR)
end
function visual:SetTitleColor(highlight,color)
    self.titleColors=self.titleColors or {}
    self.titleColors[highlight]=color
    self:CheckHighlightTitle(self:IsMouseMotionFocus())
end
function visual:CheckHighlightTitle(over)
    if over==nil then over=self:IsMouseMotionFocus() end
    self:GetTitleRegion():SetTextColor(self:GetTitleColor(over):GetRGB())
end
function visual:SetHeaderText(text) self:GetTitleRegion():SetText(text); self:CheckHighlightTitle() end
function visual:IsTruncated() return self:GetTitleRegion():IsTruncated() end
function visual:GetCollapseButton() return self.CollapseButton end
bind("ListHeaderVisualMixin",visual)
function header:OnLoad() self:CheckHighlightTitle(false); self:SetPushedTextOffset(1,-1) end
function header:OnClick(button) if self.customClickHandler then self:customClickHandler(button) end end
function header:SetClickHandler(handler) self.customClickHandler=handler end
function header:SetTooltipText(text) self.tooltipText=text; self:CheckUpdateTooltip(self:IsMouseMotionFocus()) end
function header:CheckUpdateTooltip(over)
    local tip=GetAppropriateTooltip()
    if not over or not (self:IsTruncated() or self.tooltipText) then tip:Hide(); return end
    tip:ClearAllPoints()
    tip:SetOwner(self,"ANCHOR_RIGHT")
    if self:IsTruncated() then GameTooltip_SetTitle(tip,self:GetTitleRegion():GetText(),nil,true) end
    if self.tooltipText then GameTooltip_AddNormalLine(tip,self.tooltipText) end
    tip:Show()
end
local function hover(self,over)
    self:CheckHighlightTitle(over)
    self:CheckUpdateTooltip(over)
    local b=self:GetCollapseButton()
    if b then
        if over then b:LockHighlight() else b:UnlockHighlight() end
    end
end
function header:OnEnter() hover(self,true) end
function header:OnLeave() hover(self,false) end
local function press(self,down)
    self:AdjustTextOffset(down and 1 or -1,down and -1 or 1)
    local b=self:GetCollapseButton()
    if b then b:UpdatePressedState(down) end
end
function header:OnMouseDown() press(self,true) end
function header:OnMouseUp() press(self,false) end
function header:UpdateCollapsedState(collapsed)
    local b=self:GetCollapseButton()
    if b then b:UpdateCollapsedState(collapsed) end
end
bind("ListHeaderMixin",header)
local function hook() end
bind("ListHeaderThreeSliceMixin",{
    OnLoad=hook,
    GetTitleRegion=function(self) return self.Name end,
    UpdateCollapsedState=function(self,collapsed)
        local atlas=collapsed and "Options_ListExpand_Right" or "Options_ListExpand_Right_Expanded"
        self.Right:SetAtlas(atlas,TextureKitConstants.UseAtlasSize)
        self.HighlightRight:SetAtlas(atlas,TextureKitConstants.UseAtlasSize)
    end,
})
bind("SocialUIScrollableHeaderMixin",{
    OnLoad=function(self)
        UserScaledElementMixin.OnLoad_UserScaledElement(self)
        ListHeaderMixin.OnLoad(self)
    end,
    Initialize=function(self,node)
        local data=node:GetData()
        self:SetText(data and data.headerText or "")
        self:UpdateCollapsedState(node:IsCollapsed())
    end,
    SetText=function(self,text) self.ButtonText:SetText(text) end,
})
bind("SocialUIAddFriendButtonMixin",{
    IsActionEnabled=function() return not C_SocialRestrictions.IsFriendsDisabled() end,
    ShowDisabledTooltip=function(self)
        local tip=GetAppropriateTooltip()
        tip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip_AddErrorLine(tip,ADDING_FRIENDS_DISABLED)
        tip:Show()
    end,
    PerformClickAction=function() AddFriendFrame_Show() end,
})
bind("SocialUISearchBoxMixin",{
    OnLoad=function(self) SearchBoxTemplate_OnLoad(self); self:InitializeUserScaledFontSystem() end,
    OnTextChanged=function(self) SearchBoxTemplate_OnTextChanged(self); self:OnSearchTextChanged() end,
    OnSearchTextChanged=hook,
    OnHide=function(self) self:ClearSearchText() end,
    ClearSearchText=function(self) SearchBoxTemplate_ClearText(self) end,
    InitializeUserScaledFontSystem=function(self)
        UserScaledElementMixin.OnLoad_UserScaledElement(self)
        self:SetFontObject("UserScaledFontGameHighlight")
        self:SetJustifyH("LEFT")
        self.Instructions:SetFontObject("UserScaledFontGameDisable")
        self.Instructions:SetMaxLines(1)
    end,
})
bind("SocialUISearchFilterDropdownMixin",{
    OnLoad=function(self)
        WowStyle1FilterDropdownMixin.OnLoad(self)
        self:InitializeUserScaledFontSystem()
        self:SetupMenu(function(_,root) self:GenerateFilterMenu(root) end)
    end,
    GenerateFilterMenu=hook,
    InitializeUserScaledFontSystem=function(self)
        UserScaledElementMixin.OnLoad_UserScaledElement(self)
        self.Text:ClearAllPoints()
        self.Text:SetPoint("CENTER",self,"CENTER",0,0)
    end,
})
bind("SocialCardPresenceHolderMixin",{SetPresence=function(self,id)
    self.PresenceIcon:SetAtlas(SocialUIUtil.GetIconForPresenceType(id))
end})
local card={ShowTooltip=hook,RefreshIcon=hook}
function card:OnLoad() self:SetUpDisplacedRegions() end
function card:SetUpDisplacedRegions() self:SetDisplacedRegions(1,-1,self.ActionIcon) end
function card:OnEnter() ButtonStateBehaviorMixin.OnEnter(self); self:TryShowTooltip() end
function card:OnLeave() ButtonStateBehaviorMixin.OnLeave(self); self:TryHideTooltip() end
function card:TryShowTooltip() self:ShowTooltip() end
function card:TryHideTooltip()
    local tip=GetAppropriateTooltip()
    if tip:IsOwned(self) then tip:Hide() end
end
function card:SetEnabledState(value) self:SetEnabled(value); self:RefreshIcon() end
for _,key in ipairs({"OnMouseDown","OnMouseUp","OnEnable","OnDisable"}) do
    card[key]=function(self) ButtonStateBehaviorMixin[key](self) end
end
bind("SocialCardActionButtonMixin",card)
for _,path in ipairs({"SocialUISearchBoxMixin.OnSearchTextChanged","SocialUISearchFilterDropdownMixin.GenerateFilterMenu",
    "SocialCardActionButtonMixin.ShowTooltip","SocialCardActionButtonMixin.RefreshIcon","ListHeaderThreeSliceMixin.OnLoad"}) do
    st.clientHooks[path]=true
end
