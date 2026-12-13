-- Blizzard_TimeManager/Classic and Mainline plus Camelot overrides.
-- StopwatchTicker and the countdown APIs already use the fake frame clock.
local st,installed,era=...
if not rawget(_G,"TimeManagerFrame_OnLoad") then return end
local api={}
local state={military=false,localTime=false,hour=12,minute=0,am=true,message="",enabled=false}
local function bool(key,field,value)
    SetCVar(key,value and "1" or "0")
    state[field]=value
end
local function minutes()
    if state.localTime then
        local t=date("*t")
        return t.hour*60+t.min
    end
    local hour,minute=GetGameTime()
    return hour*60+minute
end
local function alarmTime() return GameTime_ComputeMinutes(state.hour,state.minute,state.military,state.am) end
local function saveTime() SetCVar("timeMgrAlarmTime",alarmTime()) end
local function sound(on)
    PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
end

if era then
    -- Blizzard_Minimap/Classic/GameTime_NoCalendar.lua
    function api.GameTimeFrame_Update(self)
        local hour,minute=GetGameTime()
        local time=hour*60+minute
        if self.timeOfDay==time then return end
        self.timeOfDay=time
        local x=(time<330 or time>=1260) and .5 or 0
        GameTimeTexture:SetTexCoord(x,x+50/128,0,50/64)
        if GameTooltip:IsOwned(self) then GameTimeFrame_UpdateTooltip(hour,minute) end
    end
    function api.GameTimeFrame_UpdateTooltip(_,hour,minute)
        if GetCVarBool("timeMgrUseMilitaryTime") then GameTooltip:SetText(format(TIME_TWENTYFOURHOURS,hour,minute))
        else
            local fmt=hour>=12 and TIME_TWELVEHOURPM or TIME_TWELVEHOURAM
            GameTooltip:SetText(format(fmt,(hour-1)%12+1,minute))
        end
    end
    function api.TimeManager_LoadUI() UIParentLoadAddOn("Blizzard_TimeManager") end
end

function api.TimeManager_Toggle()
    local f=TimeManagerFrame
    f:SetShown(not f:IsShown())
    if not era and InputUtil.IsGamepadUIEnabled() then
        if f:IsShown() then GamepadMode.FrameControlsManager:FrameShown(f)
        else GamepadMode.FrameControlsManager:FrameHidden(f) end
    end
end
function api.TimeManagerFrame_OnLoad(self)
    state.military=GetCVar("timeMgrUseMilitaryTime")=="1"
    state.localTime=GetCVar("timeMgrUseLocalTime")=="1"
    local total=tonumber(GetCVar("timeMgrAlarmTime"))
    local h=math.floor(total/60)
    state.minute=math.max(0,math.min(total-h*60,59))
    state.hour=math.max(0,math.min(h,23))
    if not state.military then
        state.am=state.hour<12
        state.hour=(state.hour-1)%12+1
    end
    state.message=GetCVar("timeMgrAlarmMessage")
    state.enabled=GetCVar("timeMgrAlarmEnabled")=="1"
    self:SetFrameLevel(self:GetFrameLevel()+2)
    ButtonFrameTemplate_HideButtonBar(self)
    TimeManager_Update()
end
function api.TimeManagerFrame_OnUpdate() TimeManager_UpdateTimeTicker() end
local function options(drop,field,tag,first,last,step)
    local width=era and 50 or 60
    drop:SetWidth(width)
    if era then drop.Text:SetJustifyH("LEFT") end
    local function selected(value) return state[field]==value end
    local function set(value)
        local previous=state[field]
        state[field]=value
        if previous~=value then TimeManager_StartCheckingAlarm() end
        saveTime()
    end
    drop:SetupMenu(function(_,root)
        root:SetTag(tag)
        for value=first,last,step do
            -- Client checks the global militaryTime for hour labels.
            local text=field=="minute" and format(TIMEMANAGER_MINUTE,value)
                or militaryTime and format(TIMEMANAGER_24HOUR,value) or value
            root:CreateRadio(text,selected,set,value)
        end
        root:SetMaximumWidth(width)
    end)
end
function api.TimeManagerFrame_SetupHourDropdown(self)
    options(self.AlarmTimeFrame.HourDropdown,"hour","MENU_TIME_MANAGER_HOUR",state.military and 0 or 1,state.military and 23 or 12,1)
end
function api.TimeManagerFrame_SetupMinuteDropdown(self)
    options(self.AlarmTimeFrame.MinuteDropdown,"minute","MENU_TIME_MANAGER_MINUTE",0,55,5)
end
function api.TimeManagerFrame_SetupAMPMDropdown(self)
    local drop=self.AlarmTimeFrame.AMPMDropdown
    local width=era and 60 or 65
    drop:SetWidth(width)
    if era then drop.Text:SetJustifyH("CENTER") end
    local function selected(am) return state.am==am end
    local function set(am) state.am=am; TimeManager_StartCheckingAlarm() end
    drop:SetupMenu(function(_,root)
        root:SetTag("MENU_TIME_MANAGER_AMPM")
        root:CreateRadio(TIMEMANAGER_AM,selected,set,true)
        root:CreateRadio(TIMEMANAGER_PM,selected,set,false)
        root:SetMaximumWidth(width)
    end)
end
function api.TimeManagerFrame_OnShow()
    TimeManager_Update()
    TimeManagerStopwatchCheck:SetChecked(StopwatchFrame:IsShown())
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    TimeManager_UpdateAlarmTime()
end
function api.TimeManagerFrame_OnHide() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end
function api.TimeManagerCloseButton_OnClick() TimeManagerFrame:Hide() end
function api.TimeManagerStopwatchCheck_OnClick(self)
    Stopwatch_Toggle()
    PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_QUIT)
end
function api.TimeManager_Update()
    TimeManager_UpdateTimeTicker()
    TimeManager_UpdateAlarmTime()
    TimeManagerAlarmMessageEditBox:SetText(state.message)
    TimeManagerAlarmEnabledButton:SetChecked(state.enabled)
    TimeManagerMilitaryTimeCheck:SetChecked(state.military)
    TimeManagerLocalTimeCheck:SetChecked(state.localTime)
end
function api.TimeManager_UpdateAlarmTime()
    TimeManagerFrame_SetupHourDropdown(TimeManagerFrame)
    TimeManagerFrame_SetupMinuteDropdown(TimeManagerFrame)
    TimeManagerFrame_SetupAMPMDropdown(TimeManagerFrame)
    TimeManagerFrame.AlarmTimeFrame.AMPMDropdown:SetShown(not state.military)
end
function api.TimeManager_UpdateTimeTicker() TimeManagerFrameTicker:SetText(GameTime_GetTime(false)) end
function api.TimeManagerAlarmMessageEditBox_OnEnterPressed(self) self:ClearFocus() end
function api.TimeManagerAlarmMessageEditBox_OnEscapePressed(self) self:ClearFocus() end
function api.TimeManagerAlarmMessageEditBox_OnEditFocusLost()
    SetCVar("timeMgrAlarmMessage",TimeManagerAlarmMessageEditBox:GetText())
    state.message=GetCVar("timeMgrAlarmMessage")
end
function api.TimeManagerAlarmEnabledButton_OnClick()
    bool("timeMgrAlarmEnabled","enabled",not state.enabled)
    sound(state.enabled)
    if state.enabled then TimeManager_StartCheckingAlarm()
    elseif TimeManagerClockButton.alarmFiring then TimeManager_TurnOffAlarm() end
end
function api.TimeManagerMilitaryTimeCheck_OnClick(self)
    TimeManager_ToggleTimeFormat()
    sound(self:GetChecked())
end
function api.TimeManager_ToggleTimeFormat()
    bool("timeMgrUseMilitaryTime","military",not state.military)
    if state.military then state.hour=GameTime_ComputeMilitaryTime(state.hour,state.am)
    else state.hour,state.am=GameTime_ComputeStandardTime(state.hour) end
    saveTime()
    TimeManager_UpdateAlarmTime()
    if CalendarFrame_UpdateTimeFormat then CalendarFrame_UpdateTimeFormat() end
end
function api.TimeManagerLocalTimeCheck_OnClick(self)
    TimeManager_ToggleLocalTime()
    TimeManager_StartCheckingAlarm()
    sound(self:GetChecked())
end
function api.TimeManager_ToggleLocalTime() bool("timeMgrUseLocalTime","localTime",not state.localTime) end
function api.TimeManagerClockButton_OnLoad(self)
    if era and CLOCK_Y_OVERRIDE then
        TimeManagerClockButton:SetPoint("CENTER",select(4,TimeManagerClockButton:GetPoint(1)),CLOCK_Y_OVERRIDE)
    end
    if CLOCK_TICKER_Y_OVERRIDE then
        TimeManagerClockTicker:SetPoint("CENTER",select(4,TimeManagerClockTicker:GetPoint(1)),CLOCK_TICKER_Y_OVERRIDE)
    end
    self:SetFrameLevel(self:GetFrameLevel()+2)
    TimeManagerClockButton_Update()
    if state.enabled then TimeManager_StartCheckingAlarm() end
    self:RegisterForClicks("AnyUp")
    self.onUpdate=TimeManagerClockButton_OnUpdate
    self.lastUpdate=GetTime()
    C_Timer.NewTicker(1,function()
        local now=GetTime()
        self:onUpdate(now-self.lastUpdate)
        self.lastUpdate=now
    end)
    if era then TimeManagerClockButton_UpdateShowClockSetting()
    else
        TimeManagerClockButton:ClearAllPoints()
        TimeManagerClockButton:SetPoint("RIGHT",MinimapCluster.ZoneTextButton,"RIGHT",-3,-1)
        TimeManagerClockButton:SetFrameLevel(11)
        TimeManagerClockTicker:ClearAllPoints()
        TimeManagerClockTicker:SetPoint("CENTER",3,0)
    end
end
function api.TimeManagerClockButton_UpdateShowClockSetting()
    local b=TimeManagerClockButton
    b.prevShown=GetCVar("showMinimapClock")=="1"
    if b.prevShown then b:Show() elseif not b.alarmFiring then b:Hide() end
end
function api.TimeManagerClockButton_Update()
    local text=GameTime_GetTime(false)
    if not era or text~=TimeManagerClockTicker:GetText() then TimeManagerClockTicker:SetText(text) end
end
function api.TimeManagerClockButton_OnEnter(self)
    GameTooltip:SetOwner(self,"ANCHOR_LEFT")
    self.onUpdate=TimeManagerClockButton_OnUpdateWithTooltip
end
function api.TimeManagerClockButton_OnLeave(self)
    GameTooltip:Hide()
    self.onUpdate=TimeManagerClockButton_OnUpdate
end
function api.TimeManagerClockButton_OnClick(self)
    if self.alarmFiring then
        PlaySound(SOUNDKIT.IG_MAINMENU_QUIT)
        TimeManager_TurnOffAlarm()
    else
        TimeManager_Toggle()
        if not era and InputUtil.IsGamepadUIEnabled() and GamepadHudMode:IsShown() then GamepadHudMode:Hide() end
    end
end
function api.TimeManagerClockButton_OnUpdate(self,elapsed)
    TimeManagerClockButton_Update()
    if self.checkAlarm and state.enabled then TimeManager_CheckAlarm(elapsed) end
end
function api.TimeManagerClockButton_OnUpdateWithTooltip(self,elapsed)
    TimeManagerClockButton_OnUpdate(self,elapsed)
    TimeManagerClockButton_UpdateTooltip()
end
function api.TimeManager_ShouldCheckAlarm() return TimeManagerClockButton.checkAlarm and state.enabled end
function api.TimeManager_StartCheckingAlarm()
    local b=TimeManagerClockButton
    b.checkAlarm=true
    b.warningTime=alarmTime()-2/60
    if b.warningTime<0 then b.warningTime=b.warningTime+1440
    elseif b.warningTime>1440 then b.warningTime=b.warningTime-1440 end
    b.checkAlarmWarning=true
    b.currentMinute=minutes()
    b.currentMinuteCounter=0
end
function api.TimeManager_CheckAlarm(elapsed)
    local current,target,b=minutes(),alarmTime(),TimeManagerClockButton
    if b.checkAlarmWarning then
        if b.currentMinute~=current then b.currentMinute,b.currentMinuteCounter=current,0 end
        if current+math.floor(b.currentMinuteCounter)*(1/60)==b.warningTime then TimeManager_FireAlarmWarning() end
        b.currentMinuteCounter=b.currentMinuteCounter+elapsed
    end
    if current==target then TimeManager_FireAlarm() end
end
function api.TimeManager_FireAlarmWarning()
    TimeManagerClockButton.checkAlarmWarning=false
    PlaySound(SOUNDKIT.ALARM_CLOCK_WARNING_1)
end
function api.TimeManager_FireAlarm()
    local b=TimeManagerClockButton
    b.alarmFiring,b.checkAlarm=true,false
    if state.message:find("%S") then
        local info=ChatTypeInfo.SYSTEM
        DEFAULT_CHAT_FRAME:AddMessage(state.message,info.r,info.g,info.b,info.id)
        if era then RaidNotice_AddMessage(RaidWarningFrame,state.message,ChatTypeInfo.RAID_WARNING)
        else RaidWarningUtil.AddMessage(state.message,ChatTypeInfo.RAID_WARNING) end
    end
    PlaySound(SOUNDKIT.ALARM_CLOCK_WARNING_2)
    UIFrameFlash(TimeManagerAlarmFiredTexture,.5,.5,-1)
    b.prevShown=b:IsShown()
    b:Show()
    if not era then
        UIFrameFlashStop(TimeManagerAlarmFiredTexture)
        TimeManagerAlarmFiredTexture:SetAlpha(1)
        TimeManagerAlarmFiredTexture:Hide()
        UIFrameFlash(TimeManagerClockTicker,.5,.5,-1)
    end
end
function api.TimeManager_TurnOffAlarm()
    UIFrameFlashStop(TimeManagerAlarmFiredTexture)
    if not TimeManagerClockButton.prevShown then TimeManagerClockButton:Hide() end
    TimeManagerClockButton.alarmFiring=false
    if not era then
        UIFrameFlashStop(TimeManagerClockTicker)
        TimeManagerClockTicker:SetAlpha(1)
        TimeManagerClockTicker:Show()
    end
end
function api.TimeManager_IsAlarmFiring() return TimeManagerClockButton.alarmFiring end
function api.TimeManagerClockButton_UpdateTooltip()
    GameTooltip:ClearLines()
    if TimeManagerClockButton.alarmFiring then
        if state.message:find("%S") then
            local c=HIGHLIGHT_FONT_COLOR
            GameTooltip:AddLine(state.message,c.r,c.g,c.b,true)
            GameTooltip:AddLine(" ")
        end
        GameTooltip:AddLine(TIMEMANAGER_ALARM_TOOLTIP_TURN_OFF)
    else
        GameTime_UpdateTooltip()
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(GAMETIME_TOOLTIP_TOGGLE_CLOCK)
    end
    GameTooltip:Show()
end

function api.Stopwatch_Toggle() StopwatchFrame:SetShown(not StopwatchFrame:IsShown()) end
function api.StopwatchCloseButton_OnClick()
    PlaySound(SOUNDKIT.IG_MAINMENU_QUIT)
    StopwatchFrame:Hide()
end
function api.StopwatchFrame_OnLoad(self)
    self:RegisterEvent("ADDON_LOADED")
    self:RegisterEvent("PLAYER_LOGOUT")
    self:RegisterForDrag("LeftButton")
    StopwatchTabFrame:SetAlpha(0)
    Stopwatch_Clear()
end
function api.StopwatchFrame_OnEvent(_,event,name)
    local f=StopwatchFrame
    if event=="ADDON_LOADED" and name=="Blizzard_TimeManager" then
        BlizzardStopwatchOptions=BlizzardStopwatchOptions or {}
        local p=BlizzardStopwatchOptions.position
        if p then
            f:ClearAllPoints()
            f:SetPoint("CENTER","UIParent","BOTTOMLEFT",p.x,p.y)
            f:SetUserPlaced(true)
        else f:SetPoint("TOPRIGHT","UIParent","TOPRIGHT",-250,-300) end
    elseif event=="PLAYER_LOGOUT" then
        if f:IsUserPlaced() then
            local p=BlizzardStopwatchOptions.position or {}
            p.x,p.y=f:GetCenter()
            BlizzardStopwatchOptions.position=p
            f:SetUserPlaced(false)
        else BlizzardStopwatchOptions.position=nil end
    end
end
function api.StopwatchFrame_OnUpdate(self)
    local over=self:IsMouseOver()
    if self.prevMouseIsOver and not over then
        UIFrameFadeOut(StopwatchTabFrame,CHAT_FRAME_FADE_TIME)
        self.prevMouseIsOver=false
    elseif not self.prevMouseIsOver and over then
        UIFrameFadeIn(StopwatchTabFrame,CHAT_FRAME_FADE_TIME)
        self.prevMouseIsOver=true
    end
end
function api.StopwatchFrame_OnShow() TimeManagerStopwatchCheck:SetChecked(true) end
function api.StopwatchFrame_OnHide(self)
    UIFrameFadeRemoveFrame(StopwatchTabFrame)
    StopwatchTabFrame:SetAlpha(0)
    self.prevMouseIsOver=false
    TimeManagerStopwatchCheck:SetChecked(false)
end
function api.StopwatchFrame_OnMouseDown(self) self:SetScript("OnUpdate",nil) end
function api.StopwatchFrame_OnMouseUp(self) self:SetScript("OnUpdate",StopwatchFrame_OnUpdate) end
function api.StopwatchFrame_OnDragStart(self) self:StartMoving() end
function api.StopwatchFrame_OnDragStop(self)
    StopwatchFrame_OnMouseUp(self)
    self:StopMovingOrSizing()
end
function api.StopwatchResetButton_OnClick() Stopwatch_Clear(); sound(false) end
function api.StopwatchPlayPauseButton_OnClick(self)
    if self.playing then Stopwatch_Pause(); sound(false)
    else Stopwatch_Play(); sound(true) end
end

-- Blizzard_ChatFrameBase/Shared/SlashCommands.lua
local function command(msg)
    if not C_AddOns.IsAddOnLoaded("Blizzard_TimeManager") then TimeManager_LoadUI() end
    if not StopwatchFrame then return end
    local token=msg:match("%S+")
    if not token then Stopwatch_Toggle(); return end
    StopwatchFrame:Show()
    token=token:lower()
    local function matches(prefix)
        local i=1
        while _G[prefix..i] do
            if _G[prefix..i]==token then return true end
            i=i+1
        end
    end
    if matches("SLASH_STOPWATCH_PARAM_PLAY") then Stopwatch_Play(); return end
    if matches("SLASH_STOPWATCH_PARAM_PAUSE") then Stopwatch_Pause(); return end
    if matches("SLASH_STOPWATCH_PARAM_STOP") then Stopwatch_Clear(); return end
    local h,m,s=msg:match("(%d+):(%d+):(%d+)")
    if not h then
        m,s=msg:match("(%d+):(%d+)")
        if not m then s=msg:match("(%d+)") end
    end
    Stopwatch_StartCountdown(tonumber(h),tonumber(m),tonumber(s))
end
local function bind(t,key,path,fn)
    -- Keep SavedVariables on the public client, not the source loader's private table.
    local public=path=="StopwatchFrame_OnEvent" and st.installedFrom[path]=="blizzard-ui"
    if public or st.generated[path] and t[key]==st.generated[path] then
        t[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_timecontrols.lua"
        installed[#installed+1]=path
    end
end
for key,fn in pairs(api) do bind(_G,key,key,fn) end
bind(SlashCmdList,"STOPWATCH","SlashCmdList.STOPWATCH",command)

-- Blizzard_TimeManager.xml is load-on-demand. Wire each group once, on
-- first use, so unrelated addons never allocate a clock or a repeating timer.
local watchReady,clockReady=false,false
local function scripts(name,events)
    local f=_G[name]
    for event in events:gmatch("%S+") do f:SetScript(event,_G[name.."_"..event]) end
end
local function watch()
    watchReady=true
    local f=StopwatchFrame
    f:Hide()
    f:SetSize(132,44)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    scripts("StopwatchFrame","OnEvent OnUpdate OnShow OnHide OnMouseDown OnMouseUp OnDragStart OnDragStop")
    for _,name in ipairs({"StopwatchCloseButton","StopwatchResetButton","StopwatchPlayPauseButton"}) do scripts(name,"OnClick") end
    StopwatchFrame_OnLoad(f)
    StopwatchFrame_OnEvent(f,"ADDON_LOADED","Blizzard_TimeManager")
    if not era then
        EventRegistry:RegisterForOnUpdate(f,function(_,elapsed)
            if not StopwatchTicker:IsVisible() and Stopwatch_IsPlaying() then StopwatchTicker_OnUpdate(StopwatchTicker,elapsed) end
        end)
    end
end
local function clock()
    clockReady=true
    local f=TimeManagerFrame
    f:Hide()
    local controls=TimeManagerAlarmTimeFrame
    for _,key in ipairs({"HourDropdown","MinuteDropdown","AMPMDropdown"}) do
        controls[key]=CreateFrame("DropdownButton",nil,controls,"WowStyle1DropdownTemplate")
    end
    f.AlarmTimeFrame=controls
    scripts("TimeManagerFrame","OnShow OnHide OnUpdate")
    scripts("TimeManagerClockButton","OnClick OnEnter OnLeave")
    if era then scripts("TimeManagerClockButton","OnUpdate") end
    scripts("TimeManagerAlarmMessageEditBox","OnEnterPressed OnEscapePressed OnEditFocusLost")
    TimeManagerAlarmMessageEditBox:SetMaxLetters(32)
    TimeManagerFrameCloseButton:SetScript("OnClick",TimeManagerCloseButton_OnClick)
    for _,name in ipairs({"TimeManagerStopwatchCheck","TimeManagerAlarmEnabledButton","TimeManagerLocalTimeCheck","TimeManagerMilitaryTimeCheck"}) do
        _G[name]:SetScript("PreClick",function(b) b:SetChecked(not b:GetChecked()) end)
        scripts(name,"OnClick")
    end
    TimeManagerAlarmFiredTexture:Hide()
    TimeManagerFrame_OnLoad(f)
    TimeManagerClockButton_OnLoad(TimeManagerClockButton)
    if not era then
        EventRegistry:RegisterForOnUpdate(TimeManagerClockButton,function(_,elapsed)
            if not TimeManagerClockButton:IsVisible() and TimeManager_ShouldCheckAlarm() then TimeManager_CheckAlarm(elapsed) end
        end)
    end
end
function st.setupTimeControls(name)
    if name:match("^Stopwatch") then
        if not watchReady then watch() end
    elseif not clockReady then clock() end
end
