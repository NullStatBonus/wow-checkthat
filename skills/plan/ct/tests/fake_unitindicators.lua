-- Shared/LowHealthFrame.lua and Shared/StanceBar.lua with Classic art overrides.
local st,installed,era=...
local function bind(name,methods)
    local t=name and rawget(_G,name) or (not name and _G)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_unitindicators.lua"
            installed[#installed+1]=path
        end
    end
end
local warning="doNotFlashLowHealthWarning"
bind(nil,{LowHealth_OnUpdate=function(f)
    if f:DetermineFlashState()==0 then
        f.pulseAnim:Stop()
        f:Hide()
        f:SetScript("OnUpdate",nil)
        return
    end
    local now=GetTime()
    if now>f.fadeEnd then f:SetScript("OnUpdate",nil)
    elseif now>f.fadeStart then
        local amount=(now-f.fadeStart)/(f.fadeEnd-f.fadeStart)
        local a=f.pulseAnim.AlphaAnim
        a:SetFromAlpha(f.lowHealthMinAlpha+(f.lowHealthReducedMinAlpha-f.lowHealthMinAlpha)*amount)
        a:SetToAlpha(f.lowHealthMaxAlpha+(f.lowHealthReducedMaxAlpha-f.lowHealthMaxAlpha)*amount)
    end
end})
local health={}
function health:OnLoad()
    self.inCombat,self.lowHealthPercentStart=false,.35
    self.fullscreenMinAlpha,self.fullscreenMaxAlpha=.2,.75
    self.lowHealthMinAlpha,self.lowHealthMaxAlpha=.15,1
    self.lowHealthReducedMinAlpha,self.lowHealthReducedMaxAlpha=.15,.5
    self:EvaluateVisibleState()
    for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD","VARIABLES_LOADED","CVAR_UPDATE"}) do
        self:RegisterEvent(event)
    end
    if not era then
        EventRegistry:RegisterCallback("UI.TopLevelParentShown",self.EvaluateVisibleState,self)
        EventRegistry:RegisterCallback("UI.TopLevelParentHidden",self.EvaluateVisibleState,self)
    end
end
function health:OnEvent(event,key)
    if event=="PLAYER_REGEN_DISABLED" then self:SetInCombat(true)
    elseif event=="PLAYER_REGEN_ENABLED" then self:SetInCombat(false)
    elseif event=="UNIT_MAXHEALTH" or event=="UNIT_HEALTH" then self:EvaluateVisibleState()
    elseif event=="CVAR_UPDATE" and key==warning then
        if GetCVarBool(warning) then self:StopListeningForHealthEvents() else self:ListenForHealthEvents() end
        self:EvaluateVisibleState()
    elseif event=="VARIABLES_LOADED" or event=="PLAYER_ENTERING_WORLD" then
        if event=="VARIABLES_LOADED" then
            self:UnregisterEvent(event)
            self.varsLoaded=true
            if not GetCVarBool(warning) then self:ListenForHealthEvents() end
        else self.playerEntered=true end
        if self.varsLoaded and self.playerEntered then self:EvaluateVisibleState() end
    end
end
function health:ListenForHealthEvents()
    self:RegisterUnitEvent("UNIT_MAXHEALTH","player")
    self:RegisterUnitEvent("UNIT_HEALTH","player")
end
function health:StopListeningForHealthEvents()
    self:UnregisterEvent("UNIT_MAXHEALTH")
    self:UnregisterEvent("UNIT_HEALTH")
end
function health:GetHealthPercent()
    local max=UnitHealthMax("player")
    return max<=0 and 1 or UnitHealth("player")/max
end
function health:IsAtLowHealth() return self:GetHealthPercent()<=self.lowHealthPercentStart end
function health:DetermineFlashState()
    if UnitIsGhost("player") or UnitIsDead("player") or (CinematicFrame and CinematicFrame:IsShown())
        or (MovieFrame and MovieFrame:IsShown()) then return 0 end
    if self.inCombat and GetCVarBool("screenEdgeFlash") and GetUIPanel("fullscreen") then return 1 end
    if self:IsAtLowHealth() and not GetCVarBool(warning) and not GetUIPanel("fullscreen") then return 2 end
    return 0
end
function health:EvaluateVisibleState()
    local state,pulse=self:DetermineFlashState(),self.pulseAnim
    if state==0 then pulse:Stop() self:Hide() return end
    if state~=1 and state~=2 then error("Unknown Low Health Frame State") end
    if not self:IsShown() then
        pulse.AlphaAnim:SetFromAlpha(state==2 and self.lowHealthMinAlpha or self.fullscreenMinAlpha)
        pulse.AlphaAnim:SetToAlpha(state==2 and self.lowHealthMaxAlpha or self.fullscreenMaxAlpha)
    end
    if not pulse:IsPlaying() then
        self:Show()
        pulse:Play()
        self.fadeStart,self.fadeEnd=GetTime()+2,GetTime()+3
        self:SetScript("OnUpdate",LowHealth_OnUpdate)
    end
end
function health:SetInCombat(value)
    if self.inCombat==value then return end
    self.inCombat=value
    if value then FlashClientIcon() end
    self:EvaluateVisibleState()
end
bind("LowHealthFrameMixin",health)

local stance={}
function stance:OnLoad()
    self:RegisterEvent("UPDATE_SHAPESHIFT_COOLDOWN")
    self:SetShowGrid(true,ACTION_BUTTON_SHOW_GRID_REASON_CVAR)
    self.numForms=0
end
function stance:OnEvent(event) if event=="UPDATE_SHAPESHIFT_COOLDOWN" then self:UpdateState() end end
function stance:OnShow() self:Update() end
function stance:ShouldShow()
    return self.numForms>0 and not C_ActionBar.IsPossessBarVisible()
        and ActionBarController_GetCurrentActionBarState()~=LE_ACTIONBAR_STATE_OVERRIDE
        and (era or InputUtil.IsMKBUIEnabled())
end
function stance:Update()
    self.numForms=GetNumShapeshiftForms()
    if self.editModeForceShow and self.numForms==0 then self.numForms=10 end
    self.numButtonsShowable=self.numForms or self.numButtons
    if self.numForms>0 then self:UpdateBackgroundArt() self:UpdateState() end
    if not ActionBarBusy() then self:SetShown(self:ShouldShow()) end
end
function stance:UpdateState()
    local n=GetNumShapeshiftForms()
    for i,b in pairs(self.actionButtons) do
        if i<=n then
            local texture,active,castable,id=GetShapeshiftFormInfo(i)
            b.spellID=id
            b.icon:SetTexture(texture)
            if texture then b.cooldown:Show() else b.cooldown:Hide() end
            local start,duration,enable=GetShapeshiftFormCooldown(i)
            CooldownFrame_Set(b.cooldown,start,duration,enable)
            if active then self.lastSelected=b:GetID() end
            b:SetChecked(not not active)
            local c=castable and 1 or .4
            b.icon:SetVertexColor(c,c,c)
        end
    end
    self:UpdateShownButtons()
    self:UpdateGridLayout()
end
function stance:Select(id)
    self.lastSelected=id
    CastShapeshiftForm(id)
end
function stance:ShouldShowBackgroundArt()
    if not era then return false end
    local setting=Enum.EditModeActionBarSetting
    return MainMenuBar:IsShown() and self:IsInDefaultPosition() and self:IsSystemSettingDefault(setting.Orientation)
        and self:IsSystemSettingDefault(setting.NumRows) and self:IsSystemSettingDefault(setting.IconSize)
        and self:IsSystemSettingDefault(setting.IconPadding)
end
if era then
    function stance:SetBackgroundArtShown(shown)
        self.BackgroundArtLeft:SetShown(shown)
        self.BackgroundArtMiddle:SetShown(shown and self.numForms>=3)
        self.BackgroundArtRight:SetShown(shown)
    end
    function stance:UpdateBackgroundArt()
        self:SetBackgroundArtShown(self:ShouldShowBackgroundArt())
        local n,l,m,r=self.numForms,self.BackgroundArtLeft,self.BackgroundArtMiddle,self.BackgroundArtRight
        if n==1 or n==2 then
            m:ClearAllPoints()
            r:SetPoint("LEFT",l,n==1 and "LEFT" or "RIGHT",n==1 and 12 or 1,0)
        else
            m:SetPoint("LEFT",l,"RIGHT",0,0)
            m:SetWidth(37*(n-2))
            m:SetTexCoord(0,n-2,0,1)
            r:SetPoint("LEFT",m,"RIGHT",0,0)
        end
    end
end
bind("StanceBarMixin",stance)
bind("StanceButtonMixin",{
    HasAction=function(b) return GetShapeshiftFormInfo(b.index) end,
    GetActionButtonInfo=function(b)
        local texture,active,castable,id=GetShapeshiftFormInfo(b.index)
        return {texture=texture,isActive=active,isCastable=castable,id=id}
    end,
})

-- Classic and Mainline PetFrame.lua. Camelot inherits the Mainline event path.
local pet={}
local tint=era and 1 or 0
function pet:UpdateShownState()
    self:SetShown(self.isInEditMode or (UnitIsVisible(self.unit) and PetUsesPetFrame() and not PlayerFrame.vehicleHidesPet))
end
function pet:UpdateAuras(info) self:UpdateMemberAuras(info) end
function pet:OnEvent(event,...)
    UnitFrame_OnEvent(self,event,...)
    local unit,a,b,c,d=...
    if event=="UNIT_PET" or event=="UNIT_EXITED_VEHICLE" or event=="PET_UI_UPDATE" then
        local target="pet"
        if not era and UnitInVehicle("player") then
            if not UnitHasVehiclePlayerFrameUI("player") then return end
            target="player"
        end
        UnitFrame_SetUnit(self,target,PetFrameHealthBar,PetFrameManaBar)
        if era then self:Update(self) else self:Update() end
    elseif event=="UNIT_COMBAT" and unit==self.unit then CombatFeedback_OnCombatEvent(self,a,b,c,d)
    elseif event=="UNIT_AURA" and unit==self.unit then self:UpdateAuras(a)
    elseif event=="PET_ATTACK_START" then
        PetAttackModeTexture:SetVertexColor(1,tint,tint,1)
        PetAttackModeTexture:Show()
    elseif event=="PET_ATTACK_STOP" then PetAttackModeTexture:Hide()
    elseif era and event=="UNIT_HAPPINESS" then self:SetHappiness()
    elseif era and event=="UNIT_MAXPOWER" then self:Update(self) end
end
function pet:OnUpdate(elapsed)
    if PetAttackModeTexture:IsShown() then
        local n=self.attackModeCounter+elapsed
        if n>.5 then self.attackModeSign=-self.attackModeSign end
        self.attackModeCounter=n%.5
        local delta=self.attackModeCounter*400
        PetAttackModeTexture:SetVertexColor(1,tint,tint,(self.attackModeSign==1 and 55+delta or 255-delta)/255)
    end
    CombatFeedback_OnUpdate(self,elapsed)
end
function pet:OnEnter()
    UnitFrame_OnEnter(self)
    PartyMemberBuffTooltip:SetPoint("TOPLEFT",self,"TOPLEFT",60,-35)
    PartyMemberBuffTooltip:UpdateTooltip(self)
end
function pet:OnLeave()
    UnitFrame_OnLeave(self)
    PartyMemberBuffTooltip:Hide()
end
bind("PetFrameMixin",pet)
