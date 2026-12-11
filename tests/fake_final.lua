-- Offline level 9 (feat/bar-final): state models for calls addons make that no other fake file answers. Each answers FROM state or computes from
-- data (the character state st.character, the CVars, the item database, the census templates): the coverage report counts them modeled (source
-- "fake_final.lua"). Where the state holds nothing, a recording or a measured value fills the answer (tests/fake_recorded.lua, fake_measured.lua).
-- Areas this file adds to the character state S (a test sets them through ctx.character's state): sounds, portraits, journal, flyouts, trainer,
-- raidFrameSettings, encounterTimeline. A reset drops them with the rest of S.
--
-- return function(env) -> defs, as tests/fake_defaults.lua does. env.finalOverride lists the names that replace a picked answer of fake_defaults.lua
-- (the harness does this, H.level8). Each cites the wiki ("API <name>") or Blizzard's source (wow-ui-source).
return function(env)
    local st, client = env.st, env.client
    local d = {}
    env.finalOverride = {}
    local function lookup(path)
        local v = _G
        for part in path:gmatch("[^%.]+") do
            if type(v) ~= "table" then return nil end
            v = rawget(v, part)
        end
        return v
    end
    local function call(path, ...) local f = lookup(path); if type(f) == "function" then return f(...) end end
    local function S() return st.character and st.character.state and st.character.state() or nil end
    local function area(name, make)
        local s = S()
        if not s then return make and make() or {} end
        if s[name] == nil then s[name] = make and make() or {} end
        return s[name]
    end
    local function def(path, fn, replaces) d[path] = fn; if replaces then env.finalOverride[path] = true end end
    local function fire(name, ...) if st.fireEvent then st.fireEvent(name, ...) end end
    -- The game answers a data request after the call returns (wiki: event ITEM_DATA_LOAD_RESULT, SPELL_DATA_LOAD_RESULT).
    local function later(fn)
        local t = rawget(_G, "C_Timer")
        if type(t) == "table" and type(t.After) == "function" then t.After(0, fn) else fn() end
    end

    ---------------------------------------------------------------- sounds and portraits
    -- wiki: API StopSound(soundHandle [, fadeoutTime]): the handle PlaySound gave. The area keeps the handles stopped and their fade times.
    def("StopSound", function(handle, fade)
        if type(handle) ~= "number" then return end
        area("sounds").stopped = area("sounds").stopped or {}
        area("sounds").stopped[handle] = fade or 0
    end)
    -- wiki: API SetPortraitTexture(textureObject, unit): the texture shows the unit's portrait, none for a unit that does not exist. Keyed by the texture.
    local portraits = {}
    def("SetPortraitTexture", function(texture, unit)
        if type(texture) ~= "table" then return end
        if call("UnitExists", unit) then
            portraits[texture] = { unit = unit, guid = call("UnitGUID", unit) }
            if texture.SetTexCoord then texture:SetTexCoord(0, 1, 0, 1) end
        else
            portraits[texture] = nil
        end
        area("portraits")[texture] = portraits[texture]
    end)
    -- wiki: API SetPortraitToTexture(texture, asset): shows a texture file or id as the portrait, the whole image.
    def("SetPortraitToTexture", function(texture, asset)
        if type(texture) ~= "table" then return end
        portraits[texture] = nil
        if texture.SetTexture then texture:SetTexture(asset) end
        if texture.SetTexCoord then texture:SetTexCoord(0, 1, 0, 1) end
        area("portraits")[texture] = nil
    end)

    ---------------------------------------------------------------- specialization and talents (the tabs of the character state)
    -- The role of each specialization by class, in the order of the specialization index (wiki: API GetSpecializationRole, GetSpecializationInfoForClassID).
    local ROLES = {
        WARRIOR = { "DAMAGER", "DAMAGER", "TANK" }, PALADIN = { "HEALER", "TANK", "DAMAGER" }, HUNTER = { "DAMAGER", "DAMAGER", "DAMAGER" },
        ROGUE = { "DAMAGER", "DAMAGER", "DAMAGER" }, PRIEST = { "HEALER", "HEALER", "DAMAGER" }, DEATHKNIGHT = { "TANK", "DAMAGER", "DAMAGER" },
        SHAMAN = { "DAMAGER", "DAMAGER", "HEALER" }, MAGE = { "DAMAGER", "DAMAGER", "DAMAGER" }, WARLOCK = { "DAMAGER", "DAMAGER", "DAMAGER" },
        MONK = { "TANK", "HEALER", "DAMAGER" }, DRUID = { "DAMAGER", "DAMAGER", "TANK", "HEALER" }, DEMONHUNTER = { "DAMAGER", "TANK" },
        EVOKER = { "DAMAGER", "HEALER", "DAMAGER" },
    }
    -- Classic Era's druid has Balance, Feral Combat and Restoration; its trees have no tank flag, so only the caster and healer tabs answer a role.
    local ERA_ROLES = { DRUID = { "DAMAGER", "DAMAGER", "HEALER" } }
    local function tabs() local s = S(); return s and s.talents and s.talents.tabs or {} end
    local function specIndex(i)
        if type(i) == "number" then return i end
        return call("C_SpecializationInfo.GetSpecialization") or call("GetPrimaryTalentTree")
    end
    def("GetSpecializationRole", function(index)
        local i = specIndex(index)
        if not i then return nil end
        local tab = tabs()[i]
        if tab and tab.role then return tab.role end
        local class = select(2, call("UnitClass", "player"))
        local list = (client == "era" and ERA_ROLES[class]) or ROLES[class]
        return list and list[i] or nil
    end)
    -- wiki: API GetNumSpecializations: the number of specializations of the player's class (the talent tabs the state holds, else the class count).
    def("GetNumSpecializations", function()
        local n = #tabs()
        if n > 0 then return n end
        local classID = select(3, call("UnitClass", "player"))
        return call("C_SpecializationInfo.GetNumSpecializationsForClassID", classID) or 0
    end)
    -- wiki: API GetTalentGroupRole(group): the role of the specialization the group has spent the most points in; the state keeps one set of points.
    def("GetTalentGroupRole", function(group)
        local g = tonumber(group)
        if g and g ~= (call("GetActiveTalentGroup") or 1) then return nil end
        return call("GetSpecializationRole")
    end)
    -- wiki: API GetTalentInfoByID(talentID [, specGroup]): found in the tabs by the talent's id; nothing for an id the state lacks.
    def("GetTalentInfoByID", function(id)
        for ti, tab in ipairs(tabs()) do
            for i, t in ipairs(tab.talents or {}) do
                if t.id == id or t.talentID == id then
                    return t.id or id, t.name, t.icon or t.texture, (t.rank or 0) > 0, true, t.spellID, t.tier, t.column, ti, i
                end
            end
        end
    end)
    -- wiki: API AddPreviewTalentPoints(tab, index, delta, isInspect, group): points added in the preview, kept in the area until they are applied.
    def("AddPreviewTalentPoints", function(tab, index, delta, inspect, group)
        local t = tabs()[tonumber(tab)]
        local talent = t and t.talents and t.talents[tonumber(index)]
        if not talent or type(delta) ~= "number" then return end
        local pre = area("talentPreview")
        local key = tab .. ":" .. index
        local max = talent.maxRank or 5
        pre[key] = math.max(0, math.min(max - (talent.rank or 0), (pre[key] or 0) + delta))
        fire("PREVIEW_TALENT_POINTS_CHANGED", tab, index, pre[key])
    end)

    ---------------------------------------------------------------- unit state
    -- wiki: API UnitGetDetailedHealPrediction(unit [, healer]): the heals on their way, own and others', the absorbs, from the unit's state.
    def("UnitGetDetailedHealPrediction", function(unit, healer)
        local total = call("UnitGetIncomingHeals", unit) or 0
        local mine = healer and call("UnitGetIncomingHeals", unit, healer) or 0
        local absorb = call("UnitGetTotalAbsorbs", unit) or 0
        local healAbsorb = call("UnitGetTotalHealAbsorbs", unit) or 0
        return mine, math.max(0, total - mine), absorb, healAbsorb, 1
    end)
    -- wiki: API UnitBattlePetLevel(unit): the level of a battle pet unit; a unit outside a pet battle has none (0).
    def("UnitBattlePetLevel", function(unit)
        local battle = call("C_PetBattles.IsInBattle")
        if battle then return call("UnitLevel", unit) or 0 end
        return 0
    end, true)
    -- wiki: API UnitSelectionType(unit [, useExtendedColors]): 0 hostile, 1 unfriendly, 2 neutral, 3 friendly, 4 player (5 with extended colors), 6 party,
    -- 9 dead (extended only); a unit that does not exist answers 4 (5 extended). The reaction is the unit's UnitReaction toward the player.
    local function selectionType(unit, extended)
        if not call("UnitExists", unit) then return extended and 5 or 4 end
        local isPlayer = call("UnitIsUnit", unit, "player")
        if extended and not isPlayer and call("UnitIsDeadOrGhost", unit) then return 9 end
        if isPlayer then return extended and 5 or 4 end
        if call("UnitInParty", unit) or call("UnitInRaid", unit) then return 6 end
        local reaction = call("UnitReaction", unit, "player")
        if not reaction then return call("UnitCanAttack", "player", unit) and 0 or 3 end
        if reaction <= 2 then return 0 elseif reaction == 3 then return 1 elseif reaction == 4 then return 2 end
        return 3
    end
    -- wiki: API UnitSelectionColor examples give player 0,0,1 and a friendly NPC 0,1,0; the rest are the red, orange, yellow and grey of the circle types
    -- Measured (CTProbe v19, Era 1.15.9 and Forever 1.60.1, gap U6): a friendly NPC 0,1,0; a neutral, tapped or dead mob 1,1,0 (type 2); the player 0,0,1 and, with
    -- extended colors, 0.37647059559822, 0.37647059559822, 1; a dead mob with extended colors the grey 0.50196081399918. Measured (CTProbe v20,
    -- Era 1.15.9 and Forever 1.60.1, gap U6): a hostile mob (reaction 2) is type 0 and red 1,0,0; an attackable neutral mob (reaction 4) is type 2 and 1,1,0.
    -- Orange (unfriendly) and party blue are chosen (gap U6): no unfriendly mob was read (the colors sit in HighlightColor.db2, which no census holds).
    local SELECTION_COLORS = { [0] = { 1, 0, 0 }, { 1, 0.5, 0 }, { 1, 1, 0 }, { 0, 1, 0 }, { 0, 0, 1 }, { 0.37647059559822, 0.37647059559822, 1 }, { 0.667, 0.667, 1 }, nil, nil,
        { 0.50196081399918, 0.50196081399918, 0.50196081399918 } }
    def("UnitSelectionType", function(unit, extended) return selectionType(unit, extended) end)
    def("UnitSelectionColor", function(unit, extended)
        local c = SELECTION_COLORS[selectionType(unit, extended)] or SELECTION_COLORS[4]
        return c[1], c[2], c[3], 1
    end)
    -- wiki: API UnitInBattleground(unit): the unit's place in the battleground raid, nil outside one (the scoreboard of the pvp area holds the raid).
    def("UnitInBattleground", function(unit)
        local s = S()
        local scores = s and s.pvp and s.pvp.scores
        local name = call("UnitName", unit)
        if not scores or not name then return nil end
        for i, row in ipairs(scores) do if row.name == name then return i end end
        return nil
    end)

    ---------------------------------------------------------------- the cursor and data requests
    -- wiki: API C_Spell.PickupSpell(spell): the spell goes onto the cursor when the character knows it.
    def("C_Spell.PickupSpell", function(spell)
        local s = S()
        local id = tonumber(spell)
        if not id and type(spell) == "string" then local info = call("C_Spell.GetSpellInfo", spell); id = info and info.spellID end
        if not s or not id then return end
        local known = call("IsSpellKnown", id) or call("C_SpellBook.IsSpellKnown", id)
        if not known then return end
        s.cursor = { type = "spell", id = id, index = 1, bookType = "spell" }
        fire("CURSOR_CHANGED")
    end)
    -- wiki: API C_Spell.RequestLoadSpellData: the data arrives with SPELL_DATA_LOAD_RESULT, true when the client has data for the spell.
    def("C_Spell.RequestLoadSpellData", function(spellID)
        if type(spellID) ~= "number" then return end
        later(function()
            local info = call("C_Spell.GetSpellInfo", spellID)
            fire("SPELL_DATA_LOAD_RESULT", spellID, info ~= nil)
        end)
    end)
    -- Measured (CTProbe gaps M16, Forever 1.60.1.71309): C_QuestLog.RequestLoadQuestByID(1) answers nothing and QUEST_DATA_LOAD_RESULT(1, true) follows
    -- before the next OnUpdate, as the spell event does. Era has neither the function nor the event.
    def("C_QuestLog.RequestLoadQuestByID", function(questID)
        if type(questID) ~= "number" then return end
        later(function() fire("QUEST_DATA_LOAD_RESULT", questID, true) end)
    end)
    -- An item goes through the fake client's item queue, as C_Item.RequestLoadItemDataByID does (measured, CTProbe v11: ITEM_DATA_LOAD_RESULT(id, true) comes
    -- after the call returns, also for an item that has data, and its data is cached from then on), so an addon that asks again for an uncached item stops.
    def("C_Item.RequestLoadItemData", function(item)
        local id = call("C_Item.GetItemInfoInstant", item)
        if id and st.requestItem then st.requestItem(id, true) end
    end)

    ---------------------------------------------------------------- the trainer (area trainer: { services = { { name, rank, category, cost } }, filter = {} })
    -- wiki: API BuyTrainerService(index): learns the service for its cost when it is available and the money is enough.
    def("BuyTrainerService", function(index)
        local s = S()
        local t = s and s.trainer
        local service = t and t.services and t.services[tonumber(index)]
        if not service or service.category ~= "available" then return end
        local cost = service.cost or 0
        if (s.money or 0) < cost then return end
        s.money = (s.money or 0) - cost
        service.category = "used"
        fire("PLAYER_MONEY")
        fire("TRAINER_UPDATE")
    end)
    -- wiki: API SetTrainerServiceTypeFilter(type, enabled): the "available", "unavailable" and "used" filters; GetTrainerServiceTypeFilter reads them.
    def("SetTrainerServiceTypeFilter", function(kind, enabled)
        if type(kind) ~= "string" then return end
        area("trainer").filter = area("trainer").filter or {}
        area("trainer").filter[kind:lower()] = (enabled == 1 or enabled == true)
        fire("TRAINER_UPDATE")
    end)
    def("GetTrainerServiceTypeFilter", function(kind)
        local f = S() and S().trainer and S().trainer.filter
        local v = f and type(kind) == "string" and f[kind:lower()]
        if v == nil then return 1 end
        return v and 1 or 0
    end)

    ---------------------------------------------------------------- the Encounter Journal (area journal: { tiers = { { name, instances = { ... } } }, tier = 1 })
    -- instance = { id, name, description, bgImage, buttonImage1, loreImage, buttonImage2, dungeonAreaMapID, link, shouldDisplayDifficulty, mapID,
    -- isRaid, encounters = { { id, name, description, link, rootSectionID, creatures = { { id, name, description, displayInfo, iconImage } } } } }
    local function journal() return area("journal", function() return { tiers = {}, tier = 1 } end) end
    def("EJ_GetNumTiers", function() return #journal().tiers end)
    def("EJ_GetTierInfo", function(i) local t = journal().tiers[tonumber(i)]; if t then return t.name, t.link end end)
    local function instances(isRaid)
        local t = journal().tiers[journal().tier or 1]
        local out = {}
        for _, inst in ipairs(t and t.instances or {}) do
            if (inst.isRaid and true or false) == (isRaid and true or false) then out[#out + 1] = inst end
        end
        return out
    end
    local function instInfo(i)
        return i.id, i.name, i.description, i.bgImage, i.buttonImage1, i.loreImage, i.buttonImage2, i.dungeonAreaMapID, i.link,
            i.shouldDisplayDifficulty, i.mapID
    end
    def("EJ_GetInstanceByIndex", function(index, isRaid) local i = instances(isRaid)[tonumber(index)]; if i then return instInfo(i) end end)
    local function findInstance(id)
        for _, t in ipairs(journal().tiers) do for _, i in ipairs(t.instances or {}) do if i.id == id then return i end end end
    end
    def("EJ_GetInstanceInfo", function(id)
        local i = findInstance(id or journal().instanceID)
        if i then return i.name, i.description, i.bgImage, i.buttonImage1, i.loreImage, i.buttonImage2, i.dungeonAreaMapID, i.link, i.shouldDisplayDifficulty, i.mapID end
    end)
    local function findEncounter(id)
        for _, t in ipairs(journal().tiers) do
            for _, i in ipairs(t.instances or {}) do for _, e in ipairs(i.encounters or {}) do if e.id == id then return e, i end end end
        end
    end
    def("EJ_GetEncounterInfo", function(id)
        local e, i = findEncounter(id)
        if e then return e.name, e.description, id, e.rootSectionID, e.link, i.id, id, i.mapID end
    end)
    def("EJ_GetEncounterInfoByIndex", function(index, instanceID)
        local i = findInstance(instanceID or journal().instanceID)
        local e = i and i.encounters and i.encounters[tonumber(index)]
        if e then return e.name, e.description, e.id, e.rootSectionID, e.link, i.id, e.id, i.mapID end
    end)
    def("EJ_GetCreatureInfo", function(index, encounterID)
        local e = findEncounter(encounterID or journal().encounterID)
        local c = e and e.creatures and e.creatures[tonumber(index)]
        if c then return c.id, c.name, c.description, c.displayInfo, c.iconImage, c.uiModelSceneID end
    end)
    -- wiki: API C_EncounterJournal.GetSectionInfo(sectionID): the section the state holds (journal.sections[id]).
    def("C_EncounterJournal.GetSectionInfo", function(id) return journal().sections and journal().sections[id] end, true)

    ---------------------------------------------------------------- spell flyouts (area flyouts: { [id] = { name, description, slots = { spellID, ... } } })
    local function flyouts() return area("flyouts") end
    def("GetFlyoutInfo", function(id)
        local f = flyouts()[id]
        if not f then return nil, nil, 0, false end
        local known = false
        for _, sid in ipairs(f.slots or {}) do if call("IsSpellKnown", sid) then known = true end end
        return f.name, f.description, #(f.slots or {}), known
    end)
    def("GetFlyoutSlotInfo", function(id, slot)
        local f = flyouts()[id]
        local spell = f and f.slots and f.slots[tonumber(slot)]
        if not spell then return nil, nil, false, nil end
        local info = call("C_Spell.GetSpellInfo", spell)
        return spell, spell, call("IsSpellKnown", spell) and true or false, info and info.name, nil
    end)

    ---------------------------------------------------------------- items
    -- wiki: API C_Item.GetItemFamily: the bag family bits the item fits (quiver 1, ammo pouch 2, soul bag 4, leatherworking 8, herb 32, enchanting 64,
    -- engineering 128, gem 512, mining 1024), from the item's class and subclass in the item database; nothing for an item it lacks.
    def("C_Item.GetItemFamily", function(item)
        local id, _, _, _, _, classID, subClassID = call("C_Item.GetItemInfoInstant", item)
        if not id then return nil end
        if classID == 6 then return subClassID == 2 and 1 or subClassID == 3 and 2 or 0 end -- projectile: arrow, bullet
        if classID == 3 then return 512 end -- gem
        if classID == 7 then
            local by = { [4] = 8, [6] = 32, [7] = 1024, [8] = 64, [3] = 128, [1] = 128 }
            return by[subClassID] or 0
        end
        return 0
    end, true)
    -- wiki: API C_Container.GetContainerItemQuestInfo(bag, slot): { isQuestItem, questID, isActive }; a quest-class item (class 12) is a quest item.
    def("C_Container.GetContainerItemQuestInfo", function(bag, slot)
        local link = call("C_Container.GetContainerItemLink", bag, slot)
        local classID = link and select(6, call("C_Item.GetItemInfoInstant", link))
        return { isQuestItem = classID == 12, isActive = false } -- the struct is not nilable: an empty slot is no quest item
    end)
    -- wiki: API C_Item.GetItemLink(itemLocation): the link of the item in the bag slot or the equipment slot the location names.
    def("C_Item.GetItemLink", function(loc)
        if type(loc) ~= "table" then return nil end
        if loc.bagID and loc.slotIndex then return call("C_Container.GetContainerItemLink", loc.bagID, loc.slotIndex) end
        if loc.equipmentSlotIndex then return call("GetInventoryItemLink", "player", loc.equipmentSlotIndex) end
    end, true)
    -- An item's GUID names its place: "Item-0-0-" and the place as hex (bag + 2) * 65536 + slot, the worn items in bag -1. The model keeps no GUID of its own
    -- (the game's are opaque and not measured); wiki: API C_Item.GetItemGUID, GetItemIDByGUID, GetItemLinkByGUID (gap U9).
    -- Measured (CTProbe v19, Era 1.15.9 and Forever 1.60.1, gap U9): a GUID is 28 characters, "Item-", a four digit server, "-0-" and 16 hex digits.
    local function guidOf(bag, slot) return ("Item-0000-0-%016X"):format((bag + 2) * 65536 + slot) end
    local function placeOf(guid)
        local n = type(guid) == "string" and tonumber(guid:match("^Item%-%d%d%d%d%-0%-(%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x)$") or "", 16)
        if not n then return nil end
        return math.floor(n / 65536) - 2, n % 65536
    end
    local function itemAt(bag, slot)
        if bag == -1 then return call("GetInventoryItemID", "player", slot), call("GetInventoryItemLink", "player", slot) end
        return call("C_Container.GetContainerItemID", bag, slot), call("C_Container.GetContainerItemLink", bag, slot)
    end
    def("C_Item.GetItemGUID", function(loc)
        if type(loc) ~= "table" then return nil end
        local bag, slot = loc.bagID, loc.slotIndex
        if loc.equipmentSlotIndex then bag, slot = -1, loc.equipmentSlotIndex end
        if not (bag and slot) then return nil end
        if itemAt(bag, slot) == nil then return nil end
        return guidOf(bag, slot)
    end, true)
    def("C_Item.GetItemLinkByGUID", function(guid) local bag, slot = placeOf(guid); if bag then return (select(2, itemAt(bag, slot))) end end, true)
    -- A GUID that names no item answers one nil (measured on Forever 1.60.1; Era has no such call).
    def("C_Item.GetItemIDByGUID", function(guid) local bag, slot = placeOf(guid); if bag then return (itemAt(bag, slot)) end; return nil end, true)

    ---------------------------------------------------------------- game logic
    -- wiki: API C_CurveUtil.EvaluateColorValueFromBoolean(boolean, valueIfTrue, valueIfFalse): the value that matches the boolean.
    def("C_CurveUtil.EvaluateColorValueFromBoolean", function(flag, whenTrue, whenFalse)
        if flag then return whenTrue end
        return whenFalse
    end, true)
    -- wiki: API C_CombatLog.GetCurrentEventInfo: the same answer CombatLogGetCurrentEventInfo gives.
    def("C_CombatLog.GetCurrentEventInfo", function(...) return call("CombatLogGetCurrentEventInfo", ...) end)
    -- wiki: API C_CVar.GetCVarInfo(name): value, default, account-stored, character-stored, locked, secure, read-only; from the CVar state.
    def("C_CVar.GetCVarInfo", function(name)
        local value = call("C_CVar.GetCVar", name)
        if value == nil then return nil end
        return value, call("C_CVar.GetCVarDefault", name), false, false, false, false, false
    end, true)

    ---------------------------------------------------------------- the raid frame manager and encounter timeline: settings the call keeps
    def("CompactRaidFrameManager_SetSetting", function(name, value)
        if type(name) ~= "string" then return end
        area("raidFrameSettings")[name] = value
        fire("COMPACT_UNIT_FRAME_PROFILES_LOADED")
    end)
    -- SetViewType writes the encounters area, where C_EncounterTimeline.GetViewType reads it (tests/fake_capi_state.lua).
    def("C_EncounterTimeline.SetViewType", function(viewType) area("encounters").viewType = viewType; fire("ENCOUNTER_TIMELINE_VIEW_ACTIVATED", viewType) end)
    def("C_EncounterTimeline.SetEventIconTextures", function(eventID, mask) area("encounterTimeline").icons = area("encounterTimeline").icons or {}; area("encounterTimeline").icons[eventID] = mask end)
    def("C_EncounterEvents.SetEventColor", function(eventID, color) area("encounterEvents").colors = area("encounterEvents").colors or {}; area("encounterEvents").colors[eventID] = color end)
    def("C_EncounterEvents.SetEventSound", function(eventID, trigger, sound) area("encounterEvents").sounds = area("encounterEvents").sounds or {}; area("encounterEvents").sounds[tostring(eventID) .. ":" .. tostring(trigger)] = sound end)

    ---------------------------------------------------------------- spellbook
    -- wiki: API C_Spell.GetOverrideSpell: the spell id of the active version of the spell, the id itself when no override replaces it. The state
    -- keeps the overrides (spellOverrides = { [baseID] = overrideID }).
    def("C_Spell.GetOverrideSpell", function(spell)
        local id = tonumber(spell)
        if not id and type(spell) == "string" then local info = call("C_Spell.GetSpellInfo", spell); id = info and info.spellID end
        if not id then return nil end
        local o = S() and S().spellOverrides
        return o and o[id] or id
    end)
    -- wiki: API C_SpellBook.IsSpellKnownOrInSpellBook(spellID [, spellBank [, includeOverrides]]): known, or in a spellbook slot, or its override is.
    def("C_SpellBook.IsSpellKnownOrInSpellBook", function(id, bank, includeOverrides)
        if type(id) ~= "number" then return false end
        local function present(x) return (call("IsSpellKnown", x) or call("C_SpellBook.FindSpellBookSlotBySpellID", x, bank) ~= nil) and true or false end
        if present(id) then return true end
        local o = S() and S().spellOverrides
        return includeOverrides ~= false and o ~= nil and o[id] ~= nil and present(o[id])
    end)
    -- wiki: API C_SpellBook.GetSpellBookItemType(slot, bank): itemType (1 spell), the base spell id, the overriding spell id; from the slot's item info.
    def("C_SpellBook.GetSpellBookItemType", function(slot, bank)
        local info = call("C_SpellBook.GetSpellBookItemInfo", slot, bank)
        if type(info) ~= "table" then return nil end
        return info.itemType, info.actionID, info.spellID
    end)

    ---------------------------------------------------------------- tracking, waypoints, nameplates, cinematics, taxi
    -- wiki: API C_SuperTrack.SetSuperTrackedUserWaypoint(superTracked): whether the user waypoint is tracked; IsSuperTrackingUserWaypoint reads it.
    def("C_SuperTrack.SetSuperTrackedUserWaypoint", function(on)
        local a = area("supertrack")
        local before = a.userWaypoint
        a.userWaypoint = on and true or false
        if before ~= a.userWaypoint then fire("SUPER_TRACKING_CHANGED") end
    end)
    def("C_SuperTrack.IsSuperTrackingUserWaypoint", function() return area("supertrack").userWaypoint == true end)
    -- wiki: API C_NamePlateManager.SetNamePlateHitTestInsets(type, left, right, top, bottom): the insets of each nameplate type's click area.
    def("C_NamePlateManager.SetNamePlateHitTestInsets", function(kind, left, right, top, bottom)
        local a = area("nameplateInsets")
        a[kind or 0] = { left or 0, right or 0, top or 0, bottom or 0 }
    end)
    def("C_NamePlateManager.GetNamePlateHitTestInsets", function(kind)
        local v = area("nameplateInsets")[kind or 0]
        if v then return v[1], v[2], v[3], v[4] end
        return 0, 0, 0, 0
    end)
    -- wiki: API C_ContentTracking.GetTrackedIDs(type): the ids tracked for the type; StartTracking and StopTracking change the set the area keeps.
    def("C_ContentTracking.GetTrackedIDs", function(kind)
        local ids = {}
        for id in pairs(area("tracking")[kind] or {}) do ids[#ids + 1] = id end
        table.sort(ids)
        return ids
    end, true)
    def("C_ContentTracking.StartTracking", function(kind, id)
        local a = area("tracking"); a[kind] = a[kind] or {}; a[kind][id] = true
        fire("CONTENT_TRACKING_UPDATE", kind, id, true)
        return 0
    end)
    def("C_ContentTracking.StopTracking", function(kind, id)
        local a = area("tracking"); if a[kind] then a[kind][id] = nil end
        fire("CONTENT_TRACKING_UPDATE", kind, id, false)
    end)
    def("C_ContentTracking.IsTracking", function(kind, id) local a = area("tracking")[kind]; return a ~= nil and a[id] == true end)
    -- wiki: API StopCinematic: ends a playing cinematic (the cinematic area holds playing = true) and fires CINEMATIC_STOP.
    def("StopCinematic", function()
        local a = area("cinematic")
        if a.playing then a.playing = false; fire("CINEMATIC_STOP") end
    end)
    -- wiki: API TaxiRequestEarlyLanding: on a taxi flight the next node becomes the last stop (location.taxiEarlyLanding).
    def("TaxiRequestEarlyLanding", function()
        local s = S()
        if s and s.location and s.location.taxi then s.location.taxiEarlyLanding = true; fire("TAXIMAP_CLOSED") end
    end)
    -- wiki: API ConfirmAcceptQuest: accepts the quest a group member shares (the area quests keeps it in sharedQuest after QUEST_ACCEPT_CONFIRM).
    def("ConfirmAcceptQuest", function()
        local s = S()
        local shared = s and s.sharedQuest
        if not shared then return end
        s.quests = s.quests or {}
        s.quests[#s.quests + 1] = { id = shared.id, title = shared.title or ("Quest " .. tostring(shared.id)), level = shared.level or 1, objectives = {} }
        s.sharedQuest = nil
        if client == "era" then fire("QUEST_ACCEPTED", #s.quests, shared.id) else fire("QUEST_ACCEPTED", shared.id) end
        fire("QUEST_LOG_UPDATE")
    end)
    -- wiki: API HasArtifactEquipped: the main hand holds an item of Artifact quality (6) in the equipment state.
    def("HasArtifactEquipped", function()
        local s = S()
        local main = s and s.equipment and s.equipment[16]
        if type(main) ~= "table" then return false end
        local quality = main.quality or select(3, call("C_Item.GetItemInfo", main.id or main.link))
        return quality == 6
    end)
    -- wiki: API C_PvP.GetScoreInfo(index): the scoreboard row of the pvp area, nothing past the last one.
    def("C_PvP.GetScoreInfo", function(index)
        local s = S()
        local row = s and s.pvp and s.pvp.scores and s.pvp.scores[tonumber(index) or 0]
        if not row then return nil end
        local out = {}
        for k, v in pairs(row) do out[k] = v end
        return out
    end)
    -- wiki: API C_Reputation.GetGuildFactionData: the guild faction (id 1168) from the reputation state, nothing for an unguilded character.
    def("C_Reputation.GetGuildFactionData", function()
        local s = S()
        if not (s and s.guild) then return nil end
        for _, f in ipairs(s.reputation and s.reputation.factions or {}) do
            if f.factionID == 1168 or f.name == s.guild.name then
                return { factionID = 1168, name = f.name, description = f.description or "", reaction = f.standingID, currentReactionThreshold = f.min,
                    nextReactionThreshold = f.max, currentStanding = f.value }
            end
        end
        return nil
    end, true)

    ---------------------------------------------------------------- numbers and templates
    -- wiki: API AbbreviateLargeNumbers(number [, options]): options.breakpointData (largest first) of { breakpoint, abbreviation, significandDivisor,
    -- fractionDivisor, abbreviationIsGlobal }; Blizzard_FrameXMLUtil's AbbreviateNumbers computes floor(value / significandDivisor) / fractionDivisor
    -- and appends the abbreviation. Without breakpoint data it counts in thousands and millions (see below).
    def("AbbreviateLargeNumbers", function(value, options)
        if type(value) ~= "number" then return nil end
        local data = type(options) == "table" and options.breakpointData
        if type(data) ~= "table" then
            -- Without breakpoint data (measured by CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309, gap M8): from 100,000 the thousands (" K"), from
            -- 100,000,000 the millions (" M"), each as a whole number with no separator; below that BreakUpLargeNumbers (1234 on Era, 1,234 on Forever).
            if value >= 100000000 then return ("%d%s"):format(math.floor(value / 1000000), rawget(_G, "SECOND_NUMBER_CAP") or " M") end
            if value >= 100000 then return ("%d%s"):format(math.floor(value / 1000), rawget(_G, "FIRST_NUMBER_CAP") or " K") end
            return call("BreakUpLargeNumbers", value) or tostring(value)
        end
        for _, bp in ipairs(data) do
            if value >= (bp.breakpoint or 0) then
                local final = math.floor(value / (bp.significandDivisor or 1)) / (bp.fractionDivisor or 1)
                local abbr = bp.abbreviationIsGlobal and rawget(_G, bp.abbreviation) or bp.abbreviation or ""
                return tostring(final) .. abbr
            end
        end
        return tostring(math.floor(value))
    end)
    -- wiki: API CreateFontFamily(name, members): a font object named name whose font is the first member { alphabet, file, height, flags }; the members
    -- are kept on it for the alphabet the client uses.
    def("CreateFontFamily", function(name, members)
        if type(name) ~= "string" or type(members) ~= "table" or type(rawget(_G, "CreateFont")) ~= "function" then return nil end
        local font = _G.CreateFont(name)
        local first = members[1]
        if type(font) == "table" and type(first) == "table" and font.SetFont then font:SetFont(first.file, first.height or 12, first.flags or "") end
        if type(font) == "table" then font.members = members end
        return font
    end)
    -- wiki: API C_ChallengeMode.GetDungeonScoreRarityColor(score) and GetSpecificDungeonOverallScoreRarityColor(score): the color of the highest rarity step at or
    -- under the score. The steps are a season's data: the area challenge.scoreColors = { { score, r, g, b }, ... }. Classic Era has no Mythic+ and the idle
    -- character has no steps, so the color is nothing (Blizzard's UI falls back to HIGHLIGHT_FONT_COLOR, LFGList.lua:2081).
    local function rarityColor(score)
        local s = S()
        local steps = s and s.challenge and s.challenge.scoreColors
        if type(score) ~= "number" or type(steps) ~= "table" then return nil end
        local best
        for _, step in ipairs(steps) do if score >= step[1] and (not best or step[1] >= best[1]) then best = step end end
        if best and type(rawget(_G, "CreateColor")) == "function" then return _G.CreateColor(best[2], best[3], best[4], 1) end
        return nil
    end
    def("C_ChallengeMode.GetDungeonScoreRarityColor", rarityColor, true)
    def("C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor", rarityColor, true)
    -- wiki: API C_XMLUtil.GetTemplateInfo(name): the template's frame type, size and key values from the census templates the fake client builds from.
    def("C_XMLUtil.GetTemplateInfo", function(name)
        local frames = st.frames
        local t = type(name) == "string" and frames and (frames.addonTemplates and frames.addonTemplates[name] or frames.templates8 and frames.templates8[name])
        if type(t) ~= "table" then return nil end
        -- A template with no <Size> is 0 by 0, as a frame made from it is; ScrollBox's GetExtentFromInfo compares the height with 0.
        local info = { type = t.type, width = t.width or t.size and t.size[1] or 0, height = t.height or t.size and t.size[2] or 0, keyValues = {} }
        for _, kv in ipairs(t.keyValues or {}) do
            info.keyValues[#info.keyValues + 1] = { key = kv.key or kv[1], value = kv.value or kv[2], type = kv.type or kv[3] }
        end
        return info
    end, true)

    ---------------------------------------------------------------- duration objects (secret-value era): a span from the cooldown, charge, totem or aura state
    local function newDuration(start, total, mod)
        local u = rawget(_G, "C_DurationUtil")
        local mk = type(u) == "table" and u.CreateDuration
        if type(mk) ~= "function" then return nil end
        local o = mk()
        if start and total and total > 0 then o:SetTimeFromStart(start, total, mod or 1) end
        return o
    end
    -- wiki: API C_ActionBar.GetActionCooldownDuration(slot), GetActionChargeDuration(slot), GetActionLossOfControlCooldownDuration(slot): the span of the
    -- slot's cooldown, of its charge recharge and of its loss-of-control lock, nothing for an empty slot.
    def("C_ActionBar.GetActionCooldownDuration", function(slot)
        local info = call("C_ActionBar.GetActionCooldown", slot)
        if type(info) ~= "table" or not call("C_ActionBar.HasAction", slot) then return nil end -- an empty slot answers a table (gap S1), but no span
        return newDuration(info.startTime, info.duration, info.modRate)
    end)
    def("C_ActionBar.GetActionChargeDuration", function(slot)
        local info = call("C_ActionBar.GetActionCharges", slot)
        if type(info) ~= "table" then return nil end
        return newDuration(info.cooldownStartTime, info.cooldownDuration, info.chargeModRate)
    end)
    def("C_ActionBar.GetActionLossOfControlCooldownDuration", function(slot)
        local info = call("C_ActionBar.GetActionLossOfControlCooldown", slot)
        if type(info) == "table" then return newDuration(info.startTime, info.duration) end
        local start, duration = call("GetActionLossOfControlCooldown", slot)
        if type(start) == "number" then return newDuration(start, duration) end
        return nil
    end)
    -- wiki: API GetTotemDuration(slot): the span of the totem GetTotemInfo reports, nothing for an empty slot.
    def("GetTotemDuration", function(slot)
        local have, _, start, duration = call("GetTotemInfo", slot)
        if not have then return nil end
        return newDuration(start, duration)
    end)
    -- wiki: API C_UnitAuras.GetAuraDuration(unit, auraInstanceID): the span of the aura's data (expirationTime - duration to expirationTime).
    def("C_UnitAuras.GetAuraDuration", function(unit, auraInstanceID)
        local data = call("C_UnitAuras.GetAuraDataByAuraInstanceID", unit, auraInstanceID)
        if type(data) ~= "table" or not data.duration or data.duration <= 0 or not data.expirationTime then return nil end
        return newDuration(data.expirationTime - data.duration, data.duration)
    end, true)
    -- wiki: API C_UnitAuras.GetAuraDispelTypeColor(unit, auraInstanceID, curve): the color the curve gives the aura's dispel type; without a curve the
    -- color of Blizzard's DebuffTypeColor table (Blizzard_FrameXML) for the type's name.
    def("C_UnitAuras.GetAuraDispelTypeColor", function(unit, auraInstanceID, curve)
        local data = call("C_UnitAuras.GetAuraDataByAuraInstanceID", unit, auraInstanceID)
        if type(data) ~= "table" then return nil end
        local name = data.dispelName
        if type(curve) == "table" and type(curve.Evaluate) == "function" then
            local enum = rawget(_G, "Enum")
            local types = type(enum) == "table" and enum.SpellDispelType
            local n = name and type(types) == "table" and types[name] or 0
            return curve:Evaluate(n)
        end
        local c = rawget(_G, "DebuffTypeColor")
        c = type(c) == "table" and (c[name or "none"] or c.none)
        if c and type(rawget(_G, "CreateColor")) == "function" then return _G.CreateColor(c.r, c.g, c.b, c.a or 1) end
        return nil
    end, true)
    -- wiki: API C_UnitAuras.AddPrivateAuraAppliedSound / RemovePrivateAuraAppliedSound / SetPrivateWarningTextAnchor: the sounds registered by id and the
    -- anchor of the warning text, kept in the area privateAuras.
    def("C_UnitAuras.AddPrivateAuraAppliedSound", function(args)
        if type(args) ~= "table" then return nil end
        local a = area("privateAuras")
        a.sounds = a.sounds or {}
        a.nextSound = (a.nextSound or 0) + 1
        a.sounds[a.nextSound] = args
        return a.nextSound
    end)
    def("C_UnitAuras.RemovePrivateAuraAppliedSound", function(id) local a = area("privateAuras"); if a.sounds then a.sounds[id] = nil end end)
    def("C_UnitAuras.SetPrivateWarningTextAnchor", function(parent, anchor) local a = area("privateAuras"); a.warningParent, a.warningAnchor = parent, anchor end)

    ---------------------------------------------------------------- execution, popups, inspect, artifacts
    -- wiki: API issecure: true when the running code is secure. Code of Blizzard's own files is secure; code from anywhere else (an addon, the test) is not.
    -- The caller's chunk name tells which. Taint by a replaced game global is not read here (st.tainted holds the runner's own item gates).
    def("issecure", function()
        local info = debug.getinfo(2, "S")
        local source = info and info.source or ""
        return source:find("Interface/AddOns/Blizzard_", 1, true) ~= nil
    end)
    -- wiki: API RegisterUnitWatch(frame [, asState]), UnregisterUnitWatch(frame), UnitWatchRegistered(frame): the frames watched for their unit. The
    -- registry is the area unitWatch (frame to true); the fake client shows no frame by itself, so a watched frame is only recorded.
    def("RegisterUnitWatch", function(frame, asState)
        if type(frame) ~= "table" then return end
        area("unitWatch")[frame] = asState and "state" or true
    end, "noop")
    def("UnregisterUnitWatch", function(frame)
        if type(frame) == "table" then area("unitWatch")[frame] = nil end
    end, "noop")
    def("UnitWatchRegistered", function(frame) return type(frame) == "table" and area("unitWatch")[frame] ~= nil end)
    -- Blizzard_StaticPopup (StaticPopup_ForEachShownDialog): calls func(dialog) for each shown StaticPopup frame, in reverse when asked.
    def("StaticPopup_ForEachShownDialog", function(func, reverse)
        if type(func) ~= "function" then return end
        local first, last, step = 1, 4, 1
        if reverse then first, last, step = 4, 1, -1 end
        for i = first, last, step do
            local dialog = rawget(_G, "StaticPopup" .. i)
            if type(dialog) == "table" and dialog.IsShown and dialog:IsShown() then func(dialog) end
        end
    end)
    -- wiki: API C_SpecializationInfo.GetInspectSpecialization(unit): the specialization id of the unit; the player's own from the talent tabs, another
    -- unit's from GetInspectSpecialization when the inspect data holds it, 0 when nothing is known.
    def("C_SpecializationInfo.GetInspectSpecialization", function(unit)
        if call("UnitIsUnit", unit, "player") then
            local index = call("C_SpecializationInfo.GetSpecialization")
            return index and (call("C_SpecializationInfo.GetSpecializationInfo", index)) or 0
        end
        return call("GetInspectSpecialization", unit) or 0
    end)
    -- wiki: API C_ArtifactUI.IsEquippedArtifactDisabled: the equipped artifact is disabled when its item record says so (an artifact of another spec).
    def("C_ArtifactUI.IsEquippedArtifactDisabled", function()
        local s = S()
        local main = s and s.equipment and s.equipment[16]
        return type(main) == "table" and main.artifactDisabled == true
    end)
    ---------------------------------------------------------------- macro icons, console commands, trait export, scrapping, bind rules, achievements (feat/bar-forever-last)
    -- Measured (CTProbe v21, gap C2; tools/clients/macro-icons.json): GetMacroIcons and GetMacroItemIcons append the game's full picker icon list in
    -- real picker order to the given table and return it (Era: 1,106 / 4,532; Forever: 2,688 / 25,038).
    local measuredIcons
    local function loadMacroIcons()
        if measuredIcons then return measuredIcons end
        local root, load, io_ = env.root or ".", env.loadfile or loadfile, env.io or io
        local path = root .. "/tools/clients/macro-icons.json"
        local f = io_ and io_.open(path, "r")
        local chunk = load and load(root .. "/CheckThat/Model/Json.lua")
        if not (f and chunk) then error("GetMacroIcons: cannot read " .. (f and "CheckThat/Model/Json.lua" or path), 0) end
        local jns = {}
        chunk("CheckThat", jns)
        local ok, data = pcall(jns.Json.Decode, f:read("*a"))
        f:close()
        local entry = ok and type(data) == "table" and type(data.clients) == "table" and data.clients[client] or nil
        if type(entry) ~= "table" then error("GetMacroIcons: " .. path .. " has no icons for " .. tostring(client), 0) end
        measuredIcons = entry
        return measuredIcons
    end
    local function fillMeasuredIcons(fnName)
        return function(t)
            if type(t) ~= "table" then return nil end
            local list = loadMacroIcons()[fnName]
            for i = 1, #(list or {}) do t[#t + 1] = list[i] end
            return t
        end
    end
    def("GetMacroIcons", fillMeasuredIcons("GetMacroIcons"))
    def("GetMacroItemIcons", fillMeasuredIcons("GetMacroItemIcons"))
    -- wiki: API ConsoleGetAllCommands(): a list of ConsoleCommandInfo { command, help, category, commandType }.
    -- Measured (CTProbe v21, gap C1; tools/clients/console-commands.json): every command row the game listed (1,644 Era, 1,876 Forever) with its
    -- measured category, commandType and help text. Any extra CVar a test or addon set joins with Default category and empty help. Sorted by name.
    -- The file is read once for each client. A harness without root, loadfile or io reads from the working directory with the host's own, as
    -- fake_encoding does; a file that cannot be read or decoded raises an error, as the rows would otherwise vanish without a trace.
    local measuredRows
    local function measuredCommands()
        if measuredRows then return measuredRows end
        local root, load, io_ = env.root or ".", env.loadfile or loadfile, env.io or io
        local path = root .. "/tools/clients/console-commands.json"
        local f = io_ and io_.open(path, "r")
        local chunk = load and load(root .. "/CheckThat/Model/Json.lua")
        if not (f and chunk) then error("ConsoleGetAllCommands: cannot read " .. (f and "CheckThat/Model/Json.lua" or path), 0) end
        local jns = {}
        chunk("CheckThat", jns)
        local ok, data = pcall(jns.Json.Decode, f:read("*a"))
        f:close()
        local entry = ok and type(data) == "table" and type(data.clients) == "table" and data.clients[client] or nil
        if type(entry) ~= "table" or type(entry.commands) ~= "table" then error("ConsoleGetAllCommands: " .. path .. " has no commands for " .. tostring(client), 0) end
        measuredRows = entry.commands
        return measuredRows
    end
    def("ConsoleGetAllCommands", function()
        local names, seen = {}, {}
        for _, source in ipairs({ env.cvars or {}, st.cvars or {} }) do
            for name in pairs(source) do
                if type(name) == "string" and not seen[name:lower()] then seen[name:lower()] = true; names[#names + 1] = name end
            end
        end
        table.sort(names, function(a, b) return a:lower() < b:lower() end)
        local enum = rawget(_G, "Enum")
        local typ = type(enum) == "table" and type(enum.ConsoleCommandType) == "table" and enum.ConsoleCommandType.Cvar or 0
        local cat = type(enum) == "table" and type(enum.ConsoleCategory) == "table" and enum.ConsoleCategory.Default or 5
        local out, measured = {}, {}
        for _, row in ipairs(measuredCommands()) do
            if type(row) == "table" and type(row.command) == "string" then measured[row.command:lower()] = row end
        end
        for i, name in ipairs(names) do
            local row = measured[name:lower()]
            if row then measured[name:lower()] = nil end
            out[i] = { command = name, help = row and row.help or "", category = row and row.category or cat, commandType = row and row.commandType or typ }
        end
        for _, row in pairs(measured) do out[#out + 1] = { command = row.command, help = row.help or "", category = row.category, commandType = row.commandType } end
        table.sort(out, function(a, b) return a.command:lower() < b.command:lower() end)
        return out
    end)
    -- wiki: API C_Traits.GenerateImportString(configID); the layout of Blizzard_ClassTalentImportExport (ClassTalentImportExportMixin:WriteLoadoutContent):
    -- serialization version 2 (8 bits), specID (16), the tree hash (128 bits), then for every node of the tree in the tree's order: selected (1);
    -- if selected: purchased (1), partially ranked (1) and its ranks (6), choice node (1) and the selected entry's index (2). Written little-endian
    -- six bits to the character of the base64 alphabet. A config the state lacks gives "" (an empty loadout of the idle character has no tree).
    local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    def("C_Traits.GenerateImportString", function(configID)
        local tr = S() and S().traits
        local config = type(tr) == "table" and type(tr.configs) == "table" and tr.configs[configID] or nil
        if type(config) ~= "table" then return "" end
        local bits = {}
        local function put(value, width) for i = 0, width - 1 do bits[#bits + 1] = math.floor(value / 2 ^ i) % 2 end end
        put(2, 8); put(tonumber(config.specID) or 0, 16)
        local treeID = type(config.treeIDs) == "table" and config.treeIDs[1] or config.treeID
        local tree = type(tr.trees) == "table" and tr.trees[treeID] or nil
        local hash = type(tree) == "table" and type(tree.hash) == "table" and tree.hash or {}
        for i = 1, 16 do put(tonumber(hash[i]) or 0, 8) end
        for _, nodeID in ipairs(type(tree) == "table" and tree.nodes or {}) do
            local node = type(tr.nodes) == "table" and tr.nodes[nodeID] or {}
            local ranks = tonumber(node.ranksPurchased) or 0
            local active = tonumber(node.activeRank) or ranks
            local granted = active - ranks > 0
            local purchased = ranks > 0
            if granted or purchased then
                put(1, 1); put(purchased and 1 or 0, 1)
                if purchased then
                    local max = tonumber(node.maxRanks) or ranks
                    if ranks < max then put(1, 1); put(ranks, 6) else put(0, 1) end
                    local choice = type(node.entryIDs) == "table" and #node.entryIDs > 1
                    if choice then
                        put(1, 1)
                        local index = 0
                        for i, id in ipairs(node.entryIDs) do if node.activeEntry and node.activeEntry.entryID == id then index = i - 1 end end
                        put(index, 2)
                    else put(0, 1) end
                end
            else put(0, 1) end
        end
        local out = {}
        for i = 1, #bits, 6 do
            local v = 0
            for j = 0, 5 do v = v + (bits[i + j] or 0) * 2 ^ j end
            out[#out + 1] = B64:sub(v + 1, v + 1)
        end
        return table.concat(out)
    end)
    -- An ItemLocation names a bag slot or an equipment slot; the item there (nil for an empty place).
    local function itemAtLocation(loc)
        if type(loc) ~= "table" then return nil end
        if loc.equipmentSlotIndex then return itemAt(-1, loc.equipmentSlotIndex) end
        if loc.bagID and loc.slotIndex then return itemAt(loc.bagID, loc.slotIndex) end
    end
    -- wiki: API C_Item.CanScrapItem(itemLoc): true when the item is in a bag and the scrapping state marks its item id scrappable (the character state's
    -- scrapping area, { items = { [itemID] = true } }). A worn item, an empty place and an item no state names are not (false).
    def("C_Item.CanScrapItem", function(loc)
        if type(loc) ~= "table" or loc.equipmentSlotIndex then return false end
        local id = itemAtLocation(loc)
        local s = S() and S().scrapping
        return id ~= nil and type(s) == "table" and type(s.items) == "table" and s.items[id] == true
    end)
    -- wiki: API C_Item.IsBoundToAccountUntilEquip(itemLoc): true for an item in a bag that binds to the account until equipped (the bind type of its
    -- item record is 8, Enum.ItemBind.ToBnetAccountUntilEquipped); a worn item is bound already. False when the record has no bind type.
    def("C_Item.IsBoundToAccountUntilEquip", function(loc)
        if type(loc) ~= "table" or loc.equipmentSlotIndex then return false end
        local id, link = itemAtLocation(loc)
        if id == nil then return false end
        return select(14, call("C_Item.GetItemInfo", link or id)) == 8
    end)
    -- wiki: API GetAchievementCriteriaInfo(achievementID, criteriaIndex [, countHidden]): criteriaString, criteriaType, completed, quantity,
    -- reqQuantity, charName, flags, assetID, quantityString, criteriaID, eligible. From the achievements area { [id] = { criteria = { { ...fields } } } };
    -- nil for an achievement or a criterion the state does not hold.
    def("GetAchievementCriteriaInfo", function(id, index)
        local a = S() and S().achievements
        local c = type(a) == "table" and type(a[id]) == "table" and type(a[id].criteria) == "table" and a[id].criteria[tonumber(index) or 0] or nil
        if type(c) ~= "table" then return nil end
        return c.criteriaString or "", c.criteriaType or 0, c.completed and true or false, c.quantity or 0, c.reqQuantity or 0, c.charName or "",
            c.flags or 0, c.assetID or 0, c.quantityString or tostring(c.quantity or 0), c.criteriaID or index, c.eligible ~= false
    end)
    return d
end
