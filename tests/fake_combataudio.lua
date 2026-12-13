-- CombatAudioAlertConstants and CombatAudioAlertUtil. CVar settings are
-- zero-based, while the dropdowns enumerate their rows from one.
local st,installed,era=...
local u=rawget(_G,"CombatAudioAlertUtil")
if not u or not rawget(_G,"CombatAudioAlertManagerMixin") then return end
local function bind(name,methods)
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and _G[name][key]==st.generated[path] then
            installed[#installed+1]=path
        elseif not (st.installedFrom[path]=="blizzard-ui" and
            (key=="GetPulseHealthSoundKit" or key=="SetPulseHealthSoundKit")) then fn=nil end
        if fn then
            _G[name][key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_combataudio.lua"
        end
    end
end
local c=CombatAudioAlertConstants
local function cvar(key,name)
    c.CVars[key.."_CVAR"]={name="CAA"..name}
end
for key,name in pairs({ENABLED="Enabled",VOICE="Voice",SPEED="Speed",VOLUME="Volume",SAY_COMBAT_START="SayCombatStart",
    SAY_COMBAT_END="SayCombatEnd",SAY_TARGET_NAME="SayTargetName",SAY_IF_TARGETED="SayIfTargeted",
    TARGET_DEATH_BEHAVIOR="TargetDeathBehavior",PARTY_HEALTH_FREQ="PartyHealthFrequency",PARTY_HEALTH_PCT="PartyHealthPercent",
    SAY_INTERRUPT_CAST="InterruptCast",SAY_INTERRUPT_CAST_SUCCESS="InterruptCastSuccess",DEBUFF_SELF_ALERT="DebuffSelfAlert",
    SAY_YOUR_DEBUFFS_FORMAT="SayYourDebuffsFormat",SAY_YOUR_DEBUFFS_MIN_DURATION="SayYourDebuffsMinDuration",
    SAY_YOUR_DEBUFFS="SayYourDebuffs"}) do cvar(key,name) end
local types=Enum.CombatAudioAlertType
local category,throttle=Enum.CombatAudioAlertCategory,Enum.CombatAudioAlertThrottle
local groups={PLAYER_HEALTH="PlayerHealth",TARGET_HEALTH="TargetHealth",PARTY_HEALTH="PartyHealth",
    SAY_PLAYER_CAST="PlayerCast",SAY_TARGET_CAST="TargetCast",SAY_YOUR_DEBUFFS="SayYourDebuffs",
    PLAYER_RESOURCE_1="Resource1",PLAYER_RESOURCE_2="Resource2"}
for key,name in pairs(groups) do
    cvar(key.."_VOICE",name.."Voice")
    cvar(key.."_VOLUME",name.."Volume")
    if key~="PARTY_HEALTH" and key~="SAY_YOUR_DEBUFFS" then
        cvar(key.."_THROTTLE",name.."Throttle")
        local resource=name:find("Resource")
        cvar(key.."_FMT",name..(resource and "Formats" or "Format"))
        if name:find("Cast") then
            cvar(key,name.."Mode")
            cvar(key.."_MIN_TIME",name.."MinTime")
        else cvar(key.."_PCT",name..(resource and "Percents" or "Percent")) end
    end
end
local util={}
function util.GetCAACVarValueNumber(key) return GetCVarNumberOrDefault(c.CVars[key].name) end
function util.GetCAACVarValueBool(key) return CVarCallbackRegistry:GetCVarValueBool(c.CVars[key].name) end
local function options(key,rows,enumName)
    util["Get"..key.."Info"]=function(index) return rows[index+1] end
    util[enumName or "Enumerate"..key.."Info"]=function() return ipairs(rows) end
end
local function labels(key,...)
    local rows={}
    for i=1,select("#",...) do rows[i]={str=select(i,...)} end
    options(key,rows)
end
local function under(max)
    local rows={{str=LOC_OPTION_OFF,percentVal=0}}
    for n=max,10,-10 do rows[#rows+1]={str=UNDER_X_PERCENT:format(n),percentVal=n} end
    return rows
end
local percent={{str=LOC_OPTION_OFF}}
for i=10,50,10 do percent[#percent+1]={str=EVERY_X_PERCENT:format(i)} end
options("Percent",percent)
options("PartyHealthPercent",under(100))
labels("SayIfTargeted",LOC_OPTION_OFF,CAA_SAY_IF_TARGETED_FORMAT_AGGRO,CAA_SAY_IF_TARGETED_FORMAT_TARGETED_NO_NAME,CAA_SAY_IF_TARGETED_FORMAT_TARGETED)
labels("SayCast",LOC_OPTION_OFF,CAA_SAY_CASTS_START_OF_CAST,CAA_SAY_CASTS_END_OF_CAST)
function util.GetCurrentPartyHealthPercentInfo() return u.GetPartyHealthPercentInfo(u.GetCAACVarValueNumber("PARTY_HEALTH_PCT_CVAR")) end
if not era then
    cvar("PULSE_PLAYER_HEALTH_PCT","PulsePlayerHealthPercent")
    cvar("PULSE_PLAYER_HEALTH_VOLUME","PulsePlayerHealthVolume")
    options("PulseHealthPercent",under(90))
    labels("SayCombatStart",LOC_OPTION_OFF,CAA_SAY_COMBAT_START_TEXT)
    labels("SayCombatEnd",LOC_OPTION_OFF,CAA_SAY_COMBAT_END_TEXT)
    labels("InterruptCast",LOC_OPTION_OFF,CAA_SAY_TARGET_CASTS_INTERRUPT_TEXT)
    labels("InterruptCastSuccess",LOC_OPTION_OFF,CAA_SAY_TARGET_CAST_INTERRUPT_SUCCESS_TEXT)
    options("WhenTargetDies",{{str=CAA_WHEN_TARGET_DIES_USE_FORMAT},{str=CAA_WHEN_TARGET_DIES_VOICE_TARGET_DEAD}},
        "EnumeratetWhenTargetDiesInfo")
    function util.GetCurrentPulseHealthPercentInfo() return u.GetPulseHealthPercentInfo(u.GetCAACVarValueNumber("PULSE_PLAYER_HEALTH_PCT_CVAR")) end
    -- Use the public sound map even when the source loader has a private copy.
    function util.GetPulseHealthSoundKit(hp) return CombatAudioAlertPulseSoundData[math.ceil(hp/10)*10] end
    function util.SetPulseHealthSoundKit(tier,kit)
        if CombatAudioAlertPulseSoundData[tier]==nil then error("SetPulseHealthSoundKit passed a percent that is not a pulse tier") end
        CombatAudioAlertPulseSoundData[tier]=kit
        CombatAudioAlertManager:UpdateHealthPulse()
    end
end
local function format(text,tens,omitName) return {formatStr=text,divideByTen=tens,noStringValue=omitName} end
local function literal(text) return {formatStr=text,noValue=true} end
function util.GetFormattedString(info,text,value)
    if not info then return end
    if info.noValue then return info.formatStr end
    if info.divideByTen then value=math.floor(value/10) end
    if text and not info.noStringValue then return info.formatStr:format(text,value) end
    return info.formatStr:format(value)
end
options("PlayerDebuffFormat",{format(CAA_SAY_YOUR_DEBUFFS_FORMAT_FULL),literal(CAA_SAY_YOUR_DEBUFFS_FORMAT_NO_SPELLNAME)})
options("DebuffSelfAlert",{literal(LOC_OPTION_OFF),format(CAA_DEBUFF_SELF_ALERT_FORMAT_DEBUFF_TYPE)})
function util.GetPlayerDebuffFormattedString(spell)
    return u.GetFormattedString(u.GetPlayerDebuffFormatInfo(u.GetCAACVarValueNumber("SAY_YOUR_DEBUFFS_FORMAT_CVAR")),spell)
end
local function health()
    return {format(CAA_SAY_HEALTH_FORMAT_FULL),format(CAA_SAY_HEALTH_FORMAT_NO_PERCENT),
        format(CAA_SAY_HEALTH_FORMAT_NO_PERCENT,true),format(CAA_SAY_HEALTH_FORMAT_NO_HEALTH),
        format(CAA_SAY_HEALTH_FORMAT_NUM_ONLY),format(CAA_SAY_HEALTH_FORMAT_NUM_ONLY,true)}
end
local function casts()
    return {format(CAA_SAY_CASTS_FORMAT_FULL),format(CAA_SAY_CASTS_FORMAT_SHORT),literal(CAA_SAY_CASTS_FORMAT_NO_SPELLNAME),
        literal(CAA_SAY_CASTS_FORMAT_SHORT_NO_SPELLNAME),format(CAA_SAY_CASTS_FORMAT_SPELLNAME_ONLY)}
end
local targetHealth,targetCast=health(),casts()
targetHealth[7],targetHealth[8],targetHealth[9]=format(CAA_SAY_TARGET_HEALTH_FORMAT_FULL),
    format(CAA_SAY_TARGET_HEALTH_FORMAT_NO_PERCENT),format(CAA_SAY_TARGET_HEALTH_FORMAT_NO_PERCENT,true)
table.insert(targetCast,1,format(CAA_SAY_TARGET_CASTS_FORMAT_SHORT))
table.insert(targetCast,1,format(CAA_SAY_TARGET_CASTS_FORMAT_FULL))
local formats={player={[types.Health]=health(),[types.Cast]=casts()},target={[types.Health]=targetHealth,[types.Cast]=targetCast}}
local unitNames={player={[types.Health]="PlayerHealth",[types.Cast]="PlayerCast"},target={[types.Health]="TargetHealth",[types.Cast]="TargetCast"}}
function util.EnumerateUnitFormatInfo(unit,kind) return ipairs(formats[unit][kind]) end
function util.GetUnitThrottleType(unit,kind) return throttle[unitNames[unit][kind]] end
function util.GetUnitCategoryType(unit,kind) return category[unitNames[unit][kind]] end
function util.ConvertToAlertUnitEnum(unit)
    if type(unit)=="number" then return unit end
    if unit=="player" then return Enum.CombatAudioAlertUnit.Player end
    if unit=="target" then return Enum.CombatAudioAlertUnit.Target end
    error("Invalid unit passed to ConvertUnitToAlertUnit")
end
function util.GetUnitFormatCVarVal(unit,kind) return C_CombatAudioAlert.GetFormatSetting(u.ConvertToAlertUnitEnum(unit),kind) end
function util.GetUnitFormatInfo(unit,kind) return formats[unit][kind][u.GetUnitFormatCVarVal(unit,kind)+1] end
function util.GetUnitFormattedString(unit,kind,text,value) return u.GetFormattedString(u.GetUnitFormatInfo(unit,kind),text,value) end
local resources={format(CAA_SAY_RESOURCE_FORMAT_FULL),format(CAA_SAY_RESOURCE_FORMAT_NO_PERCENT),
    format(CAA_SAY_RESOURCE_FORMAT_NO_PERCENT,true),format(CAA_SAY_RESOURCE_FORMAT_NO_RESOURCE,nil,true),
    format(CAA_SAY_RESOURCE_FORMAT_NUM_ONLY,nil,true),format(CAA_SAY_RESOURCE_FORMAT_NUM_ONLY,true,true)}
function util.EnumeratePlayerResourceFormatInfo() return ipairs(resources) end
function util.IsPlayerResource1(power)
    local id,token=UnitPowerType("player")
    if type(power)=="number" then return power==id end
    return power==token
end
local function resource(power) return u.IsPlayerResource1(power) and "Resource1" or "Resource2" end
function util.GetResourceThrottleType(power) return throttle["Player"..resource(power)] end
function util.GetResourceCategoryType(power) return category["Player"..resource(power)] end
function util.ConvertToResourceSettingEnum(power,pct) return Enum.CombatAudioAlertSpecSetting[resource(power)..(pct and "Percent" or "Format")] end
function util.GetResourcePercentCVarVal(power) return C_CombatAudioAlert.GetSpecSetting(u.ConvertToResourceSettingEnum(power,true)) end
function util.GetResourceFormatCVarVal(power) return C_CombatAudioAlert.GetSpecSetting(u.ConvertToResourceSettingEnum(power,false)) end
function util.GetPlayerResourceFormatInfoFromCVarVal(index) return resources[index+1] end
function util.GetPlayerResourceFormatInfo(power) return resources[u.GetResourceFormatCVarVal(power)+1] end
function util.GetPlayerResourceFormattedString(power,text,value) return u.GetFormattedString(u.GetPlayerResourceFormatInfo(power),text,value) end
bind("CombatAudioAlertUtil",util)

-- Blizzard_CombatAudioAlertManager. Unit and power settings use separate
-- zero-based enums. The party cadence keeps elapsed time when health changes.
local m={}
local number=u.GetCAACVarValueNumber
for method,key in pairs({IsSayCombatStartEnabled="SAY_COMBAT_START",IsSayCombatEndEnabled="SAY_COMBAT_END",
    IsSayTargetNameEnabled="SAY_TARGET_NAME",IsSayYourDebuffsEnabled="SAY_YOUR_DEBUFFS"}) do
    m[method]=function() return u.GetCAACVarValueBool(key.."_CVAR") end
end
for method,key in pairs({IsSayPlayerHealthEnabled="PLAYER_HEALTH_PCT",IsSayTargetHealthEnabled="TARGET_HEALTH_PCT",
    IsSayPartyHealthEnabled="PARTY_HEALTH_PCT",IsInterruptCastEnabled="SAY_INTERRUPT_CAST",
    IsInterruptCastSuccessEnabled="SAY_INTERRUPT_CAST_SUCCESS"}) do
    m[method]=function() return number(key.."_CVAR")>0 end
end
function m:GetDebuffSelfAlertMode() return number("DEBUFF_SELF_ALERT_CVAR") end
function m:IsDebuffSelfAlertEnabled() return self:GetDebuffSelfAlertMode()>0 end
function m:GetSayPartyHealthPercent() return u.GetCurrentPartyHealthPercentInfo().percentVal end
function m:GetPartyHealthRelativeFrequencySetting() return number("PARTY_HEALTH_FREQ_CVAR") end
function m:GetPartyHealthRelativeFrequencyScalingValue()
    local bounds=Constants.CAAConstants
    return 1.5-PercentageBetween(self:GetPartyHealthRelativeFrequencySetting(),bounds.CAAFrequencyMin,bounds.CAAFrequencyMax)
end
function m:GetPartyHealthFrequencyMinAndMax()
    local scale=self:GetPartyHealthRelativeFrequencyScalingValue()
    return c.PARTY_HEALTH_UPDATE_MIN_SECONDS*scale,c.PARTY_HEALTH_UPDATE_MAX_SECONDS*scale
end
function m:GetPartyHealthUpdateFrequency(hp)
    local low,high=self:GetPartyHealthFrequencyMinAndMax()
    return Lerp(low,high,hp/100)
end
local party={"player","party1","party2","party3","party4"}
local indexes=tInvert(party)
function m:GetPartyUnitIndex(unit) return indexes[unit] end
function m:IsPartyUnit(unit) return self:GetPartyUnitIndex(unit)~=nil end
function m:IsInPartyHealthMode() return self:IsSayPartyHealthEnabled() and UnitInParty("player") end
function m:UpdatePartyHealthUnit(unit,hp)
    local info=self.partyHealthInfo
    local delay=self:GetPartyHealthUpdateFrequency(hp)
    local row=info.unitInfo[unit]
    if row then
        row.updateAfter=row.updateAfter+(delay-row.frequency)
        row.frequency=delay
    else
        info.unitCount=info.unitCount+1
        info.unitInfo[unit]={partyIndex=self:GetPartyUnitIndex(unit),frequency=delay,updateAfter=delay}
    end
end
function m:RemovePartyHealthUnitIfNeeded(unit)
    local info=self.partyHealthInfo
    if info.unitInfo[unit] then
        info.unitCount=info.unitCount-1
        info.unitInfo[unit]=nil
    end
end
function m:ProcessPartyUnitHealthChange(unit)
    local hp=self:GetUnitHealthPercent(unit)
    if not self:ShouldConsiderUnitDead(unit) and hp<self:GetSayPartyHealthPercent() then self:UpdatePartyHealthUnit(unit,hp)
    else self:RemovePartyHealthUnitIfNeeded(unit) end
    self:SetScript("OnUpdate",self.partyHealthInfo.unitCount>0 and self.OnUpdate or nil)
    self.lastUnitHealthPercent[unit]=hp
end
function m:OnUpdate(elapsed)
    for _,row in pairs(self.partyHealthInfo.unitInfo) do
        row.updateAfter=row.updateAfter-elapsed
        if row.updateAfter<=0 then
            C_CombatAudioAlert.SpeakText(row.partyIndex,category.PartyHealth)
            row.updateAfter=row.updateAfter+row.frequency
        end
    end
end
function m:ClearAllPartyHealthUnits()
    self:SetScript("OnUpdate",nil)
    self.partyHealthInfo.unitCount,self.partyHealthInfo.unitInfo=0,{}
end
function m:RefreshAllPartyHealthUnits()
    self:ClearAllPartyHealthUnits()
    if UnitInParty("player") then
        for _,unit in ipairs(party) do if self:ShouldConsiderUnitHealth(unit) then self:ProcessPartyUnitHealthChange(unit) end end
    end
end
function m:ShouldConsiderUnitHealth(unit) return UnitExists(unit) and UnitIsConnected(unit) end
function m:ShouldConsiderUnitDead(unit) return UnitIsDead(unit) or UnitIsGhost(unit) end
function m:ShouldSayTargetHealthOnTargetUpdate()
    if not self:IsSayTargetHealthEnabled() then return false end
    if UnitIsFriend("player","target") and not UnitInParty("target") and not UnitIsUnit("player","target") then
        return self:GetUnitHealthPercent("target")<100
    end
    return true
end
function m:GetPercentageBand(pct,threshold)
    if not pct or not threshold then return nil end
    if threshold==0 then return 0 end
    return 100-math.floor((100-pct)/threshold)*threshold
end
function m:GetAnnouncePercentage(pct,band,last,threshold)
    if band==last then return nil end
    if not last or not band then return pct end
    if band<last then return band end
    return pct<100 and band-threshold or 100
end
local function unitKey(unit,method)
    if unit=="player" then return "PLAYER" end
    if unit=="target" then return "TARGET" end
    error("Invalid unit passed to "..method)
end
function m:GetUnitHealthThreshold(unit) return number(unitKey(unit,"GetUnitHealthThreshold").."_HEALTH_PCT_CVAR")*10 end
function m:GetSayUnitCastMode(unit) return number("SAY_"..unitKey(unit,"GetSayUnitCastMode").."_CAST_CVAR") end
function m:IsCastModeSet(unit,mode) return self:GetSayUnitCastMode(unit)==mode end
function m:GetUnitMinCastTime(unit) return number("SAY_"..unitKey(unit,"GetUnitMinCastTime").."_CAST_MIN_TIME_CVAR") end
function m:CheckUnitCastTime(unit,ms)
    if ms>0 then return ms/1000>=self:GetUnitMinCastTime(unit) end
end
function m:GetUnitFormattedCastString(unit,spell) return u.GetUnitFormattedString(unit,types.Cast,spell) end
local function message(unit,kind,text)
    return {throttleType=u.GetUnitThrottleType(unit,kind),categoryType=u.GetUnitCategoryType(unit,kind),text=text}
end
function m:GetUnitCastTextInfo(unit,spell) return message(unit,types.Cast,self:GetUnitFormattedCastString(unit,spell)) end
local function pct(n,total) return total==0 and 0 or math.ceil((n/total)*100) end
function m:GetUnitHealthPercent(unit) return pct(UnitHealth(unit),UnitHealthMax(unit)) end
function m:GetPlayerPowerPercent(power) return pct(UnitPower("player",power),UnitPowerMax("player",power)) end
function m:GetPlayerPowerThreshold(power) return u.GetResourcePercentCVarVal(power)*10 end
function m:GetFormattedResourceString(token,value) return u.GetPlayerResourceFormattedString(token,_G[token],value) end
function m:GetPlayerResourceTextInfo(token,value)
    return {throttleType=u.GetResourceThrottleType(token),categoryType=u.GetResourceCategoryType(token),
        text=self:GetFormattedResourceString(token,value)}
end
local spec=Enum.CombatAudioAlertSpecSetting
function m:IsSayPlayerResource1Enabled() return C_CombatAudioAlert.GetSpecSetting(spec.Resource1Percent)>0 end
function m:IsSayPlayerResource2Enabled() return C_CombatAudioAlert.GetSpecSetting(spec.Resource2Percent)>0 end
function m:UpdateWatchedPowerTokens()
    self.watchedPowerTokens={}
    local function watch(id,token) if token then self.watchedPowerTokens[token]=id end end
    if self:IsSayPlayerResource1Enabled() then watch(UnitPowerType("player")) end
    if GetUnitSecondaryPowerInfo and self:IsSayPlayerResource2Enabled() then watch(GetUnitSecondaryPowerInfo("player")) end
end
function m:IsWatchingPowerToken(token) return self.watchedPowerTokens[token]~=nil end
function m:IsWatchingUnitHealth(unit) return self.unitHealthUnitsLookup[unit]~=nil end
function m:IsWatchingUnitCastState(unit,state)
    if state==Enum.CombatAudioAlertCastState.OnCastStart then return self.unitCastStartUnitsLookup[unit]~=nil end
    return self.unitCastEndUnitsLookup[unit]~=nil
end
function m:RegisterForUnitHealth()
    local units={}
    if self:IsInPartyHealthMode() then
        for _,unit in ipairs(party) do if UnitExists(unit) then units[#units+1]=unit end end
    elseif self:IsSayPlayerHealthEnabled() or (not era and self:IsPulsePlayerHealthEnabled()) then units[1]="player" end
    if self:IsSayTargetHealthEnabled() then units[#units+1]="target" end
    if #units>Constants.UnitEventConstants.MAX_UNIT_TOKENS_IN_EVENT then self:RegisterEvent("UNIT_HEALTH")
    elseif #units>0 then self:RegisterUnitEvent("UNIT_HEALTH",units) end
    self.unitHealthUnitsLookup=CopyValuesAsKeys(units)
end
for _,key in ipairs({"CategoryVoice","CategoryVolume"}) do
    m["Set"..key]=function(self,id,value)
        local n=tonumber(value)
        if n==C_CombatAudioAlert["Get"..key](id) then self:PlaySample(id)
        else C_CombatAudioAlert["Set"..key](id,n) end
    end
end
function m:SetSpeakerSpeed(value)
    local n=tonumber(value)
    if n==C_CombatAudioAlert.GetSpeakerSpeed() then self:PlaySample() else C_CombatAudioAlert.SetSpeakerSpeed(n) end
end
local death=Enum.CombatAudioAlertTargetDeathBehavior
if era then
    function m:GetTargetDeathBehavior() return number("TARGET_DEATH_BEHAVIOR_CVAR") end
    function m:ShouldReplaceTargetDeathWithVoiceLine() return self:GetTargetDeathBehavior()~=death.Default end
    function m:GetUnitFormattedHealthString(unit,hp)
        if unit=="target" and self:ShouldConsiderUnitDead(unit) and self:ShouldReplaceTargetDeathWithVoiceLine() then return CAA_TARGET_DEAD end
        return u.GetUnitFormattedString(unit,types.Health,nil,hp)
    end
    function m:GetCurrentHealthText(unit) return self:GetUnitFormattedHealthString(unit,self:GetUnitHealthPercent(unit)) end
    function m:GetUnitHealthTextInfo(unit,hp) return message(unit,types.Health,self:GetUnitFormattedHealthString(unit,hp)) end
else
    function m:ShouldReplaceTargetDeath() return number("TARGET_DEATH_BEHAVIOR_CVAR")~=death.Default end
    function m:CAAValueToCooldownViewerSound(value) return value-c.COOLDOWN_VIEWER_SOUND_OFFSET end
    function m:GetUnitHealthInfo(unit,hp)
        local info=message(unit,types.Health)
        local behavior=number("TARGET_DEATH_BEHAVIOR_CVAR")
        if unit=="target" and self:ShouldConsiderUnitDead(unit) and behavior~=death.Default then
            if behavior==death.SayTargetDead then info.text=CAA_TARGET_DEAD
            else info.soundEnum=self:CAAValueToCooldownViewerSound(behavior) end
        else info.text=u.GetUnitFormattedString(unit,types.Health,nil,hp) end
        return info
    end
    function m:IsPulsePlayerHealthEnabled() return number("PULSE_PLAYER_HEALTH_PCT_CVAR")>0 end
    function m:GetPulsePlayerHealthPercent()
        local info=u.GetCurrentPulseHealthPercentInfo()
        return info and info.percentVal or 0
    end
    function m:CancelHealthPulseSampleTimer()
        if self.healthPulseSampleTimer then self.healthPulseSampleTimer:Cancel(); self.healthPulseSampleTimer=nil end
    end
    function m:StartHealthPulseSampleTimer()
        self:CancelHealthPulseSampleTimer()
        self.healthPulseSampleTimer=C_Timer.NewTimer(c.HEALTH_PULSE_SAMPLE_SECONDS,function()
            self.healthPulseSampleTimer=nil
            self:StopHealthPulse()
        end)
    end
    function m:StopHealthPulse()
        self:CancelHealthPulseSampleTimer()
        if self.healthPulseSoundHandle then StopSound(self.healthPulseSoundHandle) end
        self.healthPulseSoundKitID,self.healthPulseSoundHandle=nil,nil
    end
    function m:SetHealthPulseSoundKit(kit)
        if kit==self.healthPulseSoundKitID then return end
        self:StopHealthPulse()
        if not kit then return end
        local ok,handle=C_Sound.PlaySoundWithOptions({soundKitID=kit,uiSoundSubType="Voice",
            volumeOverride=C_CombatAudioAlert.GetCategoryVolume(category.PlayerHealthPulse)*.01})
        if ok then self.healthPulseSoundKitID,self.healthPulseSoundHandle=kit,handle end
    end
    function m:UpdateHealthPulse()
        local enabled=C_CombatAudioAlert.IsEnabled() and self:IsPulsePlayerHealthEnabled()
        local kit
        if enabled and not self:ShouldConsiderUnitDead("player") then
            local hp=self:GetUnitHealthPercent("player")
            if hp<self:GetPulsePlayerHealthPercent() then kit=u.GetPulseHealthSoundKit(hp) end
        end
        if not kit and enabled and self.healthPulseSampleTimer then return end
        self:CancelHealthPulseSampleTimer()
        self:SetHealthPulseSoundKit(kit)
    end
    function m:RefreshHealthPulseVolume()
        if not C_CombatAudioAlert.IsEnabled() then return end
        local sample=not self.healthPulseSoundKitID or self.healthPulseSampleTimer
        local kit=self.healthPulseSoundKitID or u.GetPulseHealthSoundKit(c.HEALTH_PULSE_SAMPLE_PERCENT)
        self:StopHealthPulse()
        self:SetHealthPulseSoundKit(kit)
        if sample and self.healthPulseSoundHandle then self:StartHealthPulseSampleTimer() end
    end
end
bind("CombatAudioAlertManagerMixin",m)
local manager=CombatAudioAlertManager
if manager then
    Mixin(manager,CombatAudioAlertManagerMixin)
    manager.lastUnitHealthPercent,manager.lastUnitHealthAnnouncePercent={},{}
    manager.lastPlayerPowerPercent,manager.lastPlayerPowerAnnouncePercent={},{}
    manager.partyHealthInfo={unitCount=0,unitInfo={}}
end
