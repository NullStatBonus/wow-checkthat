-- SharedXML/Shared/Scroll/ScrollUtil.lua. Drag capture belongs to the delegate
-- while the view recycles source rows. Keep the loaded client implementation.
local st, installed = ...
local target = rawget(_G,"ScrollBoxDragBehavior")
if not target then return end
local D, area = {}, DragIntersectionArea
for _, name in ipairs({"Dragging","DragEnabled","DragPredicate","DragRelativeToCursor","NotifyDragStart",
    "NotifyDropCandidates","NotifyDragReceived","DropLeave","DropEnter","DropPredicate","PostDrop",
    "FinalizeDrop","ChildrenFrames","ChildrenElementData","Reorderable"}) do
    local child = name:match("^Children")
    local key = child and "get"..name or name:sub(1,1):lower()..name:sub(2)
    D[(name=="DragEnabled" and "Is" or "Get")..name] = function(self) return self[key] end
    D[(child and "SetGet" or "Set")..name] = function(self,v) self[key]=v end
end
function D:Init(box)
    box.dragBehavior = self
    self.scrollBox, self.dragging, self.dragEnabled = box, false, true
    self.candidate, self.lastCandidate, self.childToParent = {}, {}, {}
    box.DragDelegate = box.DragDelegate or CreateFrame("Frame",nil,box)
    self.delegate = box.DragDelegate
    self.delegate.pools = CreateFramePoolCollection()
    self.dropPreviewFactory = function(template)
        local f = self:AcquireFromPool(template)
        self.dropPreview = f
        f:Show()
        f:ClearAllPoints()
        f:SetParent(box)
        f:SetFrameStrata("DIALOG")
        return f
    end
end
function D:SetAreaIntersectMargin(v) self.areaMargin=v end
function D:GetAreaIntersectMargin(...)
    if type(self.areaMargin)=="function" then return self.areaMargin(...) end
    return self.areaMargin or 5
end
function D:GetCursorFactory()
    self.cursorFactory = self.cursorFactory or ScrollUtil.GenerateCursorFactory(self.scrollBox)
    return self.cursorFactory
end
function D:SetCursorFactory(fn) self.cursorFactory=fn end
function D:SetCursorHitInsets(bottom,top) self.cursorHitInsets={bottom=bottom,top=top} end
function D:GetCursorHitInsets()
    local i=self.cursorHitInsets or {}
    return i.bottom or 0,i.top or 0
end
function D:GetChildrenElementDataTbl(data)
    return self.getChildrenElementData and self.getChildrenElementData(data) or nil
end
function D:RebuildOnDrop() return self.getChildrenFrames~=nil and self.getChildrenElementData~=nil end
function D:ClearCandidate() wipe(self.candidate) end
function D:AbortDrag() self.delegate:AbortDrag() end
function D:AcquireFromPool(template)
    local root=FrameUtil.GetRootParent(self.scrollBox)
    local kind=C_XMLUtil.GetTemplateInfo(template).type
    return self.delegate.pools:GetOrCreatePool(kind,root,template):Acquire()
end
function D:ReleaseToPool(f) self.delegate.pools:Release(f) end
function D:DropLeave()
    local old=self.lastCandidate
    if old and old.frame and old.frame.GetElementData and self.dropLeave then self.dropLeave(old) end
end
function D:ClearDropPreview()
    self:DropLeave()
    if self.dropPreview then self:ReleaseToPool(self.dropPreview); self.dropPreview=nil end
end
function D:NotifyStateInternal(f,on)
    local src=self.sourceData.elementData
    if f:GetElementData()==src then
        if self.notifyDragStart then self.notifyDragStart(f,on) end
    elseif self.notifyDropCandidates then self.notifyDropCandidates(f,on,src) end
end
local function children(d,f) return d.getChildrenFrames and d.getChildrenFrames(f) or {} end
function D:NotifyState(f,on)
    self:NotifyStateInternal(f,on)
    for _,child in ipairs(children(self,f)) do self:NotifyStateInternal(child,on) end
end
function D:NotifyStates(on)
    for _,f in self.scrollBox:EnumerateFrames() do self:NotifyState(f,on) end
end
function D:FindFrame(data)
    for _,f in self.scrollBox:EnumerateFrames() do
        if f:GetElementData()==data then return f end
        for _,child in ipairs(children(self,f)) do if child:GetElementData()==data then return f end end
    end
end
function D:ScrollBoxContainsCursor(x,y)
    local box=self.scrollBox
    return y<=box:GetTop() and y>=box:GetBottom() and x>=box:GetLeft() and x<=box:GetRight()
end
function D:TryVerticalEdgeScroll(elapsed,x,y)
    local box=self.scrollBox
    local delta=math.max(y-box:GetTop(),box:GetBottom()-y)
    if delta<=0 then return end
    local pan=4*elapsed*math.max(.1,math.min(1,delta/50)^3)
    if y>box:GetTop() then box:ScrollDecrease(pan) else box:ScrollIncrease(pan) end
end
function D:Register(stop,update)
    local box,delegate=self.scrollBox,self.delegate
    local root=FrameUtil.GetRootParent(box)
    delegate:SetScript("OnDragStop",function()
        delegate:SetScript("OnUpdate",nil)
        self:DropLeave()
        self:NotifyStates(false)
        delegate.pools:ReleaseAll()
        self.dropPreview,self.cursorFrame,self.dragging=nil,nil,false
        local offset=box:GetDerivedScrollOffset()
        if stop() then
            box:ScrollToOffset(offset)
            local result={dataProvider=box:GetDataProvider()}
            for k,v in pairs(self.dropResult or {}) do result[k]=v end
            if self.postDrop then self.postDrop(result) end
            if self:RebuildOnDrop() then box:Rebuild(ScrollBoxConstants.RetainScrollPosition) end
            if self.finalizeDrop then self.finalizeDrop(result) end
        end
        self:ClearCandidate()
    end)
    local function start(f)
        if not self.dragEnabled or self.dragPredicate and not self.dragPredicate(f,f:GetElementData()) then return end
        if not f:InterceptStartDrag(delegate) then return end
        local data,parent=f:GetElementData(),self.childToParent[f]
        self.dragging=true
        self.sourceData={elementData=data,elementDataIndex=f:GetElementDataIndex(),
            parentElementData=parent and parent:GetElementData()}
        local template,init=self:GetCursorFactory()(data)
        local cursor=self:AcquireFromPool(template)
        self.cursorFrame=cursor
        cursor:SetMouseMotionEnabled(false)
        cursor:SetMouseClickEnabled(false)
        cursor:SetFrameStrata("DIALOG")
        cursor:Show()
        if init then init(cursor,f,data) end
        if not self.dragging then return end
        self:NotifyStates(true)
        if not self.dragging then return end
        local dx,dy=0,0
        if self.dragRelativeToCursor then
            local x,y=InputUtil.GetCursorPosition(root)
            dx,dy=x-f:GetLeft(),y-f:GetTop()
        end
        delegate:SetScript("OnUpdate",function(_,dt)
            local x,y=InputUtil.GetCursorPosition(root)
            cursor:SetPoint("TOPLEFT",x-dx,y-dy-root:GetHeight())
            self:TryVerticalEdgeScroll(dt,x,y)
            if not self.reorderable then return end
            local old={}
            for k,v in pairs(self.candidate) do old[k]=v end
            self.lastCandidate=old
            self:ClearCandidate()
            if not self:ScrollBoxContainsCursor(x,y) or not update(x,y) then self:ClearDropPreview(); return end
            if old.frame==self.candidate.frame and old.area==self.candidate.area then return end
            self:ClearDropPreview()
            if self.dragging and self.dropEnter then self.dropEnter(self.dropPreviewFactory,self.candidate) end
            if self.dropPreview then self.dropPreview:Show() end
        end)
    end
    local function attach(f)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart",start)
    end
    local function init(_,f,data)
        attach(f)
        f:SetScript("OnReceiveDrag",self.notifyDragReceived)
        for i,child in ipairs(children(self,f)) do
            self.childToParent[child]=f
            attach(child)
            child.GetElementData=function() return self:GetChildrenElementDataTbl(data)[i] end
            child.GetElementDataIndex=function() return i end
        end
        if self.dragging then self:NotifyState(f,true) end
    end
    local function release(_,f)
        if self.dragging then self:NotifyState(f,false) end
        f:SetScript("OnDragStart",nil)
        f:SetScript("OnReceiveDrag",nil)
    end
    if box.RegisterCallback then
        box:RegisterCallback("OnInitializedFrame",init,init)
        box:RegisterCallback("OnReleasedFrame",release,release)
    end
end

local function hit(d,f,y,tree)
    local bottom,top=d:GetCursorHitInsets()
    local pos,height=y-f:GetBottom()-bottom,f:GetHeight()-bottom-top
    if tree and (pos<0 or pos>height) then return end
    local parent=d.childToParent[f]
    local margin=d:GetAreaIntersectMargin(f:GetElementData(),d.sourceData.elementData,
        {sourceData=d.sourceData,destinationData={parentElementData=parent and parent:GetElementData()}})
    if pos<margin then return area.Below end
    return pos+margin>height and area.Above or area.Inside
end
local function create(box)
    local d=CreateFromMixins(target)
    d:Init(box)
    return d
end
local function linear(box)
    local d=create(box)
    local function find(rows,y)
        local last
        for i,f in ipairs(rows) do
            local data=f:GetElementData()
            if y>=f:GetBottom() and y<=f:GetTop() and d.getChildrenFrames then
                local child=find(children(d,f),y)
                if child then child.parentElementData=data; return child end
            end
            last={frame=f,elementData=data,area=hit(d,f,y),prevFrame=rows[i-1],nextFrame=rows[i+1]}
            if last.area~=area.Below then break end
        end
        return last
    end
    local function update(_,y)
        local c,src=find(box:GetFrames(),y),d.sourceData.elementData
        if not c or c.elementData==src then return false end
        if c.area==area.Below and c.nextFrame and c.nextFrame:GetElementData()==src then return false end
        if c.area==area.Above and c.prevFrame and c.prevFrame:GetElementData()==src then return false end
        if d.dropPredicate and not d.dropPredicate(src,c) then return false end
        for k,v in pairs(c) do d.candidate[k]=v end
        return true
    end
    local function stop()
        local src,c=d.sourceData,d.candidate
        if not c.elementData then return false end
        local dp=box:GetDataProvider()
        local dst={elementData=c.elementData,elementDataIndex=c.frame:GetElementDataIndex(),parentElementData=c.parentElementData}
        local function remove(row)
            if not row.parentElementData then dp:Remove(row.elementData); return end
            local list=d:GetChildrenElementDataTbl(row.parentElementData)
            for i,v in ipairs(list) do if v==row.elementData then table.remove(list,i); return end end
        end
        local function insert(data,location,i)
            if location.parentElementData then table.insert(d:GetChildrenElementDataTbl(location.parentElementData),i,data)
            else dp:InsertAtIndex(data,i) end
            return {elementData=data,elementDataIndex=i,parentElementData=location.parentElementData}
        end
        local result={sourceData=src,destinationData=dst,isSwap=c.area==area.Inside}
        local a,b=src.elementDataIndex,dst.elementDataIndex
        if result.isSwap then
            remove(dst)
            remove(src)
            if a<=b then result.newDestinationData=insert(dst.elementData,src,a) end
            result.newSourceData=insert(src.elementData,dst,b)
            if a>b then result.newDestinationData=insert(dst.elementData,src,a) end
        else
            local i=b+(c.area==area.Below and 1 or 0)
            if src.parentElementData==dst.parentElementData and a<b then i=i-1 end
            remove(src)
            result.newSourceData=insert(src.elementData,dst,i)
            result.newDestinationData={elementData=dst.elementData}
        end
        d.dropResult=result
        return true
    end
    d:Register(stop,update)
    return d
end
local function tree(box)
    local d=create(box)
    local function update(_,y)
        local src=d.sourceData
        box:ForEachFrame(function(f,node)
            local parent=node
            while parent do
                if parent==src.elementData then return ScrollBoxConstants.ContinueIteration end
                parent=parent:GetParent()
            end
            local zone=hit(d,f,y,true)
            if zone then
                d.candidate.frame,d.candidate.elementData,d.candidate.area=f,node,zone
                if f:GetElementDataIndex()<src.elementDataIndex then return ScrollBoxConstants.StopIteration end
            end
        end)
        return d.candidate.frame~=nil
    end
    local function stop()
        local node,zone=d.candidate.elementData,d.candidate.area
        if not node then return false end
        if zone==area.Inside then node:MoveNode(d.sourceData.elementData)
        else node:GetParent():MoveNodeRelativeTo(d.sourceData.elementData,node,zone==area.Below and 1 or 0) end
        d.dropResult={}
        return true
    end
    d:Register(stop,update)
    return d
end
local function configure(d)
    d:SetDragRelativeToCursor(true)
    d:SetNotifyDragStart(function(f,on) f:SetAlpha(on and .5 or 1); f:SetMouseMotionEnabled(not on) end)
    d:SetNotifyDropCandidates(function(f,on) f:SetMouseMotionEnabled(not on) end)
    d:SetDropEnter(function(factory,c)
        if c.area==area.Inside then
            local f=factory("ScrollBoxDragBoxTemplate")
            f:SetPoint("TOPLEFT",c.frame,"TOPLEFT",3,-3)
            f:SetPoint("BOTTOMRIGHT",c.frame,"BOTTOMRIGHT",-3,3)
        else
            local above=c.area==area.Above
            local p,q=above and "BOTTOM" or "TOP",above and "TOP" or "BOTTOM"
            local f=factory("ScrollBoxDragLineTemplate")
            for _,side in ipairs({"LEFT","RIGHT"}) do f:SetPoint(p..side,c.frame,q..side,0,above and 3 or -3) end
        end
    end)
    return d
end
local function bind(t,key,path,fn)
    if (st.generated[path] and t[key]==st.generated[path]) or st.installedFrom[path]=="fake_blizzard.lua" then
        t[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_scrolldrag.lua"
        installed[#installed+1]=path
    end
end
for key,fn in pairs(D) do bind(target,key,"ScrollBoxDragBehavior."..key,fn) end
bind(_G,"CreateScrollBoxDragBehavior","CreateScrollBoxDragBehavior",create)
for k,fn in pairs({AddLinearDragBehavior=linear,AddTreeDragBehavior=tree,
    InitDefaultLinearDragBehavior=function(box) return configure(linear(box)) end,
    InitDefaultTreeDragBehavior=function(box) local d=tree(box); d:SetAreaIntersectMargin(5); return configure(d) end}) do
    bind(ScrollUtil,k,"ScrollUtil."..k,fn)
end
