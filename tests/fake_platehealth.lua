-- Blizzard_NamePlates/Blizzard_NamePlateHealthBar.lua is shared by both tracks.
local st,installed=...
local bar=NamePlateHealthBarMixin
if not bar or not NamePlateConstants then return end
local info,flags=NamePlateConstants.INFO_DISPLAY_CVAR,Enum.NamePlateInfoDisplay
local m={}
local function onCVar(self,name)
    if name==info then self:OnInfoDisplayCVarChanged() end
end
function m:OnLoad()
    self:EnableMouse(false)
    self:InitializeTextStatusBar()
    self.disableMaxValue,self.controlsShownState=true,false
    self:SetBarText(self.Text,self.RightText,self.LeftText)
    self.capNumericDisplay,self.shouldUseSelectedBorder=true,true
    self:UpdateTextDisplay()
    EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE",onCVar,self)
end
function m:OnInfoDisplayCVarChanged() self:UpdateTextDisplay() end
function m:SetUnit(unit)
    self.isGameObject=unit~=nil and UnitIsGameObject(unit)
    self:UpdateShownState()
end
function m:IsGameObject() return self.isGameObject==true end
function m:SetUnitNameFontString(name)
    self.unitNameFontString=name
    local function refresh() self:UpdateTextDisplay() end
    name:SetScript("OnShow",refresh)
    name:SetScript("OnHide",refresh)
end
function m:ShouldTextBeShown()
    if self:IsSimplified() and not self:IsTarget() then return false end
    return not self.unitNameFontString or self.unitNameFontString:IsShown()
end
function m:UpdateTextDisplay()
    local show=self:ShouldTextBeShown()
    self.showPercentage=show and C_CVar.GetCVarBitfield(info,flags.CurrentHealthPercent)
    self.showNumeric=show and C_CVar.GetCVarBitfield(info,flags.CurrentHealthValue)
    self.forceShow=self.showPercentage==true or self.showNumeric==true
    self:UpdateTextString()
end
function m:UpdateSelectionBorder()
    if not self:ShouldUseSelectedBorder() then
        self.selectedBorder:Hide()
        self.deselectedOverlay:Hide()
        return
    end
    local target,focus=self:IsTarget(),self:IsFocus()
    self.selectedBorder:SetShown(target or focus)
    local color
    if target then color=NAMEPLATE_BORDER_TARGET_COLOR
    elseif focus then color=NAMEPLATE_BORDER_FOCUS_TARGET_COLOR end
    if color then self.selectedBorder:SetVertexColor(color.r,color.g,color.b) end
    self.deselectedOverlay:SetShown(not target and not focus)
end
function m:IsPlayer() return self.isPlayer==true end
function m:SetIsPlayer(value) self.isPlayer=value; self:UpdateShownState() end
function m:IsSimplified() return self.isSimplified end
function m:SetIsSimplified(value) self.isSimplified=value; self:UpdateTextDisplay() end
function m:IsTarget() return self.isTarget end
function m:SetIsTarget(value)
    self.isTarget=value
    self:UpdateTextDisplay()
    self:UpdateSelectionBorder()
end
function m:IsFocus() return self.isFocus end
function m:SetIsFocus(value) self.isFocus=value; self:UpdateSelectionBorder() end
function m:ShouldUseSelectedBorder() return self.shouldUseSelectedBorder end
function m:SetShouldUseSelectedBorder(value) self.shouldUseSelectedBorder=value end
function m:ShouldBeShown()
    return not self:IsShowOnlyName() and not self:IsWidgetsOnlyMode() and not self:IsGameObject()
end
function m:UpdateShownState() self:SetShown(self:ShouldBeShown()) end

-- Source initialization registers against an isolated CVar registry. Use the live event path.
local live={OnLoad=true,UpdateTextDisplay=true}
for key,fn in pairs(TextStatusBarMixin) do
    if st.installedFrom["TextStatusBarMixin."..key]=="fake_status.lua" and not m[key] then m[key]=fn end
end
for key,fn in pairs(m) do
    local path="NamePlateHealthBarMixin."..key
    if st.generated[path] and bar[key]==st.generated[path] or live[key] and st.installedFrom[path]=="blizzard-ui" then
        bar[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_platehealth.lua"
        installed[#installed+1]=path
    end
end
