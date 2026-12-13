-- Level 9. Blizzard_UIPanels_Game MerchantFrame.lua.
local st,installed,era=...
local api={}
local function footer()
    if not era and MerchantFrame.footer then MerchantFrame.footer:Refresh() end
end
function api.MerchantFrame_MerchantShow()
    ShowUIPanel(MerchantFrame)
    if not MerchantFrame:IsShown() then CloseMerchant() return end
    MerchantFrame.page=1
    MerchantFrame_UpdateCurrencies()
    MerchantFrame_Update()
end
function api.MerchantFrame_MerchantClosed()
    if not era then MerchantFrame:UnregisterEvent("CURRENCY_DISPLAY_UPDATE") end
    StaticPopup_Hide("CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL")
    HideUIPanel(MerchantFrame)
end
function api.MerchantFrame_OnEvent(self,event,item,reason)
    if event=="MERCHANT_UPDATE" then self.update=true
    elseif event=="PLAYER_MONEY" or not era and (event=="GUILDBANK_UPDATE_MONEY" or event=="GUILDBANK_UPDATE_WITHDRAWMONEY") then
        MerchantFrame_UpdateCanRepairAll()
        MerchantFrame_UpdateRepairButtons()
    elseif event=="CURRENCY_DISPLAY_UPDATE" or not era and event=="BAG_UPDATE" then
        MerchantFrame_UpdateCurrencyAmounts()
        if not era then MerchantFrame_Update() end
    elseif event=="HEIRLOOMS_UPDATED" and item and reason=="NEW" or not era and event=="UNIT_INVENTORY_CHANGED" then
        MerchantFrame_Update()
    elseif event=="MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL" then StaticPopup_Show("CONFIRM_MERCHANT_TRADE_TIMER_REMOVAL",item)
    elseif event=="GET_ITEM_INFO_RECEIVED" then MerchantFrame_UpdateItemQualityBorders(self) end
end
function api.MerchantFrame_OnUpdate(self)
    if self.update==true then
        self.update=false
        if self:IsVisible() then MerchantFrame_Update() end
    end
    if MerchantFrame.itemHover then
        if IsModifiedClick("DRESSUP") then ShowInspectCursor()
        else SetCursor(CanAffordMerchantItem(MerchantFrame.itemHover)==false and "BUY_ERROR_CURSOR" or "BUY_CURSOR") end
    end
    if MerchantRepairItemButton:IsShown() then
        if InRepairMode() then MerchantRepairItemButton:LockHighlight() else MerchantRepairItemButton:UnlockHighlight() end
    end
end
function api.MerchantFrame_OnShow(self)
    if era then OpenAllBags(self) ContainerFrame_UpdateAll() else OpenAllBags(self,true) end
    MerchantFrame_UpdateCanRepairAll()
    if not era then MerchantFrame_UpdateGuildBankRepair() end
    PanelTemplates_SetTab(MerchantFrame,1)
    if not era then ResetSetMerchantFilter() MerchantFrame.FilterDropdown:Update() end
    MerchantFrame_Update()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
end
function api.MerchantFrame_OnHide(self)
    CloseMerchant()
    if era then CloseAllBags(self) else CloseAllBags(self,true) end
    ResetCursor()
    if not era and InputUtil.IsGamepadUIEnabled() then SmartNavigation:ClearOverrideIconAtlas() end
    StaticPopup_Hide("CONFIRM_PURCHASE_TOKEN_ITEM")
    if not era then StaticPopup_Hide("CONFIRM_PURCHASE_ITEM_DELAYED") end
    StaticPopup_Hide("CONFIRM_REFUND_TOKEN_ITEM")
    StaticPopup_Hide("CONFIRM_REFUND_MAX_HONOR")
    StaticPopup_Hide("CONFIRM_REFUND_MAX_ARENA_POINTS")
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
end
function api.MerchantFrame_CloseStackSplitFrame()
    if not StackSplitFrame:IsShown() then return end
    for i=1,12 do
        if StackSplitFrame.owner==_G["MerchantItem"..i.."ItemButton"] then
            if era then StackSplitFrameCancel_Click() else StackSplitCancelButton_OnClick() end
            return
        end
    end
end
local function turn(step,button,indicator)
    if not era and (not (button:IsShown() or indicator:IsShown()) or not button:IsEnabled()) then return end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    MerchantFrame.page=MerchantFrame.page+step
    MerchantFrame_CloseStackSplitFrame()
    MerchantFrame_Update()
end
function api.MerchantPrevPageButton_OnClick() turn(-1,MerchantPrevPageButton,not era and MerchantPageTurnIndicatorLeft) end
function api.MerchantNextPageButton_OnClick() turn(1,MerchantNextPageButton,not era and MerchantPageTurnIndicatorRight) end
function api.MerchantFrame_OnMouseWheel(_,value)
    local b=value>0 and MerchantPrevPageButton or MerchantNextPageButton
    if era and not (b:IsShown() and b:IsEnabled()) then return end
    if value>0 then MerchantPrevPageButton_OnClick() else MerchantNextPageButton_OnClick() end
end
local function tab()
    if MerchantFrame.lastTab~=MerchantFrame.selectedTab then
        MerchantFrame_CloseStackSplitFrame()
        MerchantFrame.lastTab=MerchantFrame.selectedTab
    end
end
function api.MerchantFrame_Update()
    if era then tab()
    else
        local disabled=C_GameRules.IsGameRuleActive(Enum.GameRule.MerchantFilterDisabled)
        MerchantFrame.FilterDropdown:SetShown(not disabled)
        if not disabled then MerchantFrame.FilterDropdown:Update() end
    end
    if MerchantFrame.selectedTab==1 then MerchantFrame_UpdateMerchantInfo() else MerchantFrame_UpdateBuybackInfo() end
    if not era then
        tab()
        local junk=C_MerchantFrame.GetNumJunkItems()>0
        MerchantSellAllJunkButton.Icon:SetDesaturated(not junk)
        MerchantSellAllJunkButton:SetEnabled(junk)
        footer()
    end
end
local quality="GET_ITEM_INFO_RECEIVED"
function api.MerchantFrame_RegisterForQualityUpdates()
    if not MerchantFrame:IsEventRegistered(quality) then MerchantFrame:RegisterEvent(quality) end
end
function api.MerchantFrame_UnregisterForQualityUpdates()
    if MerchantFrame:IsEventRegistered(quality) then MerchantFrame:UnregisterEvent(quality) end
end
function api.MerchantFrame_UpdateItemQualityBorders()
    MerchantFrame_UnregisterForQualityUpdates()
    local shop=MerchantFrame.selectedTab==1
    local offset=shop and (MerchantFrame.page-1)*10 or 0
    local count=shop and GetMerchantNumItems() or GetNumBuybackItems()
    local link=shop and GetMerchantItemLink or GetBuybackItemLink
    for i=1,math.min(shop and 10 or 12,count-offset) do
        MerchantFrameItem_UpdateQuality(_G["MerchantItem"..i],(link(i+offset)))
    end
end
function api.MerchantFrame_ConfirmHighCostItem(b,n)
    MerchantFrame.itemIndex,MerchantFrame.count,MerchantFrame.price=b:GetID(),n or 1,b.price
    StaticPopup_Show("CONFIRM_HIGH_COST_ITEM",b.link)
end
local function buy(b,n) if n>0 then BuyMerchantItem(b:GetID(),n) end end
local function button(b)
    b:RegisterForClicks("LeftButtonUp","RightButtonUp")
    b:RegisterForDrag("LeftButton")
end
function api.MerchantItemBuybackButton_OnLoad(b)
    b:RegisterEvent("MERCHANT_UPDATE")
    button(b)
    b.SplitStack=buy
    if not era then b:SetItemButtonScale(0.65) end
end
function api.MerchantItemButton_OnLoad(b)
    button(b)
    function b:SplitStack(n)
        if self.extendedCost or self.showNonrefundablePrompt then MerchantFrame_ConfirmExtendedItemCost(self,n)
        else buy(self,n) end
    end
    b.UpdateTooltip=MerchantItemButton_OnEnter
end
function api.MerchantItemButton_OnClick(b,key)
    local f=MerchantFrame
    f.extendedCost,f.highPrice=nil,nil
    if f.selectedTab~=1 then BuybackItem(b:GetID()) return end
    if key=="LeftButton" then
        if f.refundItem and ContainerFrame_GetExtendedPriceString(f.refundItem,f.refundItemEquipped) then return end
        PickupMerchantItem(b:GetID())
        if b.extendedCost or b.showNonrefundablePrompt then f.extendedCost=b
        elseif b.price and b.price>=1500000 then f.highPrice=b end
    elseif b.extendedCost or b.showNonrefundablePrompt then MerchantFrame_ConfirmExtendedItemCost(b)
    elseif b.price and b.price>=1500000 then MerchantFrame_ConfirmHighCostItem(b)
    else BuyMerchantItem(b:GetID()) end
end
function api.MerchantItemButton_OnEnter(b)
    GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
    if MerchantFrame.selectedTab==1 then
        GameTooltip:SetMerchantItem(b:GetID())
        GameTooltip_ShowCompareItem(GameTooltip)
        MerchantFrame.itemHover=b:GetID()
    else
        GameTooltip:SetBuybackItem(b:GetID())
        if IsModifiedClick("DRESSUP") and b.hasItem then ShowInspectCursor() else ShowBuybackSellCursor(b:GetID()) end
    end
    footer()
end
local function stacks(b)
    local id=b:GetID()
    local max=GetMerchantItemMaxStack(id)
    local price,size,extended
    if era then
        local _,_,p,s,_,_,_,e=GetMerchantItemInfo(id)
        price,size,extended=p,s,e
    else
        local info=C_MerchantFrame.GetItemInfo(id)
        price,size,extended=info.price,info.stackCount,info.hasExtendedCost
    end
    local limit=price and price>0 and math.floor(GetMoney()/(price/size)) or max
    if extended then
        GetMerchantItemCostInfo(id)
        for i=1,3 do
            local _,value,link,currency=GetMerchantItemCostItem(id,i)
            if link and not currency then limit=math.min(limit,math.floor(C_Item.GetItemCount(link,false,false,true)/(value/size))) end
        end
    end
    if max<=1 then return end
    if era then OpenStackSplitFrame(math.min(max,limit),b,"BOTTOMLEFT","TOPLEFT",size)
    else StackSplitFrame:OpenStackSplitFrame(math.min(max,limit),b,"BOTTOMLEFT","TOPLEFT",size) end
end
function api.MerchantItemButton_OnModifiedClick(b)
    if MerchantFrame.selectedTab~=1 then HandleModifiedItemClick(GetBuybackItemLink(b:GetID()))
    elseif not HandleModifiedItemClick(GetMerchantItemLink(b:GetID())) and IsModifiedClick("SPLITSTACK") then
        if era then stacks(b) else MerchantItemButton_BuyMultipleStacks(b) end
    end
end
function api.MerchantFrame_ShowCurrencyTooltip(b)
    GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
    GameTooltip:SetCurrencyByID(b.currencyID)
end
function api.MerchantFrame_UpdateCurrencyAmounts()
    for i=1,6 do
        local b=_G["MerchantToken"..i]
        if not b then return end
        if not era then MerchantFrame_UpdateCurrencyButton(b)
        elseif b.currencyID then
            local count=C_CurrencyInfo.GetCurrencyInfo(b.currencyID).quantity
            b.count:SetText(count<=99999 and count or "*")
        end
    end
end
function api.MerchantFrame_UpdateAltCurrency(index,slot,afford)
    local name="MerchantItem"..slot.."AltCurrencyFrameItem"
    local used,width=0,0
    if GetMerchantItemCostInfo(index)>0 then
        for i=1,3 do
            local texture,value,link=GetMerchantItemCostItem(index,i)
            if texture then
                used=used+1
                local b=_G[name..used]
                b.index,b.item,b.itemLink=index,i,link
                AltCurrencyFrame_Update(name..used,texture,value,afford)
                width=width+b:GetWidth()+(used>1 and 4 or 0)
                b:Show()
            end
        end
    end
    for i=used+1,3 do _G[name..i]:Hide() end
    return width
end
if not era then
    api.MerchantItemButton_BuyMultipleStacks=stacks
    function api.MerchantFrame_UpdateCurrencyButton(b)
        if not b.currencyID then return end
        local n=C_CurrencyInfo.GetCurrencyInfo(b.currencyID).quantity
        local wide=n>99999 and MerchantFrame.numCurrencies==1
        b.Count:SetText(n>99999 and not wide and "*" or n)
        b:SetWidth(wide and 100 or 50)
    end
end
function api.MerchantFrame_UpdateCanRepairAll()
    local b=MerchantRepairAllButton
    local icon
    if era then icon=MerchantRepairAllIcon else icon=b.Icon end
    if icon then
        local _,can=GetRepairAllCost()
        if era then SetDesaturation(icon,not can) else icon:SetDesaturated(not can) end
        if can then b:Enable() else b:Disable() end
    end
    footer()
end
function api.MerchantFrame_UpdateRepairButtons()
    local all,item=MerchantRepairAllButton,MerchantRepairItemButton
    if (not era or MerchantFrame.selectedTab==1) and CanMerchantRepair() then
        all:SetSize(36,36)
        item:SetSize(36,36)
        if era then
            item:SetPoint("RIGHT",all,"LEFT",-2,0)
            all:SetPoint("BOTTOMRIGHT",MerchantFrame,"BOTTOMLEFT",160,32)
            MerchantRepairText:ClearAllPoints()
            MerchantRepairText:SetPoint("BOTTOMLEFT",MerchantFrame,"BOTTOMLEFT",14,45)
            MerchantRepairText:Show()
        else
            local guild=CanGuildBankRepair()
            all:SetPoint("BOTTOMRIGHT",MerchantFrame,"BOTTOMLEFT",guild and 96 or 118,33)
            item:SetPoint("RIGHT",all,"LEFT",guild and -9 or -8,0)
            MerchantSellAllJunkButton:SetPoint("RIGHT",all,"LEFT",guild and 128 or 80,0)
            MerchantGuildBankRepairButton:SetShown(guild)
            if guild then MerchantFrame_UpdateGuildBankRepair() end
        end
        all:Show()
        item:Show()
        MerchantFrame_UpdateCanRepairAll()
    else
        all:Hide()
        item:Hide()
        if era then MerchantRepairText:Hide()
        else
            MerchantGuildBankRepairButton:Hide()
            MerchantSellAllJunkButton:SetPoint("BOTTOMRIGHT",MerchantFrame,"BOTTOMRIGHT",-148,33)
        end
    end
    footer()
end
if not era then
    function api.MerchantFrame_OnSellAllJunkButtonConfirmed()
        C_MerchantFrame.SellAllJunkItems()
        EventRegistry:TriggerEvent("MerchantFrame.SellAllJunkButtonConfirmed")
    end
    function api.MerchantFrame_OnSellAllJunkButtonClicked()
        GameTooltip:Hide()
        StaticPopup_ShowCustomGenericConfirmation({text=SELL_ALL_JUNK_ITEMS_POPUP,callback=MerchantFrame_OnSellAllJunkButtonConfirmed})
        EventRegistry:TriggerEvent("MerchantFrame.SellAllJunkButtonClicked")
    end
    function api.MerchantFrameItem_UpdateQuality(self,link,bound)
        local q=link and select(3,C_Item.GetItemInfo(link)) or nil
        local color=q and ColorManager.GetColorDataForItemQuality(q) or NORMAL_FONT_COLOR
        self.Name:SetTextColor(color.r,color.g,color.b)
        if not q then MerchantFrame_RegisterForQualityUpdates() end
        self.ItemButton:SetItemButtonQuality(q,link,false,bound)
    end
    function api.MerchantFrame_InitializeGamepad()
        MerchantFrameCloseButton:Hide()
        MerchantNextPageButton:Hide()
        MerchantPrevPageButton:Hide()
    end
    function api.MerchantFrame_UninitializeGamepad()
        MerchantFrameCloseButton:Show()
        MerchantNextPageButton:Show()
        MerchantPrevPageButton:Show()
        MerchantPageTurnIndicatorLeft:Hide()
        MerchantPageTurnIndicatorRight:Hide()
    end
    function api.MerchantFrame_GetLimitedCurrencyItemInfo(link)
        local name,icon,n,max,total=C_Item.GetLimitedCurrencyItemInfo(link)
        if not name then return nil end
        return {name=name,iconFileID=icon,quantity=n,maxQuantity=max,totalEarned=total}
    end
    function api.MerchantFrame_GetProductInfo(b)
        local name,link,q
        if b.link then name,link,q=C_Item.GetItemInfo(b.link) end
        local r,g,blue=C_Item.GetItemQualityColor(name and q or 1)
        local specs={}
        if name then specs=C_Item.GetItemSpecInfo(b.link) end
        return {texture=b.texture,name=name or b.name,color={r,g,blue,1},link=b.link,index=b:GetID()},specs
    end
    function api.MerchantFrame_ConfirmLimitedCurrencyPurchase(b,currency,n,cost)
        local icon=CreateTextureMarkup(currency.iconFileID,64,64,16,16,0,1,0,1,0,0)
        local name=currency.name
        local text=icon..cost.." "..name
        local left=currency.maxQuantity-(currency.totalEarned-currency.quantity)-cost
        local data=MerchantFrame_GetProductInfo(b)
        data.count=n
        data.confirmationText=left<=0 and LIMITED_CURRENCY_PURCHASE_FINAL:format(name,name,text)
            or LIMITED_CURRENCY_PURCHASE:format(text,left,name,text)
        StaticPopup_Show("CONFIRM_PURCHASE_ITEM_DELAYED",nil,nil,data)
    end
    function api.MerchantBuyBackButton_OnEnter(b)
        MerchantBuyBackItem.itemHover=b:GetID()
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:SetBuybackItem(GetNumBuybackItems())
    end
    function api.MerchantBuyBackButton_OnLeave()
        GameTooltip_HideResetCursor()
        MerchantBuyBackItem.itemHover=nil
    end
    function api.MerchantRepairItemButton_OnClick()
        if InRepairMode() then
            MerchantFrame:UnregisterEvent("PLAYER_MONEY")
            HideRepairCursor()
            if InputUtil.IsGamepadUIEnabled() then
                SmartNavigation:ClearOverrideIconAtlas()
                MerchantFrame.footer:Refresh()
                CharacterFrame:RefreshFooters()
            end
        else
            MerchantFrame:RegisterEvent("PLAYER_MONEY")
            ShowRepairCursor()
            if InputUtil.IsGamepadUIEnabled() then
                SmartNavigation:SetOverrideIconAtlas("gamepad-repairhammercursor-vendor")
                ToggleCharacter("PaperDollFrame",true)
                GamepadMode.FrameControlsManager:FocusFrame(CharacterFrame)
            end
        end
    end
    function api.MerchantFrame_RegisterTransitions(self)
        InputUtil.RegisterForInterfaceTransitions(self)
        InputUtil.RegisterGamepadSetup(self,GenerateClosure(MerchantFrame_SetupGamepad,self))
        InputUtil.RegisterGamepadInit(self,GenerateClosure(MerchantFrame_InitializeGamepad,self))
        InputUtil.RegisterGamepadUninit(self,GenerateClosure(MerchantFrame_UninitializeGamepad,self))
    end
end
for key,fn in pairs(api) do
    if st.generated[key] and _G[key]==st.generated[key] or st.installedFrom[key]=="fake_blizzard.lua (nothing)" then
        _G[key],st.generated[key],st.installedFrom[key]=fn,nil,"fake_merchantcontrols.lua"
        installed[#installed+1]=key
    end
end
