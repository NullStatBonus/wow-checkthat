-- Blizzard_SharedMapDataProviders and Mainline/FogOfWarFrameTemplates.lua.
local st,installed,era=...
local function bind(name,methods)
    local mixin=rawget(_G,name)
    if not mixin then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and mixin[key]==st.generated[path] then
            mixin[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_mapregions.lua"
            installed[#installed+1]=path
        end
    end
end
local function fill(pin)
    local map=pin:GetMap()
    pin:SetSize(map:DenormalizeHorizontalSize(1),map:DenormalizeVerticalSize(1))
end
local function provider(name,methods)
    local template=name.."PinTemplate"
    function methods:OnAdded(map)
        MapCanvasDataProviderMixin.OnAdded(self,map)
        local pin
        if name=="MapExploration" and not era then pin=map:AcquirePin(template,self)
        else pin=map:AcquirePin(template) end
        if name=="FogOfWar" then pin.dataProvider=self end
        pin:SetPosition(.5,.5)
        self.pin=pin
    end
    function methods:OnRemoved(map)
        -- Era clears owningMap before attempting the lookup.
        if era then MapCanvasDataProviderMixin.OnRemoved(self,map) end
        self:GetMap():RemoveAllPinsByTemplate(template)
        if not era then MapCanvasDataProviderMixin.OnRemoved(self,map) end
    end
    bind(name.."DataProviderMixin",methods)
end
local fog={}
function fog:OnLoad() self:RegisterEvent("FOG_OF_WAR_UPDATED") end
function fog:OnEvent(event)
    if event=="FOG_OF_WAR_UPDATED" then self:TryFindingBestFogOfWarID(true) end
end
function fog:OnShow() self:TryFindingBestFogOfWarID() end
fog.OnUiMapChanged=fog.OnShow
function fog:TryFindingBestFogOfWarID(force)
    local id=self:GetUiMapID()
    if id then self:SetFogOfWarID(C_FogOfWar.GetFogOfWarForMap(id),force) end
end
function fog:SetFogOfWarID(id,force)
    if force or id~=self.fogOfWarID then
        self.fogOfWarID=id
        self:UpdateFogOfWar()
    end
end
function fog:UpdateFogOfWar()
    if not self.fogOfWarID then self:Hide() return end
    local info=C_FogOfWar.GetFogOfWarInfo(self.fogOfWarID)
    self:SetFogOfWarBackgroundAtlas(info.backgroundAtlas)
    self:SetFogOfWarMaskAtlas(info.maskAtlas)
    self:SetMaskScalar(info.maskScalar)
    self:Show()
end
if not era then bind("FogOfWarFrameMixin",fog) end
provider("FogOfWar",{RefreshAllData=function(self) self.pin:OnMapChanged() end})
bind("FogOfWarPinMixin",{
    OnLoad=function(self)
        FogOfWarFrameMixin.OnLoad(self)
        self:SetAlphaLimits(1,1,1)
        self:SetIgnoreGlobalPinScale(true)
        self:UseFrameLevelType("PIN_FRAME_LEVEL_FOG_OF_WAR")
    end,
    OnCanvasScaleChanged=fill,
    OnMapChanged=function(self) self:SetUiMapID(self:GetMap():GetMapID()) end,
})

local exploration={}
function exploration:OnShow() self:RegisterEvent("MAP_EXPLORATION_UPDATED") end
function exploration:OnHide() self:UnregisterEvent("MAP_EXPLORATION_UPDATED") end
function exploration:OnEvent(event)
    if event=="MAP_EXPLORATION_UPDATED" then self:RefreshAllData() end
end
function exploration:OnMapChanged() self.pin:RefreshOverlays(true) end
function exploration:RefreshAllData(full) self.pin:RefreshOverlays(full) end
function exploration:RemoveAllData() self.pin:RemoveAllData() end
function exploration:OnGlobalAlphaChanged()
    if not self.isWaitingForLoad then self.pin:RefreshAlpha() end
end
function exploration:SetDrawLayer(layer,sub) self.drawLayer,self.subLevel=layer,sub end
function exploration:GetDrawLayer() return self.drawLayer or "ARTWORK",self.subLevel or 0 end
provider("MapExploration",exploration)
local overlay={OnCanvasSizeChanged=fill}
overlay[era and "OnLoad" or "OnAcquired"]=function(self,d)
    if not era and self.overlayTexturePool then return end
    self:SetIgnoreGlobalPinScale(true)
    self:UseFrameLevelType("PIN_FRAME_LEVEL_MAP_EXPLORATION")
    local layer,sub="ARTWORK",0
    if not era then self.dataProvider=d layer,sub=d:GetDrawLayer() end
    self.overlayTexturePool=CreateTexturePool(self,layer,sub)
    self.highlightRectPool=CreateTexturePool(self,layer,sub)
    self.textureLoadGroup=CreateFromMixins(TextureLoadingGroupMixin)
end
function overlay:RemoveAllData()
    self.overlayTexturePool:ReleaseAll()
    self.highlightRectPool:ReleaseAll()
    self.textureLoadGroup:Reset()
    self.isWaitingForLoad=nil
end
function overlay:RefreshAlpha() self:SetAlpha(self:GetMap():GetGlobalAlpha()) end
function overlay:OnUpdate()
    if self.isWaitingForLoad and self:GetMap():AreDetailLayersLoaded() and self.textureLoadGroup:IsFullyLoaded() then
        self:RefreshAlpha()
        self.isWaitingForLoad=nil
        self.textureLoadGroup:Reset()
    end
    if self:IsMouseOver() then self:RefreshMouseOverOverlays() end
end
function overlay:RefreshMouseOverOverlays()
    local index
    for rect in self.highlightRectPool:EnumerateActive() do
        if rect:IsMouseOver() then index=rect.index break end
    end
    for rect in self.highlightRectPool:EnumerateActive() do rect.texture:SetShown(index==rect.index) end
end
function overlay:OnCanvasScaleChanged()
    if self.layerIndex~=self:GetMap():GetCanvasContainer():GetCurrentLayerIndex() then self:RefreshOverlays() end
end
local function tile(remaining,size)
    if remaining>size then return size,1 end
    local file=16
    while file<remaining do file=file*2 end
    return remaining,remaining/file
end
function overlay:RefreshOverlays(full)
    local wait=full or not era and self.isWaitingForLoad
    self:RemoveAllData()
    if wait then self.isWaitingForLoad=true self:SetAlpha(0) end
    local map=self:GetMap()
    local rows=C_MapExplorationInfo.GetExploredMapTextures(map:GetMapID())
    if not rows then return end
    local layer,sub="ARTWORK",0
    if not era then layer,sub=self.dataProvider:GetDrawLayer() end
    self.layerIndex=map:GetCanvasContainer():GetCurrentLayerIndex()
    local art=C_Map.GetMapArtLayers(map:GetMapID())[self.layerIndex]
    for index,row in ipairs(rows) do
        local z=sub+(not era and row.isDrawOnTopLayer and 1 or 0)
        local id=1
        for y=0,row.textureHeight-1,art.tileHeight do
            local h,v=tile(row.textureHeight-y,art.tileHeight)
            for x=0,row.textureWidth-1,art.tileWidth do
                local w,u=tile(row.textureWidth-x,art.tileWidth)
                local t=self.overlayTexturePool:Acquire()
                if not era then map:AddMaskableTexture(t) end
                t:SetSize(w,h)
                t:SetTexCoord(0,u,0,v)
                t:SetPoint("TOPLEFT",row.offsetX+x,-row.offsetY-y)
                t:SetTexture(row.fileDataIDs[id],nil,nil,"TRILINEAR")
                id=id+1
                t:SetDrawLayer(layer,z+(row.isShownByMouseOver and 1 or 0))
                t:SetShown(not row.isShownByMouseOver)
                if row.isShownByMouseOver then
                    local rect,hit=self.highlightRectPool:Acquire(),row.hitRect
                    if not era then map:AddMaskableTexture(rect) end
                    rect:SetSize(hit.right-hit.left,hit.bottom-hit.top)
                    rect:SetPoint("TOPLEFT",hit.left,-hit.top)
                    rect.index,rect.texture=index,t
                elseif full then self.textureLoadGroup:AddTexture(t) end
            end
        end
    end
end
bind("MapExplorationPinMixin",overlay)

local function cursor(map)
    if not era and InputUtil.IsGamepadUIEnabled() and (map:HasGamepadCursorInput() or not map:IsCanvasMouseFocusOrPinFocus()) then
        return map:GetNormalizedGamepadCursorPosition()
    end
    return map:GetNormalizedCursorPosition()
end
provider("MapHighlight",{RefreshAllData=function(self)
    if not era then self.pin:SetupHighlightPulse() end
    self.pin:Refresh()
end})
local highlight={OnCanvasSizeChanged=fill}
function highlight:OnLoad() self:UseFrameLevelType("PIN_FRAME_LEVEL_MAP_HIGHLIGHT") end
local function draw(pin,t,file,atlas,u,v,w,h,x,y)
    if not atlas and not (file and file>0) then t:Hide() return false end
    t:SetTexCoord(0,u,0,v)
    t:ClearAllPoints()
    local width,height=pin:GetSize()
    if atlas then
        t:SetAtlas(atlas,true,"TRILINEAR")
        t:SetPoint("CENTER",(x+w/2-.5)*width,-(y+h/2-.5)*height)
    else
        t:SetTexture(file,nil,nil,"TRILINEAR")
        if w*width<=0 or h*height<=0 then return end
        t:SetSize(w*width,h*height)
        t:SetPoint("TOPLEFT",x*width,-y*height)
    end
    t:Show()
    return true
end
local function resume(pin)
    if pin.hasPulseTexture and not pin.MapPulse:IsPlaying() then
        pin.PulseTexture:Show()
        pin.MapPulse:Restart()
    end
end
function highlight:SetupHighlightPulse()
    local shown=draw(self,self.PulseTexture,C_Map.GetMapHighlightPulseInfo(self:GetMap():GetMapID()))
    self.hasPulseTexture=shown or false
    if shown then self.MapPulse:Restart()
    elseif shown==false and self.MapPulse:IsPlaying() then self.MapPulse:Stop() end
end
function highlight:Refresh()
    local map=self:GetMap()
    local shown=draw(self,self.HighlightTexture,C_Map.GetMapHighlightInfoAtPosition(map:GetMapID(),cursor(map)))
    if era then return end
    if shown and self.MapPulse:IsPlaying() then
        self.MapPulse:Stop()
        self.PulseTexture:Hide()
    elseif shown==false then resume(self) end
end
function highlight:OnUpdate()
    if era then
        if self:IsMouseOver() then self:Refresh() end
    elseif self:GetMap():IsCanvasMouseFocus() then
        self:Refresh()
        if self.handledMouseLeave then self.handledMouseLeave=false end
    elseif not self.handledMouseLeave then
        self.HighlightTexture:Hide()
        resume(self)
        self.handledMouseLeave=true
    end
end
bind("MapHighlightPinMixin",highlight)

local area={}
function area:GetOffsetY() return self.offsetY or -10 end
function area:SetOffsetY(y)
    self.offsetY=y
    if self.Label then self.Label:SetPoint("TOP",self:GetMap(),0,y) end
end
function area:OnSetAreaLabel(...) self.Label:SetLabel(...) end
function area:OnClearAreaLabel(...) self.Label:ClearLabel(...) end
function area:RemoveAllData() self.Label:ClearAllLabels() end
function area:OnAdded(map)
    MapCanvasDataProviderMixin.OnAdded(self,map)
    local parent=map:GetCanvasContainer()
    if not self.Label then
        local f=CreateFrame("Frame",nil,parent,"AreaLabelFrameTemplate")
        self.Label=f
        if not f.labelInfoByType then
            Mixin(f,AreaLabelFrameMixin)
            f.Name,f.Description,f.Texture=f:CreateFontString(nil,"ARTWORK","WorldMapTextFont"),f:CreateFontString(nil,"ARTWORK","SubZoneTextFont"),f:CreateTexture()
            f:OnLoad()
        end
        if era then
            self.setAreaLabelCallback=function(_,...) self.Label:SetLabel(...) end
            self.clearAreaLabelCallback=function(_,...) self.Label:ClearLabel(...) end
        end
    else self.Label:SetParent(parent) end
    self.Label:SetPoint("TOP",parent,0,self:GetOffsetY())
    if not era then self.Label:SetFrameStrata("HIGH") end
    self.Label.dataProvider=self
    map:RegisterCallback("SetAreaLabel",self.setAreaLabelCallback or self.OnSetAreaLabel,self)
    map:RegisterCallback("ClearAreaLabel",self.clearAreaLabelCallback or self.OnClearAreaLabel,self)
    self.Label:Show()
end
function area:OnRemoved(map)
    if era then MapCanvasDataProviderMixin.OnAdded(self,map) end
    map:UnregisterCallback("SetAreaLabel",self)
    map:UnregisterCallback("ClearAreaLabel",self)
    self.Label.dataProvider=nil
    self.Label:ClearAllPoints()
    self.Label:Hide()
    if not era then MapCanvasDataProviderMixin.OnRemoved(self,map) end
end
bind("AreaLabelDataProviderMixin",area)
local label={}
function label:OnLoad() self.labelInfoByType={} end
local function equal(a,b) return a==b or a and b and a:IsEqualTo(b) end
function label:SetLabel(key,name,desc,color,descColor,texture)
    local info=self.labelInfoByType[key] or {}
    self.labelInfoByType[key]=info
    if info.name~=name or info.description~=desc or not equal(info.nameColor,color) or not equal(info.descriptionColor,descColor) then
        info.name,info.description=name,desc
        info.nameColor,info.descriptionColor,info.textureInfo=color,descColor,texture
        self.dirty=true
    end
end
function label:ClearLabel(key)
    if self.labelInfoByType[key] then self:SetLabel(key,nil) end
end
function label:ClearAllLabels()
    wipe(self.labelInfoByType)
    self.dirty=true
end
function label:GetHighestPriorityLabelInfo()
    for key=4,1,-1 do
        local info=self.labelInfoByType[key]
        if info and info.name then return info end
    end
end
function label:IsDirty()
    local info=self:GetHighestPriorityLabelInfo()
    if info and type(info.description)=="function" then return true end
    return self.dirty
end
function label:EvaluateLabels()
    if era and not self.dirty or not era and not self:IsDirty() then return end
    self.dirty=false
    local info=label.GetHighestPriorityLabelInfo(self)
    if not info then
        self.Name:SetText("")
        self.Description:SetText("")
        self.Texture:Hide()
        return
    end
    self.Name:SetText(info.name)
    local desc=info.description
    self.Description:SetText(not era and type(desc)=="function" and desc() or desc)
    self.Name:SetVertexColor((info.nameColor or AREA_NAME_FONT_COLOR):GetRGB())
    self.Description:SetVertexColor((info.descriptionColor or AREA_DESCRIPTION_FONT_COLOR):GetRGB())
    local texture=info.textureInfo
    if texture then
        self.Texture:SetAtlas(texture.atlas)
        self.Texture:SetSize(texture.width,texture.height)
        self.Texture:Show()
    else self.Texture:Hide() end
end
local function levels(low,high,level,pet)
    local color
    if not level then color=QuestDifficultyColors.header
    elseif level<low then
        if pet then color=GetRelativeDifficultyColor(level,low+2) else color=GetQuestDifficultyColor(low) end
    elseif level>high then
        if pet then color=GetRelativeDifficultyColor(level,high) else color=GetQuestDifficultyColor(high-2) end
    else color=QuestDifficultyColors.difficult end
    -- Era UIParent.ConvertRGBtoColorString space-pads channels. Forever ColorUtil zero-pads.
    local code=string.format(era and "|cff%2x%2x%2x" or "|cff%02x%02x%02x",color.r*255,color.g*255,color.b*255)
    return code..(pet and "(" or " (")..(low==high and high or low.."-"..high)..")"..FONT_COLOR_CODE_CLOSE
end
function label:OnUpdate()
    self:ClearLabel(3)
    local map=self.dataProvider:GetMap()
    if map:IsCanvasMouseFocus() then
        local id=map:GetMapID()
        local x,y=cursor(map)
        local info=C_Map.GetMapInfoAtPosition(id,x,y)
        local name,desc
        if info and info.mapID~=id then
            name=info.name
            local low,high,minPet,maxPet=C_Map.GetMapLevels(info.mapID)
            if name and low and high and low>0 and high>0 then name=name..levels(low,high,UnitLevel("player")) end
            if not era and minPet and maxPet and minPet>0 and maxPet>0 and not C_GameRules.IsGameRuleActive(Enum.GameRule.PetBattlesDisabled) then
                local locked=select(5,C_PetJournal.GetPetLoadOutInfo(Enum.PetbattleSlot.Slot_0))
                if not locked and GetCVarBool("showTamers") then
                    desc=WORLD_MAP_WILDBATTLEPET_LEVEL..levels(minPet,maxPet,C_PetJournal.GetPetTeamAverageLevel(),true)
                end
            end
        else name=MapUtil.FindBestAreaNameAtMouse(id,x,y) end
        if name then self:SetLabel(3,name,desc) end
    end
    self:EvaluateLabels()
end
bind("AreaLabelFrameMixin",label)
