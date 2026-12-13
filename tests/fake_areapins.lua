-- Blizzard_SharedMapDataProviders/AreaPOIDataProvider.lua. The pin template
-- also inherits the client's base POI, legend and supertracking methods.
local st,installed,era=...
if not rawget(_G,"AreaPOIPinMixin") then return end
local pin={CreateSubPin=BaseMapPoiPinMixin.CreateSubPin}
if era then
    function pin:OnAcquired(info)
        BaseMapPoiPinMixin.OnAcquired(self,info)
        self.areaPoiID=info.areaPoiID
    end
    function pin:TryShowTooltip()
        local description=self.description
        local described=description and #description>0
        local timed=C_AreaPoiInfo.IsAreaPOITimed(self.areaPoiID)
        if not described and not timed and self.tooltipWidgetSet==nil then return false end
        GameTooltip:SetOwner(self,"ANCHOR_BOTTOMRIGHT")
        GameTooltip_SetTitle(GameTooltip,self.name,HIGHLIGHT_FONT_COLOR)
        if described then GameTooltip_AddNormalLine(GameTooltip,description) end
        if timed then
            local minutes=C_AreaPoiInfo.GetAreaPOITimeLeft(self.areaPoiID)
            if minutes then GameTooltip_AddNormalLine(GameTooltip,BONUS_OBJECTIVE_TIME_LEFT:format(SecondsToTime(minutes*60))) end
        end
        if self.tooltipWidgetSet~=nil then GameTooltip_AddWidgetSet(GameTooltip,self.tooltipWidgetSet) end
        GameTooltip:Show()
        return true
    end
    function pin:OnMouseEnter()
        if not self.name or #self.name==0 then return end
        self.UpdateTooltip=function() self:OnMouseEnter() end
        if not self:TryShowTooltip() then self:GetMap():TriggerEvent("SetAreaLabel",MAP_AREA_LABEL_TYPE.POI,self.name,self.description) end
    end
    function pin:OnMouseLeave()
        self:GetMap():TriggerEvent("ClearAreaLabel",MAP_AREA_LABEL_TYPE.POI)
        GameTooltip:Hide()
    end
else
    local vault={}
    function vault:IsClickAction(button) return button=="RightButton" end
    function vault:OnMouseClickAction(button)
        if self:IsClickAction(button) then WeeklyRewards_ShowUI() return true end
    end
    local handlers={OribosGreatVault=vault}
    local params={backgroundPadding=20}
    function pin:GetCustomMouseHandler() return self.textureKit and handlers[self.textureKit] end
    function pin:UpdateCustomMouseHandlers() self.customOnClickHandler=self:GetCustomMouseHandler() end
    function pin:ShouldMouseButtonBePassthrough(button)
        local handler=self:GetCustomMouseHandler()
        if handler and handler:IsClickAction(button) then return false end
        return MapCanvasPinMixin.ShouldMouseButtonBePassthrough(self,button)
    end
    function pin:OnAcquired(info)
        SuperTrackablePoiPinMixin.OnAcquired(self,info)
        self.poiInfo=info
        self:SetupHoverInfo(info)
        MapPinHighlight_CheckHighlightPin(self:GetHighlightType(),self,self.Texture,params)
        self:AddIconWidgets()
        self:UpdateCustomMouseHandlers()
        if info.isAlwaysOnFlightmap then self:SetAlphaLimits(1,1,1) end
    end
    function pin:OnMouseClickAction(button)
        if not SuperTrackablePinMixin.OnMouseClickAction(self,button) and self.customOnClickHandler then
            return self.customOnClickHandler:OnMouseClickAction(button)
        end
    end
    function pin:SetupHoverInfo(info)
        self.highlightWorldQuestsOnHover=info.highlightWorldQuestsOnHover
        self.highlightVignettesOnHover=info.highlightVignettesOnHover
        self.pinHoverHighlightType=info.atlasName=="dreamsurge_hub-icon" and MapPinHighlightType.DreamsurgeHighlight
            or MapPinHighlightType.SupertrackedHighlight
    end
    function pin:GetHighlightType()
        if self.poiInfo.shouldGlow then return MapPinHighlightType.SupertrackedHighlight end
        local _,faction,kind=self:GetDataProvider():GetBountyInfo()
        if kind==BountyFrameType.ActivityTracker and faction and self.poiInfo.factionID==faction then
            return MapPinHighlightType.SupertrackedHighlight
        end
        return MapPinHighlightType.None
    end
    function pin:GetDisplayName() return self.poiInfo.name or "" end
    function pin:HasDisplayName() return self.poiInfo.name and self.poiInfo.name~="" end
    function pin:GetAreaPOIID() return self.poiInfo and self.poiInfo.areaPoiID end
    st.clientHooks["AreaPOIPinMixin.AddCustomTooltipData"]=true
    function pin:TryShowTooltip()
        return AreaPoiUtil.TryShowTooltip(self,"ANCHOR_RIGHT",self.poiInfo,function(tip) self:AddCustomTooltipData(tip) end)
    end
    local function highlight(self,map,kind)
        if self.highlightWorldQuestsOnHover then map:TriggerEvent("HighlightMapPins.WorldQuests",kind) end
        if self.highlightVignettesOnHover then map:TriggerEvent("HighlightMapPins.Vignettes",kind) end
    end
    function pin:OnMouseEnter()
        if not self:HasDisplayName() then return end
        self.UpdateTooltip=function() self:OnMouseEnter() end
        local shown=self:TryShowTooltip()
        if not shown then self:GetMap():TriggerEvent("SetAreaLabel",MAP_AREA_LABEL_TYPE.POI,self:GetDisplayName(),self.description) end
        EventRegistry:TriggerEvent("AreaPOIPin.MouseOver",self,shown,self.poiInfo.areaPoiID,self:GetDisplayName())
        self:OnLegendPinMouseEnter()
        highlight(self,self:GetMap(),self.pinHoverHighlightType)
    end
    function pin:OnMouseLeave()
        local map=self:GetMap()
        if map then
            map:TriggerEvent("ClearAreaLabel",MAP_AREA_LABEL_TYPE.POI)
            highlight(self,map,nil)
        else
            self:ReportPinError("Invalid map for areaPOI pin[%s] where last map used was [%s]",tostring(self:GetAreaPOIID()),tostring(self:GetLastDisplayMap()))
        end
        self:OnLegendPinMouseLeave()
        GetAppropriateTooltip():Hide()
    end
end
for key,fn in pairs(pin) do
    local path="AreaPOIPinMixin."..key
    if st.generated[path] and AreaPOIPinMixin[key]==st.generated[path] then
        AreaPOIPinMixin[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_areapins.lua"
        installed[#installed+1]=path
    end
end
