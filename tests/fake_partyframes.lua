-- Blizzard_UnitFrame/Shared/{GroupFrameVisibility,PartyFrame,PartyMemberFrame}.lua,
-- Classic and Mainline PartyMemberFrame.lua, and Camelot's overrides.
local st,installed,era=...
if not rawget(_G,"PartyMemberFrameMixin") then return end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_partyframes.lua"
            installed[#installed+1]=path
        end
    end
end
local function health(f) return era and f.HealthBar or f.HealthBarContainer.HealthBar end
local function reset(pool,frame)
    frame.layoutIndex=nil
    Pool_HideAndClearAnchors(pool,frame)
end
local party={}
bind(nil,{ShouldShowPartyFrames=function()
    return ShouldShowArenaParty() or (IsInGroup() and not IsInRaid()) or EditModeManagerFrame:ArePartyFramesForcedShown()
end})
function party:OnLoad()
    local scale=C_GameRules.GetGameRuleAsFloat(Enum.GameRule.ForcedPartyFrameScale,2)
    if scale>0 then self:SetScale(scale) end
    self.PartyMemberFramePool=CreateFramePool("BUTTON",self,"PartyMemberFrameTemplate",reset)
    self:RegisterEvent("GROUP_ROSTER_UPDATE")
    self:RegisterEvent("VARIABLES_LOADED")
    CVarCallbackRegistry:RegisterCallback("showPartyPets",self.UpdateSpacingAndLayout,self)
end
function party:UpdateSystemSettingFrameSize()
    if not C_GameRules.IsGameRuleActive(Enum.GameRule.ForcedPartyFrameScale) then
        EditModeUnitFrameSystemMixin.UpdateSystemSettingFrameSize(self)
    end
end
function party:OnShow()
    self:InitializePartyMemberFrames()
    self:UpdatePartyFrames()
end
function party:OnEvent(event)
    if event=="GROUP_ROSTER_UPDATE" then self:Layout()
    elseif event=="VARIABLES_LOADED" then self:UpdateSpacingAndLayout() end
end
function party:ShouldShow() return ShouldShowPartyFrames() and not EditModeManagerFrame:UseRaidStylePartyFrames() end
function party:InitializePartyMemberFrames()
    local members={}
    self.PartyMemberFramePool:ReleaseAll()
    for i=1,MAX_PARTY_MEMBERS do
        local f=self.PartyMemberFramePool:Acquire()
        f:SetParentKey("MemberFrame"..i)
        f:SetPoint("TOPLEFT")
        f.layoutIndex=i
        members[i]=f
        f:SetShown(self:ShouldShow())
    end
    self:Layout()
    for _,f in ipairs(members) do f:Setup() end
end
function party:GetPartyMemberFrame(index)
    for f in self.PartyMemberFramePool:EnumerateActive() do if f.layoutIndex==index then return f end end
end
function party:UpdateMemberFrames()
    for f in self.PartyMemberFramePool:EnumerateActive() do f:UpdateMember() end
    self:Layout()
end
function party:HidePartyFrames()
    for f in self.PartyMemberFramePool:EnumerateActive() do f:Hide() end
end
function party:UpdatePartyMemberBackground()
    local bg=self.Background
    if not bg then return end
    if not self:ShouldShow() or not EditModeManagerFrame:ShouldShowPartyFrameBackground() then bg:Hide(); return end
    local count=EditModeManagerFrame:ArePartyFramesForcedShown() and MAX_PARTY_MEMBERS or GetNumSubgroupMembers()
    if count>0 then
        local last=party.GetPartyMemberFrame(self,count)
        if last then bg:SetPoint("BOTTOMLEFT",last,"BOTTOMLEFT",-5,last.PetFrame:IsShown() and -21 or -5) end
    end
    bg:SetShown(count>0)
end
function party:UpdatePaddingAndLayout()
    if self:ShouldShow() or not CompactPartyFrame then self.leftPadding,self.rightPadding=nil,nil
    elseif EditModeManagerFrame:ShouldRaidFrameUseHorizontalRaidGroups(CompactPartyFrame.groupType) and CompactPartyFrame.borderFrame:IsShown() then
        self.leftPadding,self.rightPadding=6,nil
    else self.leftPadding,self.rightPadding=2,2 end
    self:Layout()
end
function party:UpdateSpacingAndLayout()
    self.spacing=CVarCallbackRegistry:GetCVarValueBool("showPartyPets") and 26 or 10
    self:Layout()
end
function party:UpdatePartyFrames()
    local show=self:ShouldShow()
    for f in self.PartyMemberFramePool:EnumerateActive() do
        if show then f:Show(); f:UpdateMember() else f:Hide() end
    end
    self:UpdatePartyMemberBackground()
    self:UpdatePaddingAndLayout()
    if not era and GamepadPartyTargeting then GamepadPartyTargeting:RefreshPlayerAnchors() end
end
bind("PartyFrameMixin",party)

function st.setupPartyFrame(f)
    if not f or rawget(f,"OnShow")==PartyFrameMixin.OnShow then return end
    Mixin(f,VerticalLayoutMixin,PartyFrameMixin)
    f.bottomPadding=2
    f.Background=CreateFrame("Frame",nil,f,"BackdropTemplate")
    f.Background:SetSize(144,10)
    f.Background:SetPoint("TOPLEFT",-5,6)
    f.Background:Hide()
    f:SetScript("OnEvent",f.OnEvent)
    f:SetScript("OnShow",f.OnShow)
    f:OnLoad()
    -- PartyFrame starts shown, so its first OnShow fills the members before any addon loads.
    if f:IsShown() then f:InitializePartyMemberFrames() end
end
function st.setupPartyBuffTooltip(f)
    if not f or rawget(f,"UpdateTooltip")==PartyMemberBuffTooltipMixin.UpdateTooltip then return end
    Mixin(f,PartyMemberBuffTooltipMixin)
    f:Hide()
    f:SetSize(200,75)
    f.BuffContainer=CreateFrame("Frame",nil,f)
    f.DebuffContainer=CreateFrame("Frame",nil,f)
    f.BuffContainer:SetPoint("TOPLEFT",9,-9)
    f.DebuffContainer:SetPoint("TOPLEFT",f.BuffContainer,"BOTTOMLEFT",0,-2)
    f:OnLoad()
end
function st.setupPartyMemberFrame(f)
    if not f.PetFrame then return end
    local bar=health(f)
    bar.partyFrame=f
    bar:SetScript("OnValueChanged",function(b,value)
        b.partyFrame:PartyMemberHealthCheck(value)
        if era then UnitFrameHealthBar_OnValueChanged(b,value) end
    end)
end

local aura,button,tooltip={},{},{}
local function addAura(f,a,...)
    local kind=AuraUtil.ProcessAura(a,...)
    local t=AuraUtil.AuraUpdateChangedType
    if kind==t.Debuff or kind==t.Dispel then f.debuffs[a.auraInstanceID]=a; return "debuffs"
    elseif kind==t.Buff then f.buffs[a.auraInstanceID]=a; return "buffs" end
end
function aura:ParseAllAuras(only,skipBuffs,skipDebuffs,skipDispels)
    if not self.debuffs then
        self.debuffs=TableUtil.CreatePriorityTable(AuraUtil.UnitFrameDebuffComparator,TableUtil.Constants.AssociativePriorityTable)
        self.buffs=TableUtil.CreatePriorityTable(AuraUtil.DefaultAuraCompare,TableUtil.Constants.AssociativePriorityTable)
    else self.debuffs:Clear(); self.buffs:Clear() end
    local function visit(a) addAura(self,a,only,skipBuffs,skipDebuffs,skipDispels) end
    local filter=AuraUtil.AuraFilters
    AuraUtil.ForEachAura(self.unit,AuraUtil.CreateFilterString(filter.Harmful),nil,visit,true)
    AuraUtil.ForEachAura(self.unit,AuraUtil.CreateFilterString(filter.Helpful),nil,visit,true)
    AuraUtil.ForEachAura(self.unit,AuraUtil.CreateFilterString(filter.Harmful,filter.Raid),nil,visit,true)
end
function aura:UpdateMemberAuras(info) self:UpdateAurasInternal(info) end
function aura:UpdateAurasInternal(info)
    local only=CVarCallbackRegistry:GetCVarValueBool("showDispelDebuffs") and UnitCanAssist("player",self.unit)
    local noBuff,noDebuff=MAX_PARTY_TOOLTIP_BUFFS==0,MAX_PARTY_DEBUFFS==0
    local buffs=self.showBuffs
    local key=buffs and "buffs" or "debuffs"
    local dirty=not info or info.isFullUpdate or not self.debuffs
    if dirty then self:ParseAllAuras(only,noBuff,noDebuff,noDebuff)
    else
        for _,a in ipairs(info.addedAuras or {}) do
            if addAura(self,a,only,noBuff,noDebuff,noDebuff)==key then dirty=true end
        end
        local function change(id,removed)
            local list=self.debuffs[id] and self.debuffs or self.buffs[id] and self.buffs
            if not list then return end
            local a
            if not removed then a=C_UnitAuras.GetAuraDataByAuraInstanceID(self.unit,id) end
            if a then
                if list==self.debuffs then a.debuffType=list[id].debuffType else a.isBuff=true end
            end
            list[id]=a
            if list==self[key] then dirty=true end
        end
        for _,id in ipairs(info.updatedAuraInstanceIDs or {}) do change(id) end
        for _,id in ipairs(info.removedAuraInstanceIDs or {}) do change(id,true) end
    end
    if not dirty then return end
    self.AuraFramePool:ReleaseAll()
    local i,limit=1,buffs and MAX_PARTY_BUFFS or MAX_PARTY_DEBUFFS
    self[key]:Iterate(function(_,a)
        if i>limit then return true end
        local b=self.AuraFramePool:Acquire()
        b:SetPoint("TOPLEFT")
        b.layoutIndex=i
        b:Setup(self.unit,a,buffs)
        i=i+1
        return false
    end)
    self.AuraFrameContainer:Layout()
    local status=self.PartyMemberOverlay and self.PartyMemberOverlay.Status
    if not buffs and status then
        local top=self.debuffs:GetTop()
        if top then AuraUtil.SetAuraBorderColor(status,top.dispelName); status:Show() else status:Hide() end
    end
end
bind("PartyMemberAuraMixin",aura)
function button:Setup(unit,a,buff)
    self.unit,self.auraInstanceID,self.isBuff=unit,a.auraInstanceID,buff
    self.isBossBuff=a.isBossAura and a.isHelpful
    self.filter=a.isRaid and AuraUtil.AuraFilters.Raid or nil
    if not a.icon then return end
    self.Icon:SetTexture(a.icon)
    self.Count:SetShown(a.applications>1)
    if a.applications>1 then self.Count:SetText(a.applications>=100 and BUFF_STACKS_OVERFLOW or a.applications) end
    self.DebuffBorder:SetShown(not buff)
    if not buff then AuraUtil.SetAuraBorderColor(self.DebuffBorder,a.dispelName) end
    if a.expirationTime and a.expirationTime~=0 then CooldownFrame_Set(self.Cooldown,a.expirationTime-a.duration,a.duration,true)
    else CooldownFrame_Clear(self.Cooldown) end
    self:Show()
end
function button:OnEnter() GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); self:UpdateTooltip() end
function button:OnLeave() GameTooltip:Hide() end
function button:OnUpdate() if GameTooltip:IsOwned(self) then self:UpdateTooltip() end end
function button:UpdateTooltip()
    if self.isBossBuff or self.isBuff then GameTooltip:SetUnitBuffByAuraInstanceID(self.unit,self.auraInstanceID,self.filter)
    else GameTooltip:SetUnitDebuffByAuraInstanceID(self.unit,self.auraInstanceID,self.filter) end
end
bind("PartyAuraFrameMixin",button)
function tooltip:OnLoad()
    self.PartyMemberBuffPool=CreateFramePool("BUTTON",self.BuffContainer,"PartyAuraFrameTemplate")
    self.PartyMemberDebuffPool=CreateFramePool("BUTTON",self.DebuffContainer,"PartyAuraFrameTemplate")
end
function tooltip:UpdateGridLayout(frames,n,anchor)
    local layout=GridLayoutUtil.CreateStandardGridLayout(math.min(n,MAX_PARTY_TOOLTIP_BUFFS_PER_ROW),2,2)
    GridLayoutUtil.ApplyGridLayout(frames,anchor,layout)
end
function tooltip:UpdateTooltip(frame)
    self:SetID(frame.layoutIndex or (frame:GetID()~=0 and frame:GetID() or 1))
    local function collect(list,pool,buff,limit)
        pool:ReleaseAll()
        local frames={}
        list:Iterate(function(_,a)
            if #frames>=limit then return true end
            if a.icon and (buff or not a.hideOnPartyFrames) then
                local b=pool:Acquire()
                b:Setup(frame.unit,a,buff)
                if buff then b.Icon:SetTexture(a.icon) end
                frames[#frames+1]=b
            end
            return false
        end)
        return frames
    end
    local buffs=collect(frame.buffs,self.PartyMemberBuffPool,true,MAX_PARTY_TOOLTIP_BUFFS)
    local debuffs=collect(frame.debuffs,self.PartyMemberDebuffPool,false,MAX_PARTY_TOOLTIP_DEBUFFS)
    local stride=MAX_PARTY_TOOLTIP_BUFFS_PER_ROW
    local rows=math.ceil(#buffs/stride)+math.ceil(#debuffs/stride)
    local cols=math.min(stride,math.max(#buffs,#debuffs))
    if rows>0 and cols>0 then self:SetSize(17*cols+15,17*rows+15); self:Show() else self:Hide() end
    local anchor=AnchorUtil.CreateAnchor("TOPLEFT",self,"TOPLEFT",8,-8)
    self:UpdateGridLayout(buffs,#buffs,anchor)
    if #buffs>0 then anchor=AnchorUtil.CreateAnchor("TOPLEFT",self,"TOPLEFT",8,-8-17*(rows-1)) end
    self:UpdateGridLayout(debuffs,#debuffs,anchor)
end
bind("PartyMemberBuffTooltipMixin",tooltip)

local member,pet=Mixin({},aura),Mixin({},aura)
function member:UpdateAuras(info) self:UpdateMemberAuras(info) end
pet.UpdateAuras=member.UpdateAuras
function pet:Setup(token)
    self.unitToken=not era and token or "partypet"..self:GetParent().layoutIndex
    if era then
        UnitFrame_Initialize(self,self.unitToken,self.Name,self.Portrait,self.HealthBar,self.HealthBarText,nil,nil,self.Flash,
            nil,nil,self.MyHealPredictionBar,self.OtherHealPredictionBar)
    else UnitFrame_Initialize(self,self.unitToken,self.Name,nil,self.Portrait,self.HealthBar,nil,nil,nil,self.Flash) end
    self.HealthBar:SetBarTextZeroText(DEAD)
    self.Name:Hide()
    SecureUnitButton_OnLoad(self,self.unitToken)
end
function pet:OnShow() UnitFrame_Update(self) end
function pet:OnEvent(...) UnitFrame_OnEvent(self,...) end
function pet:OnEnter() UnitFrame_OnEnter(self,nil) end
function pet:OnLeave() UnitFrame_OnLeave(self,nil) end
bind("PartyMemberPetFrameMixin",pet)
function member:GetUnit() return self.overrideUnit or self.unit end
local function barOffset() return LOCALE_koKR and 1 or LOCALE_zhCN and 2 or 0 end
function member:UpdateNameTextAnchors()
    self.Name:SetPoint("TOPLEFT",self,"TOPLEFT",48,(LOCALE_zhCN or LOCALE_zhTW) and -6 or -7)
end
function member:UpdateHealthBarTextAnchors()
    local h=self.HealthBarContainer
    local x,y=UNIT_FRAME_SHOW_HEALTH_ONLY and 2 or 0,barOffset()+(UNIT_FRAME_SHOW_HEALTH_ONLY and 3 or 0)
    h.CenterText:SetPoint("CENTER",h,"CENTER",0,y)
    h.LeftText:SetPoint("LEFT",h,"LEFT",x,y)
    h.RightText:SetPoint("RIGHT",h,"RIGHT",-x,y)
end
function member:UpdateManaBarTextAnchors()
    local m,y=self.ManaBar,barOffset()
    m.CenterText:SetPoint("CENTER",m,"CENTER",2,y)
    m.RightText:SetPoint("RIGHT",m,"RIGHT",0,y)
    m.LeftText:SetPoint("LEFT",m,"LEFT",self.state=="player" and 4 or 3,y)
end
-- Camelot replaces the Player and Character layouts. Vehicle uses Mainline.
if not era and not (PartyMemberFrameMixin.ArtLayoutInfo and PartyMemberFrameMixin.ArtLayoutInfo.Player) then
    local function layout(character,vehicle)
        return {
            Name={Width=vehicle and 56 or 55},Role={OffsetX=-5,OffsetY=vehicle and -5 or -7},
            Flash={OffsetX=vehicle and -4 or 1,OffsetY=vehicle and 4 or -1},
            Status={OffsetX=vehicle and -3 or -1,OffsetY=vehicle and 3 or -1},
            Health={Width=vehicle and 67 or character and 71 or 70,Height=not vehicle and 10 or nil,
                OffsetX=vehicle and 48 or 47,OffsetY=vehicle and -29 or character and -19 or -20,
                OffsetXMask=vehicle and 16 or character and -25 or -30,OffsetYMask=vehicle and -25 or 3},
            Mana={Width=(vehicle or character) and 70 or 74,OffsetX=vehicle and 45 or character and 47 or 44,
                OffsetY=vehicle and -29 or -31,WidthMask=character and 128 or nil,HeightMask=character and 9 or nil,
                OffsetXMask=character and 19 or 16,OffsetYMask=vehicle and -25 or character and -28 or -26}}
    end
    PartyMemberFrameMixin.ArtLayoutInfo={Player=layout(),Character=layout(true),Vehicle=layout(false,true)}
end
local function style(f,character,vehicle)
    local data=f.ArtLayoutInfo[vehicle and "Vehicle" or character and "Character" or "Player"]
    local prefix=character and "UI-HUD-UnitFrame-CharacterFrameOnParty-PortraitOn" or "UI-HUD-UnitFrame-Party-PortraitOn"
    if vehicle then prefix=prefix.."-Vehicle" end
    local useSize=TextureKitConstants.UseAtlasSize
    local h,m,o=f.HealthBarContainer,f.ManaBar,f.PartyMemberOverlay
    local function anchor(child,info)
        child:SetPoint("TOPLEFT",f,"TOPLEFT",info.OffsetX,info.OffsetY)
    end
    f.Flash:SetAtlas((character or vehicle) and prefix.."-InCombat" or "ui-hud-unitframe-party-portraiton-incombat",useSize)
    anchor(f.Flash,data.Flash)
    o.Status:SetAtlas((character or vehicle) and prefix.."-Status" or "ui-hud-unitframe-party-portraiton-status",useSize)
    anchor(o.Status,data.Status)
    if not vehicle then
        h.HealthBar:SetHeight(data.Health.Height)
        if character then f.Texture:SetAtlas(prefix,useSize) else f.Texture:SetAtlas(prefix) end
    end
    h:SetWidth(data.Health.Width)
    anchor(h,data.Health)
    f:UpdateHealthBarTextAnchors()
    h.HealthBar.HealthBarTexture:SetAtlas(prefix.."-Bar-Health",useSize)
    h.HealthBarMask:SetAtlas(prefix.."-Bar-Health-Mask",useSize)
    h.HealthBarMask:SetPoint("TOPLEFT",data.Health.OffsetXMask,data.Health.OffsetYMask)
    m:SetWidth(data.Mana.Width)
    anchor(m,data.Mana)
    f:UpdateManaBarTextAnchors()
    if character then
        f.PortraitMask:SetAtlas("UI-HUD-UnitFrame-Player-Portrait-Mask")
        for _,key in ipairs({"MyHealPredictionBar","OtherHealPredictionBar","HealAbsorbBar","TotalAbsorbBar"}) do
            h.HealthBar[key].fillAtlas=prefix.."-Bar-Health-Status"
        end
        h.TempMaxHealthLoss.Texture:SetAtlas(prefix.."-Bar-TempHPLoss")
        m.Texture:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana")
        m.ManaBarMask:SetAtlas("ui-hud-unitframe-playerframeonparty-portraiton-bar-mana-mask")
        m.ManaBarMask:SetSize(data.Mana.WidthMask,data.Mana.HeightMask)
    else m.ManaBarMask:SetAtlas(prefix.."-Bar-Mana-Mask",useSize) end
    m.ManaBarMask:SetPoint("TOPLEFT",f,"TOPLEFT",data.Mana.OffsetXMask,data.Mana.OffsetYMask)
    f.Name:SetWidth(data.Name.Width)
    f:UpdateNameTextAnchors()
    o.RoleIcon:SetPoint("TOPRIGHT",o,"TOPRIGHT",data.Role.OffsetX,data.Role.OffsetY)
end
local function art(f,vehicle,character,kind)
    f.state=vehicle and "vehicle" or "player"
    f.overrideUnit=vehicle and f.unit or nil
    local overlay=era and f.PartyMemberOverlay or f
    overlay.VehicleTexture:SetShown(vehicle)
    overlay.Texture:SetShown(not vehicle)
    if era then
        if vehicle then
            overlay.VehicleTexture:SetTexture("Interface\\Vehicles\\UI-Vehicles-PartyFrame"..(kind=="Natural" and "-Organic" or ""))
        end
        f.Portrait:SetPoint("TOPLEFT",vehicle and 4 or 7,vehicle and -9 or -6)
        overlay.LeaderIcon:SetPoint("TOPLEFT",vehicle and -3 or 0,0)
        overlay.PVPIcon:SetPoint("TOPLEFT",vehicle and -12 or -9,-15)
        overlay.Disconnect:SetPoint("LEFT",vehicle and -10 or -7,-1)
    else style(f,character,vehicle) end
    UnitFrame_SetUnit(f,vehicle and f.petUnitToken or f.unit,health(f),f.ManaBar)
    UnitFrame_SetUnit(f.PetFrame,vehicle and f.overrideUnit or f.PetFrame.unit,f.PetFrame.HealthBar,nil)
    UnitFrame_Update(f,true)
end
function member:ToPlayerArt() art(self,false,false) end
function member:ToCharacterStyleArt() art(self,false,true) end
function member:ToVehicleArt(kind) art(self,true,false,kind) end
function member:UpdateArt()
    if not era and UnitHasVehicleUI(self.unit) and UnitIsConnected(self:GetUnit()) then self:ToVehicleArt()
    elseif not era and self.frameType=="CharacterFrameOn" then self:ToCharacterStyleArt()
    else self:ToPlayerArt() end
end
local function low(f) return f.unitHPPercent>0 and f.unitHPPercent<=.2 end
function member:PartyMemberHealthCheck()
    local h=health(self)
    local _,maximum=h:GetMinMaxValues()
    self.unitHPPercent=maximum>0 and h:GetValue()/maximum or 0
    local unit=self:GetUnit()
    local dead,ghost=UnitIsDead(unit),UnitIsGhost(unit)
    if not era and PARTY_FRAME_RESURRECTABLE_TOOLTIP then
        self.ResurrectableIndicator:SetShown(not UnitIsDeadOrGhost("player") and (dead or ghost))
    end
    if dead then self.Portrait:SetVertexColor(.35,.35,.35,1)
    elseif ghost then self.Portrait:SetVertexColor(.2,.2,.75,1)
    elseif low(self) then self.Portrait:SetVertexColor(1,0,0)
    else self.Portrait:SetVertexColor(1,1,1,1) end
end
function member:UpdateMemberHealth(elapsed)
    if not low(self) then return end
    local counter=self.statusCounter+elapsed
    if counter>.5 then self.statusSign=-self.statusSign end
    self.statusCounter=counter%.5
    local delta=self.statusCounter*256
    self.Portrait:SetAlpha((self.statusSign==1 and 127+delta or 255-delta)/255)
end
function member:UpdateOnlineStatus()
    local off=not UnitIsConnected(self:GetUnit())
    local h=health(self)
    if off then
        local _,maximum=h:GetMinMaxValues()
        h:SetValue(not era and UnitIsDead(self:GetUnit()) and 0 or maximum)
        self.PetFrame:Hide()
    end
    h:SetStatusBarDesaturated(off)
    if era then SetDesaturation(self.Portrait,off) else self.Portrait:SetDesaturated(off) end
    self.PartyMemberOverlay.Disconnect:SetShown(off)
end

function member:UpdateLeader()
    local o=self.PartyMemberOverlay
    local leader=UnitIsGroupLeader(self:GetUnit())
    local guide=leader and not era and HasLFGRestrictions()
    o.LeaderIcon:SetShown(leader and not guide)
    o.GuideIcon:SetShown(guide)
    if era then
        local _,master=C_PartyInfo.GetLootMethod()
        o.MasterIcon:SetShown(master==self.layoutIndex)
    end
end
function member:UpdatePvPStatus()
    local icon,unit=self.PartyMemberOverlay.PVPIcon,self:GetUnit()
    local faction=UnitFactionGroup(unit)
    if UnitIsPVPFreeForAll(unit) then
        if era then icon:SetTexture("Interface\\TargetingFrame\\UI-PVP-FFA")
        else icon:SetAtlas("ui-hud-unitframe-player-pvp-ffaicon",true) end
    elseif faction and faction~="Neutral" and UnitIsPVP(unit) then
        if era then icon:SetTexture("Interface\\GroupFrame\\UI-Group-PVP-"..faction)
        else icon:SetAtlas(faction=="Horde" and "ui-hud-unitframe-player-pvp-hordeicon" or "ui-hud-unitframe-player-pvp-allianceicon",true) end
    else icon:Hide(); return end
    icon:Show()
end
function member:UpdateAssignedRoles()
    local icon,role,roles=self.PartyMemberOverlay.RoleIcon,UnitGroupRolesAssignedEnum(self:GetUnit()),Enum.LFGRole
    local suffix=role==roles.Tank and "tank" or role==roles.Healer and "healer" or role==roles.Damage and "dps"
    if suffix then icon:SetAtlas("roleicon-tiny-"..suffix); icon:Show() else icon:Hide() end
end
function member:UpdateReadyCheck()
    local unit=self:GetUnit()
    local status=GetReadyCheckStatus(unit)
    if UnitName(unit) and UnitIsConnected(unit) and status then
        if status=="ready" or status=="notready" then ReadyCheck_Confirm(self.ReadyCheck,status=="ready" and 1 or 0)
        else ReadyCheck_Start(self.ReadyCheck) end
    else self.ReadyCheck:Hide() end
end
function member:UpdateVoiceActivityNotification()
    local voice=self.voiceNotification
    if not voice then return end
    voice:ClearAllPoints()
    if self.NotPresentIcon:IsShown() then voice:SetPoint("LEFT",self.NotPresentIcon,"RIGHT",0,0)
    else voice:SetPoint("TOPLEFT",self,"TOPRIGHT",0,-12) end
end
function member:VoiceActivityNotificationCreatedCallback(voice)
    self.voiceNotification=voice
    voice:SetParent(self)
    self:UpdateVoiceActivityNotification()
    voice:Show()
end
function member:UpdateNotPresentIcon()
    local unit,icon=self:GetUnit(),self.NotPresentIcon
    if UnitInOtherParty(unit) then
        self:SetAlpha(.6)
        if era then
            icon.texture:SetTexture("Interface\\LFGFrame\\LFG-Eye")
            icon.texture:SetTexCoord(.125,.25,.25,.5)
        else
            icon.texture:SetAtlas("groupfinder-eye-single",true)
            icon.texture:SetTexCoord(0,1,0,1)
        end
        icon.Border:Show()
        icon.tooltip=PARTY_IN_PUBLIC_GROUP_MESSAGE
        icon:Show()
    elseif not era and C_IncomingSummon.HasIncomingSummon(unit) then
        local status=C_IncomingSummon.IncomingSummonStatus(unit)
        for _,name in ipairs({"Pending","Accepted","Declined"}) do
            if status==Enum.SummonStatus[name] then
                icon.texture:SetAtlas("Raid-Icon-Summon"..name)
                icon.texture:SetTexCoord(0,1,0,1)
                icon.tooltip=_G["INCOMING_SUMMON_TOOLTIP_SUMMON_"..name:upper()]
                icon.Border:Hide()
                icon:Show()
                break
            end
        end
    else
        local phase=UnitIsConnected(unit) and UnitPhaseReason(unit)
        if phase then
            self:SetAlpha(.6)
            icon.texture:SetTexture("Interface\\TargetingFrame\\UI-PhasingIcon")
            icon.texture:SetTexCoord(.15625,.84375,.15625,.84375)
            icon.Border:Hide()
            icon.tooltip=PartyUtil.GetPhasedReasonString(phase,unit)
            icon:Show()
        else self:SetAlpha(1); icon:Hide() end
    end
    self:UpdateVoiceActivityNotification()
end
function member:UpdatePet()
    self.PetFrame:SetShown(UnitIsConnected(self:GetUnit()) and UnitExists(self.PetFrame.unit) and CVarCallbackRegistry:GetCVarValueBool("showPartyPets"))
    self.PetFrame:UpdateAuras()
    PartyFrame:UpdatePartyMemberBackground()
end
function member:UpdateMember()
    if not PartyFrame:ShouldShow() then self:Hide(); PartyFrame:UpdatePartyMemberBackground(); return end
    local preview=EditModeManagerFrame:ArePartyFramesForcedShown() and not UnitExists(self.unitToken)
    UnitFrame_SetUnit(self,preview and "player" or self.unitToken,health(self),self.ManaBar)
    UnitFrame_SetUnit(self.PetFrame,preview and "pet" or self.petUnitToken,self.PetFrame.HealthBar)
    if preview or UnitExists(self.unitToken) then
        self:Show()
        if VoiceActivityManager then
            VoiceActivityManager:RegisterFrameForVoiceActivityNotifications(self,UnitGUID(self:GetUnit()),nil,
                "VoiceActivityNotificationPartyTemplate","Button",PartyMemberFrameMixin.VoiceActivityNotificationCreatedCallback)
        end
        UnitFrame_Update(self,true)
    else
        if VoiceActivityManager then
            VoiceActivityManager:UnregisterFrameForVoiceActivityNotifications(self)
            self.voiceNotification=nil
        end
        self:Hide()
    end
    self:UpdatePet()
    self:UpdatePvPStatus()
    self:UpdateAuras()
    self:UpdateReadyCheck()
    self:UpdateOnlineStatus()
    self:UpdateNotPresentIcon()
    self:UpdateArt()
    PartyFrame:UpdatePartyMemberBackground()
end
local function initialize(f)
    local h,m,o=health(f),f.ManaBar,f.PartyMemberOverlay
    if era then
        f.noTextPrefix=true
        h.LeftText,h.RightText=f.HealthBarTextLeft,f.HealthBarTextRight
        m.LeftText,m.RightText=f.ManaBarTextLeft,f.ManaBarTextRight
        UnitFrame_Initialize(f,f.unitToken,o.Name,f.Portrait,h,f.HealthBarText,m,f.ManaBarText,f.Flash,nil,nil,
            h.MyHealPredictionBar,h.OtherHealPredictionBar,h.TotalAbsorbBar,h.TotalAbsorbBarOverlay,o.overAbsorbGlow,
            o.overHealAbsorbGlow,h.HealAbsorbBar,h.HealAbsorbBarLeftShadow,h.HealAbsorbBarRightShadow)
    else
        local c=f.HealthBarContainer
        UnitFrame_Initialize(f,f.unitToken,f.Name,f.frameType,f.Portrait,h,c.CenterText,m,m.CenterText,f.Flash,nil,nil,
            h.MyHealPredictionBar,h.OtherHealPredictionBar,h.TotalAbsorbBar,h.OverAbsorbGlow,h.OverHealAbsorbGlow,
            h.HealAbsorbBar,nil,c.TempMaxHealthLoss)
        h:SetBarText(c.CenterText,c.LeftText,c.RightText)
        c.TempMaxHealthLoss:InitializeMaxHealthLossBar(c,h)
        if PARTY_FRAME_SHOW_BUFFS then f.showBuffs=true end
        h:GetStatusBarTexture():AddMaskTexture(c.HealthBarMask)
        c.TempMaxHealthLoss:GetStatusBarTexture():AddMaskTexture(c.HealthBarMask)
        m:GetStatusBarTexture():AddMaskTexture(m.ManaBarMask)
    end
    h:SetBarTextZeroText(DEAD)
end
function member:Setup(unit,petUnit)
    self.unitToken=not era and unit or "party"..self.layoutIndex
    self.petUnitToken=not era and petUnit or "partypet"..self.layoutIndex
    self.debuffCountdown,self.numDebuffs=0,0
    self.PetFrame:Setup(petUnit)
    initialize(self)
    for _,f in ipairs({self,self.PetFrame}) do
        f.AuraFramePool=CreateFramePool("BUTTON",f.AuraFrameContainer,"PartyAuraFrameTemplate",not era and reset or nil)
    end
    self.statusCounter,self.statusSign,self.unitHPPercent=0,-1,1
    self:UpdateMember()
    self:UpdateLeader()
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","GROUP_ROSTER_UPDATE","UPDATE_ACTIVE_BATTLEFIELD","PARTY_LEADER_CHANGED",
        "PARTY_LOOT_METHOD_CHANGED","UNIT_FACTION","VARIABLES_LOADED","READY_CHECK","READY_CHECK_CONFIRM","READY_CHECK_FINISHED",
        "UNIT_CONNECTION","PARTY_MEMBER_ENABLE","PARTY_MEMBER_DISABLE","UNIT_PHASE","UNIT_FLAGS","UNIT_OTHER_PARTY_CHANGED"}) do
        self:RegisterEvent(event)
    end
    if not era then
        self:RegisterEvent("UNIT_ENTERED_VEHICLE")
        self:RegisterEvent("UNIT_EXITED_VEHICLE")
        self:RegisterEvent("UNIT_CTR_OPTIONS")
        self:RegisterEvent("INCOMING_SUMMON_CHANGED")
    end
    self:RegisterUnitEvent("UNIT_AURA",self.unitToken,self.petUnitToken)
    self:RegisterUnitEvent("UNIT_PET",self.unitToken,self.petUnitToken)
    SecureUnitButton_OnLoad(self,self.unitToken,function(frame,token)
        UnitPopup_OpenMenu("PARTY",{unit=token,ownerFrame=not era and frame or nil})
    end)
    self:UpdateArt()
    self:SetFrameLevel(2)
    self:UpdateNotPresentIcon()
    if self.PowerBarAlt then UnitPowerBarAlt_Initialize(self.PowerBarAlt,self.unitToken,.5,"GROUP_ROSTER_UPDATE") end
    CVarCallbackRegistry:RegisterCallback("showPartyPets",self.UpdatePet,self)
    self.initialized=true
end
function member:OnEvent(event,...)
    UnitFrame_OnEvent(self,event,...)
    local token,info,kind=...
    local unit=self:GetUnit()
    if not era and event=="UNIT_NAME_UPDATE" then UnitFrame_Update(self,true)
    elseif event=="PLAYER_ENTERING_WORLD" then
        if UnitExists(unit) then
            self:UpdateMember()
            self:UpdateOnlineStatus()
            if not era then self:UpdateAssignedRoles() end
        end
    elseif event=="GROUP_ROSTER_UPDATE" or event=="UPDATE_ACTIVE_BATTLEFIELD" then
        self:UpdateMember()
        self:UpdateArt()
        if not era then self:UpdateAssignedRoles() end
        self:UpdateLeader()
    elseif event=="PARTY_LEADER_CHANGED" then self:UpdateLeader()
    elseif event=="UNIT_FACTION" and token==unit then self:UpdatePvPStatus()
    elseif event=="UNIT_AURA" then
        if token==unit then
            self:UpdateAuras(info)
            if PartyMemberBuffTooltip:IsShown() and self.layoutIndex==PartyMemberBuffTooltip:GetID() then
                PartyMemberBuffTooltip:UpdateTooltip(self)
            end
        elseif token==self.petUnitToken then self.PetFrame:UpdateAuras() end
    elseif event=="UNIT_PET" then
        if token==unit then self:UpdatePet() end
        if not era and UnitHasVehicleUI(self.unit) and UnitIsConnected(unit) then self:ToVehicleArt(); self:UpdateMember() end
    elseif event=="READY_CHECK" or event=="READY_CHECK_CONFIRM" then self:UpdateReadyCheck()
    elseif event=="READY_CHECK_FINISHED" and UnitExists(unit) then
        ReadyCheck_Finish(self.ReadyCheck,PartyFrame:ShouldShow() and DEFAULT_READY_CHECK_STAY_TIME or 0)
    elseif event=="VARIABLES_LOADED" then self:UpdatePet()
    elseif (event=="UNIT_ENTERED_VEHICLE" or event=="UNIT_EXITED_VEHICLE") and token==unit then
        if event=="UNIT_ENTERED_VEHICLE" and info and UnitIsConnected(unit) then self:ToVehicleArt(kind)
        else self:ToPlayerArt() end
        self:UpdateMember()
    elseif event=="UNIT_CONNECTION" and token==unit then
        self:UpdateArt()
        if era then self:UpdateOnlineStatus() end
    elseif event=="PARTY_MEMBER_ENABLE" or event=="PARTY_MEMBER_DISABLE" or event=="UNIT_FLAGS"
        or ((event=="UNIT_PHASE" or event=="UNIT_OTHER_PARTY_CHANGED") and token==unit)
        or (not era and (event=="UNIT_CTR_OPTIONS" or event=="INCOMING_SUMMON_CHANGED")) then self:UpdateNotPresentIcon() end
end
local function hideTooltip(f)
    local t=PartyMemberBuffTooltip
    if t:GetID()==f.layoutIndex and t:IsShown() and not t:IsMouseOver() then t:Hide() end
end
function member:OnUpdate(elapsed)
    if self.initialized then self:UpdateMemberHealth(elapsed) end
    if not era then
        if not self:IsMouseOver() then hideTooltip(self) end
    elseif self.initialized then
        local status=self.PartyMemberOverlay.Status
        if self.hasDispellable then
            status:Show()
            status:SetAlpha(BuffFrame.AuraContainer:GetAuraWarningAlphaForDuration(0))
            if self.debuffCountdown and self.debuffCountdown>0 then self.debuffCountdown=self.debuffCountdown-elapsed
            else status:Hide() end
        else status:Hide() end
    end
end
function member:OnEnter()
    UnitFrame_OnEnter(self)
    if era or not HIDE_PARTY_MEMBER_BUFF_TOOLTIP then
        PartyMemberBuffTooltip:SetPoint("TOPLEFT",self,"TOPLEFT",47,era and -30 or -25)
        PartyMemberBuffTooltip:UpdateTooltip(self)
    end
end
function member:OnLeave()
    UnitFrame_OnLeave(self)
    if era then PartyMemberBuffTooltip:Hide() else hideTooltip(self) end
end
bind("PartyMemberFrameMixin",member)
st.setupPartyFrame(rawget(_G,"PartyFrame"))
st.setupPartyBuffTooltip(rawget(_G,"PartyMemberBuffTooltip"))
