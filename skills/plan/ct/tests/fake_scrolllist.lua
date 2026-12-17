-- SharedXML Shared/Scroll/{ScrollController,ScrollBox,ScrollBoxStride} and Interpolator, both clients.
-- Keep source-loaded methods and the existing provider/frame lifecycle in fake_blizzard.
local st, installed = ...
local list = rawget(_G, "ScrollBoxListMixin")
if not list then return end
local L = {}
local function clamp(p) return math.max(0, math.min(1, p)) end

function L:SetHorizontal(horizontal) self.isHorizontal = horizontal end
function L:GetFrameExtent(frame)
    local w, h = frame:GetSize()
    return self:IsHorizontal() and w or h
end
function L:SetFrameExtent(frame, extent)
    if self:IsHorizontal() then frame:SetWidth(extent) else frame:SetHeight(extent) end
end
function L:GetUpper(frame) return self:IsHorizontal() and frame:GetLeft() or frame:GetTop() end
function L:GetLower(frame) return self:IsHorizontal() and frame:GetRight() or frame:GetBottom() end
function L:SelectCursorComponent(parent)
    local x,y = InputUtil.GetCursorPosition(parent)
    return self:IsHorizontal() and x or y
end
function L:SelectPointComponent(frame)
    return select(self:IsHorizontal() and 4 or 5, frame:GetPointByName("TOPLEFT"))
end
function L:OnMouseWheel(value)
    if value < 0 then self:ScrollIncrease(1) else self:ScrollDecrease(1) end
end
function L:ScrollIncrease(factor) self:ScrollInDirection(self:GetWheelPanPercentage() * (factor or 1), 1) end
function L:ScrollDecrease(factor) self:ScrollInDirection(self:GetWheelPanPercentage() * (factor or 1), -1) end
function L:GetIntervalRange()
    local p = self:GetVisibleExtentPercentage()
    return p > 0 and math.floor(1/p + MathUtil.Epsilon) - 1 or 0
end
local function snapped(p, range)
    return clamp(range > 0 and math.floor(p * range + .5) / range or p)
end
function L:ScrollInDirection(p, direction)
    if self:IsScrollAllowed() then
        local range = self.snapToInterval and self:GetIntervalRange() or 0
        if range > 0 then p = math.max(1/range, p) end
        self:SetScrollPercentage(snapped(self:GetScrollPercentage() + p * direction, range))
    end
    self:Update()
end
function L:SetScrollPercentageInternal(p)
    self.scrollPercentage = snapped(p, self.snapToInterval and self:GetIntervalRange() or 0)
    self:Update()
end
function L:SetInterpolateScroll(allowed) self.canInterpolateScroll = allowed end
function L:Interpolate(p, setter)
    local it, start = self:GetScrollInterpolator(), self:GetScrollPercentage()
    if it.Interpolate then
        it:Interpolate(start, p, .11, setter)
        return
    end
    -- The packaged controller owns a small interpolator state table.
    if it.interpolateTo and math.abs(start - p) < MathUtil.Epsilon then return end
    if it.timer then it.timer:Cancel() end
    it.interpolateTo = p
    local elapsed = 0
    local function step()
        elapsed = elapsed + GetTickTime()
        local u = clamp(elapsed / .11)
        setter(start + (p - start) * math.sin(u * math.pi * .5))
        if u >= 1 then
            if it.timer then it.timer:Cancel() end
            it.timer, it.interpolateTo = nil, nil
        end
    end
    step()
    if it.interpolateTo then it.timer = C_Timer.NewTicker(0, step) end
end

function L:GetLowerShadowTexture() return self.Shadows.Lower end
function L:GetUpperShadowTexture() return self.Shadows.Upper end
function L:SetLowerShadowAtlas(atlas, size) self:GetLowerShadowTexture():SetAtlas(atlas, size) end
function L:SetUpperShadowAtlas(atlas, size) self:GetUpperShadowTexture():SetAtlas(atlas, size) end
function L:SetShadowsFrameLevel(level) self.Shadows:SetFrameLevel(level) end
function L:SetShadowsScale(scale) self.Shadows:SetScale(scale) end
function L:SetShadowsShown(lower, upper)
    self:GetLowerShadowTexture():SetShown(lower)
    self:GetUpperShadowTexture():SetShown(upper)
end
function L:ApplyEdgeFade(...)
    if self:HasEdgeFade() then
        for i = 1, select("#", ...) do
            self:SetAlphaGradient(i-1, self.edgeFade:Clone():ScaleBy(clamp(select(i, ...))))
        end
    end
end
function L:SetScrollTargetOffset(offset)
    if not self:GetView() then return end
    local target = self:GetScrollTarget()
    if self:IsHorizontal() then
        target:SetPoint("TOPLEFT", self, "TOPLEFT", -offset, -self:GetTopPadding())
        target:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", -offset, self:GetBottomPadding())
    else
        target:SetPoint("TOPLEFT", self, "TOPLEFT", self:GetLeftPadding(), offset)
        target:SetPoint("TOPRIGHT", self, "TOPRIGHT", -self:GetRightPadding(), offset)
    end
    local p = self:GetScrollPercentage()
    self:TriggerEvent("OnScroll", p, self:GetVisibleExtentPercentage(), self:GetPanExtentPercentage())
    if self:ShouldUseShadowsForEdgeFade() then
        local scrollable = self:HasScrollableExtent()
        self:SetShadowsShown(scrollable and p < ScrollBoxConstants.ScrollEnd, scrollable and p > ScrollBoxConstants.ScrollBegin)
    end
    self:ApplyEdgeFade(self:CalculateEdgeFade())
end
function L:SetUpdateLocked(locked) self.updateLock = locked end
function L:IsUpdateLocked() return self.updateLock end
function L:IsAcquireLocked()
    local v = self:GetView()
    if v then return v.IsAcquireLocked and v:IsAcquireLocked() or false end
end
function L:Layout()
    local v = self:GetView()
    if v then
        if v.Layout then v:Layout(self) else v:LayoutFrames(self) end
        self:SetFrameExtent(self:GetScrollTarget(), 1)
    end
end
function L:Update(force)
    if self:IsUpdateLocked() or self:IsAcquireLocked() then return end
    local v = self:GetView()
    if not v or (v.IsInitialized and not v:IsInitialized()) then return end
    self:SetUpdateLocked(true)
    -- Packaged linear views lay out the full range when their provider changes.
    local changed = v.ValidateDataRange and v:ValidateDataRange(self)
    if changed or force then self:Layout() end
    self:SetScrollTargetOffset(self:GetDerivedScrollOffset() - (v.GetDataScrollOffset and v:GetDataScrollOffset(self) or 0))
    self:SetPanExtentPercentage(self:CalculatePanExtentPercentage())
    if changed then
        v:InvokeInitializers()
        self:TriggerEvent("OnDataRangeChanged", self:GetDataIndexBegin(), self:GetDataIndexEnd())
    end
    self:TriggerEvent("OnUpdate")
    self:SetUpdateLocked(false)
end
local function biaxial(self)
    local v = self:GetView()
    return v and v.HasBiaxalLayout and v:HasBiaxalLayout()
end
function L:OnScrollTargetSizeChanged()
    if biaxial(self) then self:FullUpdate(true) end
end
function L:OnSizeChanged(w,h)
    if biaxial(self) then self:FullUpdate(true) else self:Update(true) end
    self:TriggerEvent("OnSizeChanged", w, h, self:GetVisibleExtentPercentage())
end
function L:OnViewDataChanged() self:FullUpdate(true) end
function L:OnViewDataProviderReassigned() self:TriggerEvent("OnDataProviderReassigned") end
function L:OnViewAcquiredFrame(frame, data, new) self:TriggerEvent("OnAcquiredFrame", frame, data, new) end
function L:OnViewInitializedFrame(frame, data) self:TriggerEvent("OnInitializedFrame", frame, data) end
function L:OnViewReleasedFrame(frame, data) self:TriggerEvent("OnReleasedFrame", frame, data) end
function L:Rebuild(retain)
    local v = self:GetView()
    if v then self:SetDataProvider(v:GetDataProvider(), retain) end
end

function L:ReverseEnumerateDataProvider(first,last)
    local v = self:GetView()
    if v.ReverseEnumerateDataProvider then return v:ReverseEnumerateDataProvider(first,last) end
    local dp = v:GetDataProvider()
    local i = (last or dp:GetSize()) + 1
    return function()
        i = i - 1
        if i >= (first or 1) then return i, dp:Find(i) end
    end
end
function L:ReverseEnumerateDataProviderEntireRange()
    local v = self:GetView()
    if v.ReverseEnumerateDataProviderEntireRange then return v:ReverseEnumerateDataProviderEntireRange() end
    return self:ReverseEnumerateDataProvider()
end
function L:IsScrollToDataIndexSafe()
    local v = self:GetView()
    if v then return not v.IsScrollToDataIndexSafe or v:IsScrollToDataIndexSafe() end
end
function L:GetElementExtent(index) return self:GetView():GetElementExtent(index) end
function L:GetExtentUntil(index)
    local v, pad = self:GetView(), self:GetUpperPadding()
    if v.GetExtentUntil then return v:GetExtentUntil(self,index) + pad end
    if index == 0 or self:GetDataProviderSize() == 0 then return pad end
    local p = v:GetPadding()
    return pad + (index - 1) * (v:GetElementExtent() + (p and p.spacing or 0))
end
function L:SanitizeAlignment(align,extent)
    if not self:IsAlignmentOverlapIgnored() and extent > self:GetVisibleExtent() then return 0 end
    return align and clamp(align) or ScrollBoxConstants.AlignCenter
end
function L:ScrollToOffsetWithAdjustment(offset,extent,align,instant)
    align = self:SanitizeAlignment(align,extent)
    self:ScrollToOffset(offset + (extent - self:GetVisibleExtent()) * align, instant)
end
function L:ScrollToFrame(frame,align,instant)
    self:ScrollToOffsetWithAdjustment(self:SelectPointComponent(frame), self:GetFrameExtent(frame), align, instant)
end
function L:ScrollToElementDataIndex(index,align,offset,instant)
    if not self:GetView() then return end
    local data = self:FindElementData(index)
    if not data then return end
    local pos, extent = self:GetExtentUntil(index), self:GetElementExtent(index)
    if align == ScrollBoxConstants.AlignNearest then
        local current = self:GetDerivedScrollOffset()
        if pos + extent > current + self:GetVisibleExtent() then align = ScrollBoxConstants.AlignEnd
        elseif pos < current then align = ScrollBoxConstants.AlignBegin
        else return end
    end
    self:ScrollToOffsetWithAdjustment(pos - (offset or 0), extent, align or ScrollBoxConstants.AlignCenter, instant)
    return data
end
function L:ScrollToElementData(data,align,offset,instant)
    local v = self:GetView()
    if not v then return end
    if v.PrepareScrollToElementData then v:PrepareScrollToElementData(data) end
    local index = self:FindElementDataIndex(data)
    if index then return self:ScrollToElementDataIndex(index,align or ScrollBoxConstants.AlignCenter,offset or 0,instant) end
end
function L:ScrollToElementDataByPredicate(predicate,align,offset,instant)
    local v = self:GetView()
    if not v then return end
    if v.PrepareScrollToElementDataByPredicate then v:PrepareScrollToElementDataByPredicate(predicate) end
    local index = self:FindElementDataIndexByPredicate(predicate)
    if index then return self:ScrollToElementDataIndex(index,align or ScrollBoxConstants.AlignCenter,offset or 0,instant) end
end
function L:ScrollToNearest(index,offset,instant)
    self:ScrollToElementDataIndex(index,ScrollBoxConstants.AlignNearest,offset,instant)
end
function L:ScrollToNearestByPredicate(predicate,offset,instant)
    -- Both clients forward noInterpolation in the offset slot.
    self:ScrollToElementDataByPredicate(predicate,ScrollBoxConstants.AlignNearest,instant)
end

local function api(key, fn, replace)
    if st.generated[key] and rawget(_G,key) == st.generated[key] then
        installed[#installed+1] = key
    elseif not (replace and st.installedFrom[key] == "blizzard-ui") then return end
    _G[key] = fn
    st.generated[key], st.installedFrom[key] = nil, "fake_scrolllist.lua"
end

-- SharedXML/SecureScrollTemplates.lua supports both keyed and named children.
local function child(frame, key)
    local name = frame:GetName()
    return frame[key] or name and _G[name..key]
end
api("ScrollFrameTemplate_OnMouseWheel", function(frame, delta, bar)
    bar = bar or child(frame, "ScrollBar")
    local step = bar.scrollStep or bar:GetHeight()/2
    bar:SetValue(bar:GetValue() + (delta > 0 and -step or step))
end)
api("ScrollFrame_OnScrollRangeChanged", function(frame, _, range)
    local bar = child(frame, "ScrollBar")
    range = math.floor(range or frame:GetVerticalScrollRange())
    local value = math.min(bar:GetValue(), range)
    bar:SetMinMaxValues(0, range)
    bar:SetValue(value)
    local down, up, thumb = child(bar, "ScrollDownButton"), child(bar, "ScrollUpButton"), child(bar, "ThumbTexture")
    if range == 0 and frame.scrollBarHideable then
        bar:Hide(); down:Hide(); up:Hide(); thumb:Hide()
    else
        down:Show(); up:Show()
        if not frame.noScrollThumb then thumb:Show() end
        if range == 0 then up:Disable() else bar:Show() end
        down:SetEnabled(range > 0 and range - value > .005)
    end
    if frame.scrollBarHideable then
        local top, bottom, middle = child(frame,"Top"), child(frame,"Bottom"), child(frame,"Middle")
        local visible = frame:GetVerticalScrollRange() ~= 0
        if top and bottom then top:SetShown(visible); bottom:SetShown(visible) end
        if middle then middle:SetShown(visible) end
    end
end)

-- SharedXML/HybridScrollFrame.lua. A missing XML height would otherwise
-- make the source loop try to create infinitely many buttons.
api("HybridScrollFrame_CreateButtons", function(f, template, x, y, first, relative, dx, dy, point, previous)
    local target, name = f.scrollChild, f:GetName()
    local rows = f.buttons or {}
    local function row(i)
        return CreateFrame("BUTTON", name and (name.."Button"..i), target, template)
    end
    if not f.buttons then
        rows[1] = row(1)
        rows[1]:SetPoint(first or "TOPLEFT", target, relative or "TOPLEFT", x, y)
    end
    local height = rows[1]:GetHeight()
    assert(height > 0, "HybridScrollFrame_CreateButtons requires a positive row height for "..tostring(template))
    f.buttonHeight = math.floor(height + .5) - (dy or 0)
    local count = math.ceil(f:GetHeight()/height) + 1
    for i = #rows + 1, count do
        rows[i] = row(i)
        rows[i]:SetPoint(point or "TOPLEFT", rows[i-1], previous or "BOTTOMLEFT", dx or 0, dy or 0)
    end
    target:SetSize(f:GetWidth(), count * height)
    f:SetVerticalScroll(0)
    f:UpdateScrollChildRect()
    f.buttons = rows
    local bar = f.scrollBar
    bar:SetMinMaxValues(0, count * height)
    bar.buttonHeight = height
    bar:SetValueStep(height)
    bar:SetStepsPerPage(count - 2)
    bar:SetValue(0)
end, true)
api("HybridScrollFrame_GetButtons", function(f) return f.buttons end)
api("HybridScrollFrame_GetButtonIndex", function(f, button) return tIndexOf(f.buttons, button) end)
api("HybridScrollFrame_OnLoad",function(f) f:EnableMouse(true) end)
api("HybridScrollFrameScrollChild_OnLoad",function(f) f:GetParent().scrollChild=f end)
for key,direction in pairs({Up=1,Down=-1}) do
    local field="scroll"..key
    api("HybridScrollFrameScroll"..key.."_OnLoad",function(b)
        b:GetParent():GetParent()[field]=b
        b:Disable()
        b:RegisterForClicks("LeftButtonUp","LeftButtonDown")
        b.direction=direction
    end)
end
api("HybridScrollFrameScrollButton_OnClick",function(b,_,down)
    if not down then b:SetScript("OnUpdate",nil); return end
    b.timeSinceLast=b.timeToStart or -0.2
    b:SetScript("OnUpdate",HybridScrollFrameScrollButton_OnUpdate)
    HybridScrollFrame_OnMouseWheel(b.parent or b:GetParent():GetParent(),b.direction)
    PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
end)
api("HybridScrollFrameScrollButton_OnUpdate",function(b,elapsed)
    b.timeSinceLast=b.timeSinceLast+elapsed
    if b.timeSinceLast<(b.updateInterval or 0.08) then return end
    if not IsMouseButtonDown("LeftButton") then b:SetScript("OnUpdate",nil)
    elseif b:IsMouseOver() then
        local f=b.parent or b:GetParent():GetParent()
        HybridScrollFrame_OnMouseWheel(f,b.direction,b.stepSize or f.buttonHeight/3)
        b.timeSinceLast=0
    end
end)
api("HybridScrollBar_Disable",function(bar)
    bar:Disable()
    for _,key in ipairs({"ScrollDownButton","ScrollUpButton"}) do
        local b=child(bar,key)
        if b then b:Disable() end
    end
end)
api("HybridScrollFrame_ExpandButton",function(f,offset,height)
    f.largeButtonTop,f.largeButtonHeight=math.floor(offset+0.5),math.floor(height+0.5)
    HybridScrollFrame_SetOffset(f,f.scrollBar:GetValue())
end)
api("HybridScrollFrame_CollapseButton",function(f) f.largeButtonTop,f.largeButtonHeight=nil,nil end)
api("HybridScrollFrame_SetPercentageHeight",function(f,p) HybridScrollFrame_SetOffset(f,p*(f.totalHeight or 0)) end)
api("HybridScrollFrame_GetVisiblePercentage",function(f)
    local total=f.totalHeight or 0
    return total==0 and 0 or f.scrollChild:GetHeight()/total
end)
api("HybridScrollFrame_GetScrollPercentage",function(f)
    local range=(f.totalHeight or 0)-f.scrollChild:GetHeight()
    return range==0 and 0 or (f.offset or 0)/range
end)
api("HybridScrollFrame_ScrollToIndex",function(f,index,height)
    local top,visible=0,f:GetHeight()
    for i=1,index do
        local h=height(nil,i)
        if i==index then
            local offset=0
            if top+h>visible then
                local step=f.scrollBar:GetValueStep()
                local goal=top-math.max(0,visible-h)/2
                offset=goal+step-goal%step
                if offset>top then offset=offset-step end
            end
            f.scrollBar:SetValue(offset)
            break
        end
        top=top+h
    end
end)
api("HybridScrollFrame_SetOffset", function(f, offset)
    local h, top, large = f.buttonHeight, f.largeButtonTop, f.largeButtonHeight
    local index, pixels
    if f.dynamic then
        if offset < h then index, pixels = 0, offset else index, pixels = f.dynamic(offset) end
    elseif top and offset >= top then
        index = top / h
        if offset >= top + large then index = index + 1 + (offset - top - large)/h
        else pixels = offset - top end
    else
        index = offset / h
    end
    local changed = math.floor(f.offset or 0) ~= math.floor(index)
    f.offset = index
    if changed and f.update then f:update() end
    f:SetVerticalScroll(pixels or (index - math.floor(index))*h)
end)
api("HybridScrollFrame_UpdateButtonStates", function(f, value)
    local bar = f.scrollBar
    value = value or bar:GetValue()
    local low, high = bar:GetMinMaxValues()
    f.scrollUp:SetEnabled(value > low)
    f.scrollDown:SetEnabled(value < high)
    if value <= low or value >= high then bar.thumbTexture:Show() end
end)
api("HybridScrollFrame_OnValueChanged", function(bar, value)
    HybridScrollFrame_SetOffset(bar:GetParent(), value)
    HybridScrollFrame_UpdateButtonStates(bar:GetParent(), value)
end)
api("HybridScrollFrame_OnMouseWheel", function(f, delta, step)
    local bar = f.scrollBar
    if not bar:IsVisible() or not bar:IsEnabled() then return end
    step = step or f.stepSize or f.buttonHeight
    bar:SetValue(delta == 1 and math.max(0, bar:GetValue()-step) or math.min(f.range, bar:GetValue()+step))
end)
api("HybridScrollFrame_Update", function(f, total, displayed)
    local bar, range = f.scrollBar, math.floor(total - f:GetHeight() + .5)
    if bar and range > 0 then
        local _, old = bar:GetMinMaxValues()
        local atEnd = math.floor(bar:GetValue()) >= math.floor(old)
        bar:SetMinMaxValues(0, range)
        if atEnd and range < old then
            if math.floor(bar:GetValue()) ~= range then bar:SetValue(range)
            else HybridScrollFrame_SetOffset(f, range) end
        end
        bar:Enable()
        HybridScrollFrame_UpdateButtonStates(f)
        bar:Show()
    elseif bar then
        bar:SetValue(0)
        if bar.doNotHide then
            bar:Disable(); f.scrollUp:Disable(); f.scrollDown:Disable(); bar.thumbTexture:Hide()
        else bar:Hide() end
    end
    f.range, f.totalHeight = range, total
    f.scrollChild:SetHeight(displayed)
    f:UpdateScrollChildRect()
end)
api("HybridScrollFrame_SetDoNotHideScrollBar", function(f, keep)
    if not f.scrollBar or f.scrollBar.doNotHide == keep then return end
    f.scrollBar.doNotHide = keep
    HybridScrollFrame_Update(f, f.totalHeight or 0, f.scrollChild:GetHeight())
end)

-- Shared/Scroll/ScrollBox{Padding,BiaxalView,SequenceView}. Keep the
-- list provider and frame ownership implemented in fake_blizzard.
api("CreateScrollBoxBiaxalPadding", function(top, bottom, left, right, x, y)
    local p = { top = top or 0, bottom = bottom or 0, left = left or 0, right = right or 0,
        horizontalSpacing = x or 0, verticalSpacing = y or 0 }
    for _, key in ipairs({"top","bottom","left","right","horizontalSpacing","verticalSpacing"}) do
        local suffix = key:sub(1,1):upper()..key:sub(2)
        p["Get"..suffix] = function(self) return self[key] end
        p["Set"..suffix] = function(self, value) self[key] = value end
    end
    return p
end)
api("CreateScrollBoxListSequenceView", function(...)
    local v = CreateScrollBoxListLinearView()
    -- Keep the packaged list's frame ownership and share the direct mixin's geometry.
    local methods=ScrollBoxListSequenceViewMixin
    for key in ("SetPadding GetHorizontalSpacing GetVerticalSpacing GetExtentSpacing HasBiaxalLayout "
        .."GetVisibleWidth SetElementExtent SetElementSize SetElementSizeCalculator GetElementSizeCalculator "
        .."ClearElementSizeData ClearCachedData HasIdenticalElementSize GetIdenticalElementSize GetElementSize "
        .."GetElementExtent CalculateNumElementsInRow GetExtentTo GetExtentUntil CalculateDataIndices Layout"):gmatch("%S+") do
        v[key]=methods[key]
    end
    v.SetHorizontal=nil
    function v:GetScrollBox() return self.scrollBox end
    function v:GetScrollTarget() return self.scrollBox.ScrollTarget or self.scrollBox end
    function v:GetDataRange() return 1, #self.frames end
    local acquire = v.LayoutFrames
    function v:LayoutFrames(box)
        self.scrollBox, self.calculatedElementSizes = box, {}
        acquire(self, box)
        for i, row in ipairs(self.frames) do
            if not self.elementSize then
                local size = self.elementSizeCalculator and {self.elementSizeCalculator(i, self.dataByFrame[row])}
                    or {row:GetSize()}
                self.calculatedElementSizes[i] = size
            end
            row:SetSize(self:GetElementSize(i))
        end
        self:Layout(box)
    end
    v:SetPadding(...)
    return v
end)

-- Shared/Scroll/ScrollBoxLinearView.lua. A non-list view owns existing scrollable
-- children. Its extent is the sum of their sizes, spacing and the scroll box padding.
local linear={}
function linear:Init(...)
    ScrollBoxViewMixin.Init(self)
    self:SetPadding(...)
end
function linear:ReparentScrollChildren(...)
    local target=self:GetScrollTarget()
    for i=1,select("#",...) do
        local child=select(i,...)
        if child.scrollable then
            child:SetParent(target)
            self.frames[#self.frames+1]=child
        end
    end
end
function linear:GetPanExtent()
    if not self.panExtent then
        local first=self:GetFrames()[1]
        if first then self.panExtent=self:GetFrameExtent(first)+self:GetSpacing() end
    end
    return self.panExtent or 0
end
function linear:HasBiaxalLayout() return true end
function linear:GetDataScrollOffset(box) return box:GetUpperPadding() end
function linear:RecalculateExtent(box)
    local frames,extent=self:GetFrames(),0
    for _,frame in ipairs(frames) do extent=extent+self:GetFrameExtent(frame) end
    self:SetExtent(extent+math.max(0,#frames-1)*self:GetSpacing()+box:GetExtentPadding())
end

-- ScrollBox.lua shares alignment, shadows and size notifications across both views.
local base={}
for key in ([[GetLowerShadowTexture GetUpperShadowTexture SetLowerShadowAtlas SetUpperShadowAtlas
    SetShadowsFrameLevel SetShadowsScale SetShadowsShown ApplyEdgeFade SetScrollTargetOffset
    SetUpdateLocked IsUpdateLocked Layout OnScrollTargetSizeChanged OnSizeChanged SanitizeAlignment
    ScrollToOffsetWithAdjustment ScrollToFrame]]):gmatch("%S+") do base[key]=L[key] end
function base:ScrollInDirection(p,direction)
    ScrollControllerMixin.ScrollInDirection(self,p,direction)
    self:Update()
end
function base:SetScrollPercentageInternal(p)
    ScrollControllerMixin.SetScrollPercentage(self,p)
    self:Update()
end
function base:FullUpdate(immediate)
    if immediate then
        self:SetScript("OnUpdate",nil)
        self:FullUpdateInternal()
    else
        self:SetScript("OnUpdate",function(box)
            box:SetScript("OnUpdate",nil)
            box:FullUpdateInternal()
        end)
    end
end
function base:FullUpdateInternal()
    local resized=self:GetScript("OnSizeChanged")
    self:SetScript("OnSizeChanged",nil)
    local offset=self:GetDerivedScrollOffset()
    self:GetView():RecalculateExtent(self)
    local range=self:GetDerivedScrollRange()
    if range>0 then
        local delta=self:GetDerivedScrollOffset()-offset
        self:SetScrollPercentageInternal(self:GetScrollPercentage()-delta/range)
    else
        self:ScrollToBegin(ScrollBoxConstants.NoScrollInterpolation)
    end
    self:SetPanExtentPercentage(self:CalculatePanExtentPercentage())
    self:Update(true)
    self:TriggerEvent("OnLayout")
    self:SetScript("OnSizeChanged",resized)
end
local box={}
function box:Update(force)
    if self:IsUpdateLocked() then return end
    local view=self:GetView()
    if not view or not view:IsInitialized() then return end
    self:SetUpdateLocked(true)
    if force then self:Layout() end
    self:SetScrollTargetOffset(self:GetDerivedScrollOffset()-view:GetDataScrollOffset(self))
    self:SetUpdateLocked(false)
end

-- The older packaged scroll box binds data providers. Bind the non-list view
-- separately so it can position children and update offsets without a provider.
function box:SetView(view)
    if not view then error("ScrollBoxBaseMixin:SetView requires a valid view.") end
    if type(view.SetScrollBox)~="function" or type(view.IsHorizontal)~="function" then
        error("ScrollBoxBaseMixin:SetView requires a ScrollBoxViewMixin-compatible view.")
    end
    local old=self:GetView()
    local data=old and old.GetDataProvider and old:GetDataProvider()
    if old and old.Flush then old:Flush() end
    self.view=view
    view:SetScrollBox(self)
    local horizontal=view:IsHorizontal()
    self:SetHorizontal(horizontal)
    local upper,lower=self:GetUpperShadowTexture(),self:GetLowerShadowTexture()
    upper:ClearAllPoints()
    upper:SetPoint("TOPLEFT")
    upper:SetPoint(horizontal and "BOTTOMLEFT" or "TOPRIGHT")
    lower:ClearAllPoints()
    lower:SetPoint(horizontal and "TOPRIGHT" or "BOTTOMLEFT")
    lower:SetPoint("BOTTOMRIGHT")
    if data then view:SetDataProvider(data) end
    if old then self:FullUpdate(true) end
    view:ReparentScrollChildren(self:GetChildren())
    self:Update(true)
end
function box:GetDerivedExtent()
    local view=self:GetView()
    return view and view:GetExtent() or 0
end
function box:GetExtent() return self:GetFrameExtent(self:GetScrollTarget()) end
function box:SetScrollPercentage(value,instant)
    if ApproximatelyEqual(self:GetScrollPercentage(),value) then return end
    if not instant and self:CanInterpolateScroll() then
        self:Interpolate(value,self.scrollInternal)
    else self:SetScrollPercentageInternal(value) end
end
function box:ScrollToBegin(instant) self:SetScrollPercentage(0,instant) end
function box:ScrollToEnd(instant) self:SetScrollPercentage(1,instant) end
function box:ScrollToOffset(offset,instant)
    local range=self:GetDerivedScrollRange()
    if range>0 then self:SetScrollPercentage(offset/range,instant) end
end
-- Use the same callback registry as the installed RegisterCallback methods in mixed source mode.
local loadBox=ScrollBoxMixin.OnLoad
function box:OnLoad()
    loadBox(self)
    self.scrollInternal=GenerateClosure(self.SetScrollPercentageInternal,self)
    local target=self:GetScrollTarget()
    if not target then error("ScrollBoxBaseMixin:OnLoad expected a scroll target frame.") end
    target:RegisterCallback("OnSizeChanged",self.OnScrollTargetSizeChanged,self)
    self:SetShadowsFrameLevel(target:GetFrameLevel()+2)
    self:SetUpperShadowAtlas(self.upperShadow,TextureKitConstants.UseAtlasSize)
    self:SetLowerShadowAtlas(self.lowerShadow,TextureKitConstants.UseAtlasSize)
    self.panExtent=self.panExtent or 3
end
box.GetScrollInterpolator=ScrollControllerMixin.GetScrollInterpolator

-- Stock frames may already have copied a generated method.
local replaced={}
local oldUpdate=ScrollBoxMixin.Update
local function bind(name,methods,upgrade)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        local old=rawget(target,key)
        if st.generated[path] and old==st.generated[path] or upgrade and st.installedFrom[path]=="fake_blizzard.lua" then
            if st.generated[path] then installed[#installed+1]=path end
            if name~="ScrollBoxLinearViewMixin" then replaced[old]={key,fn,upgrade} end
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_scrolllist.lua"
        end
    end
end
bind("ScrollBoxListMixin",L)
bind("ScrollBoxLinearViewMixin",linear)
bind("ScrollBoxBaseMixin",base)
bind("ScrollBoxMixin",base)
bind("ScrollBoxMixin",box,true)
if st.installedFrom.CreateScrollBoxLinearView=="fake_blizzard.lua" then
    _G.CreateScrollBoxLinearView=function(top,bottom,left,right,spacing)
        return CreateAndInitFromMixin(ScrollBoxLinearViewMixin,top or 0,bottom or 0,left or 0,right or 0,spacing or 0)
    end
    st.installedFrom.CreateScrollBoxLinearView="fake_scrolllist.lua"
end
if next(replaced) then
    for _,frame in ipairs(st.frames) do
        if rawget(frame,"GetView")==list.GetView or rawget(frame,"GetView")==ScrollBoxMixin.GetView then
            local standalone=rawget(frame,"Update")==oldUpdate
            for old,change in pairs(replaced) do
                if (not change[3] or standalone) and rawget(frame,change[1])==old then frame[change[1]]=change[2] end
            end
        end
    end
end
