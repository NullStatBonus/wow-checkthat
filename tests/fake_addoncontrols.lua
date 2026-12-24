-- SharedXMLBase/AddOnUtil and Blizzard_AddOnList, both client builds.
local st,installed,era=...
-- AddonList.xml creates this panel hidden on both clients.
if AddonList then AddonList:Hide() end
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_addoncontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local function dependencies(root)
    local seen,order={},{}
    local function visit(name)
        for _,dep in ipairs({C_AddOns.GetAddOnDependencies(name)}) do
            if not seen[dep] then
                seen[dep]=true
                visit(dep)
                order[#order+1]=dep
            end
        end
    end
    visit(root)
    return order
end
local function load(name,restore)
    local enabled=C_AddOns.GetAddOnEnableState(name)>0
    C_AddOns.EnableAddOn(name)
    local loaded,reason=C_AddOns.LoadAddOn(name)
    if restore then
        if enabled then C_AddOns.EnableAddOn(name) else C_AddOns.DisableAddOn(name) end
    end
    return loaded,reason
end
local util={}
function util.LoadAddOn(name,restore)
    if C_AddOns.IsAddOnLoaded(name) then return true end
    for _,dep in ipairs(dependencies(name)) do
        if not C_AddOns.IsAddOnLoaded(dep) then load(dep,restore) end
    end
    return load(name,restore)
end
function util.SetEnableStateForAddOnAndDependencies(name,character,enabled)
    local set=enabled and C_AddOns.EnableAddOn or C_AddOns.DisableAddOn
    for _,dep in ipairs(dependencies(name)) do set(dep,character) end
    set(name,character)
end
function util.IsAddOnEnabledForCurrentCharacter(name)
    return C_AddOns.GetAddOnEnableState(name,UnitGUID("player"))==Enum.AddOnEnableState.All
end
bind("AddOnUtil",util)

local api,panel,blocked={},{},{}
local character
local function enabled(i)
    return C_AddOns.GetAddOnEnableState(i,character)>Enum.AddOnEnableState.None
end
local function old(i)
    local _,_,_,loadable,reason=C_AddOns.GetAddOnInfo(i)
    return not loadable and reason=="INTERFACE_VERSION" and enabled(i)
end
function api.AddonList_ClearCharacterDropdown() character=nil end
function api.AddonList_HasOutOfDate()
    for i=1,C_AddOns.GetNumAddOns() do if old(i) then return true end end
    return false
end
function api.AddonList_DisableOutOfDate()
    for i=1,C_AddOns.GetNumAddOns() do if old(i) then C_AddOns.DisableAddOn(i) end end
    C_AddOns.SaveAddOns()
end
function api.AddonList_HasAnyChanged()
    local check=C_AddOns.IsAddonVersionCheckEnabled()
    if AddonList.outOfDate and not check or not AddonList.outOfDate and check and AddonList_HasOutOfDate() then return true end
    for i=1,C_AddOns.GetNumAddOns() do
        if enabled(i)~=AddonList.startStatus[i] and select(5,C_AddOns.GetAddOnInfo(i))~="DEP_DISABLED" then return true end
    end
    return false
end
function api.AddonList_IsAddOnLoadOnDemand(i)
    if not C_AddOns.IsAddOnLoadOnDemand(i) then return false end
    -- The list captures only the first return. AddOnUtil walks the whole graph.
    local first=C_AddOns.GetAddOnDependencies(i)
    return not first or not not C_AddOns.IsAddOnLoaded(first)
end
function api.AddonList_LoadAddOn(i)
    if not AddonList_IsAddOnLoadOnDemand(i) then return end
    C_AddOns.LoadAddOn(i)
    if C_AddOns.IsAddOnLoaded(i) then AddonList.startStatus[i]=true end
    AddonList_Update()
end
local function sound(on)
    PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
end
local function set(i,on)
    if on==nil then on=C_AddOns.IsAddOnDefaultEnabled(i) end
    if on then C_AddOns.EnableAddOn(i,character) else C_AddOns.DisableAddOn(i,character) end
end
function api.AddonList_Enable(i,on)
    sound(on)
    if on then C_AddOns.EnableAddOn(i,character) else C_AddOns.DisableAddOn(i,character) end
    AddonList_Update()
end
function api.AddonList_EnableAll() C_AddOns.EnableAllAddOns(character) AddonList_Update() end
function api.AddonList_DisableAll() C_AddOns.DisableAllAddOns(character) AddonList_Update() end
local function close(save)
    PlaySound(save and SOUNDKIT.GS_LOGIN_CHANGE_REALM_OK or SOUNDKIT.GS_LOGIN_CHANGE_REALM_CANCEL)
    AddonList.save=save
    if InGlue() then AddonList:Hide() else HideUIPanel(AddonList) end
end
function api.AddonList_OnOkay()
    close(true)
    if not InGlue() and AddonList.shouldReload then ReloadUI() end
end
function api.AddonList_OnCancel() close(false) end
function api.AddonList_OnKeyDown(_,key)
    if key=="ESCAPE" then AddonList_OnCancel()
    elseif key=="ENTER" then AddonList_OnOkay()
    elseif key=="PRINTSCREEN" then Screenshot() end
end
function api.AddonList_SetSecurityIcon(texture,i) texture:SetTexCoord((i-1)/4,i/4,0,1) end
function api.AddonList_SetStatus(row,lod,status,reload)
    row.LoadAddonButton:SetShown(lod)
    row.Status:SetShown(status)
    row.Reload:SetShown(reload)
end
function panel:OnHide()
    if InGlue() then GlueParent_RemoveModalFrame(self) end
    if self.save then C_AddOns.SaveAddOns() else C_AddOns.ResetAddOns() end
    self.save=false
    EventRegistry:TriggerEvent("AddonList.FrameHidden")
end
function panel:OnUpdate() self:UpdatePerformance() end
function panel:UpdateAddOnMemoryUsage()
    if InGlue() then return end
    local now=GetTime()
    if not self.lastMemoryUpdate or now>self.lastMemoryUpdate+15 then
        self.lastMemoryUpdate=now
        UpdateAddOnMemoryUsage()
    end
end
local function warningIcon()
    return CreateSimpleTextureMarkup([[Interface\DialogFrame\DialogIcon-AlertNew-16]],16,16)
end
local function warningText(text) return RED_FONT_COLOR:WrapTextInColorCode(text)..warningIcon() end
local function ratio(value,total,format,name)
    if total<=0 then return "" end
    local pct=value/total*100
    local limit=GetCVarNumberOrDefault("addonPerformanceMsgWarning")
    local warn=limit>0 and limit<1 and value/total>limit
    local percent=pct>=1 and "%.0f%%" or pct>=.1 and "%.1f%%" or pct>=.01 and "%.2f%%"
    local text=format:format(percent and percent:format(pct) or "0%",name)
    if name and warn then text=warningText(text) end
    return text,warn
end
function panel:GetOverallMetric(format,metric)
    local app=C_AddOnProfiler.GetApplicationMetric(metric)
    if app<=0 then return "" end
    return ratio(C_AddOnProfiler.GetOverallMetric(metric),app,format)
end
function panel:GetAddonMetricPercent(name,format,metric)
    local app=C_AddOnProfiler.GetApplicationMetric(metric)
    local all=C_AddOnProfiler.GetOverallMetric(metric)
    local value=C_AddOnProfiler.GetAddOnMetric(name,metric)
    return ratio(value,app-all+value,format,name)
end
function panel:UpdateOverallMetric(label,format,metric)
    local text,warn=self:GetOverallMetric(format,metric)
    label:SetScript("OnEnter",warn and function(b)
        AddonTooltip:SetOwner(b,"ANCHOR_BOTTOM",0,0)
        AddonTooltip:SetText(ADDON_LIST_PERFORMANCE_WARNING_TOOLTIP)
    end or nil)
    label:SetScript("OnLeave",warn and function() AddonTooltip:Hide() end or nil)
    label:SetText(warn and warningText(text) or text)
end
function panel:UpdatePerformance()
    local f,metric=self.Performance,Enum.AddOnProfilerMetric
    local show=C_AddOnProfiler.IsEnabled() and not InGlue()
    f:SetShown(show)
    if not show then return end
    self:UpdateOverallMetric(f.Current,ADDON_LIST_PERFORMANCE_CURRENT_CPU,metric.RecentAverageTime)
    self:UpdateOverallMetric(f.Average,ADDON_LIST_PERFORMANCE_AVERAGE_CPU,metric.SessionAverageTime)
    self:UpdateOverallMetric(f.Peak,ADDON_LIST_PERFORMANCE_PEAK_CPU,metric.PeakTime)
end

local function initCategory(row,node)
    row.title,row.treeNode=node:GetData().category,node
    row.Title:SetText(row.title)
    row.CollapseExpand:SetTreeNode(node)
    row.CollapseExpand:UpdateState()
end
local function makeEntry(factory,node)
    local data=node:GetData()
    if data.addonIndex then factory("AddonListEntryTemplate",AddonList_InitAddon)
    elseif data.category then factory("AddonListCategoryTemplate",initCategory) end
end
-- The census includes the initialized tree view but omits its closure.
local captured=AddonList and AddonList.ScrollBox and AddonList.ScrollBox.view
if captured and not captured.elementFactory then captured.elementFactory=makeEntry end
-- The level 9 default view is linear. The game gives this list a tree view, which its tree data provider needs.
if captured and rawget(captured,"Init") and ScrollBoxListTreeListViewMixin then
    for key,fn in pairs(ScrollBoxListTreeListViewMixin) do
        if type(fn)=="function" then captured[key]=fn end
    end
    captured:SetElementIndent(20)
end
function panel:OnLoad()
    self:SetTitle(ADDON_LIST)
    ButtonFrameTemplate_HidePortrait(self)
    self.offset=0
    if not era then character=not InGlue() and UnitGUID("player") or nil end
    if InGlue() then
        self:SetParent(GlueParent)
        AddonDialog:SetParent(GlueParent)
        AddonDialog:SetFrameStrata("DIALOG")
        AddonDialogButton1:SetScript("OnClick",AddonDialog_OnClick)
        AddonDialogButton2:SetScript("OnClick",AddonDialog_OnClick)
        self:EnableKeyboard(true)
        self:SetScript("OnKeyDown",AddonList_OnKeyDown)
        self:SetFrameStrata("DIALOG")
    else
        AddonDialog=nil
        self:SetParent(UIParent)
        self:SetFrameStrata("HIGH")
        self.startStatus,self.outOfDateIndexes,self.shouldReload={},{},false
        self.outOfDate=C_AddOns.IsAddonVersionCheckEnabled() and AddonList_HasOutOfDate()
        for i=1,C_AddOns.GetNumAddOns() do
            self.startStatus[i]=enabled(i)
            if select(5,C_AddOns.GetAddOnInfo(i))=="INTERFACE_VERSION" then table.insert(self.outOfDateIndexes,i) end
        end
        if era then character=UnitGUID("player") end
    end
    local view=CreateScrollBoxListTreeListView(20,5,5,5,5,8)
    view:SetElementFactory(makeEntry)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    self.SearchBox:HookScript("OnTextChanged",AddonList_Update)
    self.Dropdown:SetWidth(140)
    self.ForceLoad:SetScript("OnShow",function(b) b:SetChecked(not C_AddOns.IsAddonVersionCheckEnabled()) end)
    self.ForceLoad:SetScript("OnClick",function(b)
        local on=b:GetChecked()
        sound(on)
        C_AddOns.SetAddonVersionCheck(not on)
        AddonList_Update()
    end)
    self.CancelButton:SetScript("OnClick",AddonList_OnCancel)
    self.OkayButton:SetScript("OnClick",AddonList_OnOkay)
    self.EnableAllButton:SetScript("OnClick",AddonList_EnableAll)
    self.DisableAllButton:SetScript("OnClick",AddonList_DisableAll)
end
local function selected(id) return (character or "All")==id end
local function choose(id)
    character=id~="All" and id or nil
    AddonList_Update()
end
function panel:OnShow()
    if InGlue() then GlueParent_AddModalFrame(self) end
    self.Dropdown:SetupMenu(function(_,menu)
        menu:SetTag("MENU_ADDON_LIST")
        menu:CreateRadio(ALL,selected,choose,"All")
        if InGlue() then
            menu:SetScrollMode(360)
            for i=1,GetNumCharacters(true) do
                local ch=CharacterSelectUtil.GetCharacterInfoTable(i)
                if ch then menu:CreateRadio(era and ch.name or ch.fullName or ch.characterName,selected,choose,ch.guid) end
            end
        else
            local label=era and UnitName("player") or NameUtil.FormatUnitNameForDisplay("player")
            menu:CreateRadio(label,selected,choose,UnitGUID("player"))
        end
    end)
    AddonList_Update()
    self:UpdatePerformance()
end
bind("AddonListMixin",panel)

local collapse={}
function collapse:SetTreeNode(node) self.treeNode=node end
function collapse:OnClick(button) if button=="LeftButton" then self:ToggleState() end end
function collapse:ToggleState()
    local c=TreeDataProviderConstants
    local closed=self.treeNode:ToggleCollapsed(c.RetainChildCollapse,c.DoInvalidation)
    g_addonCategoriesCollapsed=g_addonCategoriesCollapsed or {}
    g_addonCategoriesCollapsed[self.treeNode:GetData().category]=closed or nil
    self:UpdateState()
end
function collapse:UpdateState()
    local angle=self.treeNode:IsCollapsed() and math.pi or math.pi/2
    self.Normal:SetRotation(angle)
    self.Highlight:SetRotation(angle)
    self.Pushed:SetRotation(angle)
end
bind("AddonCategoryCollapseExpandMixin",collapse)
local node={}
function node:OnClick(button)
    local data=self.treeNode:GetData()
    if button=="LeftButton" then
        if data.category then self.CollapseExpand:ToggleState()
        elseif data.addonIndex then self.Enabled:Click() end
    elseif button=="RightButton" then
        MenuUtil.CreateContextMenu(nil,function(_,menu)
            menu:SetTag("MENU_ADDON_LIST_ENTRY")
            menu:CreateTitle(self.title)
            local children=#self.treeNode.nodes>0
            if data.addonIndex then
                menu:CreateButton(ADDON_LIST_ENABLE_DEPENDENCIES,function() self:SetEnabledDependencies(true) sound(false) end)
            end
            local function action(label,on)
                menu:CreateButton(label,function() self:SetEnabledAll(on) sound(on) end)
            end
            if children then
                action(data.addonIndex and ADDON_LIST_ENABLE_GROUP or ADDON_LIST_ENABLE_CATEGORY,true)
                action(data.addonIndex and ADDON_LIST_DISABLE_GROUP or ADDON_LIST_DISABLE_CATEGORY,false)
            end
            action(children and ADDON_LIST_RESET_ALL_TO_DEFAULT or ADDON_LIST_RESET_TO_DEFAULT,nil)
        end)
    end
end
function node:SetEnabledAll(on)
    local i=self.treeNode:GetData().addonIndex
    if i then set(i,on) end
    for _,child in ipairs(self.treeNode.nodes) do set(child:GetData().addonIndex,on) end
    AddonList_Update()
end
bind("AddonListNodeMixin",node)
bind("AddonListCategoryMixin",node)
bind("AddonListEntryMixin",node)
local entry={}
function entry:SetEnabledDependencies(on)
    local i=self.treeNode:GetData().addonIndex
    if i then AddOnUtil.SetEnableStateForAddOnAndDependencies(i,character,on) end
    AddonList_Update()
end
function entry:OnLoad()
    self:SetScript("OnEnter",function()
        AddonTooltip:SetOwner(self,"ANCHOR_RIGHT",-270,0)
        AddonList:UpdateAddOnMemoryUsage()
        AddonTooltip_Update(self)
        AddonTooltip:Show()
        self:SetScript("OnUpdate",function() AddonTooltip_Update(self) end)
    end)
    self:SetScript("OnLeave",function() AddonTooltip:Hide() self:SetScript("OnUpdate",nil) end)
    self.LoadAddonButton:SetScript("OnClick",function() AddonList_LoadAddOn(self:GetID()) end)
    self.Enabled:SetScript("OnClick",function(b) AddonList_Enable(self:GetID(),b:GetChecked()) end)
    self.Enabled:SetScript("OnEnter",function(b)
        if b.tooltip then
            AddonTooltip:SetOwner(b,"ANCHOR_RIGHT",-270,0)
            AddonTooltip:SetText(b.tooltip)
            AddonTooltip:Show()
        end
    end)
    self.Enabled:SetScript("OnLeave",function() AddonTooltip:Hide() end)
end
bind("AddonListEntryMixin",entry)

local function checkbox(box,state)
    local flags=Enum.AddOnEnableState
    box.state=state or flags.None
    box:SetChecked(box.state~=flags.None)
    if box.state~=flags.None then
        if state==flags.All then box.CheckedTexture:SetVertexColor(1,1,1) end
        box.CheckedTexture:SetDesaturated(state~=flags.All)
    end
    box.tooltip=state==flags.Some and ENABLED_FOR_SOME or nil
end
function api.AddonList_InitAddon(row,tree)
    local i=tree:GetData().addonIndex
    local name,title=C_AddOns.GetAddOnName(i),C_AddOns.GetAddOnTitle(i)
    local loadable,reason=C_AddOns.IsAddOnLoadable(i,character)
    local state=C_AddOns.GetAddOnEnableState(i,character)
    local on=state>Enum.AddOnEnableState.None
    checkbox(row.Enabled,state)
    if loadable or on and (reason=="DEP_DEMAND_LOADED" or reason=="DEMAND_LOADED") then
        row.Title:SetTextColor(1,.78,0)
    elseif on and reason~="DEP_DISABLED" then row.Title:SetTextColor(1,.1,.1)
    else row.Title:SetTextColor(.5,.5,.5) end
    local texture=C_AddOns.GetAddOnMetadata(i,"IconTexture")
    local atlas=C_AddOns.GetAddOnMetadata(i,"IconAtlas")
    if not texture and not atlas then texture=[[Interface\ICONS\INV_Misc_QuestionMark]] end
    local markup=texture and CreateSimpleTextureMarkup(texture,20,20) or CreateAtlasMarkup(atlas,20,20)
    local text=markup.." "..(title or name)
    if blocked[name] or AddOnPerformance and AddOnPerformance:AddOnHasPerformanceWarning(name) then
        text=text..warningIcon()
    end
    row.Title:SetText(text)
    if not loadable and reason then row.Status:SetText(_G["ADDON_"..reason]) else row.Status:SetText("") end
    local changed=not InGlue() and (on~=AddonList.startStatus[i] and reason~="DEP_DISABLED"
        or (reason=="INTERFACE_VERSION")~=tContains(AddonList.outOfDateIndexes,i))
    local lod=changed and on and AddonList_IsAddOnLoadOnDemand(i)
    AddonList_SetStatus(row,lod,not changed,changed and not lod)
    row:SetID(i)
    row.title,row.treeNode=title,tree
end
function api.AddonTooltip_BuildDeps(...)
    if select("#",...)==0 then return "" end
    return ADDON_DEPENDENCIES..table.concat({...},", ")
end
function api.AddonTooltip_ActionBlocked(name) blocked[name]=(blocked[name] or 0)+1 end
local function metricLine(name,label,metric,always)
    local text,warn=AddonList:GetAddonMetricPercent(name,label,metric)
    if always or warn then GameTooltip_AddColoredLine(AddonTooltip,text,WHITE_FONT_COLOR) end
end
function api.AddonTooltip_Update(owner)
    local i=owner:GetID()
    local name=C_AddOns.GetAddOnName(i)
    local tip=AddonTooltip
    tip:ClearLines()
    if C_AddOns.GetAddOnSecurity(i)=="BANNED" then tip:SetText(ADDON_BANNED_TOOLTIP)
    else
        tip:AddDoubleLine(C_AddOns.GetAddOnTitle(i) or name,C_AddOns.GetAddOnMetadata(i,"Version"))
        tip:AddLine(C_AddOns.GetAddOnNotes(i),1,1,1,true)
        GameTooltip_AddColoredLine(tip,AddonTooltip_BuildDeps(C_AddOns.GetAddOnDependencies(i)),NORMAL_FONT_COLOR,true)
    end
    if blocked[name] then tip:AddLine(INTERFACE_ACTION_BLOCKED_TOOLTIP:format(blocked[name])) end
    if C_AddOns.IsAddOnLoaded(name) and C_AddOnProfiler.IsEnabled() and not InGlue() then
        local m=Enum.AddOnProfilerMetric
        GameTooltip_AddBlankLineToTooltip(tip)
        metricLine(name,ADDON_LIST_PERFORMANCE_AVERAGE_CPU,m.SessionAverageTime,true)
        metricLine(name,ADDON_LIST_PERFORMANCE_CURRENT_CPU,m.RecentAverageTime)
        metricLine(name,ADDON_LIST_PERFORMANCE_PEAK_CPU,m.PeakTime)
        metricLine(name,ADDON_LIST_PERFORMANCE_ENCOUNTER_CPU,m.EncounterAverageTime)
        local mem=GetAddOnMemoryUsage(name)
        if mem>0 then
            local label=mem>1024 and ADDON_LIST_PERFORMANCE_MEMORY_MB:format(mem/1024) or ADDON_LIST_PERFORMANCE_MEMORY_KB:format(mem)
            GameTooltip_AddColoredLine(tip,label,WHITE_FONT_COLOR)
        end
    end
    tip:Show()
end
bind(nil,api)
