-- Blizzard_GamepadSharedUtility/PromptedBindings, Forever.
local st,installed,era=...
if era then return end
local function bind(name,methods,live,target)
    target=target or name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] or live and st.installedFrom[path]=="blizzard-ui" then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_prompted.lua"
            installed[#installed+1]=path
        end
    end
end
-- The census SmartNavigation frame has no OnLoad-created callback state.
local nav={}
function nav:GetCurrentButton() return self.currentButton end
function nav:IsCurrentButton(b) return self.currentButton==b end
function nav:GetCurrentButtonContext()
    local b=self:GetCurrentButton()
    return b and b.buttonContext or nil
end
bind("SmartNavigationMixin",nav)
for k,v in pairs(nav) do SmartNavigation[k]=v end
if not SmartNavigation.callbackTables then
    for k,v in pairs(CallbackRegistryMixin) do
        if k~="OnLoad" and type(v)=="function" then SmartNavigation[k]=v end
    end
    CallbackRegistryMixin.OnLoad(SmartNavigation)
end
bind(nil,{
    SmartNavigation_IsFrameBlockingSmartNavClick=function(frame) return frame and frame.blockSmartNavClick end,
    SmartNavigation_IsCurrentButtonClickable=function()
        local b=SmartNavigation:GetCurrentButton()
        if not b then return false end
        return (not b.IsEnabled or b:IsEnabled()) and not SmartNavigation_IsFrameBlockingSmartNavClick(b)
    end,
})
local g=GamepadSharedUtility
local vis=PromptedBindingMixin.VISIBILITY_TYPE
local api,p,f={},{},{}
local function list(value)
    if type(value)=="table" then return value end
    return {value}
end
local function fields(t,opts,names)
    for k in names:gmatch("%w+") do if opts[k] then t[k]=list(opts[k]) end end
end
local function options(t,opts)
    t.visibilityType=opts.visibilityType or vis.ALWAYS
    fields(t,opts,"buttonContexts conditions")
    t.buttonContexts,t.conditions=t.buttonContexts or {},t.conditions or {}
end
local function funcs(t,opts)
    t.buttonUpDown=opts.buttonUpDown or GAMEPAD_BUTTON_ANY_DOWN
    fields(t,opts,"bindingFunctions")
end
local function hold(t,opts)
    t.buttonUpDown,t.holdTimer=GAMEPAD_BUTTON_ANY_DOWN_OR_UP,{}
    fields(t,opts,"holdTime onDown onTap onHeld onHeldReleased")
    t.holdTime=t.holdTime or {}
end
local function resolve(v)
    if type(v)=="function" then return v() end
    return v
end
local function met(t,ctx)
    if t.visibilityType==nil then return false end
    if #t.buttonContexts>0 and (not ctx or not tContains(t.buttonContexts,ctx)) then return false end
    for _,condition in ipairs(t.conditions) do if not condition() then return false end end
    return true
end
function p:Init(keys,name,overbound)
    self.keys,self.displayKeys,self.debugName=keys,keys,name
    self.overboundCallbacks=overbound or {}
    self.footerBinding={moreActionsMenuEntries={},customPromptFrame={}}
    self.customPromptFrames={}
end
function p:AddFooterBinding(opts)
    opts=opts or {}
    options(self.footerBinding,opts)
    self.footerBinding.label=opts.label
    fields(self.footerBinding,opts,"displayKeys")
end
function p:AddFooterFunction(opts) funcs(self.footerBinding,opts or {}) end
function p:AddFooterHoldFunction(opts) hold(self.footerBinding,opts or {}) end
function p:AddCustomPromptBinding(opts)
    opts=opts or {}
    local t={frame=opts.frame,onShowPassed=opts.onShowPassed,onShowFailed=opts.onShowFailed}
    options(t,opts)
    table.insert(self.customPromptFrames,t)
    return t
end
function p:AddCustomPromptFunction(t,opts) funcs(t,opts or {}) end
function p:AddCustomPromptHoldFunction(t,opts)
    hold(t,opts or {})
    if t.frame and t.frame.SetIsHoldAction then t.frame:SetIsHoldAction(true) end
end
function p:SetLabelFunction(fn) self.footerBinding.label=fn end
function p:SetVisibilityType(kind) self.footerBinding.visibilityType=kind end
function p:AddButtonContext(ctx) table.insert(self.footerBinding.buttonContexts,ctx) end
function p:AddCondition(fn) table.insert(self.footerBinding.conditions,fn) end
function p:SetCustomDisplayKey(key) self.footerBinding.displayKeys={key} end
function p:SetButtonEventsHandled(events) self.footerBinding.buttonUpDown=events end
function p:SetCustomPromptFrame(frame,pass,fail)
    local t=self.footerBinding.customPromptFrame
    t.frame,t.OnShowPassedConditionsCallback,t.OnShowFailedConditionsCallback=frame,pass,fail
end
function p:GetInputIconTemplate()
    local templates=InputPromptLegends.PromptTemplates
    if #self.keys==1 then return templates.StandardOneIcon end
    if #self.keys==2 then return templates.StandardTwoIcon end
end
function p:GetDisplayKeys() return self.displayKeys end
function p:GetKeyForIndex(i) return self.keys[i] end
function p:GetFooterBindingLabel() return resolve(self.footerBinding.label) end
function p:HasFooterBinding() return self.footerBinding.visibilityType~=nil and not self.footerBinding.customPromptFrame.frame end
function p:GetFooterBindingVisibility() return resolve(self.footerBinding.visibilityType) end
function p:IsFooterConditionMet() return met(self.footerBinding,SmartNavigation:GetCurrentButtonContext()) end
function p:IsAnyConditionMet()
    local ctx=SmartNavigation:GetCurrentButtonContext()
    if met(self.footerBinding,ctx) then return true end
    for _,t in ipairs(self.customPromptFrames) do if met(t,ctx) then return true end end
    return false
end
function p:IsAnyBindingAlwaysVisible()
    if self:GetFooterBindingVisibility()==vis.ALWAYS then return true end
    for _,t in ipairs(self.customPromptFrames) do if resolve(t.visibilityType)==vis.ALWAYS then return true end end
    return false
end
function p:ShouldShowFooterBinding()
    if not self:HasFooterBinding() then return false end
    local v=self:GetFooterBindingVisibility()
    return v==vis.ALWAYS or (self:IsFooterConditionMet() and v~=vis.NEVER)
end
function p:RequireTriggerBinding()
    local t=self.footerBinding
    if t.bindingFunctions or #t.moreActionsMenuEntries>0 or t.holdTime then return true end
    for _,custom in ipairs(self.customPromptFrames) do if custom.bindingFunctions or custom.holdTime then return true end end
    return false
end
function p:IsFooterHoldPrompt() return self.footerBinding.holdTime~=nil end
function p:IsHoldPrompt()
    if self:IsFooterHoldPrompt() then return true end
    for _,t in ipairs(self.customPromptFrames) do if t.holdTime then return true end end
    return false
end
function p:SetCustomPromptFrameShown(show)
    local custom=self.footerBinding.customPromptFrame
    if custom.frame then custom.frame:SetShown(show) end
    if not show then
        for _,t in ipairs(self.customPromptFrames) do t.frame:Hide() end
        return
    end
    if self:IsFooterConditionMet() then
        if custom.OnShowPassedConditionsCallback then custom.OnShowPassedConditionsCallback(custom.frame) end
    elseif custom.OnShowFailedConditionsCallback then custom.OnShowFailedConditionsCallback(custom.frame) end
    local ctx=SmartNavigation:GetCurrentButtonContext()
    for _,t in ipairs(self.customPromptFrames) do
        local v=resolve(t.visibilityType)
        local visible=v==vis.ALWAYS or (met(t,ctx) and v~=vis.NEVER)
        t.frame:SetShown(visible)
        if visible then
            if t.onShowPassed then t.onShowPassed(t.frame) end
        elseif t.onShowFailed then t.onShowFailed(t.frame) end
    end
end
function p:AddMoreActionsFooterBinding(opts)
    opts=opts or {}
    opts.label=opts.label or CONTEXT_ACTION_LABEL_MORE_ACTIONS
    self:AddFooterBinding(opts)
end
function p:AddMoreActionsEntry(label,fn,condition,checked)
    table.insert(self.footerBinding.moreActionsMenuEntries,{label=label,func=fn,condition=condition,isCheckedFunc=checked})
end
function p:AddMoreActionsSearchEntry(label,fn,condition)
    table.insert(self.footerBinding.moreActionsMenuEntries,{label=label,func=fn,condition=condition,isSearchEntry=true})
end
function p:AddMoreActionsRedEntry(label,fn,condition)
    table.insert(self.footerBinding.moreActionsMenuEntries,{label=label,func=fn,condition=condition,isRedEntry=true})
end
function p:AddTwoStateMoreActionsEntry(on,off,fn,enabled,condition)
    table.insert(self.footerBinding.moreActionsMenuEntries,{enabledLabel=on,disabledLabel=off,func=fn,isEnabledFunc=enabled,condition=condition})
end
function p:SetMoreActionsMenuOwnerRegion(owner) self.moreActionsMenuOwnerRegion=owner end
function p:SetMenuOpeningCallback(fn) self.onOpeningCallback=fn end
function p:SetMenuOpenedCallback(fn) self.onOpenedCallback=fn end
function p:SetMenuClosedCallback(fn) self.onClosedCallback=fn end
local function more(self)
    local entries=self.footerBinding.moreActionsMenuEntries
    if #entries==0 then return end
    local button=SmartNavigation:GetCurrentButton()
    local owner=resolve(self.moreActionsMenuOwnerRegion) or button
    if self.onOpeningCallback then self:onOpeningCallback() end
    local menu=MenuUtil.CreateContextMenu(owner,function(_,root)
        root:SetTag("MORE_CONTEXT_ACTIONS")
        for _,e in ipairs(entries) do
            if not e.condition or e.condition(button) then
                local label=e.label
                if e.isEnabledFunc then label=e.isEnabledFunc() and e.enabledLabel or e.disabledLabel end
                if e.isCheckedFunc then root:CreateCheckbox(label,e.isCheckedFunc,e.func,button):SetResponse(MenuResponse.Close)
                elseif e.isSearchEntry then root:CreateSearchEntry(label,e.func,button)
                elseif e.isRedEntry then root:CreateRedHighlightButton(label,e.func,button)
                else root:CreateButton(label,e.func,button) end
            end
        end
    end)
    if self.onOpenedCallback then self:onOpenedCallback(menu) end
    if self.onClosedCallback then menu:SetClosedCallback(function() self:onClosedCallback(menu) end) end
end
local function dispatch(t,i,down,frame,onTap)
    if not t.holdTime then
        local fn=t.bindingFunctions and t.bindingFunctions[i]
        if fn and (t.buttonUpDown==GAMEPAD_BUTTON_ANY_DOWN_OR_UP
            or t.buttonUpDown==(down and GAMEPAD_BUTTON_ANY_DOWN or GAMEPAD_BUTTON_ANY_UP)) then fn(down) end
    elseif down then
        if t.onDown and t.onDown[i] then t.onDown[i]() end
        local delay=t.holdTime[i]
        if frame and frame.BeginHold then frame:BeginHold(delay) end
        t.holdTimer[i]=C_Timer.NewTimer(delay,function()
            if t.onHeld and t.onHeld[i] then t.onHeld[i]() end
            t.holdTimer[i]=nil
        end)
    elseif t.holdTimer[i] then
        t.holdTimer[i]:Cancel()
        if frame and frame.EndHold then frame:EndHold() end
        if t.onTap and t.onTap[i] and (not onTap or onTap()) then t.onTap[i]() end
    elseif t.onHeldReleased and t.onHeldReleased[i] then t.onHeldReleased[i]() end
end
function p:TriggerBinding(i,down)
    local ctx=SmartNavigation:GetCurrentButtonContext()
    local footer=self.footerBinding
    local pass=met(footer,ctx)
    if pass then
        if down then more(self) end
        dispatch(footer,i,down,self.promptFrame)
    end
    local function allowTap()
        return not self:HasFooterBinding() or (footer.bindingFunctions and footer.bindingFunctions[i]) or footer.holdTime~=nil or pass
    end
    for _,t in ipairs(self.customPromptFrames) do if met(t,ctx) then dispatch(t,i,down,t.frame,allowTap) end end
end
local function cancel(t,i)
    if t.holdTimer and t.holdTimer[i] then t.holdTimer[i]:Cancel(); t.holdTimer[i]=nil end
end
function p:OnOverbound(i)
    cancel(self.footerBinding,i)
    for _,t in ipairs(self.customPromptFrames) do cancel(t,i) end
    if self.overboundCallbacks[i] then self.overboundCallbacks[i]() end
end
function api.CreateExtensiblePromptedBinding(keys,name,overbound)
    assert(type(name)=="string")
    return CreateAndInitFromMixin(PromptedBindingMixin,list(keys),name,overbound~=nil and list(overbound) or nil)
end
function api.CreatePromptedBinding(key,fn,label,name)
    if type(fn)=="string" then return g.CreateExtensiblePromptedBinding(key,fn,label) end
    local b=g.CreateExtensiblePromptedBinding(key,name or "PromptedBinding")
    b:AddFooterBinding({label=label})
    b:AddFooterFunction({bindingFunctions=fn})
    return b
end
function api.CreateDoublePromptedBinding(left,right,a,b,label,name)
    return g.CreatePromptedBinding({left,right},{a,b},label,name or "DoublePromptedBinding")
end
function api.CreateTapOrHoldPromptedBinding(key,delay,tap,held,label,down,released,overbound,name)
    local b=g.CreateExtensiblePromptedBinding(key,name or "TapOrHoldPromptedBinding",overbound)
    b:AddFooterBinding({label=label})
    b:AddFooterHoldFunction({holdTime=delay,onTap=tap,onHeld=held,onDown=down,onHeldReleased=released})
    return b
end
function api.CreateMoreActionsPromptedBinding(key)
    local b=g.CreateExtensiblePromptedBinding(key,"MoreActionsPromptedBinding")
    b:AddMoreActionsFooterBinding()
    return b
end

-- PromptedBindingFooter.lua
local order={GAMEPAD_FACE_BOTTOM,GAMEPAD_FACE_LEFT,GAMEPAD_FACE_TOP,GAMEPAD_DPAD_HORIZONTAL,GAMEPAD_DPAD_VERTICAL,
    GAMEPAD_DPAD,GAMEPAD_DPAD_LEFT,GAMEPAD_DPAD_TOP,GAMEPAD_DPAD_RIGHT,GAMEPAD_DPAD_BOTTOM,GAMEPAD_MENU_LEFT,
    GAMEPAD_MENU_RIGHT,GAMEPAD_SHOULDER_LEFT,GAMEPAD_SHOULDER_RIGHT,GAMEPAD_STICK_LEFT,GAMEPAD_STICK_LEFT_PRESS,
    GAMEPAD_STICK_RIGHT,GAMEPAD_STICK_RIGHT_VERTICAL,GAMEPAD_STICK_RIGHT_HORIZONTAL,GAMEPAD_STICK_RIGHT_PRESS,
    GAMEPAD_TRIGGER_LEFT,GAMEPAD_TRIGGER_RIGHT,GAMEPAD_FACE_RIGHT}
local align,overflow=PromptedBindingFooterMixin.ALIGNMENT_TYPE,PromptedBindingFooterMixin.OVERFLOW_TYPE
local parents={}
function f:Init(parent,name)
    self.parentFrame,self.debugName=parent,name or "PromptedBindingFooter"
    self.alignmentType,self.overflowType=align.LEFT,overflow.EXPAND
    self.xOffset,self.yOffset,self.disallowButtonContexts=0,0,false
    self.promptedBindings,self.promptedBindingsByKey,self.promptedBindingsActive={},{},{}
    self.inputLegend,self.isShown=nil,false
    parents[parent]=self
end
function f:AddPromptedBinding(b) table.insert(self.promptedBindings,b) end
function f:AddPromptedBindings(rows) for _,b in ipairs(rows) do self:AddPromptedBinding(b) end end
function f:AddFunctionBinding(key,fn)
    local b=g.CreatePromptedBinding(key,"FunctionPromptedBinding")
    b:AddFooterBinding({visibilityType=vis.NEVER})
    b:AddFooterFunction({bindingFunctions=fn})
    self:AddPromptedBinding(b)
    return b
end
local function add(self,key,name,label,conditions)
    local b=g.CreatePromptedBinding(key,name)
    b:AddFooterBinding({label=label,conditions=conditions})
    self:AddPromptedBinding(b)
    return b
end
function f:AddStandardSelectPrompt(label)
    return add(self,GAMEPAD_FACE_BOTTOM,"StandardSelectPromptedBinding",label or ACTION_LABEL_SELECT,SmartNavigation_IsCurrentButtonClickable)
end
function f:AddNonFallbackSelectPrompt(label)
    return add(self,GAMEPAD_FACE_BOTTOM,"NonFallbackSelectPromptedBinding",label or ACTION_LABEL_SELECT,
        {SmartNavigation_IsCurrentButtonClickable,function() return SmartNavigation:GetCurrentButtonContext()==nil end})
end
function f:AddStandardBackPrompt(label)
    return add(self,GAMEPAD_FACE_RIGHT,"StandardBackPromptedBinding",label or FRAME_ACTION_BACK)
end
function f:SetParentFrame(parent)
    if self.parentFrame==parent then return end
    self.parentFrame=parent
    if self.inputLegend then self:ApplyInputLegendAttachment() end
end
function f:SetAnchorOffsets(x,y) self.xOffset,self.yOffset=x,y; self:ApplyInputLegendAttachment() end
function f:SetAlignmentType(v) self.alignmentType=v; self:ApplyInputLegendAttachment() end
function f:SetOverflowType(v) self.overflowType=v; self:ApplyInputLegendAttachment() end
function f:SetCustomAnchor(anchor) self.customAnchor=anchor end
function f:UseWideBackground()
    self.useWideBackground=true
    if self.inputLegend then self.inputLegend:ApplyWideStyle() end
end
function f:GeneratePromptedBindingsByKey()
    self.promptedBindingsByKey={}
    for _,key in ipairs(order) do
        for _,b in ipairs(self.promptedBindings) do
            if b:GetKeyForIndex(1)==key then
                local rows=self.promptedBindingsByKey[key] or {}
                rows[#rows+1]=b
                self.promptedBindingsByKey[key]=rows
            end
        end
    end
end
function f:IsBindingGroupRequired()
    for _,b in ipairs(self.promptedBindings) do
        if (b:GetKeyForIndex(1) or b:GetKeyForIndex(2)) and b:RequireTriggerBinding() then return true end
    end
    return false
end
function f:Finalize()
    self:GeneratePromptedBindingsByKey()
    self.requiresBindingGroup=self:IsBindingGroupRequired()
    self:Refresh()
end
function f:GetPromptedBindingToDisplayForKey(key)
    local rows=self.promptedBindingsByKey[key]
    if not rows then return nil end
    for _,b in ipairs(rows) do if b:IsAnyConditionMet() then return b end end
    for _,b in ipairs(rows) do if b:IsAnyBindingAlwaysVisible() then return b end end
    return nil
end
function f:RefreshPromptedBindingsActive()
    self.promptedBindingsActive={}
    for _,key in ipairs(order) do
        local b=self:GetPromptedBindingToDisplayForKey(key)
        if b then table.insert(self.promptedBindingsActive,b) end
    end
end
function f:RefreshCustomFrameVisibility()
    for _,b in ipairs(self.promptedBindings) do b:SetCustomPromptFrameShown(false) end
    if self.isShown then for _,b in ipairs(self.promptedBindingsActive) do b:SetCustomPromptFrameShown(true) end end
end
function f:ApplyInputLegendAttachment()
    local legend=self.inputLegend
    if not legend then return end
    legend:ClearAllPoints()
    legend:SetParent(self.parentFrame)
    if self.customAnchor then self.customAnchor:SetPoint(legend)
    else
        local side=self.alignmentType==align.LEFT and "LEFT" or self.alignmentType==align.RIGHT and "RIGHT" or ""
        legend:SetPoint("TOP"..side,self.parentFrame,"BOTTOM"..side,self.xOffset,self.yOffset)
    end
    if self.overflowType==overflow.WRAP then legend:SetLegendWidth(self.parentFrame:GetWidth()) end
end
function f:RefreshInputLegend()
    if not self.inputLegend then
        self.inputLegend=InputPromptLegends.CreateInputLegend(self.parentFrame,self.debugName.."inputLegend",self.useWideBackground)
        self:ApplyInputLegendAttachment()
        for _,key in ipairs(order) do
            local rows=self.promptedBindingsByKey[key]
            local template=rows and rows[1]:GetInputIconTemplate()
            if template then
                self.inputLegend:GetOrCreatePromptFrameUsingTemplateAndInputs(template.name,rows[1]:GetDisplayKeys(),GAMEPAD_PROMPT_DIVIDER_SLASH)
            end
        end
    end
    local shown={}
    for _,b in ipairs(self.promptedBindingsActive) do if b:ShouldShowFooterBinding() then shown[#shown+1]=b end end
    self.inputLegend:RefreshWithPromptedBindings(shown)
    self.inputLegend:SetShown(self.isShown)
end
function f:RefreshBindingGroup()
    if not self.requiresBindingGroup then return end
    if self.bindings then
        if self.isShown then GamepadMode.DeactivateBindingGroup(self.bindings) end
        GamepadMode.UncacheBindingGroup(self.bindings)
    end
    self.bindings=GamepadMode.CreateBindingGroup(self.debugName)
    for _,b in ipairs(self.promptedBindingsActive) do
        for i=1,2 do
            local key=b:GetKeyForIndex(i)
            if key and b:RequireTriggerBinding() then
                self.bindings:AddFunctionBinding(key,GenerateClosure(b.TriggerBinding,b,i),GAMEPAD_BUTTON_ANY_DOWN_OR_UP,
                    GenerateFlatClosure(b.OnOverbound,b,i))
            end
        end
    end
    if self.isShown then GamepadMode.ActivateBindingGroup(self.bindings) end
end
function f:Refresh()
    self:RefreshPromptedBindingsActive()
    self:RefreshInputLegend()
    self:RefreshBindingGroup()
    self:RefreshCustomFrameVisibility()
end
function f:ShowAndActivateBindings()
    if self.isShown then return end
    self.isShown=true
    EventRegistry:RegisterCallback("Gamepad.RefreshFrameFocus",self.Refresh,self)
    SmartNavigation:RegisterCallback("SelectedButtonUpdated",GenerateClosure(self.Refresh,self),self)
    SmartNavigation:RegisterCallback("SelectedButtonEnabledStateChanged",GenerateClosure(self.Refresh,self),self)
    self:Refresh()
end
function f:HideAndDeactivateBindings()
    if not self.isShown then return end
    self.isShown=false
    if self.bindings then GamepadMode.DeactivateBindingGroup(self.bindings) end
    EventRegistry:UnregisterCallback("Gamepad.RefreshFrameFocus",self)
    SmartNavigation:UnregisterCallback("SelectedButtonUpdated",self)
    SmartNavigation:UnregisterCallback("SelectedButtonEnabledStateChanged",self)
    self.inputLegend:Hide()
    self:RefreshCustomFrameVisibility()
end
function api.CreatePromptedBindingFooter(parent,name)
    return CreateAndInitFromMixin(PromptedBindingFooterMixin,parent,name)
end
local suspend,ignore
local function ensureSuspend()
    if suspend then return end
    suspend=g.CreatePromptedBindingFooter(UIParent,"SuspendFooter")
    suspend:AddStandardSelectPrompt()
    suspend:AddStandardBackPrompt()
    suspend:Finalize()
end
function api.ShowSuspendFooterOnFrame(frame)
    if ignore then return end
    ensureSuspend()
    local copy=parents[frame]
    suspend:SetParentFrame(copy and copy.parentFrame or frame)
    suspend:SetAlignmentType(copy and copy.alignmentType or align.LEFT)
    suspend:SetOverflowType(copy and copy.overflowType or overflow.EXPAND)
    suspend:SetAnchorOffsets(copy and copy.xOffset or 0,copy and copy.yOffset or 0)
    suspend:SetCustomAnchor(copy and copy.customAnchor)
    suspend:ApplyInputLegendAttachment()
    suspend:ShowAndActivateBindings()
end
function api.HideSuspendFooter() if suspend then suspend:HideAndDeactivateBindings() end end
function api.ShowAndLockSuspendFooterOnFrame(frame)
    if ignore then return end
    ensureSuspend()
    suspend.lockedToFrame=frame
    g.ShowSuspendFooterOnFrame(frame)
end
function api.SetIgnoreSuspendFooter()
    ignore=true
    if g.IsSuspendFooterShown() then suspend:HideAndDeactivateBindings() end
end
function api.ClearIgnoreSuspendFooter() ignore=false end
function api.HideAndUnlockSuspendFooter()
    if suspend then suspend.lockedToFrame=nil; g.HideSuspendFooter() end
end
function api.IsSuspendFooterShown() return suspend and suspend.isShown end
function api.IsSuspendFooterLocked() return suspend and suspend.lockedToFrame end
-- Configured source captures its own SmartNavigation and button event tables.
-- Keep factories and their products together so live focus and event identity agree.
bind("PromptedBindingMixin",p,true)
bind("PromptedBindingFooterMixin",f,true)
bind("GamepadSharedUtility",api,true)

-- InputPrompts/InputLegendPromptGroup.lua
local templates=InputPromptLegends.PromptTemplates
templates.StandardOneIcon=templates.StandardOneIcon or {name="StandardOneIcon",template="InputPromptOneIconWithTextTemplate"}
templates.StandardTwoIcon=templates.StandardTwoIcon or {name="StandardTwoIcon",template="InputPromptTwoIconWithTextTemplate"}
local legend={}
local function background(frame)
    frame.backgroundSlot=frame:CreateTexture()
    frame.backgroundBorder=frame:CreateTexture()
end
local function createLegend(parent,key,wide)
    local l=Mixin(CreateFrame("Frame",nil,parent),InputPromptLegends.InputPromptLegendMixin)
    l:SetParentKey(key)
    l.promptMap,l.promptFrames,l.promptFramesAddOrder,l.actions={},{},{},{}
    l.wrapAroundRowWidth=false
    local c=CreateFrame("Frame",nil,l)
    l.promptContainerFrame=c
    c:SetPoint("TOPLEFT",l,"TOPLEFT")
    background(c)
    if wide then l:ApplyWideStyle() else l:ApplyDefaultStyle() end
    if parent and parent.GetFocusFrameGlow then
        local glow=parent:GetFocusFrameGlow()
        c:SetFrameStrata(glow:GetFrameStrata())
        c:SetFrameLevel(glow:GetFrameLevel()+1)
    else c:SetFrameLevel(4) end
    l:SetClampedToScreen(true)
    return l
end
local function style(frame,kind,level)
    frame.backgroundBorder:SetAtlas("gamepad-footer-slot-frame"..kind,true)
    frame:SetFrameLevel(level)
end
function legend:ApplyDefaultStyle()
    local c=self.promptContainerFrame
    c.backgroundSlot:ClearAllPoints()
    c.backgroundSlot:SetAllPoints()
    c.backgroundSlot:SetAtlas("gamepad-footer-slot-bg",true)
    c.backgroundSlot:SetAlpha(1)
    c.backgroundBorder:SetAllPoints()
    c.backgroundBorder:SetAtlas("gamepad-footer-slot-frameneutral",true)
    c.backgroundBorder:SetAlpha(1)
    c.backgroundBorder:Show()
end
function legend:ApplyWideStyle()
    local c=self.promptContainerFrame
    c.backgroundSlot:ClearAllPoints()
    c.backgroundSlot:SetPoint("CENTER")
    c.backgroundSlot:SetAtlas("gamepad-glues-footer-bga",true)
    c.backgroundSlot:SetAlpha(1)
    c.backgroundBorder:Hide()
end
function legend:GetOrCreatePromptFrameUsingTemplateAndInputs(name,keys,divider)
    local key=name..table.concat(keys)..(divider or "")
    if self.promptFrames[key] then return self.promptFrames[key] end
    local frame=CreateFrame("Frame",nil,self.promptContainerFrame,templates[name].template)
    self.promptFrames[key]=frame
    table.insert(self.promptFramesAddOrder,key)
    frame:SetPoint("TOPLEFT",0,0)
    for i,v in ipairs(keys) do frame:SetPromptInputIconKey(i,v) end
    if divider then frame:SetDividerType(divider) end
    frame.template=name
    return frame
end
function legend:RefreshWithPromptedBindings(bindings)
    for _,frame in pairs(self.promptFrames) do frame:Hide() end
    for _,b in ipairs(bindings) do
        local frame=self:GetOrCreatePromptFrameUsingTemplateAndInputs(b:GetInputIconTemplate().name,b:GetDisplayKeys(),GAMEPAD_PROMPT_DIVIDER_SLASH)
        b.promptFrame=frame
        frame:SetPromptText(b:GetFooterBindingLabel())
        frame:SetIsHoldAction(b:IsFooterHoldPrompt())
        if b:IsFooterConditionMet() then frame:EnablePrompt() else frame:DisablePrompt() end
        frame:Show()
    end
    self:ApplyDefaultPromptPositioning()
end
function legend:InitializePrompts() self:ApplyDefaultPromptPositioning() end
function legend:SetLegendWidth(width) self.wrapAroundRowWidth=true; self:SetWidth(width) end
function legend:AddModifierSection()
    local m=CreateFrame("Frame",nil,self)
    self.modifierFrame=m
    m:SetPoint("TOPLEFT",self,"TOPLEFT")
    background(m)
    m.backgroundSlot:SetAllPoints()
    m.backgroundSlot:SetAtlas("gamepad-footer-slot-bg",true)
    m.backgroundSlot:SetAlpha(1)
    m.backgroundBorder:SetAllPoints()
    style(m,"focused",5)
    self.promptContainerFrame.backgroundBorder:SetAlpha(1)
    local icon=CreateFrame("Frame",nil,m,"InputPromptOneIconTemplate")
    icon:SetPoint("LEFT",m,"LEFT",10,0)
    icon:SetPromptInputIconKey(1,GAMEPAD_SHOULDER_LEFT)
    local a=icon:CreateTexture(nil,"ARTWORK")
    m.arrowTexture=a
    a:SetAtlas("minimal-scrollbar-small-arrow-bottom-down")
    a:SetSize(10,10)
    a:SetPoint("LEFT",icon,"RIGHT",3,0)
    a:SetRotation(math.pi/2)
    m:SetWidth(23+icon:GetWidth()+a:GetWidth())
    self.promptContainerFrame:SetPoint("TOPLEFT",m,"TOPRIGHT",-6,0)
end
function legend:ApplyDefaultPromptPositioning()
    local c,m=self.promptContainerFrame,self.modifierFrame
    local width=self:GetWidth()-(m and m:GetWidth()-6 or 0)
    c:SetWidth(width)
    local used,y=0,-10
    for _,key in ipairs(self.promptFramesAddOrder) do
        local b=self.promptFrames[key]
        if b:IsShown() then
            local w=b:GetWidth()
            if used==0 then used=10
            elseif self.wrapAroundRowWidth and used+w+10>width then used,y=10,y-35 end
            b:SetPoint("TOPLEFT",c,used,y)
            used=used+w+15
        end
    end
    if not self.wrapAroundRowWidth then
        c:SetWidth(used-5)
        self:SetWidth(used-5+(m and m:GetWidth() or 0))
    end
    local height=34-y
    self:SetHeight(height)
    c:SetHeight(height)
    if m then m:SetHeight(height) end
end
function legend:ApplyFocusedStyleToModifierSection()
    local m=self.modifierFrame
    if m then style(m,"focused",5); m.arrowTexture:SetTexCoord(0,1,0,1); m.arrowTexture:SetAlpha(1) end
end
function legend:ApplyEnabledStyleToModifierSection()
    local m=self.modifierFrame
    if m then style(m,"enabled",4); m.arrowTexture:SetTexCoord(0,1,1,0); m.arrowTexture:SetAlpha(.7) end
end
function legend:ApplyFocusedStyleToPromptContainer() style(self.promptContainerFrame,"focused",5) end
function legend:ApplyNeutralStyleToPromptContainer() style(self.promptContainerFrame,"neutral",4) end
function legend:OnBackgroundAlphaChanged()
    self.promptContainerFrame.backgroundSlot:SetAlpha(1)
    self.promptContainerFrame.backgroundBorder:SetAlpha(1)
    if self.modifierFrame then self.modifierFrame.backgroundSlot:SetAlpha(1) end
end
bind("InputPromptLegends.InputPromptLegendMixin",legend,false,InputPromptLegends.InputPromptLegendMixin)
bind("InputPromptLegends",{CreateInputLegend=createLegend})

-- Blizzard_SharedXML/Shared/InputIcons/InputIconTexture.lua
local icon={}
function icon:SetInputKey(key)
    assert(type(key)=="string","Passed in button must be a string type")
    self.mappedButtonKey=key
    self:RefreshIconTextures()
end
function icon:SetIsHoldAction(holdAction) self.isHoldAction=holdAction; self:RefreshIconTextures() end
function icon:SetHoldState(holding)
    self.HoldIndicatorBG:SetShown(not holding)
    self.HoldIndicator:SetShown(not holding)
    self.LoadBarBG:SetShown(holding)
    self.LoadBarGlow:SetShown(holding)
    self.LoadBar:SetShown(holding)
    self.SpinnerTip:SetShown(holding)
end
function icon:BeginHold(duration)
    if not self.isHoldAction then assertsafe(false); return end
    self:SetHoldState(true)
    self.HoldAnim.LoadBarGlowAnim:SetDuration(duration)
    self.HoldAnim.LoadBarAnim:SetDuration(duration)
    self.HoldAnim.SpinnerTipAnim:SetDuration(duration)
    self.HoldAnim:Play()
end
function icon:EndHold()
    if not self.isHoldAction then assertsafe(false); return end
    self.HoldAnim:Stop()
end
function icon:OnHoldAnimFinished() self:SetHoldState(false) end
function icon:OnHoldAnimStopped() self:SetHoldState(false) end
function icon:SetUsableState(state)
    if self.usableState~=state then
        self.usableState=state
        self:SetTextureState(({1,4,5})[state])
    end
end
function icon:SetPressable() self:SetUsableState(1) end
function icon:SetFocused() self:SetUsableState(2) end
function icon:SetDisabled() self:SetUsableState(3) end
bind("InputIconTextureMixin",icon)

-- InputPrompts/InputPrompts.lua
local prompt={}
local spacing={
    [GAMEPAD_PROMPT_DIVIDER_PLUS]={FRONT_PADDING=4,BACK_PADDING=4,Y_OFFSET=0,HEIGHT=16,WIDTH=16},
    [GAMEPAD_PROMPT_DIVIDER_SLASH]={FRONT_PADDING=2,BACK_PADDING=2,Y_OFFSET=-2,HEIGHT=24,WIDTH=16},
}
function prompt:GetInputIconControl(i) return self.InputIcons[i] end
function prompt:GetPromptTextControl() return self.ControlDescText end
function prompt:GetIconDividerControl(i) return self.IconDividers[i] end
function prompt:SetPromptInputIconKey(i,key)
    if self.InputIcons[i] then self.InputIcons[i]:SetInputKey(key) end
    return false
end
function prompt:SetPromptText(text)
    local label=self.ControlDescText
    if label then label.FontString:SetText(text); label:SetWidth(label.FontString:GetWidth()) end
    self:RefreshInputPromptSize()
end
function prompt:SetPromptFont(font)
    local label=self.ControlDescText
    label.FontString:SetFontObject(font)
    label:SetWidth(label.FontString:GetWidth())
    self:RefreshInputPromptSize()
end
function prompt:SetUseDropShadow(value)
    for _,b in ipairs(self.InputIcons or {}) do b.useDropShadow=value; b:RefreshIconTextures() end
end
for _,method in ipairs({"SetIsHoldAction","BeginHold","EndHold","SetPressable","SetDisabled","SetFocused"}) do
    prompt[method]=function(self,...)
        for _,b in ipairs(self.InputIcons or {}) do b[method](b,...) end
    end
end
function prompt:EnablePrompt()
    self:SetPressable()
    for _,d in ipairs(self.IconDividers or {}) do d:SetPressable() end
    if self.ControlDescText then self.ControlDescText:SetAlpha(1) end
end
function prompt:DisablePrompt()
    self:SetDisabled()
    for _,d in ipairs(self.IconDividers or {}) do d:SetDisabled() end
    if self.ControlDescText then self.ControlDescText:SetAlpha(.5) end
end
prompt.ApplyInactiveEnabledPromptStyling=prompt.DisablePrompt
function prompt:EnableOrDisablePrompt(value) if value then self:EnablePrompt() else self:DisablePrompt() end end
function prompt.GetDividerSpacingInfo(key) return spacing[key] end
function prompt:GetDividerSpacingForPrompt() if self.IconDivider1 then return spacing[self.IconDivider1.mappedButtonKey] end end
function prompt:SetDividerType(key)
    local s=spacing[key]
    if not s or not self.IconDividers or not self.InputIcons then return end
    for i,d in ipairs(self.IconDividers) do
        d:SetInputKey(key)
        local left,right=self.InputIcons[i],self.InputIcons[i+1]
        if left then d:SetPoint("LEFT",left,"RIGHT",s.FRONT_PADDING,s.Y_OFFSET) end
        if right then right:SetPoint("LEFT",d,"RIGHT",s.BACK_PADDING,-s.Y_OFFSET) end
        d:SetSize(s.WIDTH,s.HEIGHT)
    end
    self:RefreshInputPromptSize()
end
function prompt:SetInputIconSize(i,x,y)
    if self.InputIcons[i] then self.InputIcons[i]:SetSize(x,y) end
    self:RefreshInputPromptSize()
end
function prompt:RefreshInputPromptSize()
    local w,h=0,0
    for _,b in ipairs(self.InputIcons or {}) do w,h=w+b:GetWidth(),math.max(h,b:GetHeight()) end
    for _,d in ipairs(self.IconDividers or {}) do
        local s=spacing[d.mappedButtonKey]
        w,h=w+s.FRONT_PADDING+s.WIDTH+s.BACK_PADDING,math.max(h,s.HEIGHT)
    end
    local label=self.ControlDescText
    if label then w,h=w+4+label:GetWidth(),math.max(h,label:GetHeight()) end
    self:SetSize(w,h)
end
function prompt:OnLoad()
    if self.IconDivider1 then self:SetDividerType(GAMEPAD_PROMPT_DIVIDER_PLUS) end
    for i=1,3 do
        local k="Icon"..i
        if self[k] then self:SetPromptInputIconKey(i,self[k]); self[k]=nil end
    end
    if self.Text then self:SetPromptText(self.Text); self.Text=nil end
    if self.Font then self:SetPromptFont(self.Font); self.Font=nil end
    if self.useDropShadow then self:SetUseDropShadow(self.useDropShadow); self.useDropShadow=nil end
    self:RefreshInputPromptSize()
end
bind("InputPromptMixin",prompt)
