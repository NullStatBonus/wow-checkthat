-- Level 9. Blizzard_SharedTalentUI/Blizzard_{TalentButtonAnim,TalentButtonAnimUtil,
-- TalentDisplay,SharedTalentUtil,AutoCommitTraitFrame}.lua on both clients.
local st,installed=...
if not rawget(_G,"TalentDisplayMixin") then return end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_talentdisplay.lua"
            installed[#installed+1]=path
        end
    end
end

local anim,controller={},{}
local state=TalentButtonAnimUtil.TalentButtonAnimState
function anim:Init(parent,template,kind)
    self.template,self.animState=template,kind
    self:SetParent(parent)
    self:SetPoint(self.anchorPoint,parent,self.relativePoint,self.xOffset,self.yOffset)
end
function anim:Play()
    self:Show()
    if self.Anim and not self.Anim:IsPlaying() then self.Anim:Play() end
end
function anim:Stop()
    self:Hide()
    if self.Anim and self.Anim:IsPlaying() then self.Anim:Stop() end
end
function anim:IsPlaying() return self.Anim:IsPlaying() end
function anim:SetFrameLevelCallback(fn) self.getFrameLevelCallback=fn end
function anim:GetAnimFrameLevel()
    if self.getFrameLevelCallback then return self.getFrameLevelCallback(self) end
    local parent=self:GetParent()
    return parent and parent:GetFrameLevel()-25 or 1
end
function anim:UpdateFrameLevel() self:SetFrameLevel(self:GetAnimFrameLevel()) end
function anim:ResetAnim()
    local parent=self:GetParent()
    if parent then parent:RemoveAnimation(self.animState,self,true) end
    self:Hide()
    self:ClearAllPoints()
    self.template=nil
end
bind("TalentDisplayAnimationMixin",anim)
bind("TalentButtonAnimUtil",{TalentButtonAnimationReset=function(_,a,new) if not new then a:ResetAnim() end end})

function controller:SetAnimationConditionCheck(kind,fn)
    table.insert(self.currAnimStates,kind)
    self.animStateActiveConditions[kind]=fn
end
function controller:InitAnimations()
    self.currAnimStates,self.currAnimsForAnimStates,self.animStateActiveConditions={},{},{}
    self:SetAnimationConditionCheck(state.None,function(b) return b:HasActiveAnimations(true) end)
    self:SetAnimationConditionCheck(state.Increased,function(b) return b:HasIncreasedRanks() end)
    self:SetAnimationConditionCheck(state.Infinite,function(b)
        local entry=b:GetEntryInfo()
        if not entry or entry.type~=Enum.TraitNodeEntryType.SpendInfinite then return false end
        return not b:IsLocked() and not b:IsGated() and b:GetVisualState()~=TalentButtonUtil.BaseVisualState.Disabled
    end)
end
function controller:AnimStateActive(kind)
    local fn=self.animStateActiveConditions[kind]
    if fn then return fn(self) end
    return false
end
function controller:HasActiveAnimations(excludeNone)
    for _,kind in ipairs(self.currAnimStates) do
        if not excludeNone or kind~=state.None then
            for _,a in pairs(self.currAnimsForAnimStates[kind] or {}) do
                if a:IsPlaying() then return true end
            end
        end
    end
    return false
end
function controller:AddAnimation(kind,a)
    local group=GetOrCreateTableEntry(self.currAnimsForAnimStates,kind)
    group[a.template]=group[a.template] or a
end
function controller:AddAnimations(animations)
    for _,pair in pairs(animations) do
        local kind,template=pair[1],pair[2]
        if not GetOrCreateTableEntry(self.currAnimsForAnimStates,kind)[template] then
            self:AddAnimation(kind,self.talentFrame:AcquireAnimation(kind,template,self))
        end
    end
end
function controller:RemoveAnimation(kind,a,released)
    local group=self.currAnimsForAnimStates[kind]
    if not group then return end
    for template,current in pairs(group) do
        if current==a then
            if not released then self.talentFrame:ReleaseAnimation(template,a) end
            group[template]=nil
            break
        end
    end
    if not next(group) then self.currAnimsForAnimStates[kind]=nil end
end
function controller:UpdateAnimations()
    local initialized=false
    for _,kind in ipairs(self.currAnimStates) do
        local active=self:AnimStateActive(kind)
        if active and not initialized then
            local animations=self.talentFrame:GetButtonAnimationStates()
            if animations then self:AddAnimations(animations) end
            initialized=true
        end
        for _,a in pairs(self.currAnimsForAnimStates[kind] or {}) do
            if active then
                a:Play()
                a:UpdateFrameLevel()
            else
                a:Stop()
                self:RemoveAnimation(kind,a,false)
            end
        end
    end
end
bind("TalentDisplayAnimationStateControllerMixin",controller)
bind("TalentDisplayMixin",controller)

local util={}
function util.GetActiveSubTreeFromSubTreeSelectionNode(frame,node)
    local id=node.activeEntry and node.activeEntry.entryID
    local entry=id and frame:GetAndCacheEntryInfo(id)
    return entry and entry.subTreeID
end
function util.GetSubTreesIDsFromSubTreeSelectionNode(frame,node)
    local ids={}
    for _,id in ipairs(node.entryIDs) do
        local entry=frame:GetAndCacheEntryInfo(id)
        if entry and entry.subTreeID then ids[#ids+1]=entry.subTreeID end
    end
    return ids
end
function util.GetSubTreeCurrencyID(frame,id)
    local tree=id and frame:GetAndCacheSubTreeInfo(id)
    return tree and tree.traitCurrencyID or nil
end
for suffix,key in pairs({Available="quantity",Spent="spent"}) do
    local method="GetCurrency"..suffix
    util[method]=function(frame,id)
        local info=id and frame:GetTreeCurrencyInfo(id)
        return info and info[key] or 0
    end
    util["GetSubTreeCurrency"..suffix]=function(frame,id)
        return TalentFrameUtil[method](frame,TalentFrameUtil.GetSubTreeCurrencyID(frame,id))
    end
end
function util.GetFirstAvailableSubTreeSelectionNode(frame,ids)
    frame:GetTreeInfo()
    for _,id in ipairs(ids or {}) do
        local tree=frame:GetAndCacheSubTreeInfo(id)
        for _,nodeID in ipairs(tree and tree.subTreeSelectionNodeIDs or {}) do
            local node=frame:GetAndCacheNodeInfo(nodeID)
            if node and node.isVisible and node.isAvailable then return node end
        end
    end
    return nil
end
function util.GetFirstActiveSubTree(frame,ids)
    frame:GetTreeInfo()
    for _,id in ipairs(ids or {}) do
        local tree=frame:GetAndCacheSubTreeInfo(id)
        if tree and tree.isActive then return tree end
    end
    return nil
end
function util.GetNormalizedSubTreeNodePosition(frame,node)
    local tree=frame:GetAndCacheSubTreeInfo(node.subTreeID)
    if tree and tree.posX and tree.posY then return node.posX-tree.posX,node.posY-tree.posY end
    return node.posX,node.posY
end
function util.GenerateTreeCurrencyDisplayCallback(width,height)
    return function(currency,w,h)
        local _,_,id,icon=C_Traits.GetTraitCurrencyInfo(currency.traitCurrencyID)
        if not icon and id then
            local info=C_CurrencyInfo.GetCurrencyInfo(id)
            icon=info and info.iconFileID
        end
        return CreateSimpleTextureMarkup(icon or [[INTERFACE\ICONS\INV_MISC_QUESTIONMARK]],w or width or 24,h or height or 24)
    end
end
bind("TalentFrameUtil",util)

local auto,fx={},{150,142,143}
function auto:GetFrameLevelForButton(node) return 500-(node.posY-1500)/600*10 end
function auto:IsLocked()
    local editable,message=C_Traits.CanEditConfig(self:GetConfigID())
    return not editable,message
end
function auto:CheckAndReportCommitOperation()
    if not C_Traits.IsReadyForCommit() then self:ReportConfigCommitError(); return false end
    return TalentFrameBaseMixin.CheckAndReportCommitOperation(self)
end
function auto:AttemptConfigOperation(...)
    if TalentFrameBaseMixin.AttemptConfigOperation(self,...) then
        if self:CommitConfig() then return true end
        UIErrorsFrame:AddExternalErrorMessage(GENERIC_TRAIT_FRAME_INTERNAL_ERROR)
    end
    self:MarkTreeDirty()
    return false
end
function auto:ShouldShowConfirmation(id)
    local flags=C_Traits.GetTraitSystemFlags(self:GetConfigID())
    local show=flags and FlagsUtil.IsSet(flags,Enum.TraitSystemFlag.ShowSpendConfirmation)
    if id and self.suppressSubTreeConfirmation then
        local node=C_Traits.GetNodeInfo(self:GetConfigID(),id)
        if node and node.type==Enum.TraitNodeType.SubTreeSelection then return false end
    end
    return show
end
local function confirm(frame,id,selection,arg)
    if StaticPopup_IsCustomGenericConfirmationShown(frame) then StaticPopup_Hide("GENERIC_CONFIRMATION") end
    local costs=frame:GetCostStrings(frame:GetNodeCost(id))
    local text=frame.purchaseConfirmationString
    if selection or #costs>0 then
        local format=selection and frame:GetPurchaseConfirmationFormatString() or frame.purchaseConfirmationFormatString
        text=format:format(table.concat(costs,TALENT_BUTTON_TOOLTIP_COST_ENTRY_SEPARATOR))
    end
    local callback=selection and frame.SetSelectionCallback or frame.PurchaseRankCallback
    StaticPopup_ShowCustomGenericConfirmation({text=text,referenceKey=frame,callback=GenerateClosure(callback,frame,id,arg)})
end
function auto:SetSelection(id,entry)
    if self:ShouldShowConfirmation(id) then
        local button=self:GetTalentButtonByNodeID(id)
        if not button or not button:IsMaxed() then confirm(self,id,true,entry); return end
    end
    self:SetSelectionCallback(id,entry)
end
function auto:SetSelectionCallback(id,entry)
    if TalentFrameBaseMixin.SetSelection(self,id,entry) then
        if entry then
            self:ShowPurchaseVisuals(id,entry)
            self:PlaySelectSoundForNode(id)
        else
            self:PlayDeselectSoundForNode(id)
        end
    end
end
function auto:PurchaseRank(id)
    if self:ShouldShowConfirmation(id) then confirm(self,id,false,true)
    else self:PurchaseRankCallback(id,false) end
end
function auto:PurchaseRankCallback(id,confirmed)
    if TalentFrameBaseMixin.PurchaseRank(self,id) then
        if confirmed then self:PlaySelectSoundForNode(id) end
        self:ShowPurchaseVisuals(id)
    end
end
function auto:PlaySelectSoundForNode(id) self:InvokeTalentButtonMethodByNodeID("PlaySelectSound",id) end
function auto:PlayDeselectSoundForNode(id) self:InvokeTalentButtonMethodByNodeID("PlayDeselectSound",id) end
function auto:GetButtonPurchaseFXIDs() return fx end
function auto:ShowPurchaseVisuals(id,entry)
    local ids=self:GetButtonPurchaseFXIDs()
    if not ids then return end
    local button=self:GetTalentButtonByNodeID(id)
    if button and entry then
        local node=button:GetNodeInfo()
        local choice=node.type==Enum.TraitNodeType.Selection or node.type==Enum.TraitNodeType.SubTreeSelection
        if choice and FlagsUtil.IsSet(node.flags,Enum.TraitNodeFlag.ShowExpandedSelection) then
            for _,child in ipairs(button.SelectionFrame.selectionFrameArray) do
                if child:GetEntryID()==entry then button=child; break end
            end
        end
    end
    if button and button.PlayPurchaseCompleteEffect then button:PlayPurchaseCompleteEffect(self.FxModelScene,ids) end
end
bind("AutoCommitTraitFrameMixin",auto)
bind("AutoCommitTraitUtil",{GetEdgeTemplateType=function(style)
    return style==Enum.TraitEdgeVisualStyle.Straight and "TalentEdgeArrowTemplate" or nil
end})
