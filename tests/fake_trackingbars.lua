-- Blizzard_ActionBar and Blizzard_StatusTrackingBar
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_trackingbars.lua"
            installed[#installed+1]=path
        end
    end
end

local xp,pet,rep={},{},{}
local atlas="UI-HUD-ExperienceBar-"
local function textures(row,fill,flare,level,defer)
    row.StatusBar:SetBarTexture(atlas.."Fill-"..fill,defer)
    row.StatusBar:SetAnimationTextures(atlas.."Flare-"..flare.."-2x-Flipbook",atlas.."Fill-"..level.."-2x-Flipbook",defer)
end
function xp:GetMaxLevel() return GameRulesUtil.GetEffectiveMaxLevelForPlayer() end
function xp:IsCapped()
    return GameLimitedMode_IsBankedXPActive() and UnitLevel("player")>=GameLimitedMode_GetLevelLimit() or false
end
function xp:GetLevelData()
    local value=self:IsCapped() and UnitTrialXP("player") or UnitXP("player")
    local banked=UnitTrialBankedLevels("player")
    return value,UnitXPMax("player"),UnitLevel("player"),banked
end
function xp:Update()
    local level
    self.currXP,self.maxBar,level=self:GetLevelData()
    if self:IsCapped() then
        self:UpdateStatusBarTextures(false)
        self:SetBarValues(1,0,1,level,self:GetMaxLevel())
    else
        self:SetBarValues(self.currXP,0,self.maxBar,level,self:GetMaxLevel())
    end
    self:UpdateCurrentText()
end
function xp:UpdateCurrentText()
    if not era then self:SetBarText(XP_STATUS_BAR_TEXT:format(self.currXP,self.maxBar))
    elseif self.maxBar>0 then
        self:SetBarText("("..math.ceil(self.currXP/self.maxBar*100).."%) "..self.currXP.." / "..self.maxBar)
    end
end
function xp:UpdateStatusBarTextures(rested)
    if not era then
        textures(self,rested and "Rested" or "Experience",rested and "Rested" or "XP",rested and "Rested" or "Experience")
        return
    end
    local r,g,b=0.58,0,0.55
    if rested then r,g,b=0,0.39,0.88 end
    self.StatusBar:SetStatusBarColor(r,g,b,1)
    self.ExhaustionLevelFillBar:SetVertexColor(r,g,b,0.15)
    self.ExhaustionTick.Highlight:SetVertexColor(r,g,b)
end
function xp:UpdateTick()
    self.ExhaustionTick:UpdateTickPosition()
    self.ExhaustionTick:UpdateExhaustionColor()
end
function pet:GetLevelData()
    local value,limit=GetPetExperience()
    return value,limit,UnitLevel("pet")
end
function pet:Update()
    local level
    self.currXP,self.maxBar,level=self:GetLevelData()
    self:SetBarValues(self.currXP,0,self.maxBar,level)
    self:UpdateCurrentText()
end
pet.UpdateCurrentText=xp.UpdateCurrentText
function rep:OnLoad() self:RegisterEvent("CVAR_UPDATE") end
function rep:OnEvent(event,cvar)
    if event=="CVAR_UPDATE" and cvar=="xpBarText" then self:UpdateTextVisibility() end
end
function rep:OnShow() self:UpdateTextVisibility() end
for row,event in pairs({[xp]="PLAYER_XP_UPDATE",[pet]="UNIT_PET_EXPERIENCE"}) do
    function row:OnLoad()
        if row==pet then textures(self,"Experience","XP","Experience") end
        self.StatusBar:InitializeTextStatusBar()
        if row==pet then
            self.StatusBar:SetFrameStrata("HIGH")
            self.OverlayFrame:SetFrameStrata("DIALOG")
            self.StatusBar:SetWidth(self:GetWidth())
        end
        self:Update()
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent(event)
        self:RegisterEvent("CVAR_UPDATE")
    end
    function row:OnEvent(key,cvar)
        if key==event or key=="PLAYER_ENTERING_WORLD" then self:Update()
        else rep.OnEvent(self,key,cvar) end
    end
    function row:OnShow()
        self:UpdateTextVisibility()
        if row==pet then self:Update() end
    end
    function row:OnValueChanged() if self:IsShown() then self:Update() end end
    function row:OnEnter()
        self.StatusBar:UpdateTextString()
        self:ShowText()
        self:UpdateCurrentText()
        if row==pet then return end
        if GameLimitedMode_IsBankedXPActive() and UnitLevel("player")>=GetRestrictedAccountData()
            and UnitTrialXP("player")>0 and IsTrialAccount() then MicroButtonPulse(StoreMicroButton) end
        self.ExhaustionTick:ExhaustionToolTipText()
    end
    function row:OnLeave() self:HideText(); GameTooltip:Hide() end
end
bind("ExpBarMixin",xp)
bind("PetExpBarMixin",pet)

function rep:GetMaxLevel()
    local data=C_Reputation.GetWatchedFactionData()
    if not data or data.factionID==0 then return nil end
    local id=data.factionID
    if C_Reputation.IsFactionParagonForCurrentPlayer(id) then return nil end
    if C_Reputation.IsMajorFaction(id) then
        local levels=C_MajorFactions.GetRenownLevels(id)
        return levels[#levels].level
    end
    if C_GossipInfo.GetFriendshipReputation(id).friendshipFactionID>0 then
        return C_GossipInfo.GetFriendshipReputationRanks(id).maxLevel
    end
    return MAX_REPUTATION_REACTION
end
function rep:UpdateBarTextures(reaction,blue)
    if era then
        local color=FACTION_BAR_COLORS[reaction]
        self.StatusBar:SetStatusBarColor(color.r,color.g,color.b)
        return
    end
    local color=blue and "Blue" or reaction<=2 and "Red" or reaction==3 and "Orange" or reaction==4 and "Yellow" or "Green"
    local effect=blue and "Rested" or reaction==4 and "ArtifactPower" or "Reputation"
    local hostile=not blue and reaction<4
    textures(self,"Reputation-Faction-"..color,hostile and "Faction-Orange" or effect,hostile and "Honor" or effect,true)
end
function rep:Update()
    local d=C_Reputation.GetWatchedFactionData()
    if not d or d.factionID==0 then return end
    local id,reaction=d.factionID,d.reaction
    local changed=self.factionID~=id
    if changed then
        self.factionID=id
        self.friendshipID=C_GossipInfo.GetFriendshipReputation(id).friendshipFactionID
    end
    local level,cap=reaction,self:GetMaxLevel()
    local low,high,value=d.currentReactionThreshold,d.nextReactionThreshold,d.currentStanding
    local major=C_Reputation.IsMajorFaction(id)
    if C_Reputation.IsFactionParagonForCurrentPlayer(id) then
        local current,threshold,_,pending=C_Reputation.GetFactionParagonInfo(id)
        low,high,level=0,threshold,cap
        if current and threshold then value=current%threshold end
        if pending then value=value+threshold end
    elseif major then
        local data=C_MajorFactions.GetMajorFactionData(id)
        low,high,level=0,data.renownLevelThreshold,data.renownLevel
    elseif self.friendshipID>0 then
        local info=C_GossipInfo.GetFriendshipReputation(id)
        level=C_GossipInfo.GetFriendshipReputationRanks(id).currentLevel
        reaction=5
        if info.nextThreshold then low,high,value=info.reactionThreshold,info.nextThreshold,info.standing
        else low,high,value=0,1,1 end
    end
    local capped=level and cap and level>=cap
    high,value=high-low,value-low
    if capped and high==0 then value,high=1,1 end
    self:SetBarValues(value,0,high,level,cap)
    local name=d.name
    if C_Reputation.IsAccountWideReputation(id) then name=name.." "..REPUTATION_STATUS_BAR_LABEL_ACCOUNT_WIDE end
    if not capped then name=name.." %d / %d" end
    self:SetBarText(capped and name or name:format(value,high))
    self:UpdateBarTextures(reaction,major or false)
    self.name,self.value,self.max=name,value,high
    if changed then self.StatusBar:ProcessChangesInstantly() end
end
function rep:UpdateCurrentText()
    local cap,level=self:GetMaxLevel(),self.StatusBar.level
    self:SetBarText(cap and level and level>=cap and self.name or self.name:format(self.value,self.max))
end
function rep:OnEnter()
    self:ShowText()
    self:UpdateCurrentText()
    ReputationParagonWatchBar_OnEnter(self)
end
function rep:OnLeave()
    self:HideText()
    ReputationParagonWatchBar_OnLeave(self)
end
bind("ReputationStatusBarMixin",rep)

local tick={}
function tick:OnLoad()
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_XP_UPDATE","UPDATE_EXHAUSTION","PLAYER_LEVEL_UP","PLAYER_UPDATE_RESTING"}) do
        self:RegisterEvent(event)
    end
end
function tick:UpdateTickPosition()
    local bar=self:GetParent()
    local fill=bar.ExhaustionLevelFillBar
    local current,limit,rested,state=UnitXP("player"),UnitXPMax("player"),GetXPExhaustion(),GetRestState()
    if state and state>=3 then self:SetPoint("CENTER",bar,"RIGHT",0,0) end
    local atMax=era and IsPlayerAtEffectiveMaxLevel or GameRulesUtil.IsPlayerAtEffectiveMaxLevel
    if not rested or rested<=0 or atMax() or IsXPUserDisabled() then
        self:Hide()
        fill:Hide()
        return
    end
    local ratio=math.max((current+rested)/limit,0)
    self:SetShown(not self.hideAtBarEdge or ratio>=0.01 and ratio<=0.99)
    local width=bar:GetWidth()
    local x=math.max(ratio*width,0)
    self:ClearAllPoints()
    if x>width and (era or not ShouldRestedXpBarDisplayWhenOverflowing()) then fill:Hide(); return end
    x=math.min(width,x)
    self:SetPoint("CENTER",bar,"LEFT",x,era and (self.yOffset or 0) or EXHAUSTION_TICK_OFFSET_Y or 0)
    fill:Show()
    fill:SetWidth(x)
    fill:SetTexCoord(0,math.min(ratio,1),0,1)
end
function tick:UpdateExhaustionColor()
    local state=GetRestState()
    if state==1 or state==2 then self:GetParent():UpdateStatusBarTextures(state==1) end
end
function tick:OnEvent(event)
    if IsRestrictedAccount() and UnitLevel("player")>=GetRestrictedAccountData() then
        self:GetParent():UpdateStatusBarTextures(true)
        self:Hide()
        self:GetParent().ExhaustionLevelFillBar:Hide()
        self:UnregisterAllEvents()
        return
    end
    local refresh=event=="PLAYER_ENTERING_WORLD" or event=="UPDATE_EXHAUSTION"
    if refresh or event=="PLAYER_XP_UPDATE" or event=="PLAYER_LEVEL_UP" then self:UpdateTickPosition() end
    if refresh then self:UpdateExhaustionColor() end
    if not self:IsShown() then self:Hide() end
end
function tick:ExhaustionToolTipText()
    local state,name,multiplier=GetRestState()
    if not era and not state then return end
    local text=EXHAUST_TOOLTIP1:format(name,multiplier*100)
    if era then
        if GetCVar("showNewbieTips")=="1" then
            GameTooltip_AddNewbieTip(self,XPBAR_LABEL,1,1,1,NEWBIE_TOOLTIP_XPBAR.."\n\n"..text,1)
            return
        end
        local x=self:GetCenter()
        if x and self:IsVisible() then GameTooltip:SetOwner(self,x>=GetScreenWidth()/2 and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
        else GameTooltip_SetDefaultAnchor(GameTooltip,UIParent) end
        GameTooltip:SetText(text)
        return
    end
    local current,limit=self:GetParent():GetLevelData()
    local tip=GetAppropriateTooltip()
    GameTooltip_SetDefaultAnchor(tip,UIParent)
    GameTooltip_SetTitle(tip,XP_TEXT:format(BreakUpLargeNumbers(current),BreakUpLargeNumbers(limit),math.ceil(current/limit*100)))
    GameTooltip_AddHighlightLine(tip,text)
    if not IsResting() and (state==4 or state==5) then GameTooltip_AddHighlightLine(tip,EXHAUST_TOOLTIP2) end
    if GameLimitedMode_IsBankedXPActive() then
        local levels,value=UnitTrialBankedLevels("player"),UnitTrialXP("player")
        if levels>0 or value>0 then
            GameTooltip_AddBlankLineToTooltip(tip)
            GameTooltip_AddNormalLine(tip,XP_TEXT_BANKED_XP_HEADER)
        end
        if levels>0 then GameTooltip_AddHighlightLine(tip,TRIAL_CAP_BANKED_LEVELS_TOOLTIP:format(levels))
        elseif value>0 then GameTooltip_AddHighlightLine(tip,TRIAL_CAP_BANKED_XP_TOOLTIP) end
    end
    GameTooltip:Show()
end
bind("ExhaustionTickMixin",tick)

local container={}
local none=-1 -- StatusTrackingBarInfo.BarsEnum.None on both tracks
function container:SetShownBar(index)
    if index==self.shownBarIndex then self.pendingBarToShowIndex=nil; return end
    self.pendingBarToShowIndex=index
    if self:IsVisible() and self:GetAlpha()>0 then self:FadeOut()
    elseif index==none then self:ApplyPendingBarToShow()
    else self:FadeIn() end
end
function container:ApplyPendingBarToShow()
    local index=self.pendingBarToShowIndex
    if not index then return end
    if index~=self.shownBarIndex then
        local old,new=self:GetShownBar(),self.bars[index]
        if old then old:Hide() end
        if new then new:UpdateAll(); new:Show() end
        self.shownBarIndex=index
    end
    self.pendingBarToShowIndex=nil
end
function container:GetStatusTrackingManager() return self:GetParent() end
function container:UpdateShownState()
    self:SetShown(self.shownBarIndex~=none or self.isInEditMode)
    if era then UIParent_ManageFramePositions(); return end
    self:GetStatusTrackingManager():CheckForLayoutChange()
    ManageFramePositions()
    EventRegistry:TriggerEvent("EditModeManager.UpdateBottomActionBarPositions")
end
function container:FadeIn()
    self:ApplyPendingBarToShow()
    self:UpdateShownState()
    if self.shownBarIndex==none then self:CheckIfStillAnimating(); return end
    if self.FadeInAnimation:IsPlaying() or self:GetAlpha()>=1 then return end
    if self.FadeOutAnimation:IsPlaying() or self.MaxLevelFadeOutAnimation:IsPlaying() then
        self.FadeOutAnimation:Stop()
        self.MaxLevelFadeOutAnimation:Stop()
    end
    self.FadeInAnimation:Restart()
end
function container:FadeOut()
    if self.FadeOutAnimation:IsPlaying() or self.MaxLevelFadeOutAnimation:IsPlaying() or self:GetAlpha()<=0 then return end
    if self.FadeInAnimation:IsPlaying() then self.FadeInAnimation:Stop() end
    self.FadeOutAnimation:Restart()
end
bind("StatusTrackingBarContainerFadeOutAnimationMixin",{OnFinished=function(self)
    local parent=self:GetParent()
    if parent.pendingBarToShowIndex then parent:FadeIn(); return end
    parent:UpdateShownState()
    StatusTrackingBarContainerAnimationMixin.OnFinished(self)
end})

-- Camelot/StatusTrackingBarConstants.lua halves width and segments for gamepads.
function container:GetExpectedWidth() return InputUtil.IsGamepadUIEnabled() and 596 or 1192 end
function container:GetExpectedSegments() return InputUtil.IsGamepadUIEnabled() and 10 or 20 end
function container:UpdateDividers(count)
    if not self.HorizontalDividersPool then
        self.HorizontalDividersPool=CreateFramePool("FRAME",self,"StatusBarDividerTemplate")
    end
    local pool=self.HorizontalDividersPool
    pool:ReleaseAll()
    if count<=1 then return end
    local width=self:GetWidth()/count
    for i=1,count-1 do
        local divider=pool:Acquire()
        PixelUtil.SetPoint(divider,"LEFT",self,"LEFT",width*i,0)
        divider:Show()
    end
end
local function sizeBar(row,width,height)
    row:SetSize(width,height)
    row.StatusBar:SetSize(width,height)
end
function container:ResizeContainerBars()
    local width,height=self:GetWidth()-3,self:GetHeight()-3
    for _,row in ipairs(self.bars) do sizeBar(row,width,height) end
end
local templates={"Reputation","Honor","Artifact","Exp","Azerite","HouseFavor"}
function container:InitializeBars()
    if not era then
        self:SetSize(self:GetExpectedWidth(),17)
        self:UpdateDividers(self:GetExpectedSegments())
    end
    local inset=era and 0 or 3
    local width,height=self:GetWidth()-inset,self:GetHeight()-inset
    for index,name in ipairs(templates) do
        if not era or index==1 or index==4 then
            local row=CreateFrame("FRAME",nil,self,name.."StatusBarTemplate")
            row.barIndex=index
            row:ClearAllPoints()
            if era then row:SetAllPoints(self)
            else row:SetPoint("BOTTOMLEFT",self,"BOTTOMLEFT",1,2) end
            if not row.StatusBar then row.StatusBar=CreateFrame("StatusBar",nil,row) end
            sizeBar(row,width,height)
            if not era and row.fadeOutEntireBarAtMaxLevel then
                row.StatusBar:SetLevelUpMaxAlphaAnimation(self.MaxLevelFadeOutAnimation)
            end
            self.bars[index]=row
        end
    end
end
function container:StatusTrackingBarContainer_OnLoad()
    self.bars={}
    self:InitializeBars()
    for _,row in pairs(self.bars) do row:Hide() end
    self.shownBarIndex=none
end
function container:UseMainMenuBarArt(use)
    for _,texture in ipairs(self.MainMenuBarTextures) do texture:SetShown(use) end
    for _,texture in ipairs(self.StandaloneTextures) do texture:SetShown(not use) end
end
bind("StatusTrackingBarContainerMixin",container)
