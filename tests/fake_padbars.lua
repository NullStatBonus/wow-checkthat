-- Forever Blizzard_GamepadActionBars/{ActionBar,GamepadOverrideBarMixin}.lua
local st,installed=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_padbars.lua"
            installed[#installed+1]=path
        end
    end
end
local function setter(field)
    return function(self,value) self[field]=value end
end
local function size() return Constants.GamepadActionBarConstants.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR_GROUP end
local function groups(self,fn)
    for i=1,size() do
        local key="ActionButton"..i
        fn(self.Left[key],i)
        fn(self.Right[key],i+size())
    end
end
local function sequence(field)
    return function(self,nextSequence)
        local old=self[field]
        local restart=old and old:IsPlaying()
        if restart then old:Stop() end
        self[field]=nextSequence
        if restart then nextSequence:Start() end
    end
end
local bar={
    SetIsActionBarUsableFunc=setter("IsActionBarUsable"),
    SetActionBarShowSetting=setter("actionBarShowSetting"),
    SetShowCheckedStateOnExpand=setter("showCheckedStateOnOnExpand"),
    SetExpandSequence=sequence("expandSequence"),
    SetCollapseSequence=sequence("collapseSequence"),
}
function bar:InitActionButtons()
    self.actionButtons={}
    groups(self,function(b,i)
        self.actionButtons[i]=b
        b:SetButtonIndexOnActionBar(i)
        b:SetAttribute("showgrid",1)
        b:Show()
        b.HotKey:Hide()
        b.HotKey.Show=function() end
        b:SetActionBarParent(self)
        b.ButtonIcon:SetSize(20,20)
    end)
end
function bar:ApplyKeyValueCustomizations()
    if self.crossbarBackgroundAtlas then
        self.LeftButtonFrame:SetAtlas(self.crossbarBackgroundAtlas)
        self.RightButtonFrame:SetAtlas(self.crossbarBackgroundAtlas)
    end
    if self.identifierIconAtlas then self.IdentifierIcon:SetAtlas(self.identifierIconAtlas) end
end
function bar:OnLoad()
    self.supportsActionButtonPaging=false
    self.IsActionBarUsable=function() return false end
    GamepadActionBarStyleUtil.ApplyCollapsedActionBarStyle(self,0)
    self:RegisterEvent("PLAYER_SOFT_ENEMY_CHANGED")
    self:ApplyKeyValueCustomizations()
    self:InitActionButtons()
end
function bar:OnEvent(event)
    if event=="PLAYER_SOFT_ENEMY_CHANGED" and not self.isGamepadPossessBar then
        for _,b in ipairs(self.actionButtons) do b:UpdateUsable() end
    end
end
function bar:HideButtonIcons() groups(self,function(b) b.ButtonIcon:Hide() end) end
function bar:ShowButtonIcons() groups(self,function(b) b.ButtonIcon:Show() end) end
function bar:ExpandActionButtons()
    GamepadActionBarStyleUtil.ApplyExpandedActionBarStyle(self,self.appliedStyle)
end
function bar:CollapseActionButtons()
    GamepadActionBarStyleUtil.ApplyCollapsedActionBarStyle(self,self.appliedStyle)
    for _,b in ipairs(self.actionButtons) do
        if b:IsEnabled() then b:SetButtonState("NORMAL") end
    end
end
local function collapse(self)
    if self.actionBarScaledUp then
        self:CollapseActionButtons()
        self.actionBarScaledUp=false
    end
end
function bar:ShowHighlight()
    if not self:IsActionBarUsable() then return end
    local parent=self.pagingUnitOwner:GetParent()
    if parent.showButtonIcons then self:ShowButtonIcons() else self:HideButtonIcons() end
    self:SetFrameLevel(5)
    self.BackgroundFocus:SetShown(parent.showHighlight)
    if parent.shouldExpand then
        self:ExpandActionButtons()
        self.actionBarScaledUp=true
    else collapse(self) end
end
function bar:HideHighlight()
    self:HideButtonIcons()
    self:SetFrameLevel(4)
    if self.BackgroundFocus:IsShown() then self.BackgroundFocus:Hide() end
    collapse(self)
    self.LeftButtonFrame:Hide()
    self.RightButtonFrame:Hide()
end
function bar:RefreshActionBarVisibility()
    local owner=self.pagingUnitOwner
    self:SetShown(InputUtil.IsGamepadUIEnabled() and not owner:IsAnyOverrideBarOverridingActionBar(self)
        and owner:GetCurrentPage()~=Constants.GamepadActionBarConstants.GAMEPAD_ACTION_BAR_PAGE_UNIT_SPECIAL_PAGE_INDEX
        and (not owner:ShouldUseCompactLayout() or owner:GetActiveBar()==self)
        and (owner:GetParent().showEmptyBars or not self:IsBarEmpty()) or false)
end
local function pageable(self)
    assert(self.supportsActionButtonPaging,"This function should not be used on gamepad action bars that don't support action button paging.")
end
local function storage(page,id)
    return GamepadActionBarBindingUtil.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID(page,id)
end
function bar:IsBarEmpty()
    for _,b in ipairs(self.actionButtons) do
        if self.supportsActionButtonPaging and not GamepadActionBarBindingUtil.IsBindablePageUnitSlotID(assert(b:GetGamepadPageUnitSlotID())) then return false end
        if b:HasAction() then return false end
    end
    return true
end
function bar:IsBarEmptyOnPage(page)
    pageable(self)
    if not GamepadActionBarBindingUtil.IsStandardGamepadPageNum(page) then return true end
    for _,b in ipairs(self.actionButtons) do
        local id=assert(b:GetGamepadPageUnitSlotID())
        if not GamepadActionBarBindingUtil.IsBindablePageUnitSlotID(id) or GetActionInfo(storage(page,id)) then return false end
    end
    return true
end
function bar:DebugPrintActionBarButtonInfoForPage(page)
    pageable(self)
    if self.DisplayName then print(self.DisplayName..":") end
    for _,b in ipairs(self.actionButtons) do
        local id=assert(b:GetGamepadPageUnitSlotID())
        local info="Hardcoded Action"
        if GamepadActionBarBindingUtil.IsBindablePageUnitSlotID(id) then
            local slot=storage(page,id)
            local kind,action,sub=GetActionInfo(slot)
            info="StorageID = "..slot..", "..(kind and tostring(kind)..", "..tostring(action or nil)..", "..tostring(sub or nil) or "Empty")
        end
        print("PageUnitSlotID = "..id..", "..info)
    end
    print("\n")
end
function bar:MarkBarAsPageable() self.supportsActionButtonPaging=true end
function bar:UpdateDisplayedActionsToPageUnitCurrentPage()
    if not self.supportsActionButtonPaging then return end
    local page=self.pagingUnitOwner:GetCurrentPage()
    for i=1,Constants.GamepadActionBarConstants.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR do
        self.actionButtons[i]:UpdatePageableGamepadButtonAction(page)
    end
end
function bar:UpdateActionButtonsStateAndFlash()
    groups(self,function(b) b:UpdateFlash() b:UpdateState() end)
end
function bar:RefreshSpellHighlights()
    groups(self,function(b) SharedActionButton_RefreshSpellHighlight(b,false) end)
end
function bar:SetActionButtonsSaturation(value)
    groups(self,function(b) b:DesaturateHierarchy(value) end)
end
function bar:UpdateButtonsEmptySlotBackgroundTexture()
    for _,b in ipairs(self.actionButtons) do b:UpdateEmptySlotBackgroundTexture() end
end
function bar:DisableActionButtonGameplayFeedback()
    for _,b in ipairs(self.actionButtons) do b:DisableGameplayFeedback() end
end
function bar:SetPagingUnitOwner(owner)
    self.pagingUnitOwner=owner
    self:ReinitializeSequences()
end
function bar:ReinitializeSequences()
    if self.collapseSequence then self.collapseSequence:Reinitialize() end
    if self.expandSequence then self.expandSequence:Reinitialize() end
end
function bar:GetActionButtonByIndex(i) return self.actionButtons[i] end
function bar:GetActionButtonUsingButtonName(name)
    local i=tonumber(name:sub(-1))
    if not i then return end
    if i<=size() then return self.Left["ActionButton"..i] end
    return self.Right["ActionButton"..(i-size())]
end
function bar:GetPermaboundState()
    local left,right=true,true
    local function shown(b) return b.PermaboundOverlay and b.PermaboundOverlay:IsShown() end
    for i=1,size() do
        local key="ActionButton"..i
        left=left and shown(self.Left[key])
        right=right and shown(self.Right[key])
        if not left and not right then break end
    end
    return left,right
end
bind("GamepadActionBarMixin",bar)

local override={}
function override:OnLoad()
    GamepadActionBarMixin.OnLoad(self)
    assert(self.overrideCVar,"Make sure to set an overrideCVar key value in XML.")
    assert(self.overrideCVarChangedEvent,"Make sure to set an overrideCVarChangedEvent key value in XML")
    self:RegisterEvent(self.overrideCVarChangedEvent)
    self.overrideMap={}
    self.isOverrideBarActive=false
end
function override:OnEvent(event,...)
    GamepadActionBarMixin.OnEvent(self,event,...)
    if event==self.overrideCVarChangedEvent then self:OnOverrideCVarChanged(...) end
end
function override:SetOverrideMapping(value,anchor,page)
    self.overrideMap[value]={anchor=anchor,page=page}
end
function override:GetLinkedOverrideBarAnchorFrame(value)
    return self.overrideMap[tonumber(value)].anchor(self.pagingUnitOwner)
end
function override:GetLinkedOverrideBarPage(value) return self.overrideMap[tonumber(value)].page end
function override:GetActionBarLinkedWithOverrideBar() return self:GetParent().Bar end
function override:GetOverrideCVarValue() return GetCVar(self.overrideCVar) end
function override:IsOverrideBarActive() return self.isOverrideBarActive end
function override:ApplyInitialOverridePositioning()
    local value=self:GetOverrideCVarValue()
    self:OnOverrideCVarChanged(value,value)
end
function override:UpdateOverrideBarPositioning()
    local anchor=self:GetLinkedOverrideBarAnchorFrame(self:GetOverrideCVarValue())
    self:ClearAllPoints()
    self:SetParent(anchor)
    self:SetPoint("CENTER")
end
function override:OnOverrideCVarChanged(old,new)
    if not self.isOverrideBarActive then self:UpdateOverrideBarPositioning() return end
    local page=self.pagingUnitOwner:GetCurrentPage()
    if self:GetLinkedOverrideBarPage(old)==page then self:RevertOverrideBarModifications() end
    self:UpdateOverrideBarPositioning()
    if self:GetLinkedOverrideBarPage(new)==page then self:ApplyOverrideBarModifications() end
end
local function move(icon,target)
    local point,_,relative,x,y=icon:GetPoint()
    icon:ClearAllPoints()
    icon:SetPoint(point,target,relative,x,y)
    icon:SetParent(target)
    target.modifierIcon=icon
    target:ReinitializeSequences()
end
function override:ApplyOverrideBarModifications()
    local linked=self:GetActionBarLinkedWithOverrideBar()
    linked:Hide()
    if self.pagingUnitOwner:IsAnyOverrideBarOverridingActionBar(self) then return end
    self:Show()
    self.pagingUnitOwner:ActionBarModKeyDownStateCheck()
    if linked.modifierIcon then move(linked.modifierIcon,self) end
end
function override:RevertOverrideBarModifications()
    local linked=self:GetActionBarLinkedWithOverrideBar()
    self:UpdateOverrideBarPositioning()
    linked:RefreshActionBarVisibility()
    self:Hide()
    self.pagingUnitOwner:ActionBarModKeyDownStateCheck()
    local icon=linked.modifierIcon
    if icon and icon:GetParent()==self then move(icon,linked) end
end
local function linkedPage(self)
    return self:GetLinkedOverrideBarPage(self:GetOverrideCVarValue())
end
function override:RefreshActionBarVisibility()
    if not self.isOverrideBarActive or linkedPage(self)~=self.pagingUnitOwner:GetCurrentPage() then
        self:Hide()
        return
    end
    return GamepadActionBarMixin.RefreshActionBarVisibility(self)
end
function override:IsBarActivelyOverridingActionBar(other)
    local linked=self:GetActionBarLinkedWithOverrideBar()
    local page,current=linkedPage(self),self.pagingUnitOwner:GetCurrentPage()
    return self.isOverrideBarActive and linked==other and current==page
end
function override:PageChangeHandler(old)
    local current,page=self.pagingUnitOwner:GetCurrentPage(),linkedPage(self)
    if not self.isOverrideBarActive then return end
    if old==page then self:RevertOverrideBarModifications()
    elseif current==page then self:ApplyOverrideBarModifications() end
end
function override:ActivateOverrideBar()
    self.isOverrideBarActive=true
    if linkedPage(self)==self.pagingUnitOwner:GetCurrentPage() then self:ApplyOverrideBarModifications() end
end
function override:DeactivateOverrideBar()
    self.isOverrideBarActive=false
    self:RevertOverrideBarModifications()
    self.pagingUnitOwner:RefreshPageTrackerSpecialPageSlotVisibility()
    self.pagingUnitOwner:HandleSpecialPageActiveStateChange()
end
function override:ActivateOrDeactivateOverrideBar(active)
    if active then self:ActivateOverrideBar() else self:DeactivateOverrideBar() end
end
bind("GamepadOverrideBarMixin",override)

-- ActionBindingUtil and PageUnit. Reserved UI buttons consume no storage.
if not rawget(_G,"GamepadActionBarPageUnitMixin") then return end
local c=Constants.GamepadActionBarConstants
local pages=c.NUM_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT
local standard=c.NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT
local special=c.GAMEPAD_ACTION_BAR_PAGE_UNIT_SPECIAL_PAGE_INDEX
local reserved=c.NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT
local slots=c.NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT_STANDARD_PAGE
local util={}
function util.IsValidGamepadPageNumber(n) return n>0 and n<=pages end
function util.IsStandardGamepadPageNum(n) return n>0 and n<=standard end
function util.IsReservedPageUnitSlotID(id) return id>=5 and id<5+reserved end
function util.IsValidGamepadPageUnitSlotID(id) return id>0 and id<=slots end
function util.IsBindablePageUnitSlotID(id)
    return util.IsValidGamepadPageUnitSlotID(id) and not util.IsReservedPageUnitSlotID(id)
end
function util.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID(page,id)
    if not util.IsStandardGamepadPageNum(page) or not util.IsBindablePageUnitSlotID(id) then return end
    local offset=(page-1)*(slots-reserved)+id-1
    return C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()+offset-(id>=5 and reserved or 0)
end
bind("GamepadActionBarBindingUtil",util)

local slot={}
function slot:Initialize() self.currentState=3 end
function slot:SetPageSlotState(state)
    assert(state==1 or state==2 or state==3,"Invalid PageSlotState provided: "..state)
    if self.currentState~=state then
        self:TransitionPageSlotState(self.currentState,state)
        self.currentState=state
    end
end
function slot:TransitionPageSlotState(old,new)
    assert(old~=new,"Cannot call transition without changing state.")
end
bind("GamepadActionBarPageTrackerSlotMixin",slot)
local unit={}
function unit:GetCurrentPage() return self.PageTracker.currentPage end
function unit:GetPageableActionBarsInIndexOrder() return self.pageableActionBarsIndexOrder end
function unit:GetControllerActionButtonFromSlot(id)
    local n=c.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR
    local b=self:GetPageableActionBarsInIndexOrder()[math.floor((id-1)/n)+1]
    if b then
        local side=(id-1)%n<size() and "Left" or "Right"
        return b[side]["ActionButton"..((id-1)%size()+1)]
    end
end
function unit:SetGamepadActionBarSlotIDs()
    local n=c.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR
    for i,b in ipairs(self.pageableActionBarsIndexOrder) do
        for j=1,n do
            local button=b:GetActionButtonByIndex(j)
            button:SetGamepadPageUnitSlotID((i-1)*n+j)
            button:UpdatePageableGamepadButtonAction(1)
        end
    end
end
function unit:RefreshPageTracker()
    for _,s in pairs(self.PageTracker.slots) do
        local state=3
        if s.num==self.PageTracker.currentPage then state=1
        elseif util.IsValidGamepadPageNumber(s.num) then
            for _,b in ipairs(self.pageableActionBarsIndexOrder) do
                if not b:IsBarEmptyOnPage(s.num) then state=2; break end
            end
        end
        s:SetPageSlotState(state)
    end
end
function unit:AddPageChangeCallback(fn) table.insert(self.PageTracker.pageChangeCallbacks,fn) end
function unit:OnPageChange(old)
    if self:GetCurrentPage()<=standard then
        for _,b in pairs(self.actionBars) do b:UpdateDisplayedActionsToPageUnitCurrentPage() end
    end
    for _,b in ipairs(self.overrideBars) do b:PageChangeHandler(old) end
    self:RefreshActionBarVisibilities()
    self:ActionBarModKeyDownStateCheck()
    for _,callback in ipairs(self.PageTracker.pageChangeCallbacks) do callback() end
end
function unit:SetCurrentPage(page)
    local tracker=self.PageTracker
    if not util.IsValidGamepadPageNumber(page) or tracker.currentPage==page then return end
    if page==special and not self:IsSpecialPageAvailableForSelection() then
        local step=self.changingPageClickedDirButton=="RightButton" and -1 or 1
        self.changingPageClickedDirButton=self.changingPageClickedDirButton or "LeftButton"
        self:SetCurrentPage((page-1+step)%pages+1)
        self.changingPageClickedDirButton=nil
        return
    end
    local old=tracker.currentPage
    tracker.currentPage=page
    self:OnPageChange(old)
    for _,b in pairs(self.actionBars) do b:UpdateActionButtonsStateAndFlash() end
    self:RefreshPageTracker()
end
function unit:IsPossessBarActiveBarForPageUnit() return self.actionBars.possessBar==self:GetActiveBar() end
function unit:IsPossessBarActiveAndOnSpecialPage()
    local b=self.actionBars.possessBar
    local id=tonumber(b:GetOverrideCVarValue())
    return b:IsOverrideBarActive() and id==Enum.GamepadPossessBarOverride.SpecialPageTopBar
end
function unit:IsSpecialPageAvailableForSelection() return self:IsPossessBarActiveAndOnSpecialPage() end
function unit:HandleSpecialPageActiveStateChange()
    if self:GetCurrentPage()==special and not self:IsSpecialPageAvailableForSelection() then self:SetCurrentPage(1) end
end
function unit:RefreshPageTrackerSpecialPageSlotVisibility()
    if self.PageTracker.specialSlot then
        self.PageTracker.specialSlot:SetShown(self:IsSpecialPageAvailableForSelection())
        self:ReevaluatePageTrackerWidth()
    end
end
function unit:ReevaluatePageTrackerWidth()
    local width=10
    for i=1,pages do
        local s=self.PageTracker.slots[i]
        if s:IsShown() then width=width+s:GetWidth() end
    end
    self.PageTracker:SetWidth(width)
end
function unit:ShowActionBarPageTracker(show)
    self.PageTracker:SetShown(show)
    self:RefreshPageTrackerSpecialPageSlotVisibility()
end
function unit:SetPageTrackerPagingPromptVisibility(show) self.PageTracker.SwitchPagePrompt:SetShown(show) end
function unit:ShouldUseCompactLayout() return self:GetParent().useCompactLayout end
function unit:RefreshActionBarVisibilities()
    local compact=self:ShouldUseCompactLayout()
    for _,b in pairs(self.actionBars) do
        if compact then b:SetShown(b==self.activeBar) else b:RefreshActionBarVisibility() end
    end
end
local activeEvent="ACTIVE_ACTION_BAR_UPDATED_EVENT"
function unit:RegisterActiveActionBarUpdatedCallback(fn,owner) self:RegisterCallback(activeEvent,fn,owner) end
function unit:GetActiveBar() return self.activeBar end
function unit:SetActiveActionBar(active)
    self.activeBar=active
    for _,b in pairs(self.actionBars) do
        if b==active then b:ShowHighlight() else b:HideHighlight() end
    end
    self:RefreshActionBarVisibilities()
    self:TriggerEvent(activeEvent)
end
local function overriding(self,b)
    for _,other in ipairs(self.overrideBars) do
        if other:IsBarActivelyOverridingActionBar(b) then return other end
    end
end
function unit:IsAnyOverrideBarOverridingActionBar(b) return overriding(self,b)~=nil end
function unit:ActionBarModKeyDownStateCheck()
    local left,right=GamepadMode.IsLeftModifierDown(),GamepadMode.IsRightModifierDown()
    local bars=self.actionBars
    local selected
    local function choose(b) selected=overriding(self,b) or b end
    if right then choose(bars.rightBar) end
    if left then choose(bars.leftBar) end
    if left and right then choose(bars.bottomBar) end
    if not selected then
        if self:GetCurrentPage()==special then choose(bars.possessBar) else choose(bars.topBar) end
    end
    if selected then self:SetActiveActionBar(selected,left,right) end
end
function unit:OnSelectedActionBarModifierStateChange() self:ActionBarModKeyDownStateCheck() end
function unit:OnEvent(event)
    if event=="ACTIONBAR_SLOT_CHANGED" then
        self:RefreshActionBarVisibilities()
        self:ActionBarModKeyDownStateCheck()
    end
end
function unit:OnFlyoutOpened(button)
    if self.activeFlyoutButton then self:OnFlyoutClosed() end
    self.activeFlyoutButton=button
    button.popup:SetIgnoreParentAlpha(true)
    self:SetAlpha(0.35)
end
function unit:OnFlyoutClosed()
    if self.activeFlyoutButton then
        self.activeFlyoutButton.popup:SetIgnoreParentAlpha(false)
        self.activeFlyoutButton=nil
    end
    self:SetAlpha(1)
end
bind("GamepadActionBarPageUnitMixin",unit)
