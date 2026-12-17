-- Blizzard_ReportFrameShared/ReportFrameShared.lua and Blizzard_ReportFrame/ReportFrame.lua.
local st,installed,era=...
if not rawget(_G,"ReportFrameMixin") then return end
local shared,frame,row,button={},{},{},{}
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_reportframe.lua"
            installed[#installed+1]=path
        end
    end
end
function shared:OnLoad()
    NineSliceUtil.ApplyLayoutByName(self.Border,"Dialog")
    self.minorCategoryFlags=CreateFromMixins(FlagsMixin)
    self.minorCategoryFlags:OnLoad()
    self.selectedMajorType=nil
    self.MinorCategoryButtonPool=CreateFramePool("CheckButton",self,"ReportingFrameMinorCategoryButtonTemplate")
    self:RegisterEvent("REPORT_PLAYER_RESULT")
    self:RegisterEvent("REPORT_SCREENSHOT_READY")
    self.ScreenshotReportingFrame.TakeScreenshotButton:SetScript("OnClick",GenerateClosure(self.OnTakeScreenshotClicked,self))
    self.ReportingMajorCategoryDropdown:SetWidth(200)
    self.ReportingMajorCategoryDropdown:SetDefaultText(REPORTING_MAKE_SELECTION)
end
function shared:OnHide()
    if not self.enteringScreenshotMode then self:Reset() end
    if not era and InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:FrameHidden(self) end
end
function shared:OnShow()
    if InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:FrameShown(self) end
end
function shared:OnTakeScreenshotClicked()
    self.enteringScreenshotMode=true
    ReportScreenshotModeFrame:Show()
end
function shared:OnEvent(event)
    if event=="REPORT_PLAYER_RESULT" then self:UpdateThankYouMessage(true)
    elseif event=="REPORT_SCREENSHOT_READY" then
        self.hasScreenshot=true
        self.ScreenshotReportingFrame.ScreenshotEmptyText:Hide()
        self.ReportButton:UpdateButtonState()
        C_ReportSystem.SetScreenshotPreviewTexture(self.ScreenshotReportingFrame.ScreenshotPreview)
    end
end
function shared:Reset()
    self.MinorCategoryButtonPool:ReleaseAll()
    self.selectedMajorType=nil
    self.Comment:ClearAllPoints()
    local shot=self.ScreenshotReportingFrame
    shot.ScreenshotPreview:SetAtlas("UI-Frame-DialogBox-BackgroundTile")
    shot.ScreenshotEmptyText:Show()
    shot:ClearAllPoints()
    shot:Hide()
    self.hasScreenshot,self.reporPlayerLocation,self.reportInfo=nil,nil,nil -- spelling in both clients
    self.minorCategoryFlags:ClearAll()
    self.Comment.EditBox:SetText("")
    shot.ScreenshotError:Hide()
    self:Layout()
end
function shared:UpdateThankYouMessage(done)
    self.MinorCategoryButtonPool:ReleaseAll()
    for _,key in ipairs({"ScreenshotReportingFrame","Comment","MinorReportDescription","ReportString",
            "ReportButton","ReportingMajorCategoryDropdown"}) do self[key]:SetShown(not done) end
    self.ThankYouText:SetShown(done)
    self.Watermark:SetShown(done)
    self:Layout()
end
function shared:SetupDropdownByReportType(kind)
    local function checked(id) return self.selectedMajorType==id end
    local function selectMajor(id) self:MajorTypeSelected(kind,id) end
    self.ReportingMajorCategoryDropdown:SetupMenu(function(_,root)
        for _,id in ipairs(C_ReportSystem.GetMajorCategoriesForReportType(kind)) do
            local text=_G[C_ReportSystem.GetMajorCategoryString(id)]
            if text then root:CreateRadio(text,checked,selectMajor,id) end
        end
    end)
    self.ReportingMajorCategoryDropdown:Show()
end
function shared:InitiateReport(info,name,loc,bnet)
    self:SetAttribute("initiate_report",{reportInfo=info,playerName=name,playerLocation=loc,isBnetReport=bnet})
end
local function clean(data,nested)
    local result={}
    for k,v in pairs(data) do
        if type(k)=="string" then
            local t=type(v)
            if t=="string" or t=="boolean" or t=="number" then result[k]=v
            elseif not nested and t=="table" then result[k]=clean(v,true) end
        end
    end
    return result
end
function shared:OnAttributeChanged(key,data)
    if key~="initiate_report" then return end
    local d=clean(data)
    if not d.reportInfo then return end
    self:InitiateReportInternal(Mixin(d.reportInfo,ReportInfoMixin),d.playerName,
        d.playerLocation and Mixin(d.playerLocation,PlayerLocationMixin) or nil,d.isBnetReport)
end
function shared:InitiateReportInternal(info,name,loc,bnet)
    if not info then return end
    self.reportInfo=info
    self:ReportByType(info.reportType)
    self.reportPlayerLocation,self.playerName=loc,name
    self:UpdateThankYouMessage(false)
    self.isBnetReport=bnet
    self:Show()
    if name then
        local fmt=info.reportType==Enum.ReportType.HousingDecor and REPORTING_REPORT_PLAYER_HOUSE or REPORTING_REPORT_PLAYER
        self.ReportString:SetText(fmt:format(name))
    end
    self.ReportString:SetShown(name)
    self.MinorCategoryButtonPool:ReleaseAll()
    self.selectedMajorType=nil
    self.ScreenshotReportingFrame:Hide()
    self.Comment:Hide()
    self.MinorReportDescription:Hide()
    self.ReportButton:UpdateButtonState()
    self:UpdateHarmfulToMinorsMinorCategoryEnabled()
    self:Layout()
end
function shared:ReportByType(kind) self:SetupDropdownByReportType(kind) end
function shared:SetMajorType(id) self.selectedMajorType=id end
function shared:SetMinorCategoryFlag(flag,value) self.minorCategoryFlags:SetOrClear(flag,value) end
function shared:UpdateHarmfulToMinorsMinorCategoryEnabled()
    if self.reportHarmfulToMinorsCategory and self.selectedMajorType==Enum.ReportMajorCategory.InappropriateName then
        local other=bit.band(self.minorCategoryFlags:GetFlags(),bit.bnot(Enum.ReportMinorCategory.HarmfulToMinors))
        self.reportHarmfulToMinorsCategory:SetMinorCategoryEnabled(other~=0)
    end
end
function shared:AnchorMinorCategory(_,id)
    local b=self.MinorCategoryButtonPool:Acquire()
    b:SetPoint("TOP",self.lastCategory or self.MinorReportDescription,"BOTTOM",0,-3)
    b:SetupButton(id)
    return b
end
function shared:MajorTypeSelected(kind,major)
    local minors=C_ReportSystem.GetMinorCategoriesForReportTypeAndMajorCategory(kind,major)
    self.selectedMajorType=major
    self.minorCategoryFlags:ClearAll()
    self.requiresScreenshot=C_ReportSystem.RequiresScreenshotForReportType(kind,major)
    if not minors and not self.requiresScreenshot then return end
    self.lastCategory,self.reportHarmfulToMinorsCategory=nil,nil
    self.MinorCategoryButtonPool:ReleaseAll()
    for i,id in ipairs(minors) do
        if self:CanDisplayMinorCategory(id) then
            self.lastCategory=self:AnchorMinorCategory(i,id)
            if major==Enum.ReportMajorCategory.InappropriateName and id==Enum.ReportMinorCategory.HarmfulToMinors then
                self.reportHarmfulToMinorsCategory=self.lastCategory
                self.lastCategory.disabledTooltipText=HARMFUL_TO_MINORS_DISABLED_TOOLTIP
                self.lastCategory:SetMinorCategoryEnabled(false)
            end
        end
    end
    self.MinorReportDescription:SetShown(self.lastCategory~=nil)
    local shot=self.ScreenshotReportingFrame
    if self.requiresScreenshot then
        shot:ClearAllPoints()
        shot:SetPoint("TOP",self.lastCategory or self.MinorReportDescription,self.lastCategory and "BOTTOM" or "TOP",0,-3)
        shot:Show()
        self.lastCategory=shot
    else shot:Hide() end
    self.Comment:ClearAllPoints()
    self.Comment:SetPoint("TOP",self.lastCategory,"BOTTOM",0,-10)
    self.Comment:Show()
    self.ReportButton:UpdateButtonState()
    self:UpdateHarmfulToMinorsMinorCategoryEnabled()
    self:Layout()
end
function shared:SendReport()
    local info=self.reportInfo
    if not info then return end
    if info.reportType==Enum.ReportType.PvP then
        ReportPlayerIsPVPAFK(self.playerName)
        self:UpdateThankYouMessage(true)
        return
    end
    info:SetReportMajorCategory(self.selectedMajorType)
    info:SetMinorCategoryFlags(self.minorCategoryFlags:GetFlags())
    info:SetComment(self.Comment.EditBox:GetText())
    C_ReportSystem.SendReport(info,self.reportPlayerLocation)
end
function frame:CanDisplayMinorCategory(id)
    local m=Enum.ReportMinorCategory
    if id==m.BTag and not self.isBnetReport then return false end
    local info=self.reportInfo
    local guild=id==m.GuildName
    if guild or (info.reportType==Enum.ReportType.ClubFinderPosting and id==m.Name) then
        if info.clubFinderGUID then
            local kind=C_ClubFinder.GetClubTypeFromFinderGUID(info.clubFinderGUID)
            return kind and kind==(guild and Enum.ClubFinderRequestType.Guild or Enum.ClubFinderRequestType.Community)
        end
        if not guild then return false end
        return IsPlayerInGuildFromGUID(self.reportPlayerLocation and self.reportPlayerLocation:GetGUID() or info.reportTarget)
    end
    return true
end
function frame:ShouldDisplayTooltip() return true end
function frame:ManageButton(b,active) b:SetEnabled(active) end
local function tooltip(b,text)
    GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
    GameTooltip_AddErrorLine(GameTooltip,text)
    GameTooltip:Show()
end
function row:SetupButton(id)
    if not id then return end
    self.minorCategory=id
    local text=_G[C_ReportSystem.GetMinorCategoryString(id)]
    if not text then return end
    self:SetChecked(false)
    self:SetEnabled(true)
    self.Text:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB())
    self:SetAlpha(1)
    self.Text:SetText(text)
    self:Show()
end
local function update(self)
    local p=self:GetParent()
    p:SetMinorCategoryFlag(self.minorCategory,self:GetChecked())
    p.ReportButton:UpdateButtonState()
end
function row:SetMinorCategoryEnabled(enabled)
    self:SetEnabled(enabled)
    self:SetAlpha(enabled and 1 or .75)
    self.Text:SetTextColor((enabled and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB())
    if not enabled then self:SetChecked(false) end
    update(self)
end
function row:OnClick()
    if not self.minorCategory then return end
    update(self)
    self:GetParent():UpdateHarmfulToMinorsMinorCategoryEnabled()
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end
function row:OnEnter() if not self:IsEnabled() then tooltip(self,self.disabledTooltipText) end end
function row:OnLeave() GameTooltip:Hide() end
function button:OnClick()
    self:GetParent():SendReport()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
end
function button:UpdateButtonState()
    local p=self:GetParent()
    p:ManageButton(self,(p.requiresScreenshot and p.hasScreenshot) or (p.selectedMajorType and p.minorCategoryFlags:IsAnySet()))
end
function button:OnEnter()
    if not self:IsEnabled() and self:GetParent():ShouldDisplayTooltip() then tooltip(self,REPORTING_MAKE_SELECTION) end
end
function button:OnLeave() if self:GetParent():ShouldDisplayTooltip() then GameTooltip:Hide() end end
for _,key in ipairs({"CanDisplayMinorCategory","ShouldDisplayTooltip","ManageButton"}) do
    shared[key]=function() end
    st.clientHooks["SharedReportFrameMixin."..key]=true
end
bind("SharedReportFrameMixin",shared)
bind("ReportFrameMixin",frame)
bind("ReportFrameMixin",shared)
bind("ReportingFrameMinorCategoryButtonMixin",row)
bind("ReportButtonMixin",button)
bind(nil,{ReportFrame_EscapePressed=function()
    if not ReportFrame or not ReportFrame:IsShown() then return false end
    ReportFrame:Hide()
    return true
end})

local screen={}
function screen:OnShow()
    SetAlternateTopLevelParent(self)
    UIParent:Hide()
end
function screen:OnHide()
    ClearAlternateTopLevelParent()
    UIParent:Show()
    ReportFrame.enteringScreenshotMode=false
end
function screen:OnMouseUp(buttonName)
    if buttonName~="LeftButton" then return end
    PlaySound(SOUNDKIT.REPORT_SCREENSHOT_CAMERA)
    local id=C_Housing.CanTakeReportScreenshot(ReportFrame.reportInfo.plotIndex)
    local reasons=Enum.InvalidPlotScreenshotReason
    local msg=ReportFrame.ScreenshotReportingFrame.ScreenshotError
    if id==reasons.None then
        msg:Hide()
        C_ReportSystem.TakeReportScreenshot()
    else
        local errors={[reasons.OutOfBounds]=ERR_HOUSING_DECOR_REPORT_PLOT_OUT_OF_RANGE,
            [reasons.Facing]=ERR_HOUSING_DECOR_REPORT_BAD_FACING,
            [reasons.NoNeighborhoodFound]=SPELL_FAILED_ERROR,[reasons.NoActivePlayer]=SPELL_FAILED_UNKNOWN}
        msg:SetText(errors[id])
        msg:Show()
    end
    self:Hide()
end
bind("ScreenshotModeFrameMixin",screen)
