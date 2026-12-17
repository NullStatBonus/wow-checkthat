-- Level 9. Blizzard_UnitFrame/Shared/CompactUnitFrame.lua.
local st,installed,era=...
local c={}
local function choice(key,pvp)
    return function(f,o)
        if CompactUnitFrame_IsPvpFrame(f) then return o[pvp] end
        return o[key]
    end
end
c.GetOptionHealthText=choice("healthText","pvpHealthText")
if era then
    c.GetOptionDisplayPowerBar=choice("displayPowerBar","pvpDisplayPowerBar")
    c.GetOptionDisplayOnlyHealerPowerBars=choice("displayOnlyHealerPowerBars","pvpDisplayOnlyHealerPowerBars")
end
local function party(key)
    return function(f) return not CompactUnitFrame_IsPvpFrame(f) and f.optionTable[key] end
end
c.GetOptionDisplayBuffs=party("displayBuffs")
c.GetOptionDisplayOnlyDispellableDebuffs=party("displayOnlyDispellableDebuffs")
c.GetOptionDisplayLargerRoleSpecificDebuffs=party("displayLargerRoleSpecificDebuffs")
c.GetOptionShowBigDefensive=party("raidFramesCenterBigDefensive")
if era then
    c.GetOptionShowDispelIndicatorOverlay=party("showDispelIndicatorOverlay")
else
    c.GetOptionDispelIndicatorOverlayType=party("dispelIndicatorOverlayType")
    c.GetOptionDispelIndicatorOverlayAnimation=party("dispelIndicatorOverlayAnimation")
    c.GetOptionDispelIndicatorAnimatedBorder=party("dispelIndicatorAnimatedBorder")
end
function c.GetOptionDisplayDebuffs(f) return CompactUnitFrame_IsPvpFrame(f) or f.optionTable.displayDebuffs end
function c.GetOptionDisplayDispelDebuffs(f)
    return not CompactUnitFrame_IsPvpFrame(f) and CompactUnitFrame_GetOptionDisplayDebuffs(f) and f.optionTable.displayDispelDebuffs
end
function c.GetOptionDispelIndicatorType(f)
    if CompactUnitFrame_IsPvpFrame(f) then return Enum.RaidDispelDisplayType.Disabled end
    return f.optionTable.raidFramesDispelIndicatorType
end
function c.GetOptionCustomHealthBarColors(f) return f.optionTable.healthBarColor or COMPACT_UNIT_FRAME_FRIENDLY_HEALTH_COLOR end
function c.GetOptionCustomHealthBarColorBG(f) return f.optionTable.healthBarColorBG or COMPACT_UNIT_FRAME_FRIENDLY_HEALTH_COLOR_BG end

local events={"VARIABLES_LOADED","CVAR_UPDATE","PLAYER_ENTERING_WORLD","PLAYER_TARGET_CHANGED","PLAYER_SOFT_FRIEND_CHANGED",
    "PLAYER_SOFT_ENEMY_CHANGED","UPDATE_MOUSEOVER_UNIT","PLAYER_LEVEL_UP","PLAYER_ROLES_ASSIGNED","PLAYER_LEVEL_CHANGED",
    "UNIT_ENTERED_VEHICLE","UNIT_EXITED_VEHICLE","READY_CHECK","READY_CHECK_FINISHED","READY_CHECK_CONFIRM",
    "PARTY_MEMBER_DISABLE","PARTY_MEMBER_ENABLE","INCOMING_RESURRECT_CHANGED","GROUP_JOINED","GROUP_LEFT","INCOMING_SUMMON_CHANGED"}
local empty={}
function c.OnLoad(f)
    if not f.ignoreCUFNameRequirement and not f:GetName() then f:Hide(); error("CompactUnitFrames must have a name") end
    for _,event in ipairs(events) do f:RegisterEvent(event) end
    f.maxBuffs,f.maxDebuffs,f.maxDispelDebuffs,f.powerBarUsedHeight=0,0,0,0
    CompactUnitFrame_SetOptionTable(f,empty)
    if not f.disableMouse then CompactUnitFrame_SetUpClicks(f) end
end
function c.SetUpClicks(f) f.centerStatusIcon:SetScript("OnClick",function(_,...) f:Click(...) end) end
function c.UpdateAllFromEditMode(f)
    if era then CompactUnitFrame_UpdateAll(f,true)
    else
        f.avoidPrivateAuraAnchorChange=true
        CompactUnitFrame_UpdateAll(f)
        f.avoidPrivateAuraAnchorChange=nil
    end
end
function c.SubscribeToVisibilityChanged(f,owner,callback)
    f.visibilityChangedCallbacks=f.visibilityChangedCallbacks or {}
    f.visibilityChangedCallbacks[owner]=callback
end
function c.UnsubscribeToVisibilityChanged(f,owner)
    if f.visibilityChangedCallbacks then f.visibilityChangedCallbacks[owner]=nil end
end
function c.OnVisiblityChanged(f)
    if f.visibilityChangedCallbacks then
        for owner,callback in pairs(f.visibilityChangedCallbacks) do callback(owner,f) end
    end
end
function c.OnHide(f)
    CompactUnitFrame_UpdateUnitEvents(f)
    CompactUnitFrame_OnVisiblityChanged(f)
end
function c.OnShow(f)
    CompactUnitFrame_UpdateUnitEvents(f)
    if f.displayedUnit then
        CompactUnitFrame_UpdateInRange(f)
        CompactUnitFrame_UpdateDistance(f)
    end
    CompactUnitFrame_OnVisiblityChanged(f)
end

function c.UpdateInRange(f)
    if not f.optionTable.fadeOutOfRange then return end
    local inside,checked=UnitInRange(f.displayedUnit)
    local outside=checked and not inside
    if outside~=f.outOfRange then
        f.outOfRange=outside
        CompactUnitFrame_UpdateCenterStatusIcon(f)
    end
end
function c.GetRangeAlpha(f)
    if not f.optionTable.fadeOutOfRange then return 1 end
    if f.outOfRange==nil then CompactUnitFrame_UpdateInRange(f) end
    return f.outOfRange and .5 or 1
end
function c.UpdateDistance(f)
    local d,checked=UnitDistanceSquared(f.displayedUnit)
    if checked and (d<62500)~=f.inDistance then
        f.inDistance=d<62500
        CompactUnitFrame_UpdateCenterStatusIcon(f)
    end
end
function c.IsWithinDistanceThreshold(f) return f.inDistance end
local icons={IncomingResurrection="Rez",IncomingSummonPending="SummonPending",IncomingSummonAccepted="SummonAccepted",
    IncomingSummonDeclined="SummonDeclined",InOtherPhase="Phasing",InPublicGroup="LFR"}
local preview={}
for key in pairs(icons) do preview[#preview+1]=key end
function c.GetCenterStatusIconState(f)
    if CompactUnitFrame_IsPvpFrame(f) then return nil end
    if EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive() then
        f.editModeStatus=f.editModeStatus or preview[math.random(#preview)]
        return f.editModeStatus,Enum.PhaseReason.WarMode
    end
    if not f.centerStatusIcon then return nil end
    local o,u=f.optionTable,f.unit
    if o.displayIncomingSummon and C_IncomingSummon.HasIncomingSummon(u) then
        local status=C_IncomingSummon.IncomingSummonStatus(u)
        if status==Enum.SummonStatus.Pending then return "IncomingSummonPending" end
        if status==Enum.SummonStatus.Accepted then return "IncomingSummonAccepted" end
        if status==Enum.SummonStatus.Declined then return "IncomingSummonDeclined" end
    end
    if o.displayIncomingResurrect and UnitHasIncomingResurrection(u) then return "IncomingResurrection" end
    if CompactUnitFrame_IsWithinDistanceThreshold(f) and o.displayInOtherPhase then
        local reason=UnitPhaseReason(u)
        if reason then return "InOtherPhase",reason end
    end
    if o.displayInOtherGroup and UnitInOtherParty(u) then return "InPublicGroup" end
    return nil
end
function c.UpdateCenterStatusIcon(f)
    local icon=f.centerStatusIcon
    if icon then
        local state,reason=CompactUnitFrame_GetCenterStatusIconState(f)
        if not state then icon:Hide()
        elseif icons[state] then
            icon.tooltip=nil
            if state=="InOtherPhase" then icon.tooltip=PartyUtil.GetPhasedReasonString(reason,f.unit)
            elseif state=="InPublicGroup" then icon.tooltip=PARTY_IN_PUBLIC_GROUP_MESSAGE
            elseif state=="IncomingSummonAccepted" then icon.tooltip=INCOMING_SUMMON_TOOLTIP_SUMMON_ACCEPTED
            elseif state=="IncomingSummonDeclined" then icon.tooltip=INCOMING_SUMMON_TOOLTIP_SUMMON_DECLINED end
            icon.texture:SetAtlas("RaidFrame-Icon-"..icons[state])
            icon:Show()
            icon:SetFrameLevel(state:find("^IncomingSummon") and 125 or 110)
        end
    end
    f:SetAlpha(CompactUnitFrame_GetRangeAlpha(f))
end

function c.UpdateStatusText(f)
    local t,u=f.statusText,f.displayedUnit
    if not t then return end
    if not f.optionTable.displayStatusText then t:Hide(); return end
    local mode=CompactUnitFrame_GetOptionHealthText(f,f.optionTable)
    if not UnitIsConnected(f.unit) then t:SetText(PLAYER_OFFLINE)
    elseif UnitIsDeadOrGhost(u) then t:SetText(DEAD)
    elseif mode=="health" then t:SetText(UnitHealth(u))
    elseif mode=="losthealth" then
        local lost=UnitHealthMax(u)-UnitHealth(u)
        if lost<=0 then t:Hide(); return end
        t:SetFormattedText(LOST_HEALTH,lost)
    elseif mode=="perc" and UnitHealthMax(u)>0 then t:SetFormattedText("%d%%",math.ceil(100*(UnitHealth(u)/UnitHealthMax(u))))
    else t:Hide(); return end
    t:Show()
end
function c.GetHealthValuesActual(f)
    local u=f.displayedUnit
    return UnitGetIncomingHeals(u,"player") or 0,UnitGetIncomingHeals(u) or 0,UnitGetTotalAbsorbs(u) or 0,UnitGetTotalHealAbsorbs(u) or 0
end
c.GetHealthValues=c.GetHealthValuesActual
function c.UpdateLevel(f,playerLevel)
    local view=f.LevelFrame
    if not f.optionTable.showLevel then
        if view then view:Hide() end
        return
    end
    view:Show()
    local level=UnitLevel(f.unit)
    if level>0 then
        local color=UnitCanAttack("player",f.unit) and GetRelativeDifficultyColor(playerLevel or UnitLevel("player"),level) or UNIT_LEVEL_NON_ATTACKABLE
        view.LevelText:SetText(level)
        view.LevelText:SetVertexColor(color.r,color.g,color.b)
    end
    view.LevelText:SetShown(level>0)
    view.HighLevelTexture:SetShown(level<=0)
end
function c.UpdateWidgetSet(f)
    if f.WidgetContainer then f.WidgetContainer:RegisterForWidgetSet(UnitWidgetSet(f.unit),DefaultWidgetLayout,nil,f.unit) end
end
function c.UpdateLootFrame(f)
    if not f.WidgetContainer then return end
    f.classificationIndicator:Hide()
    f.PlayerLevelDiffFrame:Hide()
    f.HealthBarsContainer:Hide()
    f.name:Hide()
    f:SetScale(.75)
    f.WidgetContainer:RegisterForWidgetSet(561,DefaultWidgetLayout,nil,f.unit)
end
function c.ClearWidgetSet(f)
    if f.WidgetContainer then f.WidgetContainer:UnregisterForWidgetSet() end
end
function c.OpenMenu(_,unit)
    if not unit then return end
    local kind,name
    if UnitIsUnit(unit,"player") then kind="SELF"
    elseif UnitIsUnit(unit,"vehicle") then kind="VEHICLE"
    elseif UnitIsUnit(unit,"pet") then kind="PET"
    elseif UnitIsHumanPlayer(unit) then kind=UnitInRaid(unit) and "RAID_PLAYER" or UnitInParty(unit) and "PARTY" or "PLAYER"
    else kind,name="TARGET",RAID_TARGET_ICON end
    UnitPopup_OpenMenu(kind,{unit=unit,name=name})
end

local function threat(f)
    if f.explicitThreatSituation then return f.explicitThreatSituation end
    if UnitInParty("player")==false then return end
    if not f.optionTable.usePlayerForAggroHighlightThreat then return UnitThreatSituation(f.displayedUnit) end
    if PlayerUtil.IsPlayerEffectivelyTank() then return UnitThreatLeadSituation("player",f.displayedUnit) end
    return UnitThreatSituation("player",f.displayedUnit)
end
function c.UpdateAggroHighlight(f)
    local status=(f.optionTable.displayAggroHighlight or f.displayAggroHighlight) and threat(f)
    local show=status and status>0
    if f.aggroHighlight then
        f.aggroHighlight:SetShown(not not show)
        if show then
            local color=status==3 and HIGH_THREAT_COLOR or status<=2 and GAINING_THREAT_COLOR or NO_THREAT_COLOR
            local r,g,b=color:GetRGBA()
            f.aggroHighlight:SetVertexColor(r,g,b)
        end
    end
    if f.UpdateAggroHighlight then f:UpdateAggroHighlight() end
end
local function flash(f)
    if not f.displayAggroFlash then return false end
    if f.explicitAggroFlash or f.LoseAggroAnim:IsPlaying() then return true end
    local old=f.isTanking
    f.isTanking=UnitDetailedThreatSituation("player",f.displayedUnit)
    return old~=nil and old~=f.isTanking and f.isTanking~=PlayerUtil.IsPlayerEffectivelyTank()
end
function c.UpdateAggroFlash(f)
    if not f.aggroFlash then return end
    local show=flash(f)
    f.aggroFlash:SetShown(show)
    if show and not f.LoseAggroAnim:IsPlaying() then f.LoseAggroAnim:Play() end
end
function c.UpdateHealthBorder(f)
    if f.UpdateHealthBorderOverride and f:UpdateHealthBorderOverride() then return end
    local o,u=f.optionTable,f.displayedUnit
    local soft=o.softTargetBorderColor and (UnitIsUnit(u,"softenemy") or UnitIsUnit(u,"softfriend"))
    local color,underline=o.defaultBorderColor
    if soft and GetCVarBool("SoftTargetForce") and IsTargetLoose() then color=o.softTargetBorderColor
    elseif o.selectedBorderColor and UnitIsUnit(u,"target") then color=o.selectedBorderColor
    elseif soft then color,underline=o.softTargetBorderColor,true
    elseif o.tankBorderColor and IsInGroup() and PlayerUtil.IsPlayerEffectivelyTank() then
        local tank,status=UnitDetailedThreatSituation("player",u)
        if not tank and status~=nil then color=o.tankBorderColor end
    end
    local border=f.HealthBarsContainer and f.HealthBarsContainer.border
    if not color or not border then return end
    if underline then border:SetUnderlineColor(color:GetRGBA()) else border:SetVertexColor(color:GetRGBA()) end
    local cast=f.CastBarsContainer and f.CastBarsContainer.castBar
    if cast and cast.border then cast.border:SetVertexColor(color:GetRGBA()) end
end
function c.UpdatePowerColor(f)
    local bar=f.powerBar
    if not bar then return end
    if not UnitIsConnected(f.unit) then bar:SetStatusBarColor(.5,.5,.5); return end
    local info=GetUnitPowerBarInfo(f.unit)
    if info and info.showOnRaid then bar:SetStatusBarColor(.7,.7,.6); return end
    local id,key,r,g,b=UnitPowerType(f.displayedUnit)
    local color=PowerBarColor[key]
    if not color and not r then color=PowerBarColor[id] or PowerBarColor.MANA end
    if color then r,g,b=color.r,color.g,color.b end
    bar:SetStatusBarColor(r,g,b)
end

for key,fn in pairs(c) do
    local path="CompactUnitFrame_"..key
    if st.generated[path] and _G[path]==st.generated[path] then
        _G[path]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_compactcontrols.lua"
        installed[#installed+1]=path
    end
end

local path="DefaultCompactUnitFrameOptions.updateAllSetupFunc"
if era and st.generated[path] and DefaultCompactUnitFrameOptions.updateAllSetupFunc==st.generated[path] then
    DefaultCompactUnitFrameOptions.updateAllSetupFunc=DefaultCompactUnitFrameSetup
    st.generated[path],st.installedFrom[path]=nil,"fake_compactcontrols.lua"
    installed[#installed+1]=path
end
