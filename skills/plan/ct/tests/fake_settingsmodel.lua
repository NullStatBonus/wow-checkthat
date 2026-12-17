-- Blizzard_Settings_Shared/{Blizzard_Setting,Blizzard_Category,Blizzard_SettingsInbound}.lua.
-- Both clients use the same models. The simulated panel shares fake_defaults' public registries.
local st,installed,era=...
local model=st.settingsModel
if not model then return end
local function bind(name,key,fn,live)
    local path,t=name.."."..key,_G[name]
    if not t then return end
    if st.generated[path] and t[key]==st.generated[path] then
        installed[#installed+1]=path
    elseif not (live and (st.installedFrom[path]=="blizzard-ui" or st.installedFrom[path]=="fake_defaults.lua")) then return end
    t[key]=fn
    st.generated[path],st.installedFrom[path]=nil,"fake_settingsmodel.lua"
end

local category=model.categories
function category:Init(name)
    self.ID,self.subcategories=model.nextCategoryID(),{}
    self.order=self.ID
    self:SetName(name)
end
function category:GetParentCategory() return self.parentCategory end
function category:SetParentCategory(parent) self.parentCategory=parent end
function category:CreateSubcategory(name,description)
    local child=Settings.CreateCategory(name,description)
    child:SetParentCategory(self)
    table.insert(self.subcategories,child)
    return child
end
for key,fn in pairs(category) do
    bind("SettingsCategoryMixin",key,fn,key=="Init" or key=="CreateSubcategory" or key=="GetQualifiedName")
end

local setting=model.methods
function setting:Init(name,variable,kind)
    self.name,self.variable,self.variableType=name,variable,kind
    self.commitFlags,self.ignoreApplyOverride=Settings.CommitFlag.None,nil
end
function setting:GetVariable() return self.variable end
function setting:GetVariableType() return self.variableType end
function setting:GetName() return self:GetNameDerived() end
function setting:GetDefaultValue() return self:GetDefaultValueDerived() end
function setting:GetCommitOrder() return self.commitOrder or 0 end
function setting:SetCommitOrder(value) self.commitOrder=value end
function setting:SetLocked(value) self.locked=value end
function setting:IsLocked() return self.locked end
function setting:SetIgnoreApplyOverride(value) self.ignoreApplyOverride=value end
function setting:UpdateIgnoreApplyFlag()
    if self.ignoreApplyOverride==true then self:AddCommitFlag(Settings.CommitFlag.IgnoreApply)
    elseif self.ignoreApplyOverride==false then self:RemoveCommitFlag(Settings.CommitFlag.IgnoreApply) end
end
local function resolve(v)
    if type(v)=="function" then return securecallfunction(v) end
    return v
end
local function initDerived(self,name,variable,kind,default)
    if kind==nil then
        assert(default~=nil)
        kind=type(resolve(default))
    end
    setting.Init(self,name,variable,kind)
    self.defaultValue=default
    function self:GetNameDerived() return resolve(name) end
    function self:GetDefaultValueDerived() return resolve(default) end
end
local function initProxy(self,name,variable,kind,default,getter,setter)
    initDerived(self,name,variable,kind,default)
    if type(resolve(name))~="string" then error("'name' requires string type or a function that returns a string.") end
    if type(variable)~="string" then error("'variable' requires string type.") end
    if type(self.variableType)~="string" then error("'variableType' requires string type.") end
    if default~=nil and type(resolve(default))~=self.variableType then
        error(("'defaultValue' argument for '%s' doesn't match variable type '%s'."):format(variable,self.variableType))
    end
    self.getValue,self.setValue=getter,setter
    function self:GetValueDerived() return securecallfunction(self.getValue) end
    function self:SetValueDerived(v) securecallfunction(self.setValue,v) end
end
local function initAddon(self,name,variable,key,db,kind,default)
    initDerived(self,name,variable,kind,default)
    assert(type(db)=="table","'variableTbl' argument must be a table.")
    self.variableKey,self.variableTbl=key,db
    if db[key]==nil then db[key]=default end
    function self:GetValueDerived() return self.variableTbl[self.variableKey] end
    function self:SetValueDerived(v) self.variableTbl[self.variableKey]=v end
end
-- The source loader traps errors on these calls, including invalid type writes.
-- Notifications must use the same registry as Settings.SetOnValueChangedCallback.
local live={TriggerValueChanged=true,SetValueChangedCallback=true,ApplyValue=true,
    SetValue=true,SetValueToDefault=true,Commit=true}
for _,name in ipairs({"SettingMixin","ProxySettingMixin","AddOnSettingMixin"}) do
    for key,fn in pairs(setting) do
        if key~="Init" or name=="SettingMixin" then
            bind(name,key,fn,live[key])
        end
    end
end
bind("AddOnSettingMixin","Init",initAddon)
bind("ProxySettingMixin","Init",initProxy,true)

-- Mirror the delegate's argument restrictions. Its private attribute transfer and
-- taint isolation are not available in the offline client.
local inbound={}
local function checked(...)
    for i=1,select("#",...) do
        if type(select(i,...))=="function" then error("Function values are not allowed for settings APIs") end
    end
    return ...
end
for _,key in ipairs({"RegisterVerticalLayoutCategory","RegisterVerticalLayoutSubcategory",
    "RegisterCanvasLayoutCategory","RegisterCanvasLayoutSubcategory","AssignLayoutToCategory",
    "CreateElementInitializer","CreateSettingInitializer","CreatePanelInitializer","RegisterInitializer"}) do
    inbound[key]=function(...) return Settings[key](checked(...)) end
end
function inbound.RegisterCategory(cat,group,addon)
    checked(cat,group,addon)
    if addon then Settings.RegisterAddOnCategory(cat) else Settings.RegisterCategory(cat,group) end
    if group and not cat:HasParentCategory() then cat.group=group end
end
function inbound.SetKeybindingsCategory(cat) Settings.SetKeybindingsCategory(cat) end
function inbound.AssignTutorialToCategory(cat,tooltip,callback)
    Settings.AssignTutorialToCategory(cat,tooltip,callback)
end
function inbound.SetCurrentLayout(layout)
    SettingsPanel:SetCurrentLayout(layout)
end
function inbound.RepairDisplay()
    SettingsPanel:RepairDisplay()
end
local function changed(_,obj,value)
    checked(obj,value)
    SettingsPanel:OnSettingValueChanged(obj,value)
end
function inbound.RegisterOnSettingValueChanged(variable)
    Settings.SetOnValueChangedCallback(variable,changed,SettingsInbound)
end
function inbound.RegisterSetting(cat,obj)
    checked(cat,obj)
    local variable=obj:GetVariable()
    if model.byVariable[variable] then error(("Setting variable '%s' was previously registered."):format(variable)) end
    model.byVariable[variable]=obj
    SettingsPanel.settings[obj]=cat
    if type(cat)=="table" then
        cat.settings=cat.settings or {}
        table.insert(cat.settings,obj)
    end
    SettingsInbound.RegisterOnSettingValueChanged(variable)
end
function inbound.CreateAddOnSetting(cat,...)
    local obj=CreateAndInitFromMixin(AddOnSettingMixin,checked(...))
    inbound.RegisterSetting(cat,obj)
    return obj
end
function inbound.CreateProxySetting(cat,...)
    local obj=CreateAndInitFromMixin(ProxySettingMixin,...)
    inbound.RegisterSetting(cat,obj)
    return obj
end
for key,fn in pairs(inbound) do bind("SettingsInbound",key,fn,true) end

-- Blizzard_SettingsPanel.lua. Both public registration paths feed the same
-- panel, even though the offline client does not instantiate the panel XML.
local panel={}
function model.track(cat,obj)
    for key,fn in pairs(setting) do
        if key~="Init" and obj[key]==nil then obj[key]=fn end
    end
    if cat and obj.variable then
        SettingsPanel.settings[obj]=cat
        -- The public offline API permits NotifyUpdate after a saved key is
        -- cleared. Keep that nil notification for addons out of the panel.
        Settings.SetOnValueChangedCallback(obj.variable,function(owner,s,value)
            if value~=nil then changed(owner,s,value) end
        end,SettingsInbound)
    end
end
function panel:GetSettingsList() return self.Container.SettingsList end
function panel:GetSettingsCanvas() return self.Container.SettingsCanvas end
function panel:GetLayout(cat) return self.categoryLayouts[cat] or cat.layout end
function panel:AssignLayoutToCategory(cat,layout)
    self.categoryLayouts[cat]=layout
    if self==SettingsPanel then cat.layout=layout end
end
function panel:RegisterInitializer(cat,row) self:GetLayout(cat):AddInitializer(row) end
function panel:GetSetting(variable)
    for obj in pairs(self.settings) do
        if obj:GetVariable()==variable then return obj end
    end
end
function panel:RegisterSetting(cat,obj)
    inbound.RegisterSetting(cat,obj)
    self.settings[obj]=cat
end
function panel:RegisterCategory(cat,group,addon)
    if self~=SettingsPanel then self:GetCategoryList():AddCategory(cat,group,addon); return end
    inbound.RegisterCategory(cat,group,addon)
end
function panel:GetAllCategories()
    if self~=SettingsPanel then return self:GetCategoryList():GetAllCategories() end
    local roots={}
    for _,cat in ipairs(model.allCategories) do
        if cat.registered and not cat:HasParentCategory() then roots[#roots+1]=cat end
    end
    return roots
end
function panel:GetCategory(id)
    if self==SettingsPanel then return Settings.GetCategory(id) end
    return self:GetCategoryList():GetCategory(id)
end
function panel:SetCurrentCategory(cat)
    local list=self:GetCategoryList()
    if self==SettingsPanel then
        list.currentCategory=cat
        list.categorySet=cat:GetCategorySet()
        local parent=cat:GetParentCategory()
        while parent do
            parent:SetExpanded(true)
            parent=parent:GetParentCategory()
        end
    else
        self.tabsGroup:SelectAtIndex(list:SetCurrentCategory(cat))
    end
    self:CheckApplyButton()
end
function panel:GetCurrentCategory()
    if self==SettingsPanel then return rawget(self:GetCategoryList(),"currentCategory") end
    return self:GetCategoryList():GetCurrentCategory()
end
function panel:SetCurrentLayout(layout)
    self.currentLayout=layout
    if self==SettingsPanel then model.setLayout(layout) end
end
function panel:GetCurrentLayout() return self.currentLayout end
function panel:RepairDisplay()
    local layout=self.currentLayout
    if layout and layout:GetLayoutType()==SettingsLayoutMixin.LayoutType.Vertical then
        local list=self:GetSettingsList()
        if type(list.RepairDisplay)=="function" then securecallfunction(list.RepairDisplay,list,layout) end
    end
end
function panel:OnSettingValueChanged(obj,value)
    assert(value~=nil)
    if not self:IsShown() then return end
    self.modified[obj]=securecallfunction(obj.IsModified,obj) and obj or nil
    securecallfunction(obj.UpdateIgnoreApplyFlag,obj)
    self:CheckApplyButton()
    SettingsInbound.RepairDisplay()
end
function panel:OnCVarChanged(name,value)
    local obj=self:GetSetting(name)
    if not obj or obj:GetValue()==nil then return end
    local converted=securecallfunction(obj.ConvertValueInternal,obj,value)
    securecallfunction(obj.SetValue,obj,converted,true)
end
function panel:HasUnappliedSettings()
    local flags=Settings.CommitFlag
    for obj in pairs(self.modified) do
        if obj:HasCommitFlag(flags.Apply) and not obj:HasCommitFlag(flags.IgnoreApply) then return true end
    end
    return false
end
function panel:SetApplyButtonEnabled(value)
    self.ApplyButton:SetEnabled(value)
    self.ApplyButton:SetShown(value)
end
function panel:CheckApplyButton() self:SetApplyButtonEnabled(self:HasUnappliedSettings()) end
function panel:WipeModifiedTable() wipe(self.modified); self:CheckApplyButton() end
function panel:CancelPendingRevertTimer()
    local timer=rawget(self,"Timer")
    if timer then timer:Cancel(); self.Timer=nil end
end
function panel:DiscardRevertableSettings()
    self.revertableSettings=nil
    self:WipeModifiedTable()
    self:CancelPendingRevertTimer()
end
local function ordered(objects,cat,lock)
    local list={}
    for obj,owner in pairs(objects) do
        if not cat or cat==owner then
            list[#list+1]=obj
            if lock then obj:LockPendingValue() end
        end
    end
    table.sort(list,function(a,b) return a:GetCommitOrder()<b:GetCommitOrder() end)
    return list
end
local function flagsFor(obj,flags)
    local f=Settings.CommitFlag
    flags[1]=flags[1] or obj:HasCommitFlag(f.SaveBindings)
    flags[2]=flags[2] or obj:HasCommitFlag(f.GxRestart)
    flags[3]=flags[3] or obj:HasCommitFlag(f.UpdateWindow)
    if not era then flags[4]=flags[4] or obj:HasCommitFlag(f.UIReload) end
end
function panel:FinalizeCommit(save,restart,window,reload)
    if save then SaveBindings(GetCurrentBindingSet()) end
    if restart then RestartGx() end
    if window then UpdateWindow() end
    if not era and reload then UIReload() end
end
function panel:CommitSettings(unrevertable)
    self.revertableSettings={}
    local flags={false,false,false,false}
    local list=ordered(self.modified,nil,true)
    if #list>0 then
        self.isCommitInProgress=true
        for _,obj in ipairs(list) do
            flagsFor(obj,flags)
            if not unrevertable and obj:HasCommitFlag(Settings.CommitFlag.Revertable) then
                table.insert(self.revertableSettings,{setting=obj,originalValue=securecallfunction(obj.GetValueDerived,obj)})
            end
            securecallfunction(obj.Commit,obj)
        end
        self.isCommitInProgress=nil
    end
    self:FinalizeCommit(unpack(flags,1,era and 3 or 4))
    if #self.revertableSettings>0 then
        StaticPopup_Show("GAME_SETTINGS_TIMED_CONFIRMATION",nil,nil,8)
        self.Timer=C_Timer.NewTimer(8,function()
            self:RevertSettings()
            StaticPopup_Hide("GAME_SETTINGS_TIMED_CONFIRMATION")
        end)
    end
end
function panel:RevertSettings()
    local flags={false,false,false,false}
    for _,data in ipairs(self.revertableSettings) do
        flagsFor(data.setting,flags)
        securecallfunction(data.setting.SetValue,data.setting,data.originalValue,true)
    end
    self:WipeModifiedTable()
    self:CancelPendingRevertTimer()
    self:FinalizeCommit(unpack(flags,1,era and 3 or 4))
end
function panel:CommitBindings()
    if not C_Glue.IsOnGlueScreen() then
        SaveBindings(GetCurrentBindingSet())
        securecallfunction(SaveAllCustomBindings,true)
    end
end
function panel:Commit(unrevertable)
    self:CommitCanvases()
    self:CommitSettings(unrevertable)
    self:CommitBindings()
    self:WipeModifiedTable()
end
local function canvas(layout) return layout:GetLayoutType()==SettingsLayoutMixin.LayoutType.Canvas end
local function call(frame,method)
    if type(frame[method])=="function" then securecallfunction(frame[method],frame) end
end
function panel:ForEachCanvas(callback)
    local function visit(cat)
        local layout=self:GetLayout(cat)
        if layout and canvas(layout) then securecallfunction(callback,layout:GetFrame()) end
        for _,child in ipairs(cat:GetSubcategories()) do visit(child) end
    end
    for _,cat in ipairs(self:GetAllCategories()) do visit(cat) end
end
function panel:CommitCanvases() self:ForEachCanvas(function(frame) call(frame,"OnCommit") end) end
function panel:CallDefaultOnCanvases() self:ForEachCanvas(function(frame) call(frame,"OnDefault") end) end
function panel:CallRefreshOnCanvases() self:ForEachCanvas(function(frame) call(frame,"OnRefresh") end) end
function panel:SetIsSettingDefaults(value) self.isSettingDefaults=value end
function panel:CheckIsSettingDefaults() return self.isSettingDefaults end
local function defaults(self,cat)
    local flags={false,false,false,false}
    local kiosk=Kiosk.IsEnabled()
    for _,obj in ipairs(ordered(self.settings,cat)) do
        if not kiosk or not obj:HasCommitFlag(Settings.CommitFlag.KioskProtected) then
            if securecallfunction(obj.SetValueToDefault,obj) then flagsFor(obj,flags) end
            if cat then self.modified[obj]=nil end
        end
    end
    return unpack(flags,1,era and 3 or 4)
end
function panel:SetCurrentCategorySettingsToDefaults()
    self:SetIsSettingDefaults(true)
    local cat=self:GetCurrentCategory()
    if cat then
        local flags={defaults(self,cat)}
        for _,root in ipairs(self:GetAllCategories()) do
            if root==cat and canvas(self:GetLayout(root)) then call(self:GetLayout(root):GetFrame(),"OnDefault") end
        end
        self:FinalizeCommit(unpack(flags))
    end
    self:CheckApplyButton()
    if cat==self.keybindingsCategory then Settings.SafeLoadBindings(Enum.BindingSet.Default) end
    EventRegistry:TriggerEvent("Settings.CategoryDefaulted",cat)
    self:SetIsSettingDefaults(false)
end
function panel:SetAllSettingsToDefaults()
    self:SetIsSettingDefaults(true)
    C_VoiceChat.SetPushToTalkBinding({GetCVarDefault("VoicePushToTalkKeybind")})
    local flags={defaults(self)}
    self:CallDefaultOnCanvases()
    self:WipeModifiedTable()
    self:CheckApplyButton()
    self:FinalizeCommit(unpack(flags))
    Settings.SafeLoadBindings(Enum.BindingSet.Default)
    EventRegistry:TriggerEvent("Settings.Defaulted")
    self:SetIsSettingDefaults(false)
end
function panel:DisplayLayout(layout)
    if not layout then return end
    SettingsInbound.SetCurrentLayout(layout)
    local list,container=self:GetSettingsList(),self:GetSettingsCanvas()
    if canvas(layout) then
        local frame=layout:GetFrame()
        frame:SetParent(container)
        frame:ClearAllPoints()
        local anchors=layout:GetAnchorPoints()
        if #anchors==0 then frame:SetAllPoints(container) end
        for _,a in ipairs(anchors) do frame:SetPoint(a.p,a.x,a.y) end
        frame:Show()
        call(frame,"OnRefresh")
        container:Show()
        list:Hide()
    else
        if type(list.Display)=="function" then list:Display(layout:GetInitializers())
        else list.initializers=layout:GetInitializers() end
        list:Show()
        container:Hide()
    end
end
function panel:ClearCurrentCategoryCanvas()
    local cat=self:GetCurrentCategory()
    local layout=cat and self:GetLayout(cat)
    if layout and canvas(layout) then
        local frame=layout:GetFrame()
        frame:SetParent(nil)
        frame:ClearAllPoints()
        frame:Hide()
    end
end
local function matches(self,words)
    for _,word in ipairs(words) do
        for _,tag in ipairs(self.searchTags or {}) do
            local first,last=tag:find(word,1,true)
            if first then return last-first end
        end
    end
end
bind("SettingsSearchableElementMixin","MatchesSearchTags",matches)
function panel:FindInitializersMatchingSearchText(text)
    local words,rows={text:upper()},{}
    for word in words[1]:gmatch("[^, ]+") do words[#words+1]=word end
    local function collect(cat)
        local layout=self:GetLayout(cat)
        if not layout or not layout:IsVerticalLayout() then return end
        for _,row in layout:EnumerateInitializers() do
            if not row:IsSearchIgnoredInLayout(layout) and row:ShouldShow() then
                local score=(row.MatchesSearchTags or matches)(row,words)
                if score then rows[#rows+1]={cat=cat.redirectCategory or cat,row=row,score=score,index=#rows+1} end
            end
        end
    end
    for _,cat in ipairs(self:GetAllCategories()) do
        collect(cat)
        for _,child in pairs(cat:GetSubcategories()) do collect(child) end
    end
    table.sort(rows,function(a,b) return a.score>b.score or a.score==b.score and a.index<b.index end)
    local groups,order,result={},{},{}
    for _,match in ipairs(rows) do
        local cat=match.cat
        if not groups[cat] then
            groups[cat]={Settings.CreateElementInitializer("SettingsListSearchCategoryTemplate",{category=cat})}
            order[#order+1]=groups[cat]
        end
        table.insert(groups[cat],match.row)
    end
    for _,group in ipairs(order) do
        for _,row in ipairs(group) do result[#result+1]=row end
    end
    return result
end
function panel:ClearSearchBox() self.SearchBox:SetText("") end
function panel:SetOutputText(value) self.OutputText:SetText(value) end
function panel:ClearOutputText() self.OutputText:SetText(nil) end
function panel:RenewKeybinds() EventRegistry:TriggerEvent("Settings.UpdateKeybinds") end
function panel:OnEvent(event,id,element)
    if event=="SETTINGS_PANEL_OPEN" then
        if id~=nil then self:OpenToCategory(id,element) else self:Open() end
    elseif event=="UPDATE_BINDINGS" then self:RenewKeybinds() end
end
function panel:OnTabSelected(tab)
    self:GetCategoryList():SetCategorySet(tab.categorySet)
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
end
function panel:CheckTutorials() end
st.clientHooks=st.clientHooks or {}
st.clientHooks["SettingsPanelMixin.CheckTutorials"]=true
for key,fn in pairs(panel) do
    bind("SettingsPanelMixin",key,fn)
    if SettingsPanel and rawget(SettingsPanel,key)==nil then SettingsPanel[key]=fn end
end

-- Blizzard_SettingControls, ScrollUtil and NewDefinitionsFramework.
-- Reuse the public row methods so predicates, layouts and callbacks stay live.
local row=model.initializer
if not row or not rawget(_G,"SettingsListElementInitializer") then return end
local function provide(owner,prefix,key,fn)
    local path=prefix..key
    -- Source wrappers swallow assertion errors and capture the loader's private tag lists.
    local shared=owner==_G or key=="IsNewTagShown" or key=="MarkSettingAsSeen" or
        key=="SetParentInitializer" or key=="GetExtent" and owner==SettingsExpandableSectionInitializer
    if not owner then return end
    if st.generated[path] and rawget(owner,key)==st.generated[path] then
        installed[#installed+1]=path
    elseif not (shared and st.installedFrom[path]=="blizzard-ui") then return end
    owner[key]=fn
    st.generated[path],st.installedFrom[path]=nil,"fake_settingsmodel.lua"
end
NewSettings,NewSettingsSeen,NewSettingsPredicates=NewSettings or {},NewSettingsSeen or {},NewSettingsPredicates or {}
local version=GetBuildInfo()
local function isNew(key)
    for _,id in ipairs(NewSettings[version] or {}) do
        if key==id then
            local predicate=NewSettingsPredicates[key]
            if not predicate then return true end
            local result=predicate()
            if era then assertsafe(type(result)=="boolean") end
            return not not result
        end
    end
    return false
end
provide(_G,"","IsNewSettingInCurrentVersion",isNew)
provide(_G,"","IsUnseenNewSettingInCurrentVersion",function(key)
    if isNew(key) then return not NewSettingsSeen[key] end
    return nil
end)
provide(_G,"","CurrentVersionHasNewUnseenSettings",function()
    for _,id in ipairs(NewSettings[version] or {}) do
        if not NewSettingsSeen[id] and isNew(id) then return true end
    end
    return false
end)
provide(_G,"","MarkNewSettingAsSeen",function(key)
    if isNew(key) then
        NewSettingsSeen[key]=true
        if not era then EventRegistry:TriggerEvent("NewSettingSeen",key) end
    end
end)
local tags={}
function tags:IsNewTagShown()
    if self.data.newTagID then return IsNewSettingInCurrentVersion(self.data.newTagID) end
end
function tags:MarkSettingAsSeen()
    if self.data.newTagID then MarkNewSettingAsSeen(self.data.newTagID); return true end
end
function row:IsNewTagShown()
    local result=tags.IsNewTagShown(self)
    if result~=nil then return result end
    local obj=self:GetSetting()
    return obj and IsNewSettingInCurrentVersion(obj:GetVariable())
end
function row:MarkSettingAsSeen()
    if not tags.MarkSettingAsSeen(self) then MarkNewSettingAsSeen(self:GetSetting():GetVariable()) end
end
function row:Init(template,data) self.frameTemplate,self.data=template,data or {} end
function row:GetTemplate() assert(self.frameTemplate); return self.frameTemplate end
function row:GetExtent() return nil end
function row:IsTemplate(template) return self.frameTemplate==template end
function row:Factory(factory,initializer) factory(self:GetTemplate(),initializer) end
function row:InitFrame(frame) if frame.Init then frame:Init(self) end end
function row:Resetter(frame) if frame.Release then frame:Release(self) end end
function row:SetKioskProtected() self.data.kioskProtected=true end
function row:IsKioskProtected() return self.data.kioskProtected end
function row:SetSettingIntercept(fn) self.settingIntercept=fn end
function row:GetSettingIntercept() return self.settingIntercept end
function row:AddEvaluateStateFrameEvent(event)
    self.evaluateStateFrameEvents=self.evaluateStateFrameEvents or {}
    table.insert(self.evaluateStateFrameEvents,event)
end
function row:GetEvaluateStateFrameEvents() return self.evaluateStateFrameEvents end
function row:AddEvaluateStateCVar(name)
    self.evaluateStateCVars=self.evaluateStateCVars or {}
    table.insert(self.evaluateStateCVars,name)
end
function row:GetEvaluateStateCVars() return self.evaluateStateCVars end
row.MatchesSearchTags=matches
local section={}
function section:GetExtent() error("Implement GetExtent") end
function section:GetName() return self.data and self.data.name or "" end
for _,name in ipairs({"SettingsListElementInitializer","SettingsListPanelInitializer","SettingsExpandableSectionInitializer",
    "SettingsSearchableElementMixin","SettingsNewTagMixin","SettingsElementHierarchyMixin","ScrollBoxFactoryInitializerMixin"}) do
    local override=name=="SettingsExpandableSectionInitializer" and section or name~="SettingsListElementInitializer" and tags or {}
    for key,fn in pairs(row) do provide(rawget(_G,name),name..".",key,override[key] or fn) end
end

-- Combat, CombatOverrides, AudioOverrides and KeybindingsOverrides mirror
-- these rows into other categories. Defer CVar registration until first use.
provide(_G,"","CreateSettingsListSearchCategoryInitializer",function(cat)
    return Settings.CreateElementInitializer("SettingsListSearchCategoryTemplate",{category=cat})
end)
provide(_G,"","CreateSettingsAddOnDisabledLabelInitializer",function()
    return Settings.CreateElementInitializer("SettingsAddOnDisabledLabelTemplate",{})
end)
local function mirror(name,create,...)
    local target=rawget(Settings,name)
    if type(target)~="table" or not st.generated["Settings."..name..".GetData"] then return end
    for key,fn in pairs(row) do provide(target,"Settings."..name..".",key,fn) end
    target:AddSearchTags(...)
    if not target.data and not getmetatable(target) then
        setmetatable(target,{__index=function(t,key)
            if key~="data" then return end
            local data=create()
            rawset(t,key,data)
            return data
        end})
    end
end
local function cvar(key,kind,label)
    return Settings.GetSetting(key) or Settings.RegisterCVarSetting(nil,key,kind,label)
end
local function control(obj,options,tooltip)
    return Settings.CreateSettingInitializerData(obj,options,tooltip)
end
mirror("RaidSelfHighlightInitializer",function()
    local function read()
        local value=GetCVarBool("findYourselfModeCircle") and 1 or 0
        if not era and GetCVarBool("findYourselfModeOutline") then value=value+2 end
        if GetCVarBool("findYourselfModeIcon") then value=value+(era and 2 or 4) end
        return value
    end
    local function write(value)
        local icon=era and 2 or 4
        SetCVar("findYourselfAnywhere",value>0 and value<icon*2)
        SetCVar("findYourselfModeIcon",value>=icon)
        if value>=icon then value=value-icon end
        if not era then
            SetCVar("findYourselfModeOutline",value>=2)
            if value>=2 then value=value-2 end
        end
        SetCVar("findYourselfModeCircle",value>=1)
    end
    local function options()
        local list=Settings.CreateControlTextContainer()
        list:Add(1,SELF_HIGHLIGHT_MODE_CIRCLE)
        if not era then list:Add(2,SELF_HIGHLIGHT_MODE_OUTLINE) end
        list:Add(era and 2 or 4,SELF_HIGHLIGHT_MODE_ICON)
        if not era then list:Add(3,SELF_HIGHLIGHT_MODE_CIRCLE_AND_OUTLINE) end
        list:Add(era and 3 or 5,SELF_HIGHLIGHT_MODE_CIRCLE_AND_ICON)
        if not era then
            list:Add(6,SELF_HIGHLIGHT_MODE_OUTLINE_AND_ICON)
            list:Add(7,SELF_HIGHLIGHT_MODE_CIRCLE_OUTLINE_AND_ICON)
        end
        list:Add(0,OFF)
        return list:GetData()
    end
    local key="PROXY_SELF_HIGHLIGHT"
    local obj=Settings.GetSetting(key) or Settings.RegisterProxySetting(nil,key,"number",SELF_HIGHLIGHT_OPTION,0,read,write)
    return control(obj,options,OPTION_TOOLTIP_SELF_HIGHLIGHT)
end,SELF_HIGHLIGHT_OPTION)
if era then return end
local function slider(round)
    local options=Settings.CreateSliderOptions(0,1,.05)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,function(v) return FormatPercentage(v,round) end)
    return options
end
mirror("SpellAlertOpacityInitializer",function()
    local obj=cvar("spellActivationOverlayOpacity","number",SPELL_ALERT_OPACITY)
    obj:SetValueChangedCallback(function(_,value) SetCVar("displaySpellActivationOverlays",value>0) end)
    return control(obj,slider(),OPTION_TOOLTIP_SPELL_ALERT_OPACITY)
end,SPELL_ALERT_OPACITY)
mirror("PingSoundsInitializer",function()
    return {name=ENABLE_PING_SOUNDS,tooltip=OPTION_TOOLTIP_ENABLE_PING_SOUNDS,
        cbSetting=cvar("Sound_EnablePingSounds","boolean",ENABLE_PING_SOUNDS),cbLabel=ENABLE_PING_SOUNDS,
        cbTooltip=OPTION_TOOLTIP_ENABLE_PING_SOUNDS,sliderSetting=cvar("Sound_PingVolume","number",PING_VOLUME),
        sliderLabel=PING_VOLUME,sliderTooltip=OPTION_TOOLTIP_PING_VOLUME,sliderOptions=slider(true)}
end,ENABLE_PING_SOUNDS,PING_VOLUME)
mirror("PressAndHoldCastingInitializer",function()
    return control(cvar("ActionButtonUseKeyHeldSpell","boolean",PRESS_AND_HOLD_CASTING_OPTION),nil,PRESS_AND_HOLD_CASTING_OPTION_TOOLTIP)
end,PRESS_AND_HOLD_CASTING_OPTION)
mirror("OccludedSilhouettePlayerInitializer",function()
    return control(cvar("occludedSilhouettePlayer","boolean",SHOW_SILHOUETTE_OPTION),nil,OPTION_TOOLTIP_SHOW_SILHOUETTE)
end,SHOW_SILHOUETTE_OPTION)
mirror("EmpoweredTapControlsInitializer",function()
    local function options()
        local list=Settings.CreateControlTextContainer()
        list:Add(0,SETTING_EMPOWERED_SPELL_INPUT_HOLD_OPTION,SETTING_EMPOWERED_SPELL_INPUT_HOLD_OPTION_TOOLTIP)
        list:Add(1,SETTING_EMPOWERED_SPELL_INPUT_TAP_OPTION,SETTING_EMPOWERED_SPELL_INPUT_TAP_OPTION_TOOLTIP)
        return list:GetData()
    end
    return control(cvar("empowerTapControls","number",SETTING_EMPOWERED_SPELL_INPUT),options,SETTING_EMPOWERED_SPELL_INPUT_TOOLTIP)
end,SETTING_EMPOWERED_SPELL_INPUT)
mirror("ClickCastInitializer",function()
    return {name="",buttonText=CLICK_BIND_MODE,kioskProtected=true,buttonClick=function()
        SettingsPanel:Close(true)
        ToggleClickBindingFrame()
    end}
end,CLICK_BIND_MODE)
mirror("QuickKeybindInitializer",function()
    return {name="",buttonText=SETTINGS_QUICK_KEYBIND_BUTTON,buttonClick=function()
        SettingsPanel:Close(true)
        QuickKeybindFrame:Show()
    end}
end,SETTINGS_QUICK_KEYBIND_BUTTON)
