-- SharedXML ModelPreviewFrame, SecureUtil and ScriptedAnimations on both clients.
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_modelpreview.lua"
            installed[#installed+1]=path
        end
    end
end
local api={}
function api.GetScaledCenter(f)
    local x,y=f:GetCenter()
    local scale=f:GetEffectiveScale()
    if x==nil or y==nil or scale==nil then return 0,0,true end
    return x*scale,y*scale
end
function api.SetupItemPreviewActor(a,id)
    if a then
        a:SetModelByCreatureDisplayID(id)
        a:SetAnimationBlendOperation(Enum.ModelBlendOperation.None)
    end
end
function api.SetupPlayerForModelScene(scene,tag,ids,sheathe,dress,hide,native,race,gender)
    local a=scene and scene:GetPlayerActor(tag,nil,race,gender)
    if not a then return end
    if C_Glue.IsOnGlueScreen() then
        a:SetPlayerModelFromGlues(nil,sheathe~=false,dress,hide~=false,native~=false)
    else
        a:SetModelByUnit("player",sheathe~=false,dress,hide~=false,native~=false)
    end
    for _,id in ipairs(ids or {}) do a:TryOn(id) end
    a:SetAnimationBlendOperation(Enum.ModelBlendOperation.None)
end
function api.ModelPreviewFrame_OnLoad(f)
    f:SetParent(GetAppropriateTopLevelParent())
    f:SetSize(415,565)
    f:ClearAllPoints()
    f:SetPoint("CENTER",0,40)
    ButtonFrameTemplate_HidePortrait(f)
    ButtonFrameTemplate_HideAttic(f)
    f:SetTitle(PREVIEW)
    local scene=f.Display.ModelScene
    scene:SetResetCallback(ModelPreviewFrame_OnModelSceneReset)
    scene.ControlFrame:SetModelScene(scene)
    f:RegisterEvent("UI_MODEL_SCENE_INFO_UPDATED")
end
function api.ModelPreviewFrame_OnShow(f)
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    local camera=f.Display.ModelScene:GetActiveCamera()
    if camera then
        camera:SetRightMouseButtonXMode(ORBIT_CAMERA_MOUSE_PAN_HORIZONTAL,true)
        camera:SetRightMouseButtonYMode(ORBIT_CAMERA_MOUSE_PAN_VERTICAL,true)
    end
end
function api.ModelPreviewFrame_OnHide(f)
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
    local camera=f.Display.ModelScene:GetActiveCamera()
    if camera then
        camera:SetRightMouseButtonXMode(ORBIT_CAMERA_MOUSE_MODE_NOTHING)
        camera:SetRightMouseButtonYMode(ORBIT_CAMERA_MOUSE_MODE_NOTHING)
    end
end
function api.ModelPreviewFrame_TryHide()
    if not ModelPreviewFrame:IsShown() then return false end
    ModelPreviewFrame:Hide()
    return true
end
function api.ModelPreviewFrame_SetStyle(f,style)
    f.style=style
    local d=f.Display
    local method=style=="carousel" and "Show" or "Hide"
    for _,control in ipairs({d.ModelScene.CarouselLeftButton,d.ModelScene.CarouselRightButton,d.CarouselText}) do
        control[method](control)
    end
end
function api.ModelPreviewFrame_BuildCarousel(f)
    local rows={}
    f.carouselEntries=rows
    for _,entry in ipairs(f.displayInfoEntries) do
        if (entry.displayID or 0)>0 or not entry.displayTransmogItemsIndividually then
            rows[#rows+1]=entry
        else
            for _,id in ipairs(entry.itemModifiedAppearanceIDs) do
                local row=CopyTable(entry,false)
                row.itemModifiedAppearanceIDs={id}
                rows[#rows+1]=row
            end
        end
    end
end
function api.ModelPreviewFrame_ShowModels(entries,zoom,force)
    local f=ModelPreviewFrame
    f.displayInfoEntries=entries
    ModelPreviewFrame_BuildCarousel(f)
    ModelPreviewFrame_SetStyle(f,#f.carouselEntries>1 and "carousel" or nil)
    ModelPreviewFrame_SetCarouselIndex(f,1,zoom,force)
end
function api.ModelPreviewFrame_ShowModel(id,sceneID,zoom,force)
    local f=ModelPreviewFrame
    local row=f.carouselEntries[f.carouselIndex]
    ModelPreviewFrame_SetStyle(f,nil)
    ModelPreviewFrame_ShowModelInternal(id,sceneID,zoom,force,row.itemModifiedAppearanceIDs)
end
function api.ModelPreviewFrame_ShowModelInternal(id,sceneID,zoom,force,ids)
    local d=ModelPreviewFrame.Display
    d.displayID,d.modelSceneID,d.allowZoom=id,sceneID,zoom
    local scene=d.ModelScene
    scene:ClearScene()
    scene:SetFromModelSceneID(sceneID,force)
    if id and id>0 then
        SetupItemPreviewActor(scene:GetActorByTag("item"),id)
    else
        local _,_,_,flags=C_ModelInfo.GetModelSceneInfoByID(sceneID)
        local function has(mask) return bit.band(flags,mask)==mask end
        local race
        if C_Glue.IsOnGlueScreen() then
            local guid=GetCharacterGUID(GetCharacterSelection())
            if guid then race=GetBasicCharacterInfo(guid).raceFilename end
        else
            race=select(2,UnitRace("player"))
        end
        local alternate=race and race:lower()=="dracthyr"
        local mask=Enum.UIModelSceneFlags
        SetupPlayerForModelScene(scene,alternate and "dracthyr-alt" or nil,ids,
            has(mask.SheatheWeapon),has(mask.Autodress),has(mask.HideWeapon),not alternate)
    end
    ModelPreviewFrame:Show()
end
function api.ModelPreviewFrame_RefreshCurrentDisplay()
    local d=ModelPreviewFrame.Display
    ModelPreviewFrame_ShowModel(d.displayID,d.modelSceneID,d.allowZoom,true)
end
function api.ModelPreviewFrame_OnModelSceneReset()
    local entries=ModelPreviewFrame.displayInfoEntries
    if entries then ModelPreviewFrame_ShowModels(entries,false,true) else ModelPreviewFrame_RefreshCurrentDisplay() end
end
function api.ModelPreviewFrame_OnEvent(_,event)
    if event=="UI_MODEL_SCENE_INFO_UPDATED" and ModelPreviewFrame:IsVisible() then ModelPreviewFrame_RefreshCurrentDisplay() end
end
function api.ModelPreviewFrame_SetCarouselIndex(f,index,zoom,force)
    f.carouselIndex=index
    f.Display.CarouselText:SetText(MODEL_PREVIEW_FRAME_CAROUSEL_TEXT_FORMAT:format(index,#f.carouselEntries))
    local row=f.carouselEntries[index]
    ModelPreviewFrame_ShowModelInternal(row.creatureDisplayInfoID,row.modelSceneID,zoom,force,row.itemModifiedAppearanceIDs)
    f.Display.Name:SetText(row.title)
end
function api.ModelPreviewFrame_MoveCarousel(f,back)
    local index=(f.carouselIndex-1+(back and -1 or 1))%#f.carouselEntries+1
    ModelPreviewFrame_SetCarouselIndex(f,index,f.Display.allowZoom,true)
end
function api.CarouselLeftButton_OnClick(b) ModelPreviewFrame_MoveCarousel(b:GetParent():GetParent():GetParent(),true) end
function api.CarouselRightButton_OnClick(b) ModelPreviewFrame_MoveCarousel(b:GetParent():GetParent():GetParent(),false) end
bind(nil,api)

local actor={}
function actor:IsActive() return not self.elapsedTime or self.duration==0 or self.elapsedTime<self.duration end
function actor:GetModelScene() return self:GetParent() end
function actor:OnFinish() self.effectControl:FinishEffect() end
function actor:SetDynamicOffsets(x,y,z)
    self.dynamicOffsetX,self.dynamicOffsetY,self.dynamicOffsetZ=x or 0,y or 0,z or 0
end
function actor:SetEffectActorOffset(x,y,z)
    self:SetPosition(self.baseOffsetX+x,self.baseOffsetY+y,self.baseOffsetZ+z)
end
function actor:DeltaUpdate(dt)
    local t=(self.elapsedTime or 0)+dt
    self.elapsedTime=t
    if not self:IsActive() then return end
    if self.trajectory then
        local x,y,nextPath=self.trajectory(self.source,self.target,t,self.duration)
        self.trajectory=nextPath or self.trajectory
        if x and y then
            self:GetModelScene():SetActorPositionFromPixels(self,x+self.dynamicOffsetX,y+self.dynamicOffsetY,self.dynamicOffsetZ)
            self:Show()
        else self:Hide() end
    end
    if self.fadeInTime then
        if t<self.fadeInTime then self:SetAlpha(Lerp(self.startAlpha,self.targetAlpha,t/self.fadeInTime))
        else self.fadeInTime=nil self:SetAlpha(self.targetAlpha) end
    elseif self.fadeOutStart and t>self.fadeOutStart then
        self:SetAlpha(Lerp(self.targetAlpha,self.endAlpha,(t-self.fadeOutStart)/self.fadeOutTime))
    end
end
function actor:SetEffect(d,source,target,scale)
    if not d then return end
    self:SetModelByFileID(d.visual)
    self:SetPitch(d.pitchRadians)
    self:SetRoll(d.rollRadians)
    self.baseOffsetX,self.baseOffsetY,self.baseOffsetZ=d.offsetX,d.offsetY,d.offsetZ
    self:SetDynamicOffsets()
    local speed=d.animationSpeed==0 and 1 or d.animationSpeed
    self:SetAnimation(d.animation or 0,0,self:GetModelScene():GetEffectSpeed()*speed,d.animationStartOffset)
    self.source,self.target,self.effectDescription=source,target,d
    self.elapsedTime,self.duration,self.trajectory=nil,d.duration,d.trajectory
    self:SetScale(d.visualScale*(scale or 1))
    self:SetParticleOverrideScale(d.particleOverrideScale)
    local yaw=d.yawRadians
    if source and target and source~=target and not d.useTargetAsSource then
        local x,y=GetScaledCenter(source)
        local tx,ty=GetScaledCenter(target)
        yaw=Vector2D_CalculateAngleBetween(1,0,tx-x,ty-y)
    end
    self:SetYaw(yaw)
    self.targetAlpha=d.alpha or 1
    self.fadeInTime,self.fadeOutTime=d.startAlphaFadeDuration,d.endAlphaFadeDuration
    self.startAlpha=self.fadeInTime and (d.startAlphaFade or 0)
    self.endAlpha=self.fadeOutTime and (d.endAlphaFade or 0)
    self.fadeOutStart=self.fadeOutTime and d.duration-self.fadeOutTime
    self:SetAlpha(d.startAlpha or self.targetAlpha)
    self:DeltaUpdate(0)
end
bind("ScriptAnimatedModelSceneActorMixin",actor)

local ctrl={}
function ctrl:Init(scene,id,source,target,finish,resolve,scale)
    self.modelScene,self.effectID,self.initialEffectID=scene,id,id
    self.source,self.target,self.scaleMultiplier=source,target,scale
    self.onEffectFinish,self.onEffectResolution=finish,resolve
    self.activeBehaviors,self.effectCount,self.soundEnabled,self.loopingSoundEmitter={},0,true,nil
end
function ctrl:GetEffect() return ScriptedAnimationEffectsUtil.GetEffectByID(self.effectID) end
function ctrl:GetCurrentEffectID() return self.effectID end
function ctrl:GetInitialEffectID() return self.initialEffectID end
function ctrl:IsSoundEnabled() return self.soundEnabled end
function ctrl:SetSoundEnabled(value) self.soundEnabled=value end
function ctrl:IsActive() return self.actor or #self.activeBehaviors>0 end
function ctrl:UpdateActorDynamicOffsets()
    if self.actor then self.actor:SetDynamicOffsets(self.dynamicPixelX,self.dynamicPixelY,self.dynamicPixelZ) end
end
function ctrl:SetDynamicOffsets(x,y,z)
    self.dynamicPixelX,self.dynamicPixelY,self.dynamicPixelZ=x,y,z
    self:UpdateActorDynamicOffsets()
end
function ctrl:BeginBehavior(fn)
    local cancel,seconds=fn(self:GetEffect(),self.source,self.target,self.modelScene:GetEffectSpeed())
    table.insert(self.activeBehaviors,{cancelFunction=cancel,finishTime=GetTime()+seconds})
end
function ctrl:StartEffect()
    if self.cancelDelayedStart then self.cancelDelayedStart=nil return end
    local d=self:GetEffect()
    if d then
        self.effectStarted,self.effectCount=true,self.effectCount+1
        self.actor=self.modelScene:InternalAddEffect(self.effectID,self.source,self.target,self,self.scaleMultiplier)
        if d.startBehavior then self:BeginBehavior(d.startBehavior) end
        if self:IsSoundEnabled() and d.loopingSoundKitID then
            self.loopingSoundEmitter=CreateLoopingSoundEffectEmitter(nil,d.loopingSoundKitID,nil,0,0,0)
            self.loopingSoundEmitter:StartLoopingSound()
        end
        if self:IsSoundEnabled() and d.startSoundKitID then PlaySound(d.startSoundKitID) end
    end
    self:UpdateActorDynamicOffsets()
end
function ctrl:RunEffectResolution(cancel)
    if self.onEffectResolution then self.onEffectResolution(self.effectCount,not not cancel) end
end
function ctrl:RunEffectFinish(cancel)
    if self.onEffectFinish and not self.onEffectFinish(self.effectCount,not not cancel) then self.onEffectFinish=nil end
end
function ctrl:CheckResolution()
    if not self:IsActive() then self:RunEffectResolution() end
end
function ctrl:CancelLoopingSound()
    if self.loopingSoundEmitter then self.loopingSoundEmitter:CancelLoopingSound() end
end
function ctrl:FinishLoopingSound()
    if self.loopingSoundEmitter then self.loopingSoundEmitter:FinishLoopingSound() end
end
local function release(c)
    if c.actor then c.modelScene:ReleaseActor(c.actor) c.actor=nil end
end
function ctrl:FinishEffect()
    local d=self:GetEffect()
    if d.finishBehavior then self:BeginBehavior(d.finishBehavior) end
    if self:IsSoundEnabled() and d.finishSoundKitID then PlaySound(d.finishSoundKitID) end
    self:RunEffectFinish()
    release(self)
    self:FinishLoopingSound()
    if d.finishEffectID then
        self.effectID=d.finishEffectID
        self:StartEffect()
        self.actor:DeltaUpdate(0)
    end
    self:CheckResolution()
end
function ctrl:CancelEffect() self:InternalCancelEffect() end
function ctrl:InternalCancelEffect(skip)
    if not self.effectStarted then self.cancelDelayedStart=true return end
    if not skip then self.modelScene:RemoveEffectController(self) end
    release(self)
    for _,b in ipairs(self.activeBehaviors) do b.cancelFunction() end
    self.activeBehaviors={}
    self:CancelLoopingSound()
    self:RunEffectFinish(true)
    self:RunEffectResolution(true)
end
function ctrl:DeltaUpdate(dt)
    if self.actor then
        if self.actor:IsActive() then self.actor:DeltaUpdate(dt) end
        if not self.actor:IsActive() then self:FinishEffect() end
    end
    local list,now,i=self.activeBehaviors,GetTime(),1
    local before=#list
    while i<=#list do
        if list[i].finishTime<=now then tUnorderedRemove(list,i) else i=i+1 end
    end
    if #list<before then self:CheckResolution() end
end
bind("ScriptAnimatedEffectControllerMixin",ctrl)

local scene={}
function scene:OnLoad()
    ModelSceneMixin.OnLoad(self)
    self.centerX,self.centerY,self.pixelsPerSceneUnit=0,0,math.huge
    self.effectControllers,self.delayedActions={},{}
    self:SetAllowOverlappedModels(true)
end
function scene:OnShow()
    self:RefreshModelScene()
    self:RegisterEvent("DISPLAY_SIZE_CHANGED")
    self:RegisterEvent("UI_SCALE_CHANGED")
    self:SetScript("OnSizeChanged",self.OnSizeChanged)
end
function scene:OnHide()
    self:UnregisterEvent("DISPLAY_SIZE_CHANGED")
    self:UnregisterEvent("UI_SCALE_CHANGED")
    self:SetScript("OnSizeChanged",nil)
end
function scene:OnSizeChanged() self:RefreshModelScene() end
function scene:OnEvent(event)
    if event=="DISPLAY_SIZE_CHANGED" or event=="UI_SCALE_CHANGED" then self:RefreshModelScene() end
end
function scene:IsModelSceneSet() return self.modelSceneSet end
function scene:RefreshModelScene()
    if not self:GetRect() then return end
    self.centerX,self.centerY=self:GetCenter()
    local first=not self:IsModelSceneSet()
    if first then self:SetFromModelSceneID(343) self.modelSceneSet=true end
    if self.useViewInsetNormalization then
        local w,h=self:GetSize()
        local x,y=(w-600)/2,(h-680)/2
        self:SetViewInsets(x,x,y,y)
    end
    self:CalculatePixelsPerSceneUnit()
    if first then
        for _,fn in ipairs(self.delayedActions) do fn() end
        self.delayedActions=nil
    end
end
function scene:ExecuteOrDelayUntilSceneSet(fn)
    if self:IsModelSceneSet() then fn() else table.insert(self.delayedActions,fn) end
end
function scene:SetActiveCamera(...)
    ModelSceneMixin.SetActiveCamera(self,...)
    self:CalculatePixelsPerSceneUnit()
end
function scene:GetSceneSize()
    local l,r,t,b=self:GetViewInsets()
    local w,h=self:GetSize()
    return w-l-r,h-b-t
end
function scene:CalculatePixelsPerSceneUnit()
    local size=Vector2D_GetLength(self:GetSceneSize())
    local camera=self:GetActiveCamera()
    if camera then self.pixelsPerSceneUnit=size*camera:GetZoomDistance()/612.5 end
end
function scene:GetPixelsPerSceneUnit() return self.pixelsPerSceneUnit end
function scene:SetActorPositionFromPixels(a,x,y,z)
    local scale,unit=self:GetEffectiveScale(),self:GetPixelsPerSceneUnit()
    local k=a:GetScale()
    a:SetEffectActorOffset((x/scale-self.centerX)/unit/k,(y/scale-self.centerY)/unit/k,(z or 0)/scale/k)
end
function scene:SetEffectSpeed(speed) self.effectSpeed=speed end
function scene:GetEffectSpeed() return self.effectSpeed or 1 end
local function add(s,d,id,...)
    local c=CreateAndInitFromMixin(ScriptAnimatedEffectControllerMixin,s,id,...)
    s:ExecuteOrDelayUntilSceneSet(function()
        if d then
            c:SetSoundEnabled(d.soundEnabled)
            c:SetDynamicOffsets(d.offsetX,d.offsetY,d.offsetZ)
        end
        c:StartEffect()
    end)
    return c
end
function scene:AddEffect(id,...) return add(self,nil,id,...) end
function scene:AddDynamicEffect(d,...) return add(self,d,d.effectID,...) end
function scene:InternalAddEffect(id,source,target,c,scale)
    local d=ScriptedAnimationEffectsUtil.GetEffectByID(id)
    local a=self:AcquireActor()
    if not a.SetEffect then Mixin(a,ScriptAnimatedModelSceneActorMixin) end
    a:SetEffect(d,source,target,scale)
    a:Show()
    if not tContains(self.effectControllers,c) then table.insert(self.effectControllers,c) end
    return a
end
function scene:HasActiveEffects() return #self.effectControllers>0 end
function scene:ClearEffects()
    for _,c in ipairs(self.effectControllers) do c:InternalCancelEffect(true) end
    self.effectControllers={}
end
function scene:RemoveEffectController(c)
    for i,v in ipairs(self.effectControllers) do
        if v==c then tUnorderedRemove(self.effectControllers,i) return end
    end
end
function scene:OnUpdate(dt,...)
    if not self:HasActiveEffects() then return end
    ModelSceneMixin.OnUpdate(self,dt,...)
    self.centerX,self.centerY=self:GetCenter()
    local elapsed=dt*self:GetEffectSpeed()
    for _,c in ipairs(self.effectControllers) do c:DeltaUpdate(elapsed,...) end
    local i=1
    while i<=#self.effectControllers do
        if self.effectControllers[i]:IsActive() then i=i+1 else tUnorderedRemove(self.effectControllers,i) end
    end
end
bind("ScriptAnimatedModelSceneMixin",scene)
