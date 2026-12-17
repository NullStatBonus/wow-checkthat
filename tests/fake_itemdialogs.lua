-- GameDialogDefs (shared, Classic and Mainline), BankFrameTemplates and Camelot BankFrame.
local st,installed,era=...
if not rawget(_G,"StaticPopupDialogs") then return end
local function define(key,fields)
    local row=StaticPopupDialogs[key]
    if not row then return end
    fields.text=fields.text or _G[key]
    fields.button1,fields.button2=fields.button1 or YES,fields.button2 or NO
    fields.timeout=0
    if key~="BACKPACK_INCREASE_SIZE" then fields.hideOnEscape=1 end
    for field,value in pairs(fields) do
        if type(value)=="function" then
            local path="StaticPopupDialogs."..key.."."..field
            -- The private MoneyFrame_Update cannot render the fixture's money frame.
            local money=fields.hasMoneyFrame and field=="OnShow"
            local generated=st.generated[path]
            if generated and (row[field]==generated or money) or money and st.installedFrom[path]=="blizzard-ui" then
                row[field]=value
                st.generated[path],st.installedFrom[path]=nil,"fake_itemdialogs.lua"
                if generated then installed[#installed+1]=path end
            end
        elseif row[field]==nil then row[field]=value end
    end
end
define("BACKPACK_INCREASE_SIZE",{text=BACKPACK_AUTHENTICATOR_DIALOG_DESCRIPTION,button1=ACTIVATE,button2=CANCEL,
    wide=true,whileDead=0,OnAccept=function() LoadURLIndex(41) end,
    OnHide=era and function() ContainerFrame_SetBackpackForceExtended(false) end or nil})
define("CONFIM_BEFORE_USE",{text=CONFIRM_ITEM_USE,button1=OKAY,button2=CANCEL,exclusive=1,
    OnAccept=function() C_Item.ConfirmOnUse() end})
local function selectPower(_,data) data.SelectPower() end
define("CONFIRM_AZERITE_EMPOWERED_BIND",{text=AZERITE_EMPOWERED_BIND_NO_DROP,button1=OKAY,button2=CANCEL,
    exclusive=1,showAlert=1,OnAccept=selectPower})
define("CONFIRM_AZERITE_EMPOWERED_SELECT_POWER",{text=AZERITE_EMPOWERED_SELECT_POWER,button1=OKAY,button2=CANCEL,
    exclusive=1,OnAccept=selectPower})
local function reforge(_,data)
    PlaySound(SOUNDKIT.UI_80_AZERITEARMOR_REFORGE)
    C_AzeriteEmpoweredItem.ConfirmAzeriteEmpoweredItemRespec(data.empoweredItemLocation)
end
define("CONFIRM_AZERITE_EMPOWERED_RESPEC",{text=CONFIRM_AZERITE_EMPOWERED_ITEM_RESPEC,
    exclusive=1,showAlert=1,hasMoneyFrame=1,OnAccept=reforge,
    OnShow=function(d,data) MoneyFrame_Update(d.MoneyFrame,data.respecCost) end})
if era then
    define("CONFIRM_UPGRADE_ITEM",{hasItemFrame=1,
        OnAccept=function() C_ItemUpgrade.UpgradeItem(1) PlaySound(SOUNDKIT.UI_REFORGING_REFORGE) end,
        OnCancel=function() ItemUpgradeFrame:Update() end})
    return
end
define("CONFIRM_UPGRADE_ITEM",{text="",hasItemFrame=1,compactItemFrame=true,
    OnAccept=function() ItemUpgradeFrame:OnConfirm() end,
    OnCancel=function() ItemUpgradeFrame:UpdateUpgradeItemInfo() end,
    OnShow=function(d,data)
        d:SetText((data.isItemBound and CONFIRM_UPGRADE_ITEM or CONFIRM_UPGRADE_ITEM_BIND):format(data.costString))
    end})
define("CONFIRM_PURCHASE_ITEM_DELAYED",{text="",hasItemFrame=1,showAlert=1,acceptDelay=5,
    OnAccept=function() BuyMerchantItem(MerchantFrame.itemIndex,MerchantFrame.count) end,
    OnShow=function(d,data) d:SetText(data.confirmationText) end})
define("BIND_SOCKET",{text=ACTION_WILL_BIND_ITEM,button1=OKAY,button2=CANCEL,exclusive=1,showAlert=1,
    OnAccept=function() C_ItemSocketInfo.CompleteSocketing() end})
define("REPLACE_TRADESKILL_ENCHANT",{text=REPLACE_ENCHANT,exclusive=1,showAlert=1,
    OnAccept=function() C_Item.ReplaceTradeskillEnchant() end})
for _,key in ipairs({"CONFIRM_GLYPH_PLACEMENT","CONFIRM_GLYPH_REMOVAL"}) do
    define(key,{text="",exclusive=1,OnAccept=function(_,data) AttachGlyphToSpell(data.id) end,
        OnShow=function(d,data)
            if key=="CONFIRM_GLYPH_PLACEMENT" then d:SetFormattedText(CONFIRM_GLYPH_PLACEMENT_NO_COST,data.name,data.currentName)
            else d:SetFormattedText(CONFIRM_GLYPH_REMOVAL,data.name) end
        end})
end
local function clear(d)
    ChatFrameUtil.FocusActiveWindow()
    d:GetEditBox():SetText("")
end
local function disable(d)
    d:GetButton1():Disable()
    d:GetButton2():Enable()
end
define("CONFIRM_AZERITE_EMPOWERED_RESPEC_EXPENSIVE",{text=CONFIRM_AZERITE_EMPOWERED_ITEM_RESPEC_EXPENSIVE,
    exclusive=1,showAlert=1,hasEditBox=1,maxLetters=32,OnAccept=reforge,OnHide=clear,
    OnShow=function(d) disable(d) d:GetEditBox():SetFocus() end,
    EditBoxOnEnterPressed=function(box)
        local button=box:GetParent():GetButton1()
        if button:IsEnabled() then button:Click() end
    end,
    EditBoxOnTextChanged=function(box)
        StaticPopup_StandardConfirmationTextHandler(box,CONFIRM_AZERITE_EMPOWERED_RESPEC_STRING)
    end,
    EditBoxOnEscapePressed=function(box) StaticPopup_StandardEditBoxOnEscapePressed(box) end})
local function update(d)
    if not CursorHasItem() and not InputUtil.IsGamepadUIEnabled() then d:Hide() end
end
local function cancelConversion() ClearPendingBindConversionItem() end
define("CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM",{button1=ACCEPT,button2=CANCEL,exclusive=1,
    OnAccept=function() ConvertItemToBindToAccount() end,OnCancel=cancelConversion,OnHide=cancelConversion,OnUpdate=update})
local function hyperlink(d,link,_,region,left,bottom)
    GameTooltip:SetOwner(d,"ANCHOR_PRESERVE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT",region,"BOTTOMLEFT",left,bottom-30)
    GameTooltip:SetHyperlink(link)
end
local function hideTip() GameTooltip:Hide() end
define("DELETE_GOOD_ITEM",{OnHyperlinkEnter=hyperlink,OnHyperlinkLeave=hideTip,OnHyperlinkClick=hideTip})
for _,key in ipairs({"DELETE_GOOD_ITEM_GAMEPAD","DELETE_GOOD_QUEST_ITEM_GAMEPAD"}) do
    local normal=key=="DELETE_GOOD_ITEM_GAMEPAD"
    define(key,{whileDead=1,exclusive=1,showAlert=1,requiresConfirmation=1,OnUpdate=update,
        OnAccept=function(_,data)
            if data and data.itemGUID then C_Item.DeleteItem(data.itemGUID) else DeleteCursorItem() end
        end,
        OnCancel=function() ClearCursor() end,
        OnShow=function(d)
            if normal then
                local loc=C_Cursor.GetCursorItem()
                if loc and C_Item.DoesItemExist(loc) and C_AzeriteEmpoweredItem.IsAzeriteEmpoweredItem(loc) then
                    local msg=C_SpellBook.ContainsAnyDisenchantSpell() and DELETE_AZERITE_SCRAPPABLE_OR_DISENCHANTABLE_ITEM
                        or DELETE_AZERITE_SCRAPPABLE_ITEM
                    local icon=CreateTextureMarkup([[Interface\Icons\INV_AzeriteDebuff]],64,64,16,16,0,1,0,1,0,-2)
                    d:SetText(msg:format(d:GetTextFontString().text_arg1,icon))
                end
            end
            disable(d)
        end,
        OnHide=function(d)
            clear(d)
            MerchantFrame_ResetRefundItem()
            if normal and GameTooltip:GetOwner()==d then hideTip() end
        end,
        OnHyperlinkEnter=normal and hyperlink or nil,OnHyperlinkLeave=normal and hideTip or nil,
        OnHyperlinkClick=normal and hideTip or nil})
end
define("CONFIRM_BUY_BANK_TAB",{text=CONFIRM_BUY_BANK_SLOT,wide=true,wideText=true,hasMoneyFrame=1,
    OnAccept=function(_,data) C_Bank.PurchaseBankTab(data.bankType) end,
    OnShow=function(d,data)
        local tab=C_Bank.FetchNextPurchasableBankTabData(data.bankType)
        if tab then MoneyFrame_Update(d.MoneyFrame,tab.tabCost) end
    end})
for key,method in pairs({BANK_MONEY_WITHDRAW="WithdrawMoney",BANK_MONEY_DEPOSIT="DepositMoney"}) do
    local function transfer(d,data) C_Bank[method](data.bankType,MoneyInputFrame_GetCopper(d.MoneyInputFrame)) end
    define(key,{text=_G[key.."_PROMPT"],button1=ACCEPT,button2=CANCEL,hasMoneyInputFrame=1,OnAccept=transfer,
        OnHide=function(d) MoneyInputFrame_ResetMoney(d.MoneyInputFrame) end,
        EditBoxOnEnterPressed=function(box,data)
            local d=box:GetParent():GetParent()
            transfer(d,data)
            d:Hide()
        end})
end
define("ACCOUNT_BANK_DEPOSIT_ALL_NO_REFUND_CONFIRM",{button1=ACCEPT,button2=CANCEL,exclusive=1,
    OnAccept=function() C_Bank.AutoDepositItemsIntoBank(Enum.BankType.Account) end})
define("ACCOUNT_BANK_DEPOSIT_NO_REFUND_CONFIRM",{text=END_REFUND,button1=OKAY,button2=CANCEL,exclusive=1,
    OnCancel=function() ClearCursor() end,
    OnAccept=function(_,data)
        local bank,item,target=Enum.BankType.Account,data.itemToDeposit,data.targetItemLocation
        if BankFrame:GetActiveBankType()~=bank or not C_Bank.CanUseBank(bank) or not item then return end
        if target then
            local cursor=C_Cursor.GetCursorItem()
            if not cursor or C_Item.GetItemGUID(cursor)~=item:GetItemGUID() then return end
            local bag,slot=target:GetBagAndSlot()
            if bag and slot then C_Container.PickupContainerItem(bag,slot) end
        else
            local bag,slot=item:GetItemLocation():GetBagAndSlot()
            if bag and slot then C_Container.UseContainerItem(bag,slot,nil,bank,false) end
        end
    end})
