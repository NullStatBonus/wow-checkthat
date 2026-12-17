-- Level 9. SharedXML/ModelScene{,Actor}Mixin.lua and SharedXMLBase/Pools.lua.
local st,installed,era=...
local function bind(name,methods,replace)
    local target=name and rawget(_G,name) or _G
    if name and target==_G then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path]
            or replace and replace[key] and st.installedFrom[path]=="blizzard-ui" then
            installed[#installed+1]=path
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_modelscene.lua"
        end
    end
end
local api,scene,actor={},{},{}
function api.ActorPool_HideAndClearModel(pool,a)
    a:ClearModel()
    -- Native ClearModel dispatches this XML script. The widget store only resets the model.
    local cleared=a.GetScript and a:GetScript("OnModelCleared")
    if cleared then cleared(a) end
    a:Hide()
end
function api.CreateSecureActorPool(parent,template,reset,capacity)
    local pool=CreateObjectPool(function() return parent:CreateActor(nil,template) end,reset or ActorPool_HideAndClearModel,capacity)
    pool.template=template
    return pool
end
api.CreateActorPool=api.CreateSecureActorPool
local function vector(v)
    if v and not v.GetXYZ then return CreateVector3D(v.x,v.y,v.z) end
    return v
end
function actor:ApplyFromModelSceneActorInfo(info)
    self:SetUseCenterForOrigin(info.useCenterForOriginX,info.useCenterForOriginY,info.useCenterForOriginZ)
    self:SetPosition(vector(info.position):GetXYZ())
    self:SetYaw(info.yaw)
    self:SetPitch(info.pitch)
    self:SetRoll(info.roll)
    self.requestedScale=nil
    local d=info.modelActorDisplayID and C_ModelInfo.GetModelSceneActorDisplayInfoByID(info.modelActorDisplayID)
    if d then
        if d.animationKitID then
            if type(self.PlayAnimationKit)=="function" then self:PlayAnimationKit(d.animationKitID) end
        else self:SetAnimation(d.animation,d.animationVariation,d.animSpeed) end
        self:SetSpellVisualKit(d.spellVisualKitID)
        self:SetAlpha(d.alpha)
        self:SetRequestedScale(d.scale)
    else
        if type(self.StopAnimationKit)=="function" then self:StopAnimationKit() end
        self:SetSpellVisualKit(nil)
        self:SetAnimation(0,0,1)
        self:SetAlpha(1)
        self:SetRequestedScale(1)
    end
    self:SetNormalizedScaleAggressiveness(info.normalizeScaleAggressiveness or 0)
    self:MarkScaleDirty()
    self:UpdateScale()
    C_ModelInfo.AddActiveModelSceneActor(self,info.modelActorID)
end
function actor:OnModelCleared() C_ModelInfo.ClearActiveModelSceneActor(self) end
function actor:SetOnSizeChangedCallback(fn) self.onSizeChangedCallback=fn end
function actor:GetOnSizeChangedCallback() return self.onSizeChangedCallback end
function actor:SetOnModelLoadedCallback(fn) self.onModelLoadedCallback=fn end
function actor:GetOnModelLoadedCallback() return self.onModelLoadedCallback end
function actor:SetNormalizedScaleAggressiveness(value)
    if self.normalizedScaleAggressiveness~=value then
        self.normalizedScaleAggressiveness=value
        self:MarkScaleDirty()
    end
end
function actor:GetNormalizedScaleAggressiveness() return self.normalizedScaleAggressiveness or 0 end
function actor:SetRequestedScale(scale)
    if self.requestedScale~=scale then self.requestedScale=scale; self:MarkScaleDirty() end
end
function actor:GetRequestedScale() return self.requestedScale or self:GetScale() end
function actor:CalculateNormalizedScale(amount)
    if not self:IsLoaded() or amount<=0 then return 1 end
    local x,y,z,X,Y,Z=self:GetActiveBoundingBox()
    if not (x and y and z and X and Y and Z) then return 1 end
    local d=MODEL_SCENE_ACTOR_DIMENSIONS_FOR_NORMALIZATION
    local ratio=math.max((X-x)/d.width,(Y-y)/d.depth,(Z-z)/d.height)
    if ratio==0 then return 1 end
    return 1/(1+(ratio-1)*amount)
end
function actor:OnReleased()
    self:SetOnSizeChangedCallback(nil)
    self:SetOnModelLoadedCallback(nil)
end
function actor:OnUpdate() self:UpdateScale() end
function actor:OnModelLoaded()
    self:MarkScaleDirty()
    if self.onModelLoadedCallback then self.onModelLoadedCallback(self) end
end
function actor:MarkScaleDirty() self.scaleDirty=true end
function actor:UpdateScale()
    if self.scaleDirty and self:IsLoaded() then
        self.scaleDirty=nil
        self:SetScale(self:GetRequestedScale()*self:CalculateNormalizedScale(self:GetNormalizedScaleAggressiveness()))
        if self.onSizeChangedCallback then self.onSizeChangedCallback(self) end
    end
end
-- The captured actor lacks native animation kit playback, and fixture vectors
-- may be plain xyz tables even when UI source is configured.
bind("ModelSceneActorMixin",actor,{ApplyFromModelSceneActorInfo=true})

function scene:OnLoad()
    self.cameras,self.tagToActor,self.tagToCamera={},{},{}
    self.actorTemplate="ModelSceneActorTemplate"
    if self.allowOverlappedModels then self:SetAllowOverlappedModels(true) end
end
function scene:GetModelSceneID() return self.modelSceneID end
function scene:ClearScene()
    self.modelSceneID=nil
    self:ReleaseAllActors()
    self:ReleaseAllCameras()
    C_ModelInfo.ClearActiveModelScene(self)
end
local function register(self,event)
    C_ModelInfo.AddActiveModelScene(self,self.modelSceneID)
    EventRegistry:TriggerEvent(event,self,self.modelSceneID)
end
function scene:SetFromModelSceneID(id,force,skipActors)
    local kind,cameras,actors=C_ModelInfo.GetModelSceneInfoByID(id)
    if not kind then return end
    if id~=self.modelSceneID or force then
        self.modelSceneID=id
        self:ReleaseAllActors()
        self:ReleaseAllCameras()
        if not skipActors then
            for _,a in ipairs(actors) do self:CreateActorFromScene(a) end
        end
        for _,c in ipairs(cameras) do self:CreateCameraFromScene(c) end
    end
    register(self,"ModelScene.SetFromModelSceneID")
end
function scene:SetResetCallback(fn) self.resetCallback=fn end
function scene:Reset()
    if not self.modelSceneID then return end
    self:TransitionToModelSceneID(self.modelSceneID,self.cameraTransitionType,self.cameraModificationType,self.forceEvenIfSame)
    if self.resetCallback then self.resetCallback(self) end
end
function scene:TransitionToModelSceneID(id,transition,mode,force)
    local kind,cameras,actors=C_ModelInfo.GetModelSceneInfoByID(id)
    if not kind or #cameras==0 or #actors==0 then return end
    if id~=self.modelSceneID or force then
        self.modelSceneID,self.cameraTransitionType,self.cameraModificationType,self.forceEvenIfSame=id,transition,mode,force
        local unused,oldActors={},self.tagToActor
        for a in self:EnumerateActiveActors() do unused[a]=true end
        self.tagToActor={}
        for _,actorID in ipairs(actors) do
            local a=self:CreateOrTransitionActorFromScene(oldActors,actorID)
            if a then unused[a]=nil end
        end
        for a in pairs(unused) do self.actorPool:Release(a) end
        local oldCameras,replace=self.tagToCamera,true
        self.tagToCamera,self.cameras={},{}
        for _,cameraID in ipairs(cameras) do
            local c=self:CreateOrTransitionCameraFromScene(oldCameras,transition,mode,cameraID)
            if c==self.activeCamera then replace=false end
        end
        if replace then self:SetActiveCamera(self.cameras[1]) end
    end
    register(self,"ModelScene.TransitionToModelSceneID")
end

function scene:GetNumActiveActors() return self.actorPool and self.actorPool:GetNumActive() or 0 end
function scene:EnumerateActiveActors()
    if self.actorPool then return self.actorPool:EnumerateActive() end
    return nop
end
function scene:GetActorByTag(tag) return self.tagToActor[tag] end
function scene:ReleaseAllActors()
    if self.actorPool then
        self.actorPool:ReleaseAll()
        if self.dropShadowPool then self.dropShadowPool:ReleaseAll() end
        self.tagToActor={}
    end
end
local function release(pool,a)
    a:OnReleased()
    ActorPool_HideAndClearModel(pool,a)
end
function scene:AcquireActor()
    if not self.actorPool then self.actorPool=CreateActorPool(self,self.actorTemplate,release) end
    return self.actorPool:Acquire()
end
function scene:ReleaseActor(a)
    if not a or not self.actorPool then return end
    for tag,other in pairs(self.tagToActor) do
        if a==other then self.tagToActor[tag]=nil; break end
    end
    if a.dropShadowTexture then self.dropShadowPool:Release(a.dropShadowTexture) end
    return self.actorPool:Release(a)
end
function scene:AcquireAndInitializeActor(info)
    local a=self:AcquireActor()
    self:InitializeActor(a,info)
    return a
end
function scene:InitializeActor(a,info)
    if info.scriptTag then self.tagToActor[info.scriptTag]=a end
    a:ApplyFromModelSceneActorInfo(info)
    a:Show()
end
function scene:CreateActorFromScene(id)
    return self:AcquireAndInitializeActor(C_ModelInfo.GetModelSceneActorInfoByID(id))
end
function scene:CreateOrTransitionActorFromScene(old,id)
    local info=C_ModelInfo.GetModelSceneActorInfoByID(id)
    local a=old[info.scriptTag]
    if not a then return self:AcquireAndInitializeActor(info) end
    self:InitializeActor(a,info)
    return a
end
function scene:GetCameraByTag(tag) return self.tagToCamera[tag] end
function scene:HasActiveCamera() return self.activeCamera~=nil end
function scene:GetActiveCamera() return self.activeCamera end
function scene:SetActiveCamera(camera)
    if self.activeCamera==camera then return end
    if self.activeCamera then self.activeCamera:OnDeactivated() end
    self.activeCamera=camera
    if camera then camera:OnActivated() end
end
function scene:AddCamera(camera)
    table.insert(self.cameras,camera)
    camera:SetOwningScene(self)
    if not self:HasActiveCamera() then self:SetActiveCamera(camera) end
    return camera
end
function scene:ReleaseAllCameras()
    self:SetActiveCamera(nil)
    for i=#self.cameras,1,-1 do
        self.cameras[i]:SetOwningScene(nil)
        self.cameras[i]=nil
    end
    self.tagToCamera={}
end
local function cameraInfo(id)
    local info=C_ModelInfo.GetModelSceneCameraInfoByID(id)
    if info then
        info.target=vector(info.target)
        info.zoomedTargetOffset=vector(info.zoomedTargetOffset)
    end
    return info
end
function scene:CreateCameraFromScene(id)
    local info=cameraInfo(id)
    if info then
        local camera=CameraRegistry:CreateCameraByType(info.cameraType)
        if camera then
            if info.scriptTag then self.tagToCamera[info.scriptTag]=camera end
            self:AddCamera(camera)
            camera:ApplyFromModelSceneCameraInfo(info,CAMERA_TRANSITION_TYPE_IMMEDIATE,CAMERA_MODIFICATION_TYPE_DISCARD)
            return camera
        end
    end
end
function scene:CreateOrTransitionCameraFromScene(old,transition,mode,id)
    local info=cameraInfo(id)
    if not info then return end
    local camera=old[info.scriptTag]
    if not camera or camera:GetCameraType()~=info.cameraType then return self:CreateCameraFromScene(id) end
    self.tagToCamera[info.scriptTag]=camera
    self:AddCamera(camera)
    camera:ApplyFromModelSceneCameraInfo(info,transition,mode)
    return camera
end
function scene:IsLeftMouseButtonDown() return self.isLeftButtonDown end
function scene:IsRightMouseButtonDown() return self.isRightButtonDown end
function scene:SynchronizeActiveCamera()
    if self.activeCamera then self.activeCamera:SynchronizeCamera() end
end
function scene:Transform3DPointTo2D(x,y,z)
    self:SynchronizeActiveCamera()
    return self:Project3DPointTo2D(x,y,z)
end
function scene:OnUpdate(dt)
    local camera=self.activeCamera
    if camera then
        if self.yawDirection=="left" then camera:AdjustYaw(-1,-1,self.increment)
        elseif self.yawDirection=="right" then camera:AdjustYaw(1,1,self.increment) end
        camera:OnUpdate(dt)
    end
end
function scene:OnEnter() if self.ControlFrame then self.ControlFrame:Show() end end
function scene:OnLeave() if self.ControlFrame and not self.ControlFrame:IsMouseOver() then self.ControlFrame:Hide() end end
local function mouse(self,button,down)
    if button=="LeftButton" then self.isLeftButtonDown=down
    elseif button=="RightButton" then self.isRightButtonDown=down end
end
function scene:OnMouseDown(button)
    mouse(self,button,true)
    if self.activeCamera then self.activeCamera:OnMouseDown(button) end
end
function scene:OnMouseUp(button)
    mouse(self,button,false)
    if self.activeCamera then self.activeCamera:OnMouseUp(button) end
end
function scene:OnMouseWheel(delta)
    if self.activeCamera then self.activeCamera:OnMouseWheel(delta) end
end
function scene:AdjustCameraYaw(dir,step)
    if self.activeCamera then self.yawDirection,self.increment=dir,step end
end
function scene:StopCameraYaw() self.yawDirection,self.increment=nil,nil end
local function pan(self,...)
    ModelSceneMixin.TransitionToModelSceneID(self,...)
    local camera=self:GetActiveCamera()
    if camera then
        camera:SetRightMouseButtonXMode(ORBIT_CAMERA_MOUSE_PAN_HORIZONTAL,true)
        camera:SetRightMouseButtonYMode(ORBIT_CAMERA_MOUSE_PAN_VERTICAL,true)
    end
end
local function noButtons(self) self.isLeftButtonDown,self.isRightButtonDown=false,false end
function api.GetPlayerActorLabelTag(forceAlt,race,gender)
    local alternate,current=false,false
    if not race or not gender then
        if C_Glue.IsOnGlueScreen() then
            local guid=GetCharacterGUID(GetCharacterSelection())
            if guid then
                local info=GetBasicCharacterInfo(guid)
                race,gender=race or info.raceFilename,gender or info.genderEnum
            end
        else
            alternate,current=C_PlayerInfo.GetAlternateFormInfo()
            race,gender=race or select(2,UnitRace("player")),gender or UnitSex("player")
        end
    end
    if not race or not gender then return race,nil end
    race=race:lower()
    if alternate and (current or forceAlt) then race=race.."-alt" end
    return race,race..(gender==2 and "-male" or "-female")
end
function scene:GetPlayerActor(override,forceAlt,race,gender)
    if override then return self:GetActorByTag(override) end
    local family,tag=GetPlayerActorLabelTag(forceAlt,race,gender)
    return self:GetActorByTag(tag) or self:GetActorByTag(family) or self:GetActorByTag("player") or self:GetActorByTag("player-rider")
end
function scene:AttachPlayerToMount(mount,animation,isSelf,disabled,kit,native,tag)
    local rider=self:GetPlayerActor(tag or "player-rider")
    if not rider then return end
    if disabled or isSelf then rider:ClearModel(); return end
    if C_Glue.IsOnGlueScreen() then rider:SetPlayerModelFromGlues(nil,true,true,true,native)
    else rider:SetModelByUnit("player",true,true,true,native) end
    rider:SetRequestedScale(1/mount:CalculateMountScale(rider))
    mount:AttachToMount(rider,animation,kit)
end
function scene:ShowAndAnimateActors(settings,finished)
    self:Show()
    local total=0
    for tag,info in pairs(settings) do
        local a=self:GetActorByTag(tag)
        if a then
            local stop=info.startDelay+info.duration
            local function play() a:SetAnimation(0,0,info.speed,0) end
            local function pause() a:SetAnimation(0,0,0,0) end
            if info.startDelay>0 then pause(); C_Timer.After(info.startDelay,play) else play() end
            if info.duration>0 then C_Timer.After(stop,pause) end
            total=math.max(total,stop)
        end
    end
    if finished and total>0 then C_Timer.After(total,finished) end
end
function scene:GetOrAcquireDropShadow(a)
    if not a.dropShadowTexture then
        self.dropShadowPool=self.dropShadowPool or CreateTexturePool(self,"BORDER",1,"ModelSceneDropShadowTemplate")
        a.dropShadowTexture=self.dropShadowPool:Acquire()
    end
    return a.dropShadowTexture
end
function scene:AddOrUpdateDropShadow(a,scale)
    local shadow=self:GetOrAcquireDropShadow(a)
    local v=CreateVector3D(a:GetPosition())
    v:ScaleBy(a:GetScale())
    local x,y,depth=self:Transform3DPointTo2D(v:GetXYZ())
    if not x or not y or not depth then shadow:Hide(); return end
    local factor=(scale or 1)*(.05+.95*math.min(1,math.max(0,(depth-.8)/.2)))
    shadow:ClearAllPoints()
    shadow:SetScale(factor)
    local effective=self:GetEffectiveScale()*factor
    shadow:SetPoint("CENTER",self,"BOTTOMLEFT",x/effective+2,y/effective-4)
    shadow:Show()
end
local function install()
    bind(nil,api,{ActorPool_HideAndClearModel=true})
    bind("PanningModelSceneMixin",{TransitionToModelSceneID=pan})
    bind("NoCameraControlModelSceneMixin",{OnMouseDown=noButtons,OnMouseUp=noButtons})
    for _,name in ipairs({"ModelSceneMixin","PanningModelSceneMixin","NoCameraControlModelSceneMixin","NoZoomModelSceneMixin"}) do
        local methods=scene
        if name=="NoCameraControlModelSceneMixin" or name=="NoZoomModelSceneMixin" then
            -- Both wheel overrides intentionally do nothing. Keep their default provenance.
            st.clientHooks[name..".OnMouseWheel"]=true
            methods={OnMouseWheel=function() end}
            for key,fn in pairs(scene) do if key~="OnMouseWheel" then methods[key]=fn end end
        end
        -- Forever's pool reset closure retains the original clear function.
        bind(name,methods,{CreateCameraFromScene=era,CreateOrTransitionCameraFromScene=era,AcquireActor=not era})
    end
end
install()
