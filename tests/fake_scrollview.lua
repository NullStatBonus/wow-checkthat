-- SharedXML/Shared/Scroll/ScrollBox{View,ListView,LinearView,Padding} and
-- SharedXMLBase/TemplateInfoCache. Keep source-installed implementations.
local st,installed,era=...
local g=_G
local function bind(name,methods)
    local t=name=="" and g or rawget(g,name)
    if not t then return end
    for k,fn in pairs(methods) do
        local path=name=="" and k or name.."."..k
        if st.generated[path] and rawget(t,k)==st.generated[path] then
            t[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_scrollview.lua"
            installed[#installed+1]=path
        end
    end
end
local function property(t,key,field)
    t["Get"..key]=function(self) return self[field] end
    t["Set"..key]=function(self,value) self[field]=value end
end
local pad={}
for _,k in ipairs({"Left","Right","Top","Bottom","Spacing"}) do property(pad,k,k:lower()) end
function pad:Init(t,b,l,r,s)
    self.top,self.bottom,self.left,self.right,self.spacing=t or 0,b or 0,l or 0,r or 0,s or 0
end
bind("",{CreateScrollBoxPadding=function(...) return g.CreateAndInitFromMixin(pad,...) end})
bind("NarrationUtil",{MakeIndexInfo=function(index,total)
    if index and total then return {index=index,total=total} end
end})
local cache={}
function cache:Init() self.templateInfos={} end
function cache:FlushTemplateInfos() self.templateInfos={} end
function cache:SetInfoAddedCallback(fn) self.infoAddedCallback=fn end
function cache:GetTemplateInfos() return self.templateInfos end
function cache:GetTemplateInfo(key)
    if not self.templateInfos[key] then
        self.templateInfos[key]=g.C_XMLUtil.GetTemplateInfo(key)
        if self.infoAddedCallback then self.infoAddedCallback(self.templateInfos[key]) end
    end
    return self.templateInfos[key]
end
bind("TemplateInfoCacheMixin",cache)
bind("",{CreateTemplateInfoCache=function() return g.CreateAndInitFromMixin(g.TemplateInfoCacheMixin) end})

local V={}
function V:Init() self.initialized,self.frames=true,{} end
function V:IsInitialized() return self.initialized end
function V:GetFrameLevelPolicy() return self.frameLevelPolicy or 1 end
function V:SetFrameLevelPolicy(policy) self.frameLevelPolicy=policy end
function V:GetFrameLevelCounter(level,range)
    local policy=self:GetFrameLevelPolicy()
    if policy==1 then return end
    local c=self.frameLevelCounter
    if not c then
        c={}
        c.next=function() c.value=c.value+c.step return c.value end
        self.frameLevelCounter=c
    end
    c.value,c.step=level+1+(policy==2 and 0 or range),policy==2 and 1 or -1
    return c.next
end
property(V,"Padding","padding")
function V:SetElementStretchDisabled(b) self.elementStretchDisabled=b end
function V:IsElementStretchDisabled() return self.elementStretchDisabled end
function V:SetPanExtent(n) self.panExtent=n end
function V:SetMaxPanExtent(n) self.maxPanExtent=n end
function V:SetExtent(n) self.extent=n end
function V:GetExtent() return self.extent or 0 end
function V:IsExtentValid() return self.extent and self.extent>1 end
function V:SetScrollBox(box)
    self.scrollBox=box
    local target=box:GetScrollTarget()
    target:ClearAllPoints()
    target:SetPoint("TOPLEFT")
    target:SetPoint(self:IsHorizontal() and "BOTTOMLEFT" or "TOPRIGHT")
end
function V:GetScrollBox() return self.scrollBox end
function V:GetScrollTarget() return self:GetScrollBox():GetScrollTarget() end
function V:GetFrames() return self.frames or {} end
function V:FindFrameByPredicate(matches)
    for _,frame in ipairs(self:GetFrames()) do
        if matches(frame,frame:GetElementData()) then return frame end
    end
end
function V:FindFrame(data)
    return self:FindFrameByPredicate(function(_,row) return row==data end)
end
bind("ScrollBoxViewMixin",V)
local policies={Default=1,Ascending=2,Descending=3}
local events={"OnDataChanged","OnDataProviderReassigned","OnAcquiredFrame","OnInitializedFrame","OnReleasedFrame"}
for _,name in ipairs({"ScrollBoxViewMixin","ScrollBoxLinearViewMixin","ScrollBoxListViewMixin",
    "ScrollBoxListLinearViewMixin","ScrollBoxListBiaxalViewMixin","ScrollBoxListSequenceViewMixin",
    "ScrollBoxListGridViewMixin","ScrollBoxListTreeListViewMixin"}) do
    local t=rawget(g,name)
    if t then
        t.FrameLevelPolicy=t.FrameLevelPolicy or policies
        if name:find("List") then
            t.Event=t.Event or {}
            for _,event in ipairs(events) do t.Event[event]=event end
            for key,fn in pairs(g.CallbackRegistryMixin) do
                if type(fn)=="function" and st.installedFrom["CallbackRegistryMixin."..key]=="fake_blizzard.lua" then
                    bind(name,{[key]=fn})
                end
            end
        end
    end
end

local L={}
function L:Init()
    g.CallbackRegistryMixin.OnLoad(self)
    V.Init(self)
    self.canSignalWithoutInitializer,self.initializers=true,{}
    self.frameFactory=g.CreateFrameFactory()
    self.templateInfoCache=self.frameFactory.GetTemplateInfoCache and self.frameFactory:GetTemplateInfoCache() or g.CreateTemplateInfoCache()
    self.factory=function(template,init)
        local f,new=self.frameFactory:Create(self:GetScrollTarget(),template,self.frameFactoryResetter)
        self.initializers[f]=init
        self.factoryFrame,self.factoryFrameIsNew=f,new
    end
    local template=self.frameTemplateOrFrameType
    if template and not self:HasBiaxalLayout() and not self:HasElementExtent() and not self:HasAnyExtentOrSizeCalculator() then
        if not g.C_XMLUtil.GetTemplateInfo(template) then error("Failed to assign an explicit element extent or set an extent calculator.") end
        local n=self:GetTemplateExtent(template)
        if n>0 then self:SetElementExtent(n) end
    end
    self.frameTemplateOrFrameType=nil
end
function L:GetExtentFromInfo(info) return self:IsHorizontal() and info.width or info.height end
function L:GetTemplateInfo(key) return self.templateInfoCache:GetTemplateInfo(key) end
function L:GetFirstTemplateInfo()
    local infos=self.templateInfoCache:GetTemplateInfos()
    return infos[next(infos)]
end
function L:GetTemplateExtent(key)
    return self:GetExtentFromInfo(assert(self:GetTemplateInfo(key),"GetTemplateExtent: Failed to obtain template info for frame template '"..key.."'"))
end
function L:AssignAccessors(f,data)
    local order=1
    f.GetData=function() return self:TranslateElementDataToUnderlyingData(data) end
    f.GetElementData=function() return data end
    f.GetElementDataIndex=function() return self:FindElementDataIndex(data) end
    f.ElementDataMatches=function(frame,row) return frame:GetElementData()==row end
    f.GetOrderIndex=function() return order end
    f.SetOrderIndex=function(_,n) order=n end
    if not era then
        f.hadNarrationGetIndexInfo=f.NarrationGetIndexInfo~=nil
        if not f.hadNarrationGetIndexInfo then
            f.NarrationGetIndexInfo=function() return g.NarrationUtil.MakeIndexInfo(order,self:GetDataProviderSize()) end
        end
    end
end
function L:UnassignAccessors(f)
    f.GetData,f.GetElementData,f.GetElementDataIndex,f.ElementDataMatches,f.GetOrderIndex,f.SetOrderIndex=nil,nil,nil,nil,nil,nil
    if not era then
        if not f.hadNarrationGetIndexInfo then f.NarrationGetIndexInfo=nil end
        f.hadNarrationGetIndexInfo=nil
    end
end
function L:ForEachFrame(fn)
    for _,f in ipairs(self:GetFrames()) do
        local result=fn(f,f:GetElementData())
        if result then return result end
    end
end
function L:ReverseForEachFrame(fn)
    local frames=self:GetFrames()
    for i=#frames,1,-1 do if fn(frames[i],frames[i]:GetElementData()) then break end end
end
function L:GetFrameCount() return #self.frames end
function L:EnumerateFrames() return ipairs(self:GetFrames()) end
function L:FindFrame(row)
    for _,f in ipairs(self:GetFrames()) do if f:ElementDataMatches(row) then return f end end
end
function L:FindFrameElementDataIndex(frame)
    for i,f in ipairs(self:GetFrames()) do if frame==f then return self:GetDataIndexBegin()+i-1 end end
end
function L:SortFrames()
    table.sort(self:GetFrames(),function(a,b) return a:GetOrderIndex()<b:GetOrderIndex() end)
end
function L:GetDataProvider() return self.dataProvider end
function L:HasDataProvider() return self.dataProvider~=nil end
function L:GetDataProviderSize()
    local dp=self:GetDataProvider()
    return dp and dp:GetSize() or 0
end
function L:TranslateElementDataToUnderlyingData(row) return row end
for key,method in pairs({ForEachElementData="ForEach",ReverseForEachElementData="ReverseForEach",
        FindElementData="Find",FindElementDataIndex="FindIndex",FindElementDataByPredicate="FindElementDataByPredicate",
        FindElementDataIndexByPredicate="FindIndexByPredicate",FindByPredicate="FindByPredicate",
        ContainsElementDataByPredicate="ContainsByPredicate",EnumerateDataProvider="Enumerate",
        ReverseEnumerateDataProvider="ReverseEnumerate",EnumerateDataProviderEntireRange="EnumerateEntireRange",
        ReverseEnumerateDataProviderEntireRange="ReverseEnumerateEntireRange"}) do
    L[key]=function(self,...)
        local dp=self:GetDataProvider()
        return dp[method](dp,...)
    end
end
function L:AttachDataProviderCallbacks()
    self.dataProvider:RegisterCallback("OnSizeChanged",self.OnDataProviderSizeChanged,self)
    self.dataProvider:RegisterCallback("OnSort",self.OnDataProviderSort,self)
end
function L:DetachDataProviderCallbacks()
    self.dataProvider:UnregisterCallback("OnSizeChanged",self)
    self.dataProvider:UnregisterCallback("OnSort",self)
end
function L:RemoveDataProviderInternal()
    if self:GetDataProvider() then self:DetachDataProviderCallbacks() end
    self.dataProvider=nil
    self:ClearCachedData()
end
function L:RemoveDataProvider()
    self:RemoveDataProviderInternal()
    self:SignalDataChangeEvent(1)
end
function L:FlushDataProvider()
    local dp=self:GetDataProvider()
    if dp then dp:Flush() end
end
function L:SetDataProvider(dp)
    if not dp then error("SetDataProvider() dataProvider was nil. Call RemoveDataProvider() if this was your intent.") end
    if not self.elementFactory then error("SetDataProvider() elementFactory was nil. Call SetElementFactory() before setting the data provider.") end
    self:RemoveDataProviderInternal()
    self.dataProvider=dp
    self:AttachDataProviderCallbacks()
    self:TriggerEvent("OnDataProviderReassigned")
    self:SignalDataChangeEvent(1)
end
function L:OnDataProviderSizeChanged(pending) if not pending then self:DataProviderContentsChanged() end end
function L:OnDataProviderSort() self:DataProviderContentsChanged() end
function L:DataProviderContentsChanged() self:SignalDataChangeEvent(2) end
function L:SignalDataChangeEvent(reason)
    self:SetInvalidationReason(reason)
    self:TriggerEvent("OnDataChanged")
end
property(L,"InvalidationReason","invalidationReason")
function L:ClearInvalidation() self.invalidationReason=nil end
function L:IsInvalidated() return self.invalidationReason~=nil end
function L:GetDataIndexBegin() return self.dataIndexBegin or 0 end
function L:GetDataIndexEnd() return self.dataIndexEnd or 0 end
function L:GetDataRange() return self.dataIndexBegin,self.dataIndexEnd end
function L:SetDataRange(a,b) self.dataIndexBegin,self.dataIndexEnd=a,b end
function L:IsDataIndexWithinRange(i)
    local a,b=self:GetDataRange()
    return i>=a and i<=b
end
function L:SetElementFactory(factory) self.elementFactory=factory end
function L:SetElementInitializer(template,init)
    self:SetElementFactory(function(factory) factory(template,init) end)
    self.frameTemplateOrFrameType=template
end
function L:GetFactoryDataFromElementData(data)
    local key,init
    self.elementFactory(function(template,fn) key,init=template,fn end,data)
    return key,init
end
function L:SetElementResetter(fn) self.frameResetter=fn end
function L:SetFrameFactoryResetter(fn) self.frameFactoryResetter=fn end
function L:SetVirtualized(v) self.virtualized=v end
function L:IsVirtualized() return self.virtualized~=false end
function L:IsAcquireLocked() return self.acquireLock end
function L:SetAcquireLocked(b) self.acquireLock=b end
function L:ClearElementExtentData() self.elementExtent=nil end
function L:SetElementExtent(n) self:ClearElementExtentData() self.elementExtent=math.max(n,1) end
function L:HasElementExtent() return self.elementExtent~=nil end
function L:GetPanExtent()
    if not self.panExtent and self:HasDataProvider() then
        for i,row in self:EnumerateDataProvider() do
            local n=self:CalculateFrameExtent(i,row)
            if type(n)~="number" then error("GetPanExtent expected a numeric frame extent at data index "..i..".") end
            if n>0 then self.panExtent=n end
            break
        end
    end
    if not self.panExtent then return 0 end
    local n=self.panExtent+self:GetExtentSpacing()
    return self.maxPanExtent and math.min(n,self.maxPanExtent) or n
end
function L:GetDataScrollOffset(box)
    return self:GetExtentUntil(box,(self:CalculateDataIndices(box)))+box:GetUpperPadding()
end

local base={}
function base:SetPadding(...) self.padding=g.CreateScrollBoxPadding(...) end
function base:GetSpacing() return self.padding:GetSpacing() end
function base:HasBiaxalLayout() return false end
bind("ScrollBoxLinearBaseViewMixin",base)
local linear={}
function linear:Init(...) L.Init(self) self:SetPadding(...) end
function linear:SetScrollBox(box)
    V.SetScrollBox(self,box)
    if box.enableDefaultDrag then self:InitDefaultDrag(box) end
end
function linear:GetStride() return 1 end
function linear:GetExtentSpacing() return self:GetSpacing() end
function linear:SetElementExtent(n) self:ClearCachedData() L.SetElementExtent(self,n) end
function linear:SetElementExtentCalculator(fn) self:ClearElementExtentData() self.elementExtentCalculator=fn end
function linear:GetElementExtentCalculator() return self.elementExtentCalculator end
function linear:ClearElementExtentData() self:ClearCachedData() L.ClearElementExtentData(self) end
function linear:ClearCachedData() self.calculatedElementExtents,self.templateExtents=nil,nil end
function linear:HasIdenticalElementExtent()
    if self.elementExtentCalculator then return false end
    return self.elementExtent~=nil or self.hasIdenticalTemplateExtent
end
function linear:GetIdenticalElementExtent()
    assert(self:HasIdenticalElementExtent())
    return self.elementExtent or self:GetExtentFromInfo(self:GetFirstTemplateInfo())
end
function linear:HasIdenticalStrideExtent() return self:HasIdenticalElementExtent() end
function linear:GetIdenticalStrideExtent() return self:GetIdenticalElementExtent() end
function linear:HasAnyExtentOrSizeCalculator() return self.elementExtentCalculator~=nil end
function linear:GetTemplateExtentFromElementData(data)
    local template=self:GetFactoryDataFromElementData(data)
    return self:GetTemplateExtent(template)
end
function linear:CalculateFrameExtent(i,row)
    if self.elementExtent then return self.elementExtent end
    if self.elementExtentCalculator then return self.elementExtentCalculator(i,row) end
    return self:GetTemplateExtentFromElementData(row)
end
function linear:ResizeFrame(box,f,i,row) box:SetFrameExtent(f,self:CalculateFrameExtent(i,row)) end
function linear:GetElementExtent(i)
    if i<1 or i>self:GetDataProviderSize() then return 0 end
    if self.calculatedElementExtents then return self.calculatedElementExtents[i] end
    if self:HasIdenticalElementExtent() then return self:GetIdenticalElementExtent() end
    return self.templateExtents and self.templateExtents[i] or 0
end

-- ScrollBoxStride and ScrollBoxViewUtil. Offsets inside a gap skip the
-- preceding row. The final stride can be shorter than a full grid row.
local function checked(first,last)
    if type(first)~="number" or type(last)~="number" then error("CheckDataIndicesReturn expected numeric indices") end
    if last<first then error("CheckDataIndicesReturn encountered an invalid range") end
    if last-first>=1000 then error("CheckDataIndicesReturn encountered an unsupported index range") end
    return first,last
end
bind("ScrollBoxViewUtil",{CheckDataIndicesReturn=checked})
local stride={}
local function sum(view,index,inclusive)
    if index==0 or view:GetDataProviderSize()==0 then return 0 end
    local step,gap=view:GetStride(),view:GetExtentSpacing()
    local count=math.ceil(index/step)-(inclusive and 0 or 1)
    local length=math.max(count-(inclusive and 1 or 0),0)*gap
    if view:HasIdenticalStrideExtent() then return length+count*view:GetIdenticalStrideExtent() end
    for i=inclusive and index or index-step,1,-step do length=length+view:GetElementExtent(i) end
    return length
end
function stride:GetExtentUntil(_,i) return sum(self,i,false) end
function stride:GetExtentTo(_,i) return sum(self,i,true) end
function stride:CalculateDataIndices(box)
    local size=self:GetDataProviderSize()
    if size==0 then return 0,0 end
    local visible=box:GetVisibleExtent()
    if visible==0 then return 0,0 end
    if not self:IsVirtualized() then return checked(1,size) end
    local offset=g.Round(box:GetDerivedScrollOffset())
    local step,gap=self:GetStride(),self:GetExtentSpacing()
    local first,edge=1,box:GetUpperPadding()
    if self:HasIdenticalStrideExtent() then
        local width=self:GetIdenticalStrideExtent()+gap
        local n=math.floor(math.max(0,offset-edge)/width)
        first,edge=1+n*step,edge+(n+1)*width
    else
        edge=edge+self:GetElementExtent(first)+gap
        while edge<=offset and first<=size do
            first=first+step
            edge=edge+self:GetElementExtent(first)+gap
        end
    end
    if gap>0 and edge-gap<offset then
        first=first+step
        edge=edge+self:GetElementExtent(first)+gap
    end
    local last=first
    while last<size and edge<offset+visible do
        last=last+step
        local extent=self:GetElementExtent(last)
        if not extent or extent==0 then break end
        edge=edge+extent+gap
    end
    if step>1 then last=last-last%step+step end
    return checked(first,math.min(size,last))
end
bind("ScrollBoxListStrideMixin",stride)
function L:CacheTemplateInfoFromElementData(data)
    self:GetTemplateInfo((self:GetFactoryDataFromElementData(data)))
end
function L:RebuildTemplateInfoCache()
    local size=self:GetDataProviderSize()
    if size==0 then return end
    self.templateInfoCache:FlushTemplateInfos()
    for _,data in self:EnumerateDataProvider(1,self:GetDataProvider():IsVirtual() and 1 or size) do
        self:CacheTemplateInfoFromElementData(data)
    end
end
bind("ScrollBoxListViewMixin",L)
function linear:RecalculateExtent(box)
    self:RebuildTemplateInfoCache()
    local first=self:GetFirstTemplateInfo()
    local common=first and self:GetExtentFromInfo(first)
    self.hasIdenticalTemplateExtent=common and common>0 or false
    if self.hasIdenticalTemplateExtent then
        for _,info in pairs(self.templateInfoCache:GetTemplateInfos()) do
            if not g.ApproximatelyEqual(common,self:GetExtentFromInfo(info)) then
                self.hasIdenticalTemplateExtent=false
                break
            end
        end
    end
    local n=self:GetDataProviderSize()
    if n>0 and not self:HasIdenticalElementExtent() then
        local lengths={}
        if self.elementExtentCalculator then self.calculatedElementExtents=lengths else self.templateExtents=lengths end
        for i,row in self:EnumerateDataProvider() do
            local extent=self:CalculateFrameExtent(i,row)
            if type(extent)~="number" then error("CalculateFrameExtent expected a numeric result at data index "..i..".") end
            lengths[#lengths+1]=extent
        end
    end
    self:SetExtent(self:GetExtentTo(box,n)+box:GetExtentPadding())
end
bind("ScrollBoxListLinearViewMixin",linear)

-- List view lifetime. A retained table row keeps its frame across sorts.
-- A replacement provider invalidates even rows with the same table identity.
function L:IsScrollToDataIndexSafe() return true end
function L:PrepareScrollToElementData() end
function L:PrepareScrollToElementDataByPredicate() end
st.clientHooks=st.clientHooks or {}
for _,key in ipairs({"PrepareScrollToElementData","PrepareScrollToElementDataByPredicate"}) do
    st.clientHooks["ScrollBoxListViewMixin."..key]=true
end
if not era then
    function L:RefreshSmartNav()
        if g.InputUtil.IsGamepadUIEnabled() and g.SmartNavigation and self.scrollBox then
            g.SmartNavigation:UpdateParent(self.scrollBox)
        end
    end
end
function L:AcquireInternal(index,data)
    if self:IsAcquireLocked() then error("ScrollBoxListViewMixin:Acquire was reentrant.") end
    self:SetAcquireLocked(true)
    self.elementFactory(self.factory,data)
    local f,new=self.factoryFrame,self.factoryFrameIsNew
    assert(f,"ScrollBox: A frame was not returned from the element initializer or factory. Verify the factory object was called with a valid template.")
    self.factoryFrame,self.factoryFrameIsNew=nil,nil
    table.insert(self:GetFrames(),f)
    self:ResizeFrame(self:GetScrollBox(),f,index,data)
    self:AssignAccessors(f,data)
    f:SetOrderIndex(index)
    f:Show()
    self:TriggerEvent("OnAcquiredFrame",f,data,new)
    self:SetAcquireLocked(false)
end
function L:AcquireRange(indices)
    if #indices==0 then return end
    local wanted,first,last={},math.huge,0
    for _,i in ipairs(indices) do
        wanted[i]=true
        first,last=math.min(first,i),math.max(last,i)
    end
    for i,data in self:EnumerateDataProvider(first,last) do
        if wanted[i] then self:AcquireInternal(i,data) end
    end
end
function L:InvokeInitializer(f,fn)
    local data=f:GetElementData()
    if fn then fn(f,data) end
    if fn or self.canSignalWithoutInitializer then self:TriggerEvent("OnInitializedFrame",f,data) end
end
function L:InvokeInitializers()
    for f,fn in pairs(self.initializers) do self:InvokeInitializer(f,fn) end
    g.wipe(self.initializers)
    if not era then self:RefreshSmartNav() end
end
function L:ReinitializeFrames()
    for _,f in self:EnumerateFrames() do
        local _,fn=self:GetFactoryDataFromElementData(f:GetElementData())
        self:InvokeInitializer(f,fn)
    end
    if not era then self:RefreshSmartNav() end
end
function L:Release(f)
    local data=f:GetElementData()
    if self.frameResetter then self.frameResetter(f,data) end
    self:TriggerEvent("OnReleasedFrame",f,data)
    g.tDeleteItem(self:GetFrames(),f)
    self.frameFactory:Release(f)
    self:UnassignAccessors(f)
    self.initializers[f]=nil
end
local function releaseFrames(self)
    local frames=self:GetFrames()
    for i=#frames,1,-1 do self:Release(frames[i]) end
end
function L:Flush()
    releaseFrames(self)
    self.frames,self.dataIndexBegin,self.dataIndexEnd,self.dataIndicesInvalidated={},nil,nil,nil
    self.frameFactory:ReleaseAll()
    self:RemoveDataProvider()
end
function L:ValidateDataRange(box)
    local a,b=self:GetDataRange()
    local first,last=self:CalculateDataIndices(box)
    if a==first and b==last and not self:IsInvalidated() then return false end
    self:SetDataRange(first,last)
    local recycled,acquire={},{}
    local reuse=not self:IsInvalidated() or self:GetInvalidationReason()~=1
    for _,f in ipairs(self:GetFrames()) do
        local data=f:GetElementData()
        if type(data)~="table" then reuse=false; break end
        recycled[data]=f
    end
    if reuse then
        if first>0 then
            for index,data in self:EnumerateDataProvider(first,last) do
                local f=recycled[data]
                if f then f:SetOrderIndex(index); recycled[data]=nil
                else acquire[#acquire+1]=index end
            end
        end
        for _,f in pairs(recycled) do self:Release(f) end
    else
        releaseFrames(self)
        if last>0 then for i=first,last do acquire[#acquire+1]=i end end
    end
    self:AcquireRange(acquire)
    self:ClearInvalidation()
    self:SortFrames()
    if not era then self:RefreshSmartNav() end
    return true
end
bind("ScrollBoxListViewMixin",L)

-- ScrollBoxBiaxalView. Size calculators run during measurement, never on every
-- viewport query. A zero calculated width fills the available sequence row.
local biax={}
function biax:Init(...)
    L.Init(self)
    self:SetPadding(...)
    self.SetHorizontal=nil
end
function biax:SetPadding(...) self.padding=g.CreateScrollBoxBiaxalPadding(...) end
function biax:GetHorizontalSpacing() return self.padding:GetHorizontalSpacing() end
function biax:GetVerticalSpacing() return self.padding:GetVerticalSpacing() end
function biax:GetExtentSpacing() return self:GetVerticalSpacing() end
function biax:HasBiaxalLayout() return true end
function biax:SetElementExtent()
    error("SetElementExtent is unsupported in ScrollBoxListBiaxalViewMixin. Use SetElementSize(width, height) or SetElementSizeCalculator().")
end
function biax:ClearCachedData() self.calculatedElementSizes,self.templateSizes=nil,nil end
function biax:ClearElementSizeData()
    self:ClearCachedData()
    self.elementSize=nil
    L.ClearElementExtentData(self)
end
function biax:SetElementSize(w,h)
    self:ClearElementSizeData()
    self.elementSize={math.max(1,w),math.max(1,h)}
end
function biax:SetElementSizeCalculator(fn)
    self:ClearElementSizeData()
    self.elementSizeCalculator=fn
end
function biax:GetElementSizeCalculator() return self.elementSizeCalculator end
function biax:HasAnyExtentOrSizeCalculator() return self.elementSize~=nil or self.elementSizeCalculator~=nil end
function biax:HasIdenticalElementSize()
    if self.elementSizeCalculator then return false end
    return self.elementSize~=nil or self.hasIdenticalTemplateSize
end
function biax:GetIdenticalElementSize()
    assert(self:HasIdenticalElementSize())
    if self.elementSize then return unpack(self.elementSize) end
    local info=self:GetFirstTemplateInfo()
    return info.width,info.height
end
function biax:GetTemplateSizeFromElementData(data)
    local key=self:GetFactoryDataFromElementData(data)
    local info=self:GetTemplateInfo(key)
    if not info then error("GetTemplateSizeFromElementData: Failed to obtain template info for frame template '"..tostring(key).."'") end
    return info.width,info.height
end
function biax:CalculateFrameSize(index,data)
    if self.elementSize then return unpack(self.elementSize) end
    if self.elementSizeCalculator then return self.elementSizeCalculator(index,data) end
    return self:GetTemplateSizeFromElementData(data)
end
function biax:ResizeFrame(box,f,index,data)
    local w,h=self:CalculateFrameSize(index,data)
    f:SetSize(w,h)
end
function biax:CalculateFrameExtent(index,data)
    if self.elementExtent then return self.elementExtent end
    local _,h=self:CalculateFrameSize(index,data)
    return h
end
function biax:GetElementSize(index)
    if index<1 or index>self:GetDataProviderSize() then return 0,0 end
    if self.calculatedElementSizes then return unpack(self.calculatedElementSizes[index]) end
    if self:HasIdenticalElementSize() then return self:GetIdenticalElementSize() end
    if self.templateSizes then return unpack(self.templateSizes[index]) end
    return 0,0
end
function biax:GetElementExtent(index)
    local _,h=self:GetElementSize(index)
    return h
end
local function identical(infos)
    local first=infos[next(infos)]
    if not first or first.width<=0 or first.height<=0 then return false end
    for _,info in pairs(infos) do
        if not g.ApproximatelyEqual(first.width,info.width) or not g.ApproximatelyEqual(first.height,info.height) then return false end
    end
    return true
end
function biax:RecalculateExtent(box)
    self:RebuildTemplateInfoCache()
    self.hasIdenticalTemplateSize=identical(self.templateInfoCache:GetTemplateInfos())
    local n=self:GetDataProviderSize()
    if n>0 and not self:HasIdenticalElementSize() then
        local sizes={}
        if self.elementSizeCalculator then self.calculatedElementSizes=sizes else self.templateSizes=sizes end
        for i,data in self:EnumerateDataProvider() do
            local w,h=self:CalculateFrameSize(i,data)
            if type(w)~="number" or type(h)~="number" then
                error("CalculateFrameSize expected numeric width and height at data index "..i..".")
            end
            sizes[i]={w,h}
        end
    end
    self:SetExtent((n>0 and self:GetExtentTo(box,n) or 0)+box:GetExtentPadding())
end
bind("ScrollBoxListBiaxalViewMixin",biax)

local grid={}
function grid:Init(n,...)
    biax.Init(self,...)
    self:SetStride(n or 1)
end
property(grid,"StrideExtent","strideExtent")
function grid:SetStride(n) self.stride=n end
function grid:GetStride()
    if not self.strideExtent or not self:GetScrollBox() then return self.stride end
    local width,gap=self:GetScrollTarget():GetWidth(),self:GetHorizontalSpacing()
    local n=math.max(1,math.floor(width/self.strideExtent))
    if gap>0 then n=math.max(1,math.min(n,math.floor((width+gap)/(self.strideExtent+gap)))) end
    return n
end
function grid:SetStrideExtent(n)
    if n~=nil then
        if type(n)~="number" then error("SetStrideExtent expected a numeric extent or nil.") end
        if n<=0 then error("SetStrideExtent expected extent > 0.") end
    end
    self.strideExtent=n
end
function grid:HasIdenticalStrideExtent() return self:HasIdenticalElementSize() end
function grid:GetIdenticalStrideExtent()
    local _,h=self:GetIdenticalElementSize()
    return h
end
function grid:SetGridLayoutDirection(dir)
    self.direction=dir
    if dir.isVertical then self:SetVirtualized(false) end
end
function grid:GetGridLayoutDirection() return self.direction or g.GridLayoutMixin.Direction.TopLeftToBottomRight end
function grid:Layout()
    local frames=self:GetFrames()
    if #frames==0 then return 0 end
    local n,x,y=self:GetStride(),self:GetHorizontalSpacing(),self:GetVerticalSpacing()
    local dir=self:GetGridLayoutDirection()
    if dir.isVertical then
        local h=self:GetFrameExtent(frames[1])
        local remaining=self:GetScrollBox():GetVisibleExtent()-h
        n=math.max(1+math.max(0,math.floor(remaining/(h+y))),math.ceil(#frames/n))
    end
    local layout=g.AnchorUtil.CreateGridLayout(dir,n,x,y)
    g.AnchorUtil.GridLayout(frames,g.CreateAnchor("TOPLEFT",self:GetScrollTarget(),"TOPLEFT",0,0),layout)
end
bind("ScrollBoxListGridViewMixin",grid)

-- ScrollBoxSequenceView. The next row starts below the tallest preceding cell.
local sequence={}
function sequence:GetVisibleWidth(box)
    return box:GetWidth()-box:GetLeftPadding()-box:GetRightPadding()
end
function sequence:CalculateNumElementsInRow(first)
    local width=self:GetVisibleWidth(self:GetScrollBox())
    local x,count=0,0
    for i=first,self:GetDataProviderSize() do
        local w=self:GetElementSize(i)
        x=x+(w==0 and width or w)+(i==first and 0 or self:GetHorizontalSpacing())
        if x>width then break end
        count=count+1
    end
    return count
end
local function scan(self,box,last,offset,limit)
    local width=self:GetVisibleWidth(box)
    local dx,dy=self:GetHorizontalSpacing(),self:GetVerticalSpacing()
    local first,start,x,y,height=nil,1,0,limit and box:GetUpperPadding() or 0,0
    for i=1,last do
        local w,h=self:GetElementSize(i)
        if w==0 then w=width end
        if x+w>width then start,x,y,height=i,0,y+height+dy,0 end
        x,height=x+w+dx,math.max(height,h)
        if limit then
            if not first and y+height>offset then first=start end
            if y+height>=limit then return first or 1,start+self:CalculateNumElementsInRow(start)-1 end
        end
    end
    if limit then return first or 1,last end
    return y+height,y
end
function sequence:GetExtentTo(box,last)
    if self:GetDataProviderSize()==0 then return 0 end
    return (scan(self,box,last))
end
function sequence:GetExtentUntil(box,last)
    if self:GetDataProviderSize()==0 then return 0 end
    return select(2,scan(self,box,last))
end
function sequence:CalculateDataIndices(box)
    local n=self:GetDataProviderSize()
    if n==0 or box:GetVisibleExtent()==0 or self:GetVisibleWidth(box)==0 then return 0,0 end
    if not self:IsVirtualized() then return checked(1,n) end
    local offset=g.Round(box:GetDerivedScrollOffset())
    return checked(scan(self,box,n,offset,offset+box:GetVisibleExtent()))
end
function sequence:Layout(box)
    local rows=self:GetFrames()
    if #rows==0 then return end
    local target,start=self:GetScrollTarget(),self:GetDataRange()
    local level=self:GetFrameLevelCounter(target:GetFrameLevel(),#rows)
    local width,x,y,height=self:GetVisibleWidth(box),0,0,0
    for i,f in ipairs(rows) do
        local w,h=self:GetElementSize(start+i-1)
        if w==0 then w=width; f:SetWidth(w) end
        if x+w>width then x,y,height=0,y+height+self:GetVerticalSpacing(),0 end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT",target,"TOPLEFT",x,-y)
        x,height=x+w+self:GetHorizontalSpacing(),math.max(height,h)
        if level then f:SetFrameLevel(level()) end
    end
end
bind("ScrollBoxListSequenceViewMixin",sequence)

-- The census only captured the direction table's name. Reuse AnchorUtil's definitions.
if g.GridLayoutMixin and st.gridDirections then
    local directions=g.GridLayoutMixin.Direction or {}
    for k,v in pairs(st.gridDirections) do if not directions[k] then directions[k]=v end end
    g.GridLayoutMixin.Direction=directions
end
-- Preserve pre-attachment stride queries and surface invalid stride errors directly.
for _,key in ipairs({"GetStride","SetStrideExtent"}) do
    local path="ScrollBoxListGridViewMixin."..key
    if st.installedFrom[path]=="blizzard-ui" then
        g.ScrollBoxListGridViewMixin[key]=grid[key]
        st.installedFrom[path]="fake_scrollview.lua"
    end
end
local util={}
function util.CalculateSpacingUntil(index,n,space) return math.max(0,math.ceil(index/n)-1)*space end
function util.CreateFrameLevelCounter(policy,level,count)
    return V.GetFrameLevelCounter({GetFrameLevelPolicy=function() return policy end},level,count)
end
for _,key in ipairs({"GetFrameExtent","SetFrameExtent","GetUpper","GetLower","SelectCursorComponent","SelectPointComponent"}) do
    util[key]=function(...) return g.ScrollDirectionUtil[key](...) end
end
function util.SetPoint(frame,offset,indent,fixed,target,horizontal)
    frame:ClearAllPoints()
    if horizontal then
        frame:SetPoint("TOPLEFT",target,"TOPLEFT",offset,-indent)
        if not fixed then frame:SetPoint("BOTTOMLEFT",target,"BOTTOMLEFT",offset,0) end
        return frame:GetWidth()
    end
    frame:SetPoint("TOPLEFT",target,"TOPLEFT",indent,-offset)
    if not fixed then frame:SetPoint("TOPRIGHT",target,"TOPRIGHT",0,-offset) end
    return frame:GetHeight()
end
function util.SetHorizontalPoint(f,x,y,fixed,target) return util.SetPoint(f,x,y,fixed,target,true) end
function util.SetVerticalPoint(f,y,x,fixed,target) return util.SetPoint(f,y,x,fixed,target,false) end
bind("ScrollBoxViewUtil",util)

function base:LayoutInternal(layout)
    local rows=self:GetFrames()
    if #rows==0 then return 0 end
    local level=self:GetFrameLevelCounter(self:GetScrollTarget():GetFrameLevel(),#rows)
    local offset=0
    for i,f in ipairs(rows) do
        offset=offset+layout(i,f,offset,self:GetScrollTarget())+self:GetSpacing()
        if level then f:SetFrameLevel(level()) end
    end
end
function base:SetElementIndentCalculator(fn) self.elementIndentCalculator=fn end
function base:GetElementIndent(f)
    return self.elementIndentCalculator and self.elementIndentCalculator(f:GetElementData()) or 0
end
local function arrange(self,tree)
    local fixed,target,horizontal=self:IsElementStretchDisabled(),self:GetScrollTarget(),self:IsHorizontal()
    return function(_,f,offset)
        local indent
        if tree then
            local node=f:GetElementData()
            if self.elementIndentCalculator then indent=self.elementIndentCalculator(node) end
            if indent==nil then indent=(node:GetDepth()-1)*self:GetElementIndent() end
        else indent=self:GetElementIndent(f) end
        return g.ScrollBoxViewUtil.SetPoint(f,offset,indent,fixed,target,horizontal)
    end
end
function base:GetLayoutFunction() return arrange(self,false) end
function base:Layout() self:LayoutInternal(self:GetLayoutFunction()) end
bind("ScrollBoxLinearBaseViewMixin",base)
function linear:InitDefaultDrag(box) return g.ScrollUtil.InitDefaultLinearDragBehavior(box) end
bind("ScrollBoxListLinearViewMixin",linear)

local tree={}
function tree:Init(indent,...)
    linear.Init(self,...)
    self:SetElementIndent(indent or 10)
end
function tree:InitDefaultDrag(box) return g.ScrollUtil.InitDefaultTreeDragBehavior(box) end
function tree:GetDataProviderSize() return self.dataProvider and self.dataProvider:GetSize(true) or 0 end
function tree:TranslateElementDataToUnderlyingData(node) return node:GetData() end
function tree:IsScrollToDataIndexSafe() return false end
function tree:ForEachElementData(fn) self:GetDataProvider():ForEach(fn,true) end
function tree:ReverseForEachElementData() error("ReverseForEachElementData unsupported in ScrollBoxListTreeListViewMixin.") end
for key,method in pairs({FindElementData="Find",FindElementDataIndex="FindIndex",FindElementDataByPredicate="FindElementDataByPredicate",
    FindElementDataIndexByPredicate="FindIndexByPredicate",FindByPredicate="FindByPredicate",ContainsElementDataByPredicate="ContainsByPredicate"}) do
    tree[key]=function(self,arg)
        local dp=self:GetDataProvider()
        return dp[method](dp,arg,true)
    end
end
for _,prefix in ipairs({"","Reverse"}) do
    local method=prefix.."Enumerate"
    tree[method.."DataProvider"]=function(self,a,b)
        local dp=self:GetDataProvider()
        return dp[method](dp,a,b,true)
    end
    tree[method.."DataProviderEntireRange"]=function(self)
        local dp=self:GetDataProvider()
        if era then dp[method](dp,nil,nil,false)
        else return dp[method](dp,nil,nil,false) end
    end
end
function tree:PrepareScrollToElementDataByPredicate(fn)
    local dp=self:GetDataProvider()
    if dp then self:PrepareScrollToElementData(dp:FindElementDataByPredicate(fn,false)) end
end
function tree:PrepareScrollToElementData(node)
    if not node then return end
    local chain,seen={},{}
    while node.parent do
        if seen[node] then error("cycle in tree parent chain") end
        seen[node]=true
        node=node.parent
        chain[#chain+1]=node
    end
    for i=#chain,1,-1 do chain[i]:SetCollapsed(false,false,true) end
    self:GetDataProvider():Invalidate()
end
property(tree,"ElementIndent","indent")
function tree:AssignAccessors(f,node)
    L.AssignAccessors(self,f,node)
    f.IsCollapsed=function() return node:IsCollapsed() end
end
function tree:UnassignAccessors(f)
    L.UnassignAccessors(self,f)
    f.IsCollapsed=nil
end
function tree:GetLayoutFunction() return arrange(self,true) end
function tree:Layout() self:LayoutInternal(self:GetLayoutFunction()) end
bind("ScrollBoxListTreeListViewMixin",tree)
