-- SharedUIPanelTemplates.lua (Classic and Mainline), Vanilla SpellBookFrame.lua
-- and UIParent.lua. Keep popup counts per installed client.
local st,installed,era=...
local function bind(name,methods,live)
    local dest=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and st.generated[path]==dest[key] or live and st.installedFrom[path]=="blizzard-ui" then
            dest[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_iconselection.lua"
            installed[#installed+1]=path
        end
    end
end
if era then
    -- The source loader has its own copy of SpellBookFrame and page numbers.
    bind(nil,{SpellBook_GetSpellBookSlot=function(button)
        local book=SpellBookFrame
        local pet=book.bookType==BOOKTYPE_PET
        local line,limit,offset=book.selectedSkillLine,book.selectedSkillLineNumSlots,book.selectedSkillLineOffset
        if pet then line,limit,offset=BOOKTYPE_PET,book.numPetSpells,0 end
        local i=button:GetID()+SPELLS_PER_PAGE*(SPELLBOOK_PAGENUMBERS[line]-1)
        if not limit or i>limit then return nil,nil,nil end
        local slot=offset+i
        local kind,id=GetSpellBookItemInfo(slot,book.bookType)
        return slot,kind,id
    end},true)
    bind(nil,{
        BuildIconArray=function(parent,prefix,template,width,rows,init)
            local prev,first
            for i=1,math.max(1,width*rows) do
                local b=CreateFrame("CheckButton",prefix..i,parent,template)
                b:SetID(i)
                if i==1 then
                    b:SetPoint("TOPLEFT",26,-85)
                    first=b
                elseif i%width==1 then
                    b:SetPoint("TOPLEFT",first,"BOTTOMLEFT",0,-8)
                    first=b
                else b:SetPoint("LEFT",prev,"RIGHT",10,0) end
                if i>1 then b:Hide() end
                if init then init(parent,b) end
                prev=b
            end
        end,
        ToggleHelpFrame=function()
            if Kiosk.IsEnabled() then return end
            if HelpFrame:IsShown() then HideUIPanel(HelpFrame) else HelpFrame:ShowFrame() end
        end,
    })
end
local shown=0
bind(nil,{
    OptionsListButtonToggle_OnClick=function(b) b:GetParent():toggleFunc() end,
})
bind(nil,{IsAnyIconSelectorPopupFrameShown=function() return shown>0 end},not era)
if not rawget(_G,"IconSelectorPopupFrameTemplateMixin") then return end
local popup,edit,button={},{},{}
function button:SetIconTexture(id) self.Icon:SetTexture(id) end
function button:GetIconTexture() return self.Icon:GetTexture() end
function button:SetIconSelector(p) self.selectedIconButtonIconSelector=p end
function button:GetIconSelectorPopupFrame() return self.selectedIconButtonIconSelector end
function button:SetSelectedTexture() self.SelectedTexture:SetShown(self:GetIconSelectorPopupFrame():GetSelectedIndex()==nil) end
function button:OnClick()
    local p=self:GetIconSelectorPopupFrame()
    if p:GetSelectedIndex()~=nil then p.IconSelector:ScrollToSelectedIndex() end
end
function edit:SetIconSelector(p) self.editBoxIconSelector=p end
function edit:GetIconSelectorPopupFrame() return self.editBoxIconSelector end
local function validName(e) return e:GetText():find('[^"]')~=nil end
function edit:OnTextChanged()
    local ok=self:GetIconSelectorPopupFrame().BorderBox.OkayButton
    if validName(self) then ok:Enable() else ok:Disable() end
end
function edit:OnEnterPressed() if validName(self) then self:GetIconSelectorPopupFrame():OkayButton_OnClick() end end
function edit:OnEscapePressed() self:GetIconSelectorPopupFrame():CancelButton_OnClick() end
local filters=IconSelectorPopupFrameIconFilterTypes
function popup:OnLoad()
    local b,list=self.BorderBox,self.IconSelector
    list:SetSetupCallback(function(btn,_,icon) btn:SetIconTexture(icon) end)
    if era then list:AdjustScrollBarOffsets(0,18,-1) else list:AdjustScrollBarOffsets(-14,-4,6) end
    for _,key in ipairs({"OkayButton","CancelButton"}) do
        b[key]:SetScript("OnClick",function()
            PlaySound(SOUNDKIT.GS_TITLE_OPTION_OK)
            self[key.."_OnClick"](self)
        end)
    end
    b.EditBoxHeaderText:SetText(self.editBoxHeaderText)
    self.iconFilter=filters.All
    b.IconTypeDropdown:SetWidth(150)
    self:UpdateDropdown()
    if not era then self:RegisterForTransitions() end
end
function popup:OnShow()
    shown=shown+1
    self:RegisterEvent("CURSOR_CHANGED")
    self:RegisterEvent("GLOBAL_MOUSE_UP")
    self.BorderBox.SelectedIconArea.SelectedIconButton:SetIconSelector(self)
    self.BorderBox.IconSelectorEditBox:SetIconSelector(self)
    if not era then self:UpdateStateFromCursorType() end
end
function popup:OnHide()
    shown=shown-1
    self:UnregisterEvent("CURSOR_CHANGED")
    self:UnregisterEvent("GLOBAL_MOUSE_UP")
    if not era and InputUtil.IsGamepadUIEnabled() then
        self.iconSelectorFooter:HideAndDeactivateBindings()
        SmartNavigation:LeaveFocusGroup()
        if self.oldButton then SmartNavigation:SelectButton(self.oldButton) self.oldButton=nil end
    end
end
local readers={
    item=function(id) return select(10,C_Item.GetItemInfo(id)) end,
    spell=function()
        local id=select(4,GetCursorInfo())
        if era then return select(3,GetSpellInfo(id)) end
        return C_Spell.GetSpellTexture(id)
    end,
    mount=function(id) return select(3,C_MountJournal.GetMountInfoByID(id)) end,
    battlepet=function(id) return select(9,C_PetJournal.GetPetInfoByPetID(id)) end,
    macro=function(id) return select(2,GetMacroInfo(id)) end,
    outfit=function(id) local v=C_TransmogOutfitInfo.GetOutfitInfo(id) return v and v.icon end,
}
function popup:UpdateStateFromCursorType()
    local drag=readers[GetCursorInfo()]~=nil
    local b=self.BorderBox
    b.IconDragArea:SetShown(drag)
    b.IconSelectionText:SetShown(not drag)
    b.IconTypeDropdown:SetShown(not drag)
    self.IconSelector:SetShown(not drag)
end
function popup:OnEvent(event)
    if event=="CURSOR_CHANGED" then
        if era then popup.UpdateStateFromCursorType(self) else self:UpdateStateFromCursorType() end
    elseif event=="GLOBAL_MOUSE_UP" and DoesAncestryIncludeAny(self,GetMouseFoci()) then self:SetIconFromMouse() end
end
function popup:SetIconFromMouse()
    local kind,id=GetCursorInfo()
    if not readers[kind] then return end
    local icon=readers[kind](id)
    self.IconSelector:SetSelectedIndex(self:GetIndexOfIcon(icon))
    self.IconSelector:ScrollToSelectedIndex()
    ClearCursor()
    if icon then self.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(icon) end
    self:SetSelectedIconText()
end
function popup:SetSelectedIconText()
    local label=self.BorderBox.SelectedIconArea.SelectedIconText
    local selected=self:GetSelectedIndex()
    label.SelectedIconDescription:SetText(selected and ICON_SELECTION_CLICK or ICON_SELECTION_NOTINLIST)
    label.SelectedIconDescription:SetFontObject(selected and GameFontHighlightSmall or GameFontDisableSmall)
    label:Layout()
end
function popup:OkayButton_OnClick() self:Hide() end
function popup:CancelButton_OnClick() self:Hide() end
function popup:UpdateDropdown()
    local function checked(value) return value==self:GetIconFilter() end
    local function choose(value) self:SetIconFilterInternal(value) end
    self.BorderBox.IconTypeDropdown:SetupMenu(function(_,root)
        for key,v in pairs(filters) do root:CreateRadio(_G["ICON_FILTER_"..key:upper()],checked,choose,v) end
    end)
end
function popup:SetIconFilterInternal(value)
    if self.iconFilter==value then return end
    self.iconFilter=value
    local types
    if value==filters.All then types=IconDataProvider_GetAllIconTypes()
    elseif value==filters.Item then types={IconDataProviderIconType.Item}
    elseif value==filters.Spell then types={IconDataProviderIconType.Spell} end
    self.iconDataProvider:SetIconTypes(types)
    self.IconSelector:UpdateSelections()
    self:ReevaluateSelectedIcon()
end
function popup:SetIconFilter(value) self:SetIconFilterInternal(value) self:UpdateDropdown() end
function popup:GetIconFilter() return self.iconFilter end
function popup:GetIconByIndex(i) return self.iconDataProvider:GetIconByIndex(i) end
function popup:GetIndexOfIcon(icon) return self.iconDataProvider:GetIndexOfIcon(icon) end
function popup:GetNumIcons() return self.iconDataProvider:GetNumIcons() end
function popup:GetSelectedIndex() return self.IconSelector:GetSelectedIndex() end
function popup:ReevaluateSelectedIcon()
    local icon=self.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
    self.IconSelector:SetSelectedIndex(self:GetIndexOfIcon(icon))
    self:SetSelectedIconText()
end
function popup:ConfirmIcon() self:OkayButton_OnClick() end
function popup:ExitIconSelector() self:Hide() end
function popup:GiveGamepadFocus(owner,back)
    self.oldButton=back or SmartNavigation:GetCurrentButton()
    SmartNavigation:EnterFocusGroup("IconSelectorSection",owner)
    local index=self:GetSelectedIndex()
    if index then
        for btn in self.IconSelector:EnumerateButtons() do
            if btn:GetSelectionIndex()==index then SmartNavigation:SelectButton(btn) break end
        end
    end
    self.iconSelectorFooter:ShowAndActivateBindings()
end
function popup:SetupGamepad()
    SmartNavigation_MarkFrameSubSection(self,"IconSelectorSection")
    local function prompt(key,target,method,label)
        return GamepadSharedUtility.CreatePromptedBinding(key,GenerateClosure(target[method],target),label)
    end
    local pick=prompt(GAMEPAD_FACE_BOTTOM,SmartNavigation,"Click",ACTION_LABEL_SELECT)
    local ok=prompt(GAMEPAD_FACE_TOP,self,"ConfirmIcon",FRAME_ACTION_CONFIRM)
    local exit=prompt(GAMEPAD_FACE_RIGHT,self,"ExitIconSelector",FRAME_ACTION_EXIT)
    local footer=GamepadSharedUtility.CreatePromptedBindingFooter(self,"IconSelectorFooter")
    self.iconSelectorFooter=footer
    footer:AddPromptedBinding(pick)
    footer:AddPromptedBinding(ok)
    footer:AddPromptedBinding(exit)
    footer:Finalize()
end
local function gamepad(self,enabled)
    local b=self.BorderBox
    if enabled then b.CancelButton:Hide() b.OkayButton:Hide() end
    b.BottomRightCorner:SetAtlas(enabled and "macropopup-bottomleft" or "macropopup-bottomright",true)
    b.BottomRightCorner:SetTexCoord(enabled and 1 or 0,enabled and 0 or 1,0,1)
    if not enabled then b.CancelButton:Show() b.OkayButton:Show() end
end
function popup:InitializeGamepad() gamepad(self,true) end
function popup:UninitializeGamepad() gamepad(self,false) end
function popup:RegisterForTransitions()
    InputUtil.RegisterForInterfaceTransitions(self,nil)
    InputUtil.RegisterGamepadSetup(self,GenerateClosure(self.SetupGamepad,self))
    InputUtil.RegisterGamepadInit(self,GenerateClosure(self.InitializeGamepad,self))
    InputUtil.RegisterGamepadUninit(self,GenerateClosure(self.UninitializeGamepad,self))
end
bind("IconSelectorEditBoxMixin",edit)
bind("SelectedIconButtonMixin",button)
-- Keep the counter and active InputUtil on the same side of source isolation.
if not era then bind("IconSelectorPopupFrameTemplateMixin",{OnShow=popup.OnShow,OnHide=popup.OnHide},true) end
function popup:Update() end
bind("IconSelectorPopupFrameTemplateMixin",popup)
st.clientHooks=st.clientHooks or {}
st.clientHooks["IconSelectorPopupFrameTemplateMixin.Update"]=true

-- Blizzard_HelpFrame/HelpFrame.lua. Keep navigation and queue flags local.
local help,queue,home={},true,true
function help:SetInitialLoading(value)
    self.initialLoading=value
    self.SpinnerOverlay:SetShown(value)
end
function help:GetInitialLoading() return self.initialLoading end
function help:OnLoad()
    self:SetTitle(HELP_FRAME_TITLE)
    for _,event in ipairs({"UPDATE_GM_STATUS","QUICK_TICKET_SYSTEM_STATUS","QUICK_TICKET_THROTTLE_CHANGED",
        "SIMPLE_BROWSER_WEB_PROXY_FAILED","SIMPLE_BROWSER_WEB_ERROR"}) do self:RegisterEvent(event) end
end
function help:OnShow()
    UpdateMicroButtons()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    GetGMStatus()
    if home then HelpBrowser:NavigateHome("KnowledgeBase") end
    self:SetInitialLoading(true)
end
function help:OnHide()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
    UpdateMicroButtons()
end
function help:OnEvent(event,value)
    if event=="UPDATE_GM_STATUS" then
        queue=value==GMTICKET_QUEUE_STATUS_ENABLED
        if value==GMTICKET_QUEUE_STATUS_DISABLED then StaticPopup_Show("HELP_TICKET_QUEUE_DISABLED") end
    elseif event=="SIMPLE_BROWSER_WEB_PROXY_FAILED" then StaticPopup_Show("WEB_PROXY_FAILED")
    elseif event=="SIMPLE_BROWSER_WEB_ERROR" then StaticPopup_Show("WEB_ERROR",tonumber(value)) end
end
function help:OnError(msg)
    if self:GetInitialLoading() then self:ShowUnavailable() return end
    local c=ChatTypeInfo.SYSTEM
    DEFAULT_CHAT_FRAME:AddMessage(msg,c.r,c.g,c.b,c.id)
end
function help:ShowFrame(key,context)
    home=key~=HELPFRAME_SUBMIT_TICKET
    ShowUIPanel(HelpFrame,nil,context)
end
bind("HelpFrameMixin",help)
st.clientHooks["HelpFrameMixin.ShowUnavailable"]=true
if HelpFrame and not rawget(HelpFrame,"ShowFrame") then HelpFrame.ShowFrame=help.ShowFrame end
bind(nil,{
    HelpFrame_IsGMTicketQueueActive=function() return queue end,
    HelpFrame_EscapePressed=function()
        if not HelpFrame:IsShown() then return false end
        ToggleHelpFrame()
        return true
    end,
})
-- GamepadSmartNavigation/Utility.lua, optional string transform.
if not era then
    bind(nil,{
        SmartNavigation_MarkFrameSubSection=function(f,key)
            f.smartNavigationFocusKey=key~=nil and tostring(key) or nil
        end,
        SmartNavigation_IsFrameSubSection=function(f) return f and f.smartNavigationFocusKey~=nil end,
    })
end
