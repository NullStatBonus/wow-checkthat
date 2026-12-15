-- Offline level 9 (#385): typed default answers for documented game functions that nothing else models. return function(st, returns)
-- installs, for each path that is still a stub (st.generated[path] and no st.installedFrom[path]), a function that answers its
-- documented return types with the rules of defaultReturn in tests/harness.lua: a non-nilable number 0, a bool false, a string "";
-- a nilable return, a table, a structure, an enumeration or a type this file does not know stays nil. A function with no value to
-- answer stays the stub that answers nothing. returns is the "clients" entry of tools/clients/function-returns.json for the
-- client: { ["Namespace.Name"] or ["Name"] = { { type, nilable, kind }, ... } }. args, when given, is the "args" entry of that file for
-- the client: { path = { { name, type, nilable }, ... } }. A function that takes an index into a list stays a stub (see looksUp). A mock always wins: it replaces the stub
-- before this runs, or after it.
--
-- Each call still reaches the answered-nothing report: it calls st.onDefault(path, ...) when that is set, in place of st.onEmpty
-- (the generic stub's hook, H.applySurface). The report marks the call "defaulted".
-- Returns the paths it installed.

local NUMBER = { number = true, fileID = true, luaIndex = true, WOWMONEY = true, size = true, normalizedValue = true, uiUnit = true, time_t = true }
local STRING = { string = true, cstring = true, textureAtlas = true, FileAsset = true }

local function typed(rtype, nilable, kind)
    if nilable or kind then return nil end
    if rtype == "bool" then return false end
    if NUMBER[rtype] then return 0 end
    if STRING[rtype] then return "" end
    return nil
end

-- Undocumented globals a hand answer covers (the documentation has no entry for them).
local HAND = {
    -- The key ring is gone from clients that have the function: no slots.
    GetKeyRingSize = function() return 0 end,
    -- An idle character (#396): the backpack's 20 slots and no other bag equipped. Measured (CTProbe v3 /ctp values, census rev 4, Era 1.15.9.71313): C_Container.GetContainerNumSlots(0) is 20 (docs/contracts.md).
    ["C_Container.GetContainerNumSlots"] = function(bag) return bag == 0 and 20 or 0 end,
    ["C_Container.GetContainerNumFreeSlots"] = function(bag) return bag == 0 and 20 or 0, 0 end,
    GetContainerNumSlots = function(bag) return bag == 0 and 20 or 0 end,
    GetContainerNumFreeSlots = function(bag) return bag == 0 and 20 or 0, 0 end,
    -- No skill lines: an undocumented count on Era (#396). Unmeasured, chosen (gap U12).
    GetNumSkillLines = function() return 0 end,
    -- No currency is listed on an idle character (an undocumented count; Syndicator's "while index < GetCurrencyListSize()"). Unmeasured, chosen (gap U12).
    GetCurrencyListSize = function() return 0 end,
    -- An empty slot has no quest: the documented ContainerItemQuestInfo structure with isQuestItem and isActive false and no questID
    -- (wiki: API C_Container.GetContainerItemQuestInfo). A structure is nil by the typed rules, and Baganator reads its fields.
    ["C_Container.GetContainerItemQuestInfo"] = function() return { isQuestItem = false, isActive = false } end,
    GetContainerItemQuestInfo = function() return { isQuestItem = false, isActive = false } end,
    -- A spell the idle character has not learned is in no spellbook slot: nil, not slot 0 (wiki: API C_SpellBook.FindSpellBookSlotForSpell,
    -- "slotIndex: luaIndex?" is nil when the spell is not found). Decursive tests the slot for truth. fix/l9-idle2.
    ["C_SpellBook.FindSpellBookSlotForSpell"] = function() return nil end,
    ["C_SpellBook.FindSpellBookSlotBySpellID"] = function() return nil end,
    -- One talent spec group, as a character that has not bought dual spec (LibDualSpec compares the count). Wiki: API GetNumSpecGroups,
    -- API GetActiveSpecGroup. Measured (CTProbe v19, gap S8): one group on both clients; Era's GetNumSpecGroups raises (tests/fake_capi.lua). (#407). Only where the client has the name.
    GetNumSpecGroups = function() return 1 end,
    GetActiveSpecGroup = function() return 1 end,
    ["C_SpecializationInfo.GetNumSpecGroups"] = function() return 1 end,
    ["C_SpecializationInfo.GetActiveSpecGroup"] = function() return 1 end,
    -- A table of class tokens to localized names, from the census strings (LOCALIZED_CLASS_NAMES_MALE or _FEMALE); nil without them.
    LocalizedClassList = function(female)
        local names = rawget(_G, female and "LOCALIZED_CLASS_NAMES_FEMALE" or "LOCALIZED_CLASS_NAMES_MALE")
        if type(names) ~= "table" then return nil end
        local out = {}
        for token, name in pairs(names) do out[token] = name end
        return out
    end,
}

-- An idle character's lists are empty, so a function that looks up an entry BY INDEX has nothing to answer: it stays the stub that
-- answers nothing (nil), and a loop that reads "until nil" ends at its first call. A function is a lookup when any argument has the
-- type luaIndex, or a name that ends in "index" (any case: index, slotIndex, containerIndex) or is "slot" or "line".
local function looksUp(spec)
    for _, a in ipairs(spec or {}) do
        local name = tostring(a[1]):lower()
        -- An optional index (nilable: UnitPowerType(unit [, index])) does not make the call a lookup.
        if a[3] ~= true and (a[2] == "luaIndex" or name:sub(-5) == "index" or name == "slot" or name == "line") then return true end
    end
    return false
end

-- A table return the documentation gives an InnerType and does not mark Nilable is a list the game always answers, empty when there
-- is nothing (wiki: API C_PartyInfo.GetAvailableLootMethods; the "arrays" key of function-returns.json lists them, #407).
local ARRAY = {}

local function put(path, fn)
    local ns, member = path:match("^([^.]+)%.(.+)$")
    if ns then
        local t = rawget(_G, ns)
        if type(t) ~= "table" then return false end
        rawset(t, member, fn)
    else
        rawset(_G, path, fn)
    end
    return true
end

-- voids, when given, is { path = true } for an undocumented function (tools/clients/undocumented-returns.json) whose idle answer is nothing:
-- the wiki lists no return, or every return can be nil and the function takes no index or id. It is installed as a function that
-- answers nothing, so the call counts as answered (defaulted).
return function(st, returns, args, arrays, voids)
    local installed = {}
    local function current(path)
        local ns, member = path:match("^([^.]+)%.(.+)$")
        if ns then local t = rawget(_G, ns); return type(t) == "table" and rawget(t, member) or nil end
        return rawget(_G, path)
    end
    -- Still the stub H.applySurface made (st.generated holds it): a model, a mock or a later level's answer replaced it otherwise.
    local function stub(path)
        local g = st.generated and st.generated[path]
        return g ~= nil and g ~= true and current(path) == g and not (st.installedFrom and st.installedFrom[path])
    end
    local function answer(path, values, n)
        if (path == "settablesecurity" or path == "SetTableSecurityOption") and n == 0 and st.trackSecretKeys then
            return function(...)
                st.trackSecretKeys(...)
                if st.onDefault then st.onDefault(path, ...) end
            end
        end
        return function(...)
            local on = st.onDefault
            if on then on(path, ...) end
            local out = {}
            for i = 1, n do
                local v = values[i]
                if v == ARRAY then v = {} end -- a fresh list each call: an addon may add to it
                out[i] = v
            end
            return unpack(out, 1, n)
        end
    end
    -- The hand answers first: a typed default then finds the name answered.
    for path, fn in pairs(HAND) do
        if stub(path) then
            put(path, function(...)
                local on = st.onDefault
                if on then on(path, ...) end
                return fn(...)
            end)
            installed[#installed + 1] = path
        end
    end
    -- What the idle character answers with nothing on purpose (#394 reports these apart): a lookup by index into its lists, which
    -- are empty (their counts answer 0), and a documented function that returns nothing.
    local nothing = {}
    for path, spec in pairs(returns or {}) do
        if stub(path) and (looksUp(args and args[path]) or #spec == 0) then
            if put(path, answer(path, {}, 0)) then installed[#installed + 1] = path; nothing[path] = true end
        end
    end
    for path, spec in pairs(returns or {}) do
        if stub(path) and not looksUp(args and args[path]) then
            local values, any = {}, false
            local isArray = {}
            for _, i in ipairs(arrays and arrays[path] or {}) do isArray[i] = true end
            for i, r in ipairs(spec) do
                values[i] = typed(r[1], r[2], r[3])
                if isArray[i] and not r[2] then values[i] = ARRAY end
                if values[i] ~= nil then any = true end
            end
            local void = not any and voids and voids[path]
            if (any or void) and put(path, answer(path, values, void and 0 or #spec)) then
                installed[#installed + 1] = path
                if void then nothing[path] = true end
            end
        end
    end
    table.sort(installed)
    return installed, nothing
end
