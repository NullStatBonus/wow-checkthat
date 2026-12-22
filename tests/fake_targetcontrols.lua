local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_targetcontrols.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_UnitFrame/{Classic,Mainline,Camelot}/TargetFrame.lua
local target,tot,cast={},{},{}
local function context(f) return f.TargetFrameContent.TargetFrameContentContextual end
local function main(f) return f.TargetFrameContent.TargetFrameContentMain end
local function death(f,secondary)
    local dead,down=f.deadText,f.unconsciousText
    if not era then
        local bars=secondary and f.HealthBar or main(f).HealthBarsContainer
        dead,down=bars.DeadText,bars.UnconsciousText
    end
    local zero=UnitHealth(f.unit)<=0 and UnitIsConnected(f.unit)
    local unconscious=zero and UnitIsUnconscious(f.unit)
    dead:SetShown(zero and not unconscious)
    down:SetShown(unconscious)
    if era and secondary then f.background:SetAlpha(zero and .9 or 1) end
end
function target:CheckDead() death(self,false) end
function tot:CheckDead() death(self,true) end
function target:HealthUpdate(elapsed,unit)
    if not UnitIsPlayer(unit) or self.unitHPPercent<=0 or self.unitHPPercent>.2 then return end
    local n=self.statusCounter+elapsed
    if n>.5 then self.statusSign=-self.statusSign end
    self.statusCounter=n%.5
    local amount=self.statusCounter*256
    local portrait=self.portrait
    if not era then portrait=self.TargetFrameContainer.Portrait end
    if portrait then portrait:SetAlpha((self.statusSign==1 and 127+amount or 255-amount)/255) end
end
function target:OnUpdate(elapsed)
    local t=self.totFrame
    if era and t and t:IsShown()~=UnitExists(t.unit) then t:Update() end
    self.elapsed=(self.elapsed or 0)+elapsed
    if self.elapsed>.5 then
        self.elapsed=0
        UnitFrame_UpdateThreatIndicator(self.threatIndicator,self.threatNumericIndicator,self.feedbackUnit)
    end
end
function target:UpdateRaidTargetIcon()
    local icon=era and self.raidTargetIcon or context(self).RaidTargetIcon
    local index=GetRaidTargetIndex(self.unit)
    if index then SetRaidTargetIconTexture(icon,index) end
    icon:SetShown(not not index)
end
local function battlePet(unit) return UnitIsWildBattlePet(unit) or UnitIsBattlePetCompanion(unit) end
function target:CheckBattlePet()
    local pet=battlePet(self.unit)
    if era then
        if pet then self.petBattleIcon:SetTexture("Interface\\TargetingFrame\\PetBadge-"..PET_TYPE_SUFFIX[UnitBattlePetType(self.unit)]) end
        self.petBattleIcon:SetShown(pet)
    else
        main(self).LevelBackgroundCircle:SetShown(not pet)
        main(self).LevelText:SetShown(not pet and not context(self).HighLevelTexture:IsShown())
        context(self).PetBattleIcon:Hide()
    end
end
function target:CheckLevel()
    local text=era and self.levelText or main(self).LevelText
    local skull=era and self.highLevelTexture or context(self).HighLevelTexture
    local u=self.unit
    local level=(era and UnitLevel or UnitEffectiveLevel)(u)
    local pet=battlePet(u)
    local show=not UnitIsCorpse(u) and (pet or level>0)
    text:SetShown(show)
    skull:SetShown(not show)
    if not show then return end
    text:SetText(pet and UnitBattlePetLevel(u) or level)
    local color=era and UNIT_LEVEL_NON_ATTACKABLE
    if not pet and UnitCanAttack("player",u) then
        if era then color=GetCreatureDifficultyColor(level)
        else color=GetDifficultyColor(C_PlayerInfo.GetContentDifficultyCreatureForPlayer(u)) end
    end
    if color then text:SetVertexColor(color.r,color.g,color.b) else text:SetVertexColor(1,.82,0) end
end
function target:CheckFaction()
    local u=self.unit
    local bg=era and self.nameBackground or main(self).ReputationColor
    local portrait=self.portrait
    if not era then portrait=self.TargetFrameContainer.Portrait end
    local denied=not UnitPlayerControlled(u) and UnitIsTapDenied(u)
    if denied then bg:SetVertexColor(.5,.5,.5) else bg:SetVertexColor(UnitSelectionColor(u)) end
    local v=denied and .5 or 1
    if portrait then portrait:SetVertexColor(v,v,v) end
    if not self.showPVP then return end
    if era then
        local group=UnitFactionGroup(u)
        if UnitIsPVPFreeForAll(u) then group="FFA"
        elseif not group or group=="Neutral" or not UnitIsPVP(u) then self.pvpIcon:Hide();return end
        self.pvpIcon:SetTexture("Interface\\TargetingFrame\\UI-PVP-"..group)
        self.pvpIcon:Show()
    elseif not C_GameRules.IsGameRuleActive(Enum.GameRule.UnitFramePvPContextualDisabled) then
        UnitFrameUtil.UpdateUnitPvPIndicator(self:GetPvPIndicatorElements(),u)
    end
end
function target:OnHide() PlaySound(SOUNDKIT.INTERFACE_SOUND_LOST_TARGET_UNIT) end
function target:OnHide_TargetFrame()
    if not IsTargetLoose() then PlaySound(SOUNDKIT.INTERFACE_SOUND_LOST_TARGET_UNIT,nil,true) end
end
function target:CheckDishonorableKill()
    if UnitIsCivilian("target") then TargetFrameNameBackground:SetVertexColor(1,1,1) end
end
function target:ResetUserPlacedPosition()
    self:ClearAllPoints()
    self:SetUserPlaced(false)
    self:SetClampedToScreen(false)
    self:SetLocked(true)
    UIParent_UpdateTopFramePositions()
end
function target:ShouldShowDebuffs(unit,caster,all,player)
    if GetCVarBool("noBuffDebuffFilterOnTarget") or all or
        (caster and (UnitIsUnit("player",caster) or UnitIsOwnerOrControllerOfUnit("player",caster))) then return true end
    return not (player and not UnitIsUnit("player",unit) and UnitCanAttack("player",unit)
        and not UnitIsPlayer(unit) and not UnitIsOtherPlayersPet(unit))
end
function tot:OnShow()
    local parent=self:GetParent()
    if era then parent:UpdateAuras() else parent:ConfigureAuraContainer() end
end
tot.OnHide=tot.OnShow
function tot:Update()
    local parent=self:GetParent()
    local enabled=self.showTargetOfTarget
    if era then enabled=CVarCallbackRegistry:GetCVarValueBool("showTargetOfTarget") end
    local show=enabled and UnitExists(parent.unit) and UnitExists(self.unit)
        and not UnitIsUnit(PlayerFrame.unit,parent.unit) and UnitHealth(parent.unit)>0
    if self:IsShown()~=(not not show) then
        self:SetShown(show)
        if parent.spellbar then
            parent.haveToT=show or nil
            parent.spellbar:AdjustPosition()
        end
    end
    if show then
        UnitFrame_Update(self)
        self:CheckDead()
        if era then TargetofTargetHealthCheck(self) else self:HealthCheck() end
        AuraUtil.RefreshAuras(self,self.unit,nil,nil,true,false)
    end
end
function cast:OnEvent(event,arg,...)
    if event=="VARIABLES_LOADED" or (event=="CVAR_UPDATE" and arg=="showTargetCastbar") then
        if era then self.showCastbar=GetCVar("showTargetCastbar")~="0"
        else self.showCastbar=GameRulesUtil.ShouldShowTargetCastBar() end
        if not self.showCastbar then self:Hide() elseif self.casting or self.channeling then self:Show() end
        return
    end
    if event==self.updateEvent then
        arg=self.unit
        if UnitChannelInfo(arg) then event="UNIT_SPELLCAST_CHANNEL_START"
        elseif UnitCastingInfo(arg) then event="UNIT_SPELLCAST_START"
        else
            self.casting,self.channeling=nil,nil
            self:SetMinMaxValues(0,0)
            self:SetValue(0)
            self:Hide()
            return
        end
        self:AdjustPosition()
    end
    CastingBarMixin.OnEvent(self,event,arg,...)
end
function cast:AdjustPosition()
    local p=self:GetParent()
    local anchor,x,y=p,43,5
    if era then
        if self.boss then y=6
        elseif not p.buffsOnTop and p.auraRows>((p.haveToT or p.haveElite) and 1 or 0) then
            anchor,x,y=p.spellbarAnchor,22,-15
        else y=p.haveToT and -25 or p.haveElite and -9 or 3 end
        x=x+(self.xOffset or 0)
    else
        if p:ShouldAnchorSpellBarToAuraContainer() then
            anchor,x,y=p:GetAuraContainer(),18,-10
            self:AddForbiddenAspects(anchor:GetInheritableForbiddenAspects(Enum.ScriptObjectPropagationPath.Layout))
        else
            if p.smallSize then x,y=38,3 end
            if p.haveToT then
                y=y-51
                if InputUtil.IsGamepadUIEnabled() then x=x+80 end
            end
        end
        self:ClearAllPoints()
    end
    self:SetPoint("TOPLEFT",anchor,"BOTTOMLEFT",x,y)
end
bind("TargetSpellBarMixin",cast)
-- TargetFrameMixin:CreateTargetofTarget keeps the frame it names <name>ToT. The census lists the key without that name.
for _,f in ipairs({TargetFrame,FocusFrame}) do f.totFrame=_G[f:GetName().."ToT"] end
if era then
    bind("TargetFrameMixin",target)
    bind("TargetOfTargetMixin",tot)
    return
end

function target:GetPortrait() return self.TargetFrameContainer.Portrait end
function target:GetPvPIndicatorElements() return {pvpIcon=context(self).PvpBackgroundIcon} end
function target:ArePvPElementsShown()
    for _,region in pairs(self:GetPvPIndicatorElements()) do if region:IsShown() then return true end end
    return false
end
function target:CheckPartyLeader()
    local c=context(self)
    local lead=UnitLeadsAnyGroup(self.unit)
    local restricted=lead and HasLFGRestrictions()
    c.LeaderIcon:SetShown(lead and not restricted)
    c.GuideIcon:SetShown(restricted)
end
function target:ShowPrestigeLevel(p,group,reward)
    p.PrestigePortrait:SetAtlas("honorsystem-portrait-"..group,false)
    p.PrestigeBadge:SetTexture(reward.badgeFileDataID)
    p.PrestigePortrait:Show()
    p.PrestigeBadge:Show()
    p.PvpIcon:Hide()
end
function target:HidePvPFrames(p)
    p.PrestigePortrait:Hide()
    p.PrestigeBadge:Hide()
    p.PvpIcon:Hide()
end
function target:ShowPvPIcon(p,group)
    p.PrestigePortrait:Hide()
    p.PrestigeBadge:Hide()
    if group=="Horde" or group=="Alliance" or group=="FFA" then
        p.PvpIcon:SetAtlas("UI-HUD-UnitFrame-Player-PVP-"..group.."Icon",true)
    end
    p.PvpIcon:Show()
end
function target:GetAuraContainer() return context(self).Auras end
function target:IsTargetOfTargetShown() return self.totFrame~=nil and self.totFrame:IsShown() end
function target:ShouldAnchorSpellBarToAuraContainer()
    return not self.buffsOnTop and self:GetAuraContainer():GetNumVisibleFlowLayoutLines()>(self.haveToT and 2 or 0)
end
function target:ConfigureAuraContainer()
    local a=self:GetAuraContainer()
    local unit=a:GetUnit()
    local buffs,debuffs=self.maxBuffs or 32,self.maxDebuffs or 16
    if buffs<=0 and debuffs<=0 then a:Hide();return end
    a:SetMaxBuffs(buffs)
    a:SetMaxDebuffs(debuffs)
    a:SetPlayerIsTarget(UnitIsUnit(PlayerFrame.unit,unit))
    a:SetTargetIsFriendly(UnitIsFriend("player",unit))
    a:SetFlowLayoutMirroredVertically(self.buffsOnTop==true)
    a:SetShowAuraCount(self.showAuraCount==true)
    local constrained=self:IsTargetOfTargetShown()
    a:SetFlowLayoutMaximumLineSize(122)
    a:SetConstrainedFlowLayoutLineSize(constrained and self.TOT_AURA_ROW_WIDTH or 122)
    a:SetNumConstrainedFlowLayoutLines(constrained and 2 or 0)
    a:Show()
end
function target:AnchorAuraContainer()
    local a=self:GetAuraContainer()
    a:ClearAllPoints()
    if a:IsFlowLayoutMirroredVertically() then
        local t=self.threatNumericIndicator
        a:SetPoint("BOTTOMLEFT",self.TargetFrameContainer.FrameTexture,"TOPLEFT",5,-6+(t:IsShown() and t:GetHeight() or 0))
    else
        a:SetPoint("TOPLEFT",self.TargetFrameContainer.FrameTexture,"BOTTOMLEFT",5,9)
    end
end
function target:AnchorSpellBarToAuraContainer()
    if self.spellbar then self.spellbar:AdjustPosition() end
end
function target:UpdateAuraContainerAnchors()
    self:AnchorAuraContainer()
    self:AnchorSpellBarToAuraContainer()
end
function target:UpdateAuras()
    self:ConfigureAuraContainer()
    self:GetAuraContainer():UpdateAllAuras()
end
bind("TargetFrameMixin",target)

function tot:OnTargetOfTargetCVarChanged()
    self.showTargetOfTarget=CVarCallbackRegistry:GetCVarValueBool("showTargetOfTarget")
    self:SetScript("OnUpdate",self.showTargetOfTarget and self.Update or nil)
    self:Update()
end
function tot:OnLoadBase()
    CVarCallbackRegistry:RegisterCallback("showTargetOfTarget",self.OnTargetOfTargetCVarChanged,self)
    self:OnTargetOfTargetCVarChanged()
end
function tot:HealthCheck()
    if not UnitIsPlayer(self.unit) then return end
    local _,max=self.HealthBar:GetMinMaxValues()
    self.unitHPPercent=self.HealthBar:GetValue()/max
    local p=self.Portrait
    if UnitIsDead(self.unit) then p:SetVertexColor(.35,.35,.35,1)
    elseif UnitIsGhost(self.unit) then p:SetVertexColor(.2,.2,.75,1)
    elseif self.unitHPPercent>0 and self.unitHPPercent<=.2 then p:SetVertexColor(1,0,0)
    else p:SetVertexColor(1,1,1,1) end
end
bind("TargetOfTargetMixin",tot)
bind("FocusFrameMixin",{
    IsLocked=function() return FOCUS_FRAME_LOCKED end,
    SetLock=function(_,locked) FOCUS_FRAME_LOCKED=locked end,
})
local health={}
function health:OnLoad()
    self:InitializeTextStatusBar()
    self.textLockable,self.lockColor,self.cvar,self.cvarLabel,self.zeroText=1,true,"statusText","STATUS_TEXT_TARGET",""
end
bind("TargetFrameStatusBarMixin",health)
function health:OnValueChanged(value)
    UnitFrameHealthBar_OnValueChanged(self,value)
    TargetHealthCheck(self)
end
function health:OnSizeChanged() UnitFrameHealPredictionBars_UpdateSize(self:GetParent()) end
bind("TargetFrameHealthBarMixin",health)

local boss,container={},{}
function boss:OnShow() BossTargetFrameContainer:UpdateSize() end
boss.BossTarget_OnHide=boss.OnShow
function boss:ShouldShow() return BossTargetFrameContainer.isInEditMode or ShouldShowTargetFrame(self) end
function boss:UpdateShownState()
    self:SetShown(self:ShouldShow())
    self.spellbar:SetShown(BossTargetFrameContainer.isInEditMode or self.spellbar.casting)
end
function boss:SetCastBarPosition(side)
    if self.castBarOnSide==side then return end
    self.castBarOnSide,self.spellbar.castBarOnSide=side,side
    self.spellbar:AdjustPosition()
end
bind("BossTargetFrameMixin",boss)
local bossCast={OnEvent=cast.OnEvent}
function bossCast:AdjustPosition()
    self:ClearAllPoints()
    local p=self:GetParent()
    if self.castBarOnSide then self:SetPoint("TOPRIGHT",p,"TOPLEFT",45,p.powerBarAlt:IsShown() and -57 or -34)
    else self:SetPoint("TOPRIGHT",p,"BOTTOMRIGHT",-100,17) end
end
bind("BossSpellBarMixin",bossCast)
function container:OnLoad()
    EditModeSystemMixin.OnSystemLoad(self)
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
end
function container:OnEvent() self:UpdateShownState() end
function container:OnShow()
    LayoutMixin.OnShow(self)
    ManagedFrameMixin.OnShow(self)
end
function container:UpdateSize()
    local last
    local small,side=self.smallSize,self.castBarOnSide
    for _,b in ipairs(self.BossTargetFrames) do
        b.rightPadding=small and 30 or 15
        b.leftPadding=small and (side and 80 or 15) or (side and 105 or 20)
        b.bottomPadding=small and (side and -20 or 0) or (side and -50 or -20)
        if b:IsShown() then last=b end
    end
    if last then last.bottomPadding=side and (small and -15 or -20) or 10 end
    self:Layout()
    ManageFramePositions()
end
function container:SetSmallSize(small)
    if self.smallSize==small then return end
    self.smallSize=small
    for _,b in ipairs(self.BossTargetFrames) do b:SetScale(small and .75 or 1) end
    self:UpdateSize()
end
function container:SetCastBarPosition(side)
    if self.castBarOnSide==side then return end
    self.castBarOnSide=side
    for _,b in ipairs(self.BossTargetFrames) do b:SetCastBarPosition(side) end
    self:UpdateSize()
end
bind("BossTargetFrameContainerMixin",container)
