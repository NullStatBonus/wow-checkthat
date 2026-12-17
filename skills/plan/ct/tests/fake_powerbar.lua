-- Blizzard_UnitFrame Classic and Mainline UnitPowerBarAlt, plus shared frame queries.
local st, installed, era = ...
local g, defs = _G, {}
function defs.ShouldShowTargetFrame(f)
    if g.C_GameRules.IsGameRuleActive(g.Enum.GameRule.TargetFrameDisabled) then return false end
    return g.UnitExists(f.unit) or g.UnitIsVisible(f.unit)
end
function defs.GetPowerBarColor(k) return g.PowerBarColor[k] end
local pairsByClass = g.ALT_POWER_BAR_PAIR_DISPLAY_INFO
if pairsByClass then
    for class, id in pairs({DRUID=8, PRIEST=13, SHAMAN=11, TRAVELER=0}) do
        local row = pairsByClass[class] or {}
        pairsByClass[class] = row
        row[id] = row[id] or {powerType=id == 0 and 3 or 0, powerName=id == 0 and "ENERGY" or "MANA"}
    end
end
function defs.GetUnitSecondaryPowerInfo(unit)
    local _, class = g.UnitClass(unit)
    local row = pairsByClass[class]
    local p = row and row[g.UnitPowerType(unit)]
    if p then return p.powerType, p.powerName end
end

local function smooth(value, display, range, dt, low, high)
    if display == value or range == 0 then return value end
    low = math.max(low or .3, 1/range)
    local delta = display - value
    local ratio = delta / range
    local step = range * ((low/math.abs(ratio) + (high or .7) - low) * ratio) * dt
    if math.abs(step) > math.abs(delta) or math.abs(ratio) < .01 then return value end
    return display - step
end
defs.GetSmoothProgressChange = smooth
local function script(f, name, fn)
    if f.GetScript and not f:GetScript(name) then f:SetScript(name, fn) end
end
function defs.UnitPowerBarAlt_Initialize(f, unit, scale, event)
    f.unit, f.counterBar.unit, f.scale, f.pillFrames = unit, unit, scale, {}
    if event then g.UnitPowerBarAlt_SetUpdateAllEvent(f, event) end
    f:RegisterEvent("UNIT_POWER_BAR_SHOW")
    f:RegisterEvent("UNIT_POWER_BAR_HIDE")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
end

function st.frames.bindPowerBar(f, name)
    if name == "UnitPowerBarAltPillTemplate" then
        if f.flashAway then script(f.flashAway,"OnFinished",g.UnitPowerBarAlt_Pill_OnFlashAwayFinished) end
        return
    end
    -- Template children exist in the snapshot, but XML script bindings do not.
    for _, key in ipairs({"OnEvent","OnUpdate","OnEnter","OnLeave"}) do
        script(f, key, g["UnitPowerBarAlt_"..key])
    end
    if f.flashAnim then
        script(f.flashAnim,"OnPlay",g.UnitPowerBarAlt_OnFlashPlay)
        script(f.flashAnim,"OnFinished",g.UnitPowerBarAlt_OnFlashFinished)
    end
    if f.flashOutAnim then script(f.flashOutAnim,"OnFinished",g.UnitPowerBarAlt_OnFlashOutFinished) end
    local s = f.statusFrame
    if s then
        s.cvar, s.cvarLabel = "alternateResourceText", "ALTERNATE_RESOURCE_TEXT"
        s.textLockable, s.lockShow, s.alwaysShow = 1, 1, 1
        s:RegisterEvent("CVAR_UPDATE")
        script(s, "OnEvent", g.UnitPowerBarAltStatus_OnEvent)
    end
end
function defs.UnitPowerBarAlt_SetUpdateAllEvent(f, event)
    f.updateAllEvent = event
    f:RegisterEvent(event)
end
function defs.UnitPowerBarAlt_OnEvent(f, event, unit, token)
    if event == f.updateAllEvent or event == "PLAYER_ENTERING_WORLD"
        or (unit == f.unit and (event == "UNIT_POWER_BAR_SHOW" or event == "UNIT_POWER_BAR_HIDE")) then
        g.UnitPowerBarAlt_UpdateAll(f)
    elseif unit == f.unit and token == "ALTERNATE" and (event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER") then
        local info, max = g.GetUnitPowerBarInfo(unit), event == "UNIT_MAXPOWER"
        if not info or info.barType == 4 then
            if max then g.CounterBar_SetUp(f.counterBar)
            else g.CounterBar_UpdateCount(f.counterBar, g.UnitPower(unit,10)) end
        else
            if max then g.UnitPowerBarAlt_SetMinMaxPower(f,info.minPower,g.UnitPowerMax(unit,10)) end
            g.UnitPowerBarAlt_SetPower(f,g.UnitPower(unit,10),max)
        end
    end
end
function defs.UnitPowerBarAlt_UpdateAll(f)
    local shown, info = f:IsShown(), g.GetUnitPowerBarInfo(f.unit)
    g.UnitPowerBarAlt_TearDown(f)
    if info and (not era or info.barType) and (not info.hideFromOthers or f.isPlayerBar) then
        g.UnitPowerBarAlt_SetUp(f)
        local value = g.UnitPower(f.unit,10)
        if info.barType == 4 then
            g.CounterBar_SetUp(f.counterBar)
            g.CounterBar_UpdateCount(f.counterBar,value,true)
        else
            g.UnitPowerBarAlt_SetMinMaxPower(f,info.minPower,g.UnitPowerMax(f.unit,10))
            g.UnitPowerBarAlt_SetPower(f,value,true)
        end
        f:Show()
    else
        f:Hide()
        f.counterBar:Hide()
    end
    if not era and shown ~= f:IsShown() then
        local p = f:GetParent()
        if p and p.spellbar then p.spellbar:AdjustPosition() end
    end
end
function defs.UnitPowerBarAlt_TearDown(f)
    f.fill:SetTexCoord(0,1,0,1)
    f.displayedValue = nil
    f:UnregisterEvent("UNIT_POWER_UPDATE")
    f:UnregisterEvent("UNIT_MAXPOWER")
end
local textures = {"frame","background","fill","spark","flash"}
function defs.UnitPowerBarAlt_ApplyTextures(f,unit)
    for i,key in ipairs(textures) do
        local path,red,green,blue = g.GetUnitPowerBarTextureInfo(unit,i,f.timerIndex)
        f[key]:SetTexture(path)
        f[key]:SetVertexColor(red,green,blue)
    end
end
function defs.UnitPowerBarAlt_HideTextures(f)
    f.flashAnim:Stop()
    f.flashOutAnim:Stop()
    for _,key in ipairs(textures) do
        f[key]:SetTexture(nil)
        f[key]:Hide()
    end
end
function defs.UnitPowerBarAlt_HidePills(f)
    for _,pill in ipairs(f.pillFrames) do pill:Hide() end
end
local shape = {[0]="Horizontal","Vertical","Circular","Pill"}
function defs.UnitPowerBarAlt_SetUp(f,id)
    id = id or g.UnitPowerBarID(f.unit)
    local info = g.GetUnitPowerBarInfoByID(id) or {}
    f.barInfo = info
    local k, sizes = info.barType, g.ALT_POWER_BAR_PLAYER_SIZES
    local size = assert(sizes[k],"Unhandled alternate power bar type")
    if era then
        f.startInset, f.endInset, f.smooth = info.startInset, info.endInset, info.smooth
        if f.isPlayerBar then
            f:SetParent(g.UIParent)
            f:ClearAllPoints()
            f:SetPoint("CENTER",0,-180)
        end
    else
        f.statusFrame.showPercentage = info.forcePercentage
        if info.sparkUnderFrame then f.spark:SetDrawLayer("ARTWORK",-1) else f.spark:SetDrawLayer("OVERLAY") end
        if id == g.DOUBLE_SIZE_FIST_BAR and f.scale == 1 then size = sizes.doubleCircular end
        if info.anchorTop then f.scale = .5 end
    end
    f:SetSize(size.x*f.scale,size.y*f.scale)
    g.UnitPowerBarAlt_HideTextures(f)
    g.UnitPowerBarAlt_HidePills(f)
    f.statusFrame.enabled = k ~= 3 and (era or k ~= 4)
    g.UnitPowerBarAltStatus_ToggleFrame(f.statusFrame)
    if k == 4 then
        f.counterBar:Show()
        g.CounterBar_SetUp(f.counterBar)
    else
        g["UnitPowerBarAlt_"..shape[k].."_SetUp"](f)
    end
    f.spark:SetBlendMode(info.opaqueSpark and "BLEND" or "ADD")
    f.flash:SetBlendMode(info.opaqueFlash and "BLEND" or "ADD")
    for _,event in ipairs({"UNIT_POWER_UPDATE","UNIT_MAXPOWER"}) do
        if era then f:RegisterEvent(event) else f:RegisterUnitEvent(event,f.unit) end
    end
end
function defs.UnitPowerBarAlt_SetMinMaxPower(f,lo,hi)
    f.minPower, f.maxPower, f.range = lo, hi, hi-lo
    f:UpdateFill()
end
function defs.UnitPowerBarAlt_SetDisplayedPower(f,v)
    f.displayedValue = v
    g.UnitPowerBarAltStatus_UpdateText(f.statusFrame)
    f:UpdateFill()
end
function defs.UnitPowerBarAlt_SetPower(f,v,instant)
    f.value = v
    if instant or not (era and f or f.barInfo).smooth or not f.displayedValue then
        g.UnitPowerBarAlt_SetDisplayedPower(f,v)
    end
    local flash = f.flash
    if v == (not era and f.barInfo.flashAtMinPower and f.minPower or f.maxPower) then
        if instant then flash:Show(); flash:SetAlpha(1)
        elseif not flash:IsShown() then flash:Show(); f.flashAnim:Play()
        elseif not f.flashAnim:IsPlaying() then flash:SetAlpha(1) end
        f.flashOutAnim:Stop()
    else
        f.flashAnim:Stop()
        if instant then flash:Hide()
        elseif flash:IsShown() and not f.flashOutAnim:IsPlaying() then f.flashOutAnim:Play() end
    end
end
function defs.UnitPowerBarAlt_OnFlashPlay(a) a:GetParent().flash:SetAlpha(0) end
function defs.UnitPowerBarAlt_OnFlashFinished(a) a:GetParent().flash:SetAlpha(1) end
function defs.UnitPowerBarAlt_OnFlashOutFinished(a) a:GetParent().flash:Hide() end
function defs.UnitPowerBarAlt_OnUpdate(f,dt)
    if (era and f or f.barInfo).smooth and f.value and f.displayedValue and f.value ~= f.displayedValue then
        g.UnitPowerBarAlt_SetDisplayedPower(f,smooth(f.value,f.displayedValue,f.range,dt))
    end
end

for k,name in pairs(shape) do
    local prefix = "UnitPowerBarAlt_"..name
    if k ~= 3 then
        defs[prefix.."_SetUp"] = function(f)
            g.UnitPowerBarAlt_ApplyTextures(f,f.unit)
            local fill, spark = f.fill, f.spark
            f.frame:Show()
            f.background:Show()
            fill:Show()
            fill:ClearAllPoints()
            local w,h = f:GetSize()
            if k == 2 then
                fill:SetPoint("CENTER")
                fill:SetSize(w,h)
            else
                spark:Show()
                spark:ClearAllPoints()
                fill:SetPoint("BOTTOMLEFT")
                if k == 0 then
                    spark:SetSize(h/8,h)
                    spark:SetPoint("LEFT",fill,"RIGHT",-3*f.scale,0)
                    fill:SetPoint("TOPLEFT")
                    fill:SetWidth(w)
                else
                    spark:SetSize(w,h/8)
                    spark:SetPoint("BOTTOM",fill,"TOP",0,-4*f.scale)
                    fill:SetPoint("BOTTOMRIGHT")
                    fill:SetHeight(h)
                end
            end
            f.UpdateFill = g[prefix.."_UpdateFill"]
        end
        defs[prefix.."_UpdateFill"] = function(f)
            if not f.range or f.range == 0 or not f.displayedValue then return end
            local ratio, fill = f.displayedValue/f.range, f.fill
            if k == 2 then
                fill:SetSize(math.max(1,f:GetWidth()*ratio),math.max(1,f:GetHeight()*ratio))
                return
            end
            local info = era and f or f.barInfo
            local start = info.startInset or 0
            local fraction = start + ratio*(1-start-(info.endInset or 0))
            if k == 0 then
                fill:SetWidth(math.max(1,f:GetWidth()*fraction))
                fill:SetTexCoord(0,fraction,0,1)
            else
                fill:SetHeight(math.max(1,f:GetHeight()*fraction))
                fill:SetTexCoord(0,1,1-fraction,1)
            end
        end
    end
end
local function sizePill(f,p)
    g.UnitPowerBarAlt_ApplyTextures(p,f.unit)
    p:SetSize(g.ALT_POWER_BAR_PLAYER_SIZES[3].x*f.scale,f:GetHeight())
end
function defs.UnitPowerBarAlt_Pill_SetUp(f)
    for _,p in ipairs(f.pillFrames) do sizePill(f,p) end
    f.UpdateFill = g.UnitPowerBarAlt_Pill_UpdateFill
end
function defs.UnitPowerBarAlt_Pill_CreatePillFrame(f)
    local i = #f.pillFrames+1
    local p = g.CreateFrame("Frame",f:GetName().."Pill"..i,f,"UnitPowerBarAltPillTemplate")
    p:SetPoint("LEFT",f.pillFrames[i-1] or f,i == 1 and "LEFT" or "RIGHT",0,0)
    sizePill(f,p)
    p.flash:SetAlpha(0)
    f.pillFrames[i] = p
    return p
end
function defs.UnitPowerBarAlt_Pill_OnFlashAwayFinished(a) a:GetParent().fill:Hide() end
function defs.UnitPowerBarAlt_Pill_UpdateFill(f)
    if not f.range or f.range == 0 or not f.displayedValue then return end
    assert(f.range >= 0 and f.range <= 1024 and f.range % 1 == 0,"invalid offline pill count")
    for i=1,f.range do
        local p = f.pillFrames[i] or g.UnitPowerBarAlt_Pill_CreatePillFrame(f)
        local value = f.minPower+i
        if value <= f.displayedValue then
            p.flashAway:Stop()
            p.fill:SetAlpha(1)
            p.flash:SetAlpha(0)
            if p:IsShown() and not p.fill:IsShown() then p.flashAnim:Play() end
            p.fill:Show()
        elseif not p:IsShown() then p.fill:Hide()
        elseif p.fill:IsShown() and not p.flashAway:IsPlaying() then
            p.flashAnim:Stop()
            p.fill:SetAlpha(1)
            p.flash:SetAlpha(0)
            p.flashAway:Play()
        end
        p.spark:SetShown(value == math.floor(f.displayedValue))
        p:Show()
    end
    for i=f.range+1,#f.pillFrames do f.pillFrames[i]:Hide() end
    f:SetWidth(f.range*g.ALT_POWER_BAR_PLAYER_SIZES[3].x*f.scale)
end

function defs.UnitPowerBarAltStatus_UpdateTextStringWithValues(s,text,value,lo,hi)
    text:SetText(value.." / "..hi)
end
function defs.UnitPowerBarAltStatus_UpdateText(s)
    local f = s:GetParent()
    if f.displayedValue and s:IsShown() then
        local update = era and g.UnitPowerBarAltStatus_UpdateTextStringWithValues or s.UpdateTextStringWithValues
        update(s,s.text,math.floor(f.displayedValue),f.minPower,f.maxPower)
    end
end
function defs.UnitPowerBarAltStatus_ToggleFrame(s)
    if s.enabled and g.GetCVarBool(s.cvar) then
        s:Show()
        g.UnitPowerBarAltStatus_UpdateText(s)
    else s:Hide() end
end
function defs.UnitPowerBarAltStatus_OnEvent(s,event,key)
    if event ~= "CVAR_UPDATE" then return end
    if key == s.cvarLabel then g.UnitPowerBarAltStatus_ToggleFrame(s)
    elseif era and key == "STATUS_TEXT_PERCENT" then g.UnitPowerBarAltStatus_UpdateText(s) end
end
function defs.UnitPowerBarAlt_SetTooltipAnchor(f)
    if not era and f.barInfo.attachTooltipToBar and f.barTooltipAnchor then
        g.GameTooltip:SetOwner(f,f.barTooltipAnchor)
    else g.GameTooltip_SetDefaultAnchor(g.GameTooltip,f) end
end
function defs.UnitPowerBarAlt_OnEnter(f)
    if f.statusFrame.enabled then
        f.statusFrame:Show()
        g.UnitPowerBarAltStatus_UpdateText(f.statusFrame)
    end
    defs.UnitPowerBarAlt_SetTooltipAnchor(f)
    local name,body = g.GetUnitPowerBarStrings(f.unit)
    g.GameTooltip_SetTitle(g.GameTooltip,name)
    g.GameTooltip_AddNormalLine(g.GameTooltip,body)
    g.GameTooltip:Show()
end
function defs.UnitPowerBarAlt_OnLeave(f)
    g.UnitPowerBarAltStatus_ToggleFrame(f.statusFrame)
    g.GameTooltip:Hide()
end
local function install(t,key,path,fn)
    if t and st.generated[path] and t[key] == st.generated[path] then
        t[key] = fn
        st.generated[path],st.installedFrom[path] = nil,"fake_powerbar.lua"
        installed[#installed+1] = path
    end
end
for name,fn in pairs(defs) do install(g,name,name,fn) end
install(g.InterpolatorUtil,"GetSmoothProgressChange","InterpolatorUtil.GetSmoothProgressChange",smooth)
