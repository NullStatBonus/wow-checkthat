-- Blizzard_StaticPopup_Game/GameDialog.lua and Classic/Mainline width rules.
-- These mixins operate on supplied XML children. The harness owns the popup pool.
local st,installed,era=...
if not GameDialogMixin then return end
local function bind(name,methods)
    local dst=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and dst[key]==st.generated[path] then
            dst[key],st.generated[path],st.installedFrom[path]=fn,nil,"fake_gamedialog.lua"
            installed[#installed+1]=path
        end
    end
end
local base,d,cover,item={},{},{},{}
function cover:Init(escape) self.hideOnEscape=escape end
function cover:OnKeyDown(key)
    if self.hideOnEscape and key=="ESCAPE" then self:GetParent():Hide() end
end
function base:OnLoad()
    self.BG.Top:SetAtlas(era and "UI-DiamondDialogBox-ClassicBorder" or "UI-DiamondDialogBox-Border",true)
    local b=self.BG.Bottom
    b:SetAtlas("UI-DialogBox-Background-Dark",true)
    b:SetPoint("TOPLEFT",7,-7)
    b:SetPoint("BOTTOMRIGHT",-7,7)
    if not era then
        self.GamepadSequence:SetSequence({GAMEPAD_FACE_TOP,GAMEPAD_SHOULDER_LEFT,GAMEPAD_FACE_BOTTOM,
            GAMEPAD_FACE_LEFT,GAMEPAD_SHOULDER_RIGHT})
        self.GamepadSequence:RegisterOnSequenceComplete(function() self:GetButton1():Enable() end)
    end
end
local function closeTextures(self,classic,normal,pressed)
    local prefix="Interface\\Buttons\\UI-Panel-"..classic.."Button-"
    self.CloseButton:SetNormalTexture(era and prefix.."Up" or normal)
    self.CloseButton:SetPushedTexture(era and prefix.."Down" or pressed)
end
function base:SetCloseButtonToMinimize() closeTextures(self,"Minimize","RedButton-MiniCondense","RedButton-MiniCondense-pressed") end
function base:SetCloseButtonToHide() closeTextures(self,"Hide","RedButton-Exit","RedButton-exit-pressed") end
d.SetCloseButtonToMinimize,d.SetCloseButtonToHide=base.SetCloseButtonToMinimize,base.SetCloseButtonToHide
function d:OnLoad()
    GameDialogBaseMixin.OnLoad(self)
    local function attach(b)
        -- SetupButton reads the global self in both clients.
        b:SetOwningDialog(_G.self)
        b:SetScript("OnClick",function(button,click,down)
            assertsafe(click=="LeftButton" and down==false)
            StaticPopup_OnClick(self,button:GetID())
        end)
    end
    for _,b in ipairs(self:GetButtons()) do attach(b) end
    attach(self.ExtraButton)
    self.Text:SetOwningDialog(self)
    self.EditBox:SetOwningDialog(self)
    self:RegisterEvent("DISPLAY_SIZE_CHANGED")
    if not self.reserved then StaticPopup_AddDialog(self) end
end
function d:GetButtons() return self.ButtonContainer.Buttons end
function d:GetButton(n) return self.ButtonContainer.Buttons[n] end
for n=1,4 do d["GetButton"..n]=function(self) return self:GetButton(n) end end
for _,k in ipairs({"ExtraFrame","ExtraButton","ItemFrame","EditBox"}) do
    d["Get"..k]=function(self) return self[k] end
end
function d:GetEditBoxText() local e=self:GetEditBox(); return e and e:GetText() or "" end
function d:GetTextFontString() return self.Text end
function d:GetText() return self.Text:GetText() end
function d:SetText(text) self.Text:SetText(text) end
function d:SetFormattedText(...) self.Text:SetFormattedText(...) end
function d:SetTextScripts(i)
    self.Text:SetScript("OnEnter",i.textOnEnterScript)
    self.Text:SetScript("OnLeave",i.textOnLeaveScript)
end
function d:ClearTextScripts() d.SetTextScripts(self,{}) end
function d:SetupText(which,a,b,data)
    local i,t,types=StaticPopupDialogs[which],self.Text,st.popupTextTypes
    t:Show()
    if types.spell[which] then
        t:SetText(a)
        i.text,i.timeout=a,b
    elseif which=="BILLING_NAG" then t:SetFormattedText(i.text,a,MINUTES)
    elseif which=="BUYOUT_AUCTION_EXPENSIVE" then
        t:SetFormattedText(i.text,GetMoneyString(a,true),BUYOUT_AUCTION_CONFIRMATION_STRING)
    elseif which=="CONFIRM_AZERITE_EMPOWERED_RESPEC_EXPENSIVE" then
        t:SetFormattedText(i.text,GetMoneyString(data.respecCost,true),a,CONFIRM_AZERITE_EMPOWERED_RESPEC_STRING)
    else
        if which=="PREMADE_GROUP_LEADER_CHANGE_DELIST_WARNING" then t=self.SubText; t:SetText(" ")
        elseif types.deferred[which] then t:SetText(" ")
        elseif i.text=="" then t:SetText(a)
        else t:SetFormattedText(i.text,a,b) end
        t.text_arg1,t.text_arg2=a,b
    end
    self.SubText:SetShown(i.subText~=nil)
    if i.subText then
        self.SubText:SetFontObject(i.normalSizedSubText and "UserScaledFontGameNormal" or "UserScaledFontGameNormalSmall")
        StaticPopup_UpdateSubText(self,i)
    end
    self:SetTextScripts(i)
end
function d:SetupCloseButton(i)
    self.CloseButton:SetShown(i.closeButton)
    if i.closeButton then
        if i.closeButtonIsHide then self:SetCloseButtonToHide() else self:SetCloseButtonToMinimize() end
    end
end
function d:OnCloseButtonClicked()
    if self.dialogInfo.OnCloseClicked then self.dialogInfo.OnCloseClicked(self,self.data) end
    self:Hide()
end
function d:SetupInsertedFrame(f)
    if f then f:SetParent(self); if not era then f:Show() end end
end
function d:SetupConfirmation(i)
    if i.confirmationString then
        i.hasConfirmationEditBox=InputUtil.IsMKBUIEnabled()
        i.requiresConfirmation=true
    end
    self.ConfirmText:SetText("")
    self.GamepadSequence:Hide()
    if not i.requiresConfirmation then return end
    if InputUtil.IsGamepadUIEnabled() then
        self.ConfirmText:SetText(DIALOG_CONFIRMATION_PROMPT_GAMEPAD)
        self.GamepadSequence:Show()
    elseif i.confirmationString then
        self.ConfirmText:SetText(DIALOG_CONFIRMATION_PROMPT_MKB:format(i.confirmationString))
    end
end
function d:OnGainGamepadFocus()
    if self.dialogInfo.requiresConfirmation then self.GamepadSequence:EnableBindings() end
end
function d:OnLoseGamepadFocus() self.GamepadSequence:DisableBindings() end
function d:SetupEditBox(i)
    local e,confirm=self:GetEditBox(),not era and i.hasConfirmationEditBox
    assert(not (confirm and i.hasEditBox))
    e:SetShown(i.hasEditBox or confirm)
    if not (i.hasEditBox or confirm) then return end
    e.Instructions:SetText(i.editBoxInstructions or "")
    if i.maxLetters then
        e:SetMaxLetters(i.maxLetters)
        e:SetCountInvisibleLetters(i.countInvisibleLetters)
    end
    e:SetDesiredWidth(i.editBoxWidth or e.baseWidth)
    e:SetSecureText(i.editBoxSecureText)
    e.hasAutoComplete=i.autoCompleteSource~=nil
    if e.hasAutoComplete then AutoCompleteEditBox_SetAutoCompleteSource(e,i.autoCompleteSource,unpack(i.autoCompleteArgs))
    else AutoCompleteEditBox_SetAutoCompleteSource(e,nil) end
end
function d:SetupDropdown(i) self.Dropdown:SetShown(i.hasDropdown) end
function d:SetupMoneyFrame(i)
    local m,e=self.MoneyFrame,self.MoneyInputFrame
    m:SetShown(i.hasMoneyFrame)
    e:SetShown(not i.hasMoneyFrame and i.hasMoneyInputFrame)
    if i.hasMoneyFrame and m.SetIsUseScaled~=nil then m:SetIsUserScaled() end
    if i.hasMoneyInputFrame then
        e:SetIsUserScaled()
        for _,key in ipairs({"gold","silver","copper"}) do
            e[key]:SetScript("OnEnterPressed",i.EditBoxOnEnterPressed and StaticPopupEditBoxMixin.OnEnterPressed or nil)
        end
    end
end
function d:SetupItemFrame(i,data)
    local f=self:GetItemFrame()
    f.itemID=nil
    f:SetShown(i.hasItemFrame)
    if not i.hasItemFrame or type(data)~="table" then return end
    f:SetCustomOnEnter(data.itemFrameOnEnter)
    if data.itemFrameCallback then data.itemFrameCallback(f); return end
    if data.useLinkForItemInfo then f:RetrieveInfo(data) end
    f:DisplayInfo(data.link,data.name,data.color,data.texture,data.count,data.tooltip)
end
function d:SetupButtons(i)
    local visible={}
    for n,b in ipairs(self:GetButtons()) do
        local text,filter=i["button"..n],i["DisplayButton"..n]
        local show=n<=4 and text and (not filter or filter(self,self.data))
        b:SetShown(not not show)
        b:ClearAllPoints()
        if show then
            visible[#visible+1]=b
            b:SetText(text)
            b:Enable()
            if i["button"..n.."Pulse"] then b.PulseAnim:Play() else b.PulseAnim:Stop() end
        end
    end
    self.visibleButtons,self.numButtons=visible,#visible
    self.ButtonContainer:SetShown(#visible>0)
end
function d:SetupAlertIcon(i,data)
    local icon,custom=self.AlertIcon,i.customAlertIcon
    local alert=self.which=="GENERIC_CONFIRMATION" and data.showAlert or i.showAlert
    icon:SetShown(alert or i.showAlertGear or custom)
    if alert then icon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
    elseif i.showAlertGear then icon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertOther")
    elseif custom then
        if i.alertIconIsAtlas then icon:SetAtlas(custom) else icon:SetTexture(custom) end
    end
end
function d:SetupStartDelay(i)
    if i.StartDelay then
        self.startDelay=i.StartDelay(self)
        self:GetButton(1):SetEnabled(not self.startDelay or self.startDelay<=0)
    elseif i.acceptDelay then
        self.acceptDelay=i.acceptDelay
        self:GetButton(1):Disable()
    else
        self.startDelay,self.acceptDelay=nil,nil
        self:GetButton(1):Enable()
    end
end
function d:SetupExtraButton(i)
    local b=self.ExtraButton
    b:SetShown(i.extraButton~=nil)
    self.Separator:SetShown(i.extraButton~=nil)
    if i.extraButton then
        b:SetText(i.extraButton)
        b:SetDesiredWidth(math.max(128,b:GetTextWidth()+40))
        self:SetHeightPadding(self:GetHeightPadding()+5)
    end
end
function d:SetupProgressBar(i)
    self.ProgressBarBorder:SetShown(i.progressBar)
    self.ProgressBarFill:SetShown(i.progressBar)
    self.ProgressBarSpacer:SetShown(i.progressBar)
end
function d:SetupDecorationFrames(i)
    local f,parent=self.CoverFrame,GetAppropriateTopLevelParent()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",parent,"TOPLEFT")
    f:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT")
    f:SetShown(i.fullScreenCover)
    f:Init(i.hideOnEscape)
    self.Spinner:Hide()
    self.DarkOverlay:Hide()
end
function d:Init(which,a,b,data,inserted)
    local i=StaticPopupDialogs[which]
    assertsafe(i==self.dialogInfo)
    self:SetHeightPadding(16)
    self:SetupDecorationFrames(i)
    self:SetupText(which,a,b,data)
    self:SetupCloseButton(i)
    self:SetupInsertedFrame(inserted)
    if not era then self:SetupConfirmation(i) end
    self:SetupEditBox(i)
    self:SetupDropdown(i)
    self:SetupMoneyFrame(i)
    self:SetupItemFrame(i,data)
    self:SetupButtons(i)
    self:SetupAlertIcon(i,data)
    self:SetupStartDelay(i)
    self:SetupExtraButton(i)
    self:SetupProgressBar(i)
    self:SetupElementAnchoring()
end
local function gap(dialog,prev,key)
    local i=dialog.dialogInfo
    local text=prev=="Text" or not era and prev=="ConfirmText"
    if key=="SubText" and (text or prev=="ItemFrame") then return i.normalSizedSubText and -18 or -6 end
    if key=="ItemFrame" then return text and -5 or -16 end
    if key=="ConfirmText" and prev=="Text" then return -16 end
    if key=="EditBox" then return prev=="SubText" and -10 or -8 end
    if key=="GamepadSequence" then return -8 end
    if key=="Dropdown" or (key=="MoneyFrame" or key=="MoneyInputFrame") and (text or prev=="SubText") then return -5 end
    if key=="ButtonContainer" then
        if text and i.button3 and dialog:GetButton(3):IsShown() then return i.text and #i.text<45 and -35 or -20 end
        if prev=="ItemFrame" then return i.compactItemFrame and -9 or -18 end
        return prev=="EditBox" and -12 or -9
    end
    if key=="ProgressBarSpacer" and prev=="ButtonContainer" then return 8 end
    return 0
end
function d:SetupAnchor(key)
    local region,prev=self[key],self[self.previousRegionKey]
    if not region or not region:IsShown() then return end
    region:ClearAllPoints()
    region:SetPoint("TOP",prev or self,prev and "BOTTOM" or "TOP",0,gap(self,self.previousRegionKey,key))
    self.previousRegionKey=key
end
function d:SetupElementAnchoring()
    local i,buttons=self.dialogInfo,self.visibleButtons
    self.previousRegionKey="Text"
    if not era and i.requiresConfirmation then self:SetupAnchor("ConfirmText") end
    local itemFirst=i.itemFrameAboveSubtext and i.hasItemFrame and i.subText
    self:SetupAnchor(itemFirst and "ItemFrame" or "SubText")
    self:SetupAnchor(itemFirst and "SubText" or "ItemFrame")
    for _,k in ipairs({"insertedFrame","MoneyFrame","MoneyInputFrame","Dropdown","EditBox"}) do self:SetupAnchor(k) end
    if not era then self:SetupAnchor("GamepadSequence") end
    if #buttons>0 then
        self:SetupAnchor("ButtonContainer")
        for n,b in ipairs(buttons) do
            b:ClearAllPoints()
            if n==1 then b:SetPoint("TOPLEFT",self.ButtonContainer)
            else b:SetPoint("BOTTOMLEFT",buttons[n-1],"BOTTOMRIGHT",10,0) end
        end
    end
    self:SetupAnchor("ProgressBarSpacer")
end
function d:GetInitialWidth(i)
    if era and self.numButtons==4 then return 574 end
    if era and self.numButtons==3 then return 440 end
    if i.showAlert or i.showAlertGear or i.customAlertIcon or i.closeButton or i.wide then return 420 end
    if i.editBoxWidth and i.editBoxWidth>260 then return math.max(320,(era and self:GetWidth() or 320)+i.editBoxWidth-260) end
    return 320
end
function d:GetButtonSizeInfo()
    local width,n=120,#self.visibleButtons
    for _,b in ipairs(self.visibleButtons) do width=math.max(width,b:GetTextWidth()+20) end
    if n*width+(n-1)*10<self:GetMinimumWidth() then return width,false end
    return 120,true
end
function d:Resize()
    local i=self.dialogInfo
    assertsafe(i~=nil)
    if not i then return end
    local initial=self:GetInitialWidth(i)
    self:SetWidthPadding(0)
    self:SetMinimumWidth(initial)
    local w,expand=self:GetButtonSizeInfo()
    for _,b in ipairs(self.visibleButtons) do b:SetDesiredWidth(expand and math.max(w,b:GetTextWidth())+20 or w) end
    local textWidth=i.wideText and 360 or 290
    self.Text:SetDesiredWidth(textWidth)
    if not era then self.ConfirmText:SetDesiredWidth(textWidth) end
    self.SubText:SetDesiredWidth(i.wideText and 360 or i.normalSizedSubText and 270 or 290)
    self:SetMinimumWidth(self.Text:GetScaledDesiredWidth()*(initial/textWidth))
    if i.height then self:SetFixedHeight(i.height) end
    self:Layout()
    self:Layout()
    local c=self.ButtonContainer
    self:SetWidthPadding(c:IsShown() and math.max(0,self:GetLeft()+16-c:GetLeft())*2 or 0)
    self:Layout()
end
function d:OnUpdate(elapsed)
    StaticPopup_OnUpdate(self,elapsed)
    BaseLayoutMixin.OnUpdate(self)
end
function d:OnEvent() if self:IsVisible() then self:Resize() end end
function d:OnShow()
    StaticPopup_OnShow(self)
    PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
    if StaticPopupDialogs[self.which].hasMoneyInputFrame then self.MoneyInputFrame.gold:SetFocus() end
end
function d:OnHide()
    StaticPopup_OnHide(self)
    PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
    self.MoneyFrame:ClearAllPoints()
    self.MoneyInputFrame:ClearAllPoints()
    self:ClearTextScripts()
end
for _,k in ipairs({"OnHyperlinkClick","OnHyperlinkEnter","OnHyperlinkLeave"}) do
    d[k]=function(self,...) _G["StaticPopup_"..k](self,...) end
end
function item:OnLoad() self:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
function item:OnEvent(event,id)
    if event=="GET_ITEM_INFO_RECEIVED" and id==self.itemID then
        local data=self:GetParent().data
        self:RetrieveInfo(data)
        self:DisplayInfo(data.link,data.name,data.color,data.texture,data.count)
    end
end
function item:SetCustomOnEnter(fn) self.customOnEnter=fn end
function item:OnEnter()
    if self.customOnEnter then self.customOnEnter(self)
    elseif self.link then
        local tooltip=self.tooltip or GameTooltip
        tooltip:SetOwner(self,"ANCHOR_RIGHT")
        tooltip:SetHyperlink(self.link)
    end
end
function item:OnLeave() (self.tooltip or GameTooltip):Hide() end
function item:RetrieveInfo(data)
    local name,_,q,_,_,_,_,_,_,texture=C_Item.GetItemInfo(data.link)
    if name then
        local r,g,b=C_Item.GetItemQualityColor(q)
        data.name,data.color,data.texture=name,{r,g,b,1},texture
        self.itemID=nil
    else
        local id,_,_,_,icon=C_Item.GetItemInfoInstant(data.link)
        local c=RED_FONT_COLOR
        self.itemID=id
        data.name,data.color,data.texture=RETRIEVING_ITEM_INFO,{c.r,c.g,c.b,1},icon
    end
end
local function stack(f,n)
    f.Count:SetShown(n and n>1)
    if n and n>1 then f.Count:SetText(n) end
end
function item:DisplayInfo(link,name,color,texture,count,tooltip)
    self.link,self.tooltip=link,tooltip
    SetItemButtonTexture(self.Item,texture)
    self.Text:SetTextColor(unpack(color or {1,1,1,1}))
    self.Text:SetText(name)
    if link then SetItemButtonQuality(self.Item,select(3,C_Item.GetItemInfo(link)),link) end
    stack(self.Item,count)
end
function item:DisplayInfoFromStandardCallback(location,name,quality,count)
    name=name or C_Item.GetItemName(location)
    quality=quality or C_Item.GetItemQuality(location)
    self.Item:SetItemLocation(location)
    SetItemButtonQuality(self.Item,quality)
    local data=ColorManager.GetColorDataForItemQuality(quality)
    if data then self.Text:SetTextColor(data.color:GetRGB()) end
    self.Text:SetText(name)
    stack(self.Item,count or 0)
end
bind("GameDialogBaseMixin",base)
bind("GameDialogMixin",d)
bind("GameDialogCoverFrameMixin",cover)
bind("StaticPopupItemFrameMixin",item)
bind(nil,{GameDialog_MoneyFrameOnLoad=function(self)
    SmallMoneyFrame_OnLoad(self)
    MoneyFrame_SetType(self,"STATIC")
end})

-- GameDialogDefsUtil rechecks availability at click time.
if GameDialogDefsUtil then
    bind("GameDialogDefsUtil",{OnResurrectButtonClick=function(selected,reason)
        if reason~="clicked" then return end
        local found=false
        for _,choice in pairs(C_DeathInfo.GetSelfResurrectOptions() or {}) do
            if choice.optionType==selected.optionType and choice.id==selected.id and choice.canUse then
                C_DeathInfo.UseSelfResurrectOption(choice.optionType,choice.id)
                found=true
                break
            end
        end
        if not found then RepopMe() end
        if CannotBeResurrected() then return true end
    end})
end
