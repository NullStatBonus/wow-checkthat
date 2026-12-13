-- Blizzard_PagedContent. Older tracks have no filler pass or isFiller argument.
local st,installed,era=...
local function hook() end
local function abstract() assert(false) end
local function bind(name,methods)
    local target=_G[name]
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_pagedcontent.lua"
            installed[#installed+1]=path
        end
    end
end

-- SharedXML/LayoutFrame.lua marker required by both list and static grid views.
local marker={IsLayoutFrame=function() return true end}
for _,name in ipairs({"BaseLayoutMixin","LayoutMixin","StaticGridLayoutFrameMixin","ResizeLayoutMixin"}) do
    bind(name,marker)
end

local controls={}
function controls:OnLoad()
    self.currentPage,self.maxPages=1,1
    self:UpdateControls()
    if self.fontName then self.PageText:SetFontObject(self.fontName) end
    if self.fontColor then self.PageText:SetTextColor(self.fontColor:GetRGBA()) end
    self.PrevPageButton:SetScript("OnClick",GenerateClosure(self.PreviousPage,self))
    self.NextPageButton:SetScript("OnClick",GenerateClosure(self.NextPage,self))
    self.overridePagedContentFrame=nil
end
function controls:GetMaxPages() return self.maxPages end
function controls:SetMaxPages(n)
    n=math.max(n,1)
    if n==self.maxPages then return end
    self.maxPages=n
    if n<self.currentPage then self:SetCurrentPage(n) else self:UpdateControls() end
end
function controls:GetCurrentPage() return self.currentPage end
function controls:SetCurrentPage(n)
    n=Clamp(n,1,self.maxPages)
    if n==self.currentPage then return false end
    self.currentPage=n
    self:UpdateControls()
    local owner=self.overridePagedContentFrame or self:GetParent()
    if owner and owner.OnPageChanged then owner:OnPageChanged() end
    return true
end
function controls:NextPage()
    if self:SetCurrentPage(self.currentPage+self:GetPageDelta()) and self.nextPageSound then PlaySound(self.nextPageSound) end
end
function controls:PreviousPage()
    if self:SetCurrentPage(self.currentPage-self:GetPageDelta()) and self.prevPageSound then PlaySound(self.prevPageSound) end
end
function controls:GetPageDelta()
    if self.canUseControlKey and IsControlKeyDown() then return 100 end
    return self.canUseShiftKey and IsShiftKeyDown() and 10 or 1
end
function controls:SetButtonHoverCallbacks(enter,leave)
    self.onButtonEnterCallback,self.onButtonLeaveCallback=enter,leave
    local on=enter and GenerateClosure(self.OnPageButtonEnter,self) or nil
    local off=leave and GenerateClosure(self.OnPageButtonLeave,self) or nil
    for _,b in ipairs({self.PrevPageButton,self.NextPageButton}) do
        b:SetScript("OnEnter",on)
        b:SetScript("OnLeave",off)
    end
end
function controls:OnMouseWheel(delta) if delta>0 then self:PreviousPage() else self:NextPage() end end
function controls:UpdateControls()
    self.PrevPageButton:SetEnabled(self.currentPage>1)
    self.NextPageButton:SetEnabled(self.currentPage<self.maxPages)
    local hidden=self.hideWhenSinglePage and self.maxPages<=1
    self:SetAlpha(hidden and 0 or 1)
    if not hidden then
        if self.displayMaxPages then self.PageText:SetFormattedText(self.currentPageWithMaxText,self.currentPage,self.maxPages)
        else self.PageText:SetFormattedText(self.currentPageOnlyText,self.currentPage) end
    end
    self:Layout()
end
function controls:OnPageButtonEnter() if self.onButtonEnterCallback then self.onButtonEnterCallback() end end
function controls:OnPageButtonLeave() if self.onButtonLeaveCallback then self.onButtonLeaveCallback() end end
function controls:SetOverridePagedContentFrame(f) self.overridePagedContentFrame=f end
bind("PagingControlsMixin",controls)

local base={
    ProcessTemplateInfo=hook,InitializeElementSplit=hook,OnDataGroupStarted=hook,OnNewViewStarted=hook,
    OnElementSpaceTakenFromView=hook,OnElementAddedToView=hook,OnSpacerAddedToView=hook,
    ProcessSpacerFrame=hook,ProcessElementFrame=hook,ApplyLayout=abstract,GetTotalViewSpace=abstract,
    GetViewSpaceNeededForElement=abstract,GetViewSpaceNeededForSpacer=abstract,WillElementUseTrackedViewSpace=abstract,
}
if not era then base.OnFillerStarted,base.ShouldContinueFiller=hook,hook end
function base:OnPagedContentFrameLoad()
    CallbackRegistryMixin.OnLoad(self)
    self.cachedTemplateInfos={}
    self.viewsPerPage=self.viewsPerPage or #self.ViewFrames
    self.framePoolCollection=CreateFramePoolCollection()
    self.frames={}
end
function base:SetElementTemplateData(data) self.elementTemplateData,self.cachedTemplateInfos=data,{} end
function base:SetPagingControls(pc) self.PagingControls=pc end
function base:SetDataProvider(dp,retain)
    if not self.elementTemplateData then error("SetElementTemplateData must be called before any SetDataProvider calls") end
    self:InternalRemoveDataProvider(true)
    self.dataProvider=dp
    self:UpdateElementViewDistribution()
    if not retain and self.PagingControls:GetCurrentPage()~=1 then self.PagingControls:SetCurrentPage(1)
    else self:DisplayViewsForCurrentPage() end
end
function base:RemoveDataProvider() self:InternalRemoveDataProvider(false) end
function base:InternalRemoveDataProvider(skip)
    if self.dataProvider then
        self.dataProvider:UnregisterCallback(DataProviderMixin.Event.OnSizeChanged,self)
        self.dataProvider:UnregisterCallback(DataProviderMixin.Event.OnSort,self)
    end
    self.dataProvider,self.viewDataList=nil,nil
    self.framePoolCollection:ReleaseAll()
    self.frames={}
    if not skip then self.PagingControls:SetMaxPages(1) end
end
local function updateMax(s)
    s.PagingControls:SetMaxPages(math.max(1,math.ceil(#s.viewDataList/s.viewsPerPage)))
end
function base:SetViewsPerPage(n,retain)
    if self.viewsPerPage==n then return end
    if not self.viewDataList then self.viewsPerPage=n; return end
    local first=self:GetViewDataIndexForPage(self.PagingControls:GetCurrentPage())
    self.viewsPerPage=n
    local page=retain and self:GetPageForViewDataIndex(first) or 1
    updateMax(self)
    if page~=self.PagingControls:GetCurrentPage() then self.PagingControls:SetCurrentPage(page)
    else self:DisplayViewsForCurrentPage() end
end
function base:UpdateElementViewDistribution()
    self.viewDataList=self:SplitElementsIntoViewData()
    updateMax(self)
end
function base:UpdateLayouts() self:UpdateElementViewDistribution(); self:DisplayViewsForCurrentPage() end
function base:GetViewDataIndexForPage(page,i) return (page-1)*self.viewsPerPage+(i or 1) end
function base:GetPageForViewDataIndex(i) return math.ceil(i/self.viewsPerPage) end
function base:GetFrames() return self.frames or {} end
function base:GetSize()
    local n=0
    for _,view in ipairs(self.viewDataList or {}) do n=n+#view end
    return n
end
function base:EnumerateFrames() return ipairs(self:GetFrames()) end
function base:ForEachFrame(fn)
    for _,b in self:EnumerateFrames() do if b.GetElementData and fn(b,b:GetElementData()) then return end end
end
local function find(s,predicate)
    local i=0
    for v,view in ipairs(s.viewDataList or {}) do
        for _,data in ipairs(view) do
            i=i+1
            if predicate(data,i) then return i,data,v end
        end
    end
end
function base:GetElementDataByIndex(index)
    local _,data=find(self,function(_,i) return i==index end)
    return data
end
function base:FindIndexByPredicate(fn) return (find(self,function(data) return fn(data) end)) end
function base:GetElementFrameByPredicate(fn)
    for _,b in self:EnumerateFrames() do if b.GetElementData and fn(b:GetElementData()) then return b end end
    return nil
end
function base:GetElementFrameByPredicateAndTemplate(fn,template,key)
    for b in self.framePoolCollection:EnumerateActiveByTemplate(template,key) do
        if b.GetElementData and fn(b:GetElementData()) then return b end
    end
    return nil
end
local function matchPage(s,fn,go)
    local _,data,v=find(s,function(d) return not d.isSpacer and fn(d) end)
    if not data then return nil end
    local page=s:GetPageForViewDataIndex(v)
    if go then s.PagingControls:SetCurrentPage(page)
    elseif s.PagingControls:GetCurrentPage()~=page then return data end
    local info=s:InternalGetTemplateInfo(data.templateKey)
    return data,s:GetElementFrameByPredicateAndTemplate(fn,info.template,data.templateKey)
end
function base:GoToElementByPredicate(fn) local _,b=matchPage(self,fn,true); return b end
function base:TryGetElementAndFrameByPredicate(fn) return matchPage(self,fn,false) end
function base:OnMouseWheel(delta) self.PagingControls:OnMouseWheel(delta) end
function base:OnDataProviderSizeChanged(pending) if not pending then self:OnDataProviderContentsChanged() end end
function base:OnDataProviderSort() self:OnDataProviderContentsChanged() end
base.OnDataProviderContentsChanged=base.UpdateLayouts
function base:OnPageChanged() self:DisplayViewsForCurrentPage() end
function base:InternalGetTemplateInfo(key)
    if not key or key=="" then return nil end
    if self.cachedTemplateInfos[key] then return self.cachedTemplateInfos[key] end
    local spec=self.elementTemplateData[key]
    if key==self.spacerTemplate or not era and key==self.fillerTemplate then spec={template=key} end
    if not spec then error(("PagedContentFrameBaseMixin: Failed to find template data for template key '%s'"):format(key)) end
    local info=C_XMLUtil.GetTemplateInfo(spec.template)
    info.template,info.initFunc,info.resetFunc=spec.template,spec.initFunc,spec.resetFunc
    self:ProcessTemplateInfo(info)
    self.cachedTemplateInfos[key]=info
    return info
end
function base:TryGetMaxGridCountForTemplateInView(key,i)
    if i>self.viewsPerPage then return nil,nil end
    local info=self:InternalGetTemplateInfo(key)
    if not info then return nil,nil end
    return self:TryGetMaxGridCountForTemplateInViewFrame(info,self.ViewFrames[i])
end
function base:TryGetMaxGridCountForTemplateInViewFrame() return nil,nil end

local function process(s,d,data,index,header,group)
    if era then s:ProcessElement(d,data,index,header,group)
    else s:ProcessElement(d,data,index,header,false,group) end
end
function base:SplitElementsIntoViewData()
    if not self.dataProvider then return end
    local d={viewDataList={},currentViewData={},totalViewSpace=0,viewSpaceRemaining=0,totalSpacerSize=0}
    local v=self.ViewFrames[1]
    self:InitializeElementSplit(d,v)
    d.totalViewSpace=self:GetTotalViewSpace(v)
    d.viewSpaceRemaining=d.totalViewSpace
    local spacer=self.spacerTemplate and self:InternalGetTemplateInfo(self.spacerTemplate)
    if spacer then d.totalSpacerSize=self:GetViewSpaceNeededForSpacer(d,spacer) end
    self:OnNewViewStarted(d)
    for _,group in self.dataProvider:Enumerate() do
        self:OnDataGroupStarted(d,group)
        if group.header then process(self,d,group.header,-1,true,group) end
        for i,data in ipairs(group.elements) do process(self,d,data,i,false,group) end
        if not era then
            self:OnFillerStarted(d)
            local info=self:InternalGetTemplateInfo(self.fillerTemplate)
            if info then
                local size=self:GetViewSpaceNeededForElement(d,nil,info)
                if size<=0 then error("Filler template must take positive space") end
                while self:ShouldContinueFiller(d.viewSpaceRemaining,size,d) do
                    self:ProcessElement(d,{templateKey=self.fillerTemplate},0,false,true,group)
                end
            end
        end
    end
    table.insert(d.viewDataList,d.currentViewData)
    return d.viewDataList
end
function base:ShouldStartNewView(left,size) return left<size end
function base:ProcessElement(d,data,i,header,filler,group)
    if era then group,filler=filler,nil else data.isFiller=filler end
    data.isHeader=header
    local info=self:InternalGetTemplateInfo(data.templateKey)
    local first=header or not group.header and i==1
    local spacer=d.totalSpacerSize>0 and first and #d.currentViewData>0
    if self:WillElementUseTrackedViewSpace(d,data,info,spacer) then
        local size=self:GetViewSpaceNeededForElement(d,data,info)
        local after=group.elements and group.elements[header and 1 or i+1]
        local nextSize=after and self:GetViewSpaceNeededForElement(d,after,self:InternalGetTemplateInfo(after.templateKey)) or 0
        local total=size+(spacer and d.totalSpacerSize or 0)+(header and nextSize or 0)
        if self:ShouldStartNewView(d.viewSpaceRemaining,total,d) and not filler then
            table.insert(d.viewDataList,d.currentViewData)
            d.viewSpaceRemaining,d.currentViewData=d.totalViewSpace,{}
            spacer=false
            self:OnNewViewStarted(d)
        end
        if spacer then
            local gap={isSpacer=true}
            table.insert(d.currentViewData,gap)
            d.viewSpaceRemaining=d.viewSpaceRemaining-d.totalSpacerSize
            self:OnSpacerAddedToView(d,gap)
        end
        d.viewSpaceRemaining=d.viewSpaceRemaining-size
        self:OnElementSpaceTakenFromView(d,data,info,size,nextSize)
    end
    table.insert(d.currentViewData,data)
    self:OnElementAddedToView(d,data,info)
end

local function acquire(s,data,i,spacer,filler)
    local pools=s.framePoolCollection
    if data.isSpacer then
        if not spacer then return end
        local b=pools:GetOrCreatePool(spacer.type,nil,s.spacerTemplate):Acquire()
        b.isSpacer=true
        s:ProcessSpacerFrame(b,data,i)
        return b
    elseif not era and data.isFiller then
        if not filler then return end
        local b=pools:GetOrCreatePool(filler.type,nil,s.fillerTemplate):Acquire()
        b.isFiller=true
        b:SetupFiller()
        s:ProcessElementFrame(b,data,i)
        return b
    end
    local info=s:InternalGetTemplateInfo(data.templateKey)
    local b,new=pools:GetOrCreatePool(info.type,nil,info.template,info.resetFunc,nil,data.templateKey):Acquire()
    table.insert(s:GetFrames(),b)
    s:ProcessElementFrame(b,data,i)
    b.isNew=new
    b.GetElementData=function() return data end
    return b
end
function base:DisplayViewsForCurrentPage()
    self.framePoolCollection:ReleaseAll()
    self.frames={}
    if not self.viewDataList or #self.viewDataList==0 then return end
    local page=self.PagingControls:GetCurrentPage()
    local spacer=self.spacerTemplate and self:InternalGetTemplateInfo(self.spacerTemplate)
    local filler=not era and self.fillerTemplate and self:InternalGetTemplateInfo(self.fillerTemplate)
    for i=1,self.viewsPerPage do
        local view=self.viewDataList[self:GetViewDataIndexForPage(page,i)]
        if view then
            local parent,frames=self.ViewFrames[i],{}
            for j,data in ipairs(view) do
                local b=acquire(self,data,j,spacer,filler)
                if b then b:SetParent(parent); frames[#frames+1]=b end
            end
            self:ApplyLayout(frames,parent)
            for _,b in ipairs(frames) do
                if b.GetElementData then
                    local data=b.GetElementData()
                    local init=self:InternalGetTemplateInfo(data.templateKey).initFunc
                    if init then init(b,data) end
                end
                b:Show()
            end
        end
    end
    self:TriggerEvent(PagedContentFrameBaseMixin.Event.OnUpdate)
end
bind("PagedContentFrameBaseMixin",base)

local list=Mixin({},base)
function list:InitializeElementSplit(d,v)
    if not v.IsLayoutFrame or not v:IsLayoutFrame() then error("View frames need to inherit from an appropriate LayoutFrame") end
    d.elementSpacing=v.spacing or 0
end
function list:WillElementUseTrackedViewSpace() return true end
function list:ProcessSpacerFrame(b,data,i) b.expand,b.layoutIndex=true,i end
function list:ProcessElementFrame(b,data,i)
    b.layoutIndex=i
    if self.autoExpandHeaders and data.isHeader then b.expand=true end
end
function list:ApplyLayout(frames,v)
    v.fixedWidth,v.fixedHeight=v:GetWidth(),v:GetHeight()
    for _,b in ipairs(frames) do b:Show() end
    v:Layout()
end
bind("BasePagedListContentFrameMixin",list)
local function axis(name,size,a,b)
    local methods=Mixin({},list)
    local padding=name:lower().."Padding"
    function methods:ProcessTemplateInfo(info)
        info[padding]=0
        for _,kv in ipairs(info.keyValues) do
            if kv.key==a or kv.key==b then info[padding]=info[padding]+(tonumber(kv.value) or 0) end
        end
    end
    function methods:GetTotalViewSpace(v) return v["Get"..size](v)-(v[a] or 0)-(v[b] or 0) end
    function methods:GetViewSpaceNeededForElement(d,data,info)
        return info[size:lower()]+info[padding]+d.elementSpacing
    end
    function methods:GetViewSpaceNeededForSpacer(d,info) return self.spacerSize+info[padding]+d.elementSpacing end
    function methods:ProcessSpacerFrame(frame,data,i)
        BasePagedListContentFrameMixin.ProcessSpacerFrame(self,frame,data,i)
        frame["Set"..size](frame,self.spacerSize)
    end
    bind("Paged"..name.."ListContentFrameMixin",methods)
end
axis("Vertical","Height","topPadding","bottomPadding")
axis("Horizontal","Width","leftPadding","rightPadding")

local grid=Mixin({},base)
function grid:InitializeElementSplit(d) d.filledStrideInCurrentRow=0 end
function grid:GetTotalViewSpace(v) return v:GetHeight() end
function grid:GetViewSpaceNeededForElement(d,data,info) return info.height+self.viewLayout.secondarySizePadding end
function grid:GetViewSpaceNeededForSpacer() return self.spacerSize+self.viewLayout.secondarySizePadding end
function grid:WillElementUseTrackedViewSpace(d,data,info,spacer)
    local used=d.filledStrideInCurrentRow
    local width=self:GetElementStride(info,data.isHeader,used==0)
    return spacer or width>=self.viewLayout.stride or used==0 or used+width>self.viewLayout.stride
end
function grid:OnElementSpaceTakenFromView(d) d.filledStrideInCurrentRow=0 end
function grid:OnElementAddedToView(d,data,info)
    local used=d.filledStrideInCurrentRow
    d.filledStrideInCurrentRow=used+self:GetElementStride(info,data.isHeader,used==0)
end
function grid:ApplyLayout(frames,v)
    GridLayoutUtil.ApplyGridLayout(frames,AnchorUtil.CreateAnchor("TOPLEFT",v,"TOPLEFT"),self.viewLayout)
end
function grid:TryGetMaxGridCountForTemplateInViewFrame(info,v)
    local layout=self.viewLayout
    if not layout then return nil,nil end
    local w,h=self:GetElementStride(info,false,false),info.height+layout.secondarySizePadding
    if w==0 or h==0 then return nil,nil end
    return Round((layout.stride+layout.primarySizePadding)/w),Round(self:GetTotalViewSpace(v)/h)
end
bind("BasePagedGridContentFrameMixin",grid)
local cell=Mixin({},grid)
function cell:InitializeElementSplit(d,v)
    BasePagedGridContentFrameMixin.InitializeElementSplit(self,d,v)
    self.viewLayout=GridLayoutUtil.CreateCellSizeGridLayout(self.cellsPerRow,self.xPadding,self.yPadding,1,-1,
        function(b) return b.cellSize or 1 end)
    self.autoExpandWidthPerCell=(v:GetWidth()-self.xPadding*(self.cellsPerRow-1))/self.cellsPerRow
end
function cell:GetElementStride(info,header) return header and self.autoExpandHeaders and self.viewLayout.stride or info.cellSize end
function cell:ProcessTemplateInfo(info)
    info.cellSize=1
    for _,kv in ipairs(info.keyValues) do if kv.key=="cellSize" then info.cellSize=tonumber(kv.value) or 1 end end
end
function cell:ProcessSpacerFrame(b)
    b:SetHeight(self.spacerSize)
    b.cellSize=self.viewLayout.stride
end
function cell:ProcessElementFrame(b,data)
    if self.autoExpandHeaders and data.isHeader then
        b.cellSize=self.viewLayout.stride
        b:SetWidth(self.ViewFrames[1]:GetWidth())
    elseif self.autoExpandElements and not data.isHeader then
        b:SetWidth(b.cellSize>=self.viewLayout.stride and self.ViewFrames[1]:GetWidth() or self.autoExpandWidthPerCell)
    end
end
bind("PagedCellSizeGridContentFrameMixin",cell)
local natural=Mixin({},grid)
function natural:InitializeElementSplit(d,v)
    BasePagedGridContentFrameMixin.InitializeElementSplit(self,d,v)
    self.viewLayout=GridLayoutUtil.CreateNaturalGridLayout(v:GetWidth(),self.xPadding,self.yPadding,1,-1)
end
function natural:GetElementStride(info,header,first)
    if header and self.autoExpandHeaders then return self.viewLayout.stride end
    return info.width+(first and 0 or self.viewLayout.primarySizePadding)
end
function natural:ProcessSpacerFrame(b) b:SetSize(self.ViewFrames[1]:GetWidth(),self.spacerSize) end
function natural:ProcessElementFrame(b,data)
    if self.autoExpandHeaders and data.isHeader then b:SetWidth(self.ViewFrames[1]:GetWidth()) end
end
bind("PagedNaturalSizeGridContentFrameMixin",natural)

-- Condensed grids fill each column vertically. Rebalance the remaining
-- elements when a group spans views, preserving row offsets between groups.
local condensed=Mixin({},base)
condensed.GetTotalViewSpace=grid.GetTotalViewSpace
condensed.WillElementUseTrackedViewSpace=list.WillElementUseTrackedViewSpace
function condensed:InitializeElementSplit(d,v)
    if not v.IsLayoutFrame or not v:IsLayoutFrame() then error("View frames need to inherit from StaticGridLayoutFrame") end
    self.autoExpandWidthPerColumn=(v:GetWidth()-self.xPadding*(self.columnsPerRow-1))/self.columnsPerRow
    d.remaining=0
    if not era then d.viewSpaceRemainingPerColumn={} end
end
local function reset(d,columns)
    d.rowsNeeded=math.ceil(d.remaining/columns)
    d.column,d.rows=1,{0}
    d.startRow,d.startSpace,d.endSpace=0,0,0
end
function condensed:OnDataGroupStarted(d,group)
    d.remaining=#group.elements
    reset(d,self.columnsPerRow)
end
function condensed:GetViewSpaceNeededForElement(d,data,info) return info.height+self.yPadding end
function condensed:GetViewSpaceNeededForSpacer() return self.spacerSize+self.yPadding end
local function started(d) return d.column~=1 or d.rows[1]>0 end
function condensed:ShouldStartNewView(left,size,d)
    return (left<size or d.rows[d.column]>=d.rowsNeeded) and (not started(d) or d.column>=self.columnsPerRow)
end
function condensed:OnNewViewStarted(d)
    if d.remaining>0 then reset(d,self.columnsPerRow) end
    d.filledRowsInView=0
end
function condensed:OnSpacerAddedToView(d,data)
    d.filledRowsInView=d.filledRowsInView+1
    data.gridColumn,data.gridRow=1,d.filledRowsInView
end
function condensed:OnElementSpaceTakenFromView(d,data,info,size,nextSize)
    if data.isHeader then condensed.OnSpacerAddedToView(self,d,data); return end
    local col=d.column
    if not started(d) then d.startRow,d.startSpace=d.filledRowsInView,d.viewSpaceRemaining+size end
    if col==1 then d.filledRowsInView=d.filledRowsInView+1 end
    d.remaining=d.remaining-1
    d.rows[col]=d.rows[col]+1
    data.gridColumn,data.gridRow=col,d.startRow+d.rows[col]
    local filler=not era and data.isFiller
    local full=d.viewSpaceRemaining<nextSize
    if not full and (filler or d.remaining>0 and d.rows[col]<d.rowsNeeded) then return end
    if col==1 or d.viewSpaceRemaining<d.endSpace then d.endSpace=d.viewSpaceRemaining end
    if col<self.columnsPerRow and d.remaining>0 then
        if not era then d.viewSpaceRemainingPerColumn[col]=d.viewSpaceRemaining end
        d.column,d.rows[col+1],d.viewSpaceRemaining=col+1,0,d.startSpace
    elseif col<self.columnsPerRow and filler and full then
        d.column,d.rows[col+1]=col+1,d.rows[col+1] or 0
        d.viewSpaceRemaining=d.viewSpaceRemainingPerColumn[col+1] or d.startSpace
    else
        if not era then d.viewSpaceRemainingPerColumn[col]=d.viewSpaceRemaining end
        d.viewSpaceRemaining=d.endSpace
    end
end
function condensed:ProcessSpacerFrame(b,data)
    b.gridColumn,b.gridRow,b.gridColumnSize=data.gridColumn,data.gridRow,self.columnsPerRow
    b:SetHeight(self.spacerSize)
end
function condensed:ProcessElementFrame(b,data)
    b.gridColumn,b.gridRow,b.gridColumnSize=data.gridColumn,data.gridRow,data.isHeader and self.columnsPerRow or 1
    if self.autoExpandHeaders and data.isHeader then b:SetWidth(self.ViewFrames[1]:GetWidth())
    elseif self.autoExpandElements and not data.isHeader then b:SetWidth(self.autoExpandWidthPerColumn) end
end
function condensed:ApplyLayout(frames,v)
    v.childXPadding,v.childYPadding=self.xPadding,self.yPadding
    for _,b in ipairs(frames) do b:Show() end
    v:Layout()
end
if not era then
    function condensed:OnFillerStarted(d) d.column=1 end
    function condensed:ShouldContinueFiller(left,size,d) return d.viewSpaceRemaining>size or d.column<self.columnsPerRow end
end
bind("PagedCondensedVerticalGridContentFrameMixin",condensed)
