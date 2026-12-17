-- Blizzard_Menu/{MenuTemplates,DropdownButton}.lua, Blizzard_WorldMap/
-- Blizzard_WorldMapTemplates.lua and the Camelot overrides.
local st, installed, era = ...
local function hook() end
local function bind(name,methods,replace)
    local target = rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path = name.."."..key
        if fn == hook then
            st.clientHooks = st.clientHooks or {}
            st.clientHooks[path] = true
        end
        local generated = st.generated[path] and rawget(target,key)==st.generated[path]
        if generated or replace and replace[key] and st.installedFrom[path]=="blizzard-ui" then
            if generated then installed[#installed+1] = path end
            target[key] = fn
            st.generated[path],st.installedFrom[path] = nil,"fake_mapfilters.lua"
        end
    end
end

bind("DropdownButtonMixin",{SetupMenu=function(self,generator)
    assert(type(generator)=="function","DropdownButtonMixin:SetupMenu(generator): argument is not a function.")
    self.menuGenerator = generator
    if self:IsShown() then self:GenerateMenu() end
end})
local behavior = {}
function behavior:OnLoad()
    self.ResetButton:SetScript("OnClick",function()
        if self.defaultCallback then self.defaultCallback() end
        self.ResetButton:Hide()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end)
end
function behavior:OnShow() self:ValidateResetState() end
function behavior:SetDefaultCallback(fn) self.defaultCallback=fn end
function behavior:SetIsDefaultCallback(fn) self.isDefaultCallback=fn end
function behavior:SetUpdateCallback(fn) self.notifyUpdateCallback=fn end
function behavior:NotifyUpdate(description)
    if self.notifyUpdateCallback then self.notifyUpdateCallback(description) end
end
function behavior:Reset() self.ResetButton:Hide() end
function behavior:ValidateResetState()
    if self.isDefaultCallback then self.ResetButton:SetShown(not self.isDefaultCallback()) end
end
function behavior:OnMenuResponse(menu,description)
    self:ValidateResetState()
    self:NotifyUpdate(description)
end
function behavior:OnMenuAssigned() self:ValidateResetState() end
bind("WowDropdownFilterBehaviorMixin",behavior)

local button = {}
if era then
    local tags = {questPOI="QUEST_POI",digSites="SHOW_DIG_SITES",tamers="SHOW_TAMERS"}
    local settings = {primaryProfessionsFilter=true,secondaryProfessionsFilter=true,worldQuestFilterResources=true,
        worldQuestFilterArtifactPower=true,worldQuestFilterProfessionMaterials=true,worldQuestFilterGold=true,worldQuestFilterEquipment=true}
    function button:OnSelection(key,checked)
        local value = checked and "1" or "0"
        if tags[key] then SetCVar(key=="tamers" and "showTamers" or key,value,tags[key])
        elseif settings[key] then SetCVar(key,value) end
        self:GetParent():RefreshAllDataProviders()
    end
    function button:OnShow()
        self:SetupMenu(function(_,root)
            local function toggle(key) self:OnSelection(key,not GetCVarBool(key)) end
            local function add(text,key) root:CreateCheckbox(text,GetCVarBool,toggle,key) end
            root:SetTag("MENU_WORLD_MAP_TRACKING")
            root:CreateTitle(WORLD_MAP_FILTER_TITLE)
            add(SHOW_QUEST_OBJECTIVES_ON_MAP_TEXT,"questPOI")
            local a,b,arch,fish,cook,aid = GetProfessions()
            if arch then add(ARCHAEOLOGY_SHOW_DIG_SITES,"digSites") end
            local id = self:GetParent():GetMapID()
            if not id or not MapUtil.MapHasEmissaries(id) then return end
            if a or b then add(SHOW_PRIMARY_PROFESSION_ON_MAP_TEXT,"primaryProfessionsFilter") end
            if fish or cook or aid then add(SHOW_SECONDARY_PROFESSION_ON_MAP_TEXT,"secondaryProfessionsFilter") end
            root:CreateDivider()
            root:CreateTitle(WORLD_QUEST_REWARD_FILTERS_TITLE)
            add(WORLD_QUEST_REWARD_FILTERS_RESOURCES,"worldQuestFilterResources")
            add(WORLD_QUEST_REWARD_FILTERS_ARTIFACT_POWER,"worldQuestFilterArtifactPower")
            add(WORLD_QUEST_REWARD_FILTERS_GOLD,"worldQuestFilterGold")
            add(WORLD_QUEST_REWARD_FILTERS_EQUIPMENT,"worldQuestFilterEquipment")
        end)
    end
    function button:OnMouseDown()
        self.Icon:SetPoint("TOPLEFT",8,-8)
        self.IconOverlay:Show()
    end
    function button:OnMouseUp()
        self.Icon:SetPoint("TOPLEFT",self,"TOPLEFT",6,-6)
        self.IconOverlay:Hide()
    end
    button.Refresh = hook
    -- The source generator captures the private MapUtil table.
    bind("WorldMapTrackingOptionsButtonMixin",button,{OnShow=true})
    return
end

local counter = {}
function counter:OnEnter() self:TryShowTooltip() end
function counter:TryShowTooltip()
    if not self.activeFilters or #self.activeFilters==0 then return end
    GameTooltip:SetOwner(self,"ANCHOR_BOTTOMLEFT")
    local labels = HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(table.concat(self.activeFilters,LIST_DELIMITER))
    GameTooltip_AddNormalLine(GameTooltip,WORLD_MAP_FILTER_COUNTER_TOOLTIP:format(labels))
    GameTooltip:Show()
end
function counter:OnLeave() GameTooltip_Hide() end
function counter:FullRefresh()
    self:RefreshActiveFilterList()
    self:RefreshActiveFilterCounter()
    self:RefreshVisibility()
end
function counter:RefreshActiveFilterList() self.activeFilters = self:GetParent():GetActiveFilters() end
function counter:RefreshActiveFilterCounter()
    local n = self.activeFilters and #self.activeFilters or 0
    self.Count:SetText(n)
    self.Count:SetShown(n>0)
end
function counter:RefreshVisibility() self:SetShown(self.activeFilters and #self.activeFilters>0) end
bind("WorldMapTrackingOptionsFilterCounterMixin",counter)

local filter = {}
function filter:GetText() return self.text end
function filter:GetTooltipText() return self.tooltipText end
function filter:Get()
    if self.cvarName and not GetCVarBool(self.cvarName) then return false end
    return not (self.minimapTrackingFilter and C_Minimap.IsFilteredOut(self.minimapTrackingFilter))
end
function filter:SetTrackingFilter(value)
    assertsafe(self.minimapTrackingFilter)
    MinimapUtil.SetTrackingFilterByFilterID(self.minimapTrackingFilter,value)
end
function filter:Set(value)
    if self.cvarName then SetCVar(self.cvarName,value and "1" or "0") end
    if self.minimapTrackingFilter then self:SetTrackingFilter(value) end
end
function filter:GetDefault()
    if self.cvarName then return GetCVarDefault(self.cvarName)=="1" end
    if self.minimapTrackingFilter then return C_Minimap.GetDefaultTrackingValue(self.minimapTrackingFilter) end
end
function filter:IsDefault() return self:Get()==self:GetDefault() end
function filter:ResetToDefault()
    if not self:IsDefault() then self:Set(self:GetDefault()) end
end
for key,fn in pairs(behavior) do button[key]=fn end
function button:OnLoad()
    WowDropdownFilterBehaviorMixin.OnLoad(self)
    self:BuildFilterTable()
end
function button:OnShow()
    WowDropdownFilterBehaviorMixin.OnShow(self)
    self:SetupMenu()
    self:RefreshFilterCounter()
    self:RefreshAccountCompletedQuestFilterTutorial()
end
function button:GetActiveFilters()
    local active = {}
    for _,entry in pairs(self:GetWorldMapFilters()) do
        if not entry:Get() then active[#active+1] = entry:GetText() end
    end
    return active
end
function button:GetWorldMapFilters() return self.worldMapFilters end
function button:GetWorldMapFilter(key) return self.worldMapFilters[key] end
function button:BuildFilterTable()
    self.worldMapFilters = {}
    local function add(text,key,tip,tracking,indexOnly)
        local entry = CreateFromMixins(filter)
        entry.text,entry.tooltipText = text,tip
        entry.cvarName,entry.minimapTrackingFilter = not indexOnly and key or nil,tracking
        self.worldMapFilters[key] = entry
    end
    add(SHOW_QUEST_OBJECTIVES_ON_MAP_TEXT,"questPOI",QUEST_OBJECTIVES_FILTER_DESCRIPTION)
    add(SHOW_WORLD_QUESTS_ON_MAP_TEXT,"questPOIWQ",WORLD_QUESTS_FILTER_DESCRIPTION)
    add(SHOW_PRIMARY_PROFESSION_ON_MAP_TEXT,"primaryProfessionsFilter")
    add(SHOW_SECONDARY_PROFESSION_ON_MAP_TEXT,"secondaryProfessionsFilter")
    if self:CanShowDungeonEntrancesOnMapFilterOption() then
        add(SHOW_INSTANCE_ENTRANCES_ON_MAP_TEXT,"showDungeonEntrancesOnMap",INSTANCE_ENTRANCES_FILTER_DESCRIPTION)
    end
    add(CONTENT_TRACKING_MAP_TOGGLE,"contentTrackingFilter",TRACKED_ITEMS_FILTER_DESCRIPTION)
    add(MINIMAP_TRACKING_TRIVIAL_QUESTS,"trivialQuests",TRIVIAL_QUESTS_FILTER_DESCRIPTION,Enum.MinimapTrackingFilter.TrivialQuests,true)
    self:BuildGameSpecificFilterTable(add)
end
function button:BuildGameSpecificFilterTable(add)
    add(SHOW_QUEST_LEVELS,"showQuestLevel",QUEST_LEVEL_FILTER_DESCRIPTION)
    add(MAP_QUEST_DIFFICULTY_TEXT,"showQuestDifficultyColor",QUEST_DIFFICULTY_FILTER_DESCRIPTION)
end
button.RefreshFilterCounter = hook
function button:CanShowDungeonEntrancesOnMapFilterOption() return false end
function button:CanShowRefreshAccountCompletedQuestFilterTutorial() return false end
function button:RefreshAccountCompletedQuestFilterTutorial()
    HelpTip:Hide(self,ACCOUNT_COMPLETED_QUESTS_FILTER_TUTORIAL)
    if not self:CanShowRefreshAccountCompletedQuestFilterTutorial() then return end
    local flag = Enum.FrameTutorialAccount.CompletedQuestsFilter
    if GetCVarBitfield("closedInfoFramesAccountWide",flag) then return end
    HelpTip:Show(self,{text=ACCOUNT_COMPLETED_QUESTS_FILTER_TUTORIAL,buttonStyle=HelpTip.ButtonStyle.Close,
        cvarBitfield="closedInfoFramesAccountWide",bitfieldFlag=flag,targetPoint=HelpTip.Point.RightEdgeCenter,
        offsetX=-2,alignment=HelpTip.Alignment.Center,acknowledgeOnHide=false,checkCVars=true})
end
function button:ShouldShowWorldQuestFilters(id) return id and MapUtil.MapShouldShowWorldQuestFilters(id) end
function button:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip,MAP_FILTER)
    GameTooltip:Show()
end
function button:OnMouseDown()
    self.Icon:SetAtlas(self.mouseDownAtlas)
    HelpTip:Acknowledge(self,ACCOUNT_COMPLETED_QUESTS_FILTER_TUTORIAL)
end
function button:OnMouseUp() self.Icon:SetAtlas(self.mouseUpAtlas) end
function button:Refresh() self:GetParent():RefreshAllDataProviders() end

local function tooltip(row,entry)
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("RIGHT",row,"LEFT",-3,0)
    GameTooltip:SetOwner(row,"ANCHOR_PRESERVE")
    GameTooltip_SetTitle(GameTooltip,entry:GetText())
    GameTooltip_AddNormalLine(GameTooltip,entry:GetTooltipText())
    GameTooltip:Show()
end
function button:SetupMenu()
    self:SetIsDefaultCallback(function()
        for _,entry in pairs(self:GetWorldMapFilters()) do
            if not entry:IsDefault() then return false end
        end
        return true
    end)
    self:SetDefaultCallback(function()
        for _,entry in pairs(self:GetWorldMapFilters()) do entry:ResetToDefault() end
        self:RefreshFilterCounter()
    end)
    DropdownButtonMixin.SetupMenu(self,function(_,root)
        root:SetTag("MENU_WORLD_MAP_TRACKING")
        local map = self:GetParent()
        local a,b,_,fish,cook,aid = GetProfessions()
        root:CreateTitle(map:ShouldCombineMapAndQuestMenu() and WORLD_MAP_FILTER_TITLE_SHOW_MAP or WORLD_MAP_FILTER_LABEL_SHOW)
        local function add(parent,key)
            local entry = self:GetWorldMapFilter(key)
            if not entry then return end
            local box = parent:CreateCheckbox(entry:GetText(),function(option) return option:Get() end,function()
                entry:Set(not entry:Get())
                self:RefreshFilterCounter()
            end,entry)
            if entry:GetTooltipText() then
                -- Menu descriptions in the harness bind row scripts through initializers.
                box:AddInitializer(function(row)
                    row:SetScript("OnEnter",function() tooltip(row,entry) end)
                    row:SetScript("OnLeave",function() GameTooltip:Hide() end)
                end)
            end
            return box
        end
        -- Only the filters built for Camelot can contribute an entry.
        if self:ShouldShowWorldQuestFilters(map:GetMapID()) then
            local world = add(root,"questPOIWQ")
            world:CreateTitle(WORLD_MAP_FILTER_LABEL_WORLD_QUESTS_SUBMENU_TYPE)
            if a or b then add(world,"primaryProfessionsFilter") end
            if fish or cook or aid then add(world,"secondaryProfessionsFilter") end
            world:CreateTitle(WORLD_QUEST_REWARD_FILTERS_TITLE)
        end
        for _,key in ipairs({"questPOI","showQuestLevel","showQuestDifficultyColor","showDungeonEntrancesOnMap",
            "trivialQuests","contentTrackingFilter"}) do add(root,key) end
        if map:ShouldCombineMapAndQuestMenu() then
            local function selected() return GetCVarBool("showQuestObjectivesInLog") end
            root:CreateSpacer()
            root:CreateDivider()
            root:CreateSpacer()
            root:CreateTitle(WORLD_MAP_FILTER_TITLE_SHOW_QUEST_LOG)
            root:CreateCheckbox(QUEST_LOG_SHOW_OBJECTIVES,selected,function()
                SetCVar("showQuestObjectivesInLog",not selected())
                QuestLogQuests_Update()
            end)
        end
    end)
end
-- The local UI's generator closes over private quest-log frames.
bind("WorldMapTrackingOptionsButtonMixin",button,{SetupMenu=true})
