-- Blizzard_MoneyFrame/Shared and the Classic and Mainline frame scripts.
local st,installed,era=...
local function bind(name,methods,target)
    local owner=target or name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and owner[key]==st.generated[path] then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_moneydisplay.lua"
            installed[#installed+1]=path
        end
    end
end
-- CvarUtil.lua. A lazy census table otherwise evaluates as true even for "0".
local registry=CVarCallbackRegistry
if registry and not rawget(registry,"GetCVarValueBool") then
    function registry:GetCVarValueBool(key)
        local value=GetCVar(key)
        return value~=nil and value~="0"
    end
end
local api={}
local coins={"Gold","Silver","Copper"}
function api.GetMoneyFrame(frame)
    if type(frame)=="table" then return frame end
    if type(frame)=="string" then return _G[frame] end
    return nil
end
local suffix={yellow="Yellow",red="Red",green="Green",gray="Gray"}
function api.SetMoneyFrameColorByFrame(frame,color)
    local font="NumberFontNormalLargeRight"
    if frame.small and frame.small~=0 then
        font=frame.isUserScaled and frame.isUserScaled~=0 and "UserScaledFontNumberNormalRight" or "NumberFontNormalRight"
    end
    local obj=_G[font..(suffix[color] or "")] or _G[font]
    for _,key in ipairs(coins) do frame[key.."Button"]:SetNormalFontObject(obj) end
end
function api.SetMoneyFrameColor(name,color)
    local frame=GetMoneyFrame(name)
    if frame then SetMoneyFrameColorByFrame(frame,color) end
end
function api.GetDenominationsFromCopper(amount) return C_CurrencyInfo.GetCoinText(amount," ") end
function api.MoneyFrame_UpdateTrialErrorButton(frame)
    local balance=GetMoney()-GetCursorMoney()-GetPlayerTradeMoney()
    if frame.trialErrorButton then
        local _,cap=GetRestrictedAccountData()
        frame.trialErrorButton:SetShown(GameLimitedMode_IsActive() and balance>=cap)
    end
    return balance
end
local events={PLAYER_MONEY="PLAYER",PLAYER_TRADE_MONEY="PLAYER_TRADE",TRADE_MONEY_CHANGED="TARGET_TRADE",
    SEND_MAIL_MONEY_CHANGED="SEND_MAIL",SEND_MAIL_COD_CHANGED="SEND_MAIL_COD",
    GUILDBANK_UPDATE_MONEY="GUILDBANK",GUILDBANK_UPDATE_WITHDRAWMONEY="GUILDBANKWITHDRAW"}
if era then events.GUILDBANKLOG_UPDATE="GUILDBANKCASHFLOW" else events.ACCOUNT_MONEY="ACCOUNT" end
local function register(frame)
    for _,name in ipairs({"PLAYER_MONEY","PLAYER_TRADE_MONEY","TRADE_MONEY_CHANGED",
        "SEND_MAIL_MONEY_CHANGED","SEND_MAIL_COD_CHANGED","TRIAL_STATUS_UPDATE"}) do frame:RegisterEvent(name) end
    if not era then frame:RegisterEvent("ACCOUNT_MONEY") end
end
local function onEvent(name)
    return function(frame) frame:RegisterEvent(name) end
end
local types=st.moneyTypes
if types then
    types.PLAYER_TRADE={collapse=1,canPickup=1,UpdateFunc=function() return GetPlayerTradeMoney() end,
        PickupFunc=function(_,amount) C_TradeInfo.PickupTradeMoney(amount) end,
        DropFunc=function() C_TradeInfo.AddTradeMoney() end}
    types.TARGET_TRADE={collapse=1,UpdateFunc=function() return GetTargetTradeMoney() end}
    types.SEND_MAIL={canPickup=1,showSmallerCoins="Backpack",UpdateFunc=function() return GetSendMailMoney() end,
        PickupFunc=function(_,amount) PickupSendMailMoney(amount) end,DropFunc=function() AddSendMailMoney() end}
    types.SEND_MAIL_COD={canPickup=1,collapse=1,UpdateFunc=function() return GetSendMailCOD() end,
        PickupFunc=function(_,amount) PickupSendMailCOD(amount) end,DropFunc=function() AddSendMailCOD() end}
    types.ACCOUNT={collapse=1,showSmallerCoins="Backpack",OnloadFunc=onEvent("ACCOUNT_MONEY"),
        UpdateFunc=function() return C_Bank.FetchDepositedMoney(Enum.BankType.Account) end}
    types.GUILDBANK={collapse=1,showSmallerCoins="Backpack",OnloadFunc=onEvent("GUILDBANK_UPDATE_MONEY"),
        UpdateFunc=function() return GetGuildBankMoney()-GetCursorMoney() end,
        PickupFunc=function(_,amount) PickupGuildBankMoney(amount) end,DropFunc=function() DropCursorMoney() end}
    types.GUILDBANKWITHDRAW={collapse=1,showSmallerCoins="Backpack",OnloadFunc=onEvent("GUILDBANK_UPDATE_WITHDRAWMONEY"),
        UpdateFunc=function(frame) frame:GetParent():UpdateWithdrawMoney() return nil end}
    types.GUILDBANKCASHFLOW={collapse=1,showSmallerCoins="Backpack",OnloadFunc=onEvent("GUILDBANKLOG_UPDATE"),
        UpdateFunc=function() GuildBankFrame_UpdateCashFlowMoney() return nil end}
end
local function typeInfo(kind)
    return kind and st.moneyTypes and st.moneyTypes[kind]
end
function api.MoneyFrame_OnLoadMoneyType(frame,kind)
    kind=kind or frame.moneyType
    local info=typeInfo(kind)
    if not info then return false end
    if info.OnloadFunc then info.OnloadFunc(frame) end
    MoneyFrame_SetType(frame,kind)
    return true
end
function api.MoneyFrame_OnLoad(frame,kind)
    register(frame)
    if era then MoneyFrame_SetType(frame,"PLAYER") else MoneyFrame_OnLoadMoneyType(frame,kind or "PLAYER") end
end
function api.SmallMoneyFrame_OnLoad(frame,kind)
    if era then
        if kind then
            local info=typeInfo(kind)
            if not (info and info.OnloadFunc) then return end
            info.OnloadFunc(frame)
        else register(frame) end
        frame.small=1
        MoneyFrame_SetType(frame,kind or "PLAYER")
    elseif not MoneyFrame_OnLoadMoneyType(frame,kind) then
        register(frame)
        MoneyFrame_SetType(frame,"PLAYER")
    end
end
function api.MoneyFrame_OnEvent(frame,event)
    if not frame.info or not frame:IsVisible() then return end
    local kind=frame.moneyType
    if kind=="PLAYER" and event=="TRIAL_STATUS_UPDATE" then
        MoneyFrame_UpdateTrialErrorButton(frame)
    elseif events[event] and (events[event]==kind or kind=="PLAYER" and
        (event=="PLAYER_TRADE_MONEY" or event=="SEND_MAIL_MONEY_CHANGED" or event=="SEND_MAIL_COD_CHANGED")) then
        MoneyFrame_UpdateMoney(frame)
    end
end
function api.MoneyFrame_SetDisplayForced(frame,value) frame.forceShow=value end
function api.MoneyFrame_OnHide(frame)
    if frame.hasPickup==1 then MoneyInputFrame_ClosePopup() frame.hasPickup=0 end
end
function api.MoneyFrame_OnEnter(frame)
    if not frame.showTooltip then return end
    local tip=era and GameTooltip or GetAppropriateTooltip()
    tip:SetOwner(frame.CopperButton,"ANCHOR_TOPRIGHT",20,2)
    GameTooltip_AddHighlightLine(tip,MoneyFormatterUtil.FormatMoney(frame.staticMoney,MoneyFormatterPresets.ShowLowerWithZero))
    tip:Show()
end
function api.MoneyFrame_OnLeave(frame)
    if frame.showTooltip then
        local tip=era and GameTooltip or GetAppropriateTooltip()
        tip:Hide()
    end
end
local popupOwner
function api.MoneyInputFrame_OpenPopup(frame)
    if not era and frame.showCurrencyTracking then
        if CharacterFrame then CharacterFrame:ToggleTokenFrame() end
        return
    end
    if popupOwner then popupOwner.hasPickup=0 end
    if frame and frame.info.canPickup then
        popupOwner=frame
        frame.hasPickup=1
        StaticPopup_Show("PICKUP_MONEY")
    end
end
function api.MoneyInputFrame_ClosePopup()
    popupOwner=nil
    StaticPopup_Hide("PICKUP_MONEY")
end
function api.MoneyInputFrame_PickupPlayerMoney(frame)
    local amount=MoneyInputFrame_GetCopper(frame)
    if amount>GetMoney() then
        if era or UIErrorsFrame then UIErrorsFrame:AddMessage(ERR_NOT_ENOUGH_MONEY,1,0.1,0.1,1) end
    else PickupPlayerMoney(amount) end
end
bind(nil,api)

local denom,display={},{}
local symbols={}
for _,key in ipairs(coins) do
    for _,prefix in ipairs({"","AuctionHouse"}) do
        local kind=MoneyDenominationDisplayType[prefix..key]
        if kind then symbols[kind]=_G[key:upper().."_AMOUNT_SYMBOL"] end
    end
end
function denom:OnLoad()
    self.amount=0
    assert(self.displayType,"A money denomination display needs a type.")
    self:UpdateDisplayType()
end
function denom:SetDisplayType(kind) self.displayType=kind self:UpdateDisplayType() end
function denom:UpdateDisplayType()
    local kind,texture,l,r,b,t=unpack(self.displayType)
    if kind==2 then self.Icon:SetAtlas(texture) self.Icon:SetSize(12,14)
    else self.Icon:SetTexture(texture) self.Icon:SetSize(13,13) end
    self.Icon:SetTexCoord(l or 0,r or 1,b or 0,t or 1)
    self:UpdateWidth()
end
function denom:SetFontObject(font) self.Text:SetFontObject(font) self:UpdateWidth() end
function denom:GetFontObject() return self.Text:GetFontObject() end
function denom:SetFontAndIconDisabled(disabled)
    self:SetFontObject(disabled and PriceFontGray or PriceFontWhite)
    self.Icon:SetAlpha(disabled and 0.5 or 1)
end
function denom:SetFormatter(fn) self.formatter=fn end
function denom:IsForcedHidden() return self.forcedHidden end
function denom:ShowsZeroAmount() return self.showsZeroAmount end
function denom:ShouldBeShown()
    return not self:IsForcedHidden() and self.amount~=nil and (self.amount>0 or self:ShowsZeroAmount())
end
function denom:SetForcedHidden(value) self.forcedHidden=value self:SetShown(self:ShouldBeShown()) end
function denom:SetShowsZeroAmount(value) self.showsZeroAmount=value self:SetShown(self:ShouldBeShown()) end
function denom:UpdateWidth()
    local pad=2+(self.Icon:IsShown() and self.Icon:GetWidth() or 0)
    self.Text:SetPoint("RIGHT",-pad,0)
    self:SetWidth(self.Text:GetStringWidth()+pad)
end
function denom:SetAmount(amount)
    self.amount=amount
    local show=self:ShouldBeShown()
    self:SetShown(show)
    if not show then return end
    local text=amount
    if self.formatter then text=self.formatter(amount) end
    local accessible=CVarCallbackRegistry:GetCVarValueBool("colorblindMode")
    if accessible then text=text..symbols[self.displayType] end
    self.Text:SetText(text)
    self.Icon:SetShown(not accessible)
    self:UpdateWidth()
end
function display:OnLoad()
    self.CopperDisplay:SetShowsZeroAmount(true)
    self.SilverDisplay:SetShowsZeroAmount(true)
    self.GoldDisplay:SetShowsZeroAmount(self.alwaysShowGold)
    self.GoldDisplay:SetFormatter(BreakUpLargeNumbers)
    if self.useAuctionHouseCopperValue then self.hideCopper=not C_AuctionHouse.SupportsCopperValues() end
    if self.hideCopper then self.CopperDisplay:SetForcedHidden(true) end
    if self.useAuctionHouseIcons then
        for _,key in ipairs(coins) do self[key.."Display"]:SetDisplayType(MoneyDenominationDisplayType["AuctionHouse"..key]) end
    end
    self:UpdateAnchoring()
end
for _,method in ipairs({"SetFontObject","SetFontAndIconDisabled"}) do
    display[method]=function(self,value)
        for i=3,1,-1 do
            local coin=self[coins[i].."Display"]
            coin[method](coin,value)
        end
        if self.resizeToFit then self:UpdateWidth() end
    end
end
function display:GetFontObject() return self.CopperDisplay:GetFontObject() end
function display:SetResizeToFit(value) self.resizeToFit=value end
function display:GetAmount() return self.rawCopper end
function display:SetAmount(value)
    self.rawCopper=value
    self.GoldDisplay:SetAmount(math.floor(value/10000))
    self.SilverDisplay:SetAmount(math.floor(value/100)%100)
    self.CopperDisplay:SetAmount(value%100)
    if self.resizeToFit then self:UpdateWidth() else self:UpdateAnchoring() end
end
function display:UpdateWidth()
    local width
    for _,key in ipairs(coins) do
        local coin=self[key.."Display"]
        if coin:IsShown() then width=width and width+36 or coin:GetWidth() end
    end
    self:SetWidth(width or 0)
end
function display:UpdateAnchoring()
    local gold,silver,copper=self.GoldDisplay,self.SilverDisplay,self.CopperDisplay
    for _,coin in ipairs({gold,silver,copper}) do coin:ClearAllPoints() end
    if self.leftAlign then
        gold:SetPoint("LEFT")
        local function after(coin,previous)
            if previous:ShouldBeShown() then coin:SetPoint("RIGHT",previous,"RIGHT",36,0)
            else coin:SetPoint("LEFT",previous,"LEFT") end
        end
        after(silver,gold)
        after(copper,silver)
    else
        copper:SetPoint("RIGHT")
        if copper:ShouldBeShown() then silver:SetPoint("RIGHT",-36,0)
        else silver:SetPoint("RIGHT",copper,"RIGHT") end
        gold:SetPoint("RIGHT",silver,"RIGHT",silver:ShouldBeShown() and -36 or 0,0)
    end
end
bind("MoneyDenominationDisplayMixin",denom)
bind("MoneyDisplayFrameMixin",display)

-- Blizzard_SharedXML/MoneyFormatter.lua. Presets carry separate mutable options.
local mode,zero,currency=MoneyFormatterDisplayMode,MoneyFormatterZeroDisplayMode,Enum.CurrencyType
local config,fmt={},{}
function config:Init()
    self.displayMode,self.zeroDisplayMode=mode.Texture,zero.Collapse
    self.minDenomination,self.showMinDenominationAtZero=currency.Copper,false
    self.zeroDisplayText,self.valueFormatter=nil,nil
    self:SetTextureMarkupOptions(14,14,2,0)
end
for _,key in ipairs({"DisplayMode","ZeroDisplayMode","MinDenomination","ShowMinDenominationAtZero","ValueFormatter","ZeroDisplayText"}) do
    local field=key:sub(1,1):lower()..key:sub(2)
    config["Get"..key]=function(self) return self[field] end
    config["Set"..key]=function(self,value) self[field]=value end
end
function config:SetTextureMarkupOptions(w,h,x,y)
    self.textureWidth,self.textureHeight,self.textureOffsetX,self.textureOffsetY=w,h,x or 0,y or 0
end
function config:GetTextureMarkupOptions()
    return self.textureWidth,self.textureHeight,self.textureOffsetX,self.textureOffsetY
end
function config:GetDenominationAtlas(kind) return self.DenominationAtlases[kind] end
function config:GetDenominationAbbreviation(kind) return self.DenominationAbbreviations[kind] end
function config:GetDenominationFullText(kind) return self.DenominationFullTexts[kind] end
function fmt.CreateFormatterConfig() return CreateAndInitFromMixin(MoneyFormatterConfigMixin) end
function fmt.GetAppropriateDisplayMode(c)
    local selected=c:GetDisplayMode()
    if selected==mode.Texture and CVarCallbackRegistry:GetCVarValueBool("colorblindMode") then return mode.Abbreviated end
    return selected
end
function fmt.GetDenominationAmount(amount,kind)
    if kind==currency.Gold then return math.floor(amount/10000) end
    if kind==currency.Silver then return math.floor(amount/100)%100 end
    if kind==currency.Copper then return math.fmod(amount,100) end
    assertsafe(false,"attempted to get value for an unsupported denomination")
    return 0
end
function fmt.BreakUpLargeNumbers(n,kind)
    return kind==currency.Gold and BreakUpLargeNumbers(n) or tostring(n)
end
function fmt.FormatDenominationValue(c,kind,n)
    local fn=c:GetValueFormatter()
    if fn then
        local result=fn(n,kind)
        if result~=nil then return result end
    end
    return tostring(n)
end
function fmt.FormatTextureDenomination(c,kind,text)
    return text..CreateAtlasMarkup(c:GetDenominationAtlas(kind),c:GetTextureMarkupOptions())
end
function fmt.FormatFullDenomination(c,kind,text) return string.format(c:GetDenominationFullText(kind),text) end
function fmt.FormatAbbreviatedDenomination(c,kind,text) return text..c:GetDenominationAbbreviation(kind) end
function fmt.FormatDenomination(c,kind,n)
    local text=fmt.FormatDenominationValue(c,kind,n)
    local selected=fmt.GetAppropriateDisplayMode(c)
    if selected==mode.Texture then return fmt.FormatTextureDenomination(c,kind,text) end
    if selected==mode.Abbreviated then return fmt.FormatAbbreviatedDenomination(c,kind,text) end
    if selected==mode.Full then return fmt.FormatFullDenomination(c,kind,text) end
    assertsafe(false,"attempted to format denomination with an unsupported display mode")
    return text
end
function fmt.ShouldIncludeDenomination(c,kind,n,started,total)
    local policy=c:GetZeroDisplayMode()
    if policy~=zero.ShowAll and policy~=zero.ShowLower and policy~=zero.Collapse then
        assertsafe(false,"attempted to evaluate inclusion for an unsupported zero display mode")
    end
    if n>0 or policy==zero.ShowAll or policy==zero.ShowLower and started then return true end
    return total==0 and c:GetShowMinDenominationAtZero() and kind==c:GetMinDenomination()
end
function fmt.FormatMoney(total,c)
    if total<0 then assertsafe(false,"attempted to format a negative copper value") total=0 end
    if total==0 and c:GetZeroDisplayText() then return c:GetZeroDisplayText() end
    local parts={}
    for _,coin in ipairs(coins) do
        local kind=currency[coin]
        if kind>=c:GetMinDenomination() then
            local n=fmt.GetDenominationAmount(total,kind)
            if fmt.ShouldIncludeDenomination(c,kind,n,#parts>0,total) then
                parts[#parts+1]=fmt.FormatDenomination(c,kind,n)
            end
        end
    end
    return table.concat(parts," ")
end
bind("MoneyFormatterConfigMixin",config)
bind("MoneyFormatterUtil",fmt)
local function attachTables(target)
    for _,field in ipairs({"DenominationAtlases","DenominationAbbreviations","DenominationFullTexts"}) do
        target[field]=MoneyFormatterConfigMixin[field]
    end
end
if st.generated["GameTooltipMoneyFormat.Init"] then
    attachTables(GameTooltipMoneyFormat)
    GameTooltipMoneyFormat.valueFormatter=MoneyFormatterUtil.BreakUpLargeNumbers
end
for _,name in ipairs({"Compact","CompactWithZero","ShowLowerWithZero","ShowAll"}) do
    local preset=MoneyFormatterPresets[name]
    bind("MoneyFormatterPresets."..name,config,preset)
    if preset.Init==config.Init then
        attachTables(preset)
        preset:Init()
        preset:SetValueFormatter(MoneyFormatterUtil.BreakUpLargeNumbers)
        preset:SetShowMinDenominationAtZero(name=="CompactWithZero" or name=="ShowLowerWithZero")
        if name=="ShowLowerWithZero" then preset:SetZeroDisplayMode(zero.ShowLower)
        elseif name=="ShowAll" then preset:SetZeroDisplayMode(zero.ShowAll) end
    end
end
