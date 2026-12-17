-- Blizzard_SharedXMLBase/Rectangle.lua and Blizzard_MapCanvas/MapCanvas_ScrollContainerMixin.lua.
local st,installed,era=...
local g=_G
local function bind(name,t,methods)
    for k,fn in pairs(methods) do
        local path=name and name.."."..k or k
        if st.generated[path] and t[k]==st.generated[path] then
            t[k]=fn
            installed[#installed+1]=path
            st.generated[path],st.installedFrom[path]=nil,"fake_mapscroll.lua"
        end
    end
end
local R={}
function R:SetSides(l,r,t,b) self.left,self.right,self.top,self.bottom=l,r,t,b end
function R:OnLoad(l,r,t,b) self:SetSides(l or 0,r or 0,t or 0,b or 0) end
function R:Reset() self:SetSides(0,0,0,0) end
function R:Adjust(l,r,t,b) self:SetSides(self.left+l,self.right+r,self.top+t,self.bottom+b) end
function R:Stretch(x,y) self:Adjust(-x,x,-y,y) end
function R:Move(x,y) self:Adjust(x,x,y,y) end
function R:IsEmpty() return self.left==self.right or self.top==self.bottom end
function R:IsInsideOut() return self.left>self.right or self.top>self.bottom end
function R:EnclosesPoint(x,y) return self.left<=x and x<=self.right and self.top<=y and y<=self.bottom end
function R:EnclosesRect(r) return self:EnclosesPoint(r:GetLeft(),r:GetTop()) and self:EnclosesPoint(r:GetRight(),r:GetBottom()) end
function R:IntersectsRect(r) return not (self.left>r.right or self.right<r.left or self.top>r.bottom or self.bottom<r.top) end
for _,side in ipairs({"Left","Right","Top","Bottom"}) do
    local key=side:lower()
    R["Get"..side]=function(self) return self[key] end
    R["Set"..side]=function(self,v) self[key]=v end
end
function R:GetWidth() return self.right-self.left end
function R:GetHeight() return self.bottom-self.top end
function R:GetCenterH() return g.Lerp(self.left,self.right,.5) end
function R:GetCenterV() return g.Lerp(self.top,self.bottom,.5) end
function R:GetCenter() return self:GetCenterH(),self:GetCenterV() end
function R:SetWidth(w) self.right=self.left+w end
function R:SetHeight(h) self.bottom=self.top+h end
function R:SetSize(w,h) self:SetWidth(w); self:SetHeight(h) end
function R:SetCenter(x,y)
    local w,h=self:GetWidth()/2,self:GetHeight()/2
    self:SetSides(x-w,x+w,y-h,y+h)
end
bind("RectangleMixin",g.RectangleMixin,R)
bind(nil,g,{CreateRectangle=function(...)
    local r=g.CreateFromMixins(g.RectangleMixin)
    r:OnLoad(...)
    return r
end})

local M={}
local fast="SCALING_MODE_TRANSLATE_FASTER_THAN_SCALE"
function M:OnLoad()
    self.targetScrollX,self.targetScrollY=.5,.5
    self.zoomAmountPerMouseWheelDelta=.075
    self.mouseWheelZoomMode=g.MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_FULL
    self:SetScalingMode(fast)
    self.normalizedZoomLerpAmount,self.normalizedPanXLerpAmount,self.normalizedPanYLerpAmount=.15,.15,.15
    self.mouseButtonInfo={LeftButton={down=false},RightButton={down=false}}
    if not era then
        self:OnShow()
        self.gamepadScrollSpeed={X=0,Y=0}
        self.gamepadZoom,self.gamepadPanMagnitude,self.hasInitializedGamepadCursor=0,1,false
    end
end
function M:OnHide()
    for _,info in pairs(self.mouseButtonInfo) do info.down=false end
    self.currentScale,self.currentScrollX,self.currentScrollY=nil,nil,nil
    if not era then self.hasInitializedGamepadCursor=false end
end
function M:SetScalingMode(mode) self.scalingMode=mode end
function M:ScalingMode() return self.scalingMode end
function M:SetMouseWheelZoomMode(mode) self.mouseWheelZoomMode=mode end
for _,key in ipairs({"ZoomInstantly","PanOnClick","NavigateOnClick","ZoomInOnClick","NavigateIgnoreZoneMapPositionData"}) do
    local field=key=="NavigateIgnoreZoneMapPositionData" and "ignoreZoneMapPositionData" or "should"..key
    M["SetShould"..key]=function(self,v) self[field]=v end
    M["Should"..key]=function(self) return not not self[field] end
end
function M:GetMap() return self:GetParent() end
function M:GetCanvasScale()
    if self.currentScale and (era or self.currentScale~=0) then return self.currentScale end
    if self.targetScale and (era or self.targetScale~=0) then return self.targetScale end
    return 1
end
function M:GetCurrentScrollX() return self.currentScrollX or self.targetScrollX end
function M:GetCurrentScrollY() return self.currentScrollY or self.targetScrollY end
function M:HasZoomLevels() return not not self.zoomLevels end
function M:GetScaleForMaxZoom() return self.zoomLevels[#self.zoomLevels].scale end
function M:GetScaleForMinZoom() return self.zoomLevels[1].scale end
function M:IsZoomingIn() return self:GetCanvasScale()<self.targetScale end
function M:IsZoomingOut() return self:GetCanvasScale()>self.targetScale end
function M:IsAtMaxZoom() return self:GetCanvasScale()==self:GetScaleForMaxZoom() end
function M:IsAtMinZoom() return self:GetCanvasScale()==self:GetScaleForMinZoom() end
function M:CanPan() return self:GetCanvasScale()>self.baseScale end
function M:IsPanning() return self.mouseButtonInfo.LeftButton.down and not self:IsZoomingOut() and self:CanPan() end
function M:GetCanvasZoomPercent() return g.PercentageBetween(self:GetCanvasScale(),self:GetScaleForMinZoom(),self:GetScaleForMaxZoom()) end
for axis,extent in pairs({Horizontal="GetWidth",Vertical="GetHeight"}) do
    local get,set="Get"..axis.."Scroll","Set"..axis.."Scroll"
    M["Normalize"..axis.."Size"]=function(self,size) return size/self.Child[extent](self.Child) end
    M["Denormalize"..axis.."Size"]=function(self,size) return size*self.Child[extent](self.Child) end
    M["SetNormalized"..axis.."Scroll"]=function(self,amount)
        self[set](self,amount*self.Child[extent](self.Child)-self[extent](self)*.5/self:GetCanvasScale())
    end
    M["GetNormalized"..axis.."Scroll"]=function(self)
        return (self[get](self)+self[extent](self)*.5/self:GetCanvasScale())/self.Child[extent](self.Child)
    end
end
function M:CalculateViewRect(scale)
    local x,y=self:NormalizeHorizontalSize(self:GetHorizontalScroll()),self:NormalizeVerticalSize(self:GetVerticalScroll())
    return g.CreateRectangle(x,x+self:NormalizeHorizontalSize(self:GetWidth()/scale),y,y+self:NormalizeVerticalSize(self:GetHeight()/scale))
end
function M:GetMinZoomViewRect() return self:CalculateViewRect(self:GetScaleForMinZoom()) end
function M:GetMaxZoomViewRect() return self:CalculateViewRect(self:GetScaleForMaxZoom()) end
function M:GetViewRect()
    self.viewRect=self.viewRect or self:CalculateViewRect(self:GetCanvasScale())
    return self.viewRect
end
function M:MarkAreaTriggersDirty() self.areaTriggersDirty=true end
function M:MarkViewRectDirty() self.viewRect=nil end
function M:MarkCanvasDirty()
    if self.currentScale==self.targetScale then self.currentScale=nil end
    if self.currentScrollX==self.targetScrollX then self.currentScrollX=nil end
    if self.currentScrollY==self.targetScrollY then self.currentScrollY=nil end
end
function M:CalculateZoomScaleAndPositionForAreaInViewRect(l,r,t,b,sl,sr,st,sb)
    local w,h=(r-l)/(sr-sl),(b-t)/(st-sb)
    return self:GetWidth()/w/self.Child:GetWidth(),l+w*(.5-sl),b+h*(sb-.5)
end
function M:CreateZoomLevels()
    local layers=g.C_Map.GetMapArtLayers(self.mapID)
    self.baseScale=math.min(self:GetWidth()/layers[1].layerWidth,self:GetHeight()/layers[1].layerHeight)
    self.zoomLevels={}
    local scale=0
    for i,layer in ipairs(layers) do
        local delta=layer.maxScale-layer.minScale
        local steps=delta>0 and 1+layer.additionalZoomSteps or 0
        for j=0,steps do
            scale=math.max(layer.minScale+(steps>0 and delta/steps*j or 0),scale+.01)
            local value=scale*self.baseScale
            self.zoomLevels[#self.zoomLevels+1]={scale=not era and value==0 and 1 or value,layerIndex=i}
        end
    end
end
function M:GetZoomLevelIndexForScale(scale)
    local index=1
    for i,level in ipairs(self.zoomLevels) do
        if scale<level.scale then break end
        index=i
    end
    return index
end
function M:GetCurrentLayerIndex() return self.zoomLevels[self:GetZoomLevelIndexForScale(self:GetCanvasScale())].layerIndex end
function M:GetCurrentZoomRange()
    local i=self:GetZoomLevelIndexForScale(self:GetCanvasScale())
    return self.zoomLevels[math.max(1,i-1)].scale,self.zoomLevels[math.min(#self.zoomLevels,i+1)].scale
end
function M:AdjustDetailLayerAlpha(pool)
    local scale=self:GetCanvasScale()
    local i=self:GetZoomLevelIndexForScale(scale)
    local lo,hi=self.zoomLevels[i],self.zoomLevels[i]
    if self:IsZoomingIn() then hi=self.zoomLevels[i+1] or hi
    elseif self:IsZoomingOut() then lo=self.zoomLevels[i-1] or lo end
    for layer in pool:EnumerateActive() do
        local index=layer:GetLayerIndex()
        layer:SetLayerAlpha(index==lo.layerIndex and 1 or index==hi.layerIndex and g.PercentageBetween(scale,lo.scale,hi.scale) or 0)
    end
end
function M:SetZoomTarget(value)
    self.zoomTarget=value
    self.targetScale=g.Clamp(value,self:GetScaleForMinZoom(),self:GetScaleForMaxZoom())
end
function M:RefreshCanvasScale() self:SetZoomTarget(self.zoomTarget or 0) end
function M:CalculateScaleExtents()
    local lo,hi=self:GetCurrentZoomRange()
    self.targetScale=g.Clamp(self.targetScale or lo,lo,hi)
end
function M:CalculateScrollExtentsAtScale(scale)
    local x=self:NormalizeHorizontalSize(self:GetWidth()*.5/scale)
    local y=self:NormalizeVerticalSize(self:GetHeight()*.5/scale)
    if not era then x,y=math.min(.5,x),math.min(.5,y) end
    return x,1-x,y,1-y
end
function M:CalculateScrollExtents()
    self.scrollXExtentsMin,self.scrollXExtentsMax,self.scrollYExtentsMin,self.scrollYExtentsMax=self:CalculateScrollExtentsAtScale(self:GetCanvasScale())
end
function M:SetCanvasSize(w,h)
    self.Child:SetSize(w,h)
    self.Child.TiledBackground:SetSize(w*2,h*2)
    self:GetMap():SetPinPostProcessDirty()
    self:CalculateScaleExtents()
    self:CalculateScrollExtents()
    self:GetMap():OnCanvasSizeChanged()
end
function M:SetMapID(id)
    self.mapID=id
    if not era then g.EventRegistry:TriggerEvent("MapCanvas.MapSet",id) end
    self:OnCanvasSizeChanged()
    if not era then self:GetMap():AddMaskableTexture(self.Child.TiledBackground) end
end
function M:OnCanvasSizeChanged()
    if not self.mapID then return end
    self:CreateZoomLevels()
    self.Child.TiledBackground:SetAtlas(g.C_Map.GetMapArtBackgroundAtlas(self.mapID),true)
    local layer=g.C_Map.GetMapArtLayers(self.mapID)[1]
    self:SetCanvasSize(layer.layerWidth,layer.layerHeight)
    self:ResetZoom(not era and g.InputUtil.IsGamepadUIEnabled())
    if not era and g.SoftCursor:IsShown() then g.SoftCursor:RefreshBounds() end
end
local function setScale(s,scale,x,y)
    s.currentScale=scale
    s.Child:SetScale(scale)
    s:CalculateScrollExtents()
    if x then
        s:SetNormalizedHorizontalScroll(x)
        s:SetNormalizedVerticalScroll(y)
    end
end
local function dirty(s)
    s:MarkAreaTriggersDirty()
    s:MarkViewRectDirty()
end
local function clamp(s,x,y)
    return g.Clamp(x,s.scrollXExtentsMin,s.scrollXExtentsMax),g.Clamp(y,s.scrollYExtentsMin,s.scrollYExtentsMax)
end
function M:InstantPanAndZoom(scale,x,y,ignoreRatio)
    if era or not ignoreRatio then
        local ratio=self:GetCanvasScale()/scale
        x,y=g.Lerp(x,self:GetCurrentScrollX() or .5,ratio),g.Lerp(y,self:GetCurrentScrollY() or .5,ratio)
    end
    self.targetScale=scale
    setScale(self,scale)
    x,y=clamp(self,x,y)
    self.targetScrollX,self.targetScrollY=x,y
    self.currentScrollX,self.currentScrollY=x,y
    self:SetNormalizedHorizontalScroll(x)
    self:SetNormalizedVerticalScroll(y)
    self:GetMap():OnCanvasScaleChanged()
    dirty(self)
end
function M:ResetZoom(ignoreRatio) self:InstantPanAndZoom(self.zoomLevels[1].scale,.5,.5,ignoreRatio) end
local function zoom(s,up)
    local lo,hi=s:GetCurrentZoomRange()
    local scale=up and hi or lo
    if up and scale>s:GetCanvasScale() or not up and scale<s:GetCanvasScale() then
        if s:ShouldZoomInstantly() then s:InstantPanAndZoom(scale,s.targetScrollX,s.targetScrollY)
        else
            s:SetZoomTarget(scale)
            if not up then s:SetPanTarget(.5,.5) end
        end
    end
end
function M:ZoomIn() zoom(self,true) end
function M:ZoomOut() zoom(self,false) end
function M:GetCursorPosition() local x,y=g.GetCursorPosition(); return x,y end
local function cursor(s,x,y)
    local scale=s:GetCanvasScale()
    return s:NormalizeHorizontalSize(x/scale-(s.Child:GetLeft() or 0)),s:NormalizeVerticalSize((s.Child:GetTop() or 0)-y/scale)
end
function M:NormalizeUIPosition(x,y)
    x,y=cursor(self,x,y)
    return g.Saturate(x),g.Saturate(y)
end
function M:GetNormalizedCursorPosition() return self:NormalizeUIPosition(self:GetCursorPosition()) end
function M:GetNormalizedMouseDelta(button)
    local info=self.mouseButtonInfo[button]
    if not info then return 0,0 end
    local x,y=self:GetCursorPosition()
    return self:NormalizeHorizontalSize(info.lastX-x)/self:GetCanvasScale(),self:NormalizeVerticalSize(y-info.lastY)/self:GetCanvasScale()
end
function M:OnMouseDown(button)
    local info=self.mouseButtonInfo[button]
    if info then
        info.down=true
        info.lastX,info.lastY=self:GetCursorPosition()
        info.startX,info.startY=info.lastX,info.lastY
    end
    if button=="LeftButton" then
        if self:IsPanning() then
            self.currentScrollX,self.currentScrollY=self:GetNormalizedHorizontalScroll(),self:GetNormalizedVerticalScroll()
            self.targetScrollX,self.targetScrollY=self.currentScrollX,self.currentScrollY
        end
        self.accumulatedMouseDeltaX,self.accumulatedMouseDeltaY=0,0
    end
end
function M:WouldCursorPositionBeClick(button,x,y)
    local info=self.mouseButtonInfo[button]
    return info and info.down and (x-info.startX)^2+(y-info.startY)^2<=(era and 10 or 20) or false
end
local function panPoint(s,x,y)
    if s:ShouldZoomInstantly() then return x,y end
    local _,hi=s:GetCurrentZoomRange()
    local l,r,t,b=s:CalculateScrollExtentsAtScale(hi)
    return g.Clamp(x,l,r),g.Clamp(y,t,b)
end
function M:FindBestLocationForClick()
    local x,y=self:GetCursorPosition()
    if not self:WouldCursorPositionBeClick("LeftButton",x,y) then return end
    x,y=cursor(self,x,y)
    local info=g.C_Map.GetMapInfoAtPosition(self.mapID,x,y)
    if info and info.mapID~=self.mapID then
        if era then
            local l,r,t,b=g.C_Map.GetMapRectOnMap(info.mapID,self.mapID)
            x,y=(l+r)*.5,(t+b)*.5
        else x,y=g.MapUtil.GetMapCenterOnMap(info.mapID,self.mapID) end
    end
    return panPoint(self,x,y)
end
function M:TryPanOrZoomOnClick()
    if not self.mapID then return false end
    local zooming=self:ShouldZoomInOnClick() and not self:IsAtMaxZoom() and not self:IsZoomingIn() and not self:IsZoomingOut()
    if zooming or self:ShouldPanOnClick() then
        local x,y=self:FindBestLocationForClick()
        if x and y then
            self:SetPanTarget(x,y)
            if zooming then self:ZoomIn() end
            return true
        end
    end
    return false
end
function M:AccumulateMouseDeltas(dt,x,y)
    local function sample(old,d) return ((old*d<0 and 0 or old)+d*250)/(100*dt*60) end
    self.accumulatedMouseDeltaX=sample(self.accumulatedMouseDeltaX,x)
    self.accumulatedMouseDeltaY=sample(self.accumulatedMouseDeltaY,y)
end
function M:OnMouseUp(button)
    local x,y=self:GetCursorPosition()
    local click=self:WouldCursorPositionBeClick(button,x,y)
    local map=self:GetMap()
    if click and not map:ProcessCanvasClickHandlers(button,self:NormalizeUIPosition(x,y)) then
        local navigate=self:ShouldNavigateOnClick()
        if button=="LeftButton" then
            if navigate then
                if era then map:NavigateToCursor() else navigate=map:NavigateToCursor(self:ShouldNavigateIgnoreZoneMapPositionData()) end
            end
            if not navigate and self:ShouldZoomInOnClick() then self:TryPanOrZoomOnClick() end
        elseif button=="RightButton" and self:IsMouseOver() then
            if navigate and (era or not self:ShouldNavigateIgnoreZoneMapPositionData()) then map:NavigateToParentMap() end
            if (not era or not navigate) and self:ShouldZoomInOnClick() then self:ZoomOut() end
        end
    elseif not click and button=="LeftButton" and not self:TryPanOrZoomOnClick() and self:IsPanning() then
        self:AccumulateMouseDeltas(g.GetTickTime(),self:GetNormalizedMouseDelta(button))
        self.targetScrollX,self.targetScrollY=clamp(self,self.targetScrollX+self.accumulatedMouseDeltaX,self.targetScrollY+self.accumulatedMouseDeltaY)
    end
    if self.mouseButtonInfo[button] then self.mouseButtonInfo[button].down=false end
end
function M:ShouldAdjustTargetPanOnMouseWheel(delta)
    if self.mouseWheelZoomMode==g.MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_SMOOTH then return true end
    if delta>0 then return not self:IsAtMaxZoom() and (self:ShouldZoomInstantly() or not self:IsZoomingIn()) end
    return not self:IsAtMinZoom() and (self:ShouldZoomInstantly() or not self:IsZoomingOut())
end
function M:OnMouseWheel(delta)
    local mode=self.mouseWheelZoomMode
    if mode==g.MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_NONE then return end
    if self:ShouldAdjustTargetPanOnMouseWheel(delta) then
        self:SetPanTarget(panPoint(self,cursor(self,self:GetCursorPosition())))
    end
    if mode==g.MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_SMOOTH then
        self:SetZoomTarget(self:GetCanvasScale()+self.zoomAmountPerMouseWheelDelta*delta)
    elseif mode==g.MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_FULL then zoom(self,delta>0) end
end
function M:CalculateLerpScaling()
    if self:ScalingMode()=="SCALING_MODE_LINEAR" then return 1,1,1 end
    if self:ScalingMode()~=fast then return end
    local lo,hi=self:GetCurrentZoomRange()
    local z=math.abs(self:GetCanvasScale()-self.targetScale)/(hi==lo and 1 or hi-lo)*(self:IsZoomingOut() and 1.5 or .01)
    local x=math.abs(self:GetCurrentScrollX()-self.targetScrollX)
    local y=math.abs(self:GetCurrentScrollY()-self.targetScrollY)
    local max=math.max(x,y,z)
    if max==0 then return 1,1,1 end
    return z/max,x/max,y/max
end
local function advance(value,target,weight,instant)
    if not value or instant or math.abs(value-target)<.0001 then return target end
    return g.FrameDeltaLerp(value,target,weight)
end
function M:OnUpdate(dt)
    if not era and self:IsGamepadZooming() then
        local x,y=cursor(self,self:GetGamepadCursorPosition())
        self:SetZoomTarget(self:GetCanvasScale()+self.gamepadZoom*dt)
        self:SetPanTarget(x,y)
        self:InstantPanAndZoom(self.targetScale,x,y)
    end
    if self:IsPanning() then
        local dx,dy=self:GetNormalizedMouseDelta("LeftButton")
        self.targetScrollX,self.targetScrollY=clamp(self,self.targetScrollX+dx,self.targetScrollY+dy)
        self:AccumulateMouseDeltas(dt,dx,dy)
    end
    local x,y=self:GetCursorPosition()
    for _,info in pairs(self.mouseButtonInfo) do info.lastX,info.lastY=x,y end
    local z,sx,sy=self:CalculateLerpScaling()
    if self.currentScale~=self.targetScale then
        local scale=advance(self.currentScale,self.targetScale,self.normalizedZoomLerpAmount*z)
        setScale(self,scale,self:GetNormalizedHorizontalScroll(),self:GetNormalizedVerticalScroll())
        self:GetMap():OnCanvasScaleChanged()
        dirty(self)
    end
    if not era and self:HasGamepadScrollSpeed() then
        local scale=self:GetCanvasScale()
        self:SetPanTarget(self.targetScrollX+self.gamepadScrollSpeed.X*dt/(self:GetWidth()*scale),
            self.targetScrollY-self.gamepadScrollSpeed.Y*dt/(self:GetHeight()*scale))
        self:InstantPanAndZoom(self.currentScale,self.targetScrollX,self.targetScrollY,true)
    end
    local moved=false
    if not self.currentScrollX or self.currentScrollX~=self.targetScrollX then
        self.currentScrollX=advance(self.currentScrollX,self.targetScrollX,self.normalizedPanXLerpAmount*sx,self:IsPanning())
        self:SetNormalizedHorizontalScroll(self.currentScrollX)
        dirty(self)
        moved=true
    end
    if not self.currentScrollY or self.currentScrollY~=self.targetScrollY then
        self.currentScrollY=advance(self.currentScrollY,self.targetScrollY,self.normalizedPanYLerpAmount*sy,self:IsPanning())
        self:SetNormalizedVerticalScroll(self.currentScrollY)
        dirty(self)
        moved=true
    end
    if moved then self:GetMap():OnCanvasPanChanged() end
    if self.areaTriggersDirty then
        self.areaTriggersDirty=false
        self:GetMap():UpdateAreaTriggers(self:GetViewRect())
    end
    if not era and self.gamepadCursorLinesActive then self:UpdateGamepadCursorLines() end
end

-- Forever gamepad state and cursor overlay.
function M:OnShow()
    self.maxGamepadScrollSpeed=g.GetCVarNumberOrDefault("GamepadMapScrollSpeed")
    self.maxGamepadScrollSpeedFullScreen=g.GetCVarNumberOrDefault("GamepadMapScrollSpeedFullScreen")
    self.gamepadZoomSpeed=g.GetCVarNumberOrDefault("GamepadMapZoomSpeed")
end
function M:SetGamepadScrollSpeed(x,y) self.gamepadScrollSpeed.X,self.gamepadScrollSpeed.Y=x,y end
function M:HasGamepadScrollSpeed() return self.gamepadScrollSpeed.X~=0 or self.gamepadScrollSpeed.Y~=0 end
function M:IsGamepadZooming() return self.gamepadZoom~=0 end
function M:IsGamepadZoomingOut() return self.gamepadZoom<0 end
function M:SetGamepadZoom(value) self.gamepadZoom=value*self.gamepadZoomSpeed end
M.GamepadZoom=M.SetGamepadZoom
function M:SetGamepadPanMagnitude(value) self.gamepadPanMagnitude=g.Clamp(value,0,1) end
function M:GetTraversalSpeedMultiplier() return .5+.5*self.gamepadPanMagnitude^1.5 end
function M:GetGamepadMaxScrollSpeed()
    local map=self:GetMap()
    if map.IsMaximized and map:IsMaximized() then return self.maxGamepadScrollSpeedFullScreen end
    return self.maxGamepadScrollSpeed
end
function M:RefreshGamepadScrollSpeed()
    if g.SoftCursor:IsShown() then g.SoftCursor:SetMaxSpeed(self:GetGamepadMaxScrollSpeed()) end
end
function M:HasGamepadCursorInput() return g.SoftCursor:IsMoving() end
function M:GetGamepadCursorPosition()
    if not g.SoftCursor:IsShown() then return 0,0 end
    local l,b,w,h=g.SoftCursor:GetRect()
    return l+w*.5,b+h*.5
end
function M:GetNormalizedGamepadCursorPosition()
    if not g.SoftCursor:IsShown() then return self:NormalizeUIPosition(0,0) end
    return self:NormalizeUIPosition(g.SoftCursor:GetPosition())
end
function M:CreateGamepadCursorLines()
    if self.gamepadCursorLines then return end
    local overlay=g.CreateFrame("Frame",nil,self)
    overlay:SetAllPoints(self)
    overlay:SetFrameLevel(self.Child:GetFrameLevel()+1)
    overlay:SetClipsChildren(true)
    self.gamepadOverlayFrame=overlay
    self.gamepadCursorLines={}
    for _,side in ipairs({"left","right","top","bottom"}) do
        local line=overlay:CreateTexture(nil,"OVERLAY")
        line:SetColorTexture(g.NORMAL_FONT_COLOR:GetRGBA())
        self.gamepadCursorLines[side]=line
    end
end
function M:SetGamepadCursorLinesShown(shown) self.gamepadOverlayFrame:SetShown(shown) end
function M:UpdateGamepadCursorLines()
    local c=g.SoftCursor
    if not c:IsShown() then self:SetGamepadCursorLinesShown(false); return end
    local overlay=self.gamepadOverlayFrame
    local ox,oy=overlay:GetCenter()
    local x,y=c:GetCenter()
    local offset=c.Icon.Texture:GetWidth()*.5-1
    local function place(line,point,w,h,dx,dy)
        line:ClearAllPoints()
        line:SetSize(w,h)
        line:SetPoint(point,overlay,"CENTER",x-ox+dx,y-oy+dy)
    end
    local lines=self.gamepadCursorLines
    place(lines.left,"RIGHT",self:GetWidth(),2,-offset,0)
    place(lines.right,"LEFT",self:GetWidth(),2,offset,0)
    place(lines.top,"BOTTOM",2,self:GetHeight(),0,offset)
    place(lines.bottom,"TOP",2,self:GetHeight(),0,-offset)
end
function M:CheckForEdgePan()
    local c=g.SoftCursor
    if not c:IsShown() then return end
    local l,b,w,h=self:GetRect()
    local x,y=self:GetGamepadCursorPosition()
    local edge=self.edgePanDistance
    local dx=x<=l+edge and -1 or x>=l+w-edge and 1 or 0
    local dy=y>=b+h-edge and 1 or y<=b+edge and -1 or 0
    if dx==0 and dy==0 or not c:IsMoving() then self:SetGamepadScrollSpeed(0,0); return end
    local speed=self:GetGamepadMaxScrollSpeed()*self:GetTraversalSpeedMultiplier()/math.sqrt(dx*dx+dy*dy)
    self:SetGamepadScrollSpeed(dx*speed,dy*speed)
end
function M:SetGamepadFocus(focus)
    self.edgePanDistance=g.GetCVarNumberOrDefault("GamepadMapEdgePanDistance")
    local c=g.SoftCursor
    if focus then
        if not self.hasInitializedGamepadCursor then
            self.hasInitializedGamepadCursor=true
            g.SmartNavigation:SuspendCursor(true)
            c:SetMaxSpeed(self:GetGamepadMaxScrollSpeed())
            c:SetBounds(function()
                local x,y=self:GetCenter()
                return g.SoftCursor_CreateRectBounds(x,y,self:GetSize())
            end)
            c:SetInputStick("Left")
            c:SetActive(true)
        end
        self:CreateGamepadCursorLines()
        self.gamepadCursorLinesActive=true
        self:SetGamepadCursorLinesShown(true)
        self:UpdateGamepadCursorLines()
        c:SetParent(self.gamepadOverlayFrame)
    else
        self.gamepadCursorLinesActive=false
        if self.gamepadCursorLines then self:SetGamepadCursorLinesShown(false) end
        if not self:GetMap().currentFocus then
            g.SmartNavigation:SuspendCursor(false)
            c:SetActive(false)
            c:SetParent(g.UIParent)
        end
    end
end
bind("MapCanvasScrollControllerMixin",g.MapCanvasScrollControllerMixin,M)

-- The census scroll frame has no XML controller binding. Keep the measured
-- scale and the existing zoom fallback until the map receives art layers.
local map=g.WorldMapFrame
local sc=map and map.ScrollContainer
if sc and sc.Child then
    local scale,zoomIn=map:GetCanvasScale(),sc.ZoomIn
    g.Mixin(sc,g.MapCanvasScrollControllerMixin)
    sc:OnLoad()
    sc.targetScale=scale
    function sc:ZoomIn()
        if self.zoomLevels and #self.zoomLevels>0 then
            return g.MapCanvasScrollControllerMixin.ZoomIn(self)
        end
        return zoomIn(self)
    end
end
