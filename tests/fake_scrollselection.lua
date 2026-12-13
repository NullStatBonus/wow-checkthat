-- Level 9. Blizzard_SharedXML/Shared/Scroll/ScrollUtil.lua.
local st, installed, era = ...
local mixin, flags = SelectionBehaviorMixin, SelectionBehaviorFlags
if not mixin or not flags or not ScrollUtil then return end
local methods = {}
function methods.IsElementDataIntrusiveSelected(data)
    return not not (data and data.selected)
end
function methods.IsIntrusiveSelected(frame)
    if not frame or (not era and not frame.GetElementData) then return false end
    return SelectionBehaviorMixin.IsElementDataIntrusiveSelected(frame:GetElementData())
end
function methods:IsSelected(frame)
    if not frame then return false end
    return self:IsElementDataSelected(frame:GetElementData())
end
function methods:IsElementDataSelected(data)
    if not data then return false end
    return (self.selections and self.selections[data]==true) or not not data.selected
end
function methods:SetSelectionFlags(...)
    for i=1,select("#",...) do self.selectionFlags:Set(select(i,...)) end
end
function methods:IsFlagSet(flag) return self.selectionFlags:IsSet(flag) end
function methods:Init(box,...)
    CallbackRegistryMixin.OnLoad(self)
    self.scrollBox=box
    self.selectionFlags=CreateFromMixins(FlagsMixin)
    self.selectionFlags:OnLoad()
    self:SetSelectionFlags(...)
    if not self:IsFlagSet(flags.Intrusive) then self.selections={} end
    -- Older plans also pass a plain table initialized by InitScrollBoxWithScrollBar.
    if box.RegisterCallback then
        box:RegisterCallback(ScrollBoxListMixin.Event.OnDataProviderReassigned,self.OnScrollBoxDataProviderReassigned,self)
    end
end
function methods:OnScrollBoxDataProviderReassigned()
    self.selections={}
end
local function collect(self,predicate,remove)
    local rows={}
    if self.scrollBox:HasDataProvider() then
        for _,data in self.scrollBox:EnumerateDataProviderEntireRange() do
            if predicate(data) then
                if remove then self:SetElementDataSelected_Internal(data,false) end
                rows[#rows+1]=data
            end
        end
    end
    return rows
end
function methods:GetSelectedElementData()
    return collect(self,function(data) return self:IsElementDataSelected(data) end)
end
function methods:HasSelection() return #self:GetSelectedElementData()>0 end
function methods:GetFirstSelectedElementData() return self:GetSelectedElementData()[1] end
function methods:DeselectByPredicate(predicate) return collect(self,predicate,true) end
function methods:DeselectSelectedElements()
    return self:DeselectByPredicate(function(data) return self:IsElementDataSelected(data) end)
end
-- Both clients notify during each row change and again for the batch.
local function notifyRemoved(self,rows)
    for _,row in ipairs(rows) do self:TriggerEvent(mixin.Event.OnSelectionChanged,row,false) end
end
function methods:ClearSelections() notifyRemoved(self,self:DeselectSelectedElements()) end
function methods:SetElementDataSelected_Internal(data,value)
    local removed
    if value and not self:IsFlagSet(flags.MultiSelect) then
        removed=self:DeselectByPredicate(function(row) return row~=data and self:IsElementDataSelected(row) end)
    end
    local changed=self:IsElementDataSelected(data)~=value
    if self:IsFlagSet(flags.Intrusive) then data.selected=value
    else self.selections[data]=value or nil end
    if removed then notifyRemoved(self,removed) end
    if changed then self:TriggerEvent(mixin.Event.OnSelectionChanged,data,value) end
end
function methods:ToggleSelectElementData(data)
    local old=self:IsElementDataSelected(data)
    if old and not (self:IsFlagSet(flags.Deselectable) or self:IsFlagSet(flags.MultiSelect)) then return end
    self:SetElementDataSelected_Internal(data,not old)
    return not old
end
function methods:SelectElementData(data)
    securecallfunction(self.SetElementDataSelected_Internal,self,data,true)
end
function methods:DeselectElementData(data)
    securecallfunction(self.SetElementDataSelected_Internal,self,data,false)
end
function methods:Select(frame) return self:SelectElementData(frame:GetElementData()) end
function methods:Deselect(frame) return self:DeselectElementData(frame:GetElementData()) end
function methods:ToggleSelect(frame) return self:ToggleSelectElementData(frame:GetElementData()) end
function methods:SelectElementDataByPredicate(predicate)
    local row=self.scrollBox:FindElementDataByPredicate(predicate)
    if row then self:SelectElementData(row) end
    return row
end
local function selectBoundary(self,predicate,enumerate)
    for _,data in enumerate(self.scrollBox) do
        if not predicate or predicate(data) then self:SelectElementData(data); return end
    end
end
function methods:SelectFirstElementData(predicate)
    selectBoundary(self,predicate,self.scrollBox.EnumerateDataProviderEntireRange)
end
function methods:SelectLastElementData(predicate)
    selectBoundary(self,predicate,self.scrollBox.ReverseEnumerateDataProviderEntireRange)
end
function methods:IsFirstElementDataSelected()
    local provider=self.scrollBox:GetDataProvider()
    return provider and self:IsElementDataSelected(provider:Find(1)) or false
end
function methods:IsLastElementDataSelected()
    local provider=self.scrollBox:GetDataProvider()
    return provider and self:IsElementDataSelected(provider:Find(provider:GetSize())) or false
end
function methods:SelectOffsetElementData(offset,predicate)
    local provider=self.scrollBox:GetDataProvider()
    if not provider then return end
    local current=self:GetFirstSelectedElementData()
    if current==nil then error("Attempted to select an adjacent element without an existing selection.") end
    local i=provider:FindIndex(current)+offset
    local data=provider:Find(i)
    while data do
        if not predicate or predicate(data) then
            self:SelectElementData(data)
            return data,i
        end
        i=i+(offset>0 and 1 or -1)
        data=provider:Find(i)
    end
end
function methods:SelectNextElementData(predicate) return self:SelectOffsetElementData(1,predicate) end
function methods:SelectPreviousElementData(predicate) return self:SelectOffsetElementData(-1,predicate) end

-- Era wraps source calls, swallowing the error for navigation without selection.
local navigate={SelectNextElementData=true,SelectPreviousElementData=true,SelectOffsetElementData=true}
local function bind(target,key,path,fn)
    if st.generated[path] and target[key]==st.generated[path]
        or era and navigate[key] and st.installedFrom[path]=="blizzard-ui"
        or path=="ScrollUtil.AddSelectionBehavior" and st.installedFrom[path]=="fake_blizzard.lua" then
        target[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_scrollselection.lua"
        installed[#installed+1]=path
    end
end
for key,fn in pairs(methods) do bind(mixin,key,"SelectionBehaviorMixin."..key,fn) end
if era then
    for key,fn in pairs(CallbackRegistryMixin) do
        if type(fn)=="function" then bind(mixin,key,"SelectionBehaviorMixin."..key,fn) end
    end
end
bind(ScrollUtil,"AddSelectionBehavior","ScrollUtil.AddSelectionBehavior",function(box,...)
    local selection=CreateFromMixins(mixin)
    selection:Init(box,...)
    return selection
end)
