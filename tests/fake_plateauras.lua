-- Blizzard_NamePlates/Blizzard_NamePlateAuras.lua (Era and Forever).
local st,installed,era=...
local k,item,m=NamePlateConstants,{},{}
if not NamePlateAurasMixin or not NamePlateAuraItemMixin or not k then return end
function item:OnLoad()
    self:SetSize(k.AURA_ITEM_HEIGHT,k.AURA_ITEM_HEIGHT)
    self.Cooldown:SetUseAuraDisplayTime(self.useAuraDisplayTime)
end
function item:SetAura(aura)
    if era then self.auraInstanceID,self.isBuff=aura.auraInstanceID,aura.isHelpful end
    self.spellID=aura.spellId
    self.Icon:SetTexture(aura.icon)
    local count=self.CountFrame.Count
    if aura.applications>1 then count:SetText(aura.applications); count:Show() else count:Hide() end
    CooldownFrame_Set(self.Cooldown,aura.expirationTime-aura.duration,aura.duration,aura.duration>0,true)
    self.Cooldown:SetHideCountdownNumbers(aura.duration>60)
end
if era then
    function item:SetUnit(unit) self.unitToken=unit end
    function item:OnEnter()
        local tip=GetAppropriateTooltip()
        GameTooltip_SetDefaultAnchor(tip,self)
        self:RefreshTooltip()
        tip:Show()
    end
    function item:OnLeave() GetAppropriateTooltip():Hide() end
    function item:RefreshTooltip()
        local tip=GetAppropriateTooltip()
        if self.auraInstanceID then tip:SetUnitAuraByAuraInstanceID(self.unitToken,self.auraInstanceID)
        elseif self.spellID then tip:SetSpellByID(self.spellID,false) end
    end
    function item:UpdateTooltip() if GameTooltip:IsOwned(self) then self:RefreshTooltip() end end
end
function m:OnLoad()
    self.auraItemFramePool=CreateFramePool("FRAME",self,"NameplateAuraItemTemplate",function(pool,frame)
        Pool_HideAndClearAnchors(pool,frame)
        frame.layoutIndex=nil
        frame:SetParent(nil)
    end)
    local filters=AuraUtil.AuraFilters
    self.debuffFilterString=AuraUtil.CreateFilterString(filters.Harmful,filters.IncludeNameplateOnly)
    self.buffFilterString=AuraUtil.CreateFilterString(filters.Helpful,filters.IncludeNameplateOnly)
end
function m:OnEvent(event)
    if event=="LOSS_OF_CONTROL_UPDATE" or event=="LOSS_OF_CONTROL_ADDED" then self:RefreshLossOfControl() end
end
local function onCVar(self,name)
    if name==k.AURA_SCALE_CVAR then self:UpdateAuraScale()
    elseif name==k.SHOW_ALL_PERSONAL_AURAS_CVAR then self:RefreshAuras()
    elseif name==k.ENEMY_NPC_AURA_DISPLAY_CVAR or name==k.ENEMY_PLAYER_AURA_DISPLAY_CVAR
        or name==k.FRIENDLY_PLAYER_AURA_DISPLAY_CVAR or name==k.SHOW_DEBUFFS_ON_FRIENDLY_CVAR then
        self:UpdateShownState()
    end
end
function m:SetUnit(unit)
    self.unitToken=unit
    self:UpdateShownState()
    if unit then
        EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE",onCVar,self)
        self:RefreshAuras()
        self:RefreshLossOfControl()
        self:UpdateAuraScale()
        self:RegisterUnitEvent("LOSS_OF_CONTROL_UPDATE",unit)
        self:RegisterUnitEvent("LOSS_OF_CONTROL_ADDED",unit)
    else
        EventRegistry:UnregisterFrameEventAndCallback("CVAR_UPDATE",self)
        self:UnregisterEvent("LOSS_OF_CONTROL_UPDATE")
        self:UnregisterEvent("LOSS_OF_CONTROL_ADDED")
    end
end
function m:SetActive(value) self.isActive=value end
function m:IsPlayer() return self.isPlayer==true end
function m:IsFriend() return self.isFriend==true end
function m:IsSimplified() return self.isSimplified end
function m:SetIsPlayer(value) self.isPlayer=value; self:UpdateShownState() end
function m:SetIsSimplified(value) self.isSimplified=value; self:UpdateShownState() end
function m:SetIsFriend(value)
    self.isFriend=value
    self:UpdateShownState()
    if self.unitToken then self:RefreshAuras() end
end
if not era then
    function m:IsAuraCrowdControl(aura)
        return C_Spell.IsSpellCrowdControl(aura.spellId) or not not aura.nameplateShowAll
    end
end
function m:AddAura(aura,checkFilters)
    local id=aura.auraInstanceID
    if aura.isHarmful==false then
        if not self:IsFriend() and aura.isStealable==false and C_Spell.IsSpellImportant(aura.spellId)==false then return false end
        self.buffList[id]=aura
    elseif (era and C_Spell.IsSpellCrowdControl(aura.spellId)) or (not era and self:IsAuraCrowdControl(aura)) then
        self.crowdControlList[id]=aura
    else
        if checkFilters and C_UnitAuras.IsAuraFilteredOutByInstanceID(self.unitToken,id,self.debuffFilterString) then return false end
        if not aura.nameplateShowPersonal and not GetCVarBool(k.SHOW_ALL_PERSONAL_AURAS_CVAR) then return false end
        self.debuffList[id]=aura
    end
    return true
end
local function find(self,id)
    if self.buffList[id] then return self.buffList end
    if self.debuffList[id] then return self.debuffList end
    if self.crowdControlList[id] then return self.crowdControlList end
end
function m:UpdateAura(id)
    local list=find(self,id)
    if not list then return false end
    list[id]=C_UnitAuras.GetAuraDataByAuraInstanceID(self.unitToken,id)
    return true
end
function m:RemoveAura(id)
    local list=find(self,id)
    if not list then return false end
    list[id]=nil
    return true
end
local function buffCompare(a,b)
    local x=a.spellId~=nil and C_Spell.IsSpellImportant(a.spellId)
    local y=b.spellId~=nil and C_Spell.IsSpellImportant(b.spellId)
    if x~=y then return x end
    return a.auraInstanceID<b.auraInstanceID
end
function m:ParseAllAuras()
    if self.buffList then
        self.buffList:Clear()
        self.debuffList:Clear()
        self.crowdControlList:Clear()
    else
        local assoc=TableUtil.Constants.AssociativePriorityTable
        self.buffList=TableUtil.CreatePriorityTable(era and buffCompare or AuraUtil.ImportantOnlyAuraCompare,assoc)
        self.debuffList=TableUtil.CreatePriorityTable(AuraUtil.DefaultAuraCompare,assoc)
        self.crowdControlList=TableUtil.CreatePriorityTable(AuraUtil.DefaultAuraCompare,assoc)
    end
    for _,filter in ipairs({self.debuffFilterString,self.buffFilterString}) do
        for _,aura in ipairs(C_UnitAuras.GetUnitAuras(self.unitToken,filter,nil)) do self:AddAura(aura,false) end
    end
end
function m:RefreshList(frame,list)
    if not frame:IsShown() then return end
    local index=1
    list:Iterate(function(_,aura)
        if frame.requireSourceIsLocalPlayer then
            local source=aura.sourceUnit
            if not source or not (UnitIsUnit("player",source) or not era and UnitIsUnit("pet",source)) then return false end
        end
        local row=self.auraItemFramePool:Acquire()
        row.layoutIndex=index
        row:SetAura(aura)
        row:SetScale(self.auraItemScale)
        if era then row:SetUnit(self.unitToken) end
        row:SetParent(frame)
        row:Show()
        index=index+1
        return index>frame.maxAuraItemsDisplayed
    end)
    if frame.needsFixedHeight then frame.fixedHeight=(self.auraItemScale or 1)*k.AURA_ITEM_HEIGHT end
    frame:Layout()
end
function m:GetLossOfControlAura()
    if self.explicitAuraList and self.explicitAuraList:Size()>0 then return self.explicitAuraList:GetTop() end
    local loss=C_LossOfControl.GetActiveLossOfControlDataByUnit(self.unitToken,Constants.LossOfControlConsts.LOSS_OF_CONTROL_ACTIVE_INDEX)
    if loss and loss.auraInstanceID then return C_UnitAuras.GetAuraDataByAuraInstanceID(self.unitToken,loss.auraInstanceID) end
end
function m:RefreshLossOfControl()
    if not self.LossOfControlFrame:IsShown() then return end
    local row,aura=self.LossOfControlFrame.AuraItemFrame,self:GetLossOfControlAura()
    if not aura then row:Hide(); return end
    self.LossOfControlFrame:SetScale(self.auraItemScale)
    row:SetAura(aura)
    if era then row:SetUnit(self.unitToken) end
    row:Show()
end
local function redraw(self,explicit)
    self.auraItemFramePool:ReleaseAll()
    self:RefreshList(self.DebuffListFrame,explicit or self.debuffList)
    self:RefreshList(self.BuffListFrame,explicit or self.buffList)
    self:RefreshList(self.CrowdControlListFrame,explicit or self.crowdControlList)
end
function m:RefreshAuras(info)
    if self.isActive==false then return end
    self.DebuffListFrame.requireSourceIsLocalPlayer=not self:IsFriend()
    self.BuffListFrame.requireSourceIsLocalPlayer=self:IsFriend()
    local changed=false
    if not info or info.isFullUpdate or not self.buffList then
        self:ParseAllAuras()
        changed=true
    else
        for _,aura in ipairs(info.addedAuras or {}) do changed=self:AddAura(aura,true) or changed end
        for _,id in ipairs(info.updatedAuraInstanceIDs or {}) do changed=self:UpdateAura(id) or changed end
        for _,id in ipairs(info.removedAuraInstanceIDs or {}) do changed=self:RemoveAura(id) or changed end
    end
    if changed then redraw(self) end
end
function m:RefreshExplicitAuras()
    if not self.explicitAuraList then return end
    redraw(self,self.explicitAuraList)
    self:RefreshLossOfControl()
end
function m:SetExplicitValues() self:RefreshExplicitAuras() end
function m:ShouldBeShown()
    return self.unitToken~=nil and not self:IsShowOnlyName() and not self:IsSimplified() and not self:IsWidgetsOnlyMode()
end
local function display(self,cvar,flags)
    local function show(key) return flags[key]~=nil and C_CVar.GetCVarBitfield(cvar,flags[key]) end
    self.BuffListFrame:SetShown(show("Buffs"))
    self.DebuffListFrame:SetShown(show("Debuffs"))
    self.CrowdControlListFrame:SetShown(show("CrowdControl"))
    self.LossOfControlFrame:SetShown(show("LossOfControl"))
end
function m:UpdateEnemyNpcAuraFrames() display(self,k.ENEMY_NPC_AURA_DISPLAY_CVAR,Enum.NamePlateEnemyNpcAuraDisplay) end
function m:UpdateEnemyPlayerAuraFrames() display(self,k.ENEMY_PLAYER_AURA_DISPLAY_CVAR,Enum.NamePlateEnemyPlayerAuraDisplay) end
function m:UpdateFriendPlayerAuraFrames() display(self,k.FRIENDLY_PLAYER_AURA_DISPLAY_CVAR,Enum.NamePlateFriendlyPlayerAuraDisplay) end
function m:UpdateFriendNpcAuraFrames()
    self.BuffListFrame:Hide()
    self.DebuffListFrame:SetShown(GetCVarBool(k.SHOW_DEBUFFS_ON_FRIENDLY_CVAR))
    self.CrowdControlListFrame:Hide()
    self.LossOfControlFrame:Hide()
end
function m:UpdateShownState()
    local show=self:ShouldBeShown()
    self:SetShown(show)
    if not show then return end
    if self:IsPlayer() then
        if self:IsFriend() then self:UpdateFriendPlayerAuraFrames() else self:UpdateEnemyPlayerAuraFrames() end
    elseif self:IsFriend() then self:UpdateFriendNpcAuraFrames()
    else self:UpdateEnemyNpcAuraFrames() end
end
function m:UpdateScale(data) self.scaleFromSize=data.aura; self:UpdateAuraScale() end
function m:GetScaleFromSize() return self.scaleFromSize or 1 end
function m:UpdateAuraScale()
    local factor=tonumber(GetCVar(k.AURA_SCALE_CVAR)) or tonumber(GetCVarDefault(k.AURA_SCALE_CVAR))
    local scale=factor*self:GetScaleFromSize()
    if scale==self.auraItemScale then return end
    self.auraItemScale=scale
    self.DebuffListFrame.stride=factor<=.71 and 12 or factor<=.81 and 10 or factor<=.91 and 9
        or factor<=1.01 and 8 or factor<=1.21 and 7 or 6
    if self:IsShown() then
        if self.explicitAuraList then self:RefreshExplicitAuras()
        else self:RefreshAuras(); self:RefreshLossOfControl() end
    end
end
-- The isolated source CVar registry does not see live values or CVAR_UPDATE.
local live={SetUnit=true,AddAura=true,UpdateEnemyNpcAuraFrames=true,UpdateEnemyPlayerAuraFrames=true,
    UpdateFriendNpcAuraFrames=true,UpdateFriendPlayerAuraFrames=true,UpdateAuraScale=true,
    RefreshList=true,RefreshExplicitAuras=true}
local function bind(name,methods)
    for key,fn in pairs(methods) do
        local path=name.."."..key
        local t=_G[name]
        if st.generated[path] and t[key]==st.generated[path] or live[key] and st.installedFrom[path]=="blizzard-ui" and methods==m then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_plateauras.lua"
            installed[#installed+1]=path
        end
    end
end
bind("NamePlateAuraItemMixin",item)
bind("NamePlateAurasMixin",m)
