-- Blizzard_SharedXML/MixinUtil.lua and TypeUtil.lua.
local st,installed,era=...
local g=_G
local function put(t,key,path,fn)
    if st.generated[path] and t[key]==st.generated[path] then
        t[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_tutorials.lua"
        installed[#installed+1]=path
    end
end
local function bind(name,methods)
    for k,fn in pairs(methods) do put(g[name],k,name.."."..k,fn) end
end
local list={}
function list:PushFront(n) self:InsertBefore(n,self.front) end
function list:PushBack(n) self:InsertAfter(n,self.back) end
function list:PopFront() return self:Remove(self.front) end
function list:PopBack() return self:Remove(self.back) end
local function nodes(n,direction)
    local i=0
    return function()
        if not n then return nil end
        local value=n
        n,i=n[direction],i+1
        return i,value
    end
end
function list:EnumerateNodes() return nodes(self.front,"next") end
function list:EnumerateNodesReverse() return nodes(self.back,"prev") end
function list:InsertBefore(n,ref)
    n.next=ref
    if ref then
        if ref.prev then ref.prev.next=n end
        n.prev,ref.prev=ref.prev,n
    end
    if self.front==ref then self.front=n end
    if not self.back then self.back=n end
    self.nodeCount=self.nodeCount+1
end
function list:InsertAfter(n,ref)
    n.prev=ref
    if ref then
        if ref.next then ref.next.prev=n end
        n.next,ref.next=ref.next,n
    end
    if self.back==ref then self.back=n end
    if not self.front then self.front=n end
    self.nodeCount=self.nodeCount+1
end
function list:Remove(n)
    if n then
        if self.front==n then self.front=n.next end
        if self.back==n then self.back=n.prev end
        if n.prev then n.prev.next=n.next end
        if n.next then n.next.prev=n.prev end
        n.prev,n.next=nil,nil
        self.nodeCount=self.nodeCount-1
    end
    return n
end
bind("DoublyLinkedListMixin",list)
put(g,"StringToBoolean","StringToBoolean",function(text,default)
    text=text:lower()
    if text:find("^[0nf]") or text=="off" or text=="disabled" then return false end
    if text:find("^[1-9yt]") or text=="on" or text=="enabled" then return true end
    return default
end)
if era then return end

-- Blizzard_Dispatcher.lua. Event and script callbacks use snapshots.
-- Secure hooks remain installed when all subscribers leave.
local dispatcher={}
function dispatcher:Initialize()
    local f=CreateFrame("Frame","DispatcherFrame")
    self.EventFrame=f
    f:SetScript("OnEvent",function(_,...) self:OnEvent(...) end)
    f:Show()
    local debugFrame=CreateFrame("Frame","DispatcherDebugFrame")
    self.DebugFrame=debugFrame
    debugFrame.Events={}
    debugFrame:SetScript("OnEvent",function(_,...) self:OnDebugEvent(...) end)
    debugFrame:Show()
    if SlashCmdList then
        g.SLASH_EVENT1,g.SLASH_EVENTVERBOSE1="/event","/ev"
        SlashCmdList.EVENT=function(msg) self:OnSlash_Event(msg) end
        SlashCmdList.EVENTVERBOSE=function(msg) self:OnSlash_Verbose(msg) end
    end
end
function dispatcher:OnSlash_Event(text)
    text=text:lower()
    if text=="all" then self:DebugAllEvents()
    elseif text=="none" then self:ClearDebugEvents()
    else self:ToggleDebugEvent(text) end
end
function dispatcher:OnSlash_Verbose(value)
    self.DebugVerbose=StringToBoolean(value or "",not self.DebugVerbose)
end
function dispatcher:FindKeyByValue(t,fn)
    for k,v in pairs(t) do
        if type(fn)=="function" then
            if fn(v) then return k end
        elseif v==rawget(g,"value") then return k end -- Client compares against a global.
    end
end
local callback={}
function callback:Invoke(...)
    local obj=self.Callback
    if type(obj)=="function" then obj(...)
    elseif type(obj)=="table" then
        local f=obj[self.EventFunctionOrScript]
        if type(f)=="function" then f(obj,...) end
    end
end
local mt={__index=callback,__tostring=function(s) return type(s.Callback).." - "..tostring(s.OneTime or false) end}
function dispatcher:_CreateCallbackData(name,cb,once)
    return setmetatable({EventFunctionOrScript=name,Callback=cb,OneTime=once},mt)
end
local function subscribe(s,t,counter,name,cb,once)
    local id=s[counter]
    t[id]=s:_CreateCallbackData(name,cb,once)
    s[counter]=id+1
    return id
end
local function remove(s,t,owner)
    local id=owner
    if type(owner)=="table" then id=s:FindKeyByValue(t,function(v) return v.Callback==owner end) end
    if id then t[id]=nil end
end
local function removeAll(groups,owner)
    for _,group in pairs(groups) do
        for _,callbacks in pairs(group) do
            for id,v in pairs(callbacks) do if v.Callback==owner then callbacks[id]=nil end end
        end
    end
end
local function dispatch(callbacks,removeID,...)
    if not callbacks then return end
    local pending={}
    for id,v in pairs(CopyTable(callbacks,true)) do
        v:Invoke(...)
        if v.OneTime then pending[#pending+1]=id end
    end
    for _,id in ipairs(pending) do removeID(id) end
end
function dispatcher:UnregisterAll(obj)
    Dispatcher:UnregisterAllEvents(obj)
    Dispatcher:UnregisterAllFunctions(obj)
    Dispatcher:UnregisterAllScripts(obj)
end
function dispatcher:RegisterEvent(name,cb,once)
    if type(cb)=="table" then self:UnregisterEvent(name,cb) end
    if not self.Events[name] then
        self.Events[name]={}
        if name=="OnUpdate" then
            self.EventFrame:SetScript(name,function(_,dt) self:OnEvent(name,dt) end)
        else self.EventFrame:RegisterEvent(name) end
    end
    return subscribe(self,self.Events[name],"NextEventID",name,cb,once)
end
function dispatcher:UnregisterEvent(name,owner)
    local t=self.Events[name]
    if not t or owner==nil then return end
    remove(self,t,owner)
    if not next(t) then
        self.Events[name]=nil
        if name=="OnUpdate" then self.EventFrame:SetScript(name,nil) end
    end
end
function dispatcher:UnregisterAllEvents(owner)
    if type(owner)~="table" then return end
    for name,callbacks in pairs(self.Events) do
        for _,v in pairs(callbacks) do
            if v.Callback==owner then self:UnregisterEvent(name,owner); break end
        end
    end
end
function dispatcher:OnEvent(name,...)
    dispatch(self.Events[name],function(id) self:UnregisterEvent(name,id) end,...)
end
function dispatcher:RegisterFunction(obj,name,cb,once)
    if type(obj)~="table" then obj,name,cb,once=nil,obj,name,cb end
    if type((obj or g)[name])~="function" then
        local message=obj and ("Function owner '%s' does not contain function '%s'"):format(tostring(obj),name)
            or ("function '%s' doesn't exist"):format(name)
        print("Dispatcher:RegisterFunction - ERROR - "..message)
        return
    end
    local key=obj or "Global"
    self.Functions[key]=self.Functions[key] or {}
    local functions=self.Functions[key]
    if not functions[name] then
        functions[name]={}
        local function after(...) self:OnSecureFunc(obj,name,...) end
        if obj then hooksecurefunc(obj,name,after) else hooksecurefunc(name,after) end
    end
    return subscribe(self,functions[name],"NextFunctionID",name,cb,once)
end
function dispatcher:UnregisterFunction(obj,name,owner)
    if type(obj)~="table" then obj,name,owner=nil,obj,name end
    local functions=self.Functions[obj or "Global"]
    remove(self,functions and functions[name],owner)
end
function dispatcher:UnregisterAllFunctions(owner) removeAll(self.Functions,owner) end
function dispatcher:OnSecureFunc(obj,name,...)
    local callbacks=self.Functions[obj or "Global"][name]
    for id,v in pairs(callbacks) do
        v:Invoke(...)
        if v.OneTime then callbacks[id]=nil end
    end
end
function dispatcher:RegisterScript(frame,name,cb,once)
    if type(frame)~="table" or frame.IsObjectType and not frame:IsObjectType("frame") then
        print("Dispatcher:RegisterScript - ERROR - object passed to frame is not a UI Frame")
        return
    end
    if not frame:HasScript(name) then
        print("Dispatcher:RegisterScript - ERROR - frame does not have the script ["..name.."]")
        return
    end
    self.Scripts[frame]=self.Scripts[frame] or {}
    local scripts=self.Scripts[frame]
    if not scripts[name] then
        scripts[name]={}
        frame:HookScript(name,function(...) self:OnScript(frame,name,...) end)
    end
    return subscribe(self,scripts[name],"NextScriptID",name,cb,once)
end
function dispatcher:UnregisterScript(frame,name,owner)
    if self.Scripts[frame] and owner~=nil then remove(self,self.Scripts[frame][name],owner) end
end
function dispatcher:UnregisterAllScripts(owner) removeAll(self.Scripts,owner) end
function dispatcher:OnScript(frame,name,...)
    local scripts=self.Scripts[frame]
    dispatch(scripts and scripts[name],function(id) if scripts[name] then scripts[name][id]=nil end end,...)
end
function dispatcher:RegisterDebugEvent(name)
    local f=self.DebugFrame
    if not f.Events[name] then f:RegisterEvent(name); f.Events[name]=true end
end
function dispatcher:UnregisterDebugEvent(name)
    local f=self.DebugFrame
    if f.Events[name] then f:UnregisterEvent(name); f.Events[name]=nil end
end
function dispatcher:ToggleDebugEvent(name,absolute)
    if absolute==true or absolute~=false and not self.DebugFrame.Events[name] then self:RegisterDebugEvent(name)
    else self:UnregisterDebugEvent(name) end
end
function dispatcher:DebugAllEvents() self.DebugFrame:RegisterAllEvents() end
function dispatcher:ClearDebugEvents()
    self.DebugFrame:UnregisterAllEvents()
    wipe(self.DebugFrame.Events)
end
function dispatcher:OnDebugEvent(event,...)
    print("Dispatcher Debug - ",event)
    if self.DebugVerbose then for i,v in ipairs({...}) do print(("    [%s] %s"):format(i,tostring(v))) end end
end
function dispatcher:DumpEvents()
    for name,callbacks in pairs(self.Events) do
        print("["..name.."] = {")
        for id,v in pairs(callbacks) do print(("   [%s] = %s"):format(id,v.ToString and v:ToString() or tostring(v))) end
        print("},")
    end
end
bind("Dispatcher",dispatcher)
if Dispatcher.Initialize==dispatcher.Initialize then
    Dispatcher.Events,Dispatcher.Functions,Dispatcher.Scripts={},{},{}
    Dispatcher.DebugVerbose=false
    Dispatcher:Initialize()
end

-- Blizzard_TutorialQuestManager and Blizzard_TutorialRangeManager.
local quest={}
function quest:Initialize()
    self.Data,self.Callbacks,self.IsReinitializing={},{},false
    self:ReinitializeExistingQuests()
    Dispatcher:RegisterEvent("QUEST_ACCEPTED",self)
    Dispatcher:RegisterEvent("QUEST_LOG_UPDATE",self)
end
function quest:Shutdown()
    Dispatcher:UnregisterAll(self)
    self.Data,self.Callbacks={},{}
end
function quest:ReinitializeExistingQuests()
    self.IsReinitializing=true
    for i=1,C_QuestLog.GetNumQuestLogEntries() do
        local id=C_QuestLog.GetQuestIDForLogIndex(i)
        if id then self:QUEST_ACCEPTED(id) end
    end
    self:QUEST_LOG_UPDATE()
    self.IsReinitializing=false
end
function quest:AreQuestsPending()
    for _,q in pairs(self.Data) do if not q.Time_ObjectivesComplete then return true end end
    return false
end
local data={}
function data:AreObjectivesComplete() return self.Time_ObjectivesComplete~=nil end
function data:ObjectivesComplete() self.Time_ObjectivesComplete=GetTime() end
function data:Complete() self.Time_TurnedIn,self.IsComplete=GetTime(),true end
function data:GetActiveTime() if self.Time_ObjectivesComplete then return self.Time_ObjectivesComplete-self.Time_Accepted end end
function data:GetTotalTime() if self.Time_TurnedIn then return self.Time_TurnedIn-self.Time_Accepted end end
function data:GetTurnInMapID() return GetQuestUiMapID(self.QuestID) end
function quest:QUEST_ACCEPTED(id)
    local title=C_QuestLog.GetTitleForQuestID(id)
    if not title then return end
    local q=Mixin({QuestID=id,QuestTitle=title,Time_Accepted=GetTime(),
        WasReinitializedAccepted=TutorialQuestManager.IsReinitializing},data)
    self.Data[id]=q
    self:_DoCallback(self.Events.Quest_Accepted,q)
end
function quest:QUEST_LOG_UPDATE()
    for id,q in pairs(self.Data) do
        if not q.IsComplete then
            if not q.Time_ObjectivesComplete then
                if C_QuestLog.IsComplete(id) then
                    q:ObjectivesComplete()
                    self:_DoCallback(self.Events.Quest_ObjectivesComplete,q)
                else
                    self:_DoCallback(C_QuestLog.IsOnQuest(id)==true and self.Events.Quest_Updated or self.Events.Quest_Abandoned,q)
                end
            elseif C_QuestLog.IsQuestFlaggedCompleted(id) then
                q:Complete()
                self:_DoCallback(self.Events.Quest_TurnedIn,q)
            end
        end
    end
end
function quest:SimulateEvents(target)
    for _,q in pairs(self.Data) do
        if not q.IsComplete then
            self:_DoCallback(q.Time_ObjectivesComplete and self.Events.Quest_ObjectivesComplete or self.Events.Quest_Accepted,q,target)
        end
    end
end
function quest:_DoCallback(event,q,target)
    for obj in pairs(self.Callbacks) do
        if (not target or target==obj) and type(obj[event])=="function" then obj[event](obj,q) end
    end
end
function quest:RegisterForCallbacks(obj) self.Callbacks[obj]=true; self:SimulateEvents(obj) end
function quest:UnregisterForCallbacks(obj) self.Callbacks[obj]=nil end
bind("TutorialQuestManagerMixin",quest)
bind("TutorialQuestManager",quest)

local range={}
function range:Initialize() self.WatchList,self.Ticker={},nil end
function range:Shutdown() self.WatchList={}; self:_Update() end
function range:_Update()
    if next(self.WatchList) then
        if not self.Ticker then self.Ticker=C_Timer.NewTicker(1,function() self:_Check() end) end
    elseif self.Ticker then self.Ticker:Cancel(); self.Ticker=nil end
end
local function check(w)
    if w.Quest and (C_QuestLog.IsQuestFlaggedCompleted(w.Quest) or C_QuestLog.GetLogIndexForQuestID(w.Quest)==nil) then
        w.IsComplete=true
        return
    end
    local position
    if w.Type==TutorialRangeManager.Type.Unit then position=ClosestUnitPosition
    elseif w.Type==TutorialRangeManager.Type.Object then position=ClosestGameObjectPosition end
    local any,all=false,true
    for id,done in pairs(w.List) do
        if not done then
            local _,_,distance=position(id)
            if distance and distance<=w.Range then w.List[id]=true; w.Callback() end
        end
        if w.List[id] then any=true else all=false end
    end
    if w.Mode==TutorialRangeManager.Mode.Any then w.IsComplete=any else w.IsComplete=all end
end
function range:StartWatching(items,kind,distance,fn,mode,id)
    local w={List={},Type=kind,Range=distance,Callback=fn,Mode=mode or self.Mode.Any,Quest=id,IsComplete=false,Check=check}
    for _,item in ipairs(type(items)=="table" and items or {items}) do w.List[item]=false end
    table.insert(self.WatchList,w)
    self:_Update()
end
function range:_Check()
    local watches=self.WatchList
    for i=#watches,1,-1 do
        local w=watches[i]
        if w then
            w:Check()
            if self.WatchList~=watches then return end
            if w.IsComplete then table.remove(watches,i) end
        end
    end
    self:_Update()
end
bind("TutorialRangeManager",range)

local queue={}
function queue:Initialize() self:Reset() end
function queue:Reset() self.queue,self.currentTutorial=CreateFromMixins(DoublyLinkedListMixin),nil end
function queue:Add(t,...)
    local args={...}
    if t:CanBegin(args) then
        TutorialManager:DebugLog("    QUEUE ADD: "..t.class.name)
        self.queue:PushFront({tutorial=t,args=args})
    end
    self:CheckQueue()
end
function queue:CheckQueue()
    if self.currentTutorial then return end
    local item=self.queue:PopBack()
    local t=item and item.tutorial
    if t and not t.IsActive then
        self.currentTutorial,t.inProgress=t,true
        TutorialManager:DebugLog("    QUEUE START: "..t.class.name)
        t:Begin(item.args)
    end
end
function queue:NotifyDone(t)
    t.inProgress=false
    if self.currentTutorial==t then
        TutorialManager:DebugLog("    QUEUE COMPLETE: "..t.class.name)
        self.currentTutorial=nil
    end
    self:CheckQueue()
end
function queue:Status()
    TutorialManager:DebugLog("--------------START--------------")
    for i,item in self.queue:EnumerateNodes() do TutorialManager:DebugLog(i..": "..item.tutorial:Status()) end
    TutorialManager:DebugLog("---------------END---------------")
end
bind("TutorialQueue",queue)
TutorialQueue:Initialize()

-- TutorialManager plus Camelot/Blizzard_TutorialManagerOverrides.lua.
local class=Class_TutorialBase
local static={
    GlobalEnable=function(s) s.static.IsGlobalEnabled=true end,
    GlobalDisable=function(s) s.static.IsGlobalEnabled=false end,
    Debug=function(s,v) s.static.IsDebugging=v end,
    MakeExclusive=function(_,a,b) a:AddExclusiveTutorial(b); b:AddExclusiveTutorial(a) end,
    ColorDebugText=function(_,v) return "|cFF00FFFF"..tostring(v).."|r" end,
}
for key,fn in pairs(static) do
    put(class.static,key,"Class_TutorialBase.static."..key,fn)
    if not class[key] then class[key]=class.static[key] end
end
put(g,"DebugTutorials","DebugTutorials",function(value) Class_TutorialBase:Debug(value) end)
local manager={}
function manager:Initialize()
    EventRegistry:RegisterFrameEventAndCallback("SETTINGS_LOADED",self.OnSettingsLoaded,self)
    EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE",self.OnCVARsUpdated,self)
    self:Begin()
end
function manager:Begin()
    Class_TutorialBase:GlobalEnable()
    self.Tutorials,self.Watchers={},{}
    TutorialQuestManager:Initialize()
    TutorialRangeManager:Initialize()
    TutorialQueue:Initialize()
    self.IsActive=true
    EventRegistry:TriggerEvent("TutorialManager.TutorialsEnabled")
    self:DebugLog("TUTORIAL MANAGER ENABLED")
end
function manager:Shutdown()
    TutorialRangeManager:Shutdown()
    TutorialQuestManager:Shutdown()
    TutorialQueue:Reset()
    Class_TutorialBase:GlobalDisable()
    self:DebugLog("TUTORIAL MANAGER SHUTDOWN: ")
    for k,t in pairs(self.Tutorials) do if type(t)=="table" then self:ShutdownTutorial(k) end end
    for k,w in pairs(self.Watchers) do if type(w)=="table" then self:ShutdownWatcher(k) end end
    self.Tutorials,self.Watchers,self.IsActive={},{},false
    TutorialQueue:Reset()
    EventRegistry:TriggerEvent("TutorialManager.TutorialsDisabled")
    self:DebugLog("TUTORIAL MANAGER DISABLED")
end
function manager:OnSettingsLoaded()
    EventRegistry:TriggerEvent("TutorialManager.TutorialsInit")
    local setting=Settings.GetSetting("showTutorials")
    self.IsActive=setting and setting:GetValue() or false
    if self.IsActive then EventRegistry:TriggerEvent("TutorialManager.TutorialsEnabled")
    else self:DebugLog("TUTORIAL MANAGER DISABLED") end
end
function manager:ResetTutorials() EventRegistry:TriggerEvent("TutorialManager.TutorialsReset") end
function manager:CanShutdownTutorial() return true end
function manager:CanShowSupertrackTutorial() return false end
function manager:CanBootstrapNPE() return GetCVarBool("showNPETutorials") end
function manager:OnCVARsUpdated(cvar,value)
    if cvar~="showTutorials" or self.IsActive==(value=="1") then return end
    self.IsActive=value=="1"
    if self.IsActive then self:Begin() elseif self:CanShutdownTutorial() then self:Shutdown() end
end
function manager:DebugLog(text) if self.IsDebugging then print(text) end end
function manager:GetIsActive() return self.IsActive end
function manager:AddTutorial(t,override,args)
    if t and (t:Name() or override) then
        local key=override or t:Name()
        self.Tutorials[key]=t
        if t.OnAdded then self:DebugLog("  ADD TUTORIAL: "..key); t:OnAdded(args) end
    end
    return t
end
function manager:GetTutorial(k) return self.Tutorials[k] end
function manager:RemoveTutorial(k)
    local t=self:GetTutorial(k)
    if t then
        self.Tutorials[k]=nil
        if t.OnRemoved then t:OnRemoved() end
        self:DebugLog("  REMOVE TUTORIAL: "..k)
    end
end
function manager:Queue(k,...)
    self:DebugLog("    QUEUE: "..k)
    local t=self:GetTutorial(k)
    if t then TutorialQueue:Add(t,...) end
end
function manager:Finished(k)
    self:DebugLog("    FINISHED: "..k)
    local t=self:GetTutorial(k)
    if t then t:Complete(); TutorialQueue:NotifyDone(t) end
end
function manager:ShutdownTutorial(k)
    local t=self:GetTutorial(k)
    if t then self:DebugLog("    INTERRUPT: "..k); t:Interrupt() end
    self:RemoveTutorial(k)
end
function manager:AddWatcher(w,start,override,args)
    if w and (w:Name() or override) then
        local k=override or w:Name()
        self:StopWatcher(k)
        self.Watchers[k]=w
        self:DebugLog("  ADD WATCHER: "..k)
        if w.OnAdded then w:OnAdded(args) end
        if start then self:StartWatcher(k) end
    end
    return w
end
function manager:RemoveWatcher(k) self.Watchers[k]=nil; self:DebugLog("  REMOVE WATCHER: "..k) end
function manager:GetWatcher(k) return self.Watchers[k] end
function manager:StartWatcher(k)
    local w=self.Watchers[k]
    if w then w:Begin(); w:StartWatching(); self:DebugLog("    START WATCHER: "..k) end
end
function manager:StopWatcher(k,removeAfter)
    local w=self.Watchers[k]
    if not w then return end
    if w.StopWatching then w:StopWatching() end
    if removeAfter then w:Complete(); self:RemoveWatcher(k) end
end
function manager:ShutdownWatcher(k)
    self:StopWatcher(k)
    local w=self:GetWatcher(k)
    if w then self:DebugLog("    INTERRUPT: "..k); w:Interrupt() end
    self:RemoveWatcher(k)
end
local function completed(key,i,fn)
    EventUtil.ContinueOnVariablesLoaded(function() local value=GetCVarBitfield(key,i); fn(value) end)
end
function manager:CheckHasCompletedFrameTutorial(i,fn) completed("closedInfoFrames",i,fn) end
function manager:CheckHasCompletedTutorial(key,i,fn) completed(key,i,fn) end
function manager:TutorialStatus()
    print("--------------START--------------")
    for _,items in ipairs({self.Tutorials,self.Watchers}) do
        for key,t in pairs(items) do if type(t)=="table" then print(t.IsActive and "+ ACTIVE" or "- INACTIVE",key) end end
    end
    print("---------------END---------------")
end
bind("TutorialManager",manager)
TutorialManager.IsActive,TutorialManager.IsDebugging=false,false
TutorialManager.Tutorials,TutorialManager.Watchers={},{}
Class_TutorialBase.static.IsGlobalEnabled,Class_TutorialBase.static.IsDebugging=true,false

-- Blizzard_Tutorials.lua, profession registration and Camelot overrides.
local function global(name,fn) put(g,name,name,fn) end
global("CanShowProfessionEquipmentTutorial",function()
    return not GetCVarBool("professionToolSlotsExampleShown") or not GetCVarBool("professionAccessorySlotsExampleShown")
end)
global("PlayerHasPrimaryProfession",function() local a,b=GetProfessions(); return a or b end)
-- Blizzard_Tutorials.toc loads Camelot/Blizzard_TutorialsOverrides.lua last.
global("IsTalentTutorialEnabled",function() return false end)
global("IsStarterTalentTutorialEnabled",function() return false end)
global("GetTalentMicroButton",function() return TalentMicroButton end)
local function firstProfession()
    return PlayerHasPrimaryProfession() and not GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_FIRST_PROFESSION)
end
-- The census provides class tables without middleclass's constructor metatable.
-- Limit local instances to registration, watcher subscriptions and queue state.
local function profession(c)
    if c.new then return c:new() end
    local t={class=c,IsActive=false,IsComplete=false,IsEnabled=true}
    function t:Name() return self.class.name end
    function t:Begin() self.IsActive=true end
    function t:Complete()
        if self.IsActive then
            if self.StopWatching then self:StopWatching() end
            self.IsActive,self.IsComplete=false,true
        end
    end
    function t:Interrupt() if self.StopWatching then self:Complete() end; self.IsActive=false end
    if c==Class_FirstProfessionWatcher or c==Class_ProfessionInventoryWatcher then
        local gear=c==Class_ProfessionInventoryWatcher
        function t:StartWatching()
            if gear then Dispatcher:RegisterEvent("BAG_UPDATE_DELAYED",self) end
            Dispatcher:RegisterEvent("SKILL_LINES_CHANGED",self)
        end
        function t:StopWatching()
            if gear then Dispatcher:UnregisterEvent("BAG_UPDATE_DELAYED",self) end
            Dispatcher:UnregisterEvent("SKILL_LINES_CHANGED",self)
        end
        function t:SKILL_LINES_CHANGED()
            if gear then
                if CanShowProfessionEquipmentTutorial() then TutorialManager:Queue(Class_ProfessionGearCheckingService.name)
                else TutorialManager:StopWatcher(self:Name(),true) end
            elseif firstProfession() then TutorialManager:Queue(Class_FirstProfessionTutorial.name) end
        end
        if gear then t.BAG_UPDATE_DELAYED=t.SKILL_LINES_CHANGED end
    elseif c==Class_FirstProfessionTutorial then t.CanBegin=firstProfession
    elseif c==Class_ProfessionGearCheckingService then t.CanBegin=CanShowProfessionEquipmentTutorial
    else function t:CanBegin() return true end end
    return t
end
local game={}
function game:Initialize()
    EventRegistry:RegisterCallback("TutorialManager.TutorialsEnabled",self.OnTutorialsEnabled,self)
    EventRegistry:RegisterCallback("TutorialManager.TutorialsDisabled",self.OnTutorialsDisabled,self)
    EventRegistry:RegisterCallback("TutorialManager.TutorialsInit",self.OnTutorialsInit,self)
end
function game:OnTutorialsInit() AddEvokerTutorials(); AddRPETutorials() end
function game:OnTutorialsEnabled()
    if NewPlayerExperience and NewPlayerExperience:GetIsActive() then return end
    AddSpecAndTalentTutorials()
    AddFrameTutorials()
    AddDragonridingTutorials()
    AddPerksProgramTutorials()
    if CanShowProfessionEquipmentTutorial() then
        TutorialManager:AddTutorial(profession(Class_EquipProfessionGear))
        TutorialManager:AddTutorial(profession(Class_ProfessionGearCheckingService))
        TutorialManager:AddWatcher(profession(Class_ProfessionInventoryWatcher),true)
    end
    if PlayerHasPrimaryProfession() then SetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_FIRST_PROFESSION,true)
    else
        TutorialManager:AddTutorial(profession(Class_FirstProfessionTutorial))
        TutorialManager:AddWatcher(profession(Class_FirstProfessionWatcher),true)
    end
end
function game:OnTutorialsDisabled() self:Shutdown() end
function game:Shutdown() end
st.clientHooks=st.clientHooks or {}
st.clientHooks["GameTutorials.Shutdown"]=true
bind("GameTutorials",game)
