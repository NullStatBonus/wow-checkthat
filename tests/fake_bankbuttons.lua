-- Blizzard_UIPanels_Game: Vanilla bank slots and Classic bag anchoring,
-- Mainline bank and container templates with the Camelot empty-slot override.
local st,installed,era=...
local function bind(name,methods,live)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        local source=st.installedFrom[path]
        if st.generated[path] and target[key]==st.generated[path]
            or live and live[key] and (source=="blizzard-ui" or source=="fake_defaults.lua") then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_bankbuttons.lua"
            installed[#installed+1]=path
        end
    end
end
local function cooldown(button,restore,start,duration,enabled)
    CooldownFrame_Set(button.Cooldown,start,duration,enabled)
    if duration and duration>0 and enabled==0 then SetItemButtonTextureVertexColor(button,.4,.4,.4)
    elseif restore then SetItemButtonTextureVertexColor(button,1,1,1) end
end
if era then
    local api={}
    function api.ButtonInventorySlot(self) return BankButtonIDToInvSlotID(self:GetID(),self.isBag) end
    function api.BankFrameBaseButton_OnLoad(self)
        self:RegisterForDrag("LeftButton")
        self:RegisterForClicks("LeftButtonUp","RightButtonUp")
        self.GetInventorySlot=ButtonInventorySlot
        self.UpdateTooltip=BankFrameItemButton_OnEnter
    end
    function api.BankFrameItemButton_OnLoad(self)
        BankFrameBaseButton_OnLoad(self)
        self.SplitStack=function(button,count)
            C_Container.SplitContainerItem(button:GetParent():GetID(),button:GetID(),count)
        end
    end
    function api.BankFrameBagButton_OnLoad(self)
        self.isBag=1
        BankFrameBaseButton_OnLoad(self)
        self:RegisterEvent("INVENTORY_SEARCH_UPDATE")
    end
    function api.BankFrameBagButton_OnEvent(self,event)
        if event=="INVENTORY_SEARCH_UPDATE" then self.searchOverlay:SetShown(C_Container.IsContainerFiltered(self:GetID()+NUM_BAG_SLOTS)) end
    end
    function api.BankFrameItemButton_UpdateLocked(button)
        if IsInventoryItemLocked(button:GetInventorySlot()) then SetItemButtonDesaturated(button,true)
        elseif not button.isBag or button:GetID()-4<=GetNumBankSlots() then SetItemButtonDesaturated(button,false) end
    end
    function api.BankFrame_UpdateCooldown(bag,button)
        if button.isBag then
            cooldown(button,false,GetInventoryItemCooldown("player",C_Container.ContainerIDToInventoryID(button:GetID())))
        else cooldown(button,false,C_Container.GetContainerItemCooldown(bag,button:GetID())) end
    end
    function api.BankFrameItemButton_Update(button)
        local bag,id=button.isBag and -4 or button:GetParent():GetID(),button:GetID()
        local slot=button:GetInventorySlot()
        local texture=GetInventoryItemTexture("player",slot)
        local info=C_Container.GetContainerItemInfo(bag,id)
        local emptyTexture
        button.hasItem=nil
        if button.isBag then emptyTexture=select(2,GetInventorySlotInfo("Bag"..id))
        else button.IconQuestTexture:Hide() end
        if texture then
            button.icon:SetTexture(texture)
            button.icon:Show()
            SetItemButtonCount(button,GetInventoryItemCount("player",slot))
            button.hasItem=1
        else
            if emptyTexture then button.icon:SetTexture(emptyTexture); button.icon:Show() else button.icon:Hide() end
            SetItemButtonCount(button,0)
        end
        button.searchOverlay:SetShown(info and info.isFiltered)
        SetItemButtonQuality(button,info and info.quality,info and info.itemID)
        BankFrameItemButton_UpdateLocked(button)
        BankFrame_UpdateCooldown(bag,button)
    end
    -- Blizzard_ActionBar/Classic/MainMenuBar.lua changes nothing when disabled.
    function api.MainMenuBar_UpdateKeyRing()
        if not IsKeyRingEnabled() or not GetCVarBool("showKeyring") then return end
        local texture=[[Interface\MainMenuBar\UI-MainMenuBar-KeyRing]]
        MainMenuBarTexture3:SetTexture(texture)
        MainMenuBarTexture3:SetTexCoord(0,1,.1640625,.5)
        MainMenuBarTexture2:SetTexture(texture)
        MainMenuBarTexture2:SetTexCoord(0,1,.6640625,1)
        MainMenuBarPerformanceBarFrame:SetPoint("BOTTOMRIGHT",MainMenuBar,"BOTTOMRIGHT",-235,-10)
        KeyRingButton:Show()
    end
    function api.UpdateContainerFrameAnchors()
        local bags=ContainerFrame1.bags
        if not bags then
            -- The lightweight bag facade tracks visibility without the XML open-order list.
            bags={}
            for i=1,NUM_CONTAINER_FRAMES do
                local name="ContainerFrame"..i
                if _G[name]:IsShown() then bags[#bags+1]=name end
            end
        end
        local width,scale=GetScreenWidth(),1
        local right=BankFrame and BankFrame:IsShown() and BankFrame:GetRight()
        local limit=right and right-25 or 0
        local function dimensions()
            return (EditModeUtil:GetRightActionBarWidth()+CONTAINER_OFFSET_X)/scale,
                CONTAINER_OFFSET_Y/scale,(GetScreenHeight()-CONTAINER_OFFSET_Y)/scale
        end
        while scale>CONTAINER_SCALE do
            local x,_,height=dimensions()
            local left,free,column=width-x,height,1
            for _,name in ipairs(bags) do
                local h=_G[name]:GetHeight()
                if free<h then
                    column,free=column+1,height
                    left=width-column*CONTAINER_WIDTH*scale-x
                end
                free=free-h-VISIBLE_CONTAINER_SPACING
            end
            if left>=limit then break end
            scale=scale-.01
        end
        scale=math.max(CONTAINER_SCALE,scale)
        local x,y,height=dimensions()
        local column,free=0,height
        for i,name in ipairs(bags) do
            local frame=_G[name]
            frame:SetScale(scale)
            if i==1 or free<frame:GetHeight() then
                if i~=1 then column,free=column+1,height end
                frame:SetPoint("BOTTOMRIGHT",frame:GetParent(),"BOTTOMRIGHT",-column*CONTAINER_WIDTH-x,y)
            else frame:SetPoint("BOTTOMRIGHT",bags[i-1],"TOPRIGHT",0,CONTAINER_SPACING) end
            free=free-frame:GetHeight()-VISIBLE_CONTAINER_SPACING
        end
    end
    -- The source loader holds an isolated ContainerFrame1.bags and EditModeUtil.
    bind(nil,api,{UpdateContainerFrameAnchors=true})
    return
end

local function quest(self,isQuest,id,active)
    if id and not active then self.IconQuestTexture:SetTexture(TEXTURE_ITEM_QUEST_BANG)
    elseif id or isQuest then self.IconQuestTexture:SetTexture(TEXTURE_ITEM_QUEST_BORDER) end
    self.IconQuestTexture:SetShown(id or isQuest)
end
local bag={}
function bag:SetBagID(id)
    if self.bagID~=id then self:SetAttribute("bagid",id) end
end
function bag:OnAttributeChanged(key,value) if key=="bagid" then self.bagID=value end end
function bag:GetBagID()
    if self.bagID~=nil then return self.bagID end
    local parent=self.GetParent and self:GetParent()
    return parent and parent:GetID() or 0
end
function bag:GetSlotAndBagID() return self:GetID(),self:GetBagID() end
function bag:IsCombined() return self.containerFrame and self.containerFrame:IsCombinedBagContainer() end
function bag:Initialize(frame,id,slot)
    self.containerFrame=frame
    self:SetBagID(id)
    self:SetID(slot)
    self:UpdateExtended()
    self:Show()
end
bag.UpdateQuestItem=quest
function bag:GetItemContextMatchResult()
    return ItemButtonUtil.GetItemContextMatchResultForItem(ItemLocation:CreateFromBagAndSlot(self:GetBagID(),self:GetID()))
end
function bag:UpdateJunkItem(quality,noValue)
    self.JunkIcon:Hide()
    if C_Item.DoesItemExist(ItemLocation:CreateFromBagAndSlot(self:GetBagID(),self:GetID())) then
        self.JunkIcon:SetShown(quality==Enum.ItemQuality.Poor and not noValue and MerchantFrame:IsShown())
    end
end
function bag:GetBagIcon()
    local id=self:GetBagID()
    if ContainerFrame_IsBackpack(id) then return [[Interface\Icons\ui-hud-actionbar-bag]] end
    if id==Enum.BagIndex.Keyring then return [[Interface\ICONS\ui-hud-actionbar-keyring]] end
    return GetInventoryItemTexture("player",C_Container.ContainerIDToInventoryID(id))
end
function bag:ShouldUseBagIconForEmptySlot() return self:IsCombined() end
function bag:GetItemButtonBackgroundTexture()
    return self:ShouldUseBagIconForEmptySlot() and "bags-item-slot-blank" or "bags-item-slot64",true
end
function bag:SetAppearanceToEmptyBagSlot()
    local show=self:ShouldUseBagIconForEmptySlot()
    self.EmptyBagIcon:SetShown(show)
    if show then
        self.EmptyBagIcon:SetTexture(self:GetBagIcon())
        self.EmptyBagIcon:SetVertexColor(EMPTY_BAG_SLOT_EFFECT_COLOR:GetRGBA())
        self.EmptyBagIcon:SetDesaturation(1)
    end
    self:SetItemButtonTexture(nil)
end
function bag:SyncAppearanceWithHasItem()
    if self:HasItem() then self.EmptyBagIcon:Hide() else self:SetAppearanceToEmptyBagSlot() end
end
function bag:SetHasItem(value) self.hasItem=value and 1 or nil end
function bag:HasItem() return self.hasItem end
function bag:SetReadable(value) self.readable=value end
function bag:IsReadable() return self.readable end
function bag:UpdateCooldown(hasItem)
    self:SetHasItem(hasItem)
    if hasItem then cooldown(self,true,C_Container.GetContainerItemCooldown(self:GetBagID(),self:GetID()))
    else self.Cooldown:Hide() end
end
function bag:CheckUpdateTooltip(owner)
    if self~=owner then return end
    if self:HasItem() then self:UpdateTooltip() else GameTooltip:Hide() end
end
function bag:SetIsExtended(value) self.isExtended=value end
function bag:IsExtended() return not not self.isExtended end
function bag:UpdateExtended()
    local before=self:IsExtended()
    local slot,id=self:GetSlotAndBagID()
    local _,current=ContainerFrame_GetContainerNumSlots(id)
    self:SetIsExtended(slot>current)
    if before==self:IsExtended() then return end
    if self:IsExtended() and not self.extendedFrame then
        self.extendedFrame=CreateFrame("FRAME",nil,self,"ContainerFrameExtendedItemButtonTemplate")
        self.extendedFrame:SetAllPoints(self)
    end
    if self.extendedFrame then self.extendedFrame:SetShown(self:IsExtended()) end
    self:EnableMouse(not self:IsExtended())
end
bind("ContainerFrameItemButtonMixin",bag,{GetBagID=true,ShouldUseBagIconForEmptySlot=true})

local item={}
function item:OnLoad()
    self:RegisterForDrag("LeftButton")
    self:RegisterForClicks("LeftButtonUp","RightButtonUp")
end
function item:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetBagItem(self:GetBankTabID(),self:GetContainerSlotID())
    if IsModifiedClick("DRESSUP") then ShowInspectCursor() end
    self:SetScript("OnUpdate",BankPanelItemButtonMixin.OnUpdate)
end
function item:OnLeave() GameTooltip_Hide(); ResetCursor(); self:SetScript("OnUpdate",nil) end
function item:OnUpdate()
    if GameTooltip:IsOwned(self) then
        if IsModifiedClick("DRESSUP") then ShowInspectCursor() else ResetCursor() end
    end
end
function item:SetBankTabID(id) self.bankTabID=id end
function item:GetBankTabID() return self.bankTabID end
function item:SetBankType(kind) self.bankType=kind end
function item:GetBankType() return self.bankType end
function item:SetContainerSlotID(slot) self.containerSlotID=slot end
function item:GetContainerSlotID() return self.containerSlotID end
function item:InitItemLocation() self.itemLocation=ItemLocation:CreateFromBagAndSlot(self:GetBankTabID(),self:GetContainerSlotID()) end
function item:GetItemLocation() return self.itemLocation end
function item:GetItemContextMatchResult()
    if not self.isInitialized then return ItemButtonUtil.ItemContextMatchResult.DoesNotApply end
    return ItemButtonUtil.GetItemContextMatchResultForItem(self:GetItemLocation())
end
function item:Init(kind,id,slot)
    self:SetBankType(kind)
    self:UpdateVisualsForBankType()
    self:SetBankTabID(id)
    self:SetContainerSlotID(slot)
    self:InitItemLocation()
    self.isInitialized=true
    self:Refresh()
end
function item:RefreshItemInfo()
    self.itemInfo=C_Container.GetContainerItemInfo(self:GetBankTabID(),self:GetContainerSlotID())
end
function item:RefreshQuestItemInfo()
    self.questItemInfo=C_Container.GetContainerItemQuestInfo(self:GetBankTabID(),self:GetContainerSlotID())
end
function item:UpdateLocked() SetItemButtonDesaturated(self,self.itemInfo and self.itemInfo.isLocked) end
function item:UpdateCooldown()
    cooldown(self,false,C_Container.GetContainerItemCooldown(self:GetBankTabID(),self:GetContainerSlotID()))
end
function item:Refresh()
    self:RefreshItemInfo()
    self:RefreshQuestItemInfo()
    local q,info=self.questItemInfo,self.itemInfo
    quest(self,q.isQuestItem,q.questID,q.isActive)
    if info then self.icon:SetTexture(info.iconFileID) end
    self.icon:SetShown(info~=nil)
    SetItemButtonCount(self,info and info.stackCount or 0)
    self:UpdateItemContextMatching()
    self:SetMatchesSearch(not (info and info.isFiltered))
    SetItemButtonQuality(self,info and info.quality,info and info.itemID,false,info and info.isBound)
    self:UpdateLocked()
    self:UpdateCooldown()
end
function item:UpdateVisualsForBankType() self:UpdateBackgroundForBankType() end
function item:UpdateBackgroundForBankType()
    local bg=self.Background
    bg:ClearAllPoints()
    if self.bankType==Enum.BankType.Account then
        bg:SetPoint("TOPLEFT",-6,5)
        bg:SetPoint("BOTTOMRIGHT",6,-7)
        bg:SetAtlas("warband-bank-slot",false)
    else
        bg:SetPoint("TOPLEFT")
        bg:SetPoint("BOTTOMRIGHT")
        bg:SetAtlas(self.characterBankBackgroundAtlas or "bags-item-slot64",false)
    end
end
bind("BankPanelItemButtonMixin",item)

local sys,tab,panel={},{},{}
function sys:GetBankPanel() return BankPanel end
function sys:GetBankTabSettingsMenu() return self:GetBankPanel().TabSettingsMenu end
function sys:GetActiveBankType() return self:GetBankPanel():GetActiveBankType() end
function sys:IsActiveBankTypeLocked() return self:GetBankPanel():IsBankTypeLocked() end
bind("BankPanelSystemMixin",sys)
for key,fn in pairs(sys) do tab[key]=fn end
function tab:OnEvent(event) if event=="INVENTORY_SEARCH_UPDATE" then self:RefreshSearchOverlay() end end
function tab:OnNewBankTabSelected() self:RefreshVisuals() end
function tab:RefreshVisuals()
    local enabled=self:IsEnabled()
    self.Icon:SetDesaturated(not enabled)
    self.SelectedTexture:SetShown(enabled and self:IsSelected())
    self:RefreshSearchOverlay()
end
function tab:RefreshSearchOverlay()
    local id=self.tabData.ID
    self.SearchOverlay:SetShown(id and not self:IsPurchaseTab() and C_Container.IsContainerFiltered(id))
end
function tab:Init(data)
    if not data then return end
    self.tabData=data
    if self:IsPurchaseTab() then self.Icon:SetAtlas("Garr_Building-AddFollowerPlus",true)
    else self.Icon:SetTexture(data.icon or QUESTION_MARK_ICON) end
    self:RefreshVisuals()
end
function tab:IsSelected() return self.tabData.ID==self:GetBankPanel():GetSelectedTabID() end
function tab:SetEnabledState(value) self:SetEnabled(value); self:RefreshVisuals() end
function tab:IsPurchaseTab() return self.tabData.ID==-1 end
bind("BankPanelTabMixin",tab)

function panel:GetBankContainerFrame() return BankFrame end
function panel:MarkDirty() self.isDirty=true; self:SetScript("OnUpdate",self.OnUpdate) end
function panel:Clean()
    if not self.isDirty then return end
    if self.itemButtonPool:GetNumActive()>0 then self:RefreshAllItemsForSelectedTab()
    else self:GenerateItemSlotsForSelectedTab() end
    self.isDirty=false
    self:SetScript("OnUpdate",nil)
end
function panel:OnUpdate() self:Clean() end
function panel:GetActiveBankType() return self.bankType end
function panel:IsBankTypeLocked() return C_Bank.FetchBankLockedReason(self.bankType)~=nil end
function panel:ShouldShowLockPrompt() return self:IsBankTypeLocked() end
function panel:ShouldShowPurchasePrompt()
    return self.PurchaseTab and self.PurchaseTab:IsSelected() and C_Bank.CanPurchaseBankTab(self.bankType)
end
function panel:SetHeaderEnabled(enable)
    if self.Header then
        self.Header:SetShown(enable)
        if enable then self:RefreshHeaderText() end
    end
end
function panel:RefreshHeaderText()
    if self.Header then
        local data=self:GetTabData(self.selectedTabID)
        self.Header.Text:SetText(data and data.name or "")
    end
end
function panel:HideAllPrompts() for _,prompt in ipairs(self.Prompts) do prompt:Hide() end end
function panel:SetMoneyFrameEnabled(enable) self.MoneyFrame:SetEnabled(enable) end
function panel:SetItemDisplayEnabled(enable)
    if not enable then self.itemButtonPool:ReleaseAll() end
    if self.AutoDepositFrame then
        local active=enable and C_Bank.DoesBankTypeSupportAutoDeposit(self.bankType)
        self.AutoDepositFrame:SetEnabled(active)
        self.AutoDepositFrame:SetShown(active)
    end
end
local function prompt(self,frame)
    self.TabSettingsMenu:Hide()
    self:SetHeaderEnabled(false)
    self:SetItemDisplayEnabled(false)
    self:SetMoneyFrameEnabled(false)
    frame:Show()
end
function panel:ShowLockPrompt() prompt(self,self.LockPrompt) end
function panel:ShowPurchasePrompt()
    if C_Bank.ShouldUsePlayerBagsInBank() and self:GetActiveBankType()==Enum.BankType.Character then return end
    prompt(self,self.PurchasePrompt)
end
function panel:InitializePurchaseTab()
    if self.PurchaseTab then self.PurchaseTab:Init({ID=-1,bankType=self.bankType}) end
end
function panel:SelectTab(id)
    if self.selectedTabID~=id then
        self.selectedTabID=id
        self:TriggerEvent(BankPanelMixin.Event.NewBankTabSelected,id)
    end
end
function panel:OnBankTabClicked(id) self:SelectTab(id) end
function panel:GetSelectedTabID() return self.selectedTabID end
function panel:GetTabData(id)
    for _,data in ipairs(self.purchasedBankTabData or {}) do if data.ID==id then return data end end
end
function panel:GetSelectedTabData() return self:GetTabData(self.selectedTabID) end
function panel:FetchPurchasedBankTabData()
    self.purchasedBankTabData=C_Bank.FetchPurchasedBankTabData(self.bankType)
end
function panel:SelectFirstAvailableTab()
    if self.purchasedBankTabData and #self.purchasedBankTabData>0 then self:SelectTab(self.purchasedBankTabData[1].ID)
    elseif C_Bank.CanPurchaseBankTab(self.bankType) then self:SelectTab(-1) end
end
function panel:GetTotalSlotsInAllTabs()
    local count=0
    for _,data in ipairs(self.purchasedBankTabData) do count=count+C_Container.GetContainerNumSlots(data.ID) end
    return count
end
function panel:GetMaximumTotalSlotsPerPage() return self.maximumTotalSlotsPerPage or 96 end
function panel:EnumerateValidItems() return self.itemButtonPool:EnumerateActive() end
function panel:RefreshAllItemsForSelectedTab()
    for b in self:EnumerateValidItems() do b:Refresh() end
end
function panel:FindItemButtonByBankTabAndContainerSlotID(id,slot)
    for b in self:EnumerateValidItems() do
        if b:GetBankTabID()==id and b:GetContainerSlotID()==slot then return b end
    end
end
function panel:ToggleButtonGlowForItemsOfBankBag(id,show)
    for b in self:EnumerateValidItems() do if b:GetBankTabID()==id then b.BagIndicator:SetShown(show) end end
end
function panel:UpdateSearchResults()
    for b in self:EnumerateValidItems() do
        local info=C_Container.GetContainerItemInfo(b:GetBankTabID(),b:GetContainerSlotID())
        b:SetMatchesSearch(not (info and info.isFiltered))
    end
end
bind("BankPanelMixin",panel)
