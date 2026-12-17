local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_bagcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
-- Blizzard_UIPanels_Game/Classic/ContainerFrame_Shared, Vanilla and Mainline/ContainerFrame.
local api={}
function api.ContainerFrame_AnchorTutorialToItemButton(tip,item)
    tip.owner=item:GetParent()
    tip:ClearAllPoints()
    tip:SetPoint("RIGHT",item,"LEFT",-27,0)
    tip:Show()
end
local function lock(item,id,slot)
    local info=C_Container.GetContainerItemInfo(id,slot)
    SetItemButtonDesaturated(item,info and info.isLocked)
end
if era then
    function api.ContainerFrame_OnLoad(f)
        f:RegisterEvent("BAG_OPEN")
        f:RegisterEvent("BAG_CLOSED")
        f:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
        ContainerFrame1.bagsShown,ContainerFrame1.bags,ContainerFrame1.forceExtended=0,{},false
    end
    local function itemAt(f,i) return _G[f:GetName().."Item"..i] end
    function api.ContainerFrame_UpdateLockedItem(f,slot)
        local item=itemAt(f,f.size+1-slot)
        lock(item,f:GetID(),item:GetID())
    end
    function api.ContainerFrame_UpdateLocked(f)
        for i=1,f.size do
            local item=itemAt(f,i)
            lock(item,f:GetID(),item:GetID())
        end
    end
    function api.ContainerFrame_UpdateSearchResults(f)
        for i=1,f.size do
            local item=itemAt(f,i) or f["Item"..i]
            local info=C_Container.GetContainerItemInfo(f:GetID(),item:GetID())
            if info and info.isFiltered then item.searchOverlay:Show() else item.searchOverlay:Hide() end
        end
    end
    function api.ContainerFrame_UpdateCooldowns(f)
        for i=1,f.size do
            local item=itemAt(f,i)
            if C_Container.GetContainerItemInfo(f:GetID(),item:GetID()) then ContainerFrame_UpdateCooldown(f:GetID(),item)
            else _G[f:GetName().."Item"..i.."Cooldown"]:Hide() end
        end
    end
    local function visit(fn)
        for i=1,NUM_CONTAINER_FRAMES do
            local f=_G["ContainerFrame"..i]
            if f:IsShown() then
                for s=1,f.size do
                    local item=itemAt(f,s)
                    fn(item,f:GetID(),item:GetID())
                end
            end
        end
    end
    function api.ContainerFrame_EngravingTargetingModeChanged(_,enabled)
        visit(function(item,id,slot)
            SetItemButtonDesaturated(item,enabled and not (id>=0 and C_Engraving.IsInventorySlotEngravableByCurrentRuneCast(id,slot)) or false)
        end)
    end
    function api.ContainerFrame_RefreshRuneIcons(_,enabled)
        if GetCVar("alwaysShowRuneIcons")=="1" then
            enabled=true
            C_Engraving.RefreshRunesList()
        end
        visit(function(item,id,slot)
            local texture
            if C_Engraving.IsEngravingEnabled() and enabled and id>=0 and C_Engraving.IsInventorySlotEngravable(id,slot) then
                local rune=C_Engraving.GetRuneForInventorySlot(id,slot)
                texture=rune and rune.iconTexture or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
            end
            SetItemButtonSubTexture(item,texture)
        end)
    end
    function api.ContainerFrame_OnEvent(f,event,id,slot)
        if event=="BAG_OPEN" and f:GetID()==id then f:Show()
        elseif event=="BAG_CLOSED" and f:GetID()==id then f:Hide()
        elseif event=="BAG_UPDATE" and f:GetID()==id then
            ContainerFrame_Update(f)
            ContainerFrame_RefreshRuneIcons(f,C_Engraving.GetEngravingModeEnabled())
        elseif event=="ITEM_LOCK_CHANGED" and id and slot and f:GetID()==id then ContainerFrame_UpdateLockedItem(f,slot)
        elseif event=="BAG_UPDATE_COOLDOWN" then ContainerFrame_UpdateCooldowns(f)
        elseif event=="BAG_NEW_ITEMS_UPDATED" then ContainerFrame_Update(f)
        elseif event=="QUEST_ACCEPTED" or event=="UNIT_QUEST_LOG_CHANGED" and id=="player" then
            if f:IsShown() then ContainerFrame_Update(f) end
        elseif event=="DISPLAY_SIZE_CHANGED" then UpdateContainerFrameAnchors()
        elseif event=="INVENTORY_SEARCH_UPDATE" then ContainerFrame_UpdateSearchResults(f)
        elseif event=="BAG_SLOT_FLAGS_UPDATED" and f:GetID()==id or event=="BANK_BAG_SLOT_FLAGS_UPDATED" and f:GetID()==id+NUM_BAG_SLOTS then
            f.localFlag=nil
            if f:IsShown() then ContainerFrame_Update(f) end
        elseif event=="CURRENCY_DISPLAY_UPDATE" then TokenFrame_Update(); BackpackTokenFrame_Update()
        elseif event=="ENGRAVING_MODE_CHANGED" then ContainerFrame_RefreshRuneIcons(f,id)
        elseif event=="ENGRAVING_TARGETING_MODE_CHANGED" then ContainerFrame_EngravingTargetingModeChanged(f,id)
        elseif event=="RUNE_UPDATED" then ContainerFrame_RefreshRuneIcons(f,C_Engraving.GetEngravingModeEnabled()) end
    end
    bind(nil,api)
    return
end
function api.ContainerFrame_UpdateLocked(f)
    for _,item in f:EnumerateValidItems() do lock(item,item:GetBagID(),item:GetID()) end
end
function api.ContainerFrame_UpdateLockedItem(id,slot)
    local item=ContainerFrameUtil_GetItemButtonAndContainer(id,slot)
    lock(item,id,slot)
    if item and item:IsMouseMotionFocus() then item:OnEnter() end
end
function api.ContainerFrame_OnEvent(f,event,id,slot)
    if event=="BAG_OPEN" and f:GetID()==id then OpenBag(id)
    elseif event=="BAG_CLOSED" then ContainerFrameSettingsManager:OnBagClosed(id,f)
    elseif event=="BAG_UPDATE" and f:MatchesBagID(id) then BagUpdaterFrame:MarkBagUpdateDirty(f)
    elseif event=="BAG_CONTAINER_UPDATE" then ContainerFrameSettingsManager:OnBagContainerUpdate(f)
    elseif event=="ITEM_LOCK_CHANGED" and id and slot and f:MatchesBagID(id) then ContainerFrame_UpdateLockedItem(id,slot)
    elseif event=="BAG_UPDATE_COOLDOWN" then f:UpdateCooldowns()
    elseif event=="BAG_NEW_ITEMS_UPDATED" then f:Update()
    elseif event=="QUEST_ACCEPTED" or event=="UNIT_QUEST_LOG_CHANGED" and id=="player" then f:UpdateIfShown()
    elseif event=="DISPLAY_SIZE_CHANGED" then UpdateContainerFrameAnchors()
    elseif event=="INVENTORY_SEARCH_UPDATE" then f:UpdateSearchResults()
    elseif event=="BAG_SLOT_FLAGS_UPDATED" and f:MatchesBagID(id) then
        ContainerFrameSettingsManager:ClearFilterFlag(id)
        f:UpdateFilterIcon()
    elseif event=="CURRENT_SPELL_CAST_CHANGED" then
        if SpellCanTargetItem() then
            f.wasBagOpenBeforeItemTargeting=IsBagOpen(Enum.BagIndex.Backpack)
            OpenAllBags(f)
        else
            if not f.wasBagOpenBeforeItemTargeting then CloseAllBags(f) end
            f.wasBagOpenBeforeItemTargeting=nil
        end
    end
end
function api.ContainerFrame_OnCloseButtonClicked(b) b:GetParent():OnCloseClicked() end
function api.ContainerFrame_UpdatePortraitPosition(f)
    local p=f.PortraitContainer
    p.CircleMask:ClearAllPoints()
    for _,point in ipairs({"TOPLEFT","BOTTOMRIGHT"}) do p.CircleMask:SetPoint(point,p.portrait,point,0,0) end
end
function api.ContainerFrame_GetApproximateWidth()
    if ContainerFrameSettingsManager:IsUsingCombinedBags() then return ContainerFrameCombinedBags:CalculateWidth() end
    return ContainerFrame1:CalculateWidth()
end
function api.ContainerFrame_GenerateFrame(f,size,id)
    ContainerFrameSettingsManager:CheckBagSetup()
    ContainerFrameSettingsManager:MarkBagsShownDirty()
    f:SetBagID(id)
    f:SetBagSize(size)
    f:UpdateItemSlots()
    f:Show()
    f:Raise()
    f:UpdateName()
    f:UpdateBackground()
    f:UpdateMiscellaneousFrames()
    f:UpdateFrameSize()
    f:UpdateItemLayout()
    f:Update()
    UpdateContainerFrameAnchors()
    f:CheckUpdateDynamicContents()
end

local bag,token,pack={},{},{}
function pack:UpdateAddSlots()
    if not self.AddSlotsButton then self.AddSlotsButton=CreateFrame("BUTTON",nil,self,"AddExtendedSlotsButtonTemplate") end
    self.AddSlotsButton:SetShown(not IsAccountSecured())
end
function pack:LayoutAddSlots()
    local b=self.AddSlotsButton
    if not b or not b:IsShown() then return end
    local combined=ContainerFrameSettingsManager:IsUsingCombinedBags()
    local last
    for _,item in self:EnumerateValidItems() do
        if item:IsExtended() then
            last=item
            if combined then break end
        end
    end
    if last then b:ClearAllPoints(); b:SetPoint("LEFT",last,"LEFT",-14,-2) end
end
function token:SetTokenTracker(f)
    f:SetParent(self)
    f:SetIsCombinedInventory(self:IsCombinedBagContainer())
end
function token:UpdateTokenTracker()
    local f=ContainerFrameSettingsManager:GetTokenTracker(self)
    if f then f:SetShown(f:ShouldShow() and self:IsShown()) end
    self:UpdateCurrencyFrames()
end
function token:CalculateExtraHeight()
    local f=ContainerFrameSettingsManager:GetTokenTrackerIfShown(self)
    return f and f:GetHeight() or 0
end
function token:UpdateCurrencyFrames()
    local function bottom(f)
        f:ClearAllPoints()
        f:SetPoint("BOTTOMLEFT",self,"BOTTOMLEFT",8,8)
        f:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",-8,8)
    end
    local f=ContainerFrameSettingsManager:GetTokenTrackerIfShown(self)
    local m=self.MoneyFrame
    if f then
        bottom(f)
        m:ClearAllPoints()
        m:SetPoint("BOTTOMRIGHT",f,"TOPRIGHT",0,3)
        m:SetPoint("BOTTOMLEFT",f,"TOPLEFT",0,3)
    else bottom(m) end
    m:Show()
end
function token:OnTokenWatchChanged()
    self:UpdateTokenTracker()
    self:UpdateFrameSize()
    UpdateContainerFrameAnchors()
end
function bag:IsCombinedBagContainer() return true end
function bag:IsBagOpen(id)
    if self:IsShown() and id<=NUM_BAG_FRAMES then return id end
    return nil
end
function bag:SetBagSize()
    local total,shown=0,0
    local function add(id,n)
        total=total+n
        local b=GamepadBagBar and GamepadBagBar:GetBagButton(id)
        if b and b.isCollapsed~=true then shown=shown+n end
    end
    for id=0,ENDING_BAG_INDEX do add(id,ContainerFrame_GetContainerNumSlots(id)) end
    if InputUtil.IsGamepadUIEnabled() and GetCVarBool("showKeyring") then add(KEYRING_CONTAINER,GetKeyRingSize()) end
    self.size,self.shownSlots=total,shown
end
function bag:SetBagID(id) self:SetID(id) end
function bag:MatchesBagID(id) return id>=Enum.BagIndex.Backpack and id<=ENDING_BAG_INDEX end
function bag:CanUseForBagID(id) return self:MatchesBagID(id) end
function bag:GetContainedBagIDs(ids)
    for id=0,NUM_TOTAL_BAG_FRAMES do table.insert(ids,id) end
    if C_ActionBar.ShouldShowKeyring() then table.insert(ids,KEYRING_CONTAINER) end
end
function bag:UpdateMiscellaneousFrames()
    self:SetPortraitToAsset("Interface/Icons/Inv_misc_bag_08")
    self:UpdateAddSlots()
    self:UpdateCurrencyFrames()
end
function bag:CalculateWidth()
    local n=self:GetColumns()
    local info=C_XMLUtil.GetTemplateInfo(self.itemButtonPool:GetTemplate())
    return n*info.width+(n-1)*5+self:GetPaddingWidth()
end
function bag:GetPaddingWidth() return 15 end
function bag:GetPaddingHeight() return InputUtil.IsGamepadUIEnabled() and 63 or 75 end
function bag:CalculateExtraHeight() return ContainerFrameTokenWatcherMixin.CalculateExtraHeight(self)+self.MoneyFrame:GetHeight()+12 end
function bag:HideItems()
    if self.Items then for _,item in ipairs(self.Items) do item:Hide() end end
end
function bag:UpdateName() self:SetTitle(COMBINED_BAG_TITLE) end
function bag:Close() CloseAllBags() end
function bag:GetAnchorLayout() return ContainerFrameMixin.GetAnchorLayout(self) end
function bag:GetInitialItemAnchor() return AnchorUtil.CreateAnchor("BOTTOMRIGHT",self.MoneyFrame,"TOPRIGHT",0,4) end
local function layout(f)
    f:UpdateFrameSize()
    f:UpdateItemLayout()
    UpdateContainerFrameAnchors()
end
function bag:OnTokenWatchChanged()
    self:UpdateTokenTracker()
    layout(self)
end
function bag:SetSearchBoxPoint(box)
    box:SetPoint("TOPLEFT",self,"TOPLEFT",62,-37)
    if InputUtil.IsGamepadUIEnabled() then box:SetPoint("TOPRIGHT",self,"TOPRIGHT",-12,-37)
    else box:SetWidth(330) end
end
function bag:SetItemsMatchingBagHighlighted(id,on)
    local b=GamepadBagBar and GamepadBagBar:GetBagButton(id)
    if b and b.isCollapsed==true then return end
    for _,item in self:EnumerateValidItems() do item.BagIndicator:SetShown(on and item:GetBagID()==id) end
end
function bag:ClearBagHighlights()
    for _,item in self:EnumerateValidItems() do item.BagIndicator:SetShown(false) end
end
function bag:OnBagSlotEnter(slot)
    if slot:GetIsBarExpanded() then self:SetItemsMatchingBagHighlighted(slot:GetBagID(),true) end
end
function bag:OnBagSlotLeave(slot) self:SetItemsMatchingBagHighlighted(slot:GetBagID(),false) end
function bag:Update()
    ContainerFrameExtendedSlotPack.Update(self)
    if InputUtil.IsGamepadUIEnabled() then
        self.CountContainer.Count:SetText(("(%s)"):format(C_Container.CalculateTotalNumberOfFreeBagSlots()))
        self.gamepadFooter:Refresh()
    end
end
function bag:Gamepad_OnItemClicked() self.gamepadFooter:Refresh() end
function bag:InitializeGamepad()
    self.CloseButton:Hide()
    EventRegistry:RegisterCallback("ContainerFrameItemButton.OnItemClicked",self.Gamepad_OnItemClicked,self)
    self.CountContainer.Count:Show()
    ContainerFrameUtil_MarkContainerEnumeratorDirty()
    if self:IsVisible() then layout(self) end
    self:RegisterEvent("CURRENT_SPELL_CAST_CHANGED")
end
function bag:UninitializeGamepad()
    self.CloseButton:Show()
    EventRegistry:UnregisterCallback("ContainerFrameItemButton.OnItemClicked",self)
    self.CountContainer.Count:Hide()
    if self:IsVisible() then layout(self) end
    self:UnregisterEvent("CURRENT_SPELL_CAST_CHANGED")
end
local function focus(f,find,value)
    local target
    for _,item in f:EnumerateValidItems() do
        if find(item:GetBagID(),item:GetID())==value then target=item; break end
    end
    SmartNavigation:SetTargetButtonForFrame(f,target)
end
function bag:SetFocusByItemID(id) focus(self,C_Container.GetContainerItemID,id) end
function bag:SetFocusByItemLink(link)
    focus(self,function(id,slot)
        local info=C_Container.GetContainerItemInfo(id,slot)
        return info and info.hyperlink
    end,link)
end
function bag:FocusGamepad()
    self.gamepadFooter:ShowAndActivateBindings()
    GamepadMode.ActivateBindingGroup(self.navigateCombinedBagsFrame)
end
function bag:UnfocusGamepad()
    self.gamepadFooter:HideAndDeactivateBindings()
    GamepadMode.DeactivateBindingGroup(self.navigateCombinedBagsFrame)
end
function bag:RegisterForTransitions()
    InputUtil.RegisterForInterfaceTransitions(self,nil)
    InputUtil.RegisterGamepadInit(self,GenerateFlatClosure(self.InitializeGamepad,self))
    InputUtil.RegisterGamepadUninit(self,GenerateFlatClosure(self.UninitializeGamepad,self))
    InputUtil.RegisterGamepadSetup(self,GenerateFlatClosure(self.SetupGamepad,self))
end
local events={"BAG_UPDATE","UNIT_INVENTORY_CHANGED","PLAYER_SPECIALIZATION_CHANGED","ITEM_LOCK_CHANGED",
    "BAG_UPDATE_COOLDOWN","DISPLAY_SIZE_CHANGED","INVENTORY_SEARCH_UPDATE","BAG_NEW_ITEMS_UPDATED","BAG_SLOT_FLAGS_UPDATED"}
function api.UpdateNewItemList(f)
    for _,item in f:EnumerateValidItems() do C_NewItems.RemoveNewItem(item:GetBagID(),item:GetID()) end
end
function api.ContainerFrame_OnShow(f)
    EventRegistry:TriggerEvent("ContainerFrame.OpenBag",f)
    PlaySound(f:GetID()==KEYRING_CONTAINER and SOUNDKIT.KEY_RING_OPEN or SOUNDKIT.IG_BACKPACK_OPEN)
    for _,event in ipairs(events) do f:RegisterEvent(event) end
    ContainerFrameSettingsManager:MarkBagsShownDirty()
    HelpTip:Hide(MainMenuBarBackpackButton,AZERITE_TUTORIAL_ITEM_IN_BAG)
    ContainerFrame_UpdatePortraitPosition(f)
end
function api.ContainerFrame_OnHide(f)
    EventRegistry:TriggerEvent("ContainerFrame.CloseBag",f)
    PlaySound(f:GetID()==KEYRING_CONTAINER and SOUNDKIT.KEY_RING_CLOSE or SOUNDKIT.IG_BACKPACK_CLOSE)
    for _,event in ipairs(events) do f:UnregisterEvent(event) end
    f:CancelRefresh()
    UpdateNewItemList(f)
    ContainerFrameSettingsManager:MarkBagsShownDirty()
    UpdateContainerFrameAnchors()
    f:CloseTutorial()
end
function token:OnShow()
    EventRegistry:TriggerEvent("ContainerFrame.OnShowTokenWatcher",self)
    self:UpdateTokenTracker()
    ContainerFrame_OnShow(self)
    EventRegistry:RegisterCallback("TokenFrame.OnTokenWatchChanged",self.OnTokenWatchChanged,self)
end
function token:OnHide()
    ContainerFrame_OnHide(self)
    EventRegistry:UnregisterCallback("TokenFrame.OnTokenWatchChanged",self)
end
function bag:OnShow()
    layout(self)
    ContainerFrameTokenWatcherMixin.OnShow(self)
    EventRegistry:RegisterCallback("BagSlot.OnEnter",self.OnBagSlotEnter,self)
    EventRegistry:RegisterCallback("BagSlot.OnLeave",self.OnBagSlotLeave,self)
    if InputUtil.IsGamepadUIEnabled() then
        RunNextFrame(function() if self:IsShown() then SmartNavigation:RefreshButtonGroups(self) end end)
    end
end
function bag:OnHide()
    ContainerFrameTokenWatcherMixin.OnHide(self)
    EventRegistry:UnregisterCallback("BagSlot.OnEnter",self)
    EventRegistry:UnregisterCallback("BagSlot.OnLeave",self)
    self:ClearBagHighlights()
    if GameTooltip:GetOwner()==self then GameTooltip:Hide() end
    if InputUtil.IsGamepadUIEnabled() and CharacterFrame:IsShown() then ToggleCharacter("PaperDollFrame") end
end
bind(nil,api)
bind("ContainerFrameExtendedSlotPack",pack)
bind("ContainerFrameTokenWatcherMixin",token)
bind("ContainerFrameCombinedBagsMixin",pack)
bind("ContainerFrameCombinedBagsMixin",bag)
bind("ContainerFrameCombinedBagsMixin",token)
