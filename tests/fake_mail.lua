-- Blizzard_UIPanels_Game/Classic/MailFrame and Blizzard_MailFrame/MailFrame.
-- Commands go to the current offline mailbox, including its pending queue.
local st, installed, era = ...
local function install(t, key, path, fn, replace)
    if st.generated[path] and t[key] == st.generated[path] then
        installed[#installed+1] = path
    elseif not (replace and st.installedFrom[path] == "blizzard-ui") then return end
    t[key] = fn
    st.generated[path], st.installedFrom[path] = nil, "fake_mail.lua"
end
local m, delay = {}, .15
local failures = era and "blacklistedItemIDs" or "failedItemIDs"
local failed = era and "IsItemBlacklisted" or "IsItemFailed"
local add = era and "AddBlacklistedItem" or "AddFailedItem"
function m:Reset()
    self.mailIndex, self.attachmentIndex = 1, ATTACHMENTS_MAX
    self.timeUntilNextRetrieval, self[failures] = nil, nil
end
m[add] = function(self,id)
    self[failures] = self[failures] or {}
    self[failures][id] = true
end
m[failed] = function(self,id) return self[failures] and self[failures][id] end
function m:StartOpening()
    self:Reset()
    self:Disable()
    if not era then C_Mail.SetOpeningAll(true) end
    self:SetText(OPEN_ALL_MAIL_BUTTON_OPENING)
    self:RegisterEvent("MAIL_INBOX_UPDATE")
    self:RegisterEvent("MAIL_FAILED")
    if not era then self:RegisterEvent("MAIL_OPEN_ALL_CANCELED") end
    self.numToOpen = GetInboxNumItems()
    self:AdvanceAndProcessNextItem()
end
function m:StopOpening()
    self:Reset()
    self:Enable()
    if not era then C_Mail.SetOpeningAll(false) end
    self:SetText(OPEN_ALL_MAIL_BUTTON)
    self:UnregisterEvent("MAIL_INBOX_UPDATE")
    self:UnregisterEvent("MAIL_FAILED")
    if not era then self:UnregisterEvent("MAIL_OPEN_ALL_CANCELED") end
end
local function nextMail(self)
    self.mailIndex, self.attachmentIndex = self.mailIndex + 1, ATTACHMENTS_MAX
    return self.mailIndex <= GetInboxNumItems()
end
local function skipAttachment(self)
    local _, id, _, _, _, _, currency = GetInboxItem(self.mailIndex,self.attachmentIndex)
    if not currency and self[failed](self,id) then return true end
    return not (C_Mail.HasInboxMoney(self.mailIndex) or HasInboxItem(self.mailIndex,self.attachmentIndex))
end
if not era then
    m.AdvanceToNextMail, m.ShouldSkipCurrentAttachment = nextMail, skipAttachment
    function m:ShouldSkipCurrentMail()
        local _,_,_,_,_,cod,_,_,_,_,_,_,gm = GetInboxHeaderInfo(self.mailIndex)
        return gm or (cod or 0) > 0
    end
end
function m:AdvanceToNextItem()
    local advance = era and nextMail or self.AdvanceToNextMail
    local skip = era and skipAttachment or self.ShouldSkipCurrentAttachment
    repeat
        local blocked
        if era then
            local cod = select(6,GetInboxHeaderInfo(self.mailIndex))
            blocked = cod and cod > 0
        else blocked = self:ShouldSkipCurrentMail() end
        while not blocked and self.attachmentIndex > 0 do
            if not skip(self) then return true end
            self.attachmentIndex = self.attachmentIndex - 1
        end
    until not advance(self)
    return false
end
function m:AdvanceAndProcessNextItem()
    if C_Container.CalculateTotalNumberOfFreeBagSlots() == 0 or not self:AdvanceToNextItem() then
        self:StopOpening()
    else self:ProcessNextItem() end
end
function m:ProcessNextItem()
    local _,_,_,_,money,cod,_,count,_,_,_,_,gm = GetInboxHeaderInfo(self.mailIndex)
    if era and (gm or (cod and cod > 0)) then
        -- Classic retries GM mail at the same slot forever. Advance without claiming it.
        if nextMail(self) then self:AdvanceAndProcessNextItem() else self:StopOpening() end
        return
    end
    if money > 0 then TakeInboxMoney(self.mailIndex)
    elseif count and count > 0 then TakeInboxItem(self.mailIndex,self.attachmentIndex)
    else self:AdvanceAndProcessNextItem(); return end
    self.timeUntilNextRetrieval = delay
end
function m:OnEvent(event, id)
    if event == "MAIL_INBOX_UPDATE" and self.numToOpen ~= GetInboxNumItems() then
        self.mailIndex, self.attachmentIndex = 1, ATTACHMENTS_MAX
    elseif event == "MAIL_FAILED" and id then self[add](self,id)
    elseif not era and event == "MAIL_OPEN_ALL_CANCELED" then self:StopOpening() end
end
function m:OnUpdate(dt)
    if not self.timeUntilNextRetrieval then return end
    self.timeUntilNextRetrieval = self.timeUntilNextRetrieval - dt
    if self.timeUntilNextRetrieval > 0 then return end
    if C_Mail.IsCommandPending() then self.timeUntilNextRetrieval = delay; return end
    self.timeUntilNextRetrieval = nil
    self:AdvanceAndProcessNextItem()
end
function m:OnLoad() self:Reset() end
function m:OnClick() self:StartOpening() end
function m:OnHide() self:StopOpening() end
if OpenAllMailMixin then
    for key,fn in pairs(m) do
        install(OpenAllMailMixin,key,"OpenAllMailMixin."..key,fn,era and key=="ProcessNextItem")
    end
    -- MailFrame.xml binds the mixin to a real button. The census omits those scripts.
    if OpenAllMail then
        if not era then
            MailFrame.InboxFrame = InboxFrame
            InboxFrame.OpenAllMail = OpenAllMail
        end
        for key in pairs(m) do OpenAllMail[key] = OpenAllMailMixin[key] end
        for _,script in ipairs({"OnClick","OnEvent","OnHide","OnUpdate"}) do
            OpenAllMail:SetScript(script,OpenAllMail[script])
        end
        OpenAllMail:OnLoad()
    end
end
-- Blizzard_Colors/Shared/MaterialColors.lua, also used by quest text.
install(_G,"GetMaterialTextColors","GetMaterialTextColors",function(material)
    local body,title = MATERIAL_TEXT_COLOR_TABLE[material],MATERIAL_TITLETEXT_COLOR_TABLE[material]
    if not (body and title) then body,title = MATERIAL_TEXT_COLOR_TABLE.Default,MATERIAL_TITLETEXT_COLOR_TABLE.Default end
    return {body:GetRGB()}, {title:GetRGB()}
end)
if not era then return end
local api = {}
function api.InboxFrame_Update()
    local n,total = GetInboxNumItems()
    local f = InboxFrame
    local index = (f.pageNum - 1)*INBOXITEMS_TO_DISPLAY + 1
    if total > n then
        f.maxShownMails = f.maxShownMails or n
        f.overflowMails, f.shownMails = total-n, n
    else f.overflowMails = nil end
    for i = 1, INBOXITEMS_TO_DISPLAY do
        local key = "MailItem"..i
        local b,icon = _G[key.."Button"],_G[key.."ButtonIcon"]
        local sender,subject,expires = _G[key.."Sender"],_G[key.."Subject"],_G[key.."ExpireTime"]
        if index <= n then
            local package,paper,from,title,_,cod,days,count,read,_,_,_,gm,quantity,id = GetInboxHeaderInfo(index)
            b:Show()
            b.index, b.hasItem, b.itemCount = index,count,count
            SetItemButtonCount(b,quantity)
            if quantity then SetItemButtonQuality(b,select(3,C_Item.GetItemInfo(id)),id)
            else b.IconBorder:Hide(); b.IconOverlay:Hide() end
            icon:SetTexture(not gm and package or paper)
            subject:SetText(title)
            sender:SetText(from or UNKNOWN)
            local slot = _G[key.."ButtonSlot"]
            if read then
                sender:SetTextColor(.75,.75,.75)
                subject:SetTextColor(.75,.75,.75)
                slot:SetVertexColor(.5,.5,.5)
                b.IconBorder:SetVertexColor(.5,.5,.5)
            else
                sender:SetTextColor(NORMAL_FONT_COLOR.r,NORMAL_FONT_COLOR.g,NORMAL_FONT_COLOR.b)
                subject:SetTextColor(HIGHLIGHT_FONT_COLOR.r,HIGHLIGHT_FONT_COLOR.g,HIGHLIGHT_FONT_COLOR.b)
                slot:SetVertexColor(1,.82,0)
            end
            SetDesaturation(icon,not not read)
            expires:SetText((days >= 1 and GREEN_FONT_COLOR_CODE..DAYS_ABBR:format(math.floor(days)).." "
                or RED_FONT_COLOR_CODE..SecondsToTime(math.floor(days*86400)))..FONT_COLOR_CODE_CLOSE)
            expires.tooltip = InboxItemCanDelete(index) and TIME_UNTIL_DELETED or TIME_UNTIL_RETURNED
            expires:Show()
            _G[key.."ButtonCOD"]:SetShown(cod > 0)
            _G[key.."ButtonCODBackground"]:SetShown(cod > 0)
            b:SetChecked(f.openMailID == index)
            if f.openMailID == index then OpenMailFrame:SetPortraitToAsset(paper) end
        else
            b:Hide()
            sender:SetText("")
            subject:SetText("")
            expires:Hide()
            MoneyInputFrame_ResetMoney(SendMailMoney)
        end
        index = index+1
    end
    InboxPrevPageButton:SetEnabled(f.pageNum ~= 1)
    InboxNextPageButton:SetEnabled(f.pageNum*INBOXITEMS_TO_DISPLAY < n)
    InboxTooMuchMail:SetShown(total > n)
end

-- Build the XML attachment array only when a letter first needs its slots.
InboxFrame.pageNum = InboxFrame.pageNum or 1
local function prepareAttachments()
    if rawget(OpenMailFrame,"OpenMailAttachments") then return end
    local attachments = {}
    for i=1,ATTACHMENTS_MAX_RECEIVE do
        local b = _G["OpenMailAttachmentButton"..i]
        attachments[i] = b
        b:SetID(i)
    end
    OpenMailFrame.OpenMailAttachments = attachments
end
function api.OpenMail_GetItemCounts(takeable,created,money)
    local count = (takeable and not created and 1 or 0) + (money ~= 0 and 1 or 0)
    for i=1,ATTACHMENTS_MAX_RECEIVE do
        if HasInboxItem(InboxFrame.openMailID,i) then count = count+1 end
    end
    return count, math.ceil(count/ATTACHMENTS_PER_ROW_RECEIVE)
end
function api.OpenMailFrame_UpdateButtonPositions(takeable,created,paper,money)
    prepareAttachments()
    local f = OpenMailFrame
    local buttons,rows = f.activeAttachmentButtons or {}, f.activeAttachmentRowPositions or {}
    wipe(buttons)
    wipe(rows)
    f.activeAttachmentButtons, f.activeAttachmentRowPositions = buttons, rows
    local letter = takeable and not created
    SetItemButtonTexture(OpenMailLetterButton,letter and paper or "")
    if letter then buttons[#buttons+1] = OpenMailLetterButton end
    SetItemButtonTexture(OpenMailMoneyButton,money ~= 0 and C_CurrencyInfo.GetCoinIcon(money) or "")
    if money ~= 0 then buttons[#buttons+1] = OpenMailMoneyButton end
    for i=1,ATTACHMENTS_MAX_RECEIVE do
        local b = f.OpenMailAttachments[i]
        if HasInboxItem(InboxFrame.openMailID,i) then
            buttons[#buttons+1] = b
            local name,id,icon,count,quality,usable = GetInboxItem(InboxFrame.openMailID,i)
            b.name = name
            SetItemButtonTexture(b,name and icon or "Interface/Icons/INV_Misc_QuestionMark")
            SetItemButtonCount(b,name and count or 0)
            SetItemButtonQuality(b,name and quality,name and id)
            if usable then SetItemButtonTextureVertexColor(b,HIGHLIGHT_FONT_COLOR.r,HIGHLIGHT_FONT_COLOR.g,HIGHLIGHT_FONT_COLOR.b)
            else SetItemButtonTextureVertexColor(b,1,.1,.1) end
        else b:Hide() end
    end
    local columns = ATTACHMENTS_PER_ROW_RECEIVE
    for i=1,#buttons,columns do
        local width = math.min(columns,#buttons-i+1)
        local x = (columns-width)/2
        rows[#rows+1] = {cursorxstart=x,cursorxend=x+width-1}
    end
    for i=ATTACHMENTS_MAX_RECEIVE+1,ATTACHMENTS_MAX do _G["OpenMailAttachmentButton"..i]:Hide() end
end

local function invoice(index)
    local kind,name,player,bid,buyout,deposit,cut,_,_,_,count,commerce = GetInboxInvoiceInfo(index)
    local buyer, seller, pending = kind=="buyer",kind=="seller",kind=="seller_temp_invoice"
    if kind and not player and (not IsUsingLegacyAuctionClient() or commerce) then
        player = buyer and AUCTION_HOUSE_MAIL_MULTIPLE_SELLERS or AUCTION_HOUSE_MAIL_MULTIPLE_BUYERS
    end
    if not player then return end
    if count and count>1 then name = AUCTION_MAIL_ITEM_STACK:format(name,count) end
    local mode = "("..(bid==buyout and BUYOUT or HIGH_BIDDER)..")"
    OpenMailInvoicePurchaser:SetShown(not commerce)
    OpenMailInvoiceBuyMode:SetShown(not commerce)
    OpenMailInvoiceItemLabel:SetText((buyer and ITEM_PURCHASED_COLON or ITEM_SOLD_COLON).." "..name..(seller and "" or "  "..mode))
    OpenMailInvoicePurchaser:SetText((buyer and SOLD_BY_COLON or PURCHASED_BY_COLON).." "..player)
    OpenMailInvoiceAmountReceived:SetText(buyer and AMOUNT_PAID_COLON or pending and AUCTION_INVOICE_PENDING_FUNDS_COLON or AMOUNT_RECEIVED_COLON)
    OpenMailInvoiceBuyMode:SetText(seller and mode or "")
    if seller then
        OpenMailInvoiceAmountReceived:SetPoint("TOPRIGHT","OpenMailInvoiceHouseCut","BOTTOMRIGHT",0,-18)
        OpenMailArithmeticLine:SetPoint("TOP","OpenMailInvoiceHouseCut","BOTTOMRIGHT",0,9)
        MoneyFrame_Update("OpenMailSalePriceMoneyFrame",bid)
        MoneyFrame_Update("OpenMailDepositMoneyFrame",deposit)
        MoneyFrame_Update("OpenMailHouseCutMoneyFrame",cut)
        SetMoneyFrameColor("OpenMailHouseCutMoneyFrame","red")
    else
        OpenMailInvoiceAmountReceived:SetPoint("TOPRIGHT","OpenMailInvoiceSalePrice","TOPRIGHT",0,0)
        OpenMailArithmeticLine:SetPoint("TOP","OpenMailInvoicePurchaser","BOTTOMLEFT",125,0)
    end
    MoneyFrame_Update("OpenMailTransactionAmountMoneyFrame",buyer and bid or bid+deposit-cut)
    for _,region in ipairs({OpenMailInvoiceSalePrice,OpenMailInvoiceDeposit,OpenMailInvoiceHouseCut,
        OpenMailDepositMoneyFrame,OpenMailHouseCutMoneyFrame,OpenMailSalePriceMoneyFrame}) do region:SetShown(seller) end
    OpenMailInvoiceNotYetSent:SetShown(pending)
    OpenMailInvoiceMoneyDelay:SetShown(pending)
    if pending then OpenMailInvoiceMoneyDelay:SetFormattedText(AUCTION_INVOICE_FUNDS_DELAY,"12:22") end
    OpenMailInvoiceFrame:Show()
end

local function layoutAttachments(f,index,count,rows)
    local width = f:GetWidth()-61
    local w,h = OpenMailAttachmentButton1:GetWidth()+2,OpenMailAttachmentButton1:GetHeight()+2
    local remaining = width-w*ATTACHMENTS_PER_ROW_RECEIVE
    local gap = math.floor(remaining/(ATTACHMENTS_PER_ROW_RECEIVE-1))
    local x = 14+math.floor((remaining-gap*(ATTACHMENTS_PER_ROW_RECEIVE-1))/2)
    local text = OpenMailAttachmentText
    local height = math.max(49, 6+text:GetHeight()+(h+3)*rows)
    local scroll = 305-height
    OpenMailScrollFrame:SetHeight(scroll)
    OpenMailScrollChildFrame:SetHeight(scroll)
    OpenMailHorizontalBarLeft:SetPoint("TOPLEFT","OpenMailFrame","BOTTOMLEFT",2,39+height)
    for _,part in ipairs({OpenScrollBarBackgroundTop,OpenStationeryBackgroundLeft,OpenStationeryBackgroundRight}) do
        part:SetHeight(scroll)
        part:SetTexCoord(0,part==OpenScrollBarBackgroundTop and .484375 or 1,0,scroll/256)
    end
    local color = count>0 and HIGHLIGHT_FONT_COLOR or GRAY_FONT_COLOR
    text:SetText(count>0 and TAKE_ATTACHMENTS or NO_ATTACHMENTS)
    text:SetTextColor(color.r,color.g,color.b)
    text:SetPoint("TOPLEFT","OpenMailFrame","BOTTOMLEFT",count>0 and x or 14+(width-text:GetWidth())/2,
        31+(count>0 and (h+3)*rows+text:GetHeight() or (height+text:GetHeight())/2))
    f.itemName = nil
    if rows==0 or not f.activeAttachmentButtons then return end
    local i = 0
    for row,position in ipairs(f.activeAttachmentRowPositions) do
        for col=position.cursorxstart,position.cursorxend do
            i = i+1
            local b = f.activeAttachmentButtons[i]
            b:SetPoint("TOPLEFT",f,"BOTTOMLEFT",x+(w+gap+6)*col,31+h+(h+3)*(rows-row))
            if b~=OpenMailLetterButton and b~=OpenMailMoneyButton then
                if HasInboxItem(index,b:GetID()) then
                    f.itemName = f.itemName or b.name
                    b:Enable()
                    b:Show()
                else b:Hide() end
            end
        end
    end
end
function api.OpenMail_Update()
    local index,f = InboxFrame.openMailID,OpenMailFrame
    if not index then return end
    if CanComplainInboxItem(index) then
        OpenMailReportSpamButton:Enable()
        OpenMailReportSpamButton:Show()
        OpenMailSender:SetPoint("BOTTOMRIGHT",OpenMailReportSpamButton,"BOTTOMLEFT",-5,0)
    else
        OpenMailReportSpamButton:Hide()
        OpenMailSender:SetPoint("BOTTOMRIGHT",f,"TOPRIGHT",-12,-54)
    end
    local _,paper,sender,subject,money,cod,_,_,_,_,created,reply = GetInboxHeaderInfo(index)
    OpenMailReplyButton:SetEnabled(sender and reply and sender~=UnitName("player") or false)
    InboxFrame.openMailSender = sender or UNKNOWN
    OpenMailSender.Name:SetText(InboxFrame.openMailSender)
    OpenMailSubject:SetText(subject)
    local body,left,right,takeable,billing = GetInboxText(index)
    if body then OpenMailBodyText:SetText(body,true) end
    if left and right then
        OpenStationeryBackgroundLeft:SetTexture(left)
        OpenStationeryBackgroundRight:SetTexture(right)
    end
    if billing then invoice(index) else OpenMailInvoiceFrame:Hide() end
    local count,rows = OpenMail_GetItemCounts(takeable,created,money)
    if f.updateButtonPositions then OpenMailFrame_UpdateButtonPositions(takeable,created,paper,money) end
    f.itemButtonCount = count
    layoutAttachments(f,index,count,f.activeAttachmentRowPositions and #f.activeAttachmentRowPositions or rows)
    OpenMailLetterButton:SetShown(takeable and not created or false)
    OpenMailMoneyButton:SetShown(money~=0)
    f.money, f.cod = money~=0 and money or nil, cod>0 and cod or nil
    OpenMailDeleteButton:SetText(InboxItemCanDelete(index) and DELETE or MAIL_RETURN)
end

-- Classic/ItemTextFrame.lua.
function api.ItemTextFrame_OnLoad(f)
    for _,event in ipairs({"ITEM_TEXT_BEGIN","ITEM_TEXT_TRANSLATION","ITEM_TEXT_READY","ITEM_TEXT_CLOSED"}) do
        f:RegisterEvent(event)
    end
    ItemTextScrollFrame.scrollBarHideable = 1
    ItemTextScrollFrameScrollBar:Hide()
    ButtonFrameTemplate_HideButtonBar(f)
end
function api.ItemTextFrame_OnUpdate(f,dt)
    if ItemTextStatusBar:IsShown() then
        f.translationElapsed = f.translationElapsed+dt
        ItemTextStatusBar:SetValue(f.translationElapsed)
    end
end
function api.ItemTextFrame_OnEvent(f,event,duration)
    if event=="ITEM_TEXT_BEGIN" then
        ItemTextTitleText:SetText(ItemTextGetItem())
        ItemTextScrollFrame:Hide()
        ItemTextCurrentPage:Hide()
        ItemTextStatusBar:Hide()
        ItemTextPrevPageButton:Hide()
        ItemTextNextPageButton:Hide()
        local material = ItemTextGetMaterial() or "Parchment"
        for tag,font in pairs(ITEM_TEXT_FONTS[material] or ITEM_TEXT_FONTS.default) do ItemTextPageText:SetFontObject(tag,font) end
        local color = GetMaterialTextColors(material)
        for _,tag in ipairs({"P","H1","H2","H3"}) do ItemTextPageText:SetTextColor(tag,unpack(color)) end
        return
    elseif event=="ITEM_TEXT_TRANSLATION" then
        ItemTextPrevPageButton:Hide()
        ItemTextNextPageButton:Hide()
        f.translationElapsed = 0
        ItemTextStatusBar:SetMinMaxValues(0,duration)
        ItemTextStatusBar:Show()
    elseif event=="ITEM_TEXT_READY" then
        local material,creator = ItemTextGetMaterial() or "Parchment",ItemTextGetCreator()
        ItemTextPageText:SetText("\n"..ItemTextGetText()..(creator and "\n\n"..ITEM_TEXT_FROM.."\n"..creator.."\n" or ""))
        local scroll = ItemTextScrollFrame
        scroll:GetScrollChild():SetHeight(1)
        scroll:UpdateScrollChildRect()
        if math.floor(scroll:GetVerticalScrollRange())>0 then
            scroll:GetScrollChild():SetHeight(scroll:GetHeight()+scroll:GetVerticalScrollRange()+30)
        end
        ItemTextScrollFrameScrollBar:SetValue(0)
        scroll:Show()
        local page,more = ItemTextGetPage(),ItemTextHasNextPage()
        for _,corner in ipairs({"TopLeft","TopRight","BotLeft","BotRight"}) do
            local part = _G["ItemTextMaterial"..corner]
            part:SetShown(material~="Parchment")
            if material~="Parchment" then part:SetTexture([[Interface\ItemTextFrame\ItemText-]]..material.."-"..corner) end
        end
        if page>1 or more then
            ItemTextCurrentPage:SetText(page)
            ItemTextCurrentPage:Show()
            ItemTextPrevPageButton:SetShown(page>1)
            ItemTextNextPageButton:SetShown(not not more)
        end
        ItemTextStatusBar:Hide()
    elseif event=="ITEM_TEXT_CLOSED" then HideUIPanel(f); return
    else return end
    ShowUIPanel(f)
    if not f:IsShown() then CloseItemText() end
end
-- Configured source leaves the seller invoice hidden and misses the XML array.
for key,fn in pairs(api) do
    install(_G,key,key,fn,key=="OpenMail_Update" or key=="OpenMailFrame_UpdateButtonPositions")
end
