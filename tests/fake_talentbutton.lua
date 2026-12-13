-- Level 9. Blizzard_SharedTalentUI/Blizzard_{SharedTalentUtil,TalentDisplay,
-- TalentButtonBase,TalentButtonSpend,TalentButtonSelect}.lua and Camelot overrides.
local st,installed,era=...
local u=rawget(_G,"TalentButtonUtil")
if not u then return end
local function bind(name,methods,replace,skip)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if not (skip and skip[key]) and (st.generated[path] and target[key]==st.generated[path]
            or replace and replace[key] and st.installedFrom[path]=="blizzard-ui") then
            installed[#installed+1]=path
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_talentbutton.lua"
        end
    end
end
local util,helpers,display,base,spend,choice={},{},{},{},{},{}
local state,t,node,flags=u.BaseVisualState,Enum.TraitNodeEntryType,Enum.TraitNodeType,Enum.TraitNodeFlag
function util.IsFriendlyCondition(kind)
    return kind==Enum.TraitConditionType.Granted or kind==Enum.TraitConditionType.Increased
end
function util.CombineCostArrays(...)
    local byID,out={},{}
    for i=1,select("#",...) do
        for _,cost in ipairs((select(i,...))) do byID[cost.ID]=(byID[cost.ID] or 0)+cost.amount end
    end
    for id,amount in pairs(byID) do out[#out+1]={ID=id,amount=amount} end
    return out
end
function util.GetTalentName(name,id)
    if name and name~="" then return name end
    return id and C_Spell.GetSpellName(id) or ""
end
function util.GetTalentSubtext(text,id) return text or id and C_Spell.GetSpellSubtext(id) or nil end
function util.GetTalentDescription(text,id) return text or id and C_Spell.GetSpellDescription(id) or "" end
for _,suffix in ipairs({"Name","Subtext","Description"}) do
    local key="GetTalent"..suffix
    util[key.."FromInfo"]=function(info) return TalentUtil[key](info["override"..suffix],info.spellID) end
end
function util.GetReplacesSpellNameFromInfo(info)
    return info and info.overriddenSpellID and C_Spell.GetSpellName(C_Spell.GetOverrideSpell(info.overriddenSpellID)) or ""
end
bind("TalentUtil",util)

local function special(n,kind)
    if n and (n.type==node.Selection or n.type==node.SubTreeSelection) then
        if FlagsUtil.IsSet(n.flags,flags.ShowExpandedSelection) then
            return "TalentButtonSelectExpandedTemplate",TalentButtonSelectExpandedButtonMixin
        elseif FlagsUtil.IsSet(n.flags,flags.ShowMultipleIcons) then
            return "TalentButtonChoiceTemplate",TalentButtonSplitSelectMixin
        end
        return nil,TalentButtonSelectMixin
    end
    local cap=kind==t.SpendCapstoneCircle or kind==t.SpendCapstoneSquare
    if cap and n and n.type==node.Tiered and FlagsUtil.IsSet(n.flags,flags.ShowTierTrack) then
        local shape=kind==t.SpendCapstoneCircle and "Circle" or "Square"
        return "TalentButtonCapstoneWithTrack"..shape.."Template",TalentButtonCapstoneWithTrackMixin
    end
    if cap and not n then return "TalentButtonCapstonePipCircleTemplate",TalentButtonSpendMixin end
    return nil,TalentButtonSpendMixin
end
function helpers.GetTemplateForTalentType(n,kind,large)
    local template=special(n,kind)
    if template then return template end
    if kind==t.RedButton then return "TalentRedButtonTemplate" end
    if kind==t.ArmorSet then return "TalentArmorSetTemplate" end
    if kind==t.SpendSquare then return u.GetSquareTemplateForTalentType(n,kind,large) end
    if large then return "TalentButtonLargeCircleTemplate" end
    if kind==t.SpendSmallCircle then return "TalentButtonSmallCircleTemplate" end
    if kind==t.SpendCapstoneCircle then return "TalentButtonCapstoneCircleTemplate" end
    if kind==t.SpendCapstoneSquare then return "TalentButtonCapstoneSquareTemplate" end
    return "TalentButtonCircleTemplate"
end
function helpers.GetSquareTemplateForTalentType(_,kind,large)
    return large and "TalentButtonLargeSquareTemplate" or "TalentButtonSquareTemplate"
end
function helpers.GetSpecializedMixin(n,kind) return select(2,special(n,kind)) end
function helpers.GetSpecializedChoiceMixin(_,kind)
    if kind==t.SpendSquare or kind==t.SpendCircle then return TalentSelectionChoiceArtMixin end
    return TalentSelectionChoiceMixin
end
function helpers.GetTemplateForEdgeVisualStyle(style)
    return style==Enum.TraitEdgeVisualStyle.Straight and "TalentEdgeStraightTemplate" or nil
end
function helpers.GetSpendSpecializedMixin() return TalentButtonSpendMixin end
function helpers.GetDescriptionCardTemplate() return "TalentDescriptionCardTemplate" end
function helpers.GetNameCardTemplate() return "TalentNameCardTemplate" end
function helpers.TranslateNodePositionsToAnchorPositions(x,y,dx,dy) return x/10-dx,dy-y/10 end
function helpers.ApplyPositionAtOffset(button,x,y,dx,dy)
    local point,relative,to=button:GetPoint()
    button:SetPoint(point,relative,to,u.TranslateNodePositionsToAnchorPositions(x,y,dx,dy))
end
function helpers.ApplyPosition(button,frame,x,y) u.ApplyPositionAtOffset(button,x,y,frame:GetPanOffset()) end
local function disabled(s) return s==state.Gated or s==state.Disabled or s==state.Locked end
function helpers.GetColorForBaseVisualState(s)
    if disabled(s) then return DISABLED_FONT_COLOR end
    if s==state.RefundInvalid or s==state.DisplayError then return RED_FONT_COLOR end
    if s==state.Selectable or not era and s~=state.Maxed then return GREEN_FONT_COLOR end
    return YELLOW_FONT_COLOR
end
function helpers.GetHoverAlphaForVisualStyle(s)
    if disabled(s) or s==state.RefundInvalid then return .4 end
    if s==state.Invisible then return 0 end
    if s==state.Selectable or s==state.Maxed or s==state.Normal or s==state.DisplayError then return 1 end
    return nil
end
function helpers.CalculateIconTextureFromInfo(info,sub)
    if sub and sub.iconElementID and sub.iconElementID~="" then return sub.iconElementID,true end
    return u.CalculateIconTexture(info,info and info.spellID),false
end
function helpers.CalculateIconTexture(info,override)
    if info then
        if info.overrideIcon then return info.overrideIcon end
        local id=override or info.spellID
        if id then local _,icon=C_Spell.GetSpellTexture(id); return icon end
    end
    return [[Interface\Icons\spell_magic_polymorphrabbit]]
end
function helpers.SetSpendText(button,text)
    if button.SpendText and button.SpendText.SetText then button.SpendText:SetText(text) end
    for _,shadow in ipairs(button.spendTextShadows or {}) do shadow:SetText(text) end
end
function helpers.IsCascadeRepurchaseHistoryEnabled() return false end
function helpers.GetRefundInvalidInfo(n)
    if not n or n.ranksPurchased<=0 then return false,nil end
    if not n.meetsEdgeRequirements then return true,TALENT_BUTTON_TOOLTIP_REFUND_INVALID_LINKS_ERROR end
    if not n.canPurchaseRank and n.isCascadeRepurchasable then return true,TALENT_BUTTON_TOOLTIP_REFUND_INVALID_CONDITIONS_ERROR end
end
function helpers.CheckAddRefundInvalidInfo(tooltip,invalid,text)
    if not invalid then return false end
    GameTooltip_AddBlankLineToTooltip(tooltip)
    GameTooltip_AddErrorLine(tooltip,text)
    return true
end
local styles={}
for key,data in pairs({RelatedMatch={"relatedmatch","RELATED_MATCH"},NameMatch={"match","MATCH"},
    DescriptionMatch={"match","MATCH"},ExactMatch={"exactmatch","EXACT_MATCH"},NotOnActionBar={"notonactionbar","NOT_ON_ACTIONBAR"},
    OnInactiveBonusBar={"notonactionbarhidden","ON_INACTIVE_BONUSBAR"},OnDisabledActionBar={"notonactionbarhidden","ON_DISABLED_ACTIONBAR"}}) do
    local id=SpellSearchUtil.MatchType[key]
    if id then styles[id]={icon="talents-search-"..data[1],tooltipText=_G["TALENT_FRAME_SEARCH_TOOLTIP_"..data[2]]} end
end
function helpers.GetStyleForSearchMatchType(kind) return styles[kind] end
-- Return installed mixins rather than detached copies from the source loader.
bind("TalentButtonUtil",helpers,{GetSpecializedMixin=true,GetSpecializedChoiceMixin=true,GetSpendSpecializedMixin=true})

function display:Init(frame)
    self.talentFrame=frame
    self:InitAnimations(frame:GetButtonAnimationStates())
end
function display:GetTalentFrame() return self.talentFrame end
function display:IsInspecting() return self:GetTalentFrame():IsInspecting() end
function display:SetLayoutIndex(index) self.layoutIndex=index end
local function cancelHover(self)
    if self.updateMouseInfoTimer then self.updateMouseInfoTimer:Cancel(); self.updateMouseInfoTimer=nil end
end
function display:OnRelease()
    self.visualState,self.spellLoadCancel,self.matchType,self.shouldGlow,self.isGhosted,self.entryInfo=nil,nil,nil,nil,nil,nil
    cancelHover(self)
    self.layoutIndex=nil
    self:ResetActiveVisuals()
end
function display:OnEnter()
    local id=self:GetSpellID()
    local spell=id and Spell:CreateFromSpellID(id)
    if spell and not spell:IsSpellEmpty() then
        local closure=era and GenerateClosure or GenerateFlatClosure
        self.spellLoadCancel=spell:ContinueWithCancelOnSpellLoad(closure(self.SetTooltipInternal,self))
    else self:SetTooltipInternal() end
    self:OnEnterVisuals()
end
function display:OnLeave()
    GameTooltip_Hide()
    cancelHover(self)
    if self.spellLoadCancel then self.spellLoadCancel(); self.spellLoadCancel=nil end
    if self.overrideSpellLoadCancel then self.overrideSpellLoadCancel(); self.overrideSpellLoadCancel=nil end
    self:OnLeaveVisuals()
end
function display:UpdateMouseOverInfo()
    local function focused()
        return self:IsMouseMotionFocus() or (not era and InputUtil.IsGamepadUIEnabled() and SmartNavigation:GetCurrentButton()==self)
    end
    if not self.updateMouseInfoTimer and focused() then
        self.updateMouseInfoTimer=C_Timer.NewTimer(0,function()
            self.updateMouseInfoTimer=nil
            if focused() then self:OnEnter() end
        end)
    end
end
function display:UpdateEntryContentIDs(skip)
    self.entrySubTreeID=self.entryInfo and self.entryInfo.subTreeID or nil
    self.definitionID=self.entryInfo and self.entryInfo.definitionID or nil
    self:UpdateEntryContentInfo(skip)
end
local function content(frame,entry)
    local d=entry and entry.definitionID
    local s=entry and entry.subTreeID
    return d and frame:GetAndCacheDefinitionInfo(d) or nil,s and frame:GetAndCacheSubTreeInfo(s) or nil
end
function display:UpdateEntryContentInfo(skip)
    self.definitionInfo,self.entrySubTreeInfo=content(self:GetTalentFrame(),{definitionID=self.definitionID,subTreeID=self.entrySubTreeID})
    if not skip then self:FullUpdate() end
    self:UpdateMouseOverInfo()
end
function display:SetEntryID(id,skip) self.entryID=id; self:UpdateEntryInfo(skip) end
function display:UpdateEntryInfo(skip)
    self.entryInfo=self.entryID~=nil and self:GetTalentFrame():GetAndCacheEntryInfo(self.entryID) or nil
    self:UpdateEntryContentIDs(skip)
end
function display:GetDefinitionID() return self.definitionID end
function display:GetDefinitionInfo() return self.definitionInfo end
function display:GetEntryID() return self.entryID end
function display:GetEntryInfo() return self.entryInfo end
function display:GetEntrySubTreeID() return self.entrySubTreeID end
function display:GetEntrySubTreeInfo() return self.entrySubTreeInfo end
function display:GetSpellID() return self.definitionInfo and self.definitionInfo.spellID or nil end
function display:GetOverriddenSpellID() return self.definitionInfo and self.definitionInfo.overriddenSpellID or nil end
function display:GetOverrideIcon() return self.definitionInfo and self.definitionInfo.overrideIcon or nil end
function display:CalculateIconTexture() return u.CalculateIconTextureFromInfo(self.definitionInfo,self.entrySubTreeInfo) end
local function applyIcon(region,icon,atlas)
    if atlas then region:SetAtlas(icon) else region:SetTexture(icon) end
end
function display:UpdateIconTexture()
    if self.Icon then applyIcon(self.Icon,self:CalculateIconTexture()) end
end
function display:GetActiveIcon()
    if not self.Icon then return nil end
    return self.Icon:GetTexture() or self.Icon:GetAtlas()
end
function display:UpdateVisualState()
    self:SetVisualState(self:CalculateVisualState())
    self:UpdateMouseOverInfo()
end
function display:FullUpdate()
    self:UpdateVisualState()
    self:UpdateIconTexture()
    self:UpdateNonStateVisuals()
end
function display:SetVisualState(value)
    if self.visualState==value then return end
    self.visualState=value
    self:ApplyVisualState(value)
    local alpha=value==state.Invisible and 0 or 1
    if self:GetAlpha()~=alpha then self:SetAlpha(alpha) end
end
function display:GetVisualState() return self.visualState end
function display:CalculateVisualState() return state.Normal end
function display:SetSearchMatchType(kind) self.matchType=kind; self:UpdateSearchIcon() end
function display:GetSearchMatchType() return self.matchType end
function display:SetGlowing(glow) self.shouldGlow=glow; self:UpdateGlow() end
function display:SetAndApplySize(w,h) self:SetSize(w,h) end
local function names(methods,getDefinition,getSubtree)
    function methods:GetName()
        local sub=self[getSubtree](self)
        if sub and sub.name then return sub.name end
        local d=self[getDefinition](self)
        return d and TalentUtil.GetTalentName(d.overrideName,self:GetSpellID()) or ""
    end
    function methods:GetSubtext()
        local sub=self[getSubtree](self)
        if sub and sub.description then return sub.description end
        local d=self[getDefinition](self)
        return d and TalentUtil.GetTalentSubtext(d.overrideSubtext,self:GetSpellID()) or nil
    end
    function methods:GetDescription()
        local d=self[getDefinition](self)
        return d and TalentUtil.GetTalentDescription(d.overrideDescription,self:GetSpellID()) or ""
    end
end
names(display,"GetDefinitionInfo","GetEntrySubTreeInfo")
names(choice,"GetSelectedDefinitionInfo","GetSelectedSubTreeInfo")
function base:OnLoad() self:RegisterForDrag("LeftButton") end
function base:OnEnter() if self:ShouldBeVisible() then TalentDisplayMixin.OnEnter(self) end end
function base:OnDragStart()
    local id=self:GetSpellID()
    if id and not C_Spell.IsSpellPassive(id) then C_Spell.PickupSpell(id) end
end
function base:UpdateEntryInfo(skip)
    local old=self.entryInfo
    self.entryInfo=self.entryID~=nil and self:GetTalentFrame():GetAndCacheEntryInfo(self.entryID) or nil
    if old and self.entryID~=nil and old.type~=self.entryInfo.type then
        self:GetTalentFrame():ReleaseAndReinstantiateTalentButton(self)
        return
    end
    self:UpdateEntryContentIDs(skip)
end
function base:SetNodeID(id,skip)
    local old=self.nodeID
    self.nodeID=id
    self:UpdateNodeInfo(skip)
    self:GetTalentFrame():OnButtonNodeIDSet(self,old,id)
end
function base:UpdateNodeInfo(skip)
    local f=self:GetTalentFrame()
    self.nodeInfo=self.nodeID~=nil and f:GetAndCacheNodeInfo(self.nodeID) or nil
    local entry=self.nodeInfo and self.nodeInfo.activeEntry
    self:SetEntryID(entry and entry.entryID or nil,skip)
    self:MarkEdgesDirty()
    f:OnButtonUpdateNodeInfo(self.nodeID)
end
function base:SetAttachedCard(card)
    self.attachedCard=card
    if card then card:Attach(self) end
end
function base:GetAttachedCard() return self.attachedCard end
function base:MarkEdgesDirty()
    local frame=self:GetTalentFrame()
    if frame then frame:MarkEdgesDirty(self) end
end
function base:GetNodeID() return self.nodeID end
function base:GetNodeInfo() return self.nodeInfo end
function base:GetNodeSubTreeID() return self.nodeInfo and self.nodeInfo.subTreeID end
function base:IsSubTreeNode() return self:GetNodeSubTreeID()~=nil end
function base:OnTalentReset() self:ResetDynamic() end
function base:GetSpendText()
    local n=self.nodeInfo
    if not n then return "" end
    local entry=self:GetEntryInfo()
    if entry and entry.type==t.SpendSmallCircle then return "" end
    local selectable=self:IsSelectable()
    if n.ranksPurchased<1 and (n.ranksIncreased or 0)<1 and not selectable then return "" end
    if n.currentRank<=1 and n.maxRanks==1 and self:GetTalentFrame():ShouldHideSingleRankNumbers() then return "" end
    return (n.ranksPurchased>0 or selectable) and tostring(n.currentRank) or ""
end
function base:UpdateSpendText()
    if self.nodeInfo then u.SetSpendText(self,self:GetSpendText()) end
end
function base:FullUpdate()
    local ghost=self.isGhosted
    self.isGhosted=self:IsGhosted()
    TalentDisplayMixin.FullUpdate(self)
    self:UpdateSpendText()
    if ghost and not self.isGhosted then self:MarkEdgesDirty() end
    self:UpdateMouseOverInfo()
    if self.attachedCard then self.attachedCard:Update() end
end
function base:ResetDynamic()
    self:ResetActiveVisuals()
    self:StopGlow()
    self:FullUpdate()
end
function base:ResetAll() self:SetNodeID(nil,true); self:ResetDynamic() end
function base:UpdateVisualState()
    TalentDisplayMixin.UpdateVisualState(self)
    local visual=self:GetVisualState()
    self:UpdateAnimations()
    self.frameLevelOffset=visual==state.Invisible and 0 or 2
    self:GetTalentFrame():UpdateButtonFrameLevel(self)
end
function base:CalculateVisualState()
    if not self:ShouldBeVisible() then return state.Invisible end
    if self:IsRefundInvalid() then return state.RefundInvalid end
    if self:IsDisplayError() then return state.DisplayError end
    if self:IsMaxed() then return state.Maxed end
    if self:IsSelectable() then return state.Selectable end
    if self:HasProgress() then return state.Normal end
    if self:HasIncreasedRanks() then return state.Maxed end
    if self:IsGated() then return state.Gated end
    if self:IsLocked() then return state.Locked end
    return state.Disabled
end
function base:GetTraitCurrenciesCost()
    local cost=self:GetTalentFrame():GetNodeCost(self.nodeID)
    if self:GetEntryInfo() and self.nodeInfo and self.nodeInfo.type==node.Tiered then
        return TalentUtil.CombineCostArrays(cost,self:GetEntryInfo().entryCost)
    end
    return cost
end
function base:IsInDeactivatedSubTree()
    return self.nodeInfo and self.nodeInfo.subTreeID and not self.nodeInfo.subTreeActive
end
function base:ShouldBeVisible()
    return self.nodeInfo~=nil and self.nodeInfo.isVisible and not self:IsInDeactivatedSubTree()
end
function base:IsVisibleAndSelectable() return self:ShouldBeVisible() and self:IsSelectable() end
function base:IsRefundInvalid() return u.GetRefundInvalidInfo(self.nodeInfo) end
function base:HasProgress() return false end
function base:HasIncreasedRanks() return false end
function base:IsMaxed() return false end
function base:IsGated() return not self.nodeInfo or not self.nodeInfo.isAvailable end
function base:IsLocked() return not self.nodeInfo or not self.nodeInfo.meetsEdgeRequirements or self:GetTalentFrame():IsLocked() end
function base:IsDisplayError()
    if not self:HasProgress() then return false end
    return self.nodeInfo and self.nodeInfo.isDisplayError
end
function base:IsCascadeRepurchasable()
    return u.IsCascadeRepurchaseHistoryEnabled() and self.nodeInfo and self.nodeInfo.isCascadeRepurchasable and self:CanAfford()
end
function base:CanCascadeRepurchaseRanks()
    return not self:IsLocked() and not self:IsGated() and self:IsCascadeRepurchasable()
end
function base:HasMassPurchase() return self:GetTalentFrame():HasMassPurchase() end
function base:IsGhosted() return u.IsCascadeRepurchaseHistoryEnabled() and (not self.nodeInfo or self:IsCascadeRepurchasable()) end
function base:CanAfford()
    if not self.nodeID then return false end
    return self:GetTalentFrame():CanAfford(self:GetTraitCurrenciesCost())
end
function base:CanRefundRank()
    local n=self.nodeInfo
    return n and not self:IsInspecting() and not self:GetTalentFrame():IsLocked() and n.canRefundRank and n.ranksPurchased and n.ranksPurchased>0
end
function base:IsSelectable() return not self:IsMaxed() and not self:IsLocked() and self:CanAfford() end
function base:CascadeRepurchaseRanks()
    self:PlaySelectSound()
    self:GetTalentFrame():CascadeRepurchaseRanks(self:GetNodeID())
    self:UpdateMouseOverInfo()
end
function base:ClearCascadeRepurchaseHistory()
    if not u.IsCascadeRepurchaseHistoryEnabled() then return end
    self:PlayDeselectSound()
    self:GetTalentFrame():ClearCascadeRepurchaseHistory()
    self:UpdateMouseOverInfo()
end
function base:PlaySelectSound()
    if self.selectSound then PlaySound(self.selectSound) else self:GetTalentFrame():PlaySelectSoundForButton(self) end
end
function base:PlayDeselectSound()
    if self.deselectSound then PlaySound(self.deselectSound) else self:GetTalentFrame():PlayDeselectSoundForButton(self) end
end
function base:StartGlow()
    local e=self:GetEntryInfo()
    if e and e.type==t.SpendCircle then
        self.circularGlowTexture=self.circularGlowTexture or CreateFrame("Frame",nil,self,"TalentButtonCircularGlowTemplate")
        self.circularGlowTexture:SetFrameLevel(self:GetFrameLevel()-1)
        self.circularGlowTexture:Show()
        GlowEmitterFactory:Hide(self)
    else
        GlowEmitterFactory:Show(self,GlowEmitterMixin.Anims.GreenGlow,26,0,nil,self:GetHeight()+52)
        if self.circularGlowTexture then self.circularGlowTexture:Hide() end
    end
end
function base:StopGlow()
    GlowEmitterFactory:Hide(self)
    if self.circularGlowTexture then self.circularGlowTexture:Hide() end
end
function spend:OnClick(button)
    EventRegistry:TriggerEvent("TalentButton.OnClick",self,button)
    if button=="LeftButton" then
        if IsShiftKeyDown() and self:CanCascadeRepurchaseRanks() then self:CascadeRepurchaseRanks()
        elseif IsControlKeyDown() and self:HasMassPurchase() then self:GetTalentFrame():TryPurchaseToNode(self:GetNodeID())
        elseif IsModifiedClick("CHATLINK") then ChatFrameUtil.InsertLink(C_Spell.GetSpellLink(self:GetSpellID()))
        elseif self:CanPurchaseRank() then self:PurchaseRank() end
    elseif button=="RightButton" then
        if IsControlKeyDown() and self:HasMassPurchase() then self:GetTalentFrame():TryRefundToNode(self:GetNodeID(),self:GetEntryID())
        elseif self:CanRefundRank() then self:RefundRank()
        elseif self:IsGhosted() then self:ClearCascadeRepurchaseHistory() end
    end
end
function spend:Init(...)
    TalentDisplayMixin.Init(self,...)
    self:RegisterForClicks("LeftButtonDown","RightButtonDown")
end
function spend:CanPurchaseRank()
    return self.nodeInfo and not self:IsInspecting() and not self:IsLocked() and self.nodeInfo.canPurchaseRank and self:CanAfford()
end
function spend:PurchaseRank()
    local frame,id=self:GetTalentFrame(),self:GetNodeID()
    if not frame:ShouldShowConfirmation(id) then self:PlaySelectSound() end
    frame:PurchaseRank(id)
    self:UpdateMouseOverInfo()
end
function spend:RefundRank()
    self:PlayDeselectSound()
    self:GetTalentFrame():RefundRank(self:GetNodeID())
    self:UpdateMouseOverInfo()
end
function spend:IsSelectable() return self:CanPurchaseRank() end
function spend:IsMaxed()
    local n=self.nodeInfo
    local rank=n and n.activeRank or 0
    return rank>0 and rank>=n.maxRanks
end
function spend:HasProgress() return self.nodeInfo and self.nodeInfo.activeRank>0 end
function spend:HasIncreasedRanks() return self.nodeInfo and (self.nodeInfo.ranksIncreased or 0)>0 end
function spend:ResetDynamic()
    if self:GetNodeID()~=nil then self:GetTalentFrame():RefundAllRanks(self:GetNodeID()) end
    TalentButtonBaseMixin.ResetDynamic(self)
end
function choice:OnLoad()
    TalentButtonBaseMixin.OnLoad(self)
    self:RegisterForClicks("LeftButtonDown","RightButtonDown","MiddleButtonDown")
end
function choice:OnEnter()
    TalentButtonBaseMixin.OnEnter(self)
    self.isMouseOver=true
    if self:ShouldBeVisible() and self.talentSelections then
        self.timeSinceMouseOver,self.mouseOverTime=0,0
        self:SetScript("OnUpdate",self.OnUpdate)
    end
end
function choice:OnLeave() TalentDisplayMixin.OnLeave(self); self.isMouseOver=false end
function choice:OnUpdate(dt)
    local f=self:GetTalentFrame()
    if not f:IsMouseOverSelections() and not self:IsMouseMotionFocus() then
        self.timeSinceMouseOver=self.timeSinceMouseOver+dt
        if self.timeSinceMouseOver>0 then self:ClearSelections() end
    end
    if self.isMouseOver then
        self.mouseOverTime=self.mouseOverTime+dt
        if self.mouseOverTime>0 and not f:AreSelectionsOpen(self) then self:ShowSelections() end
    end
end
function choice:OnClick(button)
    EventRegistry:TriggerEvent("TalentButton.OnClick",self,button)
    if self:IsInspecting() or self:IsLocked() then return end
    if button=="RightButton" then
        if self:IsGhosted() then self:ClearCascadeRepurchaseHistory() end
        if self.nodeInfo.canRefundRank then
            self:SetSelectedEntryID(nil)
            self:UpdateSelections(not self:IsRefundInvalid(),self:GetSelectedEntryID(),self:GetTraitCurrenciesCost())
        end
    elseif button=="LeftButton" then
        if IsShiftKeyDown() and self:CanCascadeRepurchaseRanks() then self:CascadeRepurchaseRanks()
        elseif IsModifiedClick("CHATLINK") then
            local id=self:GetSpellID()
            if id then ChatFrameUtil.InsertLink(C_Spell.GetSpellLink(id)) end
        end
    end
end
function choice:ShowSelections()
    self:GetTalentFrame():ShowSelections(self,self.talentSelections,self:CanSelectChoice(),self:GetSelectedEntryID(),self:GetTraitCurrenciesCost())
    if self.SearchIcon then self.SearchIcon:SetMouseoverEnabled(false) end
end
function choice:ClearSelections()
    self:GetTalentFrame():HideSelections(self)
    self.timeSinceMouseOver=nil
    self:SetScript("OnUpdate",nil)
    if self.SearchIcon then self.SearchIcon:SetMouseoverEnabled(true) end
end
function choice:UpdateNodeInfo(skip)
    TalentButtonBaseMixin.UpdateNodeInfo(self,true)
    local n=self:GetNodeInfo()
    self.talentSelections=n and n.entryIDs or {}
    if n then self:UpdateSelectedEntryID(n.activeEntry and n.activeEntry.entryID or nil,false) end
    self:UpdateSelections(self:CanSelectChoice(),self:GetSelectedEntryID(),self:GetTraitCurrenciesCost())
    if not skip then self:FullUpdate() end
end
function choice:SetSelection(id,entry,old) self:GetTalentFrame():SetSelection(id,entry,old) end
function choice:UpdateSelections(allow,current,cost) self:GetTalentFrame():UpdateSelections(self,allow,current,cost) end
function choice:CanSelectChoice()
    if self:IsInspecting() or self:IsRefundInvalid() then return false end
    if self:HasSelectedEntryID() then return true end
    if self:IsLocked() or not self:CanAfford() then return false end
    return not not (self.nodeInfo and self.nodeInfo.isAvailable)
end
function choice:IsSelectable() return TalentButtonBaseMixin.IsSelectable(self) and self:CanSelectChoice() end
function choice:HasProgress() return self:HasSelectedEntryID() and self.nodeInfo and self.nodeInfo.activeRank>0 end
function choice:HasIncreasedRanks()
    local n=self.nodeInfo
    if not n then return false end
    local total=0
    for _,id in ipairs(self.talentSelections or {}) do total=total+(n.entryIDToRanksIncreased and n.entryIDToRanksIncreased[id] or 0) end
    return total>0 or (n.ranksIncreased or 0)>0
end
function choice:IsMaxed() return self:HasSelectedEntryID() and spend.IsMaxed(self) end
function choice:IsDisplayError()
    if self:HasSelectedEntryID() then
        local e=self:GetTalentFrame():GetAndCacheEntryInfo(self:GetSelectedEntryID())
        if e and e.isDisplayError then return true end
    end
    return TalentButtonBaseMixin.IsDisplayError(self)
end
function choice:GetSelectedDefinitionInfo() return self.selectedDefinitionInfo end
function choice:GetSelectedSubTreeInfo() return self.selectedSubTreeInfo end
function choice:GetSpellID()
    local d=self:GetSelectedDefinitionInfo()
    return d and d.spellID or nil
end
function choice:CalculateIconTexture() return u.CalculateIconTextureFromInfo(self:GetSelectedDefinitionInfo(),self:GetSelectedSubTreeInfo()) end
local question=[[Interface\Icons\INV_Misc_QuestionMark]]
function choice:UpdateIconTexture()
    if not self.Icon then return end
    if self:HasSelectedEntryID() then TalentDisplayMixin.UpdateIconTexture(self) else self.Icon:SetTexture(question) end
end
function choice:SetSelectedEntryID(id)
    local old=self.selectedEntryID
    if not self:GetTalentFrame():ShouldShowConfirmation() and not self:UpdateSelectedEntryID(id,true) then return end
    if self:GetNodeID() then self:SetSelection(self:GetNodeID(),id,old) end
end
function choice:UpdateSelectedEntryID(id,user)
    if self.selectedEntryID==id then return false end
    if user then
        if id==nil then self:PlayDeselectSound() else self:PlaySelectSound() end
    end
    self.selectedEntryID=id
    if id~=nil then
        local f=self:GetTalentFrame()
        self.selectedDefinitionInfo,self.selectedSubTreeInfo=content(f,f:GetAndCacheEntryInfo(id))
    else self.selectedDefinitionInfo,self.selectedSubTreeInfo=nil,nil end
    self:FullUpdate()
    return true
end
function choice:GetSelectedEntryID() return self.selectedEntryID end
function choice:HasSelectedEntryID() return self.selectedEntryID~=nil end
function choice:ResetDynamic()
    if self:GetNodeID()~=nil then self:SetSelection(self:GetNodeID(),nil,nil) end
    TalentButtonBaseMixin.ResetDynamic(self)
end
local split,expanded={},{}
function split:UpdateIconTexture()
    self.Icon:SetTexture(question)
    self:SetSplitIconShown(false)
    if self:HasSelectedEntryID() then TalentButtonSelectMixin.UpdateIconTexture(self)
    elseif self.talentSelections and #self.talentSelections>1 then
        local f=self:GetTalentFrame()
        for i=1,2 do
            local entry=f:GetAndCacheEntryInfo(self.talentSelections[i])
            if i==2 then self:SetSplitIconShown(true) end
            applyIcon(i==1 and self.Icon or self.Icon2,u.CalculateIconTextureFromInfo(content(f,entry)))
        end
    end
end
function expanded:FullUpdate()
    TalentButtonSelectMixin.FullUpdate(self)
    self:UpdateSelections(self:CanSelectChoice(),self:GetSelectedEntryID(),self:GetTraitCurrenciesCost())
end
function expanded:ShowSelections()
    if self.talentSelections then
        self.SelectionFrame:SetSelectionOptions(self,self.talentSelections,self:CanSelectChoice(),self:GetSelectedEntryID(),self:GetTraitCurrenciesCost())
    end
end
function expanded:UpdateSelections(...) self.SelectionFrame:UpdateSelectionOptions(...) end
local function lockedTooltip(self,tooltip)
    local locked,message=self:GetTalentFrame():IsLocked()
    if locked and message then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddErrorLine(tooltip,message)
    end
end
function display:ShouldShowTooltipInstructions() return not self:IsInspecting() end
function display:ShouldShowTooltipErrors() return not self:IsInspecting() end
function display:AcquireTooltip()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT",0,0)
    if self.tooltipBackdropStyle then SharedTooltip_SetBackdropStyle(GameTooltip,self.tooltipBackdropStyle) end
    return GameTooltip
end
function choice:AcquireTooltip()
    GameTooltip:SetOwner(self,"ANCHOR_NONE")
    GameTooltip:SetPoint("TOPLEFT",self,"TOPRIGHT")
    if self.tooltipBackdropStyle then SharedTooltip_SetBackdropStyle(GameTooltip,self.tooltipBackdropStyle) end
    return GameTooltip
end
function display:SetTooltipInternal(ignore)
    local tooltip=self:AcquireTooltip()
    self:AddTooltipTitle(tooltip)
    EventRegistry:TriggerEvent("TalentDisplay.TooltipHook",self)
    if not ignore then self:AddTooltipInfo(tooltip) end
    self:AddTooltipDescription(tooltip,ignore)
    self:AddTooltipCost(tooltip)
    if self:ShouldShowTooltipInstructions() then self:AddTooltipInstructions(tooltip) end
    if self:ShouldShowTooltipErrors() then self:AddTooltipErrors(tooltip) end
    tooltip:Show()
    EventRegistry:TriggerEvent("TalentDisplay.TooltipCreated",self,tooltip)
end
function display:AddTooltipTitle(tooltip) GameTooltip_SetTitle(tooltip,self:GetName()) end
function display:AddTooltipInfo(tooltip)
    local id=self:GetSpellID()
    if not id then return end
    local override=C_Spell.GetOverrideSpell(id)
    if override==id then return end
    local spell=Spell:CreateFromSpellID(override)
    if spell and not spell:IsSpellDataCached() then
        local closure=era and GenerateClosure or GenerateFlatClosure
        self.overrideSpellLoadCancel=spell:ContinueWithCancelOnSpellLoad(closure(self.SetTooltipInternal,self))
    elseif strcmputf8i(self:GetName(),spell:GetSpellName())~=0 then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddColoredLine(tooltip,TALENT_BUTTON_TOOLTIP_REPLACED_BY_FORMAT:format(spell:GetSpellName()),SPELL_LINK_COLOR)
    end
end
function display:GetTooltipEntryInfoInternal()
    local n=self.nodeInfo
    if not n then return {},0 end
    return {currEntryInfo=n.activeEntry and CopyTable(n.activeEntry),nextEntryInfo=n.nextEntry and CopyTable(n.nextEntry),
        ranksPurchased=n.ranksPurchased},n.ranksIncreased
end
function display:GetTooltipEntryInfo()
    local info,increase=self:GetTooltipEntryInfoInternal()
    if info.currEntryInfo then info.currEntryInfo.rank=info.currEntryInfo.rank+increase end
    if info.nextEntryInfo then info.nextEntryInfo.rank=info.nextEntryInfo.rank+increase end
    return info
end
local colors={}
for _,suffix in ipairs({"Red","Blue","Green","Bronze","Black"}) do
    local subtype=Enum.TraitDefinitionSubType["Dragonflight"..suffix]
    if subtype then colors[subtype]=_G["DRAGONFLIGHT_"..suffix:upper().."_COLOR"] end
end
function display:ShouldShowSubText()
    return (self.definitionInfo and colors[self.definitionInfo.subType])
        or (self.entrySubTreeInfo and self.entrySubTreeInfo.description and self.entrySubTreeInfo~="")
end
function display:AddTooltipDescription(tooltip,blank,skipNext)
    local sub=self:ShouldShowSubText() and self:GetSubtext()
    if sub and sub~="" then
        blank=true
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddColoredLine(tooltip,sub,self.definitionInfo and colors[self.definitionInfo.subType] or DISABLED_FONT_COLOR)
    end
    local info=self:GetTooltipEntryInfo()
    local curr,following=info.currEntryInfo,info.nextEntryInfo
    if curr then
        if not blank then GameTooltip_AddBlankLineToTooltip(tooltip) end
        tooltip:AppendInfo("GetTraitEntry",curr.entryID,curr.rank)
    end
    if not skipNext and following and info.ranksPurchased>0 then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddHighlightLine(tooltip,TALENT_BUTTON_TOOLTIP_NEXT_RANK)
        tooltip:AppendInfo("GetTraitEntry",following.entryID,following.rank)
    end
end
function display:AddTooltipErrors(tooltip)
    self:GetTalentFrame():AddConditionsToTooltip(tooltip,self.entryInfo.conditionIDs,true)
    lockedTooltip(self,tooltip)
end
function base:AddTooltipCost(tooltip)
    if not self:IsMaxed() then self:GetTalentFrame():AddCostToTooltip(tooltip,self:GetTraitCurrenciesCost()) end
end
function base:AddTooltipErrors(tooltip)
    if u.CheckAddRefundInvalidInfo(tooltip,self:IsRefundInvalid()) then return end
    local f=self:GetTalentFrame()
    if era then f:AddConditionsToTooltip(tooltip,self.nodeInfo.conditionIDs,true)
    else f:AddConditionsToTooltip(tooltip,self.nodeInfo.conditionIDs,true,self.nodeInfo.groupIDs) end
    f:AddEdgeRequirementsToTooltip(tooltip,self:GetNodeID(),true)
    lockedTooltip(self,tooltip)
end
choice.AddTooltipErrors=lockedTooltip
local function addRankInfo(self,tooltip,button,current,max,nodeFlags,increased)
    local color=increased and GREEN_FONT_COLOR or HIGHLIGHT_FONT_COLOR
    local rank=color:WrapTextInColorCode(current)
    local hide=FlagsUtil.IsSet(nodeFlags,flags.HideMaxRank)
    local format=hide and TALENT_BUTTON_TOOLTIP_RANK_NO_MAX_FORMAT or TALENT_BUTTON_TOOLTIP_RANK_FORMAT
    GameTooltip_AddHighlightLine(tooltip,format:format(rank,max))
    if increased then
        for _,info in ipairs(C_Traits.GetIncreasedTraitData(button:GetNodeID(),self:GetEntryID())) do
            local r,g,b=C_Item.GetItemQualityColor(info.itemQualityIncreasing)
            local item=CreateColor(r,g,b,1):WrapTextInColorCode(info.itemNameIncreasing)
            GameTooltip_AddColoredLine(tooltip,TALENT_FRAME_INCREASED_RANKS_TEXT:format(info.numPointsIncreased,item),GREEN_FONT_COLOR,true)
        end
    end
    TalentDisplayMixin.AddTooltipInfo(self,tooltip)
end
function spend:AddTooltipInfo(tooltip)
    local n=self.nodeInfo
    addRankInfo(self,tooltip,self,n.currentRank,n.maxRanks,n.flags,self:HasIncreasedRanks())
end
function spend:AddTooltipInstructions(tooltip)
    TalentDisplayMixin.AddTooltipInstructions(self,tooltip)
    local buy,refund,repurchase,ghost=self:CanPurchaseRank(),self:CanRefundRank(),self:CanCascadeRepurchaseRanks(),self:IsGhosted()
    if buy or refund or repurchase or ghost then GameTooltip_AddBlankLineToTooltip(tooltip) end
    if buy then GameTooltip_AddInstructionLine(tooltip,TALENT_BUTTON_TOOLTIP_PURCHASE_INSTRUCTIONS)
    elseif refund then GameTooltip_AddDisabledLine(tooltip,TALENT_BUTTON_TOOLTIP_REFUND_INSTRUCTIONS) end
    if repurchase then GameTooltip_AddColoredLine(tooltip,TALENT_BUTTON_TOOLTIP_REPURCHASE_INSTRUCTIONS,BRIGHTBLUE_FONT_COLOR)
    elseif ghost then GameTooltip_AddColoredLine(tooltip,TALENT_BUTTON_TOOLTIP_CLEAR_REPURCHASE_INSTRUCTIONS,BRIGHTBLUE_FONT_COLOR) end
    if self:HasMassPurchase() then GameTooltip_AddInstructionLine(tooltip,TALENT_BUTTON_TOOLTIP_QUICK_ASSIGN_INSTRUCTIONS) end
end
function split:SetSplitIconShown(shown)
    if self.IconSplitMask then self.IconSplitMask:SetShown(shown) end
    if self.Icon2 then self.Icon2:SetShown(shown) end
end
bind("TalentButtonSplitIconMixin",{SetSplitIconShown=split.SetSplitIconShown})
bind("TalentDisplayMixin",display)
bind("TalentButtonBaseMixin",base)
bind("TalentButtonSpendMixin",spend)
bind("TalentButtonSpendMixin",base)
bind("TalentButtonSplitSelectMixin",split)
bind("TalentButtonSelectExpandedButtonMixin",expanded)
for _,name in ipairs({"TalentButtonSelectMixin","TalentButtonSplitSelectMixin","TalentButtonSelectExpandedButtonMixin"}) do
    local skip={AddTooltipCost=true,OnEnter=name=="TalentButtonSelectExpandedButtonMixin"}
    bind(name,choice,nil,skip)
    bind(name,base,nil,skip)
end

-- Blizzard_SharedTalentSelectionTemplates.lua
local selection,option,art={},{},{}
local mouseEvents={"GLOBAL_MOUSE_DOWN","GLOBAL_MOUSE_UP"}
function selection:OnLoad() self.selectionFrameArray={} end
function selection:OnShow()
    BaseLayoutMixin.OnShow(self)
    if self.dialogStyle then FrameUtil.RegisterFrameForEvents(self,mouseEvents) end
end
function selection:OnHide()
    if self.dialogStyle then FrameUtil.UnregisterFrameForEvents(self,mouseEvents) end
end
function selection:OnEvent(event,button)
    if event=="GLOBAL_MOUSE_DOWN" then FrameUtil.DialogStyleGlobalMouseDown(self,button)
    elseif event=="GLOBAL_MOUSE_UP" and not DoesAncestryIncludeAny(self,GetMouseFoci()) then self:Hide() end
end
function selection:SetTalentFrame(frame) self.talentFrame=frame end
selection.GetTalentFrame=display.GetTalentFrame
function selection:GetBaseButton() return self.baseButton end
function selection:GetSelectionCount() return self.selectionCount end
function selection:GetBaseTraitCurrenciesCost() return self.baseCost end
function selection:SetSelectionOptions(button,ids,allow,current,cost)
    self.baseButton,self.baseCost=button,cost
    local frame=self:GetTalentFrame()
    for _,old in ipairs(self.selectionFrameArray) do frame:ReleaseTalentDisplayFrame(old) end
    self.selectionFrameArray,self.selectionCount={},0
    for i,id in ipairs(ids) do
        self.selectionCount=i
        local entry=frame:GetAndCacheEntryInfo(id)
        local mix=frame:GetSpecializedSelectionChoiceMixin(entry,entry.type) or TalentSelectionChoiceMixin
        local child=frame:AcquireTalentDisplayFrame(entry.type,mix,true)
        child:SetParent(self)
        child:Init(frame)
        child:SetLayoutIndex(i)
        child:SetPoint("CENTER")
        child:SetEntryID(id)
        child:SetSelectionInfo(entry,allow,id==current,i)
        child:Show()
        self.selectionFrameArray[i]=child
    end
    self:Layout()
end
function selection:UpdateSelectionOptions(allow,current,cost)
    self.baseCost=cost
    for i,b in ipairs(self.selectionFrameArray) do
        local id=b:GetEntryID()
        b:SetSelectionInfo(self:GetTalentFrame():GetAndCacheEntryInfo(id),allow,id==current,i)
        b:UpdateSpendText()
    end
end
function selection:UpdateVisualState()
    for _,b in ipairs(self.selectionFrameArray) do b:UpdateVisualState(); b:UpdateSpendText() end
end
function selection:SetSelectedEntryID(id)
    self.baseButton:SetSelectedEntryID(id)
    if self.dialogStyle then self:Hide() end
end
function selection:GetHorizontalSelectionPositionForIndex(i)
    local p=TalentSelectionChoiceFrameMixin.HorizontalSelectionPosition
    if i==1 then return p.OuterLeft end
    if i==self:GetSelectionCount() then return p.OuterRight end
    local col=(i-1)%self.stride+1
    return col==1 and p.OuterLeft or col==self.stride and p.OuterRight or p.Inner
end
function selection:IsDraggingSpell()
    if not IsMouseButtonDown("LeftButton") then return false end
    local kind,_,_,id=GetCursorInfo()
    if kind=="spell" then
        for _,b in ipairs(self.selectionFrameArray) do if b:GetSpellID()==id then return true end end
    end
    return false
end

function option:Init(frame)
    TalentDisplayMixin.Init(self,frame)
    self:RegisterForClicks("LeftButtonDown","RightButtonDown")
    self:RegisterForDrag("LeftButton")
    self:SetScript("OnShow",function() self:UpdateSpendText() end)
end
function option:GetBaseButton()
    local frame=self:GetParent()
    return frame and frame:GetBaseButton() or nil
end
function option:GetNodeInfo()
    local b=self:GetBaseButton()
    return b and b:GetNodeInfo() or nil
end
function option:IsInspecting() return self:GetBaseButton():IsInspecting() end
function option:IsInDeactivatedSubTree() return self:GetBaseButton():IsInDeactivatedSubTree() end
function option:ShouldShowTooltipErrors() return self:GetBaseButton():ShouldShowTooltipErrors() end
function option:GetSpellID()
    local info=self:GetDefinitionInfo()
    return info and info.spellID or nil
end
function option:OnClick(button)
    EventRegistry:TriggerEvent("TalentButton.OnClick",self,button)
    if self:IsInspecting() then return end
    local frame,b=self:GetParent(),self:GetBaseButton()
    if button=="LeftButton" then
        if IsShiftKeyDown() and self:CanCascadeRepurchaseRanks() then
            if b then b:CascadeRepurchaseRanks(); self:UpdateMouseOverInfo() end
        elseif IsModifiedClick("CHATLINK") then
            local link=C_Spell.GetSpellLink(self:GetSpellID())
            ChatFrameUtil.InsertLink(link)
        elseif self:IsChoiceAvailable() then
            if not self.isCurrentSelection then frame:SetSelectedEntryID(self:GetEntryID())
            elseif self:CanPurchaseRank() then self:PurchaseRank(); self:UpdateSpendText() end
        end
    elseif not self:GetTalentFrame():IsLocked() and b then
        if self:IsGhosted() then b:ClearCascadeRepurchaseHistory() end
        local n=b:GetNodeInfo()
        if n and n.canRefundRank then frame:SetSelectedEntryID(nil) end
    end
end
option.OnDragStart=base.OnDragStart
function option:CanPurchaseRank()
    local b=self:GetBaseButton()
    return b.nodeInfo and not b:IsInspecting() and not b:IsLocked() and b.nodeInfo.canPurchaseRank and b:CanAfford()
end
function option:CanRefundRank()
    local b=self:GetBaseButton()
    local n=b.nodeInfo
    return n and not b:IsInspecting() and not b:GetTalentFrame():IsLocked() and n.canRefundRank and n.ranksPurchased and n.ranksPurchased>0
end
function option:PurchaseRank()
    local b=self:GetBaseButton()
    b:PlaySelectSound()
    b:GetTalentFrame():PurchaseRank(b:GetNodeID())
    b:UpdateMouseOverInfo()
end
function option:GetCombinedCost()
    local frame=self:GetParent()
    local entry=frame:GetTalentFrame():GetAndCacheEntryInfo(self:GetEntryID())
    return TalentUtil.CombineCostArrays(frame:GetBaseTraitCurrenciesCost(),entry.entryCost)
end
function option:CanAffordChoice() return self:GetParent():GetTalentFrame():CanAfford(self:GetCombinedCost()) end
function option:IsChoiceAvailable() return self.canSelectChoice and self.entryInfo.isAvailable and not self:GetTalentFrame():IsLocked() end
function option:CanSelectChoice() return self.canSelectChoice end
function option:SetSelectionInfo(entry,allow,current,index)
    self.entryInfo,self.canSelectChoice,self.isCurrentSelection,self.selectionIndex=entry,allow,current,index
    self.isGhosted=self:IsGhosted()
    self:FullUpdate()
end
function option:IsCascadeRepurchasable()
    if not u.IsCascadeRepurchaseHistoryEnabled() then return false end
    local n=self:GetNodeInfo()
    return n and n.isCascadeRepurchasable and n.cascadeRepurchaseEntryID==self:GetEntryID() and self:CanAffordChoice()
end
function option:CanCascadeRepurchaseRanks()
    local b=self:GetBaseButton()
    return not not b and not b:IsLocked() and not b:IsGated() and self:IsCascadeRepurchasable()
end
function option:IsGhosted()
    return u.IsCascadeRepurchaseHistoryEnabled() and (not self:GetNodeInfo() or self:IsCascadeRepurchasable())
end
local function entryIncrease(n,id) return n.entryIDToRanksIncreased and n.entryIDToRanksIncreased[id] end
function option:CalculateSpendText()
    local n=self:GetNodeInfo()
    if self:GetParent():GetTalentFrame():ShouldHideSingleRankNumbers() and not (n and n.maxRanks>1) then return "" end
    if self.isCurrentSelection then return n and tostring(n.currentRank) or "" end
    local extra=n and entryIncrease(n,self:GetEntryID()) or 0
    if extra>0 then return tostring(extra) end
    return self:IsChoiceAvailable() and "0" or ""
end
function option:UpdateSpendText() u.SetSpendText(self,self:CalculateSpendText()) end
function option:CalculateVisualState()
    local b=self:GetParent():GetBaseButton()
    local s=b:GetVisualState()
    if s==state.RefundInvalid then
        if self.isCurrentSelection then return s end
        if b:HasIncreasedRanks() then return state.Maxed end
        if b:IsGated() then return state.Gated end
        if b:IsLocked() then return state.Locked end
        local n=b:GetNodeInfo()
        return n and n.increasedRanks and state.Maxed or state.Disabled
    end
    if self.isCurrentSelection then
        if self.entryInfo.isDisplayError then return state.DisplayError end
        local n=b.nodeInfo
        return n.currentRank-(entryIncrease(n,b:GetEntryID()) or 0)<n.maxRanks and state.Selectable or state.Maxed
    end
    if self:IsInspecting() then return state.Disabled end
    if not self:IsChoiceAvailable() and b:HasIncreasedRanks() then return state.Maxed end
    if s==state.Gated or s==state.Locked then return s end
    return self:IsChoiceAvailable() and state.Selectable or state.Disabled
end
function option:GetTooltipEntryInfoInternal()
    local n=self:GetBaseButton():GetNodeInfo()
    local info,extra=display.GetTooltipEntryInfoInternal({nodeInfo=n})
    if n and (not n.activeEntry or n.activeEntry.entryID~=self.entryID) then
        info.currEntryInfo={entryID=self.entryID,rank=0}
        info.ranksPurchased=0
    end
    return info,n and entryIncrease(n,self.entryID) or extra
end
function option:AddTooltipInfo(tooltip)
    local n=self:GetNodeInfo()
    local extra=entryIncrease(n,self:GetEntryID()) or 0
    addRankInfo(self,tooltip,self:GetBaseButton(),self.isCurrentSelection and (n.currentRank or 0) or extra,self.entryInfo.maxRanks,n.flags,extra>0)
end
function option:AddTooltipCost(tooltip)
    local b=self:GetBaseButton()
    if b and not b:IsMaxed() then self:GetParent():GetTalentFrame():AddCostToTooltip(tooltip,self:GetCombinedCost()) end
end
function option:AddTooltipInstructions(tooltip)
    if self.isCurrentSelection then
        local n=self:GetNodeInfo()
        if not self:GetTalentFrame():IsLocked() and n and n.canRefundRank then
            GameTooltip_AddBlankLineToTooltip(tooltip)
            GameTooltip_AddDisabledLine(tooltip,TALENT_BUTTON_TOOLTIP_REFUND_INSTRUCTIONS)
        end
    elseif self:IsChoiceAvailable() then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddInstructionLine(tooltip,TALENT_BUTTON_TOOLTIP_PURCHASE_INSTRUCTIONS)
    end
    if self:CanCascadeRepurchaseRanks() then
        GameTooltip_AddColoredLine(tooltip,TALENT_BUTTON_TOOLTIP_REPURCHASE_INSTRUCTIONS,BRIGHTBLUE_FONT_COLOR)
    elseif self:IsGhosted() then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddColoredLine(tooltip,TALENT_BUTTON_TOOLTIP_CLEAR_REPURCHASE_INSTRUCTIONS,BRIGHTBLUE_FONT_COLOR)
    end
end
function option:AddTooltipErrors(tooltip)
    local b,f=self:GetBaseButton(),self:GetTalentFrame()
    if self.isCurrentSelection and b and u.CheckAddRefundInvalidInfo(tooltip,b:IsRefundInvalid()) then return end
    if f:AddConditionsToTooltip(tooltip,self.entryInfo.conditionIDs,true) then return end
    if b then
        local n=b:GetNodeInfo()
        if era then
            if f:AddConditionsToTooltip(tooltip,n.conditionIDs,true) then return end
        elseif f:AddConditionsToTooltip(tooltip,n.conditionIDs,true,n.groupIDs) then return end
        if f:AddEdgeRequirementsToTooltip(tooltip,b:GetNodeID(),true) then return end
        lockedTooltip(self,tooltip)
        if not b:IsSelectable() then return end
    end
    local line
    if self.isCurrentSelection then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddDisabledLine(tooltip,TALENT_BUTTON_TOOLTIP_SELECTION_CURRENT_INSTRUCTIONS)
    elseif not self.canSelectChoice then
        line=self:CanAffordChoice() and TALENT_BUTTON_TOOLTIP_SELECTION_ERROR or TALENT_BUTTON_TOOLTIP_SELECTION_COST_ERROR
    elseif not self.entryInfo.isAvailable then line=TALENT_BUTTON_TOOLTIP_SELECTION_CHOICE_ERROR end
    if line then GameTooltip_AddBlankLineToTooltip(tooltip); GameTooltip_AddErrorLine(tooltip,line) end
end
function art:UpdateSearchIcon()
    TalentButtonArtMixin.UpdateSearchIcon(self)
    if self.SearchIcon and self.SearchIcon:IsShown() then
        local pos=self:GetParent():GetHorizontalSelectionPositionForIndex(self.selectionIndex)
        local point=({"TOPLEFT","TOP","TOPRIGHT"})[pos]
        if point then self.SearchIcon:SetPoint("CENTER",self.Icon,point) end
    end
end
function art:ApplyVisualState(value)
    TalentButtonArtMixin.ApplyVisualState(self,value)
    self:UpdateSpendText()
end
bind("TalentSelectionChoiceFrameMixin",selection)
bind("TalentSelectionChoiceMixin",option)
bind("TalentSelectionChoiceArtMixin",art)
bind("TalentSelectionChoiceArtMixin",option)
