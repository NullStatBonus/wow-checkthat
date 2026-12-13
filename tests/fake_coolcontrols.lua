-- Forever Blizzard_CooldownViewer/CooldownViewer.lua, viewer frames.
local st,installed,era=...
if era then return end
local function hook() end
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_coolcontrols.lua"
            installed[#installed+1]=path
            if fn==hook then
                st.clientHooks=st.clientHooks or {}
                st.clientHooks[path]=true
            end
        end
    end
end
local viewer,spells,bar={},{},{}
local function dispatch(self,method,...)
    for f in self.itemFramePool:EnumerateActive() do f[method](f,...) end
end
function viewer:GetItemContainerFrame() return self end
function viewer:GetItemFrames() return self:GetItemContainerFrame():GetLayoutChildren() end
function viewer:OnLoad()
    self.itemFramePool=CreateFramePool("FRAME",self:GetItemContainerFrame(),self.itemTemplate,function(pool,f)
        Pool_HideAndClearAnchors(pool,f)
        f:ResetCooldownData()
        f.layoutIndex=nil
    end)
    self.pandemicIconPool=CreateFramePool("FRAME",self,self:GetPandemicStateFrameTemplate())
    self.iconLimit,self.iconDirection,self.iconPadding=1,Enum.CooldownViewerIconDirection.Right,5
    self.isHorizontal,self.iconScale,self.timerShown,self.tooltipsShown=true,1,true,true
    self.auraInstanceIDToItemFramesMap,self.itemFramesNeedingTargetUpdateMap,self.itemFramesNeedingOnUpdateMap={},{},{}
    self:UpdateOnUpdateScript()
    self:RegisterEvent("PLAYER_IN_COMBAT_CHANGED")
    self:RegisterEvent("PLAYER_LEVEL_CHANGED")
    EventRegistry:RegisterFrameEventAndCallback("VARIABLES_LOADED",self.OnVariablesLoaded,self)
    CVarCallbackRegistry:RegisterCallback("cooldownViewerEnabled",self.OnCooldownViewerEnabledCVarChanged,self)
    EventRegistry:RegisterCallback("CooldownViewerSettings.OnShow",self.OnViewerSettingsShownStateChange,self)
    EventRegistry:RegisterCallback("CooldownViewerSettings.OnHide",self.OnViewerSettingsShownStateChange,self)
    EventRegistry:RegisterCallback("EditMode.RefreshCooldownViewer",self.OnEditModeRefreshCooldownViewer,self)
    self:UpdateShownState()
    self.Selection:SetAllPoints(self:GetItemContainerFrame())
end
function viewer:RegisterAuraInstanceIDItemFrame(id,f)
    if not id then return end
    local map=self.auraInstanceIDToItemFramesMap
    map[id]=map[id] or {}
    tInsertUnique(map[id],f)
end
function viewer:UnregisterAuraInstanceIDItemFrame(id,f)
    local map=self.auraInstanceIDToItemFramesMap
    tDeleteItem(map[id],f)
    if #map[id]==0 then map[id]=nil end
end
function viewer:RegisterItemFrameForTargetUpdate(f) self.itemFramesNeedingTargetUpdateMap[f]=true end
function viewer:UnregisterItemFrameForTargetUpdate(f) self.itemFramesNeedingTargetUpdateMap[f]=nil end
function viewer:RegisterItemFrameForOnUpdate(f)
    self.itemFramesNeedingOnUpdateMap[f]=true
    self:UpdateOnUpdateScript()
end
function viewer:UnregisterItemFrameForOnUpdate(f)
    self.itemFramesNeedingOnUpdateMap[f]=nil
    self:UpdateOnUpdateScript()
end
function viewer:UpdateOnUpdateScript()
    self:SetScript("OnUpdate",next(self.itemFramesNeedingOnUpdateMap) and self.OnUpdate or nil)
end
function viewer:OnUpdate(elapsed)
    local now=GetTime()
    for f in pairs(self.itemFramesNeedingOnUpdateMap) do f:OnUpdate(elapsed,now) end
end
local events={"COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED","SPELL_UPDATE_ICON","PLAYER_TARGET_CHANGED","PLAYER_TOTEM_UPDATE","BAG_UPDATE_COOLDOWN"}
local spellEvents={
    SPELL_UPDATE_COOLDOWN={"OnSpellUpdateCooldownEvent",5},
    SPELL_ACTIVATION_OVERLAY_GLOW_SHOW={"OnSpellActivationOverlayGlowShowEvent",1},
    SPELL_ACTIVATION_OVERLAY_GLOW_HIDE={"OnSpellActivationOverlayGlowHideEvent",1},
    SPELL_UPDATE_USES={"OnSpellUpdateUsesEvent",2},
    SPELL_UPDATE_USABLE={"OnSpellUpdateUsableEvent",0},
    SPELL_RANGE_CHECK_UPDATE={"OnSpellRangeCheckUpdateEvent",3},
}
function viewer:OnShow()
    for _,event in ipairs(events) do self:RegisterEvent(event) end
    self:RegisterUnitEvent("UNIT_AURA","player","target")
    EventRegistry:RegisterCallback("CooldownViewerSettings.OnDataChanged",self.OnCooldownDataChanged,self)
    self:RefreshLayout()
end
function viewer:OnHide()
    for _,event in ipairs(events) do self:UnregisterEvent(event) end
    self:UnregisterEvent("UNIT_AURA")
    EventRegistry:UnregisterCallback("CooldownViewerSettings.OnDataChanged",self)
end
function spells:OnShow()
    CooldownViewerMixin.OnShow(self)
    for event in pairs(spellEvents) do self:RegisterEvent(event) end
end
function spells:OnHide()
    CooldownViewerMixin.OnHide(self)
    for event in pairs(spellEvents) do self:UnregisterEvent(event) end
end
function viewer:OnEvent(event,a,b)
    if event=="PLAYER_IN_COMBAT_CHANGED" or event=="PLAYER_LEVEL_CHANGED" then self:UpdateShownState()
    elseif event=="COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" then dispatch(self,"OnCooldownViewerSpellOverrideUpdatedEvent",a,b)
    elseif event=="SPELL_UPDATE_ICON" then dispatch(self,"OnSpellUpdateIconEvent")
    elseif event=="UNIT_AURA" then self:OnUnitAura(a,b)
    elseif event=="PLAYER_TARGET_CHANGED" then self:OnPlayerTargetChanged()
    elseif event=="PLAYER_TOTEM_UPDATE" then
        local id=select(7,GetTotemInfo(a))
        dispatch(self,"OnPlayerTotemUpdateEvent",a,id)
    elseif event=="BAG_UPDATE_COOLDOWN" then dispatch(self,"OnBagUpdateCooldownEvent") end
end
function spells:OnEvent(event,...)
    CooldownViewerMixin.OnEvent(self,event,...)
    local entry=spellEvents[event]
    if entry then dispatch(self,entry[1],unpack({...},1,entry[2])) end
end
local function notify(self,ids,method)
    for _,aura in ipairs(ids or {}) do
        local id=type(aura)=="table" and aura.auraInstanceID or aura
        for _,f in ipairs(self.auraInstanceIDToItemFramesMap[id] or {}) do f[method](f) end
    end
end
function viewer:CheckAuraRemovedAlertTriggers(info)
    notify(self,info and info.removedAuraInstanceIDs,"TriggerAuraRemovedAlert")
end
function viewer:CheckAuraAddedAlertTriggers(info)
    notify(self,info and info.addedAuras,"TriggerAuraAppliedAlert")
end
function viewer:OnUnitAura(_,info)
    CooldownViewer_MarkAuraCacheDirty()
    if not info or info.isFullUpdate then self:RefreshLayout() return end
    self:CheckAuraRemovedAlertTriggers(info)
    notify(self,info.removedAuraInstanceIDs,"OnUnitAuraRemovedEvent")
    notify(self,info.updatedAuraInstanceIDs,"OnUnitAuraUpdatedEvent")
    if info.addedAuras then dispatch(self,"OnUnitAuraAddedEvent",info) end
    self:CheckAuraAddedAlertTriggers(info)
end
function viewer:OnPlayerTargetChanged()
    local id=UnitGUID("target")
    if not self.hasDoneInitialTargetUpdate or self.currentTarget~=id then
        self.hasDoneInitialTargetUpdate,self.currentTarget=true,id
        self:RefreshActiveFramesForTargetChange()
    end
end
function viewer:RefreshActiveFramesForTargetChange()
    for f in pairs(self.itemFramesNeedingTargetUpdateMap) do
        f:OnNewTarget()
        f:RefreshData()
    end
end
function viewer:ShouldBeShown()
    if self:IsEditing() then return true end
    if not CVarCallbackRegistry:GetCVarValueBool("cooldownViewerEnabled")
        or not C_CooldownViewer.IsCooldownViewerAvailable() then return false end
    if CooldownViewerSettings:IsVisible() then return true end
    local settings=Enum.CooldownViewerVisibleSetting
    if self.visibleSetting==settings.InCombat then return UnitAffectingCombat("player") end
    if self.visibleSetting==settings.Hidden then return false end
    if self.visibleSetting then assertsafe(self.visibleSetting==settings.Always,"Unknown value for visible setting: "..self.visibleSetting) end
    return true
end
function viewer:OnVariablesLoaded() self:UpdateShownState() end
viewer.OnCooldownViewerEnabledCVarChanged=viewer.OnVariablesLoaded
function viewer:OnEditModeRefreshCooldownViewer(show)
    self:SetIsEditing(show)
    if show then self:HighlightSystem() else self:ClearHighlight() end
end
function viewer:SetIsEditing(value)
    if self.isEditing==value then return end
    self.isEditing=value
    self:RefreshLayout()
    self:UpdateShownState()
end
function viewer:IsEditing() return self.isEditing end
function viewer:SetHideWhenInactive(value)
    if self.hideWhenInactive==value then return end
    self.hideWhenInactive=value
    dispatch(self,"SetHideWhenInactive",value)
end
function viewer:GetHideWhenInactive() return self.hideWhenInactive end
function viewer:UpdateShownState()
    local show=self:ShouldBeShown()
    if show==self:IsShown() then return end
    self:SetShown(show)
    if show then self:RefreshData() end
end
function viewer:OnViewerSettingsShownStateChange()
    self:UpdateShownState()
    dispatch(self,"UpdateShownState")
end
function viewer:IsHorizontal() return self.orientationSetting==Enum.CooldownViewerOrientation.Horizontal end
function viewer:GetItemCount(ids)
    ids=ids or self:GetCooldownIDs()
    return math.max(2,ids and #ids or 0)
end
function viewer:GetStride() return self.iconLimit end
function viewer:OnAcquireItemFrame(f)
    f:SetViewerFrame(self)
    f:SetScale(self.iconScale)
    f:SetTimerShown(self.timerShown)
    f:SetTooltipsShown(self.tooltipsShown)
    f:SetHideWhenInactive(self.hideWhenInactive)
    f:SetIsEditing(self.isEditing)
end
function viewer:GetAdditionalPaddingOffset() return -4 end
function viewer:OnCooldownDataChanged()
    local ids=self:GetCooldownIDs()
    if self.itemFramePool:GetNumActive()==self:GetItemCount(ids) then self:RefreshData(ids,true)
    else self:RefreshLayout(ids) end
end
function viewer:RefreshLayout(ids)
    self.itemFramePool:ReleaseAll()
    ids=ids or self:GetCooldownIDs()
    for i=1,self:GetItemCount(ids) do
        local f=self.itemFramePool:Acquire()
        f.layoutIndex=i
        self:OnAcquireItemFrame(f)
    end
    local c=self:GetItemContainerFrame()
    c.alwaysUpdateLayout,c.isHorizontal=true,self:IsHorizontal()
    local right=self.iconDirection==Enum.CooldownViewerIconDirection.Right
    c.layoutFramesGoingRight,c.layoutFramesGoingUp=not self.isHorizontal or right,not self.isHorizontal and right
    local padding=self.iconPadding+self:GetAdditionalPaddingOffset()
    c.childXPadding,c.childYPadding,c.stride=padding,padding,self:GetStride(ids)
    if self:IsShown() then self:RefreshData(ids) end
    self:GetItemContainerFrame():Layout()
end
function viewer:GetCategory() return self.cooldownViewerCategory end
function viewer:GetCooldownIDs()
    assertsafe(self:GetCategory(),"Cooldown Viewer Category not set")
    return CooldownViewerSettings:GetDataProvider():GetOrderedCooldownIDsForCategory(self:GetCategory())
end
function viewer:RefreshData(ids,force)
    ids=ids or self:GetCooldownIDs()
    for f in self.itemFramePool:EnumerateActive() do
        local id=ids and ids[f.layoutIndex]
        if id then f:SetCooldownID(id,force)
        else
            f:ClearCooldownID()
            if self:IsEditing() then f:SetEditModeData(f.layoutIndex*5+self:GetCategory())
            else f:ClearEditModeData() end
        end
    end
end
function viewer:SetTimerShown(value)
    self.timerShown=value
    dispatch(self,"SetTimerShown",value)
end
function viewer:SetTooltipsShown(value)
    self.tooltipsShown=value
    dispatch(self,"SetTooltipsShown",value)
end
viewer.SetBarContent,viewer.SetBarWidthScale=hook,hook
function viewer:GetPandemicStateFrameTemplate() return "CooldownPandemicFXTemplate" end
function viewer:SetupPandemicStateFrameForItem(item)
    local f=self.pandemicIconPool:Acquire()
    f:SetParent(item)
    self:AnchorPandemicStateFrame(f,item)
    return f
end
function viewer:AnchorPandemicStateFrame(f,item)
    f:SetPoint("TOPLEFT",item,"TOPLEFT",-6,6)
    f:SetPoint("BOTTOMRIGHT",item,"BOTTOMRIGHT",6,-6)
end
function viewer:HidePandemicStateFrame(f) self.pandemicIconPool:Release(f) end
function bar:OnAcquireItemFrame(f)
    CooldownViewerBuffMixin.OnAcquireItemFrame(self,f)
    f:SetBarContent(self.barContent)
    f:SetBarWidth(self:GetBarWidth())
end
function bar:SetBarContent(value)
    self.barContent=value
    dispatch(self,"SetBarContent",value)
end
function bar:SetBarWidthScale(value)
    assertsafe(value and value>0 and value<=3,"barWidthScale should be a percentage")
    self.barWidthScale=value
end
function bar:GetBarWidth() return self.baseBarWidth*self.barWidthScale end
function bar:GetPandemicStateFrameTemplate() return "CooldownPandemicBarFXTemplate" end
function bar:AnchorPandemicStateFrame(f,item)
    f:SetPoint("TOPLEFT",item.Bar,"TOPLEFT",-9,10)
    f:SetPoint("BOTTOMRIGHT",item.Bar,"BOTTOMRIGHT",9,-10)
    f:SetFrameLevel(item.Bar:GetFrameLevel()+1)
end
function bar:GetAdditionalPaddingOffset() return -2 end
bind("CooldownViewerMixin",viewer)
bind("CooldownViewerCooldownMixin",spells)
bind("CooldownViewerBuffMixin",{
    OnEvent=function(self,...) CooldownViewerMixin.OnEvent(self,...) end,
    OnShow=function(self) CooldownViewerMixin.OnShow(self) end,
    OnHide=function(self) CooldownViewerMixin.OnHide(self) end,
})
for _,kind in ipairs({"Essential","Utility","BuffIcon","BuffBar"}) do
    local buff=kind=="BuffBar" or kind=="BuffIcon"
    local parent=buff and CooldownViewerBuffMixin or CooldownViewerCooldownMixin
    local methods=kind=="BuffBar" and bar or {}
    function methods:OnLoad()
        EditModeCooldownViewerSystemMixin.OnSystemLoad(self)
        parent.OnLoad(self)
        if kind=="BuffBar" then self.barContent,self.baseBarWidth,self.barWidthScale=Enum.CooldownViewerBarContent.IconAndName,220,1 end
    end
    function methods:OnShow()
        LayoutMixin.OnShow(self)
        if kind~="BuffBar" then ManagedFrameMixin.OnShow(self) end
        parent.OnShow(self)
    end
    function methods:OnHide()
        if kind~="BuffBar" then ManagedFrameMixin.OnHide(self) end
        parent.OnHide(self)
    end
    function methods:OnEvent(...) parent.OnEvent(self,...) end
    if buff then function methods:GetStride(ids) return self:GetItemCount(ids) end end
    bind(kind.."CooldownViewerMixin",methods)
end
