-- Blizzard_SharedXML/LayoutFrame.lua. Both clients share the base and resize
-- methods. Their GetSize helpers differ when the upper bound is below the minimum.
local st,installed,era=...
if not rawget(_G,"ResizeLayoutMixin") then return end
local function hook() end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_resizelayout.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_SharedXMLBase/FrameUtil.lua. GetScaledRect returns screen pixels.
local function unscaled(child,scale)
    local left,bottom,width,height=child:GetScaledRect()
    if left==nil then return 1,1,1,1,true end
    return left/scale,bottom/scale,width/scale,height/scale
end
local function compare(a,b)
    if a.layoutIndex==b.layoutIndex and a~=b then
        GMError(("Duplicate layoutIndex found: %d for %s (vis = %s, shown = %s) and %s (vis = %s, shown = %s)"):format(
            a.layoutIndex,tostring(a.GetDebugName and a:GetDebugName() or "unnamed"),
            tostring(a.IsVisible and a:IsVisible() or "novis"),tostring(a.IsShown and a:IsShown() or "noshown"),
            tostring(b.GetDebugName and b:GetDebugName() or "unnamed"),
            tostring(b.IsVisible and b:IsVisible() or "novis"),tostring(b.IsShown and b:IsShown() or "noshown")))
    end
    return a.layoutIndex<b.layoutIndex
end
bind(nil,{GetUnscaledFrameRect=unscaled,LayoutIndexComparator=compare})

local base={GetAdditionalRegions=hook,OnCleaned=hook}
function base:IgnoreLayoutIndex() return false end
function base:OnShow() if not self.skipLayoutOnShow then self:Layout() end end
function base:MarkIgnoreInLayout(region,...)
    if region then
        region.ignoreInLayout=true
        self:MarkIgnoreInLayout(...)
    end
end
function base:AddLayoutChildren(children,...)
    for i=1,select("#",...) do
        local region=select(i,...)
        if not region.ignoreInLayout and (not self.ignoreAllChildren or region.includeInLayout)
            and (region:IsShown() or region.includeAsLayoutChildWhenHidden)
            and (self:IgnoreLayoutIndex() or region.layoutIndex) then
            children[#children+1]=region
        end
    end
end
function base:GetLayoutChildren()
    local children={}
    self:AddLayoutChildren(children,self:GetChildren())
    self:AddLayoutChildren(children,self:GetRegions())
    self:AddLayoutChildren(children,self:GetAdditionalRegions())
    if not self:IgnoreLayoutIndex() then table.sort(children,LayoutIndexComparator) end
    return children
end
function base:Layout() assert(false) end -- abstract
function base:OnUpdate() if self:IsDirty() then self:Layout() end end
function base:MarkDirty()
    self.dirty=true
    self:SetScript("OnUpdate",self.OnUpdate)
    local parent=self:GetParent()
    while parent do
        if parent.IsLayoutFrame and parent:IsLayoutFrame() then
            parent:MarkDirty()
            return
        end
        parent=parent:GetParent()
    end
end
function base:ShouldClearOnUpdateAfterClean()
    return self:IsDirty() and self.OnUpdate==BaseLayoutMixin.OnUpdate
end
function base:MarkClean()
    local clear=self:ShouldClearOnUpdateAfterClean()
    self.dirty=false
    self:OnCleaned()
    if clear then self:SetScript("OnUpdate",nil) end
end
function base:IsDirty() return self.dirty end
function base:SetFixedWidth(width) self.fixedWidth=width end
function base:SetFixedHeight(height) self.fixedHeight=height end
function base:SetFixedSize(width,height)
    self:SetFixedWidth(width)
    self:SetFixedHeight(height)
end
function base:ClearFixedSize()
    self:SetFixedWidth(nil)
    self:SetFixedHeight(nil)
end
function base:GetFixedWidth() return self.fixedWidth end
function base:GetFixedHeight() return self.fixedHeight end
function base:GetFixedSize() return self.fixedWidth,self.fixedHeight end
function base:SetHeightPadding(value) self.heightPadding=value end
function base:SetWidthPadding(value) self.widthPadding=value end
function base:GetHeightPadding() return self.heightPadding or 0 end
function base:GetWidthPadding() return self.widthPadding or 0 end
local function size(self,value)
    return self.usePreciseChildSizes and value or RoundToNearestMultiple(value,.1)
end
function base:GetChildSize(child,ignoreRect)
    local w,h=child:GetSize(ignoreRect)
    return size(self,w),size(self,h)
end
function base:GetChildWidth(child,ignoreRect) return size(self,child:GetWidth(ignoreRect)) end
function base:GetChildHeight(child,ignoreRect) return size(self,child:GetHeight(ignoreRect)) end
bind("BaseLayoutMixin",base)

local resize={}
function resize:IgnoreLayoutIndex() return true end
function resize:SetMinimumWidth(value) self.minimumWidth=value end
function resize:SetMaximumWidth(value) self.maximumWidth=value end
function resize:GetMinimumWidth() return self.minimumWidth end
function resize:GetMaximumWidth() return self.maximumWidth end
local function bounds(value,fixed,minimum,maximum)
    if fixed then return fixed end
    minimum,maximum=minimum or value,maximum or value
    if not era then maximum=math.max(maximum,minimum) end
    return Clamp(value,minimum,maximum)
end
function resize:Layout()
    self:SetSize(1,1)
    local unanchored=self:GetNumPoints()==0
    if unanchored then self:SetPoint("TOPLEFT",UIParent,"TOPLEFT",0,0) end
    local scale=self:GetEffectiveScale()
    local left,right,top,bottom
    for _,child in ipairs(self:GetLayoutChildren()) do
        if not self.skipChildLayout and child.IsLayoutFrame and child:IsLayoutFrame() then child:Layout() end
        local x,y,w,h=GetUnscaledFrameRect(child,scale)
        left=left and math.min(left,x) or x
        bottom=bottom and math.min(bottom,y) or y
        right=right and math.max(right,x+w) or x+w
        top=top and math.max(top,y+h) or y+h
    end
    local fw,fh=self:GetFixedSize()
    if fw and fh then self:SetSize(fw,fh)
    else
        local width=left and right-left+self:GetWidthPadding() or 1
        local height=top and top-bottom+self:GetHeightPadding() or 1
        self:SetSize(bounds(width,fw,self.minimumWidth,self.maximumWidth),
            bounds(height,fh,self.minimumHeight,self.maximumHeight))
    end
    if unanchored then self:ClearAllPoints() end
    self:MarkClean()
end
for key,fn in pairs(base) do if not resize[key] then resize[key]=fn end end
bind("ResizeLayoutMixin",resize)

-- The late source pass wraps each path separately. Restore the inherited
-- callback identity so the cleanup check recognizes the default OnUpdate.
if st.installedFrom["ResizeLayoutMixin.OnUpdate"]=="blizzard-ui"
    and st.installedFrom["BaseLayoutMixin.OnUpdate"]=="blizzard-ui"
    and ResizeLayoutMixin.OnUpdate~=BaseLayoutMixin.OnUpdate then
    ResizeLayoutMixin.OnUpdate=BaseLayoutMixin.OnUpdate
    for _,name in ipairs({"BaseLayoutMixin","ResizeLayoutMixin"}) do
        _G[name].ShouldClearOnUpdateAfterClean=base.ShouldClearOnUpdateAfterClean
        st.installedFrom[name..".ShouldClearOnUpdateAfterClean"]="fake_resizelayout.lua"
    end
end
