-- Offline level 9: the measured half of the fake client's answers. return function(st, data) -> paths installed.
-- data is the "functions" entry of tools/clients/measured-values.json for the client (ct.py values, CTProbe /ctp values):
-- { ["Name"] or ["Namespace.Name"] = { [template] = { n = count, v = { ["1"] = value, ... } } } }. A template is the argument list of
-- the call the tester's client answered ("" for none, "player", "player,1", "133,target"; a GUID argument is "guid:player").
--
-- Which answers it replaces: a function that is still the stub made from the census names, one that tests/fake_typed.lua answered
-- with a typed default, and one that tests/fake_defaults.lua answered with a picked value, except the families of STATE below. Another
-- answer wins: a model (tests/fake_blizzard.lua, tests/fake_encoding.lua, the harness: bags, quests, the clock, the addon list), the
-- census's measured returns, and an answer the addons claimed. A mock replaces any of them after this runs.
--
-- What a call answers: the record of the template that equals the arguments; else the nearest template of the same function, by
-- argument count first (it must differ by at most one) and then by equal or like arguments (party2 is like party1), more returns
-- first, then the key; else the answer the function had before. A table is copied for every call. A string the probe redacted is "x"
-- repeated for its length. The call does not reach st.onDefault: a measured answer is not a default.
-- Review fix: a call whose first argument is a number is exact too (GetDifficultyInfo(9999) is not the record of difficulty 1); only unit tokens take the
-- nearest template. A redacted value is never the answer for an argument other than the one it was recorded with.
-- v17 (feat/l9-v17-consumers): a function of EXACT answers only where a nearest template would be wrong (a game rule, an area, a channel, a
-- specialization, a map group: another id is another thing); it answers a template the tester's client recorded and the answer it had before for
-- any other. Three calls read state the template does not hold and are answered by their own rule (SPECIAL below): the formatter's own abbreviation,
-- the daily reset (recorded with the server time of the reading) and the minimap zoom.

-- Families whose answers are a state model of the idle character, whatever answered them (typed, picked): the tester's state would contradict them.
local STATE = { "Quest", "Container", "Bag", "Backpack", "Inventory", "Equip", "Money", "Skill", "Merchant", "Loot", "Trade", "Group", "Party", "Raid", "Guild" }
-- Families whose picked answers (tests/fake_defaults.lua) are a model of the idle character's machine, clock, saved settings, addons and
-- harvested game data. A unit function that file answers is the idle character itself (its GUID, level, class, health); a typed default for
-- another unit function (UnitArmor) is replaced.
local MODEL = { "AddOn", "CVar", "Binding", "Spell", "Map", "Item", "Time", "Calendar", "Framerate", "Screen", "Tick", "Clock", "Talent", "Instance", "Zone",
    "Mirror", "Atlas", "File" }
local EXACT = { "GameRule", "GetAreaInfo", "GetChannelShortcutForChannelID", "Specialization", "MapGroup" }
local function isExact(path) for _, w in ipairs(EXACT) do if path:find(w, 1, true) then return true end end return false end
-- The binding family answers from the one binding state of tests/fake_character.lua; GetBindingName (a static name lookup) stays measured.
local STATE_NAMES = { GetBindingFromClick = true, GetBindingKey = true, GetBindingAction = true, GetBindingByKey = true, GetBinding = true, GetNumBindings = true,
    SetBinding = true, SetBindingClick = true, SetBindingSpell = true, SetBindingItem = true, SetBindingMacro = true, SaveBindings = true, LoadBindings = true,
    GetCurrentBindingSet = true }
local function isState(path, from)
    local last = path:match("([^%.]+)$")
    if STATE_NAMES[last] then return true end
    if last:find("MapGroup", 1, true) then return false end -- static map data, not the character's group
    if from == "fake_defaults.lua" and last:find("^Unit") then return true end
    for _, w in ipairs(STATE) do if last:find(w, 1, true) then return true end end
    if from == "fake_defaults.lua" then for _, w in ipairs(MODEL) do if last:find(w, 1, true) then return true end end end
    return false
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    if n == 2 and v.redacted == true and type(v.len) == "number" then return ("x"):rep(v.len) end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

-- Only inspect templates actually used during an audit. Never pass the payload to the recorder.
local function containsPlaceholder(v)
    if type(v) ~= "table" then return v == "Player-0-00000000" end
    if v.redacted == true then return true end
    for _, x in pairs(v) do if containsPlaceholder(x) then return true end end
    return false
end

local function redacted(rec)
    if rec.redacted == nil then rec.redacted = containsPlaceholder(rec.vals) end
    return rec.redacted
end

local function split(key)
    local out = {}
    if key ~= "" then for part in (key .. ","):gmatch("([^,]*),") do out[#out + 1] = part end end
    return out
end

local function keyParts(...)
    local out = {}
    for i = 1, select("#", ...) do
        local a = select(i, ...)
        if type(a) == "number" then out[i] = a % 1 == 0 and ("%d"):format(a) or tostring(a)
        elseif type(a) == "string" then
            out[i] = a:find("^%a+%-%d+%-[%x%-]+$") and "guid:player" or a
            -- CTProbe.valueArgs splits commas, converts digits and resolves GUID tokens.
            -- Keep legacy answers but never certify a lossy key as the observed arguments.
            if a == "" or a:find(",", 1, true) or a:match("^%d+$") or out[i]:match("^guid:") then
                out.approximate = true
            end
        else out[i] = "?" end
    end
    return out
end

local function strip(s) return (s:gsub("%d+$", "")) end

-- The record that answers the arguments: the exact template, else the nearest.
local function pick(templates, parts)
    local exact = templates[table.concat(parts, ",")]
    if exact then return exact end
    local best, bestDistance, bestN, bestKey
    for key, rec in pairs(templates) do
        local tp = split(key)
        local gap = math.abs(#tp - #parts)
        if gap <= 1 then
            local distance = gap * 100
            for i = 1, math.min(#tp, #parts) do
                if tp[i] == parts[i] then distance = distance + 0
                elseif strip(tp[i]) == strip(parts[i]) and not tp[i]:find("^%d+$") then distance = distance + 1
                elseif tp[i]:find("^%d+$") == parts[i]:find("^%d+$") then distance = distance + 2
                else distance = distance + 3 end
            end
            local n = rec.n or 0
            if not best or distance < bestDistance or (distance == bestDistance and (n > bestN or (n == bestN and key < bestKey))) then
                best, bestDistance, bestN, bestKey = rec, distance, n, key
            end
        end
    end
    return best
end

local function number(x) return type(x) == "number" and x or nil end
-- Calls whose answer depends on state the arguments do not hold. Each returns the replacement (or nil to leave the function alone) for the
-- recorded templates (prepared: { [template] = { n, vals } }) and the function it replaces.
local SPECIAL = {
    -- SecondsFormatterMixin:Format(seconds, abbreviation): the template is the seconds and the abbreviation (the formatter's own default when
    -- the call gives none), and a third part when the formatter has a max interval set. Another input keeps the model's answer.
    ["SecondsFormatterMixin.Format"] = function(prepared, before, parts, st, path)
        return function(self, seconds, abbreviation, ...)
            local abbr = abbreviation
            if abbr == nil and type(self) == "table" then abbr = self.defaultAbbreviation end
            local max = type(self) == "table" and self.maxInterval or nil
            local key = max ~= nil and parts(seconds, abbr, max) or parts(seconds, abbr)
            local rec = prepared[table.concat(key, ",")]
            if rec and rec.n >= 1 then
                if st.onMeasured then st.onMeasured(path, (key.approximate or select("#", ...) > 0) and "nearest" or "exact", rec.build, redacted(rec)) end
                return rec.vals[1]
            end
            return before(self, seconds, abbreviation, ...)
        end
    end,
    -- C_DateAndTime.GetSecondsUntilDailyReset: recorded as (seconds left, server time of the reading). The reset moment is the sum; the answer is
    -- the time left to the next one, a day apart, from the fake server time.
    -- A reset hour a test set (ctx.state({ flags = { dailyResetHour = h } }), tests/fake_capi_state.lua) is state and keeps the model's answer.
    ["C_DateAndTime.GetSecondsUntilDailyReset"] = function(prepared, before, _, st, path)
        local rec = prepared[""]
        if not (rec and number(rec.vals[1]) and number(rec.vals[2])) then return nil end
        local resetAt = rec.vals[2] + rec.vals[1]
        return function(...)
            local s = st and st.capi and st.capi.get and st.capi.get()
            if s and type(s.flags) == "table" and s.flags.dailyResetHour ~= nil then return before() end
            local now = rawget(_G, "GetServerTime") and _G.GetServerTime() or nil
            if st.onMeasured then st.onMeasured(path, select("#", ...) > 0 and "nearest" or "derived", rec.build, redacted(rec)) end
            if not number(now) then return rec.vals[1] end
            return (resetAt - now) % 86400
        end
    end,
    -- C_Minimap.GetViewRadius: recorded for each zoom 0 to 5; the answer is the one of the minimap's zoom (0 for a client that has none).
    ["C_Minimap.GetViewRadius"] = function(prepared, before, _, st, path)
        return function(...)
            local m = rawget(_G, "Minimap")
            local zoom = type(m) == "table" and type(m.GetZoom) == "function" and m:GetZoom() or 0
            local rec = prepared[("%d"):format(tonumber(zoom) or 0)]
            if rec and rec.n >= 1 then
                if st.onMeasured then st.onMeasured(path, select("#", ...) > 0 and "nearest" or "exact", rec.build, redacted(rec)) end
                return rec.vals[1]
            end
            return before(...)
        end
    end,
}
-- Picked constants (tests/fake_defaults.lua answers false) of a family that would otherwise stay: the item database does not hold them.
local CHOSEN_FALSE = { ["C_Item.IsCosmeticItem"] = true }
local REPLACES = { ["fake_typed.lua"] = true, ["fake_typed.lua (nothing)"] = true, ["fake_defaults.lua"] = true }
-- Static game data the harvest or the item database answers (measured too): it keeps its answer, and the measured value of the exact template
-- fills an answer of nothing (an item id the database lacks).
local FILLS = { ["fake_final.lua"] = true, ["item-database"] = true, harvest = true }
-- A measured idle answer overrides the chosen default only until that fixture is supplied. (gap M14)
local IDLE_FIXTURE = {
    GetNumDisplayChannels = function(s) return s.channels end,
    ["C_PetInfo.GetPetFoodTypes"] = function(s) return s.pet end,
    GetNumTitles = function(s) return s.titles end,
    GetNumLanguages = function(s) return s.player.languages end,
    GetLanguageByIndex = function(s) return s.player.languages end,
    UnitCharacterPoints = function(s) return s.talents end,
    ["C_SpecializationInfo.GetPvpTalentSlotInfo"] = function(s) return s.traits and s.traits.pvpTalentSlots end,
    GetPvpTalentInfoByID = function(s) return s.traits and s.traits.pvpTalentInfo end,
}
-- C_* state models (tests/fake_capi.lua, tests/fake_capi_state.lua) whose idle answer is game data: the value a test set in the area named here
-- (ctx.state) wins, then the measured exact template, then the model's own answer.
local CAPI_AREA = { ["C_CooldownViewer.GetCooldownViewerCooldownInfo"] = "cooldownViewer",
    ["C_Map.GetAreaInfo"] = "areas", ["C_GameRules.IsGameRuleActive"] = "gameRules", ["C_GameRules.GetGameRuleAsFloat"] = "gameRules",
    ["C_GameRules.GetGameRuleAsFrameStrata"] = "gameRules" }
-- A special call (SPECIAL below) also feeds these models: the reading's own rule answers for the inputs it recorded.
local SPECIAL_OVER = { ["fake_blizzard.lua"] = true, ["capi-state"] = true }

return function(st, data)
    -- Lazily pre-index measured misses per path for the active build (rebuilds if a test stubs st.surface.build).
    local missByPath, missBuild
    local function getMissMap()
        local b = st.surface and st.surface.build
        if not b then return nil end
        if missBuild ~= b then
            missBuild = b
            missByPath = {}
            if data then
                for path, rows in pairs(data) do
                    local hits
                    for k, row in pairs(rows) do
                        if row.build == b and (row.n == 0 or (path == "GetInventoryItemID" and row.n == 1 and row.v["1"] == 0)) then
                            if not hits then hits = {}; missByPath[path] = hits end
                            hits[k] = row
                        end
                    end
                end
            end
        end
        return missByPath
    end
    -- Model fallbacks may use a measured miss, never a neighboring template.
    function st.measuredMiss(path, ...)
        local map = getMissMap()
        local rows = map and map[path]
        if not rows then return end
        local parts = keyParts(...)
        if parts.approximate then return end
        local row = rows[table.concat(parts, ",")]
        if not row then return end
        if st.onMeasured then st.onMeasured(path, "exact", row.build, false) end
        return row
    end

    -- Index only the stable ID, name, role and primary stat. Do not synthesize a name
    -- from a redacted string or borrow a specialization from another build.
    st.specByID = {}
    for _, path in ipairs({"C_SpecializationInfo.GetSpecializationInfo", "GetSpecializationInfoForClassID"}) do
        local pattern = path == "GetSpecializationInfoForClassID" and "^%d+,%d+$" or "^%d+$"
        for key, row in pairs(data and data[path] or {}) do
            local v = row.v or {}
            local id = v["1"]
            if st.surface and row.build == st.surface.build and type(id) == "number" and id > 0
                and key:match(pattern) then
                local spec = st.specByID[id] or {}
                if type(v["2"]) == "string" then spec.name = v["2"] end
                if type(v["5"]) == "string" then spec.role = v["5"] end
                if path == "C_SpecializationInfo.GetSpecializationInfo" and type(v["6"]) == "number" then
                    spec.primaryStat = v["6"]
                end
                st.specByID[id] = spec
            end
        end
    end
    local installed = {}
    for path, templates in pairs(data or {}) do
        local ns, member = path:match("^([^.]+)%.(.+)$")
        local holder = ns and rawget(_G, ns) or _G
        local key = ns and member or path
        local current = type(holder) == "table" and rawget(holder, key) or nil
        local from = st.installedFrom and st.installedFrom[path]
        local g = st.generated and st.generated[path]
        local isStub = from == nil and g ~= nil and g ~= true and current == g
        local special = SPECIAL[path]
        -- A special call also replaces a model that answers it from a fixed table (the formatter of tests/fake_blizzard.lua): only for the
        -- inputs the tester's client recorded.
        -- A local channel fixture overrides its zone ID. Keep exact client shortcuts for all other IDs.
        local channel = from == "character-state" and path == "C_ChatInfo.GetChannelShortcutForChannelID"
        local fixture = (from == "character-state" or from == "fake_final.lua") and IDLE_FIXTURE[path]
        local bar = from == "character-state" and (path == "GetUnitPowerBarInfo" or path == "GetUnitPowerBarInfoByID")
        local fills = (FILLS[from] or channel or fixture or bar) and not special
        local area = from == "capi-state" and CAPI_AREA[path] or nil
        -- v18: a recorded answer always replaces the stub of the census names and a typed default (tests/fake_typed.lua): neither is a state model. Only a
        -- picked answer (fake_defaults.lua) of a state or model family stays. A recorded "returned nothing" (n = 0) is an answer too.
        local typedOrStub = isStub or from == "fake_typed.lua" or from == "fake_typed.lua (nothing)" or from == "fake_defaults.lua (nothing)" or (from == "fake_defaults.lua" and CHOSEN_FALSE[path])
        -- These zero-argument queries used the normal template matcher before location fixtures existed.
        local indoor = from == "character-state" and (path == "IsIndoors" or path == "IsOutdoors")
        local replaceable = indoor or fills or area or (typedOrStub or REPLACES[from] or (special and SPECIAL_OVER[from])) and (special or typedOrStub or not isState(path, from))
        if type(current) == "function" and type(templates) == "table" and replaceable then
            local before = current
            local prepared = {}
            for k, rec in pairs(templates) do
                local vals, n = {}, tonumber(rec.n) or 0
                for pos, x in pairs(rec.v or {}) do if tonumber(pos) then vals[tonumber(pos)] = x end end
                prepared[k] = { n = n, vals = vals, build = rec.build }
            end
            -- A picked answer this replaces (CHOSEN_FALSE) is the answer for every id nobody measured: only a recorded template answers, never a nearest one.
            local exact = isExact(path) or (from == "fake_defaults.lua" and CHOSEN_FALSE[path] == true)
            local replacement
            if special then
                replacement = special(prepared, before, keyParts, st, path)
            elseif area then
                replacement = function(a, ...)
                    local s = st.capi and st.capi.get and st.capi.get()
                    local set = s and s[area]
                    if type(set) == "table" and set[a] ~= nil then return before(a, ...) end
                    local parts = keyParts(a, ...)
                    local rec = prepared[table.concat(parts, ",")]
                    if not rec and st.level11 then
                        -- Level 11 (#1212): no recording and no value of the test, so the report names the answer as assumed. The recorded value of
                        -- a rule also serves GetGameRuleAsFloat(rule, decimalPlaces): 0 stays 0, and another value is divided, which is assumed.
                        local id = area == "gameRules" and type(a) == "string" and (_G.Enum.GameRule[a] or tonumber(a)) or a
                        local own = (function(...) return { n = select("#", ...), ... } end)(before(id, ...)) -- it raises on a bad argument
                        -- A rule read by name or text can be declared by its number. A cooldown list of the test is the whole list.
                        if type(set) == "table" and (set[id] ~= nil or area == "cooldownViewer" and next(set)) then return unpack(own, 1, own.n) end
                        local places = tonumber((...)) or 0
                        local base = path == "C_GameRules.GetGameRuleAsFloat" and prepared[tostring(id)]
                        local value = base and type(base.vals[1]) == "number" and base.vals[1]
                        if value and id == a and (value == 0 or places == 0) then
                            if st.onMeasured then st.onMeasured(path, places == 0 and "exact" or "derived", base.build, false) end
                            return value
                        end
                        if st.onChosen then st.onChosen(path) end
                        if value then return value / 10 ^ places end
                        return unpack(own, 1, own.n)
                    end
                    if not rec then return before(a, ...) end
                    if st.onMeasured then st.onMeasured(path, parts.approximate and "nearest" or "exact", rec.build, redacted(rec)) end
                    local out = {}
                    for i = 1, rec.n do out[i] = copy(rec.vals[i]) end
                    return unpack(out, 1, rec.n)
                end
            elseif fills then
                replacement = function(...)
                    -- Empty fixtures and explicit zeroes are answers too. Avoid reporting
                    -- a chosen fallback when the exact idle recording supplies the result. (gap M14)
                    local rec, parts
                    if fixture then
                        if fixture(st.character.state()) then return before(...) end
                        parts = keyParts(...)
                        rec = prepared[table.concat(parts, ",")]
                        if not rec then return before(...) end
                    else
                        local got = (function(...) return { n = select("#", ...), ... } end)(before(...))
                        for i = 1, got.n do if got[i] ~= nil then return unpack(got, 1, got.n) end end
                        parts = keyParts(...)
                        rec = prepared[table.concat(parts, ",")]
                        if not rec then
                            if channel then return unpack(got, 1, got.n) end
                            return
                        end
                    end
                    if st.onMeasured then st.onMeasured(path, parts.approximate and "nearest" or "exact", rec.build, redacted(rec)) end
                    local out = {}
                    for i = 1, rec.n do out[i] = copy(rec.vals[i]) end
                    return unpack(out, 1, rec.n)
                end
            else
                replacement = function(...)
                    if indoor then
                        local location = st.character.state().location
                        if location and location.indoors ~= nil then return before(...) end
                    end
                    local parts = keyParts(...)
                    local key = table.concat(parts, ",")
                    -- Nearest only for unit tokens: a numeric argument is an id, and another id is another thing (a difficulty, a map, an item).
                    local numeric = tonumber(parts[1]) ~= nil -- the call's first argument is an id; a unit token with an index after it still takes the nearest
                    local rec = prepared[key] or (not exact and not numeric and pick(prepared, parts)) or nil
                    -- A redacted string stands for the string of the argument it was read with: another argument never gets the placeholder.
                    if rec and not prepared[key] then
                        for i = 1, rec.n do if type(rec.vals[i]) == "table" and rec.vals[i].redacted == true then rec = nil; break end end
                    end
                    if not rec then return before(...) end
                    if st.onMeasured then st.onMeasured(path, not parts.approximate and prepared[key] and "exact" or "nearest", rec.build, redacted(rec)) end
                    local out = {}
                    for i = 1, rec.n do out[i] = copy(rec.vals[i]) end
                    return unpack(out, 1, rec.n)
                end
            end
            if replacement then
                rawset(holder, key, replacement)
                -- a fill keeps the source of the data that still answers first (the harvest, the item database)
                if not fills then st.installedFrom[path] = "measured-values" end
                installed[#installed + 1] = path
            end
        end
    end
    return installed
end
