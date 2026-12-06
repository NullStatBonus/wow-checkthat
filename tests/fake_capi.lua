-- Offline level 9 (feat/bar-capi): C_* functions that keep state or compute from data, so the coverage report counts them modeled or measured.
-- return function(env) -> defs, as tests/fake_defaults.lua does; env.capiSources[path] names the source of each answer for the coverage report:
--   "item-database"  measured: an item the recordings (tools/recordings/<client>.json calls) or <client>-items.json hold answers as recorded;
--                    any other item id answers the documented "not cached" nothing and asks for the data (GET_ITEM_INFO_RECEIVED), then stays nothing
--   "events-list"    measured: C_EventUtils.IsEventValid reads the client's event list (tools/events/<client>.json)
--   "capi-state"     modeled: st.capi keeps the state a call reads or a call writes (game rules, specialization group, aura sounds,
--                    private aura anchors, encounter timeline events, gossip, friends, war mode, pet battle, challenge mode)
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
        timeline = { events = {}, order = {}, nextID = 1, editMode = false }, gossip = { options = {}, active = {}, available = {} },
        friends = {}, warMode = false, petBattle = false, challengeMode = false, selected = {} }
    local api = {}
    local AREAS = { "gameRules", "specGroup", "numSpecGroups", "gossip", "friends", "warMode", "petBattle", "challengeMode" }
    local FIRES = { specGroup = "ACTIVE_TALENT_GROUP_CHANGED", gossip = "GOSSIP_SHOW", friends = "FRIENDLIST_UPDATE", warMode = "PLAYER_FLAGS_CHANGED",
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
                if a == "gossip" then
                    local g = type(spec.gossip) == "table" and spec.gossip or {}
                    S.gossip = { options = copy(g.options or {}), active = copy(g.activeQuests or {}), available = copy(g.availableQuests or {}) }
                else
                    S[a] = copy(spec[a])
                end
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

    -- ===== events: the client's event list =====
    if type(env.events) == "table" then
        def("C_EventUtils.IsEventValid", function(ev) return type(ev) == "string" and env.events[ev] ~= nil end, "events-list")
    end

    -- ===== items: the item database =====
    local db, byName = {}, {}
    for id, rec in pairs((env.data or {}).items or {}) do
        id = tonumber(id)
        if id and type(rec) == "table" and (type(rec.info) == "table" or type(rec.instant) == "table") then
            db[id] = rec
            local n = rec.info and rec.info[1]
            if type(n) == "string" then byName[n:lower()] = id end
        end
    end
    local function itemId(x)
        if type(x) == "number" then return x end
        if type(x) == "string" then
            local n = tonumber(x:match("item:(%-?%d+)") or x:match("^%s*(%d+)%s*$"))
            if n then return n end
            return byName[x:lower()]
        end
    end
    local function infoOf(id) local r = id and db[id]; return r and r.info end
    api.item = function(x) return infoOf(itemId(x)) end -- for tests/fake_capi_state.lua: the recorded item info, or nil
    -- Wiki: API GetItemInfo. An item that is not cached answers nothing and the client asks for it; GET_ITEM_INFO_RECEIVED follows.
    local function miss(x, id)
        if not id or id <= 0 then return end
        if type(x) == "string" and not x:find("item:", 1, true) and not x:match("^%s*%d+%s*$") then return end -- a name is no request
        local items = st.items
        if items and not items.loaded[id] and st.requestItem then items.uncached[id] = true; st.requestItem(id, false) end
    end
    local function getItemInfo(x)
        local id = itemId(x)
        local info = infoOf(id)
        if info then return unpack(info, 1, info.n or #info) end
        miss(x, id)
    end
    def("C_Item.GetItemInfo", getItemInfo, "item-database")
    def("GetItemInfo", getItemInfo, "item-database")
    local function instant(x)
        local id = itemId(x)
        local r = id and db[id]
        if not r then return nil end
        if r.instant then local i = r.instant; return unpack(i, 1, 7) end
        local i = r.info
        return id, i[6], i[7], i[9], i[10], i[12], i[13]
    end
    def("C_Item.GetItemInfoInstant", instant, "item-database")
    def("GetItemInfoInstant", instant, "item-database")
    def("C_Item.DoesItemExistByID", function(x) local id = itemId(x); return id ~= nil and (db[id] ~= nil or (st.items and st.items.loaded[id]) == true) end, "item-database")
    def("C_Item.GetItemIDForItemInfo", function(x) return itemId(x) end, "item-database")
    def("C_Item.IsEquippableItem", function(x)
        local id = itemId(x)
        local eq = id and select(4, instant(id))
        return eq ~= nil and eq ~= "" and eq ~= "INVTYPE_NON_EQUIP"
    end, "item-database")
    -- Enum.ItemClass.Consumable is 0.
    def("C_Item.IsConsumableItem", function(x) local id = itemId(x); return id ~= nil and select(6, instant(id)) == 0 end, "item-database")
    -- Wiki: API C_Item.ItemHasRange: a ranged weapon has a range to check.
    def("C_Item.ItemHasRange", function(x)
        local eq = select(4, instant(itemId(x)))
        return eq == "INVTYPE_RANGED" or eq == "INVTYPE_RANGEDRIGHT" or eq == "INVTYPE_THROWN"
    end, "item-database")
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
    local SPECS = { era = { 3, 3, 3, 3, 3, nil, 3, 3, 3, nil, 3 }, forever = { 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 4, 2, 3 } }
    def("C_SpecializationInfo.GetNumSpecializationsForClassID", function(classID) return (SPECS[client] or SPECS.era)[tonumber(classID)] or 0 end, "census-data")
    def("C_SpecializationInfo.GetActiveSpecGroup", function() return S.specGroup end, "capi-state")
    def("C_SpecializationInfo.GetNumSpecGroups", function() return S.numSpecGroups end, "capi-state")
    def("GetActiveSpecGroup", function() return S.specGroup end, "capi-state")
    def("GetNumSpecGroups", function() return S.numSpecGroups end, "capi-state")

    -- ===== flags =====
    def("C_PvP.IsWarModeDesired", function() return S.warMode == true end, "capi-state")
    def("C_PetBattles.IsInBattle", function() return S.petBattle == true end, "capi-state")
    def("C_ChallengeMode.IsChallengeModeActive", function() return S.challengeMode == true end, "capi-state")
    def("C_Seasons.HasActiveSeason", function()
        local c = rawget(_G, "C_Seasons")
        local f = type(c) == "table" and c.GetActiveSeason
        if type(f) ~= "function" then return false end
        local v = f()
        local e = rawget(_G, "Enum")
        local none = type(e) == "table" and type(e.SeasonID) == "table" and e.SeasonID.NoSeason or 0
        return v ~= nil and v ~= none
    end, "census-data")

    -- ===== friends =====
    def("C_FriendList.GetNumFriends", function() return #S.friends end, "capi-state")
    def("C_FriendList.IsFriend", function(guid)
        for _, f in ipairs(S.friends) do if f.guid == guid then return true end end
        return false
    end, "capi-state")

    -- ===== gossip =====
    def("C_GossipInfo.GetOptions", function() return copy(S.gossip.options) end, "capi-state")
    def("C_GossipInfo.GetActiveQuests", function() return copy(S.gossip.active) end, "capi-state")
    def("C_GossipInfo.GetAvailableQuests", function() return copy(S.gossip.available) end, "capi-state")
    def("C_GossipInfo.GetNumActiveQuests", function() return #S.gossip.active end, "capi-state")
    def("C_GossipInfo.GetNumAvailableQuests", function() return #S.gossip.available end, "capi-state")
    -- A selection is kept (st.capi.get().selected), as the click the player made.
    def("C_GossipInfo.SelectOption", function(id, text, confirmed) S.selected.option = { id = id, text = text, confirmed = confirmed } end, "capi-state")
    def("C_GossipInfo.SelectActiveQuest", function(id) S.selected.active = id end, "capi-state")
    def("C_GossipInfo.SelectAvailableQuest", function(id) S.selected.available = id end, "capi-state")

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

    -- ===== encounter timeline: script events with a duration run on the game's clock =====
    local T = S.timeline
    local function add(info, source)
        local id = T.nextID; T.nextID = id + 1
        T.events[id] = { id = id, info = info, source = source, start = now(), state = "active", paused = info.paused == true }
        T.order[#T.order + 1] = id
        return id
    end
    local function stateOf(e)
        if e.state ~= "active" then return e.state end
        if e.paused then return "paused" end
        if now() - e.start >= (e.info.duration or 0) then return "finished" end
        return "active"
    end
    def("C_EncounterTimeline.AddScriptEvent", function(info)
        if type(info) ~= "table" or type(info.spellID) ~= "number" or type(info.iconFileID) ~= "number" or type(info.duration) ~= "number" then
            error("Usage: C_EncounterTimeline.AddScriptEvent(eventInfo): eventInfo needs spellID, iconFileID and duration", 2)
        end
        return add(copy(info), "script")
    end, "capi-state")
    -- A set of events to show in Edit Mode: three, one each of the loop's seconds. Unmeasured, chosen.
    def("C_EncounterTimeline.AddEditModeEvents", function()
        T.editMode = true
        for i = 1, 3 do add({ spellID = 0, iconFileID = 134400, duration = 10 * i }, "editMode") end
        return 30
    end, "capi-state")
    local function cancelWhere(pred)
        for _, id in ipairs(T.order) do local e = T.events[id]; if e and pred(e) then T.events[id] = nil end end
    end
    def("C_EncounterTimeline.CancelAllScriptEvents", function() cancelWhere(function(e) return e.source == "script" end) end, "capi-state")
    def("C_EncounterTimeline.CancelEditModeEvents", function() T.editMode = false; cancelWhere(function(e) return e.source == "editMode" end) end, "capi-state")
    def("C_EncounterTimeline.CancelScriptEvent", function(id) if T.events[id] and T.events[id].source == "script" then T.events[id] = nil end end, "capi-state")
    def("C_EncounterTimeline.FinishScriptEvent", function(id) local e = T.events[id]; if e and e.source == "script" then e.state = "finished" end end, "capi-state")
    def("C_EncounterTimeline.GetEventList", function()
        local out = {}
        for _, id in ipairs(T.order) do if T.events[id] then out[#out + 1] = id end end
        return out
    end, "capi-state")
    def("C_EncounterTimeline.HasAnyEvents", function() for _, e in pairs(T.events) do return true end; return false end, "capi-state")
    def("C_EncounterTimeline.HasActiveEvents", function()
        for _, e in pairs(T.events) do if stateOf(e) == "active" then return true end end
        return false
    end, "capi-state")
    def("C_EncounterTimeline.GetEventInfo", function(id)
        local e = T.events[id]
        if not e then return nil end
        local o = copy(e.info); o.id = id; o.source = e.source
        return o
    end, "capi-state")
    def("C_EncounterTimeline.GetEventState", function(id) local e = T.events[id]; return e and stateOf(e) or nil end, "capi-state")
    def("C_EncounterTimeline.GetEventTimeElapsed", function(id) local e = T.events[id]; return e and math.min(now() - e.start, e.info.duration or 0) or nil end, "capi-state")
    def("C_EncounterTimeline.GetEventTimeRemaining", function(id) local e = T.events[id]; return e and math.max((e.info.duration or 0) - (now() - e.start), 0) or nil end, "capi-state")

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
    -- The school masks 1, 2, 4, ... 64 name SPELL_SCHOOL0_CAP ... SPELL_SCHOOL6_CAP; a mask of several schools answers nothing (unmeasured).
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
