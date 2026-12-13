-- Blizzard_MapCanvas/Blizzard_MapCanvas.lua. The stock WorldMapFrame has its
-- own lifecycle. These methods belong to addon-created map canvases.
local st,installed,era=...
local dest=rawget(_G,"MapCanvasMixin")
if not dest then return end
local M={}
function M:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    self:SetUndefinedEventsAllowed(true)
    self.detailLayerPool=CreateFramePool("FRAME",self:GetCanvas(),"MapCanvasDetailLayerTemplate")
    self.dataProviders,self.dataProviderEventsCount={},{}
    self.pinPools,self.pinTemplateTypes,self.pinsToNudge={},{},{}
    self.activeAreaTriggers,self.lockReasons={},{}
    self.pinFrameLevelsManager=CreateFromMixins(MapCanvasPinFrameLevelsManagerMixin)
    self.pinFrameLevelsManager:Initialize()
    if era then self.mouseClickHandlers={}
    else
        self.mouseClickHandlers=MapCanvasSecureUtil.CreateHandlerRegistry()
        self.globalPinMouseActionHandlers=MapCanvasSecureUtil.CreateHandlerRegistry()
        self.cursorHandlers=MapCanvasSecureUtil.CreateHandlerRegistry()
        self.pinSuppressors,self.currentPoIPins={},{}
    end
    self:EvaluateLockReasons()
    self.debugAreaTriggers=false
end
function M:GetCanvas() return self.ScrollContainer.Child end
function M:GetCanvasContainer() return self.ScrollContainer end
function M:OnFrameSizeChanged() self.ScrollContainer:OnCanvasSizeChanged() end
function M:IsCanvasMouseFocus() return self.ScrollContainer:IsMouseMotionFocus() end
for k in ([[
    GetCanvasScale GetCanvasZoomPercent HasZoomLevels IsZoomingIn IsZoomingOut IsAtMaxZoom IsAtMinZoom
    GetViewRect GetMaxZoomViewRect GetMinZoomViewRect GetScaleForMaxZoom GetScaleForMinZoom
    CalculateZoomScaleAndPositionForAreaInViewRect NormalizeHorizontalSize DenormalizeHorizontalSize
    NormalizeVerticalSize DenormalizeVerticalSize GetNormalizedCursorPosition GetNormalizedGamepadCursorPosition
    HasGamepadCursorInput ShouldZoomInOnClick ShouldNavigateOnClick ShouldPanOnClick ShouldZoomInstantly
    ShouldNavigateIgnoreZoneMapPositionData
]]):gmatch("%S+") do
    M[k]=function(self,...)
        local scroll=self.ScrollContainer
        return scroll[k](scroll,...)
    end
end
for k in ([[
    ZoomIn ZoomOut ResetZoom InstantPanAndZoom SetMouseWheelZoomMode SetShouldZoomInOnClick
    SetShouldNavigateOnClick SetShouldNavigateIgnoreZoneMapPositionData SetShouldPanOnClick SetShouldZoomInstantly
]]):gmatch("%S+") do
    M[k]=function(self,...)
        local scroll=self.ScrollContainer
        scroll[k](scroll,...)
    end
end
function M:AddLockReason(reason) self.lockReasons[reason]=true; self:EvaluateLockReasons() end
function M:RemoveLockReason(reason) self.lockReasons[reason]=nil; self:EvaluateLockReasons() end
function M:EvaluateLockReasons()
    local b,locked=self.BorderFrame,next(self.lockReasons)~=nil
    b:EnableMouse(locked)
    b:EnableMouseWheel(locked)
    if b.Underlay then b.Underlay:SetShown(locked) end
end

function M:AddDataProvider(p) self.dataProviders[p]=true; p:OnAdded(self) end
function M:RemoveDataProvider(p)
    p:RemoveAllData()
    self.dataProviders[p]=nil
    p:OnRemoved(self)
end
function M:AddDataProviderEvent(event)
    local counts=self.dataProviderEventsCount
    counts[event]=(counts[event] or 0)+1
    self:RegisterEvent(event)
end
function M:RemoveDataProviderEvent(event)
    local counts=self.dataProviderEventsCount
    if counts[event]==1 then counts[event]=nil; self:UnregisterEvent(event)
    elseif counts[event] then counts[event]=counts[event]-1 end
end
local function providers(self,method,...)
    for p in pairs(self.dataProviders) do p[method](p,...) end
end
function M:RefreshAllDataProviders(show)
    -- The Forever callback reads a global rather than the enclosing parameter.
    if not era then show=rawget(_G,"fromOnShow") end
    providers(self,"RefreshAllData",show)
end
function M:OnEvent(event,...)
    if not era and event=="HANDLE_UI_ACTION" then self:HandleUIAction(...)
    else providers(self,"SignalEvent",event,...) end
end
function M:HandleUIAction(kind)
    if kind==Enum.UIActionType.UpdateMapSystem then self:RefreshAllDataProviders() end
end
function M:ModifyDataProviderOnUpdate(p,registered)
    self.pendingOnUpdateDataProviders=self.pendingOnUpdateDataProviders or {}
    self.pendingOnUpdateDataProviders[p]=registered
    self.onUpdateDataProvidersDirty=true
end
function M:RegisterDataProviderOnUpdate(p) self:ModifyDataProviderOnUpdate(p,true) end
function M:UnregisterDataProviderOnUpdate(p) self:ModifyDataProviderOnUpdate(p,false) end
function M:RunDataProviderOnUpdate()
    if self.onUpdateDataProvidersDirty then
        self.onUpdateDataProviders=self.onUpdateDataProviders or {}
        for p,enabled in pairs(self.pendingOnUpdateDataProviders) do self.onUpdateDataProviders[p]=enabled or nil end
    end
    if self.onUpdateDataProviders then for p in pairs(self.onUpdateDataProviders) do p:OnUpdate() end end
end
function M:GetMapID() return self.mapID or MapUtil.GetDisplayableMapForPlayer() end
function M:OnMapChanged() providers(self,"OnMapChanged") end
function M:GetMapInsetPool() return self.mapInsetPool end
function M:SetMapInsetPool(pool) self.mapInsetPool=pool end
function M:ResetInsets()
    if self.mapInsetPool then self.mapInsetPool:ReleaseAll(); self.mapInsetsByIndex={} end
end
function M:RefreshInsets() self:ResetInsets() end
function M:AddInset(index,id,...)
    if self.mapInsetPool then
        local inset=self.mapInsetPool:Acquire()
        inset:Initialize(self,not self.expandedMapInsetsByMapID[id],index,id,...)
        self.mapInsetsByIndex[index]=inset
    end
end
function M:GetGlobalPosition(x,y,index)
    local inset=self.mapInsetsByIndex and self.mapInsetsByIndex[index]
    if inset then return inset:GetGlobalPosition(x,y) end
    return x,y
end
function M:GetGlobalAlpha() return self.globalAlpha or 1 end
function M:SetGlobalAlpha(value)
    if self.globalAlpha==value then return end
    self.globalAlpha=value
    for layer in self.detailLayerPool:EnumerateActive() do layer:SetGlobalAlpha(value) end
    providers(self,"OnGlobalAlphaChanged")
end
function M:AreDetailLayersLoaded()
    for layer in self.detailLayerPool:EnumerateActive() do
        if not layer:IsFullyLoaded() then return false end
    end
    return true
end
function M:AdjustDetailLayerAlpha() self.ScrollContainer:AdjustDetailLayerAlpha(self.detailLayerPool) end
function M:RefreshDetailLayers()
    if not self.areDetailLayersDirty then return end
    self.detailLayerPool:ReleaseAll()
    for index in ipairs(C_Map.GetMapArtLayers(self.mapID)) do
        local layer=self.detailLayerPool:Acquire()
        layer:SetAllPoints(self:GetCanvas())
        if era then layer:SetMapAndLayer(self.mapID,index) else layer:SetMapAndLayer(self.mapID,index,self) end
        layer:SetGlobalAlpha(self:GetGlobalAlpha())
        layer:Show()
    end
    self:AdjustDetailLayerAlpha()
    self.areDetailLayersDirty=false
end
function M:ForceRefreshDetailLayers() self.areDetailLayersDirty=true; self:RefreshDetailLayers() end
function M:RefreshAll(show)
    self:RefreshDetailLayers()
    self:RefreshInsets()
    self:RefreshAllDataProviders(show)
end
function M:SetPinTemplateType(key,value) self.pinTemplateTypes[key]=value end
function M:GetPinTemplateType(key)
    if not self.pinTemplateTypes[key] then
        local info=C_XMLUtil.GetTemplateInfo(key)
        self.pinTemplateTypes[key]=info and info.type or "FRAME"
    end
    return self.pinTemplateTypes[key]
end
function M:EnumeratePinsByTemplate(key)
    local pool=self.pinPools[key]
    if pool then return pool:EnumerateActive() end
    return nop
end
function M:GetNumActivePinsByTemplate(key)
    local pool=self.pinPools[key]
    return pool and pool:GetNumActive() or 0
end
function M:EnumerateAllPins()
    local key,pool=next(self.pinPools)
    local pin
    return function()
        while pool do
            pin=pool:GetNextActive(pin)
            if pin then return pin end
            key,pool=next(self.pinPools,key)
        end
    end,nil
end
function M:ExecuteOnAllPins(fn,...)
    for _,pool in pairs(self.pinPools) do
        for pin in pool:EnumerateActive() do fn(pin,...) end
    end
end
local function eachPin(self,fn,...)
    if era then for pin in self:EnumerateAllPins() do fn(pin,...) end
    else self:ExecuteOnAllPins(fn,...) end
end
function M:GetGlobalPinScale() return self.globalPinScale or 1 end
function M:SetGlobalPinScale(value)
    if value==self.globalPinScale then return end
    self.globalPinScale=value
    eachPin(self,function(pin) pin:ApplyCurrentScale() end)
end
function M:ReapplyPinFrameLevels(level)
    eachPin(self,function(pin) if pin:GetFrameLevelType()==level then pin:ApplyFrameLevel() end end)
end
function M:CallMethodOnPinsAndDataProviders(method,...)
    providers(self,method,...)
    eachPin(self,function(pin,...) pin[method](pin,...) end,...)
end
function M:OnMapInsetSizeChanged(id,index,expanded)
    self.expandedMapInsetsByMapID[id]=expanded
    self:CallMethodOnPinsAndDataProviders("OnMapInsetSizeChanged",index,expanded)
end
for _,name in ipairs({"OnMapInsetMouseEnter","OnMapInsetMouseLeave","OnCanvasSizeChanged","OnCanvasPanChanged"}) do
    M[name]=function(self,...) self:CallMethodOnPinsAndDataProviders(name,...) end
end
function M:OnCanvasScaleChanged()
    self:AdjustDetailLayerAlpha()
    if self.mapInsetsByIndex then for _,inset in pairs(self.mapInsetsByIndex) do inset:OnCanvasScaleChanged() end end
    self:CallMethodOnPinsAndDataProviders("OnCanvasScaleChanged")
    if not era then self:SetPinSuppressionDirty() end
end
function M:SetPinNudgingDirty() self.pinNudgingDirty=true end
function M:AddPinToNudge(pin) table.insert(self.pinsToNudge,pin) end
function M:IsPinNudgingDirty() return self.pinNudgingDirty or (self.pinsToNudge and #self.pinsToNudge>0) end
function M:MarkPinNudgingClean() self.pinNudgingDirty,self.pinsToNudge=false,{} end
function M:EnumeratePinsToNudge()
    if self.pinNudgingDirty then return self:EnumerateAllPins() end
    return ipairs(self.pinsToNudge)
end
function M:ExecuteOnPinsToNudge(all,some,...)
    if self.pinNudgingDirty then self:ExecuteOnAllPins(all,...)
    else secureexecuterange(self.pinsToNudge,some,...) end
end
function M:SetPinSuppressionDirty() self.pinSuppressionDirty=true end
function M:MarkPinSuppressionClean() self.pinSuppressionDirty=false end
function M:IsPinSuppressionDirty() return self.pinSuppressionDirty end
function M:GetPinSuppressors() return self.pinSuppressors end
function M:SetPinPostProcessDirty()
    self:SetPinNudgingDirty()
    if not era then self:SetPinSuppressionDirty() end
end
function M:RemovePin(pin)
    if pin:GetNudgeSourceRadius()>0 then
        if era then self:SetPinNudgingDirty() else self:SetPinPostProcessDirty() end
    end
    self.pinPools[pin.pinTemplate]:Release(pin)
    self.ScrollContainer:MarkCanvasDirty()
end
function M:RemoveAllPinsByTemplate(key)
    if self.pinPools[key] then self.pinPools[key]:ReleaseAll(); self.ScrollContainer:MarkCanvasDirty() end
end
function M:SetPinPosition(pin,x,y,index)
    self:ApplyPinPosition(pin,x,y,index)
    if not pin:IgnoresNudging() then
        if pin:GetNudgeSourceRadius()>0 then self:SetPinNudgingDirty() else self:AddPinToNudge(pin) end
    end
    if not era and InputUtil.IsGamepadUIEnabled() then pin:SetShown(x>=0 and x<=1 and y>=0 and y<=1) end
end

function M:AcquireAreaTrigger(namespace)
    local group=self.activeAreaTriggers[namespace] or {}
    self.activeAreaTriggers[namespace]=group
    local rect=CreateRectangle()
    rect.enclosed,rect.intersects=false,false
    group[rect]=true
    self.ScrollContainer:MarkAreaTriggersDirty()
    return rect
end
for suffix,field in pairs({EnclosedCallback="enclosedCallback",IntersectsCallback="intersectCallback",Predicate="triggerPredicate"}) do
    M["SetAreaTrigger"..suffix]=function(self,rect,fn)
        rect[field]=fn
        self.ScrollContainer:MarkAreaTriggersDirty()
    end
end
function M:ReleaseAreaTriggers(namespace)
    self.activeAreaTriggers[namespace]=nil
    self:TryRefreshingDebugAreaTriggers()
end
function M:ReleaseAreaTrigger(namespace,rect)
    local group=self.activeAreaTriggers[namespace]
    if group then group[rect]=nil; self:TryRefreshingDebugAreaTriggers() end
end
local function crossing(rect,view,key,test,fn)
    if not fn then return end
    local value=(not rect.triggerPredicate or rect.triggerPredicate(rect)) and view[test](view,rect)
    if rect[key]~=value then rect[key]=value; fn(rect,value) end
end
function M:UpdateAreaTriggers(view)
    for _,group in pairs(self.activeAreaTriggers) do
        for rect in pairs(group) do
            crossing(rect,view,"intersects","IntersectsRect",rect.intersectCallback)
            crossing(rect,view,"enclosed","EnclosesRect",rect.enclosedCallback)
        end
    end
    self:TryRefreshingDebugAreaTriggers()
end
function M:SetDebugAreaTriggersEnabled(value)
    self.debugAreaTriggers=value
    self.ScrollContainer:MarkAreaTriggersDirty()
end
function M:TryRefreshingDebugAreaTriggers()
    if self.debugAreaTriggers then self:RefreshDebugAreaTriggers()
    elseif self.debugAreaTriggerPool then self.debugAreaTriggerPool:ReleaseAll() end
end

if era then
    function M:AddCanvasClickHandler(fn,priority)
        table.insert(self.mouseClickHandlers,{handler=fn,priority=priority or 0})
        table.sort(self.mouseClickHandlers,function(a,b) return a.priority>b.priority end)
    end
    function M:RemoveCanvasClickHandler(fn,priority)
        for index,row in ipairs(self.mouseClickHandlers) do
            if row.handler==fn and (not priority or row.priority==priority) then
                -- The Era source calls table.remove with only the index.
                table.remove(index)
                break
            end
        end
    end
    function M:ProcessCanvasClickHandlers(...)
        for _,row in ipairs(self.mouseClickHandlers) do
            local ok,done=xpcall(row.handler,CallErrorHandler,self,...)
            if ok and done then return true end
        end
        return false
    end
else
    function M:AddCanvasClickHandler(fn,priority) self.mouseClickHandlers:AddHandler(fn,priority) end
    function M:RemoveCanvasClickHandler(fn,priority) self.mouseClickHandlers:RemoveHandler(fn,priority) end
    function M:ProcessCanvasClickHandlers(...)
        local ok,done=self.mouseClickHandlers:InvokeHandlers(self,...)
        return ok,done
    end
    function M:AddCursorHandler(fn,priority) self.cursorHandlers:AddHandler(fn,priority) end
    function M:RemoveCursorHandler(fn,priority) self.cursorHandlers:RemoveHandler(fn,priority) end
    function M:IsCanvasMouseFocusOrPinFocus()
        if self.ScrollContainer:IsMouseMotionFocus() then return true end
        for _,focus in ipairs(GetMouseFoci()) do if focus.owningMap==self then return true end end
        return false
    end
    function M:ProcessCursorHandlers()
        if self:IsCanvasMouseFocusOrPinFocus() then
            local ok,cursor=self.cursorHandlers:InvokeHandlers(self)
            if ok and cursor then self.lastCursor=cursor; SetCursor(cursor); return end
        end
        if self.lastCursor then self.lastCursor=nil; ResetCursor() end
    end
    function M:GetMaskTexture() return self.maskTexture end
    function M:SetMaskTexture(mask)
        if self.maskTexture then
            for t in pairs(self.maskableTextures) do
                self.maskableTextures[t]=false
                t:RemoveMaskTexture(self.maskTexture)
            end
        end
        self.maskTexture=mask
        if self.maskableTextures then self:RefreshMaskableTextures() else self.maskableTextures={} end
    end
    function M:GetUseMaskTexture() return not not self.useMaskTexture end
    function M:SetUseMaskTexture(enabled)
        if not self:GetMaskTexture() then error("Must have a mask texture") end
        self.useMaskTexture=enabled
        self:RefreshMaskableTextures()
    end
    function M:AddMaskableTexture(t)
        local mask=self:GetMaskTexture()
        if not mask or self.maskableTextures[t]~=nil then return end
        self.maskableTextures[t]=self:GetUseMaskTexture()
        if self.maskableTextures[t] then t:AddMaskTexture(mask) end
    end
    function M:RefreshMaskableTextures()
        local mask,enabled=self:GetMaskTexture(),self:GetUseMaskTexture()
        for t,active in pairs(self.maskableTextures) do
            if active~=enabled then
                self.maskableTextures[t]=enabled
                if enabled then t:AddMaskTexture(mask) else t:RemoveMaskTexture(mask) end
            end
        end
    end
end
for key,fn in pairs(M) do
    local path="MapCanvasMixin."..key
    if st.generated[path] and dest[key]==st.generated[path] then
        dest[key]=fn
        installed[#installed+1]=path
        st.generated[path],st.installedFrom[path]=nil,"fake_canvascontrols.lua"
    end
end
