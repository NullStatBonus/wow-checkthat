-- Blizzard_MapCanvas/Blizzard_MapCanvas{,DetailLayer}.lua.
local st,installed,era=...
local function bind(name,methods)
    local mixin=rawget(_G,name)
    if not mixin then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and mixin[key]==st.generated[path] then
            mixin[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_canvasdetail.lua"
            installed[#installed+1]=path
        end
    end
end

local D={}
function D:OnLoad()
    self.detailTilePool=CreateTexturePool(self,"BACKGROUND",-7,"MapCanvasDetailTileTemplate")
    self.textureLoadGroup=CreateFromMixins(TextureLoadingGroupMixin)
end
function D:SetMapAndLayer(id,index,map)
    local art=C_Map.GetMapArtID(id)
    if self.mapID~=id or self.mapArtID~=art or self.layerIndex~=index then
        self.mapID,self.mapArtID,self.layerIndex=id,art,index
        if era then self:RefreshDetailTiles() else self:RefreshDetailTiles(map) end
    end
end
function D:GetLayerIndex() return self.layerIndex end
function D:IsFullyLoaded() return not self.isWaitingForLoad end
function D:GetLayerAlpha() return self.layerAlpha or 1 end
function D:GetGlobalAlpha() return self.globalAlpha or 1 end
function D:SetLayerAlpha(a) self.layerAlpha=a; self:RefreshAlpha() end
function D:SetGlobalAlpha(a) self.globalAlpha=a; self:RefreshAlpha() end
function D:RefreshAlpha()
    self:SetAlpha(self:IsFullyLoaded() and self:GetLayerAlpha()*self:GetGlobalAlpha() or 0)
end
function D:RefreshDetailTiles(map)
    self.detailTilePool:ReleaseAll()
    self.textureLoadGroup:Reset()
    self.isWaitingForLoad=true
    local info=C_Map.GetMapArtLayers(self.mapID)[self.layerIndex]
    local rows,cols=math.ceil(info.layerHeight/info.tileHeight),math.ceil(info.layerWidth/info.tileWidth)
    local textures=C_Map.GetMapArtLayerTextures(self.mapID,self.layerIndex)
    local left
    for col=1,cols do
        local above
        for row=1,rows do
            local tile=self.detailTilePool:Acquire()
            if not era then map:AddMaskableTexture(tile) end
            self.textureLoadGroup:AddTexture(tile)
            tile:SetTexture(textures[(row-1)*cols+col],nil,nil,"TRILINEAR")
            tile:ClearAllPoints()
            if era then
                tile:SetPoint("TOPLEFT",self,"TOPLEFT",math.floor(info.tileWidth*(col-1)),-math.floor(info.tileHeight*(row-1)))
            elseif above then tile:SetPoint("TOPLEFT",above,"BOTTOMLEFT")
            elseif left then tile:SetPoint("TOPLEFT",left,"TOPRIGHT")
            else tile:SetPoint("TOPLEFT",self) end
            tile:SetDrawLayer("BACKGROUND",self.layerIndex-8)
            tile:Show()
            above=tile
            if row==1 then left=tile end
        end
    end
    self:RefreshAlpha()
end
function D:OnUpdate()
    if self.isWaitingForLoad and self.textureLoadGroup:IsFullyLoaded() then
        self.isWaitingForLoad=nil
        self:RefreshAlpha()
        self.textureLoadGroup:Reset()
    end
end
bind("MapCanvasDetailLayerMixin",D)

local M={}
function M:SetMapID(id)
    if not era and KioskFrame and KioskFrame:HasAllowedMaps() and not tContains(KioskFrame:GetAllowedMapIDs(),id) then
        assert(self.mapID,"Map ID "..id.." is not amongst the approved maps.")
        return
    end
    local art=C_Map.GetMapArtID(id)
    if self.mapID~=id or self.mapArtID~=art then
        self.areDetailLayersDirty=true
        self.mapID,self.mapArtID,self.expandedMapInsetsByMapID=id,art,{}
        self.ScrollContainer:SetMapID(id)
        if self:IsShown() then self:RefreshDetailLayers() end
        self:OnMapChanged()
    end
end
local function navigate(map,cursor,...)
    local x,y=cursor(map)
    local info=C_Map.GetMapInfoAtPosition(map:GetMapID(),x,y,...)
    if info then map:SetMapID(info.mapID) end
    return not not info
end
function M:NavigateToCursor(ignore)
    if era then navigate(self,self.GetNormalizedCursorPosition)
    else return navigate(self,self.GetNormalizedCursorPosition,ignore) end
end
function M:NavigateToGamepadCursor(ignore) return navigate(self,self.GetNormalizedGamepadCursorPosition,ignore) end
function M:NavigateToParentMap()
    local parent=C_Map.GetMapInfo(self:GetMapID()).parentMapID
    if parent>0 then self:SetMapID(parent) end
end
function M:CallMethodOnDataProviders(method,...)
    for provider in pairs(self.dataProviders) do provider[method](provider,...) end
end
local function exit(pin)
    if pin.OnExit then pin:OnExit() end
    pin:SetHighlightLocked(false)
    pin:OnMouseLeave()
end
function M:OnShow()
    if not era then ClearCachedActivitiesForPlayer() end
    self:RefreshAll(true)
    M.CallMethodOnDataProviders(self,"OnShow")
    if not era then self:RegisterEvent("HANDLE_UI_ACTION") end
end
function M:OnHide()
    if not era then
        self:UnregisterEvent("HANDLE_UI_ACTION")
        if InputUtil.IsGamepadUIEnabled() then
            for _,pin in ipairs(self.currentPoIPins) do exit(pin) end
            wipe(self.currentPoIPins)
        end
    end
    M.CallMethodOnDataProviders(self,"OnHide")
end
function M:OnUpdate()
    if not era then
        ClearCachedActivitiesForPlayer()
        self:UpdatePinSuppression()
    end
    self:UpdatePinNudging()
    if not era then
        self:ProcessCursorHandlers()
        self:RunDataProviderOnUpdate()
        if InputUtil.IsGamepadUIEnabled() then self:UpdateGamepadCursor() end
    end
end
function M:RefreshDebugAreaTriggers()
    if not self.debugAreaTriggerPool then
        self.debugAreaTriggerPool=CreateTexturePool(self:GetCanvas(),"OVERLAY",7,"MapCanvasDebugTriggerAreaTemplate")
        self.debugAreaTriggerColors={}
    end
    self.debugAreaTriggerPool:ReleaseAll()
    local canvas=self:GetCanvas()
    for key,areas in pairs(self.activeAreaTriggers) do
        local color=self.debugAreaTriggerColors[key] or {math.random(),math.random(),math.random(),.45}
        self.debugAreaTriggerColors[key]=color
        for area in pairs(areas) do
            local tile=self.debugAreaTriggerPool:Acquire()
            tile:SetPoint("TOPLEFT",canvas,"TOPLEFT",canvas:GetWidth()*area:GetLeft(),-canvas:GetHeight()*area:GetTop())
            tile:SetPoint("BOTTOMRIGHT",canvas,"TOPLEFT",canvas:GetWidth()*area:GetRight(),-canvas:GetHeight()*area:GetBottom())
            tile:SetColorTexture(unpack(color))
            tile:Show()
        end
    end
end
local function release(pool,pin)
    if not era then
        local map=pin:GetMap()
        if map then map:UnregisterPin(pin) end
    end
    Pool_HideAndClearAnchors(pool,pin)
    pin:OnReleased()
    pin.pinTemplate=nil
    if era then pin.owningMap=nil else pin:SetOwningMap(nil) end
end
local function mouseUp(pin,button,inside)
    if era then pin:OnMouseUp(button) else pin:OnMouseUp(button,inside) end
    if inside then pin:OnClick(button) end
end
function M:AcquirePin(template,...)
    if not self.pinPools[template] then
        self.pinPools[template]=CreateFramePool(self:GetPinTemplateType(template),self:GetCanvas(),template,release)
    end
    local pin,new=self.pinPools[template]:Acquire()
    if not era then pin.pinTemplate=template; pin:SetOwningMap(self) end
    if new then
        local click,motion=pin:IsMouseClickEnabled(),pin:IsMouseMotionEnabled()
        if click then
            pin:SetScript("OnMouseUp",mouseUp)
            pin:SetScript("OnMouseDown",pin.OnMouseDown)
            if not era and pin:IsObjectType("Button") then pin:SetScript("OnClick",nil) end
        end
        if motion then
            if era or not pin:DisableInheritedMotionScriptsWarning() then
                assert(pin:GetScript("OnEnter")==nil and pin:GetScript("OnLeave")==nil)
            end
            pin:SetScript("OnEnter",pin.OnMouseEnter)
            pin:SetScript("OnLeave",pin.OnMouseLeave)
        end
        pin:SetMouseClickEnabled(click)
        pin:SetMouseMotionEnabled(motion)
    end
    if era then pin.pinTemplate,pin.owningMap=template,self end
    if new then pin:OnLoad() end
    self.ScrollContainer:MarkCanvasDirty()
    pin:Show()
    pin:OnAcquired(...)
    if not era then
        pin:CheckMouseButtonPassthrough("RightButton")
        self:RegisterPin(pin)
    end
    return pin
end
function M:CalculatePinNudging(pin)
    local x,y
    if not era then
        x,y=pin:GetPosition()
        if not x then return end
    end
    pin:SetNudgeVector(nil,nil,nil,nil)
    if pin:IgnoresNudging() or pin:GetNudgeTargetFactor()<=0 then return end
    if era then x,y=pin:GetPosition() end
    local nudged=false
    local function try(source)
        if nudged or source==pin or source:IgnoresNudging() or source:GetNudgeSourceRadius()<=0 then return end
        local sx,sy=source:GetPosition()
        local dx,dy=x-sx,y-sy
        local radius=pin:GetNudgeTargetFactor()*source:GetNudgeSourceRadius()
        local distance=math.sqrt(dx*dx+dy*dy)
        if distance<radius then
            if distance==0 then dx,dy=1,0 else dx,dy=dx/distance,dy/distance end
            pin:SetNudgeVector(source:GetNudgeSourceZoomedOutMagnitude(),source:GetNudgeSourceZoomedInMagnitude(),dx,dy)
            pin:SetNudgeFactor(1-distance/radius)
            nudged=true
        end
    end
    if era then
        for source in self:EnumerateAllPins() do try(source); if nudged then break end end
    else self:ExecuteOnAllPins(try) end
end
function M:UpdatePinNudging()
    if not self:IsPinNudgingDirty() then return end
    if era then
        for pin in self:EnumeratePinsToNudge() do self:CalculatePinNudging(pin) end
    else
        local function update(pin)
            if pin:GetMap()==self then self:CalculatePinNudging(pin) end
        end
        self:ExecuteOnPinsToNudge(update,function(_,pin) update(pin) end)
    end
    self:MarkPinNudgingClean()
end
function M:RegisterPin(pin)
    if pin:IsPinSuppressor() and not tContains(self.pinSuppressors,pin) then
        table.insert(self.pinSuppressors,pin)
        self:SetPinSuppressionDirty()
    end
end
function M:UnregisterPin(pin)
    if pin:IsPinSuppressor() then
        tDeleteItem(self.pinSuppressors,pin)
        self:SetPinSuppressionDirty()
    end
    if InputUtil.IsGamepadUIEnabled() then
        exit(pin)
        tDeleteItem(self.currentPoIPins,pin)
    end
end
function M:UpdatePinSuppression()
    if not self:IsPinSuppressionDirty() then return end
    for _,s in ipairs(self:GetPinSuppressors()) do s:ResetSuppression() end
    self:ExecuteOnAllPins(function(pin)
        if pin:IsSuppressed() then return end
        for _,s in ipairs(self:GetPinSuppressors()) do
            if s:ShouldSuppressPin(pin) then
                s:TrackSuppressedPin(pin)
                pin:SetSuppressed(s)
            end
        end
    end)
    for _,s in ipairs(self:GetPinSuppressors()) do s:FinalizeSuppression() end
    self:MarkPinSuppressionClean()
end
function M:SetAllPinsByTemplateGlowing(template,glow,count)
    local pool=self.pinPools[template]
    if not pool then return end
    for pin in pool:EnumerateActive() do
        if glow then
            if pin.StartGlow then pin:StartGlow(count) end
        elseif pin.StopGlow then pin:StopGlow() end
    end
    self.ScrollContainer:MarkCanvasDirty()
end
-- Base canvas never claims gamepad focus. WorldMapMixin overrides it.
function M:IsCanvasGamepadFocus() return false end
function M:GetHoveredPin() return self.currentPoIPins[1] end
function M:ClickHoveredPins()
    if #self.currentPoIPins==0 then return false end
    for _,pin in ipairs(self.currentPoIPins) do pin:OnClick("LeftButton") end
    return true
end
function M:UpdateGamepadCursor()
    local x,y=self.ScrollContainer:GetGamepadCursorPosition()
    local current,near,exited=self.currentPoIPins,{},{}
    self:ExecuteOnAllPins(function(pin)
        local px,py=pin:GetCenter()
        if px and (x-px)^2+(y-py)^2<=12^2 then table.insert(near,pin) end
    end)
    for _,pin in ipairs(current) do
        if not tContains(near,pin) then table.insert(exited,pin) end
    end
    for _,pin in ipairs(exited) do
        exit(pin)
        tDeleteItem(current,pin)
    end
    for _,pin in ipairs(near) do
        if not tContains(current,pin) then
            if pin.OnEnter then pin:OnEnter() end
            pin:SetHighlightLocked(true)
            pin:OnMouseEnter()
            table.insert(current,pin)
        end
    end
    self.ScrollContainer:CheckForEdgePan()
end
bind("MapCanvasMixin",M)
