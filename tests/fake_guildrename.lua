-- Blizzard_SharedXMLBase/TimedCallback.lua
local st,installed,era=...
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_guildrename.lua"
            installed[#installed+1]=path
        end
    end
end
local timed={}
function timed:SetCheckDelaySeconds(delay) self.delay=delay end
function timed:Cancel()
    if self.timer then self.timer:Cancel() self.timer=nil end
end
function timed:ClearTimer() self:Cancel() end
function timed:RunCallbackAsync(fn)
    self:Cancel()
    self.timer=C_Timer.NewTimer(self.delay or 1,fn)
end
bind("TimedCallbackMixin",timed)
if era or not rawget(_G,"GuildRenameFrameMixin") then return end
bind("GuildRenameFlowMixin",timed)

-- Blizzard_GuildRename.xml
function st.setupGuildRenameFrame(f)
    f:Hide()
    Mixin(f,UIThemeContainerMixin,GuildRenameFrameMixin)
    f:UIThemeContainerFrame_OnPreLoad()
    local function tip(region,methods)
        Mixin(region,methods)
        region:SetScript("OnEnter",region.OnEnter)
        region:SetScript("OnLeave",region.OnLeave)
    end
    local title,flow=f.TitleFlow,f.RenameFlow
    title:Hide()
    flow:Hide()
    Mixin(title,GuildRenameTitleFlowMixin)
    Mixin(flow,GuildRenameFlowMixin)
    for _,b in ipairs({title.RenameOption,title.RefundOption}) do Mixin(b,GossipTitleButtonMixin) end
    title:SetScript("OnUpdate",title.OnUpdate)
    title:OnLoad()
    -- Both stock spinners inherit SpinnerTemplate and receive contrast changes.
    for _,owner in ipairs({f,flow}) do
        owner.Spinner=CreateFrame("Frame",nil,owner,"SpinnerTemplate")
        owner.Spinner:SetFrameStrata("HIGH")
        owner.Spinner:Hide()
    end
    f.Spinner:SetPoint("CENTER")
    flow.Spinner:SetFrameLevel(3)
    flow.Spinner:SetSize(25,25)
    flow.Spinner:SetPoint("LEFT",flow.NameBox,"RIGHT",10,0)
    flow.NameBox.Instructions:SetText(GUILD_RENAME_EDITBOX_INSTRUCTIONS)
    flow.Description:SetText(GUILD_RENAME_DESCRIPTION)
    flow.CostLabel:SetText(GUILD_RENAME_COSTS_LABEL)
    MoneyFrame_OnLoad(flow.CostFrame)
    flow:SetScript("OnShow",flow.OnShow)
    flow:OnLoad()
    -- Programmatic changes, including a reserved name, also start a delayed check.
    local setText=flow.NameBox.SetText
    flow.NameBox.SetText=function(box,text)
        local old=box:GetText()
        setText(box,text)
        if box:GetText()~=old then box:GetScript("OnTextChanged")(box,false) end
    end
    tip(f.ContextButton,GuildRenameContextButtonMixin)
    tip(f.GuildIcon,GuildIconDisplayMixin)
    tip(f.MoneyFrame,SimpleTooltipRegionMixin)
    SmallMoneyFrame_OnLoad(f.MoneyFrame)
    f:SetScript("OnShow",f.OnShow)
    f:SetScript("OnHide",f.OnHide)
    f:SetScript("OnEvent",f.OnEvent)
    f:OnLoad()
end

-- Blizzard_GuildRename/Blizzard_GuildRename.lua
local tip={}
function tip:SetTooltip(text) self.tooltip=text end
function tip:OnEnter()
    if self.tooltip then
        local tooltip=GetAppropriateTooltip()
        tooltip:SetOwner(self,self.tooltipAnchor or "ANCHOR_RIGHT")
        GameTooltip_SetTitle(tooltip,self.tooltip,nil,true)
        tooltip:Show()
    end
end
function tip:OnLeave() GameTooltip_HideTooltip(GetAppropriateTooltip()) end
bind("SimpleTooltipRegionMixin",tip)
bind("GuildIconDisplayMixin",tip)
bind("GuildRenameContextButtonMixin",{OnLeave=tip.OnLeave,SetTooltip=tip.SetTooltip})

local E=Enum.GuildErrorType
local messages={
    [E.Success]="",[E.UnknownError]=GUILD_RENAME_ERROR_UNKNOWN,
    [E.NameInvalid]=GUILD_RENAME_ERROR_NAME_INVALID,[E.NameAlreadyExists]=GUILD_RENAME_ERROR_NAME_ALREADY_EXISTS,
    [E.NoPermisson]=GUILD_RENAME_ERROR_NO_PERMISSION,[E.NotEnoughMoney]=GUILD_RENAME_ERROR_NOT_ENOUGH_MONEY,
    [E.TooMuchMoney]=GUILD_RENAME_ERROR_TOO_MUCH_MONEY,[E.InCooldown]=GUILD_RENAME_ERROR_IN_COOLDOWN,
    [E.ReservationExpired]=GUILD_RENAME_ERROR_RESERVATION_EXPIRED,
}
local function message(code) return messages[code] or messages[E.UnknownError] end
local titleMode,renameMode=1,2
local frame={}
local events={
    GUILD_RENAME_STATUS_UPDATE="OnGuildRenameStatusUpdate",
    GUILD_RENAME_NAME_CHECK="OnGuildRenameNameCheck",
    GUILD_RENAME_REFUND_RESULT="OnGuildRenameRefundResult",
    REQUESTED_GUILD_RENAME_RESULT="OnRequestedGuildRenameResult",
}
function frame:OnLoad()
    self.modeFrames={}
    for event in pairs(events) do self:RegisterEvent(event) end
    RegisterUIPanel(self,{area="left",pushable=0})
    self.ContextButton:SetScript("OnClick",function(_,button)
        if button~="LeftButton" then return end
        if self:GetMode()==renameMode then self.RenameFlow:CheckRequestNameChange()
        else HideUIPanel(self) end
    end)
    local title,flow=self.TitleFlow,self.RenameFlow
    self:RegisterFontStrings(title.Description,title.RefundOption:GetFontString(),title.RenameOption:GetFontString(),
        flow.Description,flow.CostLabel)
    self:RegisterFrames(self.Spinner,flow.Spinner)
    self:RegisterBackgroundTexture(self.Background)
    self:AddModeFrame(titleMode,title)
    self:AddModeFrame(renameMode,flow)
    MoneyFrame_SetMaxDisplayWidth(self.MoneyFrame,160)
    MoneyFrame_SetDisplayForced(self.MoneyFrame,true)
end
function frame:OnShow()
    self:SetPortraitToUnit("npc")
    self:SetTitle(UnitName("npc"))
end
function frame:OnHide() C_PlayerInteractionManager.ClearInteraction(Enum.PlayerInteractionType.GuildRename) end
function frame:OnEvent(event,...)
    local handler=events[event]
    if handler then self[handler](self,...) end
end
function frame:AddModeFrame(mode,child)
    self.modeFrames[mode]=child
    child:SetManager(self)
end
function frame:SetSpinnerShown(shown) self.Spinner:SetShown(shown) end
function frame:OnGuildRenameStatusUpdate(status)
    self.status=status
    if C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType.GuildRename) then
        if self:IsShown() then self:UpdateInteractionMode() else self:BeginInteractionMode() end
    end
end
function frame:GetRenamePermissionStatus() return self:IsPlayerGuildMaster() and E.Success or E.NoPermisson end
function frame:GetNameChangeRequestStatus()
    if not self:IsRenameEnabled() then return E.UnknownError end
    local permission=self:GetRenamePermissionStatus()
    if permission~=E.Success then return permission end
    return self:IsRenameCooldownActive() and E.InCooldown or E.Success
end
function frame:HasStatus() return self.status~=nil end
function frame:GetExecuteNameChangeStatus()
    if self:GetCurrentGuildMoney()<self:GetRenameCost() then return E.NotEnoughMoney end
    if not self:GetNameCheckPassed() then return E.NameInvalid end
    return self:GetNameChangeRequestStatus()
end
function frame:HasRenamePermission() return self:GetRenamePermissionStatus()==E.Success end
function frame:SetNameCheckPassed(passed) self.nameCheckPassed=passed end
function frame:GetNameCheckPassed() return self.nameCheckPassed end
function frame:IsPlayerGuildMaster() return self.status and self.status.isPlayerGuildMaster end
function frame:GetRenameCost() return self.status and self.status.renamePrice or math.huge end
function frame:GetCurrentGuildMoney() return self.status and self.status.currentGuildMoney or 0 end
function frame:IsRenameEnabled() return self.status and self.status.isNameChangeEnabled end
function frame:GetRefundAmount() return self.status and self.status.refundAmount or 0 end
function frame:GetRefundTimeRemaining() return math.max(self.status.refundEligibleEndTime-GetTime(),0) end
function frame:GetRenameCooldownRemaining() return math.max(self.status.nextRenameTime-GetTime(),0) end
function frame:IsRenameCooldownActive()
    local t=self.status and self.status.nextRenameTime
    return t~=nil and t~=0 and GetTime()<t
end
function frame:GetPreviousGuildName() return self.status and self.status.oldGuildName or UNKNOWN end
function frame:IsReservedNameValid()
    local name=self.status and self.status.reservedName
    return name~=nil and name~="" and GetTime()<self.status.reservedNameExpirationTime
end
function frame:GetReservedName()
    if self:IsReservedNameValid() then return self.status.reservedName end
end
function frame:NameMatchesExistingReservation(text) return self:GetReservedName()==text end
function frame:OnGuildRenameNameCheck(name,code,token)
    self.renameCheckStatusCode=code
    self.renameCheckNameError=token and _G[token] or ""
    self.renameCheckDesiredName=name
    self:SetNameCheckPassed(code==E.Success)
    self.RenameFlow:UpdateFlowNameStatus()
    self:UpdateFromMode()
end
function frame:GetNameCheckStatus()
    return self.renameCheckDesiredName or "",self.renameCheckStatusCode,self.renameCheckNameError
end
function frame:OnRequestedGuildRenameResult(name,status)
    if status==E.Success then HideUIPanel(self)
    else
        self:OnGuildRenameFlowStatusResponse(name,status)
        self:BeginInteraction()
    end
end
function frame:OnGuildRenameRefundResult(name,status) self:OnGuildRenameFlowStatusResponse(name,status) end
function frame:OnGuildRenameFlowStatusResponse(_,status)
    if status==E.Success then self:BeginInteraction()
    else UIErrorsFrame:AddExternalErrorMessage(message(status)) end
end
function frame:BeginInteraction()
    self.status=nil
    if C_GuildInfo.RequestRenameStatus() then self:BeginInteractionMode()
    else
        ChatFrameUtil.DisplaySystemMessageInPrimary(GUILD_RENAME_ERROR_MUST_BE_IN_A_GUILD)
        HideUIPanel(self)
    end
end
function frame:GetRenameModeFromStatus()
    return self:GetNameChangeRequestStatus()==E.Success and renameMode or titleMode
end
function frame:BeginInteractionMode(force)
    if not self:IsShown() then ShowUIPanel(self) end
    self:UpdateInteractionMode(force)
    self:UpdateTheme()
end
function frame:UpdateInteractionMode(force)
    self.mode=force or self:GetRenameModeFromStatus()
    for mode,child in pairs(self.modeFrames) do child:SetShown(mode==self.mode) end
    self:SetSpinnerShown(false)
    self.modeFrames[self.mode]:UpdateFromStatus()
    self:UpdateFromMode()
end
function frame:GetMode() return self.mode end
function frame:UpdateFromMode()
    if self:GetMode()==renameMode then
        MoneyFrame_Update(self.MoneyFrame,self:GetCurrentGuildMoney())
        self.MoneyFrame:Show()
        self.ContextButton:SetToGuildRename(self:GetExecuteNameChangeStatus())
        self.GuildIcon:UpdateTabard()
    else
        self.MoneyFrame:Hide()
        self.ContextButton:SetToGoodbye()
        self.GuildIcon:Hide()
    end
end
bind("GuildRenameFrameMixin",frame)

local managed={}
function managed:SetManager(manager) self.manager=manager end
function managed:GetManager() return self.manager end
for _,kind in ipairs({"GuildRenameManagedFlowMixin","GuildRenameFlowMixin","GuildRenameTitleFlowMixin"}) do bind(kind,managed) end
local function money(amount)
    return GetMoneyString(amount,MoneyStringConstants.SeparateThousands,MoneyStringConstants.CheckGoldThreshold)
end
local flow={}
function flow:OnLoad()
    self:SetCheckDelaySeconds(1)
    self.NameBox:SetScript("OnTextChanged",function(box,user)
        local text=box:GetText()
        local hasText=text and text~=""
        box.Instructions:SetShown(not hasText)
        self:ClearRenameStatus()
        self.desiredName=text
        self.Spinner:SetShown(user and hasText)
        self:RunCallbackAsync(function()
            if hasText and box:IsVisible() then C_GuildInfo.RequestRenameNameCheck(text) end
        end)
    end)
    self.NameBox:SetScript("OnEnterPressed",function(box)
        self:CheckRequestNameChange()
        box:ClearFocus()
    end)
    MoneyFrame_SetType(self.CostFrame,"STATIC")
end
function flow:CheckRequestNameChange()
    local manager=self:GetManager()
    if manager:GetExecuteNameChangeStatus()==E.Success then
        StaticPopup_Show("CONFIRM_PURCHASE_GUILD_RENAME",money(manager:GetRenameCost()),self:GetDesiredName(),
            {desiredName=self:GetDesiredName()})
    end
end
function flow:UpdateFromStatus()
    MoneyFrame_Update(self.CostFrame,self:GetManager():GetRenameCost())
    local name=self:GetManager():GetReservedName()
    if name then self.NameBox:SetText(name) end
end
function flow:GetDesiredName() return self.desiredName or "" end
function flow:UpdateFlowNameStatus()
    local name,code,detail=self:GetManager():GetNameCheckStatus()
    local ok=code==E.Success
    self.Spinner:Hide()
    self.Status:SetShown(#name>0)
    self.Status:SetAtlas(ok and "common-icon-checkmark" or "common-icon-redx",TextureKitConstants.UseAtlasSize)
    self.StatusText:SetText(ok and " " or code==E.NameInvalid and detail or message(code))
end
function flow:ClearRenameStatus()
    self:GetManager():SetNameCheckPassed(false)
    self.Status:Hide()
    self.StatusText:SetText(" ")
end
function flow:OnShow()
    self.NameBox:SetText("")
    self.NameBox.Instructions:Show()
    self.NameBox:SetFocus()
    self:ClearRenameStatus()
end
bind("GuildRenameFlowMixin",flow)

local title={}
function title:OnLoad()
    self.RenameOption:SetScript("OnClick",function(_,button)
        if button=="LeftButton" then self:GetManager():BeginInteractionMode(renameMode) end
    end)
    self.RefundOption:SetScript("OnClick",function(_,button)
        if button~="LeftButton" then return end
        local manager=self:GetManager()
        local text=GUILD_RENAME_REFUND_DIALOG_TEXT:format(GetGuildInfo("player"),manager:GetPreviousGuildName(),
            money(manager:GetRefundAmount()))
        local dialog=StaticPopup_Show("CONFIRM_GUILD_RENAME_REFUND",text)
        StaticPopup_SetTimeLeft(dialog,manager:GetRefundTimeRemaining())
    end)
end
function title:OnUpdate() self:UpdateOptions() end
function title:UpdateOptions()
    local manager=self:GetManager()
    if not manager:HasStatus() then return end
    local allowed=self.hasRenamePermission
    local cooldown,remaining=manager:GetRenameCooldownRemaining(),manager:GetRefundTimeRemaining()
    local rename,refund=self.RenameOption,self.RefundOption
    rename:SetShown(allowed or cooldown>0)
    if allowed or cooldown>0 then
        rename:SetEnabled(allowed and cooldown==0)
        rename:SetTextAndResize(cooldown>0 and GUILD_RENAME_OPTIONS_RENAME_COOLDOWN:format(self:FormatTime(cooldown))
            or GUILD_RENAME_OPTIONS_RENAME_AVAILABLE)
    end
    refund:SetShown(allowed and remaining>0)
    if allowed and remaining>0 then
        refund:Enable()
        refund:SetTextAndResize(GUILD_RENAME_OPTIONS_REFUND:format(self:FormatTime(remaining)))
    end
end
function title:UpdateFromStatus()
    local manager=self:GetManager()
    self.Description:Hide()
    self.RenameOption:Hide()
    self.RefundOption:Hide()
    self.hasRenamePermission=false
    if manager:IsRenameEnabled() and manager:HasRenamePermission() then
        self.Description:SetText(GUILD_RENAME_OPTIONS_DESCRIPTION)
        self.Description:Show()
        self.hasRenamePermission=true
        self:UpdateOptions()
    else
        local ready=manager:HasStatus()
        self.Description:SetShown(ready)
        manager:SetSpinnerShown(not ready)
        if ready then
            self.Description:SetText(manager:HasRenamePermission() and GUILD_RENAME_OPTIONS_DESCRIPTION_DISABLED
                or GUILD_RENAME_ERROR_NO_PERMISSION)
        end
    end
end
function title:FormatTime(seconds) return self.timeFormatter:Format(seconds) end
bind("GuildRenameTitleFlowMixin",title)
local context={}
function context:SetToGuildRename(status)
    self.renameStatus=status
    self:SetText(GUILD_RENAME_COMMAND_DO_RENAME)
    self:SetEnabled(status==E.Success)
end
function context:SetToGoodbye()
    self.renameStatus=nil
    self:SetText(GOODBYE)
    self:Enable()
end
function context:OnEnter()
    if self.renameStatus and self.renameStatus~=E.Success then
        self:SetTooltip(message(self.renameStatus))
        SimpleTooltipRegionMixin.OnEnter(self)
    end
end
bind("GuildRenameContextButtonMixin",context)
local icon={}
function icon:UpdateTabard()
    local emblem=select(10,GetGuildLogoInfo())
    local info=C_GuildInfo.GetGuildTabardInfo("player")
    self:SetShown(emblem and info)
    if emblem and info then
        local color=info.backgroundColor
        self.TabardBG:SetVertexColor(color.r,color.g,color.b)
        SetSmallGuildTabardTextures("player",self.Emblem)
        SetSmallGuildTabardTextures("player",self.HighlightEmblem)
    end
end
bind("GuildIconDisplayMixin",icon)

-- Blizzard_FrameXML/Mainline/AlertFrameSystems.lua, GuildFrameAlertClick.
bind("GuildRenamedAlertMixin",{OnClick=function(self,button,down)
    if AlertFrame_OnClick(self,button,down) then return end
    if not GuildFrame or not GuildFrame:IsShown() then ToggleGuildFrame() end
    CommunitiesFrame:SetDisplayMode(COMMUNITIES_FRAME_DISPLAY_MODES.GUILD_INFO)
end})

local formatter=CreateFromMixins(SecondsFormatterMixin)
formatter:Init(SECONDS_PER_MIN,SecondsFormatter.Abbreviation.OneLetter,
    SecondsFormatterConstants.DontRoundUpLastUnit,SecondsFormatterConstants.ConvertToLower)
for key,fn in pairs(formatter) do
    local path="GuildRenameTitleFlowMixin.timeFormatter."..key
    local source=st.installedFrom["SecondsFormatterMixin."..key]
    if type(fn)=="function" and source and st.generated[path] then
        st.generated[path],st.installedFrom[path]=nil,source
        installed[#installed+1]=path
    end
end
GuildRenameTitleFlowMixin.timeFormatter=formatter
StaticPopupDialogs.CONFIRM_PURCHASE_GUILD_RENAME={
    text=GUILD_RENAME_DIALOG_TEXT,button1=GUILD_RENAME_DIALOG_CONFIRM_BUTTON,button2=GUILD_RENAME_DIALOG_CANCEL_BUTTON,
    OnAccept=function(_,data) C_GuildInfo.RequestGuildRename(data.desiredName) end,
    OnCancel=nop,timeout=0,hideOnEscape=1,
}
StaticPopupDialogs.CONFIRM_GUILD_RENAME_REFUND={
    text="%s",subText=GUILD_RENAME_REFUND_DIALOG_SUBTEXT,subtextIsTimer=true,normalSizedSubText=true,timeFormatter=formatter,
    button1=GUILD_RENAME_DIALOG_CONFIRM_BUTTON,button2=GUILD_RENAME_DIALOG_CANCEL_BUTTON,
    OnAccept=function() C_GuildInfo.RequestGuildRenameRefund() end,
    OnCancel=nop,timeout=0,hideOnEscape=1,
}
