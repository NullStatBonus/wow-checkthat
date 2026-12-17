-- Blizzard_FrameXML/{Classic,Mainline}/AlertFrames.lua and AlertFrameSystems.lua.
-- The census captures queue instances and scalar limits, but not their frame pools or bindings.
local st, installed, here, loadfile = ...
local frame, mixin = _G.AlertFrame, _G.AlertFrameQueueMixin
if not frame or not mixin then return end
local forever = st.surface.client == "forever"
local function install(t, name, key, fn, source)
    local path = name .. "." .. key
    if st.generated[path] and rawget(t, key) == st.generated[path] then
        rawset(t, key, fn)
        installed[#installed + 1] = path
        st.generated[path], st.installedFrom[path] = nil, source or "fake_alerts.lua"
    end
end

local function reset(_, f)
    f:Hide()
    f:ClearAllPoints()
    if f.queue then f.queue:CheckQueuedAlerts() end
end
local function createPool(template)
    return CreateFramePool("Frame", UIParent, template, reset)
end

local Q = {}
function Q:OnLoad(template, setup, limit, backlog, coalesce)
    self.alertFramePool = createPool(template)
    self.setUpFunction, self.coalesceFunction = setup, coalesce
    self.maxAlerts, self.maxQueue = limit or 2, backlog or 6
end
function Q:SetAlertContainer(container) self.alertContainer = container end
function Q:GetAlertContainer() return self.alertContainer end
function Q:ContainFrame(f) f:SetAlertContainer(self:GetAlertContainer()) end
function Q:SetAlwaysReplace(flag) self.alwaysReplace = flag end
function Q:ShouldAlwaysReplace() return self.alwaysReplace end
function Q:SetCanShowMoreConditionFunc(fn) self.canShowMoreConditionFunc = fn end
function Q:SetShouldIgnoreAlertsFunction(fn) self.shouldIgnoreAlertsFunc = fn end
function Q:AddLocalizationHook(fn) self.localizationHook = fn end
function Q:GetNumQueuedAlerts() return self.queuedAlerts and #self.queuedAlerts or 0 end
function Q:GetNumVisibleAlerts() return self.alertFramePool:GetNumActive() end
function Q:CanShowMore()
    if not self:GetAlertContainer():AreAlertsEnabled() then return false end
    if not self:ShouldAlwaysReplace() and self:GetNumVisibleAlerts() >= self.maxAlerts then return false end
    return not self.canShowMoreConditionFunc or not not self.canShowMoreConditionFunc()
end
function Q:CanQueueMore() return self:ShouldAlwaysReplace() or self:GetNumQueuedAlerts() < self.maxQueue end
function Q:CreateQueuedData(...) return {numElements = select("#", ...), ...} end
function Q:QueueAlert(...)
    self.queuedAlerts = self.queuedAlerts or {}
    self.queuedAlerts[self:ShouldAlwaysReplace() and 1 or #self.queuedAlerts + 1] = self:CreateQueuedData(...)
end
function Q:AddAlert(...)
    if forever and self.shouldIgnoreAlertsFunc and self.shouldIgnoreAlertsFunc() then return false end
    if self:CanShowMore() then self:ShowAlert(...); return true end
    if self:CanQueueMore() then self:QueueAlert(...); return true end
    return false
end
function Q:CheckQueuedAlerts()
    if not self:CanShowMore() or self:GetNumQueuedAlerts() == 0 then return false end
    local data = table.remove(self.queuedAlerts, 1)
    return self:ShowAlert(unpack(data, 1, data.numElements))
end
function Q:QueueCoalesceData(...)
    self.queuedCoalesceData = self.queuedCoalesceData or {}
    self.queuedCoalesceData[self:CreateQueuedData(...)] = true
end
function Q:ApplyCoalesceData(...)
    if self.coalesceFunction then
        for f in self.alertFramePool:EnumerateActive() do
            if self.coalesceFunction(f, ...) == ALERT_FRAME_COALESCE_SUCCESS then return true end
        end
    end
    return false
end
function Q:AddCoalesceData(...)
    if self.coalesceFunction and not self:ApplyCoalesceData(...) and self:GetNumQueuedAlerts() > 0 then
        self:QueueCoalesceData(...)
    end
end
function Q:CheckQueuedCoalesceData()
    for data in pairs(self.queuedCoalesceData or {}) do
        if self:ApplyCoalesceData(unpack(data, 1, data.numElements)) then self.queuedCoalesceData[data] = nil end
    end
end
function Q:AdjustAnchors(previous)
    for f in self.alertFramePool:EnumerateActive() do
        f:SetPoint("BOTTOM", previous, "TOP", 0, 10)
        previous = f
    end
    return previous
end
function Q:OnFrameHide(f)
    self.alertFramePool:Release(f)
    if forever and f.OnRelease then f:OnRelease() end
end
function Q:ShowAlert(...)
    local f, fresh = self.alertFramePool:Acquire()
    if fresh then
        f.SetAlertContainer, f.GetAlertContainer = Q.SetAlertContainer, Q.GetAlertContainer
        self:ContainFrame(f)
        f.queue = self
        f:SetScript("OnHide", function(alert) alert.queue:OnFrameHide(alert) end)
        if self.localizationHook then self.localizationHook(f) end
    end
    if self.setUpFunction and self.setUpFunction(f, ...) == false then
        self.alertFramePool:Release(f)
        return false
    end
    self:GetAlertContainer():AddAlertFrame(f)
    self:CheckQueuedCoalesceData()
    return true
end

-- Built-in queues share a container. Loading its real XML would subscribe to gameplay events
-- for which the simulator has no artwork. Listen only for the client readiness transitions.
local systems = {}
frame.alertFrameSubSystems = systems
frame.shouldQueueAlertsFlags = { playerEnteredWorld = false, variablesLoaded = false }
if forever then frame.shouldQueueAlertsFlags.firstFrameRendered = false end
-- The queue methods also serve addon-owned subsystems created on AlertFrame.
local C = {}
function C:CreateSubSystem(prototype, ...)
    local q = CreateFromMixins(prototype)
    q:SetAlertContainer(self)
    q:OnLoad(...)
    return q
end
function C:CreateQueuedSubSystem(...)
    return self:CreateSubSystem(Q, ...)
end
function C:SetSubSystemAnchorPriority(q, priority)
    q.anchorPriority = priority
    self.anchorPrioritiesDirty = true
end
local function byPriority(a, b) return a.anchorPriority < b.anchorPriority end
function C:CleanAnchorPriorities()
    if self.anchorPrioritiesDirty then
        self.anchorPrioritiesDirty = nil
        table.sort(self.alertFrameSubSystems, byPriority)
    end
end
function C:AddAlertFrameSubSystem(q)
    local list = self.alertFrameSubSystems
    list[#list + 1] = q
    self:SetSubSystemAnchorPriority(q, 1000 + #list * 10)
    return q
end
function C:AddQueuedAlertFrameSubSystem(...)
    return self:AddAlertFrameSubSystem(self:CreateQueuedSubSystem(...))
end
function C:AddSimpleAlertFrameSubSystem(template, setup, coalesce)
    local q = self:AddQueuedAlertFrameSubSystem(template, setup, 1, 1, coalesce)
    q:SetAlwaysReplace(true)
    return q
end
function C:AreAlertsEnabled()
    for _, value in pairs(self.shouldQueueAlertsFlags) do if not value then return false end end
    return true
end
function C:SetEnabledFlag(reason, value)
    local enabled = self:AreAlertsEnabled()
    self.shouldQueueAlertsFlags[reason] = value
    if not enabled and self:AreAlertsEnabled() then
        self:CleanAnchorPriorities()
        for _, queue in ipairs(self.alertFrameSubSystems) do queue:CheckQueuedAlerts() end
    end
end
function C:SetAlertsEnabled(enabled, reason) self:SetEnabledFlag(reason, enabled) end
function C:UpdateAnchors()
    self:CleanAnchorPriorities()
    local previous = self.baseAnchorFrame or self
    for _, q in ipairs(self.alertFrameSubSystems) do
        if not q.alertFramePool or q:GetNumVisibleAlerts() > 0 then previous = q:AdjustAnchors(previous) end
    end
end
function C:AddAlertFrame(f)
    self:UpdateAnchors()
    if forever then f:SetParent(self.fullscreenFrame); f:SetFrameStrata(self.fullscreenStrata) end
    f:Show()
end
if forever then
    frame.fullscreenFrame, frame.fullscreenStrata = UIParent, "FULLSCREEN_DIALOG"
    function C:SetBaseAnchorFrame(base) self.baseAnchorFrame = base or self end
    function C:ResetBaseAnchorFrame() self.baseAnchorFrame = self end
    function C:ReparentAlerts()
        for _, q in ipairs(self.alertFrameSubSystems) do
            if q.alertFramePool then
                for f in q.alertFramePool:EnumerateActive() do
                    f:SetParent(self.fullscreenFrame)
                    f:SetFrameStrata(self.fullscreenStrata)
                end
            end
        end
    end
    function C:SetFullScreenFrame(parent, strata)
        if parent then
            self.fullscreenFrame, self.fullscreenStrata = parent, strata or "FULLSCREEN_DIALOG"
            self:ReparentAlerts()
        end
    end
    function C:ClearFullScreenFrame() self:SetFullScreenFrame(UIParent) end
else
    Q.SetShouldIgnoreAlertsFunction = nil
end
function C:OnLoad()
    self.alertFrameSubSystems = {}
    self.shouldQueueAlertsFlags = {playerEnteredWorld=false,variablesLoaded=false}
    if forever then
        self.shouldQueueAlertsFlags.firstFrameRendered = false
        self.reasonsToBlockLeftClickingAlerts = {}
        self.fullscreenFrame,self.fullscreenStrata,self.baseAnchorFrame = UIParent,"FULLSCREEN_DIALOG",self
        EventUtil.ContinueAfterAllEvents(function()
            self:SetEnabledFlag("playerEnteredWorld",true)
            self:SetEnabledFlag("variablesLoaded",true)
            C_Timer.After(0,function() self:SetEnabledFlag("firstFrameRendered",true) end)
        end,"VARIABLES_LOADED","PLAYER_ENTERING_WORLD","FIRST_FRAME_RENDERED")
    else
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("VARIABLES_LOADED")
    end
end
if not forever then
    function C:SetPlayerEnteredWorld()
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        self:SetEnabledFlag("playerEnteredWorld",true)
    end
    function C:SetVariablesLoaded()
        self:UnregisterEvent("VARIABLES_LOADED")
        self:SetEnabledFlag("variablesLoaded",true)
    end
    function C:OnEvent(event)
        if event == "PLAYER_ENTERING_WORLD" then self:SetPlayerEnteredWorld()
        elseif event == "VARIABLES_LOADED" then self:SetVariablesLoaded() end
    end
end
for key, fn in pairs(C) do
    frame[key] = fn
    if AlertContainerMixin then install(AlertContainerMixin, "AlertContainerMixin", key, fn) end
end
local ready = { PLAYER_ENTERING_WORLD = "playerEnteredWorld", VARIABLES_LOADED = "variablesLoaded" }
if forever then ready.FIRST_FRAME_RENDERED = "firstFrameRendered" end
for event in pairs(ready) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent", function(self, event)
    local key = ready[event]
    if not key then return end
    self:UnregisterEvent(event)
    ready[event] = nil
    if key ~= "firstFrameRendered" then self:SetEnabledFlag(key, true) end
    if forever and not next(ready) then C_Timer.After(0, function() self:SetEnabledFlag("firstFrameRendered", true) end) end
end)

local setup, coalesce, globals = {force={}}, {}, {}
for _, module in ipairs({"loot", "garrison", "scenario", "collection"}) do
    assert(loadfile(here .. "/fake_alert_" .. module .. ".lua"))(setup, forever, coalesce, globals, st, install)
end
setup.GarrisonShipMission = setup.GarrisonMission
local prefixes = {
    GarrisonShipMission="GarrisonMissionAlertFrame",
    Invasion="ScenarioLegionInvasionAlertFrame", DigsiteComplete="DigsiteCompleteToastFrame",
    Loot="LootWonAlertFrame", LootUpgrade="LootUpgradeFrame", NewRuneforgePower="NewRuneforgePowerAlertSystem",
    NewCosmetic="NewCosmeticAlertFrameSystem", HousingItemEarned="HousingItemEarnedAlertFrameSystem",
    InitiativeTaskComplete="InitiativeTaskCompleteAlertFrameSystem",
}
local function bind(q, name, base, method, fn, suffix)
    if not fn then return end
    local key = (prefixes[base] or base .. "AlertFrame") .. suffix
    globals[key] = fn
    if setup.force[base] or (base == "GarrisonShipMission" and setup.force.GarrisonMission) then setup.force[key] = true end
    local source = st.installedFrom[key]
    if source == "blizzard-ui" and not setup.force[key] then
        install(q, name, method, _G[key], source)
    else
        install(q, name, method, fn)
    end
end
local templates = {
    DigsiteComplete = "DigsiteCompleteToastFrame", GarrisonFollower = "GarrisonStandardFollowerAlertFrame",
    GarrisonMission = "GarrisonStandardMissionAlertFrame", GuildRename = "GuildRenamedAlertFrame",
    Invasion = "ScenarioLegionInvasionAlertFrame", Loot = "LootWonAlertFrame", LootUpgrade = "LootUpgradeFrame",
    MonthlyActivity = "MonthlyActivityFrame",
}
local function templateFor(name)
    local base = name:match("^(.-)AlertFrameSystem$") or name:match("^(.-)AlertSystem$")
    return (templates[base] or base .. "AlertFrame") .. "Template"
end
local function setupPool(q, name)
    local pool, template = q.alertFramePool, templateFor(name)
    -- Preserve the census pool (including its private method) and defer frame allocation until needed.
    local real
    -- ProxyUtil keeps the pool alive without giving callers its backing object.
    local ref = {}
    ProxyUtil.SetPrivateReference(ref, function() return real end)
    install(pool, name .. ".alertFramePool", "private", ref.private)
    install(pool, name .. ".alertFramePool", "GetTemplate", function() return template end)
    function pool:GetNumActive() return real and real:GetNumActive() or 0 end
    function pool:EnumerateActive()
        if real then return real:EnumerateActive() end
        return next, {}, nil
    end
    function pool:Acquire()
        real = real or createPool(template)
        return real:Acquire()
    end
    function pool:Release(f) return real:Release(f) end
end
for k, fn in pairs(Q) do install(mixin, "AlertFrameQueueMixin", k, fn) end
for name, fields in pairs(st.surface.game and st.surface.game.fields or {}) do
    if fields.maxAlerts and name:match("Alert%w*System$") then
        local q = rawget(_G, name)
        if q and q.alertFramePool then
            setupPool(q, name)
            local base = name:match("^(.-)AlertFrameSystem$") or name:match("^(.-)AlertSystem$")
            bind(q, name, base, "setUpFunction", setup[base], "_SetUp")
            bind(q, name, base, "coalesceFunction", coalesce[base], "_Coalesce")
            if base == "GuildRename" and setup.GuildRenameCheck then
                install(q, name, "CheckAddAlert", setup.GuildRenameCheck)
            end
            q.alertContainer = frame
            -- The four loot-related systems use math.huge, absent from JSON census fields.
            if fields.maxQueue == nil then q.maxQueue = math.huge end
            for key, fallback in pairs(Q) do
                local source = st.installedFrom["AlertFrameQueueMixin." .. key]
                if source == "blizzard-ui" and key ~= "ShowAlert" then
                    install(q, name, key, mixin[key], source)
                else install(q, name, key, fallback) end
            end
            if name == "AchievementAlertSystem" then
                install(q, name, "canShowMoreConditionFunc", function() return not forever or not C_PetBattles.IsInBattle() end)
            end
            if forever then
                local cvar = name == "LootAlertSystem" and "enableLootToasts"
                    or name == "NewRecipeLearnedAlertSystem" and "enableLearnedRecipeToasts" or "enableCollectionToasts"
                install(q, name, "shouldIgnoreAlertsFunc", function() return not C_CVar.GetCVarBool(cvar) end)
            end
            systems[#systems + 1] = q
        end
    end
end
table.sort(systems, byPriority)
-- Blizzard_FrameXML/{Classic,Mainline}/AlertFrames.lua
if AlertFrameMixin then
    local A = {}
    local events = forever and [[
        ACHIEVEMENT_EARNED CRITERIA_EARNED LFG_COMPLETION_REWARD SCENARIO_COMPLETED LOOT_ITEM_ROLL_WON
        SHOW_LOOT_TOAST SHOW_LOOT_TOAST_UPGRADE SHOW_PVP_FACTION_LOOT_TOAST SHOW_RATED_PVP_REWARD_TOAST
        PET_BATTLE_CLOSE ENTITLEMENT_DELIVERED RAF_ENTITLEMENT_DELIVERED GARRISON_BUILDING_ACTIVATABLE
        GARRISON_TALENT_COMPLETE GARRISON_MISSION_FINISHED GARRISON_FOLLOWER_ADDED GARRISON_RANDOM_MISSION_ADDED
        NEW_RECIPE_LEARNED SHOW_LOOT_TOAST_LEGENDARY_LOOTED AZERITE_EMPOWERED_ITEM_LOOTED QUEST_TURNED_IN
        QUEST_LOOT_RECEIVED NEW_PET_ADDED NEW_MOUNT_ADDED NEW_TOY_ADDED NEW_WARBAND_SCENE_ADDED
        NEW_RUNEFORGE_POWER_ADDED TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED TRANSMOG_COLLECTION_SOURCE_ADDED
        SKILL_LINE_SPECS_UNLOCKED PERKS_PROGRAM_CURRENCY_AWARDED PERKS_ACTIVITY_COMPLETED
        REQUESTED_GUILD_RENAME_RESULT INITIATIVE_TASK_COMPLETED
    ]] or "ACHIEVEMENT_EARNED STORE_PRODUCT_DELIVERED NEW_TOY_ADDED CHALLENGE_MODE_COMPLETED_REWARDS"
    function A:OnLoad()
        AlertContainerMixin.OnLoad(self)
        for event in events:gmatch("%S+") do self:RegisterEvent(event) end
    end
    function A:BuildLFGRewardData()
        local name,_,subtype,icon,money,moneyVar,xp,xpVar,strangers,n = GetLFGCompletionReward()
        local r = {name=name,subtypeID=subtype,iconTextureFile=icon,moneyBase=money,moneyVar=moneyVar,
            experienceBase=xp,experienceVar=xpVar,numStrangers=strangers,numRewards=n,
            moneyAmount=money+moneyVar*strangers,experienceGained=xp+xpVar*strangers}
        if n > 0 then
            r.rewards = {}
            for i=1,n do
                local texture,count,bonus,extra = GetLFGCompletionRewardItem(i)
                r.rewards[i] = {texturePath=texture,quantity=count,isBonus=bonus,bonusQuantity=extra,
                    rewardItemLink=GetLFGCompletionRewardItemLink(i),rewardID=i}
            end
        end
        return r
    end
    function A:BuildScenarioRewardData()
        local r = self:BuildLFGRewardData()
        r.hasBonusStep,r.isBonusStepComplete = select(5,C_Scenario.GetInfo())
        return r
    end
    function A:BuildQuestData(id)
        local name,_,_,objective = C_TaskQuest.GetQuestInfoByQuestID(id)
        local q = {questID=id,taskName=name,icon=WorldQuestCompleteAlertFrame_GetIconForQuestID(id),
            money=GetQuestLogRewardMoney(id),xp=GetQuestLogRewardXP(id)}
        if forever then
            q.displayAsObjective = objective
            local currencies = C_QuestLog.GetQuestRewardCurrencies(id)
            if #currencies > 0 then
                q.currencyRewards = {}
                for i,c in ipairs(currencies) do q.currencyRewards[i] = c.texture end
            end
        else
            local n = GetNumQuestLogRewardCurrencies(id)
            if n > 0 then
                q.currencyRewards = {}
                for i=1,n do q.currencyRewards[i] = select(2,GetQuestLogRewardCurrencyInfo(i,id)) end
            end
        end
        return q
    end
    function A:ShouldSupressDungeonOrScenarioAlert()
        local pose = IslandsPartyPoseFrame or WarfrontsPartyPoseFrame
        return pose and pose:IsVisible() or false
    end
    if forever then
        function globals.CreateContinuableContainerForLFGRewards()
            local container = ContinuableContainer:Create()
            for i=1,select(10,GetLFGCompletionReward()) or 0 do
                local id,kind = select(7,GetLFGCompletionRewardItem(i))
                if kind == "item" then container:AddContinuable(Item:CreateFromItemID(id)) end
            end
            return container
        end
    end
    local function completion(self)
        local scenario = C_Scenario.IsInScenario() and not C_Scenario.TreatScenarioAsDungeon()
        if scenario and select(10,C_Scenario.GetInfo()) == LE_SCENARIO_TYPE_LEGION_INVASION then return end
        if self:ShouldSupressDungeonOrScenarioAlert() then return end
        local function show()
            if scenario then ScenarioAlertSystem:AddAlert(self:BuildScenarioRewardData())
            else DungeonCompletionAlertSystem:AddAlert(self:BuildLFGRewardData()) end
        end
        if not forever then show(); return end
        local container = CreateContinuableContainerForLFGRewards()
        if container then container:ContinueOnLoad(show) end
    end
    local function loot(event,kind,link,count,spec,_,personal,source,less,upgraded,corrupted)
        if kind == "money" then MoneyWonAlertSystem:AddAlert(count); return end
        if event == "SHOW_LOOT_TOAST" then
            if kind == "item" then
                if forever then LootAlertSystem:AddAlert(link,count,nil,nil,spec,nil,nil,nil,less,upgraded,corrupted)
                else LootAlertSystem:AddAlert(link,count,nil,nil,spec,nil,nil,nil,less,upgraded) end
            elseif kind == "currency" and personal then LootAlertSystem:AddAlert(link,count,nil,nil,spec,true,false,source)
            elseif kind == "honor" then HonorAwardedAlertSystem:AddAlert(count) end
        elseif kind == "item" or kind == "currency" then
            -- The seventh argument on PvP events is lessAwesome, not a loot source.
            if event == "SHOW_RATED_PVP_REWARD_TOAST" then
                if kind == "currency" then source=nil end
                LootAlertSystem:AddAlert(link,count,nil,nil,spec,kind=="currency",false,nil,source,nil,nil,true)
            elseif kind == "currency" then LootAlertSystem:AddAlert(link,count,nil,nil,spec,true,true)
            else LootAlertSystem:AddAlert(link,count,nil,nil,spec,false,true,nil,source) end
        end
    end
    local function achievement(criteria,...)
        if Kiosk.IsEnabled() then return end
        if not AchievementFrame then AchievementFrame_LoadUI() end
        local queue = criteria and CriteriaAlertSystem or AchievementAlertSystem
        if not forever then queue:AddAlert(...); return end
        local id,detail,earned = ...
        if not criteria then earned = detail end
        local flags,_,_,guild = select(9,GetAchievementInfo(id))
        if not guild and earned and not FlagsUtil.IsSet(flags,ACHIEVEMENT_FLAGS_TOAST_ON_REPEAT_COMPLETION) then return end
        queue:AddAlert(id,detail)
    end
    local function garrison(event,id,name,class,level,quality,upgraded,texture,kind)
        local ship = forever and Enum.GarrisonFollowerType.FollowerType_6_0_Boat or LE_FOLLOWER_TYPE_SHIPYARD_6_2
        local button = forever and ExpansionLandingPageMinimapButton or GarrisonLandingPageMinimapButton
        if event == "GARRISON_BUILDING_ACTIVATABLE" then
            if (not forever or IsGarrisonLandingPageFeatured()) and name == C_Garrison.GetLandingPageGarrisonType() then
                GarrisonBuildingAlertSystem:AddAlert(id,name)
                button.MinimapLoopPulseAnim:Play()
            end
        elseif event == "GARRISON_TALENT_COMPLETE" and name then
            local talent = C_Garrison.GetCompleteTalent(id)
            local get = forever and C_Garrison.GetTalentInfo or C_Garrison.GetTalent
            GarrisonTalentAlertSystem:AddAlert(id,(get(talent)))
        elseif event == "GARRISON_MISSION_FINISHED" then
            if forever and not IsGarrisonLandingPageFeatured() then return end
            if not DoesFollowerMatchCurrentGarrisonType(id) then return end
            if select(2,GetInstanceInfo()) ~= "none" and not C_Garrison.IsOnGarrisonMap() then return end
            if UnitAffectingCombat("player") then return end
            local mission = _G[GarrisonFollowerOptions[id].missionFrame]
            if mission and mission:IsShown() then return end
            button.MinimapLoopPulseAnim:Play()
            local queue = id == ship and GarrisonShipMissionAlertSystem or GarrisonMissionAlertSystem
            queue:AddAlert((C_Garrison.GetBasicMissionInfo(name)))
        elseif event == "GARRISON_FOLLOWER_ADDED" then
            local info = C_Garrison.GetFollowerInfo(id)
            if kind == ship then GarrisonShipFollowerAlertSystem:AddAlert(id,name,class,texture,level,quality,upgraded,info)
            else GarrisonFollowerAlertSystem:AddAlert(id,name,level,quality,upgraded,info) end
        elseif event == "GARRISON_RANDOM_MISSION_ADDED" then
            GarrisonRandomMissionAlertSystem:AddAlert((C_Garrison.GetBasicMissionInfo(name)))
        end
    end
    local single = {
        NEW_PET_ADDED="NewPetAlertSystem", NEW_MOUNT_ADDED="NewMountAlertSystem",
        SHOW_LOOT_TOAST_LEGENDARY_LOOTED="LegendaryItemAlertSystem",
    }
    local all = {NEW_RECIPE_LEARNED="NewRecipeLearnedAlertSystem"}
    if forever then
        all.ENTITLEMENT_DELIVERED = "EntitlementDeliveredAlertSystem"
        all.RAF_ENTITLEMENT_DELIVERED = "RafRewardDeliveredAlertSystem"
        all.SKILL_LINE_SPECS_UNLOCKED = "SkillLineSpecsUnlockedAlertSystem"
        single.NEW_TOY_ADDED = "NewToyAlertSystem"
        single.NEW_WARBAND_SCENE_ADDED = "NewWarbandSceneAlertSystem"
        single.NEW_RUNEFORGE_POWER_ADDED = "NewRuneforgePowerAlertSystem"
        single.TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED = "NewCosmeticAlertFrameSystem"
        single.PERKS_ACTIVITY_COMPLETED = "MonthlyActivityAlertSystem"
        single.INITIATIVE_TASK_COMPLETED = "InitiativeTaskCompleteAlertFrameSystem"
    else
        all.STORE_PRODUCT_DELIVERED = "StorePurchaseAlertSystem"
        all.CHALLENGE_MODE_COMPLETED_REWARDS = "ChallengeModeAlertSystem"
    end
    function A:OnEvent(event,...)
        if not forever then AlertContainerMixin.OnEvent(self,event,...) end
        local a,b,c,d,e,_,g = ...
        if single[event] then _G[single[event]]:AddAlert(a)
        elseif all[event] then _G[all[event]]:AddAlert(...)
        elseif event == "ACHIEVEMENT_EARNED" or event == "CRITERIA_EARNED" then achievement(event=="CRITERIA_EARNED",...)
        elseif event == "LFG_COMPLETION_REWARD" then completion(self)
        elseif event == "SCENARIO_COMPLETED" then
            local name,_,_,_,bonus,done,_,xp,money,kind,area = C_Scenario.GetInfo()
            if kind == LE_SCENARIO_TYPE_LEGION_INVASION and a then
                InvasionAlertSystem:AddAlert(a,area or name,bonus and done,xp,money)
            end
        elseif event == "LOOT_ITEM_ROLL_WON" then LootAlertSystem:AddAlert(a,b,c,d,nil,nil,nil,nil,nil,e)
        elseif event == "SHOW_LOOT_TOAST" or event == "SHOW_RATED_PVP_REWARD_TOAST" or event == "SHOW_PVP_FACTION_LOOT_TOAST" then
            loot(event,...)
        elseif event == "SHOW_LOOT_TOAST_UPGRADE" then LootUpgradeAlertSystem:AddAlert(a,b,c,e,nil,nil,g)
        elseif event == "PET_BATTLE_CLOSE" then AchievementAlertSystem:CheckQueuedAlerts()
        elseif event:match("^GARRISON_") then garrison(event,...)
        elseif event == "AZERITE_EMPOWERED_ITEM_LOOTED" then LootAlertSystem:AddAlert(a,nil,nil,nil,nil,false)
        elseif event == "QUEST_TURNED_IN" or event == "QUEST_LOOT_RECEIVED" then
            local check = forever and C_QuestInfoSystem.GetQuestShouldToastCompletion or QuestUtils_IsQuestWorldQuest
            if event == "QUEST_TURNED_IN" then
                if check(a) then WorldQuestCompleteAlertSystem:AddAlert(self:BuildQuestData(a)) end
            else
                local icon = select(5,C_Item.GetItemInfoInstant(b))
                local queue = check(a) and WorldQuestCompleteAlertSystem or InvasionAlertSystem
                queue:AddCoalesceData(a,b,icon)
            end
        elseif forever and event == "PERKS_PROGRAM_CURRENCY_AWARDED" then
            local link = C_CurrencyInfo.GetCurrencyLink(Constants.CurrencyConsts.CURRENCY_ID_PERKS_PROGRAM_DISPLAY_INFO,a)
            LootAlertSystem:AddAlert(link,a,nil,nil,nil,true,false,LOOT_SOURCE_TRADING_POST,nil,nil,nil,true)
        elseif forever and event == "TRANSMOG_COLLECTION_SOURCE_ADDED" and PerksProgramFrame and PerksProgramFrame:IsShown() then
            NewCosmeticAlertFrameSystem:AddAlert(a)
        elseif forever and event == "REQUESTED_GUILD_RENAME_RESULT" then GuildRenameAlertSystem:CheckAddAlert(a,b) end
    end
    for key,fn in pairs(A) do
        if key == "OnEvent" and st.installedFrom["AlertFrameMixin.OnEvent"] == "blizzard-ui" then
            -- Source closures capture private alert queues instead of the live systems.
            AlertFrameMixin.OnEvent = fn
            st.installedFrom["AlertFrameMixin.OnEvent"] = "fake_alerts.lua"
        else install(AlertFrameMixin,"AlertFrameMixin",key,fn) end
        frame[key] = AlertFrameMixin[key]
    end
end

-- Blizzard_UIPanels_Game/Shared/GossipFrameShared.lua and Classic/Mainline/GossipFrame.lua.
-- The two quest button templates inherit the empty title hooks, even on Mainline.
do
    local function recurring(meta,frequency)
        local freq = Enum.QuestFrequency
        return not meta and (frequency == freq.Daily or frequency == freq.Weekly or frequency == freq.ResetByScheduler)
    end
    if forever and QuestUtil then
        -- Blizzard_FrameXMLUtil/Mainline/QuestUtils.lua. For a quest ID the classification
        -- supersedes explicit flags, while supplied completion and frequency take precedence.
        local U = {}
        function U.GetQuestIconOffer(legendary,freq,repeatable,campaign,calling,important,meta)
            if campaign then return "CampaignAvailableQuestIcon",true
            elseif legendary then return "legendaryavailablequesticon",true
            elseif calling then return "CampaignAvailableDailyQuestIcon",true
            elseif important then return "importantavailablequesticon",true
            elseif meta then return "Wrapperavailablequesticon",true
            elseif recurring(meta,freq) then return "Recurringavailablequesticon",true
            elseif repeatable then return "Interface/GossipFrame/DailyActiveQuestIcon",false end
            return "Interface/GossipFrame/AvailableQuestIcon",false
        end
        function U.GetQuestIconActive(complete,legendary,freq,repeatable,campaign,calling,important,meta)
            if complete then
                if campaign then return "CampaignActiveQuestIcon",true
                elseif calling then return "CampaignActiveDailyQuestIcon",true
                elseif recurring(meta,freq) then return "Recurringactivequesticon",true
                elseif legendary then return "legendaryactivequesticon",true
                elseif important then return "importantactivequesticon",true
                elseif meta then return "Wrapperactivequesticon",true end
                return "Interface/GossipFrame/ActiveQuestIcon",false
            end
            if campaign or calling then return "CampaignInProgressQuestIcon",true
            elseif recurring(meta,freq) then return "RepeatableInProgressquesticon",true
            elseif legendary then return "legendaryInProgressquesticon",true
            elseif important then return "importantInProgressquesticon",true
            elseif meta then return "WrapperInProgressquesticon",true end
            return "SideInProgressquesticon",true
        end
        local function look(id,complete,_,freq,_,_,_,info)
            local quest = QuestCache:Get(id)
            if quest then
                if complete == nil then complete = quest:IsComplete() end
                if freq == nil then freq = quest.frequency end
            end
            local c,k = C_QuestInfoSystem.GetQuestClassification(id,info),Enum.QuestClassification
            return complete,c==k.Legendary,freq,c==k.Recurring,c==k.Campaign,c==k.Calling,c==k.Important,c==k.Meta
        end
        function U.GetQuestIconOfferForQuestID(id,...)
            return QuestUtil.GetQuestIconOffer(select(2,look(id,false,...)))
        end
        function U.GetQuestIconActiveForQuestID(...)
            return QuestUtil.GetQuestIconActive(look(...))
        end
        local function apply(t,asset,atlas)
            if atlas then t:SetAtlas(asset,true)
            else t:SetSize(16,16); t:SetTexture(asset) end
        end
        for _,kind in ipairs({"Offer","Active"}) do
            for _,suffix in ipairs({"","ForQuestID"}) do
                local getter = "GetQuestIcon"..kind..suffix
                U["ApplyQuestIcon"..kind.."ToTexture"..suffix] = function(t,...) apply(t,QuestUtil[getter](...)) end
            end
        end
        for key,fn in pairs(U) do install(QuestUtil,"QuestUtil",key,fn) end
    end
    local function hook() end
    local title = {OnEnter=hook,OnLeave=hook}
    function title:Resize() self:SetHeight(math.max(self:GetTextHeight()+2,self.Icon:GetHeight())) end
    function title:SetTextAndResize(text) self:SetText(text); self:Resize() end
    local function update(self,id,text,ignored,trivial)
        self:SetFormattedText(ignored and IGNORED_QUEST_DISPLAY or trivial and TRIVIAL_QUEST_DISPLAY or NORMAL_QUEST_DISPLAY,text)
        local c = (ignored or trivial) and .5 or 1
        self.Icon:SetVertexColor(c,c,c)
        self:Resize()
    end
    local function setupQuest(self,q)
        self:SetID(q.questID)
        self:UpdateTitleForQuest(q.questID,q.title,q.isIgnored,q.isTrivial)
        self:Show()
    end
    local function bind(name,methods)
        local t = _G[name]
        if not t then return end
        for key,fn in pairs(methods) do
            if fn == hook then
                st.clientHooks = st.clientHooks or {}
                st.clientHooks[name.."."..key] = true
            end
            install(t,name,key,fn)
        end
    end
    bind("GossipSharedTitleButtonMixin",title)
    title.UpdateTitleForQuest = update
    bind("GossipSharedQuestButtonMixin",title)
    for _,kind in ipairs({"Active","Available"}) do
        local active = kind == "Active"
        title.OnClick = function(self) C_GossipInfo["Select"..kind.."Quest"](self:GetID()) end
        title.Setup = setupQuest
        local shared = "GossipShared"..kind.."QuestButtonMixin"
        bind(shared,title)
        title.Setup = function(self,q)
            if not forever then
                local icon = kind.."QuestIcon"
                if q.isLegendary then icon = kind.."LegendaryQuestIcon"
                elseif recurring(q.isMeta,q.frequency) then icon = active and "DailyActiveQuestIcon" or "DailyQuestIcon" end
                self.Icon:SetTexture("Interface\\GossipFrame\\"..icon)
            elseif active then
                QuestUtil.ApplyQuestIconActiveToTextureForQuestID(self.Icon,q.questID,q.isComplete,q.isLegendary,
                    q.frequency,q.isRepeatable,q.isImportant,q.isMeta,q.questInfoID)
            else
                QuestUtil.ApplyQuestIconOfferToTextureForQuestID(self.Icon,q.questID,q.isLegendary,
                    q.frequency,q.isRepeatable,q.isImportant,q.isMeta,q.questInfoID)
            end
            _G[shared].Setup(self,q)
        end
        bind("Gossip"..kind.."QuestButtonMixin",title)
    end
end

for key, fn in pairs(globals) do
    if (st.generated[key] and rawget(_G, key) == st.generated[key])
        or (setup.force[key] and st.installedFrom[key] == "blizzard-ui") then
        _G[key] = fn
        st.generated[key], st.installedFrom[key] = nil, "fake_alerts.lua"
        installed[#installed+1] = key
    end
end
