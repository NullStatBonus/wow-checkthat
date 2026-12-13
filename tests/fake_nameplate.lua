-- Blizzard_NamePlates/Blizzard_NamePlateUnitFrame.lua (Era and Forever).
local st, installed, era = ...
local g, k, m = _G, NamePlateConstants, {}
if not NamePlateUnitFrameMixin or not k then return end
st.clientHooks = st.clientHooks or {}
st.clientHooks["NamePlateUnitFrameMixin.UpdatePrivateAuras"] = true
function m:UpdatePrivateAuras() end

-- Blizzard_NamePlateConstants.lua. Nested tables with numeric keys are lost in the census.
local sizes = Enum.NamePlateSize
local scales = k.NAME_PLATE_SCALES
for id, factor in pairs({ [sizes.Small] = .75, [sizes.Medium] = 1, [sizes.Large] = 1.25,
    [sizes.ExtraLarge] = 1.4, [sizes.Huge] = 1.6 }) do
    local height = id == sizes.Small and .8 or factor
    scales[id] = scales[id] or { horizontal = factor, vertical = height, classification = height,
        aura = factor, aggroHighlight = math.max(1, factor) }
end

local function flag(name, index) return g.C_CVar.GetCVarBitfield(name, index) end
local function number(name) return tonumber(g.GetCVar(name)) or tonumber(g.GetCVarDefault(name)) end
local function aggroPieces(self, shown)
    self.aggroHighlightBase:SetShown(shown)
    self.aggroHighlightAdditive:SetShown(shown)
    self.aggroHighlightMask:SetShown(shown)
end
function m:OnLoad()
    g.CompactUnitFrame_OnLoad(self)
    self:RegisterForClicks("LeftButtonDown", "RightButtonUp")
    self.AggroHighlightFadeOutAnim:SetScript("OnFinished", function()
        aggroPieces(self, false)
        self.AggroHighlightScrollAnim:Stop()
    end)
    self:EnableMouse(false)
    local h = self.HealthBarsContainer.healthBar
    h:SetUnitNameFontString(self.name)
    self.LoseAggroAnim:Stop()
    self.healthBar = h
    for _, key in ipairs({ "myHealPrediction", "otherHealPrediction", "totalAbsorb", "totalAbsorbOverlay",
        "overAbsorbGlow", "myHealAbsorb", "myHealAbsorbLeftShadow", "myHealAbsorbRightShadow", "overHealAbsorbGlow" }) do
        self[key] = h[key]
    end
    self.classificationIndicator = self.ClassificationFrame.classificationIndicator
    self.selectionHighlight:SetParent(h)
    self.aggroFlash:SetParent(h)
    self.myHealPrediction:SetVertexColor(0, .659, .608)
    self.myHealAbsorb:SetTexture("Interface\\RaidFrame\\Absorb-Fill", true, true)
    self.otherHealPrediction:SetVertexColor(0, .659, .608)
    self.totalAbsorb:SetTexture("Interface\\RaidFrame\\Shield-Fill")
    self.totalAbsorb.overlay = self.totalAbsorbOverlay
    self.totalAbsorbOverlay:SetTexture("Interface\\RaidFrame\\Shield-Overlay", true, true)
    self.totalAbsorbOverlay.tileSize = 20
    self.overAbsorbGlow:SetTexture("Interface\\RaidFrame\\Shield-Overshield")
    self.overAbsorbGlow:SetBlendMode("ADD")
    self.overHealAbsorbGlow:SetTexture("Interface\\RaidFrame\\Absorb-Overabsorb")
    self.overHealAbsorbGlow:SetBlendMode("ADD")
    for _, obj in ipairs({ self.myHealPrediction, self.myHealAbsorb, self.myHealAbsorbLeftShadow,
        self.myHealAbsorbRightShadow, self.otherHealPrediction, self.totalAbsorb }) do obj:ClearAllPoints() end
    self.totalAbsorbOverlay:SetAllPoints(self.totalAbsorb)
    if not era then g.PixelUtil.SetRoundLayoutToNearestPixelRecursively(self, true) end
end

function m:OnEvent(event, ...)
    g.CompactUnitFrame_OnEvent(self, event, ...)
    if event == "UNIT_AURA" then
        self.AurasFrame:RefreshAuras(select(2, ...))
        self.ClassificationFrame:UpdateClassificationIndicator()
    elseif event == "UNIT_FACTION" then self:OnUnitFactionChanged()
    elseif event == "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED" then
        self.isBehindCamera = select(2, ...)
        self:UpdateBehindCamera()
    elseif event == "PLAYER_TARGET_CHANGED" then self:UpdateIsTarget()
    elseif event == "PLAYER_FOCUS_CHANGED" then self:UpdateIsFocus()
    elseif event == "RAID_TARGET_UPDATE" then self:UpdateRaidTarget() end
end

local events = { "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "RAID_TARGET_UPDATE" }
local update = {
    [k.SIMPLIFIED_TYPES_CVAR] = "UpdateIsSimplified", [k.CAST_BAR_DISPLAY_CVAR] = "UpdateCastBarDisplay",
    [k.SIZE_CVAR] = "UpdateScale", [k.SHOW_FRIENDLY_NPCS_CVAR] = "UpdateWidgetsOnlyMode",
    [k.THREAT_DISPLAY_CVAR] = "UpdateThreatDisplay", [k.DEBUFF_PADDING_CVAR] = "UpdateAnchors",
    [k.SHOW_ONLY_NAME_FOR_FRIENDLY_PLAYER_UNITS_CVAR] = "UpdateShowOnlyName",
    [k.USE_CLASS_COLOR_FOR_FRIENDLY_PLAYER_UNIT_NAMES_CVAR] = "UpdateNameClassColor",
    [k.FORCE_SHOW_UNIT_NAME_CVAR] = "UpdateForceShowUnitName",
}
if not era then update[k.SHOW_FRIENDLY_REALM_NAME_CVAR] = "UpdateNameRealmDisplay" end
local function onCVar(self, name)
    local method = update[name]
    if method then self[method](self) end
end
function m:OnUnitSet()
    g.EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE", onCVar, self)
    self:RegisterUnitEvent("UNIT_AURA", self.unit)
    if era then self:RegisterUnitEvent("UNIT_FACTION", self.unit)
    else self:RegisterUnitEvent("UNIT_FACTION", self.unit, "player") end
    self:RegisterUnitEvent("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", self.unit)
    for _, event in ipairs(events) do self:RegisterEvent(event) end
    self:UpdateIsPlayer()
    self:UpdateIsFriend()
    self:UpdateIsSimplified()
    self:UpdateIsTarget()
    self:UpdateIsFocus()
    self:UpdateRaidTarget()
    self:UpdateCastBarDisplay()
    self:UpdateScale()
    self:UpdateAggroHighlight()
    self:UpdateBehindCamera()
    self:UpdateWidgetsOnlyMode()
    self:UpdateShowOnlyName()
    self:UpdateForceShowUnitName()
    self:UpdateNameClassColor()
    if not era then self:UpdateNameRealmDisplay() end
    self.AurasFrame:SetActive(not g.C_Commentator.IsSpectating())
    self.AurasFrame:SetUnit(self.unit)
    self.ClassificationFrame:SetOptions(self.optionTable)
    self.ClassificationFrame:SetUnit(self.unit)
    self.HealthBarsContainer.healthBar:SetUnit(self.unit)
end
function m:OnUnitCleared()
    g.EventRegistry:UnregisterFrameEventAndCallback("CVAR_UPDATE", self)
    self:UnregisterEvent("UNIT_AURA")
    self:UnregisterEvent("UNIT_FACTION")
    self:UnregisterEvent("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED")
    for _, event in ipairs(events) do self:UnregisterEvent(event) end
    self.isPlayer, self.isFriend, self.isSimplified, self.isFocus, self.isTarget = nil, nil, nil, nil, nil
    self.widgetsOnlyMode, self.showOnlyName, self.forceShowUnitName = nil, nil, nil
    self.aggroHighlightShown, self.isBehindCamera = nil, nil
    self.AurasFrame:SetUnit(nil)
    self.ClassificationFrame:SetUnit(nil)
    self.HealthBarsContainer.healthBar:SetUnit(nil)
end

function m:OnUnitFactionChanged()
    g.CompactUnitFrame_UpdateName(self)
    g.CompactUnitFrame_UpdateHealthColor(self)
    self:UpdateIsFriend()
    g.CompactUnitFrame_UpdateLevel(self)
    if not era then g.CompactUnitFrame_UpdatePlayerLevelDiff(self) end
end
function m:IsPlayer() return self.isPlayer == true end
function m:IsFriend() return self.isFriend == true end
function m:UpdateIsPlayer()
    local player = self.explicitIsPlayer
    if player == nil then player = self.unit ~= nil and (g.UnitIsPlayer(self.unit) or g.UnitTreatAsPlayerForDisplay(self.unit)) end
    if self.isPlayer == player then return end
    self.isPlayer = player
    self:UpdateShowOnlyName()
    self:UpdateNameClassColor()
    if not era then self:UpdateNameRealmDisplay() end
    self.AurasFrame:SetIsPlayer(player)
    self.HealthBarsContainer.healthBar:SetIsPlayer(player)
end
function m:UpdateIsFriend()
    local friend = self.explicitIsFriend
    if friend == nil then
        friend = self.unit ~= nil and g.UnitIsFriend("player", self.unit)
        if friend and self:IsPlayer() and g.UnitInParty(self.unit) and g.UnitCanAttack("player", self.unit) then friend = false end
    end
    if self.isFriend == friend then return end
    self.isFriend = friend
    self:UpdateThreatDisplay()
    self:UpdateShowOnlyName()
    self:UpdateIsSimplified()
    self:UpdateRaidTarget()
    self:UpdateNameClassColor()
    if not era then self:UpdateNameRealmDisplay() end
    self.AurasFrame:SetIsFriend(friend)
end
function m:IsMinion()
    if self.explicitIsMinion ~= nil then return self.explicitIsMinion end
    return g.UnitIsMinion(self.unit)
end
function m:IsMinusMob()
    if self.explicitIsMinusMob ~= nil then return self.explicitIsMinusMob end
    return g.UnitClassification(self.unit) == "minus"
end
function m:ShouldBeSimplified()
    if not self.unit then return false end
    local types, name = g.Enum.NamePlateSimplifiedType, k.SIMPLIFIED_TYPES_CVAR
    if flag(name, types.Minion) and self:IsMinion() or flag(name, types.MinusMob) and self:IsMinusMob() then return true end
    return flag(name, self:IsPlayer() and types.FriendlyPlayer or types.FriendlyNpc) and self:IsFriend()
end
function m:IsSimplified() return self.isSimplified == true end
function m:UpdateIsSimplified()
    local value = self:ShouldBeSimplified()
    if self.isSimplified == value then return end
    self.isSimplified = value
    g.C_NamePlateManager.SetNamePlateSimplified(self.unit, value)
    g.CompactUnitFrame_UpdateName(self)
    self.AurasFrame:SetIsSimplified(value)
    self.HealthBarsContainer.healthBar:SetIsSimplified(value)
end
for _, role in ipairs({ "Target", "Focus" }) do
    local key, setter = "is" .. role, "SetIs" .. role
    m["ShouldBe" .. role] = function(self) return self.unit ~= nil and g.UnitIsUnit(self.unit, role:lower()) end
    m["Is" .. role] = function(self) return self[key] == true end
    m["UpdateIs" .. role] = function(self)
        local value = self["ShouldBe" .. role](self)
        if self[key] == value then return end
        self[key] = value
        local h = self.HealthBarsContainer.healthBar
        h[setter](h, value)
        if not era then self.PlayerLevelDiffFrame[setter](self.PlayerLevelDiffFrame, value) end
    end
end
function m:GetRaidTargetIndex()
    if self:IsPlayer() and not self:IsFriend() then return nil end
    return g.GetRaidTargetIndex(self.unit)
end
function m:UpdateRaidTarget()
    local id = self:GetRaidTargetIndex()
    self.RaidTargetFrame:SetRaidTargetIndex(id)
    self.ClassificationFrame:SetRaidTargetIndex(id)
end
function m:ShouldAggroHighlightBeShown() return self.aggroHighlight:IsShown() end
function m:UpdateAggroHighlight()
    local show, old = self:ShouldAggroHighlightBeShown(), self.aggroHighlightShown
    if old == nil then
        aggroPieces(self, show)
        self.AggroHighlightScrollAnim:SetPlaying(show)
    elseif old ~= show then
        local start = show and self.AggroHighlightFadeInAnim or self.AggroHighlightFadeOutAnim
        local stop = show and self.AggroHighlightFadeOutAnim or self.AggroHighlightFadeInAnim
        if show then aggroPieces(self, true) end
        start.aggroHighlightBaseAlpha:SetFromAlpha(self.aggroHighlightBase:GetAlpha())
        start.aggroHighlightAdditiveAlpha:SetFromAlpha(self.aggroHighlightAdditive:GetAlpha())
        stop:Stop()
        start:Play()
        if show then self.AggroHighlightScrollAnim:Play() end
    end
    self.aggroHighlightShown = show
    if show then
        local r, green, b = self.aggroHighlight:GetVertexColor()
        self.aggroHighlightBase:SetVertexColor(r, green, b)
        self.aggroHighlightAdditive:SetVertexColor(r, green, b)
    end
end
function m:UpdateCastBarDisplay()
    local bar, options, name = self.CastBarsContainer.castBar, g.Enum.NamePlateCastBarDisplay, k.CAST_BAR_DISPLAY_CVAR
    bar:SetNameTextShown(flag(name, options.SpellName))
    bar:SetIconShown(flag(name, options.SpellIcon))
    bar:SetTargetNameTextShown(flag(name, options.SpellTarget))
    bar:SetHighlightImportantCasts(flag(name, options.HighlightImportantCasts))
    bar:SetHighlightWhenCastTarget(flag(name, options.HighlightWhenCastTarget))
end
function m:GetScaleData() return scales[number(k.SIZE_CVAR)] or scales[sizes.Medium] end
function m:UpdateScale()
    local data = self:GetScaleData()
    self.aggroHighlightBase:SetScale(data.aggroHighlight)
    self.aggroHighlightAdditive:SetScale(data.aggroHighlight)
    self.aggroHighlightMask:SetScale(data.aggroHighlight)
    self.AurasFrame:UpdateScale(data)
end
function m:UpdateBehindCamera()
    if self.isBehindCamera == nil and self.unit ~= nil then
        self.isBehindCamera = g.C_NamePlateManager.IsNamePlateUnitBehindCamera(self.unit)
    end
    self.behindCameraIcon:SetShown(self.isBehindCamera ~= nil and self.isBehindCamera)
end
local function propagate(self, method, value)
    for _, obj in ipairs({ self.HealthBarsContainer.healthBar, self.CastBarsContainer.castBar, self.AurasFrame,
        self.ClassificationFrame, self.RaidTargetFrame }) do obj[method](obj, value) end
end
function m:UpdateWidgetsOnlyMode()
    self.widgetsOnlyMode = self.unit ~= nil and g.UnitNameplateShowsWidgetsOnly(self.unit)
    g.CompactUnitFrame_UpdateName(self)
    if not era then g.CompactUnitFrame_UpdatePlayerLevelDiff(self) end
    propagate(self, "SetWidgetsOnlyMode", self.widgetsOnlyMode)
    self.WidgetContainer:ClearAllPoints()
    -- Classic reads the global inWidgetsOnlyMode here.
    if era and g.inWidgetsOnlyMode or not era and self.widgetsOnlyMode then
        self.WidgetContainer:SetPoint("BOTTOM", self, "BOTTOM", 0, 0)
    else self.WidgetContainer:SetPoint("TOP", self.CastBarsContainer, "BOTTOM", 0, 0) end
    if not era then self:UpdateHitTestArea(g.NamePlateSetupOptions) end
end
function m:IsShowOnlyName() return self.showOnlyName == true end
function m:UpdateShowOnlyName()
    local show = self:IsFriend() and self:IsPlayer() and g.GetCVarBool(k.SHOW_ONLY_NAME_FOR_FRIENDLY_PLAYER_UNITS_CVAR)
    if self.showOnlyName == show then return end
    self.showOnlyName = show
    propagate(self, "SetShowOnlyName", show)
    if not era then g.CompactUnitFrame_UpdatePlayerLevelDiff(self) end
    self:UpdateAnchors()
    if not era then self:UpdateHitTestArea(g.NamePlateSetupOptions) end
end
local function hitArea(self, opts)
    local root = self:GetNamePlateFrame()
    if not era and (self:IsShowOnlyName() or self.widgetsOnlyMode) then root:ClearAllHitTestPoints(); return end
    local bar, height = self.HealthBarsContainer.healthBar, opts.healthBarHeight / 2
    local inside = opts.unitNameAnchorStyle == k.NAME_ANCHOR_STYLES.InsideHealthBar
    root:SetHitTestPoints({
        { point = "TOPLEFT", relativeTo = inside and bar or self.name, relativePoint = "TOPLEFT",
            offsetX = inside and -10 or -14, offsetY = inside and height or 0 },
        { point = "BOTTOMRIGHT", relativeTo = bar, relativePoint = "BOTTOMRIGHT", offsetX = 10, offsetY = -height },
    })
end
if not era then m.UpdateHitTestArea = hitArea end
function m:UpdateNameClassColor()
    local color = self:IsFriend() and self:IsPlayer() and g.GetCVarBool(k.USE_CLASS_COLOR_FOR_FRIENDLY_PLAYER_UNIT_NAMES_CVAR)
    if self.colorNameWithClassColor ~= color then self.colorNameWithClassColor = color; g.CompactUnitFrame_UpdateName(self) end
end
function m:UpdateNameRealmDisplay()
    local hide = self:IsFriend() and self:IsPlayer() and not g.GetCVarBool(k.SHOW_FRIENDLY_REALM_NAME_CVAR)
    if self.hideRealmName ~= hide then self.hideRealmName = hide; g.CompactUnitFrame_UpdateName(self) end
end
function m:UpdateThreatDisplay()
    local enemy, name, options = not self:IsFriend(), k.THREAT_DISPLAY_CVAR, g.Enum.NamePlateThreatDisplay
    self.displayAggroFlash = enemy and flag(name, options.Flash)
    self.displayAggroHighlight = enemy and flag(name, options.Progressive)
    self.displayThreatHealthBarColor = enemy and flag(name, options.HealthBarColor)
    g.CompactUnitFrame_UpdateAggroFlash(self)
    g.CompactUnitFrame_UpdateAggroHighlight(self)
    g.CompactUnitFrame_UpdateHealthColor(self)
end
function m:UpdateForceShowUnitName()
    self.forceShowUnitName = g.GetCVarBool(k.FORCE_SHOW_UNIT_NAME_CVAR)
    g.CompactUnitFrame_UpdateName(self)
end
function m:ShouldShowName() return self.widgetsOnlyMode ~= true and g.ShouldShowName(self) end
function m:GetNamePlateFrame() return self.namePlateFrame end
function m:SetNamePlateFrame(frame) self.namePlateFrame = frame end
function m:SetExplicitValues(values)
    self.explicitIsPlayer, self.explicitIsFriend = values.isPlayer, values.isFriend
    self.explicitIsMinion, self.explicitIsMinusMob = values.isMinion, values.isMinusMob
    self.explicitThreatSituation, self.explicitAggroFlash = values.threatSituation, values.aggroFlash
    self:UpdateIsPlayer()
    self:UpdateIsFriend()
    self:UpdateIsSimplified()
    if self.UpdateNameOverride then self:UpdateNameOverride() end
    self.AurasFrame:SetExplicitValues(values)
    self.ClassificationFrame:SetExplicitValues(values)
end
function m:ApplyFrameOptions(opts, options)
    local bar, cast = self.HealthBarsContainer.healthBar, self.CastBarsContainer.castBar
    self.CastBarsContainer:SetHeight(opts.castBarHeight + (opts.spellNameInsideCastBar and 0 or opts.castIconHeight))
    cast:SetHeight(opts.castBarHeight)
    cast.Spark:SetHeight(opts.castBarHeight + 8)
    cast.Text:SetTextHeight(opts.castBarFontHeight)
    cast.CastTargetNameText:SetTextHeight(opts.castBarFontHeight)
    local styles = k.NAME_ANCHOR_STYLES
    local inside = opts.unitNameAnchorStyle == styles.InsideHealthBar
    local outline = inside or opts.unitNameAnchorStyle == styles.CenteredAboveHealthBar
        or not era and opts.unitNameAnchorStyle == styles.AboveHealthBar and opts.useOutlinedFontWhenAboveHealthBar
    local font = outline and "SystemFont_NamePlate_Outlined" or "SystemFont_NamePlate"
    self.name:SetFontObject(era and not inside and "SystemFont_NamePlate" or font)
    self.name:SetTextHeight(opts.healthBarFontHeight)
    for _, text in ipairs({ bar.Text, bar.LeftText, bar.RightText }) do
        text:SetFontObject(font)
        text:SetTextHeight(opts.healthBarFontHeight)
    end
    self.ClassificationFrame:SetScale(opts.classificationScale or 1)
    local level = self.PlayerLevelDiffFrame
    if era then
        hitArea(self, opts)
        level:SetScale(opts.classificationScale or 1)
    else
        self:UpdateHitTestArea(opts)
        bar.selectedBorder:SetAtlas(k.SELECTED_BORDER_ATLAS, g.TextureKitConstants.IgnoreAtlasSize)
        level:SetSize(opts.playerLevelDiffWidth, opts.playerLevelDiffHeight)
        level.playerLevelDiffText:SetTextHeight(opts.levelFontHeight)
        if level.highLevelTexture then level.highLevelTexture:SetSize(opts.playerLevelDiffHeight, opts.playerLevelDiffHeight) end
    end
    g.CompactUnitFrame_SetOptionTable(self, options)
    self:UpdateAnchors()
end
function m:UpdateControlAnchors(offset)
    local level = self.PlayerLevelDiffFrame
    local target = level:IsShown() and level or self.HealthBarsContainer
    self.AurasFrame.CrowdControlListFrame:ClearAllPoints()
    self.AurasFrame.CrowdControlListFrame:SetPoint("LEFT", target, "RIGHT", 5 + offset, 0)
    self.AurasFrame.LossOfControlFrame:SetPoint("LEFT", target, "RIGHT", 5 + offset, 0)
end

function m:UpdateAnchors()
    local o, styles = g.NamePlateSetupOptions, k.NAME_ANCHOR_STYLES
    local cast, container, level = self.CastBarsContainer, self.HealthBarsContainer, self.PlayerLevelDiffFrame
    local bar, name = container.healthBar, self.name
    local left, right, text, bg = bar.LeftText, bar.RightText, bar.Text, bar.bgTexture
    local inside = o.unitNameAnchorStyle == styles.InsideHealthBar
    local centered = o.unitNameAnchorStyle == styles.CenteredAboveHealthBar
    local classic, leftSpace, rightSpace = o.useClassicHealthBar, 0, 0
    if not era and level:ShouldDisplay(self.unit) then
        local _, _, side, x = level:GetPoint()
        local width = level:GetWidth() + math.abs(x)
        if side == "LEFT" then leftSpace = width elseif side == "RIGHT" then rightSpace = width end
    end
    local function point(obj, ...)
        if era then g.PixelUtil.SetPoint(obj, ...) else obj:SetPoint(...) end
    end
    cast:ClearAllPoints()
    point(cast, "BOTTOMLEFT", self, "BOTTOMLEFT", o.insetWidth, 0)
    point(cast, "BOTTOMRIGHT", self, "BOTTOMRIGHT", -o.insetWidth, 0)
    cast.castBar:ApplyStyleAndAnchoring(o)
    container:ClearAllPoints()
    point(container, "BOTTOMLEFT", cast, "TOPLEFT", 0, o.castBarToHealthBarSpacing)
    point(container, "BOTTOMRIGHT", cast, "TOPRIGHT", -rightSpace, o.castBarToHealthBarSpacing)
    if era then g.PixelUtil.SetHeight(container, o.healthBarHeight) else container:SetHeight(o.healthBarHeight) end
    for _, obj in ipairs({ name, bar, text, left, right, bg }) do obj:ClearAllPoints() end
    if classic then
        bar.barTexture:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
        point(bar, "TOPLEFT", container, "TOPLEFT", 3.5 * o.horizontalScale, .5 * o.verticalScale)
        point(bar, "BOTTOMRIGHT", container, "BOTTOMRIGHT", -20.75 * o.horizontalScale, .5 * o.verticalScale)
    else
        bar.barTexture:SetAtlas("UI-HUD-CoolDownManager-Bar", true)
        point(bar, "TOPLEFT", container, "TOPLEFT", 0, 0)
        point(bar, "BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
    end
    if self:IsShowOnlyName() then
        name:SetJustifyH("CENTER")
        point(name, inside and "LEFT" or "BOTTOMLEFT", container, inside and "LEFT" or "TOPLEFT", 4, inside and 0 or 2)
        point(name, inside and "RIGHT" or "BOTTOMRIGHT", container, inside and "RIGHT" or "TOPRIGHT", -4, inside and 0 or 2)
    else
        local insideText = inside or centered or not era and o.healthTextInsideBarWhenNameAboveHealthBar
        local edge, prev = insideText and "RIGHT" or "BOTTOMRIGHT", insideText and "LEFT" or "BOTTOMLEFT"
        point(left, edge, bar, insideText and "RIGHT" or "TOPRIGHT", -4, insideText and (centered and classic and -.5 or 0) or 2)
        point(right, edge, left, prev, -2, 0)
        point(text, edge, right, prev, 2, 0)
        if inside then
            name:SetJustifyH("LEFT")
            point(name, "LEFT", container, "LEFT", 4, 0)
            point(name, "RIGHT", text, "LEFT", -2, 0)
        elseif centered then
            name:SetJustifyH("CENTER")
            point(name, "BOTTOM", container, "TOP", 0, o.healthBarToNameAboveSpacing)
        elseif era then
            name:SetJustifyH("LEFT")
            point(name, "BOTTOMLEFT", container, "TOPLEFT", 4, o.healthBarToNameAboveSpacing)
            point(name, "BOTTOMRIGHT", text, "BOTTOMLEFT", -2, 0)
        else
            name:SetJustifyH(o.nameJustificationWhenAboveHealthBar)
            point(name, "BOTTOMLEFT", container, "TOPLEFT", 0, o.healthBarToNameAboveSpacing)
            if rightSpace > 0 then point(name, "RIGHT", level, "RIGHT", 0, 0)
            elseif insideText then point(name, "RIGHT", container, "RIGHT", 0, 0)
            else point(name, "RIGHT", text, "LEFT", -2, 0) end
        end
    end
    if era then g.PixelUtil.SetHeight(name, name:GetLineHeight()) else name:SetFontHeight(name:GetLineHeight()) end
    self.overAbsorbGlow:ClearAllPoints()
    point(self.overAbsorbGlow, "BOTTOMLEFT", bar, "BOTTOMRIGHT", -4, -1)
    point(self.overAbsorbGlow, "TOPLEFT", bar, "TOPRIGHT", -4, 1)
    if era then g.PixelUtil.SetHeight(self.overAbsorbGlow, 8) else self.overAbsorbGlow:SetHeight(8) end
    self.overHealAbsorbGlow:ClearAllPoints()
    point(self.overHealAbsorbGlow, "BOTTOMRIGHT", bar, "BOTTOMLEFT", 2, -1)
    point(self.overHealAbsorbGlow, "TOPRIGHT", bar, "TOPLEFT", 2, 1)
    if era then g.PixelUtil.SetWidth(self.overHealAbsorbGlow, 8) else self.overHealAbsorbGlow:SetWidth(8) end
    if classic then
        bg:SetTexture("Interface\\Tooltips\\Nameplate-Border")
        bg:SetTexCoord(0, 1, .5, 1)
        bg:SetTextureSliceMargins(0, 0, 0, 0)
        bg:SetDrawLayer("ARTWORK", 1)
        point(bg, "CENTER", container, "CENTER", 0, 0)
    else
        bg:SetAtlas("UI-HUD-CoolDownManager-Bar-BG", true)
        bg:SetTexCoord(0, 1, 0, 1)
        bg:SetDrawLayer("BACKGROUND")
        point(bg, "TOPLEFT", bar, "TOPLEFT", -2, 3)
        point(bg, "BOTTOMRIGHT", bar, "BOTTOMRIGHT", 6, -6)
    end
    if era then g.PixelUtil.SetSize(bg, o.healthBarBorderWidth, o.healthBarBorderHeight)
    else bg:SetSize(o.healthBarBorderWidth, o.healthBarBorderHeight) end
    local offsets = k.SELECTED_BORDER_OFFSETS
    point(bar.selectedBorder, "TOPLEFT", bg, "TOPLEFT", era and -1 or offsets.topLeftX, era and 1 or offsets.topLeftY)
    point(bar.selectedBorder, "BOTTOMRIGHT", bg, "BOTTOMRIGHT", era and -3 or offsets.bottomRightX, era and 3 or offsets.bottomRightY)
    for _, texture in ipairs(self.aggroHighlightTextures) do
        texture:ClearAllPoints()
        texture:SetPoint("BOTTOMLEFT", container, "TOPLEFT", classic and 4 or 0, 0)
        texture:SetPoint("BOTTOMRIGHT", container, "TOPRIGHT", classic and -4 or 0, 0)
    end
    local border = bar:ShouldUseSelectedBorder()
    bar:SetShouldUseSelectedBorder(not classic)
    if border ~= bar:ShouldUseSelectedBorder() then bar:UpdateSelectionBorder() end
    self.RaidTargetFrame:ClearAllPoints()
    if self:IsShowOnlyName() then g.PixelUtil.SetPoint(self.RaidTargetFrame, "BOTTOM", name, "TOP", 0, 10)
    else g.PixelUtil.SetPoint(self.RaidTargetFrame, "RIGHT", container, "LEFT", -leftSpace, 0) end
    point(self.AurasFrame.DebuffListFrame, "BOTTOM", inside and bar or name, "TOP", 0, number(k.DEBUFF_PADDING_CVAR))
    if not era then self:UpdateControlAnchors(rightSpace) end
    self.LevelFrame:ClearAllPoints()
    if era then g.PixelUtil.SetSize(self.LevelFrame, o.levelIconWidth, o.levelIconHeight)
    else self.LevelFrame:SetSize(o.levelIconWidth, o.levelIconHeight) end
    self.LevelFrame.LevelText:SetTextHeight(o.levelFontHeight)
    if classic then point(self.LevelFrame, "CENTER", bg, "RIGHT", -11 * o.horizontalScale, 0) end
end

-- Source methods that read CVarCallbackRegistry see placeholder values. Use live
-- settings and the public event registry, preserving independent source methods.
local live = { OnUnitSet = true, OnUnitCleared = true, ShouldBeSimplified = true, UpdateCastBarDisplay = true,
    GetScaleData = true, UpdateShowOnlyName = true, UpdateNameClassColor = true, UpdateNameRealmDisplay = true,
    UpdateThreatDisplay = true, UpdateForceShowUnitName = true, UpdateAnchors = true }
for key, fn in pairs(m) do
    local path = "NamePlateUnitFrameMixin." .. key
    if st.generated[path] and NamePlateUnitFrameMixin[key] == st.generated[path]
        or live[key] and st.installedFrom[path] == "blizzard-ui" then
        NamePlateUnitFrameMixin[key] = fn
        st.generated[path], st.installedFrom[path] = nil, "fake_nameplate.lua"
        installed[#installed + 1] = path
    end
end
