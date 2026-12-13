-- Level 9. Blizzard_ActionBar/Shared/ActionButton.lua, ActionButtonUtil.lua
-- and the Classic, Mainline and Camelot overrides.
local st,installed,era=...
local u=rawget(_G,"ActionButtonUtil")
if not u then return end
local function bind(name,methods,replace)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] or replace and replace[key] and st.installedFrom[path]=="blizzard-ui" then
            installed[#installed+1]=path
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_actionbuttons.lua"
        end
    end
end
local util,kind,status={},u.ActionBarType,u.ActionBarActionStatus
local function barInfo(frame,k,active)
    if active==nil then active=frame:IsShown() end
    return {barFrame=frame:GetName(),barType=k,isActive=active}
end
function util.GetPageForSlot(slot) return math.floor((slot-1)/NUM_ACTIONBAR_BUTTONS)+1 end
function util.AddPlayerActionBarsContainingSlots(slots,bars,exclude)
    local vehicle,override,temp=C_ActionBar.GetVehicleBarIndex(),C_ActionBar.GetOverrideBarIndex(),C_ActionBar.GetTempShapeshiftBarIndex()
    local bonus=C_ActionBar.GetBonusBarIndex()
    local main=ActionBarController_GetCurrentActionBarState()==LE_ACTIONBAR_STATE_MAIN
    local first=main and not (C_ActionBar.HasBonusActionBar() or C_ActionBar.HasOverrideActionBar() or C_ActionBar.HasVehicleActionBar() or C_ActionBar.HasTempShapeshiftActionBar())
    for _,slot in ipairs(slots) do
        local page=u.GetPageForSlot(slot)
        if not bars[page] then
            local multi=MultiActionBar_GetBarForPage(page)
            if multi then bars[page]=barInfo(multi,kind.MultiActionBar)
            elseif not exclude and (page==vehicle or page==override or page==temp) then
                local k=page==vehicle and kind.VehicleBar or page==override and kind.OverrideBar or kind.TempShapeshiftBar
                bars[page]=OverrideActionBar and OverrideActionBar:IsShown() and barInfo(OverrideActionBar,k,true) or barInfo(MainActionBar,k,main)
            else
                -- Era's census lacks GetBonusBarIndexForSlot.
                local index=C_ActionBar.GetBonusBarIndexForSlot and C_ActionBar.GetBonusBarIndexForSlot(slot)
                if index then bars[page]=barInfo(MainActionBar,kind.BonusBar,index==bonus)
                elseif VIEWABLE_ACTION_BAR_PAGES[page]==1 then bars[page]=barInfo(MainActionBar,kind.MainActionBar,page~=1 or first) end
            end
        end
    end
end
local function special(id,exclude,specialExcluded,bars)
    local function found(frame,key,k,i)
        if bars then bars[key]=barInfo(frame,k)
        elseif frame.actionButtons then return frame.actionButtons[i] end
    end
    if not specialExcluded and StanceBar and StanceBar.actionButtons then
        for i,b in ipairs(StanceBar.actionButtons) do
            if i>NUM_SPECIAL_BUTTONS then break end
            if select(4,GetShapeshiftFormInfo(b:GetID()))==id then
                if not bars then return b end
                found(StanceBar,"stance",kind.StanceBar,i)
                break
            end
        end
    end
    if not exclude then
        for _,pet in ipairs({true,false}) do
            local frame=pet and PetActionBar or PossessActionBar
            if frame then
                for i=1,(pet and NUM_SPECIAL_BUTTONS or NUM_POSSESS_SLOTS) do
                    local spell
                    if pet then spell=select(7,GetPetActionInfo(i)) else spell=select(2,GetPossessInfo(i)) end
                    if spell==id then
                        local b=found(frame,pet and "pet" or "possess",pet and kind.PetBar or kind.PossessActionBar,i)
                        if b then return b end
                        break
                    end
                end
            end
        end
    end
end
function util.GetActionButtonBySpellID(id,exclude,other)
    if type(id)~="number" then return end
    for _,prefix in ipairs(u.ActionBarButtonNames) do
        for i=1,NUM_ACTIONBAR_BUTTONS do
            local b=_G[prefix..i]
            if b and b.action and select(2,GetActionInfo(b.action))==id then return b end
        end
    end
    return special(id,exclude,other)
end
local function mkb(fn,id)
    if era then return fn(id) end
    return fn(id,Enum.ActionBarSet.Mkb)
end
local function activeStance(slots)
    if not C_ActionBar.HasBonusActionBar() then return false end
    local first=assert(C_GamepadUI.GetFirstGamepadActionBarStorageSlotIndexForActiveStance())
    for _,slot in ipairs(slots) do
        if slot>=first and slot<first+Constants.GamepadActionBarConstants.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR then return true end
    end
    return false
end
local function gamepad(slots,exclude)
    if not slots then return status.MissingFromAllBars end
    local c=Constants.GamepadActionBarConstants
    local first=C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
    local count=c.NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT-c.NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT*c.NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT
    if slots[1]>=first and slots[1]<first+count then return status.NotMissing end
    if exclude then return status.MissingFromAllBars end
    return activeStance(slots) and status.NotMissing or status.OnInactiveBonusBar
end
function util.OverrideStatusForUnplacedSpell(result,id,missing)
    if not missing then return result end
    return C_ActionBar.IsHighestSpellRank(id) and status.MissingFromAllBars or status.NotMissing
end
local prefix=era and "GetActionBarsFor" or "GetMkbActionBarsFor"
local evaluate=era and "GetActionBarStatusFromBars" or "GetActionBarStatusFromMkbBars"
util[evaluate]=function(bars)
    local disabled,bonus
    for _,v in pairs(bars or {}) do
        if v.isActive then return status.NotMissing end
        if v.barType==kind.MultiActionBar then disabled=true elseif v.barType==kind.BonusBar then bonus=true end
    end
    return disabled and status.OnDisabledActionBar or bonus and status.OnInactiveBonusBar or status.MissingFromAllBars
end
util[era and "IsSpellOnAnyActiveActionBar" or "IsSpellOnAnyActiveMkbActionBar"]=function(...)
    for _,v in pairs(u[prefix.."Spell"](...) or {}) do if v.isActive then return true end end
    return false
end
for what,find in pairs({Spell="FindSpellActionButtons",Flyout="FindFlyoutActionButtons",PetAction="FindPetActionButtons"}) do
    local spell,pet=what=="Spell",what=="PetAction"
    local lookup,check=prefix..what,"GetActionBarStatusFor"..what
    local pad=check.."FromGamepadBars"
    util[lookup]=function(id,exclude,other)
        local slots,bars=mkb(C_ActionBar[find],id),{}
        if slots then u.AddPlayerActionBarsContainingSlots(slots,bars,spell and exclude) end
        if spell then special(id,exclude,other,bars)
        elseif pet and mkb(C_ActionBar.GetPetActionPetBarIndices,id) then bars.pet=barInfo(PetActionBar,kind.PetBar) end
        return next(bars) and bars or nil
    end
    util[pad]=function(id,other,slots)
        if spell then return gamepad(slots,other) end
        if pet and C_ActionBar.GetPetActionPetBarIndices(id,Enum.ActionBarSet.Gamepad) then return status.NotMissing end
        return gamepad(C_ActionBar[find](id,Enum.ActionBarSet.Gamepad))
    end
    util[check]=function(id,exclude,other)
        if not id or spell and C_Spell.IsSpellPassive(id) or pet and C_PetInfo.IsPetActionPassive(id) then return status.NotMissing end
        local result,entries
        if era or InputUtil.IsMKBUIEnabled() then
            entries=u[lookup](id,exclude,other)
            result=u[evaluate](entries)
        elseif InputUtil.IsGamepadUIEnabled() then
            if spell then entries=C_ActionBar[find](id,Enum.ActionBarSet.Gamepad) end
            result=u[pad](id,other,entries)
        else return status.NotMissing end
        if spell and not era then return u.OverrideStatusForUnplacedSpell(result,id,not entries) end
        return result
    end
end
function util.ShowAllActionButtonGrids()
    MainActionBar:SetShowGrid(true,ACTION_BUTTON_SHOW_GRID_REASON_EVENT)
    MultiActionBar_ShowAllGrids(ACTION_BUTTON_SHOW_GRID_REASON_EVENT)
end
function util.HideAllActionButtonGrids()
    MainActionBar:SetShowGrid(false,ACTION_BUTTON_SHOW_GRID_REASON_EVENT)
    MultiActionBar_HideAllGrids(ACTION_BUTTON_SHOW_GRID_REASON_EVENT)
end
-- Mainline/ActionButtonUtilOverrides.lua keeps this list private.
local microButtons={"CharacterMicroButton","ProfessionMicroButton","PlayerSpellsMicroButton","AchievementMicroButton",
    "QuestLogMicroButton","GuildMicroButton","LFDMicroButton","CollectionsMicroButton","EJMicroButton",
    "MainMenuMicroButton","QuickJoinToastButton","LegacyMicroButton"}
local commands={ActionButton="ACTION",MultiBarBottomLeftButton="MULTIACTIONBAR1",MultiBarBottomRightButton="MULTIACTIONBAR2",
    MultiBarRightButton="MULTIACTIONBAR3",MultiBarLeftButton="MULTIACTIONBAR4",MultiBar5Button="MULTIACTIONBAR5",
    MultiBar6Button="MULTIACTIONBAR6",MultiBar7Button="MULTIACTIONBAR7"}
local function highlight(b,show,command)
    -- Top-level census frames lack the inherited XML methods and the bar's OnLoad.
    if not rawget(b,"DoModeChange") then Mixin(b,QuickKeybindButtonTemplateMixin) end
    if not b.commandName then b.commandName=command end
    b:DoModeChange(show)
end
function util.SetAllQuickKeybindButtonHighlights(show)
    for _,prefix in ipairs(u.ActionBarButtonNames) do
        for i=1,NUM_ACTIONBAR_BUTTONS do
            highlight(_G[prefix..i],show,commands[prefix] and commands[prefix].."BUTTON"..i)
        end
    end
    for i=1,NUM_SPECIAL_BUTTONS do
        highlight(PetActionBar.actionButtons and PetActionBar.actionButtons[i] or _G["PetActionButton"..i],show,"BONUSACTIONBUTTON"..i)
        highlight(StanceBar.actionButtons and StanceBar.actionButtons[i] or _G["StanceButton"..i],show,"SHAPESHIFTBUTTON"..i)
    end
    if era or not u.IsExtraActionButtonDisabled() then highlight(ExtraActionButton1,show,"EXTRAACTIONBUTTON1") end
    highlight(MainActionBar.ActionBarPageNumber.UpButton,show,"NEXTACTIONPAGE")
    highlight(MainActionBar.ActionBarPageNumber.DownButton,show,"PREVIOUSACTIONPAGE")
    if not era then
        for _,b in MainMenuBarBagManager:EnumerateBagButtons() do highlight(b,show) end
        for _,key in ipairs(microButtons) do highlight(_G[key],show) end
        if HUDInventoryUtil then HUDInventoryUtil.DoQuickKeybindModeChange(show) end
    end
end
function util.ShowAllQuickKeybindButtonHighlights() u.SetAllQuickKeybindButtonHighlights(true) end
function util.HideAllQuickKeybindButtonHighlights() u.SetAllQuickKeybindButtonHighlights(false) end
bind("ActionButtonUtil",util,{AddPlayerActionBarsContainingSlots=era,[prefix.."Spell"]=true,GetActionButtonBySpellID=true,
    SetAllQuickKeybindButtonHighlights=true,ShowAllQuickKeybindButtonHighlights=true,HideAllQuickKeybindButtonHighlights=true})

-- These frames already exist as census widgets. Attach the stock dispatchers
-- to their existing subscription tables, preserving third-party registrations.
local events,actions,tick,range,usable={},{},{},{},{}
function events:OnLoad()
    self.frames={}
    for event in ("PLAYER_ENTERING_WORLD ACTIONBAR_SLOT_CHANGED UPDATE_BINDINGS GAME_PAD_ACTIVE_CHANGED UPDATE_SHAPESHIFT_FORM ACTIONBAR_UPDATE_COOLDOWN PET_BAR_UPDATE PLAYER_MOUNT_DISPLAY_CHANGED"):gmatch("%S+") do self:RegisterEvent(event) end
    self:RegisterUnitEvent("UNIT_FLAGS","pet")
    self:RegisterUnitEvent("UNIT_AURA","pet")
    CVarCallbackRegistry:SetCVarCachable("countdownForCooldowns")
    CVarCallbackRegistry:RegisterCallback("countdownForCooldowns",self.OnCountdownForCooldownsChanged,self)
end
function events:OnEvent(event,...)
    for _,b in pairs(self.frames) do b:OnEvent(event,...) end
end
function events:OnCountdownForCooldownsChanged()
    for _,b in pairs(self.frames) do ActionButton_UpdateCooldownNumberHidden(b) end
end
function events:RegisterFrame(b) table.insert(self.frames,b) end
function tick:OnLoad() self.frames={} end
function tick:RegisterFrame(b) self.frames[b]=b end
function tick:UnregisterFrame(b) self.frames[b]=nil end
function tick:OnUpdate(dt) for _,b in pairs(self.frames) do b:OnUpdate(dt) end end
actions.RegisterFrame,actions.UnregisterFrame=tick.RegisterFrame,tick.UnregisterFrame
local spellcasts={}
for part in ("INTERRUPTED SUCCEEDED FAILED START STOP CHANNEL_START CHANNEL_STOP RETICLE_TARGET RETICLE_CLEAR EMPOWER_START EMPOWER_STOP SENT"):gmatch("%S+") do
    spellcasts["UNIT_SPELLCAST_"..part]=true
end
function actions:IsSpellcastEvent(event) return spellcasts[event] or false end
function actions:OnLoad()
    self.frames={}
    local names="SPELL_UPDATE_CHARGES UPDATE_INVENTORY_ALERTS TRADE_SKILL_SHOW TRADE_SKILL_CLOSE ARCHAEOLOGY_CLOSED PLAYER_ENTER_COMBAT PLAYER_LEAVE_COMBAT START_AUTOREPEAT_SPELL STOP_AUTOREPEAT_SPELL UNIT_ENTERED_VEHICLE UNIT_EXITED_VEHICLE COMPANION_UPDATE UNIT_INVENTORY_CHANGED LEARNED_SPELL_IN_SKILL_LINE PET_STABLE_UPDATE PET_STABLE_SHOW SPELL_ACTIVATION_OVERLAY_GLOW_SHOW SPELL_ACTIVATION_OVERLAY_GLOW_HIDE UPDATE_SUMMONPETS_ACTION SPELL_UPDATE_ICON"
    for event in names:gmatch("%S+") do self:RegisterEvent(event) end
    for event in pairs(spellcasts) do
        if event=="UNIT_SPELLCAST_SENT" then self:RegisterEvent(event) else self:RegisterUnitEvent(event,"player") end
    end
    self:RegisterUnitEvent("LOSS_OF_CONTROL_ADDED","player")
    self:RegisterUnitEvent("LOSS_OF_CONTROL_UPDATE","player")
    EventRegistry:RegisterCallback("AssistedCombatManager.OnSetActionSpell",function() self:OnEvent("AssistedCombatManager.OnSetActionSpell") end)
end
function actions:OnEvent(event,...)
    local unit=...
    if event=="UNIT_INVENTORY_CHANGED" then
        if unit=="player" and self.tooltipOwner and GameTooltip:GetOwner()==self.tooltipOwner then self.tooltipOwner:SetTooltip() end
    elseif self:IsSpellcastEvent(event) then
        if unit~="player" then return end
        local spell=select(event=="UNIT_SPELLCAST_SENT" and 4 or 3,...)
        for _,b in pairs(self.frames) do if b:MatchesActiveButtonSpellID(spell) then b:OnEvent(event,...) end end
    else events.OnEvent(self,event,...) end
end
function range:OnLoad() self.actions={}; self:RegisterEvent("ACTION_RANGE_CHECK_UPDATE") end
function usable:OnLoad() self.actions={}; self:RegisterEvent("ACTION_USABLE_CHANGED") end
for _,m in ipairs({range,usable}) do
    function m:RegisterFrame(id,b)
        local frames=self.actions[id] or {}
        if frames[b] then return end
        self.actions[id],frames[b]=frames,b
        if m==range then C_ActionBar.EnableActionRangeCheck(id,true) end
    end
    function m:UnregisterFrame(id,b)
        local frames=self.actions[id]
        if not frames or not frames[b] then return end
        frames[b]=nil
        if m==range then C_ActionBar.EnableActionRangeCheck(id,false) end
    end
end
function range:OnEvent(event,id,...)
    for _,b in pairs(self.actions[id] or {}) do b:OnEvent(event,id,...) end
end
function usable:OnEvent(_,changes)
    for _,v in ipairs(changes) do
        for _,b in pairs(self.actions[v.slot] or {}) do b:UpdateUsable(v.slot,v.usable,v.noMana) end
    end
end
bind("ActionBarButtonEventsDerivedFrameMixin",events)
for key,m in pairs({ButtonEvents=events,ActionEvents=actions,ButtonUpdate=tick,ButtonRangeCheck=range,ButtonUsableWatcher=usable}) do
    local name="ActionBar"..key.."Frame"
    bind(name.."Mixin",m)
    local frame,source=_G[name],rawget(_G,name.."Mixin")
    if frame and source then
        for method in pairs(m) do frame[method]=source[method] end
    end
end

local base,small,action,derived,bar={},{},{},{},{}
-- Blizzard_FrameXML/SecureTemplates.lua. Slot resolution only.
bind("SecureActionButtonMixin",{CalculateAction=function(self,button)
    button=button or SecureButton_GetEffectiveButton(self)
    if self:GetID()<=0 then return SecureButton_GetModifiedAttribute(self,"action",button) or 1 end
    local page=SecureButton_GetModifiedAttribute(self,"actionpage",button)
    if not page then
        if self.isExtra then page=C_ActionBar.GetExtraBarIndex()
        elseif self.buttonType=="MULTICASTACTIONBUTTON" then page=C_ActionBar.GetMultiCastBarIndex()
        else page=C_ActionBar.GetActionBarPage() end
    end
    return self:GetID()+(page-1)*NUM_ACTIONBAR_BUTTONS
end},{CalculateAction=true}) -- source closure misses the harness's modified actionpage
function base:BaseActionButtonMixin_OnLoad()
    FlyoutButtonMixin.OnLoad(self)
    self:UpdateButtonArt()
    self:UpdateFlyout()
    self.NormalTexture:SetDrawLayer("OVERLAY")
    self.PushedTexture:SetDrawLayer("OVERLAY")
end
function base:BaseActionButtonMixin_OnAttributeChanged() self:UpdateFlyout() end
function base:GetShowGrid() return (self:GetAttribute("showgrid") or 0)>0 end
function base:SetShowGrid(show,reason)
    assert(reason)
    if issecure() and self:GetShowGrid()~=show then
        local mask=self:GetAttribute("showgrid") or 0
        self:SetAttribute("showgrid",show and bit.bor(mask,reason) or bit.band(mask,bit.bnot(reason)))
    end
end
function base:UpdateFlyout()
    if not self.HasPopup then return end
    local button=SecureButton_GetEffectiveButton(self)
    local direction=SecureButton_GetModifiedAttribute(self,"flyoutDirection",button)
    local kind=SecureButton_GetModifiedAttribute(self,"type",button)
    if not kind or kind=="action" then
        local slot=self.CalculateAction and self:CalculateAction() or self.action
        if slot then kind=GetActionInfo(slot) end
    end
    if not direction and self.bar then direction=self.bar:GetSpellFlyoutDirection() end
    if direction then self:SetPopupDirection(direction) end
    if kind=="flyout" and SpellFlyout then self:SetPopup(SpellFlyout) else self:ClearPopup() end
end
if not era then
    function base:UpdateButtonArt()
        if not self.SlotArt or not self.SlotBackground then return end
        local show=self.bar and not self.bar.hideBarArt
        self.SlotArt:SetShown(show)
        self.SlotBackground:SetShown(not show)
        local atlas="UI-HUD-ActionBar-IconFrame"..(show and "" or "-AddRow")
        self:SetNormalAtlas(atlas)
        self:SetPushedAtlas(atlas.."-Down")
        for _,tex in ipairs({self.NormalTexture,self.PushedTexture}) do
            tex:SetDrawLayer("OVERLAY")
            tex:SetSize(show and 46 or 51,show and 45 or 51)
        end
    end
else
    function small:ApplyOverrides()
        self.AutoCastOverlay:SetSize(26,26)
        self.AutoCastOverlay.Corners:SetSize(58,58)
    end
end
function small:UpdateButtonArt()
    BaseActionButtonMixin.UpdateButtonArt(self)
    self.NormalTexture:SetSize(35,35)
    self.PushedTexture:SetSize(35,35)
end
function small:SmallActionButtonMixin_OnLoad()
    BaseActionButtonMixin.BaseActionButtonMixin_OnLoad(self)
    self.HotKey:ClearAllPoints()
    self.HotKey:SetPoint("TOPRIGHT",self.hotkeyX or 0,self.hotkeyY or 0)
    self.Count:ClearAllPoints()
    self.Count:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",-3,1)
    self.IconMask:SetSize(45,45)
    self.AutoCastOverlay:SetSize(31,31)
    self.AutoCastOverlay:ClearAllPoints()
    self.AutoCastOverlay:SetPoint("CENTER",0.5,-0.5)
    local quick=self.QuickKeybindHighlightTexture
    if quick then quick:ClearAllPoints(); quick:SetPoint("CENTER"); quick:SetSize(31.6,30.9) end
    for _,k in ipairs({"HighlightTexture","CheckedTexture","NewActionTexture","SpellHighlightTexture","Border","Flash"}) do self[k]:SetSize(31.6,30.9) end
    self.cooldown:ClearAllPoints()
    self.cooldown:SetPoint("TOPLEFT",self.icon,"TOPLEFT",1.7,-1.7)
    self.cooldown:SetPoint("BOTTOMRIGHT",self.icon,"BOTTOMRIGHT",-1,1)
    self:ApplyOverrides()
end

function action:OnLoad()
    self.SetButtonStateBase,self.SetButtonState=self.SetButtonState,self.SetButtonStateOverride
    self.flashing,self.flashtime=0,0
    self:SetAttribute("type","action")
    self:SetAttribute("typerelease","actionrelease")
    for _,name in ipairs({"checkselfcast","checkfocuscast","checkmouseovercast","useparent-unit","useparent-actionpage"}) do self:SetAttribute(name,true) end
    self:RegisterForDrag("LeftButton","RightButton")
    self:RegisterForClicks("AnyUp","LeftButtonDown","RightButtonDown")
    ActionBarButtonEventsFrame:RegisterFrame(self)
    self:UpdateAction()
    self:UpdateHotkeys(self.buttonType)
    local quick=self.QuickKeybindHighlightTexture
    quick:ClearAllPoints()
    quick:SetPoint("CENTER")
    quick:SetSize(46,45)
    ActionButton_UpdateCooldownNumberHidden(self)
end
function action:SetButtonStateOverride(value) self:SetButtonStateBase(value) end
function action:GetPagedID() return self.action end
function action:HasAction() return C_ActionBar.HasAction(self.action) end
function action:SpellFXEnabled() return self.enableSpellFX end
function action:GetActionButtonInfo()
    local t,id,sub=GetActionInfo(self.action)
    local ok,mana=C_ActionBar.IsUsableAction(self.action)
    return {actionType=t,id=id,subType=sub,isUsable=ok,notEnoughMana=mana}
end
function action:MatchesActiveButtonSpellID(spell)
    if not spell then return false end
    local t,id=GetActionInfo(self.action)
    if t=="item" then id=C_ActionBar.GetSpell(self.action) end
    return id==spell
end
function action:UpdateHotkeys(kind)
    local index=kind=="MULTICASTACTIONBUTTON" and self.buttonIndex or self:GetID()
    self.bindingAction=(kind or "ACTIONBUTTON")..index
    if C_GameRules.GetActiveGameMode()==Enum.GameMode.Plunderstorm then self.bindingAction="WOWLABS_"..self.bindingAction end
    local key=GetBindingKey(self.bindingAction) or GetBindingKey("CLICK "..self:GetName()..":LeftButton")
    local text,h=GetBindingText(key,1),self.HotKey
    if text=="" then h:SetText(RANGE_INDICATOR); h:Hide(); return end
    local pad=IsBindingForGamePad(key)
    local prefix=pad and "hotkeyTextGamepad" or "hotkeyTextKeyboard"
    h:SetSize(self:GetWidth()-(pad and 0 or 8),pad and 16 or 10)
    h:SetPoint("TOPRIGHT",self,"TOPRIGHT",self[prefix.."X"] or 0,self[prefix.."Y"] or 0)
    h:SetText(text)
    h:Show()
end
function action:UpdatePressAndHoldAction()
    local hold=false
    if self.action then
        local t,id=GetActionInfo(self.action)
        if t=="spell" then hold=C_Spell.IsPressHoldReleaseSpell(id) end
    end
    self:SetAttribute("pressAndHoldAction",hold)
end
function action:OnAttributeChanged(k,v)
    BaseActionButtonMixin.BaseActionButtonMixin_OnAttributeChanged(self,k,v)
    self:UpdateAction()
end
function action:RegisterActionBarButtonCheckFrames(id)
    ActionBarButtonRangeCheckFrame:RegisterFrame(id,self)
    ActionBarButtonUsableWatcherFrame:RegisterFrame(id,self)
end
function action:UnregisterActionBarButtonCheckFrames(id)
    ActionBarButtonRangeCheckFrame:UnregisterFrame(id,self)
    ActionBarButtonUsableWatcherFrame:UnregisterFrame(id,self)
end
function action:UpdateAction(force)
    local id=self:CalculateAction()
    if self.action==id and not force then return end
    if self.action then self:UnregisterActionBarButtonCheckFrames(self.action) end
    self.action=id
    if id and self:IsVisible() then self:RegisterActionBarButtonCheckFrames(id) end
    C_ActionBar.RegisterActionUIButton(self,id,self.cooldown)
    local assisted=self:UpdateAssistedCombatRotationFrame()
    if not era then self:UpdateCastingAnimation(); self:ClearInterruptDisplay() end
    self:Update()
    if not era then self:UpdatePingAttributes() end
    if self.index and self.bar then self.bar:UpdateShownButtons() end
    if era or not assisted then EventRegistry:TriggerEvent("ActionButton.OnActionChanged",self) end
end
function action:UpdateAssistedCombatRotationFrame()
    local show=C_ActionBar.IsAssistedCombatAction(self.action)
    if show and not self.AssistedCombatRotationFrame then
        self.AssistedCombatRotationFrame=CreateFrame("Frame",nil,self,"ActionBarButtonAssistedCombatRotationTemplate")
    end
    if self.AssistedCombatRotationFrame then self.AssistedCombatRotationFrame:UpdateState() end
    if not era then return show end
end
function action:UpdateState()
    local id=self.action
    self:SetChecked((C_ActionBar.IsCurrentAction(id) or C_ActionBar.IsAutoRepeatAction(id)) and not C_ActionBar.IsAutoCastPetAction(id))
end
function action:UpdateUsable(id,ok,mana)
    assertsafe(id==nil or id==self.action)
    if ok==nil or mana==nil then ok,mana=C_ActionBar.IsUsableAction(self.action) end
    local v=ok and 1 or mana and 0.5 or 0.4
    self.icon:SetVertexColor(v,v,(ok or mana) and 1 or 0.4)
    local locked=C_LevelLink and C_LevelLink.IsActionLocked(self.action)
    if locked then self.icon:SetDesaturated(true) end
    if self.LevelLinkLockIcon then self.LevelLinkLockIcon:SetShown(locked) end
    self:EvaluateState()
end
function action:UpdateCount() self.Count:SetText(C_ActionBar.GetActionDisplayCount(self.action,self.maxDisplayCount)) end
function action:UpdateHighlightMark()
    if self.NewActionTexture then self.NewActionTexture:SetShown(GetNewActionHighlightMark(self.action)) end
end
bind(nil,{SharedActionButton_RefreshSpellHighlight=function(b,show)
    b.SpellHighlightTexture:SetShown(show)
    if show then b.SpellHighlightAnim:Play() else b.SpellHighlightAnim:Stop() end
end})
function action:UpdateSpellHighlightMark()
    if self.SpellHighlightTexture and self.SpellHighlightAnim then SharedActionButton_RefreshSpellHighlight(self,GetOnBarHighlightMark(self.action)) end
end
function action:UpdateSpellAlert()
    local t,id=GetActionInfo(self.action)
    if (t=="spell" or t=="macro") and C_SpellActivationOverlay.IsSpellOverlayed(id) then ActionButtonSpellAlertManager:ShowAlert(self)
    else ActionButtonSpellAlertManager:HideAlert(self) end
    self:EvaluateTutorials(t,id)
end
function action:UpdateFlyout(down) BaseActionButtonMixin.UpdateFlyout(self,down) end
local function clear(b) ClearActionButtonCooldowns(b.cooldown,b.chargeCooldown,b.lossOfControlCooldown) end
function action:Update()
    local id=self.action
    local texture=C_ActionBar.GetActionTexture(id)
    self.icon:SetDesaturated(false)
    if C_ActionBar.HasAction(id) then
        if not self.eventsRegistered then ActionBarActionEventsFrame:RegisterFrame(self); self.eventsRegistered=true end
        self:UpdateState()
        self:UpdateUsable()
        self:UpdateProfessionQuality()
        self:UpdateTypeOverlay()
        ActionButton_UpdateCooldown(self)
        self:UpdateFlash()
        self:UpdateHighlightMark()
        self:UpdateSpellHighlightMark()
    else
        if self.eventsRegistered then ActionBarActionEventsFrame:UnregisterFrame(self); self.eventsRegistered=nil end
        clear(self)
        self:ClearFlash()
        self:SetChecked(false)
        self:ClearProfessionQuality()
        self:ClearTypeOverlay()
        if self.LevelLinkLockIcon then self.LevelLinkLockIcon:Hide() end
    end
    self:UpdatePressAndHoldAction()
    if self.Border then
        if C_ActionBar.IsEquippedAction(id) then self.Border:SetVertexColor(0,1,0,0.5); self.Border:Show() else self.Border:Hide() end
    end
    if self.Name then self.Name:SetText(C_ActionBar.UsesActionText(id) and C_ActionBar.GetActionText(id) or "") end
    if texture then
        self.icon:SetTexture(texture)
        self.icon:Show()
        self:UpdateCount()
    else
        self.Count:SetText("")
        self.icon:Hide()
        clear(self)
        if self.HotKey:GetText()==RANGE_INDICATOR then self.HotKey:Hide() else self.HotKey:SetVertexColor(ACTIONBAR_HOTKEY_FONT_COLOR:GetRGB()) end
    end
    self:UpdateFlyout()
    self:UpdateSpellAlert()
    if GameTooltip:GetOwner()==self then self:SetTooltip() end
    self.feedback_action=id
end
function action:OnShow()
    self:CheckNeedsUpdate()
    if self.action then self:Update(); self:RegisterActionBarButtonCheckFrames(self.action) end
end
function action:OnHide()
    self:CheckNeedsUpdate()
    if self.action then self:UnregisterActionBarButtonCheckFrames(self.action) end
end
function action:CheckNeedsUpdate()
    local need=(self.stateDirty or self.flashDirty or self:IsFlashing()) and self:IsVisible()
    if self.needsUpdate==need then return end
    if need then ActionBarButtonUpdateFrame:RegisterFrame(self) else ActionBarButtonUpdateFrame:UnregisterFrame(self) end
    self.needsUpdate=need
end
function action:OnUpdate(dt)
    if self.stateDirty then self:UpdateState(); self.stateDirty=nil end
    if self.flashDirty then self:UpdateFlash(); self.flashDirty=nil end
    if self:IsFlashing() then
        local left=self.flashtime-dt
        if left<=0 then
            left=ATTACK_BUTTON_FLASH_TIME+(-left>=ATTACK_BUTTON_FLASH_TIME and 0 or left)
            self.Flash:SetShown(not self.Flash:IsShown())
        end
        self.flashtime=left
    end
    self:CheckNeedsUpdate()
end
function action:IsFlashing() return self.flashing==1 and 1 or nil end
function action:StartFlash()
    self.flashing,self.flashtime=1,0
    self:UpdateState()
    self:CheckNeedsUpdate()
end
function action:StopFlash()
    self.flashing=0
    self.Flash:Hide()
    self:UpdateState()
    self:CheckNeedsUpdate()
end
function action:ClearFlash()
    if self.AutoCastOverlay then self.AutoCastOverlay:ShowAutoCastEnabled(false); self.AutoCastOverlay:Hide() end
end
function action:UpdateFlash()
    local slot=self.action
    local t,id,sub=GetActionInfo(slot)
    if C_ActionBar.IsAttackAction(slot) and C_ActionBar.IsCurrentAction(slot) or C_ActionBar.IsAutoRepeatAction(slot) then
        self:StartFlash()
        self:GetCheckedTexture():SetAlpha(sub=="pet" and 0.5 or 1)
    else self:StopFlash() end
    if self.AutoCastOverlay then
        local lock=t=="outfit" and C_TransmogOutfitInfo.IsLockedOutfit(id)
            or C_ActionBar.IsEquippedGearOutfitAction(slot) and C_TransmogOutfitInfo.IsEquippedGearOutfitLocked()
        self.AutoCastOverlay:SetShown(lock or C_ActionBar.IsAutoCastPetAction(slot))
        self.AutoCastOverlay:ShowAutoCastEnabled(lock or C_ActionBar.IsEnabledAutoCastPetAction(slot))
    end
end

function action:CreateTextureOverlayFrame()
    return CreateFrame("Frame",nil,self,"ActionButtonTextureOverlayTemplate")
end
function action:ClearProfessionQuality()
    if self.ProfessionQualityOverlayFrame then self.ProfessionQualityOverlayFrame:Hide() end
end
function action:UpdateProfessionQuality()
    local quality=C_ActionBar.IsItemAction(self.action) and C_ActionBar.GetProfessionQualityInfo and C_ActionBar.GetProfessionQualityInfo(self.action)
    if not quality then self:ClearProfessionQuality() return end
    if not self.ProfessionQualityOverlayFrame then
        self.ProfessionQualityOverlayFrame=self:CreateTextureOverlayFrame()
        self.ProfessionQualityOverlayFrame:SetPoint("TOPLEFT",14,-14)
    end
    self.ProfessionQualityOverlayFrame:Show()
    self.ProfessionQualityOverlayFrame.Texture:SetAtlas(quality.iconInventory,TextureKitConstants.UseAtlasSize)
end
function action:GetOrCreateTypeOverlay(atlas)
    local overlay=self.TypeIconOverlayFrame
    if not overlay then
        overlay=self:CreateTextureOverlayFrame()
        self.TypeIconOverlayFrame=overlay
        overlay:SetPoint("CENTER",self,"BOTTOM",0,3)
        overlay:SetFrameLevel(self:GetFrameLevel()+100)
        overlay.Texture:SetSize(21,24)
    end
    overlay.Texture:SetAtlas(atlas,TextureKitConstants.IgnoreAtlasSize)
    return overlay
end
function action:ClearTypeOverlay()
    if self.TypeIconOverlayFrame then self.TypeIconOverlayFrame:Hide() end
end
function action:UpdateTypeOverlay()
    self:ClearTypeOverlay()
    local strategy,types=GameRulesUtil.GetActionButtonTypeOverlayStrategy(),GameRulesUtil.ActionButtonTypeOverlayStrategy
    if strategy~=types.HighlightMana and strategy~=types.ManaAndEnergy then return end
    local atlas=strategy==types.HighlightMana and "plunderstorm-icon-utility" or nil
    local kind,id=GetActionInfo(self.action)
    if kind=="spell" and id then
        for _,cost in pairs(C_Spell.GetSpellPowerCost(id) or {}) do
            if cost.type==Enum.PowerType.Mana then atlas="plunderstorm-icon-offensive" break end
            if cost.type==Enum.PowerType.Energy then atlas="plunderstorm-icon-utility" end
        end
    end
    if atlas then self:GetOrCreateTypeOverlay(atlas):Show() end
end
function action:SetTooltip()
    if GetCVar("UberTooltips")=="1" or KeybindFrames_InQuickKeybindMode() then GameTooltip_SetDefaultAnchor(GameTooltip,self)
    elseif self.bar and (self.bar==MultiBarBottomRight or self.bar==MultiBarRight or self.bar==MultiBarLeft) then
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
    else GameTooltip:SetOwner(self,"ANCHOR_RIGHT") end
    self.UpdateTooltip=GameTooltip:SetAction(self.action) and self.SetTooltip or nil
end
local function hover(self,active)
    local owner=active and self or nil
    ActionBarButtonEventsFrame.tooltipOwner,ActionBarActionEventsFrame.tooltipOwner=owner,owner
    if self.bindingAction then ActionButtonBindingHighlightCallbackRegistry:TriggerEvent(self.bindingAction,active) end
end
function action:OnEnter()
    if self.NewActionTexture then ClearNewActionHighlight(self.action) self:UpdateAction(true) end
    self:SetTooltip()
    hover(self,true)
end
function action:OnLeave() GameTooltip:Hide() hover(self,false) end
function action:OnDragStart()
    if Settings.GetValue("lockActionBars") and not IsModifiedClick("PICKUPACTION") then return end
    PickupAction(self.action,IsAnyIconSelectorPopupFrameShown())
    SpellFlyout:Hide()
    self:UpdateState()
    self:UpdateFlash()
end
function action:OnReceiveDrag()
    PlaceAction(self.action)
    self:UpdateState()
    self:UpdateFlash()
end
function action:TriggerSecureClick(button,down) SecureActionButton_OnClick(self,button,down,false,true) end
function action:OnClick(button,down)
    if KeybindFrames_InQuickKeybindMode() then
        if GetCursorInfo() then C_ActionBar.PutActionInSlot(self:CalculateAction(button)) end
    elseif button=="RightButton" and C_ActionBar.IsAutoCastPetAction(self.action) then
        if not down then C_ActionBar.ToggleAutoCastPetAction(self.action) end
    else
        local locked=Settings.GetValue("lockActionBars")
        if down and (locked and IsModifiedClick("PICKUPACTION") and not GetCursorInfo()
            or not locked and self:GetAttribute("pressAndHoldAction")) then return end
        if era then SecureActionButton_OnClick(self,button,down,false,true) else self:TriggerSecureClick(button,down) end
    end
end
function derived:ActionBarActionButtonDerivedMixin_OnClick(button,down)
    ActionBarActionButtonMixin.OnClick(self,button,down)
    QuickKeybindButtonTemplateMixin.QuickKeybindButtonOnClick(self,button,down)
end

-- Shared/ActionButtonComponentTemplate.xml assigns methods and completion
-- scripts to animation groups. The census only supplies the groups.
local function finishScript(group,mixin)
    if not rawget(group,"OnFinished") then group.OnFinished=mixin.OnFinished end
    if not group:GetScript("OnFinished") then group:SetScript("OnFinished",group.OnFinished) end
end
local cast={}
function cast:SetupAnimAtlases(channel)
    local fill=self.Fill
    fill.CastFill:SetAtlas(channel and "UI-HUD-ActionBar-Channel-Fill" or "UI-HUD-ActionBar-Cast-Fill",true)
    fill.InnerGlowTexture:SetAtlas(channel and "UI-HUD-ActionBar-Channel-InnerGlow" or "UI-HUD-ActionBar-Casting-InnerGlow",true)
    fill.CastFill:SetPoint("CENTER",channel and 45 or -45,0)
    fill.CastingAnim.CastFillTranslation:SetOffset(channel and -43 or 43,0)
end
function cast:Setup(kind,resume)
    local query=(kind==2 or kind==3) and UnitChannelInfo or UnitCastingInfo
    local _,_,_,start,stop=query("player")
    self.EndBurst:Hide()
    self.Fill.CastFill:ClearAllPoints()
    local anim=self.Fill.CastingAnim
    local elapsed=not era and anim:GetElapsed()
    anim:Stop()
    self.EndBurst.FinishCastAnim:Stop()
    if era then cast.SetupAnimAtlases(self,kind==2) else self:SetupAnimAtlases(kind==2) end
    local duration=kind~=3 and (not start or not stop) and 0 or (stop-start)/1000
    anim.CastFillTranslation:SetDuration(duration)
    if resume and not era then anim:Play(false,elapsed) else anim:Play() end
    self:Show()
end
function cast:GetCooldownFrameAlpha() return 1 end
function cast:OnHide()
    local b=self:GetParent()
    b:ClearReticle()
    b.cooldown:SetSwipeColor(0,0,0,era and 1 or self:GetCooldownFrameAlpha())
    ActionButton_UpdateCooldown(b)
end
function cast:FinishAnimAndPlayBurst()
    self.Fill.CastingAnim:Stop()
    self.Fill.CastingAnim:OnFinished()
end
bind("ActionButtonCastingAnimFrameMixin",cast)
bind("ActionButtonCastingAnimationFillMixin",{OnFinished=function(self)
    local burst=self:GetParent():GetParent().EndBurst
    burst:Show()
    burst.FinishCastAnim:Play()
end})
bind("ActionButtonCastingFinishAnimMixin",{OnFinished=function(self)
    local frame=self:GetParent():GetParent()
    frame:Hide()
    local b=frame:GetParent()
    b:StopSpellCastAnim(false,b.actionButtonCastType)
end})
bind("ActionButtonInterruptFrameMixin",{
    OnShow=function(self) self.Base.AnimIn:Play() self.Highlight.AnimIn:Play() end,
    OnHide=function(self) self.Base.AnimIn:Stop() self.Highlight.AnimIn:Stop() end,
})
bind("ActionButtonInterruptAnimInMixin",{OnFinished=function(self) self:GetParent():GetParent():Hide() end})
bind("ActionButtonTargetReticleFrameMixin",{Setup=function(self) self.HighlightAnim:Play() self:Show() end})
bind("ActionButtonCooldownFlashMixin",{Setup=function(self) self.FlashAnim:Play() self:Show() end})
bind("ActionButtonCooldownFlashAnimMixin",{OnFinished=function(self) self:GetParent():Hide() end})
function action:ClearReticle()
    if self:SpellFXEnabled() and self.TargetReticleAnimFrame:IsShown() then self.TargetReticleAnimFrame:Hide() end
end
action.StopTargettingReticleAnim=action.ClearReticle
function action:ClearInterruptDisplay()
    if self:SpellFXEnabled() and self.InterruptDisplay:IsShown() then self.InterruptDisplay:Hide() end
end
function action:PlaySpellCastAnim(kind,resume)
    if not self:SpellFXEnabled() then return end
    self.cooldown:SetSwipeColor(0,0,0,0)
    self.hideCooldownFrame=true
    self:ClearInterruptDisplay()
    self:ClearReticle()
    if era then self.SpellCastAnimFrame:Setup(kind) else self.SpellCastAnimFrame:Setup(kind,resume) end
    self.actionButtonCastType=kind
end
function action:StopSpellCastAnim(force,kind)
    if not self:SpellFXEnabled() then return end
    self:StopTargettingReticleAnim()
    if self.actionButtonCastType~=kind then return end
    if force then self.SpellCastAnimFrame:Hide()
    elseif self.SpellCastAnimFrame.Fill.CastingAnim:IsPlaying() then self.SpellCastAnimFrame:FinishAnimAndPlayBurst() end
    self.actionButtonCastType=nil
end
function action:PlayTargettingReticleAnim()
    if not self:SpellFXEnabled() then return end
    self:ClearInterruptDisplay()
    if not C_ActionBar.IsAssistedCombatAction(self.action) then self.TargetReticleAnimFrame:Setup() end
end
function action:PlaySpellInterruptedAnim()
    if not self:SpellFXEnabled() then return end
    self:StopSpellCastAnim(true,self.actionButtonCastType)
    self:ClearInterruptDisplay()
    self.InterruptDisplay:Show()
end
function action:UpdateCastingAnimation()
    local kind,id=GetActionInfo(self.action)
    if self:HasAction() and kind=="spell" and id then
        local channel,empowered=select(8,UnitChannelInfo("player"))
        if channel==id then self:PlaySpellCastAnim(empowered and 3 or 2,true) return end
        if select(9,UnitCastingInfo("player"))==id then self:PlaySpellCastAnim(1,true) return end
    end
    for i=1,3 do self:StopSpellCastAnim(true,i) end
end
function action:OnActionBarSlotChanged()
    ClearNewActionHighlight(self.action,true)
    self:UpdateAction(true)
end
function action:OnEvent(event,a,b,c,d)
    if event=="ACTIONBAR_SLOT_CHANGED" then
        if a==0 or a==tonumber(self.action) then
            if era then action.OnActionBarSlotChanged(self) else self:OnActionBarSlotChanged() end
        end
    elseif event=="PLAYER_ENTERING_WORLD" or event=="SPELL_UPDATE_ICON" or event=="PET_STABLE_SHOW" or event=="PET_STABLE_UPDATE" then self:Update()
    elseif event=="UPDATE_BINDINGS" or event=="GAME_PAD_ACTIVE_CHANGED" then self:UpdateHotkeys(self.buttonType)
    elseif event=="UNIT_FLAGS" or event=="UNIT_AURA" or event=="PET_BAR_UPDATE" then
        self.flashDirty,self.stateDirty=true,true
        self:CheckNeedsUpdate()
    elseif event=="ACTION_RANGE_CHECK_UPDATE" then ActionButton_UpdateRangeIndicator(self,c,b)
    elseif event=="SPELL_UPDATE_CHARGES" then self:UpdateCount()
    elseif event=="PLAYER_MOUNT_DISPLAY_CHANGED" then self:UpdateUsable()
    elseif event=="UPDATE_SHAPESHIFT_FORM" or event=="UPDATE_SUMMONPETS_ACTION" and GetActionInfo(self.action)=="summonpet" then
        local tex=C_ActionBar.GetActionTexture(self.action)
        if tex then self.icon:SetTexture(tex) end
    elseif event=="ACTIONBAR_UPDATE_STATE" or event=="TRADE_SKILL_SHOW" or event=="TRADE_SKILL_CLOSE" or event=="ARCHAEOLOGY_CLOSED"
        or (event=="UNIT_ENTERED_VEHICLE" or event=="UNIT_EXITED_VEHICLE") and a=="player"
        or event=="COMPANION_UPDATE" and a=="MOUNT" then self:UpdateState()
    elseif event=="LOSS_OF_CONTROL_UPDATE" then ActionButton_UpdateCooldown(self)
    elseif event=="ACTIONBAR_UPDATE_COOLDOWN" or event=="LOSS_OF_CONTROL_ADDED" then
        ActionButton_UpdateCooldown(self)
        if GameTooltip:GetOwner()==self then self:SetTooltip() end
    elseif event=="UNIT_INVENTORY_CHANGED" and a=="player" or event=="LEARNED_SPELL_IN_SKILL_LINE" then
        if GameTooltip:GetOwner()==self then self:SetTooltip() end
    elseif event=="PLAYER_ENTER_COMBAT" and C_ActionBar.IsAttackAction(self.action) or event=="START_AUTOREPEAT_SPELL" and C_ActionBar.IsAutoRepeatAction(self.action) then self:StartFlash()
    elseif event=="PLAYER_LEAVE_COMBAT" and C_ActionBar.IsAttackAction(self.action) or event=="STOP_AUTOREPEAT_SPELL" and self:IsFlashing() and not C_ActionBar.IsAttackAction(self.action) then self:StopFlash()
    elseif event=="UNIT_SPELLCAST_INTERRUPTED" then self:PlaySpellInterruptedAnim()
    elseif event=="UNIT_SPELLCAST_START" then self:PlaySpellCastAnim(1)
    elseif event=="UNIT_SPELLCAST_STOP" or event=="UNIT_SPELLCAST_SUCCEEDED" then
        self:StopSpellCastAnim(event=="UNIT_SPELLCAST_STOP",1)
        self:StopTargettingReticleAnim()
    elseif event=="UNIT_SPELLCAST_RETICLE_TARGET" then self:PlayTargettingReticleAnim()
    elseif event=="UNIT_SPELLCAST_RETICLE_CLEAR" or event=="UNIT_SPELLCAST_SENT" or event=="UNIT_SPELLCAST_FAILED" then self:StopTargettingReticleAnim()
    elseif event=="UNIT_SPELLCAST_CHANNEL_START" then self:PlaySpellCastAnim(2)
    elseif event=="UNIT_SPELLCAST_CHANNEL_STOP" then self:StopSpellCastAnim(false,2)
    elseif event=="UNIT_SPELLCAST_EMPOWER_START" then self:PlaySpellCastAnim(3)
    elseif event=="UNIT_SPELLCAST_EMPOWER_STOP" then
        if d then self:StopSpellCastAnim(false,3) else self:PlaySpellInterruptedAnim() end
    elseif event=="AssistedCombatManager.OnSetActionSpell" then self:UpdateAssistedCombatRotationFrame()
    end
end
for _,key in ipairs({"OnLoad","OnEnter","OnLeave","OnDragStart","OnShow","OnHide","OnReceiveDrag","OnEvent","OnAttributeChanged"}) do
    local parent,child="BaseActionButtonMixin_"..key,"ActionBarActionButtonDerivedMixin_"..key
    if key=="OnEnter" or key=="OnLeave" or key=="OnDragStart" then
        base[parent]=function(self) FlyoutButtonMixin[key](self) end
    end
    if base[parent] and key~="OnAttributeChanged" then
        bar["ActionBarButtonMixin_"..key]=function(self)
            BaseActionButtonMixin[parent](self)
            ActionBarActionButtonDerivedMixin[child](self)
        end
    end
    derived[child]=function(self,...)
        if key=="OnAttributeChanged" then ActionBarActionButtonMixin[key](self)
        else ActionBarActionButtonMixin[key](self,...) end
        if key=="OnEnter" or key=="OnLeave" or key=="OnShow" or key=="OnHide" then
            QuickKeybindButtonTemplateMixin["QuickKeybindButton"..key](self)
        end
    end
end
function derived:ActionBarActionButtonDerivedMixin_OnPostClick() ActionBarActionButtonMixin.UpdateState(self) end
bind("BaseActionButtonMixin",base)
bind("SmallActionButtonMixin",small)
-- Local UI files close over the private secure dispatcher. Use the harness
-- dispatcher for simulated clicks so native actions remain observable defaults.
-- Forever's source drag callback also closes over a separate icon selector count.
local clicks={OnClick=true,TriggerSecureClick=true,OnDragStart=not era}
bind("ActionBarActionButtonMixin",action,clicks)
bind("ActionBarActionButtonDerivedMixin",derived,{ActionBarActionButtonDerivedMixin_OnClick=true,ActionBarActionButtonDerivedMixin_OnDragStart=not era})
bind("ActionBarActionButtonDerivedMixin",action,clicks)
for _,name in ipairs({"ActionBarActionButtonMixin","ActionBarActionButtonDerivedMixin"}) do
    st.clientHooks[name..".EvaluateState"]=true
    st.clientHooks[name..".EvaluateTutorials"]=true
end
st.clientHooks["ActionBarActionButtonDerivedMixin.ActionBarActionButtonDerivedMixin_OnDragStop"]=true
local setupCast=ActionButtonCastingAnimFrameMixin.Setup
function ActionButtonCastingAnimFrameMixin:Setup(...)
    finishScript(self.Fill.CastingAnim,ActionButtonCastingAnimationFillMixin)
    finishScript(self.EndBurst.FinishCastAnim,ActionButtonCastingFinishAnimMixin)
    setupCast(self,...)
end
local showInterrupt=ActionButtonInterruptFrameMixin.OnShow
function ActionButtonInterruptFrameMixin:OnShow()
    finishScript(self.Base.AnimIn,ActionButtonInterruptAnimInMixin)
    showInterrupt(self)
end
local setupFlash=ActionButtonCooldownFlashMixin.Setup
function ActionButtonCooldownFlashMixin:Setup()
    -- The XML declares the mixin without an OnFinished script for this group.
    if not rawget(self.FlashAnim,"OnFinished") then self.FlashAnim.OnFinished=ActionButtonCooldownFlashAnimMixin.OnFinished end
    setupFlash(self)
end
bind("ActionBarButtonMixin",bar)

-- Both clients' SecureTemplates.lua. Resolve the phase and the receiver in
-- the fake client only. Native actions and secure snippets require live evidence.
local native={}
for name in ("menu togglemenu actionbar action actionrelease pet flyout multispell spell toy item equipmentset macro cancelaura leavevehicle destroytotem stop target focus assist maintank mainassist click raidtarget worldmarker teleporthome returnhome visithouse outfit"):gmatch("%S+") do
    native[name]=true
end
local function keyDown(frame)
    local value=SecureButton_GetAttribute(frame,"useOnKeyDown")
    if value==nil then return GetCVarBool("ActionButtonUseKeyDown") end
    return value
end
local function resolve(frame,button,down)
    if down then button=SecureButton_GetModifiedAttribute(frame,"downbutton",button) or button end
    local unit=SecureButton_GetModifiedUnit(frame,button)
    if unit then
        local key
        if UnitCanAttack("player",unit) then key="harmbutton"
        elseif UnitCanAssist("player",unit) then key="helpbutton" end
        local alternate=key and SecureButton_GetModifiedAttribute(frame,key,button)
        if alternate and alternate~=button then
            button=alternate
            unit=SecureButton_GetModifiedUnit(frame,button)
        end
        if unit and unit~="none" and not UnitExists(unit) then return end
    end
    if type(button)=="string" then return button,unit end
end
local function click(frame,input,down,key,secure)
    local hold=SecureButton_GetAttribute(frame,"pressAndHoldAction")
    local early=not (secure and not key) and (SecureActionButton_ShouldUseOnKeyDown(frame) or hold)
    local normal=(down and early) or (not down and not early)
    if not normal and (down or not (hold or GetCVarBool("ActionButtonUseKeyHeldSpell"))) then return false end
    local button,unit=resolve(frame,input,down)
    if not button then return true end
    local function read(name) return SecureButton_GetModifiedAttribute(frame,name,button) end
    local action=read(normal and "type" or "typerelease")
    local unsupported=native[action]
    if action=="attribute" then
        local target=read("attribute-frame") or frame
        local name=read("attribute-name")
        if name then target:SetAttribute(name,read("attribute-value")) end
    elseif action and not unsupported then
        local handler=read("_"..action) or rawget(frame,action)
        if type(handler)=="function" then
            local previous=st.taintedExec
            st.taintedExec=true
            local press
            if normal then press=down and key end
            local ok,err=pcall(handler,frame,unit,button,press,down)
            st.taintedExec=previous
            if not ok then error(err,0) end
        elseif type(handler)=="string" then unsupported=true end
    end
    if st.onDefault and (unsupported or normal and (read("target-slot") or read("target-item"))) then
        st.onDefault("SecureActionButton_OnClick",action,button)
    end
    return true
end
bind(nil,{SecureActionButton_ShouldUseOnKeyDown=keyDown,SecureActionButton_OnClick=click},
    {SecureActionButton_ShouldUseOnKeyDown=true,SecureActionButton_OnClick=true})
