-- Forever Blizzard_VisualAlerts and Blizzard_FrameXML/EventToastManager.
local st, installed, era = ...
if era then return end

local function bind(name, methods)
    local owner = rawget(_G, name)
    if not owner then return end
    for key, fn in pairs(methods) do
        local path = name .. "." .. key
        if st.generated[path] and owner[key] == st.generated[path] then
            owner[key] = fn
            st.generated[path], st.installedFrom[path] = nil, "fake_visualalerts.lua"
            installed[#installed + 1] = path
        end
    end
end

local target = {}
function target:GetOrCreateAlertContainer()
    local list = GetOrCreateTableEntry(self, "alertContainer")
    return list
end
function target:GetAlertContainer() return self.alertContainer end
function target:GetAlertTargetFrame() return self end
function target:GetReferenceSize() return 32 end
function target:GetVisualAlertAnchorScale() return 1 end
local function byPriority(a, b)
    local x, y = a:GetPriority(), b:GetPriority()
    if x ~= y then return x < y end
    return a:GetAlertID() < b:GetAlertID()
end
function target:GetAlertSortFunction() return byPriority end
function target:UpdateAlerts()
    local list = self:GetAlertContainer()
    if not list then return end
    table.sort(list, self:GetAlertSortFunction())
    local level = self:GetFrameLevel()
    for i, alert in ipairs(list) do alert:SetFrameLevel(level + i) end
end
function target:AddAlert(alert)
    table.insert(self:GetOrCreateAlertContainer(), alert)
    self:UpdateAlerts()
end
function target:RemoveAlert(alert)
    local list = self:GetAlertContainer()
    if list and tDeleteItem(list, alert) then self:UpdateAlerts() end
end
bind("VisualAlertTargetMixin", target)

local alert, counter = {}, 0
function alert:GetAlertTarget() return self.alertTarget end
function alert:GetAlertTargetFrame()
    local t = self:GetAlertTarget()
    return t and t:GetAlertTargetFrame()
end
function alert:GetAnchorScale()
    local t = self:GetAlertTarget()
    return t and t:GetVisualAlertAnchorScale() or 1
end
function alert:GetPriority() return self.alertPriority or 0 end
function alert:GetAlertID()
    if not self.alertID then
        counter = counter + 1
        self.alertID = counter
    end
    return self.alertID
end
function alert:GetAnchors() return nil end
function alert:AnchorAlert() self:AnchorAlertInternal(self:GetAnchors()) end
function alert:AnchorAlertInternal(...)
    self:ClearAllPoints()
    local region = self:GetAlertTargetFrame()
    if not (...) then self:SetAllPoints(region) return end
    for i = 1, select("#", ...) do
        local anchor = select(i, ...)
        anchor:SetRelativeTo(region)
        anchor:SetPoint(self)
    end
end
function alert:SetAlertTarget(t)
    local old = self:GetAlertTarget()
    assertsafe(old == nil, "VisualAlert: Attempting to set alert target when one is already set")
    if old then self:ClearAlertTarget() end
    self.alertTarget = t
    self:SetParent(self:GetAlertTargetFrame())
    self:AnchorAlert()
    self:GetAlertID()
    t:AddAlert(self)
    self:Show()
end
function alert:ClearAlertTarget()
    local t = self:GetAlertTarget()
    assertsafe(t ~= nil, "VisualAlert: Attempt to clear alert target when none is set")
    if t then t:RemoveAlert(self) end
    self.alertTarget, self.alertID = nil, nil
    self:SetParent(nil)
end
bind("VisualAlertMixin", alert)

local base = {}
function base:OnLoad() self:ApplyVertexColor() end
function base:OnShow()
    AnimateWhileShownMixin.PlayAnims(self)
    self.playTime = 0
end
function base:ClearAlertTarget()
    VisualAlertMixin.ClearAlertTarget(self)
    self:SetManualRelease(false)
end
function base:SetManualRelease(manual)
    self:SetScript("OnUpdate", not manual and self.OnUpdate or nil)
end
function base:OnUpdate(elapsed)
    self.playTime = self.playTime + elapsed
    if self.playTime >= self.durationSeconds then self.alertManager:ReleaseAlert(self) end
end
function base:GetVertexColor() return self.vertexColor end
function base:ApplyVertexColor()
    local color = self:GetVertexColor()
    if color then self:ApplyVertexColorToRegions(color, self:GetVertexColoredRegions()) end
end
function base:ApplyVertexColorToRegions(color, ...)
    for i = 1, select("#", ...) do
        local region = select(i, ...)
        region:SetVertexColor(color:GetRGBA())
    end
end
bind("VisualAlertBaseMixin", base)
for name, region in pairs({VisualAlertFlashBaseMixin="Glow", VisualAlertMarchingAntsBaseMixin="Flipbook"}) do
    bind(name, {
        GetVertexColoredRegions=function(self) return self[region] end,
        GetAnchors=function(self)
            local s = self:GetAnchorScale()
            return CreateAnchor("TOPLEFT", nil, "TOPLEFT", -8*s, 8*s),
                CreateAnchor("BOTTOMRIGHT", nil, "BOTTOMRIGHT", 9*s, -9*s)
        end,
    })
end

local pool = {}
function pool:OnLoad()
    self.eventToastPools = CreateFramePoolCollection()
    if EVENT_TOAST_FRAME_STRATA_OVERRIDE then self:SetFrameStrata(EVENT_TOAST_FRAME_STRATA_OVERRIDE) end
end
function pool:ReleaseToasts() self.eventToastPools:ReleaseAll() end
function pool:GetToastFrame(info)
    return self.eventToastPools:GetOrCreatePool(info.frameType, self, info.template):Acquire()
end
bind("EventToastManagerMixin", pool)

local normal = {}
function normal:Setup(info)
    self:GetParent():SetAnimationState(self.hideParentAnim)
    local widgets = self.WidgetContainer
    widgets:UnregisterForWidgetSet()
    widgets:SetShown(info.uiWidgetSetID)
    if info.uiWidgetSetID then widgets:RegisterForWidgetSet(info.uiWidgetSetID, DefaultWidgetLayout) end
    self:MarkDirty()
end
function normal:OnAnimFinished()
    self.WidgetContainer:UnregisterForWidgetSet()
    self:GetParent():DisplayNextToast()
end
function normal:AnchorWidgetFrame(frame, y)
    local widgets = self.WidgetContainer
    if widgets:IsShown() then
        widgets:ClearAllPoints()
        widgets:SetPoint("TOP", frame, "BOTTOM", 0, y or -10)
    end
end
bind("EventToastManagerNormalMixin", normal)

bind("EventToastWeeklyRewardToastMixin", {ShowToast=function(self)
    self.Contents.Title:SetAlpha(0)
    self.Contents.SubTitle:SetAlpha(0)
    self:GetParent():SetAnimationState(self.hideParentAnim)
    self:Show()
    self:AnimIn()
end})

local manager = {}
function manager:OnLoad()
    EventToastManagerMixin.OnLoad(self)
    EventRegistry:RegisterCallback("EventToastManager.CloseActiveToasts", self.CloseActiveToasts, self)
    self:UpdateAnchor()
    self:RegisterEvent("DISPLAY_EVENT_TOASTS")
end
function manager:OnEvent(event)
    if event == "DISPLAY_EVENT_TOASTS" and not self:IsCurrentlyToasting() then self:DisplayToast(true) end
end
function manager:OnMouseDown(button)
    local t = self.currentDisplayingToast
    if button == "RightButton" and t and not FlagsUtil.IsSet(t.toastInfo.flags, Enum.EventToastFlags.DisableRightClickDismiss) then
        self:CloseActiveToasts()
        self:Hide()
    end
end
function manager:UpdateAnchor(x, y)
    self:ClearAllPoints()
    if x then self:SetPoint("LEFT", UIParent, "LEFT", x, 0) end
    self:SetPoint("TOP", 0, y or EVENT_TOAST_MANAGER_OFFSET_Y_OVERRIDE or -190)
end
function manager:SetHideAutomatically(value)
    self.hideAutomatically = value
    self:UpdateOnUpdateRegistration()
end
function manager:NeedsOnUpdate() return self.hideAutomatically end
function manager:IsCurrentlyToasting() return self.currentDisplayingToast end
function manager:ShouldPause() return self.paused end
function manager:SetPaused(value) self.paused = value end
function manager:AreAnimationsPaused() return self.animationsPaused end
manager.AnimationsPaused = manager.AreAnimationsPaused
function manager:PauseAnimations()
    local t = self.currentDisplayingToast
    if self.animationsPaused or not t or t:GetAlpha() <= 0 then return end
    self.animationsPaused = true
    t:PauseAnimations()
end
function manager:ResumeAnimations()
    if self.animationsPaused then
        self.currentDisplayingToast:ResumeAnimations()
        self.animationsPaused = false
    end
end
function manager:OverrideOnUpdate()
    if RegionUtil.IsAnyDescendantOfOrSame(GetMouseFoci(), self) or self:ShouldPause() then
        self:PauseAnimations()
    else
        self:ResumeAnimations()
    end
end
function manager:CloseActiveToasts()
    local t = self.currentDisplayingToast
    if not t then return end
    self:SetHideAutomatically(true)
    t.hideAutomatically = true
    self.animationsPaused = false
    t:SetSuppressAnimOut(false)
    t:SetAnimOutStartDelay(0)
    t:AnimOut()
end
function manager:DisplayToastLink(chat, link)
    if not link or link == "" then return end
    local c = ChatTypeInfo.SYSTEM
    chat:AddMessage(link, c.r, c.g, c.b, c.id)
end
function manager:ToastingEnded() self:DisplayToast() end
function manager:DisplayNextToast() self.fastHide:Play() end
function manager:EnableBlackBGAnimation(enable) self.blackBGAnimationEnabled = enable end
function manager:SetAnimationState(hidden) self.shouldAnim = not hidden end
function manager:SetAnimStartDelay(delay)
    self.GLine.grow.anim1:SetStartDelay(delay)
    self.GLine2.grow.anim1:SetStartDelay(delay)
    self.BlackBG.grow.anim1:SetStartDelay(delay)
end
function manager:SetupGLineAtlas(white)
    local atlas = white and "levelup-bar-white" or "levelup-bar-gold"
    self.GLine:SetAtlas(atlas, TextureKitConstants.UseAtlasSize)
    self.GLine:SetPoint("BOTTOM")
    self.GLine2:SetAtlas(atlas, TextureKitConstants.UseAtlasSize)
    self.GLine2:SetPoint("TOP")
end
function manager:SetupBlackBGAtlas()
    self.BlackBG:SetAtlas("levelup-shadow-upper", TextureKitConstants.UseAtlasSize)
    self.BlackBG:SetAlpha(0.6)
    self.BlackBG:SetPoint("BOTTOM")
end
function manager:SetColorTint(c)
    c = c or {r=1,g=1,b=1}
    self.GLine:SetVertexColor(c.r,c.g,c.b)
    self.GLine2:SetVertexColor(c.r,c.g,c.b)
end
function manager:PlayAnim()
    self.BlackBG:SetShown(self.shouldAnim)
    self.GLine:SetShown(self.shouldAnim)
    self.GLine2:SetShown(self.shouldAnim)
    if self.shouldAnim then
        self.GLine.grow:Play()
        self.GLine2.grow:Play()
        if self.blackBGAnimationEnabled then self.BlackBG.grow:Play() end
    end
end
local function stop(self)
    self.GLine.grow:Stop()
    self.GLine2.grow:Stop()
    self.BlackBG.grow:Stop()
end
function manager:StopToasting()
    stop(self)
    self:Hide()
end
function manager:Reset()
    stop(self)
    self.BlackBG:Hide()
    self.GLine:Hide()
    self.GLine2:Hide()
    self.animationsPaused = false
    self:SetHideAutomatically(true)
end
bind("EventToastManagerFrameMixin", manager)

local anim = {}
function anim:SetupSideDisplayToast(first)
    self.isSideDisplayToast, self.isFirstToast = true, first
    self.animInStartDelay, self.animInEndDelay, self.fixedWidth = 0.25, 0, 230
end
function anim:SetSuppressAnimOut(value) self.suppressAnimOut = value end
function anim:ShouldSuppressAnimOut() return not not self.suppressAnimOut end
function anim:SetSkipParentAnim(value) self.skipParentAnim = value end
function anim:ResetAnimations() self:SetAlpha(1) end
function anim:PauseAnimations()
    self.hideAnim:Stop()
    self.showAnim:Finish()
    if self.BannerFrame and self.BannerFrame:IsShown() then self.BannerFrame:SetAlpha(1) end
    if self.NewStageTextureKit then self.NewStageTextureKit:Finish() end
    self:SetAlpha(1)
end
function anim:ResumeAnimations()
    if not self:ShouldSuppressAnimOut() then self.hideAnim:Play() end
end
local function delay(group, value)
    group.anim1:SetStartDelay(value)
    if group.anim2 then group.anim2:SetStartDelay(value) end
end
function anim:SetAnimInStartDelay(value) delay(self.showAnim, value) end
function anim:SetAnimOutStartDelay(value) delay(self.hideAnim, value) end
function anim:SetAnimInEndDelay(value)
    local group = self.showAnim
    group.anim1:SetEndDelay(group.anim2 and 0 or value)
    if group.anim2 then group.anim2:SetEndDelay(value) end
end
function anim:SetAnimOutDuration(value)
    self.hideAnim.anim1:SetDuration(value)
    if self.hideAnim.anim2 then self.hideAnim.anim2:SetDuration(value) end
end
local function soundAfter(self, seconds, key)
    C_Timer.After(seconds, function()
        if self.toastInfo and self.toastInfo[key] then PlaySound(self.toastInfo[key]) end
    end)
end
function anim:AnimOut()
    if not self:ShouldSuppressAnimOut() and not self:GetParent():AreAnimationsPaused() and self.hideAutomatically then
        self.hideAnim:Play()
        soundAfter(self, self.hideAnim.anim1:GetStartDelay(), "hideSoundKitID")
    end
end
function anim:OnAnimatedIn()
    if self.isSideDisplayToast then self:GetParent():DisplayNextToast() else self:AnimOut() end
end
function anim:OnAnimatedOut()
    TopBannerManager_BannerFinished()
    self:GetParent():DisplayNextToast()
    self:OnAnimFinished()
    self:Hide()
end
function anim:AnimIn()
    if not self.isSideDisplayToast then
        ZoneTextFrame:Hide()
        SubZoneTextFrame:Hide()
        TopBannerManager_Show(self)
    elseif self.isFirstToast then
        self:SetAlpha(1)
    else
        self.showAnim:Stop()
        self:SetAlpha(0)
        self:BannerPlay()
    end
end
function anim:BannerPlay()
    local parent = self:GetParent()
    if self.SetupGLineAtlas then self:SetupGLineAtlas(self.useWhiteGLineAtlas)
    else parent:SetupGLineAtlas(self.useWhiteGlineAtlas) end
    if self.SetupBlackBGAtlas then self:SetupBlackBGAtlas() else parent:SetupBlackBGAtlas() end
    self:SetAnimInStartDelay(self.animInStartDelay or 1.8)
    parent:SetAnimStartDelay(self.animInStartDelay or 1.8)
    self:SetAnimInEndDelay(self.animInEndDelay or 0)
    self:SetAnimOutStartDelay(1.8)
    self:SetAnimOutDuration(self.animOutDuration or 0.5)
    soundAfter(self, self.animInStartDelay or 0, "showSoundKitID")
    self.showAnim:Play()
    if not self.skipParentAnim then parent:PlayAnim() end
    if self.flipbook then self.flipbook:Restart() end
end
function anim:OnLoad()
    self.PlayBanner = function(t) t:BannerPlay() end
    self.ResumeBanner = function(t) t:ResetAnimations() end
    self.StopBanner = function(t) t:ResetAnimations() end
    local function click(_, button)
        if self.isSideDisplayToast then self:GetParent().fadeOut:Play()
        else EventToastManagerFrame:OnMouseDown(button) end
    end
    self.TitleTextMouseOverFrame:SetScript("OnMouseDown", click)
    self.SubTitleMouseOverFrame:SetScript("OnMouseDown", click)
end
local function tooltip(title, text, widgets, offset)
    if not title or not (text or widgets) then return end
    GameTooltip:SetOwner(title, "ANCHOR_LEFT", 0, offset)
    if text then GameTooltip_AddNormalLine(GameTooltip, text) end
    if widgets then GameTooltip_AddWidgetSet(GameTooltip, widgets) end
    GameTooltip:Show()
end
function anim:MouseOverTitle()
    local i = self.toastInfo
    if i then tooltip(self.Title, i.titleTooltip, i.titleTooltipUiWidgetSetID, 0) end
end
function anim:MouseOverSubTitle()
    local i = self.toastInfo
    if i then tooltip(self.SubTitle, i.subtitleTooltip, i.subtitleTooltipUiWidgetSetID, -70) end
end
function anim:MouseLeave() GameTooltip:Hide() end
bind("EventToastAnimationsMixin", anim)
