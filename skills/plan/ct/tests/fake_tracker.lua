-- Level 9 Forever. Blizzard_ObjectiveTracker/Blizzard_ObjectiveTrackerManager.lua.
local st, installed, era = ...
if era or not ObjectiveTrackerManager then return end
local function bind(target, key, path, fn, replaceSource)
    local current = rawget(target, key)
    if not (current and (current == st.generated[path] or replaceSource and st.installedFrom[path] == "blizzard-ui")) then return end
    target[key] = fn
    installed[#installed+1] = path
    st.generated[path], st.installedFrom[path] = nil, "fake_tracker.lua"
end
local function global(name, fn, replaceSource) bind(_G, name, name, fn, replaceSource) end

local methods, manager = {}, ObjectiveTrackerManager
function methods:AssignModulesOrder(modules)
    for index, module in ipairs(modules) do module.uiOrder = index end
end
function methods:AddContainer(container)
    self.containers[container] = true
    container:OnAdded(self.backgroundAlpha)
end
function methods:HasAnyModules()
    for c in pairs(self.containers) do if c:HasAnyModules() then return true end end
    return false
end
function methods:UpdateAll()
    for c in pairs(self.containers) do c:Update() end
end
function methods:UpdateModule(module)
    if self:GetContainerForModule(module) then module:MarkDirty() end
end
function methods:GetContainerForModule(module) return self.moduleToContainerMap[module] end
function methods:SetModuleContainer(module, container)
    if not self.containers[container] then return end
    local old = self:GetContainerForModule(module)
    if old then old:RemoveModule(module) end
    self.moduleToContainerMap[module] = container
    container:AddModule(module)
end
function methods:AcquireFrame(parent, template)
    local kind = self.templateTypes[template]
    if not kind then
        local info = C_XMLUtil.GetTemplateInfo(template)
        kind = info and info.type or "Frame"
        self.templateTypes[template] = kind
    end
    local frame, fresh = self.poolCollection:GetOrCreatePool(kind, parent, template):Acquire(template)
    if fresh then frame.template = template end
    return frame, fresh
end
function methods:ReleaseFrame(frame) self.poolCollection:Release(frame) end
function methods:SetOpacity(opacity)
    self.backgroundAlpha = (opacity or 0) / 100
    for c in pairs(self.containers) do c:SetBackgroundAlpha(self.backgroundAlpha) end
end
function methods:SetTextSize(size)
    if size < 12 or size > 20 then return end
    ObjectiveTrackerLineFont:SetFontObject("ObjectiveTrackerFont"..size)
    ObjectiveTrackerHeaderFont:SetFontObject("ObjectiveTrackerFont"..(size+2))
    self:UpdateAll()
end
function methods:ShowRewardsToast(rewards, module, block, header, callback)
    if not rewards or #rewards == 0 then return end
    self.rewardsToastPool = self.rewardsToastPool or CreateFramePool("Frame", UIParent, "ObjectiveTrackerRewardsToastTemplate")
    local toast = self.rewardsToastPool:Acquire()
    toast.block = block
    toast:SetFrameLevel(1000 + self.rewardsToastPool:GetNumActive() * 10)
    toast:ShowRewards(rewards, module, block, header, callback)
end
function methods:HideRewardsToast(toast) self.rewardsToastPool:Release(toast) end
function methods:HasRewardsToastForBlock(block)
    if self.rewardsToastPool then
        for toast in self.rewardsToastPool:EnumerateActive() do if toast.block == block then return true end end
    end
    return false
end
function methods:UpdatePOIEnabled(enabled)
    self.questPOIEnabled = enabled
    for module in pairs(self.questPOIEnabledModules) do module:MarkDirty() end
end
function methods:OnVariablesLoaded() self:UpdatePOIEnabled(GetCVarBool("questPOI")) end
function methods:OnCVarChanged(key, value)
    if key == "questPOI" then self:UpdatePOIEnabled(value == "1") end
end
function methods:CanShowPOIs(module)
    if self.questPOIEnabled == nil then
        self.questPOIEnabled = GetCVarBool("questPOI")
        self.questPOIEnabledModules = {}
        EventRegistry:RegisterFrameEventAndCallback("VARIABLES_LOADED", self.OnVariablesLoaded, self)
        -- CVarCallbackRegistry is a census object. Listen for the live CVar event.
        EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE", self.OnCVarChanged, self)
    end
    self.questPOIEnabledModules[module] = true
    return self.questPOIEnabled
end
function methods:EnumerateActiveBlocksByTag(tag, callback)
    local function visit(module)
        if module:MatchesTag(tag) then module:EnumerateActiveBlocks(callback) end
    end
    for c in pairs(self.containers) do c:ForEachModule(visit) end
end
local ordered = { ScenarioObjectiveTracker, UIWidgetObjectiveTracker, CampaignQuestObjectiveTracker,
    QuestObjectiveTracker, AdventureObjectiveTracker, AchievementObjectiveTracker, MonthlyActivitiesObjectiveTracker,
    InitiativeTasksObjectiveTracker, ProfessionsRecipeTracker, BonusObjectiveTracker, WorldQuestObjectiveTracker }
function methods:Init()
    self:AddContainer(ObjectiveTrackerFrame)
    if self.canAddModules then
        self:AssignModulesOrder(ordered)
        for _, module in ipairs(ordered) do self:SetModuleContainer(module, ObjectiveTrackerFrame) end
    end
    self:UpdateAll()
end
function methods:RemoveAllModules()
    for c in pairs(self.containers) do c:RemoveAllModules() end
    self:UpdateAll()
end
function methods:SetCanAddModules(canAdd) self.canAddModules = canAdd end
for key, fn in pairs(methods) do
    bind(manager, key, "ObjectiveTrackerManager."..key, fn, key == "CanShowPOIs")
end
manager.containers, manager.moduleToContainerMap = {}, {}
manager.canAddModules, manager.backgroundAlpha = true, 0
manager.questPOIEnabled, manager.questPOIEnabledModules = nil, {}
if manager.AcquireFrame == methods.AcquireFrame then
    local private = manager.poolCollection and manager.poolCollection.private
    manager.poolCollection, manager.templateTypes = CreateFramePoolCollection(), {}
    manager.poolCollection.private = private
end

-- The census captures the tracker frames without their live module list or
-- container callbacks. Keep those bindings local to the built-in instances.
local main = ObjectiveTrackerFrame
main.modules = {}
function main:SetBackgroundAlpha(alpha) self.NineSlice:SetAlpha(alpha) end
function main:OnAdded(alpha)
    self.init = true
    self:SetBackgroundAlpha(alpha)
end
function main:HasAnyModules() return #self.modules > 0 end
function main:AddModule(module)
    for _, existing in ipairs(self.modules) do if module == existing then return end end
    table.insert(self.modules, module)
    self.needsSorting = true
    module:SetContainer(self)
    self:MarkDirty()
end
function main:RemoveModule(module)
    for i, existing in ipairs(self.modules) do
        if module == existing then
            table.remove(self.modules, i)
            self.needsSorting = true
            self:MarkDirty()
            break
        end
    end
end
function main:MarkDirty() self.isDirty = true end
function main:RemoveAllModules()
    self.modules = {}
    self:MarkDirty()
end
function main:IsCollapsed() return self.isCollapsed end
function main:ForEachModule(fn) for _, m in ipairs(self.modules) do fn(m) end end
function main:Update()
    if self.needsSorting then
        table.sort(self.modules, function(a,b) return a.uiOrder < b.uiOrder end)
        self.needsSorting = false
    end
    local available = self:GetHeight() - (self.topModulePadding or 38)
    for _, m in ipairs(self.modules) do
        if type(rawget(m, "Update")) == "function" then
            local height, truncated = m:Update(available)
            available = truncated and 0 or available - (height or 0)
        end
    end
end
for _, module in ipairs(ordered) do
    function module:SetContainer(container)
        self.parentContainer = container
        self:SetParent(container)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT")
    end
    function module:MarkDirty()
        if self.parentContainer then
            self.isDirty = true
            self.parentContainer:MarkDirty()
        end
    end
    function module:MatchesTag(tag) return self.tag == tag end
    function module:EnumerateActiveBlocks(callback)
        for _, blocks in pairs(self.usedBlocks or {}) do
            for _, block in pairs(blocks) do callback(block) end
        end
    end
end

-- The source loader isolates XML login handlers. Subscribe the bound model
-- through the public registry without invoking a partial source's EventUtil.
local pending = { PLAYER_ENTERING_WORLD = true, VARIABLES_LOADED = true }
for event in pairs(pending) do
    EventRegistry:RegisterFrameEventAndCallback(event, function()
        EventRegistry:UnregisterFrameEventAndCallback(event, pending)
        pending[event] = nil
        if not next(pending) then manager:Init() end
    end, pending)
end

-- ObjectiveTrackerRewardsToastMixin in Blizzard_ObjectiveTracker.
local toast = {}
function toast:OnLoad()
    self.framePool = CreateFramePool("Frame", self, "ObjectiveTrackerRewardFrameTemplate")
    self.Anim:SetScript("OnFinished", function() self:OnAnimateRewardsDone() end)
end
function toast:OnAnimateRewardsDone()
    if self.callback then self.callback(); self.callback = nil end
    manager:HideRewardsToast(self)
end
function toast:ShowRewards(rewards, module, block, header, callback)
    self.Header:SetText(header or REWARDS)
    self.callback = callback
    self.framePool:ReleaseAll()
    local previous
    for _, reward in ipairs(rewards) do
        local row = self.framePool:Acquire()
        row:SetPoint("TOPLEFT", previous or self.RewardsTop, "BOTTOMLEFT", previous and 0 or 25, previous and -4 or 0)
        row.Count:SetShown(reward.count > 1)
        if reward.count > 1 then row.Count:SetText(reward.count) end
        row.Label:SetFontObject(reward.font)
        row.Label:SetText(reward.label)
        row.ItemIcon:SetTexture(reward.texture)
        if reward.overlay then row.ItemOverlay:SetTexture(reward.overlay) end
        row.ItemOverlay:SetShown(reward.overlay ~= nil)
        row:Show()
        row.Anim:Restart()
        previous = row
    end
    self:ClearAllPoints()
    local parent = manager:GetContainerForModule(module)
    if parent:IsCollapsed() then self:SetPoint("TOPRIGHT", parent, "TOPLEFT", 20, 0)
    elseif block then self:SetPoint("TOPRIGHT", block, "TOPLEFT", 10, -4)
    elseif module:HasContents() then
        if module:IsCollapsed() then self:SetPoint("TOPRIGHT", module.Header, "TOPLEFT")
        else self:SetPoint("TOPRIGHT", module:GetLastBlock(), "BOTTOMLEFT") end
    else self:SetPoint("TOPRIGHT", parent, "BOTTOMLEFT", 20, 16) end
    self:Show()
    local height = 12 + #rewards * 36
    self.Anim.RewardsBottomAnim:SetOffset(0, -height)
    self.Anim.RewardsShadowAnim:SetScaleTo(.8, height/16)
    self.Anim:Play()
    PlaySound(SOUNDKIT.UI_BONUS_EVENT_SYSTEM_VIGNETTES)
end
for key, fn in pairs(toast) do bind(ObjectiveTrackerRewardsToastMixin, key, "ObjectiveTrackerRewardsToastMixin."..key, fn) end

-- Blizzard_FrameXML/PVPHonorSystem.lua and Blizzard_LFGUtil/Mainline/PVPHelper.lua.
global("IsWatchingHonorAsXP", function() return GetCVarBool("showHonorAsExperience") end)
global("PVPHelper_QueueNeedsRoles", function(queue, rated) return queue == "BATTLEGROUND" and not rated end)
global("PVPReadyDialog_Display", function(d, index, name, rated, queue, gameType, role)
    PVPReadyDialog.activeIndex = index
    local roles = PVPHelper_QueueNeedsRoles(queue, rated)
    d.roleDescription:SetShown(roles)
    d.roleLabel:SetShown(roles)
    d.roleIcon:SetShown(roles)
    if roles then
        d.roleIcon.texture:SetAtlas(GetIconForRole(role, false), false)
        d.roleLabel:SetText(_G[role])
    end
    local arena = queue == "ARENA" or queue == "ARENASKIRMISH"
    local label, texture, top, bottom, leave = BATTLEGROUND_IS_READY, nil, 0, 1, true
    if queue == "WARGAME" or (queue == "BATTLEGROUND" and rated) then
        texture, bottom = "Interface\\PVPFrame\\PvpBg-AlteracValley-ToastBG", 102/128
        leave = queue == "WARGAME"
        label = leave and WARGAME_IS_READY or RATED_BATTLEGROUND_IS_READY
    elseif queue == "BATTLEGROUND" then
        texture = "Interface\\LFGFrame\\UI-PVP-BACKGROUND-"..(UnitFactionGroup("player") or "Alliance")
    elseif arena then
        texture, top, bottom = "Interface\\PVPFrame\\PvpBg-NagrandArena-ToastBG", 25/128, 91/128
        label, leave = ARENA_IS_READY, false
    elseif queue == "BRAWLSHUFFLE" or queue == "RATEDSHUFFLE" then
        texture, leave = "Interface\\LFGFrame\\UI-LFG-BACKGROUND-RANDOMDUNGEON", false
    elseif queue == "BRAWLSOLORBG" or queue == "RATEDSOLORBG" then
        texture, leave = "Interface\\PVPFrame\\PvpBg-TwinPeaks-ToastBG", false
    end
    if texture then
        d.background:SetTexCoord(0, 1, top, bottom)
        d.background:SetTexture(texture)
    end
    d.label:SetText(label)
    d.leaveButton:SetShown(leave)
    d.enterButton:ClearAllPoints()
    d.enterButton:SetPoint(leave and "BOTTOMRIGHT" or "BOTTOM", d, "BOTTOM", leave and -7 or 0, 25)
    d.instanceInfo:SetShown(not arena)
    d.instanceInfo.name:SetText(name)
    d.instanceInfo.statusText:SetText(gameType)
    d:SetHeight(150 + (roles and 20 or 0) + (arena and 0 or 40))
    PlaySound(SOUNDKIT.PVP_THROUGH_QUEUE)
    StaticPopupSpecial_Show(d)
    FlashClientIcon()
    if InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:HandlePopupShown(d) end
end)

-- Blizzard_EditMode/{Shared,Camelot}/EditModeUtil.lua. The captured bars have
-- no anchors until a layout is applied, so ignore bars with no first point.
local function barExtent(bars, horizontal)
    for _, bar in ipairs(bars) do
        if bar:IsVisible() and (not bar.IsInitialized or bar:IsInitialized())
            and (not bar.IsInDefaultPosition or bar:IsInDefaultPosition()) then
            local _, _, _, x, y = bar:GetPoint(1)
            local offset = horizontal and x or y
            if offset then return math.abs(offset) + (horizontal and bar:GetWidth() or bar:GetHeight()) end
        end
    end
    return 0
end
local edit = {}
function edit.GetBottomActionBarHierarchy() return { OverrideActionBar, MultiBarBottomLeft, MicroMenuContainer } end
function edit:GetBottomActionBarHeight() return barExtent(self:GetBottomActionBarHierarchy(), false) end
function edit:GetRightActionBarWidth() return barExtent({ MultiBarLeft, MultiBarRight }, true) end
function edit:GetRightContainerAnchor()
    return AnchorUtil.CreateAnchor("TOPRIGHT", UIParent, "TOPRIGHT", -self:GetRightActionBarWidth()-5, RIGHT_CONTAINER_OFFSET_Y)
end
for key, fn in pairs(edit) do bind(EditModeUtil, key, "EditModeUtil."..key, fn, key ~= "GetBottomActionBarHierarchy") end
global("GetBottomManagedFrameContainer", function() return BottomManagedFrameContainer end)
global("GetRightManagedFrameContainer", function() return RightManagedFrameContainer end)

-- UIParentPanelManager.lua dispatches through a private secure delegate. Model
-- the layout in Mainline/UIParentPanelManagerOverrides.lua using public frames.
local function layoutIfPresent(frame)
    -- Census frames guess a child when an optional mixin method is absent. (gap W13)
    local methods=(getmetatable(frame) or {}).__index
    local fn=rawget(frame,"Layout")
    if fn==nil then
        if type(methods)=="table" then fn=rawget(methods,"Layout") or st.frames.meta8.frame and rawget(st.frames.meta8.frame.__index,"Layout")
        elseif type(methods)=="function" then fn=methods(frame,"Layout") end
    end
    if type(fn)=="function" then fn(frame) end
end
local function layout(container)
    local nested = container.BottomManagedLayoutContainer
    layoutIfPresent(container)
    layoutIfPresent(nested)
    return nested
end
global("ManageFramePositions", function()
    if MainActionBar and MicroButtonAndBagsBar and not MainActionBar:IsUserPlaced() and not MicroButtonAndBagsBar:IsUserPlaced() then
        local width = MainActionBar:GetWidth() + MicroButtonAndBagsBar:GetWidth()
        local screen = UIParent:GetWidth()
        MainActionBar:SetScale(width > screen and screen / width or 1)
    end
    local extra = C_GameRules.GetGameRuleAsFloat(Enum.GameRule.CustomActionbarOverlayHeightOffset)
    local height = EditModeUtil:GetBottomActionBarHeight() + extra
    local bottom = GetBottomManagedFrameContainer()
    bottom.fixedWidth = 573
    bottom:ClearAllPoints()
    bottom:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, height > 0 and height + BOTTOM_FRAME_CONTAINER_MARGIN or MAIN_ACTION_BAR_OFFSET_Y)
    local nested = layout(bottom)
    nested:SetShown(nested:GetWidth() > 0 and nested:GetHeight() > 0)
    local anchor = EditModeUtil:GetRightContainerAnchor()
    if anchor then
        local right = GetRightManagedFrameContainer()
        right.fixedHeight = UIParent:GetHeight() - MinimapCluster:GetHeight() - 100
        anchor:SetPoint(right, true)
        layout(right)
    end
    if main:IsShown() and type(main.UpdateHeight) == "function" then main:UpdateHeight() end
    if ContainerFrame then UpdateContainerFrameAnchors() end
end, true)
