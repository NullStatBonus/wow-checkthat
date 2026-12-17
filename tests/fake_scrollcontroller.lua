-- Blizzard_SharedXML/Shared/Scroll/ScrollController.lua is identical on both tracks.
-- Leave loaded client functions and specialized ScrollBox / ScrollBar behavior intact.
local st,installed = ...
local g = _G
local function bind(name,methods)
    local t = name and g[name] or g
    for key,fn in pairs(methods) do
        local path = name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            installed[#installed+1]=path
            st.generated[path],st.installedFrom[path]=nil,"fake_scrollcontroller.lua"
        end
    end
end

local util={}
function util.GetFrameExtent(frame,horizontal)
    local w,h=frame:GetSize()
    return horizontal and w or h
end
function util.SetFrameExtent(frame,value,horizontal)
    if horizontal then frame:SetWidth(value) else frame:SetHeight(value) end
end
function util.GetUpper(frame,horizontal) return horizontal and frame:GetLeft() or frame:GetTop() end
function util.GetLower(frame,horizontal) return horizontal and frame:GetRight() or frame:GetBottom() end
function util.SelectCursorComponent(parent,horizontal)
    local x,y=g.InputUtil.GetCursorPosition(parent)
    return horizontal and x or y
end
function util.SelectPointComponent(frame,horizontal)
    return select(horizontal and 4 or 5,frame:GetPointByName("TOPLEFT"))
end
bind("ScrollDirectionUtil",util)
local controller={}
function controller:SetHorizontal(value) self.isHorizontal=value end
function controller:IsHorizontal() return self.isHorizontal end
function controller:SetFrameExtent(frame,value) g.ScrollDirectionUtil.SetFrameExtent(frame,value,self.isHorizontal) end
for _,key in ipairs({"GetFrameExtent","GetUpper","GetLower","SelectCursorComponent","SelectPointComponent"}) do
    controller[key]=function(self,frame) return g.ScrollDirectionUtil[key](frame,self.isHorizontal) end
end
bind("ScrollDirectionMixin",controller)

-- Blizzard_SharedXML/Interpolator.lua. The first sample is synchronous, even
-- when another frame will be needed. Retargeting cancels the old ticker.
local interpolation={}
function interpolation:GetInterpolateTo() return self.interpolateTo end
function interpolation:Cancel()
    self.interpolateTo=nil
    if self.timer then self.timer:Cancel(); self.timer=nil end
end
function interpolation:Interpolate(start,target,duration,setter,finished)
    if self.interpolateTo and g.ApproximatelyEqual(start,target) then return end
    self.interpolateTo=target
    if self.timer then self.timer:Cancel(); self.timer=nil end
    local elapsed=0
    local function tick()
        elapsed=elapsed+g.GetTickTime()
        local u=duration>0 and g.Saturate(elapsed/duration) or 1
        setter(self.interpolateFunc(start,target,u))
        if u<1 then return true end
        if finished then finished() end
        self:Cancel()
        return false
    end
    if tick() then self.timer=g.C_Timer.NewTicker(0,tick) end
end
local function linear(a,b,t) return a*(1-t)+b*t end
bind("InterpolatorUtil",{
    InterpolateLinear=linear,
    InterpolateEaseOut=function(a,b,t) return linear(a,b,math.sin(t*(math.pi*.5))) end,
})
bind("InterpolatorMixin",interpolation)
bind(nil,{
    CreateInterpolator=function(fn)
        local it=g.CreateFromMixins(g.InterpolatorMixin)
        it.interpolateFunc=fn or g.InterpolatorUtil.InterpolateEaseOut
        return it
    end,
    IsScrollController=function(object) return object.isScrollController end,
})

function controller:OnLoad()
    local defaults=g.ScrollControllerMixin.Defaults
    self.isScrollController=true
    self.panExtentPercentage=defaults.PanExtentPercentage
    self.allowScroll=true
    self.wheelPanScalar=self.wheelPanScalar or defaults.WheelPanScalar
end
function controller:IsScrollAllowed() return self.allowScroll end
function controller:SetScrollAllowed(value) self.allowScroll=value end
function controller:EnableSnapToInterval() self.snapToInterval=true end
function controller:GetIntervalRange()
    local visible=self:GetVisibleExtentPercentage()
    return visible>0 and math.floor(1/visible+g.MathUtil.Epsilon)-1 or 0
end
function controller:GetPanExtentPercentage() return self.panExtentPercentage end
function controller:SetPanExtentPercentage(value) self.panExtentPercentage=g.Saturate(value) end
function controller:GetWheelPanPercentage() return g.Saturate(self:GetPanExtentPercentage()*self.wheelPanScalar) end
function controller:GetScrollPercentage() return self.scrollPercentage or 0 end
function controller:SetScrollPercentage(value)
    local range=self.snapToInterval and self:GetIntervalRange() or 0
    if range>0 then value=g.Round(value/(1/range))/range end
    self.scrollPercentage=g.Saturate(value)
end
function controller:IsAtBegin() return g.ApproximatelyEqual(self:GetScrollPercentage(),0) end
function controller:IsAtEnd() return g.ApproximatelyEqual(self:GetScrollPercentage(),1) end
function controller:ScrollInDirection(value,direction)
    if not self:IsScrollAllowed() then return end
    local range=self.snapToInterval and self:GetIntervalRange() or 0
    if range>0 then value=math.max(1/range,value) end
    self:SetScrollPercentage(g.Saturate(self:GetScrollPercentage()+value*direction))
end
function controller:ScrollIncrease(factor)
    self:ScrollInDirection(self:GetWheelPanPercentage()*(factor or 1),g.ScrollControllerMixin.Directions.Increase)
end
function controller:ScrollDecrease(factor)
    self:ScrollInDirection(self:GetWheelPanPercentage()*(factor or 1),g.ScrollControllerMixin.Directions.Decrease)
end
function controller:OnMouseWheel(delta)
    if delta<0 then self:ScrollIncrease(1) else self:ScrollDecrease(1) end
end
function controller:CanInterpolateScroll() return self.canInterpolateScroll end
function controller:SetInterpolateScroll(value) self.canInterpolateScroll=value end
function controller:GetScrollInterpolator()
    if not self.interpolator then self.interpolator=g.CreateInterpolator(g.InterpolatorUtil.InterpolateEaseOut) end
    return self.interpolator
end
function controller:Interpolate(value,setter)
    self:GetScrollInterpolator():Interpolate(self:GetScrollPercentage(),value,.11,setter)
end
bind("ScrollControllerMixin",controller)
