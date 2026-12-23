-- Blizzard_SharedXML/Shared/Scroll/{ScrollBar,MinimalScrollBar,TrimScrollBar}.
local st,installed,era=...
local C,dirs=ScrollControllerMixin,ScrollControllerMixin.Directions
local function bind(name,methods)
    local t=_G[name]
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        local src=st.installedFrom[path]
        if st.generated[path] and t[key]==st.generated[path] then
            installed[#installed+1]=path
        elseif src~="fake_blizzard.lua" and not (key=="OnLoad" and src=="blizzard-ui"
            and (name=="ScrollBarMixin" or name=="WowTrimScrollBarMixin")) then
            fn=nil
        end
        if fn then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_scrollbar.lua"
        end
    end
end

local b={}
for key,fn in pairs(C) do if type(fn)=="function" then b[key]=fn end end
function b:GetBackStepper() return self.Back end
function b:GetForwardStepper() return self.Forward end
function b:GetThumbAnchor() return self.thumbAnchor or "TOPLEFT" end -- ScrollBar.xml
function b:GetPanRepeatDelay() return self.panDelay end
function b:GetPanRepeatTime() return self.panRepeatTime end
function b:GetTrackExtent() return self:GetFrameExtent(self:GetTrack()) end
function b:DisableControls()
    self.Back:SetEnabled(false)
    self.Forward:SetEnabled(false)
    self:GetThumb():SetEnabled(false)
    self:GetThumb():Hide()
end
if not era then
    function b:InitializeNarration()
        self.Back.NarrationGetName=function() return NARRATION_OBJECT_SCROLL_UP_BUTTON end
        self.Forward.NarrationGetName=function() return NARRATION_OBJECT_SCROLL_DOWN_BUTTON end
    end
end
-- The template loader does not resolve dotted global KeyValues or all EventButton intrinsics.
local function eventButton(button)
    if button.RegisterCallback then return end
    for key,fn in pairs(CallbackRegistryMixin) do
        if not button[key] and type(fn)=="function" then button[key]=fn end
    end
    CallbackRegistryMixin.OnLoad(button)
    button.Event={OnMouseDown="OnMouseDown",OnMouseUp="OnMouseUp",OnEnter="OnEnter",OnLeave="OnLeave"}
    for event in pairs(button.Event) do
        button:HookScript(event,function(widget,...)
            if event=="OnMouseUp" or widget:IsEnabled() then widget:TriggerEvent(event,...) end
        end)
    end
end
local sourceLoad=st.installedFrom["ScrollBarMixin.OnLoad"]=="blizzard-ui" and ScrollBarMixin.OnLoad
function b:OnLoad()
    -- Era can load EventFrame from source while keeping packaged scrollbar
    -- callbacks. The source registry initializes callbackTables only.
    if st.installedFrom["ScrollBarMixin.RegisterCallback"]=="fake_blizzard.lua" and not rawget(self,"callbacks") then
        self.callbacks={}
    end
    if not self.Back or not self.Forward or not self:GetThumb() then return C.OnLoad(self) end
    self.Back.direction=self.Back.direction or dirs.Decrease
    self.Forward.direction=self.Forward.direction or dirs.Increase
    local thumb=self:GetThumb()
    eventButton(self.Back)
    eventButton(self.Forward)
    eventButton(thumb)
    if sourceLoad then return sourceLoad(self) end
    C.OnLoad(self)
    self.visibleExtentPercentage=0
    local level=self:GetFrameLevel()
    self.Track:SetFrameLevel(level+2)
    self.Track:SetScript("OnMouseDown",function(...) self:OnTrackMouseDown(...) end)
    for _,stepper in ipairs({self.Back,self.Forward}) do
        stepper:SetFrameLevel(level+3)
        stepper:RegisterCallback("OnMouseDown",function() self:OnStepperMouseDown(stepper) end,self)
    end
    thumb:SetFrameLevel(level+3)
    thumb:RegisterCallback("OnMouseDown",function(...) self:OnThumbMouseDown(...) end,self)
    self.scrollInternal=function(value) self:SetScrollPercentageInternal(value) end
    self.onButtonMouseUp=function(_,button) if button=="LeftButton" then self:UnregisterUpdate() end end
    self:DisableControls()
    self.Track:SetScript("OnSizeChanged",function() self:Update() end)
    if not era then self:InitializeNarration() end
end
function b:Init(visible,pan)
    C.SetScrollPercentage(self,0)
    self:SetPanExtentPercentage(pan)
    self:SetVisibleExtentPercentage(visible)
end
function b:SetVisibleExtentPercentage(p)
    self.visibleExtentPercentage=Saturate(p)
    self:Update()
end
function b:HasScrollableExtent()
    local p=self:GetVisibleExtentPercentage()
    return p>MathUtil.Epsilon and p<1-MathUtil.Epsilon
end
function b:ScrollToBegin(immediate) self:SetScrollPercentage(0,immediate) end
function b:ScrollToEnd(immediate) self:SetScrollPercentage(1,immediate) end
function b:EnableInternalPriority() self.internalPriority=true end
function b:SetScrollPercentage(value,immediate)
    if self.internalPriority and self.requireInternalScope and not self.internalScope then return end
    if not immediate and self:CanInterpolateScroll() then self:Interpolate(value,self.scrollInternal)
    else self:SetScrollPercentageInternal(value) end
end
local function notify(self)
    self:Update()
    self:TriggerEvent("OnScroll",self:GetScrollPercentage())
end
function b:SetScrollPercentageInternal(value)
    C.SetScrollPercentage(self,value)
    notify(self)
end
function b:ScrollInDirection(value,direction)
    C.ScrollInDirection(self,value,direction)
    notify(self)
end
function b:ScrollStepInDirection(dir) self:ScrollInDirection(self:GetPanExtentPercentage(),dir) end
function b:ScrollWheelInDirection(dir) self:ScrollInDirection(self:GetWheelExtent(),dir) end
function b:ScrollPageInDirection(dir)
    local p=self:GetVisibleExtentPercentage()
    if p>0 and p<1 then self:ScrollInDirection(.95/(1/p-1),dir) end
end
function b:SetScrollAllowed(allow)
    if self:IsScrollAllowed()==allow then return end
    C.SetScrollAllowed(self,allow)
    self:Update()
    self:TriggerEvent("OnAllowScrollChanged",allow)
end
function b:SetThumbExtent(extent)
    extent=math.max(self.minThumbExtent,extent)
    local track=self:GetTrackExtent()
    self:SetFrameExtent(self:GetThumb(),math.min(extent,track))
    return math.min(extent,track),extent>track
end
function b:SetHideIfUnscrollable(hide) self.hideIfUnscrollable=hide; self:Update() end
function b:SetHideTrackIfThumbExceedsTrack(hide) self.hideTrackIfThumbExceedsTrack=hide; self:Update() end
function b:Update()
    if not self.Back or not self.Forward or not self:GetThumb() then return end
    local thumb,track=self:GetThumb(),self:GetTrackExtent()
    local extent,clamped=self:GetFrameExtent(thumb),false
    if self.fixedThumbExtent or self.useProportionalThumb then
        extent,clamped=self:SetThumbExtent(self.fixedThumbExtent or track*self:GetVisibleExtentPercentage())
    end
    local back,forward=ScrollUtil.GetScrollableDirections(self)
    self.Back:SetEnabled(back)
    self.Forward:SetEnabled(forward)
    local delta=(track-extent)*self:GetScrollPercentage()
    local anchor=self:GetThumbAnchor()
    thumb:SetPoint(anchor,self.Track,anchor,self.isHorizontal and delta or 0,self.isHorizontal and 0 or -delta)
    local has=self:HasScrollableExtent()
    thumb:SetShown(has and not clamped)
    thumb:SetEnabled(has and self:IsScrollAllowed())
    self.Track:SetShown(not self.hideTrack and not (clamped and self.hideTrackIfThumbExceedsTrack))
    if self.hideIfUnscrollable then self:SetShown(has) end
end
function b:IsThumbMouseDown() return self:GetThumb():GetButtonState()=="PUSHED" end
function b:CanCursorStepInDirection(dir)
    local cursor=self:SelectCursorComponent(self)
    if dir==dirs.Decrease then
        local upper=self:GetUpper(self:GetThumb())
        if self.isHorizontal then return cursor<upper end
        return cursor>upper
    end
    local lower=self:GetLower(self:GetThumb())
    if self.isHorizontal then return cursor>lower end
    return cursor<lower
end
function b:CallInternalScope(fn,...)
    self.internalScope=true
    fn(...)
    self.internalScope=false
end
function b:UnregisterUpdate()
    self:SetScript("OnUpdate",nil)
    self.requireInternalScope=nil
end
local function repeatScroll(self,dir,stepper)
    local scroll=stepper and self.ScrollStepInDirection or self.ScrollPageInDirection
    scroll(self,dir)
    self.requireInternalScope=true
    local elapsed,delay,interval=0,self:GetPanRepeatDelay(),self:GetPanRepeatTime()
    self:SetScript("OnUpdate",function(_,dt)
        if stepper and stepper.leave then return end
        elapsed=elapsed+dt
        if elapsed>delay then
            elapsed,delay=0,interval
            if stepper or self:CanCursorStepInDirection(dir) then self:CallInternalScope(scroll,self,dir) end
        end
    end)
end
function b:OnStepperMouseDown(stepper)
    repeatScroll(self,stepper.direction,stepper)
    stepper:RegisterCallback("OnEnter",function() stepper.leave=nil end,self)
    stepper:RegisterCallback("OnLeave",function() stepper.leave=true end,self)
    stepper:RegisterCallback("OnMouseUp",self.onButtonMouseUp,self)
end
function b:OnTrackMouseDown(_,name)
    if name~="LeftButton" or not self:HasScrollableExtent() or not self:IsScrollAllowed() then return end
    for _,dir in ipairs({dirs.Decrease,dirs.Increase}) do
        if self:CanCursorStepInDirection(dir) then
            repeatScroll(self,dir)
            self.Track:SetScript("OnMouseUp",self.onButtonMouseUp)
            return
        end
    end
end
function b:OnThumbMouseDown(_,name)
    if name~="LeftButton" then return end
    self.requireInternalScope=true
    local start,p=self:SelectCursorComponent(self),self:GetScrollPercentage()
    local span=self:GetTrackExtent()-self:GetFrameExtent(self:GetThumb())
    if not self.isHorizontal then span=-span end
    self:SetScript("OnUpdate",function()
        local delta=self:SelectCursorComponent(self)-start
        self:CallInternalScope(self.SetScrollPercentage,self,Saturate(p+delta/span))
    end)
    self:GetThumb():RegisterCallback("OnMouseUp",self.onButtonMouseUp,self)
end
bind("ScrollBarMixin",b)
-- The source trim loader closes over its isolated ScrollBarMixin, bypassing the XML fixes.
bind("WowTrimScrollBarMixin",{OnLoad=function(self)
    ScrollBarMixin.OnLoad(self)
    if self.hideBackground then self.Background:Hide() end
    if self.hideBackplate then self.Backplate:Hide() end
    if self.backplateAlpha then self.Backplate:SetAlpha(self.backplateAlpha) end
end})
for _,trim in ipairs({false,true}) do
    local step,thumb={},{}
    function step:OnLoad()
        if trim then self:SetDisplacedRegions(1,-1,self.Texture,self.Overlay)
        else
            ButtonStateBehaviorMixin.OnLoad(self)
            self:SetDisplacedRegions(1,-1,self.Texture)
            self:DesaturateIfDisabled()
        end
    end
    function step:GetAtlas()
        if trim then
            if not self:IsEnabled() then return self.disabledTexture end
            if self:IsDown() then return self.downTexture end
            return self.upTexture
        end
        if self:IsEnabled() then
            if self.down then return self.downTexture end
            if self.over then return self.overTexture end
        end
        return self.normalTexture
    end
    function step:OnButtonStateChanged()
        self.Texture:SetAtlas(self:GetAtlas(),true)
        if trim then self.Overlay:SetShown(self:IsOver()) end
    end
    function thumb:OnLoad()
        if trim then self:OnButtonStateChanged()
        else
            ButtonStateBehaviorMixin.OnLoad(self)
            self:DesaturateIfDisabled()
        end
    end
    function thumb:GetAtlas()
        local prefix="up"
        if not self:IsEnabled() then
            if trim then prefix="disabled" end
        elseif not trim and self.down then prefix="down"
        elseif self.over then prefix="over" end
        return self[prefix.."MiddleTexture"],self[prefix.."BeginTexture"],self[prefix.."EndTexture"]
    end
    function thumb:OnButtonStateChanged()
        local mid,first,last=self:GetAtlas()
        self.Middle:SetAtlas(mid,true)
        self.Begin:SetAtlas(first,true)
        self.End:SetAtlas(last,true)
    end
    function thumb:OnSizeChanged(width,height)
        if trim then self:OnButtonStateChanged() end
        local info=C_Texture.GetAtlasInfo(self.Middle:GetAtlas())
        local horiz=self.isHorizontal
        local size=horiz and width or height
        if horiz then self.Middle:SetWidth(size) else self.Middle:SetHeight(size) end
        local extent=info and (horiz and info.width or info.height)
        if not extent then return end
        local fraction=size/extent
        if not trim then fraction=math.min(1,fraction) end
        self.Middle:SetTexCoord(0,horiz and fraction or 1,0,horiz and 1 or fraction)
    end
    bind(trim and "WowTrimScrollBarStepperMixin" or "MinimalScrollBarStepperScriptsMixin",step)
    bind(trim and "WowScrollBarThumbScriptsMixin" or "MinimalScrollBarThumbScriptsMixin",thumb)
end
