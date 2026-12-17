-- Blizzard_MainMenuBarBagButtons/Shared/MainMenuBarBagManager.lua
local st,installed,era=...
local function bind(name,methods,live)
    local target=_G[name]
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path]
            or live and live[key] and st.installedFrom[path]=="blizzard-ui" then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_bagmanager.lua"
            installed[#installed+1]=path
        end
    end
end
local manager={}
function manager:Init()
    self.allBagButtons={}
    self:SetExpandBar(true)
    EventRegistry:RegisterFrameEventAndCallback("VARIABLES_LOADED",function(owner)
        owner:SetExpandBar(GetCVarBool("expandBagBar"))
        EventRegistry:UnregisterFrameEventAndCallback("VARIABLES_LOADED",owner)
    end,self)
    EventRegistry:RegisterFrameEventAndCallback("EXPAND_BAG_BAR_CHANGED",function(owner,expand)
        owner:SetExpandBar(expand)
    end,self)
    EventRegistry:RegisterFrameEventAndCallback("CURSOR_CHANGED",self.OnCursorChanged,self)
end
function manager:RegisterBagButton(button)
    for _,b in self:EnumerateBagButtons() do if b==button then return end end
    self.allBagButtons[#self.allBagButtons+1]=button
end
function manager:EnumerateBagButtons() return ipairs(self.allBagButtons) end
function manager:ToggleExpandBar() SetCVar("expandBagBar",not GetCVarBool("expandBagBar")) end
function manager:SetExpandBar(expand)
    if self.expandBar~=expand then self.expandBar=expand; self:OnExpandBarChanged() end
end
function manager:SetExpandBarAuto(expand)
    if self.expandBarAuto~=expand then self.expandBarAuto=expand; self:OnExpandBarChanged() end
end
function manager:ShouldBarExpand() return self.expandBar or self.expandBarAuto end
function manager:IsBarUserExpanded() return self.expandBar end
function manager:OnCursorChanged(isDefault,kind)
    local cursor=Enum.UICursorType
    self:SetExpandBarAuto(kind==cursor.Item or kind==cursor.Merchant or kind==cursor.GuildBank)
end
function manager:OnExpandBarChanged()
    if BagsBar and (era and not BagsBar.hideExpandToggle or not era and BagsBar:ShouldShowExpandToggle()) then
        local show=self:ShouldBarExpand()
        for _,btn in self:EnumerateBagButtons() do btn:SetBarExpanded(show) end
    end
    EventRegistry:TriggerEvent("MainMenuBarManager.OnExpandChanged",self)
end
if not era then
    bind("BagsBarMixin",{ShouldShowExpandToggle=function(self) return not self.hideExpandToggle end})
    if not rawget(BagsBar,"ShouldShowExpandToggle") then BagsBar.ShouldShowExpandToggle=BagsBarMixin.ShouldShowExpandToggle end
end
bind("BaseBagSlotButtonMixin",{SetBarExpanded=function(self,value) self:SetShown(value) end})
bind("MainMenuBarBagManager",manager)
if MainMenuBarBagManager.Init==manager.Init then MainMenuBarBagManager:Init() end

-- CallbackRegistrantTemplate's dynamic handlers follow visibility. Static handlers persist.
local registrant={}
function registrant:GetDynamicCallbackRegistrantHandlers()
    self.callbackRegistrantHandlers=self.callbackRegistrantHandlers or {}
    return self.callbackRegistrantHandlers
end
function registrant:GetStaticCallbackRegistrantHandlers()
    self.staticCallbackRegistrantHandlers=self.staticCallbackRegistrantHandlers or {}
    return self.staticCallbackRegistrantHandlers
end
function registrant:CreateEventRegistrationInfo(reg,event,method)
    return {callbackRegistry=reg,event=event,handlerMethod=method,registered=false}
end
function registrant:AddEventMethodInternal(list,...)
    local info=self:CreateEventRegistrationInfo(...)
    list[#list+1]=info
    return info
end
function registrant:RegisterFromRegistrationInfo(info)
    if info.registered then return end
    info.callbackRegistry:RegisterCallback(info.event,info.handlerMethod,self)
    info.registered=true
end
function registrant:UnregisterFromRegistrationInfo(info)
    if not info.registered then return end
    info.callbackRegistry:UnregisterCallback(info.event,self)
    info.registered=false
end
function registrant:AddDynamicEventMethod(...)
    local info=self:AddEventMethodInternal(self:GetDynamicCallbackRegistrantHandlers(),...)
    if self:IsShown() then self:RegisterFromRegistrationInfo(info) end
end
function registrant:AddStaticEventMethod(...)
    self:RegisterFromRegistrationInfo(self:AddEventMethodInternal(self:GetStaticCallbackRegistrantHandlers(),...))
end
function registrant:RemoveStaticEventMethod(reg,event)
    local list=self:GetStaticCallbackRegistrantHandlers()
    for i,info in ipairs(list) do
        if info.callbackRegistry==reg and info.event==event then
            self:UnregisterFromRegistrationInfo(info)
            table.remove(list,i)
            break
        end
    end
end
function registrant:UnregisterAllInternal(list)
    for _,info in ipairs(list) do self:UnregisterFromRegistrationInfo(info) end
end
function registrant:UnregisterAllEventMethods()
    self:UnregisterAllInternal(self:GetDynamicCallbackRegistrantHandlers())
    self:UnregisterAllInternal(self:GetStaticCallbackRegistrantHandlers())
end
function registrant:OnShow()
    for _,info in ipairs(self:GetDynamicCallbackRegistrantHandlers()) do self:RegisterFromRegistrationInfo(info) end
end
function registrant:OnHide() self:UnregisterAllInternal(self:GetDynamicCallbackRegistrantHandlers()) end
bind("CallbackRegistrantMixin",registrant)

-- Blizzard_SharedXML/Shared/Selector/Blizzard_SelectorUI and Blizzard_ScrollBoxSelector.
local selector={}
function selector:OnSelection(index)
    if self.selectedCallback then self.selectedCallback(index,self:GetSelection(index)) end
    self:SetSelectedIndex(index)
end
function selector:SetSelectedIndex(index) self.selectedIndex=index; self:UpdateAllSelectedTextures() end
function selector:GetSelectedIndex() return self.selectedIndex end
function selector:UpdateAllSelectedTextures()
    if self.initialized then
        for b in self:EnumerateButtons() do b:UpdateSelectedTexture() end
    end
end
function selector:IsSelected(index) return self.selectedIndex==index end
function selector:SetSelectedCallback(fn) self.selectedCallback=fn end
function selector:SetSelectionsArray(array)
    self:SetSelectionsDataProvider(function(i) return array[i] end,function() return #array end)
end
function selector:SetSelectionsDataProvider(get,count)
    self.getSelectionByIndex,self.getNumSelections=get,count
    self:UpdateSelections()
end
function selector:GetNumSelections() return self.getNumSelections and self.getNumSelections() or 0 end
function selector:GetSelection(index) return self.getSelectionByIndex(index) end
function selector:SetCustomButtonTemplate(kind,template) self.templateType,self.buttonTemplate=kind,template end
function selector:GetButtonTemplate() return self.templateType,self.buttonTemplate end
function selector:SetSetupCallback(fn) self.setupCallback=fn end
function selector:GetSetupCallback() return self.setupCallback end
function selector:RunSetup(button,index)
    button:Init(self)
    button:SetSelectionIndex(index)
    if self.setupCallback then self.setupCallback(button,index,self:GetSelection(index)) end
end
function selector:EnumerateButtons() return nil end
function selector:UpdateSelections() end
st.clientHooks=st.clientHooks or {}
st.clientHooks["SelectorMixin.EnumerateButtons"]=true
st.clientHooks["SelectorMixin.UpdateSelections"]=true
bind("SelectorMixin",selector)
local choice={}
function choice:Init(frame) self.selectorFrame=frame end
function choice:GetSelectorFrame() return self.selectorFrame end
function choice:SetSelectionIndex(index) self.selectionIndex=index; self:UpdateSelectedTexture() end
function choice:GetSelectionIndex() return self.selectionIndex end
function choice:SetIconTexture(icon) self.Icon:SetTexture(icon) end
function choice:GetIconTexture() return self.Icon:GetTexture() end
function choice:UpdateSelectedTexture() self.SelectedTexture:SetShown(self:GetSelectorFrame():IsSelected(self.selectionIndex)) end
function choice:OnClick() self:GetSelectorFrame():OnSelection(self.selectionIndex) end
function choice:GetSelection() return self:GetSelectorFrame():GetSelection(self.selectionIndex) end
bind("SelectorButtonMixin",choice)
local grid={}
function grid:OnShow() if not self.initialized then self:Init() end end
function grid:Init()
    local view=CreateScrollBoxListGridView(self:GetStride(),self:GetPadding())
    view:SetElementSize(self:GetButtonWidth(),self:GetButtonHeight())
    local _,template=self:GetButtonTemplate()
    view:SetElementInitializer(template,function(b,index) self:RunSetup(b,index) end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    self.initialized=true
    self:UpdateSelections()
end
function grid:UpdateSelections()
    if self.initialized then
        self.ScrollBox:SetDataProvider(CreateIndexRangeDataProvider(self:GetNumSelections()),self.retainScrollPosition)
    end
end
function grid:EnumerateButtons()
    local iterator,state,key=self.ScrollBox:EnumerateFrames()
    local function nextButton(tbl)
        local i,b=iterator(tbl,key)
        key=i
        return b
    end
    return nextButton,state,key
end
function grid:SetCustomButtonHeight(height) self.customButtonHeight=height end
function grid:SetCustomButtonWidth(width) self.customButtonWidth=width end
function grid:GetButtonWidth() return self.customButtonWidth or self:GetButtonHeight() end
function grid:GetButtonHeight() return self.customButtonHeight or 36 end
function grid:SetCustomStride(stride) self.customStride=stride end
function grid:GetStride() return self.customStride or 10 end
function grid:SetCustomPadding(top,bottom,left,right,x,y)
    self.top,self.bottom,self.left,self.right=top,bottom,left,right
    self.horizontalSpacing,self.verticalSpacing=x,y
end
function grid:GetPadding()
    return self.top or 5,self.bottom or 5,self.left or 5,self.right or 5,self.horizontalSpacing or 10,self.verticalSpacing or 10
end
function grid:AdjustScrollBarOffsets(x,top,bottom)
    self.ScrollBar:SetPoint("TOPRIGHT",x or 0,top or 0)
    self.ScrollBar:SetPoint("BOTTOMRIGHT",x or 0,bottom or 0)
end
function grid:ScrollToSelectedIndex()
    self:ScrollToElementDataIndex(self:GetSelectedIndex() or 1,ScrollBoxConstants.AlignCenter)
end
function grid:ScrollToElementDataIndex(...) self.ScrollBox:ScrollToElementDataIndex(...) end
bind("ScrollBoxSelectorMixin",grid,era and {Init=true})
if era then return end

-- Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua
local container={}
function container:OnLoad()
    EnchantingItemButtonAnimMixin.OnLoad(self)
    self:RegisterForClicks("LeftButtonUp","RightButtonUp")
    self:RegisterForDrag("LeftButton")
    self.UpdateTooltip=ContainerFrameItemButtonMixin.OnUpdate
    self.timeSinceUpgradeCheck=0
    self.GetDebugReportInfo=ContainerFrameItemButton_GetDebugReportInfo
    self:SetItemLocationCallback(function() return ItemLocation:CreateFromBagAndSlot(self:GetBagID(),self:GetID()) end)
    if InputUtil.IsGamepadUIEnabled() then
        self.Highlight:SetAtlas("ItemSlotState_Focused")
        self.Highlight:SetAllPoints(self)
        self.Highlight:Show()
        self:SetNormalAtlas("ItemSlotFrame_Default")
        self:SetPushedAtlas("ItemSlotFrame_Pressed")
        self:SetDisabledAtlas("ItemSlotFrame_Disabled")
        self:SetHighlightAtlas("ItemSlotFrame_Hover")
        self.BagIndicator:SetAtlas("ItemSlotState_Focused")
        self.BagIndicator:SetAllPoints(self)
        self.NormalTexture:SetAllPoints(self)
    else self.Highlight:Hide() end
end
function container:OnClick(button)
    local modified=IsModifiedClick()
    if button~="LeftButton" and modified and IsModifiedClick("AUTOLOOTTOGGLE") then
        local info=C_Container.GetContainerItemInfo(self:GetBagID(),self:GetID())
        if info and info.hasLoot then modified=false end
    end
    if modified then self:OnModifiedClick(button) else ContainerFrameItemButton_OnClick(self,button) end
end
function container:OnDragStart() self:OnClick("LeftButton") end
function container:OnReceiveDrag() self:OnDragStart() end
function container:OnHide()
    EnchantingItemButtonAnimMixin.OnHide(self)
    if self.hasStackSplit==1 then StackSplitFrame:Hide() end
end
local function split(b,amount) C_Container.SplitContainerItem(b:GetBagID(),b:GetID(),amount) end
local function handleModified(b,bag,slot,location,bank)
    if HandleModifiedItemClick(C_Container.GetContainerItemLink(bag,slot),location) then return end
    if not CursorHasItem() and IsModifiedClick("SPLITSTACK") then
        local info=C_Container.GetContainerItemInfo(bag,slot)
        if info and not info.isLocked and info.stackCount and info.stackCount>1 then
            if bank then StackSplitFrame:OpenStackSplitFrame(b.count,b,"BOTTOMLEFT","TOPLEFT")
            else
                b.SplitStack=split
                StackSplitFrame:OpenStackSplitFrame(info.stackCount,b,"BOTTOMRIGHT","TOPRIGHT")
            end
        end
    end
end
function container:OnModifiedClick()
    local bag,slot=self:GetBagID(),self:GetID()
    local loc=ItemLocation:CreateFromBagAndSlot(bag,slot)
    if IsModifiedClick("EXPANDITEM") and C_Item.DoesItemExist(loc) then
        if C_AzeriteEmpoweredItem.IsAzeriteEmpoweredItem(loc) and C_Item.CanViewItemPowers(loc) then
            OpenAzeriteEmpoweredItemUIFromItemLocation(loc)
            return
        end
        local heart=C_AzeriteItem.FindActiveAzeriteItem()
        if heart and heart:IsEqualTo(loc) then OpenAzeriteEssenceUIFromItemLocation(loc); return end
        if C_Container.SocketContainerItem(bag,slot) then return end
    end
    handleModified(self,bag,slot,loc,false)
end
local function stopGlow(b)
    b.NewItemTexture:Hide()
    b.BattlepayItemTexture:Hide()
    if b.flashAnim:IsPlaying() or b.newitemglowAnim:IsPlaying() then
        b.flashAnim:Stop()
        b.newitemglowAnim:Stop()
    end
end
function container:UpdateNewItem(quality)
    if not self.BattlepayItemTexture and not self.NewItemTexture then return end
    if not C_NewItems.IsNewItem(self:GetBagID(),self:GetID()) then stopGlow(self); return end
    local paid=C_Container.IsBattlePayItem(self:GetBagID(),self:GetID())
    if not paid then
        local atlas=ColorManager.GetAtlasDataForNewItemQuality(quality)
        self.NewItemTexture:SetAtlas(quality and atlas or "bags-glow-white")
    end
    self.NewItemTexture:SetShown(not paid)
    self.BattlepayItemTexture:SetShown(paid)
    if not self.flashAnim:IsPlaying() and not self.newitemglowAnim:IsPlaying() then
        self.flashAnim:Play()
        self.newitemglowAnim:Play()
    end
end
function container:OnUpdate()
    local bag,slot=self:GetBagID(),self:GetID()
    GameTooltip:SetOwner(self,"ANCHOR_NONE")
    C_NewItems.RemoveNewItem(bag,slot)
    stopGlow(self)
    ContainerFrameItemButton_CalculateItemTooltipAnchors(self,GameTooltip)
    GameTooltip:SetBagItem(bag,slot)
    if TooltipUtil.ShouldDoItemComparison(GameTooltip) then GameTooltip_ShowCompareItem(GameTooltip) end
    if not SpellIsTargeting() then
        if IsModifiedClick("DRESSUP") and self:HasItem() then ShowInspectCursor()
        elseif MerchantFrame:IsShown() and MerchantFrame.selectedTab==1 then C_Container.ShowContainerSellCursor(bag,slot)
        elseif self:IsReadable() then ShowInspectCursor()
        else ResetCursor() end
    end
    if not GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_MOUNT_EQUIPMENT_SLOT_FRAME) then
        local loc=ItemLocation:CreateFromBagAndSlot(bag,slot)
        if loc and loc:IsValid() and C_PlayerInfo.CanPlayerUseMountEquipment()
            and (not CollectionsJournal or not CollectionsJournal:IsShown()) then CollectionsMicroButton_SetAlertShown(1) end
    end
end
function container:OnEnter()
    self:OnUpdate()
    local bag,slot=self:GetBagID(),self:GetID()
    if ArtifactFrame and self:HasItem() then ArtifactFrame:OnInventoryItemMouseEnter(bag,slot) end
    local loc=ItemLocation:CreateFromBagAndSlot(bag,slot)
    if loc and loc:IsValid() then SetCursorHoveredItem(loc) end
    EventRegistry:TriggerEvent("ContainerFrameItemButton.EnterButton",self)
end
function container:OnLeave()
    GameTooltip_Hide()
    if not SpellIsTargeting() then ResetCursor() end
    if ArtifactFrame and self:HasItem() then ArtifactFrame:OnInventoryItemMouseLeave(self:GetBagID(),self:GetID()) end
    ClearCursorHoveredItem()
    EventRegistry:TriggerEvent("ContainerFrameItemButton.ExitButton",self)
end
function container:CheckForTutorials(could,id)
    if could then return ContainerFrame_CheckItemButtonForTutorials(self,id) end
    return false
end
-- Mainline captures the original click handler, bypassing fixture overrides.
bind("ContainerFrameItemButtonMixin",container,{OnClick=true})

-- Blizzard_UIPanels_Game/Mainline/BankFrameTemplates.lua
local item={}
function item:HandleItemPickup()
    local loc=C_Cursor.GetCursorItem()
    if loc and BankUtil_IsAccountBankDepositRefundable(loc) then
        StaticPopup_Show("ACCOUNT_BANK_DEPOSIT_NO_REFUND_CONFIRM",nil,nil,
            {itemToDeposit=Item:CreateFromItemGUID(C_Item.GetItemGUID(loc)),targetItemLocation=self.itemLocation})
    else C_Container.PickupContainerItem(self:GetBankTabID(),self:GetContainerSlotID()) end
end
function item:OnClick(button)
    if IsModifiedClick() then self:OnModifiedClick()
    elseif button=="LeftButton" then self:HandleItemPickup()
    else C_Container.UseContainerItem(self:GetBankTabID(),self:GetContainerSlotID()) end
end
function item:OnModifiedClick()
    handleModified(self,self:GetBankTabID(),self:GetContainerSlotID(),self:GetItemLocation(),true)
end
function item:OnDragStart() C_Container.PickupContainerItem(self:GetBankTabID(),self:GetContainerSlotID()) end
function item:OnReceiveDrag() self:HandleItemPickup() end
function item:SplitStack(n) C_Container.SplitContainerItem(self:GetBankTabID(),self:GetContainerSlotID(),n) end
bind("BankPanelItemButtonMixin",item)
local events={"ACCOUNT_MONEY","BANK_TABS_CHANGED","BAG_UPDATE","BANK_TAB_SETTINGS_UPDATED",
    "INVENTORY_SEARCH_UPDATE","ITEM_LOCK_CHANGED","PLAYER_MONEY"}
local panel={}
function panel:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    self:AddDynamicEventMethod(self,BankPanelMixin.Event.BankTabClicked,self.OnBankTabClicked)
    self:AddDynamicEventMethod(self,BankPanelMixin.Event.NewBankTabSelected,self.OnNewBankTabSelected)
    EventRegistry:RegisterCallback("BankPanelMixin.PageSwitched",self.OnPageSwitched,self)
    EventRegistry:RegisterCallback("BankPanelMixin.PageSelected",self.OnPageSelected,self)
    if not C_Bank.ShouldUsePlayerBagsInBank() then self.bankTabPool=CreateFramePool("BUTTON",self,"BankPanelTabTemplate") end
    self.itemButtonPool=CreateFramePool("ItemButton",self,self.itemButtonTemplate or "BankItemButtonTemplate",function(pool,b)
        b.isInitialized=false
        Pool_HideAndClearAnchors(pool,b)
    end)
    self.selectedTabID=nil
end
function panel:OnShow()
    CallbackRegistrantMixin.OnShow(self)
    FrameUtil.RegisterFrameForEvents(self,events)
    self.currentPage=1
    self:Reset()
end
function panel:OnHide()
    CallbackRegistrantMixin.OnHide(self)
    FrameUtil.UnregisterFrameForEvents(self,events)
    self.TabSettingsMenu:Hide()
    self.selectedTabID=nil
    self:CloseAllBankPopups()
    ItemButtonUtil.TriggerEvent(ItemButtonUtil.Event.ItemContextChanged)
end
function panel:CloseAllBankPopups()
    for _,key in ipairs({"ACCOUNT_BANK_DEPOSIT_ALL_NO_REFUND_CONFIRM","ACCOUNT_BANK_DEPOSIT_NO_REFUND_CONFIRM",
        "BANK_MONEY_DEPOSIT","BANK_MONEY_WITHDRAW","CONFIRM_BUY_BANK_TAB"}) do StaticPopup_Hide(key) end
    StaticPopupSpecial_Hide(BankCleanUpConfirmationPopup)
end
function panel:OnEvent(event,id,slot)
    if event=="BANK_TABS_CHANGED" and id==self.bankType then self:Reset()
    elseif event=="BANK_TAB_SETTINGS_UPDATED" and id==self.bankType then
        self.TabSettingsMenu:Hide()
        self:FetchPurchasedBankTabData()
        self:RefreshBankTabs()
        self:RefreshHeaderText()
    elseif event=="BAG_UPDATE" then
        if id==self.selectedTabID or C_Bank.ShouldUsePlayerBagsInBank() then self:MarkDirty() end
    elseif event=="INVENTORY_SEARCH_UPDATE" then self:UpdateSearchResults()
    elseif event=="ITEM_LOCK_CHANGED" then
        if id~=self:GetSelectedTabID() and not C_Bank.ShouldUsePlayerBagsInBank() then return end
        local b=self:FindItemButtonByBankTabAndContainerSlotID(id,slot)
        if b then b:Refresh() end
    elseif event=="ACCOUNT_MONEY" and self.bankType==Enum.BankType.Account
        or event=="PLAYER_MONEY" and self.bankType==Enum.BankType.Character then self.MoneyFrame:Refresh() end
end
function panel:OnNewBankTabSelected() self:RefreshBankPanel() end
function panel:SetBankType(kind)
    self.bankType=kind
    self:InitializePurchaseTab()
    if self:IsShown() then self:CloseAllBankPopups(); self:Reset() end
end
function panel:Reset()
    self:FetchPurchasedBankTabData()
    self:SelectFirstAvailableTab()
    self:RefreshBankTabs()
    self:RefreshBankPanel()
    self:RequestTitleRefresh()
    ItemButtonUtil.TriggerEvent(ItemButtonUtil.Event.ItemContextChanged)
end
function panel:RequestTitleRefresh()
    local title=self:GetActiveBankType()==Enum.BankType.Account and ACCOUNT_BANK_PANEL_TITLE or BANK
    self:GetBankContainerFrame():TriggerEvent(BankFrameBaseMixin.Event.TitleUpdateRequested,title)
end
function panel:RefreshBankPanel()
    self:HideAllPrompts()
    if self:ShouldShowLockPrompt() then self:ShowLockPrompt(); return end
    if self:ShouldShowPurchasePrompt() then self:ShowPurchasePrompt(); return end
    if self.selectedTabID==nil then return end
    self:SetHeaderEnabled(true)
    self:SetItemDisplayEnabled(true)
    self:SetMoneyFrameEnabled(true)
    self:GenerateItemSlotsForSelectedTab()
end
function panel:RefreshBankTabs()
    if C_Bank.ShouldUsePlayerBagsInBank() then return end
    self.bankTabPool:ReleaseAll()
    local last
    local function place(tab)
        if last then tab:SetPoint("TOPLEFT",last,"BOTTOMLEFT",0,-17)
        else tab:SetPoint("TOPLEFT",self,"TOPRIGHT",2,-25) end
        last=tab
    end
    for _,data in ipairs(self.purchasedBankTabData or {}) do
        local tab=self.bankTabPool:Acquire()
        place(tab)
        tab:Init(data)
        tab:Show()
    end
    if not self:IsBankTypeLocked() and not C_Bank.HasMaxBankTabs(self.bankType) then
        place(self.PurchaseTab)
        self.PurchaseTab:SetEnabledState(C_Bank.CanPurchaseBankTab(self.bankType))
        self.PurchaseTab:Show()
    else self.PurchaseTab:Hide() end
end
local function pages(p) return math.ceil(p:GetTotalSlotsInAllTabs()/p:GetMaximumTotalSlotsPerPage()) end
function panel:OnPageSwitched(id)
    local n=self.currentPage+(id==1 and -1 or id==2 and 1 or 0)
    local count=pages(self)
    self.currentPage=n>count and 1 or n<1 and count or n
    self:GenerateItemSlotsForSelectedTab()
end
function panel:OnPageSelected(page)
    if not page then return end
    self.currentPage=math.max(1,math.min(page,pages(self)))
    self:GenerateItemSlotsForSelectedTab()
end
function panel:GenerateAndPlaceOnePageOfItemButtons(columns,total,id,first,column,offset,x,ignore,row,last)
    local limit=self:GetMaximumTotalSlotsPerPage()
    local start=(self.currentPage-1)*limit
    for index=offset+1,offset+total do
        if ignore or index>start and index<=start+limit then
            local b=self.itemButtonPool:Acquire()
            if first then
                b:SetPoint("TOPLEFT",self,"TOPLEFT",column*x,-63)
                row,first=b,false
            elseif index%columns==1 then
                b:SetPoint("TOPLEFT",row,"BOTTOMLEFT",0,-10)
                row,column=b,1
            else
                column=column+1
                local space=self.useUniformItemSlotSpacing and 13 or column%2==1 and 19 or 8
                b:SetPoint("TOPLEFT",last,"TOPRIGHT",space,0)
            end
            b:Init(self.bankType,id,index-offset)
            b:Show()
            last=b
        end
    end
    return first,column,row,last
end
function panel:GenerateItemSlotsForSelectedTab()
    self.itemButtonPool:ReleaseAll()
    local id=self.selectedTabID
    local event="BankPanelMixin.PageInfoChanged"
    if not id or id==-1 then EventRegistry:TriggerEvent(event,1); return end
    if not C_Bank.ShouldUsePlayerBagsInBank() then
        EventRegistry:TriggerEvent(event,1)
        self:GenerateAndPlaceOnePageOfItemButtons(14,C_Container.GetContainerNumSlots(id),id,true,1,0,26,true)
        return
    end
    local total,limit=self:GetTotalSlotsInAllTabs(),self:GetMaximumTotalSlotsPerPage()
    self.currentPage=math.max(1,math.min(self.currentPage,math.ceil(total/limit)))
    local shown=math.min(limit,total-(self.currentPage-1)*limit)
    local height=460+math.max(0,math.ceil(shown/8)-6)*47
    self:GetParent():SetSize(self:GetWidth(),height)
    self:SetSize(self:GetWidth(),height)
    EventRegistry:TriggerEvent(event,self.currentPage)
    local first,column,offset,row,last=true,1,0
    for _,data in ipairs(self.purchasedBankTabData) do
        local count=C_Container.GetContainerNumSlots(data.ID)
        first,column,row,last=self:GenerateAndPlaceOnePageOfItemButtons(8,count,data.ID,first,column,offset,47,false,row,last)
        offset=offset+count
    end
end
bind("BankPanelMixin",panel)

local prompt={}
function prompt:OnLoad() RaiseFrameLevel(self) end
function prompt:OnShow() if self.Refresh then self:Refresh() end end
function prompt:SetTitle(text) self.Title:SetText(text) end
function prompt:SetPromptText(text) self.PromptText:SetText(text) end
function prompt:SetPromptWidth(width) self.PromptText:SetWidth(width) end
bind("BankPanelPromptMixin",prompt)
local lock,purchase=CreateFromMixins(prompt),CreateFromMixins(prompt)
function lock:OnLoad() BankPanelPromptMixin.OnLoad(self); self:SetPromptWidth(650); self:SetPromptText("") end
function lock:Refresh() self:SetPromptText(self:GetBankLockedMessage()) end
function lock:GetBankLockedMessage()
    local reason=C_Bank.FetchBankLockedReason(self:GetActiveBankType())
    local types=Enum.BankLockedReason
    if reason==types.BankConversionFailed then return BANK_LOCKED_REASON_BANK_CONVERSION_FAILED end
    if reason==types.BankDisabled then return BANK_LOCKED_REASON_BANK_DISABLED end
    if reason==types.NoAccountInventoryLock then return BANK_LOCKED_REASON_NO_ACCOUNT_INVENTORY_LOCK end
    return ""
end
bind("BankPanelLockPromptMixin",lock)
function purchase:OnLoad() BankPanelPromptMixin.OnLoad(self); self:SetPromptWidth(450) end
function purchase:OnShow() BankPanelPromptMixin.OnShow(self); self:RegisterEvent("PLAYER_MONEY") end
function purchase:OnHide() self:UnregisterEvent("PLAYER_MONEY") end
function purchase:OnEvent(event) if event=="PLAYER_MONEY" then self:Refresh() end end
function purchase:Refresh()
    local kind=self:GetActiveBankType()
    local data=kind and C_Bank.FetchNextPurchasableBankTabData(kind)
    if data then
        self:SetTitle(data.purchasePromptTitle)
        self:SetPromptText(data.purchasePromptBody)
        MoneyFrame_Update(self.TabCostFrame.MoneyDisplay,data.tabCost)
        SetMoneyFrameColorByFrame(self.TabCostFrame.MoneyDisplay,data.canAfford and "white" or "red")
    end
end
bind("BankPanelPurchasePromptMixin",purchase)
local money={}
function money:OnShow() self:Refresh() end
function money:SetEnabled(enabled) self:SetShown(enabled); self:Refresh() end
function money:Refresh()
    if not self:IsShown() then return end
    self:RefreshContents()
    self:UpdateMoneyDisplayAnchoring()
end
function money:RefreshContents()
    self.WithdrawButton:Refresh()
    self.DepositButton:Refresh()
    self.MoneyDisplay:Refresh()
end
function money:UpdateMoneyDisplayAnchoring()
    self:SetWidth(self.WithdrawButton:IsShown() and self.DepositButton:IsShown() and 394 or 180)
end
bind("BankPanelMoneyFrameMixin",money)
local function transfer(kind,opposite,can)
    local action={}
    function action:OnClick()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
        StaticPopup_Hide(opposite)
        if StaticPopup_Visible(kind) then StaticPopup_Hide(kind)
        else StaticPopup_Show(kind,nil,nil,{bankType=self:GetActiveBankType()}) end
    end
    function action:Refresh()
        local bank=self:GetActiveBankType()
        self.disabledTooltip=self:IsActiveBankTypeLocked() and ACCOUNT_BANK_ERROR_NO_LOCK or nil
        local supported=bank and C_Bank.DoesBankTypeSupportMoneyTransfer(bank)
        self:SetShown(supported)
        self:SetEnabled(supported and C_Bank[can](bank))
    end
    return action
end
bind("BankPanelWithdrawMoneyButtonMixin",transfer("BANK_MONEY_WITHDRAW","BANK_MONEY_DEPOSIT","CanWithdrawMoney"))
bind("BankPanelDepositMoneyButtonMixin",transfer("BANK_MONEY_DEPOSIT","BANK_MONEY_WITHDRAW","CanDepositMoney"))
local display={}
function display:OnLoad() SmallMoneyFrame_OnLoad(self); self:DisableMoneyPopupFunctionality() end
function display:DisableMoneyPopupFunctionality()
    for _,button in ipairs({self.CopperButton,self.SilverButton,self.GoldButton}) do button:SetScript("OnClick",nop) end
end
function display:GetBestMoneyType() return self:GetActiveBankType()==Enum.BankType.Account and "ACCOUNT" or "PLAYER" end
function display:Refresh()
    MoneyFrame_SetType(self,self:GetBestMoneyType())
    MoneyFrame_UpdateMoney(self)
end
bind("BankPanelMoneyFrameMoneyDisplayMixin",display)
bind("BankPanelTabCostMoneyDisplayMixin",{OnLoad=function(self)
    SmallMoneyFrame_OnLoad(self)
    MoneyFrame_SetType(self,"STATIC")
end})
local purchaseButton={}
function purchaseButton:GetBankTypeForTabPurchase()
    local override=self:GetAttribute("overrideBankType")
    if override~=nil then return override end
    return self:GetActiveBankType()
end
function purchaseButton:OnClick()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
    StaticPopup_Show("CONFIRM_BUY_BANK_TAB",nil,nil,{bankType=self:GetBankTypeForTabPurchase()})
end
bind("BankPanelPurchaseTabButtonMixin",purchaseButton)
local auto={}
function auto:SetEnabled(enabled)
    self.IncludeReagentsCheckbox:SetEnabledState(enabled and self:GetActiveBankType()==Enum.BankType.Account)
    self.DepositButton:SetEnabledState(enabled)
end
bind("BankPanelAutoDepositFrameMixin",auto)
local deposit={}
function deposit:GetItemDepositConfirmationPopup()
    if self:GetActiveBankType()==Enum.BankType.Account and ItemUtil.IteratePlayerInventory(function(loc)
        return C_Bank.IsItemAllowedInBankType(Enum.BankType.Account,loc) and C_Item.CanBeRefunded(loc)
    end) then return "ACCOUNT_BANK_DEPOSIT_ALL_NO_REFUND_CONFIRM" end
end
function deposit:OnClick() PlaySound(SOUNDKIT.IG_MAINMENU_OPTION); self:AutoDepositItems() end
function deposit:AutoDepositItems()
    local popup=self:GetItemDepositConfirmationPopup()
    if popup then StaticPopup_Show(popup,nil,nil,{bankType=self:GetActiveBankType()})
    else C_Bank.AutoDepositItemsIntoBank(self:GetActiveBankType()) end
end
function deposit:SetEnabledState(value) self:SetEnabled(value); self:Refresh() end
function deposit:Refresh() self:UpdateTextForBankType() end
function deposit:GetBestTextForBankType()
    return self:GetActiveBankType()==Enum.BankType.Account and ACCOUNT_BANK_DEPOSIT_BUTTON_LABEL or CHARACTER_BANK_DEPOSIT_BUTTON_LABEL
end
function deposit:UpdateTextForBankType() self:SetText(self:GetBestTextForBankType()) end
bind("BankPanelItemDepositButtonMixin",deposit)
local checkbox={}
function checkbox:OnShow() self:Init() end
function checkbox:OnClick()
    PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end
function checkbox:Init()
    if self.fontObject then self.Text:SetFontObject(self.fontObject) end
    if self.textWidth then self.Text:SetWidth(self.textWidth) end
    if self.maxTextLines then self.Text:SetMaxLines(self.maxTextLines) end
    if self.text then self.Text:SetText(self.text) end
end
bind("BankPanelCheckboxMixin",checkbox)
local include={Init=checkbox.Init,SetEnabledState=deposit.SetEnabledState}
function include:OnShow() BankPanelCheckboxMixin.OnShow(self); self:SetChecked(GetCVarBool("bankAutoDepositReagents")) end
function include:OnClick() BankPanelCheckboxMixin.OnClick(self); SetCVar("bankAutoDepositReagents",self:GetChecked()) end
function include:Refresh() self:SetShown(self:IsEnabled()) end
bind("BankPanelIncludeReagentsCheckboxMixin",include)

local tab={}
function tab:OnLoad()
    self:RegisterForClicks("LeftButtonUp","RightButtonUp")
    self:AddDynamicEventMethod(self:GetBankPanel(),BankPanelMixin.Event.NewBankTabSelected,self.OnNewBankTabSelected)
end
function tab:OnShow()
    CallbackRegistrantMixin.OnShow(self)
    self:RegisterEvent("INVENTORY_SEARCH_UPDATE")
end
function tab:OnHide()
    CallbackRegistrantMixin.OnHide(self)
    self:UnregisterEvent("INVENTORY_SEARCH_UPDATE")
end
function tab:OnClick(button)
    if button=="RightButton" and not self:IsPurchaseTab() then
        self:GetBankTabSettingsMenu():TriggerEvent(BankPanelTabSettingsMenuMixin.Event.OpenTabSettingsRequested,self.tabData.ID)
    end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
    self:GetBankPanel():TriggerEvent(BankPanelMixin.Event.BankTabClicked,self.tabData.ID)
end
function tab:OnEnter() if not self:IsPurchaseTab() then self:ShowTooltip() end end
function tab:ShowTooltip()
    if not self.tabData then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip,self.tabData.name,NORMAL_FONT_COLOR)
    local flags=self.tabData.depositFlags
    if flags then
        local expansion
        if FlagsUtil.IsSet(flags,Enum.BagSlotFlags.ExpansionCurrent) then expansion=BANK_TAB_EXPANSION_FILTER_CURRENT
        elseif FlagsUtil.IsSet(flags,Enum.BagSlotFlags.ExpansionLegacy) then expansion=BANK_TAB_EXPANSION_FILTER_LEGACY end
        if expansion then GameTooltip_AddNormalLine(GameTooltip,BANK_TAB_EXPANSION_ASSIGNMENT:format(expansion)) end
        local list=ContainerFrameUtil_ConvertFilterFlagsToList(flags)
        if list then GameTooltip_AddNormalLine(GameTooltip,BANK_TAB_DEPOSIT_ASSIGNMENTS:format(list),true) end
    end
    GameTooltip_AddInstructionLine(GameTooltip,BANK_TAB_TOOLTIP_CLICK_INSTRUCTION)
    GameTooltip:Show()
end
function tab:OnLeave() GameTooltip_Hide() end
bind("BankPanelTabMixin",tab)

local settings={}
function settings:GetSelectedTabData() return self.selectedTabData end
function settings:GetSelectedTabID() return self.selectedTabData and self.selectedTabData.ID end
function settings:SetSelectedTab(id)
    if self:GetSelectedTabID()==id then return end
    self.selectedTabData=self:GetBankPanel():GetTabData(id)
    if self:IsShown() then self:Update() end
end
function settings:OnNewBankTabSelected(id)
    if self:IsShown() and id~=-1 then self:SetSelectedTab(id) end
end
function settings:OnOpenTabSettingsRequested(id)
    if not self:IsShown() then self:SetSelectedTab(id); self:Show()
    elseif self:GetSelectedTabID()==id then self:Hide() end
end
function settings:GetNewTabName() return self.BorderBox.IconSelectorEditBox:GetText() or "" end
function settings:GetNewTabIcon()
    return self.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture() or QUESTION_MARK_ICON
end
function settings:GetNewTabDepositFlags()
    local flags=0
    for _,b in ipairs(self.DepositSettingsMenu.DepositSettingsCheckboxes) do
        if b.settingFlag~=nil then flags=FlagsUtil.Combine(flags,b.settingFlag,b:GetChecked()) end
    end
    local filter=self.DepositSettingsMenu.ExpansionFilterDropdown:GetFilterValue()
    if filter then flags=FlagsUtil.Combine(flags,filter,true) end
    return flags
end
function settings:InitDepositSettingCheckboxes()
    local data=self:GetSelectedTabData()
    if not data then return end
    for _,b in ipairs(self.DepositSettingsMenu.DepositSettingsCheckboxes) do
        b:SetEnabled(b.settingFlag~=nil)
        b:SetChecked(b.settingFlag~=nil and FlagsUtil.IsSet(data.depositFlags,b.settingFlag) or false)
    end
end
function settings:UpdateBankTabSettings(itemID)
    local data=self:GetSelectedTabData()
    if data then
        C_Bank.UpdateBankTabSettings(data.bankType,data.ID,self:GetNewTabName(),self:GetNewTabIcon(),self:GetNewTabDepositFlags(),itemID)
    end
end
function settings:CancelButton_OnClick()
    IconSelectorPopupFrameTemplateMixin.CancelButton_OnClick(self)
    PlaySound(SOUNDKIT.GS_TITLE_OPTION_OK)
end
function settings:OkayButton_OnClick()
    self:UpdateBankTabSettings()
    PlaySound(SOUNDKIT.GS_TITLE_OPTION_OK)
    IconSelectorPopupFrameTemplateMixin.OkayButton_OnClick(self)
end
function settings:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    IconSelectorPopupFrameTemplateMixin.OnLoad(self)
    self:AddStaticEventMethod(self,BankPanelTabSettingsMenuMixin.Event.OpenTabSettingsRequested,self.OnOpenTabSettingsRequested)
    self:AddDynamicEventMethod(self:GetBankPanel(),BankPanelMixin.Event.NewBankTabSelected,self.OnNewBankTabSelected)
    self.IconSelector:SetSelectedCallback(function(_,icon)
        local area=self.BorderBox.SelectedIconArea
        area.SelectedIconButton:SetIconTexture(icon)
        local label=area.SelectedIconText.SelectedIconDescription
        label:SetText(ICON_SELECTION_CLICK)
        label:SetFontObject(GameFontHighlightSmall)
    end)
    self:OverrideInheritedAnchoring()
    self.selectedTabData=nil
end
function settings:OverrideInheritedAnchoring()
    local box=self.BorderBox
    NineSliceUtil.ApplyLayoutByName(box,"BankTabSettingsMenuLayout")
    self:SetHeight(594)
    self.IconSelector:ClearAllPoints()
    self.IconSelector:SetPoint("TOPLEFT",box,"TOPLEFT",21,-196)
    box.IconSelectionText:ClearAllPoints()
    box.IconSelectionText:SetPoint("BOTTOMLEFT",self.IconSelector,"TOPLEFT",0,10)
    box.IconTypeDropdown:ClearAllPoints()
    box.IconTypeDropdown:SetPoint("BOTTOMRIGHT",self.IconSelector,"TOPRIGHT",-33,0)
end
function settings:OnShow()
    CallbackRegistrantMixin.OnShow(self)
    IconSelectorPopupFrameTemplateMixin.OnShow(self)
    self.iconDataProvider=self:RefreshIconDataProvider()
    self:Update()
    self:SetIconFilter(IconSelectorPopupFrameIconFilterTypes.All)
    self.BorderBox.IconSelectorEditBox:SetFocus()
    self.BorderBox.IconSelectorEditBox:OnTextChanged()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
end
function settings:OnHide()
    CallbackRegistrantMixin.OnHide(self)
    IconSelectorPopupFrameTemplateMixin.OnHide(self)
    if self.iconDataProvider then self.iconDataProvider:Release(); self.iconDataProvider=nil end
    self.selectedTabData=nil
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
end
function settings:RefreshIconDataProvider()
    if not self.iconDataProvider then
        self.iconDataProvider=CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.None)
    end
    return self.iconDataProvider
end
function settings:Update()
    local data=self.selectedTabData
    if not data then return end
    local box,selector=self.BorderBox,self.IconSelector
    box.EditBoxHeaderText:SetText(data.tabNameEditBoxHeader)
    box.IconSelectorEditBox:SetText(data.name)
    box.IconSelectorEditBox:HighlightText()
    local icon=data.icon
    if icon==QUESTION_MARK_ICON then
        selector:SetSelectedIndex(1)
        icon=self:GetIconByIndex(1)
    else selector:SetSelectedIndex(self:GetIndexOfIcon(icon)) end
    box.SelectedIconArea.SelectedIconButton:SetIconTexture(icon)
    local provider=self.iconDataProvider
    selector:SetSelectionsDataProvider(GenerateClosure(provider.GetIconByIndex,provider),GenerateClosure(provider.GetNumIcons,provider))
    selector:ScrollToSelectedIndex()
    self:SetSelectedIconText()
    self:InitDepositSettingCheckboxes()
    self.DepositSettingsMenu.ExpansionFilterDropdown:Refresh()
end
bind("BankPanelTabSettingsMenuMixin",settings)
local dropdown={}
function dropdown:GetSelectedTabData() return self:GetParent():GetParent():GetSelectedTabData() end
function dropdown:GetFilterValue() return self.selectedValue end
function dropdown:SetFilterValue(value) self.selectedValue=value end
function dropdown:Refresh()
    local data=self:GetSelectedTabData()
    if not data then return end
    local flags={0,Enum.BagSlotFlags.ExpansionCurrent,Enum.BagSlotFlags.ExpansionLegacy}
    local names={BANK_TAB_EXPANSION_FILTER_ALL,BANK_TAB_EXPANSION_FILTER_CURRENT,BANK_TAB_EXPANSION_FILTER_LEGACY}
    local value=0
    for _,flag in ipairs(flags) do value=FlagsUtil.Combine(value,flag,FlagsUtil.IsSet(data.depositFlags,flag)) end
    self:SetFilterValue(value)
    local function selected(flag) return self:GetFilterValue()==flag end
    local function selectFlag(flag) self:SetFilterValue(flag) end
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_BANK_EXPANSION_FILTER")
        for i,flag in ipairs(flags) do root:CreateRadio(names[i],selected,selectFlag,flag) end
    end)
end
bind("BankPanelTabSettingsExpansionFilterDropdownMixin",dropdown)
bind("BankTabDepositSettingsMenuMixin",{
    OnLoad=function(self) self.ExpansionFilterDropdown:SetWidth(110) end,
    OnShow=function(self) self.ExpansionFilterDropdown:Refresh() end,
})
