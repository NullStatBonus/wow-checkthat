-- Blizzard_Settings_Shared: category navigation, search and binding feedback.
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_settingsnavigation.lua"
            installed[#installed+1]=path
        end
    end
end

-- As in fake_quickkeys.lua: the measured GetBindingName has no row for most commands.
local function commandName(command) return GetBindingName(command) or _G["BINDING_NAME_"..command] or command end
local list,button,header,panel,rows,search={},{},{},{},{},{}
local selection
local template="SettingsCategoryListButtonTemplate"
-- The full view reuses, scrolls and hides rows as the game does. CreateScrollBoxListLinearView gives a simpler one offline.
local function listView(...) return CreateAndInitFromMixin(ScrollBoxListLinearViewMixin,...) end
function list:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    self.groups,self.allCategories,self.categorySet={},{},1
    local view=listView(0,0,50,0,2)
    view:SetElementFactory(function(factory,data)
        data:Factory(factory,function(frame,item)
            item:InitFrame(frame)
            if not item:IsTemplate(template) then return end
            local function choose()
                if not era and selection:IsSelected(frame) then return end
                selection:Select(frame)
                self:TriggerEvent("OnCategorySelected",item.data.category)
                PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            end
            frame:SetScript("OnClick",choose)
            if not era then
                frame.OnSmartNavSelect=choose
                frame.OnSmartNavClick=function() self:TriggerEvent("OnCategoryActivated",item.data.category) end
            end
            frame.Toggle:RegisterCallback("OnClick",function() self:CreateCategories() end,self)
        end)
    end)
    local function indent(item) return item.data and item.data.indent or 0 end
    if view.SetElementIndentCalculator then view:SetElementIndentCalculator(indent) else view.elementIndentCalculator=indent end
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    local left=CreateAnchor("TOPLEFT",-50,0)
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(self.ScrollBox,self.ScrollBar,
        {left,CreateAnchor("BOTTOMRIGHT",-16,0)},{left,CreateAnchor("BOTTOMRIGHT",0,0)})
    selection=ScrollUtil.AddSelectionBehavior(self.ScrollBox)
    selection:RegisterCallback(SelectionBehaviorMixin.Event.OnSelectionChanged,function(_,item,selected)
        local frame=self.ScrollBox:FindFrame(item)
        if frame then frame:SetSelected(selected) end
        if selected then self.ScrollBox:ScrollToElementData(item,ScrollBoxConstants.AlignNearest) end
    end,self)
end
function list:GetAllCategories() return self.allCategories end
function list:GetCurrentCategory() return self.currentCategory end
function list:GetCategorySet() return self.categorySet end
function list:SetCategorySet(set)
    assert(set==1 or set==2)
    if set~=self.categorySet then
        self.categorySet=set
        self:CreateCategories()
    end
end
local function find(cat,id)
    if cat:GetID()==id then return cat end
    for _,child in ipairs(cat.subcategories or {}) do
        local result=find(child,id)
        if result then return result end
    end
end
function list:GetCategory(id)
    for _,group in ipairs(self.groups) do
        for _,cat in ipairs(group.categories) do
            local result=securecallfunction(find,cat,id)
            if result then return result end
        end
    end
end
function list:AddCategoryInternal(cat,name,addon)
    if not cat:HasParentCategory() then
        local group=self:GetOrCreateGroup(name or "AddOns")
        group.categorySet=addon and 2 or 1
        cat:SetCategorySet(group.categorySet)
        table.insert(group.categories,cat)
        table.sort(group.categories,function(a,b) return a:GetOrder()<b:GetOrder() end)
        self.allCategories={}
        for _,g in ipairs(self.groups) do
            for _,c in ipairs(g.categories) do table.insert(self.allCategories,c) end
        end
    end
    self:CreateCategories()
end
function list:AddCategory(...) self:AddCategoryInternal(...) end
function list:FindCategoryElementData(cat)
    return self.ScrollBox:FindElementDataByPredicate(function(item) return item.data and item.data.category==cat end)
end
function list:SetCurrentCategory(cat)
    self.currentCategory=cat
    self:SetCategorySet(cat:GetCategorySet())
    local parent,rebuild=cat:GetParentCategory(),cat:IsExpanded()
    while parent do
        if not parent:IsExpanded() then parent:SetExpanded(true); rebuild=true end
        parent=parent:GetParentCategory()
    end
    if rebuild then self:CreateCategories() end
    local item=self:FindCategoryElementData(cat)
    if item then selection:SelectElementData(item) end
    return self:GetCategorySet()
end
function list:GenerateElementList()
    local result,index={},0
    local function append(name,data)
        local item=CreateAndInitFromMixin(ScrollBoxFactoryInitializerMixin,name)
        item.data=data
        result[#result+1]=item
        if data and data.category and data.category==self.currentCategory then selection:SelectElementData(item) end
    end
    local function section(cats,sort,indent,label)
        if sort then table.sort(cats,function(a,b) return a:GetName():lower()<b:GetName():lower() end) end
        for _,cat in ipairs(cats) do
            if not cat.redirectCategory then
                append(template,{category=cat,indent=indent,groupText=not era and label or nil})
                if cat:IsExpanded() then section(cat:GetSubcategories(),cat:ShouldSortAlphabetically(),indent+10,label) end
            end
        end
    end
    for _,group in ipairs(self.groups) do
        if group.categorySet==self.categorySet then
            if #result>0 then append("SettingsCategoryListSpacerTemplate") end
            if self.categorySet==1 and group.groupText then
                index=index%3+1
                append("SettingsCategoryListHeaderTemplate",{label=group.groupText,headerIndex=index})
            end
            section(group.categories,self.categorySet==2,0,group.groupText)
        end
    end
    return result
end
function list:CreateCategories()
    self.elementList=self:GenerateElementList()
    if not era then
        local cats={}
        for _,item in ipairs(self.elementList) do
            if item.data and item.data.category then cats[#cats+1]=item.data end
        end
        for i,data in ipairs(cats) do data.categoryIndex,data.categoryTotal=i,#cats end
    end
    self.ScrollBox:SetDataProvider(CreateDataProvider(self.elementList),ScrollBoxConstants.RetainScrollPosition)
    if not era then self:TriggerEvent("OnCategoriesUpdated") end
end
function list:RefreshNewFeatures()
    self.ScrollBox:ForEachFrame(function(frame) if frame.RefreshNewFeature then frame:RefreshNewFeature() end end)
end
-- Blizzard_SettingsPanel.lua. The panel's XML scripts run this once, from fake_settingspanel.lua.
function panel:OnLoad()
    self.settings,self.categoryLayouts,self.modified={},{},{}
    self.NineSlice.Text:SetText(SETTINGS_TITLE)
    self.tabsGroup=CreateRadioButtonGroup()
    self.tabsGroup:AddButtons({self.GameTab,self.AddOnsTab})
    self.tabsGroup:SelectAtIndex(1)
    self.tabsGroup:RegisterCallback(ButtonGroupBaseMixin.Event.Selected,self.OnTabSelected,self)
    self:SetParent(GetAppropriateTopLevelParent())
    local function close() self:Close() end
    self.onCloseCallback=close
    local l,categories=self:GetSettingsList(),self:GetCategoryList()
    for b,info in pairs({[self.CloseButton]={SETTINGS_CLOSE,close},[self.ApplyButton]={SETTINGS_APPLY,function() self:Commit() end},
            [l.Header.DefaultsButton]={SETTINGS_DEFAULTS,function() StaticPopup_Show("GAME_SETTINGS_APPLY_DEFAULTS") end}}) do
        b.Text:SetText(info[1])
        b:SetScript("OnClick",info[2])
    end
    self.SearchBox:HookScript("OnTextChanged",function() self:OnSearchTextChanged() end)
    categories:RegisterCallback("OnCategorySelected",self.SelectCategory,self)
    -- CategoriesUpdated and SettingsUpdated only serve the gamepad. Blizzard's own code has them.
    if not era then categories:RegisterCallback("OnCategoryActivated",self.ActivateCategory,self) end
    l.ScrollBox:SetScript("OnMouseWheel",function(box,delta)
        if not KeybindListener:OnForwardMouseWheel(delta) then ScrollControllerMixin.OnMouseWheel(box,delta) end
    end)
    self.Container.SettingsCanvas:SetScript("OnMouseWheel",nop)
    for event,method in pairs({StoppedListening="OnKeybindStoppedListening",StartedListening="OnKeybindStartedListening",
            UnbindFailed="OnKeybindUnbindFailed",RebindFailed="OnKeybindRebindFailed",RebindSuccess="OnKeybindRebindSuccess"}) do
        EventRegistry:RegisterCallback("KeybindListener."..event,self[method],self)
    end
    CVarCallbackRegistry:RegisterCallbackForAllCVarUpdates(self.OnCVarChanged,self)
    self:RegisterEvent("SETTINGS_PANEL_OPEN")
    self:RegisterEvent("UPDATE_BINDINGS")
    if not era then self:RegisterTransitions() end
end
-- The focus group serves the gamepad. Without Blizzard's own code there is only a placeholder, and nothing to call.
local function gamepad(self,method)
    if self[method]~=st.generated["SettingsPanelMixin."..method] then self[method](self) end
end
function panel:SelectFirstCategory(force)
    local cat=self:GetAllCategories()[1]
    if cat then self:SelectCategory(cat,force) end
end
function panel:OpenToCategory(id,name)
    self:Open()
    local cat=self:GetCategoryList():GetCategory(id)
    if not cat then return false end
    cat:SetExpanded(true)
    if era then self:SelectCategory(cat) else self:ActivateCategory(cat) end
    if name then self:GetSettingsList():ScrollToElementByName(name) end
    return true
end
function panel:ActivateCategory(cat,force)
    self:SelectCategory(cat,force)
    gamepad(self,"FocusContainer")
end
function panel:SelectCategory(cat,force)
    if not force and self:GetCurrentCategory()==cat then return end
    self:ClearActiveCategoryTutorial()
    self:ClearSearchBox()
    self:ClearOutputText()
    self:ClearCurrentCategoryCanvas()
    self:SetCurrentCategory(cat)
    self:DisplayCategory(cat)
    if not era then gamepad(self,"UnfocusContainer") end
    EventRegistry:TriggerEvent("Settings.CategoryChanged",cat)
end
function panel:ClearActiveCategoryTutorial()
    if self.activeCategoryTutorial then self:GetSettingsList().Header.TutorialButton:Click() end
end
function panel:DisplayCategory(cat)
    if not cat then return end
    local h=self:GetSettingsList().Header
    h.Title:SetText(cat:GetName())
    local b,info=h.TutorialButton,cat:GetCategoryTutorialInfo()
    b:SetShown(info)
    if info then b.Ring:Hide() end
    b:SetScript("OnClick",info and info.callback)
    b:SetScript("OnLeave",info and GameTooltip_Hide)
    b:SetScript("OnEnter",info and function()
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT",-22,-22)
        GameTooltip:SetText(info.tooltip)
        GameTooltip:Show()
    end)
    self:DisplayLayout(self:GetLayout(cat))
end
function panel:OnSearchTextChanged()
    local old,text=self.searchText,self.SearchBox:GetText()
    self.searchText=text
    if old==nil or old==text then return end
    local h=self:GetSettingsList().Header
    if not self.SearchBox:HasText() then
        self:DisplayCategory(self:GetCurrentCategory())
        h.DefaultsButton:Show()
        return
    end
    local layout,seen=CreateVerticalLayout(),{}
    local function add(item)
        if item and not seen[item] then layout:AddInitializer(item); seen[item]=true end
    end
    for _,item in ipairs(self:FindInitializersMatchingSearchText(text)) do add(item.parentInitializer); add(item) end
    if layout:IsEmpty() then add(CreateSettingsListSectionHeaderInitializer(SETTINGS_SEARCH_NOTHING_FOUND)) end
    h.Title:SetText(SETTINGS_SEARCH_RESULTS)
    self:DisplayLayout(layout)
    h.DefaultsButton:Hide()
    h.TutorialButton:Hide()
    self:ClearActiveCategoryTutorial()
end
function rows:OnLoad()
    if not era then CallbackRegistryMixin.OnLoad(self) end
    local view=listView(10,10,25,0,9)
    view:SetElementFactory(function(factory,item)
        securecallfunction(item.Factory,item,factory,function(frame,data) securecallfunction(data.InitFrame,data,frame) end)
    end)
    view:SetElementResetter(function(frame,item) securecallfunction(item.Resetter,item,frame) end)
    view:SetElementExtentCalculator(function(_,item)
        return securecallfunction(item.GetExtent,item) or view:GetTemplateExtent(securecallfunction(item.GetTemplate,item))
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    local anchors={CreateAnchor("TOPLEFT",self.Header,"BOTTOMLEFT",-15,-2),CreateAnchor("BOTTOMRIGHT",-20,-2)}
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(self.ScrollBox,self.ScrollBar,anchors,anchors)
    ScrollUtil.AddResizableChildrenBehavior(self.ScrollBox)
end
function rows:Display(items)
    local provider=CreateDataProvider()
    for _,item in ipairs(items) do if item:ShouldShow() then provider:Insert(item) end end
    securecallfunction(self.ScrollBox.SetDataProvider,self.ScrollBox,provider)
    if not era then self:TriggerEvent("OnSettingsUpdated") end
end
function rows:RepairDisplay(layout)
    local order,shown,provider={},{},self.ScrollBox:GetDataProvider()
    for i,item in layout:EnumerateInitializers() do order[item]=i end
    for i,item in provider:ReverseEnumerate() do
        if item:ShouldShow() then shown[item]=true else provider:RemoveIndex(i) end
    end
    for _,item in ipairs(layout:GetInitializers()) do
        if not shown[item] and item:ShouldShow() then provider:Insert(item) end
    end
    provider:SetSortComparator(function(a,b) return order[a]<order[b] end)
    provider:ClearSortComparator()
end
function rows:ScrollToElementByName(name)
    self.ScrollBox:ScrollToElementDataByPredicate(function(item)
        local data=rawget(item,"data")
        return data and rawget(data,"name")==name
    end,ScrollBoxConstants.AlignBegin)
end
bind("SettingsCategoryListMixin",list)

function header:Init(item)
    self.Label:SetText(item.data.label)
    self.Background:SetAtlas("Options_CategoryHeader_"..item.data.headerIndex,true)
end
function button:OnLoad()
    self.Toggle:SetScript("OnClick",function() self:SetExpanded(not self:GetElementData().data.category:IsExpanded()) end)
end
function button:SetExpanded(expanded)
    self:GetElementData().data.category:SetExpanded(expanded)
    local name=expanded and "common-button-dropdown-open" or "common-button-dropdown-closed"
    self.Toggle:SetNormalTexture(name)
    self.Toggle:SetPushedTexture(name.."pressed")
end
function button:UpdateStateInternal(selected)
    local highlight=selected or self:GetElementData().data.category:HasParentCategory()
    self.Label:SetFontObject(highlight and "GameFontHighlight" or "GameFontNormal")
    if selected or self.over then
        self.Texture:SetAtlas(selected and "Options_List_Active" or "Options_List_Hover",true)
        self.Texture:Show()
    else self.Texture:Hide() end
end
function button:OnButtonStateChanged() self:UpdateStateInternal(selection:IsSelected(self)) end
function button:SetSelected(selected) self:UpdateStateInternal(selected) end
local function hasNew(cat)
    local layout=SettingsPanel:GetLayout(cat)
    if layout and layout:IsVerticalLayout() then
        for _,item in layout:EnumerateInitializers() do
            if item.IsNewTagShown and item:IsNewTagShown() then return true end
        end
    end
    return false
end
function button:RefreshNewFeature()
    local f=self.NewFeature
    local show=f.BGLabel and f.Label and securecallfunction(hasNew,self:GetElementData().data.category)
    if show then
        f.BGLabel:SetPoint("RIGHT",.5,-.5)
        f.Label:SetPoint("RIGHT",0,0)
    end
    f:SetShown(show)
end
function button:Init(item)
    local cat=item.data.category
    self.Label:SetText(cat:GetName())
    self.Toggle:SetShown(cat:HasSubcategories())
    self:RefreshNewFeature()
    self:SetExpanded(cat:IsExpanded())
    self:OnButtonStateChanged()
    if not era then SmartNavigation_SetCustomCursorAnchorPointForFrame(self,CreateAnchor("RIGHT",self,"LEFT",30)) end
end
function button:NarrationGetName() return self.Label:GetText() end
function button:NarrationNavigationShouldSkipTooltips() return true end
function button:NarrationGetContext()
    local item=self:GetElementData()
    if not item or not item.data then return NARRATION_OBJECT_BUTTON end
    return NarrationUtil.MakeNarrationString(NARRATION_OBJECT_BUTTON,item.data.groupText)
end
function button:NarrationGetIndexInfo()
    local item=self:GetElementData()
    local d=item and item.data
    if d and d.categoryIndex and d.categoryIndex~=0 then return NarrationUtil.MakeIndexInfo(d.categoryIndex,d.categoryTotal) end
end
function search:Init(item) self.Title:SetText(item:GetData().category:GetQualifiedName()) end
function search:OnClick() SettingsPanel:SelectCategory(self:GetElementData():GetData().category,true) end
function search:OnEnter() self.MouseoverOverlay:Show() end
function search:OnLeave() self.MouseoverOverlay:Hide() end
function rows:GetInputBlocker() return self.ScrollBox.InputBlocker end
function rows:SetInputBlockerShown(show)
    local b=self:GetInputBlocker()
    if show then b:SetFrameStrata("DIALOG"); b:Show() else b:Hide() end
end
function panel:OnKeybindStartedListening(action)
    self.SearchBox:Disable()
    self.InputBlocker:Show()
    self.InputBlocker:SetFrameStrata("DIALOG")
    local l=self:GetSettingsList()
    l:SetInputBlockerShown(true)
    self:SetOutputText(SETTINGS_BIND_KEY_TO_COMMAND_OR_CANCEL:format(commandName(action),GetBindingText("ESCAPE")))
    EventRegistry:TriggerEvent("Settings.ReparentBindingsToInputBlocker",l:GetInputBlocker())
end
function panel:OnKeybindStoppedListening()
    self:RenewKeybinds()
    self.SearchBox:Enable()
    self.InputBlocker:Hide()
    self:GetSettingsList():SetInputBlockerShown(false)
    self:SetOutputText(nil)
    EventRegistry:TriggerEvent("Settings.UnparentBindingsToInputBlocker")
end
function panel:OnKeybindUnbindFailed(_,action,index)
    local fmt=index==1 and PRIMARY_KEY_UNBOUND_ERROR or KEY_UNBOUND_ERROR
    self:SetOutputText(fmt:format(commandName(action)))
end
function panel:OnKeybindRebindFailed() self:SetOutputText(KEYBINDINGFRAME_MOUSEWHEEL_ERROR) end
function panel:OnKeybindRebindSuccess() self:SetOutputText(KEY_BOUND) end
function panel:Flush()
    KeybindListener:StopListening()
    self:ClearOutputText()
    self:ClearSearchBox()
    self:WipeModifiedTable()
end
function panel:ExitWithoutCommit()
    local flags,undo=Settings.CommitFlag,{}
    for obj in pairs(self.modified) do
        if (securecallfunction(obj.HasCommitFlag,obj,flags.Revertable) or securecallfunction(obj.HasCommitFlag,obj,flags.Apply))
            and not securecallfunction(obj.HasCommitFlag,obj,flags.IgnoreApply) then undo[#undo+1]=obj end
    end
    for _,obj in ipairs(undo) do securecallfunction(obj.Revert,obj) end
    self:Flush()
    self:TransitionBackOpeningPanel()
end
function panel:OnShow()
    self:SelectFirstCategory(true)
    local categories,addons=self:GetCategoryList(),false
    for _,cat in ipairs(categories.allCategories) do
        if cat.categorySet==2 then addons=true; break end
    end
    if not addons then self.GameTab:Hide(); self.AddOnsTab:Hide() end
    if C_Glue.IsOnGlueScreen() then
        self:SetFrameStrata("DIALOG")
        GlueParent_AddModalFrame(self)
        self.NineSlice.Text:SetText(SYSTEMOPTIONS_MENU)
    else
        self.NineSlice.Text:SetText(SETTINGS_TITLE)
        UpdateMicroButtons()
    end
    self:CheckApplyButton()
    self:CallRefreshOnCanvases()
    self:CheckTutorials()
    categories:RefreshNewFeatures()
    if not era and InputUtil.IsGamepadUIEnabled() then
        if InGlue() then SmartNavigation:ActivateBinding() end
        SmartNavigation:RegisterCallback("HitLeftEdge",self.UnfocusContainer,self)
        SmartNavigation:RegisterCallback("HitBottomEdge",self.FocusApplyOrClose,self)
        SmartNavigation:SetSmartNavPanelInfoAddedCallback(self,function(info) self:SmartNavPanelInfoAdded(info) end)
    end
end
function panel:OnHide()
    self:Flush()
    self:ClearActiveCategoryTutorial()
    if C_Glue.IsOnGlueScreen() then
        GlueParent_RemoveModalFrame(self)
        GlueParent_CloseSecondaryScreen()
        return
    end
    UpdateMicroButtons()
    SaveBindings(Settings.GetValue("PROXY_CHARACTER_SPECIFIC_BINDINGS") and Enum.BindingSet.Character or Enum.BindingSet.Account)
    if not era and InputUtil.IsGamepadUIEnabled() then
        SmartNavigation:UnregisterCallback("HitLeftEdge",self)
        SmartNavigation:UnregisterCallback("HitBottomEdge",self)
    end
    EventRegistry:TriggerEvent("SettingsPanel.OnHide")
end
bind("SettingsCategoryListHeaderMixin",header)
bind("SettingsCategoryListButtonMixin",button)
bind("SettingsListSearchCategoryMixin",search)
bind("SettingsPanelMixin",panel)
bind("SettingsListMixin",rows)
