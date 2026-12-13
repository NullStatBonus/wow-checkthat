-- Blizzard_SharedMapDataProviders: BattlefieldFlag, Vehicle and Era Spectator.
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_mapunits.lua"
            installed[#installed+1]=path
        end
    end
end

local flags,vehicles="BattlefieldFlagPinTemplate","VehiclePinTemplate"
local function provider(template,event)
    local d={}
    function d:OnShow() self:RegisterEvent(event) end
    function d:OnHide() self:UnregisterEvent(event) end
    function d:OnEvent(e)
        if e~=event then return end
        if template==flags then self:RefreshAllData(false) else self:RefreshAllData() end
    end
    function d:RemoveAllData() self:GetMap():RemoveAllPinsByTemplate(template) end
    return d
end
local flagData=provider(flags,era and "UNIT_AURA" or "ARENA_OPPONENT_UPDATE")
function flagData:RefreshAllData()
    self:RemoveAllData()
    for i=1,GetNumBattlefieldFlagPositions() do self:GetMap():AcquirePin(flags,i) end
end
bind("BattlefieldFlagDataProviderMixin",flagData)

local flag={}
function flag:OnLoad()
    self:SetScalingLimits(1,.825,.85)
    self:UseFrameLevelType("PIN_FRAME_LEVEL_BATTLEFIELD_FLAG")
end
function flag:OnAcquired(i)
    self.flagIndex=i
    self:Refresh()
end
function flag:Refresh()
    local x,y,texture
    if era then x,y,texture=GetBattlefieldFlagPosition(self.flagIndex)
    else x,y,texture=C_PvP.GetBattlefieldFlagPosition(self.flagIndex,self:GetMap():GetMapID()) end
    self.Texture:SetTexture(texture)
    self:SetPosition(x or 0,y or 0)
    self:SetAlpha(x~=nil and 1 or 0)
end
function flag:OnUpdate()
    if self.flagIndex then self:Refresh() else self:Hide() end
end
bind("BattlefieldFlagMixin",flag)

local vehicleData=provider(vehicles,"PVP_VEHICLE_INFO_UPDATED")
local function active(v) return v and v.x and v.isAlive and not v.isPlayer end
function vehicleData:RefreshAllData()
    self:RemoveAllData()
    local map=self:GetMap()
    local id=map:GetMapID()
    local info=C_Map.GetMapInfo(id)
    if not info or info.mapType<Enum.UIMapType.Zone then return end
    for i,v in ipairs(C_PvP.GetBattlefieldVehicles(id) or {}) do
        if active(v) and v.atlas then map:AcquirePin(vehicles,i) end
    end
end
bind("VehicleDataProviderMixin",vehicleData)

local vehicle={}
function vehicle:OnLoad() self:SetScalingLimits(1,.825,.85) end
function vehicle:GetVehicleIndex() return self.vehicleIndex end
function vehicle:OnAcquired(i)
    self.vehicleIndex=i
    self:Refresh()
end
local function current(self)
    return C_PvP.GetBattlefieldVehicleInfo(self.vehicleIndex,self:GetMap():GetMapID())
end
function vehicle:Refresh()
    local v=current(self)
    self.Texture:SetRotation(v.facing)
    self.Texture:SetAtlas(v.atlas)
    self:SetWidth(v.textureWidth)
    self:SetHeight(v.textureHeight)
    self.name=v.name
    self:UseFrameLevelType(v.shouldDrawBelowPlayerBlips and "PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER"
        or "PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER")
    self:SetPosition(v.x,v.y)
end
function vehicle:OnUpdate()
    local v=current(self)
    if not active(v) then self:Hide(); return end
    self:SetPosition(v.x,v.y)
    self.Texture:SetRotation(v.facing)
end
function vehicle:OnMouseEnter()
    local text=""
    for pin in self:GetMap():EnumeratePinsByTemplate(vehicles) do
        if pin:IsVisible() and pin:IsMouseOver() and pin.name then
            text=text=="" and pin.name or text.."|n"..pin.name
        end
    end
    GameTooltip:SetOwner(self)
    GameTooltip:SetText(text)
    GameTooltip:Show()
end
function vehicle:OnMouseLeave()
    if GameTooltip:GetOwner()==self then GameTooltip:Hide() end
end
bind("VehiclePinMixin",vehicle)

if not era or not rawget(_G,"SpectatorPinMixin") then return end
-- Era shares the group provider's sizing rules and refresh callbacks.
local group=rawget(_G,"GroupMembersDataProviderMixin") or {}
local spectator={EnumerateUnitPinSizes=group.EnumerateUnitPinSizes,ShouldShowUnit=group.ShouldShowUnit,
    SetUnitPinSize=group.SetUnitPinSize,OnMapChanged=group.OnMapChanged,RefreshAllData=group.RefreshAllData}
function spectator:GetUnitPinSizesTable()
    self.unitPinSizes=self.unitPinSizes or {spectateda=16,spectatedb=16}
    return self.unitPinSizes
end
function spectator:OnAdded(map)
    MapCanvasDataProviderMixin.OnAdded(self,map)
    local pin=self:GetMap():AcquirePin("SpectatorPinTemplate",self)
    pin:SetPosition(.5,.5)
    pin:SetNeedsPeriodicUpdate(true)
    pin:UpdateShownUnits()
    self.pin=pin
end
function spectator:OnRemoved(map)
    -- Source calls GetMap even though the base callback clears owningMap.
    MapCanvasDataProviderMixin.OnRemoved(self,map)
    self:GetMap():RemoveAllPinsByTemplate("SpectatorPinTemplate")
end
bind("SpectatorDataProviderMixin",spectator)

local member=rawget(_G,"GroupMembersPinMixin") or {}
local pin={OnShow=member.OnShow,OnAcquired=member.OnAcquired,OnUpdate=member.OnUpdate,
    Refresh=member.Refresh,OnCanvasScaleChanged=member.OnCanvasScaleChanged,OnCanvasSizeChanged=member.OnCanvasSizeChanged}
function pin:OnLoad()
    UnitPositionFrameMixin.OnLoad(self)
    self:SetAlphaLimits(1,1,1)
    self:SetIgnoreGlobalPinScale(true)
    self:UseFrameLevelType("PIN_FRAME_LEVEL_GROUP_MEMBER")
    self:SetShouldShowUnits("player",false)
end
function pin:OnHide()
    UnitPositionFrameMixin.OnHide(self)
    if GameTooltip:GetOwner()==self then GameTooltip:Hide() end
end
function pin:OnMapChanged()
    local id=self:GetMap():GetMapID()
    if C_Map.GetMapDisplayInfo(id) then self:Hide(); return end
    self:SetUiMapID(id)
    self:Show()
end
function pin:UpdateShownUnits()
    for unit,size in self.dataProvider:EnumerateUnitPinSizes() do self:SetShouldShowUnits(unit,size>0) end
end
function pin:SynchronizePinSizes()
    local scale=self:GetMap():GetCanvasScale()
    for unit,size in self.dataProvider:EnumerateUnitPinSizes() do
        if self.dataProvider:ShouldShowUnit(unit) then self:SetPinSize(unit,size/scale) end
    end
end
bind("SpectatorPinMixin",pin)
