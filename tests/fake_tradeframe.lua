-- Blizzard_UIPanels_Game/{Classic,Mainline}/{TradeFrame,PetitionFrame}.lua and XML.
local st,installed,era=...
local g=_G
local function bind(path,fn,live)
    local name,key=path:match("^([^.]+)%.(.+)$")
    local t=name and g[name] or g
    key=key or path
    if st.generated[path] and t[key]==st.generated[path] or live and st.installedFrom[path]=="blizzard-ui" then
        t[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_tradeframe.lua"
        installed[#installed+1]=path
    end
end

bind("PetitionFrame_Update",function(frame)
    g.PetitionFrameSignButton:SetEnabled(g.CanSignPetition())
    local kind,title,_,max,owner,mine,min=g.GetPetitionInfo()
    g.PetitionFrameRequestButton:SetShown(mine)
    g.PetitionFrameSignButton:SetShown(not mine)
    g.PetitionFrameRenameButton:SetShown(mine)
    if kind=="guild" or kind=="arena" then
        local key=kind:upper().."_PETITION_"..(mine and "LEADER" or "MEMBER").."_INSTRUCTIONS"
        g.PetitionFrameInstructions:SetText(g[key])
    end
    if kind=="guild" or era and kind=="arena" then
        local guild=kind=="guild"
        g.PetitionFrameNpcNameText:SetFormattedText(guild and g.GUILD_CHARTER_TEMPLATE or g.ARENA_CHARTER_TEMPLATE,title)
        g.PetitionFrameCharterTitle:SetText(guild and g.GUILD_NAME or g.ARENA_TEAM)
        g.PetitionFrameCharterName:SetText(guild and title or title..", "..g.PVP_TEAMSIZE:format(min+1,min+1))
        g.PetitionFrameMasterTitle:SetText(guild and g.GUILD_RANK0_DESC or g.ARENA_TEAM_CAPTAIN)
        g.PetitionFrameMasterName:SetText(owner)
        g.PetitionFrameRenameButton:SetText(guild and g.RENAME_GUILD or g.RENAME_ARENA_TEAM)
    else g.PetitionFrameNpcNameText:SetText("Petition") end
    local count=g.GetNumPetitionNames()
    for i=1,frame.minSignatures or 0 do g["PetitionFrameMemberName"..i]:Hide() end
    for i=1,min do
        local row=g["PetitionFrameMemberName"..i]
        row:SetText(i<=count and g.GetPetitionNameInfo(i) or g.NOT_YET_SIGNED)
        if i==min then g.PetitionFrameInstructions:SetPoint("TOPLEFT",row:GetName(),"BOTTOMLEFT",0,-10) end
        row:Show()
    end
    frame.minSignatures,frame.petitionType=min,kind
    g.PetitionFrameRequestButton:SetEnabled(count<max)
end)
bind("PetitionFrameSignButton_OnClick",function()
    local data=not era and g.C_Reputation.GetGuildFactionData()
    if data and (data.reaction>4 or data.currentStanding>0) then g.StaticPopup_Show("CONFIRM_GUILD_CHARTER_SIGNATURE")
    else g.SignPetition() end
end)
if era then
    bind("PetitionFrameRenameButton_OnClick",function()
        local kind=g.PetitionFrame.petitionType
        if kind=="guild" then g.StaticPopup_Show("RENAME_GUILD")
        elseif kind=="arena" then g.StaticPopup_Show("RENAME_ARENA_TEAM") end
    end)
end

local trade,accept=g.TradeFrame,g.TradeFrameTradeButton
local popup,remove="TRADE_POTENTIAL_BIND_ENCHANT","TRADE_POTENTIAL_REMOVE_TRANSMOG"
-- The forbidden money frame is absent from the capture. Construct the XML
-- template only when trade code runs. Its named edit boxes matter on Era.
local function money()
    return g.TradePlayerInputMoneyFrame or g.CreateFrame("Frame","TradePlayerInputMoneyFrame",trade,"MoneyInputFrameTemplate")
end
local function event(frame,event,a,b)
    if event=="TRADE_SHOW" or event=="TRADE_UPDATE" then
        g.ShowUIPanel(frame,1)
        if not frame:IsShown() then g.CloseTrade(); return end
        g.TradeFrameTradeButton_Enable()
        if era then g.TradeFrame_Update() else g.TradeFrame_Update(frame) end
    elseif event=="GET_ITEM_INFO_RECEIVED" then
        if era then g.TradeFrame_Update() else g.TradeFrame_Update(frame) end
    elseif event=="TRADE_CLOSED" then
        g.HideUIPanel(frame)
        g.StaticPopup_Hide(popup)
        g.StaticPopup_Hide(remove)
    elseif event=="TRADE_TARGET_ITEM_CHANGED" then g.TradeFrame_UpdateTargetItem(a)
    elseif event=="TRADE_PLAYER_ITEM_CHANGED" then g.TradeFrame_UpdatePlayerItem(a)
    elseif event=="TRADE_ACCEPT_UPDATE" then g.TradeFrame_SetAcceptState(a,b)
    elseif event==popup then
        if a then g.StaticPopup_Show(popup) else g.StaticPopup_Hide(popup) end
    elseif event==remove then g.StaticPopup_Show(remove,a,nil,b)
    elseif event=="TRADE_UPDATE_WARNINGS" then g.TradeFrame_UpdateWarnings() end
end
bind("TradeFrame_OnLoad",function(frame)
    for _,name in ipairs({"TRADE_CLOSED","TRADE_SHOW","TRADE_UPDATE","TRADE_TARGET_ITEM_CHANGED",
        "TRADE_PLAYER_ITEM_CHANGED","TRADE_ACCEPT_UPDATE",popup,"GET_ITEM_INFO_RECEIVED","TRADE_UPDATE_WARNINGS"}) do
        frame:RegisterEvent(name)
    end
    if era then
        g.TradeFrameInset:SetPoint("TOPLEFT",4,-440)
        g.TradeRecipientItemsInsetBg:SetAlpha(.1)
        g.TradeRecipientMoneyInsetBg:SetAlpha(0)
        g.TradeRecipientEnchantInsetBg:SetAlpha(.1)
    else
        frame:RegisterEvent(remove)
        g.FrameTemplate_SetAtticHeight(frame,440)
        g.TradeRecipientItemsInset.Bg:SetAlpha(.1)
        g.TradeRecipientMoneyInset.Bg:SetAlpha(0)
        g.TradeRecipientEnchantInset.Bg:SetAlpha(.1)
    end
    g.TradeRecipientMoneyBg:SetAlpha(.6)
    money():SetForbidden()
end,true)
bind("TradeFrame_OnShow",function(frame)
    frame.acceptState=0
    accept.enabled=accept:IsEnabled()
    g.TradeFrame_UpdateMoney()
    if not era and g.InputUtil.IsGamepadUIEnabled() then g.OpenAllBags(frame,true) end
end,true)
bind("TradeFrame_OnHide",function()
    g.CloseTrade()
    g.MoneyInputFrame_SetCopper(money(),0)
    if not era and g.InputUtil.IsGamepadUIEnabled() then g.CloseAllBags() end
end,true)
bind("TradeFrame_UpdateMoney",function()
    local frame=money()
    local amount=g.MoneyInputFrame_GetCopper(frame)
    if amount>g.GetMoney()-g.GetCursorMoney() then
        amount=g.GetPlayerTradeMoney()
        g.MoneyInputFrame_SetCopper(frame,amount)
        g.TradeFrameTradeButton_Disable()
    else g.TradeFrameTradeButton_Enable() end
    g.C_TradeInfo.SetTradeMoney(amount)
end,true)
bind("TradeFrame_GetAvailableSlot",function()
    for i=1,g.MAX_TRADABLE_ITEMS do
        if not g["TradePlayerItem"..i.."ItemButton"].hasItem then return i end
    end
end)
bind("TradeFrame_OnMouseUp",function()
    if g.GetCursorMoney()>0 then g.C_TradeInfo.AddTradeMoney()
    elseif g.CursorHasItem() then
        local slot=g.TradeFrame_GetAvailableSlot()
        if slot then g.ClickTradeButton(slot) end
    else g.MoneyInputFrame_ClearFocus(money()) end
end,true)
bind("TradeFrameCancelButton_OnClick",function()
    if trade.acceptState==1 then g.CancelTradeAccept() else g.HideUIPanel(trade) end
end)
local function setEnabled(enabled)
    if g.StaticPopup_Visible(popup) then accept.enabled=enabled else accept:SetEnabled(enabled) end
end
bind("TradeFrameTradeButton_Enable",function() setEnabled(true) end,true)
bind("TradeFrameTradeButton_Disable",function() setEnabled(false) end,true)
bind("TradeFrameTradeButton_SetToEnabledState",function() accept:SetEnabled(not not accept.enabled) end)
local function highlight(player,target)
    g.TradeHighlightPlayer:SetShown(player)
    g.TradeHighlightPlayerEnchant:SetShown(player)
    g.TradeHighlightRecipient:SetShown(target)
    g.TradeHighlightRecipientEnchant:SetShown(target)
end
bind("TradeFrame_SetAcceptState",function(player,target)
    trade.acceptState=player
    highlight(player==1,target==1)
    if player==1 then g.TradeFrameTradeButton_Disable() else g.TradeFrameTradeButton_Enable() end
end,true)
bind("TradeFrame_UpdateWarnings",function()
    local warn=g.C_TradeInfo.ShouldShowTradeOfferWarning()
    accept.warningTooltip=warn and g.TRADE_WARNING_CHANGED_OFFER:format(g.GetUnitName("NPC") or g.PLAYER) or nil
    accept.WarningIcon:SetShown(warn)
end)
bind("TradeFrameTradeButtonMixin.OnLoad",function(self) self.Text:SetText(g.TRADE); self.warningTooltip=nil end)
bind("TradeFrameTradeButtonMixin.OnEnter",function(self)
    if self.warningTooltip then
        g.GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        g.GameTooltip_AddErrorLine(g.GameTooltip,self.warningTooltip)
        g.GameTooltip:Show()
    end
end)
bind("TradeItemAlertTemplateMixin.OnShow",function(self) self.itemKey=nil end)
bind("TradeItemAlertTemplateMixin.OnHide",function(self) self.ItemIconAlertAnim:Stop() end)
bind("TradeFrame_AlertItemIfChanged",function(button,id,name,count,enchant)
    local alert=button.Alert
    local old=alert.itemKey
    if old and (old.id~=id or old.name~=name or old.quantity~=count or old.enchantmentID~=enchant) then
        alert.ItemIconAlertAnim:Restart()
    end
    if old or id>0 then alert.itemKey={id=id,name=name,quantity=count,enchantmentID=enchant} end
end)
local function updateItem(slot,player)
    local key=(player and "TradePlayerItem" or "TradeRecipientItem")..slot
    local button,text=g[key.."ItemButton"],g[key.."Name"]
    local name,texture,count,quality,enchant,lose,bound,id,usable
    if player then name,texture,count,quality,enchant,lose,bound,id=g.GetTradePlayerItemInfo(slot)
    else name,texture,count,quality,usable,enchant,id=g.GetTradeTargetItemInfo(slot) end
    if slot==g.TRADE_ENCHANT_SLOT then
        if not name then text:SetText("")
        elseif enchant then text:SetText(g.GREEN_FONT_COLOR_CODE..enchant..g.FONT_COLOR_CODE_CLOSE)
        else text:SetText(g.HIGHLIGHT_FONT_COLOR_CODE..g.TRADEFRAME_NOT_MODIFIED_TEXT..g.FONT_COLOR_CODE_CLOSE) end
    else
        text:SetText(name)
        if player then
            if quality then text:SetTextColor(g.C_Item.GetItemQualityColor(quality))
            else text:SetTextColor(g.NORMAL_FONT_COLOR:GetRGB()) end
        elseif quality then
            local color=era and g.ITEM_QUALITY_COLORS[quality] or g.ColorManager.GetColorDataForItemQuality(quality)
            if color then text:SetTextColor(color.r,color.g,color.b) end
        end
    end
    g.SetItemButtonTexture(button,texture)
    g.SetItemButtonCount(button,count)
    if player then
        button.hasItem=texture and 1 or nil
        local _,dialog=g.StaticPopup_Visible(remove)
        if dialog and dialog.data==slot and not lose then g.StaticPopup_Hide(remove) end
    else
        local other=usable or not name
        local r,c=other and 1 or .9,other and 1 or 0
        g.SetItemButtonTextureVertexColor(button,r,c,c)
        g.SetItemButtonNameFrameVertexColor(g[key],r,c,c)
        g.SetItemButtonSlotVertexColor(g[key],1,c,c)
    end
    if not texture and g.GameTooltip:IsOwned(button) then g.GameTooltip:Hide() end
    local link=(player and g.GetTradePlayerItemLink or g.GetTradeTargetItemLink)(slot)
    if era then g.SetItemButtonQuality(button,quality,link)
    else g.SetItemButtonQuality(button,quality,link,false,player and bound or false,not texture) end
    -- Fixture lookups for empty slots return no values. The UI compares the
    -- empty item ID against zero. Restore the missing XML animation group.
    if not rawget(button.Alert,"ItemIconAlertAnim") then button.Alert.ItemIconAlertAnim=button.Alert:CreateAnimationGroup() end
    g.TradeFrame_AlertItemIfChanged(button,id or 0,name,count,enchant)
end
-- Configured TradeFrame closures use their own empty-slot and money objects.
-- Route dispatch through the live globals for the same fixture state.
bind("TradeFrame_UpdatePlayerItem",function(slot) updateItem(slot,true) end,true)
bind("TradeFrame_UpdateTargetItem",function(slot) updateItem(slot,false) end,true)
bind("TradeFrame_Update",function(frame)
    if era then
        g.SetPortraitTexture(g.TradeFramePlayerPortrait,"player")
        g.SetPortraitTexture(g.TradeFrameRecipientPortrait,"NPC")
    else
        frame:SetPortraitToUnit("player")
        g.SetPortraitTexture(frame.RecipientOverlay.portrait,"NPC")
    end
    g.TradeFramePlayerNameText:SetText(g.GetUnitName("player"))
    g.TradeFrameRecipientNameText:SetText(g.GetUnitName("NPC"))
    for slot=1,g.MAX_TRADE_ITEMS do
        g.TradeFrame_UpdateTargetItem(slot)
        g.TradeFrame_UpdatePlayerItem(slot)
    end
    highlight(false,false)
    g.TradeFrame_UpdateWarnings()
end,true)
bind("TradeFrame_OnEvent",event,true)
