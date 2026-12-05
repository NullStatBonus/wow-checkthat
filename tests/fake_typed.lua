-- Offline level 9 (#385): typed default answers for documented game functions that nothing else models. return function(st, returns)
-- installs, for each path that is still a stub (st.generated[path] and no st.installedFrom[path]), a function that answers its
-- documented return types with the rules of defaultReturn in tests/harness.lua: a non-nilable number 0, a bool false, a string "";
-- a nilable return, a table, a structure, an enumeration or a type this file does not know stays nil. A function with no value to
-- answer stays the stub that answers nothing. returns is the "clients" entry of tools/clients/function-returns.json for the
-- client: { ["Namespace.Name"] or ["Name"] = { { type, nilable, kind }, ... } }. A mock always wins: it replaces the stub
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
    -- An idle character (#396): the backpack's 16 slots (wiki: Backpack) and no other bag equipped. Unmeasured, chosen.
    ["C_Container.GetContainerNumSlots"] = function(bag) return bag == 0 and 16 or 0 end,
    ["C_Container.GetContainerNumFreeSlots"] = function(bag) return bag == 0 and 16 or 0, 0 end,
    GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
    GetContainerNumFreeSlots = function(bag) return bag == 0 and 16 or 0, 0 end,
    -- No skill lines: an undocumented count on Era (#396). Unmeasured, chosen.
    GetNumSkillLines = function() return 0 end,
    -- A table of class tokens to localized names, from the census strings (LOCALIZED_CLASS_NAMES_MALE or _FEMALE); nil without them.
    LocalizedClassList = function(female)
        local names = rawget(_G, female and "LOCALIZED_CLASS_NAMES_FEMALE" or "LOCALIZED_CLASS_NAMES_MALE")
        if type(names) ~= "table" then return nil end
        local out = {}
        for token, name in pairs(names) do out[token] = name end
        return out
    end,
}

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

return function(st, returns)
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
    -- A loop that reads "until the function answers nil" (an index past the end) never ends on a typed default, which is never nil.
    -- After END_OF_LIST distinct argument lists a path answers nothing, as a list that ran out does.
    local END_OF_LIST = 1000
    local function answer(path, values, n)
        local seen, count = {}, 0
        return function(...)
            local on = st.onDefault
            if on then on(path, ...) end
            local key = table.concat({ tostring((...)), tostring(select("#", ...) > 1 and (select(select("#", ...), ...)) or "") }, "\1")
            if count >= END_OF_LIST then return end
            if not seen[key] then seen[key] = true; count = count + 1 end
            return unpack(values, 1, n)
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
    for path, spec in pairs(returns or {}) do
        if stub(path) then
            local values, any = {}, false
            for i, r in ipairs(spec) do
                values[i] = typed(r[1], r[2], r[3])
                if values[i] ~= nil then any = true end
            end
            if any and put(path, answer(path, values, #spec)) then installed[#installed + 1] = path end
        end
    end
    table.sort(installed)
    return installed
end
