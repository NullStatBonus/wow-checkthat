-- Blizzard_FrameXMLBase/{AnimatedStatusBar,GradualAnimatedStatusBar}.lua and XML.
local st,installed,era=...
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_animatedbars.lua"
            installed[#installed+1]=path
        end
    end
end
local a,g={},{}
local function border(self)
    local texture=self:GetStatusBarTexture()
    if texture then texture:SetDrawLayer("BORDER") end
end
function a:OnLoad()
    border(self)
    self.OnFinishedCallback=function(...) self:OnAnimFinished(...) end
    self.OnSetStatusBarAnimUpdateCallback=function(...) self:OnSetStatusBarAnimUpdate(...) end
    self.accumulationTimeoutInterval=.1
    self.matchLevelOnFirstWrap,self.matchBarValueToAnimation=true,false
    self:Reset()
end
function g:OnLoad()
    border(self)
    self.GainFlareAnimationTexture:ClearAllPoints()
    self.GainFlareAnimationTexture:SetPoint("RIGHT",self.BarTexture,"RIGHT",1,0)
    self:SetMinMaxValues(0,1)
    self:SetValue(0)
    self:Reset()
end
function a:SetMatchLevelOnFirstWrap(value) self.matchLevelOnFirstWrap=value end
function a:GetMatchLevelOnFirstWrap() return self.matchLevelOnFirstWrap end
function a:SetMatchBarValueToAnimation(value) self.matchBarValueToAnimation=value end
function a:GetMatchBarValueToAnimation() return self.matchBarValueToAnimation end
function a:GetContinuousAnimatedValue() return self.continuousAnimatedValue or self:GetValue() end
local function color(self,r,g,b)
    for _,tex in ipairs(self.ColorableTextures or {}) do tex:SetVertexColor(r,g,b) end
end
function a:SetAnimatedTextureColors(r,g,b)
    self.animatedTextureColors={r,g,b}
    color(self,r,g,b)
end
function a:IsAnimating() return self.Anim:IsPlaying() end
function g:IsAnimating()
    return self.targetValue and self:GetValue()<self.targetValue
        or self.gainFinishedAnimation and self.gainFinishedAnimation:IsPlaying()
        or self.LevelUpMaxAlphaAnimation:IsPlaying()
        or self.overrideLevelUpMaxAlphaAnimation and self.overrideLevelUpMaxAlphaAnimation:IsPlaying()
end
function g:SetIsMaxLevelFunctionOverride(fn) self.overrideIsAtMaxLevel=fn end
function g:IsAtMaxLevel()
    if self.overrideIsAtMaxLevel then return self.overrideIsAtMaxLevel() end
    return self.maxLevel and self.level and self.level>=self.maxLevel
end
function g:SetLevelUpMaxAlphaAnimation(anim) self.overrideLevelUpMaxAlphaAnimation=anim end
function g:SetBarTexture(tex,defer)
    if defer then self.pendingBarTexture=tex else self:SetStatusBarTexture(tex) end
end
function g:SetAnimationTextures(flare,level,defer)
    if defer then
        self.pendingGainFlareAnimationTexture,self.pendingLevelUpTexture=flare,level
    else
        self.GainFlareAnimationTexture:SetAtlas(flare)
        self.LevelUpTexture:SetAtlas(level)
    end
end
function g:ApplyPendingTextures()
    if self.pendingBarTexture then
        self:SetBarTexture(self.pendingBarTexture)
        self.pendingBarTexture=nil
    end
    if self.pendingGainFlareAnimationTexture or self.pendingLevelUpTexture then
        self:SetAnimationTextures(self.pendingGainFlareAnimationTexture,self.pendingLevelUpTexture)
        self.pendingGainFlareAnimationTexture,self.pendingLevelUpTexture=nil,nil
    end
end
for suffix,field in pairs({OnClean="onCleanCallbacks",OnFinishedAnimating="animationFinishedCallbacks"}) do
    g["SubscribeTo"..suffix]=function(self,key,fn)
        self[field]=self[field] or {}
        self[field][key]=fn
    end
    g["UnsubscribeFrom"..suffix]=function(self,key)
        if self[field] then self[field][key]=nil end
    end
end
function g:IsDirty() return self.isDirty end
function g:ClearDirty()
    self.isDirty,self.accumulationTimeout=false,nil
    if self.onCleanCallbacks then for _,fn in pairs(self.onCleanCallbacks) do fn(self) end end
end
function g:OnFinishedAnimating()
    if self.animationFinishedCallbacks then for _,fn in pairs(self.animationFinishedCallbacks) do fn(self) end end
end
function g:ClearGainAnimationValues()
    self.gainAnimationStartTime,self.gainAnimationDuration=nil,nil
    self.levelIsIncreasing,self.targetValue,self.animatedValue,self.continuousAnimatedValue,self.startValue=nil,nil,nil,nil,nil
end
function g:FinishAnimationInstantly(anim)
    if anim and anim:IsPlaying() then anim:Restart(false,anim:GetDuration()) end
end

-- Both mixins queue new values while animating, but only gradual bars maintain
-- a dirty flag and notify subscribers when a batch has drained.
for _,methods in ipairs({a,g}) do
    local gradual=methods==g
    function methods:Reset() self.pendingReset=true end
    function methods:SetOnAnimatedValueChangedCallback(fn) self.animatedValueChangedCallback=fn end
    function methods:GetOnAnimatedValueChangedCallback() return self.animatedValueChangedCallback end
    function methods:SetDeferAnimationCallback(fn) self.DeferAnimation=fn end
    function methods:OnValueChanged()
        if self.animatedValueChangedCallback then self.animatedValueChangedCallback(self,self:GetAnimatedValue()) end
    end
    function methods:GetTargetValue() return self.pendingValue or self.targetValue or self:GetValue() end
    function methods:GetAnimatedValue() return self.animatedValue or self:GetValue() end
    function methods:MarkDirty(instant)
        if gradual then self.isDirty=true end
        self.accumulationTimeout=instant and 0 or self.accumulationTimeoutInterval
    end
    function methods:SetAnimatedValues(value,lo,hi,level,maxLevel)
        local moving=not gradual or self:IsDirty() or self:IsAnimating()
        if (moving or self:GetValue()~=value) and self.pendingValue~=value then
            self.pendingValue=value
            self:MarkDirty()
        end
        local oldLo,oldHi=self:GetMinMaxValues()
        if (moving or oldLo~=lo) and self.pendingMin~=lo or (moving or oldHi~=hi) and self.pendingMax~=hi then
            self.pendingMin,self.pendingMax=lo,hi
            self:MarkDirty()
        end
        if level and self.level~=level then
            self.pendingLevel=level
            self:MarkDirty()
        end
        if gradual then
            self.maxLevel=maxLevel
            if not self:IsVisible() then self:ProcessChangesInstantly() end
        end
    end
    function methods:OnUpdate(dt)
        if gradual then self:OnUpdateGainAnimation() end
        if self:IsAnimating() or not self.accumulationTimeout or self.DeferAnimation and self.DeferAnimation() then return end
        if self.pendingReset then self:ProcessChangesInstantly()
        elseif self.accumulationTimeout<=dt then self:ProcessChanges()
        else self.accumulationTimeout=self.accumulationTimeout-dt; return end
        if not gradual then self.accumulationTimeout=nil end
    end
    function methods:ProcessChangesInstantly()
        if gradual then
            self:ClearDirty()
            self:ClearGainAnimationValues()
            self:FinishAnimationInstantly(self.GainFlareAnimation)
            self:FinishAnimationInstantly(self.LevelUpRolloverAnimation)
            self:FinishAnimationInstantly(self.LevelUpMaxAnimation)
            self:FinishAnimationInstantly(self.overrideLevelUpMaxAlphaAnimation)
        end
        self.pendingReset=false
        if self.pendingMin or self.pendingMax then
            self:SetMinMaxValues(self.pendingMin,self.pendingMax)
            self.pendingMin,self.pendingMax=nil,nil
        end
        if self.pendingLevel then self.level,self.pendingLevel=self.pendingLevel,nil end
        if gradual then self:ApplyPendingTextures() end
        if self.pendingValue then
            self:SetValue(self.pendingValue)
            self.pendingValue=nil
            self:OnValueChanged()
        end
    end
    function methods:ProcessChanges()
        local wrap=false
        if self.pendingLevel then
            if not self.level or self.level==self.pendingLevel then self.level,self.pendingLevel=self.pendingLevel,nil
            elseif self.pendingLevel>self.level then wrap=true
            else return self:ProcessChangesInstantly() end
        end
        if not wrap and (self.pendingMin or self.pendingMax) then
            local lo,hi=self:GetMinMaxValues()
            local old,new=hi-lo,self.pendingMax-self.pendingMin
            local current=self:GetValue()
            self:SetMinMaxValues(self.pendingMin,self.pendingMax)
            if old~=0 and new~=0 and old~=new then
                self:SetValue(current*(old/new))
                self.animatedValue=nil
                if not gradual then self.continuousAnimatedValue=nil end
                self:OnValueChanged()
            end
            self.pendingMin,self.pendingMax=nil,nil
        end
        local lo,hi=self:GetMinMaxValues()
        local target=wrap and hi or self.pendingValue
        if not wrap then self.pendingValue=nil end
        if not target then
            if gradual then self:OnFinishedAnimating(); self:ClearDirty() end
            return
        end
        local old=self:GetValue()
        if not wrap and old==target then return end
        target=math.min(hi,target)
        local start=hi==lo and 0 or (old-lo)/(hi-lo)
        local delta=hi==lo and 0 or (target-lo)/(hi-lo)-start
        self.animatedValue=nil
        if not gradual then self.continuousAnimatedValue=nil end
        if delta<0 then
            self:SetValue(target)
            self:OnValueChanged()
            if gradual then self:OnFinishedAnimating(); self:ClearDirty() end
            return
        end
        self.startValue,self.targetValue,self.levelIsIncreasing=old,target,wrap
        if gradual then
            self.gainAnimationStartTime=GetTime()
            self.gainAnimationDuration=self:GetWidth()*delta*self.gainAnimationDurationPerDistance
            self:ClearDirty()
        elseif delta==0 then self:OnAnimFinished()
        else
            self:SetupAnimationGroupForValueChange(self.Anim,start,delta)
            self:StartTilingAnimation(start,delta)
        end
    end
end
function g:OnUpdateGainAnimation()
    if not self.targetValue then return end
    if self:GetValue()>=self.targetValue then self:OnGainAnimationFinished(); return end
    local progress=math.min((GetTime()-self.gainAnimationStartTime)/self.gainAnimationDuration,1)
    self.animatedValue=math.min(self.targetValue,math.floor(self.startValue+(self.targetValue-self.startValue)*progress))
    self:SetValue(self.animatedValue)
    self:OnValueChanged()
end
function g:OnGainAnimationFinished()
    if self.levelIsIncreasing then
        self.level=self.pendingLevel
        self:SetValue(self:IsAtMaxLevel() and self.targetValue or 0)
        self:MarkDirty(true)
        self:OnValueChanged()
        self.gainFinishedAnimation=self:IsAtMaxLevel() and self.LevelUpMaxAnimation or self.LevelUpRolloverAnimation
    else
        self:SetValue(self.targetValue)
        self:OnValueChanged()
        local _,hi=self:GetMinMaxValues()
        self.gainFinishedAnimation=self:GetValue()>=hi and self.LevelUpMaxAnimation or self.GainFlareAnimation
    end
    self.gainFinishedAnimation:Restart()
    self:ClearGainAnimationValues()
end
function a:OnSetStatusBarAnimUpdate(anim)
    self.continuousAnimatedValue=self.startValue+(self.targetValue-self.startValue)*anim:GetProgress()
    self.animatedValue=math.floor(self.continuousAnimatedValue)
    self:SetValue(self:GetMatchBarValueToAnimation() and self.animatedValue or self.targetValue)
    self:OnValueChanged()
end
function a:OnAnimFinished()
    if self.levelIsIncreasing then
        self.level=self.matchLevelOnFirstWrap and self.pendingLevel or self.level+1
        self:SetValue(0)
        self:MarkDirty(true)
    else self:SetValue(self.targetValue) end
    self:OnValueChanged()
    self.levelIsIncreasing,self.targetValue,self.animatedValue,self.continuousAnimatedValue,self.startValue=nil,nil,nil,nil,nil
end
function a:SetupAnimationForValueChange(anim,start,delta)
    local width=self:GetWidth()
    if anim.adjustAnchors then
        local target=anim:GetTarget()
        for i=1,target:GetNumPoints() do
            local p,r,rp,_,y=target:GetPoint(i)
            target:SetPoint(p,r,rp,start*width,y)
        end
    end
    if anim.durationPerDistance then anim:SetDuration(width*delta*anim.durationPerDistance) end
    if anim.delayPerDistance then anim:SetStartDelay(width*delta*anim.delayPerDistance) end
    if anim:GetObjectType()=="Translation" and anim.adjustOffsetX then anim:SetOffset(delta*width,0)
    elseif anim:GetObjectType()=="Scale" and anim.adjustScaleTo then anim:SetScaleTo(delta*width*(anim.scaleFactor or 1),1) end
    if anim.setStatusBarOnUpdate then anim:SetScript("OnUpdate",self.OnSetStatusBarAnimUpdateCallback) end
end
function a:SetupAnimationGroupForValueChange(group,start,delta)
    for _,anim in ipairs({group:GetAnimations()}) do self:SetupAnimationForValueChange(anim,start,delta) end
    group:SetScript("OnFinished",self.OnFinishedCallback)
    group:Play()
end
function a:AcquireTileTemplate()
    local n=(self.numUsedTileTemplates or 0)+1
    self.numUsedTileTemplates=n
    self.tileTemplates=self.tileTemplates or {}
    local tile=self.tileTemplates[n] or CreateFrame("FRAME",nil,self:GetParent(),self.tileTemplate)
    self.tileTemplates[n]=tile
    if self.animatedTextureColors then color(tile,unpack(self.animatedTextureColors)) end
    return n,tile
end
function a:ReleaseAllTileTemplate()
    if not self.tileTemplates then return end
    for _,tile in ipairs(self.tileTemplates) do tile.Anim:Stop(); tile:ClearAllPoints(); tile:Hide() end
    self.numUsedTileTemplates=0
end
function a:StartTilingAnimation(start,delta)
    local width,overlap=self.tileTemplateWidth,self.tileTemplateOverlap
    if not self.tileTemplate or not width or not overlap then return end
    self:ReleaseAllTileTemplate()
    assert(width>overlap)
    local remaining=self:GetWidth()*delta
    while remaining>overlap do
        local n,tile=self:AcquireTileTemplate()
        tile:Show()
        tile:SetPoint("LEFT",self,"LEFT",self:GetWidth()*start+(n-1)*width-(n-2)*overlap,0)
        if self.tileTemplateDelay then
            for _,anim in ipairs({tile.Anim:GetAnimations()}) do
                if anim:GetOrder()==1 then anim:SetStartDelay((n-1)*self.tileTemplateDelay) end
            end
        end
        tile:SetWidth(math.min(width,math.max(remaining,width/2)))
        tile.Anim:Play()
        remaining=remaining-(width-overlap)
    end
end
bind("AnimatedStatusBarMixin",a)
bind("GradualAnimatedStatusBarMixin",g)
for _,name in ipairs({"GainFlareAnimation","LevelUpRolloverAnimation","LevelUpMaxAnimation"}) do
    local flare=name=="GainFlareAnimation"
    local texture=flare and "GainFlareAnimationTexture" or "LevelUpTexture"
    bind(name.."Mixin",{
        OnPlay=function(self)
            local bar=self:GetParent()
            bar[texture]:Show()
            if name=="LevelUpMaxAnimation" then
                local alpha=bar.overrideLevelUpMaxAlphaAnimation or bar.LevelUpMaxAlphaAnimation
                alpha:Restart()
            end
        end,
        OnFinished=function(self)
            local bar=self:GetParent()
            bar[texture]:Hide()
            if not flare then bar:ApplyPendingTextures() end
            bar:OnFinishedAnimating()
        end,
    })
end

-- The template census captures group children but not timing, target, or
-- animation KeyValues. Reattach only these known Blizzard XML scripts.
local xml={}
st.frames.animatedBars=xml
local function timing(group,durations,secondOrder)
    local list={group:GetAnimations()}
    for i,anim in ipairs(list) do
        anim:SetOrder(secondOrder and secondOrder[i] and 2 or 1)
        anim:SetDuration(durations[i] or 0)
    end
    return list
end
function xml.AnimatedStatusBarGlowLinesTemplate(tile)
    timing(tile.Anim,{.2,.4,.3,.4},{[4]=true})
end
function xml.AnimatedStatusBarTemplate(bar,loads)
    local list=timing(bar.Anim,{.25,0,.2,.5,.4,.1,1,.25,0,0,.5,0,.1,.4,.4},{[4]=true,[7]=true,[11]=true})
    for i,anim in ipairs(list) do
        local tex=i<=4 and bar.SparkBurstMove or i<=7 and bar.BarGain or i<=11 and bar.BarTrailGlow or bar.BarGlow
        anim:SetTarget(tex)
        if i==2 or i==9 then anim.adjustOffsetX=true end
        if i==2 or i==5 or i==9 or i==14 then anim.adjustAnchors=true end
        if i==5 or i==10 or i==12 then anim.adjustScaleTo,anim.scaleFactor=true,.02 end
        if anim.adjustOffsetX or anim.adjustScaleTo then anim.durationPerDistance=.008 end
        if i==3 or i==14 or i==15 then anim.delayPerDistance=.008 end
        if i==5 then anim.setStatusBarOnUpdate=true end
    end
    if not loads.fn[bar] then loads.order[#loads.order+1]=bar end
    loads.fn[bar]=function(self) self:OnLoad() end
    bar:SetScript("OnUpdate",function(self,dt)
        if self.Anim:IsPlaying() then
            local gain=list[5]
            local update=gain:GetScript("OnUpdate")
            if update and (gain:GetProgress()<1 or self.continuousAnimatedValue~=self.targetValue) then update(gain,dt) end
            if self.Anim:GetProgress()>=1 then self.Anim:Finish() end
        end
        self:OnUpdate(dt)
    end)
end
function xml.GradualAnimatedStatusBarTemplate(bar)
    timing(bar.GainFlareAnimation,{.9})
    local rollover=timing(bar.LevelUpRolloverAnimation,{1,.5})
    rollover[1]:SetEndDelay(.5)
    rollover[2]:SetStartDelay(1)
    timing(bar.LevelUpMaxAnimation,{1})[1]:SetEndDelay(.25)
    timing(bar.LevelUpMaxAlphaAnimation,{.5})[1]:SetStartDelay(1)
    for _,key in ipairs({"GainFlareAnimation","LevelUpRolloverAnimation","LevelUpMaxAnimation"}) do
        local group,mixin=bar[key],_G[key.."Mixin"]
        group:SetScript("OnPlay",mixin.OnPlay)
        group:SetScript("OnFinished",mixin.OnFinished)
    end
    bar:SetScript("OnUpdate",function(self,dt)
        local group=self.gainFinishedAnimation
        if group and group:IsPlaying() and group:GetProgress()>=1 then group:Finish() end
        local alpha=self.overrideLevelUpMaxAlphaAnimation or self.LevelUpMaxAlphaAnimation
        if alpha:IsPlaying() and alpha:GetProgress()>=1 then alpha:Finish() end
        self:OnUpdate(dt)
    end)
end

-- Blizzard_ActionBar (Era) and Blizzard_StatusTrackingBar (Forever), Shared/StatusTrackingBar.lua.
local tracking={}
function tracking:Update() error("Implement an update function on your bar") end
function tracking:UpdateTick() end
function tracking:UpdateAll() self:Update(); self:UpdateTick(); self:UpdateTextVisibility() end
function tracking:SetBarText(text) self.OverlayFrame.Text:SetText(text) end
function tracking:ShowText() self:SetTextLocked(true) end
function tracking:HideText() self:SetTextLocked(false) end
function tracking:SetBarValues(value,lo,hi,level,maxLevel)
    if self.supportsAnimation then self.StatusBar:SetAnimatedValues(value,lo,hi,level,maxLevel)
    else self.StatusBar:SetMinMaxValues(lo,hi); self.StatusBar:SetValue(value) end
end
function tracking:ShouldBarTextBeDisplayed()
    return GetCVarBool("xpBarText") or self.textLocked or StatusTrackingBarManager:IsTextLocked()
end
function tracking:SetTextLocked(value)
    if self.textLocked~=value then self.textLocked=value; self:UpdateTextVisibility() end
end
function tracking:UpdateTextVisibility() self.OverlayFrame.Text:SetShown(self:ShouldBarTextBeDisplayed()) end
st.clientHooks=st.clientHooks or {}
st.clientHooks["StatusTrackingBarMixin.UpdateTick"]=true
st.clientHooks["StatusTrackingBarMixin.Update"]=true
bind("StatusTrackingBarMixin",tracking)

-- Shared/StatusTrackingManager.lua. A queued gain first reports clean, then
-- the container waits for its final flare or rollover before notifying owners.
local manager,container={},{}
function manager:IsTextLocked() return self.textLocked end
function manager:SetTextLocked(value)
    if self.textLocked~=value then self.textLocked=value; self:UpdateBarTextVisibility() end
end
function manager:GetNumBarsInDefaultPosition()
    local count=0
    for _,child in ipairs(self.barContainers) do
        if child:IsShown() and child:IsInDefaultPosition() then count=count+1 end
    end
    return count
end
for key,action in pairs({UpdateBarTextVisibility="UpdateBarTextVisibility",SetBarAnimation="SetBarAnimation",
    UpdateBarTicks="UpdateBarTick",ShowVisibleBarText="ShowText",HideVisibleBarText="HideText"}) do
    manager[key]=function(self,...)
        for _,child in ipairs(self.barContainers) do child[action](child,...) end
    end
end
function container:GetShownBar() return self.bars[self.shownBarIndex] end
function container:IsShownBarAnimating()
    local bar=self:GetShownBar()
    return bar and (bar.StatusBar:IsAnimating() or bar.StatusBar:IsDirty())
end
function container:IsAnimating()
    return self.FadeInAnimation:IsPlaying() or self.FadeOutAnimation:IsPlaying()
        or self.MaxLevelFadeOutAnimation:IsPlaying() or self:IsShownBarAnimating()
end
function container:SubscribeToShownBarOnFinishedAnimating()
    local row=self:GetShownBar()
    if not row then return end
    local bar=row.StatusBar
    if bar:IsDirty() then
        bar:SubscribeToOnClean(self,function(b)
            b:UnsubscribeFromOnClean(self)
            self:CheckIfStillAnimating()
        end)
    elseif bar:IsAnimating() then
        bar:SubscribeToOnFinishedAnimating(self,function(b)
            b:UnsubscribeFromOnFinishedAnimating(self)
            self:CheckIfStillAnimating()
        end)
    end
end
function container:CheckIfStillAnimating()
    if self:IsAnimating() then
        if self:IsShownBarAnimating() then self:SubscribeToShownBarOnFinishedAnimating() end
    elseif self.animationFinishedCallbacks then
        for _,fn in pairs(self.animationFinishedCallbacks) do fn(self) end
    end
end
function container:SubscribeToOnFinishedAnimating(key,fn)
    g.SubscribeToOnFinishedAnimating(self,key,fn)
    if self:IsShownBarAnimating() then self:SubscribeToShownBarOnFinishedAnimating() end
end
container.UnsubscribeFromOnFinishedAnimating=g.UnsubscribeFromOnFinishedAnimating
function container:SetBarAnimation(fn)
    for _,row in ipairs(self.bars) do row.StatusBar:SetDeferAnimationCallback(fn) end
end
for key,action in pairs({UpdateShownBarAll="UpdateAll",UpdateBarTextVisibility="UpdateTextVisibility",
    UpdateBarTick="UpdateTick",ShowText="ShowText",HideText="HideText"}) do
    container[key]=function(self)
        local row=self:GetShownBar()
        if row then row[action](row) end
    end
end
bind("StatusTrackingManagerMixin",manager)
bind("StatusTrackingBarContainerMixin",container)
bind("StatusTrackingBarContainerAnimationMixin",{OnFinished=function(self) self:GetParent():CheckIfStillAnimating() end})
if StatusTrackingBarManager then
    local root=StatusTrackingBarManager
    root.barContainers=root.barContainers or {}
    for key,fn in pairs(manager) do
        if not rawget(root,key) then root[key]=fn end
    end
end

if era then
    -- Blizzard_ActionBar/Classic/MainMenuBar.lua.
    bind(nil,{MainMenuTrackingBar_Configure=function(frame,onTop)
        local bar,overlay=frame.StatusBar,frame.OverlayFrame
        bar:SetFrameLevel(MainMenuBarArtFrame:GetFrameLevel()-1)
        bar:SetHeight(onTop and 8 or 13)
        frame:ClearAllPoints()
        frame:SetPoint(onTop and "BOTTOM" or "TOP",MainMenuBar,"TOP",0,onTop and -3 or 0)
        overlay.Text:SetPoint("CENTER",overlay,"CENTER",0,onTop and 3 or 1)
        for i=0,3 do bar["WatchBarTexture"..i]:SetShown(onTop) end
    end})
end

-- UnitFrame.lua on both clients. The health bar drives this overlay on update.
local loss={}
function loss:OnLoad()
    self:SetStatusBarColor(1,0,0,1)
    self:SetDuration(.25)
    self:SetStartDelay(.1)
    self:SetPauseDelay(.05)
    self:SetPostponeDelay(.05)
end
function loss:SetDuration(t) self.animationDuration=t or 0 end
function loss:SetStartDelay(t) self.animationStartDelay=t or 0 end
function loss:SetPauseDelay(t) self.animationPauseDelay=t or 0 end
function loss:SetPostponeDelay(t) self.animationPostponeDelay=t or 0 end
function loss:UpdateHealthMinMax() self:SetMinMaxValues(0,UnitHealthMax(self.unit)) end
function loss:SetUnitHealthBar(unit,bar)
    if self.unit==unit then return end
    bar.AnimatedLossBar,self.unit=self,unit
    self:SetAllPoints(bar)
    self:UpdateHealthMinMax()
end
function loss:GetHealthLossAnimationData(current,previous)
    if self.animationStartTime then
        local elapsed=GetTime()-self.animationStartTime
        if elapsed<=0 then return previous,0 end
        local t=elapsed/self.animationDuration
        if t<1 and previous>current then return previous-t*(previous-current),t end
    end
    return 0,1
end
function loss:CancelAnimation()
    self:Hide()
    self.animationStartTime,self.animationCompletePercent=nil,nil
end
function loss:BeginAnimation(value)
    self.animationStartValue=value
    self.animationStartTime=GetTime()+self.animationStartDelay
    self.animationCompletePercent=0
    self:Show()
    self:SetValue(value)
end
function loss:PostponeStartTime()
    self.animationStartTime=self.animationStartTime+self.animationPostponeDelay
end
function loss:UpdateHealth(current,previous)
    if current>=previous then
        if self.animationStartTime and current>=self.animationStartValue then self:CancelAnimation() end
    elseif not self.animationStartTime then self:BeginAnimation(previous)
    elseif self.animationCompletePercent<=0 then self:PostponeStartTime()
    else
        self.animationStartValue=self:GetHealthLossAnimationData(previous,self.animationStartValue)
        self.animationStartTime=GetTime()+self.animationPauseDelay
    end
end
function loss:UpdateLossAnimation(current)
    if (UnitGetTotalAbsorbs(self.unit) or 0)>0 then self:CancelAnimation() end
    if not self.animationStartTime then return end
    local value,t=self:GetHealthLossAnimationData(current,self.animationStartValue)
    self.animationCompletePercent=t
    if t>=1 then self:CancelAnimation() else self:SetValue(value) end
end
bind("AnimatedHealthLossMixin",loss)
