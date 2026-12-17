-- Blizzard_UIWidgets/Blizzard_UIWidgetManager.lua and .xml, shared by both clients.
local st,installed=...
if not rawget(_G,"UIWidgetContainerMixin") then return end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_widgetcontainer.lua"
            installed[#installed+1]=path
        end
    end
end
local manager={}
function manager:OnLoad()
    self.widgetVisTypeInfo={}
    self.registeredWidgetContainers={}
end
function manager:OnWidgetContainerRegistered(f) self.registeredWidgetContainers[f]=true end
function manager:OnWidgetContainerUnregistered(f) self.registeredWidgetContainers[f]=nil end
function manager:UpdateProcessingUnit(unit,isGuid)
    if self.processingUnit~=unit then
        if isGuid then C_UIWidgetManager.SetProcessingUnitGuid(unit)
        else C_UIWidgetManager.SetProcessingUnit(unit) end
        self.processingUnit=unit
    end
end
function manager:GetWidgetTypeInfo(kind) return self.widgetVisTypeInfo[kind] end
function manager:RegisterWidgetVisTypeTemplate(kind,template,getInfo)
    if kind and template and template.frameType and template.frameTemplate and getInfo and not self.widgetVisTypeInfo[kind] then
        self.widgetVisTypeInfo[kind]={templateInfo=template,visInfoDataFunction=getInfo}
    end
end
function manager:EnumerateWidgetsByWidgetTag(tag)
    local widgets={}
    for f in pairs(self.registeredWidgetContainers) do f:GatherWidgetsByWidgetTag(widgets,tag) end
    return pairs(widgets)
end
bind("UIWidgetManagerMixin",manager)
function st.setupWidgetManager(f)
    if not f or rawget(f,"OnLoad")==UIWidgetManagerMixin.OnLoad then return end
    Mixin(f,UIWidgetManagerMixin)
    f:OnLoad()
    -- Replay the registrations for the two templates modeled by fake_widgetbars.
    for _,name in ipairs({"StatusBar","CaptureBar"}) do
        local kind=Enum.UIWidgetVisualizationType[name]
        local getter="Get"..name.."WidgetVisualizationInfo"
        f:RegisterWidgetVisTypeTemplate(kind,{frameType="FRAME",frameTemplate="UIWidgetTemplate"..name},function(id)
            local info=C_UIWidgetManager[getter](id)
            if info and info.shownState~=Enum.WidgetShownState.Hidden then return info end
        end)
    end
end
st.setupWidgetManager(rawget(_G,"UIWidgetManager"))

local horizontal={}
function horizontal:OnLoad()
    self.parentWidgetContainer=self:GetParent()
    self.childWidgets={}
end
function horizontal:AddChildWidget(w)
    table.insert(self.childWidgets,w)
    w:SetParent(self)
end
function horizontal:ResetChildWidgets()
    for _,w in ipairs(self.childWidgets) do w:SetParent(self.parentWidgetContainer) end
    self.childWidgets={}
end
bind("UIWidgetHorizontalWidgetContainerMixin",horizontal)

local function layout(f,widgets,skipLayout,skipClear)
    if not skipClear then f.horizontalRowContainerPool:ReleaseAll() end
    local v,h=f.verticalAnchorPoint,f.horizontalAnchorPoint
    local y=v:find("BOTTOM") and f.verticalAnchorYOffset or -f.verticalAnchorYOffset
    local x=h:find("RIGHT") and -f.horizontalAnchorXOffset or f.horizontalAnchorXOffset
    local d,sd=Enum.UIWidgetLayoutDirection,Enum.UIWidgetSetLayoutDirection
    local vertical=f.widgetSetLayoutDirection==sd.Vertical
    local overlap=f.widgetSetLayoutDirection==sd.Overlap
    local level,row=f:GetFrameLevel()
    for i,w in ipairs(widgets) do
        w:ClearAllPoints()
        local dir,prev=w.layoutDirection,widgets[i-1]
        if dir==d.Overlap or (dir==d.Default and overlap) then
            local anchor=vertical and v or h
            if prev then w:SetPoint(anchor,prev,anchor,0,0) else w:SetPoint(anchor,f) end
            w:SetParent(f)
        elseif dir==d.Vertical or (dir==d.Default and vertical) then
            if prev then w:SetPoint(v,row or prev,f.verticalRelativePoint,0,y)
            else w:SetPoint(v,f) end
            if row then row:Layout(); row=nil end
            w:SetParent(f)
        elseif not row or dir==d.HorizontalForceNewRow then
            if row then row:Layout() end
            local relative=row or prev
            row=f.horizontalRowContainerPool:Acquire()
            row:Show()
            if prev then row:SetPoint(f.horizontalRowAnchorPoint or v,relative,f.horizontalRowRelativePoint or f.verticalRelativePoint,0,y)
            else row:SetPoint(v,f,v) end
            w:SetPoint(h,row)
            row:AddChildWidget(w)
        else
            row:AddChildWidget(w)
            w:SetPoint(h,prev,f.horizontalRelativePoint,x,0)
        end
        w:SetFrameLevel(level+i)
    end
    if row then row:Layout() end
    if not skipLayout then FunctionUtil.SafeInvokeMethod(f,"Layout") end
end
bind(nil,{DefaultWidgetLayout=layout})

local container={}
local function resetRow(pool,row)
    row:ResetChildWidgets()
    Pool_HideAndClearAnchors(pool,row)
end
function container:OnLoad()
    self.widgetPools=CreateFramePoolCollection()
    self.horizontalRowContainerPool=CreateFramePool("FRAME",self,"UIWidgetHorizontalWidgetContainerTemplate",resetRow)
end
function container:OnEvent(event,info)
    if event=="UPDATE_ALL_UI_WIDGETS" then self:ProcessAllWidgets()
    elseif event=="UPDATE_UI_WIDGET" and self:IsRegisteredForWidgetSet(info.widgetSetID) and (not info.unit or info.unit==self.attachedUnit) then
        self:ProcessWidget(info.widgetID,info.widgetType)
    end
end
function container:MarkDirtyLayout()
    self.dirtyLayout=true
    self:SetScript("OnUpdate",self.OnUpdate)
end
function container:MarkCleanLayout()
    self.dirtyLayout=false
    self:SetScript("OnUpdate",nil)
end
function container:OnUpdate() if self.dirtyLayout then self:UpdateWidgetLayout() end end
function container:SetModelScenesShown(shown)
    self.FrontModelScene:SetShown(shown)
    self.BackModelScene:SetShown(shown)
end
function container:SetAttachedUnitAndType(info)
    if type(info)=="table" then self.attachedUnit,self.attachedUnitIsGuid=info.unit,info.isGuid
    elseif info then self.attachedUnit,self.attachedUnitIsGuid=info,false
    else self.attachedUnit,self.attachedUnitIsGuid=nil,nil end
end
function container:RegisterForWidgetSet(id,layoutFunc,init,unit)
    if self.widgetSetID then
        if self.widgetSetID==id then return end
        self:UnregisterForWidgetSet()
    end
    local info=id and C_UIWidgetManager.GetWidgetSetInfo(id)
    if not info then return end
    self.widgetSetID,self.layoutFunc,self.initFunc=id,layoutFunc or DefaultWidgetLayout,init
    self.widgetFrames,self.timerWidgets={},{}
    self.numTimers,self.numWidgetsShowing=0,0
    self:SetAttachedUnitAndType(unit)
    self.widgetSetLayoutDirection=self.forceWidgetSetLayoutDirection or info.layoutDirection
    self.verticalAnchorYOffset=info.verticalPadding
    if self.attachedUnit then C_UIWidgetManager.RegisterUnitForWidgetUpdates(self.attachedUnit,self.attachedUnitIsGuid) end
    self:ProcessAllWidgets()
    if self.showAndHideOnWidgetSetRegistration then self:Show() end
    self:RegisterEvent("UPDATE_ALL_UI_WIDGETS")
    self:RegisterEvent("UPDATE_UI_WIDGET")
    UIWidgetManager:OnWidgetContainerRegistered(self)
end
function container:UnregisterForWidgetSet()
    if not self.widgetSetID then return end
    self:RemoveAllWidgets()
    self:UpdateWidgetLayout()
    self.widgetSetID,self.layoutFunc,self.initFunc,self.dirtyLayout=nil,nil,nil,nil
    if self.showAndHideOnWidgetSetRegistration then self:Hide() end
    if self.attachedUnit then
        if UIWidgetManager.processingUnit==self.attachedUnit then UIWidgetManager.processingUnit=nil end
        C_UIWidgetManager.UnregisterUnitForWidgetUpdates(self.attachedUnit,self.attachedUnitIsGuid)
        self:SetAttachedUnitAndType(nil)
    end
    self:UnregisterEvent("UPDATE_ALL_UI_WIDGETS")
    self:UnregisterEvent("UPDATE_UI_WIDGET")
    UIWidgetManager:OnWidgetContainerUnregistered(self)
end
function container:IsRegisteredForWidgetSet(id)
    if id then return self.widgetSetID==id end
    return self.widgetSetID~=nil
end
function container:RegisterTimerWidget(id,w)
    if self.timerWidgets[id] then return end
    self.timerWidgets[id]=w
    if not self.ticker then
        self.ticker=C_Timer.NewTicker(1,function()
            for key,widget in pairs(self.timerWidgets) do self:ProcessWidget(key,widget.widgetType) end
        end)
    end
    self.numTimers=self.numTimers+1
end
local function cancelTicker(f)
    if f.ticker then f.ticker:Cancel(); f.ticker=nil end
end
function container:UnregisterTimerWidget(id)
    if not self.timerWidgets[id] then return end
    self.timerWidgets[id]=nil
    self.numTimers=self.numTimers-1
    if self.numTimers==0 then cancelTicker(self) end
end
function container:GatherWidgetsByWidgetTag(widgets,tag)
    for _,w in pairs(self.widgetFrames) do if tag==w.widgetTag then table.insert(widgets,w) end end
end
function container:MarkAllWidgetsForRemoval()
    for _,w in pairs(self.widgetFrames) do w.markedForRemove=true end
end
function container:AnimateOutAllMarkedWidgets()
    for _,w in pairs(self.widgetFrames) do if w.markedForRemove then w:AnimOut() end end
end
function container:RemoveAllWidgets()
    self.widgetFrames,self.timerWidgets={},{}
    self.numTimers,self.numWidgetsShowing=0,0
    cancelTicker(self)
    self.widgetPools:ReleaseAll()
end
function container:RemoveWidget(id)
    local w=self.widgetFrames[id]
    if not w then return end
    if w.hasTimer then self:UnregisterTimerWidget(id) end
    self.widgetPools:Release(w)
    self.widgetFrames[id]=nil
    self:MarkDirtyLayout()
end
local function resetWidget(_,w)
    w:OnReset()
    w:SetParent(nil)
end
function container:GetWidgetFromPools(template)
    if template then
        self.widgetPools:GetOrCreatePool(template.frameType,self,template.frameTemplate,resetWidget)
        local w=self.widgetPools:Acquire(template.frameTemplate)
        w:SetParent(self)
        return w
    end
end
local widgetFields={"hasTimer","orderIndex","widgetTag","inAnimType","outAnimType","layoutDirection","modelSceneLayer","scriptedAnimationEffectID"}
function container:CreateWidget(id,kind,definition,info)
    local w=self:GetWidgetFromPools(definition.templateInfo)
    w.widgetID,w.widgetSetID,w.widgetType=id,self.widgetSetID,kind
    for _,field in ipairs(widgetFields) do w[field]=info[field] end
    w.markedForRemove=nil
    if w.hasTimer then self:RegisterTimerWidget(id,w) end
    if self.initFunc then self.initFunc(w) end
    w:SetPoint("TOPLEFT",self,"TOPLEFT")
    self.widgetFrames[id]=w
    return w
end
function container:ProcessWidget(id,kind)
    local definition=UIWidgetManager:GetWidgetTypeInfo(kind)
    if not definition then return end
    UIWidgetManager:UpdateProcessingUnit(self.attachedUnit,self.attachedUnitIsGuid)
    local info=definition.visInfoDataFunction(id)
    local w=self.widgetFrames[id]
    if w and w.widgetType~=kind then self:RemoveWidget(id); w=nil end
    if not info then
        if w then w:AnimOut(); w.markedForRemove=nil end
        return
    end
    local fresh,order,direction=not w
    if fresh then w=self:CreateWidget(id,kind,definition,info)
    else order,direction,w.markedForRemove=w.orderIndex,w.layoutDirection,nil end
    w:Setup(info,self)
    if fresh then
        w:ApplyEffects(info)
        if w.OnAcquired then w:OnAcquired(info) end
    end
    if order~=w.orderIndex or direction~=w.layoutDirection then self:MarkDirtyLayout() end
end
function container:ProcessAllWidgets()
    self:MarkAllWidgetsForRemoval()
    for _,info in ipairs(C_UIWidgetManager.GetAllWidgetsBySetID(self.widgetSetID)) do
        self:ProcessWidget(info.widgetID,info.widgetType)
    end
    self:AnimateOutAllMarkedWidgets()
    self:UpdateWidgetLayout()
end
function container:GetNumWidgetsShowing() return self.numWidgetsShowing or 0 end
function container:HasAnyWidgetsShowing() return self:GetNumWidgetsShowing()>0 end
local function less(a,b)
    if a.orderIndex==b.orderIndex then return a.widgetID<b.widgetID end
    return a.orderIndex<b.orderIndex
end
function container:UpdateWidgetLayout()
    if self:IsRegisteredForWidgetSet() then
        local widgets={}
        for _,w in pairs(self.widgetFrames) do table.insert(widgets,w) end
        table.sort(widgets,less)
        self.numWidgetsShowing=#widgets
        FunctionUtil.SafeInvokeMethod(self,"MarkDirty")
        self:layoutFunc(widgets)
    end
    self:MarkCleanLayout()
end
bind("UIWidgetContainerMixin",container)

-- Blizzard_SharedXML/LayoutFrame.lua: OverrideLayoutFrameOnUpdateMixin.
local override={}
function override:NeedsOnUpdate() return false end
function override:ShouldRegisterOnUpdate() return self.dirty or self:NeedsOnUpdate() end
function override:UpdateOnUpdateRegistration()
    if self:ShouldRegisterOnUpdate() then
        if not self:GetScript("OnUpdate") then self:SetScript("OnUpdate",self.OnUpdate) end
    elseif self:GetScript("OnUpdate") then self:SetScript("OnUpdate",nil) end
end
function override:OnUpdate(elapsed)
    BaseLayoutMixin.OnUpdate(self,elapsed)
    if self:NeedsOnUpdate() then self:OverrideOnUpdate(elapsed) end
    self:UpdateOnUpdateRegistration()
end
function override:OverrideOnUpdate() end
st.clientHooks=st.clientHooks or {}
st.clientHooks["OverrideLayoutFrameOnUpdateMixin.OverrideOnUpdate"]=true
bind("OverrideLayoutFrameOnUpdateMixin",override)
local resize=Mixin({},override)
function resize:NeedsOnUpdate() return self.dirtyLayout end
function resize:MarkDirtyLayout()
    self.dirtyLayout=true
    self:UpdateOnUpdateRegistration()
end
function resize:MarkCleanLayout()
    self.dirtyLayout=false
    self:UpdateOnUpdateRegistration()
end
function resize:OverrideOnUpdate() self:UpdateWidgetLayout() end
bind("UIWidgetContainerResizeMixin",resize)
