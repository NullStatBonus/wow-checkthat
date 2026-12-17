-- SharedXML/Spline.lua and Shared/ModelSceneCameras, both clients.
local st,installed,era=...
local g=_G
local function bind(name,t,methods)
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_orbit.lua"
            installed[#installed+1]=path
        end
    end
end
local api,spline={},{}
local functions={}
for n=1,4 do
    local key="CatmullRom_Calculate"..(n==1 and "" or n.."D").."PointOnCurve"
    functions[n]=key
    api[key]=function(t,...)
        local r={}
        for i=1,n do
            local a,b,c,d=select(i,...),select(n+i,...),select(2*n+i,...),select(3*n+i,...)
            r[i]=b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(3*b-a-3*c+d)))
        end
        return unpack(r)
    end
end
function api.CreateCatmullRomSpline(n)
    local s=g.CreateFromMixins(g.CatmullRomSplineMixin)
    s:OnLoad(n)
    return s
end
function spline:OnLoad(n)
    if not functions[n] then error("Unsupported number of dimensions") end
    self.numDimensions,self.calculateFunction=n,g[functions[n]]
    self:ClearPoints()
end
function spline:GetNumDimensions() return self.numDimensions end
function spline:GetNumPoints() return self.numPoints end
function spline:ClearPoints() self.numPoints,self.pointData=0,{} end
function spline:AddPoint(...)
    local n,t=self.numDimensions,self.pointData
    assert(select("#",...)==n)
    -- Duplicate the outer control points. A new point replaces the old trailing duplicate.
    for j=self.numPoints==0 and 0 or self.numPoints+1,self.numPoints+2 do
        for i=1,n do t[j*n+i]=select(i,...) end
    end
    self.numPoints=self.numPoints+1
end
function spline:GetPoint(i)
    if i>0 and i<=self.numPoints then
        return unpack(self.pointData,(i+1)*self.numDimensions+1,(i+2)*self.numDimensions)
    end
end
function spline:FindSegmentOnGlobalCurve(t)
    local n=self.numPoints-1
    if n>0 then
        local i=math.max(0,math.min(n-1,math.floor(n*t)))
        return i+2,n*t-i
    end
end
function spline:CalculatePointOnLocalCurveSegment(i,t)
    return self.calculateFunction(t,unpack(self.pointData,(i-2)*self.numDimensions+1,(i+2)*self.numDimensions))
end
function spline:CalculatePointOnGlobalCurve(t)
    local i,u=self:FindSegmentOnGlobalCurve(t)
    if i then return self:CalculatePointOnLocalCurveSegment(i,u) end
end
if era then
    function api.GetScaledCursorDelta()
        local x,y=g.GetCursorDelta()
        local scale=g.UIParent:GetEffectiveScale()
        return x/scale,y/scale
    end
end
bind(nil,g,api)
bind("CatmullRomSplineMixin",g.CatmullRomSplineMixin,spline)

local registry,base,camera={},{},{}
function registry:AddCameraFactory(name,factory) self.cameraTypeToFactoryFunction[name]=factory end
function registry:AddCameraFactoryFromMixin(name,mixin)
    self:AddCameraFactory(name,function() return g.CreateFromMixins(mixin) end)
end
function registry:CreateCameraByType(name)
    local factory=self.cameraTypeToFactoryFunction[name]
    if factory then return factory() end
end
function base:SetOwningScene(scene)
    if self.owningScene==scene then return end
    if self.owningScene then self:OnRemoved() end
    self.owningScene=scene
    if scene then self:OnAdded() end
end
function base:GetOwningScene() return self.owningScene end
function base:GetCameraType() return "UnknownCamera" end
function base:SetPosition(x,y,z) self:GetOwningScene():SetCameraPosition(x,y,z) end
for key,method in pairs({GetPosition="GetCameraPosition",GetForwardVector="GetCameraForward",
    GetUpVector="GetCameraUp",GetRightVector="GetCameraRight",IsLeftMouseButtonDown="IsLeftMouseButtonDown",
    IsRightMouseButtonDown="IsRightMouseButtonDown"}) do
    base[key]=function(self)
        local scene=self:GetOwningScene()
        return scene[method](scene)
    end
end
for key,fn in pairs(base) do camera[key]=fn end
function camera:GetCameraType() return "OrbitCamera" end
function camera:SetTarget(x,y,z) self.targetX,self.targetY,self.targetZ=x,y,z end
function camera:GetTarget() return self.targetX,self.targetY,self.targetZ end
local channels={"Yaw","Pitch","Roll","Target","Zoom"}
local function property(name)
    local field=name:sub(1,1):lower()..name:sub(2)
    camera["Get"..name]=function(self) return self[field] end
    camera["Set"..name]=function(self,v) self[field]=v end
end
for _,name in ipairs({"Yaw","Pitch","Roll","OrientationSpline","ZoomSpline","TargetSpline"}) do property(name) end
for _,name in ipairs(channels) do
    property(name.."InterpolationAmount")
    camera["SnapToTargetInterpolation"..name]=function(self)
        if name=="Target" then self.interpolatedTargetX,self.interpolatedTargetY,self.interpolatedTargetZ=nil,nil,nil
        else self["interpolated"..(name=="Zoom" and "ZoomDistance" or name)]=nil end
    end
end
function camera:SnapAllInterpolatedValues()
    for _,name in ipairs(channels) do self["SnapToTargetInterpolation"..name](self) end
end
function camera:GetZoomPercent() return self.zoomPercent end
function camera:SetZoomPercent(v) self.zoomPercent=g.Saturate(v) end
function camera:ZoomByPercent(v) self:SetZoomPercent(self:GetZoomPercent()-v) end
for _,limit in ipairs({"Min","Max"}) do
    local field=limit:lower().."ZoomDistance"
    camera["Get"..limit.."ZoomDistance"]=function(self) return self[field] end
    camera["Set"..limit.."ZoomDistance"]=function(self,d)
        self[field]=d
        if self:GetZoomPercent() then self:SetZoomDistance(self:GetZoomDistance()) end
    end
end
function camera:CalculateZoomDistanceFromPercent(p)
    local a,b=self:GetMinZoomDistance(),self:GetMaxZoomDistance()
    return a and b and g.Lerp(a,b,p) or 0
end
function camera:CalculateZoomPercentFromDistance(d)
    local a,b=self:GetMinZoomDistance(),self:GetMaxZoomDistance()
    return a and b and g.PercentageBetween(d,a,b) or 0
end
function camera:GetZoomAvailable()
    local a,b=self:GetMinZoomDistance(),self:GetMaxZoomDistance()
    return a and b and a~=b or false
end
function camera:SetZoomDistance(d) self:SetZoomPercent(self:CalculateZoomPercentFromDistance(d)) end
function camera:GetZoomDistance() return self:CalculateZoomDistanceFromPercent(self:GetZoomPercent()) end
function camera:ZoomBy(d) self:SetZoomDistance(self:GetZoomDistance()-d) end
local function offset(c,s,x,y,z)
    if s then return g.Vector3D_Add(x,y,z,s:CalculatePointOnGlobalCurve(1-c:GetZoomPercent())) end
    return x,y,z
end
function camera:GetDerivedTarget() return offset(self,self:GetTargetSpline(),self:GetTarget()) end
function camera:GetDerivedOrientation() return offset(self,self:GetOrientationSpline(),self:GetYaw(),self:GetPitch(),self:GetRoll()) end
function camera:GetDerivedZoomDistance()
    local s=self:GetZoomSpline()
    return self:GetZoomDistance()+(s and s:CalculatePointOnGlobalCurve(1-self:GetZoomPercent()) or 0)
end
function camera:GetInterpolatedTarget()
    if self.interpolatedTargetX then return self.interpolatedTargetX,self.interpolatedTargetY,self.interpolatedTargetZ end
    return self:GetDerivedTarget()
end
function camera:GetInterpolatedOrientation()
    if self.interpolatedYaw then return self.interpolatedYaw,self.interpolatedPitch,self.interpolatedRoll end
    return self:GetDerivedOrientation()
end
function camera:GetInterpolatedZoomDistance() return self.interpolatedZoomDistance or self:GetDerivedZoomDistance() end
function camera:UpdateInterpolationTargets(dt)
    local function step(old,value,amount)
        return old and amount and g.DeltaLerp(old,value,amount,dt) or value
    end
    local yaw,pitch,roll=self:GetDerivedOrientation()
    self.interpolatedYaw=step(self.interpolatedYaw,yaw,self.yawInterpolationAmount)
    self.interpolatedPitch=step(self.interpolatedPitch,pitch,self.pitchInterpolationAmount)
    self.interpolatedRoll=step(self.interpolatedRoll,roll,self.rollInterpolationAmount)
    self.interpolatedZoomDistance=step(self.interpolatedZoomDistance,self:GetDerivedZoomDistance(),self.zoomInterpolationAmount)
    local x,y,z=self:GetDerivedTarget()
    self.interpolatedTargetX=step(self.interpolatedTargetX,x,self.targetInterpolationAmount)
    self.interpolatedTargetY=step(self.interpolatedTargetY,y,self.targetInterpolationAmount)
    self.interpolatedTargetZ=step(self.interpolatedTargetZ,z,self.targetInterpolationAmount)
end
local modes={LeftMouseButtonX="leftX",LeftMouseButtonY="leftY",RightMouseButtonX="rightX",RightMouseButtonY="rightY",MouseWheel="wheel"}
for name,key in pairs(modes) do
    local flag=key=="wheel" and "wheelInterpolate" or key.."interpolate"
    camera["Set"..name.."Mode"]=function(self,mode,snap)
        self.buttonModes[key],self.buttonModes[flag]=mode,not snap
    end
    local get=key=="leftY" and "LeftYMouseButtonY" or name -- client spelling
    camera["Get"..get.."Mode"]=function(self) return self.buttonModes[key],not self.buttonModes[flag] end
end
local sensitivity={.008,.008,.008,.05,.05,.1,.93,.93}
function camera:GetDeltaModifierForCameraMode(mode) return sensitivity[mode] or 0 end
function camera:HandleMouseMovement(mode,delta,snap)
    local axis=channels[mode]
    if mode==6 then self:ZoomByPercent(delta); axis="Zoom"
    elseif mode==4 or mode==5 then
        local vector=mode==4 and self.GetRightVector or self.GetUpVector
        local x,y,z=g.Vector3D_ScaleBy(delta,vector(self))
        self:SetTarget(g.Vector3D_Add(x,y,z,self:GetTarget()))
        axis="Target"
    elseif mode==7 then self.panningXOffset=self.panningXOffset+delta
    elseif mode==8 then self.panningYOffset=self.panningYOffset+delta
    elseif axis then self["Set"..axis](self,self["Get"..axis](self)-delta) end
    if snap and axis then self["SnapToTargetInterpolation"..axis](self) end
end
function camera:ResetDefaultInputModes()
    self:SetLeftMouseButtonXMode(1,true)
    self:SetLeftMouseButtonYMode(0)
    self:SetRightMouseButtonXMode(0)
    self:SetRightMouseButtonYMode(0)
    self:SetMouseWheelMode(6,false)
end
local function curve(x,y,z)
    if x and y and z and (x~=0 or y~=0 or z~=0) then
        local s=g.CreateCatmullRomSpline(3)
        s:AddPoint(0,0,0)
        s:AddPoint(x,y,z)
        return s
    end
    return nil
end
function camera:OnAdded()
    self.buttonModes={}
    self:SetTarget(0,0,0)
    self:SetTargetSpline(curve(0,0,.5))
    self:SetMinZoomDistance(6)
    self:SetMaxZoomDistance(10)
    self:SetZoomDistance(8)
    self:SetYaw(math.pi)
    self:SetPitch(0)
    self:SetRoll(0)
    for _,name in ipairs(channels) do self["Set"..name.."InterpolationAmount"](self,.15) end
    self:ResetDefaultInputModes()
end
local function move(c,key,delta,scalar)
    local mode=c.buttonModes[key]
    local flag=key=="wheel" and "wheelInterpolate" or key.."interpolate"
    c:HandleMouseMovement(mode,delta*(scalar or c:GetDeltaModifierForCameraMode(mode)),not c.buttonModes[flag])
end
function camera:OnMouseWheel(delta) move(self,"wheel",delta) end
function camera:AdjustYaw(x,y,scalar)
    move(self,"leftX",x,scalar)
    move(self,"leftY",-y,scalar)
end
function camera:OnUpdate(dt)
    local function drag(side)
        local x,y
        if era then x,y=g.GetScaledCursorDelta()
        else x,y=g.InputUtil.GetCursorDelta(g.GetAppropriateTopLevelParent()) end
        move(self,side.."X",x)
        move(self,side.."Y",-y)
    end
    if self:IsLeftMouseButtonDown() then drag("left") end
    if self:IsRightMouseButtonDown() then drag("right") end
    self:UpdateInterpolationTargets(dt)
    self:SynchronizeCamera()
end
function camera:SetAlignLightToOrbitDelta(enabled)
    local data,mask=self.modelSceneCameraInfo,g.Enum.ModelSceneSetting.AlignLightToOrbitDelta
    data.flags=enabled and g.bit.bor(data.flags,mask) or g.bit.band(data.flags,g.bit.bnot(mask))
end
function camera:ShouldAlignLightToOrbitDelta()
    local mask=g.Enum.ModelSceneSetting.AlignLightToOrbitDelta
    return g.bit.band(self.modelSceneCameraInfo.flags,mask)==mask
end
function camera:UpdateLight()
    if self:ShouldAlignLightToOrbitDelta() then self:GetOwningScene():SetLightDirection(self:GetForwardVector()) end
end
function camera:SynchronizeCamera()
    self:UpdateCameraOrientationAndPosition()
    self:UpdateLight()
end
function camera:CalculatePositionByDistanceFromTarget(x,y,z,d,ax,ay,az)
    return x-d*ax,y-d*ay,z-d*az
end
function camera:UpdateCameraOrientationAndPosition()
    local yaw,pitch,roll=self:GetInterpolatedOrientation()
    local x,y,z=self:GetInterpolatedTarget()
    local d=self:GetInterpolatedZoomDistance()
    local scene=self:GetOwningScene()
    local w,h=scene:GetWidth(),scene:GetHeight()
    local length=w~=0 and h~=0 and math.sqrt(w*w+h*h) or 1
    local zoom=d>1 and math.max(1,d-1/d^3) or 1
    local function pan(amount,a,b,c)
        local scale=amount/length*zoom
        x,y,z=x+scale*a,y+scale*b,z+scale*c
    end
    pan(self.panningXOffset,self:GetRightVector())
    pan(self.panningYOffset,self:GetUpVector())
    self:SetPosition(self:CalculatePositionByDistanceFromTarget(x,y,z,d,g.Vector3D_CalculateNormalFromYawPitch(yaw,pitch)))
    scene:SetCameraOrientationByYawPitchRoll(yaw,pitch,roll)
end
function camera:CalculateTransitionalValues(old,new,mode)
    if not old or mode~=g.CAMERA_MODIFICATION_TYPE_MAINTAIN then return new end
    local function last(s)
        if s and s:GetNumPoints()>0 then return s:GetPoint(s:GetNumPoints()) end
        return 0,0,0
    end
    local function shift(key,x,y,z)
        local a,b=old[key],new[key]
        return g.CreateVector3D(x-a.x+b.x,y-a.y+b.y,z-a.z+b.z)
    end
    local function fraction(t) return g.PercentageBetween(t.zoomDistance,t.minZoomDistance,t.maxZoomDistance) end
    local out={target=shift("target",self:GetTarget()),zoomedTargetOffset=shift("zoomedTargetOffset",last(self:GetTargetSpline())),
        zoomDistance=g.Lerp(new.minZoomDistance,new.maxZoomDistance,self.zoomPercent-fraction(old)+fraction(new))}
    for _,key in ipairs({"yaw","pitch","roll","minZoomDistance","maxZoomDistance"}) do
        out[key]=self[key]-old[key]+new[key]
    end
    local angles={last(self:GetOrientationSpline())}
    for i,key in ipairs({"zoomedYawOffset","zoomedPitchOffset","zoomedRollOffset"}) do
        out[key]=angles[i]-old[key]+new[key]
    end
    return out
end
function camera:ApplyFromModelSceneCameraInfo(info,transition,mode)
    self.panningXOffset,self.panningYOffset=0,0
    local t=self:CalculateTransitionalValues(self.modelSceneCameraInfo,info,mode)
    self.modelSceneCameraInfo=info
    self:SetTarget(t.target:GetXYZ())
    self:SetTargetSpline(curve(t.zoomedTargetOffset:GetXYZ()))
    self:SetOrientationSpline(curve(t.zoomedYawOffset,t.zoomedPitchOffset,t.zoomedRollOffset))
    self:SetMinZoomDistance(t.minZoomDistance)
    self:SetMaxZoomDistance(t.maxZoomDistance)
    self:SetZoomDistance(t.zoomDistance)
    self:SetYaw(t.yaw)
    self:SetPitch(t.pitch)
    self:SetRoll(t.roll)
    if transition==g.CAMERA_TRANSITION_TYPE_IMMEDIATE then self:SnapAllInterpolatedValues() end
    self:UpdateCameraOrientationAndPosition()
end
-- CameraBase declares extension points. Derived implementations win.
for _,key in ipairs({"ApplyFromModelSceneCameraInfo","OnActivated","OnAdded","OnDeactivated","OnMouseDown",
    "OnMouseUp","OnMouseWheel","OnRemoved","OnUpdate","SynchronizeCamera"}) do
    base[key]=function() end
    st.clientHooks["CameraBaseMixin."..key]=true
    if not camera[key] then
        camera[key]=base[key]
        st.clientHooks["OrbitCameraMixin."..key]=true
    end
end
bind("CameraBaseMixin",g.CameraBaseMixin,base)
bind("OrbitCameraMixin",g.OrbitCameraMixin,camera)
bind("CameraRegistry",g.CameraRegistry,registry)
if g.CameraRegistry.AddCameraFactory==registry.AddCameraFactory then
    local t=g.CameraRegistry.cameraTypeToFactoryFunction
    bind("CameraRegistry.cameraTypeToFactoryFunction",t,{OrbitCamera=function() return g.CreateFromMixins(g.OrbitCameraMixin) end})
end
