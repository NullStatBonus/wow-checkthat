-- Blizzard_SharedTalentUI/Blizzard_TalentButton{Art,TierTrackTemplates}.lua
local st,installed,era=...
local u=rawget(_G,"TalentButtonUtil")
if not u then return end
local s=u.BaseVisualState
-- The circle templates resolve these XML globals before their first visual update.
local sets=rawget(_G,"TalentButtonArtMixin") and TalentButtonArtMixin.ArtSet
if sets and not sets.Circle then
    local prefix="talents-node-circle-"
    sets.Circle={
        iconMask=prefix.."mask",shadow=prefix.."shadow",normal=prefix.."yellow",
        disabled=prefix.."gray",selectable=prefix.."green",maxed=prefix.."yellow",
        refundInvalid=prefix.."red",displayError=prefix.."red",locked=prefix.."locked",
        glow=prefix.."greenglow",ghost=prefix.."ghost",spendFont="SystemFont16_Shadow_ThickOutline",
    }
end
if sets and not sets.LargeCircle then
    local prefix="talents-node-choiceflyout-circle-"
    sets.LargeCircle={
        iconMask="talents-node-circle-mask",shadow=prefix.."shadow",normal=prefix.."gray",
        disabled=prefix.."gray",selectable=prefix.."green",maxed=prefix.."yellow",
        refundInvalid=prefix.."red",displayError=prefix.."red",locked=prefix.."locked",
        glow=prefix.."greenglow",ghost=prefix.."ghost",spendFont="SystemFont22_Shadow_ThickOutline",
    }
end
local function hook() end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_capstonecontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local art,tip,pip,track={},{},{},{}
local function optional(region,key,...)
    if region and region[key] then region[key](region,...) end
end
local function dimmed(v) return v==s.Gated or v==s.Locked or v==s.Disabled end
local function invalid(v) return v==s.RefundInvalid or v==s.DisplayError end
function art:OnLoad()
    self:ApplySize(self:GetSize())
    local a=self.artSet
    for _,key in ipairs({"IconMask","DisabledOverlayMask"}) do
        if a.iconMask then self[key]:SetAtlas(a.iconMask,TextureKitConstants.IgnoreAtlasSize)
        else self[key]:Hide() end
    end
    self.Glow:SetAtlas(a.glow,TextureKitConstants.UseAtlasSize)
    self.Ghost:SetAtlas(a.ghost,TextureKitConstants.UseAtlasSize)
    self.Shadow:SetAtlas(a.shadow,TextureKitConstants.UseAtlasSize)
    self.SpendText:SetFontObject(a.spendFont)
    for _,shadow in ipairs(self.spendTextShadows or {}) do shadow:SetFontObject(a.spendFont) end
end
function art:ApplyVisualState(v)
    optional(self.SpendText,"SetTextColor",u.GetColorForBaseVisualState(v):GetRGB())
    self.Icon:SetVertexColor((invalid(v) and DIM_RED_FONT_COLOR or WHITE_FONT_COLOR):GetRGBA())
    optional(self.DisabledOverlay,"SetAlpha",v==s.Gated and .7 or v==s.RefundInvalid and .3 or .25)
    self.Icon:SetDesaturated(dimmed(v))
    optional(self.DisabledOverlay,"SetShown",v==s.RefundInvalid or dimmed(v))
    if self.SelectableIcon then
        self.SelectableIcon:SetShown(v==s.Selectable and CVarCallbackRegistry:GetCVarValueBool("colorblindMode"))
    end
    self:UpdateStateBorder(v)
end
local function border(self,atlas,v)
    self.StateBorder:SetAtlas(atlas,TextureKitConstants.UseAtlasSize)
    if self.StateBorderHover then
        self.StateBorderHover:SetAtlas(atlas,TextureKitConstants.UseAtlasSize)
        self.StateBorderHover:SetAlpha(u.GetHoverAlphaForVisualStyle(v))
    end
end
if not era then art.SetBorderAtlas=border end
function art:UpdateStateBorder(v)
    local key=v==s.RefundInvalid and "refundInvalid" or v==s.DisplayError and "displayError"
        or v==s.Gated and "locked" or v==s.Selectable and "selectable" or v==s.Maxed and "maxed"
        or dimmed(v) and "disabled" or "normal"
    if era then border(self,self.artSet[key],v) else self:SetBorderAtlas(self.artSet[key],v) end
end
function art:UpdateNonStateVisuals()
    self.Ghost:SetShown(self.isGhosted)
    self:UpdateSearchIcon()
    self:UpdateGlow()
end
function art:SetAndApplySize(w,h)
    local scale=self.buttonSizeScaleOverride or 1
    self:SetSize(w*scale,h*scale)
    self:ApplySize(w*scale,h*scale)
end
function art:ApplySize(w,h)
    for _,a in ipairs(self.sizingAdjustment or {}) do
        local r=self[a.region]
        if r then
            if a.adjust then r:SetSize(w+a.adjust,h+a.adjust) end
            if a.anchorX or a.anchorY then
                local p,to,rp,x,y=r:GetPoint()
                r:SetPoint(p,to,rp,a.anchorX or x,a.anchorY or y)
            end
            r:SetScale(a.scale or self.scaleOverride or 1)
        end
    end
end
function art:GetCircleEdgeDiameterOffset() return u.CircleEdgeDiameterOffset end
local function offset(angle,half,low,high)
    return Lerp(low,high,math.abs((half+angle)%(half*2)-half))
end
function art:GetSquareEdgeDiameterOffset(angle)
    return offset(angle,math.pi/4,u.SquareEdgeMinDiameterOffset,u.SquareEdgeMaxDiameterOffset)
end
function art:GetChoiceEdgeDiameterOffset(angle)
    return offset(angle,math.pi/8,u.ChoiceEdgeMinDiameterOffset,u.ChoiceEdgeMaxDiameterOffset)
end
function art:UpdateSearchIcon()
    if not self.SearchIcon then return end
    self.SearchIcon:SetMatchType(self.matchType)
    if self.matchType then self.SearchIcon:SetFrameLevel(self:GetFrameLevel()+50) end
end
function art:UpdateGlow() optional(self.Glow,"SetShown",self.shouldGlow) end
function art:OnEnterVisuals() optional(self.StateBorderHover,"Show") end
function art:OnLeaveVisuals() optional(self.StateBorderHover,"Hide") end
function art:UpdateColorBlindVisuals(active)
    local v=self:GetVisualState()
    optional(self.SelectableIcon,"SetShown",v==s.Selectable and active)
end
for _,stage in ipairs({"InProgress","Complete"}) do
    local field="purchase"..stage.."Effects"
    art["PlayPurchase"..stage.."Effect"]=function(self,scene,ids)
        self[field]=self:InternalPlayAnimEffects(self[field],scene,ids)
    end
    art["StopPurchase"..stage.."Effect"]=function(self)
        self:InternalStopAnimEffects(self[field])
        self[field]=nil
    end
end
function art:InternalPlayAnimEffects(old,scene,ids)
    if old then self:InternalStopAnimEffects() end -- The client passes no controllers here.
    if ids and ((not self.ShouldBeVisible and self:IsVisible()) or self:ShouldBeVisible()) then
        local scale=self.animEffectScaleMultiplier or self:GetEffectiveScale()/scene:GetEffectiveScale()
        local list={}
        for _,id in ipairs(ids) do list[#list+1]=scene:AddEffect(id,self,self,nil,nil,scale) end
        return list
    end
    return nil
end
function art:InternalStopAnimEffects(list)
    for _,controller in ipairs(list or {}) do optional(controller,"CancelEffect") end
end
function art:ResetActiveVisuals()
    self:StopPurchaseInProgressEffect()
    self:StopPurchaseCompleteEffect()
end
bind("TalentButtonArtMixin",art)
bind("TalentButtonSplitIconMixin",{ApplyVisualState=function(self,v)
    TalentButtonArtMixin.ApplyVisualState(self,v)
    optional(self.Icon2,"SetDesaturation",self.Icon:GetDesaturation())
end})

local function definition(frame,id)
    local entry=frame:GetAndCacheEntryInfo(id)
    return entry and frame:GetAndCacheDefinitionInfo(entry.definitionID)
end
function tip:FormatCapstoneRankStage(text,rank,max,bought)
    local fmt=bought and TALENT_BUTTON_TOOLTIP_CAPSTONE_RANK_STAGE_FORMAT_NORMAL or TALENT_BUTTON_TOOLTIP_CAPSTONE_RANK_STAGE_FORMAT_PREVIEW
    return fmt:format(rank==1 and not bought and 0 or rank,max,text)
end
function tip:StripColorsFromText(text)
    return C_StringUtil.StripHyperlinks(text,false,true,false,true,true)
end
function tip:InitCapstoneEntryTooltipInfo(info,rank,max,bought)
    info.excludeLines={Enum.TooltipDataLineType.SpellPassive}
    info.append=true
    info.linePreCall=function(_,line)
        if not bought then line.leftText=self:StripColorsFromText(line.leftText) end
        line.leftColor=bought and NORMAL_FONT_COLOR or DISABLED_FONT_COLOR
        if max>1 and line.type==Enum.TooltipDataLineType.SpellDescription then
            line.leftText=self:FormatCapstoneRankStage(line.leftText,rank,max,bought)
        end
    end
end
function tip:AddTooltipRankInfo(tooltip,id,rank,max,bought)
    local info=CreateBaseTooltipInfo("GetTraitEntry",id,rank)
    self:InitCapstoneEntryTooltipInfo(info,rank,max,bought)
    tooltip:ProcessInfo(info)
end
function tip:TryAddTooltipPassiveInfo(tooltip,id)
    local def=definition(self:GetTalentFrame(),id)
    if def and C_Spell.IsSpellPassive(def.spellID) then
        GameTooltip_AddHighlightLine(tooltip,SPELL_PASSIVE)
        GameTooltip_AddBlankLineToTooltip(tooltip)
    end
end
function tip:AddTooltipEntryRanks(tooltip,id,spent,max)
    self:AddTooltipRankInfo(tooltip,id,math.max(spent,1),max,spent>=1)
    if spent>0 and spent<max then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddHighlightLine(tooltip,TALENT_BUTTON_TOOLTIP_CAPSTONE_RANK_NEXT_STAGE_PREVIEW_TITLE)
        self:AddTooltipRankInfo(tooltip,id,spent+1,max,false)
    end
end
bind("TalentButtonCapstoneTooltipMixin",tip)

function pip:OnLoad()
    TalentButtonArtMixin.OnLoad(self)
    self:InitializeVisuals()
end
function pip:InitializeVisuals()
    optional(self.Shadow,"Hide")
    optional(self.SelectableIcon,"SetAlpha",0)
end
pip.OnEnterVisuals,pip.OnLeaveVisuals=hook,hook
function pip:CalculateIconTexture() return [[Interface\Icons\UI_LemixGem_White]] end
function pip:CalculateVisualState()
    local v=self:GetParent():GetVisualState()
    if invalid(v) or v==s.Gated then return v end
    return self:CalculateSpendStateForPip().ranksSpent>0 and s.Normal or s.Disabled
end
function pip:CalculateSpendStateForPip()
    local node=self:GetParent():GetNodeInfo()
    if node then
        local target,left=self:GetEntryID(),node.ranksPurchased or 0
        for _,id in ipairs(node.entryIDs) do
            local max=self:GetTalentFrame():GetAndCacheEntryInfo(id).maxRanks
            if id==target then
                return {ranksSpent=math.min(math.max(left,0),max),isActivePip=left>=0 and left<max}
            end
            left=left-max
        end
    end
    return {ranksSpent=0,isActivePip=false}
end
function pip:IsPipInProgress() return self:CalculateSpendStateForPip().isActivePip end
function pip:TrySetPipInProgressTextColor(v)
    if not invalid(v) and self:GetParent():CanAfford() and self:IsPipInProgress() then
        optional(self.SpendText,"SetTextColor",GREEN_FONT_COLOR:GetRGB())
    end
end
function pip:ApplyVisualState(v)
    TalentButtonArtMixin.ApplyVisualState(self,v)
    self:TrySetPipInProgressTextColor(v)
end
function pip:CalculateSpendText()
    local parent=self:GetParent()
    if dimmed(parent:GetVisualState()) then return nil end
    local data=self:CalculateSpendStateForPip()
    return (data.ranksSpent>0 or data.isActivePip and parent:CanPurchaseRank()) and tostring(data.ranksSpent) or nil
end
function pip:UpdateSpendText() u.SetSpendText(self,self:CalculateSpendText()) end
function pip:AddTooltipInfo(tooltip)
    if not self:GetParent():GetNodeInfo() then return end
    self:TryAddTooltipPassiveInfo(tooltip,self:GetEntryID())
    TalentDisplayMixin.AddTooltipInfo(self,tooltip)
end
function pip:AddTooltipDescription(tooltip)
    local text=self:ShouldShowSubText() and self:GetSubtext()
    if text and text~="" then
        GameTooltip_AddBlankLineToTooltip(tooltip)
        GameTooltip_AddColoredLine(tooltip,text,self.definitionInfo and SubTypeToColor[self.definitionInfo.subType] or DISABLED_FONT_COLOR)
    end
    local id=self:GetEntryID()
    local entry=self:GetTalentFrame():GetAndCacheEntryInfo(id)
    self:AddTooltipEntryRanks(tooltip,id,self:CalculateSpendStateForPip().ranksSpent,entry and entry.maxRanks or 0)
end
bind("TalentButtonCapstonePipMixin",pip)

function track:OnLoad()
    TalentButtonSpendMixin.OnLoad(self)
    self.trackPipArray={}
    self:InitializeVisuals()
end
function track:OnRelease()
    self:ReleaseTrackPips()
    TalentDisplayMixin.OnRelease(self)
end
function track:OnEnter()
    self:LoadPipSpellsAndShowTooltip()
    self:OnEnterVisuals()
end
function track:GetPipSpellIDs()
    local node,ids=self:GetNodeInfo(),{}
    if not node or not node.entryIDs then return ids end
    local frame=self:GetTalentFrame()
    for _,id in ipairs(node.entryIDs) do
        local def=definition(frame,id)
        if def and def.spellID then ids[#ids+1]=def.spellID end
    end
    return ids
end
function track:OnHide()
    if self.spellContinuableContainer then self.spellContinuableContainer:Cancel() end
end
function track:LoadPipSpellsAndShowTooltip()
    track.OnHide(self)
    local container=ContinuableContainer:Create()
    self.spellContinuableContainer=container
    for _,id in ipairs(self:GetPipSpellIDs()) do
        local spell=Spell:CreateFromSpellID(id)
        if not spell:IsSpellEmpty() then container:AddContinuable(spell) end
    end
    container:ContinueOnLoad(function() if self:IsMouseOver() then self:SetTooltipInternal() end end)
end
function track:InitializeVisuals()
    optional(self.SelectableIcon,"SetAlpha",0)
    optional(self.SpendText,"Hide")
    for _,shadow in ipairs(self.spendTextShadows or {}) do shadow:Hide() end
    optional(self.Shadow,"Hide")
end
function track:FullUpdate()
    TalentButtonSpendMixin.FullUpdate(self)
    self:UpdateTrack()
end
function track:CalculateIconTexture()
    local node,def=self:GetNodeInfo(),self.definitionInfo
    if node then def=definition(self:GetTalentFrame(),node.entryIDs[1]) end
    return u.CalculateIconTextureFromInfo(def)
end
function track:IsMaxed()
    local node=self:GetNodeInfo()
    return node and node.ranksPurchased>0 and node.ranksPurchased>=node.totalMaxRanks or false
end
function track:HasProgressPastFirstPip()
    local node=self:GetNodeInfo()
    if not node or not node.entryIDs or #node.entryIDs<=1 then return false end
    local first=self:GetTalentFrame():GetAndCacheEntryInfo(node.entryIDs[1])
    return first and node.ranksPurchased>first.maxRanks or false
end
function track:GetProgressBarAtlas()
    local prefix=self.Track.trackType=="Round" and "talents-node-apex-bar-" or "talents-node-apex-active-bar-"
    return prefix..(self:IsMaxed() and "full" or self:HasProgressPastFirstPip() and "half" or "base")
end
function track:UpdateProgressBar()
    self.Track.ProgressBar:SetAtlas(self:GetProgressBarAtlas(),TextureKitConstants.UseAtlasSize)
end
function track:ReleaseTrackPips()
    local frame=self:GetTalentFrame()
    for _,p in ipairs(self.trackPipArray) do frame:ReleaseTalentDisplayFrame(p) end
    self.trackPipArray={}
end
function track:GetCapstonePipMixin() return TalentButtonCapstonePipMixin end
function track:AcquirePipFrame(frame,kind)
    local p,new=frame:AcquireTalentDisplayFrame(kind,self:GetCapstonePipMixin())
    return p,new
end
local anchors={
    Round={{"BOTTOMLEFT","BOTTOMLEFT",-8,10},{"CENTER","BOTTOM",0,4},{"BOTTOMRIGHT","BOTTOMRIGHT",8,10}},
    Line={{"CENTER","LEFT",0,0},{"CENTER","CENTER",0,0},{"CENTER","RIGHT",0,0}},
}
function track:UpdateTrack()
    self:UpdateProgressBar()
    self:ReleaseTrackPips()
    local frame,node=self:GetTalentFrame(),self:GetNodeInfo()
    if not node then return end
    for i,id in ipairs(node.entryIDs) do
        local p=self:AcquirePipFrame(frame,Enum.TraitNodeEntryType.SpendCapstoneCircle)
        p:SetParent(self)
        p:Init(frame)
        p:SetEntryID(id)
        p:SetLayoutIndex(i)
        p:UpdateVisualState()
        p:UpdateSpendText()
        local a=anchors[self.Track.trackType][i]
        if a then
            p:SetPoint(a[1],self.Track.ProgressBar,a[2],a[3],a[4])
            p:Show()
        end
        self.trackPipArray[#self.trackPipArray+1]=p
    end
end
function track:AddTooltipTitle(tooltip)
    local name,node=self:GetName(),self:GetNodeInfo()
    if node and node.totalMaxRanks>0 then
        name=TALENT_BUTTON_TOOLTIP_CAPSTONE_TRACK_TITLE_FORMAT:format(name,node.currentRank,node.totalMaxRanks)
    end
    GameTooltip_SetTitle(tooltip,name)
    if node and node.entryIDs then self:TryAddTooltipPassiveInfo(tooltip,node.entryIDs[1]) end
end
function track:AddTooltipInfo(tooltip) TalentDisplayMixin.AddTooltipInfo(self,tooltip) end
function track:AddTooltipDescription(tooltip)
    local node=self:GetNodeInfo()
    if not node then
        TalentDisplayMixin.AddTooltipDescription(self,tooltip)
        return
    end
    local frame,left=self:GetTalentFrame(),node.ranksPurchased or 0
    for i,id in ipairs(node.entryIDs) do
        local entry=frame:GetAndCacheEntryInfo(id)
        local max=entry and entry.maxRanks or 0
        if i>1 then GameTooltip_AddBlankLineToTooltip(tooltip) end
        GameTooltip_AddHighlightLine(tooltip,TOOLTIP_TALENT_RANK_CAPSTONE:format(i))
        self:AddTooltipEntryRanks(tooltip,id,math.min(left,max),max)
        left=math.max(left-max,0)
    end
end
function track:CanPurchaseAnyRanksInCapstone()
    return self.nodeInfo and not self:IsInspecting() and not self:IsLocked() and self.nodeInfo.canPurchaseRank
end
function track:AddTooltipErrors(tooltip)
    if not self:CanPurchaseAnyRanksInCapstone() then TalentButtonBaseMixin.AddTooltipErrors(self,tooltip) end
end
function track:AddTooltipInstructions(tooltip)
    local buy,refund,again,ghost=self:CanPurchaseRank(),self:CanRefundRank(),self:CanCascadeRepurchaseRanks(),self:IsGhosted()
    if buy or refund or again or ghost then GameTooltip_AddBlankLineToTooltip(tooltip) end
    if buy then GameTooltip_AddInstructionLine(tooltip,TALENT_BUTTON_TOOLTIP_PURCHASE_INSTRUCTIONS) end
    if refund then GameTooltip_AddDisabledLine(tooltip,TALENT_BUTTON_TOOLTIP_REFUND_INSTRUCTIONS) end
    if again or ghost then
        local text=again and TALENT_BUTTON_TOOLTIP_REPURCHASE_INSTRUCTIONS or TALENT_BUTTON_TOOLTIP_CLEAR_REPURCHASE_INSTRUCTIONS
        GameTooltip_AddColoredLine(tooltip,text,BRIGHTBLUE_FONT_COLOR)
    end
    if self:HasMassPurchase() then GameTooltip_AddInstructionLine(tooltip,TALENT_BUTTON_TOOLTIP_QUICK_ASSIGN_INSTRUCTIONS) end
end
bind("TalentButtonCapstoneWithTrackMixin",track)
