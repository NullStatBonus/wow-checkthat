-- Blizzard_GroupFinder_VanillaStyle/Blizzard_LFGVanilla_{Browse,ParentFrame}.lua
local st,installed,era=...
if not rawget(_G,"LFGBrowseMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_lfgbrowse.lua"
            installed[#installed+1]=path
        end
    end
end
local api,browse,category,activity={},{},{},{}
local filter="disableSuggestedLevelActivityFilter"
local function sortByName(ids,info)
    table.sort(ids,function(a,b)
        local x,i=info(a)
        local y,j=info(b)
        if i and j and i~=j then return i<j end
        if x and y and x~=y then return strcmputf8i(x,y)<0 end
        return a<b
    end)
end
function api.LFGUtil_SortActivityGroupIDs(ids) sortByName(ids,C_LFGList.GetActivityGroupInfo) end
function api.LFGUtil_SortActivityIDs(ids)
    sortByName(ids,function(id)
        local a=C_LFGList.GetActivityInfoTable(id)
        return LFGUtil_GetActivityInfoName(a),a.orderIndex
    end)
end
function api.LFGUtil_OrganizeActivitiesByActivityGroup(ids)
    local groups={}
    for _,id in ipairs(ids) do
        local a=C_LFGList.GetActivityInfoTable(id)
        if a then
            local key=a.groupFinderActivityGroupID
            groups[key]=groups[key] or {}
            table.insert(groups[key],id)
        end
    end
    for _,group in pairs(groups) do LFGUtil_SortActivityIDs(group) end
    return groups
end
function category:OnLoad()
    self:SetWidth(118)
    self:SetDefaultText(CATEGORY)
    self:SetSelectionTranslator(function(item) return item.text end)
    self:Reset()
end
function category:GetValue() return self.selectedCategoryID end
function category:SetValue(id)
    self.selectedCategoryID=id
    self:SetupDropdown()
end
function category:Reset() self:SetValue(0) end
function category:SetupDropdown()
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_LFG_BROWSE_CATEGORY")
        local active=C_LFGList.HasActiveEntryInfo()
        local ids=C_LFGList.GetAvailableCategories()
        if active then
            root:CreateRadio(LFG_SELF_LISTING,function() return false end,function() LFGBrowseFrame:SearchActiveEntry() end)
        elseif #ids==0 then root:CreateRadio(LFG_TYPE_NONE) end
        local function selected(id) return self:GetValue()==id end
        local function choose(id)
            self:SetValue(id)
            LFGBrowseCategoryButton_OnClick()
        end
        for _,id in ipairs(ids) do
            if #LFGUtil_GetFilteredActivities(id)>0 then
                root:CreateRadio(C_LFGList.GetLfgCategoryInfo(id).name,selected,choose,id)
            end
        end
    end)
end
function api.LFGBrowseCategoryButton_OnClick()
    LFGBrowseFrame.ActivityDropdown:Reset()
    LFGBrowse_DoSearch()
end
function activity:OnLoad()
    self.selectedValues={}
    self:SetWidth(167)
    self:SetDefaultText(LFGBROWSE_ACTIVITY_HEADER_DEFAULT)
    self:UpdateHeader()
    self:Reset()
end
function activity:UpdateHeader()
    local n=#self.selectedValues
    if n==0 then
        self:OverrideText(LFGBROWSE_ACTIVITY_HEADER_DEFAULT)
        self.ResetButton:Hide()
        return
    end
    if n==1 then
        self:OverrideText(LFGUtil_GetActivityInfoName(C_LFGList.GetActivityInfoTable(self.selectedValues[1])))
    else self:OverrideText(string.format(LFGBROWSE_ACTIVITY_HEADER,n)) end
    if era then self.ResetButton:Show() else self.ResetButton:SetShown(self.showResetButton) end
end
function activity:Reset()
    self:ValueReset()
    self:SetupDropdown()
end
function activity:ValueReset()
    wipe(self.selectedValues)
    self:UpdateHeader()
end
function activity:ValueIsSelected(id) return tContains(self.selectedValues,id) end
function activity:ValueSetSelected(id,value)
    if not value then tDeleteItem(self.selectedValues,id)
    elseif not tContains(self.selectedValues,id) then table.insert(self.selectedValues,id) end
    self:UpdateHeader()
end
function activity:ValueToggleSelected(id) self:ValueSetSelected(id,not self:ValueIsSelected(id)) end
local function activities()
    local id=LFGBrowseFrame.CategoryDropdown:GetValue()
    return id>0 and LFGUtil_GetFilteredActivities(id) or {}
end
function activity:SetAllValuesForActivityGroup(group,value)
    for _,id in ipairs(activities()) do
        if LFGUtil_GetActivityGroupForActivity(id)==group then self:ValueSetSelected(id,value) end
    end
end
function activity:IsAnyValueSelectedForActivityGroup(group)
    for _,id in ipairs(activities()) do
        if LFGUtil_GetActivityGroupForActivity(id)==group and self:ValueIsSelected(id) then return true end
    end
    return false
end
function activity:SetupDropdown()
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_LFG_BROWSE_ACTIVITY")
        local enabled=LFGBrowseFrame.CategoryDropdown:GetValue()>0
        self:SetEnabled(enabled)
        if not enabled then self:ValueReset() return end
        local function selected(id) return self:ValueIsSelected(id) end
        local function toggle(id) self:ValueToggleSelected(id) end
        local function any(group) return self:IsAnyValueSelectedForActivityGroup(group) end
        local function toggleGroup(group)
            self:SetAllValuesForActivityGroup(group,not any(group))
            LFGBrowse_DoSearch()
        end
        local groups=LFGUtil_OrganizeActivitiesByActivityGroup(activities())
        local keys=GetKeysArray(groups)
        LFGUtil_SortActivityGroupIDs(keys)
        for _,key in ipairs(keys) do
            local parent=root
            if key~=0 then
                local menu=root:CreateCheckbox(C_LFGList.GetActivityGroupInfo(key),any,toggleGroup,key)
                if #keys>1 then parent=menu end
            end
            for _,id in pairs(groups[key]) do
                local label=LFGUtil_GetActivityInfoName(C_LFGList.GetActivityInfoTable(id))
                if key~=0 and #keys==1 then label=string.format(LFG_LIST_INDENT,label) end
                parent:CreateCheckbox(label,selected,toggle,id)
            end
        end
    end)
end
function api.LFGBrowseActivityDropDownResetButton_OnClick(self)
    self:GetParent():ValueReset()
    LFGBrowse_DoSearch()
end
function browse:RefreshDropdowns()
    self.CategoryDropdown:SetupDropdown()
    self.ActivityDropdown:SetupDropdown()
end
function browse:ResetDropdowns()
    self.CategoryDropdown:Reset()
    self.ActivityDropdown:Reset()
end
function browse:ActivityFiltersChanged() self:ResetDropdowns() end
function api.LFGBrowse_DoSearch()
    local f=LFGBrowseFrame
    if f.searching then return end
    local id=f.CategoryDropdown:GetValue()
    if id<=0 then return end
    local ids=f.ActivityDropdown.selectedValues
    C_LFGList.Search(id,0,0,nil,false,nil,#ids==0 and LFGUtil_GetFilteredActivities(id) or ids)
    f.searching,f.searchFailed=true,false
    f:UpdateResults()
end
function api.LFGBrowseSearchButton_OnClick() LFGBrowse_DoSearch() end
local function selectActivities(self,ids)
    local first=0
    self.ActivityDropdown:ValueReset()
    for _,id in ipairs(ids) do
        if id~=0 then
            local a=C_LFGList.GetActivityInfoTable(id)
            if era or a then
                if first==0 then
                    first=a.categoryID
                    self.CategoryDropdown:SetValue(first)
                end
                if a.categoryID==first then self.ActivityDropdown:ValueSetSelected(id,true) end
            end
        end
    end
end
function browse:SetSelectedSearchActivities(ids)
    if not self.CategoryDropdown or not self.ActivityDropdown then return end
    if ids then selectActivities(self,ids) end
    self.ActivityDropdown:SetEnabled(true)
    LFGBrowse_DoSearch()
end
function browse:SearchActiveEntry()
    if not self.CategoryDropdown or not self.ActivityDropdown then return end
    local entry=C_LFGList.GetActiveEntryInfo()
    if entry then
        if era then selectActivities(self,entry.activityIDs) else self:SetSelectedSearchActivities(entry.activityIDs) end
    end
    LFGBrowse_DoSearch()
end
function browse:ShowSearchForActivities(ids)
    LFGVanilla_ShowFrame(LFGPARENT_BROWSING_TAB_INDEX)
    if ids then self:SetSelectedSearchActivities(ids) end
    LFGBrowse_DoSearch()
end
function browse:OnEvent(event,value,extra)
    if event=="CVAR_UPDATE" and value==filter then self:ActivityFiltersChanged()
    elseif event=="LFG_LIST_AVAILABILITY_UPDATE" then self:RefreshDropdowns()
    elseif event=="LFG_LIST_SEARCH_RESULTS_RECEIVED" or event=="LFG_LIST_SEARCH_FAILED" then
        self.searching,self.searchFailed=false,event=="LFG_LIST_SEARCH_FAILED"
        self:UpdateResultList()
    elseif not era and event=="LFG_LIST_SHOW_SEARCH" then
        if extra then SetCVar(filter,true) end
        self:ShowSearchForActivities(value)
    elseif event=="REPORT_PLAYER_RESULT" and value and extra==Enum.ReportType.GroupFinderPosting then
        LFGBrowseFrame:UpdateResultList()
    end
end
function browse:OnShow()
    self:RefreshDropdowns()
    self:UpdateResultList()
    LFGParentFrameTab1:SetPoint("BOTTOMLEFT",16,45)
    LFGParentFrameTab2:SetPoint("LEFT",LFGParentFrameTab1,"RIGHT",-14,-2)
end
function browse:UpdateResultList()
    self.totalResults,self.results=C_LFGList.GetFilteredSearchResults()
    LFGBrowseUtil_SortSearchResults(self.results)
    self:UpdateResults()
end
function browse:UpdateResults()
    self.selectionBehavior:ClearSelections()
    self.ScrollBox:RemoveDataProvider()
    if self.searching then self.SearchingSpinner:Show()
    else
        self.SearchingSpinner:Hide()
        if self.totalResults==0 or self.searchFailed then
            self.NoResultsFound:Show()
            self.NoResultsFound:SetText(self.searchFailed and LFG_LIST_SEARCH_FAILED or LFG_LIST_NO_RESULTS_FOUND)
        else
            self.NoResultsFound:Hide()
            local data=era and CreateDataProvider() or CreateTreeDataProvider()
            local subtree,last
            for i,id in ipairs(self.results) do
                local row={resultID=id}
                if not era then
                    row.index=i
                    local info=C_LFGList.GetSearchResultInfo(id)
                    local key
                    if not info.hasSelf then key=info.numMembers<=1 and 1 or 2 end
                    if LFGVANILLA_SETTING_BROWSE_SHOW_COLLAPSIBLE_CATEGORIES and key and key~=last then
                        subtree,last=data:Insert({dividerType=key}),key
                    end
                    if subtree then row.category=key end
                end
                local parent=subtree or data
                parent:Insert(row)
            end
            self.ScrollBox:SetDataProvider(data,ScrollBoxConstants.RetainScrollPosition)
        end
    end
    self:UpdateButtonState()
end
local function selectedID()
    local row=LFGBrowseFrame.selectionBehavior:GetSelectedElementData()[1]
    if row then return (era and row or row.data).resultID end
end
function browse:ValidateSelection()
    local id=self.selectionBehavior:HasSelection() and selectedID()
    if id then
        local result=C_LFGList.GetSearchResultInfo(id)
        if not result or result.isDelisted then self.selectionBehavior:ClearSelections() end
    end
end
function api.LFGBrowseUtil_GetInviteActionForResult(id)
    local r=id and C_LFGList.GetSearchResultInfo(id)
    if r and r.numMembers==1 and (not IsInGroup() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        return GROUP_INVITE,function()
            if era then InviteToGroup(r.leaderName) else C_PartyInfo.InviteUnit(r.leaderName) end
        end
    end
    return GROUP_INVITE,nil
end
function browse:UpdateButtonState()
    local selected=self.selectionBehavior:HasSelection()
    local text,invite=LFGBrowseUtil_GetInviteActionForResult(selected and selectedID() or nil)
    self.GroupInviteButton:SetText(text)
    self.GroupInviteButton.inviteFunc=invite
    self.SendMessageButton:SetEnabled(selected)
    self.GroupInviteButton:SetEnabled(selected and invite)
    self.RefreshButton:SetEnabled(not self.searching)
end
function api.LFGBrowseGroupInviteButton_OnClick(self) self.inviteFunc() end
function api.LFGBrowseSendMessageButton_OnClick()
    local id=selectedID()
    local r=id and C_LFGList.GetSearchResultInfo(id)
    if r then ChatFrameUtil.SendTell(r.leaderName) end
end
local function delist()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    if C_LFGList.HasActiveEntryInfo() then
        LFGListingFrame:RemoveListing()
        LFGBrowse_DoSearch()
        LFGParentFrameTab1_OnClick()
    end
end
function browse:CreateSearchEntryMenu(entry)
    local r=C_LFGList.GetSearchResultInfo(entry.resultID)
    if not r then return end
    MenuUtil.CreateContextMenu(LFGBrowseFrame.SearchEntryDropDown,function(_,root)
        root:CreateTitle(r.leaderName)
        root:CreateButton(SEND_MESSAGE,function() ChatFrameUtil.SendTell(r.leaderName) end):SetEnabled(r.leaderName~=nil)
        local label,invite=LFGBrowseUtil_GetInviteActionForResult(entry.resultID)
        root:CreateButton(label,invite):SetEnabled(invite~=nil)
        root:CreateButton(LFG_LIST_REPORT_GROUP_FOR,function() LFGBrowseUtil_ReportListing(entry.resultID,r.leaderName) end)
        root:CreateButton(REPORT_GROUP_FINDER_ADVERTISEMENT,function() LFGBrowseUtil_ReportAdvertisement(entry.resultID,r.leaderName) end)
    end)
end
local function report(id)
    local info=ReportInfo:CreateReportInfoFromType(Enum.ReportType.GroupFinderPosting)
    info:SetGroupFinderSearchResultID(id)
    return info
end
function api.LFGBrowseUtil_ReportListing(id,name) ReportFrame:InitiateReport(report(id),name) end
function api.LFGBrowseUtil_ReportAdvertisement(id,name)
    ReportFrame:Hide()
    local info=report(id)
    ReportFrame:SetMinorCategoryFlag(Enum.ReportMinorCategory.Advertisement,true)
    ReportFrame:SetMajorType(Enum.ReportMajorCategory.InappropriateCommunication)
    ReportFrame:InitiateReport(info,name,nil,nil,true)
end
local function openRoles(id)
    local counts=C_LFGList.GetSearchResultMemberCounts(id)
    local roles=C_LFGListRoles.GetRoles()
    local tank=counts.TANK_REMAINING>0 and roles.tank
    local heal=counts.HEALER_REMAINING>0 and roles.healer
    return tank or heal or counts.DAMAGER_REMAINING>0 and roles.dps,tank,heal
end
function api.LFGBrowseUtil_SortSearchResults(ids)
    local active=C_LFGList.GetActiveEntryInfo()
    local party=GetGroupMemberCounts()
    local order={"TANK","HEALER","DAMAGER"}
    if active and party then
        for _,id in ipairs(active.activityIDs) do
            local a=C_LFGList.GetActivityInfoTable(id)
            if a and a.useDungeonRoleExpectations then
                for _,role in ipairs({"TANK","HEALER","DAMAGER"}) do
                    if party[role]>=(role=="DAMAGER" and 3 or 1) then
                        tDeleteItem(order,role)
                        table.insert(order,role)
                    end
                end
                break
            end
        end
    end
    local function matches(r)
        for _,id in ipairs(active.activityIDs) do
            if tContains(r.activityIDs,id) then return true end
        end
        return false
    end
    table.sort(ids,function(a,b)
        local x,y=C_LFGList.GetSearchResultInfo(a),C_LFGList.GetSearchResultInfo(b)
        if x.hasSelf~=y.hasSelf then return x.hasSelf end
        if active then
            local m,n=matches(x),matches(y)
            if m~=n then return m end
        end
        local solo=x.numMembers==1
        if solo~=(y.numMembers==1) then
            if IsInGroup() then return solo end
            return not solo
        end
        if solo then
            local p,q=C_LFGList.GetSearchResultMemberCounts(a),C_LFGList.GetSearchResultMemberCounts(b)
            for _,role in ipairs(order) do
                local key="LEADER_ROLE_"..role
                if p[key]~=q[key] then return p[key] end
                if p[key] then break end
            end
        else
            local p,t,h=openRoles(a)
            local q,u,j=openRoles(b)
            if p~=q then return p end
            if x.numMembers~=y.numMembers then return x.numMembers>y.numMembers end
            if t~=u then return t end
            if h~=j then return h end
        end
        if x.age~=y.age then return x.age>y.age end
        return a<b
    end)
end
function browse:OnLoad()
    for _,event in ipairs({"CVAR_UPDATE","LFG_LIST_AVAILABILITY_UPDATE","LFG_LIST_SEARCH_FAILED",
        "LFG_LIST_SEARCH_RESULTS_RECEIVED","REPORT_PLAYER_RESULT"}) do self:RegisterEvent(event) end
    if not era then self:RegisterEvent("LFG_LIST_SHOW_SEARCH") end
    self.results,self.searchFailed,self.searching,self.totalResults={},false,false,0
    local box,bar=self.ScrollBox,self.ScrollBar
    local view=era and CreateScrollBoxListLinearView() or CreateScrollBoxListTreeListView(0,0,0,0,0,0)
    view:SetElementFactory(function(factory,node)
        if era then
            factory("LFGBrowseSearchEntryTemplate",LFGBrowseSearchEntry_Init)
        elseif node.data.dividerType then
            local key=node.data.dividerType
            factory("LFGBrowseSearchEntryGroupingTemplate",function(frame,element)
                if key==1 then frame.CategoryLabel:SetText(LFG_LIST_CATEGORY_SOLO_PLAYERS)
                elseif key==2 then frame.CategoryLabel:SetText(LFG_LIST_CATEGORY_GROUPS)
                else frame.CategoryLabel:Hide() end
                frame:SetScript("OnClick",function(button)
                    element:ToggleCollapsed(self.setCollapsedChildren,TreeDataProviderConstants.DoInvalidation)
                    button.ExpandIcon:SetShown(element.collapsed)
                    button.CollapseIcon:SetShown(not element.collapsed)
                end)
            end)
        else
            local name=node.data.category and "LFGBrowseNestedSearchEntryTemplate" or "LFGBrowseSearchEntryTemplate"
            factory(name,function(frame,element) LFGBrowseSearchEntry_Init(frame,element.data,self) end)
        end
    end)
    if era then view:SetElementExtent(36) end
    ScrollUtil.InitScrollBoxListWithScrollBar(box,bar,view)
    local top=CreateAnchor("TOPLEFT",era and 22 or box.AnchorOffsetLeft,era and -128 or box.AnchorOffsetTop)
    local bottom=era and 102 or box.AnchorOffsetBottom
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(box,bar,
        {top,CreateAnchor("BOTTOMRIGHT",era and -66 or box.AnchorOffsetRight-box.ScrollBarWidth,bottom)},
        {top,CreateAnchor("BOTTOMRIGHT",era and -38 or box.AnchorOffsetRight,bottom)})
    self.selectionBehavior=ScrollUtil.AddSelectionBehavior(box,SelectionBehaviorFlags.Deselectable)
    self.selectionBehavior:RegisterCallback(SelectionBehaviorMixin.Event.OnSelectionChanged,function(_,data,selected)
        local frame=self.ScrollBox:FindFrame(data)
        if frame then LFGBrowseSearchEntry_SetSelection(frame,selected) end
        self:UpdateButtonState()
    end,self)
    self:UpdateButtonState()
    if C_LFGList.HasActiveEntryInfo() then LFGParentFrame_SearchActiveEntry() end
    if not era and LFGVANILLA_SETTING_MODERN_STYLE then self.TitleContainer.TitleText:SetText(LFG_TITLE) end
end
function api.LFGBrowseSearchEntry_SetSelection(self,selected)
    self.Selected:SetShown(selected)
    if selected then self.Highlight:Hide()
    elseif era and MouseIsOver(self) or not era and InputUtil.IsMouseOver(self) then self.Highlight:Show() end
end
function api.LFGBrowseSearchEntry_OnLoad(self)
    self:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
    self:RegisterForClicks("LeftButtonUp","RightButtonUp")
end
function api.LFGBrowseSearchEntry_OnClick(self,button)
    if self.isDelisted or self.hasSelf then return end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    if button=="LeftButton" then LFGBrowseFrame.selectionBehavior:ToggleSelect(self)
    elseif button=="RightButton" then LFGBrowseFrame:CreateSearchEntryMenu(self) end
end
function api.LFGBrowseSearchEntry_OnEvent(self,event,id)
    if event=="LFG_LIST_SEARCH_RESULT_UPDATED" and id==self.resultID then
        LFGBrowseFrame:ValidateSelection()
        LFGBrowseSearchEntry_Update(self)
    end
end
function api.LFGBrowseSearchEntry_OnEnter(self)
    LFGBrowseSearchEntryTooltip_UpdateAndShow(LFGBrowseSearchEntryTooltip,self.resultID)
    LFGBrowseSearchEntryTooltip:SetPoint("TOPLEFT",self,"TOPRIGHT",8,38)
    if not self.Selected:IsShown() then self.Highlight:Show() end
end
function api.LFGBrowseSearchEntry_OnLeave(self)
    LFGBrowseSearchEntryTooltip:Hide()
    self.Highlight:Hide()
end
function api.LFGBrowseSearchEntryTooltip_Load(self)
    if not era then self:TooltipBackdropOnLoad() end
    self.memberPool=CreateFramePool("FRAME",self,"LFGBrowseSearchEntryTooltipGroupMember")
    self.activityPool=CreateFontStringPool(self,"ARTWORK",0,"LFGBrowseSearchEntryTooltipActivityNameTemplate")
    self.completedEncounterPool=CreateFontStringPool(self,"ARTWORK",0,"LFGBrowseSearchEntryTooltipCompletedEncounterTemplate")
end
function api.LFGBrowseUtil_MapRoleStatesToRoleIcons(icons,tank,heal,dps,simple,disabled)
    local n=0
    local function add(role)
        n=n+1
        local icon=icons[n]
        icon:SetAtlas("groupfinder-icon-role-"..(simple and "micro-" or "large-")..role,false)
        icon:SetDesaturated(disabled)
        icon:Show()
    end
    if tank then add("tank") end
    if heal then add("heal") end
    if dps then add("dps") end
    for i=n+1,#icons do icons[i]:Hide() end
end
function api.LFGBrowseUtil_GetBestDisplayTypeForActivityIDs(ids)
    local best,priority,max=nil,0,0
    for _,id in ipairs(ids) do
        local a=C_LFGList.GetActivityInfoTable(id)
        if a then
            for i,name in ipairs({"HideAll","ClassEnumerate","RoleEnumerate","PlayerCount","RoleCount","Comment"}) do
                if i>priority and a.displayType==Enum.LFGListDisplayType[name] then
                    best,priority=a.displayType,i
                end
            end
            max=math.max(max,a.maxNumPlayers)
        end
    end
    return best,max
end
bind("LFGBrowseOptionsButton",{OnLoad=LFGListingOptionsButton.OnLoad,SetupOptionsMenu=LFGListingOptionsButton.SetupOptionsMenu})
bind("LFGBrowseGroupInviteButtonMixin",{OnClick=api.LFGBrowseGroupInviteButton_OnClick})
bind("LFGBrowseSendMessageButtonMixin",{OnClick=api.LFGBrowseSendMessageButton_OnClick})
bind("LFGBrowseDelistButtonMixin",{OnClick=delist})
bind("LFGBrowseCategoryDropdownMixin",category)
bind("LFGBrowseActivityDropdownMixin",activity)
bind("LFGBrowseMixin",browse)
bind(nil,api)
