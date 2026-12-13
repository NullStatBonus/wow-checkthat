-- Forever Blizzard_SharedMapDataProviders/VignetteDataProvider.lua
local st,installed,era=...
if era or not rawget(_G,"VignettePinBaseMixin") then return end
local function bind(name,methods)
    local mixin=rawget(_G,name)
    if not mixin then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and mixin[key]==st.generated[path] then
            mixin[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_vignettepins.lua"
            installed[#installed+1]=path
        end
    end
end

local track={}
function track:GetSuperTrackAccessorAPIName() return "GetSuperTrackedVignette" end
function track:GetSuperTrackMutatorAPIName() return "SetSuperTrackedVignette" end
function track:GetSuperTrackData() return self.vignetteGUID end
function track:DoesSuperTrackDataMatch(id)
    local guid=self:GetSuperTrackData()
    return guid and guid==id or false
end
bind("SuperTrackableVignettePinMixin",track)

local pin={}
function pin:OnLoad() self:SetScalingLimits(1,1,1.2) end
function pin:OnAcquired(guid,info,index)
    SuperTrackablePinMixin.OnAcquired(self,info,index)
    self.dataProvider,self.vignetteGUID,self.name=info.dataProvider,guid,info.name
    self.hasTooltip=info.hasTooltip or info.type==Enum.VignetteType.PvPBounty
    self.isUnique,self.vignetteID=info.isUnique,info.vignetteID
    self.tooltipWidgetSet,self.iconWidgetSet=info.tooltipWidgetSet,info.iconWidgetSet
    self.vignetteInfo=info
    self:EnableMouseMotion(self.hasTooltip)
    self:ApplyTextures()
    self:UpdateFogOfWar(info)
    self:ApplyCurrentAlpha()
    self:UpdatePosition()
    self:UpdateSupertrackedHighlight()
    self:AddIconWidgets()
    self:SetFrameLevelType(index)
end
function pin:ApplyTextures()
    local atlas=self.vignetteInfo.atlasName
    self.Texture:SetAtlas(atlas,true)
    self.HighlightTexture:SetAtlas(atlas,true)
    local w,h=self.Texture:GetSize()
    self.HighlightTexture:SetSize(w,h)
    self:SetSize(w,h)
end
function pin:UpdateFogOfWar(info)
    self.Texture:SetDesaturation(info.inFogOfWar and 1 or 0)
    self.Texture:SetAlpha(info.inFogOfWar and .55 or 1)
    self.HighlightTexture:SetDesaturation(info.inFogOfWar and 1 or .75)
end
function pin:SetFrameLevelType(index) self:UseFrameLevelType("PIN_FRAME_LEVEL_VIGNETTE",index) end
function pin:IsUnique() return self.isUnique end
function pin:GetVignetteGUID() return self.vignetteGUID end
function pin:GetVignetteID() return self.vignetteID end
function pin:GetObjectGUID() return self.vignetteInfo.objectGUID end
function pin:GetVignetteType() return self.vignetteInfo.type end
function pin:GetVignetteName() return self.name end
function pin:GetRewardQuestID()
    local id=self.vignetteInfo.rewardQuestID
    if id and id>0 then return id end
    return nil
end
local function position(self)
    return C_VignetteInfo.GetVignettePosition(self.vignetteGUID,self:GetMap():GetMapID())
end
function pin:OnCanvasScaleChanged()
    if not position(self) then return end
    self:ApplyCurrentScale()
    local shown
    if self:IsUnique() then shown=self:IsShown() end
    self:ApplyCurrentAlpha()
    if shown~=nil then self:SetShown(shown) end
end
function pin:UpdatePosition(best)
    local pos=position(self)
    if pos then self:SetPosition(pos:GetXY()) end
    self:SetShown(pos~=nil and self:GetAlpha()>.05 and (not self:IsUnique() or best))
end
function pin:Remove() self:GetMap():RemovePin(self) end
function pin:ShouldUseForcedHighlightType()
    return self.dataProvider.forcedPinHighlightType and self:GetVignetteType()==Enum.VignetteType.Normal
end
function pin:GetHighlightType()
    if self:ShouldUseForcedHighlightType() then return self.dataProvider.forcedPinHighlightType end
    if self:GetVignetteType()==Enum.VignetteType.Treasure and QuestSuperTracking_ShouldHighlightTreasures(self:GetMap():GetMapID()) then
        return MapPinHighlightType.SupertrackedHighlight
    end
    local id=self:GetRewardQuestID()
    if id then
        local _,faction,kind=self.dataProvider:GetBountyInfo()
        if kind==BountyFrameType.ActivityTracker then
            local _,task=C_TaskQuest.GetQuestInfoByQuestID(id)
            if (task and task==faction) or C_QuestLog.DoesQuestAwardReputationWithFaction(id,faction) then
                return MapPinHighlightType.SupertrackedHighlight
            end
        end
    end
    return MapPinHighlightType.None
end
function pin:GetPinHighlightTexture() return self.Texture end
function pin:UpdateSupertrackedHighlight()
    MapPinHighlight_CheckHighlightPin(self:GetHighlightType(),self,self:GetPinHighlightTexture())
end
function pin:GetRemainingHealthPercentage() return C_VignetteInfo.GetHealthPercent(self:GetVignetteGUID()) end
function pin:GetRecommendedGroupSize() return C_VignetteInfo.GetRecommendedGroupSize(self:GetVignetteGUID()) end
function pin:GetRemainingHealthPercentageString()
    local health=self:GetRemainingHealthPercentage()
    return health and FormatPercentage(health,true) or ""
end
function pin:GetRecommendedGroupSizeString()
    local low,high=self:GetRecommendedGroupSize()
    if low and low>1 and high and high>1 then
        if low==high then return VIGNETTE_SUGGESTED_GROUP_NUM:format(low) end
        return VIGNETTE_SUGGESTED_GROUP_NUM_RANGE:format(low,high)
    end
end
function pin:GetObjectiveString()
    local kind=self.vignetteInfo.objectiveType
    local fmt
    if kind==Enum.VignetteObjectiveType.Defeat then fmt=TOOLTIP_VIGNETTE_OBJECTIVE_DEFEAT
    elseif kind==Enum.VignetteObjectiveType.DefeatShowRemainingHealth then fmt=TOOLTIP_VIGNETTE_OBJECTIVE_DEFEAT_SHOW_HEALTH end
    if fmt then return fmt:format(self:GetVignetteName(),self:GetRemainingHealthPercentageString()) end
end
function pin:DisplayNormalTooltip()
    local name=self:GetVignetteName()
    if name=="" then return false end
    GameTooltip_SetTitle(GameTooltip,name)
    local group=self:GetRecommendedGroupSizeString()
    if group then GameTooltip_AddInstructionLine(GameTooltip,group) end
    local objective=self:GetObjectiveString()
    if objective then GameTooltip_AddHighlightLine(GameTooltip,objective,false) end
    return true
end
function pin:DisplayPvpBountyTooltip()
    local player=PlayerLocation:CreateFromGUID(self:GetObjectGUID())
    local class=select(3,C_PlayerInfo.GetClass(player))
    local race,name=C_PlayerInfo.GetRace(player),C_PlayerInfo.GetName(player)
    if not (race and class and name) then return false end
    local info=C_CreatureInfo.GetClassInfo(class)
    local faction=C_CreatureInfo.GetFactionInfo(race)
    GameTooltip_SetTitle(GameTooltip,name,GetClassColorObj(info.classFile))
    GameTooltip_AddColoredLine(GameTooltip,faction.name,GetFactionColor(faction.groupTag))
    local id=self:GetRewardQuestID()
    if id then GameTooltip_AddQuestRewardsToTooltip(GameTooltip,id,TOOLTIP_QUEST_REWARDS_STYLE_PVP_BOUNTY) end
    return true
end
function pin:DisplayTorghastTooltip()
    SharedTooltip_SetBackdropStyle(GameTooltip,GAME_TOOLTIP_BACKDROP_STYLE_RUNEFORGE_LEGENDARY)
    return self:DisplayNormalTooltip()
end
function pin:OnMouseEnter()
    if self.hasTooltip then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        self.UpdateTooltip=self.OnMouseEnter
        local kind,types=self:GetVignetteType(),Enum.VignetteType
        local title,waiting,overflow=false,false
        if kind==types.Normal or kind==types.Treasure then title=self:DisplayNormalTooltip()
        elseif kind==types.PvPBounty then
            title=self:DisplayPvpBountyTooltip()
            waiting=not title
        elseif kind==types.Torghast then title=self:DisplayTorghastTooltip() end
        if waiting then GameTooltip_SetTitle(GameTooltip,RETRIEVING_DATA)
        elseif self.tooltipWidgetSet then
            overflow=GameTooltip_AddWidgetSet(GameTooltip,self.tooltipWidgetSet,title and self.vignetteInfo.addPaddingAboveTooltipWidgets and 10)
        end
        GameTooltip:Show()
        if overflow then GameTooltip:SetPadding(0,-overflow) end
    end
    self:OnLegendPinMouseEnter()
end
function pin:OnMouseLeave()
    GameTooltip:Hide()
    self:OnLegendPinMouseLeave()
end
bind("VignettePinBaseMixin",pin)
bind("VignettePinPOIButtonMixin",{OnAcquired=function(self,guid,info,index)
    self:SetVignette(guid)
    self:SetMapPinInfo(info.mapPin)
    VignettePinBaseMixin.OnAcquired(self,guid,info,index)
end})

local flight={}
function flight:OnLoad()
    for _,texture in ipairs(self.Textures) do
        local _,_,_,x,y=texture:GetPoint(1)
        local w,h=texture:GetSize()
        texture.rotationVector=CreateVector2D(.5-x/w,.5-y/h)
    end
    self.Anim:Play()
    VignettePinMixin.OnLoad(self)
end
function flight:SetFrameLevelType() self:UseFrameLevelTypeFromRangeTop("PIN_FRAME_LEVEL_VIGNETTE") end
function flight:UpdatePosition()
    local pos,facing=position(self)
    if pos then
        self:SetPosition(pos:GetXY())
        if facing then
            for _,texture in ipairs(self.Textures) do texture:SetRotation(facing,texture.rotationVector) end
        end
    end
    self:SetShown(pos~=nil)
end
function flight:Remove() self:Hide() end
function flight:UpdateSuperTrackTextureAnchors()
    if not self:IsSuperTracked() or self.isAnchored then return end
    self.isAnchored=true
    self.SuperTrackGlow:ClearAllPoints()
    self.SuperTrackGlow:SetPoint("TOPLEFT",self,"TOPLEFT",-50,50)
    self.SuperTrackGlow:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",50,-50)
    self.SuperTrackMarker:ClearAllPoints()
    self.SuperTrackMarker:SetPoint("CENTER",self,"BOTTOMRIGHT",0,-15)
end
bind("FyrakkFlightVignettePinMixin",flight)
