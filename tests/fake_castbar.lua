-- Blizzard_UIPanels_Game/Shared/CastingBarFrame.lua. The census carries texture
-- names but omits the ColorMixin references and Era's internal wrapped keys.
local st,installed,era=...
local g=_G
local function install(name,t,force)
    local mixin=g[name]
    if not mixin then return end
    for k,fn in pairs(t) do
        local path=name.."."..k
        if st.generated[path] and mixin[k]==st.generated[path] or force[k] and st.installedFrom[path]=="blizzard-ui" then
            mixin[k]=fn
            installed[#installed+1]=path
            st.generated[path],st.installedFrom[path]=nil,"fake_castbar.lua"
        end
    end
end
local types,infos={},{}
for k,key in pairs(g.CastingBarType) do
    local info=g.CastingBarTypeInfo[key]
    if info then
        info.classicFullColor=k=="Interrupted" and g.CASTBAR_CLASSIC_RED or g.CASTBAR_CLASSIC_GREEN
        info.classicFillColor=k=="Uninterruptable" and g.CASTBAR_CLASSIC_GRAY or k=="Interrupted" and g.CASTBAR_CLASSIC_RED
            or k=="Channel" and g.CASTBAR_CLASSIC_GREEN or g.CASTBAR_CLASSIC_YELLOW
        types[k]=era and g.secretwrap(key) or key
        infos[types[k]],infos[key]=info,info
    end
end
-- Each simulated secret is a distinct opaque object. Keep the type association
-- private to this bar model so the built-in art can still follow a cast.
local secretKeys=setmetatable({},{__mode="k"})
local function wrap(s,v)
    if not era and s.unit and g.C_Secrets.ShouldUnitSpellCastingBeSecret(s.unit) then
        local result=g.secretwrap(v)
        if infos[v] then secretKeys[result]=v end
        return result
    end
    return v
end
local B={}
function B:GetTypeInfo(kind) return infos[secretKeys[kind] or kind or types.Standard] end
function B:GetEffectiveType(channel,locked,trade,empowered)
    if trade then return types.ApplyingCrafting end
    return wrap(self,locked and types.Uninterruptable or channel and types.Channel or empowered and types.Empowered or types.Standard)
end
local function locked(s) return (secretKeys[s.barType] or s.barType)==types.Uninterruptable end
function B:IsInterruptable() return wrap(self,not locked(self)) end
function B:UpdateBarFillTexture(full)
    local info=self:GetTypeInfo(self.barType)
    if self.classicStyleCastBar then
        self:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        self:SetStatusBarColor((full and info.classicFullColor or info.classicFillColor):GetRGB())
    else
        self:SetStatusBarTexture(full and info.full or info.filling)
        self:SetStatusBarColor(1,1,1)
    end
end
function B:OnLoad(unit,trade,shield)
    self.StagePoints,self.StagePips,self.StageTiers={},{},{}
    self:SetUnit(unit,trade,shield)
    self.showCastbar,self.showIcon=true,true
    local point,_,_,_,y=self.Spark:GetPoint(1)
    if point=="CENTER" then self.Spark.offsetY=y end
end
local events={"INTERRUPTED","DELAYED","CHANNEL_START","CHANNEL_UPDATE","CHANNEL_STOP","EMPOWER_START",
    "EMPOWER_UPDATE","EMPOWER_STOP","INTERRUPTIBLE","NOT_INTERRUPTIBLE","START","STOP","FAILED"}
local function clear(s) s.casting,s.channeling,s.reverseChanneling=nil,nil,nil end
function B:SetUnit(unit,trade,shield)
    if self.unit==unit then return end
    self.unit,self.spellID,self.showTradeSkills,self.showShield=unit,nil,trade,shield
    clear(self)
    self:StopAnims()
    for _,suffix in ipairs(events) do
        local event="UNIT_SPELLCAST_"..suffix
        if unit then self:RegisterUnitEvent(event,unit) else self:UnregisterEvent(event) end
    end
    if unit then
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:OnEvent("PLAYER_ENTERING_WORLD")
    else
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        self:UpdateShownState(false)
    end
end
function B:OnEvent(event,unit,id,spellID,arg4,arg5)
    if event=="PLAYER_ENTERING_WORLD" then
        unit=self.unit
        if g.UnitChannelInfo(unit) then event="UNIT_SPELLCAST_CHANNEL_START"
        elseif g.UnitCastingInfo(unit) then event="UNIT_SPELLCAST_START"
        else self:FinishSpell(); return end
    end
    if unit~=self.unit then return end
    local kind=event:match("^UNIT_SPELLCAST_(.*)")
    if kind=="START" or kind=="CHANNEL_START" or kind=="EMPOWER_START" then self:HandleCastStart(event)
    elseif kind=="STOP" then self:HandleCastStop(event,id,false,nil)
    elseif kind=="CHANNEL_STOP" then self:HandleCastStop(event,id,arg4==nil,arg4)
    elseif kind=="EMPOWER_STOP" then self:HandleCastStop(event,id,arg4,arg5)
    elseif kind=="INTERRUPTED" or kind=="FAILED" then self:HandleInterruptOrSpellFailed(false,event,id,arg4)
    elseif kind=="DELAYED" then self:HandleCastDelayed()
    elseif kind=="CHANNEL_UPDATE" or kind=="EMPOWER_UPDATE" then self:HandleChannelUpdateDelayed()
    elseif kind=="INTERRUPTIBLE" or kind=="NOT_INTERRUPTIBLE" then self:UpdateInterruptibleState(kind=="NOT_INTERRUPTIBLE") end
end
function B:OnShow()
    if not self.unit then return end
    if self.casting then
        local start=select(4,g.UnitCastingInfo(self.unit))
        if start then self.value=g.GetTime()-start/1000 end
    else
        local stop=select(5,g.UnitChannelInfo(self.unit))
        if stop then self.value=stop/1000-g.GetTime() end
    end
end
function B:ShouldShowCastBar() return self.showCastbar and self.unit~=nil end
function B:SetAndUpdateShowCastbar(show) self.showCastbar=show; self:UpdateIsShown() end
function B:UpdateIsShown()
    if self.casting and self:ShouldShowCastBar() then self:OnEvent("PLAYER_ENTERING_WORLD")
    else self:UpdateShownState(false) end
end
function B:UpdateShownState(show)
    if self==g.PlayerCastingBarFrame and not g.GameRulesUtil.ShouldShowPlayerCastBar() then show=false end
    self:UpdateCastTimeTextShown()
    if self.isInEditMode then self:StopFinishAnims(); self:ApplyAlpha(1); self:Show(); return end
    if show==nil then show=self.casting and self:ShouldShowCastBar() end
    self:SetShown(show)
end
function B:AddWidgetForFade(w)
    self.additionalFadeWidgets=self.additionalFadeWidgets or {}
    self.additionalFadeWidgets[w]=true
end
function B:ApplyAlpha(alpha)
    self:SetAlpha(alpha)
    if self.additionalFadeWidgets then for widget in pairs(self.additionalFadeWidgets) do widget:SetAlpha(alpha) end end
end
function B:SetNameTextShown(show) if self.Text then self.Text:SetShown(show) end end
function B:SetCastTimeTextShown(show) self.showCastTimeSetting=show; self:UpdateCastTimeTextShown() end
function B:UpdateCastTimeTextShown()
    if not self.CastTimeText then return end
    local show=self.showCastTimeSetting and (self.casting or self.channeling or self.isInEditMode)
    self.CastTimeText:SetShown(show)
    if show and self.isInEditMode and not self.CastTimeText.text then self:UpdateCastTimeText() end
end
function B:UpdateCastTimeText()
    if not self.CastTimeText then return end
    local seconds=0
    if self.casting or self.channeling then
        local low,high=self:GetMinMaxValues()
        seconds=math.max(low,self.casting and high-self:GetValue() or self:GetValue())
    elseif self.isInEditMode then seconds=10 end
    self.CastTimeText:SetText(g.CAST_BAR_CAST_TIME:format(seconds))
end
function B:SetIconShown(show)
    if self.Icon then self.showIcon=show; self:UpdateIconShown() end
end
function B:ShouldIconBeShown()
    return not not self.showIcon and (self.look==nil or self.look=="UNITFRAME") and not (self.HideIconWhenNotInterruptible and locked(self))
end
function B:UpdateIconShown()
    if self.Icon then self.Icon:SetShown(self:ShouldIconBeShown()) end
    if self.BorderShield then
        local show=self.showShield and locked(self)
        self.BorderShield:SetShown(show)
        if self.BarBorder then self.BarBorder:SetShown(not show) end
    end
end
function B:SetTargetNameTextShown(show) if self.CastTargetNameText then self.CastTargetNameText:SetShown(show) end end
function B:SetTargetNameText(name) if self.CastTargetNameText then self.CastTargetNameText:SetText(name) end end
function B:UpdateTargetNameText()
    local field=self.CastTargetNameText
    if not field or not field:IsShown() then return end
    if not g.UnitShouldDisplaySpellTargetName(self.unit) then self:SetTargetNameText(nil); return end
    self:SetTargetNameText(g.UnitSpellTargetName(self.unit))
    local r,gc,b=g.GetClassColor(g.UnitSpellTargetClass(self.unit))
    field:SetVertexColor(r,gc,b)
end
function B:SetHighlightImportantCasts(show) self.highlightImportantCasts=show; self:UpdateHighlightImportantCast() end
function B:GetHighlightImportantCasts() return self.highlightImportantCasts==true end
function B:UpdateHighlightImportantCast()
    self:SetIsHighlightedImportantCast(self:GetHighlightImportantCasts() and self.spellID~=nil and g.C_Spell.IsSpellImportant(self.spellID))
end
function B:SetIsHighlightedImportantCast(value)
    self.isHighlightedImportantCast=value
    if self.ImportantCastIndicator then self.ImportantCastIndicator:SetShown(value) end
    if self.ImportantCastFlashAnim then self.ImportantCastFlashAnim:SetPlaying(value) end
end
function B:GetIsHighlightedImportantCast() return self.isHighlightedImportantCast end
function B:SetHighlightWhenCastTarget(show) self.highlightWhenCastTarget=show; self:UpdateHighlightWhenCastTarget() end
function B:GetHighlightWhenCastTarget() return self.highlightWhenCastTarget==true end
function B:UpdateHighlightWhenCastTarget() self:SetIsHighlightedCastTarget(self:GetHighlightWhenCastTarget() and g.PlayerIsSpellTarget(self.unit)) end
function B:SetIsHighlightedCastTarget(value)
    self.isHighlightedCastTarget=value
    if self.CastTargetIndicator then self.CastTargetIndicator:SetShown(value) end
end
function B:GetIsHighlightedCastTarget() return self.isHighlightedCastTarget end

local function eachFX(s,field,action)
    for _,info in pairs(g.CastingBarTypeInfo) do
        local obj=info[field] and s[info[field]]
        if obj then action(obj,info) end
    end
end
function B:ShowSpark()
    local kind=secretKeys[self.barType] or self.barType
    if self.Spark then
        self.Spark:Show()
        if not self.classicStyleCastBar then
            self.Spark:SetAtlas(kind==types.Interrupted and "ui-castingbar-pip-red" or kind==types.Empowered and "ui-castingbar-empower-cursor" or "ui-castingbar-pip")
            self.Spark.offsetY=kind==types.Empowered and 4 or 0
        end
    end
    eachFX(self,"sparkFx",function(fx,info) fx:SetShown(self.playCastFX and info==self:GetTypeInfo(kind)) end)
end
function B:HideSpark()
    if self.Spark then self.Spark:Hide() end
    eachFX(self,"sparkFx",function(fx) fx:Hide() end)
end
local function play(anim) if anim then anim:Play() end end
local function stop(anim) if anim then anim:Stop() end end
function B:PlayInterruptAnims()
    play(self.HoldFadeOutAnim)
    if not self.playCastFX then return end
    if self.InterruptShakeAnim and tonumber(g.GetCVar("ShakeStrengthUI"))>0 then play(self.InterruptShakeAnim) end
    play(self.InterruptGlowAnim)
    play(self.InterruptSparkAnim)
end
function B:StopInterruptAnims()
    stop(self.HoldFadeOutAnim)
    stop(self.InterruptShakeAnim)
    stop(self.InterruptGlowAnim)
    stop(self.InterruptSparkAnim)
end
function B:PlayFadeAnim()
    stop(self.FlashLoopingAnim)
    play(self.FlashAnim)
    if self.FadeOutAnim and self:GetAlpha()>0 and self:IsVisible() then
        if self.reverseChanneling and self.CurrSpellStage<self.NumStages then play(self.HoldFadeOutAnim)
        elseif not self.isInEditMode then self.FadeOutAnim:Play() end
    end
end
function B:PlayFinishAnim()
    if not self.playCastFX then return end
    local info=self:GetTypeInfo(self.barType)
    if info.finishAnim and (not info.finishCondition or info.finishCondition(self)) then play(self[info.finishAnim]) end
    if self.barType==types.Empowered then
        for i=1,self.CurrSpellStage do
            local tier=self.StageTiers[i]
            if tier and tier.FinishAnim then stop(tier.FlashAnim); play(tier.FinishAnim) end
        end
    end
end
function B:StopFinishAnims()
    stop(self.FlashAnim)
    stop(self.FadeOutAnim)
    eachFX(self,"finishAnim",stop)
end
function B:StopAnims() self:StopInterruptAnims(); self:StopFinishAnims() end
local function full(s) s:SetValue(s.maxValue); s:UpdateCastTimeText() end
function B:ApplyInterruptFilledState() full(self); self:HideSpark() end
function B:HandleCastStart(event)
    local channel=event=="UNIT_SPELLCAST_CHANNEL_START"
    local empower=event=="UNIT_SPELLCAST_EMPOWER_START"
    local name,text,icon,start,finish,trade,id,locked,spell,_,stages
    if channel or empower then
        name,text,icon,start,finish,trade,locked,spell,_,stages=g.UnitChannelInfo(self.unit)
    else name,text,icon,start,finish,trade,id,locked,spell=g.UnitCastingInfo(self.unit) end
    if not name or trade and not self.showTradeSkills then self:UpdateShownState(false); return end
    local charge=stages and stages>0
    if charge then finish=finish+g.GetUnitEmpowerHoldAtMaxTime(self.unit) end
    self.barType=self:GetEffectiveType(channel,locked,trade,charge)
    if charge then self:SetColorFill(0,0,0,0) else self:UpdateBarFillTexture(false) end
    self:ClearStages()
    self:ShowSpark()
    self.value=channel and finish/1000-g.GetTime() or g.GetTime()-start/1000
    self.maxValue=(finish-start)/1000
    self:SetMinMaxValues(0,self.maxValue)
    self:SetValue(self.value)
    self:UpdateCastTimeText()
    if self.Text then self.Text:SetText(text) end
    if self.Icon then self.Icon:SetTexture(icon) end
    if empower then self.casting,self.channeling,self.reverseChanneling=true,false,true
    elseif channel then self.casting,self.channeling,self.reverseChanneling=nil,true,nil
    else self.casting,self.channeling,self.reverseChanneling,self.castID=true,nil,nil,id end
    self.spellID=spell
    self:UpdateIconShown()
    self:StopAnims()
    self:ApplyAlpha(1)
    self:UpdateHighlightImportantCast()
    self:UpdateHighlightWhenCastTarget()
    self:UpdateTargetNameText()
    self:UpdateShownState(self:ShouldShowCastBar())
    if charge then self:AddStages(stages) end
end
local function finish(s,manual)
    local normal=not s.reverseChanneling and not s.channeling
    if not manual and normal and s.maxValue then full(s) end
    s:UpdateBarFillTexture(true)
    if not manual or not s.reverseChanneling then s:HideSpark() end
    if s.Flash then
        if not s.classicStyleCastBar then s.Flash:SetAtlas(s:GetTypeInfo(s.barType).glow) end
        s.Flash:SetAlpha(0)
        s.Flash:Show()
    end
    if manual and normal then full(s) end
    s:PlayFadeAnim()
    s:PlayFinishAnim()
    clear(s)
end
function B:FinishSpell() finish(self,false) end
function B:HandleCastStop(event,id,complete,by)
    if not self:IsVisible() then self:UpdateShownState(false) end
    if event=="UNIT_SPELLCAST_STOP" then
        if not self.casting or self.castID~=id then return end
    elseif (self.channeling or self.reverseChanneling) and (event=="UNIT_SPELLCAST_CHANNEL_STOP" or event=="UNIT_SPELLCAST_EMPOWER_STOP") then
        if not complete then self:HandleInterruptOrSpellFailed(true,event,id,by); return end
    else return end
    finish(self,true)
end
local function delayed(s,channel)
    if not s:IsShown() then return end
    local query=channel and g.UnitChannelInfo or g.UnitCastingInfo
    local name,_,_,start,finish,trade,_,locked=query(s.unit)
    if not name or trade and not s.showTradeSkills then s:UpdateShownState(false); return end
    s.value=channel and finish/1000-g.GetTime() or g.GetTime()-start/1000
    s.maxValue=(finish-start)/1000
    s:SetMinMaxValues(0,s.maxValue)
    if channel then s:SetValue(s.value); s:UpdateCastTimeText()
    elseif not s.casting then
        s.barType=s:GetEffectiveType(false,locked,trade,false)
        s:UpdateBarFillTexture(false)
        s:ClearStages()
        s:ShowSpark()
        if s.Flash then s.Flash:SetAlpha(0); s.Flash:Hide() end
        s.casting,s.channeling,s.reverseChanneling=true,nil,nil
        s:StopAnims()
    end
end
function B:HandleCastDelayed() delayed(self,false) end
function B:HandleChannelUpdateDelayed() delayed(self,true) end
function B:UpdateInterruptibleState(locked)
    if not self.casting and not self.channeling then return end
    local trade=select(6,g.UnitCastingInfo(self.unit))
    self.barType=self:GetEffectiveType(false,locked,trade,false)
    self:UpdateBarFillTexture(false)
    self:UpdateIconShown()
end
function B:GetInterruptText(by)
    local name=by and g.UnitNameFromGUID and g.UnitNameFromGUID(by)
    if not name or name=="" then return g.INTERRUPTED end
    local _,class=g.UnitClassFromGUID(by)
    local color=g.RAID_CLASS_COLORS[class]
    return g.SPELL_INTERRUPTED_BY:format(color and color:WrapTextInColorCode(name) or name)
end
function B:HandleInterruptOrSpellFailed(force,event,id,by)
    if not force and (not self:IsShown() or not self.casting or self.castID~=id or self.FadeOutAnim and self.FadeOutAnim:IsPlaying()) then return end
    self.barType=wrap(self,types.Interrupted)
    self:UpdateBarFillTexture(true)
    self:ShowSpark()
    if self.Text then self.Text:SetText(event=="UNIT_SPELLCAST_FAILED" and g.FAILED or self:GetInterruptText(by)) end
    clear(self)
    self:PlayInterruptAnims()
    if self.classicStyleCastBar then self:ApplyInterruptFilledState() end
end
function B:OnUpdate(dt)
    if self.casting or self.reverseChanneling then
        self.value=self.value+dt
        if self.reverseChanneling and self.NumStages>0 then self:UpdateStage() end
        if self.value>=self.maxValue then
            full(self)
            if not self.reverseChanneling then self:FinishSpell()
            elseif self.FlashLoopingAnim and not self.FlashLoopingAnim:IsPlaying() then
                self.FlashLoopingAnim:Play()
                self.Flash:Show()
            end
            self:HideSpark()
            return
        end
    elseif self.channeling then
        self.value=self.value-dt
        if self.value<=0 then self:FinishSpell(); return end
    else return end
    self:SetValue(self.value)
    self:UpdateCastTimeText()
    if self.Flash then self.Flash:Hide() end
    if self.Spark then
        local x=(era and self.value or math.max(0,self.value))/self.maxValue*self:GetWidth()
        self.Spark:SetPoint("CENTER",self,"LEFT",x,self.Spark.offsetY or 0)
    end
end
function B:AddStages(count)
    self.CurrSpellStage,self.NumStages=-1,count+1
    self.StagePoints,self.StagePips,self.StageTiers={},{},{}
    local l,r=self:GetLeft(),self:GetRight()
    if not l or not r then return end
    self.StagePipPool=self.StagePipPool or {}
    self.ChargeTierPool=self.ChargeTierPool or {}
    local total=0
    local template=self.StandardFinish and "CastingBarFrameStagePipFXTemplate" or "CastingBarFrameStagePipTemplate"
    for i=1,count do
        local duration=g.GetUnitEmpowerStageDuration(self.unit,i-1)
        if duration>=0 then
            total=total+duration
            self.StagePoints[i]=total
            local offset=(r-l)*total/(self.maxValue*1000)
            local key="StagePip"..i
            local pip=self.StagePipPool[key] or g.CreateFrame("Frame",nil,self,template)
            self.StagePipPool[key]=pip
            self.StagePips[#self.StagePips+1]=pip
            pip:ClearAllPoints()
            pip:SetPoint("TOP",self,"TOPLEFT",offset,-1)
            pip:SetPoint("BOTTOM",self,"BOTTOMLEFT",offset,1)
            pip:Show()
            if pip.BasePip then pip.BasePip:Show() end
        end
    end
    for i=1,count do
        local key="ChargeTier"..i
        local tier=self.ChargeTierPool[key] or g.CreateFrame("Frame",nil,self,"CastingBarFrameStageTierTemplate")
        self.ChargeTierPool[key],self.StageTiers[i]=tier,tier
        local a,b=self.StagePips[i],self.StagePips[i+1]
        if a then tier:SetPoint("TOPLEFT",a,"TOP",0,0) end
        if b then tier:SetPoint("BOTTOMRIGHT",b,"BOTTOM",0,0)
        else tier:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",0,1) end
        stop(tier.FlashAnim)
        stop(tier.FinishAnim)
        if tier.Normal then
            local left,right=(tier:GetLeft()-l)/(r-l),(tier:GetRight()-l)/(r-l)
            for region,prefix in pairs({Normal="",Disabled="disabled-",Glow="glow-"}) do
                tier[region]:SetAtlas("ui-castingbar-"..prefix.."tier"..i.."-empower")
                tier[region]:SetTexCoord(left,right,0,1)
            end
            tier.Normal:Hide()
            tier.Disabled:Show()
            tier.Glow:SetAlpha(0)
        end
        tier:Show()
    end
end
function B:UpdateStage()
    local stage=0
    for i=1,self.NumStages do
        if self.StagePoints[i] then
            if self.value*1000<=self.StagePoints[i] then break end
            stage=i
        end
    end
    if self.CurrSpellStage==stage then return end
    self.CurrSpellStage=stage
    local pip=self.StagePips[stage]
    if pip and stage<self.NumStages then play(pip.StageAnim) end
    if self.playCastFX then
        if stage==self.NumStages-1 then play(self.StageFinish)
        elseif stage>0 then play(self.StageFlash) end
    end
    local tier=self["ChargeTier"..stage]
    if tier then tier.Normal:Show(); tier.Disabled:Hide(); tier.FlashAnim:Play() end
end
function B:ClearStages()
    if self.ChargeGlow then self.ChargeGlow:Hide() end
    if self.ChargeFlash then self.ChargeFlash:SetAlpha(0) end
    for _,pip in pairs(self.StagePips) do
        for i=1,self.NumStages do stop(pip["Stage"..i]) end
        pip:Hide()
    end
    for _,tier in pairs(self.StageTiers) do tier:Hide() end
    self.NumStages=0
    g.wipe(self.StagePoints)
    g.wipe(self.StageTiers)
end
function B:SimulateCast(d)
    d.barType=d.barType or types.Standard
    d.iconTexture=d.iconTexture or "Interface\\Icons\\INV_Misc_QuestionMark"
    d.spellName=d.spellName or g.UNIT_NAMEPLATES_SPELL_NAME_PREVIEW
    d.targetName=d.targetName or g.UNIT_NAMEPLATES_TARGET_NAME_PREVIEW
    d.castTime=d.castTime or 3
    d.isImportantSpell=d.isImportantSpell or false
    d.isSpellTarget=d.isSpellTarget or false
    self.barType=d.barType
    self:UpdateBarFillTexture(false)
    self.Icon:SetTexture(d.iconTexture)
    self.Text:SetText(d.spellName)
    self:SetTargetNameText(d.targetName)
    self:SetIsHighlightedImportantCast(self:GetHighlightImportantCasts() and d.isImportantSpell)
    self:SetIsHighlightedCastTarget(self:GetHighlightWhenCastTarget() and d.isSpellTarget)
    self:SetMinMaxValues(0,d.castTime)
    self.maxValue=d.castTime
    self:ShowSpark()
    self:SetValue(0)
    self.value,self.casting=0,true
    self:StopAnims()
    self:ApplyAlpha(1)
    self:UpdateShownState(true)
end
function B:SetLook(look)
    self.look=look
    local modern=not self.classicStyleCastBar
    local unit,overlay=look=="UNITFRAME",look=="OVERLAY"
    if not unit and not overlay and look~="CLASSIC" then return end
    self.playCastFX=not unit and (overlay or modern)
    if unit then self:SetSize(150,10)
    elseif overlay or modern then self:SetSize(208,11)
    else self:SetSize(195,13) end
    local border,shield,text=self.Border,self.BorderShield,self.Text
    if not modern and not overlay then
        border:ClearAllPoints()
        border:SetTexture("Interface\\CastingBar\\UI-CastingBar-Border"..(unit and "-Small" or ""))
        if unit then
            border:SetSize(0,56)
            border:SetPoint("TOPLEFT",-23,23)
            border:SetPoint("TOPRIGHT",23,23)
        else border:SetSize(256,64); border:SetPoint("TOP",0,28) end
    end
    shield:ClearAllPoints()
    text:Show()
    text:ClearAllPoints()
    if unit then
        shield:SetSize(0,modern and 49 or 56)
        shield:SetPoint("TOPLEFT",-28,modern and 20 or 23)
        shield:SetPoint("TOPRIGHT",18,modern and 20 or 23)
        text:SetSize(0,16)
        text:SetPoint("TOPLEFT",0,modern and 3 or 4)
        text:SetPoint("TOPRIGHT",0,modern and 3 or 4)
        text:SetFontObject("SystemFont_Shadow_Small")
    else
        shield:SetSize(256,64)
        shield:SetPoint("TOP",0,28)
        text:SetSize(overlay and 300 or 185,overlay and 20 or 16)
        text:SetPoint("TOP",0,overlay and 30 or modern and -10 or 5)
        text:SetFontObject(overlay and "GameFontNormalLarge" or modern and "GameFontHighlightSmall" or "GameFontHighlight")
    end
    if self.TextBorder then self.TextBorder:SetShown(look=="CLASSIC") end
    self:UpdateIconShown()
    if self.DropShadow then self.DropShadow:SetShown(overlay) end
end
-- Era has no UnitNameFromGUID or complete stage pip templates.
local force={GetInterruptText=era,AddStages=era,ApplyStyleAndAnchoring=true,
    GetEffectiveType=not era,HandleInterruptOrSpellFailed=not era,GetTypeInfo=not era,IsInterruptable=not era,
    ShouldIconBeShown=not era,UpdateIconShown=not era,ShowSpark=not era}
install("CastingBarMixin",B,force)

-- Blizzard_NamePlates/Blizzard_NamePlateCastingBar.lua. Use the live CVar,
-- since CVarCallbackRegistry's number lookup is a placeholder.
function B:OnLoad()
    g.CastingBarMixin.OnLoad(self,nil,false,true)
    if not era then g.PixelUtil.SetRoundLayoutToNearestPixelRecursively(self,true) end
end
function B:ShouldShowCastBar()
    if self:IsShowOnlyName() or self:IsWidgetsOnlyMode() then return false end
    return g.CastingBarMixin.ShouldShowCastBar(self)
end
function B:ApplyStyleAndAnchoring(o)
    self.classicStyleCastBar=o.useClassicCastBar
    self.HideIconWhenNotInterruptible=o.hideIconWhenNotInterruptible
    local point=era and g.PixelUtil.SetPoint or function(frame,...) frame:SetPoint(...) end
    local size=era and g.PixelUtil.SetSize or function(frame,...) frame:SetSize(...) end
    local parent=self:GetParent()
    local border,shield,target,name=self.Border,self.BorderShield,self.CastTargetIndicator,self.CastTargetNameText
    for _,region in ipairs({self,border,shield,target,name,self.Icon,self.Text}) do region:ClearAllPoints() end
    if o.useClassicCastBar then
        local h,v=o.horizontalScale,o.verticalScale
        point(self,"TOPLEFT",parent,"TOPLEFT",20.75*h,.5*v)
        point(self,"BOTTOMRIGHT",parent,"BOTTOMRIGHT",-3.5*h,.5*v)
        point(self.Icon,"CENTER",border,"LEFT",11.5*h,0)
        point(self.Text,"TOPLEFT",self,"TOPLEFT",0,-v)
        point(self.Text,"BOTTOMRIGHT",self,"BOTTOMRIGHT",0,-v)
        point(name,"TOPRIGHT",self,"BOTTOMRIGHT",0,0)
        self.Background:SetColorTexture(0,0,0,.5)
        border:Show()
        point(border,"CENTER",parent,"CENTER",0,0)
        size(border,o.castBarBorderWidth,o.castBarBorderHeight)
        point(target,"TOPLEFT",self,"TOPLEFT",-1.5*h,v)
        point(target,"BOTTOMRIGHT",self,"BOTTOMRIGHT",1.5*h,-2.25*v)
        self.Spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
        self.Spark.offsetY=-1
        size(self.Spark,32,32)
        shield:SetTexture("Interface\\CastingBar\\UI-CastingBar-Small-Shield")
        size(shield,0,0)
        point(shield,"TOPLEFT",self,"TOPLEFT",-20*h,11*v)
        point(shield,"BOTTOMRIGHT",self,"BOTTOMRIGHT",13*h,-13*v)
    else
        if o.spellNameInsideCastBar==true then
            point(self,"TOPLEFT",parent,"TOPLEFT",0,0)
            point(self,"BOTTOMRIGHT",parent,"BOTTOMRIGHT",0,0)
            point(self.Icon,"LEFT",self,"LEFT",0,0)
        else
            point(self.Icon,"BOTTOMLEFT",parent,"BOTTOMLEFT",0,0)
            point(self,"BOTTOM",self.Icon,"TOP",0,0)
            point(self,"LEFT",parent,"BOTTOMLEFT",0,0)
            point(self,"RIGHT",parent,"BOTTOMRIGHT",0,0)
        end
        point(self.Text,"LEFT",self.Icon,"RIGHT",2,0)
        point(name,"LEFT",self.Text,"RIGHT",2,0)
        point(name,"RIGHT",self,"RIGHT",-4,0)
        self.Background:SetAtlas("ui-castingbar-background")
        border:Hide()
        point(target,"TOPLEFT",self,"TOPLEFT",-4,4)
        point(target,"BOTTOMRIGHT",self,"BOTTOMRIGHT",4,-4)
        self.Spark:SetAtlas("ui-castingbar-pip")
        self.Spark.offsetY=0
        size(self.Spark,4,12)
        shield:SetAtlas("nameplates-InterruptShield")
        size(shield,o.castBarShieldWidth,o.castBarShieldHeight)
        point(shield,"RIGHT",self.Icon,"RIGHT",0,0)
    end
    size(self.Icon,o.castIconWidth,o.castIconHeight)
    local small=g.GetCVarNumberOrDefault(g.NamePlateConstants.SIZE_CVAR)<2
    point(self.ImportantCastIndicator,"TOPLEFT",self,"TOPLEFT",small and -20 or -26,3)
    point(self.ImportantCastIndicator,"BOTTOMRIGHT",self,"BOTTOMRIGHT",small and 20 or 25,-3)
end
install("NamePlateCastingBarMixin",B,force)
-- The spell bar's icon is left of the bar (measured by CTProbeWidgets on both clients). The census frame lacks the anchor.
function st.setupSpellBar(bar)
    if rawget(bar,"Icon") and not bar.Icon:IsObjectType("Texture") then rawset(bar,"Icon",bar:CreateTexture()) end
    local icon=bar.Icon
    if icon and icon.GetNumPoints and icon:GetNumPoints()==0 then icon:SetPoint("RIGHT",bar,"LEFT",era and -3.5 or -2,era and 1 or -5) end
end
for _,name in ipairs({"TargetFrameSpellBar","FocusFrameSpellBar"}) do
    if rawget(g,name) then st.setupSpellBar(g[name]) end
end
