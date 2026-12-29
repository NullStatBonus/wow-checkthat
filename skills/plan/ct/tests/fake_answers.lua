-- Offline level 9: how the game answers an unknown ID, an absent unit and a missing argument (#1132). return function(st, client).
-- It runs last, after the models, the stored readings and the recordings.
-- Each rule comes from the Era readings in tools/clients/measured-values.json. The Forever readings and every later build test it:
-- tools/compare_readings.py hides the readings and asks our models again. A rule changes only an answer of nothing. A fixture, a recording
-- and a model that knows the ID keep theirs.

-- Names after "era:" have no Forever reading, so the rule holds for Era only.
-- The game returns no value at all. One nil is a different answer: select("#", ...) sees it.
local NONE = [[
C_CVar.GetCVarInfo C_EncounterJournal.GetSectionInfo C_Item.GetItemSpell C_Map.GetMapArtLayers C_MapExplorationInfo.GetExploredMapTextures
C_Spell.GetSpellName C_XMLUtil.GetTemplateInfo GetQuestLink
era: GetAchievementCriteriaInfo GetDetailedItemLevelInfo GetSpecializationInfoByID IsQuestWatched
]]
-- Of those, an empty text or list stands for nothing too: no model answers them, only an idle recording or default.
local IDLE = { ["C_Item.GetItemSpell"] = true, ["C_Map.GetMapArtLayers"] = true, ["C_MapExplorationInfo.GetExploredMapTextures"] = true }
-- Text of a spell: empty for a spell without the text, nothing for an ID that is no spell.
local SPELL_TEXT = { "C_Spell.GetSpellDescription", "C_Spell.GetSpellSubtext", "GetSpellSubtext" }
return function(st, client)
    st.answerRules = {} -- tools/compare_readings.lua holds these to the readings like any model
    -- The game answers these values instead of nothing.
    --   idle  also instead of a recording's empty text
    --   bare  also for a call without arguments
    --   need  only for a call with that many arguments
    --   slot  and only with a number as the first and the second one
    local VALUES = {
        ["C_CooldownViewer.IsCooldownViewerAvailable"] = { true, "", n = 2, bare = true },
        ["C_Item.GetItemIDForItemInfo"] = { 0, n = 1 },
        ["C_Item.GetItemIconByID"] = { 134400, n = 1 },
        ["C_Item.GetItemSetInfo"] = { nil, n = 1, idle = true },
        ["C_Scenario.GetStepInfo"] = { nil, nil, 0, false, false, false, false, 0, nil, nil, nil, nil, n = 12, bare = true },
        ["C_Spell.GetSchoolString"] = { "Unknown", n = 1 },
        ["C_Item.GetItemLinkByGUID"] = { nil, n = 1, client = "forever" },
        ["C_Spell.GetOverrideSpell"] = { 0, n = 1, client = "forever" },
        GetAchievementNumCriteria = { 0, n = 1, client = "forever" },
        GetAvailableQuestInfo = client == "era" and { true, 1, false, false, n = 4 } or { false, 0, false, false, 0, false, false, 0, n = 8 },
        GetCraftInfo = { nil, nil, nil, 0, nil, 0, 0, n = 7, client = "era" },
        GetItemIcon = { 134400, n = 1, client = "era" },
        GetSpellCount = { 0, n = 1, client = "era" },
        GetSpellTabInfo = { nil, nil, 0, 0, false, false, false, nil, n = 8, client = "era" },
        GetSpellTexture = { nil, nil, n = 2, client = "era" },
        GetTalentTabInfo = { 0, nil, nil, nil, 0, nil, 0, true, n = 8, client = "era" },
        GetText = { "", n = 1 },
        GetTradeSkillInfo = { nil, nil, 0, nil, nil, 0, 0, false, 0, 0, 0, n = 11, client = "era" },
        HasLFGRestrictions = { false, n = 1, bare = true },
        IsItemInRange = { nil, n = 1, need = 2, client = "era" },
        IsPassiveSpell = { false, n = 1, client = "era" },
        IsSpellInRange = { nil, n = 1, need = 2, slot = true, client = "era" },
        UnitClassification = { "normal", n = 1, bare = true },
        UnitDefense = { 0, 0, n = 2, client = "era" },
    }
    local function pack(...) return { n = select("#", ...), ... } end
    -- A typed default is no answer of a model: empty text, 0, false or an empty table there means nothing too.
    local function answered(got, typed)
        for i = 1, got.n do
            local v = got[i]
            if v ~= nil and not (typed and (v == "" or v == 0 or v == false or type(v) == "table" and next(v) == nil)) then return true end
        end
    end
    -- The function to wrap, where it stands, and whether only a default answers it now.
    local function find(path)
        local space, name = path:match("^([^.]+)%.(.+)$")
        local holder = space and rawget(_G, space) or not space and _G
        local before = holder and rawget(holder, name or path)
        if type(before) ~= "function" then return end
        local from = tostring(st.installedFrom[path])
        local default = from == "nil" or from:find("^fake_typed") ~= nil or from:find("(nothing)", 1, true) ~= nil
        st.answerRules[path] = true
        return before, holder, name or path, default
    end
    -- make(before) builds the rule. The model runs once for each call, because it also reports what it answered.
    -- An exact stored reading keeps its answer, also when it is nothing. An error names the addon's line, not this file.
    local function install(path, before, holder, name, make)
        local hit, exact
        local rule = make(function(...)
            local got = pack(before(...))
            if hit then exact = got end
            return unpack(got, 1, got.n)
        end)
        holder[name] = function(...)
            local outer = st.onMeasured
            hit, exact = false, nil
            st.onMeasured = function(read, match, ...)
                if read == path and match == "exact" then hit = true end
                if outer then return outer(read, match, ...) end
            end
            local got = pack(pcall(rule, ...))
            st.onMeasured = outer
            if not got[1] then
                local text, own = tostring(got[2]):gsub("^[^:]*fake_answers%.lua:%d+: ", "")
                if own > 0 then error(text, 2) end
                error(got[2], 0)
            end
            if exact then return unpack(exact, 1, exact.n) end
            return unpack(got, 2, got.n)
        end
    end
    local function wrap(path, rule)
        if rule and rule.client and rule.client ~= client then return end
        local before, holder, name, default = find(path)
        if not before then return end
        local typed = default or rule and rule.idle or not rule and IDLE[path]
        install(path, before, holder, name, function(model) return function(...)
            local got = pack(model(...))
            if answered(got, typed) then return unpack(got, 1, got.n) end
            local count = select("#", ...)
            if not rule or count == 0 and not rule.bare or count < (rule.need or 0) or rule.slot and not (type((...)) == "number" and type((select(2, ...))) == "number") then return end
            return unpack(rule, 1, rule.n)
        end end)
    end
    local function replace(path, make)
        local before, holder, name = find(path)
        if before then install(path, before, holder, name, make) end
    end
    for path in (client == "era" and NONE:gsub("era:", "") or NONE:gsub("era:.*", "")):gmatch("%S+") do wrap(path) end
    for _, path in ipairs(SPELL_TEXT) do
        replace(path, function(before)
            return function(id, ...)
                if id == nil then return end
                local text = before(id, ...)
                if text and text ~= "" or _G.C_Spell.DoesSpellExist(id) then return text or "" end
                if path == "GetSpellSubtext" then return nil end
            end
        end)
    end
    -- A text that is no unit token at all differs from a token without a unit.
    local TOKENS = { player = true, pet = true, target = true, focus = true, mouseover = true, npc = true, vehicle = true, none = true, softenemy = true,
        softfriend = true, softinteract = true, anyenemy = true, anyfriend = true, anyinteract = true, questnpc = true, cursor = true }
    local function token(unit)
        unit = type(unit) == "string" and unit:lower() or ""
        while unit ~= "target" and unit:find(".target$") do unit = unit:sub(1, -7) end
        return TOKENS[unit] or unit:find("^%a+%d+$") ~= nil or _G.UnitExists(unit) or unit:find("-", 1, true) ~= nil
    end
    replace("UnitGroupRolesAssigned", function(before)
        return function(unit, ...) if token(unit) then return before(unit, ...) end; return "DAMAGER" end
    end)
    if client == "era" then
        replace("UnitInRange", function(before)
            return function(unit, ...) if token(unit) then return before(unit, ...) end; return false, true end
        end)
    end
    local function withoutSlot(before)
        return function(unit, ...)
            local got = pack(before(unit, ...))
            if select("#", ...) == 0 and got[1] == nil then return end
            return unpack(got, 1, got.n)
        end
    end
    replace("GetInventoryItemLink", withoutSlot)
    replace("GetBindingFromClick", function(before) -- nil for a key without a binding
        return function(...) local command = before(...); if command ~= "" then return command end; return nil end
    end)
    replace("C_GameRules.GetGameRuleAsFrameStrata", function(before)
        return function(...) local strata = before(...); if strata ~= "UNKNOWN" then return strata end; return nil end
    end)
    if client == "forever" then
        wrap("C_SpellBook.GetSpellBookItemType")
        replace("GetInventoryItemID", function(before)
            return function(unit, ...)
                local got = pack(before(unit, ...))
                if select("#", ...) > 0 or unit ~= "player" and unit ~= "target" then return unpack(got, 1, got.n) end
                if unit == "player" then return 0 end
            end
        end)
    end
    replace("UnitStat", function(before)
        return function(unit, ...) if token(unit) and _G.UnitExists(unit) then return before(unit, ...) end; return 0, 0, 0, 0 end
    end)
    if client == "era" then
        replace("GetInventoryItemID", withoutSlot)
        replace("C_Spell.IsSpellUsable", function(before) -- the same answer as IsUsableSpell
            return function(spell, ...)
                local usable, noMana = before(spell, ...)
                if usable or noMana or spell == nil then return usable, noMana end
                return _G.IsUsableSpell(spell)
            end
        end)
        replace("C_CreatureInfo.GetClassInfo", function(before) return function(id, ...) if id == 0 then return nil end; return before(id, ...) end end)
        replace("GetClassInfo", function(before) return function(id, ...) return before(id == 0 and 1 or id, ...) end end)
    end
    -- Rage counts in tenths. Only the types 0, 1 and 2 are measured; the others answer 1 here.
    replace("UnitPowerDisplayMod", function(before)
        return function(power, ...) before(power, ...); return power == 1 and 10 or 1 end
    end)
    if client == "era" then -- one nil for every unit except the player
        replace("UnitHasRelicSlot", function(before)
            return function(unit, ...) if unit == "player" then return before(unit, ...) end; return nil end
        end)
    end
    for path, rule in pairs(VALUES) do wrap(path, rule) end
end
