-- Offline level 9 (feat/bar-capi): C_* functions that keep state or compute from data, so the coverage report counts them modeled or measured.
-- return function(env) -> defs, as tests/fake_defaults.lua does; env.capiSources[path] names the source of each answer for the coverage report:
--   "item-database"  measured: an item the recordings (tools/recordings/<client>.json calls) or <client>-items.json hold answers as recorded;
--                    any other item id answers the documented "not cached" nothing and asks for the data (GET_ITEM_INFO_RECEIVED), then stays nothing
--   "events-list"    measured: C_EventUtils.IsEventValid reads the client's event list (tools/events/<client>.json)
--   "capi-state"     modeled: st.capi keeps the state a call reads or a call writes (game rules, specialization and talent groups,
--                    aura sounds, private aura anchors, war mode, pet battle, challenge mode); its gossip and friends areas go to the
--                    character state (tests/fake_character.lua), which answers those calls
--   "census-data"    modeled: computed from census strings and enums, or from the character state
-- st.capi.set(spec) -> events replaces each area spec names, like st.character.set; st.capi.get() returns the live state.
local unpack = unpack or table.unpack
return function(env)
    local st, client = env.st, env.client
    local d, src = {}, {}
    env.capiSources = src
    local function def(path, fn, source) d[path] = fn; src[path] = source end
    local function now() local f = rawget(_G, "GetTime"); return type(f) == "function" and f() or 0 end
    local function copy(t) if type(t) ~= "table" then return t end; local c = {}; for k, v in pairs(t) do c[k] = copy(v) end; return c end

    -- ===== the state =====
    local S = { gameRules = {}, specGroup = 1, numSpecGroups = 1, auraSounds = {}, nextAuraSound = 1, anchors = {}, nextAnchor = 1,
        warMode = false, petBattle = false, challengeMode = false }
    local api = {}
    local AREAS = { "gameRules", "specGroup", "numSpecGroups", "warMode", "petBattle", "challengeMode" }
    local FIRES = { specGroup = "ACTIVE_TALENT_GROUP_CHANGED", warMode = "PLAYER_FLAGS_CHANGED",
        petBattle = "PET_BATTLE_OPENING_START", challengeMode = "CHALLENGE_MODE_START" }
    -- Areas the second file (tests/fake_capi_state.lua) adds: name -> function(value) that applies it and returns events.
    api.areas = {}
    function api.set(spec)
        if type(spec) ~= "table" then error("st.capi.set takes a table such as { warMode = true }", 0) end
        local known = {}
        for _, a in ipairs(AREAS) do known[a] = true end
        local extra = {}
        for a in pairs(api.areas) do known[a] = true; extra[#extra + 1] = a end
        table.sort(extra)
        for k in pairs(spec) do
            if not known[k] then error(("st.capi.set: unknown area %s (%s)"):format(tostring(k), table.concat(AREAS, ", ")), 0) end
        end
        local out = {}
        for _, a in ipairs(AREAS) do
            if spec[a] ~= nil then
                -- false clears: a table area goes back to an empty table and a number area to 1, where the readers index or count them
                local v = spec[a]
                if v == false then
                    if a == "gameRules" then v = {} elseif a == "specGroup" or a == "numSpecGroups" then v = 1 end
                end
                S[a] = copy(v)
                if FIRES[a] then out[#out + 1] = { FIRES[a], n = 1 } end
            end
        end
        for _, a in ipairs(extra) do
            if spec[a] ~= nil then
                for _, e in ipairs(api.areas[a](spec[a]) or {}) do out[#out + 1] = e end
            end
        end
        return out
    end
    function api.get() return S end
    st.capi = api
    -- Areas the character state keeps (tests/fake_character.lua): ctx.state takes them too and passes them on, so each has one store.
    -- gossip is the character's gossip area, friends the friends half of its social area.
    local function toCharacter(spec)
        if not st.character then error("st.capi.set: the character state (tests/fake_character.lua) is not loaded", 0) end
        return st.character.set(spec)
    end
    api.areas.gossip = function(v) return toCharacter({ gossip = v }) end
    api.areas.friends = function(v)
        local soc = {}
        for k, x in pairs(st.character and st.character.state().social or {}) do soc[k] = x end
        soc.friends = v ~= false and v or nil
        return toCharacter({ social = soc })
    end

    -- ===== events: the client's event list =====
    if type(env.events) == "table" then
        def("C_EventUtils.IsEventValid", function(ev) return type(ev) == "string" and env.events[ev] ~= nil end, "events-list")
    end

    -- ===== items: the item database =====
    -- Built on the first item call: the harvested items are decoded only when a call asks for one (perf/surface-cache).
    local db, byName
    local function itemDb()
        if not db then
            local all = (env.data or {}).items
            local whole = type(env.data) ~= "table" or rawget(env.data, "items") ~= nil -- a partial build (a decode failed) is read again
            local d2, n2 = {}, {}
            db, byName = d2, n2
            for id, rec in pairs(all or {}) do
                id = tonumber(id)
                if id and type(rec) == "table" and (type(rec.info) == "table" or type(rec.instant) == "table") then
                    db[id] = rec
                    local n = rec.info and rec.info[1]
                    if type(n) == "string" then byName[n:lower()] = id end
                end
            end
            if not whole then db, byName = nil, nil; return d2, n2 end
        end
        return db, byName
    end
    local function itemId(x)
        if type(x) == "number" then return x end
        if type(x) == "string" then
            local n = tonumber(x:match("item:(%-?%d+)") or x:match("^%s*(%d+)%s*$"))
            if n then return n end
            return (select(2, itemDb()))[x:lower()]
        end
    end
    local function infoOf(id) local r = id and itemDb()[id]; return r and r.info end
    api.item = function(x) return infoOf(itemId(x)) end -- for tests/fake_capi_state.lua: the recorded item info, or nil
    -- Wiki: API GetItemInfo. An item that is not cached answers nothing and the client asks for it; GET_ITEM_INFO_RECEIVED follows.
    local function miss(x, id)
        if not id or id <= 0 then return end
        if type(x) == "string" and not x:find("item:", 1, true) and not x:match("^%s*%d+%s*$") then return end -- a name is no request
        local items = st.items
        if items and not items.loaded[id] and st.requestItem then items.uncached[id] = true; st.requestItem(id, false) end
    end
    -- Measured (CTProbe gaps I4, Era 1.15.9.71313 and Forever 1.60.1.71309): a nil argument is an error (the C usage text) on both functions; an id that does not exist
    -- (a big number, 0, -1, an item: link of one, a name that is no item) answers no value at all, not nil.
    local function usage(f) error("bad argument #1 to '?' (Usage: " .. f .. "(itemInfo))", 3) end
    local function getItemInfo(x)
        if x == nil then usage("C_Item.GetItemInfo") end
        local id = itemId(x)
        local info = infoOf(id)
        if info then return unpack(info, 1, info.n or #info) end
        miss(x, id)
    end
    def("C_Item.GetItemInfo", getItemInfo, "item-database")
    def("GetItemInfo", getItemInfo, "item-database")
    local function instant(x)
        if x == nil then usage("C_Item.GetItemInfoInstant") end
        local id = itemId(x)
        local r = id and itemDb()[id]
        if not r then return end
        if r.instant then local i = r.instant; return unpack(i, 1, 7) end
        local i = r.info
        return id, i[6], i[7], i[9], i[10], i[12], i[13]
    end
    def("C_Item.GetItemInfoInstant", instant, "item-database")
    def("GetItemInfoInstant", instant, "item-database")
    def("C_Item.DoesItemExistByID", function(x) local id = itemId(x); return id ~= nil and (itemDb()[id] ~= nil or (st.items and st.items.loaded[id]) == true) end, "item-database")
    def("C_Item.GetItemIDForItemInfo", function(x) return itemId(x) end, "item-database")
    def("C_Item.IsEquippableItem", function(x)
        local id = itemId(x)
        local eq = id and select(4, instant(id))
        return eq ~= nil and eq ~= "" and eq ~= "INVTYPE_NON_EQUIP"
    end, "item-database")
    -- Enum.ItemClass.Consumable is 0.
    def("C_Item.IsConsumableItem", function(x) local id = itemId(x); return id ~= nil and select(6, instant(id)) == 0 end, "item-database")
    -- Measured (CTProbe gap I19, Era 1.15.9.71313 and Forever 1.60.1.71309): false for a bow, a gun, a wand, a mace, a sword and a potion, by id and by link;
    -- an item has a range only when its use is a spell with one, so a ranged weapon is not one.
    def("C_Item.ItemHasRange", function() return false end, "item-database")
    -- Wiki: API C_Item.GetDetailedItemLevelInfo: effectiveILvl, isPreview, baseILvl. The recorded level is the base level.
    def("C_Item.GetDetailedItemLevelInfo", function(x)
        local info = infoOf(itemId(x))
        if info and info[4] then return info[4], false, info[4] end
    end, "item-database")
    -- Worn items come from the character state (st.character): the item id sits in an equipment slot.
    def("C_Item.IsEquippedItem", function(x)
        local id = itemId(x)
        local c = st.character and st.character.state and st.character.state()
        if not id or not c then return false end
        for _, it in pairs(c.equipment or {}) do if type(it) == "table" and it.id == id then return true end end
        return false
    end, "census-data")

    -- ===== game rules: Enum.GameRule from the census; the state holds each rule's value =====
    local function ruleKey(rule)
        local enum = rawget(_G, "Enum")
        local rules = type(enum) == "table" and enum.GameRule
        if type(rule) == "string" and type(rules) == "table" then return rules[rule] end
        return rule
    end
    local function rule(r) local v = S.gameRules[ruleKey(r)]; if v == nil then v = S.gameRules[r] end; return v end
    def("C_GameRules.IsGameRuleActive", function(r) local v = rule(r); return v ~= nil and v ~= false and v ~= 0 end, "capi-state")
    def("C_GameRules.GetGameRuleAsFloat", function(r) local v = rule(r); if type(v) == "number" then return v end; return v and 1 or 0 end, "capi-state")
    def("C_GameRules.IsHardcoreActive", function() local e = rawget(_G, "Enum"); local k = type(e) == "table" and type(e.GameRule) == "table" and e.GameRule.HardcoreRuleset
        local v = k and S.gameRules[k]; return v ~= nil and v ~= false and v ~= 0 end, "capi-state")

    -- ===== specialization: the talent tabs of the character state; the spec group from the state =====
    local function tabs() local c = st.character and st.character.state and st.character.state(); return c and c.talents and c.talents.tabs or {} end
    local function spent(t) local n = 0; for _, x in ipairs(t.talents or {}) do n = n + (x.rank or 0) end; return n end
    -- The tab with the most points spent, none when no point is spent (wiki: API GetSpecialization, GetPrimaryTalentTree).
    def("C_SpecializationInfo.GetSpecialization", function()
        local best, bi = 0, nil
        for i, t in ipairs(tabs()) do local n = spent(t); if n > best then best, bi = n, i end end
        return bi
    end, "capi-state")
    def("C_SpecializationInfo.GetSpecializationInfo", function(i)
        local t = tabs()[tonumber(i)]
        if not t then return nil end
        return t.id or i, t.name, t.description or "", t.icon or 134400, t.role, t.primaryStat
    end, "capi-state")
    -- The classes' specialization counts: three talent trees for each Era class; the mainline table (wiki: API GetNumSpecializationsForClassID).
    -- Forever measured (CTProbe v19, Forever 1.60.1, gap S6): one specialization for each of the nine classes that exist and none for the Death Knight (6), Monk (10),
    -- Demon Hunter (12) and Evoker (13); Era keeps three trees (gap S3 reads the same call: Era, classes 1 to 5, 7 to 9 and 11).
    local SPECS = { era = { 3, 3, 3, 3, 3, nil, 3, 3, 3, nil, 3 }, forever = { 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 1, 0, 0 } }
    def("C_SpecializationInfo.GetNumSpecializationsForClassID", function(classID) return (SPECS[client] or SPECS.era)[tonumber(classID)] or 0 end, "census-data")
    def("C_SpecializationInfo.GetActiveSpecGroup", function() return S.specGroup end, "capi-state")
    def("C_SpecializationInfo.GetNumSpecGroups", function() return S.numSpecGroups end, "capi-state")
    def("GetActiveSpecGroup", function() return S.specGroup end, "capi-state")
    -- Era 1.15.9 has GetNumSpecGroups, but the call raises (measured, CTProbe v19, gap S8); Forever 1.60.1 answers the count.
    def("GetNumSpecGroups", function()
        if client == "era" then error("Script_GetNumSpecGroups: API unsupported in this version of World of Warcraft.", 2) end
        return S.numSpecGroups
    end, "capi-state")
    -- The Classic names of the same groups: ctx.character's talents.groups and talents.activeGroup set them (tests/fake_character.lua).
    def("GetActiveTalentGroup", function() return S.specGroup end, "capi-state")
    def("GetNumTalentGroups", function() return S.numSpecGroups end, "capi-state")

    -- ===== flags =====
    def("C_PvP.IsWarModeDesired", function() return S.warMode == true end, "capi-state")
    def("C_PetBattles.IsInBattle", function() return S.petBattle == true end, "capi-state")
    def("C_Seasons.HasActiveSeason", function()
        local c = rawget(_G, "C_Seasons")
        local f = type(c) == "table" and c.GetActiveSeason
        if type(f) ~= "function" then return false end
        local v = f()
        local e = rawget(_G, "Enum")
        local none = type(e) == "table" and type(e.SeasonID) == "table" and e.SeasonID.NoSeason or 0
        return v ~= nil and v ~= none
    end, "census-data")

    -- ===== aura sounds and private aura anchors: the registry keeps what is added and answers an id =====
    -- Wiki/doc: AddAuraSound(trigger, sound) -> auraSoundID?; the throttleSeconds of the sound is 0 to 5 seconds.
    def("C_UnitAuras.AddAuraSound", function(trigger, sound)
        if type(trigger) ~= "table" or type(sound) ~= "table" then return nil end
        local th = sound.throttleSeconds
        if th ~= nil and (type(th) ~= "number" or th < 0 or th > 5) then return nil end
        local id = S.nextAuraSound; S.nextAuraSound = id + 1
        S.auraSounds[id] = { trigger = copy(trigger), sound = copy(sound) }
        return id
    end, "capi-state")
    def("C_UnitAuras.RemoveAuraSound", function(id) S.auraSounds[id] = nil end, "capi-state")
    def("C_UnitAuras.AddPrivateAuraAnchor", function(args)
        if type(args) ~= "table" or args.unitToken == nil or args.parent == nil then return nil end
        local id = S.nextAnchor; S.nextAnchor = id + 1
        S.anchors[id] = args
        return id
    end, "capi-state")
    def("C_UnitAuras.RemovePrivateAuraAnchor", function(id) S.anchors[id] = nil end, "capi-state")

    -- ===== spells: the harvested spell data (tools/recordings/<client>-spells.json) =====
    local spells, spellByName = (env.data or {}).spells or {}, {}
    for id, s in pairs(spells) do
        if type(s) == "table" and type(s.name) == "string" then
            local k = s.name:lower()
            if spellByName[k] == nil or id < spellByName[k] then spellByName[k] = id end -- the lowest id answers a name, as the game's first match
        end
    end
    local function spellId(x)
        if type(x) == "number" then return x end
        if type(x) == "string" then
            local n = tonumber(x:match("spell:(%d+)") or x:match("^%s*(%d+)%s*$"))
            return n or spellByName[x:lower()]
        end
    end
    -- Doc: GetSpellIDForSpellIdentifier(spellIdentifier) takes an id, a name or a link; a name or id the data lacks answers nothing.
    def("C_Spell.GetSpellIDForSpellIdentifier", function(x)
        local id = spellId(x)
        if id and (type(x) == "number" or spells[id]) then return id end
    end, "census-data")
    def("C_Spell.IsSpellDataCached", function(x) local id = spellId(x); return id ~= nil and spells[id] ~= nil end, "census-data")
    -- Wiki: API GetSpellLink: |cff71d5ff|Hspell:id:0|h[name]|h|r.
    def("C_Spell.GetSpellLink", function(x)
        local id = spellId(x)
        local s = id and spells[id]
        if s and s.name then return ("|cff71d5ff|Hspell:%d:0|h[%s]|h|r"):format(id, s.name) end
    end, "census-data")
    -- The school masks 1, 2, 4, ... 64 name SPELL_SCHOOL0_CAP ... SPELL_SCHOOL6_CAP; a mask of several schools answers nothing here; with the recording
    -- (tests/fake_recorded.lua: schoolStrings, measured by CTProbe v17 on Era and Forever, masks 1 to 127) it has the game's name.
    def("C_Spell.GetSchoolString", function(mask)
        mask = tonumber(mask)
        if not mask or mask < 1 then return nil end
        for i = 0, 6 do
            if mask == 2 ^ i then local s = rawget(_G, "SPELL_SCHOOL" .. i .. "_CAP") or rawget(_G, "SPELL_SCHOOL" .. i .. "_NAME"); return s end
        end
    end, "census-data")
    -- Wiki: API GetCoinTextureString: gold, silver and copper each with its texture, joined by a space; zero gives "0" of copper.
    def("C_CurrencyInfo.GetCoinTextureString", function(copper, fontHeight)
        copper = math.floor(tonumber(copper) or 0)
        fontHeight = tonumber(fontHeight) or 14
        local g, s, cp = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
        local parts = {}
        local function add(key, n) local f = rawget(_G, key); if type(f) == "string" then parts[#parts + 1] = f:format(n, fontHeight, fontHeight) end end
        if g > 0 then add("GOLD_AMOUNT_TEXTURE", g) end
        if s > 0 then add("SILVER_AMOUNT_TEXTURE", s) end
        if cp > 0 or #parts == 0 then add("COPPER_AMOUNT_TEXTURE", cp) end
        return table.concat(parts, " ")
    end, "census-data")

    -- ===== strings =====
    -- Doc: TruncateWhenZero formats the integer part (rounded down); an integer of zero gives an empty string.
    def("C_StringUtil.TruncateWhenZero", function(n) n = math.floor(tonumber(n) or 0); return n == 0 and "" or tostring(n) end, "census-data")
    -- Doc: WrapString joins prefix and suffix to the infix only when the infix is not empty.
    def("C_StringUtil.WrapString", function(infix, prefix, suffix) if infix == nil or infix == "" then return "" end; return (prefix or "") .. infix .. (suffix or "") end, "census-data")
    -- Doc: SecondsFormatterAPI. The formatter keeps its settings (SetX/GetX); Format splits seconds into days, hours, minutes, seconds and
    -- writes the first DesiredUnitCount (default 2) of them with the client's one-letter strings, spaces stripped: 93 -> "1m 33s".
    local UNITS = { { 86400, "DAY_ONELETTER_ABBR", "d" }, { 3600, "HOUR_ONELETTER_ABBR", "h" }, { 60, "MINUTE_ONELETTER_ABBR", "m" }, { 1, "SECOND_ONELETTER_ABBR", "s" } }
    local function unitText(u, n)
        local fmt = rawget(_G, u[2])
        local s = type(fmt) == "string" and fmt:format(n) or (n .. u[3])
        return (s:gsub("%s+", ""))
    end
    def("C_StringUtil.CreateSecondsFormatter", function()
        local cfg = {}
        local f = {}
        function f:Format(seconds)
            seconds = tonumber(seconds) or 0
            local total = cfg.Rounding == 1 and math.floor(seconds) or math.ceil(seconds)
            if total <= 0 then return self:FormatZero() end
            local parts, left = {}, total
            local maxI = tonumber(cfg.MaxInterval)
            for i, u in ipairs(UNITS) do
                -- Interval bands count from Seconds (0) up to Days (3); the unit list runs from Days down.
                if not maxI or (4 - i) <= maxI then
                    local n = math.floor(left / u[1]); left = left - n * u[1]
                    if n > 0 or #parts > 0 then parts[#parts + 1] = unitText(u, n) end
                end
            end
            local count = tonumber(cfg.DesiredUnitCount) or 2
            local out = {}
            for i = 1, math.min(count, #parts) do out[i] = parts[i] end
            return table.concat(out, " ")
        end
        function f:FormatZero() return unitText(UNITS[4], 0) end
        function f:EvaluateDesiredUnitCount() return tonumber(cfg.DesiredUnitCount) or 2 end
        return setmetatable(f, { __index = function(_, k)
            local op, key = tostring(k):match("^([SG]et)(%u.*)$")
            if op == "Set" then return function(_, v) cfg[key] = v end end
            if op == "Get" then return function() return cfg[key] end end
        end })
    end, "census-data")
    return d
end
