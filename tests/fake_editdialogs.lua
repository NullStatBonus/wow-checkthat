-- Blizzard_EditMode/Shared/EditModeDialogs.lua, EditModeDialogs.xml and
-- EditModeManager.lua. The manager's layout operations live in fake_editsystem.
local st,installed,era=...
if not rawget(_G,"EditModeBaseDialogMixin") then return end
local function bind(name,methods,instance)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_editdialogs.lua"
            installed[#installed+1]=path
        end
        if instance then instance[key]=target[key] or fn end
    end
end

-- Blizzard_SharedXML/StringUtil.lua and Shared/InputBox/InputBoxTemplates.lua.
bind(nil,{
    UserInputNonEmpty=function(text) return text and strtrim(text)~="" end,
    UserEditBoxNonEmpty=function(box) return UserInputNonEmpty(box:GetText()) end,
    InputScrollFrame_SetInstructions=function(frame,text) frame.EditBox.Instructions:SetText(text) end,
    InputScrollFrame_OnTextChanged=function(box)
        local frame=box:GetParent()
        ScrollingEdit_OnTextChanged(box,frame)
        box.Instructions:SetShown(box:GetText()=="")
        frame.CharCount:SetText(box:GetMaxLetters()-box:GetNumLetters())
        if frame.ScrollBar then frame.CharCount:SetPoint("BOTTOMRIGHT",frame.ScrollBar:IsShown() and -17 or 0,0) end
    end,
})

-- SharedUIPanelTemplates.lua, ResizeCheckButtonBehaviorTemplate.
local check={}
function check:OnLoad()
    self.onBoxToggled=self.onBoxToggled or nop
    if self.Label then self.Label:SetText(self.labelText); self:UpdateLabelFont() end
    if not era then self:CheckAddNarrationToButton() end
end
function check:OnShow() ResizeLayoutMixin.OnShow(self) end
function check:CheckAddNarrationToButton()
    if not self.Button then return end
    self.Button.NarrationGetName=function()
        if self.Label then return self.Label:GetText() end
        return self.labelText
    end
    self.Button.NarrationGetContext=function() return NarrationUtil.GetCheckboxContext(self.Button) end
end
function check:SetButton(button)
    self.Button=button
    if not era then self:CheckAddNarrationToButton() end
    self:MarkDirty()
end
function check:SetLabel(label)
    self.Label=label
    label:SetText(self.labelText)
    self:UpdateLabelFont()
    self:MarkDirty()
end
function check:SetLabelText(text)
    self.labelText=text
    if self.Label then self.Label:SetText(text); self:MarkDirty() end
end
function check:UpdateLabelFont()
    if self.Label then
        self.Label:SetFontObject(self:IsControlEnabled() and (self.labelFont or "GameFontHighlightLarge")
            or (self.disabledLabelFont or "GameFontDisableLarge"))
    end
end
function check:SetTooltipText(text) self.tooltipText=text end
function check:SetTooltipDisabled(disabled)
    self.tooltipDisabled=disabled
    if disabled and GameTooltip:GetOwner()==self then GameTooltip:Hide() end
end
function check:OnEnter()
    if self.tooltipText~=nil and not self.tooltipDisabled then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip_SetTitle(GameTooltip,self.tooltipText)
        GameTooltip:Show()
    end
end
function check:OnLeave()
    if self.tooltipText~=nil and not self.tooltipDisabled then GameTooltip:Hide() end
end
function check:SetCallback(fn) self.onBoxToggled=fn end
function check:GetCallback() return self.onBoxToggled end
function check:OnCheckButtonClick() self.onBoxToggled(self:IsControlChecked(),true) end
function check:SetControlChecked(value,user)
    if self:IsControlChecked()==value or not self.Button then return end
    self.Button:SetChecked(value)
    self.onBoxToggled(self:IsControlChecked(),not not user)
end
function check:IsControlChecked() return self.Button and self.Button:GetChecked() or false end
function check:SetControlEnabled(enabled)
    if self.Button then self.Button:SetEnabled(enabled); self:UpdateLabelFont() end
end
function check:IsControlEnabled() return self.Button and self.Button:IsEnabled() or false end
bind("ResizeCheckButtonMixin",check)

local base={}
function base:EditModeDialog_OnLoad()
    self.exclusive=true
    self:SetupEditBoxHandlers(self:GetEditBox(),self.UpdateAcceptButtonEnabledState,self.OnAccept,self.OnCancel)
    self:SetupButtonClickHandlers()
    self.managerExitCallbackEventName=self:GetManagerExitCallbackEventName()
end
function base:EditModeDialog_OnShow()
    local event=self.managerExitCallbackEventName
    if event then EventRegistry:RegisterCallback(event,self.OnManagerExit,self) end
end
function base:EditModeDialog_OnHide()
    PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
    if self.managerExitCallbackEventName then EventRegistry:UnregisterCallback(self.managerExitCallbackEventName,self) end
end
function base:SetLayoutManager(manager) self.layoutManager=manager end
function base:GetLayoutManager() return self.layoutManager end
function base:SetLayoutInfo(info) self.layoutInfo=info end
function base:GetLayoutInfo() return self.layoutInfo end
function base:SetLayoutIndex(index) self.layoutIndex=index end
function base:GetLayoutIndex() return self.layoutIndex end
function base:SetModeData(modes) self.modes=modes end
function base:GetModeData() return self.dialogModeData end
function base:SetMode(mode,name,...)
    local data=self.modes[mode]
    assertsafe(data~=nil,"Mode %s was unsupported.",tostring(mode))
    self.dialogModeData=data
    self:SetupControlsForMode(data,name,...)
    self:UpdateAcceptButtonEnabledState()
end
function base:SetupControlsForMode() StaticPopupSpecial_Show(self) end
function base:SetupEditBoxHandlers(box,change,enter,escape)
    if box then
        box:SetScript("OnTextChanged",GenerateClosure(change,self))
        box:SetScript("OnEnterPressed",GenerateClosure(enter,self))
        box:SetScript("OnEscapePressed",GenerateClosure(escape,self))
    end
end
function base:SetupButtonClickHandlers()
    local accept,cancel,scope=self:GetAcceptButton(),self:GetCancelButton(),self:GetCharacterSpecificButton()
    if accept then accept:SetOnClickHandler(GenerateClosure(self.OnAccept,self)) end
    if cancel then cancel:SetOnClickHandler(GenerateClosure(self.OnCancel,self)) end
    if scope then scope:SetCallback(GenerateClosure(self.UpdateAcceptButtonEnabledState,self)) end
end
local function callback(self,key)
    local data=self:GetModeData()
    if data and data[key] then return data[key](self:GetLayoutManager(),self) end
end
function base:OnAccept()
    if self:CanAccept() then
        callback(self,"onAcceptCallback")
        StaticPopupSpecial_Hide(self)
    end
end
function base:UpdateAcceptButtonEnabledState()
    local enabled,reason=callback(self,"updateAcceptCallback")
    self:GetAcceptButton():SetEnabled(enabled)
    self:GetAcceptButton().disabledTooltip=reason
end
function base:GetOnCancelEvent()
    local data=self:GetModeData()
    return data and data.onCancelEvent
end
function base:OnCancel()
    callback(self,"onCancelCallback")
    StaticPopupSpecial_Hide(self)
    local event=self:GetOnCancelEvent()
    if event then EventRegistry:TriggerEvent(event) end
end
function base:GetEditBox() return self.LayoutNameEditBox end
function base:GetEditBoxText()
    local box=self:GetEditBox()
    return box and box:GetText() or nil
end
function base:GetAcceptButton() return self.AcceptButton end
function base:CanAccept()
    local accept=self:GetAcceptButton()
    return accept and accept:IsEnabled()
end
function base:GetCancelButton() return self.CancelButton end
function base:GetCharacterSpecificButton() return self.CharacterSpecificLayoutCheckButton end
function base:IsCharacterSpecificLayoutChecked()
    local scope=self:GetCharacterSpecificButton()
    return scope and scope:IsControlChecked() or false
end
function base:GetDesiredLayoutType()
    return self:IsCharacterSpecificLayoutChecked() and Enum.EditModeLayoutType.Character or Enum.EditModeLayoutType.Account
end
function base:GetManagerExitCallbackEventName() return "EditMode.Exit" end
function base:ShouldCloseWhenManagerCloses() return true end
function base:OnManagerExit() if self:IsShown() and self:ShouldCloseWhenManagerCloses() then self:OnCancel() end end
function base:OnEditModeExit() self:OnManagerExit() end
bind("EditModeBaseDialogMixin",base)

local function labels(self,data,title)
    self.Title:SetText(title)
    self:GetAcceptButton():SetText(data.acceptText)
    self:GetAcceptButton():SetDisabledTooltip(data.disabledAcceptTooltip)
    self:GetCancelButton():SetText(data.cancelText)
end
local layout={}
function layout:SetupControlsForMode(data,name,...)
    labels(self,data,data.title:format(name,...))
    local box=self:GetEditBox()
    box:SetShown(data.needsEditbox)
    box:SetText(data.needsEditbox and data.useLayoutNameForEditBox and name or "")
    if data.needsEditbox then box:HighlightText() end
    self:GetCharacterSpecificButton():SetShown(data.needsCharacterSpecific)
    if data.needsEditbox then self:SetHeight(data.needsCharacterSpecific and 150 or 130)
    elseif data.needsCharacterSpecific then assertsafe(false,"This case is unsupported")
    else self:SetHeight(120) end
    EditModeBaseDialogMixin.SetupControlsForMode(self,data,...)
end
function layout:ShowNewLayoutDialog(info)
    self:SetLayoutInfo(info)
    self:GetCharacterSpecificButton():SetControlChecked(self:GetLayoutManager():IsCharacterSpecificLayout(info))
    self:SetMode("newLayout")
end
local function existing(self,mode,index,info)
    self:SetLayoutInfo(info)
    self:SetLayoutIndex(index)
    self:SetMode(mode,self:GetLayoutManager():GetLayoutName(info))
end
function layout:ShowRenameLayoutDialog(index,info) existing(self,"renameLayout",index,info) end
function layout:ShowDeleteLayoutDialog(index,info) existing(self,"deleteLayout",index,info) end
bind("EditModeLayoutDialogMixin",layout)

local import={}
function import:GetImportEditBox() return self.ImportBox.EditBox end
function import:GetImportBox() return self.ImportBox end
function import:GetImportBoxLabel() return self.EditBoxLabel end
function import:GetEditBoxLabel() return self.NameEditBoxLabel end
function import:OnLoad()
    self:SetupEditBoxHandlers(self:GetImportEditBox(),self.OnImportTextChanged,self.OnAccept,self.OnCancel)
end
function import:ShowImportLayoutDialog() self:SetMode("importLayout") end
function import:SetupControlsForMode(data,...)
    self:SetLayoutInfo()
    labels(self,data,data.title)
    self:GetEditBox():SetShown(true)
    self:GetEditBox():SetText("")
    self:GetEditBoxLabel():SetText(data.nameEditBoxLabel)
    self:GetImportEditBox():SetText("")
    InputScrollFrame_SetInstructions(self:GetImportBox(),data.instructionsLabel)
    self:GetImportBoxLabel():SetText(data.importEditBoxLabel)
    self:GetImportEditBox():SetFocus()
    self:GetCharacterSpecificButton():SetControlChecked(false)
    self:GetCharacterSpecificButton():SetShown(data.needsCharacterSpecific)
    self:SetHeight(data.needsCharacterSpecific and 370 or 345)
    EditModeBaseDialogMixin.SetupControlsForMode(self,data,...)
end
function import:OnImportTextChanged(box,user)
    local text=box:GetText()
    if text==self.importText then return end
    self.importText=text
    InputScrollFrame_OnTextChanged(box,user)
    self:ProcessImportText(box:GetText())
    self:GetEditBox():SetText("")
    self:GetEditBox():SetEnabled(self:GetLayoutInfo()~=nil)
    self:UpdateAcceptButtonEnabledState()
end
function import:ProcessImportText(text) self:SetLayoutInfo(C_EditMode.ConvertStringToLayoutInfo(text)) end
bind("EditModeImportLayoutDialogMixin",import)

local unsaved={}
function unsaved:OnLoad()
    self.exclusive=true
    self.SaveAndProceedButton:SetOnClickHandler(GenerateClosure(self.OnSaveAndProceed,self))
    self.ProceedButton:SetOnClickHandler(GenerateClosure(self.OnProceed,self))
    self.CancelButton:SetOnClickHandler(GenerateClosure(self.OnCancel,self))
    EventRegistry:RegisterCallback("EditMode.NewLayoutCancel",self.ResetAndClearCallback,self)
end
function unsaved:OnShow() EventRegistry:RegisterCallback("EditMode.SavedLayouts",self.OnProceed,self) end
function unsaved:OnHide() PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE) end
function unsaved:OnEditModeExit()
    if self:IsShown() then self:OnCancel() else self:ResetAndClearCallback() end
end
function unsaved:ShowDialog(index)
    self.Title:SetText(index and HUD_EDIT_MODE_UNSAVED_CHANGES_LAYOUT_CHANGE_DIALOG_TITLE or HUD_EDIT_MODE_UNSAVED_CHANGES_EXIT_DIALOG_TITLE)
    self.SaveAndProceedButton:SetText(index and HUD_EDIT_MODE_SAVE_AND_SWITCH or HUD_EDIT_MODE_SAVE_AND_EXIT)
    self.ProceedButton:SetText(index and HUD_EDIT_MODE_SWITCH or HUD_EDIT_MODE_EXIT)
    self.selectedLayoutIndex=index
    StaticPopupSpecial_Show(self)
end
function unsaved:HasPendingSelectedLayout() return self.selectedLayoutIndex~=nil end
function unsaved:OnSaveAndProceed() EditModeManagerFrame:SaveLayoutChanges() end
function unsaved:OnProceed()
    if self.selectedLayoutIndex then
        EditModeManagerFrame:SelectLayout(self.selectedLayoutIndex)
        self:OnCancel()
    else HideUIPanel(EditModeManagerFrame) end
end
function unsaved:OnCancel()
    self:ResetAndClearCallback()
    StaticPopupSpecial_Hide(self)
end
function unsaved:ResetAndClearCallback()
    EditModeManagerFrame:ResetDropdownToActiveLayout()
    self.selectedLayoutIndex=nil
    self:ClearSavedLayoutsCallback()
end
function unsaved:ClearSavedLayoutsCallback() EventRegistry:UnregisterCallback("EditMode.SavedLayouts",self) end
bind("EditModeUnsavedChangesDialogMixin",unsaved)

local manager={}
function manager:SetupEditModeDialogs()
    EditModeLayoutDialog:SetLayoutManager(self)
    EditModeLayoutDialog:SetModeData({
        newLayout={title=HUD_EDIT_MODE_NAME_LAYOUT_DIALOG_TITLE,acceptText=SAVE,cancelText=CANCEL,
            disabledAcceptTooltip=HUD_EDIT_MODE_ERROR_ENTER_NAME,needsEditbox=true,needsCharacterSpecific=true,
            onCancelEvent="EditMode.NewLayoutCancel",onAcceptCallback=self.CreateNewLayoutFromDialog,
            updateAcceptCallback=self.CanCreateNewLayoutFromDialog},
        renameLayout={title=HUD_EDIT_MODE_RENAME_LAYOUT_DIALOG_TITLE,acceptText=SAVE,cancelText=CANCEL,
            needsEditbox=true,needsCharacterSpecific=false,onAcceptCallback=self.RenameLayoutFromDialog,
            updateAcceptCallback=self.ValidateLayoutNameFromDialog},
        deleteLayout={title=HUD_EDIT_MODE_DELETE_LAYOUT_DIALOG_TITLE,acceptText=YES,cancelText=NO,
            needsEditbox=false,needsCharacterSpecific=false,onAcceptCallback=self.DeleteLayoutFromDialog,
            updateAcceptCallback=function() return true end},
    })
    EditModeImportLayoutDialog:SetLayoutManager(self)
    EditModeImportLayoutDialog:SetModeData({
        importLayout={title=HUD_EDIT_MODE_IMPORT_LAYOUT_DIALOG_TITLE,
            importEditBoxLabel=HUD_EDIT_MODE_IMPORT_LAYOUT_DIALOG_EDIT_BOX_LABEL,
            nameEditBoxLabel=HUD_EDIT_MODE_IMPORT_LAYOUT_LINK_DIALOG_EDIT_BOX_LABEL,
            instructionsLabel=HUD_EDIT_MODE_IMPORT_LAYOUT_INSTRUCTIONS,
            acceptText=HUD_EDIT_MODE_IMPORT_LAYOUT,cancelText=CANCEL,
            disabledAcceptTooltip=HUD_EDIT_MODE_ERROR_ENTER_IMPORT_STRING_AND_NAME,
            onAcceptCallback=self.ImportLayoutFromDialog,updateAcceptCallback=self.CanImportFromDialog,
            needsCharacterSpecific=true},
    })
end
function manager:ResetDropdownToActiveLayout() self:UpdateDropdownOptions() end

local util={}
function util.GetNewLayoutText(disabled)
    if disabled then return HUD_EDIT_MODE_NEW_LAYOUT_DISABLED:format(CreateAtlasMarkup("editmode-new-layout-plus-disabled")) end
    return HUD_EDIT_MODE_NEW_LAYOUT:format(CreateAtlasMarkup("editmode-new-layout-plus"))
end
function util.GetDisableReason(checkLimit,checkChanges,m)
    local full,changed=m:AreLayoutsFullyMaxed(),m:HasActiveChanges()
    if checkLimit and full then return m:GetMaxLayoutsErrorText() end
    if checkChanges and changed then return HUD_EDIT_MODE_UNSAVED_CHANGES end
    return nil
end
function util.SetElementDescriptionEnabledState(element,checkLimit,checkChanges,m)
    local reason=EditModeLayoutManagerUtil.GetDisableReason(checkLimit,checkChanges,m)
    element:SetEnabled(reason==nil)
    if reason then
        element:SetTooltip(function(tip,row)
            GameTooltip_SetTitle(tip,MenuUtil.GetElementText(row))
            GameTooltip_AddErrorLine(tip,reason)
        end)
    end
end
bind("EditModeLayoutManagerUtil",util)

local function addLayout(m,root,row,expected)
    local data,index=row.layoutInfo,row.index
    local t=Enum.EditModeLayoutType
    local user=data.layoutType==t.Account or data.layoutType==t.Character
    local text=data.layoutType==t.Preset and HUD_EDIT_MODE_PRESET_LAYOUT:format(data.layoutName) or data.layoutName
    local function selected(i) return m.layoutInfo.activeLayout==i end
    local function choose(i)
        if m:IsLayoutSelected(i) then return end
        if m:HasActiveChanges() then m:ShowRevertWarningDialog(i) else m:SelectLayout(i) end
    end
    local radio=root:CreateRadio(text,selected,choose,index)
    local function copy() m:ShowNewLayoutDialog(data) end
    if user then
        local copyButton=radio:CreateButton(HUD_EDIT_MODE_COPY_LAYOUT,copy)
        local full=EditModeManagerFrame:AreLayoutsFullyMaxed()
        if full or m:HasActiveChanges() then
            copyButton:SetEnabled(false)
            local limit=Constants.EditModeConsts.EditModeMaxLayoutsPerType
            local reason=full and HUD_EDIT_MODE_ERROR_COPY_MAX_LAYOUTS:format(limit,limit) or HUD_EDIT_MODE_ERROR_COPY
            copyButton:SetTooltip(function(tip)
                GameTooltip_SetTitle(tip,HUD_EDIT_MODE_COPY_LAYOUT)
                GameTooltip_AddErrorLine(tip,reason)
            end)
        end
        radio:CreateButton(HUD_EDIT_MODE_RENAME_LAYOUT,function() m:ShowRenameLayoutDialog(index,data) end)
        radio:DeactivateSubmenu()
    end
    radio:AddInitializer(function(button,description,menu)
        if user and not era then
            description:SetEnabled(data.interfaceStyle==expected or (expected==Enum.InputDeviceInterfaceType.Mkb and data.interfaceStyle==nil))
        end
        local gear=MenuTemplates.AttachAutoHideGearButton(button)
        MenuTemplates.SetUtilityButtonTooltipText(gear,user and HUD_EDIT_MODE_RENAME_OR_COPY_LAYOUT or HUD_EDIT_MODE_COPY_LAYOUT)
        MenuTemplates.SetUtilityButtonAnchor(gear,MenuVariants.GearButtonAnchor,button)
        MenuTemplates.SetUtilityButtonClickHandler(gear,function()
            if user then description:ForceOpenSubmenu() else copy(); menu:Close() end
        end)
        if user then
            local cancel=MenuTemplates.AttachAutoHideCancelButton(button)
            MenuTemplates.SetUtilityButtonTooltipText(cancel,HUD_EDIT_MODE_DELETE_LAYOUT)
            MenuTemplates.SetUtilityButtonAnchor(cancel,MenuVariants.CancelButtonAnchor,gear)
            MenuTemplates.SetUtilityButtonClickHandler(cancel,function() m:ShowDeleteLayoutDialog(index,data); menu:Close() end)
        end
    end)
end
function manager:UpdateDropdownOptions()
    local rows=self:CreateLayoutTbls()
    self.LayoutDropdown:SetupMenu(function(_,root)
        root:SetTag("MENU_EDIT_MODE_MANAGER")
        local last,header,expected
        if not era then expected=InputUtil.GetCurrentInterfaceStyle() end
        for _,row in ipairs(rows) do
            local kind=row.layoutInfo.layoutType
            if era or kind~=Enum.EditModeLayoutType.Preset or row.layoutInfo.interfaceStyle==expected then
                if not header and kind==Enum.EditModeLayoutType.Character then
                    header=true
                    root:CreateTitle(GetClassColoredTextForUnit("player",HUD_EDIT_MODE_CHARACTER_LAYOUTS_HEADER:format(UnitNameUnmodified("player"))))
                end
                if last and last~=kind then root:CreateDivider() end
                last=kind
                addLayout(self,root,row,expected)
            end
        end
        root:CreateDivider()
        local u=EditModeLayoutManagerUtil
        local text=u.GetNewLayoutText(u.GetDisableReason(true,true,self)~=nil)
        local new=root:CreateButton(text,function() self:ShowNewLayoutDialog() end)
        u.SetElementDescriptionEnabledState(new,true,true,self)
        local paste=root:CreateButton(HUD_EDIT_MODE_IMPORT_LAYOUT,function() self:ShowImportLayoutDialog() end)
        u.SetElementDescriptionEnabledState(paste,true,false,self)
        root:CreateButton(HUD_EDIT_MODE_SHARE_LAYOUT):CreateButton(HUD_EDIT_MODE_COPY_TO_CLIPBOARD,function()
            self:CopyActiveLayoutToClipboard()
        end)
    end)
end
local magnet=EditModeMagnetismManager
local prefix=era and "uiParent" or "topLevelParent"
local function setupLine(self,info,anchor)
    local horizontal=anchor=="Top" or anchor=="Bottom" or anchor=="CenterHorizontal"
    local x,y=0,0
    local cx,cy=magnet[prefix.."CenterX"],magnet[prefix.."CenterY"]
    if info.frame==UIParent then
        if anchor=="CenterHorizontal" then y=info.offset
        elseif anchor=="CenterVertical" then x=info.offset
        elseif horizontal then y=(anchor=="Top" and magnet[prefix.."Height"] or 0)+info.offset-cy
        else x=(anchor=="Right" and magnet[prefix.."Width"] or 0)+info.offset-cx end
    else
        local left,right,bottom,top=info.frame:GetScaledSelectionSides()
        local mx,my=info.frame:GetScaledSelectionCenter()
        if horizontal then y=(anchor=="Top" and top or anchor=="Bottom" and bottom or my)-cy
        else x=(anchor=="Left" and left or anchor=="Right" and right or mx)-cx end
    end
    self:SetStartPoint(horizontal and "LEFT" or "TOP",UIParent,x,y)
    self:SetEndPoint(horizontal and "RIGHT" or "BOTTOM",UIParent,x,y)
    self:SetThickness(PixelUtil.GetNearestPixelSize(1.5,self:GetEffectiveScale(),1.5))
    self:Show()
end
bind("MagnetismPreviewLineMixin",{Setup=setupLine})
function manager:RefreshSnapPreviewLines()
    self:HideSnapPreviewLines()
    if not self:ShouldShowSnapPreviewLines() then return end
    if not self.magnetismPreviewLinePool then
        self.magnetismPreviewLinePool=EditModeUtil.CreateLinePool(self.MagnetismPreviewLinesContainer,"MagnetismPreviewLineTemplate")
    end
    for _,info in ipairs(magnet:GetMagneticFrameInfos(self.snapPreviewFrame) or {}) do
        for _,anchor in ipairs(magnet:GetPreviewLineAnchors(info)) do
            local line=self.magnetismPreviewLinePool:Acquire()
            line:Setup(info,anchor)
        end
    end
end
function manager:OnUpdate()
    self:InvokeOnAnyEditModeSystemAnchorChanged()
    self:RefreshSnapPreviewLines()
end
function manager:TryShowUnsavedChangesGlow()
    if self:HasActiveChanges() then
        GlowEmitterFactory:Show(self.SaveChangesButton,GlowEmitterMixin.Anims.NPE_RedButton_GreenGlow)
        return true
    end
end
function manager:ClearUnsavedChangesGlow() GlowEmitterFactory:Hide(self.SaveChangesButton) end
function manager:CopyActiveLayoutToClipboard()
    local info=self:GetActiveLayoutInfo()
    CopyToClipboard(C_EditMode.ConvertLayoutInfoToString(info))
    ChatFrameUtil.DisplaySystemMessageInPrimary(HUD_EDIT_MODE_COPY_TO_CLIPBOARD_NOTICE:format(info.layoutName))
end
local m=EditModeManagerFrame
bind("EditModeManagerFrameMixin",manager,m)
-- UPDATE_LAYOUTS normally supplies counts before the first menu opens.
if not m.numLayouts then m:UpdateLayoutCounts(C_EditMode.GetLayouts().layouts) end
m.LayoutDropdown=CreateFrame("DropdownButton",nil,m,"WowStyle1DropdownTemplate")
m.LayoutDropdown:SetWidth(220)
-- Harness EditBox:SetText records text without dispatching the change script.
local function prepareBox(box,limit)
    box:SetMaxLetters(limit)
    local set=box.SetText
    box.SetText=function(self,text)
        local previous=self:GetText()
        set(self,text)
        local changed=self:GetScript("OnTextChanged")
        if changed and self:GetText()~=previous then changed(self,false) end
    end
end
for _,name in ipairs({"EditModeLayoutDialog","EditModeImportLayoutDialog","EditModeUnsavedChangesDialog"}) do
    local f=_G[name]
    f:Hide()
    st.applyTemplate(f,name.."Template")
    if name~="EditModeUnsavedChangesDialog" then
        prepareBox(f.LayoutNameEditBox,30)
        f.CharacterSpecificLayoutCheckButton.Button:SetScript("PreClick",function(b) b:SetChecked(not b:GetChecked()) end)
    end
    if name=="EditModeImportLayoutDialog" then
        local box=f.ImportBox.EditBox
        ScrollingEdit_OnLoad(box)
        box.Instructions=box.Instructions or box:CreateFontString(nil,"ARTWORK","GameFontDisableSmall")
        prepareBox(box,f.ImportBox.maxLetters)
    end
end
m:SetupEditModeDialogs()

-- EditModeTemplates.lua. Dropdown and slider scripts come from XML. The
-- checkbox uses inline XML scripts, which the template reader skips.
local d=EditModeSystemSettingsDialog
local function enter(self) d:OnSettingInteractStart(self.setting) end
local function leave(self) d:OnSettingInteractEnd(self.setting) end
local function setup(self,data)
    self.setting=data.displayInfo.setting
    self.Label:SetText(data.settingName)
    return data.displayInfo
end
bind("EditModeSettingDropdownMixin",{
    OnLoad=function(self) self.Dropdown:SetWidth(225) end,
    EditModeSettingDropdown_OnEnter=enter,EditModeSettingDropdown_OnLeave=leave,
    SetupSetting=function(self,data)
        local info=setup(self,data)
        local function selected(value) return data.currentValue==value end
        local function select(value) d:OnSettingValueChanged(self.setting,value) end
        local function start() enter(self) end
        local function stop() leave(self) end
        self.Dropdown:SetScript("OnEnter",start)
        self.Dropdown:SetScript("OnLeave",stop)
        self.Dropdown:SetupMenu(function(_,root)
            for _,option in ipairs(info.options) do
                local row=root:CreateRadio(option.text,selected,select,option.value)
                row:SetOnEnter(start)
                row:SetOnLeave(stop)
            end
        end)
    end,
})
local slider={OnSliderInteractStart=enter,OnSliderInteractEnd=leave}
function slider:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    self.cbrHandles=EventUtil.CreateCallbackHandleContainer()
    for _,event in ipairs({"ValueChanged","InteractStart","InteractEnd"}) do
        self.cbrHandles:RegisterCallback(self.Slider,MinimalSliderWithSteppersMixin.Event["On"..event],self["OnSlider"..event],self)
    end
end
function slider:SetupSetting(data)
    self.initInProgress=true
    local info=setup(self,data)
    self.formatters={}
    local right=MinimalSliderWithSteppersMixin.Label.Right
    if not info.hideValue then self.formatters[right]=CreateMinimalSliderFormatter(right,info.formatter) end
    self.Slider:SetWidth(info.hideValue and 230 or 200)
    local labels=info.minText or info.maxText
    self:SetHeight(labels and 38 or 32)
    self.Label:SetPoint("LEFT",self,"LEFT",0,labels and 3 or 0)
    for _,key in ipairs({"min","max"}) do
        local text=info[key.."Text"]
        local label=self.Slider[key=="min" and "MinText" or "MaxText"]
        if text then label:SetText(text) end
        label:SetShown(text~=nil)
    end
    local steps=(info.maxValue-info.minValue)/(info.stepSize or 1)
    self.Slider:Init(data.currentValue,info.minValue,info.maxValue,steps,self.formatters)
    self.initInProgress=false
end
function slider:OnSliderValueChanged(value)
    if not self.initInProgress then d:OnSettingValueChanged(self.setting,value) end
end
bind("EditModeSettingSliderMixin",slider)
local checkbox={}
function checkbox:SetupSetting(data)
    local info=setup(self,data)
    self.checked=data.currentValue==1
    self.disabledTooltipText=info.disabledTooltipText
    self.Label:SetFontObject(info.disabled and "GameFontDisableMed2" or "GameFontHighlightMedium")
    self.Button:SetChecked(self.checked)
    self.Button:SetEnabled(not info.disabled)
end
function checkbox:OnEnter()
    if self.disabledTooltipText and not self.Button:IsEnabled() then
        local tip=GetAppropriateTooltip()
        tip:SetOwner(self.Button,"ANCHOR_RIGHT")
        GameTooltip_AddNormalLine(tip,self.disabledTooltipText)
        tip:Show()
    end
end
function checkbox:OnLeave()
    local tip=GetAppropriateTooltip()
    if tip:GetOwner()==self.Button then tip:Hide() end
end
function checkbox:OnCheckButtonClick()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    self.checked=not self.checked
    d:OnSettingValueChanged(self.setting,self.checked and 1 or 0)
end
bind("EditModeSettingCheckboxMixin",checkbox)

local settings={}
local types=Enum.EditModeSettingDisplayType
local templates={[types.Dropdown]="EditModeSettingDropdownTemplate",[types.Slider]="EditModeSettingSliderTemplate",
    [Enum.ChrCustomizationOptionType.Checkbox]="EditModeSettingCheckboxTemplate"}
local extra="EditModeSystemSettingsDialogExtraButtonTemplate"
function settings:OnLoad()
    self.onCloseCallback=function() m:ClearSelectedSystem() end
    self.Buttons.RevertChangesButton:SetOnClickHandler(GenerateClosure(self.RevertChanges,self))
    self.pools=CreateFramePoolCollection()
    for _,name in pairs(templates) do self.pools:CreatePool("FRAME",self.Settings,name) end
    self.pools:CreatePool("BUTTON",self.Buttons,extra,function(pool,b)
        Pool_HideAndClearAnchors(pool,b)
        b:Enable()
        if not era then b:SetNewTagID(nil) end
    end)
end
function settings:OnKeyDown(key)
    if not self.attachedToSystem then return end
    if key=="PRINTSCREEN" then Screenshot()
    elseif key=="ESCAPE" then self.CloseButton:Click()
    else self.attachedToSystem:OnKeyDown(key) end
end
function settings:OnKeyUp(key) if self.attachedToSystem then self.attachedToSystem:OnKeyUp(key) end end
function settings:OnDragStart() self:StartMoving() end
function settings:OnDragStop() self:StopMovingOrSizing() end
function settings:GetSettingPool(kind)
    if templates[kind] then return self.pools:GetPool(templates[kind]) end
end
function settings:ReleaseAllNonSliders()
    self.pools:ReleaseAllByTemplate(templates[types.Dropdown])
    self.pools:ReleaseAllByTemplate(templates[types.Checkbox])
end
function settings:ReleaseNonDraggingSliders()
    local release,dragging={}
    for row in self.pools:EnumerateActiveByTemplate(templates[types.Slider]) do
        if row.Slider.Slider:IsDraggingThumb() then dragging=row else release[#release+1]=row end
    end
    for _,row in ipairs(release) do row.Slider:Release(); self.pools:Release(row) end
    return dragging
end
function settings:UpdateSettings(f)
    if f~=self.attachedToSystem then return end
    self:ReleaseAllNonSliders()
    local dragging=self:ReleaseNonDraggingSliders()
    local pending={}
    for i,info in ipairs(EditModeSettingDisplayInfoManager:GetSystemSettingDisplayInfo(f.system) or {}) do
        local pool=f:ShouldShowSetting(info.setting) and self:GetSettingPool(info.type)
        if pool then
            local row=dragging and dragging.setting==info.setting and dragging or pool:Acquire()
            row:SetPoint("TOPLEFT")
            row.layoutIndex=i
            local name=f:UseSettingAltName(info.setting) and info.altName or info.name
            local updated=f:UpdateDisplayInfoOptions(info)
            pending[row]={displayInfo=updated,currentValue=f:GetSettingValue(updated.setting),settingName=name}
            row:Show()
        end
    end
    self.Buttons:ClearAllPoints()
    self.Settings:SetShown(next(pending)~=nil)
    if next(pending) then
        self.Settings:Layout()
        for row,data in pairs(pending) do row:SetupSetting(data) end
        self.Buttons:SetPoint("TOPLEFT",self.Settings,"BOTTOMLEFT",0,-12)
    else self.Buttons:SetPoint("TOP",self.Title,"BOTTOM",0,-12) end
end
function settings:UpdateExtraButtons(f)
    if f~=self.attachedToSystem then return end
    self.pools:ReleaseAllByTemplate(extra)
    self.Buttons.Divider:SetShown(f:AddExtraButtons(self.pools:GetPool(extra)))
end
function settings:UpdateSizeAndAnchors(f)
    if f~=self.attachedToSystem then return end
    if self.resetDialogAnchors then
        f:GetSettingsDialogAnchor():SetPoint(self,true)
        self.resetDialogAnchors=false
    end
    self:Layout()
end
function settings:UpdateDialog(f)
    self:UpdateSettings(f)
    self:UpdateButtons(f)
    self:UpdateExtraButtons(f)
    self:UpdateSizeAndAnchors(f)
end
function settings:OnSettingValueChanged(key,value)
    if self.attachedToSystem then m:OnSystemSettingChange(self.attachedToSystem,key,value) end
end
local function interaction(f,key,show)
    local info=f and f.settingDisplayInfoMap[key]
    if info and info.hideSystemSelectionOnInteract then f:SetSelectionShown(show) end
end
function settings:OnSettingInteractStart(key) interaction(self.attachedToSystem,key,false) end
function settings:OnSettingInteractEnd(key) interaction(self.attachedToSystem,key,true) end
function settings:RevertChanges() if self.attachedToSystem then m:RevertSystemChanges(self.attachedToSystem) end end
bind("EditModeSystemSettingsDialogMixin",settings,d)
Mixin(d,ResizeLayoutMixin)
Mixin(d.Settings,VerticalLayoutMixin)
st.applyTemplate(d.Buttons.RevertChangesButton,"EditModeSystemSettingsDialogButtonTemplate")
d:OnLoad()
d.CloseButton:SetScript("OnClick",d.onCloseCallback)
for _,event in ipairs({"OnDragStart","OnDragStop","OnKeyDown","OnKeyUp"}) do d:SetScript(event,d[event]) end
