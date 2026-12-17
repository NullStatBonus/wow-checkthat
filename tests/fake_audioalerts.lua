-- Blizzard_CombatAudioAlerts. Throttle timers belong to the addon, shared by its frames.
local st,installed,era=...
local mix=rawget(_G,"CombatAudioAlertManagerMixin")
if not mix or not st.generated["CombatAudioAlertManagerMixin.Init"] then return end
local m,api,u={},C_CombatAudioAlert,CombatAudioAlertUtil
local cat,throttle,cast=Enum.CombatAudioAlertCategory,Enum.CombatAudioAlertThrottle,Enum.CombatAudioAlertCastState
local function targeting() return api.GetSpecSetting(Enum.CombatAudioAlertSpecSetting.SayIfTargeted) end
local timers={}
local function cancel(id)
    local row=timers[id]
    if row and row.timer then row.timer:Cancel(); row.timer=nil end
end
local function start(id)
    cancel(id)
    local row=assert(timers[id],"Invalid throttleType passed to StartThrottleTimer")
    if row.duration>0 then
        row.timer=C_Timer.NewTimer(row.duration,function()
            row.timer=nil
            if row.pending then
                api.SpeakText(row.pending.text,row.pending.categoryType)
                row.pending=nil
                start(id)
            end
        end)
    end
end
local function ready(info)
    local row=assert(timers[info.throttleType],"Invalid throttleType passed to CheckThrottle")
    if not row.timer then start(info.throttleType); return true end
    if row.queue then row.pending=info end
    return false
end
local function speak(info,overlap)
    if api.IsEnabled() and ready(info) then api.SpeakText(info.text,info.categoryType,overlap) end
end
function m:RefreshThrottles(init)
    if not init and not self.initDone then return end
    local function add(id,queue) timers[id]={duration=api.GetThrottle(id),queue=queue} end
    if init then
        timers={}
        add(throttle.Sample)
        for _,key in ipairs({"PlayerHealth","TargetHealth","PlayerResource1","PlayerResource2"}) do add(throttle[key.."SamePercent"]) end
    end
    for _,key in ipairs({"PlayerHealth","TargetHealth","PlayerResource1","PlayerResource2","PlayerCast","TargetCast"}) do
        local id=throttle[key]
        cancel(id)
        add(id,not key:find("Cast"))
    end
end
function m:PlaySample(category)
    speak({text=CAA_SAMPLE_TEXT,categoryType=category or cat.General,throttleType=throttle.Sample},false)
end
local health={player={throttleType=throttle.PlayerHealthSamePercent},target={throttleType=throttle.TargetHealthSamePercent}}
local power={throttleType=throttle.PlayerResource1SamePercent}
function m:GetUnitHeathSamePercentTextInfo(unit)
    if not health[unit] then error("Invalid unit passed to GetUnitHeathSamePercentTextInfo") end
    return health[unit]
end
function m:GetPlayerPowerSamePercentTextInfo(id)
    -- Both clients test Resource1Percent twice, so resource 2 takes the error path.
    if u.ConvertToResourceSettingEnum(id,true)==Enum.CombatAudioAlertSpecSetting.Resource1Percent then return power end
    error("Invalid powerType passed to GetPlayerPowerSamePercentTextInfo")
end
function m:CheckShouldAnnouncePercent(key,value)
    local unit=type(key)=="string"
    local last=unit and self.lastUnitHealthAnnouncePercent or self.lastPlayerPowerAnnouncePercent
    local info=unit and self:GetUnitHeathSamePercentTextInfo(key) or self:GetPlayerPowerSamePercentTextInfo(key)
    if last[key]==value then return ready(info) end
    start(info.throttleType)
    last[key]=value
    return true
end
function m:ResetLastHealthAnnouncePercent(key,value)
    self.lastUnitHealthAnnouncePercent[key]=nil
    self:CheckShouldAnnouncePercent(key,value)
end
local function crossed(self,key,pct,previous,threshold)
    local value=self:GetAnnouncePercentage(pct,self:GetPercentageBand(pct,threshold),self:GetPercentageBand(previous,threshold),threshold)
    if value and self:CheckShouldAnnouncePercent(key,value) then return value end
end
function m:ProcessPlayerPowerUpdate(token)
    if not self:IsWatchingPowerToken(token) then return end
    local id=self.watchedPowerTokens[token]
    local pct=self:GetPlayerPowerPercent(id)
    local value=crossed(self,id,pct,self.lastPlayerPowerPercent[id],self:GetPlayerPowerThreshold(id))
    if value then speak(self:GetPlayerResourceTextInfo(token,value)) end
    self.lastPlayerPowerPercent[id]=pct
end
function m:ProcessUnitHealthChange(unit)
    if not self:IsWatchingUnitHealth(unit) or not self:ShouldConsiderUnitHealth(unit) then return end
    if not era and unit=="player" then self:UpdateHealthPulse() end
    if self:IsInPartyHealthMode() and self:IsPartyUnit(unit) then self:ProcessPartyUnitHealthChange(unit); return end
    local pct,threshold=self:GetUnitHealthPercent(unit),self:GetUnitHealthThreshold(unit)
    if era or threshold>0 then
        local value=crossed(self,unit,pct,self.lastUnitHealthPercent[unit],threshold)
        if value then
            local info=era and self:GetUnitHealthTextInfo(unit,value) or self:GetUnitHealthInfo(unit,value)
            if info.soundEnum then self:PlayCombatStateSound(info.soundEnum,cat.TargetHealth) else speak(info) end
        end
    end
    self.lastUnitHealthPercent[unit]=pct
end
local function name(unit)
    local first,last=UnitName(unit)
    if era then return first end
    return NameUtil.GetFullNameWithoutRealm(first,last)
end
function m:ProcessUnitTargetChanged(unit)
    local mode=targeting()
    if mode<=0 or not UnitCanAttack("player",unit) then return end
    if not UnitIsUnit(unit.."target","player") then api.RemoveFromKnownTargetingList(unit); return end
    if not api.AddToKnownTargetingList(unit) then return end
    local types=Enum.CombatAudioAlertSayIfTargetedType
    local who=mode==types.TargetedBy and name(unit)
    local text=mode==types.Aggro and CAA_AGGRO_TEXT or who and CAA_TARGETED_BY_TEXT:format(who) or CAA_YOURE_TARGETED_TEXT
    api.SpeakText(text,cat.General)
end
local function targetHealth(self)
    if era then return self:GetCurrentHealthText("target") end
    local info=self:GetUnitHealthInfo("target",self:GetUnitHealthPercent("target"))
    if info.soundEnum then self:PlayCombatStateSound(info.soundEnum,cat.TargetHealth) else return info.text end
end
function m:ProcessTargetChange()
    if not UnitExists("target") then return end
    cancel(throttle.TargetHealth)
    local text,category=nil,cat.General
    if self:IsSayTargetNameEnabled() then text=name("target") end
    if self:ShouldSayTargetHealthOnTargetUpdate() then
        self:ResetLastHealthAnnouncePercent("target",self:GetUnitHealthPercent("target"))
        category=cat.TargetHealth
        local hp=targetHealth(self)
        if hp then text=(text or "")..hp end
        start(throttle.TargetHealth)
    end
    if text then api.SpeakText(text,category) end
end
function m:ProcessTargetDied()
    if not self:ShouldSayTargetHealthOnTargetUpdate() then return end
    local text=targetHealth(self)
    if text then api.SpeakText(text,era and cat.General or cat.TargetHealth) end
end
if not era then
    function m:PlayCombatStateSound(id,category)
        local kit=CooldownViewerUtil.GetSoundTypeSoundKit(id)
        if kit then C_Sound.PlaySoundWithOptions({soundKitID=kit,uiSoundSubType="Voice",volumeOverride=api.GetCategoryVolume(category)*.01}) end
    end
    function m:PlayTTSCombatStateSound(id)
        local text=CooldownViewerUtil.GetSoundTypeText(id)
        if not text then return end
        local key=api.SpeakText(text,cat.General)
        if key then self.queuedSounds[key]=id end
        TextToSpeechFrame_DisplaySilentSystemMessage(CAA_PLAY_SOUND:format(id,text))
    end
end
local function alert(self,key,text,category)
    local value=era and 1 or u.GetCAACVarValueNumber(key.."_CVAR")
    if value==1 then api.SpeakText(text,category or cat.General)
    else self:PlayCombatStateSound(self:CAAValueToCooldownViewerSound(value),category or cat.General) end
end
function m:ProcessCombatStateChanged(active)
    if active and self:IsSayCombatStartEnabled() then alert(self,"SAY_COMBAT_START",CAA_COMBAT_START_TEXT)
    elseif not active and self:IsSayCombatEndEnabled() then alert(self,"SAY_COMBAT_END",CAA_COMBAT_END_TEXT) end
end
function m:ProcessTargetCastInterrupted(guid)
    if guid==self.lastInterruptedCast then return end
    alert(self,"SAY_INTERRUPT_CAST_SUCCESS",CAA_INTERRUPTED_CAST_TEXT)
    self.lastInterruptedCast=guid
end
function m:ProcessCastState(unit,id,channel,state)
    if not self:IsWatchingUnitCastState(unit,state) then return end
    local spell,ms
    if state==cast.OnCastStart then
        local info=channel and UnitChannelInfo or UnitCastingInfo
        local label,_,_,first,last,_,seventh,eighth=info(unit)
        spell=label
        if first and last then ms=last-first end
        local blocked=eighth
        if channel then blocked=seventh end
        if unit=="target" and self:IsInterruptCastEnabled() and blocked==false then
            alert(self,"SAY_INTERRUPT_CAST",CAA_INTERRUPTIBLE_CAST_TEXT)
            return
        end
    end
    if not spell or not ms then
        local info=C_Spell.GetSpellInfo(id)
        if not info then return end
        spell,ms=info.name,channel and 10 or info.castTime
    end
    if self:IsCastModeSet(unit,state) and self:CheckUnitCastTime(unit,ms) then speak(self:GetUnitCastTextInfo(unit,spell)) end
end
function m:ProcessPlayerAuraUpdate(unit,update)
    if not update or not update.addedAuras then return end
    local say,dispel=self:IsSayYourDebuffsEnabled(),self:IsDebuffSelfAlertEnabled()
    for _,aura in ipairs(update.addedAuras) do
        if aura.isHarmful then
            if dispel and aura.dispelName and aura.canActivePlayerDispel then
                alert(self,"DEBUFF_SELF_ALERT",CAA_DEBUFF_SELF_ALERT_FORMAT:format(aura.dispelName),cat.PlayerDebuffs)
            elseif say and (not aura.duration or aura.duration<=0 or aura.duration>=u.GetCAACVarValueNumber("SAY_YOUR_DEBUFFS_MIN_DURATION_CVAR")) then
                api.SpeakText(u.GetPlayerDebuffFormattedString(aura.name),cat.PlayerDebuffs)
            end
        end
    end
end
local powers={"UNIT_POWER_UPDATE","UNIT_MAXPOWER","UNIT_DISPLAYPOWER"}
function m:UpdateSpecSpecificSettings(init)
    if not init and not self.initDone then return end
    if not init then
        self:UnregisterEvent("UNIT_TARGET")
        for _,event in ipairs(powers) do self:UnregisterEvent(event) end
    end
    if not api.IsEnabled() then return end
    if targeting()>0 then self:RegisterEvent("UNIT_TARGET") end
    if self:IsSayPlayerResource1Enabled() or self:IsSayPlayerResource2Enabled() then
        for _,event in ipairs(powers) do self:RegisterUnitEvent(event,"player") end
    end
    self:UpdateWatchedPowerTokens()
end
local starts={"UNIT_SPELLCAST_START","UNIT_SPELLCAST_CHANNEL_START","UNIT_SPELLCAST_EMPOWER_START"}
local ends={"UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_CHANNEL_STOP","UNIT_SPELLCAST_EMPOWER_STOP"}
local events={"PLAYER_IN_COMBAT_CHANGED","UNIT_HEALTH","PLAYER_TARGET_DIED","PLAYER_TARGET_CHANGED",
    "GROUP_ROSTER_UPDATE","UNIT_SPELLCAST_INTERRUPTED","UNIT_AURA"}
function m:RefreshEvents(init)
    if not init and not self.initDone then return end
    if not init then
        for _,list in ipairs({events,starts,ends}) do
            for _,event in ipairs(list) do self:UnregisterEvent(event) end
        end
    end
    if api.IsEnabled() then
        if self:IsSayCombatStartEnabled() or self:IsSayCombatEndEnabled() then self:RegisterEvent("PLAYER_IN_COMBAT_CHANGED") end
        self:RegisterForUnitHealth()
        local target=self:IsSayTargetHealthEnabled()
        if target then self:RegisterEvent("PLAYER_TARGET_DIED") end
        if target or self:IsSayTargetNameEnabled() then self:RegisterEvent("PLAYER_TARGET_CHANGED") end
        if self:IsSayPartyHealthEnabled() then self:RegisterEvent("GROUP_ROSTER_UPDATE") else self:ClearAllPartyHealthUnits() end
        local a,b={},{}
        for _,unit in ipairs({"player","target"}) do
            if self:IsCastModeSet(unit,cast.OnCastStart) or unit=="target" and self:IsInterruptCastEnabled() then a[#a+1]=unit end
            if self:IsCastModeSet(unit,cast.OnCastEnd) then b[#b+1]=unit end
        end
        if #a>0 then for _,event in ipairs(starts) do self:RegisterUnitEvent(event,a) end end
        -- Both clients register channel and empower stops against the start list.
        if #b>0 then for i,event in ipairs(ends) do self:RegisterUnitEvent(event,i==1 and b or a) end end
        self.unitCastStartUnitsLookup,self.unitCastEndUnitsLookup=CopyValuesAsKeys(a),CopyValuesAsKeys(b)
        if self:IsInterruptCastSuccessEnabled() then self:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED","target") end
        if self:IsSayYourDebuffsEnabled() or self:IsDebuffSelfAlertEnabled() then self:RegisterUnitEvent("UNIT_AURA","player") end
    else
        self.unitHealthUnitsLookup,self.watchedPowerTokens={},{}
        self.unitCastStartUnitsLookup,self.unitCastEndUnitsLookup={},{}
        self:ClearAllPartyHealthUnits()
    end
    self:UpdateSpecSpecificSettings(init)
    if not era then self:UpdateHealthPulse() end
    if init and api.IsEnabled() then
        if self:IsInPartyHealthMode() then self:RefreshAllPartyHealthUnits() else self:ProcessUnitHealthChange("player") end
    end
end
function m:Init(force)
    if not force and self.initDone then return end
    self:RefreshThrottles(true)
    self:RefreshEvents(true)
    self.initDone=true
end
function m:OnEvent(event,unit,arg,id)
    if event=="PLAYER_ENTERING_WORLD" then
        self:Init()
        if not era then self:UpdateHealthPulse() end
    elseif event=="PLAYER_SPECIALIZATION_CHANGED" then self:UpdateSpecSpecificSettings()
    elseif event=="PLAYER_IN_COMBAT_CHANGED" then self:ProcessCombatStateChanged(unit)
    elseif event=="UNIT_HEALTH" then self:ProcessUnitHealthChange(unit)
    elseif event=="PLAYER_TARGET_CHANGED" then self:ProcessTargetChange()
    elseif event=="PLAYER_TARGET_DIED" then self:ProcessTargetDied()
    elseif event=="GROUP_ROSTER_UPDATE" then self:RefreshAllPartyHealthUnits(); self:RefreshEvents()
    elseif event=="UNIT_POWER_UPDATE" or event=="UNIT_MAXPOWER" then self:ProcessPlayerPowerUpdate(arg)
    elseif event=="UNIT_DISPLAYPOWER" then self:UpdateWatchedPowerTokens()
    elseif event=="UNIT_SPELLCAST_INTERRUPTED" then self:ProcessTargetCastInterrupted(arg)
    elseif event=="UNIT_TARGET" then self:ProcessUnitTargetChanged(unit)
    elseif event=="UNIT_AURA" then self:ProcessPlayerAuraUpdate(unit,arg)
    elseif not era and (event=="PLAYER_LEAVING_WORLD" or event=="PLAYER_LOGOUT") then self:StopHealthPulse()
    elseif not era and event=="VOICE_CHAT_TTS_PLAYBACK_FINISHED" then
        if self.queuedSounds[unit] then
            CombatAudioAlertManager:PlayCombatStateSound(self.queuedSounds[unit],cat.General)
            self.queuedSounds[unit]=nil
        end
    else
        for i,key in ipairs(starts) do
            if event==key then self:ProcessCastState(unit,id,i>1,cast.OnCastStart)
            elseif event==ends[i] then self:ProcessCastState(unit,id,i>1,cast.OnCastEnd) end
        end
    end
end
function m:OnLoad()
    self.lastUnitHealthPercent,self.lastUnitHealthAnnouncePercent={},{}
    self.lastPlayerPowerPercent,self.lastPlayerPowerAnnouncePercent={},{}
    self.partyHealthInfo={unitCount=0,unitInfo={}}
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
    self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    if not era then
        self.queuedSounds={}
        self:RegisterEvent("PLAYER_LEAVING_WORLD")
        self:RegisterEvent("PLAYER_LOGOUT")
        self:RegisterEvent("VOICE_CHAT_TTS_PLAYBACK_FINISHED")
    end
    local function defaults(_,group)
        if not group or group.name==ACCESSIBILITY_AUDIO_LABEL then self:RefreshEvents(); self:RefreshThrottles() end
    end
    EventRegistry:RegisterCallback("Settings.Defaulted",defaults)
    EventRegistry:RegisterCallback("Settings.CategoryDefaulted",defaults)
    local pending={}
    local categories={Resource1=cat.PlayerResource1,Resource2=cat.PlayerResource2,SayYourDebuffs=cat.PlayerDebuffs}
    for _,row in pairs(CombatAudioAlertConstants.CVars) do
        local key=row.name
        CVarCallbackRegistry:SetCVarCachable(key)
        local group=key:match("^CAA(.*)Voice$") or key:match("^CAA(.*)Volume$") or key=="CAASpeed" and ""
        local action
        if group then action=group=="PulsePlayerHealth" and "RefreshHealthPulseVolume" or "PlaySample"
        elseif key:find("Throttle$") then action="RefreshThrottles"
        elseif not key:find("Format") and not key:find("MinTime") and not key:find("MinDuration") and
            key~="CAAPartyHealthFrequency" and key~="CAATargetDeathBehavior" then action="RefreshEvents" end
        if action then
            CVarCallbackRegistry:RegisterCallback(key,function()
                if SettingsPanel:CheckIsSettingDefaults() then return end
                local function apply()
                    if action=="PlaySample" then self:PlaySample(categories[group] or cat[group] or cat.General)
                    else self[action](self) end
                end
                if group and not era then
                    if pending[action] then pending[action]:Cancel() end
                    pending[action]=C_Timer.NewTimer(.2,apply)
                else apply() end
            end)
        end
    end
end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            if target==mix and CombatAudioAlertManager and CombatAudioAlertManager[key]==target[key] then CombatAudioAlertManager[key]=fn end
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_audioalerts.lua"
            installed[#installed+1]=path
        end
    end
end
bind("CombatAudioAlertManagerMixin",m)
if not era then
    if CombatAudioAlertManager then CombatAudioAlertManager.queuedSounds=CombatAudioAlertManager.queuedSounds or {} end
    -- CooldownViewerSoundAlertData.lua, Forever 1.60.1.71346.
    local ids=Enum.CooldownViewerSound
    local sounds={
        [ids.AnimalsCat]={316401,CDMSND_ANIMALS_CAT},
        [ids.AnimalsChicken]={316406,CDMSND_ANIMALS_CHICKEN},
        [ids.AnimalsCow]={316407,CDMSND_ANIMALS_COW},
        [ids.AnimalsGnoll]={316409,CDMSND_ANIMALS_GNOLL},
        [ids.AnimalsGoat]={316715,CDMSND_ANIMALS_GOAT},
        [ids.AnimalsLion]={316411,CDMSND_ANIMALS_LION},
        [ids.AnimalsPanther]={316412,CDMSND_ANIMALS_PANTHER},
        [ids.AnimalsRattlesnake]={316413,CDMSND_ANIMALS_RATTLESNAKE},
        [ids.AnimalsSheep]={316414,CDMSND_ANIMALS_SHEEP},
        [ids.AnimalsWolf]={316415,CDMSND_ANIMALS_WOLF},
        [ids.DevicesBoatHorn]={316442,CDMSND_DEVICES_BOAT_HORN},
        [ids.DevicesAirHorn]={316436,CDMSND_DEVICES_AIR_HORN},
        [ids.DevicesBikeHorn]={316713,CDMSND_DEVICES_BIKE_HORN},
        [ids.DevicesCashRegister]={316446,CDMSND_DEVICES_CASH_REGISTER},
        [ids.DevicesJackpotBell]={316717,CDMSND_DEVICES_JACKPOT_BELL},
        [ids.DevicesJackpotCoins]={316718,CDMSND_DEVICES_JACKPOT_COINS},
        [ids.DevicesJackpotFail]={316719,CDMSND_DEVICES_JACKPOT_FAIL},
        [ids.DevicesRotaryPhoneDial]={316433,CDMSND_DEVICES_ROTARY_PHONE_DIAL},
        [ids.DevicesRotaryPhoneRing]={316492,CDMSND_DEVICES_ROTARY_PHONE_RING},
        [ids.DevicesStovePipe]={316425,CDMSND_DEVICES_STOVE_PIPE},
        [ids.DevicesTrashcanLid]={316430,CDMSND_DEVICES_TRASHCAN_LID},
        [ids.ImpactsAnvilStrike]={316528,CDMSND_IMPACTS_ANVIL_STRIKE},
        [ids.ImpactsBubbleSmash]={316419,CDMSND_IMPACTS_BUBBLE_SMASH},
        [ids.ImpactsLowThud]={316531,CDMSND_IMPACTS_LOW_THUD},
        [ids.ImpactsMetalClanks]={316532,CDMSND_IMPACTS_METAL_CLANKS},
        [ids.ImpactsMetalRattle]={316486,CDMSND_IMPACTS_METAL_RATTLE},
        [ids.ImpactsMetalScrape]={316484,CDMSND_IMPACTS_METAL_SCRAPE},
        [ids.ImpactsMetalWarble]={316536,CDMSND_IMPACTS_METAL_WARBLE},
        [ids.ImpactsPopClick]={316434,CDMSND_IMPACTS_POP_CLICK},
        [ids.ImpactsStrangeClang]={316453,CDMSND_IMPACTS_STRANGE_CLANG},
        [ids.ImpactsSwordScrape]={316535,CDMSND_IMPACTS_SWORD_SCRAPE},
        [ids.InstrumentsBellRing]={316493,CDMSND_INSTRUMENTS_BELL_RING},
        [ids.InstrumentsBellTrill]={316712,CDMSND_INSTRUMENTS_BELL_TRILL},
        [ids.InstrumentsBrass]={316722,CDMSND_INSTRUMENTS_BRASS},
        [ids.InstrumentsChimeAscending]={316447,CDMSND_INSTRUMENTS_CHIME_ASCENDING},
        [ids.InstrumentsGuitarChug]={316477,CDMSND_INSTRUMENTS_GUITAR_CHUG},
        [ids.InstrumentsGuitarPinch]={316482,CDMSND_INSTRUMENTS_GUITAR_PINCH},
        [ids.InstrumentsPitchPipeDistressed]={316509,CDMSND_INSTRUMENTS_PITCH_PIPE_DISTRESSED},
        [ids.InstrumentsPitchPipeNote]={316501,CDMSND_INSTRUMENTS_PITCH_PIPE_NOTE},
        [ids.InstrumentsSynthBig]={316540,CDMSND_INSTRUMENTS_SYNTH_BIG},
        [ids.InstrumentsSynthBuzz]={316476,CDMSND_INSTRUMENTS_SYNTH_BUZZ},
        [ids.InstrumentsSynthHigh]={316460,CDMSND_INSTRUMENTS_SYNTH_HIGH},
        [ids.InstrumentsWarhorn]={316723,CDMSND_INSTRUMENTS_WARHORN},
        [ids.ShortBellStrike]={353392,CDMSND_SHORT_BELL_STRIKE},
        [ids.ShortBellTree]={353387,CDMSND_SHORT_BELL_TREE},
        [ids.ShortBigPot]={353388,CDMSND_SHORT_BIG_POT},
        [ids.ShortBlades]={353389,CDMSND_SHORT_BLADES},
        [ids.ShortCoffeeMug]={353424,CDMSND_SHORT_COFFEE_MUG},
        [ids.ShortCowBell]={353393,CDMSND_SHORT_COW_BELL},
        [ids.ShortFingerSnap]={353395,CDMSND_SHORT_FINGER_SNAP},
        [ids.ShortGuitar]={353404,CDMSND_SHORT_GUITAR},
        [ids.ShortKalimba]={353405,CDMSND_SHORT_KALIMBA},
        [ids.ShortMetalBladeDrop]={353406,CDMSND_SHORT_METAL_BLADE_DROP},
        [ids.ShortMetalBladeOnRod]={353407,CDMSND_SHORT_METAL_BLADE_ON_ROD},
        [ids.ShortMetalImpact]={353408,CDMSND_SHORT_METAL_IMPACT},
        [ids.ShortMiniWoodXylophone]={353410,CDMSND_SHORT_MINI_WOOD_XYLOPHONE},
        [ids.ShortPaperCup]={353425,CDMSND_SHORT_PAPER_CUP},
        [ids.ShortSheetMetal]={353417,CDMSND_SHORT_SHEET_METAL},
        [ids.ShortStovePipe]={353419,CDMSND_SHORT_STOVE_PIPE},
        [ids.ShortStovePipeBlade]={353420,CDMSND_SHORT_STOVE_PIPE_BLADE},
        [ids.ShortSwordShing]={353421,CDMSND_SHORT_SWORD_SHING},
        [ids.ShortSynthBleep]={353402,CDMSND_SHORT_SYNTH_BLEEP},
        [ids.ShortSynthBlurp]={353400,CDMSND_SHORT_SYNTH_BLURP},
        [ids.ShortSynthError]={353397,CDMSND_SHORT_SYNTH_ERROR},
        [ids.ShortSynthHigh]={353399,CDMSND_SHORT_SYNTH_HIGH},
        [ids.ShortTriangle]={353423,CDMSND_SHORT_TRIANGLE},
        [ids.ShortWaterDrop]={353426,CDMSND_SHORT_WATER_DROP},
        [ids.ShortWineBottle]={353427,CDMSND_SHORT_WINE_BOTTLE},
        [ids.ShortWoodXylophone]={353428,CDMSND_SHORT_WOOD_XYLOPHONE},
        [ids.War2AbstractWhoosh]={316731,CDMSND_WAR2_ABSTRACT_WHOOSH},
        [ids.War2Choir]={316733,CDMSND_WAR2_CHOIR},
        [ids.War2Construction]={316735,CDMSND_WAR2_CONSTRUCTION},
        [ids.War2MagicChimes]={316736,CDMSND_WAR2_MAGIC_CHIMES},
        [ids.War2PigSqueal]={316745,CDMSND_WAR2_PIG_SQUEAL},
        [ids.War2Saws]={316738,CDMSND_WAR2_SAWS},
        [ids.War2Seal]={316746,CDMSND_WAR2_SEAL},
        [ids.War2Slow]={316748,CDMSND_WAR2_SLOW},
        [ids.War2Smith]={316749,CDMSND_WAR2_SMITH},
        [ids.War2SynthStinger]={316739,CDMSND_WAR2_SYNTH_STINGER},
        [ids.War2TrumpetRally]={316740,CDMSND_WAR2_TRUMPET_RALLY},
        [ids.War2ZippyMagic]={316737,CDMSND_WAR2_ZIPPY_MAGIC},
        [ids.War3Bell]={316773,CDMSND_WAR3_BELL},
        [ids.War3CrunchyBell]={316774,CDMSND_WAR3_CRUNCHY_BELL},
        [ids.War3DrumSplash]={316768,CDMSND_WAR3_DRUM_SPLASH},
        [ids.War3Error]={316775,CDMSND_WAR3_ERROR},
        [ids.War3Fanfare]={316769,CDMSND_WAR3_FANFARE},
        [ids.War3GateOpen]={316776,CDMSND_WAR3_GATE_OPEN},
        [ids.War3Gold]={316770,CDMSND_WAR3_GOLD},
        [ids.War3MagicShimmer]={316778,CDMSND_WAR3_MAGIC_SHIMMER},
        [ids.War3Ringout]={316771,CDMSND_WAR3_RINGOUT},
        [ids.War3Rooster]={316765,CDMSND_WAR3_ROOSTER},
        [ids.War3ShimmerBell]={316779,CDMSND_WAR3_SHIMMER_BELL},
        [ids.War3WolfHowl]={316766,CDMSND_WAR3_WOLF_HOWL},
    }
    bind("CooldownViewerUtil",{
        GetSoundTypeText=function(id) return sounds[id] and sounds[id][2] end,
        GetSoundTypeSoundKit=function(id) return sounds[id] and sounds[id][1] end,
    })
end
