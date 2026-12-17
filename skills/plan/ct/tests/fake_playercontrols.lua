-- Level 9. Blizzard_UnitFrame/PlayerFrame, Classic and Mainline with Camelot overrides.
local st,installed,era=...
local function bind(key,fn)
    local path="PlayerFrame_"..key
    if st.generated[path] and _G[path]==st.generated[path] then
        _G[path]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_playercontrols.lua"
        installed[#installed+1]=path
    end
end
local function context() return PlayerFrame_GetPlayerFrameContentContextual() end
bind("AttachCastBar",function()
    local pet,bar=PetCastingBarFrame,PlayerCastingBarFrame
    pet:SetLook("UNITFRAME")
    pet:SetWidth(150)
    pet:SetHeight(10)
    bar.ignoreFramePositionManager=true
    local bottom=era and UIParentBottomManagedFrameContainer or GetBottomManagedFrameContainer()
    bottom:RemoveManagedFrame(bar)
    bar.attachedToPlayerFrame=true
    bar:SetLook("UNITFRAME")
    bar:SetFixedFrameStrata(false)
    bar:SetParent(PlayerFrame)
    PlayerFrame_AdjustAttachments()
end)
bind("DetachCastBar",function()
    local pet,bar=PetCastingBarFrame,PlayerCastingBarFrame
    pet:SetLook("CLASSIC")
    pet:SetWidth(195)
    pet:SetHeight(13)
    bar.ignoreFramePositionManager=nil
    bar.attachedToPlayerFrame=false
    bar:SetLook("CLASSIC")
    bar:SetFrameStrata("HIGH")
    bar:SetFixedFrameStrata(true)
end)
bind("OnReceiveDrag",function() if CursorHasItem() then AutoEquipCursorItem() end end)
bind("UpdateVoiceStatus",function() PlayerSpeakerFrame:Hide() end)
bind("UpdateReadyCheck",function()
    local frame=era and PlayerFrameReadyCheck or context().ReadyCheck
    local status=GetReadyCheckStatus("player")
    if not status then frame:Hide()
    elseif status=="ready" or status=="notready" then ReadyCheck_Confirm(frame,status=="ready" and 1 or 0)
    else ReadyCheck_Start(frame) end
end)
bind("UpdateGroupIndicator",function()
    local frame=era and PlayerFrameGroupIndicator or context().GroupIndicator
    frame:Hide()
    if not IsInRaid() then return end
    for i=1,math.min(MAX_RAID_MEMBERS,GetNumGroupMembers()) do
        local name,_,group=GetRaidRosterInfo(i)
        if name==UnitName("player") then
            PlayerFrameGroupIndicatorText:SetText(GROUP.." "..group)
            frame:SetWidth(PlayerFrameGroupIndicatorText:GetWidth()+40)
            frame:Show()
            if not era then break end
        end
    end
end)
bind("UpdatePartyLeader",function()
    local leader=UnitIsGroupLeader("player")
    if era then
        PlayerLeaderIcon:SetShown(leader)
        local _,master=C_PartyInfo.GetLootMethod()
        PlayerMasterIcon:SetShown(master==0 and IsInGroup())
    else
        local c=context()
        c.LeaderIcon:SetShown(leader and not HasLFGRestrictions())
        c.GuideIcon:SetShown(leader and HasLFGRestrictions())
    end
end)
bind("UpdatePlaytime",function()
    local frame=era and PlayerPlayTime or context().PlayerPlayTime
    local tired=PartialPlayTime()
    if not tired and not NoPlayTime() then frame:Hide() return end
    local suffix=tired and "Tired" or "Unhealthy"
    if era then PlayerPlayTimeIcon:SetTexture([[Interface\CharacterFrame\UI-Player-PlayTime]]..suffix)
    else frame.PlayTimeIcon:SetAtlas("UI-HUD-UnitFrame-Player-PlayTime"..suffix,TextureKitConstants.UseAtlasSize) end
    frame.tooltip=string.format(tired and PLAYTIME_TIRED or PLAYTIME_UNHEALTHY,REQUIRED_REST_HOURS-math.floor(GetBillingTimeRested()/60))
    frame:Show()
end)
bind("Update",function()
    if not UnitExists("player") then return end
    if era then
        local color=UNIT_LEVEL_NON_ATTACKABLE
        PlayerLevelText:SetVertexColor(color.r,color.g,color.b,1)
        PlayerLevelText:SetText(UnitLevel(PlayerFrame.unit))
    else PlayerFrame_UpdateLevel() end
    PlayerFrame_UpdatePartyLeader()
    PlayerFrame_UpdatePvPStatus()
    PlayerFrame_UpdateStatus()
    PlayerFrame_UpdatePlaytime()
    if era then PlayerFrame_UpdateGroupIndicator() PlayerFrame_UpdateLayout() end
end)
local animation={totalTime=.3,updateFunc="SetPoint",getPosFunc=function(frame,fraction)
    local p=frame.animationTargetPosition
    return p.point,p.relativeTo,p.relativePoint,p.xOfs,p.yOfs+140*fraction
end}
bind("UpdateArt",function(self)
    if era and self.inSeat then
        if self:IsUserPlaced() then PlayerFrame_SequenceFinished(PlayerFrame)
        elseif self.animFinished and self.inSequence then SetUpAnimation(PlayerFrame,animation,PlayerFrame_SequenceFinished,true) end
    end
    if not era or self.inSeat then
        if UnitHasVehiclePlayerFrameUI("player") then
            if era then PlayerFrame_ToVehicleArt(self,UnitVehicleSkinType("player")) else PlayerFrame_ToVehicleArt(self) end
        else PlayerFrame_ToPlayerArt(self) end
        if era then return end
    end
    if self.updatePetFrame then self.updatePetFrame=false PetFrame:Update() end
end)
if era then
    bind("OnDragStart",function(self)
        self:StartMoving()
        self:SetUserPlaced(true)
        self:SetClampedToScreen(true)
    end)
    bind("OnDragStop",function(self) self:StopMovingOrSizing() end)
    bind("IsAnimatedOut",function(self) return self.isAnimatedOut end)
    bind("AnimFinished",function(self)
        self.animFinished=true
        PlayerFrame_UpdateArt(self)
    end)
    bind("AnimateOut",function(self)
        self.inSeat,self.animFinished,self.inSequence,self.isAnimatedOut=false,false,true,true
        if self:IsUserPlaced() then PlayerFrame_AnimFinished(PlayerFrame) return end
        local point,relative,to,x,y=self:GetPoint(1)
        self.animationTargetPosition={point=point,relativeTo=relative,relativePoint=to,xOfs=x,yOfs=y}
        SetUpAnimation(PlayerFrame,animation,PlayerFrame_AnimFinished,false)
    end)
    bind("SequenceFinished",function(self)
        self.isAnimatedOut,self.inSequence,self.animationTargetPosition=false,false,nil
        PetFrame:Update()
    end)
    bind("ResetPosition",function(self)
        CancelAnimations(PlayerFrame)
        self.isAnimatedOut=false
        UIParent_UpdateTopFramePositions()
        self.inSequence=false
        PetFrame:Update()
    end)
    bind("ShowVehicleTexture",function()
        PlayerFrameVehicleTexture:Show()
        local _,class=UnitClass("player")
        if PlayerFrame.classPowerBar then PlayerFrame.classPowerBar:Hide()
        elseif class=="SHAMAN" then TotemFrame:Hide()
        elseif class=="DEATHKNIGHT" then RuneFrame:Hide()
        elseif class=="PRIEST" and PriestBarFrame then PriestBarFrame:Hide() end
    end)
    bind("HideVehicleTexture",function()
        PlayerFrameVehicleTexture:Hide()
        local _,class=UnitClass("player")
        if PlayerFrame.classPowerBar then PlayerFrame.classPowerBar:Setup()
        elseif class=="SHAMAN" and TotemFrame then TotemFrame:Update()
        elseif class=="DEATHKNIGHT" then RuneFrame:Show()
        elseif class=="PRIEST" and PriestBarFrame then PriestBarFrame:CheckAndShow() end
    end)
    return
end
bind("GetLevelRGBA",function() return 1,1,1,1 end)
bind("UpdateLevel",function()
    if not UnitExists("player") then return end
    local level=UnitEffectiveLevel(PlayerFrame.unit)
    if level~=UnitLevel(PlayerFrame.unit) then PlayerLevelText:SetVertexColor(.1,1,.1,1)
    else PlayerLevelText:SetVertexColor(PlayerFrame_GetLevelRGBA()) end
    PlayerLevelText:SetText(level)
end)
bind("UpdatePlayerNameTextAnchor",function()
    PlayerName:ClearAllPoints()
    PlayerName:SetPoint("CENTER",PlayerFrame.PlayerFrameContent.PlayerFrameContentMain,"TOPLEFT",149,-37)
end)
bind("ShowRoleIconInsideInstances",function() return false end)
bind("UpdateRolesAssigned",function()
    local icon=context().RoleIcon
    local _,instance=GetInstanceInfo()
    local atlas
    if instance~="none" and PlayerFrame_ShowRoleIconInsideInstances() then
        local role=UnitGroupRolesAssignedEnum("player")
        if role==Enum.LFGRole.Tank then atlas="tank"
        elseif role==Enum.LFGRole.Healer then atlas="healer"
        elseif role==Enum.LFGRole.Damage then atlas="dps" end
        if atlas then icon:SetAtlas("roleicon-tiny-"..atlas,TextureKitConstants.IgnoreAtlasSize) end
    end
    icon:SetShown(atlas~=nil)
    PlayerLevelText:SetShown(not atlas)
end)
bind("ShowPrestigeWithAtlas",function(atlas,_,reward)
    local c=context()
    c.PrestigePortrait:SetAtlas(atlas,TextureKitConstants.IgnoreAtlasSize)
    c.PrestigeBadge:SetTexture(reward.badgeFileDataID)
    c.PrestigePortrait:Show()
    c.PrestigeBadge:Show()
    c.PVPIcon:Hide()
    return c.PrestigePortrait
end)
bind("ShowPvPIcon",function(faction)
    local c=context()
    c.PrestigePortrait:Hide()
    c.PrestigeBadge:Hide()
    if faction=="Alliance" or faction=="Horde" or faction=="FFA" then
        c.PVPIcon:SetAtlas("UI-HUD-UnitFrame-Player-PVP-"..faction.."Icon",TextureKitConstants.UseAtlasSize)
    end
    c.PVPIcon:Show()
    return c.PVPIcon
end)
bind("HidePvPFrames",function()
    local c=context()
    c.PrestigePortrait:Hide()
    c.PrestigeBadge:Hide()
    c.PVPIcon:Hide()
    PlayerPVPTimerText:Hide()
    PlayerPVPTimerText.timeLeft=nil
end)
bind("OnAlternatePowerBarEnabled",function(bar)
    PlayerFrame.activeAlternatePowerBar=bar
    PlayerFrame_UpdateArt(PlayerFrame)
end)
bind("OnAlternatePowerBarDisabled",function(bar)
    if PlayerFrame.activeAlternatePowerBar==bar then
        PlayerFrame.activeAlternatePowerBar=nil
        PlayerFrame_UpdateArt(PlayerFrame)
    end
end)
