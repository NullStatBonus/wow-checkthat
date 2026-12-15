-- Forever middleclass and Blizzard_TutorialManager/Blizzard_TutorialBase.lua.
local st,installed,era,_,here,loadfile=...
if era or not rawget(_G,"Class_TutorialBase") then return end
local function record(path,source)
    if st.generated[path] then
        st.generated[path],st.installedFrom[path]=nil,source or "fake_tutorialbase.lua"
        installed[#installed+1]=path
    end
end
-- Share one root so instanceOf recognizes subclasses created by addons.
if st.generated.class then
    Object,class,instanceOf,subclassOf,includes=assert(loadfile(here.."/fake_middleclass.lua"))()
    for _,name in ipairs({"class","instanceOf","subclassOf","includes"}) do record(name) end
elseif st.installedFrom.class~="blizzard-ui" then return end
local base=class("TutorialBase")
for key,value in pairs(Class_TutorialBase.static) do base.static[key]=value end
Class_TutorialBase=base
local function each(list,method,...)
    for _,t in ipairs(list) do t[method](t,...) end
end
function base:initialize(parent)
    self._childTutorials,self._exclusiveTutorials,self._pointerTutorials,self._suppresses={},{},{},{}
    self._screenTutorial,self._MaxLevel,self._MaxCount,self._DelayFrame=nil,nil,nil,nil
    self.Parent=parent
    if parent then parent:_RegisterChild(self) end
    self.IsActive,self.IsEnabled,self.IsComplete=false,true,false
    self.IsSuppressed,self.AllowCompleteWhileSuppressed,self.IsSuppressedComplete=false,false,false
    self._Count=0
    if self.OnInitialize then self:OnInitialize() end
end
function base:DebugLog(name,extra)
    if base.static.IsDebugging then print(("%s - %s (%s)"):format(base:ColorDebugText(self.class.name),name,extra or "")) end
end
function base:Name() return self.class.name end
base.Status=base.Name
function base:_RegisterChild(t) table.insert(self._childTutorials,t) end
function base:AddExclusiveTutorial(t) table.insert(self._exclusiveTutorials,t) end
function base:InterruptChildren() each(self._childTutorials,"Interrupt",self) end
function base:SuppressChildren(...)
    self:DebugLog("SuppressChildren")
    each(self._childTutorials,"Suppress",...)
end
function base:UnsuppressChildren()
    self:DebugLog("UnsuppressChildren")
    each(self._childTutorials,"Unsuppress")
end
function base:Suppresses(...)
    for i=1,select("#",...) do
        local t=select(i,...)
        if instanceOf(base,t) then table.insert(self._suppresses,t) end
    end
end
function base:DelayWhileFrameVisible(frame) self._DelayFrame=frame end
function base:SetMaxCount(n) self._MaxCount=n end
function base:SetMaxLevel(level)
    self._MaxLevel=level
    if level and self.IsActive and UnitLevel("player")>level then self:Interrupt(self); return end
    Dispatcher:RegisterEvent("PLAYER_LEVEL_UP",self)
end
function base:PLAYER_LEVEL_UP(level)
    if self._MaxLevel and level>self._MaxLevel then self:Interrupt(self) end
end
function TutorialHelper:GetClass()
    local _,token=UnitClass("player")
    return token
end
record("TutorialHelper.GetClass")
function base:SetExclusiveClass(token)
    self.playerClass=TutorialHelper:GetClass()
    -- The client compares a boolean to the class token and uses this capitalization.
    if token and (token==self.playerCLass)==token then self:Interrupt(self) end
end
function base:Enable() self.IsEnabled=true end
function base:Disable()
    self.IsEnabled=false
    if self.IsActive then self:Interrupt() end
end
function base:Suppress(...)
    if not self.IsActive or self.IsSuppressed then return end
    self:DebugLog("Suppress")
    self.IsSuppressed=true
    if self.OnSuppressed then self:OnSuppressed(...) end
end
function base:Unsuppress()
    if not self.IsActive or not self.IsSuppressed then return end
    self:DebugLog("Unsuppress")
    self.IsSuppressed=false
    if self.OnUnsuppressed then self:OnUnsuppressed() end
    if self.IsSuppressedComplete then self:Complete() end
end
function base:Begin(...)
    if self.IsActive then self:DebugLog("Begin - Tutorial didn't begin because it's already active."); return end
    self:_DoBegin(...)
end
function base:ForceBegin(...) self:_DoBegin(...) end
function base:_DoBegin(...)
    self:DebugLog("Begin")
    if not base.IsGlobalEnabled then self:DebugLog("Begin Failed, Tutorials globally disabled"); return end
    if not self.IsEnabled then self:DebugLog("Begin Failed, Tutorial disabled"); return end
    if self._MaxLevel and UnitLevel("player")>self._MaxLevel then self:DebugLog("Begin Failed, player beyond Max Level"); return end
    if self._MaxCount and self._Count>=self._MaxCount then self:DebugLog("Begin Failed, Tutorial beyond Max Count"); return end
    self._Count=self._Count+1
    each(self._suppresses,"Suppress")
    each(self._exclusiveTutorials,"Interrupt",self)
    self.IsActive,self.IsSuppressed=true,false
    if self._DelayFrame and self._DelayFrame:IsVisible() then
        local args={...}
        Dispatcher:RegisterScript(self._DelayFrame,"OnHide",function()
            if self.IsActive then self:_DoOnBegin(unpack(args)) end
        end,true)
    else self:_DoOnBegin(...) end
end
function base:_DoOnBegin(...)
    if self.OnBegin then
        self:OnBegin(...)
        if not self.IsActive then
            self:DebugLog("OnBegin Complete - Shutting down","no longer active")
            self:_Shutdown()
        end
    end
end
function base:_Shutdown()
    self:DebugLog("_Shutdown")
    self.IsActive=false
    self:InterruptChildren()
    each(self._suppresses,"Unsuppress")
    self:HideScreenTutorial()
    self:HidePointerTutorials()
    Dispatcher:UnregisterAll(self)
    if self.OnShutdown then self:OnShutdown() end
end
function base:Complete(...)
    if not self.IsActive then return end
    if self.IsSuppressed and not self.AllowCompleteWhileSuppressed then self.IsSuppressedComplete=true; return end
    self:DebugLog("Complete")
    if self.OnComplete then self:OnComplete(...) end
    self.IsComplete=true
    self:_Shutdown()
end
function base:Interrupt(by,force)
    if not force and not self.IsActive then return end
    if by then self:DebugLog("Interrupt","interrupted by "..base:ColorDebugText(by.class.name))
    else self:DebugLog("Interrupted") end
    if self.OnInterrupt then self:OnInterrupt(by) end
    self:_Shutdown()
end

function base:ShowScreenTutorial(content,duration,position)
    self:DebugLog("ShowScreenTutorial")
    self._screenTutorial=TutorialMainFrame_Frame:ShowTutorial(content,duration,position)
end
function base:HideScreenTutorial()
    if not self._screenTutorial then return end
    self:DebugLog("HideScreenTutorial")
    TutorialMainFrame_Frame:HideTutorial(self._screenTutorial)
    self._screenTutorial=nil
end
for kind,name in pairs({SingleKey="SingleKey",DoubleKey="DoubleKey",Walk="Walk",MouseKeyboard="KeyboardMouseFrame"}) do
    local show,hide,frame="Show"..kind.."Tutorial","Hide"..kind.."Tutorial","Tutorial"..name.."_Frame"
    base[show]=function(self,content,duration,position)
        self:DebugLog(show)
        if kind=="SingleKey" or kind=="DoubleKey" then
            self._screenTutorial=_G[frame]:ShowTutorial(content,duration,position)
        else self._screenTutorial=_G[frame]:ShowTutorial() end
    end
    base[hide]=function(self)
        self:DebugLog(hide)
        self._screenTutorial=_G[frame]:HideTutorial()
    end
end
function base:ShowPointerTutorial(...)
    self:DebugLog("ShowPointerTutorial")
    self:HidePointerTutorials()
    return self:AddPointerTutorial(...)
end
function base:AddPointerTutorial(content,direction,anchor,x,y,point,backup,width)
    self:DebugLog("AddPointerTutorial")
    local id=TutorialPointerFrame:Show(content,direction,anchor,x,y,point,backup,width)
    table.insert(self._pointerTutorials,id)
    return id
end
function base:HidePointerTutorial(id)
    if #self._pointerTutorials==0 then return end
    self:DebugLog("HidePointerTutorial")
    TutorialPointerFrame:Hide(id)
end
function base:HidePointerTutorials()
    if #self._pointerTutorials==0 then return end
    self:DebugLog("HidePointerTutorials")
    for _,id in ipairs(self._pointerTutorials) do TutorialPointerFrame:Hide(id) end
end
for name,c in pairs({Object=Object,Class_TutorialBase=base}) do
    for _,part in ipairs({"static","__instanceDict"}) do
        for key,fn in pairs(c[part]) do
            if type(fn)=="function" then record(name.."."..part.."."..key) end
        end
    end
end

function st.installTutorialClass(c,source,alias)
    local name=alias or "Class_"..c.name
    _G[name]=c
    for key,fn in pairs(c.__instanceDict) do
        if type(fn)=="function" then record(name..".__instanceDict."..key,source) end
    end
end
