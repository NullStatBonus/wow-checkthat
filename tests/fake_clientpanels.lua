-- Shared UIParent and the Forever load-on-demand bootstrap files.
local st,installed,era=...
local function bind(name,methods,live)
    local owner=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and owner[key]==st.generated[path] or live and st.installedFrom[path]=="blizzard-ui" then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_clientpanels.lua"
            installed[#installed+1]=path
        end
    end
end
local function loader(addon)
    return function()
        if era then UIParentLoadAddOn(addon)
        else return LoadAddOnWithErrorHandling(addon) end
    end
end
bind(nil,{
    APIDocumentation_LoadUI=loader("Blizzard_APIDocumentationGenerated"),
    DeathRecap_LoadUI=loader("Blizzard_DeathRecap"),
},true)
st.clientHooks=st.clientHooks or {}
if era then
    bind(nil,{OpenDeathRecapUI=function() end})
    st.clientHooks.OpenDeathRecapUI=true
end

-- Blizzard_ScriptErrors and Blizzard_ScriptErrorsFrame. Observers never
-- replace the runner's error handler. Each installed client owns its queue.
local handlers,hide={},nil
local function deliver(message,stack,locals)
    for i=1,#handlers do pcall(handlers[i],message,stack,locals) end
end
local function listen(fn)
    handlers[#handlers+1]=fn
    st.notifyLuaError=deliver
end
local queue={}
function queue:Init()
    self.unhandledErrors={}
    self.isErrorHandlingDeferred=false
end
function queue:AddUnhandledError(message,stack,locals)
    table.insert(self.unhandledErrors,{errorMessage=message,stack=stack,locals=locals})
    if self.isErrorHandlingDeferred then return end
    self.isErrorHandlingDeferred=true
    local function flush()
        if #handlers==0 then RunNextFrame(flush) return end
        local pending=self.unhandledErrors
        self:Init()
        for i=1,#handlers do
            for _,e in ipairs(pending) do pcall(handlers[i],e.errorMessage,e.stack,e.locals) end
        end
    end
    RunNextFrame(flush)
end
bind("ScriptErrorsMixin",queue)
bind("ScriptErrors",queue)
if rawget(_G,"ScriptErrors") and ScriptErrors.Init==queue.Init then ScriptErrors:Init() end
bind(nil,{
    AddLuaErrorHandler=function(fn) assert(issecure()) listen(fn) end,
    SetHideErrorFramePredicate=function(fn) assert(issecure()) assert(type(fn)=="function") hide=fn end,
    OnExcessiveErrors=function() StaticPopup_Show("TOO_MANY_LUA_ERRORS") end,
    PrintToDebugWindow=function(message)
        if C_Debug and C_Debug.PrintToDebugWindow then C_Debug.PrintToDebugWindow(message) end
    end,
    ViewInDebugWindow=function(...)
        if C_Debug and C_Debug.ViewInDebugWindow then C_Debug.ViewInDebugWindow(...) end
    end,
})
local panel={}
function panel:OnLoad()
    self:RegisterForDrag("LeftButton")
    self.index,self.errorData,self.seen=0,{},{}
    self.messageCounter,self.messageLimit=CreateCounter(),1000
    listen(function(message,stack,locals) self:DisplayMessageInternal(message,0,stack,locals) end)
    self:SetScript("OnEvent",function(f,event,text)
        if event=="LUA_WARNING" then f:Warn(text) end
    end)
    local edit=self:GetEditBox()
    edit:SetScript("OnUpdate",function(box,elapsed) ScrollingEdit_OnUpdate(box,elapsed,box.ScrollFrame) end)
    edit:SetScript("OnEditFocusGained",function(box) box:HighlightText(0) end)
    self.PreviousError:SetScript("OnClick",function() self:ShowPrevious() end)
    self.NextError:SetScript("OnClick",function() self:ShowNext() end)
    self:RegisterEvent("LUA_WARNING")
    if not era then self:RegisterForInterfaceTransitions() end
end
function panel:OnShow()
    self:Update()
    if not era and InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:FrameShown(self) end
end
function panel:Warn(text) self:DisplayMessageInternal(text,1) end
function panel:DisplayMessageInternal(message,kind,stack,locals)
    self.Title:SetText(kind==1 and LUA_WARNING or LUA_ERROR)
    stack,locals=stack or "",locals or "<none>"
    local key=string.format("%s\n%s",message,stack)
    local match=not issecretvalue(key)
    local index=match and self.seen[key]
    if index then
        local row=self:GetErrorData(index)
        row.count=row.count+1
    else
        index=self:AddErrorData(kind,message,stack,locals)
        if match then self.seen[key]=index end
        PrintToDebugWindow(message)
    end
    if not self:IsShown() and not (hide and hide()) and GetCVarBool("scriptErrors") then
        self:SetDisplayedIndex(index)
        self:Show()
    else self:Update() end
    if self.messageCounter()>=1000 then OnExcessiveErrors() end
end
function panel:AddErrorData(kind,message,stack,locals)
    local escape=C_StringUtil.EscapeDecimalNonPrintables
    local rows=self.errorData
    rows[#rows+1]={messageType=kind,message=escape(message),time=date(),stack=escape(stack),locals=escape(locals),count=1}
    return #rows
end
function panel:GetCount() return #self.errorData end
function panel:GetErrorData(index) return self.errorData[index] end
function panel:GetEditBox() return self.ScrollFrame.Text end
function panel:GetDisplayedIndex() return self.index end
function panel:SetDisplayedIndex(index)
    if self.index==index then return end
    self.index=index
    if self:IsShown() then self:Update() end
end
function panel:ChangeDisplayedIndex(delta) self:SetDisplayedIndex(Wrap(self:GetDisplayedIndex()+delta,self:GetCount())) end
function panel:ShowPrevious() self:ChangeDisplayedIndex(-1) end
function panel:ShowNext() self:ChangeDisplayedIndex(1) end
function panel:UpdateButtons()
    local count=self:GetCount()
    self.PreviousError:SetEnabled(count>1)
    self.NextError:SetEnabled(count>1)
    self.IndexLabel:SetText(("%d / %d"):format(self:GetDisplayedIndex(),count))
    if not era and InputUtil.IsGamepadUIEnabled() and self.inputLegend then self.inputLegend:Refresh() end
end
local function field(name,value,sep)
    return "|cffffd200"..name..":|r"..(sep or "").."|cffffffff"..(sep and "" or " ")..value.."|r"
end
function panel:Update()
    local index=self:GetDisplayedIndex()
    local row=self:GetErrorData(index)
    if not row then self:SetDisplayedIndex(self:GetCount()) return end
    local edit=self:GetEditBox()
    local lines={field("Message",row.message),field("Time",row.time),field("Count",row.count)}
    if row.messageType==0 then
        lines[4]=field("Stack",row.stack,"\n")
        lines[5]=field("Locals",row.locals,"\n")
    end
    local text=table.concat(lines,"\n")
    local parent=edit:GetParent()
    if edit.text~=text then
        edit:SetText(text)
        edit:HighlightText(0)
        edit:SetCursorPosition(0)
    else ScrollingEdit_OnTextChanged(edit,parent) end
    parent:SetVerticalScroll(0)
    self:UpdateButtons()
end
function panel:RegisterForInterfaceTransitions()
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterGamepadSetup(self,GenerateClosure(self.SetupGamepad,self))
end
function panel:SetupGamepad()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_GamepadSharedUtility",function()
        local utility=GamepadSharedUtility
        local reload=utility.CreatePromptedBinding(GAMEPAD_FACE_TOP,ReloadUI,FRAME_ACTION_RELOAD_UI)
        local cycle=utility.CreateDoublePromptedBinding(GAMEPAD_DPAD_LEFT,GAMEPAD_DPAD_RIGHT,
            GenerateClosure(self.ShowPrevious,self),GenerateClosure(self.ShowNext,self),ACTION_LABEL_CYCLE_ERRORS)
        cycle:SetVisibilityType(PromptedBindingMixin.VISIBILITY_TYPE.ONLY_IF_USABLE)
        cycle:SetCustomDisplayKey(GAMEPAD_DPAD_HORIZONTAL)
        cycle:AddCondition(function() return self:GetCount()>1 end)
        local legend=utility.CreatePromptedBindingFooter(self,"ScriptErrorsFrame")
        self.inputLegend=legend
        legend:AddPromptedBinding(reload)
        legend:AddPromptedBinding(cycle)
        legend:AddStandardBackPrompt(FRAME_ACTION_CLOSE)
        legend:Finalize()
        self.OnSmartNavFocus=function() legend:ShowAndActivateBindings() end
        self.UnfocusGamepad=function() legend:HideAndDeactivateBindings() end
        SmartNavigation_MarkFrameIgnored(self)
    end)
end
bind("ScriptErrorsFrameMixin",panel)
function st.setupScriptErrorsFrame(f)
    Mixin(f,ScriptErrorsFrameMixin)
    f:Hide()
    f:SetScript("OnShow",f.OnShow)
    f:OnLoad()
end

-- Blizzard_CatalogShop_Inbound. Only the panel and its attribute requests
-- are simulated. Store services are supplied by the caller's fixtures.
local shop={}
local function action(f,key,value)
    if key=="action" then
        if value=="Show" then f:Show()
        elseif value=="Hide" then f:Hide()
        elseif value=="EscapePressed" then
            local handled=f:IsShown()
            if handled and not f.CatalogShopErrorFrame:IsShown() and not (StoreConfirmationFrame and StoreConfirmationFrame:IsShown()) then
                f:Hide()
            end
            f:SetAttribute("escaperesult",handled)
        end
    elseif key=="selectspecificproduct" then f.linkProductID=value
    else
        local links=CatalogShopConstants.CategoryLinks
        local link
        if key=="selectsubscription" or key=="setgamescategory" or key=="opengamescategory" then link=links.GameUpgrades
        elseif key=="selectgametime" then link=links.GameTime
        elseif key=="settokencategory" or key=="setservicescategory" or key=="selectboost" then link=links.Services end
        if key=="opengamescategory" then f:Show() end
        if link then
            local nav=f:IsShown() and f.HeaderFrame.CatalogShopNavBar
            if nav and type(nav.SelectCategoryByLinkTag)=="function" then
                nav:SelectCategoryByLinkTag(link)
                f.linkTag=nil
            else f.linkTag=link end
        end
    end
end
local function catalog()
    local f=CatalogShopFrame
    if type(f.GetScript)=="function" and not f:GetScript("OnAttributeChanged") then
        f:Hide()
        f.CatalogShopErrorFrame:Hide()
        f:SetAttribute("isshown",false)
        f:HookScript("OnShow",function(frame) frame:SetAttribute("isshown",true) end)
        f:HookScript("OnHide",function(frame) frame:SetAttribute("isshown",false) end)
        f:SetScript("OnAttributeChanged",action)
    end
    return f
end
function shop.IsShown() return catalog():GetAttribute("isshown") end
function shop.SetShown(shown,context)
    local was=CatalogShopInboundInterface.IsShown()
    local key=context and tostring(context) or nil
    if shown then CatalogShopFrame:SetAttribute("contextkey",key) end
    if was~=shown then C_StorePublic.EventStoreUISetShown(shown,key) end
    CatalogShopFrame:SetAttribute("action",shown and "Show" or "Hide")
end
function shop.EscapePressed()
    local f=catalog()
    f:SetAttribute("action","EscapePressed")
    return f:GetAttribute("escaperesult")
end
function shop.SelectBoost(kind,reason,guid)
    catalog():SetAttribute("selectboost",{boostType=kind,reason=reason,guid=guid})
end
function shop.SelectSubscriptionProduct() catalog():SetAttribute("selectsubscription",true) end
function shop.SelectGameTimeProduct() catalog():SetAttribute("selectgametime",true) end
function shop.SelectSpecificProduct(id) catalog():SetAttribute("selectspecificproduct",id) end
function shop.CheckForFree(event) catalog():SetAttribute("checkforfree",event) end
for _,key in ipairs({"SetTokenCategory","OpenGamesCategory","SetGamesCategory","SetServicesCategory"}) do
    shop[key]=function() catalog():SetAttribute(key:lower()) end
end
bind("CatalogShopInboundInterface",shop)

-- Use the existing dump formatter and message subscribers. Never compile a
-- command as Lua. Only plain identifiers, numeric values and data paths.
local function readPath(msg)
    if msg=="" or msg:match("^%.") or msg:match("%.$") or msg:find("..",1,true) then return end
    local value=_G
    for key in msg:gmatch("[^.]+") do
        if not key:match("^[a-zA-Z_][a-zA-Z0-9_]*$") or type(value)~="table" or not canaccesstable(value) then return end
        value=rawget(value,key)
    end
    return value,true
end
-- The stock inspector requests a chunk for "return <path>". Give it an
-- inert path token instead of compiling text or retaining the target table.
st.inspectorDependencies={
    loadstring=function(source)
        local path=source:match("^return (.+)$")
        if not path then return end
        local value=readPath(path)
        if type(value)=="table" and canaccesstable(value) then return function() return {path=path} end end
    end,
    FrameStackTooltip={SetFrameStack=function() return nil end},
    DisplayTableInspectorWindow=function(token)
        if token==UIParent then
            if st.onEmpty then st.onEmpty("SlashCmdList.TABLEINSPECT") end
        else
            st.character.state().tableInspectRequest=token.path
        end
    end,
}
local function dump(msg)
    local ctx=DevTools_CreateDumpContext()
    if msg:match("^[a-zA-Z_][a-zA-Z0-9_]*$") then
        ctx:Write("Dump: "..msg)
        local value=_G[msg]
        if value==nil then ctx:Write("|cff88ccff"..msg.."|r=nil,") end
        DevTools_Dump({[msg]=value})
        return
    end
    ctx:Write("Dump: value="..msg)
    local n=tonumber(msg)
    if n then DevTools_Dump({n},"value") return end
    local value,valid=readPath(msg)
    if valid then DevTools_Dump({value},"value") return end
    if st.onDefault then st.onDefault("DevTools_DumpCommand",msg) end
    ctx:Write("Dump: ERROR: unsupported offline expression")
end
bind(nil,{DevTools_DumpCommand=dump},true)

-- SettingsDefinitions_Frame/Classic, Mainline and Camelot InterfaceOverrides.
local overrides={}
local function noop() end
local function flag(value) return function() return value end end
local function options(rows)
    return function()
        local list=Settings.CreateControlTextContainer()
        for _,row in ipairs(rows) do list:Add(row[1],row[2],row[3]) end
        return list:GetData()
    end
end
function overrides.AdjustDisplaySettings(category)
    local function check(key,title,help)
        Settings.SetupCVarCheckbox(category,key,_G[title],_G["OPTION_TOOLTIP_"..help])
    end
    if not era then
        check("showLoadingScreenTips","SHOW_TIPOFTHEDAY_TEXT","SHOW_TIPOFTHEDAY")
        check("instantQuestText","SHOW_QUEST_FADING_TEXT","SHOW_QUEST_FADING")
        check("displayFreeBagSlots","DISPLAY_FREE_BAG_SLOTS","DISPLAY_FREE_BAG_SLOTS")
        return
    end
    for _,part in ipairs({"Helm","Cloak"}) do
        local key="SHOW_"..part:upper()
        local setting=Settings.RegisterProxySetting(category,"PROXY_"..key,Settings.VarType.Boolean,_G[key],true,
            function() return _G["Showing"..part]() end,function(on) _G["Show"..part](on) end)
        Settings.CreateCheckbox(category,setting,_G["OPTION_TOOLTIP_"..key])
    end
    if C_GameRules.IsHardcoreActive() then
        local guild,all=HARDCORE_ANNOUNCE_DEATH_GUILD,HARDCORE_ANNOUNCE_DEATH_ALL
        Settings.SetupCVarDropdown(category,"hardcoreDeathChatType",Settings.VarType.Number,options({
            {0,guild,OPTION_TOOLTIP_HARDCORE_ANNOUNCE_DEATH_DISPLAY1},{1,all,OPTION_TOOLTIP_HARDCORE_ANNOUNCE_DEATH_DISPLAY2}
        }),HARDCORE_ANNOUNCE_DEATH,nil)
        Settings.SetupCVarDropdown(category,"hardcoreDeathAlertType",Settings.VarType.Number,options({
            {0,NEVER,OPTION_TOOLTIP_HARDCORE_ANNOUNCE_DEATH_ALERT_DISPLAY1},
            {1,guild,OPTION_TOOLTIP_HARDCORE_ANNOUNCE_DEATH_ALERT_DISPLAY2},{2,all,OPTION_TOOLTIP_HARDCORE_ANNOUNCE_DEATH_ALERT_DISPLAY3}
        }),HARDCORE_ANNOUNCE_DEATH_ALERT,nil)
        Settings.SetupCVarCheckbox(category,"showMaxLevelAnnouncements",SHOW_MAX_LEVEL_ANNOUNCEMENT,SHOW_MAX_LEVEL_ANNOUNCEMENT_TOOLTIP)
    end
    check("instantQuestText","SHOW_QUEST_FADING_TEXT","SHOW_QUEST_FADING")
    check("autoQuestWatch","AUTO_QUEST_WATCH_TEXT","AUTO_QUEST_PROGRESS")
    check("displayFreeBagSlots","DISPLAY_FREE_BAG_SLOTS","DISPLAY_FREE_BAG_SLOTS")
    CVarCallbackRegistry:RegisterCallback("displayFreeBagSlots",function()
        MainMenuBarBackpackButtonCount:SetShown(C_CVar.GetCVarBool("displayFreeBagSlots"))
        MainMenuBarBackpackButton_UpdateFreeSlots()
    end,nil)
    check("consolidateBuffs","CONSOLIDATE_BUFFS_TEXT","CONSOLIDATE_BUFFS")
    check("showMinimapClock","SHOW_MINIMAP_CLOCK","SHOW_MINIMAP_CLOCK")
    CVarCallbackRegistry:RegisterCallback("showMinimapClock",function()
        if C_AddOns.IsAddOnLoaded("Blizzard_TimeManager") then TimeManagerClockButton_UpdateShowClockSetting() end
    end,nil)
    check("showNewbieTips","SHOW_NEWBIE_TIPS_TEXT","SHOW_NEWBIE_TIPS")
    check("showLoadingScreenTips","SHOW_TIPOFTHEDAY_TEXT","SHOW_TIPOFTHEDAY")
    local wrath=LE_EXPANSION_WRATH_OF_THE_LICH_KING
    if ClassicExpansionAtLeast(wrath) then
        Settings.SetupCVarDropdown(category,"threatWarning",Settings.VarType.Number,options({
            {0,NEVER,OPTION_TOOLTIP_AGGRO_WARNING_DISPLAY1},{1,AGGRO_WARNING_IN_INSTANCE,OPTION_TOOLTIP_AGGRO_WARNING_DISPLAY2},
            {2,AGGRO_WARNING_IN_PARTY,OPTION_TOOLTIP_AGGRO_WARNING_DISPLAY3},{3,ALWAYS,OPTION_TOOLTIP_AGGRO_WARNING_DISPLAY4}
        }),AGGRO_WARNING_DISPLAY,nil)
        check("threatShowNumeric","SHOW_AGGRO_PERCENTAGES","SHOW_NUMERIC_THREAT")
    end
    check("showTargetCastbar","SHOW_ENEMY_CASTBARS","SHOW_ENEMY_CASTBARS")
    check("showDynamicBuffSize","SHOW_DYNAMIC_BUFF_SIZE","SHOW_DYNAMIC_BUFF_SIZE")
    check("unitFramesDisplayIncomingHeals","UNIT_FRAMES_DISPLAY_INCOMING_HEALS","UNIT_FRAMES_DISPLAY_INCOMING_HEALS")
    if C_Engraving.IsEngravingEnabled() then check("alwaysShowRuneIcons","ALWAYS_SHOW_RUNE_ICONS","ALWAYS_SHOW_RUNE_ICONS") end
    if GetClassicExpansionLevel()<=wrath then check("useClassicGuildUI","CLASSIC_GUILD_UI_TEXT","CLASSIC_GUILD_UI") end
    if ClassicExpansionAtLeast(wrath) then
        CVarCallbackRegistry:RegisterCallback("equipmentManager",function()
            local button=GetClassicExpansionLevel()==wrath and GearManagerToggleButton or PaperDollSidebarTab3
            button:SetShown(C_CVar.GetCVarBool("equipmentManager"))
        end,nil)
        Settings.SetupCVarCheckbox(category,"previewTalentsOption",PREVIEW_TALENT_CHANGES,OPTION_PREVIEW_TALENT_CHANGES_DESCRIPTION)
    end
end
function overrides.RunSettingsCallback(fn)
    if era or not C_GameRules.IsPlunderstorm() then fn() end
end
function overrides.ShowTutorialsOnButtonClick()
    if era then
        SetCVar("closedInfoFrames","")
        SetCVar("showTutorials","1")
        ResetTutorials()
        TutorialFrame_HideAllAlerts()
        return
    end
    SetCVar("skipTutorialAchievement","1")
    SetCVar("performedVendorTutorial","0")
    SetCVar("performedDeathTutorial","0")
    SetCVar("closedInfoFrames","")
    SetCVar("closedInfoFramesAccountWide","")
    SetCVar("showNPETutorials","1")
    ResetTutorials()
    TutorialFrame_ClearQueue()
    local reset=InterfaceOverrides.CanResetTutorials()
    if reset and UnitLevel("player")==1 then SetCVar("showTutorials",1) end
    if GetTutorialsEnabled() and reset then NPE_LoadUI() end
    TriggerTutorial(1)
    SetCVar("bankConfirmTabCleanUp",true)
    TutorialManager:ResetTutorials()
end
if not era then
    overrides.CanResetTutorials=flag(true)
    overrides.HasAssistedCombat=flag(false)
    overrides.HasBossWarnings=flag(false)
    overrides.HasExternalDefensives=flag(false)
    overrides.HasCooldownViewer=flag(true)
    overrides.HasSwingTimer=flag(true)
    function overrides.CreateQuestSettings(category,layout)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(QUEST_SETTINGS_LABEL))
        local id=Enum.MinimapTrackingFilter.TrivialQuests
        local setting=Settings.RegisterProxySetting(category,"PROXY_TRIVIAL_QUEST_FILTERING",Settings.VarType.Boolean,
            SETTINGS_TRIVIAL_QUEST_FILTER,Settings.Default.False,function() return not C_Minimap.IsFilteredOut(id) end,
            function(value)
                local i=MinimapUtil.GetFilterIndexForFilterID(id)
                if i then C_Minimap.SetTracking(i,value) end
            end)
        Settings.CreateCheckbox(category,setting)
    end
    function overrides.CreateCoordinatesSettings(category,layout)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(SETTINGS_MAP_COORDS_SECTION,nil,"SETTINGS_MAP_COORDS_SECTION"))
        Settings.SetupCVarCheckbox(category,"worldMapShowPlayerCoords",SETTINGS_PLAYER_MAP_COORDS,SETTINGS_PLAYER_MAP_COORDS_TOOLTIP)
        Settings.SetupCVarCheckbox(category,"worldMapShowCursorCoords",SETTINGS_CURSOR_MAP_COORDS,SETTINGS_CURSOR_MAP_COORDS_TOOLTIP)
        Settings.SetupCVarCheckbox(category,"minimapShowPlayerCoords",SETTINGS_MINIMAP_PLAYER_COORDS,SETTINGS_MINIMAP_PLAYER_COORDS_TOOLTIP)
        Settings.SetupCVarCheckbox(category,"coordsByTenths",SETTINGS_COORDS_BY_TENTHS,SETTINGS_COORDS_BY_TENTHS_TOOLTIP)
    end
end
for _,name in ipairs(era and {"CreateHousingSettings","CreatePvpFrameSettings","CreateQuestSettings"} or
    {"CreateHousingSettings","CreatePvpFrameSettings","AdjustInGameNavigationSettings","RegisterOutlineSettings","SetupToastSettings"}) do
    st.clientHooks["InterfaceOverrides."..name]=true
    overrides[name]=noop
end
bind(nil,{CreateSettingsCheckboxWithColorSwatchInitializer=function(setting,tip,click,requires,invert,initial,title,help)
    local data=Settings.CreateSettingInitializerData(setting,nil,tip)
    data.OnSwatchClick,data.initialSwatchColorFn=click,initial
    data.clickRequiresSet,data.invertClickRequiresSet=requires,not not invert
    data.swatchTooltipTitle,data.swatchTooltipText=title,help
    return Settings.CreateSettingInitializer("SettingsCheckboxWithColorSwatchControlTemplate",data)
end})
local function healthColor()
    return CreateColorFromHexString(CVarCallbackRegistry:GetCVarValue("raidFramesHealthBarColor")) or COMPACT_UNIT_FRAME_FRIENDLY_HEALTH_COLOR
end
local function chooseHealthColor()
    local r,g,b=healthColor():GetRGB()
    local function update(red,green,blue)
        SetCVar("raidFramesHealthBarColor",CreateColor(red,green,blue,0):GenerateHexColor())
    end
    ColorPickerFrame:SetupColorPickerAndShow({r=r,g=g,b=b,
        swatchFunc=function() update(ColorPickerFrame:GetColorRGB()) end,
        cancelFunc=function() update(ColorPickerFrame:GetPreviousValues()) end})
end
function overrides.CreateRaidFrameSettings(category,layout)
    local prefix="COMPACT_UNIT_FRAME_PROFILE_"
    local function label(name) return _G[prefix..name] end
    local function tooltip(name) return _G["OPTION_TOOLTIP_"..prefix..name] end
    local function check(key,name) return Settings.SetupCVarCheckbox(category,key,label(name),tooltip(name)) end
    local function option(value,name) return {value,label(name),tooltip(name)} end
    local function child(key,name,parent,enabled)
        local _,item=check(key,name)
        item:SetParentInitializer(parent,enabled)
    end
    layout:AddInitializer(Settings.CreatePanelInitializer("RaidFramePreviewTemplate",{}))
    if C_CVar.GetCVar("raidFramesDisplayIncomingHeals") then check("raidFramesDisplayIncomingHeals","DISPLAYHEALPREDICTION") end
    local bars,barInit=check("raidFramesDisplayPowerBars","DISPLAYPOWERBAR")
    child("raidFramesDisplayOnlyHealerPowerBars","DISPLAYONLYHEALERPOWERBARS",barInit,function() return bars:GetValue() end)
    if C_CVar.GetCVar("raidFramesDisplayAggroHighlight") then
        local _,aggro=check("raidFramesDisplayAggroHighlight","DISPLAYAGGROHIGHLIGHT")
        if not era and aggro then aggro:AddSearchTags(THREAT_TAG) end
    end
    local class=Settings.RegisterCVarSetting(category,"raidFramesDisplayClassColor",Settings.VarType.Boolean,label("USECLASSCOLORS"))
    layout:AddInitializer(CreateSettingsCheckboxWithColorSwatchInitializer(class,tooltip("USECLASSCOLORS"),
        chooseHealthColor,true,true,healthColor,label("HEALTH_BAR_COLOR"),tooltip("HEALTH_BAR_COLOR")))
    Settings.SetupCVarColorSwatch(category,"raidFramesHealthBarColorBG",label("HEALTH_BAR_COLOR_BG"),tooltip("HEALTH_BAR_BG_COLOR"))
    check("raidOptionDisplayPets","DISPLAYPETS")
    check("raidOptionDisplayMainTankAndAssist","DISPLAYMAINTANKANDASSIST")
    local debuffs,debuffInit=check("raidFramesDisplayDebuffs","DISPLAYNONBOSSDEBUFFS")
    local function visible() return debuffs:GetValue() end
    if not era then child("raidFramesDisplayLargerRoleSpecificDebuffs","DISPLAY_ROLE_DEBUFFS_LARGER",debuffInit,visible) end
    child("raidFramesDisplayOnlyDispellableDebuffs","DISPLAYONLYDISPELLABLEDEBUFFS",debuffInit,visible)
    if not era then check("raidFramesCenterBigDefensive","SHOW_BIG_DEFENSIVES") end
    local modes=Enum.RaidDispelDisplayType
    local dispel,dispelInit=Settings.SetupCVarDropdown(category,"raidFramesDispelIndicatorType",Settings.VarType.Number,
        options({option(modes.Disabled,"DISPELLABLE_INDICATOR_TYPE_DISABLED"),option(modes.DispellableByMe,"DISPELLABLE_INDICATOR_TYPE_ME"),
            option(modes.DisplayAll,"DISPELLABLE_INDICATOR_TYPE_ALL")}),label("DISPELLABLE_INDICATOR_TYPE"),tooltip("DISPELLABLE_INDICATOR_TYPE"))
    local function enabled() return tonumber(dispel:GetValue())~=modes.Disabled end
    if era then child("raidFramesDispelIndicatorOverlay","DISPLAY_DISPEL_OVERLAY",dispelInit,enabled)
    else
        local overlay=Enum.RaidDispelOverlayType
        local _,init=Settings.SetupCVarDropdown(category,"raidFramesDispelIndicatorOverlay",Settings.VarType.Number,
            options({option(overlay.Disabled,"DISPELLABLE_OVERLAY_TYPE_DISABLED"),option(overlay.UseDebuffColor,"DISPELLABLE_OVERLAY_TYPE_DEBUFF_COLOR"),
                option(overlay.UseBlack,"DISPELLABLE_OVERLAY_TYPE_BLACK")}),label("DISPLAY_DISPEL_OVERLAY"),tooltip("DISPLAY_DISPEL_OVERLAY"))
        init:SetParentInitializer(dispelInit,enabled)
        child("raidFramesDispelIndicatorOverlayAnimation","DISPLAY_DISPEL_OVERLAY_FLASHING_ANIMATION",dispelInit,enabled)
        child("raidFramesDispelIndicatorAnimatedBorder","DISPLAY_DISPEL_OVERLAY_ANIMATED_BORDER",dispelInit,enabled)
    end
    Settings.SetupCVarDropdown(category,"raidFramesHealthText",Settings.VarType.String,
        options({option("none","HEALTHTEXT_NONE"),option("health","HEALTHTEXT_HEALTH"),option("losthealth","HEALTHTEXT_LOSTHEALTH"),
            option("perc","HEALTHTEXT_PERC")}),label("HEALTHTEXT"),tooltip("HEALTHTEXT"))
end
bind("InterfaceOverrides",overrides)
