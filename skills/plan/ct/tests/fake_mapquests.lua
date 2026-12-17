-- Blizzard_SharedMapDataProviders/{Quest,DigSite,WorldQuest}DataProvider.lua.
local st,installed,era=...
if not rawget(_G,"QuestDataProviderMixin") then return end
local function bind(name,methods,replace)
    local mixin=rawget(_G,name)
    if not mixin then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and mixin[key]==st.generated[path]
            or replace and replace[key] and st.installedFrom[path]=="blizzard-ui" then
            mixin[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_mapquests.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_SharedXML/MixinUtil.lua and Blizzard_UIPanels_Game/Shared/WorldMapPOIQuantizer.lua.
local grid={}
function grid:OnLoad(w,h) self.width,self.height,self.cells=w,h,{} end
function grid:Clear() wipe(self.cells) end
function grid:CalculateLinearIndex(x,y) return x+self.width*(y-1) end
function grid:IsInRange(x,y) return x>0 and x<=self.width and y>0 and y<=self.height end
local function index(self,x,y)
    if not self:IsInRange(x,y) then error("index of out of range") end
    return self:CalculateLinearIndex(x,y)
end
function grid:GetCell(x,y) return self.cells[index(self,x,y)] end
function grid:SetCell(x,y,value) self.cells[index(self,x,y)]=value end
bind("SparseGridMixin",grid)
local q={}
function q:OnLoad(w,h) self:Resize(w,h) end
function q:Resize(w,h)
    self.grid=CreateFromMixins(SparseGridMixin)
    self.grid:OnLoad(w,h)
    self.numCellsWide,self.numCellsHigh=w,h
end
function q:Clear() self.grid:Clear() end
function q:ClearAndQuantize(list)
    self:Clear()
    self:RemoveQuantization(list)
    self:Quantize(list)
end
function q:RemoveQuantization(list)
    for _,pin in pairs(list) do pin.quantizedX,pin.quantizedY=nil,nil end
end
function q:QuantizePOI(pin,x,y)
    pin.quantizedX=pin.quantizedX or (x-.5)/self.numCellsWide
    pin.quantizedY=pin.quantizedY or (y-.5)/self.numCellsHigh
end
-- Reflect and transpose the client's right/top search order into each octant.
local offsets={{0,0},{1,1},{1,0},{0,1},{1,-1},{-1,1},{0,-1},{-1,0},{-1,-1}}
function q:Quantize(list)
    local w,h=self.numCellsWide,self.numCellsHigh
    for _,pin in pairs(list) do
        local cx,cy=(pin.normalizedX or pin.x)*w,(pin.normalizedY or pin.y)*h
        local ix,iy=math.min(math.floor(cx)+1,w),math.min(math.floor(cy)+1,h)
        local dx,dy=cx%1-.5,cy%1-.5
        local found,neighbor
        for _,offset in ipairs(offsets) do
            local u,v=offset[1],offset[2]
            if math.abs(dx)<=math.abs(dy) then u,v=v,u end
            local x,y=ix+(dx>0 and u or -u),iy+(dy>0 and v or -v)
            if self.grid:IsInRange(x,y) then
                local existing=self.grid:GetCell(x,y)
                if existing then
                    neighbor=true
                    self:QuantizePOI(existing,x,y)
                elseif not found then
                    found=true
                    self.grid:SetCell(x,y,pin)
                    self:QuantizePOI(pin,x,y)
                end
            end
        end
        if found and not neighbor then pin.quantizedX,pin.quantizedY=nil,nil end
    end
end
bind("WorldMapPOIQuantizerMixin",q)

local dig={}
function dig:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate("DigSitePinTemplate")
    if era then self:GetMap():RemoveAllPinsByTemplate("DigSiteBlobPinTemplate") end
end
function dig:RefreshAllData()
    self:RemoveAllData()
    if not self:IsCVarSet() then return end
    local map=self:GetMap()
    local id=map:GetMapID()
    if era then self.pins={} end
    for _,info in ipairs(C_ResearchInfo.GetDigSitesForMap(id)) do
        if era and self:IsZoneMapType() then
            local pin=map:AcquirePin("DigSiteBlobPinTemplate",info)
            pin.digSiteInfo=info
            pin:SetMapID(id)
        else
            map:AcquirePin("DigSitePinTemplate",info)
        end
    end
end
local digPin={CreateSubPin=BaseMapPoiPinMixin.CreateSubPin}
if era then
    local updated="RESEARCH_ARTIFACT_DIG_SITE_UPDATED"
    function dig:OnShow()
        CVarMapCanvasDataProviderMixin.OnShow(self)
        self:RegisterEvent(updated)
    end
    function dig:OnHide()
        CVarMapCanvasDataProviderMixin.OnHide(self)
        self:UnregisterEvent(updated)
    end
    function dig:OnEvent(event,...)
        CVarMapCanvasDataProviderMixin.OnEvent(self,event,...)
        if event==updated then self:RefreshAllData() end
    end
    function dig:IsZoneMapType()
        local id=self:GetMap():GetMapID()
        if not id then return false end
        local info=C_Map.GetMapInfo(id)
        return info and info.mapType==Enum.UIMapType.Zone
    end
    local blob={}
    function blob:OnLoad()
        self:SetFillTexture("Interface\\WorldMap\\UI-ArchaeologyBlob-Inside")
        self:SetBorderTexture("Interface\\WorldMap\\UI-ArchaeologyBlob-Outside")
        self:SetFillAlpha(128)
        self:SetBorderAlpha(192)
        self:SetBorderScalar(.5)
        self:SetIgnoreGlobalPinScale(true)
        self:UseFrameLevelType("PIN_FRAME_LEVEL_DIG_SITE")
    end
    local function size(self)
        self:SetSize(self:GetMap():DenormalizeHorizontalSize(1),self:GetMap():DenormalizeVerticalSize(1))
    end
    function blob:OnAcquired(info)
        self.name,self.description,self.tooltipWidgetSet=info.name,info.description,info.tooltipWidgetSet
        self:SetPosition(.5,.5)
        size(self)
    end
    function blob:OnCanvasSizeChanged() size(self); self:MarkDirty() end
    function blob:OnCanvasScaleChanged() self:MarkDirty() end
    function blob:MarkDirty() self.dirty=true end
    function blob:OnUpdate()
        if self.dirty then self.dirty=nil; self:TryDrawDigSite() end
    end
    function blob:TryDrawDigSite()
        self:DrawNone()
        if self.digSiteInfo then self:DrawBlob(self.digSiteInfo.poiBlobID,true) end
    end
    bind("DigSiteBlobPinMixin",blob)
    local ping={}
    function ping:OnLoad()
        self:SetScalingLimits(1,.5,.5)
        self:UseFrameLevelType("PIN_FRAME_LEVEL_WORLD_QUEST_PING")
    end
    function ping:Play(id)
        local x,y=C_TaskQuest.GetQuestLocation(id,self:GetMap():GetMapID())
        if not x or not y then self:Stop(); return end
        self:Show()
        self:SetPosition(x,y)
        self.DriverAnimation:Play()
        self.ScaleAnimation:Play()
        self.questID=id
    end
    function ping:Stop()
        self.DriverAnimation:Stop()
        self.ScaleAnimation:Stop()
        self:Clear()
    end
    function ping:Clear() self:Hide(); self.questID=nil end
    function ping:IsAttachedToQuest(id) return self.questID==id end
    bind("WorldQuestPingPinMixin",ping)
    bind("WorldQuestPinPingDriverAnimationMixin",{OnFinished=function(self)
        local pin=self:GetParent()
        pin.ScaleAnimation:Stop()
        pin:Clear()
    end})
else
    function digPin:OnAcquired(...) SuperTrackablePoiPinMixin.OnAcquired(self,...) end
    function digPin:GetSuperTrackData() return Enum.SuperTrackingMapPinType.DigSite,self.poiInfo.researchSiteID end
    function digPin:GetSuperTrackMarkerOffset() return -2,2 end
end
bind("DigSitePinMixin",digPin)
bind("DigSiteDataProviderMixin",dig)

local quest={}
local events={"QUEST_LOG_UPDATE","QUEST_WATCH_LIST_CHANGED","QUEST_POI_UPDATE"}
function quest:GetPinTemplate() return "QuestPinTemplate" end
function quest:OnAdded(map)
    MapCanvasDataProviderMixin.OnAdded(self,map)
    if era then
        for _,event in ipairs(events) do self:RegisterEvent(event) end
    end
    if not self.poiQuantizer then
        self.poiQuantizer=CreateFromMixins(rawget(_G,"WorldMapPOIQuantizerMixin") or q)
        self.poiQuantizer.size=75
        self.poiQuantizer:OnLoad(75,75)
    end
    if era then
        self.setFocusedQuestIDCallback=self.setFocusedQuestIDCallback or function(_,...) self:SetFocusedQuestID(...) end
        self.clearFocusedQuestIDCallback=self.clearFocusedQuestIDCallback or function(_,...) self:ClearFocusedQuestID(...) end
        map:RegisterCallback("SetFocusedQuestID",self.setFocusedQuestIDCallback,self)
        map:RegisterCallback("ClearFocusedQuestID",self.clearFocusedQuestIDCallback,self)
    end
end
function quest:OnEvent(event,...)
    if event=="QUEST_LOG_UPDATE" or event=="QUEST_WATCH_LIST_CHANGED" or event=="QUEST_POI_UPDATE"
        or era and event=="SUPER_TRACKED_QUEST_CHANGED" then self:RefreshAllData()
    elseif not era and event=="CVAR_UPDATE" then self:OnCVarUpdate(...) end
end
function quest:RemoveAllData() self:GetMap():RemoveAllPinsByTemplate(self:GetPinTemplate()) end
function quest:OnCanvasSizeChanged()
    local map=self:GetMap()
    local ratio=map:DenormalizeHorizontalSize(1)/map:DenormalizeVerticalSize(1)
    local size=self.poiQuantizer.size
    self.poiQuantizer:Resize(math.ceil(size*ratio),size)
end
function quest:ShouldShowQuest(id,kind,tasks,indicator)
    if not era then
        local focus=QuestMapFrame_GetFocusedQuestID()
        if focus and focus~=id then return false end
    end
    if QuestUtils_IsQuestWorldQuest(id) and not tasks then return false end
    if not era then
        if QuestUtils_IsQuestBonusObjective(id) or indicator or not HaveQuestData(id) then return false end
        if kind==Enum.UIMapType.Continent and id==C_SuperTrack.GetSuperTrackedQuestID() then return true end
    end
    return MapUtil.ShouldMapTypeShowQuests(kind)
end
function quest:RefreshAllData()
    self:RemoveAllData()
    local id=self:GetMap():GetMapID()
    if not id or not GetCVarBool("questPOI") or era and not GetCVarBool("questHelper") then return end
    local pins={}
    if era then
        self.usedQuestNumbers=self.usedQuestNumbers or {}
        self.pinsMissingNumbers=self.pinsMissingNumbers or {}
    end
    local info=C_Map.GetMapInfo(id)
    local quests=(era and C_QuestLog.GetQuestsOnMap or GetQuestsOnMapCached)(id)
    local tasks=C_TaskQuest.DoesMapShowTaskQuestObjectives(id)
    local function add(key,x,y,indicator,offset,waypoint)
        if self:ShouldShowQuest(key,info.mapType,tasks,indicator) then
            pins[#pins+1]=self:AddQuest(key,x,y,offset,waypoint)
        end
    end
    for i,row in ipairs(quests or {}) do add(row.questID,row.x,row.y,row.isMapIndicatorQuest,i) end
    if era then self:AssignMissingNumbersToPins()
    else
        local key=QuestMapFrame_GetFocusedQuestID() or C_SuperTrack.GetSuperTrackedQuestID()
        if key then
            local x,y=C_QuestLog.GetNextWaypointForMap(key,id)
            if x and y then add(key,x,y,false,quests and #quests+1 or 0,true) end
        end
    end
    self.poiQuantizer:ClearAndQuantize(pins)
    for _,pin in pairs(pins) do pin:SetPosition(pin.quantizedX or pin.normalizedX,pin.quantizedY or pin.normalizedY) end
    if not era then self:UpdatePing() end
end
if era then
    function quest:OnRemoved(map)
        MapCanvasDataProviderMixin.OnRemoved(self,map)
        self:GetMap():UnregisterCallback("SetFocusedQuestID",self)
        self:GetMap():UnregisterCallback("ClearFocusedQuestID",self)
    end
    function quest:SetFocusedQuestID(id) self.focusedQuestID=id; self:RefreshAllData() end
    function quest:ClearFocusedQuestID() self.focusedQuestID=nil; self:RefreshAllData() end
    function quest:AssignMissingNumbersToPins()
        local missing=self.pinsMissingNumbers
        if #missing>0 then
            for n=1,C_QuestLog.GetMaxNumQuests() do
                if not self.usedQuestNumbers[n] then
                    table.remove(missing):AssignQuestNumber(n)
                    if #missing==0 then break end
                end
            end
            wipe(missing)
        end
        wipe(self.usedQuestNumbers)
    end
else
    events[#events+1]="CVAR_UPDATE"
    function quest:OnShow() MapCanvasDataProviderMixin.OnShow(self); self:RegisterEvents() end
    function quest:OnHide() MapCanvasDataProviderMixin.OnHide(self); self:UnregisterEvents() end
    function quest:RegisterEvents()
        for _,event in ipairs(events) do self:RegisterEvent(event) end
        local map=self:GetMap()
        map:RegisterCallback("SetFocusedQuestID",self.RefreshAllData,self)
        map:RegisterCallback("ClearFocusedQuestID",self.RefreshAllData,self)
        map:RegisterCallback("SetBounty",self.SetBounty,self)
        EventRegistry:RegisterCallback("MapCanvas.PingQuestID",self.OnPingQuestID,self)
        EventRegistry:RegisterCallback("SetHighlightedQuestPOI",self.OnHighlightedQuestPOIChange,self)
        EventRegistry:RegisterCallback("ClearHighlightedQuestPOI",self.OnHighlightedQuestPOIChange,self)
        EventRegistry:RegisterCallback("Supertracking.OnChanged",function() self:RefreshAllData() end,self)
    end
    function quest:UnregisterEvents()
        for _,event in ipairs(events) do self:UnregisterEvent(event) end
        local map=self:GetMap()
        self:GetMap():UnregisterCallback("SetFocusedQuestID",self)
        self:GetMap():UnregisterCallback("ClearFocusedQuestID",self)
        map:UnregisterCallback("SetBounty",self)
        EventRegistry:UnregisterCallback("MapCanvas.PingQuestID",self)
        EventRegistry:UnregisterCallback("SetHighlightedQuestPOI",self)
        EventRegistry:UnregisterCallback("ClearHighlightedQuestPOI",self)
    end
    function quest:OnCVarUpdate(key) if key=="questPOI" then self:RefreshAllData() end end
    function quest:OnHighlightedQuestPOIChange(id)
        for pin in self:GetMap():EnumeratePinsByTemplate(self:GetPinTemplate()) do
            if pin:GetQuestID()==id then
                pin:EvaluateManagedHighlight()
                pin.LinkGlow:SetShown(POIButtonHighlightManager:GetQuestID()==id)
                break
            end
        end
    end
    function quest:OnPingQuestID(...) self:PingQuestID(...) end
    function quest:PingQuestID(id) self:PingPin("questID",id,"PIN_FRAME_LEVEL_QUEST_PING",2) end
    function quest:SetBounty(id,faction,kind)
        if self.bountyQuestID~=id then
            self.bountyQuestID,self.bountyFactionID,self.bountyFrameType=id,faction,kind
            if self:GetMap() then self:RefreshAllData() end
        end
    end
    function quest:GetBountyInfo() return self.bountyQuestID,self.bountyFactionID,self.bountyFrameType end
end

local pin={}
function pin:OnLoad()
    if era then self:SetScalingLimits(1,.4125,.4125) else self:SetDefaultMapPinScale() end
    self.UpdateTooltip=self.OnMouseEnter
end
if era then
    local icons="Interface/WorldMap/UI-QuestPoi-NumberIcons"
    local completeIcon="Interface/WorldMap/UI-WorldMap-QuestIcon"
    local function texture(region,file,left,right,top,bottom)
        region:SetTexture(file)
        region:SetTexCoord(left,right,top,bottom)
    end
    function quest:AddQuest(id,x,y,offset)
        local p=self:GetMap():AcquirePin(self:GetPinTemplate())
        local frame=rawget(_G,"QuestMapFrame")
        local tracked=frame and frame.DetailsFrame and frame.DetailsFrame.questID==id or false
        local complete=IsQuestComplete(id)
        p.questID,p.isSuperTracked=id,tracked
        p:UseFrameLevelType("PIN_FRAME_LEVEL_ACTIVE_QUEST",offset)
        p.Number:ClearAllPoints()
        if complete and tracked then p.Number:SetPoint("CENTER",-1,-1) else p.Number:SetPoint("CENTER") end
        p.moveHighlightOnMouseDown=complete and not tracked or false
        p.style=complete and "normal" or "numeric"
        local width=complete and (tracked and 89 or 95) or 75
        local height=complete and (tracked and 90 or 95) or 75
        p.Texture:SetSize(width,height)
        p.PushedTexture:SetSize(width,height)
        p.Highlight:SetSize(width,height)
        local size=complete and tracked and 74 or 85
        p.Number:SetSize(size,size)
        if complete and not tracked then
            texture(p.Texture,completeIcon,0,.5,0,.5)
            texture(p.PushedTexture,completeIcon,0,.5,.5,1)
            texture(p.Highlight,completeIcon,.5,1,0,.5)
            p.Number:Hide()
        else
            local left=tracked and .5 or .875
            texture(p.Texture,icons,left,left+.125,.375,.5)
            texture(p.PushedTexture,icons,left-.125,left,.375,.5)
            texture(p.Highlight,icons,.625,.75,complete and .875 or .375,complete and 1 or .5)
            if complete then texture(p.Number,completeIcon,0,.5,0,.5)
            else
                p.Number:SetTexture(icons)
                local find,scroll=rawget(_G,"QuestPOI_FindButton"),rawget(_G,"QuestScrollFrame")
                local button=find and scroll and find(scroll.Contents,id)
                if button and button.style=="numeric" then
                    self.usedQuestNumbers[button.index]=true
                    p:AssignQuestNumber(button.index)
                else table.insert(self.pinsMissingNumbers,p) end
            end
            p.Number:Show()
        end
        p:SetPosition(x,y)
        return p
    end
    -- QuestPOI_CalculateNumericTexCoords in the Era quest POI frame.
    function pin:AssignQuestNumber(n)
        local x=(n-1)%8/8
        local y=math.floor((n-1)/8)/8+(self.isSuperTracked and 0 or .5)
        self.Number:SetTexCoord(x,x+.125,y,y+.125)
    end
    function pin:OnMouseDown()
        self.Texture:Hide()
        self.PushedTexture:Show()
        self.Number:SetPoint("CENTER",2,-2)
        if self.moveHighlightOnMouseDown then self.Highlight:SetPoint("CENTER",2,-2) end
    end
    function pin:OnMouseUp()
        self.Texture:Show()
        self.PushedTexture:Hide()
        self.Number:SetPoint("CENTER",0,0)
        if self.moveHighlightOnMouseDown then self.Highlight:SetPoint("CENTER",0,0) end
    end
else
    function quest:AddQuest(id,x,y,offset,waypoint)
        local p=self:GetMap():AcquirePin(self:GetPinTemplate())
        p:SetQuestID(id)
        p.dataProvider=self
        p.isSuperTracked=id==C_SuperTrack.GetSuperTrackedQuestID()
        if p.isSuperTracked then p:UseFrameLevelType("PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST")
        else p:UseFrameLevelType("PIN_FRAME_LEVEL_ACTIVE_QUEST",offset) end
        p.Display:ClearAllPoints()
        p.Display:SetPoint("CENTER")
        p:SetSelected(p.isSuperTracked)
        p:SetStyle(waypoint and POIButtonUtil.Style.Waypoint or POIButtonUtil.GetStyle(id))
        p:UpdateButtonStyle()
        p:EvaluateManagedHighlight()
        MapPinHighlight_CheckHighlightPin(p:GetHighlightType(),p,p.NormalTexture)
        p:SetPosition(x,y)
        return p
    end
    function pin:DisableInheritedMotionScriptsWarning() return true end
    function pin:IsEnabled() return true end
    function pin:OnMouseClickAction(...) POIButtonMixin.OnClick(self,...) end
    function pin:OnMouseDownAction(...) POIButtonMixin.OnMouseDown(self,...) end
    function pin:OnMouseUpAction(...) POIButtonMixin.OnMouseUp(self,...) end
    function pin:GetHighlightType()
        local _,faction,kind=self.dataProvider:GetBountyInfo()
        if kind==BountyFrameType.ActivityTracker and faction and self.questID
            and C_QuestLog.DoesQuestAwardReputationWithFaction(self.questID,faction) then
            return MapPinHighlightType.SupertrackedHighlight
        end
        return MapPinHighlightType.None
    end
end
bind("QuestPinMixin",pin,era and {AssignQuestNumber=true})
-- Era omits the quantizer and quest map frames from the loaded UI.
bind("QuestDataProviderMixin",quest,era and {OnAdded=true,AddQuest=true})
