-- Both clients, Blizzard_UIPanelTemplates/Shared/UIPanelSpellButtonFrame.lua.
local st,installed,era=...
if not rawget(_G,"UIPanelSpellButtonFrameMixin") then return end
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for k,fn in pairs(methods) do
        local path=name.."."..k
        if st.generated[path] and t[k]==st.generated[path] then
            t[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_panelspells.lua"
            installed[#installed+1]=path
        end
    end
end
local panel={}
local function anchor(f)
    local label,border=f.Label,f.Button.Border
    if f.spellButtonJustifyLeft then
        label:SetPoint("LEFT",border,"RIGHT",f.textPadLeft,0)
        label:SetPoint("RIGHT",-f.textPadRight,0)
    else
        label:SetPoint("LEFT",f.textPadLeft,0)
        label:SetPoint("RIGHT",border,"LEFT",-f.textPadRight,0)
    end
end
function panel:OnLoad()
    self.events={"SPELL_UPDATE_COOLDOWN","SPELLS_CHANGED"}
    local b,h=self.Button,self:GetHeight()
    b:SetSize(h,h)
    if self.buttonBorderAtlas then
        local size=self.buttonBorderAtlasSize
        b.Border:SetTexCoord(0,1,0,1)
        if size then b.Border:SetSize(size,size) end
        b.Border:SetAtlas(self.buttonBorderAtlas,not size)
    end
    for _,key in ipairs({"Click","DragStart","Enter","Leave"}) do
        b:SetScript("On"..key,GenerateClosure(self["OnIcon"..key],self))
    end
    b.UpdateTooltip=GenerateClosure(self.UpdateTooltip,self)
    local side=self.spellButtonJustifyLeft and "LEFT" or "RIGHT"
    b:ClearAllPoints()
    b:SetPoint(side)
    self.Label:SetJustifyH(side)
    if not self.resizeToText then anchor(self) end
    self:UpdateDisplay()
end
function panel:OnShow()
    FrameUtil.RegisterFrameForEvents(self,self.events)
    self:UpdateCooldown()
    self:UpdateUsability()
end
function panel:OnHide() FrameUtil.UnregisterFrameForEvents(self,self.events) end
function panel:OnIconClick() CastSpellByID(self.spellID) end
function panel:OnIconDragStart() C_Spell.PickupSpell(self.spellID) end
function panel:OnIconEnter()
    GameTooltip:SetOwner(self.Button,self.tooltipAnchor)
    self:UpdateTooltip()
end
function panel:OnIconLeave() GameTooltip:Hide() end
function panel:SetSpellID(id) self.spellID=id;self:UpdateDisplay() end
function panel:UpdateDisplay()
    local info=self.spellID and C_Spell.GetSpellInfo(self.spellID)
    self.Button.Icon:SetTexture(info and info.iconID)
    self.Label:SetText(self.labelText or (info and info.name))
    if self.resizeToText then
        self.Label:ClearAllPoints()
        anchor(self)
        self:SetWidth(self.Label:GetWidth()+self.Button:GetWidth()+self.textPadLeft+self.textPadRight+1)
    end
    if self:IsShown() then
        self:UpdateCooldown()
        self:UpdateUsability()
    end
end
function panel:AddUsabilityUpdateEvent(event) table.insert(self.events,event) end
function panel:IsAvailable() return true end
function panel:IsLocked() return false end
function panel:UpdateUsability()
    local b,available=self.Button,self:IsAvailable()
    local locked=available and self:IsLocked()
    if available then b:SetButtonState("NORMAL",not not locked) end
    b.Icon:SetDesaturated(not available or not not locked)
    b.LockIcon:SetShown(not not locked)
    b.BlackCover:SetShown(not available or not not locked)
end
function panel:OnEvent(event)
    if event=="SPELL_UPDATE_COOLDOWN" then
        self:UpdateCooldown()
        if GameTooltip:GetOwner()==self.Button then self:UpdateTooltip() end
    else self:UpdateUsability() end
end
function panel:UpdateCooldown()
    local info=self.spellID and C_Spell.GetSpellCooldown(self.spellID)
    if info then CooldownFrame_Set(self.Button.Cooldown,info.startTime,info.duration,info.isEnabled)
    else CooldownFrame_Clear(self.Button.Cooldown) end
end
function panel:UpdateTooltip()
    GameTooltip:SetSpellByID(self.spellID)
    self:OnSetTooltip(GameTooltip)
    GameTooltip:Show()
end
function panel:OnSetTooltip() end
st.clientHooks=st.clientHooks or {}
st.clientHooks["UIPanelSpellButtonFrameMixin.OnSetTooltip"]=true
bind("UIPanelSpellButtonFrameMixin",panel)

-- Blizzard_SharedXML/ManagedLayoutFrame.lua. Zone buttons use the horizontal template.
local layout={}
function layout:OnLoad()
    if self.templateType then self:SetTemplate(self.frameType or "FRAME",self.templateType) end
end
function layout:SetTemplate(kind,template)
    if self.contentFramePool and self.contentFramePool:GetTemplate()~=template then
        error("Cannot change the template type once set",2)
    end
    self.contentFramePool=CreateFramePool(kind,self,template)
end
function layout:SetContents(rows)
    self.contentFramePool:ReleaseAll()
    for i,row in ipairs(rows) do
        local f=self.contentFramePool:Acquire()
        f:SetContent(row)
        f.layoutIndex=i
        f:Show()
    end
    self:MarkDirty()
end
function layout:EnumerateActive() return self.contentFramePool:EnumerateActive() end
bind("ManagedLayoutFrameMixin",layout)
bind("ContentFrameMixin",{SetContent=function() end})
st.clientHooks["ContentFrameMixin.SetContent"]=true
if era then return end

-- Blizzard_ObjectiveTracker/Blizzard_ScenarioObjectiveTracker.lua.
local scenario={}
function scenario:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(self.spellID)
end
scenario.OnClick=panel.OnIconClick
function scenario:SetSpell(info)
    self.spellID=info.spellID
    self.Icon:SetTexture(info.spellIcon)
    self:UpdateCooldown()
end
function scenario:UpdateCooldown()
    local info=C_Spell.GetSpellCooldown(self.spellID)
    if not info then return end
    CooldownFrame_Set(self.Cooldown,info.startTime,info.duration,info.isEnabled)
    local factor=info.duration>0 and not info.isEnabled and .4 or 1
    self.Icon:SetVertexColor(factor,factor,factor)
end
bind("ScenarioSpellButtonMixin",scenario)

-- Blizzard_ZoneAbility/ZoneAbility.lua. The native icon lookup is nullable.
-- Only return an explicit map fixture icon, which may differ from a spell's texture.
bind("C_ZoneAbility",{GetZoneAbilityIcon=function(id)
    for _,row in ipairs(C_ZoneAbility.GetActiveAbilities()) do
        if row.spellID==id then return row.iconID end
    end
    return nil
end})
local button,zone,updater={},{},{}
local events={"SPELL_UPDATE_COOLDOWN","SPELL_UPDATE_USABLE","SPELL_UPDATE_CHARGES"}
function button:OnLoad() self:RegisterForDrag("LeftButton") end
function button:OnShow() FrameUtil.RegisterFrameForEvents(self,events) end
function button:OnHide() FrameUtil.UnregisterFrameForEvents(self,events) end
function button:OnEvent() self:Refresh() end
function button:OnEnter()
    GameTooltip:SetOwner(self)
    GameTooltip:SetSpellByID(self:GetOverrideSpellID())
end
button.OnLeave=panel.OnIconLeave
function button:OnClick() CastSpellByID(self:GetSpellID(),nil,true) end
function button:OnDragStart()
    C_Spell.PickupSpell(self:GetSpellID())
    SetCVarBitfield("closedExtraAbiltyTutorials",self.zoneAbilityInfo.zoneAbilityID,true)
    HelpTip:HideAll(ZoneAbilityFrame)
end
function button:Refresh()
    local id=self:GetOverrideSpellID()
    local charges=C_Spell.GetSpellCharges(id)
    local cooldown=C_Spell.GetSpellCooldown(id)
    local count=C_Spell.GetSpellCastCount(id)
    self.Icon:SetTexture(C_ZoneAbility.GetZoneAbilityIcon(id))
    self.Count:SetText(charges and charges.currentCharges or (count>0 and count or ""))
    if cooldown then ActionButton_ApplyCooldown(self.Cooldown,cooldown,self.ChargeCooldown,charges) end
end
function button:CheckForTutorial() self:GetParent():GetParent():CheckShowZoneAbilityTutorial(self) end
function button:SetSpellID(id) self.spellID=id;self:Refresh() end
function button:GetSpellID() return self.spellID end
function button:GetOverrideSpellID()
    local id=self:GetSpellID()
    return C_SpellBook.FindSpellOverrideByID(id) or id
end
function button:SetContent(info)
    self.zoneAbilityInfo=info
    self:SetSpellID(info.spellID)
    self:CheckForTutorial()
end
function button:HasAction() return true end
function button:GetActionButtonInfo() return {id=self:GetOverrideSpellID()} end
bind("ZoneAbilityFrameSpellButtonMixin",button)

function updater:AddDirtyFrame(f)
    self.dirtyFrames=self.dirtyFrames or {}
    self.dirtyFrames[f]=true
    if not self.isDirty then
        self.isDirty=true
        C_Timer.After(0,function() self:Clean() end)
    end
end
function updater:Clean()
    for f in pairs(self.dirtyFrames) do f:UpdateDisplayedZoneAbilities() end
    self.dirtyFrames,self.isDirty={},false
end
bind("ZoneAbilityFrameUpdater",updater)
function zone:OnLoad()
    self:RegisterUnitEvent("UNIT_AURA","player")
    for _,key in ipairs({"SPELLS_CHANGED","ACTIONBAR_SLOT_CHANGED","UNIT_ENTERED_VEHICLE","UNIT_EXITED_VEHICLE","VARIABLES_LOADED"}) do
        self:RegisterEvent(key)
    end
    EventRegistry:RegisterCallback("ActionBarShownSettingUpdated",self.MarkDirty,self)
    self.variablesLoaded=false
    self.SpellButtonContainer:SetTemplate("Button","ZoneAbilityFrameSpellButtonTemplate")
    self:UpdateDisplayedZoneAbilities()
end
function zone:OnEvent(event)
    if event=="VARIABLES_LOADED" then self:SetVariablesLoaded() end
    self:MarkDirty()
end
function zone:SetVariablesLoaded()
    self:UnregisterEvent("VARIABLES_LOADED")
    self.variablesLoaded=true
    self:CheckForTutorial()
end
function zone:MarkDirty() ZoneAbilityFrameUpdater:AddDirtyFrame(self) end
local soundKits={}
for _,name in ipairs({"bastion","revendreth","ardenweald","maldraxxus"}) do
    soundKits[name.."-zone-ability"]="UI_9_0_COVENANT_ABILITY_ABILITY_BUTTON_PLACED_"..name:upper()
end
local function includes(rows,id)
    for _,r in ipairs(rows or {}) do if r.spellID==id then return true end end
    return false
end
function zone:UpdateDisplayedZoneAbilities()
    local skip=PlayerIsTimerunning() and C_ActionBar.HasVehicleActionBar()
    local rows=skip and {} or C_ZoneAbility.GetActiveAbilities()
    table.sort(rows,function(a,b) return a.uiPriority<b.uiPriority end)
    local visible,pinned,kit={},{},nil
    for _,row in ipairs(rows) do
        local id=row.spellID
        local key=soundKits[row.textureKit]
        if key then
            row.placedSoundEffect=SOUNDKIT[key]
            row.shownSoundEffect=SOUNDKIT.UI_9_0_COVENANT_ABILITY_ABILITY_BUTTON_APPEARS
        end
        pinned[id]=ActionButtonUtil.IsSpellOnAnyActiveMkbActionBar(id,true,true)
        if not pinned[id] and (#visible==0 or row.textureKit==kit) then
            visible[#visible+1]=row
            kit=row.textureKit
            if not kit then break end
        end
    end
    local previous=self.previousZoneAbilities
    for _,row in ipairs(previous or {}) do
        if row.placedSoundEffect and pinned[row.spellID] and not includes(visible,row.spellID) then PlaySound(row.placedSoundEffect) end
    end
    for _,row in ipairs(visible) do
        if row.shownSoundEffect and not includes(previous,row.spellID) then PlaySound(row.shownSoundEffect) end
    end
    if previous and tCompare(previous,visible,3) then return end
    HelpTip:HideAll(ZoneAbilityFrame)
    self.previousZoneAbilities=visible
    if #visible==0 then ExtraAbilityContainer:RemoveFrame(self,ZoneAbilityFramePriority);return end
    ExtraAbilityContainer:AddFrame(self,ZoneAbilityFramePriority)
    self.SpellButtonContainer:SetContents(visible)
    if not kit then self.Style:SetAtlas("revendreth-zone-ability",true)
    elseif #visible>1 and C_Texture.GetAtlasInfo(kit.."-"..#visible) then self.Style:SetAtlas(kit.."-"..#visible,true)
    elseif C_Texture.GetAtlasInfo(kit) then self.Style:SetAtlas(kit,true)
    else self.Style:SetTexture(kit) end
end
function zone:CheckForTutorial()
    for b in self.SpellButtonContainer:EnumerateActive() do b:CheckForTutorial() end
end
function zone:CanShowTutorial(row)
    return self.variablesLoaded and not HelpTip:IsShowingAny(self)
        and not GetCVarBitfield("closedExtraAbiltyTutorials",row.zoneAbilityID) and row.tutorialText
end
function zone:CheckShowZoneAbilityTutorial(b)
    local row=b.zoneAbilityInfo
    if not self:CanShowTutorial(row) then return end
    HelpTip:Show(self,{text=row.tutorialText,buttonStyle=HelpTip.ButtonStyle.Close,cvarBitfield="closedExtraAbiltyTutorials",
        onAcknowledgeCallback=function() self:CheckForTutorial() end,bitfieldFlag=row.zoneAbilityID,
        targetPoint=HelpTip.Point.TopEdgeCenter,offsetY=20},b)
end
bind("ZoneAbilityFrameMixin",zone)
