-- Forever Blizzard_AuraContainer. CTProbe measured the public methods on a Frame.
-- Model fixture-backed assignment and configuration, without secure partitions or painting.
local function enum(t, v, field)
    for _, value in pairs(t) do if value == v then return v end end
    error(field .. " must be valid.", 3)
end
local function check(v, kind, field)
    assert(type(v) == kind, field .. " must be a " .. kind .. ".")
    return v
end
local function limit(n)
    assert(type(n) == "number" and n >= 0 and (n == math.huge or n % 1 == 0), "maxFrameCount must be a non-negative integer or infinity.")
    return n
end
local function copy(t)
    local out = {}
    if t ~= nil then for k, v in pairs(check(t, "table", "options")) do out[k] = v end end
    return out
end
local flags = {"isFromPlayerOrPlayerPet", "isRoleAura", "isPriorityAura", "isStealable", "nameplateShowAll",
    "nameplateShowPersonal", "canApplyAura", "isBossAura", "isBossOrRoleAura"}
local function filters(t)
    local out = copy(t)
    for _, k in ipairs({"includeSpellIDs", "excludeSpellIDs", "includeDispelTypes", "excludeDispelTypes"}) do
        if out[k] ~= nil then out[k] = copy(check(out[k], "table", k)) end
    end
    for _, k in ipairs(flags) do if out[k] ~= nil then check(out[k], "boolean", k) end end
    if out.maxDuration ~= nil then assert(check(out.maxDuration, "number", "maxDuration") >= 0, "maxDuration must be non-negative.") end
    if out.processedAuraType ~= nil then
        enum(AuraUtil.AuraUpdateChangedType, out.processedAuraType, "processedAuraType")
        assert(out.processedAuraType ~= AuraUtil.AuraUpdateChangedType.None, "processedAuraType cannot be None.")
    end
    return out
end
local function layout(t)
    local out = copy(t)
    for _, k in ipairs({"elementSpacing", "lineSpacing", "groupSpacing", "groupLineSpacing", "layoutIndex", "elementWidth", "elementHeight"}) do
        if out[k] ~= nil then check(out[k], "number", k) end
    end
    if out.forceNewLine ~= nil then check(out.forceNewLine, "boolean", "forceNewLine") end
    assert((out.elementWidth or 0) >= 0 and (out.elementHeight or 0) >= 0, "element dimensions must be non-negative.")
    return out
end
local function matches(s, a, t)
    if t.includeSpellIDs or t.excludeSpellIDs then
        local identity = (a.spellId and C_Secrets.GetSpellAuraSecrecy(a.spellId) == Enum.SecrecyLevel.NeverSecret)
            or (a.isHelpful and UnitIsPlayerControlledOrGroupMember(s.unit))
            or (not not UnitCanAssist("player", s.unit, true, true) == a.isHelpful)
        if t.includeSpellIDs and not (identity and t.includeSpellIDs[a.spellId]) then return false end
        if t.excludeSpellIDs and identity and t.excludeSpellIDs[a.spellId] then return false end
    end
    if t.includeDispelTypes and not t.includeDispelTypes[a.dispelName] then return false end
    if t.excludeDispelTypes and t.excludeDispelTypes[a.dispelName] then return false end
    if t.maxDuration and (not a.duration or a.duration == 0 or a.duration > t.maxDuration) then return false end
    if t.processedAuraType then
        local p = s.process
        if not p or AuraUtil.ProcessAura(a, p.displayOnlyDispellableDebuffs, p.ignoreBuffs, p.ignoreDebuffs, p.ignoreDispelDebuffs) ~= t.processedAuraType then return false end
    end
    for _, k in ipairs(flags) do
        if t[k] ~= nil then
            local v = a[k]
            if k == "isRoleAura" then v = AuraUtil.IsRoleAura(a)
            elseif k == "isBossOrRoleAura" then v = a.isBossAura or AuraUtil.IsRoleAura(a)
            elseif k == "isPriorityAura" then v = AuraUtil.IsPriorityDebuff(a.spellId) end
            if v ~= t[k] then return false end
        end
    end
    return true
end
local function buttonIcon(button)
    local texture, icon
    function button:GetIcon() return texture, nil end
    function button:ClearIcon() texture = nil end
    function button:SetIcon(region)
        assert(region and region:IsObjectType("Texture"), "expected Texture")
        local parent = region:GetParent()
        while parent and parent ~= self do parent = parent:GetParent() end
        assert(parent, "texture must be a descendant of owner")
        texture = region
        texture:SetTexture(icon or QUESTION_MARK_ICON)
    end
    return function(aura)
        icon = aura and aura.icon
        if texture then texture:SetTexture(icon or QUESTION_MARK_ICON) end
        button:SetShown(aura ~= nil)
    end
end
-- Blizzard_CustomAuraButton.lua: an addon hands its regions to the button. The model keeps them; it writes no text, bar or
-- animation (gap W23).
local function elements(button)
    local kept = {}
    for _, name in ipairs({"ApplicationBar","ApplicationCount","DispelTypeText","DurationCooldown","DurationText","DurationBar",
        "SpellName","CasterName"}) do
        button["Set"..name] = function(_, element, options)
            assert(type(element) == "table", "Set"..name..": expected a region")
            kept[name] = {element, copy(options)}
        end
        button["Get"..name] = function() if kept[name] then return kept[name][1], copy(kept[name][2]) end end
        button["Clear"..name] = function() kept[name] = nil end
    end
    for name, plural in pairs({DispelTypeTexture="DispelTypeTextures", PandemicRegion="PandemicRegions",
        PandemicEnterAnimation="PandemicEnterAnimations", PandemicActiveAnimation="PandemicActiveAnimations",
        PandemicLeaveAnimation="PandemicLeaveAnimations", AuraAssignedAnimation="AuraAssignedAnimations",
        AuraShownAnimation="AuraShownAnimations"}) do
        local list = {}
        local function find(element) for i, row in ipairs(list) do if row[1] == element then return i end end end
        button["Add"..name] = function(_, element, options)
            assert(not find(element), "Display element has already been added.")
            list[#list+1] = {element, copy(options)}
        end
        button["Remove"..name] = function(_, element) local i = find(element); if i then table.remove(list, i) end end
        button["Clear"..plural] = function() for i = #list, 1, -1 do list[i] = nil end end
        if name == "DispelTypeTexture" then
            button.GetDispelTypeTextureCount = function() return #list end
            button.GetDispelTypeTexture = function(_, i) if list[i] then return list[i][1], copy(list[i][2]) end end
        end
    end
end
local function batch(f, row)
    for _ = 1, row.batch do
        local button = CreateFrame("AuraButton", nil, f, row.templates)
        button.kind = "Button"
        row.display[button] = buttonIcon(button)
        elements(button)
        if row.initializeFrame then securecallfunction(row.initializeFrame, button) end
        button:Hide()
        row.frames[#row.frames + 1] = button
        row.free[#row.free + 1] = button
    end
end
local comparators = {Default="DefaultAuraCompare", BigDefensive="BigDefensiveAuraCompare", UnitFrameDebuff="UnitFrameDebuffComparator",
    ImportantOnly="ImportantOnlyAuraCompare", Expiration="ExpirationAuraCompare", ExpirationOnly="ExpirationOnlyAuraCompare",
    Name="NameAuraCompare", NameOnly="NameOnlyAuraCompare", AuraInstanceIDOnly="AuraInstanceIDOnlyAuraCompare"}
local function comparator(row)
    local cmp = AuraUtil[comparators[row.sortName]]
    if row.sortDirection == AuraContainerSortDirection.Reverse then
        return function(a, b) return cmp(b, a) end
    end
    return cmp
end
local function candidates(s, row)
    local list = {}
    if s.enabled and row.enabled and s.unit and row.maxFrameCount > 0 then
        local i = 1
        while true do
            local a = C_UnitAuras.GetAuraDataByIndex(s.unit, i, row.filter)
            if not a then break end
            if matches(s, a, row.candidateFilters) then list[#list + 1] = a end
            i = i + 1
        end
        if #list > 1 and not row.group then table.sort(list, comparator(row)) end
    end
    return list
end
local function acquire(row)
    if #row.free == 0 then batch(row.parent, row) end
    return table.remove(row.free)
end
local function release(row, button)
    row.display[button](nil)
    row.free[#row.free + 1] = button
end
local function refreshGroup(s, row)
    local list = candidates(s, row)
    local group = row.group
    if group then
        group:ClearAuras()
        group:SetFilterString(row.filter)
        group:SetAuraComparator(comparator(row))
        group:SetMaxFrameCount(row.maxFrameCount)
        local auras = group:GetAuras()
        for _, aura in ipairs(list) do
            auras[aura.auraInstanceID] = aura
            group:MarkAuraInstanceChanged(aura.auraInstanceID)
        end
        row.manager:RefreshAuraGroup(group, s.unit)
        return
    end
    local keep = {}
    local n = math.min(#list, row.maxFrameCount)
    for i = 1, n do keep[list[i].auraInstanceID] = true end
    for id, button in pairs(row.active) do
        if not keep[id] then
            row.active[id] = nil
            release(row, button)
        end
    end
    for i = 1, n do
        local a = list[i]
        local button = row.active[a.auraInstanceID]
        if not button then
            button = acquire(row)
            row.active[a.auraInstanceID] = button
        end
        row.display[button](a)
    end
end
local function refresh(s)
    if not s.dirty then return end
    s.dirty = false
    for _, row in pairs(s.groups) do refreshGroup(s, row) end
    for _, row in pairs(s.slots) do row.display[row.frames[1]](candidates(s, row)[1]) end
    for key, row in pairs(s.enchants) do
        local info
        if s.enabled and row.enabled then
            info = C_PaperDollInfo.GetTemporaryEnchantmentInfo(16 + key)
            if info and row.hidePermanent and not info.hasExpirationTime then info = nil end
            if info then info.icon = GetInventoryItemTexture("player", 16 + key) end
        end
        row.display[row.frames[1]](info)
    end
end
local function setSort(row, method, direction, methods)
    enum(methods or AuraContainerSortMethod, method, "sortMethod")
    enum(AuraContainerSortDirection, direction, "sortDirection")
    row.sortMethod, row.sortDirection = method, direction
    if not methods then
        for name, id in pairs(AuraContainerSortMethod) do if id == method then row.sortName = name end end
    end
end
local function add(f, set, key, filter, options, kind, batchSize)
    local enchant = kind == "item enchantment"
    if enchant then enum(AuraContainerItemEnchantmentSlot, key, "itemEnchantmentSlot")
    else
        assert(type(key) == "string" and key ~= "", kind .. " key must be a non-empty string.")
        assert(AuraUtil.IsValidFilterString(filter))
    end
    assert(not set[key], kind .. " already exists with this key.")
    local opts = copy(options)
    local row = {enabled=true, frames={}, free={}, active={}, display={}, batch=batchSize, filter=filter, maxFrameCount=1}
    local names = {"CustomAuraButtonTemplate"}
    if opts.templateNames ~= nil then
        for _, name in ipairs(check(opts.templateNames, "table", "templateNames")) do names[#names+1] = check(name, "string", "templateName") end
    end
    row.templates = table.concat(names, ", ")
    if opts.initializeFrame ~= nil then row.initializeFrame = check(opts.initializeFrame, "function", "initializeFrame") end
    if enchant then
        if opts.hidePermanent ~= nil then row.hidePermanent = check(opts.hidePermanent, "boolean", "hidePermanent") end
    else
        row.candidateFilters = filters(opts.candidateFilters)
        local defaults = CustomAuraContainerGroupDefaultOptions
        setSort(row, opts.sortMethod == nil and defaults.sortMethod or opts.sortMethod,
            opts.sortDirection == nil and defaults.sortDirection or opts.sortDirection)
        if batchSize > 1 then
            row.layout = layout(opts.layout)
            row.maxFrameCount = limit(opts.maxFrameCount == nil and math.huge or opts.maxFrameCount)
        end
    end
    batch(f, row)
    set[key] = row
    return row.frames[1]
end
return function(f, stock)
    local s = {groups={}, slots={}, enchants={}, preview=true, policy=CustomAuraContainerAuraProcessingPolicy.None}
    f.kind = "Frame"
    local registered = {}
    local function listen(event, ...)
        if ... and rawget(f, "RegisterUnitEvent") then f:RegisterUnitEvent(event, ...)
        else f:RegisterEvent(event) end
        registered[event] = true
    end
    local function updateEvents()
        s.dirty = true
        for event in pairs(registered) do f:UnregisterEvent(event); registered[event] = nil end
        if not s.enabled or not f:IsVisible() then return end
        if s.process then
            for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_DISABLED",
                "PLAYER_REGEN_ENABLED", "PLAYER_SPECIALIZATION_CHANGED"}) do listen(event) end
        end
        for _, row in pairs(s.enchants) do
            if row.enabled then listen("WEAPON_ENCHANT_CHANGED"); listen("WEAPON_SLOT_CHANGED"); break end
        end
        if not s.unit then return end
        local any, identity
        for _, rows in ipairs({s.groups, s.slots}) do
            for _, row in pairs(rows) do
                if row.enabled then
                    any = true
                    identity = identity or row.candidateFilters.includeSpellIDs or row.candidateFilters.excludeSpellIDs
                end
            end
        end
        if any then listen("UNIT_AURA", s.unit) end
        if identity then
            listen("UNIT_FLAGS", "player", s.unit)
            listen("UNIT_FACTION", "player", s.unit)
        end
    end
    function f:IsEnabled() return s.enabled == true end
    function f:SetEnabled(v) s.enabled = v == true; updateEvents() end
    function f:GetUnit() return s.unit end
    function f:SetUnit(unit) s.unit = check(unit, "string", "unitToken"); updateEvents() end
    function f:IsEditModePreviewEnabled() return s.preview end
    function f:SetEditModePreviewEnabled(v) s.preview = v == true end
    function f:GetAuraProcessingPolicy() return s.policy end
    function f:SetAuraProcessingPolicy(policy, options)
        local policies = CustomAuraContainerAuraProcessingPolicy
        enum(policies, policy, "policy")
        local p
        if policy == policies.ProcessAura then
            p = copy(options)
            for k, v in pairs(CustomAuraContainerProcessAuraPolicyDefaultOptions) do
                if p[k] == nil then p[k] = v else check(p[k], "boolean", k) end
            end
        else assert(options == nil, "options must be nil for this aura processing policy.") end
        s.policy, s.process = policy, p
        updateEvents()
    end
    function f:ResetFlowLayoutOptions()
        s.flow = copy(CustomAuraContainerLayoutDefaults)
        s.flow.maximumLineSize = math.huge
    end
    f:ResetFlowLayoutOptions()
    function f:GetFlowLayoutAxis() return s.flow.axis end
    function f:SetFlowLayoutAxis(v) s.flow.axis = enum(AnchorUtil.FlowLayoutAxis, v, "layoutAxis") end
    function f:GetFlowLayoutAnchorPoint() return s.flow.anchorPoint end
    function f:SetFlowLayoutAnchorPoint(v) s.flow.anchorPoint = check(v, "string", "anchorPoint") end
    function f:GetFlowLayoutMaximumLineSize() return s.flow.maximumLineSize end
    function f:SetFlowLayoutMaximumLineSize(v) s.flow.maximumLineSize = v == nil and math.huge or check(v, "number", "maximumLineSize") end
    function f:GetFlowLayoutGrowthDirection() return s.flow.horizontalGrowthDirection, s.flow.verticalGrowthDirection end
    function f:SetFlowLayoutGrowthDirection(x, y)
        s.flow.horizontalGrowthDirection, s.flow.verticalGrowthDirection =
            enum(AnchorUtil.FlowDirection, x, "horizontalDirection"), enum(AnchorUtil.FlowDirection, y, "verticalDirection")
    end
    function f:GetFlowLayoutPadding() return s.flow.paddingLeft, s.flow.paddingRight, s.flow.paddingTop, s.flow.paddingBottom end
    function f:SetFlowLayoutPadding(l, r, t, b)
        s.flow.paddingLeft, s.flow.paddingRight, s.flow.paddingTop, s.flow.paddingBottom =
            check(l, "number", "left"), check(r, "number", "right"), check(t, "number", "top"), check(b, "number", "bottom")
    end
    function f:HasAuraGroup(key) return s.groups[key] ~= nil end
    function f:GetAuraGroupFrameCount(key) return s.groups[key] and #s.groups[key].frames or 0 end
    function f:AddAuraGroup(k, filter, options)
        add(self, s.groups, k, filter, options, "aura group", 10)
        local row = s.groups[k]
        row.parent = self
        if stock then
            row.AcquireFrame, row.ReleaseFrame = acquire, release
            local function display(_, _, button, _, aura) row.display[button](aura) end
            row.manager = stock.CreateAuraGroupManager({InitializeAuraGroupFrame=display, UpdateAuraGroupFrame=display})
            row.group = stock.CreateAuraGroup({filterString=filter, frameProvider=row})
        end
        updateEvents()
    end
    function f:AddAuraSlot(k, filter, options)
        local button = add(self, s.slots, k, filter, options, "aura slot", 1)
        updateEvents()
        return button
    end
    function f:AddItemEnchantment(k, options)
        local button = add(self, s.enchants, k, nil, options, "item enchantment", 1)
        updateEvents()
        return button
    end
    for name, rows in pairs({AuraGroup=s.groups, AuraSlot=s.slots, ItemEnchantment=s.enchants}) do
        local function get(k) return assert(rows[k], name .. " was not found with this key.") end
        f["Get"..name.."Frame"] = function(_, k, i)
            if rows[k] then
                if name == "AuraGroup" then return rows[k].frames[i] end
                return rows[k].frames[1]
            end
            return nil
        end
        f["Is"..name.."Enabled"] = function(_, k) return get(k).enabled end
        f["Set"..name.."Enabled"] = function(_, k, v) get(k).enabled = check(v, "boolean", "enabled"); updateEvents() end
        if rows ~= s.enchants then
            f["Set"..name.."FilterString"] = function(_, k, v)
                assert(AuraUtil.IsValidFilterString(v))
                get(k).filter, s.dirty = v, true
            end
            f["Set"..name.."CandidateFilters"] = function(_, k, v) get(k).candidateFilters = filters(v); updateEvents() end
            f["Set"..name.."SortMethod"] = function(_, k, method, direction) setSort(get(k), method, direction); s.dirty = true end
        end
    end
    function f:SetAuraGroupMaxFrameCount(k, v) assert(s.groups[k], "aura group not found").maxFrameCount, s.dirty = limit(v), true end
    function f:SetAuraGroupLayout(k, v) assert(s.groups[k], "aura group not found").layout = layout(v) end
    function f:SetItemEnchantmentSortMethod(method, direction) setSort(s, method, direction, AuraContainerItemEnchantmentSortMethod) end
    function f:SetItemEnchantmentLayout(v)
        local o = layout(v)
        if o.placement ~= nil then enum(CustomAuraContainerItemEnchantmentPlacement, o.placement, "placement") end
        s.enchantLayout = o
    end
    function f:ResetItemEnchantmentLayout() s.enchantLayout = nil end
    f:SetScript("OnUpdate", function() refresh(s) end)
    f:HookScript("OnEvent", function(_, event, unit)
        if event ~= "UNIT_AURA" or unit == s.unit then s.dirty = true end
    end)
    f:RegisterEvent("AURA_DATA_PROVIDER_SWITCH")
    f:HookScript("OnShow", updateEvents)
    f:HookScript("OnHide", updateEvents)
end
