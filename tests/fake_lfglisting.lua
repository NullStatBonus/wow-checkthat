-- Blizzard_GroupFinder_VanillaStyle/Blizzard_LFGVanilla_{Listing,ParentFrame}.lua
-- Premade listings on Era and Forever. The queue finder has separate gates.
local st,installed,era=...
if not rawget(_G,"LFGListingMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_lfglisting.lua"
            installed[#installed+1]=path
        end
    end
end

local listing,api={},{}
local choosing,pending=false,false
local home=LE_PARTY_CATEGORY_HOME
local groups={}
function api.LFGUtil_GetActivityGroupForActivity(id)
    if not groups[id] then
        local a=C_LFGList.GetActivityInfoTable(id)
        if a then groups[id]=a.groupFinderActivityGroupID end
    end
    return groups[id]
end
function api.LFGUtil_GetActivityInfoName(a) return a.shortName~="" and a.shortName or a.fullName end
function api.LFGListingUtil_CanEditListing() return not IsInGroup(home) or UnitIsGroupLeader("player",home) end
function api.LFGParentFrame_SearchActiveEntry()
    LFGBrowseFrame:SearchActiveEntry()
    PanelTemplates_SetTab(LFGParentFrame,2)
    LFGListingFrame:Hide()
    LFGBrowseFrame:Show()
    if not era then
        LFGWhoListFrame:Hide()
        LFGParentFrame:UpdateTabs()
    end
end
local function updateTabs(self)
    if not era and LFGVANILLA_SETTING_MODERN_STYLE then
        local tab=self.selectedTab or 1
        self.ListingTab:SetChecked(tab==1)
        self.BrowsingTab:SetChecked(tab==2)
        self.WhoListingTab:SetChecked(tab==3)
        self.Tab1:Hide()
        self.Tab2:Hide()
        self.Tab3:Hide()
    end
    self.Tab1:SetText(C_LFGList.HasActiveEntryInfo() and LFG_LIST_EDIT or LFG_LIST_TAB_1)
    PanelTemplates_TabResize(self.Tab1,0)
end
bind("LFGParentFrameMixin",{UpdateTabs=updateTabs})

function listing:GetCategorySelection() return self.categorySelection end
function listing:SetCategorySelection(id)
    choosing=true
    self.categorySelection=id
    self:UpdateActivities()
    self:UpdateFrameView()
    choosing=false
end
function listing:ClearCategorySelection()
    self.categorySelection=nil
    self:UpdateActivities()
    self:UpdateFrameView()
end
function listing:ClearActivities() self.activities={} end
function listing:UpdateActivities()
    self:ClearActivities()
    if not self.categorySelection then return end
    local info=C_LFGList.GetLfgCategoryInfo(self.categorySelection)
    for _,id in ipairs(LFGUtil_GetFilteredActivities(self.categorySelection)) do self:SetActivity(id,false,true) end
    if C_LFGList.HasActiveEntryInfo() then
        for _,id in ipairs(C_LFGList.GetActiveEntryInfo().activityIDs) do self:SetActivity(id,true) end
    elseif info.autoChooseActivity then self:SetAllActivities(true) end
end
function listing:IsActivitySelected(id) return self.activities[id] end
local function matches(id,group) return group==nil or LFGUtil_GetActivityGroupForActivity(id)==group end
local function selected(self,group,all)
    for id,value in pairs(self.activities) do
        if matches(id,group) and value~=all then return not all end
    end
    return all
end
function listing:IsAnyActivitySelected() return selected(self,nil,false) end
function listing:AreAllActivitiesSelected() return selected(self,nil,true) end
function listing:IsAnyActivityForActivityGroupSelected(group) return selected(self,group,false) end
function listing:AreAllActivitiesForActivityGroupSelected(group) return selected(self,group,true) end
function listing:SetActivity(id,value,create,user)
    if not create and self.activities[id]==nil then return end
    if value~=self.activities[id] then
        self.selectedActivities=math.max(0,self.selectedActivities+(value and 1 or -1))
    end
    self.activities[id]=value
    self:UpdatePostButtonEnableState()
    if user then self:SetDirty(C_LFGList.HasActiveEntryInfo() or self:IsAnyActivitySelected()) end
end
function listing:ToggleActivity(id,create,user) self:SetActivity(id,not self.activities[id],create,user) end
function listing:SetAllActivitiesForActivityGroup(group,value,user)
    for id in pairs(self.activities) do
        if matches(id,group) then self:SetActivity(id,value,false,user) end
    end
end
function listing:SetAllActivities(value,user) self:SetAllActivitiesForActivityGroup(nil,value,user) end
function listing:SetDirty(value)
    self.dirty=value
    self:UpdatePostButtonEnableState()
end
function listing:UpdatePostButtonEnableState()
    local post,view=self.PostButton,self.ActivityView
    local active=C_LFGList.HasActiveEntryInfo()
    local function disable(reason) post.errorText=reason; post:SetEnabled(false) end
    if not LFGListingUtil_CanEditListing() then
        return disable(active and LFG_LIST_ONLY_LEADER_UPDATE or LFG_LIST_ONLY_LEADER_CREATE)
    elseif self.selectedActivities>Constants.LFGConstsExposed.GROUP_FINDER_MAX_ACTIVITY_CAPACITY then
        return disable(LFG_LIST_TOO_MANY_ACTIVITIES_SELECTED)
    elseif not era and view.PlayStyleDropdown and not view.generalPlaystyle then
        return disable(GROUP_FINDER_PLAYSTYLE_REQUIRED)
    elseif not self.dirty or (not active and not self:IsAnyActivitySelected())
        or not LFGListingActivityView_CanPostWithCurrentComment(view) then return disable() end
    if IsInGroup(home) then
        local limit
        for id,value in pairs(self.activities) do
            if value then
                local max=C_LFGList.GetActivityInfoTable(id).maxNumPlayers
                if max~=0 and (not limit or max<limit) then limit=max end
            end
        end
        if limit and limit<=GetNumGroupMembers(home) then return disable(string.format(LFG_LIST_TOO_MANY_FOR_ACTIVITY,limit)) end
    end
    post.errorText=nil
    post:SetEnabled(true)
end
function listing:UpdateBackButtonEnableState() self.BackButton:SetEnabled(self.viewState==2) end
function listing:UpdateNewPlayerFriendlyButtonEnableState()
    self.NewPlayerFriendlyButton.CheckButton:SetEnabled(LFGListingUtil_CanEditListing())
end
function listing:UpdateFrameView()
    self.CategoryView:Hide()
    self.ActivityView:Hide()
    self.LockedView:Hide()
    if not LFGListingUtil_CanEditListing() then self.viewState=3; self.LockedView:Show()
    elseif not self.categorySelection then self.viewState=1; self.CategoryView:Show()
    else self.viewState=2; self.ActivityView:Show() end
    self.SoloRoleButtons:SetShown(not IsInGroup(home))
    self.GroupRoleButtons:SetShown(IsInGroup(home))
    self:UpdatePostButtonEnableState()
    self:UpdateBackButtonEnableState()
    self:UpdateNewPlayerFriendlyButtonEnableState()
end
local function loadRoles(self,roles)
    local b=self.SoloRoleButtons
    b.Tank.CheckButton:SetChecked(roles.tank)
    b.Healer.CheckButton:SetChecked(roles.healer)
    b.DPS.CheckButton:SetChecked(roles.dps)
end
function listing:LoadSoloRolesOnStartup()
    loadRoles(self,C_LFGListRoles.GetSavedRoles())
    self:SaveSoloRoles()
end
function listing:LoadSoloRoles() loadRoles(self,C_LFGListRoles.GetRoles()) end
function listing:SaveSoloRoles()
    local b=self.SoloRoleButtons
    return C_LFGListRoles.SetRoles({tank=b.Tank.CheckButton:GetChecked(),healer=b.Healer.CheckButton:GetChecked(),
        dps=b.DPS.CheckButton:GetChecked()})
end
function listing:GetSavedInstances() return self.savedInstances end
function listing:FetchSavedInstances()
    self.savedInstances={}
    for i=1,GetNumSavedInstances() do
        local _,_,_,difficulty,_,_,_,_,_,_,total,completed,_,map=GetSavedInstanceInfo(i)
        self.savedInstances[i]={mapID=map,difficultyID=difficulty,encountersCompleted=completed,encountersTotal=total,
            redirectedDifficultyID=C_RaidLocks.GetRedirectedDifficultyID(map,difficulty)}
    end
end
function listing:ActivityFiltersChanged()
    self:UpdateActivities()
    if self.viewState==1 then LFGListingCategorySelection_ActivityFiltersChanged(self.CategoryView)
    elseif self.viewState==2 then LFGListingActivityView_ActivityFiltersChanged(self.ActivityView) end
end
local function voice(self,mode)
    if not era and self.ActivityView.VoiceChatDropdown then
        self.voiceMode=mode or Enum.LFGEntryVoiceMode.None
        self.ActivityView.VoiceChatDropdown:GenerateMenu()
    end
end
function listing:ClearUI()
    self:ClearCategorySelection()
    C_LFGList.ClearCreationTextFields()
    self.ActivityView.Comment.EditBox:ClearFocus()
    voice(self)
    self:SetDirty(false)
end
function listing:LoadActiveEntry()
    local entry=C_LFGList.GetActiveEntryInfo()
    if entry then
        self:SetCategorySelection(C_LFGList.GetActivityInfoTable(entry.activityIDs[1]).categoryID)
        C_LFGList.CopyActiveEntryInfoToCreationFields()
        self.NewPlayerFriendlyButton.CheckButton:SetChecked(entry.newPlayerFriendly)
        voice(self,entry.voiceMode)
        self:SetDirty(false)
    end
end
function listing:RemoveListing()
    pending=true
    C_LFGList.RemoveListing()
end
function listing:CreateOrUpdateListing()
    if not self.dirty then return end
    local ids={}
    for id,value in pairs(self.activities) do if value then ids[#ids+1]=id end end
    local active=C_LFGList.HasActiveEntryInfo()
    if #ids==0 then
        if active then self:RemoveListing() end
        return
    end
    local data={activityIDs=ids,newPlayerFriendly=self.NewPlayerFriendlyButton.CheckButton:GetChecked()}
    if not era then
        data.voiceMode=self.voiceMode
        if not active then data.generalPlaystyle=self.ActivityView.generalPlaystyle end
        if self.ActivityView.VoiceChatDropdown and (not IsInGroup() or UnitIsGroupLeader("player")) then
            local mode,provider=Enum.LFGEntryVoiceMode,Enum.VoiceProviderID
            local value=self.voiceMode==mode.Discord and provider.Discord or self.voiceMode==mode.Legacy and provider.Legacy
            if value and tonumber(GetCVar("voiceProvider"))~=value then SetCVar("voiceProvider",value) end
        end
    end
    pending=true
    if active then C_LFGList.UpdateListing(data) else C_LFGList.CreateListing(data) end
    self:SaveSoloRoles()
end

local function refreshRole(self)
    LFGListingRoleDropdown_SetupDropdown(self.GroupRoleButtons.RoleDropdown)
    LFGListingRoleIcon_UpdateRoleTexture(self.GroupRoleButtons.RoleIcon)
end
function listing:OnShow()
    LFGParentFrameTab1:SetPoint("BOTTOMLEFT",16,43)
    LFGParentFrameTab2:SetPoint("LEFT",LFGParentFrameTab1,"RIGHT",-14,2)
    if C_LFGList.HasActiveEntryInfo() then
        self:LoadActiveEntry()
        self:LoadSoloRoles()
    else
        if not era and self.ActivityView.VoiceChatDropdown and not self.dirty then
            local m=Enum.LFGEntryVoiceMode
            voice(self,C_VoiceChat.GetActiveChannelID() and
                (C_VoiceChat.GetActiveVoiceProviderID()==Enum.VoiceProviderID.Discord and m.Discord or m.Legacy))
        end
        self:SetDirty(self:IsAnyActivitySelected())
    end
    RequestRaidInfo()
    self:UpdatePostButtonEnableState()
    self:UpdateBackButtonEnableState()
    refreshRole(self)
end
local activeEvent="LFG_LIST_ACTIVE_ENTRY_UPDATE"
local roleEvents={"PARTY_LEADER_CHANGED","PLAYER_ROLES_ASSIGNED"}
local function register(self,events)
    for _,event in ipairs(events) do self:RegisterEvent(event) end
end
function listing:OnLoad()
    register(self,roleEvents)
    register(self,{"CVAR_UPDATE","GROUP_LEFT","GROUP_ROSTER_UPDATE",activeEvent,"LFG_LIST_AVAILABILITY_UPDATE",
        "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS","LFG_LIST_ENTRY_EXPIRED_TIMEOUT","LFG_LIST_ROLE_UPDATE","UPDATE_INSTANCE_INFO"})
    self.activities,self.selectedActivities,self.categorySelection={},0,nil
    self.dirty,self.viewState,self.savedInstances=false,2,{}
    if not era and self.ActivityView.VoiceChatDropdown then
        local drop,m=self.ActivityView.VoiceChatDropdown,Enum.LFGEntryVoiceMode
        self.voiceMode=m.None
        drop:SetWidth(220)
        self.ActivityView.VoiceChatLabel:SetPoint("RIGHT",drop,"LEFT",-8,0)
        drop:SetDefaultText(VOICE_CHAT_MODE_NONE)
        drop:SetupMenu(function(_,root)
            root:SetTag("MENU_LFG_LISTING_VOICE_CHAT")
            local function is(value) return value==self.voiceMode end
            local function set(value) self.voiceMode=value; self:SetDirty(true) end
            root:CreateRadio(VOICE_CHAT_MODE_NONE,is,set,m.None)
            if C_Discord.IsVoiceEnabled() then root:CreateRadio(VOICE_CHAT_MODE_DISCORD,is,set,m.Discord) end
            root:CreateRadio(VOICE_CHAT_MODE_LEGACY,is,set,m.Legacy)
            root:CreateRadio(VOICE_CHAT_MODE_CUSTOM,is,set,m.Custom)
        end)
    end
    self:ClearUI()
    self:LoadSoloRolesOnStartup()
    self:UpdateFrameView()
    if not era and LFGVANILLA_SETTING_MODERN_STYLE then
        self.TitleContainer.TitleText:SetText(LFG_TITLE)
        if self.Inset.Bg then self.Inset.Bg:Hide() end
    end
end
function listing:OnEvent(event,arg)
    if event=="CVAR_UPDATE" and arg=="disableSuggestedLevelActivityFilter" then self:ActivityFiltersChanged()
    elseif event=="GROUP_LEFT" and arg==home and not C_LFGList.HasActiveEntryInfo() then self:ClearCategorySelection()
    elseif event=="GROUP_ROSTER_UPDATE" or event=="PARTY_LEADER_CHANGED" then self:UpdateFrameView()
    elseif event==activeEvent then
        self:LoadActiveEntry()
        if C_LFGList.HasActiveEntryInfo() then
            if arg or pending then PlaySound(SOUNDKIT.PVP_ENTER_QUEUE); LFGParentFrame_SearchActiveEntry() end
        else
            if pending then PlaySound(SOUNDKIT.LFG_DENIED) end
            self:SetDirty(self:IsAnyActivitySelected())
        end
        pending=false
    elseif event=="LFG_LIST_AVAILABILITY_UPDATE" then self:ClearCategorySelection(); self:LoadActiveEntry()
    elseif event=="LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS" or event=="LFG_LIST_ENTRY_EXPIRED_TIMEOUT" then
        if UnitIsGroupLeader("player",home) then StaticPopup_Show(event) end
    elseif event=="LFG_LIST_ROLE_UPDATE" then self:LoadSoloRoles()
    elseif event=="PLAYER_ROLES_ASSIGNED" then refreshRole(self)
    elseif event=="UPDATE_INSTANCE_INFO" then self:FetchSavedInstances() end
end

local function click() PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
function api.LFGListingRoleDropdown_SetupDropdown(self)
    self:SetWidth(120)
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_LFG_LISTING_ROLE")
        local function is(role) return UnitGroupRolesAssigned("player")==role end
        local function set(role) UnitSetRole("player",role) end
        root:CreateRadio(TANK,is,set,"TANK")
        root:CreateRadio(HEALER,is,set,"HEALER")
        root:CreateRadio(DAMAGER,is,set,"DAMAGER")
    end)
end
function api.LFGListingRoleIcon_UpdateRoleTexture(self)
    local role=UnitGroupRolesAssigned("player")
    self:SetShown(role~="NONE")
    if role~="NONE" then
        self:GetNormalTexture():SetTexCoord(GetTexCoordsForRole(role))
        self.Background:SetTexCoord(GetBackgroundTexCoordsForRole(role))
        self.roleID=role
    end
end
function api.LFGListingRolePollButton_UpdateEnableState(self)
    self:SetEnabled(IsInGroup() and (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")))
end
function api.LFGListingRolePollButton_OnLoad(self)
    register(self,roleEvents)
    LFGListingRolePollButton_UpdateEnableState(self)
end
function api.LFGListingRolePollButton_OnEvent(self,event)
    if event==roleEvents[1] or event==roleEvents[2] then LFGListingRolePollButton_UpdateEnableState(self) end
end
function api.LFGListingRolePollButton_OnClick() click(); InitiateRolePoll() end
function api.LFGListingNewPlayerFriendlyButtonCheckButton_OnShow(self)
    if not C_LFGList.HasActiveEntryInfo() then self:SetChecked(GetCVarBool("lfgNewPlayerFriendly")) end
end
function api.LFGListingNewPlayerFriendlyButtonCheckButton_OnClick(self)
    local checked=self:GetChecked()
    PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    SetCVar("lfgNewPlayerFriendly",checked and "1" or "0")
    LFGListingFrame:SetDirty(true)
end
function api.LFGListingPostButton_UpdateText(self)
    self:SetText(C_LFGList.HasActiveEntryInfo() and LFG_POST_GROUP_UPDATE or IsInGroup(home) and LFG_POST_GROUP_PARTY or LFG_POST_GROUP_SOLO)
end
function api.LFGListingPostButton_OnLoad(self)
    register(self,{"GROUP_ROSTER_UPDATE",activeEvent})
    LFGListingPostButton_UpdateText(self)
end
function api.LFGListingPostButton_OnEvent(self,event)
    if event=="GROUP_ROSTER_UPDATE" or event==activeEvent then LFGListingPostButton_UpdateText(self) end
end
function api.LFGListingPostButton_OnClick() click(); LFGListingFrame:CreateOrUpdateListing() end
function api.LFGListingBackButton_UpdateText(self) self:SetText(C_LFGList.HasActiveEntryInfo() and LFG_LIST_UNLIST or BACK) end
function api.LFGListingBackButton_OnLoad(self)
    self:RegisterEvent(activeEvent)
    LFGListingBackButton_UpdateText(self)
end
function api.LFGListingBackButton_OnEvent(self,event)
    if event==activeEvent then LFGListingBackButton_UpdateText(self) end
end
function api.LFGListingBackButton_OnClick()
    click()
    if C_LFGList.HasActiveEntryInfo() then LFGListingFrame:RemoveListing() else LFGListingFrame:ClearUI() end
end
function api.LFGListingCategorySelection_UpdateCategoryButtons(self)
    local index=1
    for _,id in ipairs(C_LFGList.GetAvailableCategories()) do index=LFGListingCategorySelection_AddButton(self,index,id) end
    for i=index,#self.CategoryButtons do self.CategoryButtons[i]:Hide() end
end
function api.LFGListingCategorySelection_OnShow(self) LFGListingCategorySelection_UpdateCategoryButtons(self) end
api.LFGListingCategorySelection_ActivityFiltersChanged=api.LFGListingCategorySelection_OnShow
function api.LFGListingCategorySelectionButton_OnClick(self) click(); LFGListingFrame:SetCategorySelection(self.categoryID) end
function api.LFGListingComment_OnTextChanged(self,user) if user then LFGListingFrame:SetDirty(true) end end
function api.LFGListingComment_GetComment(self) return self.EditBox:GetText() end
function api.LFGListingComment_OnMouseDown(self)
    if not self.EditBox:IsEnabled() and not C_LFGList.IsPlayerAuthenticatedForLFG(LFGListingFrame:GetCategorySelection()) then
        StaticPopup_Show("GROUP_FINDER_AUTHENTICATOR_POPUP")
    end
end
function api.LFGListingActivityView_CanPostWithCurrentComment(self)
    if not self.commentRequired then return true end
    local text=LFGListingComment_GetComment(self.Comment)
    return text and text~=""
end
function api.LFGListingActivityView_OnPlayStyleSelectedInternal(self,style)
    self.generalPlaystyle=style
    self:GetParent():UpdatePostButtonEnableState()
end
function api.LFGListingActivityView_SetupPlayStyleDropdown(self)
    if not self.PlayStyleDropdown then return end
    self.PlayStyleDropdown:SetupMenu(function(_,root)
        root:SetTag("MENU_LFG_FRAME_GROUP_PLAYSTYLE")
        local function is(value) return self.generalPlaystyle==value end
        local function set(value) LFGListingActivityView_OnPlayStyleSelectedInternal(self,value) end
        local s=Enum.LFGEntryGeneralPlaystyle
        for _,style in ipairs({s.Learning,s.FunRelaxed,s.FunSerious,s.Expert}) do
            root:CreateRadio(GetGeneralPlaystyleString(style),is,set,style)
        end
    end)
end
function api.LFGListingActivityView_OnShow(self)
    local id=LFGListingFrame:GetCategorySelection()
    local custom=C_LFGList.GetLfgCategoryInfo(id).autoChooseActivity
    local auth=C_LFGList.IsPlayerAuthenticatedForLFG(id)
    local comment=self.Comment
    comment.EditBox:ClearFocus()
    for _,bar in ipairs(era and {self.BarLeft,self.BarMiddle,self.BarRight} or self.BarComponents or {}) do bar:SetShown(not custom) end
    self.ScrollBox:SetShown(not custom)
    self.commentRequired=custom
    comment:ClearAllPoints()
    if custom then comment:SetPoint("CENTER",0,20)
    else comment:SetPoint("BOTTOM",0,19+(not era and self.VoiceChatDropdown and 36 or 0)) end
    comment:SetHeight(custom and 110 or 47)
    local hint=custom and DESCRIPTION_OF_YOUR_GROUP_MANDATORY or DESCRIPTION_OF_YOUR_GROUP
    comment.EditBox.Instructions:SetText(auth and hint or LFG_AUTHENTICATOR_DESCRIPTION_BOX)
    comment.EditBox:SetEnabled(auth)
    if custom and choosing then comment.EditBox:SetFocus() end
    if not era then
        if self.PlayStyleDropdown then self.PlayStyleDropdown:SetDefaultText(DISABLED_FONT_COLOR:WrapTextInColorCode(GROUP_FINDER_PLAYSTYLE_REQUIRED)) end
        LFGListingActivityView_SetupPlayStyleDropdown(self)
    end
    LFGListingActivityView_UpdateActivities(self)
end
local function activityOrder(left,right)
    local a,b=left:GetData(),right:GetData()
    if a.orderIndex~=b.orderIndex then return a.orderIndex>b.orderIndex end
    if a.maxLevel~=b.maxLevel then
        if a.maxLevel==0 or b.maxLevel==0 then return a.maxLevel==0 end
        return a.maxLevel>b.maxLevel
    end
    if a.minLevel~=b.minLevel then return a.minLevel>b.minLevel end
    return strcmputf8i(a.name,b.name)<0
end
local function rootOrder(left,right)
    local a,b=left:GetData(),right:GetData()
    if a.buttonType~=b.buttonType then return a.buttonType>b.buttonType end
    if a.orderIndex~=b.orderIndex then return a.orderIndex<b.orderIndex end
    if a.buttonType==2 then return activityOrder(left,right) end
    return strcmputf8i(a.name,b.name)<0
end
local function insertActivity(node,id)
    local a=C_LFGList.GetActivityInfoTable(id)
    node:Insert({activityID=id,buttonType=2,name=LFGUtil_GetActivityInfoName(a),
        minLevel=a.minLevelSuggestion,maxLevel=a.maxLevelSuggestion,orderIndex=a.orderIndex})
    return a
end
function api.LFGListingActivityView_UpdateActivities(self)
    if not era and self.LevelRangesCheckbox then
        self.LevelRangesCheckbox.Checkbox:SetChecked(GetCVarBool("disableSuggestedLevelActivityFilter"))
    end
    local category=LFGListingFrame:GetCategorySelection()
    local tree=CreateTreeDataProvider()
    for _,id in ipairs(LFGUtil_GetFilteredActivities(category,0)) do insertActivity(tree,id) end
    local level=UnitLevel("player")
    local ids=C_LFGList.GetAvailableActivityGroups(category)
    for _,group in ipairs(ids) do
        local activities=LFGUtil_GetFilteredActivities(category,group)
        if #activities>0 then
            local name,order=C_LFGList.GetActivityGroupInfo(group)
            local node=tree:Insert({buttonType=1,activityGroupID=group,name=name,orderIndex=order,showExpandCollapseButton=#ids>1})
            local suggested=false
            for _,id in ipairs(activities) do
                local a=insertActivity(node,id)
                if level and a.minLevelSuggestion<=level and level<=a.maxLevelSuggestion then suggested=true end
            end
            if level and not suggested and #ids>1 then node:SetCollapsed(true) end
            node:SetSortComparator(activityOrder)
        end
    end
    tree:SetSortComparator(rootOrder)
    self.ScrollBox:SetDataProvider(tree)
end
function api.LFGListingActivityView_ActivityFiltersChanged(self) LFGListingActivityView_UpdateActivities(self) end
local path="Interface\\Buttons\\UI-"
local function row(button,data,font,checked,mixed)
    local check=button.CheckButton
    check:SetPoint("LEFT",button.ExpandOrCollapseButton,data.buttonType==1 and not data.showExpandCollapseButton and "LEFT" or "RIGHT",4,0)
    check:SetChecked(checked)
    check:SetCheckedTexture(path..(mixed and "MultiCheck-Up" or "CheckBox-Check"))
    check:SetDisabledCheckedTexture(path..(mixed and "MultiCheck-Disabled" or "CheckBox-Check-Disabled"))
    local name=button.NameButton.Name
    name:SetWidth(0)
    name:SetText(data.name)
    name:SetFontObject(font)
    button.NameButton:SetWidth(name:GetWidth())
    button.InstanceLockWarningIcon:Hide()
end
function api.LFGListingActivityView_InitActivityGroupButton(button,data,collapsed)
    button.ExpandOrCollapseButton:SetShown(data.showExpandCollapseButton)
    button.ExpandOrCollapseButton:SetNormalTexture(path..(collapsed and "PlusButton-Up" or "MinusButton-Up"))
    local all=LFGListingFrame:AreAllActivitiesForActivityGroupSelected(data.activityGroupID)
    local any=LFGListingFrame:IsAnyActivityForActivityGroupSelected(data.activityGroupID)
    row(button,data,LFGActivityHeader,all or any,any and not all)
    button.Level:Hide()
end
function api.LFGListingActivityView_InitActivityButton(button,data)
    button.ExpandOrCollapseButton:Hide()
    local level,low,high=UnitLevel("player"),data.minLevel,data.maxLevel
    local font=LFGActivityEntry
    if high~=0 and high<level then font=LFGActivityEntryTrivial
    elseif low~=0 and low>level then font=LFGActivityEntryDifficult end
    row(button,data,font,LFGListingFrame:IsActivitySelected(data.activityID))
    local a,icon=C_LFGList.GetActivityInfoTable(data.activityID),button.InstanceLockWarningIcon
    for _,lock in pairs(LFGListingFrame:GetSavedInstances() or {}) do
        if a and a.mapID and a.difficultyID and a.mapID==lock.mapID
            and (a.difficultyID==lock.difficultyID or lock.redirectedDifficultyID==a.redirectedDifficultyID)
            and lock.encountersCompleted>0 and lock.encountersTotal>0 then
            icon.encountersCompleted,icon.encountersTotal=lock.encountersCompleted,lock.encountersTotal
            icon:Show()
        end
    end
    button.Level:SetFontObject(font)
    button.Level:Show()
    if low==high or high==0 then button.Level:SetText(low==0 and "" or format(LFD_LEVEL_FORMAT_SINGLE,low))
    else button.Level:SetText(format(LFD_LEVEL_FORMAT_RANGE,low,high)) end
end
function api.LFGListingActivityView_OnLoad(self)
    self.commentRequired=false
    local view=CreateScrollBoxListTreeListView(0)
    local function updateGroup(frame,node)
        LFGListingActivityView_InitActivityGroupButton(frame,node:GetData(),node:IsCollapsed())
    end
    view:SetElementFactory(function(factory,node)
        local data=node:GetData()
        if data.buttonType==1 then
            factory("LFGListingActivityRowTemplate",function(frame)
                updateGroup(frame,node)
                frame.CheckButton:SetScript("OnClick",function()
                    local id=data.activityGroupID
                    LFGListingFrame:SetAllActivitiesForActivityGroup(id,not LFGListingFrame:IsAnyActivityForActivityGroupSelected(id),true)
                    updateGroup(frame,node)
                    for _,child in ipairs(node.nodes) do
                        local b=view:FindFrame(child)
                        if b then LFGListingActivityView_InitActivityButton(b,child:GetData()) end
                    end
                end)
                frame.ExpandOrCollapseButton:SetScript("OnClick",function()
                    node:ToggleCollapsed(true)
                    updateGroup(view:FindFrame(node),node)
                end)
            end)
        elseif data.buttonType==2 then
            factory("LFGListingActivityRowTemplate",function(frame)
                LFGListingActivityView_InitActivityButton(frame,data)
                frame.CheckButton:SetScript("OnClick",function()
                    LFGListingFrame:ToggleActivity(data.activityID,false,true)
                    local parent=node.parent and view:FindFrame(node.parent)
                    if parent then updateGroup(parent,node.parent) end
                end)
            end)
        end
    end)
    view:SetPadding(4,4,4,4,0)
    view:SetElementExtent(era and 18 or self.ListingSpacingY)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    local top=CreateAnchor("TOPLEFT",0,era and 0 or self.ScrollBox.TopAnchorY)
    local bottom=88+(not era and self.VoiceChatDropdown and 36 or 0)
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(self.ScrollBox,self.ScrollBar,
        {top,CreateAnchor("BOTTOMRIGHT",-28,bottom)},{top,CreateAnchor("BOTTOMRIGHT",0,bottom)})
end

local options={}
function options:OnLoad() self:SetupOptionsMenu() end
function options:SetupOptionsMenu()
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_LFG_LISTING_SETTINGS")
        local function get() return GetCVarBool("disableSuggestedLevelActivityFilter") end
        root:CreateCheckbox(LFG_LIST_IGNORE_SUGGESTED_LEVEL,get,function() SetCVar("disableSuggestedLevelActivityFilter",not get()) end)
    end)
end
bind("LFGListingOptionsButton",options)
if not era then
    bind("LFGListingLevelRangesCheckboxMixin",{OnClick=function(self) SetCVar("disableSuggestedLevelActivityFilter",self:GetChecked()) end})
    -- Blizzard_LFGUtil/Mainline/LFGUtil.lua
    function api.GetGeneralPlaystyleString(value)
        local s=Enum.LFGEntryGeneralPlaystyle
        if value==s.Learning then return GROUP_FINDER_GENERAL_PLAYSTYLE1 end
        if value==s.FunRelaxed then return GROUP_FINDER_GENERAL_PLAYSTYLE2 end
        if value==s.FunSerious then return GROUP_FINDER_GENERAL_PLAYSTYLE3 end
        if value==s.Expert then return GROUP_FINDER_GENERAL_PLAYSTYLE4 end
        return ""
    end
end
bind(nil,api)
bind("LFGListingMixin",listing)

function st.setupLFGParent(parent)
    if not parent.numTabs then
        PanelTemplates_SetNumTabs(parent,2)
        parent.selectedTab=1
        parent.UpdateTabs=LFGParentFrameMixin.UpdateTabs
    end
end
function st.setupLFGListing(f)
    st.setupLFGParent(LFGParentFrame)
    Mixin(f,LFGListingMixin)
    f:Hide()
    local a,c,g=f.ActivityView,f.CategoryView,f.GroupRoleButtons
    local function dropdown(parent) return CreateFrame("DropdownButton",nil,parent,"WowStyle1DropdownTemplate") end
    if not era then
        a.VoiceChatDropdown,a.PlayStyleDropdown=dropdown(a),dropdown(a)
        a.BarComponents={a.BarMiddle}
    else
        f.OptionsButton=Mixin(dropdown(f),LFGListingOptionsButton)
        f.OptionsButton:OnLoad()
    end
    g.RoleDropdown=dropdown(g)
    a.ScrollBox=CreateFrame("Frame",nil,a,"WowScrollBoxList")
    a.ScrollBar=CreateFrame("EventFrame",nil,a,"MinimalScrollBar")
    if not era then
        a.ListingSpacingY,a.ScrollBox.TopAnchorY=22,-45
        a.LevelRangesCheckbox.Checkbox:SetScript("OnClick",LFGListingLevelRangesCheckboxMixin.OnClick)
    end
    LFGListingActivityView_OnLoad(a)
    c.CategoryButtons={CreateFrame("Button",nil,c,"LFGListingCategoryTemplate")}
    c:SetScript("OnShow",function(self)
        LFGListingCategorySelection_OnShow(self)
        for _,b in ipairs(self.CategoryButtons) do b:SetScript("OnClick",LFGListingCategorySelectionButton_OnClick) end
    end)
    a:SetScript("OnShow",LFGListingActivityView_OnShow)
    StoreSecureReference("LFGListingComment",a.Comment.EditBox)
    ScrollingEdit_OnLoad(a.Comment.EditBox)
    a.Comment.EditBox:SetMaxLetters(255)
    a.Comment.EditBox:SetSecurityDisableSetText()
    a.Comment.EditBox:SetSecurityDisablePaste()
    a.Comment.EditBox:SetScript("OnTextChanged",function(self,user)
        if user then st.listingCommentChanged(self) end
        LFGListingComment_OnTextChanged(self:GetParent(),user)
        InputScrollFrame_OnTextChanged(self,user)
    end)
    a.Comment.EditBox:SetScript("OnMouseDown",function(self,button) LFGListingComment_OnMouseDown(self:GetParent(),button) end)
    a.Comment:SetScript("OnMouseDown",LFGListingComment_OnMouseDown)
    for _,key in ipairs({"PostButton","BackButton","RolePollButton"}) do
        local b=key=="RolePollButton" and g[key] or f[key]
        local prefix="LFGListing"..key.."_"
        b:SetScript("OnClick",_G[prefix.."OnClick"])
        b:SetScript("OnEvent",_G[prefix.."OnEvent"])
        _G[prefix.."OnLoad"](b)
    end
    local friendly=f.NewPlayerFriendlyButton.CheckButton
    -- The census holds no type for these children; LFGListing.xml declares each as a CheckButton.
    for _,b in ipairs({friendly,f.SoloRoleButtons.Tank.CheckButton,f.SoloRoleButtons.Healer.CheckButton,f.SoloRoleButtons.DPS.CheckButton}) do
        b.kind="CheckButton"
    end
    if not era then a.LevelRangesCheckbox.Checkbox.kind="CheckButton" end
    local function check(self)
        if self.CheckButton:IsEnabled() then self.CheckButton:Click() end
    end
    f.NewPlayerFriendlyButton:SetScript("OnClick",check)
    for _,key in ipairs({"Tank","Healer","DPS"}) do
        local role=f.SoloRoleButtons[key]
        role:SetScript("OnClick",check)
        role.CheckButton:SetScript("OnClick",function(self,button)
            PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
            if self.onClick then self.onClick(self,button) end
            if not f:SaveSoloRoles() then self:SetChecked(not self:GetChecked()) end
        end)
    end
    friendly:SetScript("OnClick",LFGListingNewPlayerFriendlyButtonCheckButton_OnClick)
    friendly:SetScript("OnShow",LFGListingNewPlayerFriendlyButtonCheckButton_OnShow)
    f:OnLoad()
    f:SetScript("OnShow",f.OnShow)
    f:SetScript("OnEvent",f.OnEvent)
end
