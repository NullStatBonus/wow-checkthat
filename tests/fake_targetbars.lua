-- Forever Blizzard_GamepadActionBars/TargetActionBars. Callbacks require explicit input.
local st,installed,era=...
if era then return end
local common,friendly,hostile,shortcuts={},{},{},{}
local directions={"Left","Top","Right","Bottom"}
local slots={}
for _,side in ipairs({"Dpad","Face"}) do
    for _,dir in ipairs(directions) do
        local slot=side..dir
        local field=side:lower()..dir.."Button"
        slots[#slots+1]=slot
        common["Reset"..slot]=function() end
        common["SetUp"..slot]=function(self) self:SetButtonEnabled(self[field],false) end
        local function reset(self)
            self[field]:SetAttribute("type","action")
            self[field]:SetAttribute("unit",nil)
        end
        if side=="Dpad" or dir~="Top" then friendly["Reset"..slot]=reset end
        if slot=="FaceRight" then hostile.ResetFaceRight=reset end
        if slot=="FaceBottom" then shortcuts.ResetFaceBottom=reset end
    end
end
function common:SetButtonEnabled(b,enabled)
    b:SetEnabled(enabled)
    b:SetAlpha(enabled and 1 or 0.3)
end
function common:SetActionButtonReferences(left,right)
    for i,dir in ipairs(directions) do
        self["dpad"..dir.."Button"]=left["ActionButton"..i]
        self["face"..dir.."Button"]=right["ActionButton"..i]
    end
    self.dpadButtons,self.faceButtons=left.actionButtons,right.actionButtons
end
function common:ShouldSwapLeftAndRightButtons()
    return self.swapLeftAndRightCvar and CVarCallbackRegistry:GetCVarValueBool(self.swapLeftAndRightCvar)
end
function common:SetUpActionButtons()
    local left,right=self.Left,self.Right
    if self:ShouldSwapLeftAndRightButtons() then left,right=right,left end
    for _,slot in ipairs(slots) do self["Reset"..slot](self) end
    for _,b in ipairs(self.actionButtons) do
        self:SetButtonEnabled(b,true)
        b:SetScript("OnClick",SecureActionButton_OnClick)
        b.SpecialActionIcon:Hide()
        b.IconOverlay:Hide()
    end
    self:SetActionButtonReferences(left,right)
    for _,slot in ipairs(slots) do self["SetUp"..slot](self) end
end
function common:PostVariableSetUp() self:SetUpActionButtons() end
local function loadBar(self)
    GamepadActionBarMixin.OnLoad(self)
    if self.swapLeftAndRightCvar then
        CVarCallbackRegistry:SetCVarCachable(self.swapLeftAndRightCvar)
        CVarCallbackRegistry:RegisterCallback(self.swapLeftAndRightCvar,self.SetUpActionButtons,self)
    end
    for _,b in ipairs(self.actionButtons) do
        b:SetAttribute("action",0)
        b:SetID(0)
        b:UpdateAction()
        b:RegisterForClicks("AnyUp","AnyDown")
        C_ActionBar.UnregisterActionUIButton(b)
        local icon=b.SpecialActionIcon
        icon:SetDrawLayer("BACKGROUND",1)
        b.IconOverlay=b:CreateTexture()
        b.IconOverlay:SetAllPoints(icon)
        b.IconOverlay:SetDrawLayer("BACKGROUND",2)
        for i=1,icon:GetNumMaskTextures() do b.IconOverlay:AddMaskTexture(icon:GetMaskTexture(i)) end
    end
    for _,side in ipairs({self.Left,self.Right}) do
        side.actionButtons={side.ActionButton1,side.ActionButton2,side.ActionButton3,side.ActionButton4}
    end
    self:SetActionButtonReferences(self.Left,self.Right)
    EventUtil.ContinueOnVariablesLoaded(function() self:PostVariableSetUp() end)
end
function common:RefreshActionBarVisibility()
    if self.isOverrideBarActive then GamepadActionBarMixin.RefreshActionBarVisibility(self) else self:Hide() end
end
function common:IsBarEmpty() return false end
function common:IsBarActivelyOverridingActionBar(b)
    return self~=b and self.isOverrideBarActive and b:GetParent()==self:GetParent()
end
function common:PageChangeHandler() end
local function move(icon,parent)
    if not icon then return end
    local point,_,relative,x,y=icon:GetPoint()
    icon:ClearAllPoints()
    icon:SetPoint(point,parent,relative,x,y)
    icon:SetParent(parent)
end
function common:ActivateOverrideBar()
    if self.isOverrideBarActive then return end
    self.isOverrideBarActive=true
    local base,owner=self:GetParent().Bar,self.pagingUnitOwner
    base:Hide()
    for _,bar in ipairs(owner.overrideBars) do
        if bar~=self and bar:IsBarActivelyOverridingActionBar(base) then bar:Hide() end
    end
    self:Show()
    owner:ActionBarModKeyDownStateCheck()
    owner.targetingBarsSharedState:FadeOutInactiveBars()
    move(base.modifierIcon,self)
end
function common:DeactivateOverrideBar()
    if not self.isOverrideBarActive then return end
    self.isOverrideBarActive=false
    self:Hide()
    local owner=self.pagingUnitOwner
    owner:ActionBarModKeyDownStateCheck()
    owner.targetingBarsSharedState:RestoreInactiveBars()
    local base=self:GetParent().Bar
    local restore=base
    for _,bar in ipairs(owner.overrideBars) do
        if bar~=self and bar:IsBarActivelyOverridingActionBar(base) then restore=bar break end
    end
    restore:Show()
    move(base.modifierIcon,restore)
end
function common:ActivateOrDeactivateOverrideBar(active)
    if active then self:ActivateOverrideBar() else self:DeactivateOverrideBar() end
end
local function handler(b,fn,both)
    b:SetScript("OnClick",function(_,_,down)
        GamepadTargetLogic:ConsumeModifier()
        if down or both then fn(down) end
    end)
end
local function target(b,unit)
    b:SetAttribute("type","target")
    b:SetAttribute("unit",unit)
    b:SetScript("OnClick",function(_,button,down)
        GamepadTargetLogic:ConsumeModifier()
        SecureActionButton_OnClick(b,button,down)
    end)
end
local function overlay(b,unit)
    b.IconOverlay:SetAtlas("gamepad-targeting-overlay")
    b.IconOverlay:Show()
    target(b,unit)
end
local function portrait(self,b,unit)
    local enabled=UnitExists(unit) and (unit~="targettarget" or not UnitIsUnit("player",unit)) or false
    if enabled then SetPortraitTexture(b.SpecialActionIcon,unit) end
    b.SpecialActionIcon:SetShown(enabled)
    self:SetButtonEnabled(b,enabled)
end
local function marker(self,nextIndex)
    local b=self.faceTopButton
    local function update()
        local index=nextIndex()
        SetRaidTargetIconTexture(b.SpecialActionIcon,index or GetRaidTargetIndex("target"))
        self:SetButtonEnabled(b,UnitExists("target") and not Kiosk.IsEnabled())
        b.IconOverlay:SetShown(not index)
    end
    b.playerTargetChangedOwner=EventRegistry:RegisterFrameEventAndCallback("PLAYER_TARGET_CHANGED",update)
    b.raidTargetUpdateOwner=EventRegistry:RegisterFrameEventAndCallback("RAID_TARGET_UPDATE",update)
    update()
    local icon=b.SpecialActionIcon
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT",6,-6)
    icon:SetPoint("BOTTOMRIGHT",-6,6)
    icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    icon:Show()
    b.IconOverlay:SetAtlas("gamepad-actionbar-circleslot-permabound")
    handler(b,function()
        if UnitExists("target") then
            SetRaidTarget("target",nextIndex() or 0)
            update()
        else UIErrorsFrame:AddExternalErrorMessage(ERR_GENERIC_NO_TARGET) end
    end)
end
local function listen(self)
    GamepadMode.RegisterTargetModifierStateChanged(self.OnTargetModifierStateChanged,self)
    GamepadMode.RegisterTargetModifierStateCancelled(self.OnTargetModifierStateCancelled,self)
end
for state,m in pairs({FRIENDLY=friendly,HOSTILE=hostile}) do
    function m:OnTargetModifierStateChanged(value)
        self:ActivateOrDeactivateOverrideBar(value==GamepadTargetingState[state])
    end
    function m:OnTargetModifierStateCancelled(value)
        if value==GamepadTargetingState[state] then self:DeactivateOverrideBar() end
    end
    function m:OnEvent(event,...)
        if self[event] then self[event](self,...) end
    end
    function m:PLAYER_TARGET_CHANGED() self:RefreshAssistButton() end
    function m:UNIT_TARGET(unit) if unit=="target" then self:RefreshAssistButton() end end
    function m:RefreshAssistButton() portrait(self,self.faceRightButton,"targettarget") end
    function m:SetUpFaceRight()
        self:RefreshAssistButton()
        overlay(self.faceRightButton,"targettarget")
    end
    function m:SetUpFaceTop()
        marker(self,state=="FRIENDLY" and GetNextFriendlyRaidTargetMarkerIndex or GetNextHostileRaidTargetMarkerIndex)
    end
    function m:ResetFaceTop()
        local b=self.faceTopButton
        if b.playerTargetChangedOwner then
            EventRegistry:UnregisterFrameEventAndCallback("PLAYER_TARGET_CHANGED",b.playerTargetChangedOwner)
            b.playerTargetChangedOwner=nil
        end
        if b.raidTargetUpdateOwner then
            EventRegistry:UnregisterFrameEventAndCallback("RAID_TARGET_UPDATE",b.raidTargetUpdateOwner)
            b.raidTargetUpdateOwner=nil
        end
        b.SpecialActionIcon:SetAllPoints()
        b.SpecialActionIcon:SetDesaturated(false)
    end
end
local function events(self,show,list)
    for event,units in pairs(list) do
        if not show then self:UnregisterEvent(event)
        elseif units==true then self:RegisterEvent(event)
        else self:RegisterUnitEvent(event,unpack(units)) end
    end
end
local groupEvents={GROUP_JOINED=true,GROUP_LEFT=true,GROUP_ROSTER_UPDATE=true,PLAYER_TARGET_CHANGED=true,
    UNIT_PET={"player"},UNIT_PORTRAIT_UPDATE={"player","pet","targettarget"},UNIT_TARGET={"target"}}
function friendly:OnLoad()
    self.swapLeftAndRightCvar="GamepadSwapFriendlyTargetActions"
    self.usePartyTargeting=C_CVar.GetCVarBool("GamepadUsePartyTargeting")
    loadBar(self)
    listen(self)
    CVarCallbackRegistry:RegisterCallback("GamepadUsePartyTargeting",function(_,value) self.usePartyTargeting=tonumber(value)~=0 end)
end
function friendly:OnShow()
    events(self,true,groupEvents)
    self:RefreshAssistButton()
    self:RefreshGroupTargeting()
    self:RefreshPlayerPortrait()
    self:RefreshPetButton()
    GamepadMainActionBarFrame:SetShoulderIcons("gamepad-targeting-friendly","gamepad-targeting-shortcuts")
end
function friendly:OnHide()
    events(self,false,groupEvents)
    if GroupTargeting:IsActive() then RaidTargetingFreeSelection:SetActive(false) end
    GamepadMainActionBarFrame:ResetShoulderIcons()
end
function friendly:GROUP_JOINED() self:RefreshGroupTargeting() end
friendly.GROUP_LEFT,friendly.GROUP_ROSTER_UPDATE=friendly.GROUP_JOINED,friendly.GROUP_JOINED
function friendly:UNIT_PORTRAIT_UPDATE(unit)
    if unit=="player" then self:RefreshPlayerPortrait()
    elseif unit=="pet" then self:RefreshPetButton()
    elseif unit=="targettarget" then self:RefreshAssistButton() end
end
function friendly:UNIT_PET(unit) if unit=="player" then self:RefreshPetButton() end end
function friendly:RefreshPlayerPortrait() SetPortraitTexture(self.faceBottomButton.SpecialActionIcon,"player") end
function friendly:RefreshPetButton() portrait(self,self.faceLeftButton,"pet") end
function friendly:SetUpFaceLeft()
    self:RefreshPetButton()
    overlay(self.faceLeftButton,"pet")
end
function friendly:SetUpFaceBottom()
    self:RefreshPlayerPortrait()
    self.faceBottomButton.SpecialActionIcon:Show()
    overlay(self.faceBottomButton,"player")
end
function friendly:RefreshGroupTargeting()
    for _,b in ipairs(self.dpadButtons) do
        b.SpecialActionIcon:Hide()
        b.IconOverlay:Hide()
    end
    local group=IsInGroup()
    local party=group and self.usePartyTargeting and not IsInRaid()
    if group and not party then
        for i,dir in ipairs({"Left","Up","Right","Down"}) do
            local b=self.dpadButtons[i]
            b.SpecialActionIcon:SetAtlas("gamepad-targeting-"..dir:lower())
            handler(b,GenerateClosure(SmartNavigation["Navigate"..dir],SmartNavigation),true)
            self:SetButtonEnabled(b,true)
            b.SpecialActionIcon:Show()
        end
        RaidTargetingFreeSelection:SetActive(true)
        return
    end
    for i,b in ipairs(self.dpadButtons) do
        if party then
            local unit="party"..((i+2)%4+1)
            target(b,unit)
            b.IconOverlay:Show()
            portrait(self,b,unit)
        else
            b:SetScript("OnClick",nil)
            self:SetButtonEnabled(b,false)
        end
    end
    if GroupTargeting:IsActive() then RaidTargetingFreeSelection:SetActive(false) end
end
local hostileEvents={PLAYER_EQUIPMENT_CHANGED=true,PLAYER_TARGET_CHANGED=true,SPELL_UPDATE_COOLDOWN=true,
    START_AUTOREPEAT_SPELL=true,STOP_AUTOREPEAT_SPELL=true,UNIT_TARGET={"target"}}
function hostile:OnLoad()
    self.swapLeftAndRightCvar="GamepadSwapHostileTargetActions"
    listen(self)
    loadBar(self)
end
function hostile:OnShow()
    events(self,true,hostileEvents)
    self:RefreshAssistButton()
    self:RefreshShootButton()
    GamepadMainActionBarFrame:SetShoulderIcons("gamepad-targeting-shortcuts","gamepad-targeting-hostile")
end
function hostile:OnHide()
    events(self,false,hostileEvents)
    self:SetRangedButtonRangeCheckTimerEnabled(false)
    GamepadMainActionBarFrame:ResetShoulderIcons()
end
function hostile:PLAYER_EQUIPMENT_CHANGED() self:RefreshShootButton() end
function hostile:SPELL_UPDATE_COOLDOWN(id)
    if id==self.rangedSpellID then ActionButton_UpdateCooldown(self.faceLeftButton) end
end
function hostile:START_AUTOREPEAT_SPELL()
    self.faceLeftButton:UpdateFlash()
    self.faceLeftButton:UpdateState()
end
hostile.STOP_AUTOREPEAT_SPELL=hostile.START_AUTOREPEAT_SPELL
function hostile:SetRangedButtonRangeCheckTimerEnabled(enabled)
    if enabled then
        if not self.rangedSpellRangeTicker then
            self.rangedSpellRangeTicker=C_Timer.NewTicker(0.05,GenerateClosure(self.RefreshShootButtonRange,self))
        end
    elseif self.rangedSpellRangeTicker then
        self.rangedSpellRangeTicker:Cancel()
        self.rangedSpellRangeTicker=nil
    end
end
function hostile:RefreshShootButtonRange()
    if self.rangedSpellID then
        local inside=C_Spell.IsSpellInRange(self.rangedSpellID)
        self.faceLeftButton:RefreshRange(inside~=nil,inside)
    end
end
function hostile:RefreshShootButton()
    local item=GetInventoryItemID("player",INVSLOT_RANGED)
    local id,b=nil,self.faceLeftButton
    if item then
        if UnitClassBase("player")=="HUNTER" then id=75
        else
            local _,_,_,_,_,class,sub=C_Item.GetItemInfoInstant(item)
            local w=Enum.ItemWeaponSubclass
            local spells={[w.Bows]=2480,[w.Guns]=7918,[w.Thrown]=2764,[w.Crossbow]=7919,[w.Wand]=5019}
            id=class==Enum.ItemClass.Weapon and spells[sub]
        end
    end
    if id and not C_SpellBook.IsSpellKnown(id) then id=nil end
    self.rangedSpellID=id
    if id then
        b.SpecialActionIcon:SetTexture(C_Spell.GetSpellTexture(id))
        b:SetAttribute("type","spell")
        b:SetAttribute("spell",id)
    end
    b.spellID=id
    b.SpecialActionIcon:SetShown(id)
    self:SetButtonEnabled(b,id)
    self:SetRangedButtonRangeCheckTimerEnabled(id)
    self:RefreshShootButtonRange()
    b:UpdateFlash()
    b:UpdateState()
    ActionButton_UpdateCooldown(b)
end
local overrides={"ClearFlash","SetChecked","SetTooltip","UpdateFlash","UpdateState"}
function hostile:ResetFaceLeft()
    local b=self.faceLeftButton
    b:SetAttribute("type","action")
    b:SetAttribute("spell",nil)
    b.spellID=nil
    if self.prevClearFlash then
        for _,key in ipairs(overrides) do b[key]=self["prev"..key] end
    end
end
function hostile:SetUpFaceLeft()
    local b=self.faceLeftButton
    for _,key in ipairs(overrides) do self["prev"..key]=b[key] end
    b.ClearFlash,b.SetChecked=nop,nop
    function b.SetTooltip()
        if self.rangedSpellID then
            GameTooltip:Show()
            GameTooltip_SetDefaultAnchor(GameTooltip,b)
            GameTooltip:SetSpellByID(self.rangedSpellID,false,true)
        end
    end
    local function repeating() return self.rangedSpellID and C_Spell.IsAutoRepeatSpell(self.rangedSpellID) end
    function b.UpdateFlash()
        local flashing=b:IsFlashing()
        if repeating() then
            if not flashing then b:StartFlash() end
        elseif flashing then b:StopFlash() end
    end
    function b.UpdateState() self.prevSetChecked(b,repeating()) end
    b:SetScript("OnClick",function(_,button,down)
        GamepadTargetLogic:ConsumeModifier()
        if repeating() then
            if down then C_Spell.CancelAutoRepeatSpell() end
        else SecureActionButton_OnClick(b,button,down) end
        b:UpdateState()
    end)
end
local function shortcut(b,atlas,texture,fn)
    if atlas then b.SpecialActionIcon:SetAtlas(atlas)
    else b.SpecialActionIcon:SetTexture("Interface\\Icons\\"..texture) end
    b.SpecialActionIcon:Show()
    handler(b,fn)
end
function hostile:SetUpFaceBottom()
    shortcut(self.faceBottomButton,"gamepad-targeting-last-hostile",nil,TargetLastEnemy)
end
local shortcutEvents={UNIT_AURA={"player"},UNIT_PORTRAIT_UPDATE={"focus"}}
function shortcuts:OnLoad()
    GamepadMode.RegisterInputModifierStateChangeCallback(self.OnInputModifierStateChanged,self)
    loadBar(self)
end
function shortcuts:OnInputModifierStateChanged(active) self:ActivateOrDeactivateOverrideBar(active) end
function shortcuts:OnShow()
    events(self,true,shortcutEvents)
    self:RefreshBuffsButton()
    self:RefreshFocusButton()
    GamepadMainActionBarFrame:SetShoulderIcons("gamepad-targeting-shortcuts","gamepad-targeting-shortcuts")
end
function shortcuts:OnHide()
    events(self,false,shortcutEvents)
    GamepadMainActionBarFrame:ResetShoulderIcons()
end
function shortcuts:OnEvent(event,unit)
    if event=="UNIT_AURA" and unit=="player" then self:RefreshBuffsButton()
    elseif event=="UNIT_PORTRAIT_UPDATE" and unit=="focus" then self:RefreshFocusButton() end
end
function shortcuts:RefreshBuffsButton()
    RunNextFrame(function()
        self:SetButtonEnabled(self.faceTopButton,BuffFrame and BuffFrame:IsShown() and BuffFrame:HasActiveAura())
    end)
end
function shortcuts:RefreshFocusButton() portrait(self,self.faceBottomButton,"focus") end
function shortcuts:SetUpDpadLeft()
    shortcut(self.dpadLeftButton,nil,"Misc_arrowleft",function() GamepadMainActionBarFrame:PreviousActionBarPage() end)
end
function shortcuts:SetUpDpadRight()
    shortcut(self.dpadRightButton,nil,"Misc_arrowright",function() GamepadMainActionBarFrame:NextActionBarPage() end)
end
function shortcuts:SetUpDpadTop()
    shortcut(self.dpadTopButton,"gamepad-radial-icon-quests",nil,function()
        if ObjectiveTrackerFrame and ObjectiveTrackerFrame:IsShown() then
            GamepadMode.FrameControlsManager:FrameShown(ObjectiveTrackerFrame)
        end
    end)
end
function shortcuts:SetUpDpadBottom()
    shortcut(self.dpadBottomButton,nil,"UI_Chat",function()
        local chat=FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)
        if chat and chat:IsShown() then chat:SetGamepadFocus() end
    end)
end
function shortcuts:SetUpFaceLeft() shortcut(self.faceLeftButton,nil,"UI_WarMode",ToggleSheath) end
function shortcuts:SetUpFaceTop()
    shortcut(self.faceTopButton,"gamepad-radial-icon-viewbuffs",nil,function()
        if not BuffFrame:SetGamepadFocus() then DebuffFrame:SetGamepadFocus() end
    end)
end
function shortcuts:SetUpFaceRight()
    shortcut(self.faceRightButton,"gamepad-radial-icon-bags",nil,function() ToggleAllBags() end)
end
function shortcuts:SetUpFaceBottom()
    self:RefreshFocusButton()
    overlay(self.faceBottomButton,"focus")
end
for name,methods in pairs({GamepadFriendlyTargetingActionBarMixin=friendly,
    GamepadHostileTargetingActionBarMixin=hostile,GamepadShortcutsActionBarMixin=shortcuts}) do
    local t=rawget(_G,name)
    if t then
        for key,fn in pairs(common) do if not methods[key] then methods[key]=fn end end
        for key,fn in pairs(methods) do
            local path=name.."."..key
            if st.generated[path] and t[key]==st.generated[path] then
                t[key]=fn
                st.generated[path],st.installedFrom[path]=nil,"fake_targetbars.lua"
                installed[#installed+1]=path
            end
        end
    end
end
