-- Blizzard_CombatLogBase/CombatLogUtil.lua, Blizzard_DeprecatedCombatLog
-- and the Classic/Mainline Blizzard_CombatLog.lua UI callbacks.
local st,installed,era=...
if not rawget(_G,"CombatLogUtil") then return end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_combatlogutil.lua"
            installed[#installed+1]=path
        end
    end
end
local u,global={},{}
local gray,highlight=CreateColor(.5,.5,.5,1),{}
function u.WrapTextInColor(text,c)
    return ("|cff%02x%02x%02x%s|r"):format(c.r*255,c.g*255,c.b*255,text)
end
function u.GetColorByEventType(event,settings) return settings.colors.eventColoring[event] or gray end
function u.GetColorByUnitType(flags,settings)
    for mask,color in pairs(settings.colors.unitColoring) do
        if C_CombatLog.DoesObjectMatchFilter(flags,mask) then return color end
    end
    return gray
end
function u.GetColorBySchool(school,settings)
    if not school then return settings.colors.schoolColoring.default end
    return settings.colors.schoolColoring[school] or settings.colors.defaults.spell
end
function u.HighlightColor(c)
    highlight.r,highlight.g,highlight.b=math.min(c.r*1.5,1),math.min(c.g*1.5,1),math.min(c.b*1.5,1)
    highlight.a=c.a
    return highlight
end
local icons,braces={},{}
for i=1,8 do
    local flag=Enum.CombatLogObjectTarget["Raidtarget"..i]
    icons[flag]="|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_"..i..".blp:0|t"
    local label=_G["RAID_TARGET_"..i]
    if label then braces[flag]="{"..label:lower().."}" end
end
function u.GetRaidTargetIcon(flag) return icons[flag] end
function u.GetRaidTargetBraceCode(flag) return braces[flag] or "" end
function u.GetUnitIcon(flags,direction)
    local flag=bit.band(flags,Constants.CombatLogObjectTargetMasks.COMBATLOG_OBJECT_RAID_TARGET_MASK)
    if not icons[flag] then return "" end
    return (direction=="source" and TEXT_MODE_A_STRING_SOURCE_ICON or TEXT_MODE_A_STRING_DEST_ICON):format(flag,icons[flag])
end
function u.GetPowerTypeString(power,amount,alternate)
    if not power then return "" end
    if power==Enum.PowerType.Alternate and alternate then
        local _,_,cost=GetUnitPowerBarStringsByID(alternate)
        return cost
    end
    return COMBAT_LOG_POWER_TYPE_STRINGS[power]
end
function u.GetSpellSchoolString(school)
    if not school or school==COMBAT_LOG_SCHOOL_MASK_NONE then return STRING_SCHOOL_UNKNOWN end
    return C_Spell.GetSchoolString(school) or STRING_SCHOOL_UNKNOWN
end
function u.GenerateDamageResultString(resist,block,absorb,crit,glance,crush,overheal,textMode,spell,overkill,overenergize)
    local parts={}
    local function amount(pattern,n) parts[#parts+1]=pattern:format(BreakUpLargeNumbers(n)) end
    if resist then amount(resist<0 and TEXT_MODE_A_STRING_RESULT_VULNERABILITY or TEXT_MODE_A_STRING_RESULT_RESIST,math.abs(resist)) end
    if block then amount(TEXT_MODE_A_STRING_RESULT_BLOCK,block) end
    if absorb and absorb>0 then amount(TEXT_MODE_A_STRING_RESULT_ABSORB,absorb) end
    if glance then parts[#parts+1]=TEXT_MODE_A_STRING_RESULT_GLANCING end
    if crush then parts[#parts+1]=TEXT_MODE_A_STRING_RESULT_CRUSHING end
    if overheal and overheal>0 then amount(TEXT_MODE_A_STRING_RESULT_OVERHEALING,overheal) end
    if overkill and overkill>0 then amount(TEXT_MODE_A_STRING_RESULT_OVERKILLING,overkill) end
    if overenergize and overenergize>0 then amount(TEXT_MODE_A_STRING_RESULT_OVERENERGIZE,overenergize) end
    if crit then parts[#parts+1]=spell and TEXT_MODE_A_STRING_RESULT_CRITICAL_SPELL or TEXT_MODE_A_STRING_RESULT_CRITICAL end
    return #parts>0 and table.concat(parts," ") or nil
end
bind("CombatLogUtil",u)
global.Blizzard_CombatLog_BitToBraceCode=CombatLogUtil.GetRaidTargetBraceCode
global.CombatLog_Color_HighlightColorArray=CombatLogUtil.HighlightColor
global.CombatLog_String_DamageResultString=CombatLogUtil.GenerateDamageResultString
global.CombatLog_String_GetIcon=CombatLogUtil.GetUnitIcon
global.CombatLog_String_PowerType=CombatLogUtil.GetPowerTypeString
global.CombatLog_String_SchoolString=CombatLogUtil.GetSpellSchoolString
local function byte(n) return math.floor(math.min(1,n)*255) end
function global.CombatLog_Color_FloatToText(r,g,b,a)
    if type(r)=="table" then r,g,b,a=r.r,r.g,r.b,r.a end
    return ("%.2x%.2x%.2x%.2x"):format(byte(a or 1),byte(r),byte(g),byte(b))
end
for _,suffix in ipairs({"EventType","UnitType","School"}) do
    local array="CombatLog_Color_ColorArrayBy"..suffix
    global[array]=function(key,settings)
        return CombatLogUtil["GetColorBy"..suffix](key,settings or Blizzard_CombatLog_CurrentSettings)
    end
    global["CombatLog_Color_ColorStringBy"..suffix]=function(...)
        return CombatLog_Color_FloatToText(_G[array](...))
    end
end
bind("SlashCmdList",{COMBATLOG=function()
    local info,on=ChatTypeInfo.SYSTEM,not LoggingCombat()
    LoggingCombat(on)
    DEFAULT_CHAT_FRAME:AddMessage(on and COMBATLOGENABLED or COMBATLOGDISABLED,info.r,info.g,info.b,info.id)
end})
function global.CombatLog_LoadUI()
    if era then UIParentLoadAddOn("Blizzard_CombatLog") else return LoadAddOnWithErrorHandling("Blizzard_CombatLog") end
end
function global.Blizzard_CombatLog_GenerateFullEventList()
    local result={}
    for key in pairs(COMBATLOG_EVENT_LIST) do result[key]=true end
    return result
end
function global.Blizzard_CombatLog_GenerateFullFlagList(value)
    local result={}
    for flag in pairs(COMBATLOG_FLAG_LIST) do result[flag]=value end
    return result
end
function global.Blizzard_CombatLog_InitializeFilters(settings) settings.filters={{eventList={}}} end
function global.Blizzard_CombatLog_HasEvent(settings,...)
    settings.filters=settings.filters or {}
    for _,filter in pairs(settings.filters) do
        for i=1,select("#",...) do
            if filter.eventList and filter.eventList[select(i,...)]==true then return true end
        end
    end
end
function global.Blizzard_CombatLog_EnableEvent(settings,...)
    if not settings.filters then settings.filters=Blizzard_CombatLog_InitializeFilters(settings) end
    for _,filter in pairs(settings.filters) do
        filter.eventList=filter.eventList or {}
        for i=1,select("#",...) do filter.eventList[select(i,...)]=true end
    end
end
function global.Blizzard_CombatLog_DisableEvent(settings,...)
    settings.filters=settings.filters or {}
    for _,filter in pairs(settings.filters) do
        if filter.eventList then
            for i=1,select("#",...) do filter.eventList[select(i,...)]=false end
        end
    end
end
function global.Blizzard_CombatLog_RefreshGlobalLinks()
    Blizzard_CombatLog_CurrentSettings=Blizzard_CombatLog_Filters.filters[Blizzard_CombatLog_Filters.currentFilter]
end

-- Nested color arrays and the two stock filter profiles are truncated in
-- the census. Restore the values from CombatLogColors and Blizzard_CombatLog.
local function rgb(r,g,b) return {r=r,g=g,b=b,a=1} end
local colors=COMBATLOG_DEFAULT_COLORS
colors.unitColoring={
    [COMBATLOG_FILTER_MINE]=rgb(.7,.7,.7),[COMBATLOG_FILTER_MY_PET]=rgb(.7,.7,.7),
    [COMBATLOG_FILTER_FRIENDLY_UNITS]=rgb(.34,.64,1),[COMBATLOG_FILTER_HOSTILE_UNITS]=rgb(.75,.05,.05),
    [COMBATLOG_FILTER_HOSTILE_PLAYERS]=rgb(.75,.05,.05),[COMBATLOG_FILTER_NEUTRAL_UNITS]=rgb(.75,.05,.05),
    [COMBATLOG_FILTER_UNKNOWN_UNITS]=rgb(.75,.75,.75),
}
colors.schoolColoring={[0]=rgb(1,1,1),[1]=rgb(1,1,0),[2]=rgb(1,.9,.5),[4]=rgb(1,.5,0),
    [8]=rgb(.3,1,.3),[16]=rgb(.5,1,1),[32]=rgb(.5,.5,1),[64]=rgb(1,.5,1)}
colors.defaults={spell=rgb(1,1,1),damage=rgb(1,1,0)}
local function profile(name,tooltip,source,dest)
    return {name=name,tooltip=tooltip,hasQuickButton=true,quickButtonName=name,quickButtonDisplay={solo=true,party=true,raid=true},
        settings=CopyTable(COMBATLOG_DEFAULT_SETTINGS),colors=CopyTable(colors),filters={source,dest}}
end
local function eventSet(names)
    local result={}
    for key in names:gmatch("%S+") do result[key]=true end
    return result
end
local common="SWING_DAMAGE RANGE_DAMAGE SPELL_DAMAGE SPELL_HEAL SPELL_PERIODIC_DAMAGE SPELL_PERIODIC_HEAL DAMAGE_SPLIT UNIT_DESTROYED UNIT_DISSIPATES"
local outgoing=eventSet(common.." PARTY_KILL")
for key in pairs(eventSet([[ENVIRONMENTAL_DAMAGE SWING_MISSED RANGE_MISSED SPELL_MISSED SPELL_DRAIN SPELL_LEECH
    SPELL_INSTAKILL SPELL_INTERRUPT SPELL_EXTRA_ATTACKS SPELL_AURA_APPLIED SPELL_AURA_APPLIED_DOSE SPELL_AURA_REMOVED
    SPELL_AURA_REMOVED_DOSE SPELL_AURA_BROKEN SPELL_AURA_BROKEN_SPELL SPELL_AURA_REFRESH SPELL_DISPEL SPELL_STOLEN
    ENCHANT_APPLIED ENCHANT_REMOVED SPELL_PERIODIC_MISSED SPELL_PERIODIC_DRAIN SPELL_PERIODIC_LEECH SPELL_DISPEL_FAILED UNIT_DIED]])) do
    outgoing[key]=false
end
outgoing.SPELL_ENERGIZE,outgoing.SPELL_PERIODIC_ENERGIZE=era,era
local incoming=eventSet([[SWING_DAMAGE SWING_MISSED RANGE_DAMAGE RANGE_MISSED SPELL_MISSED SPELL_DAMAGE SPELL_HEAL
    SPELL_ENERGIZE SPELL_DRAIN SPELL_LEECH SPELL_INSTAKILL SPELL_INTERRUPT SPELL_EXTRA_ATTACKS SPELL_DISPEL SPELL_STOLEN
    ENCHANT_APPLIED ENCHANT_REMOVED SPELL_DISPEL_FAILED DAMAGE_SPLIT PARTY_KILL UNIT_DIED UNIT_DESTROYED UNIT_DISSIPATES]])
if era then
    outgoing.UNIT_LOYALTY,outgoing.SPELL_DURABILITY_DAMAGE,outgoing.SPELL_DURABILITY_DAMAGE_ALL=false,false,false
    incoming.SPELL_DURABILITY_DAMAGE,incoming.SPELL_DURABILITY_DAMAGE_ALL=true,true
else
    outgoing.SPELL_EMPOWER_START,outgoing.SPELL_EMPOWER_END,outgoing.SPELL_EMPOWER_INTERRUPT=false,false,false
end
Blizzard_CombatLog_Filter_Defaults.filters={
    profile(QUICKBUTTON_NAME_MY_ACTIONS,QUICKBUTTON_NAME_MY_ACTIONS_TOOLTIP,
        {eventList=outgoing,sourceFlags={[COMBATLOG_FILTER_MINE]=true}},
        {eventList=incoming,destFlags={[COMBATLOG_FILTER_MINE]=false,[COMBATLOG_FILTER_MY_PET]=false}}),
    profile(QUICKBUTTON_NAME_ME,QUICKBUTTON_NAME_ME_TOOLTIP,
        {eventList=eventSet(common.." ENVIRONMENTAL_DAMAGE UNIT_DIED"),sourceFlags=global.Blizzard_CombatLog_GenerateFullFlagList(false)},
        {eventList=global.Blizzard_CombatLog_GenerateFullEventList(),destFlags={[COMBATLOG_FILTER_MINE]=true,[COMBATLOG_FILTER_MY_PET]=false}}),
}
Blizzard_CombatLog_Filters=Blizzard_CombatLog_Filter_Defaults
Blizzard_CombatLog_CurrentSettings=Blizzard_CombatLog_Filters.filters[1]
Blizzard_CombatLog_PreviousSettings=Blizzard_CombatLog_CurrentSettings

-- The census gives COMBATLOG a separate name, but both clients alias ChatFrame2.
-- Keep its chat observer and add scrolling history only when the log is used.
COMBATLOG=ChatFrame2
local function log()
    local f=COMBATLOG
    if f==ChatFrame2 and not rawget(f,"historyBuffer") then
        local m,write=ScrollingMessageFrameMixin,f.AddMessage
        for _,key in ipairs({"GetNumMessages","GetMessageInfo","GetMaxLines","SetMaxLines","Clear","BackFillMessage",
            "MarkDisplayDirty","PackageEntry","UnpackageEntry","GetScrollOffset","SetScrollOffset","GetMaxScrollRange","GetNumVisibleLines"}) do
            f[key]=m[key]
        end
        f.historyBuffer=CreateCircularBuffer(C_CombatLog.GetMessageLimit())
        f.scrollOffset,f.visibleLines=0,{}
        function f:AddMessage(...)
            m.AddMessage(self,...)
            write(self,...)
        end
    end
    return f
end
local bar=CombatLogQuickButtonFrame_CustomProgressBar
if era then
    local function mask(flags)
        if not flags then return end
        local result=0
        for key,enabled in pairs(flags) do
            if type(key)=="string" then return key end
            if enabled then result=bit.bor(result,key) end
        end
        return result
    end
    function global.Blizzard_CombatLog_ApplyFilters(config)
        if not config then return end
        C_CombatLog.ClearEventFilters()
        for _,filter in pairs(config.filters) do
            local events
            for name,on in pairs(config.filters[1].eventList or {}) do
                if on==true then events=events and events..","..name or name end
            end
            local src,dst=mask(filter.sourceFlags),mask(filter.destFlags)
            if type(src)=="string" and dst==0 then dst=nil end
            if type(dst)=="string" and src==0 then src=nil end
            if src==0 or dst==0 then C_CombatLog.AddEventFilter("",COMBATLOG_FILTER_MINE,nil)
            else C_CombatLog.AddEventFilter(events,src,dst) end
        end
    end
    function global.CombatLog_AddEvent(...)
        local text,r,g,b,a=CombatLog_OnEvent(Blizzard_CombatLog_CurrentSettings,...)
        if text then log():AddMessage(text,r,g,b,a) end
    end
    function global.Blizzard_CombatLog_RefilterUpdate()
        local valid,count=C_CombatLog.GetCurrentEntryInfo(),0
        while valid and count<COMBATLOG_LIMIT_PER_FRAME do
            local text,r,g,b=CombatLog_OnEvent(Blizzard_CombatLog_CurrentSettings,C_CombatLog.GetCurrentEntryInfo())
            if text then log():BackFillMessage(text,r,g,b) end
            valid=C_CombatLog.SeekToPreviousEntry()
            count=count+1
        end
        bar:SetValue(bar:GetValue()+count)
        if not valid or bar:GetValue()>=C_CombatLog.GetMessageLimit() then
            CombatLogUpdateFrame.refiltering=false
            CombatLogUpdateFrame:SetScript("OnUpdate",nil)
            bar:Hide()
        end
    end
    function global.Blizzard_CombatLog_Refilter()
        local limit=C_CombatLog.GetMessageLimit()
        log():SetMaxLines(limit)
        local count=math.max(1,math.min(C_CombatLog.GetEntryCount(),limit))
        C_CombatLog.SeekToNewestEntry()
        log():Clear()
        bar:SetMinMaxValues(0,count)
        bar:SetValue(0)
        bar:Show()
        CombatLogUpdateFrame.refiltering=true
        CombatLogUpdateFrame:SetScript("OnUpdate",Blizzard_CombatLog_RefilterUpdate)
        Blizzard_CombatLog_RefilterUpdate()
    end
else
    local driver={}
    function driver:OnLoad()
        for _,suffix in ipairs({"Started","Update","Finished"}) do
            local key="OnCombatLogRefilter"..suffix
            EventRegistry:RegisterCallback(key,self[key],self)
        end
        self:RegisterEvent("COMBAT_LOG_MESSAGE")
        self:RegisterEvent("COMBAT_LOG_MESSAGE_LIMIT_CHANGED")
        self:RegisterEvent("COMBAT_LOG_ENTRIES_CLEARED")
    end
    function driver:OnEvent(event,...)
        if event=="COMBAT_LOG_MESSAGE" then self:OnCombatLogMessage(...)
        elseif event=="COMBAT_LOG_MESSAGE_LIMIT_CHANGED" then self:OnCombatLogMessageLimitChanged(...)
        elseif event=="COMBAT_LOG_ENTRIES_CLEARED" then self:OnCombatLogEntriesCleared() end
    end
    function driver:OnCombatLogMessage(text,r,g,b,order)
        if order==Enum.CombatLogMessageOrder.Oldest then log():BackFillMessage(text,r,g,b)
        else log():AddMessage(text,r,g,b) end
    end
    function driver:OnCombatLogRefilterStarted()
        log():Clear()
        bar:SetMinMaxValues(0,1)
        bar:SetValue(0)
        bar:Show()
    end
    function driver:OnCombatLogRefilterUpdate(progress) bar:SetValue(progress) end
    function driver:OnCombatLogRefilterFinished() bar:Hide() end
    function driver:OnCombatLogMessageLimitChanged(limit) log():SetMaxLines(limit) end
    function driver:OnCombatLogEntriesCleared() log():Clear() end
    bind("CombatLogDriverMixin",driver)
    Mixin(CombatLogDriverFrame,CombatLogDriverMixin)
    CombatLogDriverFrame:OnLoad()
    CombatLogDriverFrame:SetScript("OnEvent",CombatLogDriverFrame.OnEvent)
end
function global.ShowQuickButton(filter)
    if not filter.hasQuickButton then return false end
    if IsInRaid() then return filter.quickButtonDisplay.raid end
    if IsInGroup() then return filter.quickButtonDisplay.party end
    return filter.quickButtonDisplay.solo
end
local function selectFilter(self) Blizzard_CombatLog_QuickButton_OnClick(self:GetID()) end
function global.Blizzard_CombatLog_Update_QuickButtons()
    local left,right=COMBATLOG:GetLeft(),COMBATLOG:GetRight()
    local maxWidth=(left and right and right-left or COMBATLOG:GetWidth())-31
    local base="CombatLogQuickButtonFrameButton"
    local index,total,overflow=1,0,false
    for id,filter in ipairs(Blizzard_CombatLog_Filters.filters) do
        local b=_G[base..index]
        filter.onQuickBar=false
        if not overflow and ShowQuickButton(filter) then
            b=b or CreateFrame("Button",base..index,CombatLogQuickButtonFrame_Custom,"CombatLogQuickButtonTemplate")
            b:SetText(filter.name)
            local width=b:GetTextWidth()+13
            total=total+width
            if total<=maxWidth then
                b:SetWidth(width)
                b:SetID(id)
                if not b:GetScript("OnClick") then b:SetScript("OnClick",selectFilter) end
                b:Show()
                b.tooltip=filter.tooltip
                if index>1 then b:SetPoint("LEFT",_G[base..(index-1)],"RIGHT",3,0)
                else b:SetPoint("LEFT",CombatLogQuickButtonFrame_Custom,"LEFT",3,0) end
                if id==Blizzard_CombatLog_Filters.currentFilter and Blizzard_CombatLog_CurrentSettings and not Blizzard_CombatLog_CurrentSettings.isTemp then
                    b:LockHighlight()
                else b:UnlockHighlight() end
                filter.onQuickBar=true
            else overflow=true b:Hide() end
            index=index+1
        elseif b then b:Hide() end
    end
    while _G[base..index] do _G[base..index]:Hide() index=index+1 end
    CombatLogQuickButtonFrame_CustomAdditionalFilterButton:SetShown(overflow)
end
local function apply()
    if era then Blizzard_CombatLog_ApplyFilters(Blizzard_CombatLog_CurrentSettings)
    else C_CombatLog.ApplyFilterSettings(Blizzard_CombatLog_CurrentSettings) end
end
local function refilter()
    if era then Blizzard_CombatLog_Refilter() else C_CombatLog.RefilterEntries() end
end
function global.Blizzard_CombatLog_QuickButton_OnClick(id)
    Blizzard_CombatLog_Filters.currentFilter=id
    Blizzard_CombatLog_RefreshGlobalLinks()
    apply()
    if Blizzard_CombatLog_CurrentSettings.settings.showHistory then refilter() end
    Blizzard_CombatLog_Update_QuickButtons()
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end
function global.Blizzard_CombatLog_SpellMenuClick(action,_,spell,event)
    if action=="HIDE" then
        for _,f in pairs(Blizzard_CombatLog_CurrentSettings.filters) do
            if type(f.eventList)~="table" then f.eventList=Blizzard_CombatLog_GenerateFullEventList() end
            f.eventList[event]=false
        end
    elseif action=="LINK" then
        local link=(era and GetSpellLink or C_Spell.GetSpellLink)(spell)
        if ChatFrameUtil.GetActiveWindow() then ChatFrameUtil.InsertLink(link) else ChatFrameUtil.OpenChat(link) end
        return
    end
    apply()
    refilter()
end
local function filterAction(action,id,unit)
    local prev=Blizzard_CombatLog_CurrentSettings
    if action=="REVERT" then
        Blizzard_CombatLog_CurrentSettings=Blizzard_CombatLog_PreviousSettings
        Blizzard_CombatLog_PreviousSettings=prev
        apply()
    elseif action=="RESET" then
        Blizzard_CombatLog_PreviousSettings=prev
        Blizzard_CombatLog_CurrentSettings=Blizzard_CombatLog_Filters.filters[id or Blizzard_CombatLog_Filters.currentFilter]
        if not id then apply() end
    else
        Blizzard_CombatLog_PreviousSettings=prev
        local temp=Mixin({},id and Blizzard_CombatLog_Filters.filters[id] or prev)
        Blizzard_CombatLog_CurrentSettings=temp
        local filters={}
        temp.filters=filters
        if action=="EVERYTHING" then
            if id and C_CombatLog.AddEventFilter then C_CombatLog.AddEventFilter(nil,nil,nil) end
            filters[1]={}
        elseif not id then
            if action=="INCOMING" or action=="BOTH" then filters[1]={destFlags={[unit]=true}} end
            if action=="OUTGOING" or action=="BOTH" then filters[#filters+1]={sourceFlags={[unit]=true}} end
            if action=="OUTGOING_ME" then filters[1]={sourceFlags={[unit]=true},destFlags={[COMBATLOG_FILTER_MINE]=true}} end
        end
        local events=Blizzard_CombatLog_GenerateFullEventList()
        for _,f in ipairs(filters) do f.eventList=events end
        apply()
        if not id then temp.isTemp=true Blizzard_CombatLog_Update_QuickButtons() end
    end
    refilter()
end
function global.Blizzard_CombatLog_UnitMenuClick(action,_,guid,flags)
    if action=="SAVE" then StaticPopup_Show("COPY_COMBAT_FILTER",nil,nil,Blizzard_CombatLog_CurrentSettings) return end
    filterAction(action,nil,flags or guid)
end
function global.Blizzard_CombatLog_QuickButtonRightClick(action,id) filterAction(action,id) end
function global.Blizzard_CombatLog_QuickButtonFrame_OnEvent(self,event,addon)
    if event~="ADDON_LOADED" or addon~="Blizzard_CombatLog" then return end
    Blizzard_CombatLog_CurrentSettings=Blizzard_CombatLog_Filters.filters[1]
    Blizzard_CombatLog_QuickButton_OnClick(Blizzard_CombatLog_Filters.currentFilter)
    refilter()
    Blizzard_CombatLog_Update_QuickButtons()
    if COMBATLOG.isDocked and SELECTED_CHAT_FRAME==ChatFrame1 then self:Hide() end
end
function global.Blizzard_CombatLog_QuickButtonFrame_OnLoad(self)
    self:RegisterEvent("ADDON_LOADED")
    self:SetScript("OnEvent",Blizzard_CombatLog_QuickButtonFrame_OnEvent)
    local quick=CombatLogQuickButtonFrame_Custom
    COMBATLOG.CombatLogQuickButtonFrame=quick
    quick:SetParent(_G[COMBATLOG:GetName().."Tab"])
    if not era then quick:SetFrameStrata("MEDIUM") end
    quick:ClearAllPoints()
    local y=era and 0 or 3
    local scroll=rawget(COMBATLOG,"ScrollBar")
    quick:SetPoint("BOTTOMLEFT",COMBATLOG,"TOPLEFT",0,y)
    quick:SetPoint("BOTTOMRIGHT",COMBATLOG,"TOPRIGHT",scroll and scroll:GetWidth() or 0,y)
    bar:Hide()
    if era then
        local previous=COMBATLOG:GetScript("OnEvent")
        COMBATLOG:RegisterEvent("COMBAT_LOG_EVENT")
        COMBATLOG:SetScript("OnEvent",function(frame,event,...)
            if event=="COMBAT_LOG_EVENT" then CombatLog_AddEvent(C_CombatLog.GetCurrentEventInfo())
            elseif previous then previous(frame,event,...) end
        end)
    end
    local show,hide=COMBATLOG:GetScript("OnShow"),COMBATLOG:GetScript("OnHide")
    COMBATLOG:SetScript("OnShow",function(frame)
        quick:Show()
        C_CombatLog.SetFilteredEventsEnabled(true)
        Blizzard_CombatLog_QuickButton_OnClick(Blizzard_CombatLog_Filters.currentFilter)
        if show then show(frame) end
    end)
    COMBATLOG:SetScript("OnHide",function(frame)
        quick:Hide()
        C_CombatLog.SetFilteredEventsEnabled(false)
        if hide then hide(frame) end
    end)
    if COMBATLOG:IsShown() then C_CombatLog.SetFilteredEventsEnabled(true) end
    FCF_SetButtonSide(COMBATLOG,COMBATLOG.buttonSide,true)
    if era then FloatingChatFrame_UpdateBackgroundAnchors(COMBATLOG) else FCF_DockUpdate() end
end
bind(nil,global)
