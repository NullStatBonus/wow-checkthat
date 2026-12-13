-- Level 9. Blizzard_SharedTalentUI/Blizzard_SharedTalentFrame.lua and XML.
local st,installed,era=...
local g=_G
local base=rawget(g,"TalentFrameBaseMixin")
if not base then return end
local function bind(name,methods,live)
    local owner=name and g[name] or g
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and st.generated[path]==owner[key]
            or live and live[key] and st.installedFrom[path]=="blizzard-ui" then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_talentframe.lua"
            installed[#installed+1]=path
        end
    end
end
local api,parent,m={},{},{}
function api.GetOrCreateTableEntryByCallback(t,key,create)
    if t[key]~=nil then return t[key],false end
    local v=create(key)
    t[key]=v
    return v,true
end
if era then
    function api.GetScaledCursorPositionForFrame(frame)
        local scale=frame:GetEffectiveScale()
        local x,y=g.GetCursorPosition()
        return x/scale,y/scale
    end
    function api.GetScaledCursorPosition() return g.GetScaledCursorPositionForFrame(g.UIParent) end
end
bind(nil,api)
local function cursor()
    if era then return g.GetScaledCursorPosition() end
    return g.InputUtil.GetCursorPosition(g.UIParent)
end
function parent:OnMouseDown() self:StartPanning() end
function parent:OnMouseWheel(delta) self:GetParent():AdjustZoomLevel(delta<0 and -.05 or .05) end
function parent:IsPanningMouseButtonDown() return g.IsMouseButtonDown("LeftButton") end
function parent:SetEdgePanningEnabled(value) self.edgePanningEnabled=value end
function parent:IsEdgePanningEnabled() return not not self.edgePanningEnabled end
function parent:MarkPanningPosition() self.panningPosX,self.panningPosY=cursor() end
function parent:StartPanning() self:MarkPanningPosition();self.isPanning=true end
function parent:StopPanning() self.isPanning=false end
function parent:IsPanning() return self.isPanning end
local function velocity(a,b)
    if a<40 and a> -10 then return -350 end
    if b<40 and b> -10 then return 350 end
    return 0
end
function parent:OnUpdate(dt)
    local prior,frame=self.edgeTime,self:GetParent()
    self.edgeTime=nil
    if self:IsPanning() then
        if not self:IsPanningMouseButtonDown() then return self:StopPanning() end
        local x,y=cursor()
        local scale=frame:GetZoomLevel()
        frame:AdjustPanOffset((self.panningPosX-x)/scale,(y-self.panningPosY)/scale)
        self:MarkPanningPosition()
    elseif self:IsEdgePanningEnabled() and g.DoesAncestryIncludeAny(frame,g.GetMouseFoci()) then
        local x,y=cursor()
        local scale=self:GetScale()
        local dx=velocity(x-self:GetLeft()*scale,self:GetRight()*scale-x)
        local dy=velocity(self:GetTop()*scale-y,y-self:GetBottom()*scale)
        if dx~=0 or dy~=0 then
            self.edgeTime=(prior or 0)+dt
            if self.edgeTime>.35 then frame:AdjustPanOffset(dx*dt,dy*dt) end
        end
    end
end
bind("TalentFrameBaseButtonsParentMixin",parent,{MarkPanningPosition=not era,OnUpdate=not era})

local kinds={"Definition","Entry","Node","Cond","SubTree"}
local function cacheKeys(kind)
    return kind:sub(1,1):lower()..kind:sub(2).."InfoCache","dirty"..kind.."IDSet"
end
function m:ClearInfoCaches()
    for _,kind in ipairs(kinds) do
        local cache,dirty=cacheKeys(kind)
        self[cache],self[dirty]={},{}
    end
end
function m:RegisterOnUpdate() self:SetScript("OnUpdate",self.OnUpdate) end
for _,kind in ipairs(kinds) do
    local cache,dirty=cacheKeys(kind)
    local isDirty="Is"..kind.."InfoCacheDirty"
    local notify="On"..kind.."InfoUpdated"
    local key=kind=="Entry" and "ForceEntryInfoCacheUpdate" or "Force"..kind.."InfoUpdate"
    m["Mark"..kind.."InfoCacheDirty"]=function(self,id)
        self[dirty][id]=true
        self:RegisterOnUpdate()
    end
    m[isDirty]=function(self,id) return self[dirty][id] and self[cache][id]~=nil end
    m[key]=function(self,id)
        if not self[isDirty](self,id) then return end
        self[dirty][id],self[cache][id]=nil,nil
        if kind~="Entry" and kind~="Cond" then self[notify](self,id) end
    end
    m["GetAndCache"..kind.."Info"]=function(self,id,ignoreColor,treeName)
        return g.GetOrCreateTableEntryByCallback(self[cache],id,function()
            self[dirty][id]=nil
            if kind=="Definition" then return g.C_Traits.GetDefinitionInfo(id) end
            local config=self:GetConfigID()
            if kind=="Cond" then
                if era then return g.C_Traits.GetConditionInfo(config,id,ignoreColor) end
                return g.C_Traits.GetConditionInfo(config,id,ignoreColor,treeName)
            end
            return g.C_Traits["Get"..kind.."Info"](config,id)
        end)
    end
end
function m:EnumerateSubTreeInfoCache() return pairs(self.subTreeInfoCache) end
function m:OnButtonNodeIDSet(button,old,id)
    if old~=nil and self.nodeIDToButton[old]==button then self.nodeIDToButton[old]=nil end
    if id~=nil then self.nodeIDToButton[id]=button end
end
function m:RegisterNodeForUpdateInfoEvent(id)
    if id then self.eventRegisteredNodes[id]=base.Event.TalentButtonNodeUpdated end
end
function m:DeregisterNodeForUpdateInfoEvent(id)
    if id then self.eventRegisteredNodes[id]=nil end
end
function m:OnButtonUpdateNodeInfo(id)
    local event=id and self.eventRegisteredNodes and self.eventRegisteredNodes[id]
    if event then self:TriggerEvent(event,id) end
end
function m:GetTalentButtonByNodeID(id) return self.nodeIDToButton[id] end
function m:GetRootTalentButton()
    local id=self.talentTreeInfo and self.talentTreeInfo.rootNodeID
    return id and self:GetTalentButtonByNodeID(id) or nil
end
function m:InvokeTalentButtonMethodByNodeID(method,id,...)
    local button=self:GetTalentButtonByNodeID(id)
    if button then return true,button[method](button,...) end
    return false
end
function m:OnNodeInfoUpdated(id)
    local b=self.nodeIDToButton[id]
    if b then b:UpdateNodeInfo() end
end
function m:EnumerateAllTalentButtons() return self.talentButtonCollection:EnumerateActive() end
function m:OnSubTreeInfoUpdated(id)
    for b in self:EnumerateAllTalentButtons() do if b:GetEntrySubTreeID()==id then b:UpdateEntryContentInfo() end end
end
function m:OnDefinitionInfoUpdated(id)
    for b in self:EnumerateAllTalentButtons() do if b:GetDefinitionID()==id then b:UpdateEntryContentInfo() end end
end
function m:MarkTreeInfoDirty() self.treeInfoDirty=true;self:RegisterOnUpdate() end
function m:MarkTreeDirty()
    if not self.treeIsDirty then self.treeIsDirty=true;self:RegisterOnUpdate() end
end
function m:MarkTreeClean() self.treeIsDirty=nil end
function m:IsTreeDirty() return self.treeIsDirty end
function m:OnUpdate()
    self:SetScript("OnUpdate",nil)
    if self:IsTreeDirty() then return self:LoadTalentTree() end
    -- Select the highest-level invalidation before clearing caches. Callbacks may dirty the next frame.
    local buttons,displays={},{}
    for b in self:EnumerateAllTalentButtons() do
        if self.dirtyNodeIDSet[b:GetNodeID()] then buttons[b]=b.UpdateNodeInfo
        elseif self.dirtyEntryIDSet[b:GetEntryID()] then buttons[b]=b.UpdateEntryInfo
        elseif self.definitionInfoCache[b:GetDefinitionID()] or self.dirtySubTreeIDSet[b:GetEntrySubTreeID()]
            or self.dirtySubTreeIDSet[b:GetNodeSubTreeID()] then buttons[b]=b.UpdateEntryContentInfo end
    end
    for d in self.talentDisplayFramePool:EnumerateActive() do
        if self.dirtyEntryIDSet[d:GetEntryID()] then displays[d]=d.FullUpdate end
    end
    for _,kind in ipairs(kinds) do
        local cache,dirty=cacheKeys(kind)
        for id in pairs(self[dirty]) do self[cache][id]=nil end
        self[dirty]={}
    end
    if self.treeInfoDirty then self.treeInfoDirty=false;self:UpdateTreeInfo() end
    for b,fn in pairs(buttons) do fn(b) end
    for d,fn in pairs(displays) do fn(d) end
    for b,dirty in pairs(self.buttonsWithDirtyEdges) do if dirty then self:UpdateEdgesForButton(b) end end
    g.EventRegistry:TriggerEvent("TalentFrameBase.ButtonsUpdated",self:GetTalentTreeID())
end
local events={"TRAIT_NODE_CHANGED","TRAIT_NODE_CHANGED_PARTIAL","TRAIT_NODE_ENTRY_UPDATED",
    "TRAIT_TREE_CURRENCY_INFO_UPDATED","TRAIT_SUB_TREE_CHANGED"}
function m:OnLoad()
    g.CallbackRegistryMixin.OnLoad(self)
    self:SetBasePanOffset(self.basePanOffsetX or 0,self.basePanOffsetY or 0)
    if not self.enableZoomAndPan then self:DisableZoomAndPan() end
    self.DisabledOverlay.GrayOverlay:SetAlpha(self.disabledOverlayAlpha)
    self:UpdatePadding()
    for _,key in ipairs({"talentButtonCollection","talentDisplayFramePool","talentCardPool","talentAnimationFramePoolCollection","edgePool"}) do
        self[key]=g.CreateFramePoolCollection()
    end
    self.gatePool=g.CreateFramePool("FRAME",self.ButtonsParent,"TalentFrameGateTemplate")
    self.nodeIDToButton,self.buttonsWithDirtyEdges,self.eventRegisteredNodes={},{},{}
    self.treeInfoDirty,self.areBaseCommitVisualsActive=false,false
    self:ClearInfoCaches()
    self.panOffsetX,self.panOffsetY=0,0
    self.SelectionChoiceFrame:SetTalentFrame(self)
    self:RegisterEvent("TRAIT_CONFIG_UPDATED")
    self:RegisterEvent("CONFIG_COMMIT_FAILED")
    self:RegisterEvent("TRAIT_TREE_CHANGED")
    g.CVarCallbackRegistry:RegisterCallback("colorblindMode",self.UpdateColorBlindModeUI,self)
end
function m:OnShow()
    g.FrameUtil.RegisterFrameForEvents(self,events)
    if self.refreshOnShow or self:IsTreeDirty() then self:LoadTalentTree()
    elseif self:GetTalentTreeID() then self:UpdateTreeCurrencyInfo() end
    if self:IsCommitInProgress() then self:SetCommitVisualsActive(true,base.VisualsUpdateReasons.CommitOngoing,true)
    else self:SetCommitVisualsActive(false,base.VisualsUpdateReasons.CommitStoppedIncomplete) end
end
function m:OnHide()
    g.FrameUtil.UnregisterFrameForEvents(self,events)
    self:SetCommitVisualsActive(false,base.VisualsUpdateReasons.FrameHidden)
    self:SetCommitCompleteVisualsActive(false)
    self:ClearInfoCaches()
end
function m:OnEvent(event,id,changes)
    if event=="TRAIT_NODE_CHANGED" then self:MarkNodeInfoCacheDirty(id)
    elseif event=="TRAIT_NODE_CHANGED_PARTIAL" and not self:IsNodeInfoCacheDirty(id) then
        local cached=self.nodeInfoCache[id]
        if cached then for k,v in pairs(changes) do cached[k]=v end end
        local b=self:GetTalentButtonByNodeID(id)
        if b then b:UpdateNodeInfo() end
    elseif event=="TRAIT_NODE_ENTRY_UPDATED" then self:MarkEntryInfoCacheDirty(id)
    elseif event=="TRAIT_TREE_CHANGED" and id==self:GetTalentTreeID() then self:MarkTreeDirty()
    elseif event=="TRAIT_TREE_CURRENCY_INFO_UPDATED" and id==self:GetTalentTreeID() and not self:IsCommitInProgress() then
        self:UpdateTreeCurrencyInfo()
    elseif event=="TRAIT_CONFIG_UPDATED" then self:OnTraitConfigUpdated(id)
    elseif event=="CONFIG_COMMIT_FAILED" and self:IsCommitInProgress() then
        self:SetCommitStarted(nil,base.CommitUpdateReasons.CommitFailed)
        self:UpdateTreeCurrencyInfo()
    elseif event=="TRAIT_SUB_TREE_CHANGED" then self:MarkSubTreeInfoCacheDirty(id) end
end
function m:OnTraitConfigUpdated(id)
    if id==self.commitedConfigID and self:IsCommitInProgress() then
        self:SetCommitStarted(nil,base.CommitUpdateReasons.CommitSucceeded)
        self:UpdateTreeCurrencyInfo()
    end
    g.EventRegistry:TriggerEvent("TalentFrameBase.ConfigUpdated")
end
function m:UpdatePadding()
    local z=self:GetZoomLevel()
    self.ButtonsParent:SetPoint("TOPLEFT",self.leftPadding/z,-self.topPadding/z)
    self.ButtonsParent:SetPoint("BOTTOMRIGHT",-self.rightPadding/z,self.bottomPadding/z)
end
function m:IsPanning() return self.ButtonsParent:IsPanning() end
function m:SetEdgePanningEnabled(v) self.ButtonsParent:SetEdgePanningEnabled(v) end
function m:IsEdgePanningEnabled() return self.ButtonsParent:IsEdgePanningEnabled() end
function m:DisableZoomAndPan()
    self.ButtonsParent:SetScript("OnUpdate",nil)
    self.ButtonsParent:SetScript("OnMouseWheel",nil)
    self.ButtonsParent:EnableMouse(false)
end
function m:GetZoomLevel() return self.ButtonsParent:GetScale() end
function m:AdjustZoomLevel(d) self:SetZoomLevel(self:GetZoomLevel()+d) end
function m:SetZoomLevel(value)
    local t=self:GetTreeInfoOrLayoutDefaults()
    self:SetZoomLevelInternal(g.Clamp(value,t.minZoom,t.maxZoom))
end
function m:SetZoomLevelInternal(z)
    local w,h=self:GetPanViewSize()
    if w==0 or h==0 then return end
    local a,b=self:GetPanExtents()
    self.ButtonsParent:SetScale(z)
    local c,d=self:GetPanExtents()
    local left,top=self:GetPanViewCornerPosition()
    local x,y=cursor()
    self:AdjustPanOffset((c-a)*((x-left)/w),(d-b)*((top-y)/h))
    self:UpdatePadding()
end
function m:AdjustPanOffset(x,y) self:SetPanOffset(self.panOffsetX+x,self.panOffsetY+y) end
function m:SetPanOffset(x,y)
    local w,h=self:GetPanExtents()
    x,y=g.Clamp(x,0,w),g.Clamp(y,0,h)
    if x==self.panOffsetX and y==self.panOffsetY then return end
    self.panOffsetX,self.panOffsetY=x,y
    self:UpdateAllTalentButtonPositions()
    self:UpdateAllGatePositions()
end
function m:SetBasePanOffset(x,y) self.basePanOffsetX,self.basePanOffsetY=x,y end
function m:GetPanOffset() return self.basePanOffsetX+self.panOffsetX,self.basePanOffsetY+self.panOffsetY end
function m:GetPanViewSize()
    local w,h=self.ButtonsParent:GetSize()
    local z=self.ButtonsParent:GetScale()
    return w*z,h*z
end
function m:GetPanViewCornerPosition()
    local p=self.ButtonsParent
    local x,y,z=p:GetLeft(),p:GetTop(),p:GetScale()
    if not x or not y or not z then return 1,1 end
    return x*z,y*z
end
function m:GetPanExtents()
    local t=self:GetTreeInfoOrLayoutDefaults()
    local w,h=self:GetPanViewSize()
    local z=self:GetZoomLevel()
    return math.max(0,w/t.minZoom-w/z),math.max(0,h/t.minZoom-h/z)
end
function m:UpdateTalentButtonPosition(b)
    local info=b:GetNodeInfo()
    g.TalentButtonUtil.ApplyPosition(b,self,info.posX,info.posY)
end
function m:UpdateAllTalentButtonPositions()
    for b in self:EnumerateAllTalentButtons() do self:UpdateTalentButtonPosition(b) end
end
function m:UpdateAllGatePositions()
    for gate in self.gatePool:EnumerateActive() do self:AnchorGate(gate,gate:GetAnchorButton()) end
end

function m:SetConfigIDBySystemID(id) self:SetConfigID(g.C_Traits.GetConfigIDBySystemID(id)) end
function m:GetConfigID() return self.configurationInfo and self.configurationInfo.ID or nil end
function m:SetConfigID(id,force)
    if not force and id==self:GetConfigID() then return end
    local info=id and g.C_Traits.GetConfigInfo(id)
    if not info then return end
    self.configurationInfo=info
    self:SetTalentTreeID(info.treeIDs[1],true)
end
function m:SetTalentTreeID(id,force)
    if not force and id==self:GetTalentTreeID() then return false end
    self.talentTreeID=id
    self:LoadTalentTree()
    return true
end
function m:GetTalentTreeID() return self.talentTreeID end
function m:GetTreeInfo() return self.talentTreeInfo end
function m:GetTreeInfoOrLayoutDefaults()
    local t=self.talentTreeInfo or {}
    if not t.minZoom or t.minZoom<=0 then t.minZoom=1 end
    if not t.maxZoom or t.maxZoom<=0 then t.maxZoom=1 end
    t.buttonSize=t.buttonSize or 40
    return t
end
function m:GetButtonSize() return self.buttonSize end
function m:ShouldHideSingleRankNumbers() return self:GetTreeInfo().hideSingleRankNumbers end
function m:UpdateTreeInfo(skip)
    self.talentTreeInfo=g.C_Traits.GetTreeInfo(self:GetConfigID(),self:GetTalentTreeID())
    self:UpdateTreeCurrencyInfo(skip)
    if not skip then self:RefreshGates() end
end
function m:UpdateTreeCurrencyInfo(skip)
    self.treeCurrencyInfoMap={}
    local cfg,tree=self:GetConfigID(),self:GetTalentTreeID()
    if cfg and tree then
        self.treeCurrencyInfo=g.C_Traits.GetTreeCurrencyInfo(cfg,tree,self.excludeStagedChangesForCurrencies)
        for _,v in ipairs(self.treeCurrencyInfo) do self.treeCurrencyInfoMap[v.traitCurrencyID]=v end
        if not skip then self:UpdateAllButtons() end
    end
    self:TriggerEvent("TreeCurrencyInfoUpdated",self.treeCurrencyInfo)
end
function m:UpdateAllButtons()
    for b in self:EnumerateAllTalentButtons() do b:FullUpdate() end
    if self.SelectionChoiceFrame:IsShown() then self.SelectionChoiceFrame:UpdateVisualState() end
end
function m:GetTreeCurrencyInfo(id) return self.treeCurrencyInfoMap and self.treeCurrencyInfoMap[id] or nil end
function m:SetTreeCurrencyDisplayTextCallback(fn) self.getDisplayTextFromTreeCurrency=fn end
function m:GetTreeCurrencyDisplayText(id,w,h)
    local v=self:GetTreeCurrencyInfo(id)
    if v and self.getDisplayTextFromTreeCurrency then return self.getDisplayTextFromTreeCurrency(v,w,h) end
    return nil
end
function m:GetTreeCurrencyTextByIndex(i,w,h)
    if self.getDisplayTextFromTreeCurrency and self.treeCurrencyInfo[i] then
        local v=self.treeCurrencyInfo[i]
        return v.quantity.." "..self.getDisplayTextFromTreeCurrency(v,w,h)
    end
    return nil
end
function m:CanAfford(costs)
    for _,cost in ipairs(costs) do
        local currency=self.treeCurrencyInfoMap[cost.ID]
        if not currency or currency.quantity<cost.amount then return false end
    end
    return true
end
function m:GetNodeCost(id) return g.C_Traits.GetNodeCost(self:GetConfigID(),id) end
function m:GetCostStrings(costs)
    local result={}
    for _,cost in ipairs(costs) do
        local currency=self.treeCurrencyInfoMap[cost.ID]
        local label=currency and self.getDisplayTextFromTreeCurrency and self.getDisplayTextFromTreeCurrency(currency)
        if label then
            local text=g.TALENT_BUTTON_TOOLTIP_COST_ENTRY_FORMAT:format(cost.amount,label)
            if currency.quantity<cost.amount then text=g.RED_FONT_COLOR:WrapTextInColorCode(text) end
            result[#result+1]=text
        end
    end
    return result
end
function m:AddCostToTooltip(tip,costs)
    if not self.getDisplayTextFromTreeCurrency then return end
    local lines=self:GetCostStrings(costs)
    if #lines>0 then
        g.GameTooltip_AddBlankLineToTooltip(tip)
        g.GameTooltip_AddHighlightLine(tip,g.TALENT_BUTTON_TOOLTIP_COST_FORMAT:format(table.concat(lines,g.TALENT_BUTTON_TOOLTIP_COST_ENTRY_SEPARATOR)))
    end
end
function m:RefreshGates()
    self.gatePool:ReleaseAll()
    for _,gate in ipairs(self.talentTreeInfo and self.talentTreeInfo.gates or {}) do
        local b=self:GetTalentButtonByNodeID(gate.topLeftNodeID)
        local info=self:GetAndCacheCondInfo(gate.conditionID)
        if b and self:ShouldDisplayGate(b,info) then
            local frame=self.gatePool:Acquire()
            frame:Init(self,b,info)
            self:AnchorGate(frame,b)
            frame:Show()
            self:OnGateDisplayed(frame,b,info)
        end
    end
end
function m:ShouldDisplayGate(b,info) return b:IsVisible() and not info.isMet end
function m:AnchorGate(gate,b) gate:SetPoint("RIGHT",b,"LEFT",-12,0) end
function m:LoadTalentTree()
    if not self:GetConfigID() or not self:GetTalentTreeID() then return end
    if not self:IsVisible() then return self:MarkTreeDirty() end
    self:UpdateTreeInfo(true)
    self:LoadTalentTreeInternal()
end
function m:SetNodesFilter(fn) self.nodesFilterCallback=fn end
function m:GetTreeNodes()
    local ids=g.C_Traits.GetTreeNodes(self:GetTalentTreeID())
    if self.nodesFilterCallback then return self.nodesFilterCallback(ids) end
    return ids
end
function m:LoadTalentTreeInternal()
    self:ReleaseAllTalentButtons()
    self:ClearInfoCaches()
    self:SetZoomLevel(1)
    self:SetPanOffset(0,0)
    for _,id in ipairs(self:GetTreeNodes()) do self:InstantiateTalentButton(id) end
    self:RefreshGates()
    self:MarkTreeClean()
    g.EventRegistry:TriggerEvent("TalentFrameBase.ButtonsUpdated",self:GetTalentTreeID())
end
function m:ReleaseAllTalentButtons()
    for b in self:EnumerateAllTalentButtons() do self:TriggerEvent(base.Event.TalentButtonReleased,b) end
    self.edgePool:ReleaseAll()
    self.talentButtonCollection:ReleaseAll()
    self.talentAnimationFramePoolCollection:ReleaseAll()
    self.buttonsWithDirtyEdges={}
end
function m:ShouldInstantiateInvisibleButtons() return false end
function m:ShouldInstantiateNode() return true end
function m:InstantiateTalentButton(id,info)
    info=info or self:GetAndCacheNodeInfo(id)
    if (not info.isVisible and not self:ShouldInstantiateInvisibleButtons()) or not self:ShouldInstantiateNode(id,info) then return nil end
    local entry=info.activeEntry and self:GetAndCacheEntryInfo(info.activeEntry.entryID)
    local b=self:AcquireTalentButton(info,entry and entry.type,nil,nil,function(button) button:SetNodeID(id) end)
    if b then
        self:UpdateTalentButtonPosition(b)
        self:UpdateButtonFrameLevel(b)
        b:Show()
    end
    return b
end
function m:UpdateColorBlindModeUI(active)
    for b in self:EnumerateAllTalentButtons() do if b.UpdateColorBlindVisuals then b:UpdateColorBlindVisuals(active) end end
end

local reasons,visual=base.CommitUpdateReasons,base.VisualsUpdateReasons
function m:SetDisabledOverlayShown(shown) self.DisabledOverlay:SetShown(shown) end
function m:IsCommitCastBarActive() return self.enableCommitCastBar and g.OverlayPlayerCastingBarFrame:IsShown() end
function m:SetCommitCastBarActive(active)
    if active then g.OverlayPlayerCastingBarFrame:StartReplacingPlayerBarAt(self.DisabledOverlay,{overrideBarType=g.CastingBarType.ApplyingTalents})
    else g.OverlayPlayerCastingBarFrame:EndReplacingPlayerBar() end
end
function m:SetCommitSpinnerShown(shown)
    if shown and not self:IsCommitCastBarActive() and self:IsVisible() then self.CommitSpinner:Show()
    else
        if self.spinnerTimer then self.spinnerTimer:Cancel() end
        self.CommitSpinner:Hide()
    end
end
function m:OnCommitCastBarShow() self:SetCommitSpinnerShown(false) end
function m:SetCommitVisualsActive(active,reason,skipDelay)
    if active and not self:IsVisible() or self.areBaseCommitVisualsActive==active then return end
    self.areBaseCommitVisualsActive=active
    self:SetDisabledOverlayShown(active)
    if self.enableCommitCastBar then self:SetCommitCastBarActive(active) end
    if self.enableCommitSpinner then
        if not active or self:IsCommitCastBarActive() then self:SetCommitSpinnerShown(false)
        elseif self.enableCommitCastBar and not skipDelay then
            self.spinnerTimer=g.C_Timer.NewTimer(.5,function() self:SetCommitSpinnerShown(true) end)
        else self:SetCommitSpinnerShown(true) end
        if self.enableCommitCastBar then
            if active then g.EventRegistry:RegisterCallback("OverlayPlayerCastBar.OnShow",self.OnCommitCastBarShow,self)
            else g.EventRegistry:UnregisterCallback("OverlayPlayerCastBar.OnShow",self) end
        end
    end
end
function m:SetCommitCompleteVisualsActive(active)
    if active and not self:IsVisible() then return end
    local anim=self.AnimationHolder.BackgroundFlashAnim
    if self.enableCommitEndFlash and anim:IsPlaying()~=active then
        if active then anim:Restart() else self.BackgroundFlash:SetAlpha(0);anim:Stop() end
    end
end
function m:CanCommitInstantly() return false end
function m:IsCommitInProgress() return self.commitedConfigID~=nil end
function m:SetCommitStarted(id,reason,skip)
    local start,was=id~=nil,self:IsCommitInProgress()
    self.commitedConfigID=id
    if reason==reasons.CommitFailed then self:SetCommitVisualsActive(false,visual.CommitStoppedIncomplete)
    elseif start~=was then
        local ongoing=start and reason~=reasons.InstantCommit
        self:SetCommitVisualsActive(ongoing,ongoing and visual.CommitOngoing or visual.CommitStoppedComplete)
    end
    if not start and self.commitTimer then self.commitTimer:Cancel();self.commitTimer=nil end
    if self:IsShown() then
        if reason==reasons.CommitFailed then self:SetCommitCompleteVisualsActive(false)
        elseif not skip and (reason==reasons.InstantCommit or
            self.previousCommitUpdateReason~=reasons.InstantCommit and reason==reasons.CommitSucceeded) then
            self:SetCommitCompleteVisualsActive(true)
        end
    end
    self.previousCommitUpdateReason=reason
    self:TriggerEvent(base.Event.CommitStatusChanged)
end
function m:GetMaximumCommitTime() return self.maximumCommitTime end
function m:CommitConfig()
    if self:IsCommitInProgress() or not self:CheckAndReportCommitOperation() then return end
    self:PlayCommitConfigSound()
    self:SetCommitStarted(self:GetConfigID(),self:CanCommitInstantly() and reasons.InstantCommit or reasons.CommitStarted)
    if self.commitTimer then self.commitTimer:Cancel() end
    self.commitTimer=g.C_Timer.NewTimer(self:GetMaximumCommitTime(),function() self:SetCommitStarted(nil,reasons.CommitFailed) end)
    return self:CommitConfigInternal()
end
function m:CommitConfigInternal() return g.C_Traits.CommitConfig(self:GetConfigID()) end
function m:RollbackConfig(silent)
    if not self:CheckAndReportCommitOperation() then return end
    if not silent then self:PlayRollbackConfigSound() end
    return g.C_Traits.RollbackConfig(self:GetConfigID())
end
function m:HasAnyPurchasedRanks()
    for b in self:EnumerateAllTalentButtons() do
        local n=b:GetNodeInfo()
        if n and n.ranksPurchased>0 then return true end
    end
    return false
end
function m:TryPlaySound(id)
    if not self.suppressedSounds or not g.tContains(self.suppressedSounds,id) then g.PlaySound(id) end
end
function m:SetSuppressedSounds(list) self.suppressedSounds=list end
function m:ClearSuppressedSounds() self.suppressedSounds=nil end
function m:PlayCommitConfigSound() if self.commitSound then self:TryPlaySound(self.commitSound) end end
function m:PlayRollbackConfigSound() if self.rollbackSound then g.PlaySound(self.rollbackSound) end end
function m:PlaySelectSoundForButton() if self.defaultSelectSound then g.PlaySound(self.defaultSelectSound) end end
function m:PlayDeselectSoundForButton() if self.defaultDeselectSound then g.PlaySound(self.defaultDeselectSound) end end
function m:CheckAndReportCommitOperation()
    if self:IsCommitInProgress() then self:ReportConfigCommitError();return false end
    return not not self:GetConfigID()
end
function m:GetConfigCommitErrorString() return nil end
function m:ReportConfigCommitError()
    local msg=self:GetConfigCommitErrorString()
    if msg then g.UIErrorsFrame:AddExternalErrorMessage(msg) end
end
function m:SetSuppressingConfigOperationErrors(v)
    local was=self.suppressConfigOperationErrors
    self.suppressConfigOperationErrors=v
    return was
end
function m:AttemptConfigOperationWithErrorsSuppressed(fn,...)
    local previous=self:SetSuppressingConfigOperationErrors(true)
    local ok=self:AttemptConfigOperation(fn,...)
    self:SetSuppressingConfigOperationErrors(previous)
    return ok
end
function m:AttemptConfigOperation(fn,...)
    if not self:CheckAndReportCommitOperation() then return false end
    if fn(self:GetConfigID(),...) then return true end
    if not self.suppressConfigOperationErrors then g.UIErrorsFrame:AddExternalErrorMessage(g.GENERIC_TRAIT_FRAME_INTERNAL_ERROR) end
    return false
end
for _,op in ipairs({"PurchaseRank","CascadeRepurchaseRanks","RefundRank","RefundAllRanks","SetSelection"}) do
    m[op]=function(self,...) return self:AttemptConfigOperation(g.C_Traits[op],...) end
end
function m:HasMassPurchase() return self.TryPurchaseToNode and self.TryRefundToNode end
function m:ClearCascadeRepurchaseHistory()
    if not g.TalentButtonUtil.IsCascadeRepurchaseHistoryEnabled() then return false end
    g.C_Traits.ClearCascadeRepurchaseHistory(self:GetConfigID())
end
function m:IsLocked() return false,nil end
function m:GetInspectUnit() return nil end
function m:IsInspecting() return self:GetInspectUnit()~=nil end
function m:ShouldShowConfirmation() return false end
function m:GetButtonAnimationStates() return nil end
function m:GetSubTreeInfo() return nil,nil,nil end
function m:GetTraitTreeName() return "" end
function m:OnGateDisplayed() end
st.clientHooks["TalentFrameBaseMixin.OnGateDisplayed"]=true
for key,fn in pairs(g.CallbackRegistryMixin) do
    if type(fn)=="function" and not m[key] and st.generated["CallbackRegistryMixin."..key]~=fn then m[key]=fn end
end

function m:SetCardTemplateCallback(fn) self.getCardTemplate=fn end
function m:TalentButtonCollectionReset(pool,b,new)
    if new then return end
    if self.edgePool:GetNumActive()>0 then
        self:ReleaseEdgesByCondition(function(e) return e:GetStartButton()==b or e:GetEndButton()==b end)
    end
    local id=b:GetNodeID()
    if self.nodeIDToButton[id]==b then self.nodeIDToButton[id]=nil end
    local card=b:GetAttachedCard()
    if card then self:ReleaseTalentCard(card);b:SetAttachedCard(nil) end
    b:OnRelease()
    self.buttonsWithDirtyEdges[b]=nil
    g.Pool_HideAndClearAnchors(pool,b)
    if b:GetParent()~=self.ButtonsParent then b:SetParent(self.ButtonsParent) end
end
function m:AcquireTalentButton(info,kind,x,y,init)
    local template=self.getTemplateType(info,kind)
    if not template then return nil end
    local mixin=self.getSpecializedMixin(info,kind) or g.TalentButtonBaseMixin
    local function reset(...) self:TalentButtonCollectionReset(...) end
    -- Pools.lua proxy exposes only the pool. The resetter handles first creation.
    local pool=self.talentButtonCollection:GetOrCreatePool("BUTTON",self.ButtonsParent,template,reset,nil,mixin)
    local b,new=pool:Acquire(template)
    local size=self:GetButtonSize()
    b:SetAndApplySize(size,size)
    b:SetPoint("CENTER",self.ButtonsParent,"TOPLEFT",x or 0,y or 0)
    if new then b:Init(self) end
    if init then init(b) end
    self:MarkEdgesDirty(b)
    local card=self.getCardTemplate and self.getCardTemplate(info,kind)
    if card then b:SetAttachedCard(self:AcquireTalentCard(card)) end
    self:TriggerEvent(base.Event.TalentButtonAcquired,b)
    return b
end
function m:ReleaseTalentButton(b,replace)
    self:TriggerEvent(base.Event.TalentButtonReleased,b,replace)
    self.talentButtonCollection:Release(b)
end
function m:ReleaseAndReinstantiateTalentButton(b)
    local id,entry=b:GetNodeID(),b:GetEntryID()
    self:ReleaseTalentButton(b,true)
    self:ForceEntryInfoCacheUpdate(entry)
    self:ForceNodeInfoUpdate(id)
    return self:InstantiateTalentButton(id)
end
function m:ReleaseAndReinstantiateTalentButtonByID(id)
    local b=self:GetTalentButtonByNodeID(id)
    if b then return self:ReleaseAndReinstantiateTalentButton(b) end
    return self:InstantiateTalentButton(id)
end
local function releaseDisplay(pool,b)
    b:OnRelease()
    g.Pool_HideAndClearAnchors(pool,b)
end
function m:AcquireTalentDisplayFrame(kind,special,large)
    local template=self.getTemplateType(nil,kind,large)
    local function reset(pool,b,new)
        if new then b:Init(self) else releaseDisplay(pool,b) end
    end
    local pool=self.talentDisplayFramePool:GetOrCreatePool("BUTTON",self,template,reset,false,special)
    return pool:Acquire()
end
function m:ReleaseTalentDisplayFrame(b) self.talentDisplayFramePool:Release(b) end
function m:AcquireTalentCard(template)
    local function reset(pool,card,new) if not new then releaseDisplay(pool,card) end end
    local pool=self.talentCardPool:GetOrCreatePool("BUTTON",self,template,reset)
    return pool:Acquire()
end
function m:ReleaseTalentCard(card) self.talentCardPool:Release(card) end
function m:SetElementFrameLevel(frame,level)
    frame:SetFixedFrameLevel(false)
    frame:SetFrameLevel(level)
    frame:SetFixedFrameLevel(true)
end
function m:GetFrameLevelForButton() return 100 end
function m:UpdateButtonFrameLevel(b)
    local level=b:GetParent():GetFrameLevel()+self:GetFrameLevelForButton(b:GetNodeInfo(),b:GetVisualState())
    self:SetElementFrameLevel(b,level+(b.frameLevelOffset or 0))
end
function m:GetFrameLevelForEdge(start) return start:GetFrameLevel()-1 end
function m:UpdateEdgeFrameLevel(edge)
    self:SetElementFrameLevel(edge,self:GetFrameLevelForEdge(edge:GetStartButton(),edge:GetEndButton()))
end
function m:MarkEdgesDirty(b) self.buttonsWithDirtyEdges[b]=true;self:RegisterOnUpdate() end
function m:ShouldButtonShowEdges(b) return b:ShouldBeVisible() end
function m:AcquireEdge(a,b,info)
    local pool=self.edgePool:GetOrCreatePool("FRAME",self.ButtonsParent,self.getEdgeTemplateType(info.visualStyle))
    local edge=pool:Acquire()
    edge:Init(a,b,info)
    edge:SetParent(a:GetParent())
    self:UpdateEdgeFrameLevel(edge)
    edge:Show()
    return edge
end
function m:ReleaseEdge(edge) self.edgePool:Release(edge) end
function m:ReleaseEdgesByCondition(matches)
    local remove={}
    for edge in self.edgePool:EnumerateActive() do if matches(edge) then remove[#remove+1]=edge end end
    for _,edge in ipairs(remove) do self:ReleaseEdge(edge) end
end
function m:UpdateEdgesForButton(b)
    local info=b:GetNodeInfo()
    local pending={}
    self.buttonsWithDirtyEdges[b]=nil
    if self:ShouldButtonShowEdges(b) and info then
        for _,edge in ipairs(info.visibleEdges) do
            local target=self:GetTalentButtonByNodeID(edge.targetNode)
            if target and self:ShouldButtonShowEdges(target) then pending[edge.targetNode]=edge end
        end
    end
    self:ReleaseEdgesByCondition(function(edge)
        if edge:GetEndButton()==b then edge:UpdateState() end
        if edge:GetStartButton()~=b then return false end
        local old=edge:GetEdgeInfo()
        if not old or not pending[old.targetNode] then return true end
        edge.edgeInfo=pending[old.targetNode]
        edge:UpdateState()
        pending[old.targetNode]=nil
        return false
    end)
    for id,edge in pairs(pending) do
        local target=self:GetTalentButtonByNodeID(id)
        if target and self:ShouldButtonShowEdges(target) then self:AcquireEdge(b,target,edge) end
    end
end
function m:GetIncomingEdgeInfoForNode(id)
    local list={}
    for edge in self.edgePool:EnumerateActive() do
        if edge.edgeInfo.targetNode==id then list[#list+1]=edge.edgeInfo end
    end
    return list
end
function m:GetIndexFromNodePosition(x,y) return g.Round(x+y*(self:GetPanViewSize()*10)) end
function m:GetIndexFromTalentButtonPosition(b)
    local node=b:GetNodeInfo()
    if not node then return -1 end
    return self:GetIndexFromNodePosition(node.posX,node.posY)
end
function m:GetComparisonFunction()
    if not self.comparisonFunction then
        self.comparisonFunction=function(a,b)
            if a:IsShown()~=b:IsShown() then return a:IsShown() end
            local i,j=self:GetIndexFromTalentButtonPosition(a),self:GetIndexFromTalentButtonPosition(b)
            if i~=j then return i<j end
            return a:GetNodeID()<b:GetNodeID()
        end
    end
    return self.comparisonFunction
end
function m:GetButtonsInOrder(cmp)
    local buttons={}
    for b in self:EnumerateAllTalentButtons() do buttons[#buttons+1]=b end
    table.sort(buttons,cmp)
    return buttons
end
function m:GetButtonsInDefaultOrder() return self:GetButtonsInOrder(self:GetComparisonFunction()) end
function m:GetButtonsInEdgeOrder()
    local incoming,queue,seen,result={},{},{},{}
    local function children(b,visit)
        local node=b:GetNodeInfo()
        for _,edge in ipairs(node and node.visibleEdges or {}) do
            local target=self:GetTalentButtonByNodeID(edge.targetNode)
            if target then visit(target) end
        end
    end
    local function mark(b) incoming[b]=true end
    for b in self:EnumerateAllTalentButtons() do children(b,mark) end
    for b in self:EnumerateAllTalentButtons() do if b:IsShown() and not incoming[b] then queue[#queue+1]=b end end
    local function enqueue(b) if not seen[b] then queue[#queue+1]=b end end
    local cmp=self:GetComparisonFunction()
    while #queue>0 do
        local row=queue
        queue={}
        table.sort(row,cmp)
        for _,b in ipairs(row) do
            result[#result+1]=b
            seen[b]=true
            children(b,enqueue)
        end
    end
    return result
end
function m:AddConditionsToTooltip(tip,ids,space,groups)
    local sufficient={}
    local gate,spent,rank,level
    local name=not era and self:GetTraitTreeName(self:GetTalentTreeID(),groups) or nil
    local function read(id)
        if era then return self:GetAndCacheCondInfo(id) end
        return self:GetAndCacheCondInfo(id,false,name)
    end
    local function ranked(v) return v.type==g.Enum.TraitConditionType.RanksAllowed and v.playerLevel end
    for _,id in ipairs(ids) do
        local v=read(id)
        if v.isSufficient and v.isMet then sufficient[v.type]=true end
        if v.isGate and (not gate or v.spentAmountRequired>spent) then gate,spent=id,v.spentAmountRequired end
        if ranked(v) and not v.isMet and (not rank or v.playerLevel<level) then rank,level=id,v.playerLevel end
    end
    local added=false
    for _,id in ipairs(ids) do
        local v=read(id)
        if v.tooltipText and (v.isMet or not sufficient[v.type]) and (not v.isGate or id==gate)
            and (not ranked(v) or id==rank) then
            if space and not added then g.GameTooltip_AddBlankLineToTooltip(tip) end
            g.GameTooltip_AddHighlightLine(tip,v.tooltipText)
            added=true
        end
    end
    return added
end
function m:ShouldAddEdgeRequirementsToTooltip(required,count,active)
    return count>0 and not active -- Camelot override
end
function m:AddEdgeRequirementsToTooltip(tip,id,space)
    local edges=self:GetIncomingEdgeInfoForNode(id)
    local required,active=true,true
    for _,edge in ipairs(edges) do
        if edge.type~=g.Enum.TraitEdgeType.RequiredForAvailability then required=false end
        if not edge.isActive then active=false end
    end
    local show
    if era then show=required and #edges>1 and not active
    else show=self:ShouldAddEdgeRequirementsToTooltip(required,#edges,active) end
    if not show then return false end
    if space then g.GameTooltip_AddBlankLineToTooltip(tip) end
    g.GameTooltip_AddErrorLine(tip,g.GENERIC_TRAIT_FRAME_EDGE_REQUIREMENTS_BUTTON_TOOLTIP)
    return true
end
function m:RefreshConditionsCache()
    for id in pairs(self.condInfoCache) do self:MarkCondInfoCacheDirty(id);self:ForceCondInfoUpdate(id) end
    self:RefreshGates()
end
function m:ShowOrHideGlowOnChangesPending()
    local _,enabled=self:GetConfigApplicationState()
    if not enabled then g.GlowEmitterFactory:Hide(self.ApplyButton) end
    self.ApplyButton.YellowGlow:SetShown(enabled)
end
function m:GetItemModifiedAppearanceIDs(display)
    local info=display:GetDefinitionInfo()
    if info and info.spellID then return g.C_Spell.GetItemModifiedAppearancesApplied(info.spellID) end
    return {}
end
function m:AcquireAnimation(state,template,parentFrame)
    local pool=self.talentAnimationFramePoolCollection:GetOrCreatePool("FRAME",nil,template,g.TalentButtonAnimUtil.TalentButtonAnimationReset)
    local anim=pool:Acquire()
    anim:Init(parentFrame,template,state)
    return anim
end
function m:ReleaseAnimation(template,anim) self.talentAnimationFramePoolCollection:GetPool(template):Release(anim) end
function m:GetSpecializedSelectionChoiceMixin(entry,kind)
    return self.getSpecializedChoiceMixin and self.getSpecializedChoiceMixin(entry,kind) or nil
end
function m:AreSelectionsOpen(b)
    return self.SelectionChoiceFrame:IsShown() and self.SelectionChoiceFrame:GetBaseButton()==b
end
function m:ToggleSelections(b,...)
    if not self.SelectionChoiceFrame:IsDraggingSpell() then
        if self:AreSelectionsOpen(b) then self:HideSelections() else self:ShowSelections(b,...) end
    end
end
function m:ShowSelections(b,...)
    local choice=self.SelectionChoiceFrame
    if choice:IsDraggingSpell() then return end
    local owner=b:GetParent()
    if owner==self.ButtonParent then owner=self end
    if owner~=choice:GetParent() then choice:SetParent(owner) end
    choice:SetPoint("BOTTOM",b,"TOP",0,-10)
    choice:SetSelectionOptions(b,...)
    choice:Show()
end
function m:UpdateSelections(b,...)
    if self:AreSelectionsOpen(b) then self.SelectionChoiceFrame:UpdateSelectionOptions(...) end
end
function m:HideSelections(b)
    if self:AreSelectionsOpen(b) and not self.SelectionChoiceFrame:IsDraggingSpell() then self.SelectionChoiceFrame:Hide() end
end
function m:IsMouseOverSelections() return g.DoesAncestryIncludeAny(self.SelectionChoiceFrame,g.GetMouseFoci()) end
bind("TalentFrameBaseMixin",m,{SetZoomLevelInternal=not era})
local fixed={}
function fixed:OnUpdate()
    base.OnUpdate(self)
    if self.positionsDirty then self.positionsDirty=false;self:UpdateAllTalentButtonPositions() end
end
function fixed:UpdateAllTalentButtonPositions()
    error("TalentFrameFixedPositionsMixin requires an implementation override for UpdateAllTalentButtonPositions.")
end
function fixed:MarkPositionsDirty()
    if not self.positionsDirty then self.positionsDirty=true;self:RegisterOnUpdate() end
end
function fixed:UpdateTalentButtonPosition() self:MarkPositionsDirty() end
function fixed:ShouldButtonShowEdges() return false end
bind("TalentFrameFixedPositionsMixin",fixed,{UpdateAllTalentButtonPositions=true})
bind("TalentFrameDisplayOnlyMixin",{AttemptConfigOperation=function() return false end,IsLocked=function() return true,nil end})

-- SharedXML PredictedSetting. A false result rejects a write. A false value is still a prediction.
local predicted={}
function predicted:SetUp(wrapper) self.wrapTable=wrapper end
function predicted:Clear() self.predictedValue=nil end
function predicted:Get()
    if self.predictedValue~=nil then return self.predictedValue end
    return self.wrapTable.getFunction()
end
bind("PredictedSettingBaseMixin",predicted)
local toggle={Clear=predicted.Clear,Get=predicted.Get}
function predicted:Set(v)
    if self.wrapTable.setFunction(v)~=false then self.predictedValue=v end
end
function toggle:SetUp(wrapper) self.wrapTable=wrapper;self.currentValue=wrapper.getFunction() end
function toggle:Toggle() self.predictedValue=not self.currentValue;self.wrapTable.toggleFunction() end
function toggle:UpdateCurrentValue() self.currentValue=self.wrapTable.getFunction() end
bind("PredictedSettingMixin",predicted)
bind("PredictedToggleMixin",toggle)
local create={}
for _,kind in ipairs({"PredictedSetting","PredictedToggle"}) do
    create["Create"..kind]=function(wrapper)
        local object=g.CreateFromMixins(g[kind.."Mixin"])
        object:SetUp(wrapper)
        return object
    end
end
bind(nil,create)
if era then
    -- UIParent/Vanilla and Blizzard_TalentUI/Classic. The runner calls this before ADDON_LOADED.
    function st.loadTalentUI()
        if rawget(g,"PlayerTalentFrame") then return end
        local f=g.CreateFrame("Frame","PlayerTalentFrame",g.UIParent)
        f:Hide()
        f:SetSize(384,512)
        f:SetPoint("TOPLEFT",0,-104)
        f:EnableMouse(true)
        f:SetToplevel(true)
        f:SetHitRectInsets(0,30,0,45)
    end
    local panel={}
    function panel.PlayerTalentFrame_LoadUI()
        if g.UIParentLoadAddOn("Blizzard_TalentUI") then st.loadTalentUI() end
    end
    function panel.ToggleTalentFrame()
        if not g.C_SpecializationInfo.CanPlayerUseTalentUI() then return end
        g.PlayerTalentFrame_LoadUI()
        local f=g.PlayerTalentFrame
        if not f then return end
        if f:IsShown() then g.HideUIPanel(f) else g.ShowUIPanel(f) end
    end
    bind(nil,panel)
else
    -- Blizzard_FrameXML/Mainline/TalentFrameBase.lua
    local slot={}
    function slot:OnLoad() self:RegisterForDrag("LeftButton");self.slotNewState=1 end
    function slot:OnShow() self:RegisterEvent("PLAYER_PVP_TALENT_UPDATE") end
    function slot:OnHide() self:UnregisterEvent("PLAYER_PVP_TALENT_UPDATE") end
    function slot:OnEvent(event)
        if event=="PLAYER_PVP_TALENT_UPDATE" then self.predictedSetting:Clear();self:Update() end
    end
    function slot:SetUp(index)
        self.slotIndex=index
        self.predictedSetting=g.CreatePredictedSetting({
            setFunction=function(id) return g.LearnPvpTalent(id,index) end,
            getFunction=function()
                if not self:IsPendingTalentRemoval() then
                    local info=g.C_SpecializationInfo.GetPvpTalentSlotInfo(index)
                    return info and info.selectedTalentID
                end
            end,
        })
        self:Update()
    end
    function slot:SetPendingTalentRemoval(value) self.isPendingRemoval=value end
    function slot:IsPendingTalentRemoval() return self.isPendingRemoval or false end
    function slot:GetSelectedTalent() return self.predictedSetting:Get() end
    function slot:SetSelectedTalent(id)
        local old=self:GetSelectedTalent()
        if old and old==id then return end
        self.predictedSetting:Set(id)
        self:Update()
    end
    function slot:Update()
        if not self.slotIndex then error("Slot must be setup with a slot index first.") end
        local info=g.C_SpecializationInfo.GetPvpTalentSlotInfo(self.slotIndex)
        local id=self:GetSelectedTalent()
        self.Texture:Show()
        if id then
            local _,name,icon=g.GetPvpTalentInfoByID(id)
            self.Texture:SetTexture(icon)
            self.TalentName:SetText(name)
            self.TalentName:Show()
        else
            self.Texture:SetAtlas("pvptalents-talentborder-empty")
            self.TalentName:Hide()
        end
        local fresh=false
        if info and info.enabled then
            self.Border:SetAtlas("pvptalents-talentborder")
            self:Enable()
            fresh=self.slotNewState==2
        else
            self.Border:SetAtlas("pvptalents-talentborder-locked")
            self:Disable()
            self.Texture:Hide()
            if info and self.slotNewState==1 and g.UnitLevel("player")<info.level then self.slotNewState=2 end
        end
        self.New:SetShown(fresh)
        self.NewGlow:SetShown(fresh)
    end
    function slot:OnEnter()
        local info=g.C_SpecializationInfo.GetPvpTalentSlotInfo(self.slotIndex)
        if not info then return end
        if self.slotNewState==2 and info.enabled then
            self.slotNewState=3
            self.New:Hide()
            self.NewGlow:Hide()
        end
        local tip=g.GameTooltip
        tip:SetOwner(self,"ANCHOR_RIGHT")
        local id=self:GetSelectedTalent()
        if id then tip:SetPvpTalent(id,false,g.C_SpecializationInfo.GetActiveSpecGroup(true),self.slotIndex)
        else
            tip:SetText(g.PVP_TALENT_SLOT)
            if info.enabled then tip:AddLine(g.PVP_TALENT_SLOT_EMPTY,g.GREEN_FONT_COLOR:GetRGB())
            else tip:AddLine(g.PVP_TALENT_SLOT_LOCKED:format(g.C_SpecializationInfo.GetPvpTalentSlotUnlockLevel(self.slotIndex)),g.RED_FONT_COLOR:GetRGB()) end
        end
        tip:Show()
    end
    function slot:OnClick()
        local id=self:GetSelectedTalent()
        if g.IsModifiedClick("CHATLINK") and id then
            local _,name=g.GetPvpTalentInfoByID(id)
            g.HandleGeneralTalentFrameChatLink(self,name,g.GetPvpTalentLink(id))
        else self:GetParent():SelectSlot(self) end
    end
    function slot:OnDragStart()
        if self.isInspect then return end
        local info=g.C_SpecializationInfo.GetPvpTalentSlotInfo(self.slotIndex)
        if info and info.selectedTalentID then
            local id=self:GetSelectedTalent()
            if not id or id==info.selectedTalentID then g.PickupPvpTalent(info.selectedTalentID) end
        end
    end
    bind("PvpTalentSlotMixin",slot,{Update=true,SetUp=true})
end
