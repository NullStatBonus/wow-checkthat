-- Blizzard_UnitFrame/Shared/CompactUnitFrame.lua and CompactUnitFrameUtil.lua
local st, installed, era = ...
local g, c = _G, {}
local function install(target, key, path, fn, force)
    if st.generated[path] and target[key] == st.generated[path] or force and st.installedFrom[path] == "blizzard-ui" then
        target[key] = fn
        st.generated[path], st.installedFrom[path] = nil, "fake_compact.lua"
        installed[#installed + 1] = path
    end
end

-- Blizzard_UnitFrame/{Classic,Mainline}/UnitFrame.lua.
do
    local api = {}
    local function owner(b) return era and b:GetParent() or b.unitFrame end
    local function hasUnit(b) return not b.ignoreNoUnit or g.UnitGUID(b.unit) end
    local function healthEvents(b)
        if b.frequentUpdates then
            b:SetScript("OnUpdate",g.UnitFrameHealthBar_OnUpdate)
            b:UnregisterEvent("UNIT_HEALTH")
        else
            b:SetScript("OnUpdate",nil)
            b:RegisterUnitEvent("UNIT_HEALTH",b.unit)
        end
    end
    if not era then
        api.UnitFrameHealthBar_RefreshUpdateEvent = healthEvents
        function api.UnitFrameHealthBar_SetUnit(b,unit)
            b.unit = unit
            g.UnitFrameHealthBar_RefreshUpdateEvent(b)
        end
    end
    function api.UnitFrameHealthBar_Initialize(unit,b,text,frequent)
        if not b then return end
        b.unit = unit
        b:SetBarText(text)
        b.frequentUpdates = frequent
        if frequent then b:RegisterEvent("VARIABLES_LOADED") end
        if not era then g.UnitFrameHealthBar_RefreshUpdateEvent(b)
        elseif frequent then b:SetScript("OnUpdate",g.UnitFrameHealthBar_OnUpdate)
        else b:RegisterUnitEvent("UNIT_HEALTH",unit) end
        b:RegisterUnitEvent("UNIT_MAXHEALTH",unit)
        b:SetScript("OnEvent",g.UnitFrameHealthBar_OnEvent)
        local player = owner(b) == g.PlayerFrame
        b.tooltipTitle = player and g.HEALTH or nil
        b.tooltipText = player and g.NEWBIE_TOOLTIP_HEALTHBAR or nil
    end
    function api.UnitFrameHealthBar_OnEvent(b,event,...)
        if event == "CVAR_UPDATE" then b:TextStatusBarOnEvent(event,...)
        elseif event == "VARIABLES_LOADED" then
            b:UnregisterEvent(event)
            if era then healthEvents(b) else g.UnitFrameHealthBar_RefreshUpdateEvent(b) end
        elseif (era or b:IsShown()) and hasUnit(b) then g.UnitFrameHealthBar_Update(b,...) end
    end
    function api.UnitFrameHealthBar_OnUpdate(b)
        if b.disconnected or b.lockValues then return end
        local value,loss = g.UnitHealth(b.unit),b.AnimatedLossBar
        if value ~= b.currValue and hasUnit(b) then
            if loss then loss:UpdateHealth(value,b.currValue) end
            b:SetValue(value)
            b.currValue = value
            b:UpdateTextString()
            g.UnitFrameHealPredictionBars_Update(owner(b))
        end
        if loss then loss:UpdateLossAnimation(value) end
    end
    local function disconnected(b,unit,maximum)
        if not b.lockColor then b:SetStatusBarColor(.5,.5,.5) end
        b.currValue = not era and g.UnitIsDead(unit) and 0 or maximum
        b:SetValue(b.currValue)
    end
    function api.UnitFrameHealthBar_Update(b,unit)
        if not b or b.lockValues then return end
        if unit == b.unit then
            local maximum = g.UnitHealthMax(unit)
            local classic = era and g.GetClassicExpansionLevel() <= g.LE_EXPANSION_BURNING_CRUSADE
            if classic then b.showPercentage = false end
            b.forceHideText = maximum == 0
            if b.forceHideText then maximum = 1
            elseif classic and (maximum == 100 or not g.ShouldKnowUnitHealth(unit)) then b.showPercentage = true end
            b:SetMinMaxValues(0,maximum)
            if b.AnimatedLossBar then b.AnimatedLossBar:UpdateHealthMinMax() end
            b.disconnected = not g.UnitIsConnected(unit)
            if b.disconnected then disconnected(b,unit,maximum)
            else
                local value = g.UnitHealth(unit)
                if not b.lockColor then b:SetStatusBarColor(0,1,0) end
                b:SetValue(value)
                b.currValue = value
            end
        end
        b:UpdateTextString()
        if not era then g.UnitFrameHealPredictionBars_Update(b.unitFrame) end
    end
    -- Blizzard_GameTooltip/HealthBar.lua
    function api.HealthBar_OnValueChanged(b,value,smooth)
        if not value or b.lockColor then return end
        local lo,hi = b:GetMinMaxValues()
        if value < lo or value > hi then return end
        local p = hi > lo and (value-lo)/(hi-lo) or 0
        if smooth then b:SetStatusBarColor(math.min(1,2*(1-p)),math.min(1,2*p),0)
        else b:SetStatusBarColor(0,1,0) end
    end
    function api.UnitFrameHealthBar_OnValueChanged(b,value)
        b:OnStatusBarValueChanged(value)
        g.HealthBar_OnValueChanged(b,value)
    end

    function api.UnitFrameManaBar_RegisterDefaultEvents(b) b:RegisterUnitEvent("UNIT_POWER_UPDATE",b.unit) end
    function api.UnitFrameManaBar_UnregisterDefaultEvents(b) b:UnregisterEvent("UNIT_POWER_UPDATE") end
    function api.UnitFrameManaBar_Initialize(unit,b,text,frequent)
        if not b then return end
        b.unit,b.texture = unit,b:GetStatusBarTexture()
        b:SetBarText(text)
        b.frequentUpdates = frequent
        if frequent then
            b:RegisterEvent("VARIABLES_LOADED")
            b:SetScript("OnUpdate",g.UnitFrameManaBar_OnUpdate)
        else g.UnitFrameManaBar_RegisterDefaultEvents(b) end
        b:RegisterEvent("UNIT_DISPLAYPOWER")
        b:RegisterUnitEvent("UNIT_MAXPOWER",unit)
        if not era then
            b:RegisterUnitEvent("PLAYER_GAINS_VEHICLE_DATA",unit)
            b:RegisterUnitEvent("PLAYER_LOSES_VEHICLE_DATA",unit)
        end
        if unit == "player" then
            b:RegisterEvent("PLAYER_DEAD")
            b:RegisterEvent("PLAYER_ALIVE")
            b:RegisterEvent("PLAYER_UNGHOST")
        end
        b:SetScript("OnEvent",g.UnitFrameManaBar_OnEvent)
    end
    function api.UnitFrameManaBar_OnEvent(b,event,...)
        if event == "CVAR_UPDATE" then b:TextStatusBarOnEvent(event,...)
        elseif event == "VARIABLES_LOADED" then
            b:UnregisterEvent(event)
            if b.frequentUpdates then
                b:SetScript("OnUpdate",g.UnitFrameManaBar_OnUpdate)
                g.UnitFrameManaBar_UnregisterDefaultEvents(b)
            else
                g.UnitFrameManaBar_RegisterDefaultEvents(b)
                b:SetScript("OnUpdate",nil)
            end
        elseif event == "PLAYER_ALIVE" or event == "PLAYER_DEAD" or event == "PLAYER_UNGHOST"
            or (not era and (event == "PLAYER_GAINS_VEHICLE_DATA" or event == "PLAYER_LOSES_VEHICLE_DATA")) then
            g.UnitFrameManaBar_UpdateType(b)
        elseif hasUnit(b) then g.UnitFrameManaBar_Update(b,...) end
    end
    local function available(b)
        return g.UnitPower(b.unit,b.powerType)-(owner(b).predictedPowerCost or 0)
    end
    function api.UnitFrameManaBar_OnUpdate(b)
        if b.disconnected or b.lockValues then return end
        local value = available(b)
        if value == b.currValue and not b.forceUpdate then return end
        b.forceUpdate = nil
        if not hasUnit(b) then return end
        local old,feedback = b.currValue or 0,b.FeedbackFrame
        if feedback and feedback.maxValue ~= 0 and math.abs(value-old)/feedback.maxValue > .1 then
            feedback:StartFeedbackAnim(old,value)
        end
        if b.FullPowerFrame and b.FullPowerFrame.active then b.FullPowerFrame:StartAnimIfFull(value) end
        b:SetValue(value)
        b.currValue = value
        b:UpdateTextString()
    end
    function api.UnitFrameManaBar_Update(b,unit)
        if not b or b.lockValues then return end
        if unit == b.unit then
            g.UnitFrameManaBar_UpdateType(b)
            local maximum = g.UnitPowerMax(unit,b.powerType)
            b:SetMinMaxValues(0,maximum)
            b.disconnected = not g.UnitIsConnected(unit)
            if b.disconnected then disconnected(b,unit,maximum)
            else
                if b.FullPowerFrame then b.FullPowerFrame:SetMaxValue(maximum) end
                b:SetValue(available(b))
                b.forceUpdate = true
            end
        end
        b:UpdateTextString()
    end
    local function changedPower(b,kind,token,modern,info)
        if b.powerType == kind then return end
        b.powerType,b.powerToken = kind,token
        if b.FullPowerFrame then b.FullPowerFrame:RemoveAnims() end
        if not era and b.FeedbackFrame then b.FeedbackFrame:StopFeedbackAnim() end
        b.currValue = g.UnitPower("player",kind)
        if era then return end
        local prediction = b.unitFrame.myManaCostPredictionBar
        if prediction then
            prediction:Hide()
            if modern then prediction:SetFillColor(info and info.predictionColor or g.POWERBAR_PREDICTION_COLOR_MANA) end
        end
        b.unitFrame.predictedPowerCost = 0
    end
    local function dead(b)
        return b.unit == "player" and (g.UnitIsDead("player") or g.UnitIsGhost("player"))
            and (not era or not g.UnitIsFeignDeath("player"))
    end
    local function tintTexture(b)
        local texture,grey = b:GetStatusBarTexture(),dead(b)
        b:SetStatusBarColor(1,1,1)
        texture:SetDesaturated(grey)
        texture:SetAlpha(grey and .5 or 1)
    end
    local function oldType(b)
        if not b then return end
        local f = owner(b)
        local kind,token,r,green,blue = g.UnitPowerType(b.unit)
        local info = g.PowerBarColor[token]
        local path = "Interface\\TargetingFrame\\UI-StatusBar"
        if not era then b:SetStatusBarTexture(path) end
        if not b.lockColor then
            if info then
                if info.atlas then
                    b:SetStatusBarTexture(info.atlas)
                    tintTexture(b)
                else
                    if era then b:SetStatusBarTexture(path) end
                    if dead(b) then b:SetStatusBarColor(.6,.6,.6,.5)
                    elseif era then b:SetStatusBarColor(info.r,info.g,info.b,1)
                    else b:SetStatusBarColor(info.r,info.g,info.b) end
                end
                if b.FeedbackFrame then b.FeedbackFrame:Initialize(info,b.unit,kind) end
                if b.FullPowerFrame then b.FullPowerFrame:Initialize(info.fullPowerAnim) end
                if not era and b.Spark then b.Spark:SetVisuals(info) end
            elseif r then b:SetStatusBarColor(r,green,blue) end
        end
        changedPower(b,kind,token)
        if era and not f.noTextPrefix then b:SetBarTextPrefix(g[token]) end
        b:UpdateTextString()
        if b.unit ~= "pet" then
            if f:GetName() == "PlayerFrame" and kind then
                b.tooltipTitle = g[token]
                b.tooltipText = g[(era and "NEWBIE_TOOLTIP_MANABAR" or "NEWBIE_TOOLTIP_MANABAR_")..kind]
            else b.tooltipTitle,b.tooltipText = nil,nil end
        end
    end
    if era then api.UnitFrameManaBar_UpdateType = oldType
    else
        api.UnitFrameManaBar_UpdateTypeOld = oldType
        function api.UnitFrameManaBar_SetOverrideInfo(b,info)
            b.overrideInfo = info
            g.UnitFrameManaBar_UpdateType(b)
        end
        function api.UnitFrameManaBar_UpdateType(b)
            if not b then return end
            local f = b.unitFrame
            if not f.frameType then g.UnitFrameManaBar_UpdateTypeOld(b); return end
            local kind,token,r,green,blue = g.UnitPowerType(b.unit)
            local info = b.overrideInfo or g.PowerBarColor[token]
            local base = "UI-HUD-UnitFrame-"..f.frameType..(f.portrait and "-PortraitOn" or "-PortraitOff")
            if f.frameType == "Party" and f.state == "vehicle" then base = base.."-Vehicle" end
            if info then
                local atlas = info.atlas
                if info.atlasElementName then
                    if f.frameType == "Player" and f.state == "player" and f.activeAlternatePowerBar and info.hasClassResourceVariant then
                        base = base.."-ClassResource"
                    end
                    atlas = base.."-Bar-"..info.atlasElementName
                end
                if atlas then b:SetStatusBarTexture(atlas) end
                tintTexture(b)
                if b.FeedbackFrame then b.FeedbackFrame:Initialize({atlas=atlas},b.unit,kind) end
                if b.FullPowerFrame then b.FullPowerFrame:Initialize(info.fullPowerAnim) end
                if b.Spark then b.Spark:SetVisuals(info.spark) end
            else
                b:SetStatusBarColor(1,1,1)
                if r then b:SetStatusBarColor(r,green,blue) end
                b:SetStatusBarTexture(base..(r and "-Bar-Mana-Status" or "-Bar-Mana"))
            end
            changedPower(b,kind,token,true,info)
            b:UpdateTextString()
        end
    end
    function api.ShowNumericThreat() return not not g.GetCVarBool("threatShowNumeric") end
    function api.UnitFrame_UpdateThreatIndicator(indicator,numeric,unit)
        if not indicator or (unit and unit ~= indicator.feedbackUnit) then return end
        local from,to = indicator.feedbackUnit,indicator.unit
        local status
        if from == to then status = g.UnitThreatSituation(from) else status = g.UnitThreatSituation(from,to) end
        if not g.IsThreatWarningEnabled() or (not era and g.UnitIsDead(to)) then
            indicator:Hide()
            if numeric then numeric:Hide() end
            return
        end
        if status and status > 0 then
            indicator:SetVertexColor(g.GetThreatStatusColor(status))
            indicator:Show()
        else indicator:Hide() end
        if not numeric then return end
        if not g.ShowNumericThreat() or g.UnitClassification(to) == "minus" then numeric:Hide(); return end
        local tanking,detail,_,value = g.UnitDetailedThreatSituation(from,to)
        if tanking then value = g.UnitThreatPercentageOfLead(from,to)
        elseif not era and g.PlayerUtil.IsPlayerEffectivelyTank() then detail=2 end
        if not value or value == 0 then numeric:Hide(); return end
        if era then value = math.min(value,g.MAX_DISPLAYED_THREAT_PERCENT) end
        numeric.text:SetText(string.format("%1.0f",value).."%")
        numeric.bg:SetVertexColor(g.GetThreatStatusColor(detail))
        numeric:Show()
    end
    function api.UnitFrameThreatIndicator_OnEvent(f,event,...)
        if f.OnEvent then f.OnEvent(f,event,...) end
        if event == "UNIT_THREAT_SITUATION_UPDATE" then
            g.UnitFrame_UpdateThreatIndicator(f.threatIndicator,f.threatNumericIndicator,...)
        end
    end
    function api.UnitFrameThreatIndicator_Initialize(unit,f,feedback)
        local indicator = f.threatIndicator
        if not indicator then return end
        indicator.unit,indicator.feedbackUnit = unit,feedback or unit
        f:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
        if f.OnEvent == nil then f.OnEvent = f:GetScript("OnEvent") or false end
        f:SetScript("OnEvent",g.UnitFrameThreatIndicator_OnEvent)
    end
    function api.UnitFrame_OnLeave(f)
        f.UpdateTooltip = nil
        if era and g.GetCVar("showNewbieTips") == "1" then g.GameTooltip:Hide()
        else g.GameTooltip:FadeOut() end
    end
    if not era then
        function api.UnitFrame_UpdateReplacePortraitSettingRegistration(f)
            if f.unit then
                if f.replacePortraitSettingChangedHandlers then return end
                local handles = {}
                f.replacePortraitSettingChangedHandlers = handles
                for _,key in ipairs({"ReplaceMyPlayerPortrait","ReplaceOtherPlayerPortraits"}) do
                    handles[#handles+1] = g.Settings.SetOnValueChangedCallback(key,g.UnitFramePortrait_Update,f)
                end
            elseif f.replacePortraitSettingChangedHandlers then
                for _,handle in ipairs(f.replacePortraitSettingChangedHandlers) do handle:Unregister() end
                f.replacePortraitSettingChangedHandlers = nil
            end
        end
    end
    local function predictionEvents(f,unit)
        if f.myHealPredictionBar then
            f:RegisterUnitEvent("UNIT_MAXHEALTH",unit)
            f:RegisterUnitEvent("UNIT_HEAL_PREDICTION",unit)
        end
        if f.totalAbsorbBar then f:RegisterUnitEvent("UNIT_ABSORB_AMOUNT_CHANGED",unit) end
    end
    function api.UnitFrame_SetUnit(f,unit,h,m)
        if f.unit ~= unit then
            predictionEvents(f,unit)
            if not h.frequentUpdates then h:RegisterUnitEvent("UNIT_HEALTH",unit) end
            -- Both client files register power events before replacing manabar.unit.
            if m and not m.frequentUpdates then g.UnitFrameManaBar_RegisterDefaultEvents(m) end
            h:RegisterUnitEvent("UNIT_MAXHEALTH",unit)
            if f.PlayerFrameHealthBarAnimatedLoss then f.PlayerFrameHealthBarAnimatedLoss:SetUnitHealthBar(unit,h) end
        end
        f.unit = unit
        if era then h.unit = unit
        else
            g.UnitFrame_UpdateReplacePortraitSettingRegistration(f)
            g.UnitFrameHealthBar_SetUnit(h,unit)
        end
        if m then m.unit = unit end
        f:SetAttribute("unit",unit)
        g.securecall("UnitFrame_Update",f)
    end
    function api.UnitFrame_Update(f,party)
        local unit = f.unit
        if f.name then
            local name = f.overrideName or unit
            if era then f.name:SetText(g.GetUnitName(name,party))
            else
                local text
                if g.RegionalUniqueNamesEnabled() and g.UnitIsUnit(unit,"player") and not g.C_PlayerInfo.ShouldDisplaySurname() then
                    text = g.NameUtil.GetUnitFirstName(name)
                else text = g.NameUtil.FormatUnitNameForDisplay(name,party) end
                if text then
                    if g.UnitInPartyIsAI(unit) and (g.C_LFGInfo.IsInLFGFollowerDungeon() or g.C_PartyInfo.IsPartyWalkIn()) then
                        text = g.LFG_FOLLOWER_NAME_PREFIX:format(text)
                    end
                    f.name:SetText(text)
                end
            end
        end
        g.UnitFramePortrait_Update(f)
        if not era and f.tempMaxHealthLossBar and f.tempMaxHealthLossBar.initialized then
            f.tempMaxHealthLossBar:OnMaxHealthModifiersChanged(g.GetUnitTotalModifiedMaxHealthPercent(unit))
        end
        g.UnitFrameHealthBar_Update(f.healthbar,unit)
        g.UnitFrameManaBar_Update(f.manabar,unit)
        if not era then g.UnitFrame_UpdateThreatIndicator(f.threatIndicator,f.threatNumericIndicator) end
        g.UnitFrameHealPredictionBars_UpdateMax(f)
        g.UnitFrameHealPredictionBars_Update(f)
        if not era then g.UnitFrameManaCostPredictionBars_Update(f) end
    end
    local cast = {UNIT_SPELLCAST_START=true,UNIT_SPELLCAST_STOP=true,UNIT_SPELLCAST_FAILED=true,UNIT_SPELLCAST_SUCCEEDED=true}
    function api.UnitFrame_OnEvent(f,event,unit,value)
        if unit ~= f.unit then
            if event == "PORTRAITS_UPDATED" then g.UnitFramePortrait_Update(f) end
            return
        end
        if event == "UNIT_NAME_UPDATE" then
            if era then f.name:SetText(g.GetUnitName(unit)) else g.UnitFrame_Update(f) end
        elseif event == "UNIT_PORTRAIT_UPDATE" then g.UnitFramePortrait_Update(f)
        elseif event == "UNIT_DISPLAYPOWER" and f.manabar then g.UnitFrameManaBar_UpdateType(f.manabar)
        elseif event == "UNIT_MAXHEALTH" then g.UnitFrameHealPredictionBars_UpdateMax(f)
        elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" or event == "UNIT_ABSORB_AMOUNT_CHANGED" then
            g.UnitFrameHealPredictionBars_Update(f)
        elseif cast[event] then
            local _,_,_,start,finish,_,_,_,id = g.UnitCastingInfo(unit)
            g.UnitFrameManaCostPredictionBars_Update(f,event=="UNIT_SPELLCAST_START",start,finish,id)
        elseif not era and event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" then
            f.tempMaxHealthLossBar:OnMaxHealthModifiersChanged(value)
            g.UnitFrameHealthBar_OnUpdate(f.healthbar)
        end
    end
    local frequent = {player=true,pet=true,vehicle=true,target=true,focus=true,targettarget=true,focustarget=true}
    function api.UnitFrame_Initialize(f,unit,name,...)
        local portrait,h,ht,m,mt,indicator,feedback,numeric
        if era then
            local overlay
            portrait,h,ht,m,mt,indicator,feedback,numeric,f.myHealPredictionBar,f.otherHealPredictionBar,
                f.totalAbsorbBar,overlay,f.overAbsorbGlow,f.overHealAbsorbGlow,f.healAbsorbBar,
                f.healAbsorbBarLeftShadow,f.healAbsorbBarRightShadow,f.myManaCostPredictionBar = ...
            if f.myManaCostPredictionBar then f.myManaCostPredictionBar:ClearAllPoints() end
            if f.healAbsorbBarLeftShadow then f.healAbsorbBarLeftShadow:ClearAllPoints() end
            if f.healAbsorbBarRightShadow then f.healAbsorbBarRightShadow:ClearAllPoints() end
        else
            f.frameType,portrait,h,ht,m,mt,indicator,feedback,numeric,f.myHealPredictionBar,f.otherHealPredictionBar,
                f.totalAbsorbBar,f.overAbsorbGlow,f.overHealAbsorbGlow,f.healAbsorbBar,f.myManaCostPredictionBar,f.tempMaxHealthLossBar = ...
            if h then h.unitFrame = f end
            if m then m.unitFrame = f end
        end
        f.unit,f.name,f.portrait,f.healthbar,f.manabar = unit,name,portrait,h,m
        f.threatIndicator,f.threatNumericIndicator = indicator,numeric
        if f.overAbsorbGlow then
            f.overAbsorbGlow:ClearAllPoints()
            f.overAbsorbGlow:SetPoint("TOPLEFT",h,"TOPRIGHT",-7,0)
            f.overAbsorbGlow:SetPoint("BOTTOMLEFT",h,"BOTTOMRIGHT",-7,0)
        end
        if f.overHealAbsorbGlow then
            f.overHealAbsorbGlow:ClearAllPoints()
            f.overHealAbsorbGlow:SetPoint("BOTTOMRIGHT",h,"BOTTOMLEFT",7,0)
            f.overHealAbsorbGlow:SetPoint("TOPRIGHT",h,"TOPLEFT",7,0)
        end
        if h then h.capNumericDisplay = true end
        if m then m.capNumericDisplay = true end
        g.UnitFrameHealthBar_Initialize(unit,h,ht,true)
        g.UnitFrameManaBar_Initialize(unit,m,mt,frequent[unit] or false)
        g.UnitFrameThreatIndicator_Initialize(unit,f,feedback)
        g.UnitFrame_Update(f)
        f:RegisterForClicks("LeftButtonUp","RightButtonUp")
        f:RegisterEvent("UNIT_NAME_UPDATE")
        f:RegisterEvent("UNIT_DISPLAYPOWER")
        f:RegisterEvent("UNIT_PORTRAIT_UPDATE")
        f:RegisterEvent("PORTRAITS_UPDATED")
        predictionEvents(f,unit)
        if f.myManaCostPredictionBar then for event in pairs(cast) do f:RegisterUnitEvent(event,unit) end end
        if f.healAbsorbBar then f:RegisterUnitEvent("UNIT_HEAL_ABSORB_AMOUNT_CHANGED",unit) end
        if not era then
            if f.tempMaxHealthLossBar then f:RegisterUnitEvent("UNIT_MAX_HEALTH_MODIFIERS_CHANGED",unit) end
            g.UnitFrame_UpdateReplacePortraitSettingRegistration(f)
        end
    end
    for name,fn in pairs(api) do install(g,name,name,fn) end
end

function c.GetOptionUseClassColors(f)
    if g.C_GameRules.GetActiveGameMode() == g.Enum.GameMode.Plunderstorm then return false end
    if g.CompactUnitFrame_IsPvpFrame(f) then return f.optionTable.pvpUseClassColors end
    return f.optionTable.useClassColors
end
function c.IsTapDenied(f)
    return f.optionTable.greyOutWhenTapDenied and not g.UnitPlayerControlled(f.unit) and g.UnitIsTapDenied(f.unit)
end
function c.IsOnThreatListWithPlayer(unit)
    local _, status = g.UnitDetailedThreatSituation("player", unit)
    return status ~= nil
end
function c.UpdateName(f)
    if f.UpdateNameOverride and f:UpdateNameOverride() then return end
    local show
    if f.ShouldShowName then show = f:ShouldShowName() else show = g.ShouldShowName(f) end
    if not show then f.name:Hide(); return end
    local o, u, display = f.optionTable, f.unit, f.displayedUnit
    local name
    if not era then
        -- Mainline/UnitFrame.lua delegates GetUnitName to Camelot's surname formatter.
        name = g.NameUtil.FormatUnitNameForDisplay(u, o.updateNameUsesGetUnitName and not f.hideRealmName)
    elseif o.updateNameUsesGetUnitName then name = g.GetUnitName(u, true)
    else name = g.UnitName(u) end
    if g.C_Commentator.IsSpectating() and name then name = g.C_Commentator.GetPlayerOverrideName(name) or name end
    if g.UnitInPartyIsAI(u) and (g.C_LFGInfo.IsInLFGFollowerDungeon() or g.C_PartyInfo.IsPartyWalkIn()) then
        name = g.LFG_FOLLOWER_NAME_PREFIX:format(name)
    end
    f.name:SetText(name)
    if o.nameMouseoverColor and g.UnitIsUnit(display, "mouseover") then
        local color = o.nameMouseoverColor
        f.name:SetVertexColor(color.r, color.g, color.b)
    elseif g.CompactUnitFrame_IsTapDenied(f) or g.UnitIsDead(u) and not g.UnitIsPlayer(u) then
        f.name:SetVertexColor(.5, .5, .5)
    elseif f.colorNameWithClassColor then
        local _, class = g.UnitClass(u)
        local color = g.RAID_CLASS_COLORS[class]
        if color then f.name:SetVertexColor(color.r, color.g, color.b) else f.name:SetVertexColor(1, 1, 1) end
    elseif o.colorNameBySelection then
        if o.considerSelectionInCombatAsHostile and g.CompactUnitFrame_IsOnThreatListWithPlayer(display) and not g.UnitIsFriend("player", u) then
            f.name:SetVertexColor(1, 0, 0)
        else
            local extended = g.C_GameRules.GetActiveGameMode() == g.Enum.GameMode.Plunderstorm and g.UnitIsHumanPlayer(u)
                and not g.UnitInParty(u) and not g.UnitCanAttack("player", u) and not g.CompactUnitFrame_IsOnThreatListWithPlayer(display)
            f.name:SetVertexColor(g.UnitSelectionColor(u, extended or o.colorNameWithExtendedColors))
        end
    else f.name:SetVertexColor(1, 1, 1) end
    f.name:Show()
end
function c.UpdateSelectionHighlight(f)
    local o, unit = f.optionTable, f.displayedUnit
    -- The census edit-mode method returns a placeholder frame when idle.
    local manager = g.EditModeManagerFrame
    local show = o.displaySelectionHighlight and manager:IsEditModeActive() ~= true and not manager.editModeActive
        and (g.UnitIsUnit(unit, "target") or o.displaySelectionHighlightOnMouseover and g.UnitIsUnit(unit, "mouseover"))
    f.selectionHighlight:SetShown(not not show)
end
function c.UpdatePlayerLevelDiff(f)
    local view = f.PlayerLevelDiffFrame
    if not view then return end
    local show
    if era then
        show = g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.PlayerNameplateDifficultyIcon)
            and g.UnitIsPlayer(f.unit) and not g.UnitIsUnit(f.unit, "player") and not g.UnitInParty(f.unit)
    else show = view:ShouldDisplay(f.unit) end
    if not show then view:Hide(); return end
    local level = g.UnitEffectiveLevel(f.unit)
    local diff, text = level - g.UnitEffectiveLevel("player"), view.playerLevelDiffText
    local color
    if era then
        color = diff <= -2 and g.EASY_DIFFICULTY_COLOR or diff <= 1 and g.FAIR_DIFFICULTY_COLOR
            or diff <= 3 and g.DIFFICULT_DIFFICULTY_COLOR or g.IMPOSSIBLE_DIFFICULTY_COLOR
    else color = g.UnitCanAttack("player", f.unit) and view:GetDifficultyColor(diff) or g.UNIT_LEVEL_NON_ATTACKABLE end
    text:SetPoint("CENTER", view.playerLevelDiffIcon, "CENTER", era and (level == 1 or level == 10) and -1 or 0, 0)
    text:SetText(color:WrapTextInColorCode(level))
    if not era and view.highLevelTexture then
        view.highLevelTexture:SetShown(level <= 0)
        text:SetShown(level > 0)
    end
    view:Show()
end

local unitEvents = { "UNIT_MAXHEALTH", "UNIT_HEALTH", "UNIT_MAXPOWER", "UNIT_POWER_UPDATE", "UNIT_DISPLAYPOWER",
    "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE", "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_PET", "UNIT_AURA",
    "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_HEAL_PREDICTION", "PLAYER_FLAGS_CHANGED",
    "UNIT_LEVEL", "UNIT_OTHER_PARTY_CHANGED", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED",
    "UNIT_PHASE", "UNIT_CTR_OPTIONS", "UNIT_FLAGS", "PLAYER_GAINS_VEHICLE_DATA", "PLAYER_LOSES_VEHICLE_DATA",
    "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" }
function c.UpdateUnitEvents(f)
    local other
    if f.unit ~= f.displayedUnit then other = f.displayedUnit end
    for _, event in ipairs(unitEvents) do f:RegisterUnitEvent(event, f.unit, other) end
    if f:IsVisible() then
        f:RegisterUnitEvent("UNIT_IN_RANGE_UPDATE", f.unit, other)
        f:RegisterUnitEvent("UNIT_DISTANCE_CHECK_UPDATE", f.unit, other)
    else
        f:UnregisterEvent("UNIT_IN_RANGE_UPDATE")
        f:UnregisterEvent("UNIT_DISTANCE_CHECK_UPDATE")
    end
end
function c.RegisterEvents(f)
    f:SetScript("OnEvent", f.OnEvent or g.CompactUnitFrame_OnEvent)
    g.CompactUnitFrame_UpdateUnitEvents(f)
    g.CompactUnitFrame_CheckNeedsUpdate(f)
end
function c.UnregisterEvents(f)
    f:SetScript("OnEvent", nil)
    f:SetScript("OnUpdate", nil)
end

-- Blizzard_FrameXML/SecureTemplates.lua
install(g, "SecureUnitButton_OnLoad", "SecureUnitButton_OnLoad", function(f, unit, menu, clicks)
    if clicks then f:RegisterForClicks(unpack(clicks)) else f:RegisterForClicks("AnyUp") end
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "menu")
    f:SetAttribute("unit", unit)
    f:SetAttribute("menu-function", menu)
end)
function c.SetUnit(f, unit)
    local hide = not g.GameRulesUtil.ShouldShowNamePlateCastBar()
    if f.unit == unit and f.hideCastbar == hide then return end
    f.unit, f.displayedUnit, f.inVehicle, f.hideCastbar = unit, unit, false, hide
    f.readyCheckStatus, f.readyCheckDecay, f.isTanking, f.healthBar.healthBackground = nil, nil, nil, nil
    f.aurasDirty, f.healthDirty, f.healPredictionDirty, f.needsUpdate = nil, nil, nil, nil
    f:SetAttribute("unit", unit)
    if unit then g.CompactUnitFrame_RegisterEvents(f) else g.CompactUnitFrame_UnregisterEvents(f) end
    if f.CastBarsContainer then
        local bar = f.CastBarsContainer.castBar
        bar:SetAndUpdateShowCastbar(unit ~= nil and not hide)
        if unit and not hide then bar:SetUnit(unit, false, true) else bar:SetUnit(nil, nil, nil) end
    end
    g.CompactUnitFrame_UpdateAll(f)
    f:UpdatePrivateAuras()
    g.SecureUnitButton_OnLoad(f, unit, g.CompactUnitFrame_OpenMenu)
    if g.CompactUnitFrame_IsPvpFrame(f) then f:SetAttribute("*type2", "focus") end
end
function c.UnitExists(unit)
    if unit and unit:find("arena", 1, true) then
        local overrides = g.ArenaUtil.unitExistsOverides
        if overrides and overrides[unit] ~= nil then return overrides[unit] end
    end
    return g.UnitExists(unit)
end
function c.UpdateInVehicle(f)
    local vehicle = g.UnitHasVehicleUI(f.unit)
    if vehicle and g.UnitInRaid(f.unit) and not g.UnitTargetsVehicleInRaidUI(f.unit) then vehicle = false end
    local token
    if vehicle then
        local prefix, id, suffix = f.unit:match("([^%d]+)([%d]*)(.*)")
        token = prefix .. "pet" .. id .. suffix
        vehicle = g.CompactUnitFrame_UnitExists(token)
    end
    if (not not vehicle) ~= (not not f.hasValidVehicleDisplay) then
        f.hasValidVehicleDisplay = not not vehicle
        f.displayedUnit = vehicle and token or f.unit
        f:SetAttribute("unit", f.displayedUnit)
        g.CompactUnitFrame_UpdateUnitEvents(f)
    end
end
function c.UpdateVisible(f)
    if g.CompactUnitFrame_UnitExists(f.unit) or g.CompactUnitFrame_UnitExists(f.displayedUnit) or g.UnitIsGameObject(f.displayedUnit) then
        if not f.unitExists then f.newUnit = true end
        f.unitExists = true
        f:Show()
    else
        f.unitExists = false
        g.CompactUnitFrame_ClearWidgetSet(f)
        f:Hide()
    end
end
function c.UpdateMaxHealth(f)
    local maximum = g.UnitHealthMax(f.displayedUnit)
    if f.optionTable.smoothHealthUpdates then f.healthBar:SetMinMaxSmoothedValue(0, maximum)
    else f.healthBar:SetMinMaxValues(0, maximum) end
    g.CompactUnitFrame_SetHealPredictionDirty(f)
end
function c.UpdateHealth(f)
    local value = g.UnitHealth(f.displayedUnit)
    if not f.optionTable.smoothHealthUpdates then f.healthBar:SetValue(value)
    elseif f.newUnit then f.healthBar:ResetSmoothedValue(value); f.newUnit = false
    else f.healthBar:SetSmoothedValue(value) end
    g.CompactUnitFrame_UpdateName(f)
    g.CompactUnitFrame_UpdateHealthColor(f)
end
local function power(f)
    local info = g.GetUnitPowerBarInfo(f.displayedUnit)
    if info and info.showOnRaid and (g.UnitInParty(f.unit) or g.UnitInRaid(f.unit)) then return g.ALTERNATE_POWER_INDEX end
    return (g.UnitPowerType(f.displayedUnit))
end
function c.UpdateMaxPower(f)
    if f.powerBar then f.powerBar:SetMinMaxValues(0, g.UnitPowerMax(f.displayedUnit, power(f))) end
end
function c.UpdatePower(f)
    if f.powerBar then f.powerBar:SetValue(g.UnitPower(f.displayedUnit, power(f))) end
end
function c.UpdateTempMaxHPLoss(f, value)
    local bar = f.TempMaxHealthLoss or f.HealthBarsContainer and f.HealthBarsContainer.TempMaxHealthLoss
    if bar and bar.initialized then bar:OnMaxHealthModifiersChanged(value) end
end
local function update(f, ...)
    for i = 1, select("#", ...) do g["CompactUnitFrame_Update" .. select(i, ...)](f) end
end
function c.UpdateAll(f, ...)
    if era then
        if f.optionTable and f.optionTable.updateAllSetupFunc then f.optionTable.updateAllSetupFunc(f, ...) end
    elseif f.updateAllSetupFunc then f.updateAllSetupFunc(f, f.updateAllSetupFuncArg) end
    update(f, "InVehicle", "Visible")
    f.isLootObject = g.WorldLootObjectExists(f.displayedUnit)
    if f.isLootObject then update(f, "LootFrame")
    elseif g.CompactUnitFrame_UnitExists(f.displayedUnit) then
        update(f, "MaxHealth")
        g.CompactUnitFrame_UpdateTempMaxHPLoss(f, g.GetUnitTotalModifiedMaxHealthPercent(f.displayedUnit))
        update(f, "Health", "MaxPower", "Power", "PowerColor", "SelectionHighlight", "AggroHighlight", "AggroFlash",
            "HealthBorder", "InRange", "Distance", "StatusText", "HealPrediction", "RoleIcon", "ReadyCheck", "CenterStatusIcon",
            "PlayerLevelDiff", "WidgetSet", "Level")
    elseif g.UnitIsGameObject(f.displayedUnit) then
        update(f, "Name", "InRange", "Distance", "StatusText", "CenterStatusIcon", "WidgetSet", "AggroHighlight")
    end
end

function c.OnEvent(f, event, ...)
    local unit, value = ...
    if f.isLootObject or event == f.updateAllEvent and (not f.updateAllFilter or f.updateAllFilter(f, event, ...))
        or event == "PLAYER_ENTERING_WORLD" then update(f, "All")
    elseif event == "VARIABLES_LOADED" or event == "CVAR_UPDATE" and unit == "nameplateShowCastBars" then
        g.CompactUnitFrame_SetUnit(f, f.unit)
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_SOFT_ENEMY_CHANGED" or event == "PLAYER_SOFT_FRIEND_CHANGED" then
        update(f, "SelectionHighlight", "Name", "HealthBorder", "WidgetSet")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then update(f, "SelectionHighlight", "Name")
    elseif event == "PLAYER_LEVEL_UP" then g.CompactUnitFrame_UpdateLevel(f, unit)
    elseif event == "PLAYER_ROLES_ASSIGNED" then update(f, "RoleIcon")
    elseif event == "PLAYER_LEVEL_CHANGED" then update(f, "PlayerLevelDiff")
    elseif event == "READY_CHECK" then update(f, "ReadyCheck")
    elseif event == "READY_CHECK_FINISHED" then g.CompactUnitFrame_FinishReadyCheck(f)
    elseif event == "PARTY_MEMBER_DISABLE" or event == "PARTY_MEMBER_ENABLE" then update(f, "MaxPower", "Power", "PowerColor")
    elseif event == "GROUP_JOINED" or event == "GROUP_LEFT" then update(f, "AggroHighlight", "HealthBorder", "HealthColor")
    elseif event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" or event == "PLAYER_GAINS_VEHICLE_DATA" or event == "PLAYER_LOSES_VEHICLE_DATA" then
        if unit == f.unit or unit == f.displayedUnit or unit == "player" then update(f, "All") end
    elseif unit == f.unit or unit == f.displayedUnit then
        if event == "UNIT_MAXHEALTH" or event == "UNIT_HEALTH" then
            if event == "UNIT_MAXHEALTH" then update(f, "MaxHealth") end
            g.CompactUnitFrame_SetHealthDirty(f)
            if event == "UNIT_HEALTH" then update(f, "StatusText") end
            g.CompactUnitFrame_SetHealPredictionDirty(f)
        elseif event == "UNIT_MAXPOWER" then update(f, "MaxPower", "Power")
        elseif event == "UNIT_POWER_UPDATE" then update(f, "Power")
        elseif event == "UNIT_DISPLAYPOWER" or event == "UNIT_POWER_BAR_SHOW" or event == "UNIT_POWER_BAR_HIDE" then
            update(f, "MaxPower", "Power", "PowerColor")
        elseif event == "UNIT_NAME_UPDATE" then g.CompactUnitFrame_SetHealthDirty(f); update(f, "HealthColor")
        elseif event == "UNIT_LEVEL" then
            update(f, "Level")
            if not era then update(f, "PlayerLevelDiff") end
        elseif event == "UNIT_THREAT_SITUATION_UPDATE" then update(f, "AggroHighlight", "AggroFlash", "HealthBorder", "HealthColor")
        elseif event == "UNIT_THREAT_LIST_UPDATE" then
            if f.optionTable.considerSelectionInCombatAsHostile then update(f, "HealthColor", "Name") end
            update(f, "AggroHighlight", "AggroFlash", "HealthBorder")
        elseif event == "UNIT_CONNECTION" then update(f, "HealthColor", "PowerColor", "StatusText")
        elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
            g.CompactUnitFrame_SetHealPredictionDirty(f)
        elseif event == "UNIT_PET" then update(f, "All")
        elseif event == "READY_CHECK_CONFIRM" then update(f, "ReadyCheck")
        elseif event == "PLAYER_FLAGS_CHANGED" then update(f, "StatusText")
        elseif event == "UNIT_IN_RANGE_UPDATE" then update(f, "InRange")
        elseif event == "UNIT_DISTANCE_CHECK_UPDATE" then update(f, "Distance")
        elseif event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" then g.CompactUnitFrame_UpdateTempMaxHPLoss(f, value)
        elseif event == "INCOMING_RESURRECT_CHANGED" or event == "UNIT_OTHER_PARTY_CHANGED" or event == "UNIT_PHASE"
            or event == "UNIT_FLAGS" or event == "UNIT_CTR_OPTIONS" or event == "INCOMING_SUMMON_CHANGED" then
            update(f, "CenterStatusIcon")
        end
    end
end
for key, fn in pairs(c) do
    local name = "CompactUnitFrame_" .. key
    install(g, name, name, fn, key == "UpdateSelectionHighlight")
end

-- Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameReservationManager.lua.
-- Keep a frame reserved across roster changes while the same GUID is present.
do
    local api={}
    function api.CompactRaidFrameReservation_NewManager(release)
        return {unusedFrames={},reservations={},releaseFunc=release}
    end
    function api.CompactRaidFrameReservation_GetReservation(manager,key)
        assert(key)
        return manager.reservations[key]
    end
    function api.CompactRaidFrameReservation_RegisterReservation(manager,frame,key)
        assert(key)
        assert(not manager.reservations[key] or manager.reservations[key]==frame)
        manager.reservations[key]=frame
    end
    function api.CompactRaidFrameReservation_GetFrame(manager,key)
        local frame=CompactRaidFrameReservation_GetReservation(manager,key)
        if not frame and #manager.unusedFrames>0 then
            frame=table.remove(manager.unusedFrames)
            CompactRaidFrameReservation_RegisterReservation(manager,frame,key)
        end
        return frame
    end
    function api.CompactRaidFrameReservation_ReleaseUnusedReservations(manager)
        for key,frame in pairs(manager.reservations) do
            if frame and not frame.inUse then
                if manager.releaseFunc then manager.releaseFunc(frame) end
                manager.reservations[key]=false
                table.insert(manager.unusedFrames,frame)
            end
        end
    end

    -- Blizzard_UnitFrame/Shared/CompactUnitFrame.lua and GroupFrameVisibility.lua.
    function api.CompactUnitFrame_SetUpdateAllEvent(f,event,filter)
        if f.updateAllEvent then f:UnregisterEvent(f.updateAllEvent) end
        f.updateAllEvent,f.updateAllFilter=event,filter
        f:RegisterEvent(event)
    end
    function api.CompactUnitFrame_SetUpdateAllOnUpdate(f,enabled)
        if enabled and not f.onUpdateFrame then
            f.onUpdateFrame=CreateFrame("Frame")
            f.onUpdateFrame.func=function() if f.displayedUnit then CompactUnitFrame_UpdateAll(f) end end
        end
        if f.onUpdateFrame then f.onUpdateFrame:SetScript("OnUpdate",enabled and f.onUpdateFrame.func or nil) end
    end
    function api.ShouldShowArenaParty() return IsActiveBattlefieldArena() and not C_PvP.IsInBrawl() end
    function api.ShouldShowRaidFrames()
        return not ShouldShowArenaParty() and IsInRaid() or EditModeManagerFrame:AreRaidFramesForcedShown()
    end

    -- Shared/CompactPartyFrame.lua and CompactRaidGroup.lua.
    function api.CompactPartyFrame_Generate()
        if CompactPartyFrame then return CompactPartyFrame,false end
        local frame=CreateFrame("Frame","CompactPartyFrame",PartyFrame,"CompactPartyFrameTemplate")
        frame.flowSortFunc=CRFSort_Group
        CompactRaidGroup_UpdateBorder(frame)
        PartyFrame:UpdatePaddingAndLayout()
        frame:RegisterEvent("GROUP_ROSTER_UPDATE")
        return frame,true
    end
    local function member(f,i) return g[f:GetName().."Member"..i] end
    function api.CompactRaidGroup_OnLoad(f)
        f.title:Disable()
        for _,button in ipairs(f.memberUnitFrames) do button.groupType=f.groupType end
        f:RegisterEvent("GROUP_ROSTER_UPDATE")
        f.applyFunc=CompactRaidGroup_ApplyFunctionToAllFrames
        f.updateLayoutFunc=CompactRaidGroup_UpdateLayout
    end
    function api.CompactRaidGroup_OnEvent(f,event)
        if event=="GROUP_ROSTER_UPDATE" then CompactRaidGroup_UpdateUnits(f) end
    end
    function api.CompactRaidGroup_ApplyFunctionToAllFrames(f,kind,fn,...)
        if kind=="normal" or kind=="all" then
            for i=1,MEMBERS_PER_RAID_GROUP do fn(member(f,i),...) end
        elseif kind=="group" then fn(f,...) end
    end
    function api.CompactRaidGroup_GenerateForGroup(index)
        local name="CompactRaidGroup"..index
        if g[name] then return g[name],false end
        local f=CreateFrame("Frame",name,CompactRaidFrameContainer,"CompactRaidGroupTemplate")
        CompactRaidGroup_InitializeForGroup(f,index)
        CompactRaidGroup_UpdateBorder(f)
        return f,true
    end
    function api.CompactRaidGroup_InitializeForGroup(f,index)
        f:SetID(index)
        for i=1,MEMBERS_PER_RAID_GROUP do
            local child=member(f,i)
            CompactUnitFrame_SetUpFrame(child,DefaultCompactUnitFrameSetup)
            CompactUnitFrame_SetUpdateAllEvent(child,"GROUP_ROSTER_UPDATE")
        end
        CompactRaidGroup_UpdateUnits(f)
        f.title:SetFormattedText(GROUP_NUMBER,index)
    end
    function api.CompactRaidGroup_UpdateUnits(f)
        if f.groupType~=CompactRaidGroupTypeEnum.Party and ShouldShowRaidFrames() then
            local index=1
            for i=1,GetNumGroupMembers() do
                local subgroup=select(3,GetRaidRosterInfo(i))
                if subgroup==f:GetID() and index<=MEMBERS_PER_RAID_GROUP then
                    local token=IsInRaid() and "raid"..i or (i==1 and "player" or "party"..(i-1))
                    CompactUnitFrame_SetUnit(member(f,index),token)
                    index=index+1
                end
            end
            local forced=EditModeManagerFrame:AreRaidFramesForcedShown()
            for i=index,MEMBERS_PER_RAID_GROUP do CompactUnitFrame_SetUnit(member(f,i),forced and "player" or nil) end
        end
        f:updateLayoutFunc()
    end
    function api.CompactRaidGroup_UpdateLayout(f)
        local horizontal=EditModeManagerFrame:ShouldRaidFrameUseHorizontalRaidGroups(f.groupType)
        local first=member(f,1)
        local last=first
        local width,height=first:GetWidth(),f.title:GetHeight()+first:GetHeight()
        local point=horizontal and "TOPLEFT" or "TOP"
        f.title:ClearAllPoints()
        f.title:SetPoint(point)
        first:ClearAllPoints()
        first:SetPoint(point,f,point,0,-f.title:GetHeight())
        for i=2,MEMBERS_PER_RAID_GROUP do
            local child=member(f,i)
            child:ClearAllPoints()
            if horizontal then child:SetPoint("LEFT",member(f,i-1),"RIGHT",0,0)
            else child:SetPoint("TOP",member(f,i-1),"BOTTOM",0,f.groupType==CompactRaidGroupTypeEnum.Arena and -27 or 0) end
            if child:IsShown() or i<=f.minUnitFrames then
                if horizontal then width=width+child:GetWidth() else height=height+child:GetHeight() end
                last=child
            end
        end
        if f.borderFrame:IsShown() then
            width=width+(horizontal and 4 or 8)
            if not horizontal then height=height+2 end
            f.borderFrame:ClearAllPoints()
            f.borderFrame:SetPoint("TOPLEFT",first,"TOPLEFT",-2,2)
            f.borderFrame:SetPoint("BOTTOMRIGHT",last,"BOTTOMRIGHT",2,-3)
        end
        f:SetSize(width,height)
    end
    function api.CompactRaidGroup_UpdateBorder(f)
        f.borderFrame:SetShown(EditModeManagerFrame:ShouldRaidFrameDisplayBorder(f.groupType))
        f:updateLayoutFunc()
    end

    -- Blizzard_CompactRaidFrameContainer.lua roster helpers.
    function api.RaidUtil_GetUsedGroups(groups)
        for i=1,MAX_RAID_GROUPS do groups[i]=false end
        if ShouldShowRaidFrames() then
            for i=1,GetNumGroupMembers() do groups[select(3,GetRaidRosterInfo(i))]=true end
            for i=1,EditModeManagerFrame:GetNumRaidGroupsForcedShown() do groups[i]=true end
        end
        return groups
    end
    function api.CRFSort_Group(a,b)
        if not IsInRaid() then return a=="player" or b~="player" and a<b end
        local i,j=tonumber(a:sub(5)),tonumber(b:sub(5))
        if not i or not j then return i end
        local x,y=select(3,GetRaidRosterInfo(i)),select(3,GetRaidRosterInfo(j))
        if x and y and x~=y then return x<y end
        return i<j
    end
    function api.CRFSort_Alphabetical(a,b)
        local x,y=UnitName(a),UnitName(b)
        if x and y then return x<y end
        if x or y then return x end
        return a<b
    end
    local priorities={MAINTANK=1,MAINASSIST=2,TANK=3,HEALER=4,DAMAGER=5,NONE=6}
    local function priority(unit)
        local id=UnitInRaid(unit)
        local role=id and select(10,GetRaidRosterInfo(id))
        return priorities[role or UnitGroupRolesAssigned(unit)]
    end
    function api.CRFSort_Role(a,b)
        local x,y=priority(a),priority(b)
        if x~=y then return x<y end
        return CRFSort_Alphabetical(a,b)
    end
    for key,fn in pairs(api) do install(g,key,key,fn) end
end

-- Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameContainer.lua.
if rawget(g,"CompactRaidFrameContainerMixin") then
    local container={}
    local kinds={raid="normal",raidFake="normal",flagged="normal",pet="mini",target="mini"}
    local function release(frame) CompactUnitFrame_SetUnit(frame,nil) end
    local function unused(frame) frame.inUse=false end
    local function apply(frame,_,fn,...) fn(frame,...) end
    local function arenaEnabled() return C_GameRules.GetActiveGameMode()~=Enum.GameMode.Plunderstorm end
    function container:OnLoad()
        FlowContainer_Initialize(self)
        self:SetClampRectInsets(0,200-self:GetWidth(),10,0)
        self.units={}
        for i=1,MAX_RAID_MEMBERS do self.units[i]="raid"..i end
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        self:RegisterEvent("UNIT_PET")
        if not era then self:RegisterEvent("LFG_UPDATE") end
        EventRegistry:RegisterCallback("EditMode.Exit",function()
            self:ApplyMultipleToFrames("mini",DefaultCompactMiniFrameSetup,"normal",CompactUnitFrame_UpdateAll,
                "group",CompactRaidGroup_UpdateBorder)
        end)
        self.frameReservations={}
        for kind in pairs(kinds) do self.frameReservations[kind]=CompactRaidFrameReservation_NewManager(release) end
        self.frameUpdateList={normal={},mini={},group={}}
        self.unitFrameUnusedFunc=unused
        self.displayPets,self.displayFlaggedMembers=true,true
        self:AddGroup("PARTY")
        self:AddGroup("ARENA")
    end
    function container:OnEvent(event,unit)
        if event=="GROUP_ROSTER_UPDATE" or event=="PLAYER_ENTERING_WORLD" or not era and event=="LFG_UPDATE" then
            self:TryUpdate()
        elseif event=="UNIT_PET" and self.displayPets and
            (unit=="player" or unit:sub(1,4)=="raid" or unit:sub(1,5)=="party") then
            self:TryUpdate()
        end
    end
    function container:OnSizeChanged() self:UpdateBorder() end
    function container:OnShow()
        if RaidTargetingFreeSelection then RaidTargetingFreeSelection:UpdateVisibility() end
    end
    container.OnHide=container.OnShow
    function container:GetGroupMode() return self.groupMode end
    local function setter(key,onlyChanged)
        return function(self,value)
            if onlyChanged and self[key]==value then return end
            self[key]=value
            self:TryUpdate()
        end
    end
    container.SetGroupMode=setter("groupMode")
    container.SetFlowFilterFunction=setter("flowFilterFunc")
    container.SetGroupFilterFunction=setter("groupFilterFunc")
    container.SetFlowSortFunction=setter("flowSortFunc")
    container.SetDisplayPets=setter("displayPets",true)
    container.SetPvpDisplayPets=setter("pvpDisplayPets",true)
    container.SetDisplayMainTankAndAssist=setter("displayFlaggedMembers",true)
    function container:ShouldDisplayMainTankAndAssist()
        return self.displayFlaggedMembers and not C_LFGInfo.IsInMatchmadeRaidWithoutRoleRequirements()
    end
    function container:SetBorderShown(show)
        self.showBorder=show
        self:UpdateBorder()
    end
    function container:ApplyToFrames(kind,fn,...)
        for key,list in pairs(self.frameUpdateList) do
            if kind=="all" or key==kind then
                for i=1,#list do list[i]:applyFunc(kind,fn,...) end
            end
        end
    end
    function container:ApplyMultipleToFrames(...)
        for i=1,select("#",...),2 do
            local kind,fn=select(i,...)
            self:ApplyToFrames(kind,fn)
        end
    end
    function container:GetBounds()
        local minX,maxX,minY,maxY=100000,0,100000,0
        for _,list in pairs(self.frameUpdateList) do
            for _,f in ipairs(list) do
                if f:GetParent()==self and f:IsVisible() then
                    local x,y,w,h=f:GetRect()
                    minX,maxX=math.min(minX,x),math.max(maxX,x+w)
                    minY,maxY=math.min(minY,y-h),math.max(maxY,y)
                end
            end
        end
        return minX,maxX,minY,maxY
    end
    function container:RefreshSize()
        local left,right,top,bottom=self:GetBounds()
        self:SetSize(right-left,bottom-top)
    end
    function container:TryUpdate()
        CompactPartyFrame:RefreshMembers()
        if CompactArenaFrame and arenaEnabled() then CompactArenaFrame:RefreshMembers() end
        if self:ReadyToUpdate() then self:LayoutFrames() end
    end
    function container:ReadyToUpdate()
        local mode=self:GetGroupMode()
        if not mode or mode=="flush" and not (self.flowFilterFunc and self.flowSortFunc) then return false end
        if mode=="discrete" and not self.groupFilterFunc then return false end
        return true
    end
    function container:LayoutFrames()
        for _,item in ipairs(self.flowFrames) do
            if type(item)=="table" and item.unusedFunc then item:unusedFunc() end
        end
        FlowContainer_RemoveAllObjects(self)
        FlowContainer_PauseUpdates(self)
        if era and self.displayFlaggedMembers or not era and self:ShouldDisplayMainTankAndAssist() then
            self:AddFlaggedUnits()
            FlowContainer_AddLineBreak(self)
        end
        if self:GetGroupMode()=="discrete" then self:AddGroups() else self:AddPlayers() end
        if self.displayPets then self:AddPets() end
        self:SetSize(3000,3000)
        FlowContainer_ResumeUpdates(self)
        self:Layout()
        self:UpdateBorder()
        self:ReleaseAllReservedFrames()
        -- Forever waits for discrete groups to receive their own roster events.
        if not era and not self.pendingSizeRefresh then
            self.pendingSizeRefresh=true
            RunNextFrame(function() self:RefreshSize() self.pendingSizeRefresh=nil end)
        end
    end
    function container:UpdateBorder()
        local x,y=FlowContainer_GetUsedBounds(self)
        if self.showBorder and self:GetGroupMode()~="discrete" and x>0 and y>0 then
            self.borderFrame:SetSize(x+11,y+13)
            self.borderFrame:Show()
        else self.borderFrame:Hide() end
    end
    local used={}
    function container:AddGroups()
        RaidUtil_GetUsedGroups(used)
        for i,visible in ipairs(used) do
            if visible and self.groupFilterFunc(i) then self:AddGroup(i) end
        end
        FlowContainer_DoLayout(self)
    end
    function container:AddGroup(id)
        local frame,created
        if type(id)=="number" then frame,created=CompactRaidGroup_GenerateForGroup(id)
        elseif id=="PARTY" then frame,created=CompactPartyFrame_Generate()
        elseif id=="ARENA" then
            if not CompactArenaFrame_Generate or not arenaEnabled() then return end
            frame,created=CompactArenaFrame_Generate()
        else GMError("Unknown id") return end
        frame.unusedFunc=frame.Hide
        if created then
            if type(id)~="number" then table.insert(self.frameUpdateList.mini,frame) end
            table.insert(self.frameUpdateList.normal,frame)
            table.insert(self.frameUpdateList.group,frame)
        end
        if id=="PARTY" then CompactPartyFrame:UpdateVisibility()
        elseif id=="ARENA" then
            if CompactArenaFrame and arenaEnabled() then CompactArenaFrame:UpdateVisibility() end
        else
            if created then frame:SetParent(self) end
            frame:Show()
            FlowContainer_AddObject(self,frame)
        end
    end
    function container:AddPlayers()
        assert(self.flowSortFunc)
        assert(self.flowFilterFunc)
        table.sort(self.units,self.flowSortFunc)
        local forced=EditModeManagerFrame:GetNumRaidMembersForcedShown()
        for i,unit in ipairs(self.units) do
            if self.flowFilterFunc(unit) then self:AddUnitFrame(unit,"raid")
            elseif i<=forced then
                local token="party"..(i-1)
                self:AddUnitFrame(unit,"raidFake",UnitExists(token) and token or "player")
            end
        end
    end
    function container:AddPets()
        local raid=IsInRaid()
        if not raid and UnitExists("pet") then self:AddUnitFrame("pet","pet") end
        for i=1,raid and MAX_RAID_MEMBERS or GetNumSubgroupMembers() do
            local token=(raid and "raidpet" or "partypet")..i
            if UnitExists(token) then self:AddUnitFrame(token,"pet") end
        end
    end
    function container:AddFlaggedUnits()
        if not IsInRaid() then return end
        for _,role in ipairs({"MAINTANK","MAINASSIST"}) do
            for i=1,MAX_RAID_MEMBERS do
                if select(10,GetRaidRosterInfo(i))==role then
                    local unit="raid"..i
                    FlowContainer_BeginAtomicAdd(self)
                    self:AddUnitFrame(unit,"flagged")
                    CompactUnitFrame_SetUpdateAllOnUpdate(self:AddUnitFrame(unit.."target","target"),true)
                    local target=self:AddUnitFrame(unit.."targettarget","target")
                    CompactUnitFrame_SetUpdateAllOnUpdate(target,true)
                    if not era then SmartNavigation_MarkFrameIgnored(target) end
                    FlowContainer_EndAtomicAdd(self)
                end
            end
        end
    end
    function container:AddUnitFrame(unit,kind,override)
        local f=self:GetUnitFrame(unit,kind)
        CompactUnitFrame_SetUnit(f,override or unit)
        FlowContainer_AddObject(self,f)
        return f
    end
    local created=0
    function container:GetUnitFrame(unit,kind)
        local list=assert(kinds[kind])
        local key=unit
        if kind=="raid" or kind=="flagged" then key=UnitGUID(unit) end
        local manager=self.frameReservations[kind]
        local f=CompactRaidFrameReservation_GetFrame(manager,key)
        if not f then
            created=created+1
            f=CreateFrame("Button","CompactRaidFrame"..created,self,"CompactRaidGroupUnitFrameTemplate")
            f.applyFunc=apply
            CompactUnitFrame_SetUpdateAllEvent(f,"GROUP_ROSTER_UPDATE")
            f.unusedFunc=self.unitFrameUnusedFunc
            f.groupType=CompactRaidGroupTypeEnum.Raid
            table.insert(self.frameUpdateList[list],f)
            CompactRaidFrameReservation_RegisterReservation(manager,f,key)
        end
        CompactUnitFrame_SetUpFrame(f,list=="mini" and DefaultCompactMiniFrameSetup or DefaultCompactUnitFrameSetup)
        f.inUse,f.frameType=true,kind
        return f
    end
    function container:ReleaseAllReservedFrames()
        for _,manager in pairs(self.frameReservations) do CompactRaidFrameReservation_ReleaseUnusedReservations(manager) end
    end
    for key,fn in pairs(container) do install(CompactRaidFrameContainerMixin,key,"CompactRaidFrameContainerMixin."..key,fn) end
end

-- Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameContainer.xml and
-- Blizzard_UnitFrame/Shared/CompactRaidGroup.xml.
function st.setupCompactRaidGroup(frame)
    frame:SetScript("OnEvent",CompactRaidGroup_OnEvent)
    CompactRaidGroup_OnLoad(frame)
end
function st.setupCompactRaidFrameContainer(f)
    Mixin(f,ResizeLayoutMixin,CompactRaidFrameContainerMixin)
    f:SetParent(UIParent)
    f:SetFrameStrata("HIGH")
    f.systemIndex=Enum.EditModeUnitFrameSystemIndices.Raid
    f.systemNameString=HUD_EDIT_MODE_RAID_FRAMES_LABEL
    f.defaultHideSelection,f.breakSnappedFramesOnSave,f.alwaysUseTopLeftAnchor=true,true,true
    f.borderFrame=CompactRaidFrameContainerBorderFrame
    f.borderFrame:SetParent(f)
    f.borderFrame:SetPoint("TOPLEFT",f,"TOPLEFT",-3,5)
    f:SetScript("OnEvent",f.OnEvent)
    f:SetScript("OnSizeChanged",f.OnSizeChanged)
    f:SetScript("OnShow",f.OnShow)
    if not era then f:SetScript("OnHide",f.OnHide) end
    f:OnLoad()
end

if era or not g.CompactUnitFrameUtil then return end
local util = g.CompactUnitFrameUtil
local defaults = { alpha = 1, frameWidth = 72, frameHeight = 36, auraSize = 11, debuffAuraScale = 1, buffAuraScale = 1,
    displayPowerBar = true, displayOnlyHealerPowerBars = false, maxBuffs = 6, maxDebuffs = 5, maxDispelDebuffs = 3,
    centerStatusIconSize = 22, optionTable = g.CopyTable(g.DefaultCompactUnitFrameOptions) }
install(util, "GenerateNewConfig", "CompactUnitFrameUtil.GenerateNewConfig", function(options)
    return setmetatable(options, { __index = defaults })
end)

local function absorb(texture, atlas, clamp)
    if not texture then return end
    texture:ClearAllPoints()
    local mode = clamp and g.TextureKitConstants.AddressModeClamp or g.TextureKitConstants.AddressModeWrap
    g.SetTextureWithAddressModeOptions(texture, atlas, g.TextureKitConstants.IgnoreAtlasSize, mode, mode)
end
local function layoutBars(f, o, manager)
    local power, health = f.powerBar, f.healthBar
    local show = power and o.displayPowerBar and (not o.displayOnlyHealerPowerBars or g.UnitGroupRolesAssigned(f.unit) == "HEALER")
    f.powerBarUsedHeight = show and 8 or 0
    if power then
        power:SetShown(show)
        if show then
            local texture = power:GetStatusBarTexture()
            if texture then texture:SetDrawLayer("BORDER") end
            local border = manager:ShouldRaidFrameDisplayBorder(o.groupType) == true
            power:SetPoint("TOPLEFT", health, "BOTTOMLEFT", 0, border and -2 or 0)
            power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
        end
    end
    local bottom = f.powerBarUsedHeight + 1
    health:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, bottom)
    f.TempMaxHealthLoss:SetShouldAdjustHealthBarAnchor(-1, bottom)
    f.TempMaxHealthLoss:InitializeMaxHealthLossBar(f, health)
    f.myHealPrediction:ClearAllPoints()
    f.myHealPrediction:SetColorTexture(g.CUF_MY_HEAL_PREDICTION_COLOR:GetRGBA())
    f.otherHealPrediction:ClearAllPoints()
    f.otherHealPrediction:SetColorTexture(g.CUF_OTHER_HEAL_PREDICTION_COLOR:GetRGBA())
    f.myHealAbsorbLeftShadow:ClearAllPoints()
    absorb(f.myHealAbsorb, "raidframe-absorb-fill")
    absorb(f.myHealAbsorbOverlay, "RaidFrame-Absorb-Overlay")
    absorb(f.totalAbsorb, "raidframe-shield-fill")
    absorb(f.totalAbsorbOverlay, "RaidFrame-Shield-Overlay")
    absorb(f.overAbsorbGlow, "RaidFrame-Shield-Overshield", true)
    absorb(f.overHealAbsorbGlow, "RaidFrame-Absorb-Overabsorb", true)
    absorb(f.TempMaxHealthLoss:GetStatusBarTexture(), "raidframe-MaximumHealthReduction-Overlay")
    f.totalAbsorb.overlay = f.totalAbsorbOverlay
    f.totalAbsorbOverlay:SetAllPoints(f.totalAbsorb)
    if f.myHealAbsorbOverlay then f.myHealAbsorbOverlay:SetAllPoints(f.myHealAbsorb) end
    local function glow(texture, side, relative, offset)
        texture:SetBlendMode("ADD")
        texture:SetPoint("BOTTOM" .. side, health, "BOTTOM" .. relative, offset, 0)
        texture:SetPoint("TOP" .. side, health, "TOP" .. relative, offset, 0)
        texture:SetWidth(16)
    end
    glow(f.overAbsorbGlow, "LEFT", "RIGHT", -7)
    glow(f.overHealAbsorbGlow, "RIGHT", "LEFT", 7)
end
-- The census edit-mode manager reports zero dimensions and has no power texture.
local function applyConfig(f, options)
    local o, manager = options or defaults, g.EditModeManagerFrame
    local width = math.max(o.frameWidth, tonumber(manager:GetRaidFrameWidth(o.groupType, o.frameWidth)) or 0)
    local height = math.max(o.frameHeight, tonumber(manager:GetRaidFrameHeight(o.groupType, o.frameHeight)) or 0)
    local scale = math.min(width / 72, height / 36)
    f:SetAlpha(o.alpha)
    f:SetSize(width, height)
    layoutBars(f, o, manager)
    local layout = tonumber(manager:GetRaidFrameAuraOrganizationType(o.groupType))
    if not layout or layout <= 0 then layout = g.Enum.RaidAuraOrganizationType.Legacy end
    g.CompactUnitFrameLayoutTemplates_LayoutFrameElement(f, f.roleIcon, layout, "Role")
    g.CompactUnitFrameLayoutTemplates_LayoutFrameElement(f, f.name, layout, "Name")
    local status = f.statusText
    status.cachedBaseFontSize = status.cachedBaseFontSize or select(2, status:GetFont())
    status:SetFontHeight(status.cachedBaseFontSize * scale)
    status:SetHeight(status.cachedBaseFontSize * scale)
    status:ClearAllPoints()
    status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 3, height / 3 - 2)
    status:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, height / 3 - 2)
    f.readyCheckIcon:SetSize(20 * scale, 20 * scale)
    f.readyCheckIcon:ClearAllPoints()
    f.readyCheckIcon:SetPoint("BOTTOM", f, "BOTTOM", 0, height / 3 - 4)
    g.CompactUnitFrame_SetMaxBuffs(f, o.maxBuffs)
    g.CompactUnitFrame_SetMaxDebuffs(f, o.maxDebuffs)
    g.CompactUnitFrame_SetMaxDispelDebuffs(f, o.maxDispelDebuffs)
    local function icon(default)
        local value = tonumber(manager:GetRaidFrameIconScale(o.groupType, default))
        return math.max(.5, math.min(2, value and value > 0 and value or default))
    end
    local function setting(key, value)
        f[key:sub(1, 1):lower() .. key:sub(2)] = value
        f["Set" .. key](f, value)
    end
    local debuff, buff, center = icon(o.debuffAuraScale), icon(o.buffAuraScale), o.centerStatusIconSize * scale
    setting("DebuffBorderScale", debuff)
    setting("DebuffAuraSize", o.auraSize * debuff)
    setting("BuffBorderScale", buff)
    setting("BuffAuraSize", o.auraSize * buff)
    setting("BigDefensiveAuraSize", center)
    setting("AuraOrganizationType", layout)
    f:SetPowerBarUsedHeight(f.powerBarUsedHeight)
    f:UpdatePrivateAuras(true)
    f.centerStatusIcon:SetSize(center, center)
    f.updateAllSetupFuncArg, f.updateAllSetupFunc = o, util.ApplyConfig
    g.CompactUnitFrame_SetOptionTable(f, o.optionTable)
end
install(util, "ApplyConfig", "CompactUnitFrameUtil.ApplyConfig", applyConfig, true)
