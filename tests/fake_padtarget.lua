-- Forever Blizzard_GamepadTargeting/TargetLogic.lua. Model explicit input callbacks only.
local st,installed,era=...
local target=rawget(_G,"GamepadTargetLogic")
if era or not target then return end
local function bind(t,name,methods)
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if type(fn)=="function" and st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_padtarget.lua"
            installed[#installed+1]=path
        end
    end
end
-- Blizzard_GamepadSharedUtility/InputBindingStack/InputBindingManager.lua.
-- The factory and direct binding sets must observe the same stack.
local function checkCore(self)
    local active=self:IsOnlyCoreBindingSetActive()
    if active~=self.currentCoreBindingActive then
        for _,fn in ipairs(self.coreBindingListenerFunctions) do fn(active) end
        self.currentCoreBindingActive=active
    end
end
local function initStack(self)
    self.type,self.coreSet="InputBindingManager",nil
    self.bindingSetStack,self.activeBindings,self.coreBindingListenerFunctions={},{},{}
    self.currentCoreBindingActive,self.assumeCoreBindingsUsable=true,false
end
local function removeSet(stack,set)
    for i,v in ipairs(stack) do if v==set then table.remove(stack,i);return end end
end
local function checkSet(set,method)
    if set.type~="InputBindingSet" then
        error("Tried to call InputBindingManager:"..method.." with an incorrect type for bindingSet")
    end
end
local bindings={}
function bindings:Init()
    initStack(self)
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterGamepadInit(self,function() if self.coreSet then self.coreSet:BindAll() end end)
    InputUtil.RegisterGamepadUninit(self,function()
        self:ClearBindings()
        for key in self.coreSet:Iterator() do SetOverrideBinding(UIParent,false,key,"") end
    end)
end
function bindings:BindToCoreBindingActive(fn) table.insert(self.coreBindingListenerFunctions,fn) end
function bindings:IsOnlyCoreBindingSetActive()
    for _,set in ipairs(self.bindingSetStack) do
        if not set.treatBindsAsCore then return self.assumeCoreBindingsUsable end
    end
    return true
end
function bindings:AssumeCoreBindingsAreUsable(usable)
    self.assumeCoreBindingsUsable=usable
    checkCore(self)
end
function bindings:PeekName()
    local top=self.bindingSetStack[#self.bindingSetStack]
    return top and top.name or nil
end
function bindings:Contains(set)
    for _,v in ipairs(self.bindingSetStack) do if set==v then return true end end
    return false
end
function bindings:SetNewActiveKey(binding)
    local old=self.activeBindings[binding.key]
    if old and old~=binding then old:OnOverbound() end
    self.activeBindings[binding.key]=binding
end
function bindings:SetCoreBindingSet(set)
    checkSet(set,"SetCoreBindingSet")
    self.coreSet=set
    if InputUtil.IsGamepadUIEnabled() and #self.bindingSetStack==0 then set:BindAll() end
end
function bindings:AddBindingSet(set,top)
    checkSet(set,"AddBindingSet")
    local stack=self.bindingSetStack
    removeSet(stack,set)
    local last=stack[#stack]
    if last and last.stayOnTop and not top then
        table.remove(stack)
        table.insert(stack,set)
        set:BindAll()
        table.insert(stack,last)
        last:BindAll()
    else
        set.stayOnTop=top
        table.insert(stack,set)
        set:BindAll()
        if last then last:RunOnBuried() end
    end
    checkCore(self)
end
function bindings:RemoveSet(set)
    removeSet(self.bindingSetStack,set)
    local active={}
    for _,b in set:Iterator() do if b.isActive then active[#active+1]=b end end
    for _,b in ipairs(active) do
        local found=false
        for _,other in ipairs(self.bindingSetStack) do
            local nextBinding=other:GetBinding(b.key)
            if nextBinding then nextBinding:Bind();found=true end
        end
        if not found then
            local core=self.coreSet:GetBinding(b.key)
            if core then core:Bind()
            elseif b.Unbind then b:Unbind()
            else SetOverrideBinding(UIParent,false,b.key,"") end
        end
    end
    checkCore(self)
end
function bindings:ClearBindings()
    wipe(self.bindingSetStack)
    self.coreSet:BindAll()
    checkCore(self)
end
local manager=GamepadSharedUtility.InputBindingManager
bind(manager,"GamepadSharedUtility.InputBindingManager",bindings)
-- InputBindingSet and BindingSetFactory. Retain key ownership and overbound
-- callbacks without dispatching an input or replacing hardware bindings.
local setMixin={}
function setMixin:GetBinding(key) return self.bindings[key] end
function setMixin:Iterator() return pairs(self.bindings) end
function setMixin:BindAll()
    for _,b in self:Iterator() do b:Bind() end
end
function setMixin:RunOnBuried()
    for _,fn in ipairs(self.onBuried) do fn() end
end
local function cacheGroup(group)
    local set=setmetatable({type="InputBindingSet",name=group.name,treatBindsAsCore=group.treatBindsAsCore,
        bindings={},onBuried={}},{__index=setMixin})
    local function add(key,callback)
        local b={key=key,isActive=false}
        function b:Bind() manager:SetNewActiveKey(self);self.isActive=true end
        function b:OnOverbound()
            self.isActive=false
            if callback then callback() end
        end
        function b:Unbind() self.isActive=false end
        set.bindings[key]=b
    end
    for _,list in ipairs({group.buttons,group.functions}) do
        for _,row in pairs(list or {}) do
            for _,key in pairs(row.keys) do add(key,row.overboundCallback) end
        end
    end
    for key in pairs(group.axes or {}) do add(key) end
    return set
end
if manager.Init==bindings.Init then
    initStack(manager)
    st.gamepadBindingSet=cacheGroup
    manager.coreSet=cacheGroup({name="Core"})
end
local function nextMarker(reverse)
    local current=GetRaidTargetIndex("target")
    local max=Constants.RaidMarkerConsts.MAX_RAID_TARGETS_USER
    local first=reverse and max or 1
    local index=current and current+(reverse and -1 or 1) or first
    if index<1 or index>max then return nil end
    local nextIndex=GetNextAvailableRaidTargetMarkerIndex(index,reverse,false,true)
    if nextIndex==0 then
        if not current then return first end
        return nil
    end
    return nextIndex
end
bind(_G,nil,{GetNextFriendlyRaidTargetMarkerIndex=function() return nextMarker(false) end,
    GetNextHostileRaidTargetMarkerIndex=function() return nextMarker(true) end})
local m={}
function m:ConsumeModifier() self.wasModifierUsed=true end
function m:TargetNextFriendly() TargetNearestFriend(false);self:ConsumeModifier() end
function m:TargetNextHostile() TargetNearestEnemy(false);self:ConsumeModifier() end
function m:UnflipCamera()
    if self.isCameraYawFlipped then FlipCameraYaw(180);self.isCameraYawFlipped=false end
end
function m:FlipCamera(down)
    if down then FlipCameraYaw(180);self.isCameraYawFlipped=true else self:UnflipCamera() end
end
function m:ZoomCamera(_,y) self.zoomMagnitude=y end
function m:UpdateCameraZoom(dt)
    local y=self.zoomMagnitude
    if y<0 then CameraZoomOut(self.zoomSpeed*-y*dt)
    elseif y>0 then CameraZoomIn(self.zoomSpeed*y*dt) end
end
function m:OnAbilityUsed(unit,_,_,id)
    if unit=="player" and (not UnitExists("target") or UnitIsDead("target")) and C_Spell.IsSpellHarmful(id)
        and UnitExists("softenemy") then TargetUnit("softenemy") end
end
function m:UpdateSoftTargetInteract()
    local suppress=UnitAffectingCombat("player") and UnitExists("target") and UnitCanAttack("player","target")
    C_CVar.SetTempCVar("SoftTargetInteract",suppress and 0 or 1)
end
function m:OnTargetChanged() self:ConsumeModifier();self:UpdateSoftTargetInteract() end
function m:OnCombatEnter() self:UpdateSoftTargetInteract() end
function m:OnCombatExit() self:UpdateSoftTargetInteract() end
local events={UNIT_SPELLCAST_SENT="OnAbilityUsed",PLAYER_TARGET_CHANGED="OnTargetChanged",
    PLAYER_REGEN_DISABLED="OnCombatEnter",PLAYER_REGEN_ENABLED="OnCombatExit"}
function m:RegisterEventsForGamepad()
    for event,key in pairs(events) do EventRegistry:RegisterFrameEventAndCallback(event,self[key],self) end
end
function m:UnregisterEventsForGamepad()
    for event in pairs(events) do EventRegistry:UnregisterFrameEventAndCallback(event,self) end
end
function m:BeginTargeting(filter)
    if self.activeTargetFilter==filter then return end
    if self.activeTargetFilter~=nil then self:EndTargeting() end
    self.activeTargetFilter,self.wasModifierUsed=filter,false
    C_GamepadTargeting.SetFilter(filter)
    C_GamepadTargeting.Enable()
end
function m:EndTargeting()
    if self.activeTargetFilter==nil then return end
    local friendly=self.activeTargetFilter==Enum.GamepadTargetingFilters.Friendly
    local selected=C_GamepadTargeting.Disable()
    if not self.wasModifierUsed and not selected and CVarCallbackRegistry:GetCVarValueBool(
        friendly and "GamepadTabFriendlyTargetAction" or "GamepadTabHostileTargetAction") then
        if friendly then self:TargetNextFriendly() else self:TargetNextHostile() end
    end
    self.activeTargetFilter=nil
end
function m:OnTargetModifierChanged(_,active)
    if active~=GamepadTargetingState.NONE and GamepadSharedUtility.InputBindingManager:IsOnlyCoreBindingSetActive() then
        local filters=Enum.GamepadTargetingFilters
        self:BeginTargeting(active==GamepadTargetingState.FRIENDLY and filters.Friendly or filters.Hostile)
    else self:EndTargeting() end
end
function m:OnTargetModifierCancelled() self:ConsumeModifier();self:EndTargeting() end
function m:OnInputModifierStateChanged(_,down)
    if not GamepadMode.IsHUDBindingModifierDown() then self:UnflipCamera() end
    if down and GamepadMainActionBarFrame:IsShown() then
        GamepadMode.ActivateBindingGroup(self.hudModifierBindings)
        EventRegistry:RegisterForOnUpdate(self,self.UpdateCameraZoom)
    else
        GamepadMode.DeactivateBindingGroup(self.hudModifierBindings)
        EventRegistry:UnregisterForOnUpdate(self)
    end
end
local function setup(self)
    self.zoomMagnitude,self.isCameraYawFlipped,self.wasModifierUsed=0,false,true
    self.zoomSpeed=CVarCallbackRegistry:GetCVarNumberOrDefault("cameraZoomSpeed")
    local group=GamepadMode.CreateBindingGroup("GamepadHUDModifierBindings")
    group:AddFunctionBinding(GAMEPAD_STICK_LEFT_PRESS,CenterCamera)
    group:AddFunctionBinding(GAMEPAD_STICK_RIGHT_PRESS,GenerateClosure(self.FlipCamera,self),GAMEPAD_BUTTON_ANY_DOWN_OR_UP)
    group:AddAxisBinding(GAMEPAD_STICK_RIGHT,GenerateClosure(self.ZoomCamera,self))
    group:TreatAsCore()
    return group
end
function m:Init()
    self.hudModifierBindings=setup(self)
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterGamepadInit(self,GenerateClosure(self.RegisterEventsForGamepad,self))
    InputUtil.RegisterGamepadUninit(self,GenerateClosure(self.UnregisterEventsForGamepad,self))
    GamepadMode.RegisterTargetModifierStateChanged(GenerateClosure(self.OnTargetModifierChanged,self),self)
    GamepadMode.RegisterTargetModifierStateCancelled(GenerateClosure(self.OnTargetModifierCancelled,self),self)
    GamepadMode.RegisterInputModifierStateChangeCallback(GenerateClosure(self.OnInputModifierStateChanged,self),self)
    CVarCallbackRegistry:SetCVarCachable("GamepadTabHostileTargetAction")
    CVarCallbackRegistry:SetCVarCachable("GamepadTabFriendlyTargetAction")
    CVarCallbackRegistry:RegisterCallback("cameraZoomSpeed",function(_,v) self.zoomSpeed=v end)
end
bind(target,"GamepadTargetLogic",m)
-- Keep startup subscriptions opt-in. The stock binding object is available before activation.
if target.Init==m.Init and target.hudModifierBindings then
    local group=setup(target)
    bind(target.hudModifierBindings,"GamepadTargetLogic.hudModifierBindings",group)
    for k,v in pairs(group) do if type(v)~="function" then target.hudModifierBindings[k]=v end end
end
