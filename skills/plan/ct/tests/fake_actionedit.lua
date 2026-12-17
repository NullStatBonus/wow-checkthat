-- Forever Blizzard_GamepadActionBars/{ActionBarEditFrame,ActionBindingUtil}.lua.
-- Slot, cursor and input operations belong to the caller's client.
local st,installed=...
local function bind(name,methods)
    local t=_G
    for part in name:gmatch("[^.]+") do
        t=rawget(t,part)
        if not t then return end
    end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_actionedit.lua"
            installed[#installed+1]=path
        end
    end
end
local function fail(message)
    UIErrorsFrame:AddMessage(message,RED_FONT_COLOR:GetRGB())
    return false
end
local function valid(slot,pet)
    if pet then return C_GamepadUI.IsValidGamepadPossessBarStorageSlotIndex(slot) end
    return C_GamepadUI.IsValidGamepadActionStorageSlotIndex(slot)
end
local function same(a,b)
    if #a~=#b then return false end
    for i=1,#a do if a[i]~=b[i] then return false end end
    return true
end
local function assign(pet)
    return function(slot,pick,...)
        if pet then
            if not IsPetActive() then return fail(GAMEPAD_BIND_FAILURE_NO_ACTIVE_PET) end
            if UnitIsCharmed("pet") then return fail(GAMEPAD_POSSESS_BAR_MODIFICATION_NOT_POSSIBLE) end
        end
        if not valid(slot,pet) then
            return fail(pet and GAMEPAD_BIND_FAILURE_INVALID_POSSESS_SLOT or GAMEPAD_BIND_FAILURE_INVALID_STANDARD_SLOT)
        end
        if pick then ClearCursor(); pick(...) end
        local cursor={GetCursorInfo()}
        if #cursor==0 then return fail(GAMEPAD_BIND_FAILURE_NO_ACTION_ON_CURSOR) end
        local success
        if pet then
            if cursor[1]~="petaction" then
                fail(GAMEPAD_BIND_FAILURE_NON_PET_ACTION)
                ClearCursor()
                return false
            end
            local before={GetPetActionInfo(slot)}
            PickupPetAction(slot)
            success=not same(before,{GetPetActionInfo(slot)}) or #{GetCursorInfo()}==0
        else
            PlaceAction(slot)
            success=not same(cursor,{GetCursorInfo()})
        end
        ClearCursor()
        return success or fail(GAMEPAD_BIND_FAILURE_GENERIC_FAIL)
    end
end
bind("GamepadActionBarBindingUtil",{
    AssignActionToGamepadStandardSlot=assign(false),
    AssignActionToGamepadPossessBarSlot=assign(true),
    ClearActionFromGamepadSlot=function(slot,pet)
        if not valid(slot,pet) then return end
        if pet and UnitIsCharmed("pet") then fail(GAMEPAD_POSSESS_BAR_MODIFICATION_NOT_POSSIBLE); return end
        if pet then PickupPetAction(slot) else PickupAction(slot) end
        ClearCursor()
    end,
    GetUnbindErrorMessage=function(info)
        if (info[1]=="petaction" and PetHasActionBar()) or (info[1]=="flyout" and info[2]==253) then
            return ERR_GAMEPAD_CANNOT_CLEAR_ACTION
        end
    end,
})
local E,moves={},{}
local holding,selecting,binding="PLACE_OR_CLEAR_HELD_ACTION","SELECT_ACTION_TO_PICKUP","BIND_ACTION"
function E:GetTooltip() return self.ActionTooltip end
function E:RepositionActionDisplayTooltip()
    local tip=self:GetTooltip()
    tip:ClearAllPoints()
    tip:SetPoint("TOPLEFT",self.BindingInfoFrame,"TOPRIGHT",5,-15)
end
function E:UpdateActionDisplay(name,icon,set,...)
    self.BindingInfoFrame.ActionName:SetText(name)
    self.BindingInfoFrame.ActionIcon:SetTexture(icon)
    local tip=self:GetTooltip()
    tip:Show()
    tip:SetOwner(self,"ANCHOR_NONE")
    tip:ClearLines()
    if set then set(tip,...); self:RepositionActionDisplayTooltip() else tip:Hide() end
end
function E:DisplaySpellBookItem(index,bank)
    local info=C_SpellBook.GetSpellBookItemInfo(index,bank)
    self:UpdateActionDisplay(info.name,info.iconID,GameTooltip.SetSpellBookItem,index,bank)
    local t=Enum.SpellBookItemType
    self.displayedActionType=({[t.PetAction]="PETACTION",[t.Flyout]="FLYOUT",[t.Spell]="SPELL"})[info.itemType] or "UNSPECIFIED"
end
function E:DisplayItemAction(id)
    local name,_,_,_,_,_,_,_,_,icon=C_Item.GetItemInfo(id)
    self:UpdateActionDisplay(name,icon,GameTooltip.SetItemByID,id)
    self.displayedActionType="ITEM"
end
function E:DisplaySpellAction(id)
    local info=C_Spell.GetSpellInfo(id)
    self:UpdateActionDisplay(info.name,info.iconID,GameTooltip.SetSpellByID,id)
    self.displayedActionType="SPELL"
end
function E:DisplayMacroAction(id)
    local name,icon=GetMacroInfo(id)
    self:UpdateActionDisplay(name,icon,nil,nil)
    self.displayedActionType="MACRO"
end
function E:DisplayEquipmentSetAction(id)
    local name,icon=C_EquipmentSet.GetEquipmentSetInfo(id)
    self:UpdateActionDisplay(name,icon,GameTooltip.SetEquipmentSet,id)
    self.displayedActionType="EQUIPMENTSET"
end
function E:DisplayOutfitAction(id)
    if id==0 then
        local spell=Constants.TransmogOutfitDataConsts.CLEAR_TRANSMOG_OUTFIT_MANUAL_SPELL_ID
        self:UpdateActionDisplay(rawget(_G,"name"),C_Spell.GetSpellInfo(spell).iconID,GameTooltip.SetSpellByID,spell)
    else
        local info=C_TransmogOutfitInfo.GetOutfitInfo(id)
        self:UpdateActionDisplay(info.name,info.icon,GameTooltip.SetOutfit,id)
    end
    self.displayedActionType="OUTFIT"
end
function E:SetDisplayedActionPickupInfo(fn,...)
    self.pickupFunc,self.pickupParams=fn,{...}
end
local function action(kind,pickup)
    local display=kind=="SpellBookItem" and "DisplaySpellBookItem" or "Display"..kind.."Action"
    local function prepare(self,...)
        self[display](self,...)
        self:SetDisplayedActionPickupInfo(pickup(),...)
    end
    E["Bind"..kind]=function(self,...)
        prepare(self,...)
        self:EnterBindingMode()
    end
    return prepare
end
local spell=action("Spell",function() return C_Spell.PickupSpell end)
local book=action("SpellBookItem",function() return C_SpellBook.PickupSpellBookItem end)
local set=action("EquipmentSet",function() return C_EquipmentSet.PickupEquipmentSet end)
local item=action("Item",function() return C_Item.PickupItem end)
local macro=action("Macro",function() return PickupMacro end)
local outfit=action("Outfit",function() return C_TransmogOutfitInfo.PickupOutfit end)
function E:UpdateSelectedMoveDisplay_Spell(a) spell(self,a[4]) end
function E:UpdateSelectedMoveDisplay_PetAction(a) book(self,a[3],Enum.SpellBookSpellBank.Pet) end
function E:UpdateSelectedMoveDisplay_Flyout(a) book(self,a[4],Enum.SpellBookSpellBank.Player) end
function E:UpdateSelectedMoveDisplay_EquipmentSet(a) set(self,(C_EquipmentSet.GetEquipmentSetID(a[2]))) end
function E:UpdateSelectedMoveDisplay_Item(a) item(self,a[2]) end
function E:UpdateSelectedMoveDisplay_Macro(a) macro(self,a[2]) end
function E:UpdateSelectedMoveDisplay_Outfit(a) outfit(self,a[2]) end
for key,fn in pairs(E) do
    local kind=key:match("^UpdateSelectedMoveDisplay_(.+)")
    if kind then moves[kind:lower()]=fn end
end
function E:RestoreSlot(slot,pet)
    if pet then PickupPetAction(slot) else PlaceAction(slot) end
end
local function pickup(self,slot,pet,report)
    if pet then PickupPetAction(slot) else PickupAction(slot) end
    local info={GetCursorInfo()}
    if #info==0 then
        if report then fail(GAMEPAD_MOVE_ACTION_FAILURE_NO_PICK_UP) end
        return
    end
    if info[1]=="petaction" and info[3]==0 then
        self:RestoreSlot(slot,pet)
        fail(GAMEPAD_MOVE_ACTION_FAILURE_UNKNOWN_PET_ACTION)
        return
    end
    return info
end
function E:SelectActionToPickupCapturedInputHandler(slot,pet)
    ClearCursor()
    if not valid(slot,pet) then return false end
    if #{(pet and GetPetActionInfo or GetActionInfo)(slot)}==0 then
        return fail(GAMEPAD_EDIT_FRAME_ATTEMPTED_MOVE_EMPTY_SLOT)
    end
    local info=pickup(self,slot,pet,true)
    if not info then return false end
    local display=self.EDIT_FRAME_MOVE_DISPLAY_UPDATE_FUNC[info[1]]
    if not display then error("Moving "..info[1].." actions is not currently supported.") end
    self.pickupSlot,self.pickupIsPossessBarButton=slot,pet
    self.unbindErrorMessage=GamepadActionBarBindingUtil.GetUnbindErrorMessage(info)
    ClearCursor()
    self.activeMode=holding
    display(self,info)
    self.bindingModeFooter:Refresh()
    return true
end
function E:PlaceOrClearHeldActionCapturedInputHandler(slot,pet,exit)
    if not valid(slot,pet) then return false end
    local util=GamepadActionBarBindingUtil
    local function place()
        local fn=pet and util.AssignActionToGamepadPossessBarSlot or util.AssignActionToGamepadStandardSlot
        return fn(slot,self.pickupFunc,unpack(self.pickupParams))
    end
    local before={(pet and GetPetActionInfo or GetActionInfo)(slot)}
    if #before==0 then
        if not place() then return false end
        if exit then self:ExitBindingMode() else self:TransitionToSelectActionToPickup() end
        return true
    end
    local kind=pet and "petaction" or before[1]
    if kind=="spell" and before[3]=="pet" then kind="petaction" end
    if kind=="macro" and before[2]==0 then
        PickupAction(slot)
        ClearCursor()
        self:PlaceOrClearHeldActionCapturedInputHandler(slot,pet,exit)
        return
    end
    local display=self.EDIT_FRAME_MOVE_DISPLAY_UPDATE_FUNC[kind]
    if not display then error("Cannot place this action because moving "..kind.." actions is not currently supported.") end
    local old=pickup(self,slot,pet)
    if not old then return false end
    ClearCursor()
    if place() then display(self,old); return true end
    -- Preserve the attempted action while restoring the displaced one.
    ClearCursor()
    self.pickupFunc(unpack(self.pickupParams))
    local failed={GetCursorInfo()}
    ClearCursor()
    display(self,old)
    if not place() then fail(GAMEPAD_BIND_FAILURE_FAILED_REBIND_OLD_ACTION); ClearCursor() end
    if #failed==0 then
        fail(GAMEPAD_MOVE_ACTION_FAILURE_PLACEMENT_NO_LONGER_AVAILABLE)
        self:TransitionToSelectActionToPickup()
    else
        self.EDIT_FRAME_MOVE_DISPLAY_UPDATE_FUNC[failed[1]](self,failed)
    end
    return false
end
function E:CaptureActionInput(button)
    local slot=button:GetID()
    if slot==0 then return false end
    local pet=self.PageUnit:IsPossessBarActiveBarForPageUnit()
    if pet and UnitIsCharmed("pet") then return fail(GAMEPAD_POSSESS_BAR_MODIFICATION_NOT_POSSIBLE) end
    if self.activeMode==binding or self.activeMode==holding then
        self:PlaceOrClearHeldActionCapturedInputHandler(slot,pet,self.activeMode==binding)
    elseif self.activeMode==selecting and self:SelectActionToPickupCapturedInputHandler(slot,pet) then
        self:ShowBindingModeFrameAndBindings()
    end
    return true
end
function E:AttemptBindDown(key)
    if GamepadRadial:IsShown() then return true end
    local bar=self.PageUnit:GetActiveBar()
    local propagate=true
    for _,info in ipairs(self.buttonBindingInfos) do
        if key==info.gamepadKey then propagate=not self:CaptureActionInput(bar:GetActionButtonByIndex(info.buttonIndex)) end
    end
    return propagate
end
function E:UpdateButtonToListenFor()
    self.buttonBindingInfos={}
    for i=1,8 do
        local key="GAMEPADACTIONBUTTON"..i
        self.buttonBindingInfos[i]={binding=key,gamepadKey=GetBindingKey(key,1),buttonIndex=i}
    end
end
function E:OnEvent(event,unit)
    if event=="UPDATE_BINDINGS" then self:UpdateButtonToListenFor()
    elseif event=="UNIT_PET" and unit=="player" and self.displayedActionType=="PETACTION" and not IsPetActive() then
        if self.activeMode==binding then
            fail(GAMEPAD_EDIT_FRAME_ABORT_BIND_PET_NOT_ACTIVE)
            self:ExitBindingMode()
        elseif self.activeMode==holding then
            fail(GAMEPAD_EDIT_FRAME_ABORT_MOVE_PET_NOT_ACTIVE)
            self:TransitionToSelectActionToPickup()
        end
    end
end
function E:ShowEditModeFrameAndBindings()
    self.EditActionBarsInfoFrame:Show()
    self.BindingInfoFrame:Hide()
    self.editModeFooter:ShowAndActivateBindings()
    self.bindingModeFooter:HideAndDeactivateBindings()
end
function E:ShowBindingModeFrameAndBindings()
    self.EditActionBarsInfoFrame:Hide()
    self.BindingInfoFrame:Show()
    self.editModeFooter:HideAndDeactivateBindings()
    self.bindingModeFooter:ShowAndActivateBindings()
end
function E:TransitionToSelectActionToPickup()
    self.activeMode,self.displayedActionType=selecting,"NONE"
    self.ActionTooltip:Hide()
    self:ShowEditModeFrameAndBindings()
end
function E:UndoEdit()
    if self:PlaceOrClearHeldActionCapturedInputHandler(self.pickupSlot,self.pickupIsPossessBarButton) then
        self:TransitionToSelectActionToPickup()
    end
end
function E:TryClearHeldAction()
    if self.activeMode==holding then
        if self.unbindErrorMessage then fail(self.unbindErrorMessage); return end
        self:TransitionToSelectActionToPickup()
    end
end
function E:StartListeningForButtons() self:SetScript("OnGamePadButtonDown",self.AttemptBindDown) end
function E:StopListeningForButtons() self:SetScript("OnGamePadButtonDown",nil) end
local function modified(group)
    return function(self,enabled)
        if enabled then
            GamepadMode.ActivateBindingGroup(self.inputBindingGroups[group])
            self:StopListeningForButtons()
        else
            GamepadMode.DeactivateBindingGroup(self.inputBindingGroups[group])
            self:StartListeningForButtons()
        end
    end
end
E.SetModifiedBindingModeActionsEnabled=modified("bindingModeModified")
E.SetModifiedEditingModeActionsEnabled=modified("editModeModified")
function E:OnInputModifierStateChanged(enabled)
    if self.activeMode==binding then self:SetModifiedBindingModeActionsEnabled(enabled)
    elseif self.activeMode==holding or self.activeMode==selecting then self:SetModifiedEditingModeActionsEnabled(enabled) end
end
local function enter(isBind)
    return function(self)
        local manager=GamepadMode.FrameControlsManager
        if not manager:IsFrameSuspended() then manager:SuspendFrame() end
        if isBind then
            self.activeMode=binding
            self.BindingInfoFrame:Show()
            self.editModeFooter:HideAndDeactivateBindings()
            self.bindingModeFooter:ShowAndActivateBindings()
        else
            self:TransitionToSelectActionToPickup()
        end
        ShowUIPanel(self)
        if isBind then self:RepositionActionDisplayTooltip() end
        GamepadMode.SetOverrideAllowLeftRightModifiers(true)
        self:StartListeningForButtons()
        GamepadMode.RegisterInputModifierStateChangeCallback(self.OnInputModifierStateChanged,self)
    end
end
local function leave(isBind)
    return function(self)
        self.activeMode="INACTIVE"
        if isBind then
            self.displayedActionType="NONE"
            self.BindingInfoFrame:Hide()
            self.bindingModeFooter:HideAndDeactivateBindings()
        else
            self.EditActionBarsInfoFrame:Hide()
            self.editModeFooter:HideAndDeactivateBindings()
        end
        GamepadMode.UnregisterInputModifierStateChangeCallback(self)
        if isBind then self:SetModifiedBindingModeActionsEnabled(false)
        else self:SetModifiedEditingModeActionsEnabled(false) end
        GamepadMode.SetOverrideAllowLeftRightModifiers(false)
        self:StopListeningForButtons()
        HideUIPanel(self)
        GamepadMode.FrameControlsManager:UnsuspendFrame()
    end
end
E.EnterBindingMode,E.EnterEditMode=enter(true),enter(false)
E.ExitBindingMode,E.ExitEditMode=leave(true),leave(false)
function E:ExitActiveMode()
    if self.activeMode==binding then self:ExitBindingMode()
    elseif self.activeMode==holding or self.activeMode==selecting then self:ExitEditMode() end
end
function E:SwitchFromBindingModeToEditMode()
    self:ExitBindingMode()
    self:EnterEditMode()
end
function E:UnfocusGamepad() self:ExitActiveMode() end
function E:NextActionBarPage() self.PageUnit:ClickChangePageButton("LeftButton",true) end
function E:PreviousActionBarPage() self.PageUnit:ClickChangePageButton("RightButton",true) end
function E:SetUpInfoFrameFooters()
    local u=GamepadSharedUtility
    local function prompt(key,fn,label,mode)
        local p=u.CreatePromptedBinding(key,GenerateClosure(fn,self),label)
        if mode then
            p:AddCondition(function() return self.activeMode==mode end)
            p:SetVisibilityType(PromptedBindingMixin.VISIBILITY_TYPE.ONLY_IF_USABLE)
        end
        return p
    end
    local cancel=prompt(GAMEPAD_FACE_RIGHT,self.ExitActiveMode,FRAME_ACTION_CANCEL)
    self.editModeFooter=u.CreatePromptedBindingFooter(self.EditActionBarsInfoFrame,"EditModeFooter")
    self.editModeFooter:AddPromptedBinding(cancel)
    self.editModeFooter:Finalize()
    local back=prompt(GAMEPAD_FACE_RIGHT,self.ExitActiveMode,FRAME_ACTION_BACK,binding)
    local undo=prompt(GAMEPAD_FACE_RIGHT,self.UndoEdit,FRAME_ACTION_CANCEL,holding)
    local edit=prompt(GAMEPAD_FACE_TOP,self.SwitchFromBindingModeToEditMode,FRAME_ACTION_EDIT_ACTION_BAR,binding)
    local clear=prompt(GAMEPAD_FACE_LEFT,self.TryClearHeldAction,FRAME_ACTION_UNBIND,holding)
    self.bindingModeFooter=u.CreatePromptedBindingFooter(self.BindingInfoFrame,"BindingModeFooter")
    for _,p in ipairs({edit,clear,back,undo}) do self.bindingModeFooter:AddPromptedBinding(p) end
    self.bindingModeFooter:Finalize()
end
function E:CreateInputBindingGroups()
    local groups=self.inputBindingGroups
    for _,name in ipairs({"bindingModeModified","editModeModified"}) do
        local g=GamepadMode.CreateBindingGroup(name)
        groups[name]=g
        g:BlockDpadAndFaceButtons()
        g:BlockKeys({GAMEPAD_TRIGGER_RIGHT,GAMEPAD_TRIGGER_LEFT})
        g:AddFunctionBinding(GAMEPAD_DPAD_LEFT,GenerateClosure(self.PreviousActionBarPage,self))
        g:AddFunctionBinding(GAMEPAD_DPAD_RIGHT,GenerateClosure(self.NextActionBarPage,self))
    end
    groups.inputBlockers=GamepadMode.CreateBindingGroup("inputBlockers")
    groups.inputBlockers:BlockKeys({GAMEPAD_STICK_LEFT_PRESS,GAMEPAD_MENU_LEFT})
    self:SetUpInfoFrameFooters()
end
function E:ClearBindings()
    self.bindingModeFooter:HideAndDeactivateBindings()
    self.editModeFooter:HideAndDeactivateBindings()
    for _,g in pairs(self.inputBindingGroups) do GamepadMode.DeactivateBindingGroup(g) end
end
function E:OnShow()
    local main,page=GamepadMainActionBarFrame,self.PageUnit
    GamepadMode.ActivateBindingGroup(self.inputBindingGroups.inputBlockers)
    page:SetCurrentPage(main.PageUnit:GetCurrentPage())
    page.PageTracker:ClearAllPoints()
    page.PageTracker:SetPoint("BOTTOM",page.TopCenteredAnchor,"TOP",60,20)
    main:Hide()
    page:ActionBarModKeyDownStateCheck()
    page:StartListeningForModifierUpdates()
    GamepadPersistentInputLegend:RefreshVisibility()
end
function E:OnHide()
    self:ExitActiveMode()
    self.PageUnit:StopListeningForModifierUpdates()
    local main=GamepadMainActionBarFrame
    main.PageUnit:SetCurrentPage(self.PageUnit:GetCurrentPage())
    main:Show()
    main.PageUnit:ActionBarModKeyDownStateCheck()
    self:ClearBindings()
    GamepadPersistentInputLegend:RefreshVisibility()
end
function E:PostVariableSetUp() self.PageUnit:RefreshCompactLayout() end
function E:InitializeGamepad() EventUtil.ContinueOnVariablesLoaded(GenerateClosure(self.PostVariableSetUp,self)) end
function E:OnLoad()
    self.clickHandlers,self.inputBindingGroups={},{}
    self.displayedActionType,self.activeMode="NONE","INACTIVE"
    self:InitializePageUnit()
    self:CreateInputBindingGroups()
    self.useCompactLayout,self.showEmptyBars,self.showButtonIcons,self.showHighlight,self.shouldExpand=false,true,false,true,true
    self.clickHandlers.EnterEditMode=GamepadSharedUtility.CreateDownClickButton("GamepadActionBarEditFrameEnterEditMode",self,GenerateClosure(self.EnterEditMode,self))
    self:RegisterEvent("UPDATE_BINDINGS")
    self:RegisterUnitEvent("UNIT_PET","player")
    self:UpdateButtonToListenFor()
    GamepadMode.FrameControlsManager:DisableFrameFocusPagingWhenFocused(self)
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterGamepadInit(self,GenerateClosure(self.InitializeGamepad,self))
end
function E:SetupNonBindableActionArt(bars)
    local right=bars.topBar.Right
    local atlas={false,"crosshair_inspect_32","128-redbutton-exit","gamepad-ability-icon-jump"}
    for i=1,4 do
        local b=right["ActionButton"..i]
        local icon=b.SpecialActionIcon
        if i==1 then b.icon:SetAlpha(0) else icon:SetAtlas(atlas[i]) end
        if i==2 or i==3 then
            local d=i==2 and 3 or 6
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT",b,"TOPLEFT",-d,d)
            icon:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",d,-d)
        end
        icon:Show()
        icon:SetDesaturation(1)
    end
    for i=1,4 do right["ActionButton"..i].PermaboundOverlay:Show() end
end
bind("GamepadActionBarEditFrameMixin",E)
bind("GamepadActionBarEditFrameMixin.EDIT_FRAME_MOVE_DISPLAY_UPDATE_FUNC",moves)
bind("GamepadActionBarEditFrameInfoFrameTitleBoxMixin",{OnLoad=function(self)
    self.TitleText:SetText(self.Title)
    self:SetSize(self.TitleText:GetWidth()+60,self.TitleText:GetHeight()+34)
end})
