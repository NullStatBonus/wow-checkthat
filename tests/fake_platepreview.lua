-- Level 9. Blizzard_SettingsDefinitions_Frame/Nameplates.lua and Nameplates.xml.
local st,installed,era=...
local mixin=rawget(_G,"NamePlatePreviewMixin")
if not mixin then return end
local preview,icons={}
local function overrideName(frame)
    frame.name:SetText(UNIT_NAMEPLATES_TARGET_NAME_PREVIEW)
    frame.name:SetShown(not frame:IsSimplified())
    if not era and frame.colorNameWithClassColor then
        local _,class=UnitClass(frame.unit)
        local color=class and RAID_CLASS_COLORS[class]
        if color then frame.name:SetVertexColor(color.r,color.g,color.b) end
    elseif GetCVarNumberOrDefault("nameplateStyle")==Enum.NamePlateStyle.Legacy then
        frame.name:SetVertexColor(1,0,0)
    else
        frame.name:SetVertexColor(1,1,1)
    end
    return true
end
function preview:OnShow()
    local driver=NamePlateDriverFrame
    if not driver or self.UnitFrame then return end
    self.explicitUnitToken,self.explicitEnemyFrameOptions="player",true
    local token=NamePlateConstants.PREVIEW_UNIT_TOKEN
    driver:RegisterScriptNamePlate(self,token)
    driver:OnEvent("NAME_PLATE_CREATED",self)
    driver:OnEvent("NAME_PLATE_UNIT_ADDED",token)
    self.UnitFrame.UpdateNameOverride=overrideName
    driver:UpdateNamePlateOptions()
    icons=icons or CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.Spellbook,true)
    self.previewIconTexture=icons:GetRandomIcon()
    local auras=self.UnitFrame.AurasFrame
    auras.explicitAurasFrameShown,auras.explicitPlayerAurasSetting=true,false
    auras:SetActive(false)
    local list=TableUtil.CreatePriorityTable(AuraUtil.DefaultAuraCompare,TableUtil.Constants.AssociativePriorityTable)
    auras.explicitAuraList=list
    for i=1,6 do
        list[i]={auraInstanceID=i,sourceUnit="player",applications=1,expirationTime=0,duration=10,icon=icons:GetRandomIcon()}
    end
    auras:RefreshExplicitAuras()
    self:UpdatePreviewText()
end
function preview:OnHide()
    if not self.UnitFrame then return end
    self:HidePreviewNamePlateCastBar()
    self.explicitUnitToken,self.explicitEnemyFrameOptions=nil,nil
    self.UnitFrame:SetExplicitValues({})
    self.UnitFrame.AurasFrame.explicitAuraList=nil
    self.UnitFrame.UpdateNameOverride=nil
    local token=NamePlateConstants.PREVIEW_UNIT_TOKEN
    NamePlateDriverFrame:OnEvent("NAME_PLATE_UNIT_REMOVED",token)
    NamePlateDriverFrame:UnregisterScriptNamePlate(token)
end
function preview:ShowPreviewNamePlateCastBar()
    if not self.UnitFrame then return end
    self.UnitFrame.CastBarsContainer.castBar:SimulateCast({
        barType="standard",iconTexture=self.previewIconTexture,spellName=UNIT_NAMEPLATES_SPELL_NAME_PREVIEW,
        targetName=UNIT_NAMEPLATES_TARGET_NAME_PREVIEW,isImportantSpell=true,isSpellTarget=true,castTime=3,
    })
end
function preview:HidePreviewNamePlateCastBar()
    if self.UnitFrame then self.UnitFrame.CastBarsContainer.castBar:UpdateShownState(false) end
end
function preview:GetPreviewText()
    local f=self.UnitFrame
    if not f then return PREVIEW end
    if f:IsPlayer() then
        return f:IsFriend() and UNIT_NAMEPLATES_PREVIEW_FRIENDLY_PLAYER or UNIT_NAMEPLATES_PREVIEW_ENEMY_PLAYER
    end
    return f:IsFriend() and UNIT_NAMEPLATES_PREVIEW_FRIENDLY_NPC or UNIT_NAMEPLATES_PREVIEW_ENEMY_NPC
end
function preview:GetPreview()
    local parent=self:GetParent()
    return parent and parent.Preview
end
function preview:UpdatePreviewText()
    local label=self:GetPreview()
    if label then label:SetText(self:GetPreviewText()) end
end
function preview:SetExplicitValues(values)
    self.UnitFrame:SetExplicitValues(values)
    self:UpdatePreviewText()
end
function preview:OnNamePlateInfoChanged() self:SetExplicitValues({classification="elite"}) end
function preview:OnNamePlateThreatDisplayChanged()
    self:SetExplicitValues({isPlayer=false,isFriend=false,threatSituation=3,aggroFlash=true})
end
function preview:ToggleEnemyNPCAuraDisplay() self:SetExplicitValues({isPlayer=false,isFriend=false}) end
function preview:ToggleEnemyPlayerAuraDisplay() self:SetExplicitValues({isPlayer=true,isFriend=false}) end
function preview:ToggleFriendlyPlayerAuraDisplay() self:SetExplicitValues({isPlayer=true,isFriend=true}) end
function preview:ToggleSimplifiedType(kind)
    local types=Enum.NamePlateSimplifiedType
    local values={}
    if kind==types.Minion then values={isMinion=true,isPlayer=false,isFriend=false}
    elseif kind==types.MinusMob then values={isMinusMob=true,isPlayer=false,isFriend=false}
    elseif kind==types.FriendlyPlayer then values={isPlayer=true,isFriend=true}
    elseif kind==types.FriendlyNpc then values={isPlayer=false,isFriend=true} end
    self:SetExplicitValues(values)
end
for key,fn in pairs(preview) do
    local path="NamePlatePreviewMixin."..key
    if st.generated[path] and mixin[key]==st.generated[path] then
        installed[#installed+1]=path
        mixin[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_platepreview.lua"
    end
end
