-- Blizzard_SharedMapDataProviders: group pins, zone labels and zoom hints.
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_groupmap.lua"
            installed[#installed+1]=path
        end
    end
end

local group,pin={},{}
function group:GetUnitPinSizesTable()
    if not self.unitPinSizes then
        self.unitPinSizes=era and {player=16,party=16,raid=16} or {player=27,party=11,raid=8.25}
    end
    return self.unitPinSizes
end
function group:EnumerateUnitPinSizes() return next,self:GetUnitPinSizesTable() end
function group:ShouldShowUnit(unit)
    local size=self:GetUnitPinSizesTable()[unit]
    if era and not size then return size end
    return size>0
end
function group:SetUnitPinSize(unit,size)
    local sizes=self:GetUnitPinSizesTable()
    if not sizes[unit] then return end
    sizes[unit]=size
    if self.pin then
        self.pin:UpdateShownUnits()
        if era then self.pin:SynchronizePinSizes() end
    end
end
local template="GroupMembersPinTemplate"
function group:OnAdded(map)
    MapCanvasDataProviderMixin.OnAdded(self,map)
    local p=self:GetMap():AcquirePin(template,self)
    p:SetPosition(.5,.5)
    p:SetNeedsPeriodicUpdate(true)
    p:UpdateShownUnits()
    self.pin=p
    self.onClickHandler=self.onClickHandler or function(_,button,x,y) return self.pin:OnCanvasClicked(button,x,y) end
    map:AddCanvasClickHandler(self.onClickHandler)
end
function group:OnRemoved(map)
    if era then MapCanvasDataProviderMixin.OnRemoved(self,map) end
    self:GetMap():RemoveAllPinsByTemplate(template)
    map:RemoveCanvasClickHandler(self.onClickHandler)
    if not era then MapCanvasDataProviderMixin.OnRemoved(self,map) end
end
function group:OnMapChanged() self.pin:OnMapChanged() end
function group:RefreshAllData(show) self.pin:Refresh(show) end
bind("GroupMembersDataProviderMixin",group)

function pin:OnLoad()
    UnitPositionFrameMixin.OnLoad(self)
    self:SetAlphaLimits(1,1,1)
    self:SetIgnoreGlobalPinScale(true)
    self:UseFrameLevelType("PIN_FRAME_LEVEL_GROUP_MEMBER")
    local t,path=Enum.PingTextureType,"Interface\\minimap\\UI-Minimap-Ping-"
    self:SetPlayerPingTexture(t.Center,path.."Center",32,32)
    self:SetPlayerPingTexture(t.Expand,path.."Expand",32,32)
    self:SetPlayerPingTexture(t.Rotation,path.."Rotate",70,70)
    self:SetMouseOverUnitExcluded("player",true)
    self:SetPinTexture("player",era and "Interface\\WorldMap\\WorldMapArrow" or "UI-WorldMapArrow")
end
function pin:OnShow() UnitPositionFrameMixin.OnShow(self) end
function pin:OnHide()
    UnitPositionFrameMixin.OnHide(self)
    if self.dataProvider:ShouldShowUnit("player") then self:StopPlayerPing() end
    if GameTooltip:GetOwner()==self then GameTooltip:Hide() end
end
function pin:OnAcquired(provider)
    self.dataProvider=provider
    self:SynchronizePinSizes()
end
function pin:OnUpdate() self:Refresh() end
function pin:Refresh(show)
    self:UpdatePlayerPins()
    self:UpdateTooltips(GameTooltip)
    if show then self:OnMapChanged() end
end
function pin:OnMapChanged()
    local id=self:GetMap():GetMapID()
    if C_Map.GetMapDisplayInfo(id) then self:Hide(); return end
    self:SetUiMapID(id)
    self:Show()
    if self.dataProvider:ShouldShowUnit("player") then self:StartPlayerPing(2,.25) end
end
function pin:UpdateShownUnits()
    for unit,size in self.dataProvider:EnumerateUnitPinSizes() do
        self:SetShouldShowUnits(unit,size>0 and (not era or not C_Commentator.IsSpectating()))
    end
end
function pin:SynchronizePinSizes()
    local scale=self:GetMap():GetCanvasScale()
    for unit,size in self.dataProvider:EnumerateUnitPinSizes() do
        if self.dataProvider:ShouldShowUnit(unit) then self:SetPinSize(unit,size/scale) end
    end
    self:SetPlayerPingScale((era and .35 or .65)/scale)
end
function pin:OnCanvasScaleChanged() self:SynchronizePinSizes() end
function pin:OnCanvasSizeChanged()
    local m=self:GetMap()
    self:SetSize(m:DenormalizeHorizontalSize(1),m:DenormalizeVerticalSize(1))
    self:SynchronizePinSizes()
end
function pin:OnCanvasClicked(button)
    self.reportableUnits={}
    if not GetCVarBool("enablePVPNotifyAFK") or button~="RightButton" then return false end
    local _,kind=IsInInstance()
    if kind~="pvp" and (era or not IsInActiveWorldPVP()) then return false end
    local now=GetTime()
    for u in pairs(self:GetCurrentMouseOverUnits()) do
        if u~="player" and not GetIsPVPInactive(u,now) then table.insert(self.reportableUnits,u) end
    end
    if #self.reportableUnits==0 then return false end
    MenuUtil.CreateContextMenu(self,function(_,root)
        root:SetTag("MENU_GROUP_MEMBERS_PIN")
        root:CreateTitle(PVP_REPORT_AFK)
        for _,u in ipairs(self.reportableUnits) do
            root:CreateButton(UnitName(u),function() ReportPlayerIsPVPAFK(u) end)
        end
        if #self.reportableUnits>1 then
            root:CreateButton(PVP_REPORT_AFK_ALL,function()
                for _,u in ipairs(self.reportableUnits) do ReportPlayerIsPVPAFK(u) end
            end)
        end
    end)
    return true
end
bind("GroupMembersPinMixin",pin)

local zoom,label={},{}
local fadeIn,fadeOut="ZoneLabelFadeInStart","ZoneLabelFadeOutStart"
function label:Init(text,max)
    self.Text:SetText(text)
    self.showAtMaxZoom=max
    self:SetFrameStrata("HIGH")
    self:SetAlpha(0)
end
function label:GetMap() return self:GetParent() end
function label:FadeIn() self.FadeInAnim:Play() end
function label:FadeOut() self.FadeOutAnim:Play() end
function label:Reset()
    self.FadeInAnim:Stop()
    self.FadeOutAnim:Stop()
    self:SetAlpha(0)
end
local function refresh(h,visible)
    if visible then
        if not h.FadeInAnim:IsPlaying() then h:SetAlpha(1) end
    elseif not h.FadeOutAnim:IsPlaying() then h:SetAlpha(0) end
end
function label:Refresh() refresh(self,self.showAtMaxZoom==self:GetMap():IsAtMaxZoom()) end
function label:SetStyle(s)
    self:ClearAllPoints()
    self:SetPoint(s.point,s.x,s.y)
    self.Text:ClearAllPoints()
    self.Text:SetPoint(s.textPoint)
end
bind("ClickToZoomDataProvider_LabelMixin",label)

local function corner(pos)
    local p=Enum.MapCanvasPosition
    if pos==p.TopLeft then return "TOPLEFT",true,true end
    if pos==p.TopRight then return "TOPRIGHT",false,true end
    if pos==p.BottomLeft then return "BOTTOMLEFT",true,false end
    if pos==p.BottomRight then return "BOTTOMRIGHT",false,false end
end
function zoom:GetClickToZoomStyle()
    local id=self:GetMap():GetMapID()
    if id then return C_Map.GetMapArtHelpTextPosition(id) end
    return Enum.MapCanvasPosition.BottomRight
end
function zoom:UpdateStyle()
    local point,left,top=corner(self:GetClickToZoomStyle())
    if not point then return end
    local s={point=point,x=left and 75 or -75,y=top and -65 or 65,textPoint=left and "LEFT" or "RIGHT"}
    if era then label.SetStyle(self.MapLabel,s) else
        self.MapLabel:SetStyle(s)
        self.ZoomOutMapLabel:SetStyle(s)
    end
end
function zoom:UpdateZoomStyle()
    local info=C_Map.GetMapInfo(self:GetMap():GetMapID())
    self.shouldShowZoomOut=FlagsUtil.IsSet(info.flags,Enum.UIMapFlag.FlightMapShowZoomOut)
end
function zoom:ShouldShowZoomOut() return self.shouldShowZoomOut end
function zoom:OnMapChanged()
    self:UpdateStyle()
    if not era then self:UpdateZoomStyle() end
end
function zoom:FadeIn() self.MapLabel.FadeInAnim:Play() end
function zoom:FadeOut() self.MapLabel.FadeOutAnim:Play() end
function zoom:OnZoneLabelFadeIn(top)
    if not top then return end
    self.MapLabel:FadeIn()
    if self:ShouldShowZoomOut() then self.ZoomOutMapLabel:FadeOut() end
end
function zoom:OnZoneLabelFadeOut(top)
    if not top then return end
    self.MapLabel:FadeOut()
    if self:ShouldShowZoomOut() then self.ZoomOutMapLabel:FadeIn() end
end
function zoom:OnAdded(map)
    MapCanvasDataProviderMixin.OnAdded(self,map)
    if era then
        self.fadeInCallback=self.fadeInCallback or function(_,top) if top then self:FadeIn() end end
        self.fadeOutCallback=self.fadeOutCallback or function(_,top) if top then self:FadeOut() end end
    end
    map:RegisterCallback(fadeIn,era and self.fadeInCallback or self.OnZoneLabelFadeIn,self)
    map:RegisterCallback(fadeOut,era and self.fadeOutCallback or self.OnZoneLabelFadeOut,self)
    if not era then self:UpdateZoomStyle() end
    local function attach(key,text,max)
        if self[key] then
            self[key]:SetParent(map)
            if era then self:ClearAllPoints() end
        else
            self[key]=CreateFrame("FRAME",nil,map,"ClickToZoomDataProvider_LabelTemplate")
            if not era then self[key]:Init(text,max) end
        end
    end
    attach("MapLabel",FLIGHT_MAP_CLICK_TO_ZOOM_HINT,false)
    if not era then attach("ZoomOutMapLabel",FLIGHT_MAP_CLICK_TO_ZOOM_OUT_HINT,true) end
    self:UpdateStyle()
    if era then self.MapLabel:SetFrameStrata("HIGH"); self.MapLabel:SetAlpha(1) end
end
function zoom:OnRemoved(map)
    if era then
        MapCanvasDataProviderMixin.OnRemoved(self,map)
        map=self:GetMap()
    end
    map:UnregisterCallback(fadeIn,self)
    map:UnregisterCallback(fadeOut,self)
    if not era then MapCanvasDataProviderMixin.OnRemoved(self,map) end
end
function zoom:OnCanvasScaleChanged()
    MapCanvasDataProviderMixin.OnCanvasScaleChanged(self)
    if self:GetMap():IsAtMaxZoom() or self:GetMap():IsAtMinZoom() then self:RefreshAllData() end
end
function zoom:RemoveAllData()
    if era then label.Reset(self.MapLabel) else
        self.MapLabel:Reset()
        self.ZoomOutMapLabel:Reset()
    end
end
function zoom:RefreshAllData()
    if era then refresh(self.MapLabel,not self:GetMap():IsAtMaxZoom()); return end
    self.MapLabel:Refresh()
    if self:ShouldShowZoomOut() then self.ZoomOutMapLabel:Refresh() else self.ZoomOutMapLabel:Reset() end
end
if era then zoom.OnCanvasScaleChanged=nil end
bind("ClickToZoomDataProviderMixin",zoom)

local zone={}
local areaKey="ZoneLabelDataProvider_ZoneLabel"
local topKey=era and "isContinent" or "isTopLevel"
function zone:OnAdded(map)
    MapCanvasDataProviderMixin.OnAdded(self,map)
    if self.ZoneLabel then self.ZoneLabel:SetParent(self:GetMap()) else
        self.ZoneLabel=CreateFrame("FRAME",nil,self:GetMap(),areaKey.."Template")
        self.ZoneLabel.dataProvider=self
    end
    self.ZoneLabel:SetFrameStrata("HIGH")
end
function zone:RemoveAllData()
    self.bestAreaTrigger=nil
    self:GetMap():ReleaseAreaTriggers(areaKey)
    local h=self.ZoneLabel
    h.FadeOutAnim:Stop()
    h.FadeInAnim:Stop()
    h:Hide()
    h:SetAlpha(0)
    self.numActiveAreas,self.activeAreas=0,nil
end
function zone:RefreshAllData()
    self:RemoveAllData()
    self.activeAreas={}
    local id=self:GetMap():GetMapID()
    for _,child in ipairs(C_Map.GetMapChildrenInfo(id,Enum.UIMapType.Zone)) do
        self:AddZone(child.mapID,child.name,C_Map.GetMapRectOnMap(child.mapID,id))
    end
    if era then self:AddContinent() else
        self:AddTopLevelAreaTrigger(C_Map.GetMapInfo(id).mapType==Enum.UIMapType.Continent)
    end
    self.ZoneLabel:Show()
end
function zone:OnCanvasPanChanged()
    if self.numActiveAreas>1 then self:MarkActiveAreasDirty() end
end
function zone:MarkActiveAreasDirty()
    if self.labelDirty or self.ZoneLabel.FadeOutAnim:IsPlaying() then return end
    self.labelDirty=true
    if not self.ZoneLabel.FadeInAnim:IsPlaying() then
        self.evaluateBestAreaTriggerCallback=self.evaluateBestAreaTriggerCallback or function() self:EvaluateBestAreaTrigger() end
        C_Timer.After(.1,self.evaluateBestAreaTriggerCallback)
    end
end
function zone:EvaluateBestAreaTrigger()
    self.labelDirty=false
    local x,y=self:GetMap():GetViewRect():GetCenter()
    local best,distance=nil,math.huge
    for area in pairs(self.activeAreas) do
        local d=Vector2D_GetLengthSquared(x,y,area:GetCenter())
        if d<distance then best,distance=area,d end
    end
    local h=self.ZoneLabel
    if best and not self.bestAreaTrigger then
        self.bestAreaTrigger=best
        h.Text:SetText(best.name)
        h.FadeInAnim:Play()
        self:GetMap():TriggerEvent(fadeIn,best[topKey])
        h:ClearAllPoints()
        h:SetPoint(self:CalculateAnchorsForAreaTrigger(best))
    elseif self.bestAreaTrigger and best~=self.bestAreaTrigger then
        h.FadeOutAnim:Play()
        self:GetMap():TriggerEvent(fadeOut,self.bestAreaTrigger[topKey])
        self.bestAreaTrigger=nil
    end
end
function zone:OnFadeInFinished() if self.labelDirty then self:EvaluateBestAreaTrigger() end end
function zone:OnFadeOutFinished() if not self.labelDirty then self:EvaluateBestAreaTrigger() end end
function zone:CalculateAnchorsForAreaTrigger(area)
    local id=not era and self:GetMap():GetMapID()
    if area[topKey] then
        local point=not era and corner(C_Map.GetMapArtZoneTextPosition(id))
        return point or "TOPRIGHT",0,-30
    end
    local x,y=area:GetCenter()
    if not era then
        local point,left,top=corner(C_Map.GetMapArtHelpTextPosition(id))
        if point and top==(y<=.5) then x=left and 1 or 0 end
    end
    local side=x<=.45 and "LEFT" or x>=.55 and "RIGHT" or ""
    if y>.5 then return "BOTTOM"..side,0,30 end
    return "TOP"..side,0,-30
end
function zone:OnAreaEnclosedChanged(area,enclosed)
    self.activeAreas[area]=enclosed and true or nil
    self.numActiveAreas=self.numActiveAreas+(enclosed and 1 or -1)
    self:MarkActiveAreasDirty()
end
local function enclosed(area,value) area.owner:OnAreaEnclosedChanged(area,value) end
local function showZone(area)
    local map=area.owner:GetMap()
    return not map:IsZoomingOut() and map:GetCanvasZoomPercent()>.85
end
local function showContinent(area) return not showZone(area) end
local function acquire(self,name,top,predicate)
    local map=self:GetMap()
    local a=map:AcquireAreaTrigger(areaKey)
    a.owner,a.name,a[topKey]=self,name,top
    map:SetAreaTriggerEnclosedCallback(a,enclosed)
    if predicate then map:SetAreaTriggerPredicate(a,predicate) end
    return a
end
function zone:AddZone(_,name,l,r,t,b)
    local w,h=r-l,b-t
    if w<=0 or h<=0 then return end
    local a=acquire(self,name,false,showZone)
    local rect=self:GetMap():GetMaxZoomViewRect()
    a:SetCenter(l+w*.5,t+h*.5)
    local min=rect:GetWidth()*.05
    a:Stretch(Clamp(w,min,rect:GetWidth()*.5)*.5,Clamp(h,min,rect:GetHeight()*.5)*.5)
end
local function addTop(self,continent)
    local id=self:GetMap():GetMapID()
    local info=continent and MapUtil.GetMapParentInfo(id,Enum.UIMapType.Continent)
    if not info and not era then info=C_Map.GetMapInfo(id) end
    if not info then return end
    local a=acquire(self,info.name,true,continent and showContinent)
    a:SetCenter(.5,.5)
    a:Stretch(.01,.01)
end
function zone:AddContinent() addTop(self,true) end
zone.AddTopLevelAreaTrigger=addTop
bind("ZoneLabelDataProviderMixin",zone)
