-- Blizzard_EditMode Shared/EditModeManager.lua, EditModeTemplates.lua and
-- the Classic, Mainline and Camelot EditModeManagerOverrides.
local st,installed,era=...
if not rawget(_G,"EditModeAccountSettingsMixin") then return end
local function hook() end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        -- The UI source environment may cache a private SetCVar function.
        if st.generated[path] and st.generated[path]==target[key]
            or key=="AutoEnableCVar" and st.installedFrom[path]=="blizzard-ui" then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_accountsettings.lua"
            installed[#installed+1]=path
        end
    end
end

local cb={}
function cb:EditModeCheckButton_OnLoad()
    for event,method in pairs({OnClick="OnCheckButtonClick",OnEnter="OnEnter",OnLeave="OnLeave"}) do
        self.Button:SetScript(event,function() self[method](self) end)
    end
    self.Button:SetScript("OnMouseUp",function()
        if self.allowAutoEnableCVar and IsShiftKeyDown() and not self:ShouldEnable() then self:AutoEnableCVar() end
    end)
end
function cb:EditModeCheckButton_OnShow() self:UpdateDisplay() end
function cb:ShouldEnable()
    if not self.shouldEnableCVarName then return true end
    local value=CVarCallbackRegistry:GetCVarValueBool(self.shouldEnableCVarName)
    if self.shouldEnableCVarInverted then return not value end
    return value
end
function cb:UpdateDisplay()
    local enabled=self:ShouldEnable()
    self.Button:SetEnabled(enabled)
    self.Label:SetFontObject(enabled and "GameFontHighlightMedium" or "GameFontDisableMed2")
end
function cb:AutoEnableCVar()
    SetCVar(self.shouldEnableCVarName,not self.shouldEnableCVarInverted)
    self:UpdateDisplay()
    self:HideButtonTooltip()
end
function cb:HideButtonTooltip()
    local tip=GetAppropriateTooltip()
    if tip:GetOwner()==self.Button then tip:Hide() end
end
function cb:SetMouseOverCallback(fn) self.mouseOverCallback=fn end
function cb:RunMouseOverCallback(value) if self.mouseOverCallback then self.mouseOverCallback(value) end end
function cb:OnEnter()
    local truncated=self.Label:IsTruncated()
    local hint=not self:ShouldEnable() and self.disabledTooltipText
    if truncated or hint then
        local tip=GetAppropriateTooltip()
        tip:SetOwner(self.Button,"ANCHOR_RIGHT")
        if truncated then GameTooltip_AddHighlightLine(tip,self.Label:GetText()) end
        if hint then
            GameTooltip_AddNormalLine(tip,hint)
            if self.allowAutoEnableCVar then
                GameTooltip_AddBlankLineToTooltip(tip)
                GameTooltip_AddInstructionLine(tip,HUD_EDIT_MODE_AUTO_ENABLE_CVAR_TOOLTIP)
            end
        end
        tip:Show()
    end
    self:RunMouseOverCallback(true)
end
function cb:OnLeave() self:HideButtonTooltip(); self:RunMouseOverCallback(false) end
bind("EditModeCheckButtonMixin",cb)
bind("EditModeManagerSettingCheckButtonMixin",{EditModeManagerSettingCheckButton_OnLoad=function(self)
    self.Label:SetWidth(self:GetWidth()-self.Button:GetWidth()-select(4,self.Label:GetPoint(1)))
end})

local a={}
local bars={"StanceBar","PetActionBar","PossessActionBar"}
local normal={CastBar="PlayerCastingBarFrame",ExtraAbilities="ExtraAbilityContainer",TalkingHeadFrame="TalkingHeadFrame",
    VehicleLeaveButton="MainMenuBarVehicleLeaveButton",BossFrames="BossTargetFrameContainer",LootFrame="LootFrame",
    StatusTrackingBar2="SecondaryStatusTrackingBarContainer",DurabilityFrame="DurabilityFrame",PetFrame="PetFrame"}
local edit={TimerBars="MirrorTimerContainer",VehicleSeatIndicator="VehicleSeatIndicator",
    TotemActionBar="MultiCastActionBarFrame",ArchaeologyBar="ArcheologyDigsiteProgressBar"}
local special={TargetAndFocus="TargetFrame FocusFrame",PartyFrames="PartyFrame",RaidFrames="CompactRaidFrameContainer",
    EncounterBar="EncounterBar",BuffsAndDebuffs="BuffFrame DebuffFrame",ExternalDefensives="ExternalDefensivesFrame",
    HudTooltip="GameTooltipDefaultContainer",ArenaFrames="CompactArenaFrame"}
local groups={CooldownViewer={"EssentialCooldownViewer","UtilityCooldownViewer","BuffIconCooldownViewer","BuffBarCooldownViewer"},
    EncounterEvents={"EncounterTimeline","CriticalEncounterWarnings","MediumEncounterWarnings","MinorEncounterWarnings"},
    DamageMeter={"DamageMeter"}}
if not era then
    edit.RaidWarning,edit.LossOfControl="RaidWarningFrame","LossOfControlFrame"
    special.GroupFinder="QueueStatusButton"
    groups.SwingTimer={"SwingTimerMainHandFrame","SwingTimerOffHandFrame","SwingTimerRangedFrame"}
end
local controls={PersonalResourceDisplay=true}
local function control(self,key) return self.settingsCheckButtons[key] end
local function checked(self,key) return control(self,key):IsControlChecked() end
local function enabled(self,key) return checked(self,key) and control(self,key):ShouldEnable() end
local function highlight(frame,show)
    if show then frame:HighlightSystem() else frame:ClearHighlight() end
end
local function setting(key,targets)
    controls[key]=true
    a["Set"..key.."Shown"]=function(self,show,user)
        if user then
            EditModeManagerFrame:OnAccountSettingChanged(Enum.EditModeAccountSetting["Show"..key],show)
            self["Refresh"..key](self)
        else control(self,key):SetControlChecked(show) end
    end
    if targets then
        a["Set"..key.."MouseOver"]=function(self,...)
            for name in targets:gmatch("%S+") do _G[name]:ShowEditInstructions(...) end
        end
    end
end
setting("PersonalResourceDisplay")
for key,name in pairs(special) do setting(key,name) end
for key,name in pairs(normal) do
    setting(key,name)
    a["Refresh"..key]=function(self)
        local show=checked(self,key)
        if key=="LootFrame" then show=show and GetCVar("lootUnderMouse")~="1" end
        local frame=_G[name]
        frame.isInEditMode=not not show
        highlight(frame,show)
        frame:UpdateShownState()
        if key=="TalkingHeadFrame" then
            if era then UIParent_ManageFramePositions() else ManageFramePositions() end
        end
    end
end
for key,name in pairs(edit) do
    setting(key,name)
    a["Refresh"..key]=function(self)
        local frame,show=_G[name],checked(self,key)
        frame:SetIsInEditMode(show)
        highlight(frame,show)
        if key=="TotemActionBar" and not era then frame:UpdateShownState() end
    end
end
for key,names in pairs(groups) do
    setting(key)
    local getter="Get"..key.."Frames"
    a[getter]=function()
        local result={}
        if key=="SwingTimer" and not SwingTimerMainHandFrame then return result end
        for i,name in ipairs(names) do result[i]=_G[name] end
        if key~="DamageMeter" then
            assertsafe(#result==Enum["EditMode"..key.."SystemIndicesMeta"].NumValues,"Missing "..key.." frame.")
        end
        return result
    end
    a["Set"..key.."MouseOver"]=function(self,...)
        for _,frame in ipairs(self[getter](self)) do frame:ShowEditInstructions(...) end
    end
    a["Refresh"..key]=function(self)
        local show=enabled(self,key)
        if key=="CooldownViewer" and not era then
            EventRegistry:TriggerEvent("EditMode.RefreshCooldownViewer",show)
            return
        end
        for _,frame in ipairs(self[getter](self)) do
            if key=="SwingTimer" then frame:SetIsInEditMode(show) else frame:SetIsEditing(not not show) end
            highlight(frame,show)
        end
    end
end

function a:SetupActionBar(bar)
    local shown=bar:IsShown()
    self.oldActionBarSettings[bar]={isShown=shown}
    if shown then control(self,bar:GetName()):SetControlChecked(true) end
    self:RefreshActionBarShown(bar)
end
function a:ResetActionBarShown(bar)
    bar.editModeForceShow=false
    bar:SetShown(self.oldActionBarSettings[bar].isShown)
end
function a:RefreshActionBarShown(bar)
    local show=checked(self,bar:GetName())
    if show then bar.editModeForceShow=true; bar:Show()
    else self:ResetActionBarShown(bar) end
    highlight(bar,show)
end
function a:SetActionBarShown(bar,show,user)
    local key=bar:GetName()
    if user then
        EditModeManagerFrame:OnAccountSettingChanged(Enum.EditModeAccountSetting["Show"..key],show)
        self:RefreshActionBarShown(bar)
    else control(self,key):SetControlChecked(show) end
end
for _,key in ipairs(bars) do
    controls[key]=true
    a["Set"..key.."Shown"]=function(self,...) self:SetActionBarShown(_G[key],...) end
    a["Set"..key.."MouseOver"]=function(self,...) _G[key]:ShowEditInstructions(...) end
end
for _,key in ipairs({"DurabilityFrame","PetFrame","StatusTrackingBar2","VehicleSeatIndicator","TotemActionBar","ArchaeologyBar"}) do
    a["Setup"..key]=function(self)
        local frame=_G[normal[key] or edit[key]]
        if key=="StatusTrackingBar2" then control(self,key):SetLabelText(frame:GetSystemName()) end
        if frame:IsShown() then control(self,key):SetControlChecked(true) end
    end
end
function a:SetupTimerBars()
    if MirrorTimerContainer:HasAnyTimersShowing() then control(self,"TimerBars"):SetControlChecked(true) end
end
function a:SetupEncounterBar()
    if EncounterBar:IsShown() and EncounterBar:HasContentShowing() then control(self,"EncounterBar"):SetControlChecked(true) end
end
function a:RefreshEncounterBar()
    local show=checked(self,"EncounterBar")
    EncounterBar.minimumWidth,EncounterBar.minimumHeight=show and 230 or 1,show and 30 or 1
    highlight(EncounterBar,show)
    EncounterBar:Layout()
    if era then UIParent_ManageFramePositions() else ManageFramePositions() end
end
local function aura(frame,show)
    frame:SetIsEditing(show)
    highlight(frame,show)
    frame:UpdateAuraButtons()
end
function a:RefreshBuffsAndDebuffs()
    local show=checked(self,"BuffsAndDebuffs")
    for _,frame in pairs({BuffFrame,DebuffFrame}) do aura(frame,show) end
end
function a:RefreshExternalDefensives() aura(ExternalDefensivesFrame,enabled(self,"ExternalDefensives")) end
function a:RefreshHudTooltip()
    if checked(self,"HudTooltip") then GameTooltip_Hide(); GameTooltipDefaultContainer:Show()
    else GameTooltipDefaultContainer:Hide() end
end
function a:ResetHudTooltip() GameTooltipDefaultContainer:Hide() end
function a:RefreshPersonalResourceDisplay()
    local show=checked(self,"PersonalResourceDisplay")
    if era then
        PersonalResourceDisplayFrame:SetIsInEditMode(not not show)
        highlight(PersonalResourceDisplayFrame,show)
    else EventRegistry:TriggerEvent("EditMode.RefreshPersonalResourceDisplay",show) end
end
function a:ResetPartyFrames()
    CompactPartyFrame:RefreshMembers()
    UpdateRaidAndPartyFrames()
end
function a:RefreshPartyFrames()
    local show=checked(self,"PartyFrames")
    highlight(PartyFrame,show)
    if show then PartyFrame:Raise() end
    a.ResetPartyFrames(self)
end
function a:ResetRaidFrames()
    CompactRaidFrameContainer:ApplyToFrames("group",CompactRaidGroup_UpdateUnits)
    CompactRaidFrameContainer:TryUpdate()
    EditModeManagerFrame:UpdateRaidContainerFlow()
end
function a:RefreshRaidFrames()
    local show=checked(self,"RaidFrames")
    if show then CompactRaidFrameManager_SetSetting("IsShown",true) end
    highlight(CompactRaidFrameContainer,show)
    a.ResetRaidFrames(self)
    UpdateRaidAndPartyFrames()
end
-- Unit changes below only call the offline client handlers.
function a:OnEvent(event)
    local target=event=="PLAYER_TARGET_CHANGED"
    if not target and event~="PLAYER_FOCUS_CHANGED" then return end
    local name=UnitName(target and "target" or "focus")
    self[target and "oldTargetName" or "oldFocusName"]=name
    if not name then
        self:UnregisterEvent(event)
        if target then TargetUnit("player") else FocusUnit("player") end
        self:RegisterEvent(event)
    end
end
function a:ResetTargetAndFocus()
    self:UnregisterEvent("PLAYER_TARGET_CHANGED")
    self:UnregisterEvent("PLAYER_FOCUS_CHANGED")
    if self.oldTargetName then TargetUnit(self.oldTargetName) else ClearTarget() end
    self.oldTargetName=nil
    if self.oldFocusName then FocusUnit(self.oldFocusName) else ClearFocus() end
    self.oldFocusName=nil
    TargetFrame:ClearHighlight()
    FocusFrame:ClearHighlight()
end
function a:RefreshTargetAndFocus()
    if not checked(self,"TargetAndFocus") then self:ResetTargetAndFocus(); return end
    self.oldTargetName=UnitName("target")
    self.oldFocusName=UnitName("focus")
    if not TargetFrame:IsShown() then TargetUnit("player") end
    if not FocusFrame:IsShown() then FocusUnit("player") end
    TargetFrame:HighlightSystem()
    FocusFrame:HighlightSystem()
    self:RegisterEvent("PLAYER_TARGET_CHANGED")
    self:RegisterEvent("PLAYER_FOCUS_CHANGED")
end

function a:PrepareSettingsCheckButtons()
    self.settingsCheckButtons={}
    for key in pairs(controls) do
        local box=self.SettingsContainer[key]
        self.settingsCheckButtons[key]=box
        local change,hover="Set"..key.."Shown","Set"..key.."MouseOver"
        box:SetCallback(function(...) self[change](self,...) end)
        if key~="PersonalResourceDisplay" then
            box:SetMouseOverCallback(function(...) self[hover](self,...) end)
            if not self[hover] then
                self[hover]=function() assertsafe(false,"Missing function; EditMode requires implementation for "..hover) end
            end
        end
    end
end
function a:PrepareSettingsCheckButtonVisibility()
    for _,box in pairs(self.settingsCheckButtons) do box.shouldHide=era end
    if era then
        for key in ("TargetAndFocus PartyFrames RaidFrames CastBar BuffsAndDebuffs VehicleLeaveButton StatusTrackingBar2 DurabilityFrame PetFrame StanceBar PetActionBar PossessActionBar"):gmatch("%S+") do
            control(self,key).shouldHide=false
        end
        self:PrepareSettingCheckButtonVisibilityForClassicFlavor()
    else
        self:PrepareSettingCheckButtonVisibilityForCamelotFlavor()
        self:PrepareSettingCheckButtonVisibilityForStandardFlavor()
    end
end
function a:LayoutSettings()
    local advanced=EditModeManagerFrame:AreAdvancedOptionsEnabled()
    local child=self.SettingsContainer.ScrollChild
    local basic,detail=child.BasicOptionsContainer,child.AdvancedOptionsContainer
    for _,box in pairs(self.settingsCheckButtons) do
        if box.shouldHide then box:Hide()
        elseif advanced then
            local category=EditModeManagerOptionsCategory
            box:SetParent(box.category==category.Frames and detail.FramesContainer
                or box.category==category.Combat and detail.CombatContainer or detail.MiscContainer)
            box.layoutIndex=box.advancedLayoutIndex
            box:Show()
        else
            box:SetParent(basic)
            box.layoutIndex=box.basicLayoutIndex
            box:SetShown(box.isBasicOption)
        end
    end
    basic:SetShown(not advanced)
    detail:SetShown(advanced)
    EditModeManagerFrame:Layout()
end
function a:OnLoad()
    self:PrepareSettingsCheckButtons()
    self:PrepareSettingsCheckButtonVisibility()
    self:LayoutSettings()
end
function a:SetExpandedState(expanded,user)
    self.expanded=expanded
    self.Expander.Label:SetText(expanded and HUD_EDIT_MODE_COLLAPSE_OPTIONS or HUD_EDIT_MODE_EXPAND_OPTIONS)
    self.SettingsContainer:SetShown(expanded)
    if expanded then self:LayoutSettings() else EditModeManagerFrame:Layout() end
    if user then EditModeManagerFrame:OnAccountSettingChanged(Enum.EditModeAccountSetting.SettingsExpanded,expanded) end
end
function a:ToggleExpandedState() self:SetExpandedState(not self.expanded,true) end
function a:OnEditModeEnter() self.oldActionBarSettings={}; self:EditModeFrameSetup() end
function a:OnEditModeExit() self:EditModeFrameReset() end
function a:EditModeFrameSetup()
    for _,key in ipairs(bars) do self:SetupActionBar(_G[key]) end
    self:SetupStatusTrackingBar2()
    self:SetupDurabilityFrame()
    self:SetupPetFrame()
    if not era then
        self:SetupTimerBars()
        self:SetupVehicleSeatIndicator()
        self:SetupArchaeologyBar()
    end
    self:RefreshTargetAndFocus()
    self:RefreshPartyFrames()
    self:RefreshRaidFrames()
    self:RefreshCastBar()
    if not era then self:RefreshEncounterBar(); self:RefreshExtraAbilities() end
    self:RefreshBuffsAndDebuffs()
    if not era then self:RefreshExternalDefensives(); self:RefreshTalkingHeadFrame() end
    self:RefreshVehicleLeaveButton()
    if not era then
        self:RefreshBossFrames()
        self:RefreshArenaFrames()
        self:RefreshLootFrame()
        self:RefreshHudTooltip()
    end
    self:RefreshStatusTrackingBar2()
    self:RefreshDurabilityFrame()
    self:RefreshPetFrame()
    if era then self:EditModeFrameSetupForClassicFlavor()
    else
        self:RefreshTimerBars()
        self:RefreshVehicleSeatIndicator()
        self:RefreshArchaeologyBar()
        self:RefreshCooldownViewer()
        self:RefreshPersonalResourceDisplay()
        self:RefreshDamageMeter()
        self:RefreshGroupFinder()
        self:RefreshLossOfControl()
        self:EditModeFrameSetupForCamelotFlavor()
        self:EditModeFrameSetupForStandardFlavor()
    end
end
function a:EditModeFrameReset()
    self:ResetTargetAndFocus()
    self:ResetPartyFrames()
    self:ResetRaidFrames()
    if not era then self:ResetArenaFrames(); self:ResetHudTooltip(); self:ResetRaidWarning() end
    for _,key in ipairs(bars) do self:ResetActionBarShown(_G[key]) end
end
if era then
    a.PrepareSettingCheckButtonVisibilityForClassicFlavor=hook
    a.EditModeFrameSetupForClassicFlavor=hook
    function a:ResetArenaFrames() CompactArenaFrame:SetIsInEditMode(false) end
    function a:RefreshArenaFrames() CompactArenaFrame:SetIsInEditMode(checked(self,"ArenaFrames")) end
else
    a.ResetArenaFrames,a.RefreshArenaFrames,a.SetArenaFramesMouseOver=hook,hook,hook
    a.PrepareSettingCheckButtonVisibilityForStandardFlavor=hook
    a.EditModeFrameSetupForStandardFlavor=hook
    function a:PrepareSettingCheckButtonVisibilityForCamelotFlavor()
        for key in ("ArchaeologyBar ArenaFrames EncounterBar EncounterEvents ExtraAbilities TalkingHeadFrame VehicleSeatIndicator"):gmatch("%S+") do
            control(self,key).shouldHide=true
        end
    end
    function a:EditModeFrameSetupForCamelotFlavor()
        self:SetupTotemActionBar()
        self:SetupSwingTimer()
        self:RefreshTotemActionBar()
        self:RefreshSwingTimer()
    end
    function a:SetupSwingTimer()
        local box=control(self,"SwingTimer")
        if box:ShouldEnable() then box:SetControlChecked(true) end
    end
    function a:ResetRaidWarning() RaidWarningFrame:SetIsInEditMode(false) end
    function a:RefreshGroupFinder() highlight(QueueStatusButton,checked(self,"GroupFinder")) end
end
bind("EditModeAccountSettingsMixin",a)
