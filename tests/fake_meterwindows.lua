-- Forever Blizzard_DamageMeter. The session and spell providers consume the
-- same encounter data as addons calling C_DamageMeter directly.
local st,installed,era=...
if era or not rawget(_G,"DamageMeterMixin") then return end
local M,S,D={},{},{}
local function bind(name,methods)
    local target=_G[name]
    for k,fn in pairs(methods) do
        local path=name.."."..k
        if st.generated[path] and target[k]==st.generated[path] then
            target[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_meterwindows.lua"
            installed[#installed+1]=path
        end
    end
end
local function getters(t,fields)
    for key,field in pairs(fields) do t[key]=function(self) return self[field] end end
end
for _,t in ipairs({M,S,D}) do
    getters(t,{GetSessionType="sessionType",GetSessionID="sessionID"})
end
getters(M,{GetWindowDataList="windowDataList",IsEditing="isEditing"})
getters(S,{GetDamageMeterTypeDropdown="DamageMeterTypeDropdown",GetSessionDropdown="SessionDropdown",
    GetMinimizeButton="MinimizeButton",GetMinimizeContainer="MinimizeContainer",GetSettingsDropdown="SettingsDropdown",
    GetHeader="Header",GetSessionTimerFontString="SessionTimer",GetDamageMeterOwner="damageMeterOwner",
    GetSessionWindowIndex="sessionWindowIndex",IsLocked="isLocked",IsNonInteractive="isNonInteractive",
    IsMinimized="isMinimized",IsEditing="isEditing"})
getters(D,{GetScrollBox="ScrollBox",GetScrollBar="ScrollBar",GetResizeButton="ResizeButton",
    GetBackground="Background",GetCloseButton="CloseButton",GetTotalAmount="totalAmount",IsSticky="isSticky"})
for name,field in pairs({SourceWindow="SourceWindow",ScrollBox="ScrollBox",ScrollBar="ScrollBar",LocalPlayerEntry="LocalPlayerEntry",
    ResizeButton="ResizeButton",Background="Background",NotActiveFontString="NotActive",ShowResizeButtonAnim="ShowResizeButton",
    EmphasizeScrollBarAnim="EmphasizeScrollBar"}) do
    S["Get"..name]=function(self) return self:GetMinimizeContainer()[field] end
end
function S:GetDamageMeterTypeName() return self:GetDamageMeterTypeDropdown().TypeName end
function S:GetSessionName() return self:GetSessionDropdown().SessionName end
function M:GetSessionWindow(i)
    local data=self.windowDataList and self.windowDataList[i]
    return data and data.sessionWindow or nil
end
function M:GetSessionWindowData(w)
    local i=w:GetSessionWindowIndex()
    return i,self.windowDataList[i]
end
function M:GetDefaultWindowData()
    return {damageMeterType=Enum.DamageMeterType.DamageDone,sessionType=self:GetSessionType(),sessionID=self:GetSessionID()}
end
function M:GetPrimarySessionWindow() return self:GetSessionWindow(1) end
function M:GetMaxSessionWindowCount() return 3 end
function M:ForEachSessionWindow(fn,...)
    for _,data in pairs(self.windowDataList) do if data.sessionWindow then fn(data.sessionWindow,...) end end
end
function M:GetCurrentSessionWindowCount()
    local n=0
    self:ForEachSessionWindow(function(w) if w:IsShown() then n=n+1 end end)
    return n
end
function M:CanShowNewSecondarySessionWindow() return self:GetCurrentSessionWindowCount()<self:GetMaxSessionWindowCount() end
function M:GetAvailableSecondaryWindowDataIndex()
    local list=self:GetWindowDataList()
    for i=2,self:GetMaxSessionWindowCount() do if not list[i] then return i end end
    return nil
end
function M:GetAvailableSecondarySessionWindowIndex()
    local list=self:GetWindowDataList()
    for i=2,self:GetMaxSessionWindowCount() do
        local data=list[i]
        if data and (not data.sessionWindow or not data.sessionWindow:IsShown()) then return i end
    end
    return nil
end
function M:CanHideSessionWindow(w) return w~=nil and w~=self:GetPrimarySessionWindow() end
M.CanMoveOrResizeSessionWindow=M.CanHideSessionWindow
function M:IsPlayerInCombat() return (UnitAffectingCombat("player")) end
S.IsPlayerInCombat=M.IsPlayerInCombat
function M:IsPlayerInGroup() return IsInGroup() end
function M:RefreshLayout() self:ForEachSessionWindow(function(w) w:RefreshLayout() end) end
function M:UpdateSessionTimerState() self:ForEachSessionWindow(function(w) w:UpdateSessionTimerState() end) end
function S:CanMoveOrResize() return self:GetDamageMeterOwner():CanMoveOrResizeSessionWindow(self) and not self:IsLocked() end
for _,t in ipairs({S,D}) do
    getters(t,{GetDamageMeterType="damageMeterType",IsResizing="isResizing"})
    function t:InitializeScrollBoxPadding(view) view:SetPadding(0,0,0,0,self:GetBarSpacing()) end
    function t:EnumerateEntryFrames() return self:GetScrollBox():EnumerateFrames() end
    function t:GetEntryFrameCount() return self:GetScrollBox():GetFrameCount() end
    function t:ForEachEntryFrame(fn,...) for _,f in self:EnumerateEntryFrames() do fn(f,...) end end
end
function D:SetSticky(sticky) self.isSticky=sticky; self:GetCloseButton():SetShown(sticky) end
function D:SetDamageMeterType(value) self.damageMeterType=value end
function D:SetSession(kind,id)
    self.sessionType,self.sessionID=kind,id
    self:Refresh(ScrollBoxConstants.RetainScrollPosition)
end
function D:SetSource(row)
    self.sourceGUID,self.sourceCreatureID,self.totalAmount=row.sourceGUID,row.sourceCreatureID,row.totalAmount
    self.sourceName,self.classFilename,self.showsValuePerSecondAsPrimary=row.name,row.classFilename,row.showsValuePerSecondAsPrimary
end
function D:ClearSource() D.SetSource(self,{}) end
function D:IsShowingSource(row)
    return (self.sourceGUID and self.sourceGUID==row.sourceGUID) or
        (self.sourceCreatureID and self.sourceCreatureID==row.sourceCreatureID) or false
end
function D:GetCombatSessionSource()
    local metric,kind,id=self:GetDamageMeterType(),self:GetSessionType(),self:GetSessionID()
    if kind then return C_DamageMeter.GetCombatSessionSourceFromType(kind,metric,self.sourceGUID,self.sourceCreatureID) end
    if id then return C_DamageMeter.GetCombatSessionSourceFromID(id,metric,self.sourceGUID,self.sourceCreatureID) end
    return nil
end
function D:ShowsValuePerSecondAsPrimary() return self.showsValuePerSecondAsPrimary==true end
local function provider(session,rows,rate,decorate)
    local dp=CreateDataProvider()
    for i,row in ipairs(rows or {}) do
        row.index,row.showsValuePerSecondAsPrimary=i,rate
        row.maxAmount,row.sessionTotalAmount=session.maxAmount or 0,session.totalAmount or 0
        decorate(row,i)
        dp:Insert(row)
    end
    return dp
end
function D:BuildDataProvider()
    local result=self:GetCombatSessionSource()
    return provider(result,result and result.combatSpells,self:ShowsValuePerSecondAsPrimary(),
        function(row) row.classFilename=self.classFilename end)
end
function D:Refresh(retain) self:GetScrollBox():SetDataProvider(self:BuildDataProvider(),retain) end
local preview
function S:GetCombatSession()
    if self:IsEditing() then
        if not preview then
            preview={maxAmount=100,combatSources={}}
            local names,amounts={1,2,3,7,6,4,5},{100,100,80,80,70,70,50}
            for i,class in ipairs({"DEATHKNIGHT","MAGE","WARLOCK","HUNTER","DEMONHUNTER","SHAMAN","PALADIN"}) do
                preview.combatSources[i]={name=_G["DAMAGE_METER_EDIT_MODE_SOURCE_"..names[i]],classFilename=class,totalAmount=amounts[i]}
            end
        end
        return preview
    end
    local metric,kind,id=self:GetDamageMeterType(),self:GetSessionType(),self:GetSessionID()
    if kind then return C_DamageMeter.GetCombatSessionFromType(kind,metric) end
    if id then return C_DamageMeter.GetCombatSessionFromID(id,metric) end
    return nil
end
for method,types in pairs({ShowsValuePerSecondAsPrimary={"Dps","Hps"},SuppressIcon={"EnemyDamageTaken"},
    SuppressValuePerSecond={"Interrupts","Dispels"},AlwaysShowsLocalPlayer={"DamageDone","Dps","HealingDone",
        "Hps","Absorbs","Interrupts","Dispels","DamageTaken","AvoidableDamageTaken"}}) do
    S[method]=function(self)
        local id=self:GetDamageMeterType()
        for _,key in ipairs(types) do if id and id==Enum.DamageMeterType[key] then return true end end
        return nil
    end
end
function S:BuildDataProvider(session)
    session=session or self:GetCombatSession()
    local detail,metric,rate=self:GetSourceWindow(),self:GetDamageMeterType(),self:ShowsValuePerSecondAsPrimary()
    local pin,icon,suppress=self:AlwaysShowsLocalPlayer(),self:SuppressIcon(),self:SuppressValuePerSecond()
    local previous=self.localPlayerIndex
    self.localPlayerIndex,self.needsSourceWindowRefresh=nil,false
    local dp=provider(session,session and session.combatSources,rate,function(row,i)
        if row.isLocalPlayer and pin then self.localPlayerIndex=i end
        if detail:IsShowingSource(row) and (row.totalAmount~=detail:GetTotalAmount() or rate) then self.needsSourceWindowRefresh=true end
        row.damageMeterType,row.suppressIcon,row.suppressValuePerSecond=metric,icon,suppress
    end)
    if previous and not self.localPlayerIndex then self:HideLocalPlayerEntry() end
    return dp
end
function S:EnsureSourceWindowUpToDate()
    if self.needsSourceWindowRefresh then
        self.needsSourceWindowRefresh=false
        self:GetSourceWindow():Refresh(ScrollBoxConstants.RetainScrollPosition)
    end
end
function S:UpdateExistingDataProvider(dp)
    local box=self:GetScrollBox()
    local old=box:GetDataProvider()
    if not old or old:GetSize()~=dp:GetSize() then return false end
    for i=1,old:GetSize() do
        local row,new=old.collection[i],dp.collection[i]
        if row~=new then wipe(row); Mixin(row,new) end
    end
    box:ForEachFrame(function(f,data) self:InitEntry(f,data) end)
    return true
end
function S:UpdateNotActiveText()
    local empty=self:GetDamageMeterType()==Enum.DamageMeterType.AvoidableDamageTaken and self:GetScrollBox():GetDataProvider():IsEmpty()
    self:GetNotActiveFontString():SetText(empty and DAMAGE_METER_AVOIDABLE_DAMAGE_NOT_ACTIVE or nil)
end
function S:Refresh(retain)
    local session=self:GetCombatSession()
    local dp=self:BuildDataProvider(session)
    if not retain or not self:UpdateExistingDataProvider(dp) then self:GetScrollBox():SetDataProvider(dp,retain) end
    self:EnsureLocalPlayerPresent()
    self:EnsureSourceWindowUpToDate()
    self:UpdateNotActiveText()
    self:UpdateSessionTimerState(session)
end
function S:HideSourceWindow() self:GetSourceWindow():Hide() end
function S:ShowSourceWindow(source,sticky)
    if source.deathRecapID and source.deathRecapID~=0 then OpenDeathRecapUI(source.deathRecapID); return end
    local w=self:GetSourceWindow()
    w:SetSource(source)
    w:SetSticky(sticky)
    w:AnchorToSessionWindow(self)
    w:Show()
end
function S:InitEntry(f,data)
    f:Init(data)
    f:SetScript("OnClick",function(_,key)
        if key=="LeftButton" or key=="RightButton" then self:ShowSourceWindow(data,IsShiftKeyDown()) end
    end)
end
function S:SetupEntry(f)
    f.hasBeenSetup=true
    f:SetUseClassColor(self:ShouldUseClassColor())
    f:SetBarHeight(self:GetBarHeight())
    f:SetTextScale(self:GetTextScale())
    f:SetShowBarIcons(self:ShouldShowBarIcons())
    f:SetStyle(self:GetStyle())
    f:SetNumberDisplayType(self:GetNumberDisplayType())
    f:SetBackgroundAlpha(self:GetBackgroundAlpha())
    f:EnableMouse(not self:IsNonInteractive())
    f:RegisterForClicks("LeftButtonDown","RightButtonDown")
end
function S:ShowLocalPlayerEntry(above)
    local b,f=self:GetScrollBox(),self:GetLocalPlayerEntry()
    self:SetupEntry(f)
    self:InitEntry(f,b:FindElementData(self.localPlayerIndex))
    f:ClearAllPoints()
    for _,side in ipairs({"LEFT","RIGHT"}) do
        local point=(above and "TOP" or "BOTTOM")..side
        f:SetPoint(point,b,point,0,above and 4 or -4)
    end
    f:Show()
end
function S:HideLocalPlayerEntry() self:GetLocalPlayerEntry():Hide() end
function S:EnsureLocalPlayerPresent()
    if not self.localPlayerIndex then return end
    local b=self:GetScrollBox()
    local extent,offset=b:GetExtentUntil(self.localPlayerIndex),b:GetDerivedScrollOffset()
    if extent<offset then self:ShowLocalPlayerEntry(true)
    elseif extent>offset+b:GetVisibleExtent() then self:ShowLocalPlayerEntry(false)
    else self:HideLocalPlayerEntry() end
end
function S:OnScrollBoxScroll() self:EnsureLocalPlayerPresent() end
function S:ShouldEnableOnUpdate()
    for _,enabled in pairs(self.onUpdateReasons or {}) do if enabled then return true end end
    return false
end
function S:IsUpdateReasonEnabled(key) return self.onUpdateReasons and self.onUpdateReasons[key] end
function S:SetOnUpdateReason(key,enabled)
    self.onUpdateReasons=self.onUpdateReasons or {}
    self.onUpdateReasons[key]=enabled
    local active=self:ShouldEnableOnUpdate()
    if active~=(self:GetScript("OnUpdate")~=nil) then self:SetScript("OnUpdate",active and self.OnUpdate or nil) end
end
function S:OnUpdate()
    if self:IsUpdateReasonEnabled("MouseOver") then
        local over=self:IsMouseOver() or self:GetResizeButton():IsMouseOver() or self:IsResizing()
        if not over or not self.playedMouseOverAnims then
            self.playedMouseOverAnims=not not over
            self:GetEmphasizeScrollBarAnim():Play(not over)
            if self:CanMoveOrResize() then self:GetShowResizeButtonAnim():Play(not over) end
            if not over then self:SetOnUpdateReason("MouseOver",false) end
        end
    end
    if self:IsUpdateReasonEnabled("SessionTimer") then self:SetSessionDuration(C_DamageMeter.GetSessionDurationSeconds(self:GetSessionType())) end
end
function S:SetSessionDuration(n)
    self:GetSessionTimerFontString():SetText(n and n~=0 and ("["..SecondsToClock(n).."] ") or "")
end
function S:ShowSessionTimerFromCombatSession(data) self:SetSessionDuration(data and data.durationSeconds) end
function S:ClearSessionTimer()
    self:SetOnUpdateReason("SessionTimer",false)
    self:GetSessionTimerFontString():SetText("")
end
function S:ShowSessionTimer(active,data)
    self:ClearSessionTimer()
    self:ShowSessionTimerFromCombatSession(data)
    self:SetOnUpdateReason("SessionTimer",active)
end
function S:UpdateSessionTimerState(data)
    data=data or self:GetCombatSession()
    local kind=self:GetSessionType()
    if (not kind and self:GetSessionID()) or kind==Enum.DamageMeterSessionType.Expired then self:ShowSessionTimer(false,data)
    elseif self:IsPlayerInCombat() then self:ShowSessionTimer(true,data)
    else self:ClearSessionTimer() end
end
function S:UpdateBackground() self:GetBackground():SetAlpha(self:GetBackgroundAlpha()) end
function D:DoesCurrentStyleUseBackground() return self:GetStyle()==Enum.DamageMeterStyle.FullBackground end

-- Settings propagate owner -> session -> source. Only the session has a numbers mode.
local defaults={BarHeight=25,BarSpacing=4,TextScale=1,WindowAlpha=1,BackgroundAlpha=1,
    Style=Enum.DamageMeterStyle.Default,NumberDisplayType=Enum.DamageMeterNumbers.Minimal}
local function setting(t,name)
    local field=name:sub(1,1):lower()..name:sub(2)
    local flag=name=="UseClassColor" or name=="ShowBarIcons"
    local getter=(flag and "Should" or "Get")..name
    local setter,change="Set"..name,"On"..name.."Changed"
    local approximate=name=="BarHeight" or name=="TextScale" or name=="WindowAlpha" or name=="BackgroundAlpha"
    t[getter]=function(self)
        if flag and t==D then return self[field]==true end
        if self[field]~=nil then return self[field] end
        return defaults[name]
    end
    t[setter]=function(self,value)
        if approximate then
            if ApproximatelyEqual(self[getter](self),value) then return end
        elseif self[field]==value then return end
        self[field]=value
        self[change](self,value)
    end
    t[change]=function(self,value)
        if t==M then
            local apply=name=="WindowAlpha" and "SetAlpha" or setter
            self:ForEachSessionWindow(function(w) w[apply](w,value) end)
            return
        end
        local layout=name=="BarSpacing" or name=="BarHeight"
        if name=="BarHeight" then self:GetScrollBox():GetView():SetElementExtent(value)
        elseif not layout then
            local function apply(f) f[setter](f,value) end
            if name=="TextScale" or name=="UseClassColor" then self:GetScrollBox():ForEachFrame(apply)
            else self:ForEachEntryFrame(apply) end
        end
        if t==S and name~="NumberDisplayType" then
            local detail=self:GetSourceWindow()
            detail[setter](detail,value)
            if name=="Style" or name=="BackgroundAlpha" then self:UpdateBackground() end
        end
        if name=="BarSpacing" then self:InitializeScrollBoxPadding(self:GetScrollBox():GetView()) end
        if layout then self:Refresh(ScrollBoxConstants.RetainScrollPosition) end
    end
end
for _,name in ipairs({"UseClassColor","BarHeight","TextScale","ShowBarIcons","BarSpacing","Style","BackgroundAlpha"}) do
    for _,t in ipairs({M,S,D}) do setting(t,name) end
end
setting(M,"WindowAlpha")
setting(M,"NumberDisplayType")
setting(S,"NumberDisplayType")
for units,ratio in pairs({TextSize="TextScale",WindowTransparency="WindowAlpha",BackgroundTransparency="BackgroundAlpha"}) do
    M["Get"..units]=function(self) return self["Get"..ratio](self)/.01 end
    M["Set"..units]=function(self,value) self["Set"..ratio](self,value*.01) end
end
-- The engine saves window preferences, not frame references or encounter IDs.
local function savedWindows()
    if not DamageMeterPerCharacterSettings then DamageMeterPerCharacterSettings={windowDataList={}} end
    return DamageMeterPerCharacterSettings.windowDataList
end
local function save(i,data)
    local list=savedWindows()
    local row=list[i] or {}
    list[i]=row
    row.shown=data.sessionWindow and data.sessionWindow:IsShown() or false
    row.damageMeterType,row.sessionType=data.damageMeterType,data.sessionType
    row.locked,row.nonInteractive,row.minimized=data.locked,data.nonInteractive,data.minimized
end
local ownerEvents={"PLAYER_IN_COMBAT_CHANGED","PLAYER_LEVEL_CHANGED","GROUP_JOINED","GROUP_LEFT"}
function M:OnLoad()
    EditModeDamageMeterSystemMixin.OnSystemLoad(self)
    EventRegistry:RegisterFrameEventAndCallback("VARIABLES_LOADED",self.OnVariablesLoaded,self)
    CVarCallbackRegistry:RegisterCallback("damageMeterEnabled",self.OnEnabledCVarChanged,self)
    for _,event in ipairs(ownerEvents) do self:RegisterEvent(event) end
    self.windowDataList,self.sessionType,self.sessionID={},Enum.DamageMeterSessionType.Overall,nil
    self:InitializeWindowDataList()
end
function M:OnEvent(event)
    for _,name in ipairs(ownerEvents) do if event==name then self:UpdateShownState();return end end
end
function M:OnVariablesLoaded() self:UpdateShownState() end
M.OnEnabledCVarChanged=M.OnVariablesLoaded
function M:SetIsEditing(value)
    if self.isEditing==value then return end
    self.isEditing=value
    self:UpdateShownState()
    self:GetPrimarySessionWindow():SetIsEditing(value)
end
function M:ShouldBeShown()
    if self:IsEditing() then return true end
    if CVarCallbackRegistry:GetCVarValueBool("damageMeterEnabled")~=true or not C_DamageMeter.IsDamageMeterAvailable() then return false end
    local v,e=self.visibility,Enum.DamageMeterVisibility
    if v==e.Hidden then return false end
    if v==e.InCombat then return self:IsPlayerInCombat() end
    if v==e.InGroup then return self:IsPlayerInGroup() end
    if v and v~=e.Always then assertsafe(false,"Unknown value for visible setting: "..self.visibleSetting) end
    return true
end
function M:UpdateShownState()
    self:SetShown(self:ShouldBeShown())
    self:UpdateSessionTimerState()
end
function M:CreateWindowData(i)
    assertsafe(i)
    assertsafe(not self.windowDataList[i])
    assertsafe(i<=3)
    local row=self:GetDefaultWindowData()
    self.windowDataList[i]=row
    self:SetupSessionWindow(i,row)
    save(i,row)
end
function M:InitializeWindowDataList()
    self:LoadSavedWindowDataList()
    if not self:GetPrimarySessionWindow() then self:CreateWindowData(1) end
end
function M:LoadSavedWindowDataList()
    local saved=savedWindows()
    if #saved==0 then return end
    for i=1,self:GetMaxSessionWindowCount() do
        local r=saved[i]
        if r and type(r.damageMeterType)=="number" and (not r.sessionType or type(r.sessionType)=="number") then
            local row=self.windowDataList[i] or {}
            self.windowDataList[i]=row
            row.damageMeterType,row.sessionType=r.damageMeterType,r.sessionType or self:GetSessionType()
            row.locked,row.nonInteractive,row.minimized=r.locked,r.nonInteractive,r.minimized
            if i==1 or r.shown then self:SetupSessionWindow(i,row) end
        end
    end
end
function M:SetupSessionWindow(i,row)
    local w=row.sessionWindow or CreateFrame("Frame","DamageMeterSessionWindow"..i,self,"DamageMeterSessionWindowTemplate")
    row.sessionWindow=w
    w:SetDamageMeterOwner(self,i)
    w:SetDamageMeterType(row.damageMeterType)
    w:SetSession(row.sessionType,row.sessionID)
    w:SetUseClassColor(self:ShouldUseClassColor())
    w:SetBarHeight(self:GetBarHeight())
    w:SetBarSpacing(self:GetBarSpacing())
    w:SetTextScale(self:GetTextScale())
    w:SetAlpha(self:GetWindowAlpha())
    w:SetShowBarIcons(self:ShouldShowBarIcons())
    w:SetBackgroundAlpha(self:GetBackgroundAlpha())
    w:SetStyle(self:GetStyle())
    w:SetNumberDisplayType(self:GetNumberDisplayType())
    w:SetFrameLevel(i)
    w:ClearAllPoints()
    if i==1 then
        w:SetPoint("TOPLEFT")
        w:SetPoint("BOTTOMRIGHT")
    else
        local offset=40*(i-1)
        w:SetPoint("TOPLEFT",UIParent,"TOPLEFT",offset,-offset)
    end
    if self:CanMoveOrResizeSessionWindow(w) then
        w:SetMovable(true)
        w:SetResizable(true)
        w:SetUserPlaced(false)
    end
    w:Show()
    if row.locked then w:SetLocked(true) end
    if row.nonInteractive then w:SetNonInteractive(true) end
    if type(row.minimized)=="boolean" then w:SetMinimized(row.minimized) end
end
function M:ShowNewSecondarySessionWindow()
    if not self:CanShowNewSecondarySessionWindow() then return end
    local i=self:GetAvailableSecondarySessionWindowIndex()
    if not i then self:CreateWindowData(self:GetAvailableSecondaryWindowDataIndex());return end
    self:SetupSessionWindow(i,self.windowDataList[i])
    save(i,self.windowDataList[i])
end
function M:HideSessionWindow(w)
    if not self:CanHideSessionWindow(w) then return end
    local i,row=self:GetSessionWindowData(w)
    row.sessionWindow:Hide()
    save(i,row)
end
function M:HideAllSessionWindows() self:ForEachSessionWindow(function(w) self:HideSessionWindow(w) end) end
function M:GetSessionWindowDamageMeterType(w)
    local _,row=self:GetSessionWindowData(w)
    return row.damageMeterType
end
function M:SetSessionWindowSessionID(w,kind,id)
    local i,row=self:GetSessionWindowData(w)
    row.sessionType,row.sessionID=kind,id
    save(i,row)
    w:SetSession(kind,id)
end
for suffix,field in pairs({DamageMeterType="damageMeterType",Locked="locked",NonInteractive="nonInteractive",Minimized="minimized"}) do
    M["SetSessionWindow"..suffix]=function(self,w,value)
        local i,row=self:GetSessionWindowData(w)
        row[field]=value
        save(i,row)
        w["Set"..suffix](w,value)
    end
end

local events={"DAMAGE_METER_COMBAT_SESSION_UPDATED","DAMAGE_METER_RESET","DAMAGE_METER_CURRENT_SESSION_UPDATED"}
function S:OnLoad()
    self:RegisterForDrag("LeftButton")
    self:InitializeScrollBox()
    self:InitializeDamageMeterTypeDropdown()
    self:InitializeSessionDropdown()
    self:InitializeResizeButton()
    self:InitializeMinimizeButton()
end
function S:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    self:Refresh(ScrollBoxConstants.DiscardScrollPosition)
end
function S:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,events)
    self:HideSourceWindow()
end
function S:OnEvent(event,metric,id)
    if event==events[1] and self:GetDamageMeterType()==metric then
        if self:GetSessionID()==id or (id==0 and self:GetSessionType()~=nil) then self:Refresh(ScrollBoxConstants.RetainScrollPosition) end
    elseif event==events[2] or (event==events[3] and self:GetSessionType()==Enum.DamageMeterSessionType.Current) then
        self:Refresh(ScrollBoxConstants.DiscardScrollPosition)
    end
end
function S:OnEnter() self:SetOnUpdateReason("MouseOver",true) end
function S:OnDragStart() if self:CanMoveOrResize() then self:StartMoving() end end
function S:OnDragStop() self:StopMovingOrSizing() end
function S:SetDamageMeterOwner(owner,i)
    self.damageMeterOwner,self.sessionWindowIndex=owner,i
    self:InitializeSettingsDropdown()
end
function S:SetLocked(value) self.isLocked=value;self:InitializeSettingsDropdown() end
function S:SetNonInteractive(value)
    if self:IsNonInteractive()==value then return end
    self.isNonInteractive=value
    self:InitializeSettingsDropdown()
    self:EnableMouse(not value)
    self:GetSessionDropdown():EnableMouse(not value)
    self:GetDamageMeterTypeDropdown():EnableMouse(not value)
    self:GetResizeButton():EnableMouse(not value)
    self:ForEachEntryFrame(function(f) f:EnableMouse(not value) end)
end
function S:SetMinimized(value)
    self.isMinimized=value
    local b=self:GetMinimizeButton()
    local atlas="ui-questtrackerbutton-"..(value and "expand" or "collapse").."-all"
    b:GetNormalTexture():SetAtlas(atlas,TextureKitConstants.UseAtlasSize)
    b:GetPushedTexture():SetAtlas(atlas.."-pressed",TextureKitConstants.UseAtlasSize)
    self:GetMinimizeContainer():SetShown(not value)
end
function S:SetIsEditing(value)
    self.isEditing=value
    if value then
        self.minimizeAfterDoneEditing=self:IsMinimized()
        self:GetDamageMeterOwner():SetSessionWindowMinimized(self,false)
    elseif self.minimizeAfterDoneEditing then
        self.minimizeAfterDoneEditing=nil
        self:GetDamageMeterOwner():SetSessionWindowMinimized(self,true)
    end
    self:Refresh(ScrollBoxConstants.RetainScrollPosition)
end
function S:RefreshLayout() self:Refresh(ScrollBoxConstants.DiscardScrollPosition) end
function S:InitializeMinimizeButton()
    self:GetMinimizeButton():SetScript("OnClick",function()
        self:GetDamageMeterOwner():SetSessionWindowMinimized(self,not self:IsMinimized())
    end)
end
local function scroll(self,view,session)
    local box,bar=self:GetScrollBox(),self:GetScrollBar()
    self:InitializeScrollBoxPadding(view)
    ScrollUtil.InitScrollBoxListWithScrollBar(box,bar,view)
    local head=session and CreateAnchor("TOPLEFT",self:GetHeader(),"BOTTOMLEFT",5,-2)
        or CreateAnchor("TOPLEFT",self:GetBackground(),"TOPLEFT",20,-15)
    local x,y=session and -1 or -22,session and 6 or 17
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(box,bar,
        {head,CreateAnchor("BOTTOMRIGHT",x-(session and 15 or 20),y)},{head,CreateAnchor("BOTTOMRIGHT",x,y)})
end
function S:InitializeScrollBox()
    local box=self:GetScrollBox()
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("DamageMeterSourceEntryTemplate",function(f,row) self:InitEntry(f,row) end)
    ScrollUtil.AddAcquiredFrameCallback(box,function(_,f) if not f.hasBeenSetup then self:SetupEntry(f) end end)
    ScrollUtil.AddReleasedFrameCallback(box,function(_,f) f.hasBeenSetup=false end)
    scroll(self,view,true)
    box:RegisterCallback(BaseScrollBoxEvents.OnScroll,self.OnScrollBoxScroll,self)
end
function D:InitializeScrollBox()
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("DamageMeterSpellEntryTemplate",function(f,row)
        f:Init(row)
        f:SetUseClassColor(self:ShouldUseClassColor())
        f:SetBarHeight(self:GetBarHeight())
        f:SetTextScale(self:GetTextScale())
        f:SetShowBarIcons(self:ShouldShowBarIcons())
        f:SetStyle(self:GetStyle())
        f:SetBackgroundAlpha(self:GetBackgroundAlpha())
    end)
    scroll(self,view,false)
end
function D:OnLoad()
    self:InitializeScrollBox()
    self:InitializeResizeButton()
    self:InitializeCloseButton()
end
function D:OnShow()
    self:RegisterEvent("GLOBAL_MOUSE_DOWN")
    self:Refresh(ScrollBoxConstants.DiscardScrollPosition)
end
function D:OnHide()
    self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    self:ClearSource()
end
function D:OnEvent(event)
    if event=="GLOBAL_MOUSE_DOWN" and not self:IsSticky() and not DoesAncestryIncludeAny(self,GetMouseFoci()) then self:Hide() end
end
function D:InitializeCloseButton() self:GetCloseButton():SetScript("OnClick",function() self:Hide() end) end
function D:OnEnter()
    self:SetScript("OnUpdate",function()
        local b=self:GetResizeButton()
        local over=self:IsMouseOver() or b:IsMouseOver() or self:IsResizing()
        if over and b:GetAlpha()==0 then
            self.ShowResizeButton:Play()
            self.EmphasizeScrollBar:Play()
        elseif not over and b:GetAlpha()>0 then
            self:SetScript("OnUpdate",nil)
            self.ShowResizeButton:Play(true)
            self.EmphasizeScrollBar:Play(true)
        end
    end)
end
function D:IsResizing() return self.isResizing==true end
function D:IsRightSide() return self.isRightSide==true end
local function resize(self,detail)
    local b=self:GetResizeButton()
    b:SetScript("OnMouseDown",function(button,key)
        if key~="LeftButton" or (not detail and not self:CanMoveOrResize()) then return end
        button:SetButtonState("PUSHED",true)
        button:GetHighlightTexture():Hide()
        self:StartSizing(detail and not self:IsRightSide() and "BOTTOMLEFT" or "BOTTOMRIGHT")
        self.isResizing=true
    end)
    b:SetScript("OnMouseUp",function(button,key)
        if key~="LeftButton" then return end
        button:SetButtonState("NORMAL",false)
        button:GetHighlightTexture():Show()
        self:StopMovingOrSizing()
        if detail then self:SetUserPlaced(false) end
        self.isResizing=false
    end)
    b:SetScript("OnEnter",function() self:OnEnter() end)
end
function D:InitializeResizeButton() resize(self,true) end
function S:InitializeResizeButton() resize(self,false) end
function D:AnchorToSessionWindow(w)
    self:ClearAllPoints()
    local b=self:GetResizeButton()
    b:ClearAllPoints()
    local x,y=w:GetCenter()
    local right=x<UIParent:GetCenter()
    self.isRightSide=right
    local near,far=right and "LEFT" or "RIGHT",right and "RIGHT" or "LEFT"
    self:SetPoint("TOP"..near,w,"TOP"..far)
    if x~=self.previousSessionWindowCenterX or y~=self.previousSessionWindowCenterY then
        self.previousSessionWindowCenterX,self.previousSessionWindowCenterY=x,y
        self:SetPoint("BOTTOM"..near,w,"BOTTOM"..far)
    end
    b:SetPoint("BOTTOM"..far,right and 1 or -1,1)
    for _,tex in ipairs({b:GetNormalTexture(),b:GetHighlightTexture(),b:GetPushedTexture()}) do
        tex:SetTexCoord(right and 0 or 1,right and 1 or 0,0,1)
    end
    self:Refresh(ScrollBoxConstants.DiscardScrollPosition)
end
local kinds=Enum.DamageMeterSessionType
local short={[kinds.Overall]=DAMAGE_METER_OVERALL_SESSION_SHORT,[kinds.Current]=DAMAGE_METER_CURRENT_SESSION_SHORT}
local names={}
for _,name in ipairs({"DamageDone","Dps","HealingDone","Hps","Absorbs","Interrupts","Dispels",
    "DamageTaken","AvoidableDamageTaken","Deaths","EnemyDamageTaken"}) do
    local metric=Enum.DamageMeterType[name]
    if metric then names[metric]=_G["DAMAGE_METER_TYPE_"..name:gsub("(%l)(%u)","%1_%2"):upper()] end
end
function S:SetDamageMeterType(value)
    self.damageMeterType=value
    self:GetDamageMeterTypeName():SetText(names[value] or "Unknown")
    self:GetSourceWindow():SetDamageMeterType(value)
    self:HideSourceWindow()
    self:Refresh(ScrollBoxConstants.DiscardScrollPosition)
end
function S:SetSession(kind,id)
    self.sessionType,self.sessionID=kind,id
    self:GetSessionName():SetText(kind and (short[kind] or "?") or id or "?")
    self:GetSourceWindow():SetSession(kind,id)
    self:Refresh(ScrollBoxConstants.DiscardScrollPosition)
end
local edit={}
local keys=Enum.EditModeDamageMeterSetting
function edit:OnSystemLoad()
    EditModeSystemMixin.OnSystemLoad(self)
    self.EditModeResizeButton:SetScript("OnMouseDown",function(b)
        b:SetButtonState("PUSHED",true)
        b:GetHighlightTexture():Hide()
        self:StartSizing("BOTTOMRIGHT")
    end)
    self.EditModeResizeButton:SetScript("OnMouseUp",function(b)
        b:SetButtonState("NORMAL",false)
        b:GetHighlightTexture():Show()
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        EditModeManagerFrame:OnSystemSettingChange(self,keys.FrameWidth,self:GetWidth())
        EditModeManagerFrame:OnSystemSettingChange(self,keys.FrameHeight,self:GetHeight())
    end)
    local width,height=self.settingDisplayInfoMap[keys.FrameWidth],self.settingDisplayInfoMap[keys.FrameHeight]
    self:SetResizeBounds(width.minValue,height.minValue,width.maxValue,height.maxValue)
end
function edit:OnEditModeEnter()
    EditModeSystemMixin.OnEditModeEnter(self)
    self.EditModeResizeButton:Show()
    self:SetResizable(true)
end
function edit:OnEditModeExit()
    EditModeSystemMixin.OnEditModeExit(self)
    self.EditModeResizeButton:Hide()
    self:SetResizable(false)
    self:SetIsEditing(false)
end
function edit:ShouldShowSetting(key)
    if not EditModeSystemMixin.ShouldShowSetting(self,key) then return false end
    return key~=keys.BackgroundTransparency or not self:DoesSettingValueEqual(keys.Style,Enum.DamageMeterStyle.Bordered)
end
local updates={}
for field,setter in pairs({Style="Style",Numbers="NumberDisplayType",BarHeight="BarHeight",Padding="BarSpacing",
    Transparency="WindowTransparency",ShowSpecIcon="ShowBarIcons",ShowClassColor="UseClassColor",
    TextSize="TextSize",BackgroundTransparency="BackgroundTransparency",Visibility="Visibility",
    FrameWidth="FrameWidth",FrameHeight="FrameHeight"}) do
    local key=keys[field]
    local fn="UpdateSystemSetting"..(field=="Numbers" and "NumberDisplayType" or field)
    updates[key]=fn
    edit[fn]=function(self)
        if field=="ShowSpecIcon" or field=="ShowClassColor" then self["Set"..setter](self,self:GetSettingValueBool(key))
        elseif field=="Visibility" then self.visibility=self:GetSettingValue(key);self:UpdateShownState()
        elseif field=="FrameWidth" then self:SetSize(self:GetSettingValue(key),self:GetHeight())
        elseif field=="FrameHeight" then self:SetSize(self:GetWidth(),self:GetSettingValue(key))
        else self["Set"..setter](self,self:GetSettingValue(key)) end
    end
end
function edit:UpdateSystemSetting(key,all)
    EditModeSystemMixin.UpdateSystemSetting(self,key,all)
    if not self:IsSettingDirty(key) then return end
    if self:HasSetting(key) and updates[key] then self[updates[key]](self) end
    if not all then self:RefreshLayout() end
    self:ClearDirtySetting(key)
end
function edit:OnUpdateSystem(dirty)
    EditModeSystemMixin.OnUpdateSystem(self,dirty)
    if dirty then self:RefreshLayout() end
end
bind("EditModeDamageMeterSystemMixin",edit)
st.damageMeterTypeNames=names
bind("DamageMeterMixin",M)
bind("DamageMeterSessionWindowMixin",S)
bind("DamageMeterSourceWindowMixin",D)
