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
    -- CTProbe 71313/71346 measured the current record and count, not the display order.
    -- Setting gameRules (including false) replaces these idle defaults.
    local idleRules = client == "forever" and { currentRecordID = 15, displayedCount = 6, sdHDToggleEnabled = true }
        or { currentRecordID = 2, displayedCount = 3 }
    local S = { gameRules = idleRules, specGroup = 1, numSpecGroups = 1, auraSounds = {}, nextAuraSound = 1, anchors = {}, nextAnchor = 1,
        warMode = false, petBattle = false, challengeMode = false }
    local api = {}
    local AREAS = { "gameRules", "specGroup", "numSpecGroups", "warMode", "petBattle", "challengeMode" }
    local function petBattleEvents(out, previous, value)
        if not value then
            if previous then out[#out + 1] = { "PET_BATTLE_CLOSE", n = 1 } end
            return
        end
        local before = type(previous) == "table" and previous or {}
        local battle = type(value) == "table" and value or {}
        local round = battle.playbackRound
        if round ~= nil and not (type(round) == "number" and round >= 0 and round % 1 == 0) then
            error("petBattle.playbackRound needs a nonnegative integer", 0)
        end
        for _, key in ipairs({ "openingDone", "over" }) do
            if battle[key] ~= nil and type(battle[key]) ~= "boolean" then error("petBattle." .. key .. " needs a boolean", 0) end
        end
        if not previous then out[#out + 1] = { "PET_BATTLE_OPENING_START", n = 1 } end
        if battle.openingDone and not before.openingDone then out[#out + 1] = { "PET_BATTLE_OPENING_DONE", n = 1 } end
        for owner = 1, 2 do
            local prior, active = (before[owner] or {}).active, (battle[owner] or {}).active
            if prior and active and prior ~= active then out[#out + 1] = { "PET_BATTLE_PET_CHANGED", owner, n = 2 } end
        end
        if api.petBattleUpdates and type(previous) == "table" and type(value) == "table" then
            api.petBattleUpdates(out, before, battle)
        end
        if round and round ~= before.playbackRound then
            out[#out + 1] = { "PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", round, n = 2 }
        end
        if battle.over and not before.over then out[#out + 1] = { "PET_BATTLE_OVER", n = 1 } end
    end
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
                if a == "gameRules" and type(v) ~= "table" then error("gameRules must be a table or false", 0) end
                local previous = S[a]
                if a == "petBattle" then petBattleEvents(out, previous, v) end
                S[a] = copy(v)
                if a == "specGroup" then
                    out[#out + 1] = { "ACTIVE_TALENT_GROUP_CHANGED", v, previous, n = 3 }
                elseif a == "warMode" then
                    out[#out + 1] = { "PLAYER_FLAGS_CHANGED", "player", n = 2 }
                elseif a == "gameRules" then
                    -- Measured-value precedence also checks numeric keys.
                    for name, id in pairs(_G.Enum.GameRule or {}) do
                        if v[id] == nil and v[name] ~= nil then S[a][id] = v[name] end
                    end
                    out[#out + 1] = { "GAME_RULES_CHANGED", n = 1 }
                end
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
        def("C_EventUtils.IsCallbackEvent", function(ev)
            local row = env.events[ev]
            return type(row) == "table" and row.callback == true
        end, "census-data")
    end
    if client == "era" then
        def("C_TableUtil.FindIndexedMismatch", function(a, b)
            assert(type(a) == "table" and type(b) == "table", "expected two tables")
            for i = 1, math.max(#a, #b) do
                if a[i] ~= b[i] then return i end
            end
            return nil
        end, "census-data")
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
    def("C_Item.DoesItemExistByID", function(x) local id = itemId(x); return id ~= nil and (itemDb()[id] ~= nil or (st.items and st.items.loaded[id]) == true
        or st.level10 == true and (_G.C_Item.GetItemInfoInstant(id)) ~= nil) end, "item-database") -- level 10: the recorded and published items too (#1108)
    def("C_Item.GetItemIDForItemInfo", function(x) return itemId(x) end, "item-database")
    def("C_Item.IsEquippableItem", function(x)
        local id = itemId(x)
        local eq = id and select(4, _G.C_Item.GetItemInfoInstant(id))
        return eq ~= nil and eq ~= "" and eq ~= "INVTYPE_NON_EQUIP" and eq ~= "INVTYPE_NON_EQUIP_IGNORE"
    end, "item-database")
    -- Enum.ItemClass.Consumable is 0.
    def("C_Item.IsConsumableItem", function(x) local id = itemId(x); return id ~= nil and select(6, instant(id)) == 0 end, "item-database")
    -- I19 covers these six IDs and their item:id forms on both clients.
    local noRange = {}
    for _, id in ipairs({ 2504, 2508, 11287, 25, 36, 118 }) do
        noRange[id], noRange["item:" .. id] = true, true
    end
    def("C_Item.ItemHasRange", function(x)
        if not noRange[x] and st.onChosen then st.onChosen("C_Item.ItemHasRange") end
        return false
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
    -- GameRulesDocumentation. A mode enum, realm record ID and display index
    -- are different keys. Connection requests never change the active realm.
    do
        local function game(name, fn) def("C_GameRules." .. name, fn, "capi-state") end
        local function active(r) local v = rule(r); return v ~= nil and v ~= false and v ~= 0 end
        game("IsGameRuleActive", function(r)
            if client == "forever" and r == 0 then
                error("bad argument #1 to '?' (Usage: local isActive = C_GameRules.IsGameRuleActive(gameRule))", 2)
            end
            return active(r)
        end)
        game("GetGameRuleAsFloat", function(r, places)
            if client == "forever" and r == 0 then
                error("bad argument #1 to '?' (Usage: local value = C_GameRules.GetGameRuleAsFloat(gameRule [, decimalPlaces]))", 2)
            end
            local v = rule(r)
            if type(v) ~= "number" then v = v and 1 or 0 end
            return v / 10 ^ (places or 0)
        end)
        local strata = { [0] = "WORLD", "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
        game("GetGameRuleAsFrameStrata", function(r)
            local v = rule(r)
            if type(v) == "string" then for _, name in pairs(strata) do if name == v then return name end end end
            return strata[v] or "UNKNOWN"
        end)
        game("IsHardcoreActive", function() return active("HardcoreRuleset") end)
        game("IsSelfFoundAllowed", function() return active("SelfFoundAllowed") end)
        game("IsCharacterlessLoginActive", function() return active("CharacterlessLogin") end)
        game("IsMultiActionBarVisibilityForced", function() return active("ForcedMultiActionBarSetting") end)
        game("IsPersonalResourceDisplayEnabled", function()
            return not active("PersonalResourceDisplayDisabled") and _G.GetCVarBool("nameplateShowSelf")
        end)
        local function record(id)
            for _, row in ipairs(S.gameRules.modes or {}) do if row.recordID == id then return row end end
        end
        local function currentID() return S.gameRules.currentRecordID or 0 end
        local function current() return record(currentID()) or {} end
        local function mode() return current().mode or S.gameRules.activeMode or _G.Enum.GameMode.Standard end
        local function enabled(id) local r = record(id); return r ~= nil and r.enabled ~= false end
        game("GetActiveGameMode", mode)
        for _, name in ipairs({ "Standard", "Plunderstorm", "WoWHack" }) do
            game("Is" .. name, function() return mode() == _G.Enum.GameMode[name] end)
        end
        game("GetCurrentGameModeRecordID", currentID)
        game("GetCurrentGameModeDisplayInfo", function() return copy(current().display) end)
        game("GetGameModeDisplayInfoByRecordID", function(id) return copy((record(id) or {}).display) end)
        game("GetGameModeGlueScreenName", function() return current().screen or "" end)
        game("GetCurrentEventRealmQueues", function() return S.gameRules.eventRealmQueues or 0 end)
        game("GetGameModePromoGlobalString", function(id) return (record(id) or {}).promo or "" end)
        game("DoesGameModeHavePromo", function(id) return ((record(id) or {}).promo or "") ~= "" end)
        game("IsGameModeEnabled", enabled)
        game("IsClassAllowedForGameMode", function(id)
            local classes = current().classes
            return classes == nil or classes[id] == true
        end)
        local function displayed(index)
            local n = 0
            for _, row in ipairs(S.gameRules.modes or {}) do
                if not row.hidden then
                    n = n + 1
                    if n == index then return row.recordID end
                end
            end
            if index == nil then return S.gameRules.modes and n or S.gameRules.displayedCount or 0 end
        end
        game("GetNumDisplayedGameModes", function() return displayed() end)
        game("GetDisplayedGameModeRecordIDAtIndex", displayed)
        game("AutoConnectToGameModeRealm", function(id) if enabled(id) then S.gameRules.requestedRecordID = id end end)
        game("AccountHasSDEnabled", function() return S.gameRules.sdEnabled == true end)
        game("IsSDHDToggleEnabled", function() return S.gameRules.sdHDToggleEnabled == true end)
        game("SetSDHDToggleValue", function(on, where)
            if S.gameRules.sdHDToggleEnabled then S.gameRules.sdEnabled, S.gameRules.sdUsageLocation = on, where end
        end)
        local function preset(value)
            if value == 0 or value == 1 then S.gameRules.preset = value end
        end
        game("GetForeverExperiencePreset", function() return S.gameRules.preset or 1 end)
        game("SetForeverExperiencePresetPreLogin", preset)
        game("SetForeverExperiencePresetPostLogin", preset)
    end

    -- ===== specialization: the talent tabs of the character state; the spec group from the state =====
    local function tabs() local c = st.character and st.character.state and st.character.state(); return c and c.talents and c.talents.tabs or {} end
    -- 1 with and without points, wherever they are (measured on both clients), unless the state names another one.
    def("C_SpecializationInfo.GetSpecialization", function(inspect, pet)
        local character = st.character.state()
        if pet then return character.pet and character.pet.selectedSpec or 1 end -- never the player's
        local talents = character.talents
        if talents and talents.selectedSpec then return talents.selectedSpec end
        return 1
    end, "capi-state")
    def("C_SpecializationInfo.GetSpecializationInfo", st.character.specializationInfo, "capi-state")
    def("C_SpecializationInfo.SetActiveSpecGroup", function(i)
        if type(i) ~= "number" or i % 1 ~= 0 or i < 1 or i > S.numSpecGroups or i == S.specGroup then return end
        local old = S.specGroup
        S.specGroup = i
        local c = st.character.state()
        if c.talents then c.talents.activeGroup = i end
        if c.traits and c.traits.combatConfigs then c.traits.activeConfigID = c.traits.combatConfigs[i] end
        if st.fireEvent then st.fireEvent("ACTIVE_TALENT_GROUP_CHANGED", i, old) end
    end, "capi-state")
    def("C_SpecializationInfo.GetSpecializationMasterySpells", function(i)
        local t = tabs()[i]
        return copy(t and t.masterySpells or {})
    end, "capi-state")
    def("GetSpecializationInfoForSpecID", function(id)
        for i, t in ipairs(tabs()) do
            if (t.id or i) == id then
                local spells = t.masterySpells or {}
                return id, t.name, t.description, t.icon, t.role, t.recommended, t.allowedForBoost, spells[1], spells[2]
            end
        end
    end, "capi-state")
    local function selectSpec(i)
        local t = tabs()[i]
        if not t or t.isUnlocked == false then return false end
        local c = st.character.state()
        c.talents.selectedSpec, c.player.specID = i, t.id or i
        if st.fireEvent then st.fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player") end
        return true
    end
    def("C_SpecializationInfo.SetSpecialization", selectSpec, "capi-state")
    def("SetSpecialization", function(i, pet) if not pet then selectSpec(i) end end, "capi-state")
    -- The classes' specialization counts: three talent trees for each Era class; the mainline table (wiki: API GetNumSpecializationsForClassID).
    -- Forever measured (CTProbe v19, Forever 1.60.1, gap S6): one specialization for each of the nine classes that exist and none for the Death Knight (6), Monk (10),
    -- Demon Hunter (12) and Evoker (13); Era keeps three trees (gap S3 reads the same call: Era, classes 1 to 5, 7 to 9 and 11).
    local SPECS = { era = { 3, 3, 3, 3, 3, nil, 3, 3, 3, nil, 3 }, forever = { 1, 1, 1, 1, 1, 0, 1, 1, 1, 0, 1, 0, 0 } }
    def("C_SpecializationInfo.GetNumSpecializationsForClassID", function(classID) return (SPECS[client] or SPECS.era)[tonumber(classID)] or 0 end, "census-data")
    def("C_SpecializationInfo.GetActiveSpecGroup", function() return S.specGroup end, "capi-state")
    def("C_SpecializationInfo.GetNumSpecGroups", function() return S.numSpecGroups end, "capi-state")
    def("GetActiveSpecGroup", function() return S.specGroup end, "capi-state")
    -- Era 1.15.9 has GetNumSpecGroups, but the call raises (measured, CTProbe v19, gap S8); Forever 1.60.1 answers the count.
    def("GetNumSpecGroups", function(inspect)
        if client == "forever" and inspect then return 0 end -- measured
        if client == "era" then error("Script_GetNumSpecGroups: API unsupported in this version of World of Warcraft.", 2) end
        return S.numSpecGroups
    end, "capi-state")
    -- The Classic names of the same groups: ctx.character's talents.groups and talents.activeGroup set them (tests/fake_character.lua).
    def("GetActiveTalentGroup", function() return S.specGroup end, "capi-state")
    def("GetNumTalentGroups", function() return S.numSpecGroups end, "capi-state")

    -- ===== flags =====
    def("C_PvP.IsWarModeDesired", function() return S.warMode == true end, "capi-state")
    def("C_PetBattles.IsInBattle", function() return S.petBattle == true or type(S.petBattle) == "table" end, "capi-state")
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
    -- Resolve the current book first. Never retain a fixture row across character updates.
    function st.lookupSpell(x)
        local id, name
        if type(x) == "number" then id = x
        elseif type(x) == "string" then
            id = tonumber(x:match("spell:(%d+)") or x:match("^%s*(%d+)%s*$"))
            if not id then name = x:lower() end
        else return end
        for _, tab in ipairs(st.character.state().spellbook.tabs) do
            for _, row in ipairs(tab.spells or {}) do
                if row.id == id or (name and row.name:lower() == name) then return row.id, row, true end
            end
        end
        id = id or spellByName[name]
        return id, spells[id]
    end
    -- Doc: GetSpellIDForSpellIdentifier(spellIdentifier) takes an id, a name or a link; a name or id the data lacks answers nothing.
    def("C_Spell.GetSpellIDForSpellIdentifier", function(x)
        local id, row = st.lookupSpell(x)
        if id and (type(x) == "number" or row) and not st.missingSpell(id) then return id end
    end, "census-data")
    def("C_Spell.IsSpellDataCached", function(x) local _, row = st.lookupSpell(x); return row ~= nil end, "census-data")
    -- Wiki: API GetSpellLink: |cff71d5ff|Hspell:id:0|h[name]|h|r. The name has the rank in it, "Fireball (Rank 1)" (measured on Forever).
    function st.spellLink(id, s)
        local rank = s.rank or C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id)
        rank = type(rank) == "string" and rank:find("%d") and " (" .. rank .. ")" or ""
        return ("|cff71d5ff|Hspell:%d:0|h[%s%s]|h|r"):format(id, s.name, rank)
    end
    def("C_Spell.GetSpellLink", function(x, glyphID)
        local id, s = st.lookupSpell(x)
        -- CTProbe measured these two glyph combinations only. Era accepts both.
        if client == "forever" and id == 1 and (glyphID == 1 or glyphID == 2) then return end
        if client == "era" then if s and s.name then return s.name end; return end -- Era has no spell links: the name alone (measured)
        if s and s.name then return st.spellLink(id, s) end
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
        -- SecondsFormatterAPI accepts either a fixed setting or a curve for each band and count.
        local function value(key, seconds, default)
            local curve = cfg[key .. "Curve"]
            if curve then return curve:Evaluate(seconds) end
            return tonumber(cfg[key]) or default
        end
        function f:EvaluateMaxInterval(seconds) return value("MaxInterval", seconds, 3) end
        function f:EvaluateMinInterval(seconds) return value("MinInterval", seconds, 0) end
        function f:EvaluateDesiredUnitCount(seconds) return value("DesiredUnitCount", seconds, 2) end
        function f:Format(seconds)
            seconds = tonumber(seconds) or 0
            local total = cfg.Rounding == 1 and math.floor(seconds) or math.ceil(seconds)
            if total <= 0 then return self:FormatZero() end
            local first = 4 - math.max(0, math.min(3, math.floor(self:EvaluateMaxInterval(seconds))))
            local last = 4 - math.max(0, math.min(3, math.floor(self:EvaluateMinInterval(seconds))))
            while first < last and total < UNITS[first][1] do first = first + 1 end
            last = math.min(last, first + math.floor(self:EvaluateDesiredUnitCount(seconds)) - 1)
            if cfg.CanRoundUpLastUnit and last >= first then
                local scale = UNITS[last][1]
                total = math.ceil(total / scale) * scale
            end
            local parts = {}
            for i = first, last do
                local unit = UNITS[i]
                local n = math.floor(total / unit[1])
                total = total - n * unit[1]
                parts[#parts + 1] = unitText(unit, n)
            end
            return table.concat(parts, " ")
        end
        function f:FormatZero() return unitText(UNITS[4], 0) end
        return setmetatable(f, { __index = function(_, k)
            local op, key = tostring(k):match("^([SG]et)(%u.*)$")
            if op == "Set" then return function(_, v) cfg[key] = v end end
            if op == "Get" then return function() return cfg[key] end end
        end })
    end, "census-data")
    return d
end
