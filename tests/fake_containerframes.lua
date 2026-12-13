-- Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua. Keep the named frames'
-- lazy item allocation in fake_blizzard separate from the template mixins.
local st,installed,era=...
if era then return end
local function bind(name,methods)
    local target=_G[name]
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path]
            or path=="ContainerFrameMixin.GetBagID" and st.installedFrom[path]=="fake_defaults.lua" then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_containerframes.lua"
            installed[#installed+1]=path
        end
    end
end

local base={}
function base:GetBagSize()
    if self.size==nil then self:SetBagSize(ContainerFrame_GetContainerNumSlots(self:GetID())) end
    return self.size or 0
end
function base:SetBagSize(size) self.size=size end
function base:IsBackpack() return false end
function base:IsCombinedBagContainer() return false end
function base:IsExtended() return self:IsBackpack() and self:GetBagSize()>16 or false end
function base:EnumerateItems() return ipairs(self.Items) end
local function nextSlot(frame,i)
    i=i+1
    if i<=frame:GetBagSize() then return i,frame.Items[i] end
end
function base:EnumerateValidItems() return nextSlot,self,0 end
function base:UpdateSearchResults()
    for _,button in self:EnumerateValidItems() do
        local info=C_Container.GetContainerItemInfo(button:GetBagID(),button:GetID())
        button:SetMatchesSearch(not (info and info.isFiltered))
    end
end
bind("BaseContainerFrameMixin",base)

local bag={}
function bag:OnCloseClicked() CloseBag(self:GetBagID()) end
function bag:UpdateMoneyFrame()
    if self:IsCombinedBagContainer() then self.MoneyFrame:SetHeight(16); return end
    local info=C_XMLUtil.GetTemplateInfo("SmallMoneyFrameTemplate")
    self.MoneyFrame:SetHeight(info and info.height or 13)
end
function bag:SetBagID(id)
    self:SetID(id)
    self.PortraitButton:SetID(id)
end
function bag:GetBagID() return self:GetID() end
function bag:GetContainedBagIDs(ids) table.insert(ids,self:GetBagID()) end
function bag:MatchesBagID(id) return self:GetBagID()==id end
function bag:CanUseForBagID(id)
    if ContainerFrame_IsReagentBag(id) then return self.canUseForReagentBag end
    return true
end
function bag:GetFirstButtonOffsetY() return 9 end
function bag:GetColumns() return self:IsCombinedBagContainer() and 10 or 4 end
function bag:GetExtraRows()
    return self:IsExtended() and math.ceil((self:GetBagSize()-16)/self:GetColumns()) or 0
end
function bag:GetRows()
    local slots=self:GetBagSize()
    if InputUtil.IsGamepadUIEnabled() then slots=self.shownSlots+NUM_CONTAINER_FRAMES end
    return math.ceil(slots/self:GetColumns())
end
function bag:IsPlusTwoBag() return not self:IsCombinedBagContainer() and self:GetBagSize()%self:GetColumns()==2 end
function bag:UpdateName() self:SetTitle(C_Container.GetBagName(self:GetBagID())) end
function bag:GetBackgroundColor() return PANEL_BACKGROUND_COLOR end
function bag:UpdateBackground() self:SetBackgroundColor(self:GetBackgroundColor()) end
function bag:UpdateMiscellaneousFrames()
    if self:IsBackpack() then self:SetPortraitToAsset("Interface/Icons/Inv_misc_bag_08")
    elseif self:MatchesBagID(Enum.BagIndex.Keyring) then self:SetPortraitToAsset("Interface/Icons/ui-hud-actionbar-keyring")
    else self:SetPortraitToBag(self:GetBagID()) end
end
function bag:CheckUpdateDynamicContents()
    local tracker=ContainerFrameSettingsManager:GetTokenTracker(self)
    if tracker then tracker:CleanDirty() end
end
function bag:CalculateWidth() return 178 end
function bag:CalculateHeight()
    local rows=self:GetRows()
    local info=C_XMLUtil.GetTemplateInfo(self.itemButtonPool:GetTemplate())
    return rows*info.height+(rows-1)*5+self:GetPaddingHeight()+self:CalculateExtraHeight()
end
function bag:CalculateExtraHeight() return 0 end
function bag:GetPaddingHeight() return self:GetFirstButtonOffsetY()+48 end
function bag:GetPaddingWidth() return 0 end
function bag:UpdateFrameSize()
    local width,height=self:CalculateWidth(),self:CalculateHeight()
    self:SetSize(width,height)
    NineSliceUtil.UpdateCornerCropping(self,height)
end
function bag:GetAnchorLayout()
    return AnchorUtil.CreateGridLayout(GridLayoutMixin.Direction.BottomRightToTopLeft,self:GetColumns(),5,5)
end
function bag:GetInitialItemAnchor()
    return AnchorUtil.CreateAnchor("BOTTOMRIGHT",self,"BOTTOMRIGHT",-7,self:GetFirstButtonOffsetY())
end
function bag:AcquireNewItemButton()
    local button=self.itemButtonPool:Acquire()
    table.insert(self.Items,button)
    return button
end
function bag:ClearItems()
    self.itemButtonPool:ReleaseAll()
    self.Items={}
end
function bag:UpdateItemSlots()
    self:ClearItems()
    if self:IsCombinedBagContainer() then
        for id=ENDING_BAG_INDEX,STARTING_BAG_INDEX,-1 do
            for slot=ContainerFrame_GetContainerNumSlots(id),1,-1 do
                self:AcquireNewItemButton():Initialize(self,id,slot)
            end
        end
    else
        local size,id=self:GetBagSize(),self:GetBagID()
        for i=1,ContainerFrame_GetContainerNumSlots(id) do
            self:AcquireNewItemButton():Initialize(self,id,size-i+1)
        end
    end
end
local function sortID(item)
    local id=item:GetBagID()
    if id==KEYRING_CONTAINER and InputUtil.IsGamepadUIEnabled() then return NUM_TOTAL_BAG_FRAMES+1 end
    return id
end
local function descending(a,b)
    local id,other=sortID(a),sortID(b)
    if id~=other then return id>other end
    if a.isBag~=b.isBag then return b.isBag~=nil end
    return a:GetID()>b:GetID()
end
local function extendedLast(a,b)
    local extended=a:IsExtended()
    if extended~=b:IsExtended() then return not extended end
    return descending(a,b)
end
function bag:UpdateItemLayout()
    local items={}
    for _,item in self:EnumerateValidItems() do
        local button=GamepadBagBar and GamepadBagBar:GetBagButton(item.bagID)
        if not button or button.isCollapsed~=true then table.insert(items,item) end
    end
    if self:IsCombinedBagContainer() and InputUtil.IsGamepadUIEnabled() then
        for id=ENDING_BAG_INDEX,STARTING_BAG_INDEX,-1 do
            local button=GamepadBagBar and GamepadBagBar:GetBagButton(id)
            if button then table.insert(items,button) end
        end
    end
    if ContainerFrameSettingsManager:IsUsingCombinedBags() then
        table.sort(items,IsAccountSecured() and descending or extendedLast)
    end
    AnchorUtil.GridLayout(items,self:GetInitialItemAnchor(),self:GetAnchorLayout())
    self:LayoutAddSlots()
end
function bag:UpdateFilterIcon()
    self.FilterIcon:Hide()
    local mask=ContainerFrameSettingsManager:GetFilterFlags(self:GetBagID())
    if not mask then return end
    local count=0
    for _,flag in ContainerFrameUtil_EnumerateBagGearFilters() do
        if FlagsUtil.IsSet(mask,flag) then count=count+1 end
    end
    local icon=count>1 and "bags-icon-multiple" or count==1 and BAG_FILTER_ICONS[mask]
    if icon then
        self.FilterIcon.Icon:SetAtlas(icon)
        self.FilterIcon:Show()
    end
end
function bag:SetSearchBoxPoint(box)
    box:SetPoint("TOPLEFT",self,"TOPLEFT",42,-37)
    box:SetWidth(96)
end
function bag:UpdateSearchBox()
    local box,sort=BagItemSearchBox,BagItemAutoSortButton
    if self:IsBackpack() or self:IsCombinedBagContainer() then
        box:SetParent(self)
        box:ClearAllPoints()
        self:SetSearchBoxPoint(box)
        box.anchorBag=self
        box:Show()
        if InputUtil.IsGamepadUIEnabled() then
            sort:ClearAllPoints()
            sort:Hide()
            SmartNavigation:RefreshButtonGroups(self)
        else
            sort:SetParent(self)
            sort:SetPoint("TOPRIGHT",self,"TOPRIGHT",-9,-34)
            sort:Show()
        end
    elseif box.anchorBag==self then
        box:ClearAllPoints()
        box:Hide()
        box.anchorBag=nil
        sort:ClearAllPoints()
        sort:Hide()
    end
end
function bag:CloseTutorial()
    if self.helpTipSystem then
        HelpTip:HideAllSystem(self.helpTipSystem)
        self.helpTipSystem=nil
    end
end
function bag:CancelRefresh()
    if self.refresh then self.refresh:Cancel(); self.refresh=nil end
end
function bag:AddItemsForRefresh()
    self:CancelRefresh()
    local refresh=ContinuableContainer:Create()
    self.refresh=refresh
    for _,button in self:EnumerateValidItems() do
        local item=Item:CreateFromBagAndSlot(button:GetBagID(),button:GetID())
        if not item:IsItemEmpty() then refresh:AddContinuable(item) end
    end
    refresh:ContinueOnLoad(function()
        self.refresh=nil
        self:UpdateItems()
    end)
end
function bag:Update()
    self:UpdateFilterIcon()
    self:UpdateSearchBox()
    self:CloseTutorial()
    self:AddItemsForRefresh()
    self:UpdateItemContextMatching()
end
function bag:UpdateItems()
    local owner=GameTooltip:GetOwner()
    local check=ContainerFrame_ShouldDoTutorialChecks()
    for _,button in self:EnumerateValidItems() do
        local id,slot=button:GetBagID(),button:GetID()
        local info=C_Container.GetContainerItemInfo(id,slot) or {}
        local quest=C_Container.GetContainerItemQuestInfo(id,slot) or {}
        ClearItemButtonOverlay(button)
        button:SetHasItem(info.iconFileID)
        button:SetItemButtonTexture(info.iconFileID)
        button:SyncAppearanceWithHasItem()
        SetItemButtonQuality(button,info.quality,info.hyperlink,false,info.isBound)
        SetItemButtonCount(button,info.stackCount)
        SetItemButtonDesaturated(button,info.isLocked)
        button:UpdateExtended()
        button:UpdateQuestItem(quest.isQuestItem,quest.questID,quest.isActive)
        button:UpdateNewItem(info.quality)
        button:UpdateJunkItem(info.quality,info.hasNoValue)
        button:UpdateItemContextMatching()
        button:UpdateCooldown(info.iconFileID)
        button:SetReadable(info.isReadable)
        button:CheckUpdateTooltip(owner)
        button:SetMatchesSearch(not info.isFiltered)
        if button:CheckForTutorials(not info.isFiltered and check,info.itemID) then check=false end
    end
end
function bag:UpdateIfShown() if self:IsShown() then self:Update() end end
function bag:UpdateCooldowns()
    for _,button in self:EnumerateValidItems() do
        button:UpdateCooldown(C_Container.HasContainerItem(button:GetBagID(),button:GetID()))
        button:SyncAppearanceWithHasItem()
    end
end
function bag:UpdateItemContextMatching()
    EventRegistry:TriggerEvent("ItemButton.UpdateItemContextMatching",self:GetBagID())
end
bind("ContainerFrameMixin",bag)
