-- Blizzard_SharedMapDataProviders/VignetteDataProvider.lua
local st,installed,era=...
if not rawget(_G,"VignetteDataProviderMixin") then return end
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

local provider={}
local template,button="VignettePinTemplate","VignettePinPOIButtonTemplate"
function provider:GetPinTemplates()
    self.pinTemplates=self.pinTemplates or {template,button}
    return self.pinTemplates
end
function provider:GetDefaultPinTemplate() return template end
function provider:GetPinTemplate(info) return info.mapPin and button or self:GetDefaultPinTemplate() end
function provider:OnAdded(map)
    MapCanvasDataProviderMixin.OnAdded(self,map)
    if not era then
        map:RegisterCallback("SetBounty",self.SetBounty,self)
        map:RegisterCallback("HighlightMapPins.Vignettes",self.ForceHighlightVignettePins,self)
    end
    self:InitializeAllTrackingTables()
    if not era then map:SetPinTemplateType(button,"Button") end
end
function provider:OnRemoved(map)
    self:GetMap():UnregisterCallback("SetBounty",self)
    self:GetMap():UnregisterCallback("HighlightMapPins.Vignettes",self)
    MapCanvasDataProviderMixin.OnRemoved(self,map)
end
function provider:SetBounty(quest,faction,kind)
    if faction==self.bountyFactionID then return end
    self.bountyQuestID,self.bountyFactionID,self.bountyFrameType=quest,faction,kind
    if self:GetMap() then self:RefreshAllData() end
end
function provider:GetBountyInfo() return self.bountyQuestID,self.bountyFactionID,self.bountyFrameType end
function provider:ForceHighlightVignettePins(kind)
    if self.forcedPinHighlightType==kind then return end
    self.forcedPinHighlightType=kind
    self:OnSuperTrackingChanged()
end
function provider:OnSuperTrackingChanged()
    for _,key in ipairs(self:GetPinTemplates()) do
        for pin in self:GetMap():EnumeratePinsByTemplate(key) do pin:UpdateSupertrackedHighlight() end
    end
end
function provider:OnShow()
    self:RegisterEvent("VIGNETTES_UPDATED")
    if not era then EventRegistry:RegisterCallback("Supertracking.OnChanged",self.OnSuperTrackingChanged,self) end
    self.ticker=C_Timer.NewTicker(0,function() self:UpdatePinPositions() end)
end
function provider:OnHide()
    self:UnregisterEvent("VIGNETTES_UPDATED")
    if not era then EventRegistry:UnregisterCallback("Supertracking.OnChanged",self) end
    if self.ticker then self.ticker:Cancel() self.ticker=nil end
end
function provider:OnEvent(event)
    if event=="VIGNETTES_UPDATED" then self:RefreshAllData() end
end
function provider:InitializeAllTrackingTables()
    self.vignetteGuidsToPins,self.uniqueVignettesGUIDs,self.uniqueVignettesPins={},{},{}
end
function provider:RemoveAllData()
    if era then self:GetMap():RemoveAllPinsByTemplate(template)
    else
        for _,key in ipairs(self:GetPinTemplates()) do self:GetMap():RemoveAllPinsByTemplate(key) end
        if self.fyrakkFlightPin then self.fyrakkFlightPin:Remove() end
    end
    self:InitializeAllTrackingTables()
end
function provider:AddUniquePin(pin)
    local id=pin:GetVignetteID()
    local pins,ids=self.uniqueVignettesPins,self.uniqueVignettesGUIDs
    if not ids[id] then ids[id],pins[id]={},{} end
    table.insert(ids[id],pin:GetVignetteGUID())
    table.insert(pins[id],pin)
end
function provider:RemoveUniquePin(pin)
    local id=pin:GetVignetteID()
    local pins,ids=self.uniqueVignettesPins,self.uniqueVignettesGUIDs
    for i,other in ipairs(pins[id] or {}) do
        if other==pin then
            table.remove(pins[id],i)
            if #pins[id]==0 then pins[id],ids[id]=nil,nil else table.remove(ids[id],i) end
            return
        end
    end
end
function provider:GetPin(guid,info)
    local map=self:GetMap()
    if info.type==Enum.VignetteType.FyrakkFlight then
        if self.fyrakkFlightPin then self.fyrakkFlightPin:OnAcquired(guid,info)
        else self.fyrakkFlightPin=map:AcquirePin("FyrakkFlightVignettePinTemplate",guid,info) end
        return self.fyrakkFlightPin
    end
    local key=self:GetPinTemplate(info)
    return map:AcquirePin(key,guid,info,map:GetNumActivePinsByTemplate(self:GetDefaultPinTemplate())+1)
end
function provider:ShouldShowVignette(info) return info and info.onWorldMap end
function provider:OnMapChanged() self:RefreshAllData() end
function provider:RefreshAllData()
    local map=self:GetMap()
    if not era and FlagsUtil.IsSet(C_Map.GetMapInfo(map:GetMapID()).flags,Enum.UIMapFlag.HideVignettes) then
        self:RemoveAllData()
        return
    end
    local pending={}
    for guid,pin in pairs(self.vignetteGuidsToPins) do pending[guid]=pin end
    local ids=C_VignetteInfo.GetVignettes()
    if era then map:GetMapID() end
    for _,guid in ipairs(ids) do
        local info=C_VignetteInfo.GetVignetteInfo(guid)
        if (era and info and info.onWorldMap) or (not era and self:ShouldShowVignette(info)) then
            local pin=pending[guid]
            if pin then
                pending[guid]=nil
                pin:UpdateFogOfWar(info)
                if not era then pin:UpdateSupertrackedHighlight() end
            else
                if era then pin=map:AcquirePin(template,guid,info)
                else info.dataProvider=self pin=self:GetPin(guid,info) end
                self.vignetteGuidsToPins[guid]=pin
                if pin:IsUnique() then self:AddUniquePin(pin) end
            end
        end
    end
    for guid,pin in pairs(pending) do
        if pin:IsUnique() then self:RemoveUniquePin(pin) end
        if era then map:RemovePin(pin) else pin:Remove() end
        self.vignetteGuidsToPins[guid]=nil
    end
end
function provider:UpdatePinPositions()
    for _,pin in pairs(self.vignetteGuidsToPins) do
        if not pin:IsUnique() then pin:UpdatePosition() end
    end
    for id,list in pairs(self.uniqueVignettesGUIDs) do
        local best=C_VignetteInfo.FindBestUniqueVignette(list)
        for i,pin in ipairs(self.uniqueVignettesPins[id]) do pin:UpdatePosition(i==best) end
    end
end
if era then provider.OnRemoved=nil end -- Era inherits the canvas removal handler.
bind("VignetteDataProviderMixin",provider)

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
    local tip=era and WorldMapTooltip or GameTooltip
    GameTooltip_SetTitle(tip,name,GetClassColorObj(info.classFile))
    GameTooltip_AddColoredLine(tip,faction.name,GetFactionColor(faction.groupTag))
    local id=self:GetRewardQuestID()
    if era or id then GameTooltip_AddQuestRewardsToTooltip(tip,id,TOOLTIP_QUEST_REWARDS_STYLE_PVP_BOUNTY) end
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
if era then
    function pin:OnAcquired(guid,info)
        self.vignetteGUID,self.name=guid,info.name
        self.hasTooltip=info.hasTooltip or info.type==Enum.VignetteType.PvpBounty
        self.isUnique,self.vignetteID=info.isUnique,info.vignetteID
        self:EnableMouse(self.hasTooltip)
        self.vignetteInfo=info
        self.Texture:SetAtlas(info.atlasName,true)
        self.HighlightTexture:SetAtlas(info.atlasName,true)
        local w,h=self.Texture:GetSize()
        self.HighlightTexture:SetSize(w,h)
        self:UpdateFogOfWar(info)
        self:SetSize(w,h)
        self.ShowAnim:Play()
        self:UpdatePosition()
        self:UseFrameLevelType("PIN_FRAME_LEVEL_VIGNETTE",self:GetMap():GetNumActivePinsByTemplate(template))
    end
    function pin:OnReleased() self.ShowAnim:Stop() end
    function pin:GetRewardQuestID() return self.vignetteInfo.rewardQuestID end
    function pin:UpdatePosition(best)
        if self:IsUnique() and not best then self:Hide() return end
        local pos=position(self)
        if pos then self:SetPosition(pos:GetXY()) self:Show() else self:Hide() end
    end
    function pin:DisplayNormalTooltip()
        GameTooltip_SetTitle(WorldMapTooltip,self:GetVignetteName())
        return true
    end
    function pin:OnMouseEnter()
        if not self.hasTooltip then return end
        WorldMapTooltip:SetOwner(self,"ANCHOR_RIGHT")
        self.UpdateTooltip=self.OnMouseEnter
        local kind,valid=self:GetVignetteType()
        if kind==Enum.VignetteType.Normal then valid=self:DisplayNormalTooltip()
        elseif kind==Enum.VignetteType.PvpBounty then valid=self:DisplayPvpBountyTooltip() end
        if not valid then GameTooltip_SetTitle(WorldMapTooltip,RETRIEVING_DATA) end
        WorldMapTooltip:Show()
    end
    function pin:OnMouseLeave() WorldMapTooltip:Hide() end
    pin.OnCanvasScaleChanged=nil -- Era uses the base pin scale handler.
    bind("VignettePinMixin",pin)
    return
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
