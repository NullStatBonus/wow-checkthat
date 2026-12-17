-- SharedXML/Shared/Scroll/ScrollBox{View,ListView,Stride}.lua. Abstract methods
-- fail until a concrete view supplies the layout or extent calculation.
local st,installed=...
local function bind(name,key,fn)
    local mixin=rawget(_G,name)
    local path=name.."."..key
    if mixin and st.generated[path] and rawget(mixin,key)==st.generated[path] then
        mixin[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_listviewextent.lua"
        installed[#installed+1]=path
    end
end
local function required(name,key,suffix)
    local message=key.." implementation required"..(suffix or "")
    bind(name,key,function() error(message) end)
end
for _,key in ipairs({"GetStride","HasIdenticalStrideExtent","GetIdenticalStrideExtent"}) do
    required("ScrollBoxListStrideMixin",key,".")
end
required("ScrollBoxViewMixin","HasBiaxalLayout",".")
required("ScrollBoxListViewMixin","HasBiaxalLayout",".")
for _,key in ipairs({"CalculateFrameExtent","ClearCachedData","GetElementExtent",
    "GetExtentSpacing","HasAnyExtentOrSizeCalculator","RecalculateExtent"}) do
    required("ScrollBoxListViewMixin",key)
end
for _,key in ipairs({"CalculateDataIndices","GetExtentTo","GetExtentUntil"}) do
    required("ScrollBoxListViewMixin",key)
    required("ScrollBoxListBiaxalViewMixin",key)
end

-- ScrollUtil.lua
local visibility={}
function visibility:GetScrollBox() return self.scrollBox end
function visibility:GetScrollBar() return self.scrollBar end
function visibility:Init(box,bar,withBar,withoutBar)
    CallbackRegistryMixin.OnLoad(self)
    self.scrollBox,self.scrollBar=box,bar
    if withBar and withoutBar then
        self.scrollBoxAnchorsWithBar,self.scrollBoxAnchorsWithoutBar=withBar,withoutBar
    end
    box:RegisterCallback("OnLayout",self.EvaluateVisibility,self)
    box:RegisterCallback("OnSizeChanged",function() self:EvaluateVisibility() end,bar)
    self:EvaluateVisibility(true)
end
function visibility:EvaluateVisibility(force)
    local box,bar=self:GetScrollBox(),self:GetScrollBar()
    local shown=box:HasScrollableExtent()
    if not force and shown==bar:IsShown() then return end
    bar:SetShown(shown)
    if self.scrollBoxAnchorsWithBar and self.scrollBoxAnchorsWithoutBar then
        local anchors=shown and self.scrollBoxAnchorsWithBar or self.scrollBoxAnchorsWithoutBar
        if anchors==self.appliedAnchors then return end
        self.appliedAnchors=anchors
        box:ClearAllPoints()
        for _,anchor in ipairs(anchors) do anchor:SetPoint(box,false) end
    end
    self:TriggerEvent("OnVisibilityChanged",shown)
end
for key,fn in pairs(visibility) do bind("ManagedScrollBarVisibilityBehaviorMixin",key,fn) end
