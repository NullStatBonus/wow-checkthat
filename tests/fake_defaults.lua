-- Offline level 8 (#370): default answers for client functions that level 7 leaves as stubs answering nothing. The fake client
-- answers as an idle character of its own (H.stubClient: a Human Warrior of the Alliance), standing in Stormwind City, alone,
-- out of an instance, with the client's default settings, so an addon's file-scope and login code runs. A test mocks what it
-- checks; a mock replaces any of these.
--
-- return function(env) -> defs: { ["Name"] or ["Table.member"] = value }. The harness (H.level8) installs a def only where the
-- client has the name and level 7 left a stub. env: client ("era" or "forever"), st (the fake client's state: combat, cvars,
-- addonSent), addons (the H.addons list), events (the client's event set, or nil), profile ({ name, realm, guid, level, mapID,
-- zone }), cvars (the census's CVar defaults, or nil).
-- Values chosen without a measurement say "(unmeasured, chosen)"; the rest cite the wiki or Blizzard's source. Each such line names its gap id from tools/ctprobe/gaps.json (for example gap M7).

-- CVar defaults when the census has none (#369 adds the measured list): the ones addons read at load (wiki: Console variables).
local BUILTIN_CVARS = {
    minimapZoom = "0", minimapInsideZoom = "0", rotateMinimap = "0", Sound_EnableAllSound = "1", Sound_EnableSFX = "1",
    Sound_EnableMusic = "1", Sound_MasterVolume = "1.0", Sound_SFXVolume = "1.0", Sound_MusicVolume = "0.4", useUiScale = "0",
    uiScale = "1.0", autoLootDefault = "0", nameplateShowEnemies = "1", nameplateShowFriends = "0", scriptErrors = "0",
    cameraDistanceMaxZoomFactor = "1.9", ActionButtonUseKeyDown = "1", lockActionBars = "1", showTargetOfTarget = "0",
    UnitNameOwn = "0", colorblindMode = "0", taintLog = "0", portal = "US", textLocale = "enUS", audioLocale = "enUS",
}

-- Item quality colours (wiki: Quality; the same as ITEM_QUALITY_COLORS in both clients' census).
local QUALITY = {
    [0] = { 0.62, 0.62, 0.62, "ff9d9d9d" }, [1] = { 1, 1, 1, "ffffffff" }, [2] = { 0.12, 1, 0, "ff1eff00" },
    [3] = { 0, 0.44, 0.87, "ff0070dd" }, [4] = { 0.64, 0.21, 0.93, "ffa335ee" }, [5] = { 1, 0.5, 0, "ffff8000" },
    [6] = { 0.9, 0.8, 0.5, "ffe6cc80" }, [7] = { 0, 0.8, 1, "ff00ccff" }, [8] = { 0, 0.8, 1, "ff00ccff" },
}
-- Item class names, enUS (wiki: ItemType; Era names class 7 "Trade Goods" and has Projectile and Quiver).
local ITEM_CLASS = { [0] = "Consumable", [1] = "Container", [2] = "Weapon", [3] = "Gem", [4] = "Armor", [5] = "Reagent",
    [6] = "Projectile", [7] = "Trade Goods", [8] = "Item Enhancement", [9] = "Recipe", [11] = "Quiver", [12] = "Quest", [13] = "Key",
    [15] = "Miscellaneous", [16] = "Glyph", [17] = "Battle Pets", [18] = "WoW Token", [19] = "Profession" }

-- Item subclass names, enUS, for the classes addons search by (wiki: ItemType; Armor and Weapon). Era and Forever name weapon
-- subclass 20 "Fishing Pole" and 11 and 12 the exotics (the names Syndicator compares with on those clients).
-- Container, recipe and quiver names (wiki: ItemType): Forever's auction house builds its categories from them.
local ITEM_SUBCLASS = {
    [1] = { [0] = "Bag", [1] = "Soul Bag", [2] = "Herb Bag", [3] = "Enchanting Bag", [4] = "Engineering Bag", [5] = "Gem Bag",
        [6] = "Mining Bag", [7] = "Leatherworking Bag", [8] = "Inscription Bag", [9] = "Tackle Box", [10] = "Cooking Bag",
        [11] = "Reagent Bag" },
    [9] = { [0] = "Book", [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering", [4] = "Blacksmithing", [5] = "Cooking",
        [6] = "Alchemy", [7] = "First Aid", [8] = "Enchanting", [9] = "Fishing", [10] = "Jewelcrafting", [11] = "Inscription" },
    [11] = { [2] = "Quiver", [3] = "Ammo Pouch" },
    [2] = { [0] = "One-Handed Axes", [1] = "Two-Handed Axes", [2] = "Bows", [3] = "Guns", [4] = "One-Handed Maces", [5] = "Two-Handed Maces",
        [6] = "Polearms", [7] = "One-Handed Swords", [8] = "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [14] = "Miscellaneous",
        [11] = "One-Handed Exotics", [12] = "Two-Handed Exotics", [15] = "Daggers", [16] = "Thrown", [18] = "Crossbows", [19] = "Wands",
        [20] = "Fishing Pole" },
    [4] = { [0] = "Miscellaneous", [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shields", [7] = "Librams",
        [8] = "Idols", [9] = "Totems" },
}

-- A small map tree around the character (uiMapIDs from the wiki's UiMapID list, the same on Era and Forever): Azeroth, the two
-- continents and the four capitals. #373 adds the measured tree.
-- Each continent and city has an instance and a world rectangle (top, left, width, height in yards; measured for the four cities (gap M13), chosen for the rest: inside
-- its parent, so map code such as HereBeDragons builds its tables).
local MAPS = {
    [947] = { name = "Azeroth", mapType = 0, parentMapID = 0 },
    [1414] = { name = "Kalimdor", mapType = 2, parentMapID = 947, instance = 1, rect = { 10000, 6000, 17000, 12000 } },
    [1415] = { name = "Eastern Kingdoms", mapType = 2, parentMapID = 947, instance = 0, rect = { 4000, 5000, 20000, 16000 } },
    [1453] = { name = "Stormwind City", mapType = 3, parentMapID = 1415, instance = 0, rect = { -7995.83, 1722.92, 1737.504, 1158.34 } },
    [1455] = { name = "Ironforge", mapType = 3, parentMapID = 1415, instance = 0, rect = { -4569.241, -713.591, 790.625, 527.604 } },
    [1454] = { name = "Orgrimmar", mapType = 3, parentMapID = 1414, instance = 1, rect = { 2273.877, -3680.601, 1402.604, 935.417 } },
    [1456] = { name = "Thunder Bluff", mapType = 3, parentMapID = 1414, instance = 1, rect = { -850, 516.667, 1043.75, 695.833 } },
}
-- The four city rectangles are measured (gap M13; Era 1.15.9.71313 and Forever 1.60.1.71309: C_Map.GetWorldPosFromMapPos at the map's corners).
-- Only Stormwind City differs: Era's map is smaller. The continent rectangles and the other maps stay chosen (gap M13).
local ERA_STORMWIND_RECT = { -8278.851, 1380.971, 1344.271, 896.354 }
-- Levels 8 and lower keep the city rectangles chosen before the measurement (#424, gap M13).
local OLD_CITY_RECTS = { [1453] = { -8000, 1000, 1700, 1200 }, [1455] = { -4000, -2000, 1000, 700 }, [1454] = { 2000, -3800, 1700, 1100 },
    [1456] = { -500, -1000, 1000, 700 } }

return function(env)
    local st, client = env.st, env.client
    local p = env.profile or {}
    local guid = p.guid or "Player-0000-00000001"
    local level = p.level or 60
    local mapID = p.mapID or 1453
    local zone = p.zone or "Stormwind City"
    local d = {}
    -- Functions below that keep state or compute their answer (a CVar store, a sound handle counter, a formatter, the census's quality
    -- colours, a string compare) rather than answer a fixed constant: the coverage report counts them modeled (feat/l9-charstate).
    env.behaviorNames = {}
    for _, name in ipairs({ "GetCVar", "GetCVarBool", "GetCVarDefault", "SetCVar", "C_CVar.GetCVar", "C_CVar.GetCVarBool", "C_CVar.GetCVarDefault",
        "GameTooltip_OnLoad", "C_CVar.RegisterCVar", "C_Sound.PlaySound", "C_Sound.PlaySoundWithOptions",
        "C_Sound.PlayItemSound", "C_Sound.PlayVocalErrorSound",
        "C_CVar.SetCVar", "PlaySound", "PlaySoundFile", "PlayMusic", "issecretvalue", "issecrettable", "canaccessvalue", "canaccesstable",
        "GetMoneyString", "GetItemQualityColor", "C_Item.GetItemQualityColor", "strcmputf8i",
        -- feat/bar-defaults: the addon list and its enable state, the addon-message prefix registry, the combat log payload, the binding
        -- store, and calls that compute their answer from the census's strings, the clock or the files on disk.
        "C_AddOns.LoadAddOn", "LoadAddOn", "C_AddOns.GetAddOnInfo", "GetAddOnInfo", "C_AddOns.GetNumAddOns", "GetNumAddOns",
        "C_AddOns.GetAddOnDependencies", "C_AddOns.GetAddOnOptionalDependencies", "C_AddOns.IsAddOnLoadable", "C_AddOns.DoesAddOnHaveLoadError",
        "C_AddOns.DoesAddOnExist", "C_AddOns.GetAddOnEnableState", "GetAddOnEnableState", "C_AddOns.IsAddOnLoadOnDemand",
        "C_AddOns.EnableAddOn", "C_AddOns.DisableAddOn", "C_ChatInfo.RegisterAddonMessagePrefix", "C_ChatInfo.IsAddonMessagePrefixRegistered",
        "C_ChatInfo.GetRegisteredAddonMessagePrefixes", "C_ChatInfo.SendAddonMessage", "C_ChatInfo.SendAddonMessageLogged",
        "SendAddonMessage", "CombatLogGetCurrentEventInfo", "SetBinding", "SetBindingClick", "SetBindingSpell", "SetBindingItem",
        "SetBindingMacro", "GetBindingKey", "GetBindingAction", "SetOverrideBinding", "SetOverrideBindingClick", "SetOverrideBindingSpell",
        "SetOverrideBindingItem", "SetOverrideBindingMacro", "ClearOverrideBindings", "SaveBindings", "LoadBindings", "GetCurrentBindingSet",
        "GetBindingText", "C_ClassColor.GetClassColor", "C_CreatureInfo.GetClassInfo", "FillLocalizedClassList", "GetServerTime",
        "C_DateAndTime.GetCurrentCalendarTime", "C_DateAndTime.GetServerTimeLocal", "GetGameTime", "GetLocalGameTime", "C_DateAndTime.IsDayTime",
        "C_UIFileAsset.IsKnownFile", "GetFileIDFromPath", "EnumerateFrames", "GetFramesRegisteredForEvent", "strsplittable", "difftime" }) do env.behaviorNames[name] = true end
    -- #373: the harvested map tree replaces the small built-in one; harvested spells give names and icons.
    local data = env.data or {}
    local MAPS = MAPS
    -- A plain copy with the level's rectangles, so pairs() over the tree sees every map.
    local rects = (not env.level9 and OLD_CITY_RECTS) or (client == "era" and { [1453] = ERA_STORMWIND_RECT }) or nil
    if rects then
        local t = {}
        for id, m in pairs(MAPS) do
            local c = {}
            for k, v in pairs(m) do c[k] = v end
            c.rect = rects[id] or c.rect
            t[id] = c
        end
        MAPS = t
    end
    if data.maps and next(data.maps) then
        MAPS = {}
        for id, m in pairs(data.maps) do MAPS[id] = { name = m.name, mapType = m.mapType, parentMapID = m.parent or 0, instance = m.instance, rect = m.rect, flags = m.flags, areaID = env.level9 and m.areaID or nil } end
    end
    local spells = data.spells or {}
    -- A harvested spell answers from the client's own spell data (a measurement): the coverage report counts these measured.
    env.harvestNames = {}
    -- The map functions answer from the harvested tree when there is one (they walk or convert its rectangles): measured.
    if next(data.maps or {}) then
        for _, name in ipairs({ "C_Map.GetMapInfo", "C_Map.GetMapChildrenInfo", "C_Map.GetWorldPosFromMapPos", "C_Map.GetMapWorldSize",
            "C_Map.GetMapRectOnMap" }) do env.harvestNames[name] = true end
    end
    if next(spells) then
        for _, name in ipairs({ "GetSpellInfo", "GetSpellTexture", "C_Spell.GetSpellInfo", "C_Spell.GetSpellName", "C_Spell.GetSpellTexture",
            "C_Spell.DoesSpellExist" }) do env.harvestNames[name] = true end
    end
    local function isPlayer(u) return type(u) == "string" and u:lower() == "player" end

    -- The character (wiki: API UnitGUID, UnitLevel, UnitExists). Another unit is not there: no target, no group.
    d.UnitGUID = function(u) if isPlayer(u) then return guid end end
    d.UnitExists = function(u) return isPlayer(u) end
    d.UnitIsPlayer = function(u) return isPlayer(u) end
    d.UnitIsUnit = function(a, b) return isPlayer(a) and isPlayer(b) end
    d.UnitLevel = function(u) if isPlayer(u) then return level end; return 0 end
    d.UnitEffectiveLevel = d.UnitLevel
    d.UnitSex = function(u) if isPlayer(u) then return 2 end end -- 2 is male (wiki: API UnitSex)
    d.UnitClassBase = function(u) if isPlayer(u) then local _, file, id = _G.UnitClass("player"); return file, id end end
    -- Health and power are 100 of 100 (unmeasured, chosen, gap U4: it depends on the level; a level 1 Warrior has 70, a level 10 Hunter 239).
    -- Level 9 answers them from the character state (tests/fake_character.lua: a fresh Warrior has no rage, measured on Era 1.15.9 with CTProbe v19).
    -- Forever hands an addon a secret number for the player's health and power (not modeled).
    d.UnitHealth = function(u) if isPlayer(u) then return 100 end; return 0 end
    d.UnitHealthMax = d.UnitHealth
    d.UnitPower = function(u) if isPlayer(u) then return 100 end; return 0 end
    d.UnitPowerMax = d.UnitPower
    d.UnitAffectingCombat = function(u) return isPlayer(u) and st.combat or false end
    d.UnitIsDead = function() return false end
    d.UnitIsDeadOrGhost = function() return false end
    d.UnitIsGhost = function() return false end
    d.UnitOnTaxi = function() return false end
    d.UnitCanAttack = function() return false end
    d.UnitIsGroupLeader = function() return false end
    d.UnitInParty = function() return false end
    d.UnitInRaid = function() return nil end
    d.UnitGroupRolesAssigned = function() return "NONE" end
    d.UnitIsAFK = function() return false end
    d.UnitIsConnected = function(u) return isPlayer(u) end
    d.GetUnitName = function(u, showServer) if isPlayer(u) then return _G.UnitName("player") end end
    d.IsInGroup = function() return false end
    d.IsInRaid = function() return false end
    d.GetNumGroupMembers = function() return 0 end
    d.GetNumSubgroupMembers = function() return 0 end
    d.IsInGuild = function() return false end
    d.IsResting = function() return true end -- a capital city is a rest area
    d.GetMaxPlayerLevel = function() return 60 end
    d.IsSpellKnown = function() return false end
    -- Spells (#373): a harvested spell has its name and icon; any other answers nothing, as an id the client lacks does.
    local function spell(id)
        if st.lookupSpell then
            local key, row = st.lookupSpell(id)
            return row, key
        end
        return type(id) == "number" and spells[id] or nil, id
    end
    d["C_Spell.GetSpellName"] = function(id) local s = spell(id); return s and s.name end
    d["C_Spell.GetSpellTexture"] = function(id)
        local s = spell(id)
        if not s then return end
        -- Forever includes a conditional icon even when it is nil (CTProbe 71427).
        if env.level9 and client == "forever" then return s.icon, s.icon, nil end
        return s.icon, s.icon
    end
    d["C_Spell.DoesSpellExist"] = function(id) return spell(id) ~= nil end
    -- Level 10 (#1220): cast time and range that the test gave the spell, else those of the published spell tables. Talents and haste do not
    -- change them. Levels below answer 0.
    local function reach(id, row)
        if not (st.level10 and st.publishedSpell) then return 0, 0, 0 end
        local cast, least, greatest = st.publishedSpell(id)
        return row.castTime or cast or 0, row.minRange or least or 0, row.maxRange or greatest or 0
    end
    d["C_Spell.GetSpellInfo"] = function(id)
        local s, key = spell(id)
        if not s then return end
        local cast, least, greatest = reach(key, s)
        return { name = s.name, iconID = s.icon, originalIconID = s.icon, castTime = cast, minRange = least, maxRange = greatest, spellID = key }
    end
    -- Era's GetSpellInfo: name, rank, icon, castTime, minRange, maxRange, spellID (wiki: API GetSpellInfo)
    d.GetSpellInfo = function(id)
        local s, key = spell(id)
        if not s then return end
        local cast, least, greatest = reach(key, s)
        return s.name, nil, s.icon, cast, least, greatest, key
    end
    d.GetSpellTexture = function(id, book)
        -- With a book type the first argument is a slot of the spell book (Era's own spell book asks this way).
        if env.level9 and type(id) == "number" and type(book) == "string" and _G.GetSpellBookItemTexture then
            local icon = _G.GetSpellBookItemTexture(id, book)
            return icon, icon
        end
        local s = spell(id)
        -- The Era legacy call includes the original icon (CTProbe 71313).
        if env.level9 and s then return s.icon, s.icon end
        return s and s.icon
    end
    d.IsPlayerSpell = function() return false end
    d["C_SpellBook.IsSpellKnown"] = function() return false end
    d["C_SpellBook.IsSpellInSpellBook"] = function() return false end

    -- Where the character is (wiki: API GetInstanceInfo, IsInInstance; uiMapID 1453 is Stormwind City).
    d.IsInInstance = function() return false, "none" end
    -- Measured (Era 1.15.9.71313 and Forever 1.60.1.71309, gap M15): no saved instances is 0; Era's auction list is empty with 0 and 0 (Forever has no such function).
    if env.level9 then -- level 9 only: level 8 keeps the names main installed
        d.GetNumSavedInstances = function() return 0 end
        d.GetNumAuctionItems = function() return 0, 0 end
    end
    d.GetInstanceInfo = function() return "Eastern Kingdoms", "none", 0, "", 0, 0, false, 0, 0, nil end
    d.GetRealZoneText = function() return zone end
    d.GetZoneText = function() return zone end
    d.GetSubZoneText = function() return "" end
    d.GetMinimapZoneText = function() return zone end
    -- Measured (CTProbe v19, idle on Era 1.15.9 and Forever 1.60.1, gap U11): Era answers 0 for the dungeon and nothing for the raid and the legacy
    -- raid; Forever answers 1 for the dungeon and 0 for both raids.
    -- Level 9 only: levels 8 and lower keep 1 and 14 (chosen before the measurement, #424, gap U11).
    d.GetDungeonDifficultyID = function() if not env.level9 then return 1 end; return client == "forever" and 1 or 0 end
    if env.level9 then
        -- UnitPopup maps normal and heroic raid IDs by size. Exact CTProbe
        -- records take precedence in fake_measured. Selectability is unknown.
        d.GetDifficultyInfo = function(id)
            if not _G.IsLegacyDifficulty(id) then
                if st.onDefault then st.onDefault("GetDifficultyInfo", id) end
                return
            end
            if st.onChosen then st.onChosen("GetDifficultyInfo") end
            local heroic = id > 4
            local size = id % 2 == 1 and 10 or 25
            return _G["RAID_DIFFICULTY" .. (id-2)], "raid", heroic, false, heroic, false,
                heroic and id-2 or id+2, false, size, size, nil
        end
    end
    d.GetRaidDifficultyID = function() if not env.level9 then return 14 end; if client == "forever" then return 0 end; return nil end
    d["C_Map.GetBestMapForUnit"] = function(u)
        if isPlayer(u) then return mapID end
        if env.level9 then return nil end -- M13: one nil for an absent or unknown unit.
    end
    d["C_Map.GetFallbackWorldMapID"] = function() return 947 end
    d["C_Map.GetMapInfo"] = function(id)
        local m = MAPS[id]
        if not m then
            if env.level9 then return end
            return nil
        end
        -- Level 9 (feat/l9-v17-consumers): a client whose map info carries an areaID (the harvest records it only then) answers it.
        local info = { mapID = id, name = m.name, mapType = m.mapType, parentMapID = m.parentMapID, areaID = m.areaID }
        if not env.level9 then info.flags = 0
        elseif client == "forever" then
            -- M13, build 71427. Pre-flags map harvests omit this field.
            info.flags = m.flags or (id == 1426 and 2 or 0)
        end
        return info
    end
    d["C_Map.GetMapChildrenInfo"] = function(id, mapType, allDescendants)
        if env.level9 and not MAPS[id] then return end
        local out = {}
        local function walk(parent)
            for cid, m in pairs(MAPS) do
                if m.parentMapID == parent then
                    if mapType == nil or m.mapType == mapType then out[#out + 1] = { mapID = cid, name = m.name, mapType = m.mapType, parentMapID = parent, flags = client == "forever" and (m.flags or 0) or nil } end
                    if allDescendants then walk(cid) end
                end
            end
        end
        walk(id)
        table.sort(out, function(a, b) return a.mapID < b.mapID end)
        return out
    end

    local function vector(x, y)
        local mk = rawget(_G, "CreateVector2D")
        if type(mk) == "function" then local v = mk(x, y); if v then return v end end
        return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
    end
    -- A map position to the world: x runs west to east and y north to south on the map; the world's x is the top.
    d["C_Map.GetWorldPosFromMapPos"] = function(id, pos)
        local m = MAPS[id]
        if not (m and m.rect and type(pos) == "table") then return nil end
        local px, py = pos.x or 0, pos.y or 0
        if type(pos.GetXY) == "function" then px, py = pos:GetXY() end
        local top, left, w, h = unpack(m.rect)
        return m.instance, vector(top - py * h, left - px * w)
    end
    d["C_Map.GetMapWorldSize"] = function(id) local m = MAPS[id]; if m and m.rect then return m.rect[3], m.rect[4] end; return 0, 0 end
    d["C_Map.GetMapRectOnMap"] = function(id, parentID)
        local m, p = MAPS[id], MAPS[parentID]
        if env.level9 and not (m and p) then return end
        if not (m and p and m.rect and p.rect) then return nil end
        local minX = (p.rect[2] - m.rect[2]) / p.rect[3]
        local minY = (p.rect[1] - m.rect[1]) / p.rect[4]
        return minX, minX + m.rect[3] / p.rect[3], minY, minY + m.rect[4] / p.rect[4]
    end
    d["C_Map.GetPlayerMapPosition"] = function(map, u) if isPlayer(u) and map == mapID then return vector(0.5, 0.5) end end
    d.UnitPosition = function(u)
        local m = MAPS[mapID]
        if isPlayer(u) and m and m.rect then return m.rect[1] - m.rect[4] / 2, m.rect[2] - m.rect[3] / 2, 0, m.instance end
    end

    -- The machine (unmeasured, chosen, gaps W8, U16: a 1920x1080 screen at UI scale 1 on Windows, 60 frames a second).
    d.GetPhysicalScreenSize = function() return 1920, 1080 end
    d.GetScreenWidth = function() return 1920 end
    d.GetScreenHeight = function() return 1080 end
    d.GetCursorPosition = function() return 960, 540 end
    d.IsMouseButtonDown = function() return false end
    d.GetMouseFoci = function() return {} end
    d.GetFramerate = function() return 60 end
    d.IsMacClient = function() return false end
    d.IsWindowsClient = function() return true end
    d.IsLinuxClient = function() return false end
    d.IsBetaBuild = function() return false end
    d.IsTestBuild = function() return false end
    d.IsPublicBuild = function() return true end
    d.RegionalUniqueNamesEnabled = function() return false end
    d.GetServerTime = function() return _G.time() end
    d.IsModifiedClick = function() return false end
    d.GetBindingText = function(key) return key end
    d.GetAutoCompleteRealms = function() return {} end
    -- A file the game knows (wiki: API C_UIFileAsset.IsKnownFile, GetFileIDFromPath): an addon file is known when it is on disk
    -- in the addons folder; any other game path is taken as known, since the fake client has none of the game's files
    -- (unmeasured, chosen, gap M12). A known file gets a stable number as its file ID.
    -- Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71346, gap M12): "" and a folder ("Interface\\Icons") are not known, a TOC file is not known
    -- (a Lua file and a sound in an addon folder are), an id above 0 is known and 0 is not, and no argument raises the usage text. The game's own file list
    -- is not in the fake client: use the M12 negatives before the fallback for other paths.
    -- The measured answers are level 9 only; levels 8 and lower keep the chosen ones (#424, gap M12).
    local l9 = env.level9
    local function known(path)
        if path == nil and l9 then error("bad argument #1 to '?' (Usage: local isValid = C_UIFileAsset.IsKnownFile(asset))", 2) end
        if type(path) == "string" then
            local rel = path:gsub("\\", "/"):match("^[Ii]nterface/[Aa]dd[Oo]ns/(.+)$")
            if not rel then
                if not l9 then return path ~= "" end
                if path == "" then return false end
                local flat = path:gsub("\\", "/")
                local key = flat:lower()
                if key == "interface/icons/nosuchicon_ctprobe" or
                    (client == "forever" and key == "sound/interface/iuiinterfacebuttona.ogg") then return false end
                local _, slashes = flat:gsub("/", "")
                return flat:match("%.%w+$") ~= nil or slashes >= 2
            end
            if rel:find("%z") or ("/" .. rel .. "/"):find("/../", 1, true) then return false end
            if l9 and rel:lower():match("%.toc$") then return false end
            if env.addonsRoot and env.io then
                local base = env.addonsRoot .. "/" .. rel
                local f = env.io.open(base, "rb")
                if f then f:close(); return true end
                if l9 and not rel:match("%.%w+$") then
                    for _, ext in ipairs({ ".blp", ".tga", ".BLP", ".TGA" }) do
                        local ef = env.io.open(base .. ext, "rb")
                        if ef then ef:close(); return true end
                    end
                end
                return false
            end
            return true
        end
        if l9 and (path == 1 or path == 2) then return false end -- CTProbe values, both builds
        return type(path) == "number" and (not l9 or path > 0)
    end
    d["C_UIFileAsset.IsKnownFile"] = known
    d.GetFileIDFromPath = function(path)
        if type(path) ~= "string" or not known(path) then return nil end
        local h = 0
        for i = 1, #path do h = (h * 31 + path:lower():byte(i)) % 2147483647 end
        return 100000 + h % 900000000
    end -- a realm with no connected realms (wiki: API GetAutoCompleteRealms)

    -- Secret values (Forever 1.60, wiki: Secret values): an addon's own values are never secret.
    d.issecretvalue = function() return false end
    d.issecrettable = function() return false end
    d.canaccessvalue = function() return true end
    d.canaccesstable = function() return true end
    d["C_Secrets.HasSecretRestrictions"] = function() return false end
    d["C_Secrets.ShouldAurasBeSecret"] = function() return false end
    d["C_Secrets.ShouldSpellAuraBeSecret"] = function() return false end

    -- Settings: a CVar store with the client's defaults; SetCVar fires CVAR_UPDATE (wiki: CVAR_UPDATE).
    st.cvars = st.cvars or {}
    -- the census's defaults (#369) over the built-in ones, so an empty or partial census list keeps the built-in answers
    local defaults = {}
    for k, v in pairs(BUILTIN_CVARS) do defaults[k] = v end
    -- CTProbe I15: the friend toggle has no default on either pinned client.
    if env.level9 then defaults.nameplateShowFriends = nil end
    for k, v in pairs(env.cvars or {}) do defaults[k] = v end
    local function key(n) return type(n) == "string" and n:lower() or n end
    local lowered
    local function loweredMap()
        -- fix/final-regress: one lookup by the lower-case name (the loop over every default for each read made an addon that reads the
        -- screen size in a loop run out of its script budget: Spoken_Places)
        if not lowered then
            lowered = {}
            for dn, v in pairs(defaults) do
                local l = dn:lower()
                if lowered[l] == nil then lowered[l] = v end
            end
        end
        return lowered
    end
    -- C3 captures metadata separately from current values. Replay can select an archived build.
    function st.has71427CVarMetadata()
        local build = st.cvarBuild or st.surface and st.surface.build
        return env.level9 and client == "forever" and (build == "1.60.1.71427" or build == "1.60.1.71542" or build == "1.60.1.71619")
    end
    -- The 71427 census read empty strings for these six names. Both Forever C3
    -- captures saw no info and no default. Select that state only during C3 replay.
    local cacheWithoutDefault = {
        ["cache-wqst-questobjectivehotfixcount"] = true, ["cache-wqst-questobjectiverecordcount"] = true,
        ["cache-wqst-questobjectivexeffecthotfixcount"] = true, ["cache-wqst-questobjectivexeffectrecordcount"] = true,
        ["cache-wqst-questv2hotfixcount"] = true, ["cache-wqst-questv2recordcount"] = true,
    }
    local function default(k)
        if (st.cvarBuild == "1.60.1.71309" or st.cvarBuild == "1.60.1.71427") and cacheWithoutDefault[k] then return nil end
        if k == "praisethesun" and st.has71427CVarMetadata() then return nil end
        return loweredMap()[k]
    end
    local temporary = {}
    local function get(n)
        local k = key(n)
        if temporary[k] ~= nil then return temporary[k] end
        if st.cvars[k] ~= nil then return st.cvars[k] end
        return default(k)
    end
    local function set(n, v)
        if type(n) ~= "string" then return false end
        -- Settle elapsed movement at the previous speed before changing it.
        if st.syncCamera and key(n):match("^camera") then st.syncCamera() end
        local notch = env.level9 and key(n) == "notcheddisplaymode"
        local previous = notch and get(n)
        if env.level9 and v == nil then
            -- CVarUtil passes nil through. Clearing the override is unmeasured. (gap R3)
            if st.onChosen then st.onChosen("SetCVar") end
            st.cvars[key(n)] = nil
        else
            st.cvars[key(n)] = tostring(v == true and "1" or v == false and "0" or v)
        end
        if st.fireEvent then st.fireEvent("CVAR_UPDATE", n, st.cvars[key(n)]) end
        if notch and previous ~= get(n) then
            if _G.UpdateUIParentPosition then _G.UpdateUIParentPosition() end
            if st.fireEvent then st.fireEvent("NOTCHED_DISPLAY_MODE_CHANGED") end
        end
        return true
    end
    local function bool(n)
        local v = get(n)
        if env.level9 and v == nil then return nil end
        return v ~= nil and v ~= "0" and v ~= ""
    end
    d.GetCVar = get
    d.GetCVarBool = bool
    d.GetCVarDefault = function(n)
        local value = default(key(n))
        -- CTProbe I15: CvarUtil forwards the native zero results for an unknown name.
        if not env.level9 or value ~= nil then return value end
    end
    d.SetCVar = set
    d["C_CVar.GetCVar"] = get
    d["C_CVar.GetCVarBool"] = bool
    d["C_CVar.GetCVarDefault"] = d.GetCVarDefault
    d["C_CVar.SetCVar"] = set
    if env.level9 then
        -- Blizzard_Gamepad/Core.lua applies input-mode overrides and removes them on return to mouse and keyboard.
        d["C_CVar.SetTempCVar"] = function(name, value)
            temporary[key(name)] = value ~= nil and tostring(value) or nil
        end
        d["C_CVar.RemoveTempCVar"] = function(name)
            temporary[key(name)] = nil
        end
        env.behaviorNames["C_CVar.SetTempCVar"] = true
        env.behaviorNames["C_CVar.RemoveTempCVar"] = true
    end

    -- Sound plays and gives a handle (wiki: API PlaySound: willPlay, soundHandle).
    st.soundHandle = 0
    local function play() st.soundHandle = st.soundHandle + 1; return true, st.soundHandle end
    d.PlaySound = play
    d.PlaySoundFile = play
    d.PlayMusic = function() return true end

    -- Events the client has (wiki: API C_EventUtils.IsEventValid).
    if env.events then d["C_EventUtils.IsEventValid"] = function(ev) return env.events[ev] ~= nil end end

    -- The installed addons are the ones the run loads (H.addons): CheckThat, the addon and its dependencies.
    local list = env.addons or {}
    local function find(n)
        if type(n) == "number" then return list[n], n end
        for i, a in ipairs(list) do if type(n) == "string" and a.name:lower() == n:lower() then return a, i end end
    end
    d["C_AddOns.GetNumAddOns"] = function() return #list end
    d.GetNumAddOns = d["C_AddOns.GetNumAddOns"]
    -- H9 and both pinned AddOnsDocumentation files give six results. Older levels keep the seventh.
    -- AddonList uses a character GUID or nil for all characters. Keep only
    -- exceptions to the account default. H9 also observes Some (1).
    local disabled, exceptions = {}, {}
    local function scoped(character)
        return type(character) == "string" and character ~= "" and character ~= "0"
    end
    local function setDisabled(a, character, value)
        local key = a.name:lower()
        if not scoped(character) then
            disabled[key], exceptions[key] = value or nil, nil
            return
        end
        local flags = exceptions[key] or {}
        flags[character] = (disabled[key] == true) ~= value or nil
        exceptions[key] = next(flags) and flags or nil
    end
    local function off(a, character)
        if not env.level9 or not a then return false end
        local key = a.name:lower()
        local value, flags = disabled[key] == true, exceptions[key]
        if flags then
            if not scoped(character) then character = _G.UnitGUID("player") end
            if flags[character] then return not value end
        end
        return value
    end
    -- Read dormant sibling TOCs without loading their chunks. A loaded record always wins.
    local dormant, failed, dormantGen = {}, {}, list._gen or 0
    local function metadata(n)
        if (list._gen or 0) ~= dormantGen then dormant, failed, dormantGen = {}, {}, list._gen or 0 end
        local a = find(n)
        if a or not env.level9 or type(n) ~= "string" or not env.loadOnDemand then return a end
        if dormant[n] == nil then dormant[n] = env.loadOnDemand(n, true) or false end
        return dormant[n] or nil
    end
    local function demand(a)
        local v = a.fields.loadondemand or a.fields.LoadOnDemand
        return v == "1" or v == 1 or v == true
    end
    local function loadable(a, onlyDemand, seen, character)
        if not a then return false, "MISSING" end
        if off(a, character) then return false, "DISABLED" end
        if a.reason then return false, a.reason end
        if onlyDemand and not demand(a) then return false, "NOT_DEMAND_LOADED" end
        if failed[a.name:lower()] then return false, failed[a.name:lower()] end
        if a.deps and #a.deps > 0 then
            seen = seen or {}
            if seen[a] then return false, "DEP_INCOMPATIBLE" end
            seen[a] = true
            for _, dep in ipairs(a.deps) do
                if dep.required then
                    local ok, reason = loadable(metadata(dep.name), false, seen, character)
                    if not ok then return false, reason:match("^DEP_") and reason or "DEP_" .. reason end
                end
            end
            seen[a] = nil
        end
        return true, ""
    end
    if env.level9 then
        local function dependencies(n, required)
            local a, names = metadata(n), {}
            for _, dep in ipairs(a and a.deps or {}) do
                if dep.required == required then names[#names + 1] = dep.name end
            end
            return unpack(names)
        end
        d["C_AddOns.GetAddOnDependencies"] = function(n) return dependencies(n, true) end
        d["C_AddOns.GetAddOnOptionalDependencies"] = function(n) return dependencies(n, false) end
        d["C_AddOns.IsAddOnLoadable"] = function(n, character, onlyDemand) return loadable(metadata(n), onlyDemand, nil, character) end
        d["C_AddOns.DoesAddOnHaveLoadError"] = function(n)
            local a = find(n)
            if a and a.loader then return a.loader.loadError == true end
            return type(n) == "string" and failed[n:lower()] ~= nil
        end
    else
        d["C_AddOns.GetAddOnDependencies"] = function() end
    end
    d["C_AddOns.GetAddOnInfo"] = function(n)
        local a = metadata(n)
        if env.level9 then
            -- Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71346, gap H9): a name that is no addon answers its own name, no title or notes,
            -- loadable false, reason "MISSING" and "INSECURE"; an index outside 1 to the count raises; a loadable addon has the reason "" (not nil);
            -- a name in another case answers the name as it was written.
            if not a and type(n) == "string" then return n, nil, nil, false, "MISSING", "INSECURE" end
            if type(n) == "number" and not a then
                error(("bad argument #1 to '?' (Invalid index %d. AddOn index must be in the range of 1 to %d - Usage: local name, title, notes, loadable, reason, security = C_AddOns.GetAddOnInfo(name))"):format(n, #list), 2)
            end
            if not a then return nil end
            local ok, reason = loadable(a)
            return type(n) == "string" and n or a.name, a.fields.title or a.name, a.fields.notes, ok, reason, "INSECURE"
        end
        if not a then return nil end
        return a.name, a.fields.title or a.name, a.fields.notes, not off(a), off(a) and "DISABLED" or nil, "INSECURE", false
    end
    d.GetAddOnInfo = d["C_AddOns.GetAddOnInfo"]
    if env.level9 then
        for key, pos in pairs({ Name = 1, Title = 2, Notes = 3, Security = 6 }) do
            local path = "C_AddOns.GetAddOn" .. key
            env.behaviorNames[path] = true
            d[path] = function(i) return (select(pos, d["C_AddOns.GetAddOnInfo"](i))) end
        end
    end
    if env.level9 then
        local function api(name, fn)
            local path = "C_AddOns." .. name
            env.behaviorNames[path], d[path] = true, fn
        end
        local saved = list.preferences or {}
        local versionCheck
        local function snapshot(flags)
            local out = {}
            for k, v in pairs(flags or {}) do out[k] = type(v) == "table" and snapshot(v) or v end
            return out
        end
        local function reset()
            disabled, exceptions = snapshot(saved.disabled), snapshot(saved.exceptions)
            versionCheck = saved.versionCheck ~= false
        end
        reset()
        api("ResetAddOns", reset)
        api("SaveAddOns", function()
            saved.disabled, saved.exceptions = snapshot(disabled), snapshot(exceptions)
            saved.versionCheck = versionCheck
        end)
        local function enableAll() disabled, exceptions = {}, {} end
        api("DisableAllAddOns", function(character)
            for _, a in ipairs(list) do setDisabled(a, character, true) end
        end)
        api("EnableAllAddOns", function(character)
            if not scoped(character) then return enableAll() end
            for _, a in ipairs(list) do setDisabled(a, character, false) end
        end)
        api("ResetDisabledAddOns", enableAll)
        api("IsAddonVersionCheckEnabled", function() return versionCheck end)
        api("SetAddonVersionCheck", function(on) versionCheck = on == true end)
        api("GetScriptsDisallowedForBeta", function() return st.capi.get().flags.scriptsDisallowedForBeta == true end)
        api("IsAddOnDefaultEnabled", function(n)
            local a = metadata(n)
            return a ~= nil and (a.fields.defaultstate or ""):lower() ~= "disabled"
        end)
        api("GetAddOnInterfaceVersion", function(n)
            local a = metadata(n)
            if a then return tonumber(tostring(a.fields.interface or ""):match("%d+")) end
        end)
        api("GetAddOnLocalTable", function(n)
            local a = find(n)
            if not a or a.name:lower():match("^blizzard_") or a.fields.allowaddontableaccess ~= "1" then return nil end
            if a.loader then return a.loader.namespace end
            return a.namespace
        end)
    end
    d["C_AddOns.DoesAddOnExist"] = function(n) return metadata(n) ~= nil end
    d["C_AddOns.GetAddOnEnableState"] = function(n, character)
        if env.level9 and n == nil then
            error("bad argument #1 to '?' (Usage: local state = C_AddOns.GetAddOnEnableState(name [, character]))", 2)
        end
        local a = metadata(n)
        if a and not scoped(character) and exceptions[a.name:lower()] then return 1 end
        if a and not off(a, character) then return 2 end
        return 0
    end
    -- The older global takes (character, addon); with one argument it is the addon (wiki: API GetAddOnEnableState).
    d.GetAddOnEnableState = function(a, b) if b ~= nil then return d["C_AddOns.GetAddOnEnableState"](b, a) end; return d["C_AddOns.GetAddOnEnableState"](a) end
    -- Level 9 reads the X-/LoadOnDemand field of the addon's TOC (wiki: TOC format); older levels answer false.
    d["C_AddOns.IsAddOnLoadOnDemand"] = function(n)
        local a = env.level9 and metadata(n)
        return a and demand(a) or false
    end
    d["C_AddOns.EnableAddOn"] = function(n, character)
        local a = env.level9 and metadata(n)
        if a then setDisabled(a, character, false) end
    end
    d["C_AddOns.DisableAddOn"] = function(n, character)
        local a = env.level9 and metadata(n)
        if a then setDisabled(a, character, true) end
    end

    -- Addon messages: a prefix registers, a message is kept for ctx.addonSent and never arrives (wiki: API
    -- C_ChatInfo.SendAddonMessage). Forever answers an Enum.RegisterAddonMessagePrefixResult, Era a boolean.
    st.prefixes, st.addonSent = st.prefixes or {}, st.addonSent or {}
    d["C_ChatInfo.RegisterAddonMessagePrefix"] = function(prefix)
        if type(prefix) ~= "string" or #prefix > 16 then return client == "forever" and 2 or false end
        st.prefixes[prefix] = true
        if client == "forever" then return 0 end
        return true
    end
    d["C_ChatInfo.IsAddonMessagePrefixRegistered"] = function(prefix) return st.prefixes[prefix] == true end
    d["C_ChatInfo.GetRegisteredAddonMessagePrefixes"] = function() local out = {}; for k in pairs(st.prefixes) do out[#out + 1] = k end; table.sort(out); return out end
    local function sendAddon(prefix, message, chatType, target, logged)
        if env.level9 and (_G.C_ChatInfo.AreOutgoingAddonChatMessagesRestricted() or _G.C_ChatInfo.InChatMessagingLockdown()) then
            return _G.Enum.SendAddonMessageResult.AddOnMessageLockdown
        end
        if st.sendAddon and st.server.on then
            local result = st.sendAddon(prefix, message, chatType, target, logged)
            if result ~= _G.Enum.SendAddonMessageResult.Success then return result end
        end
        st.addonSent[#st.addonSent + 1] = { prefix = prefix, message = message, chatType = chatType, target = target }
        if env.level9 then return _G.Enum.SendAddonMessageResult.Success end
        if client == "forever" then return 0 end
        return true
    end
    d["C_ChatInfo.SendAddonMessage"] = function(prefix, message, chatType, target) return sendAddon(prefix, message, chatType, target) end
    d["C_ChatInfo.SendAddonMessageLogged"] = function(prefix, message, chatType, target) return sendAddon(prefix, message, chatType, target, true) end
    d["C_ChatInfo.AreOutgoingAddonChatMessagesRestricted"] = function() return false end
    d.SendAddonMessage = d["C_ChatInfo.SendAddonMessage"]

    -- Items: quality colours and class names, the same for every player.
    local measuredQuality = env.qualityColors -- the census's colours (#369), keyed "0" to "8"
    local function qualityColor(q)
        local c = measuredQuality and measuredQuality[tostring(q)] or QUALITY[q]
        if c then return c[1], c[2], c[3], c[4] end
    end
    d["C_Item.GetItemQualityColor"] = qualityColor
    d.GetItemQualityColor = qualityColor
    d["C_Item.GetItemClassInfo"] = function(id) return ITEM_CLASS[id] end
    d.GetItemClassInfo = d["C_Item.GetItemClassInfo"]
    d["C_Item.GetItemSubClassInfo"] = function(class, sub) local t = ITEM_SUBCLASS[class]; if t and t[sub] then return t[sub], false end end
    d.GetItemSubClassInfo = d["C_Item.GetItemSubClassInfo"]

    -- The game clock is the virtual clock's time of day (wiki: API GetGameTime: hours, minutes), day from 06:00 to 18:00
    -- (unmeasured, chosen, gap M1).
    local function offset(key)
        return env.level9 and st.character and st.character.state().player[key] or 0
    end
    local function realmTime()
        return (_G.time and _G.time() or 0) + offset("realmOffsetMinutes") * 60
    end
    local function hm()
        local t = realmTime()
        return math.floor(t / 3600) % 24, math.floor(t / 60) % 60
    end
    d.GetGameTime = hm
    d["C_DateAndTime.IsDayTime"] = function() local h = hm(); return h >= 6 and h < 18 end
    -- The calendar time is the virtual clock's UTC date (wiki: API C_DateAndTime.GetCurrentCalendarTime, CalendarTime).
    local function calendar(epoch)
        local t = _G.date and _G.date("!*t", epoch or (_G.time and _G.time() or 0))
        if type(t) ~= "table" then return nil end
        local out = { year = t.year, month = t.month, monthDay = t.day, weekday = t.wday, hour = t.hour, minute = t.min }
        -- Era's table also has a `day` field (Forever's does not; measured, Era 1.15.9.71313 and Forever 1.60.1.71309, gap M1).
        if client == "era" and env.level9 then out.day = t.day end -- level 9 only (#424)
        return out
    end
    d["C_DateAndTime.GetCurrentCalendarTime"] = function() return calendar(realmTime()) end
    if env.level9 then -- level 9 only (#405)
        env.calendarAt = calendar
        -- CTProbe M1 records hour and minute on both clients. The simulated local date uses UTC.
        d.GetLocalGameTime = function()
            local current = _G.date("*t")
            return current.hour, current.min
        end
        d["C_PetJournal.GetNumPetSources"] = function() return 12 end -- measured (CTProbe gaps I16, Era 1.15.9.71313 and Forever 1.60.1.71309): 12 pet sources
    end
    d["C_DateAndTime.GetServerTimeLocal"] = function()
        return (_G.time and _G.time() or 0) + offset("serverLocalOffsetSeconds")
    end
    -- An atlas the client has answers its size; without a recording the fake client knows no texture, so every atlas is 16 by 16 (chosen, gap M17: the real
    -- ones are, e.g., 128 by 128, and the recording of CTProbe v17 holds them). Measured (Era 1.15.9.71313 and Forever 1.60.1.71309, gap M17): the
    -- table has no `filename`, a nil name raises the usage error, and a number or "" answers nothing.
    d["C_Texture.GetAtlasInfo"] = function(atlas, ...)
        if atlas == nil and env.level9 then error("bad argument #1 to '?' (Usage: local info = C_Texture.GetAtlasInfo(atlas))", 2) end
        if type(atlas) ~= "string" or atlas == "" then
            if env.level9 then return end
            return nil
        end
        local row = env.fixtureAtlas and env.fixtureAtlas(atlas)
        if row == false then return end
        if row then
            row.rawSize = row.rawSize or (row.width and { x = row.width, y = row.height })
            return row
        end
        -- A measured miss takes precedence over the generic 16x16 placeholder.
        if st.measuredMiss and st.measuredMiss("C_Texture.GetAtlasInfo", atlas, ...) then return end
        return { width = 16, height = 16, rawSize = { x = 16, y = 16 }, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0,
            bottomTexCoord = 1, tilesHorizontally = false, tilesVertically = false, file = 0,
            filename = not env.level9 and "" or nil } -- levels 8 and lower keep the empty filename (#424)
    end

    -- The Settings API (#361; Blizzard_Settings_Shared/Blizzard_Settings.lua and Blizzard_SettingsDefinitions): categories, layouts
    -- and settings an addon registers. A setting reads and writes its table (RegisterAddOnSetting) or its getter and setter
    -- (RegisterProxySetting); SetValue runs the value-changed callbacks. Level 9 keeps initializer and layout state.
    -- Older levels retain the chainable fallback.
    local function anyObject(t)
        return setmetatable(t or {}, { __index = function(self, k) return function() return self end end })
    end
    local categories, nextID = {}, 0
    local category
    local function categoryMethods(c)
        function c:GetID() return self.ID end
        function c:GetName() return self.name end
        function c:SetName(n) self.name = n end
        function c:GetParentCategory() return self.parent end
        function c:GetSubcategories() return self.subcategories end
        if env.level9 then
            -- SettingsCategoryMixin's other methods (wow-ui-source Blizzard_Settings_Shared/Blizzard_Category.lua, Forever 1.60.1 and
            -- Era 1.15.9; #410): an addon calls category:SetExpanded(true) and the like on the category it registered.
            c.order = c.ID
            function c:GetOrder() return self.order end
            function c:SetOrder(o) self.order = o end
            function c:SetParentCategory(p) self.parent = p end
            function c:HasParentCategory() return self:GetParentCategory() ~= nil end
            function c:HasSubcategories() return #self.subcategories > 0 end
            function c:GetQualifiedName()
                -- Measured (gap W21, Era 1.15.9.71313 and Forever 1.60.1.71309): Forever's SETTINGS_SUBCATEGORY_FMT is "%s (%s)" and gives
                -- "Child (Parent)"; Era has no such string, and a subcategory's GetQualifiedName returns no value there.
                local p = self:GetParentCategory()
                if p then
                    local fmt = _G.SETTINGS_SUBCATEGORY_FMT or (client == "forever" and "%s (%s)" or nil)
                    if fmt then return fmt:format(self:GetName(), p:GetName()) end
                    return
                end
                return self:GetName()
            end
            function c:SetCategorySet(s) self.categorySet = s end
            function c:GetCategorySet()
                if self.categorySet then return self.categorySet end
                local p = self:GetParentCategory()
                if p then return p:GetCategorySet() end
            end
            function c:CreateSubcategory(n) return (category(n, nil, self)) end
            function c:SetCategoryTutorialInfo(tooltip, callback) self.tutorial = { tooltip = tooltip, callback = callback } end
            function c:GetCategoryTutorialInfo() return self.tutorial end
            function c:SetExpanded(e) self.expanded = e end
            function c:IsExpanded() return self.expanded end
            function c:ShouldSortAlphabetically() return self.shouldSortAlphabetically end
            function c:SetShouldSortAlphabetically(s) self.shouldSortAlphabetically = s end
        end
    end
    local function nextCategoryID()
        nextID = nextID + 1
        return nextID
    end
    category = function(name, frame, parent)
        local c = { ID = nextCategoryID(), name = name, frame = frame, parent = parent, subcategories = {} }
        categoryMethods(c)
        if parent then table.insert(parent.subcategories, c) end
        categories[#categories + 1] = c
        if env.level9 then
            c.layout = frame and d.CreateCanvasLayout(frame) or d.CreateVerticalLayout()
            return c, c.layout
        end
        return c, anyObject({ frame = frame })
    end
    local settingsByVar, registry = {}, nil
    if env.level9 then
        env.behaviorNames.ApproximatelyEqual = true
        d.ApproximatelyEqual = function(a, b, epsilon) return math.abs(a - b) < (epsilon or _G.MathUtil.Epsilon) end
    end
    local function equalValues(a, b)
        if type(a) == "number" and type(b) == "number" then return _G.ApproximatelyEqual(a, b) end
        return a == b
    end
    local function resolve(value)
        if type(value) == "function" then return _G.securecallfunction(value) end
        return value
    end
    local function settingMethods(s)
        if env.level9 then
            -- Blizzard_Settings_Shared/Blizzard_Setting.lua. An immediate apply always notifies, even on a no-op.
            function s:AddCommitFlag(flag) self.commitFlags = bit.bor(self.commitFlags, flag) end
            function s:SetCommitFlags(...)
                for i = 1, select("#", ...) do self:AddCommitFlag(select(i, ...)) end
            end
            function s:HasCommitFlag(flag) return bit.band(self.commitFlags, flag) > 0 end
            function s:RemoveCommitFlag(flag)
                if self:HasCommitFlag(flag) then self.commitFlags = bit.bxor(self.commitFlags, flag) end
            end
            function s:GetValue()
                if self.pendingValue ~= nil then return self.pendingValue end
                return self:GetValueDerived()
            end
            function s:ClearPendingValue() self.pendingValue, self.lockPendingValue = nil, false end
            function s:LockPendingValue() self.lockPendingValue = true end
            function s:SetPendingValue(v) self.pendingValue = v end
            function s:IsModified()
                return self.pendingValue ~= nil and not equalValues(self:GetValueDerived(), self.pendingValue)
            end
            function s:Revert()
                if self.lockPendingValue then return false end
                self:ClearPendingValue()
                self:NotifyUpdate()
            end
            function s:Commit()
                if self.pendingValue ~= nil then return self:ApplyValue(self.pendingValue) end
                _G.geterrorhandler()(("Tried to commit setting '%s' without a pending value."):format(self:GetName()))
            end
            function s:TriggerValueChanged(v)
                if registry then registry:TriggerEvent(self.variable, self, v) end
            end
            function s:SetValue(v, immediate)
                if self.locked then return end
                if immediate or not self:HasCommitFlag(_G.Settings.CommitFlag.Apply) then return self:ApplyValue(v) end
                if equalValues(self:GetValueDerived(), v) then self:ClearPendingValue() else self:SetPendingValue(v) end
                self:TriggerValueChanged(v)
            end
            function s:ApplyValue(v)
                self:ClearPendingValue()
                if self:GetValueDerived() ~= v then
                    if type(v) ~= self:GetVariableType() then
                        error(("SetValue '%s' requires '%s' type, not '%s' type."):format(self:GetName(), self:GetVariableType(), type(v)), 2)
                    end
                    self.locked = true
                    local ok, err = pcall(self.SetValueDerived, self, v)
                    self.locked = false
                    if not ok then error(err, 0) end
                end
                self:TriggerValueChanged(v)
            end
            function s:NotifyUpdate() self:TriggerValueChanged(self:GetValueDerived()) end
            function s:SetValueChangedCallback(fn)
                _G.Settings.SetOnValueChangedCallback(self.variable, function(_, st2, v) fn(st2, v) end)
            end
            function s:SetValueToDefault()
                local value = self:GetDefaultValue()
                if value == nil then return false end
                self:ApplyValue(value)
                return true
            end
        end
    end
    local function setting(variable, name, default, getter, setter, vtype, cat)
        local s = { variable = variable, name = name, default = default, vtype = vtype }
        function s:GetVariable() return self.variable end
        function s:GetVariableType() return self.vtype end
        if env.level9 then
            if s.vtype == nil then
                assert(default ~= nil)
                s.vtype = type(resolve(default))
            end
            if settingsByVar[variable] then error(("Setting variable '%s' was previously registered."):format(variable), 2) end
            function s:GetName() return resolve(self.name) end
            function s:GetDefaultValue() return resolve(self.default) end
            function s:GetValueDerived() local v = _G.securecallfunction(getter); return v end
            function s:SetValueDerived(v) _G.securecallfunction(setter, v) end
            s.commitFlags = _G.Settings.CommitFlag.None
            settingMethods(s)
        else
            s.callbacks = {}
            function s:GetName() return self.name end
            function s:GetDefaultValue() return self.default end
            function s:GetValue() local v = getter(); if v == nil then return self.default end; return v end
            function s:SetValue(v)
                setter(v)
                for _, cb in ipairs(self.callbacks) do cb.fn(cb.owner or self, self, v) end
            end
            function s:SetValueChangedCallback(fn, owner) table.insert(self.callbacks, { fn = function(_, st2, v) return fn(st2, v) end }) end
            function s:SetValueToDefault() self:SetValue(self.default) end
        end
        if variable ~= nil then settingsByVar[variable] = s end
        if type(cat) == "table" then
            cat.settings = cat.settings or {}
            cat.settings[#cat.settings + 1] = s
        end
        if env.level9 and st.settingsModel.track then st.settingsModel.track(cat, s) end
        return s
    end
    d["Settings.RegisterVerticalLayoutCategory"] = function(name) return category(name) end
    d["Settings.RegisterCanvasLayoutCategory"] = function(frame, name) return category(name, frame) end
    d["Settings.RegisterVerticalLayoutSubcategory"] = function(parent, name) return category(name, nil, parent) end
    d["Settings.RegisterCanvasLayoutSubcategory"] = function(parent, frame, name) return category(name, frame, parent) end
    d["Settings.RegisterAddOnCategory"] = function(c) if type(c) == "table" then c.registered = true end end
    d["Settings.GetCategory"] = function(id)
        for _, c in ipairs(categories) do if c.ID == id or c.name == id then return c end end
    end
    d["Settings.OpenToCategory"] = function() return true end
    -- Level 9 settings/UI/restriction helpers (unmeasured, chosen, gap W21, gap M14; Blizzard_Settings_Shared, GameTooltip.lua, Lua 5.1 table.freeze).
    if env.level9 then
        -- Blizzard_SettingsLayouts and Blizzard_SettingsPanel. Layouts belong to categories,
        -- while only the currently opened category controls automatic indentation.
        local currentLayout
        -- Direct mixins and inbound registrations share IDs, values and the callback registry.
        st.settingsModel = { nextCategoryID = nextCategoryID, byVariable = settingsByVar, allCategories = categories,
            categories = {}, methods = {}, setLayout = function(layout) currentLayout = layout end }
        categoryMethods(st.settingsModel.categories)
        settingMethods(st.settingsModel.methods)
        d["Settings.CreateCategory"] = function(name)
            local c = category(name)
            c.layout = nil
            return c
        end
        d["Settings.AssignLayoutToCategory"] = function(c, layout) c.layout = layout end
        d["Settings.AssignTutorialToCategory"] = function(c, tip, callback)
            if c then c:SetCategoryTutorialInfo(tip, callback) end
        end
        local function register(c, group, addon)
            if type(c) ~= "table" then return end
            c.registered = true
            if not c.parent then
                c.group = group or "AddOns"
                c.categorySet = addon and 2 or 1 -- Settings.CategorySet = EnumUtil.MakeEnum("Game", "AddOns")
            end
            if st.settingsModel.list then st.settingsModel.list:AddCategory(c, group, addon) end
        end
        d["Settings.RegisterCategory"] = function(c, group) register(c, group, false) end
        d["Settings.RegisterAddOnCategory"] = function(c) register(c, nil, true) end
        env.behaviorNames.CreateVerticalLayout, env.behaviorNames.CreateCanvasLayout = true, true
        d.CreateVerticalLayout = function()
            local layout = { initializers = {}, layoutType = 1 }
            function layout:GetLayoutType() return self.layoutType end
            function layout:IsVerticalLayout() return true end
            function layout:GetInitializers() return self.initializers end
            function layout:IsEmpty() return #self.initializers == 0 end
            function layout:EnumerateInitializers() return next, self.initializers, nil end
            function layout:AddInitializer(init)
                self.initializers[#self.initializers + 1] = init
                return init
            end
            function layout:AddMirroredInitializer(init)
                if init then
                    init:SetSearchIgnoredInLayout(self)
                    return self:AddInitializer(init)
                end
            end
            return layout
        end
        d.CreateCanvasLayout = function(frame)
            local layout = { frame = frame, anchorPoints = {}, layoutType = 2 }
            function layout:GetLayoutType() return self.layoutType end
            function layout:IsVerticalLayout() return false end
            function layout:GetFrame() return self.frame end
            function layout:GetAnchorPoints() return self.anchorPoints end
            function layout:AddAnchorPoint(p, x, y)
                table.insert(self.anchorPoints, { p = p, x = x, y = y })
            end
            return layout
        end
        d["Settings.OpenToCategory"] = function(id, element)
            _G.C_SettingsUtil.OpenSettingsPanel(id, element)
            local c = d["Settings.GetCategory"](id)
            local parent = c and c:GetParentCategory()
            if c and (c.registered or (parent and parent.registered)) then
                c:SetExpanded(true)
                currentLayout = c.layout
            end
        end
        local function evaluate(predicates)
            for _, predicate in ipairs(predicates or {}) do if not predicate() then return false end end
            return true
        end
        local init = {}
        st.settingsModel.initializer = init
        do
            function init:GetSetting() return self.data.setting end
            function init:SetSetting(s) self.data.setting = s end
            function init:GetName()
                local s = self:GetSetting()
                return s and s.GetName and s:GetName() or self.data.name
            end
            function init:GetData() return self.data end
            function init:GetFrameTemplate() return self.frameTemplate end
            function init:GetTooltip() return self.data.tooltip end
            function init:GetOptions() return self.data.options end
            function init:AddModifyPredicate(fn)
                self.modifyPredicates = self.modifyPredicates or {}
                table.insert(self.modifyPredicates, fn)
            end
            function init:GetModifyPredicates() return self.modifyPredicates end
            function init:EvaluateModifyPredicates() return evaluate(self.modifyPredicates) end
            function init:AddShownPredicate(fn)
                self.shownPredicates = self.shownPredicates or {}
                table.insert(self.shownPredicates, fn)
            end
            function init:GetShownPredicates() return self.shownPredicates end
            function init:ShouldShow() return evaluate(self.shownPredicates) end
            function init:SetParentInitializer(parent, fn)
                assert(parent)
                if parent == self then error("SettingsListElementInitializer:SetParentInitializer initializer cannot be self.") end
                self.parentInitializer = parent
                if fn then self:AddModifyPredicate(fn) end
            end
            function init:GetParentInitializer() return self.parentInitializer end
            function init:IsParentInitializerInLayout()
                if currentLayout and currentLayout:IsVerticalLayout() then
                    for _, item in currentLayout:EnumerateInitializers() do
                        if item == self.parentInitializer then return true end
                    end
                end
                return false
            end
            function init:AddSearchTags(...)
                self.searchTags = self.searchTags or {}
                for i = 1, select("#", ...) do
                    local tag = select(i, ...)
                    if type(tag) == "string" and tag ~= "" then self.searchTags[#self.searchTags + 1] = tag:upper() end
                end
            end
            function init:SetSearchIgnoredInLayout(layout)
                self.searchIgnoredLayouts = self.searchIgnoredLayouts or {}
                table.insert(self.searchIgnoredLayouts, layout)
            end
            function init:IsSearchIgnoredInLayout(layout)
                for _, item in ipairs(self.searchIgnoredLayouts or {}) do if item == layout then return true end end
                return false
            end
            function init:Indent() self.data.indent = 15 end
            function init:GetIndent() return (self.data.indent or self:IsParentInitializerInLayout()) and 15 or 0 end
        end
        d["Settings.CreateElementInitializer"] = function(template, data)
            local row = { frameTemplate = template, data = data or {} }
            for key, fn in pairs(init) do row[key] = fn end
            return row
        end
        d["Settings.CreatePanelInitializer"] = function(template, data)
            local row = d["Settings.CreateElementInitializer"](template, data)
            for _, obj in pairs(row.data.settings or {}) do row:AddSearchTags(obj:GetName()) end
            row.IsNewTagShown = _G.SettingsListPanelInitializer.IsNewTagShown
            row.MarkSettingAsSeen = _G.SettingsListPanelInitializer.MarkSettingAsSeen
            return row
        end
        d["Settings.CreateSettingInitializer"] = function(template, data)
            local init = d["Settings.CreateElementInitializer"](template, data)
            local obj = init:GetSetting()
            if obj and obj.GetName then init:AddSearchTags(obj:GetName()) end
            if client == "forever" then init.isSettingElement = true end
            return init
        end
        d["Settings.CreateSettingInitializerData"] = function(s, options, tooltip)
            return { setting = s, options = options or {}, tooltip = tooltip, name = s and s.GetName and s:GetName() or "" }
        end
        d["Settings.CreateControlInitializer"] = function(template, s, options, tooltip)
            return d["Settings.CreateSettingInitializer"](template, d["Settings.CreateSettingInitializerData"](s, options, tooltip))
        end
        d["Settings.RegisterInitializer"] = function(cat, init)
            if cat and cat.layout and cat.layout.AddInitializer then cat.layout:AddInitializer(init)
            elseif st.onChosen then st.onChosen("Settings.RegisterInitializer") end
        end
        for _, kind in ipairs({ "Checkbox", "Slider", "Dropdown", "ColorSwatch" }) do
            local create = "Settings.Create" .. kind
            env.behaviorNames[create], env.behaviorNames[create .. "Initializer"] = true, true
            d[create .. "Initializer"] = function(s, options, tooltip)
                -- Older plans accept incomplete controls. Report the fallback instead of rejecting those plans.
                local t = s and s.GetVariableType and s:GetVariableType()
                if (kind == "Checkbox" and t ~= "boolean") or (kind == "Slider" and (t ~= "number" or options == nil))
                    or (kind == "Dropdown" and options == nil) then
                    if st.onChosen then st.onChosen(create .. "Initializer") end
                end
                return d["Settings.CreateControlInitializer"]("Settings" .. kind .. "ControlTemplate", s, options, tooltip)
            end
            local function add(cat, s, options, tooltip)
                local init = d[create .. "Initializer"](s, options, tooltip)
                d["Settings.RegisterInitializer"](cat, init)
                return init
            end
            if kind == "Checkbox" then
                d["Settings.CreateCheckboxWithOptions"] = add
                d[create] = function(cat, s, tooltip) return add(cat, s, nil, tooltip) end
            elseif kind == "ColorSwatch" then
                d[create] = function(cat, s, tooltip, options) return add(cat, s, options, tooltip) end
            else d[create] = add end
        end
        for _, key in ipairs({ "CreateCategory", "AssignLayoutToCategory", "AssignTutorialToCategory", "RegisterCategory",
            "CreateCheckboxWithOptions", "RegisterInitializer", "RegisterAddOnCategory", "OpenToCategory",
            "GetCategory", "RegisterVerticalLayoutCategory", "RegisterCanvasLayoutCategory", "RegisterVerticalLayoutSubcategory",
            "RegisterCanvasLayoutSubcategory", "CreateElementInitializer", "CreatePanelInitializer", "CreateSettingInitializer",
            "CreateSettingInitializerData", "CreateControlInitializer" }) do env.behaviorNames["Settings." .. key] = true end
        -- Blizzard_SettingControls and SettingsSearchableElementMixin.
        env.behaviorNames.CreateSettingsButtonInitializer = true
        env.behaviorNames.CreateSettingsListSectionHeaderInitializer = true
        d.CreateSettingsButtonInitializer = function(name, text, click, tooltip, tags, tagID, gameData, event)
            local data = { name = name, buttonText = text, buttonClick = click, tooltip = tooltip, newTagID = tagID, gameDataFunc = gameData }
            if env.client == "forever" then data.gameDataEvent = event end
            local init = _G.Settings.CreateElementInitializer("SettingButtonControlTemplate", data)
            assert(tags ~= nil)
            if tags then init:AddSearchTags(name); init:AddSearchTags(text) end
            return init
        end
        d.CreateSettingsListSectionHeaderInitializer = function(name, tooltip, tagID)
            return _G.Settings.CreateElementInitializer("SettingsListSectionHeaderTemplate", { name = name, tooltip = tooltip, newTagID = tagID })
        end
        env.behaviorNames.CreateSettingsExpandableSectionInitializer = true
        env.behaviorNames.CreateSettingsCheckboxSliderInitializer = true
        env.behaviorNames.CreateSettingsCheckboxDropdownInitializer = true
        d.CreateSettingsExpandableSectionInitializer = function(name, tooltip)
            local row = d["Settings.CreateElementInitializer"]("SettingsExpandableSectionTemplate", {name=name, tooltip=tooltip})
            row.GetExtent = _G.SettingsExpandableSectionInitializer.GetExtent
            return row
        end
        -- Keep the earlier setting/options aliases alongside the two named controls.
        d.CreateSettingsCheckboxSliderInitializer = function(cb, label, tip, slider, options, text, help, tag)
            local row = d["Settings.CreateSettingInitializer"]("SettingsCheckboxSliderControlTemplate", {
                name=label, tooltip=tip, cbSetting=cb, cbLabel=label, cbTooltip=tip, sliderSetting=slider,
                sliderOptions=options, sliderLabel=text, sliderTooltip=help, newTagID=tag })
            row.data.setting, row.data.options = cb, options
            row:AddSearchTags(label, text)
            return row
        end
        d.CreateSettingsCheckboxDropdownInitializer = function(cb, label, tip, dropdown, options, text, help)
            local row = d["Settings.CreateSettingInitializer"]("SettingsCheckboxDropdownControlTemplate", {
                name=label, tooltip=tip, cbSetting=cb, cbLabel=label, cbTooltip=tip, dropdownSetting=dropdown,
                dropdownOptions=options, dropDownLabel=text, dropDownTooltip=help })
            row.data.setting, row.data.options = cb, options
            return row
        end
        d["ContainerFrameItemButtonMixin.GetBagID"] = function(self)
            local p = type(self) == "table" and type(self.GetParent) == "function" and self:GetParent()
            if type(p) == "table" and type(p.GetID) == "function" then
                local id = p:GetID()
                if type(id) == "number" then return id end
            end
            return 0
        end
        d["ContainerFrameMixin.GetBagID"] = function(self)
            if type(self) == "table" and type(self.GetID) == "function" then
                local id = self:GetID()
                if type(id) == "number" then return id end
            end
            return 0
        end
        for _, method in ipairs({ "RegisterAddOnSetting", "RegisterProxySetting", "GetSetting", "GetValue", "SetValue",
            "NotifyUpdate", "SetOnValueChangedCallback" }) do env.behaviorNames["Settings." .. method] = true end
        d["Settings.GetSetting"] = function(variable) return settingsByVar[variable] end
        d["Settings.GetValue"] = function(variable)
            local s = settingsByVar[variable]
            if s then return s:GetValue() end
            return nil
        end
        d["Settings.SetValue"] = function(variable, value, force)
            local s = settingsByVar[variable]
            if not s then error(("Setting for variable '%s' did not exist."):format(variable), 2) end
            s:SetValue(value, force)
        end
        d["Settings.NotifyUpdate"] = function(variable)
            local s = settingsByVar[variable]
            if s then s:NotifyUpdate() end
        end
        d["Settings.SetOnValueChangedCallback"] = function(variable, callback, owner)
            if not registry then
                registry = _G.CreateFromMixins(_G.CallbackRegistryMixin)
                registry:OnLoad()
                registry:SetUndefinedEventsAllowed(true)
            end
            return registry:RegisterCallbackWithHandle(variable, callback, owner)
        end
        d["ProxySettingMixin.Init"] = function(self, name, variable, variableType, defaultValue, getValue, setValue)
            if type(self) == "table" then
                self.name, self.variable, self.variableType, self.defaultValue = name, variable, variableType, defaultValue
                self.getValue, self.setValue = getValue, setValue
            end
        end
        -- Blizzard_GameTooltip/Classic and Mainline/GameTooltip.lua.
        d["GameTooltip_OnLoad"] = function(tip)
            _G.SharedTooltip_OnLoad(tip)
            local interval = _G.TOOLTIP_UPDATE_TIME or 0.2
            if env.client == "era" then
                tip.needsReset, tip.updateTooltip = true, interval
            else
                tip.updateTooltipTimer = interval
                if tip.supportsDataRefresh then tip:RegisterEvent("TOOLTIP_DATA_UPDATE") end
            end
        end
        d["GameTooltipUnitHealthBarMixin.OnLoad"] = function() end
        d["table.freeze"] = function(t)
            if env.markFrozen then env.markFrozen(t) end
            return t
        end
        d["DebuffTypeColor"] = {
            none = { r = 0.80, g = 0, b = 0 },
            [""] = { r = 0.80, g = 0, b = 0 },
            Magic = { r = 0.20, g = 0.60, b = 1.00 },
            Curse = { r = 0.60, g = 0.00, b = 1.00 },
            Disease = { r = 0.60, g = 0.40, b = 0.00 },
            Poison = { r = 0.00, g = 0.60, b = 0.00 },
            Bleed = { r = 0.80, g = 0.00, b = 0.00 },
        }
        if not env.level9 then
            d["GetCurrentEnvironment"] = function() return _G end
            d["table.keys"] = function(t)
                local out = {}
                if type(t) == "table" then for k in pairs(t) do out[#out + 1] = k end end
                return out
            end
            d["GetKeysArray"] = d["table.keys"]
            d["GetValuesArray"] = function(t)
                local out = {}
                if type(t) == "table" then for _, v in pairs(t) do out[#out + 1] = v end end
                return out
            end
        end
        d["C_PetJournal.GetNumPets"] = function() return 0, 0 end
        d["C_ToyBox.GetNumFilteredToys"] = function() return 0 end
        d["C_ToyBox.GetNumToys"] = function() return 0 end
        d["C_ToyBox.GetNumTotalDisplayedToys"] = function() return 0 end
        d["C_ToyBox.GetNumLearnedDisplayedToys"] = function() return 0 end
        d["SharedTooltip_OnLoad"] = function() end
        d["UICheckButtonFontString_SetParentKeyAlias"] = function(self)
            if type(self) == "table" and type(self.GetParent) == "function" then
                local p = self:GetParent()
                if type(p) == "table" then
                    p.text = self
                    if p.Text == nil then p.Text = self end
                end
            end
        end
        d["StripHyperlinks"] = function(text)
            if type(text) ~= "string" then return "" end
            local out = text:gsub("|H[^|]*|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T[^|]*|t", ""):gsub("|A[^|]*|a", "")
            return out
        end
        d["C_StringUtil.StripHyperlinks"] = d["StripHyperlinks"]
        d["CalculateTotalNumberOfFreeBagSlots"] = function()
            local total = 0
            local fn = _G.C_Container and _G.C_Container.GetContainerNumFreeSlots or _G.GetContainerNumFreeSlots
            if type(fn) == "function" then
                for bag = 0, 4 do
                    local free = fn(bag)
                    if type(free) == "number" then total = total + free end
                end
            end
            return total
        end
        d["C_Container.CalculateTotalNumberOfFreeBagSlots"] = d["CalculateTotalNumberOfFreeBagSlots"]
        env.behaviorNames.CalculateTotalNumberOfFreeBagSlots = true
        env.behaviorNames["C_Container.CalculateTotalNumberOfFreeBagSlots"] = true
        d["C_Texture.GetAtlasElements"] = function() return {} end
        if not env.level9 then
            d["EnumUtil.MakeEnum"] = function(...)
                local enum = {}
                for i = 1, select("#", ...) do
                    local k = select(i, ...)
                    if k ~= nil then enum[k] = i end
                end
                return enum
            end
        end
        d["ChatFrameEditBoxMixin.OnEditFocusGained"] = function() end
        d["ChatFrameEditBoxMixin.OnEditFocusLost"] = function() end
        d["ChatFrameEditBoxMixin.OnTextChanged"] = function() end
        d["ChatFrameEditBoxMixin.OnTextSet"] = function() end
        d["ScrollingFontMixin.GetFontString"] = function(self)
            if not rawget(self, "FontString") and type(self.CreateFontString) == "function" then
                self.FontString = self:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            end
            return rawget(self, "FontString")
        end
        d["ScrollingFontMixin.GetScrollBox"] = function(self)
            if not rawget(self, "ScrollBox") then
                local sb = _G.CreateFrame("Frame", nil, self)
                if type(_G.ScrollBoxListMixin) == "table" then
                    for k, v in pairs(_G.ScrollBoxListMixin) do rawset(sb, k, v) end
                end
                self.ScrollBox = sb
            end
            return rawget(self, "ScrollBox")
        end
        d["ScrollingFontMixin.SetText"] = function(self, text)
            local fs = self:GetFontString()
            if fs and type(fs.SetText) == "function" then fs:SetText(text) end
        end
        if not env.level9 then
            d["ipairs_reverse"] = function(t)
                local function iter(tbl, i)
                    i = i - 1
                    if i > 0 then return i, tbl[i] end
                end
                return iter, t, #t + 1
            end
        end
        d["ConvertSecondsToUnits"] = function(timestamp)
            timestamp = math.max(tonumber(timestamp) or 0, 0)
            local days = math.floor(timestamp / 86400)
            timestamp = timestamp - days * 86400
            local hours = math.floor(timestamp / 3600)
            timestamp = timestamp - hours * 3600
            local minutes = math.floor(timestamp / 60)
            timestamp = timestamp - minutes * 60
            local seconds = math.floor(timestamp)
            local milliseconds = math.floor((timestamp - seconds) * 1000)
            return { timestamp = timestamp, days = days, hours = hours, minutes = minutes, seconds = seconds, milliseconds = milliseconds }
        end

    end
    -- RegisterAddOnSetting(category, variable, variableKey, variableTbl, variableType, name, defaultValue); the older form
    -- (category, name, variable, variableType, defaultValue) keeps the value in the setting.
    d["Settings.RegisterAddOnSetting"] = function(cat, variable, key, tbl, vtype, name, default)
        if type(tbl) == "table" then
            if env.level9 and tbl[key] == nil then tbl[key] = default end
            return setting(variable, name, default, function() return tbl[key] end, function(v) tbl[key] = v end, vtype, cat)
        end
        -- the older form: (category, name, variable, variableType, defaultValue) arrives as variable = name, key = variable,
        -- tbl = variableType, vtype = defaultValue
        local box = {}
        if env.level9 then box.v = vtype end
        return setting(key, variable, vtype, function() return box.v end, function(v) box.v = v end, tbl, cat)
    end
    d["Settings.RegisterProxySetting"] = function(cat, variable, vtype, name, default, getter, setter)
        if env.level9 then
            if type(resolve(name)) ~= "string" then error("'name' requires string type or a function that returns a string.", 2) end
            if type(variable) ~= "string" then error("'variable' requires string type.", 2) end
            if vtype ~= nil and type(vtype) ~= "string" then error("'variableType' requires string type.", 2) end
            if vtype ~= nil and default ~= nil and type(resolve(default)) ~= vtype then
                error(("'defaultValue' argument for '%s' doesn't match variable type '%s'."):format(variable, vtype), 2)
            end
        end
        return setting(variable, name, default, getter or function() end, setter or function() end, vtype, cat)
    end
    if not env.level9 then
        local function initializer(s) return anyObject({ setting = s, GetSetting = function(self) return self.setting end }) end
        d["Settings.CreateCheckbox"] = function(cat, s) return initializer(s) end
        d["Settings.CreateSlider"] = function(cat, s) return initializer(s) end
        d["Settings.CreateDropdown"] = function(cat, s) return initializer(s) end
        d["Settings.CreateCheckboxWithOptions"] = function(cat, s) return initializer(s) end
    end
    if env.level9 then
        -- Both Blizzard_Settings_Shared versions express slider rate as units per step.
        env.behaviorNames["Settings.CreateSliderOptions"] = true
        env.behaviorNames["SettingsSliderOptionsMixin.SetLabelFormatter"] = true
        env.behaviorNames["Settings.CreateControlTextContainer"] = true
        d["SettingsSliderOptionsMixin.SetLabelFormatter"] = function(self, labelType, value)
            self.formatters = self.formatters or {}
            self.formatters[labelType] = _G.CreateMinimalSliderFormatter(labelType, value)
        end
        local function addRow(self, value, label, tooltip, controlType)
            local row = { value = value, label = label, text = label, tooltip = tooltip, controlType = controlType }
            self.data[#self.data + 1] = row
            return row
        end
        d["Settings.CreateSliderOptions"] = function(minValue, maxValue, rate)
            return { minValue = minValue or 0, maxValue = maxValue or 1, steps = rate and (maxValue - minValue) / rate or 100,
                SetLabelFormatter = _G.SettingsSliderOptionsMixin.SetLabelFormatter }
        end
        d["Settings.CreateControlTextContainer"] = function()
            local c = { data = {} }
            function c:Init() self.data = {} end
            function c:GetData() return self.data end
            function c:Add(value, label, tooltip) return addRow(self, value, label, tooltip, _G.Settings.ControlType.Radio) end
            function c:AddCheckbox(value, label, tooltip) return addRow(self, value, label, tooltip, _G.Settings.ControlType.Checkbox) end
            return c
        end
    else
        d["Settings.CreateSliderOptions"] = function(minValue, maxValue, step)
            return anyObject({ minValue = minValue, maxValue = maxValue, steps = step })
        end
        d["Settings.CreateControlTextContainer"] = function()
            local c = { data = {} }
            function c:Add(value, label, tooltip) table.insert(self.data, { value = value, label = label, tooltip = tooltip }) end
            function c:GetData() return self.data end
            return c
        end
    end

    -- === Level 9 idle character (feat/l9-idle): the most-used functions the coverage report listed as stubs. Every answer is
    -- (unmeasured, chosen, gap M14) unless it says otherwise; the census has no return for any of them. Level 8 keeps its stubs.
    if env.level9 then
        -- C_AddOns.LoadAddOn(name) -> loaded, reason (wiki: API C_AddOns.LoadAddOn). The run's addons (the list above) are
        -- installed and already loading or loaded, so they answer true; any other name is not installed: false, "MISSING".
        d["C_AddOns.LoadAddOn"] = function(n)
            local installed = find(n)
            if installed and installed.stock then return true, nil end
            if installed then return true end
            -- level 9 (#400): the runner loads a load-on-demand folder beside the addon; without it nothing else is installed
            if env.loadOnDemand then
                if next(disabled) or next(exceptions) then
                    local a = metadata(n)
                    if off(a) then return false, "DISABLED" end
                    local _, reason = loadable(a, true)
                    if reason == "DEP_DISABLED" then return false, reason end
                end
                local ok, reason = env.loadOnDemand(n)
                if reason == "CORRUPT" or reason == "DEP_MISSING" then failed[n:lower()] = reason end
                if ok then return true, nil end -- H5: successful first load includes the empty reason
                return false, reason
            end
            return false, "MISSING"
        end
        d.LoadAddOn = d["C_AddOns.LoadAddOn"]

        -- Cooldowns: nothing is on cooldown (wiki: API GetSpellCooldown, GetItemCooldown, GetActionCooldown: start 0 and duration 0
        -- mean ready, enabled 1, modRate 1). A missing argument is no spell: nothing.
        -- Measured (CTProbe v19, Era 1.15.9 and Forever 1.60.1, gap S1): an empty action slot answers 0, 0, false, 1 (not enabled); an item id past the game's
        -- data answers 0, 0, 0 and a spell id past it answers nothing in the table form (more than 9999999 stands for such an id).
        local function ready(...) if (...) ~= nil then return 0, 0, 1, 1 end end
        d.GetSpellCooldown = ready
        d.GetItemCooldown = function(i) if i ~= nil then return 0, 0, (tonumber(i) or 0) > 9999999 and 0 or 1 end end
        d.GetActionCooldown = function(slot) if slot ~= nil then return 0, 0, false, 1 end end

        -- === Documented functions that answer nilable values or tables (feat/l9-docobj). All unmeasured, chosen (gap M14): an idle character
        -- standing in a city with no target, no group, no nameplates, no cast and nothing on cooldown. nil is the documented answer
        -- when the thing is absent (the wiki pages of each function say so); each is an explicit function so the coverage report
        -- counts it as answered.
        -- Each of them tells the answered-nothing report about the call (env.onDefault, set by H.level8 while a run records), and
        -- env.nothingNames lets H.level8 mark the source "fake_defaults.lua (nothing)" so the coverage report counts it apart.
        env.nothingNames = env.nothingNames or {}
        local function nothing(name)
            local fn = function(...) if env.onDefault then env.onDefault(name, ...) end end
            env.nothingNames[name] = fn
            return fn
        end
        local function empty(name)
            local fn = function(...) if env.onDefault then env.onDefault(name, ...) end; return {} end
            env.nothingNames[name] = fn
            return fn
        end
        -- The player's health is full and the Warrior's rage is empty (UnitHealth above); a percent is a ratio (a full bar reads 1, an empty one 0)
        -- and an absent unit reads 0. Measured (CTProbe v16 /ctp values, Era 1.15.9.71313, a character at 239 of 239 health): UnitHealthPercent("player") is 1.
        d.UnitHealthPercent = function(u) if isPlayer(u) then return 1 end; return 0 end
        d.UnitPowerPercent = function(u) return 0 end
        -- UnitReaction(unit, otherUnit): 5 is friendly (wiki: API UnitReaction); a unit that does not exist has no reaction.
        d.UnitReaction = function(a, b) if isPlayer(a) and isPlayer(b) then return 5 end end
        d.UnitRealmRelationship = function(u) if isPlayer(u) then return 1 end end -- 1 is the same realm
        d.UnitTokenFromGUID = function(g) if g ~= nil and g == guid then return "player" end end
        d.UnitGetIncomingHeals = function(u) if isPlayer(u) then return 0 end end
        for _, name in ipairs({ "UnitThreatSituation", "UnitThreatPercentageOfLead", "UnitCastingDuration", "UnitChannelDuration",
            "UnitEmpoweredChannelDuration", "UnitEmpoweredStagePercentages", "UnitPhaseReason", "UnitPvpClassification", "UnitBattlePetLevel",
            "GetRaidTargetIndex", "GetUnitChargedPowerPoints", "GetUnitPowerBarInfoByID", "GetXPExhaustion" }) do d[name] = nothing(name) end
        d.GetPlayerFacing = function() return 0 end -- facing north
        d.GetMirrorTimerProgress = function() return 0 end

        -- A class colour from RAID_CLASS_COLORS (wiki: API C_ClassColor.GetClassColor): a ColorMixin, nil for an unknown class.
        d["C_ClassColor.GetClassColor"] = function(file)
            local c = type(file) == "string" and type(rawget(_G, "RAID_CLASS_COLORS")) == "table" and _G.RAID_CLASS_COLORS[file]
            if type(c) == "table" and type(_G.CreateColor) == "function" then return _G.CreateColor(c.r, c.g, c.b, c.a) end
        end
        -- C_CreatureInfo.GetClassInfo(classID): ClassInfo { className, classFile, classID } from GetClassInfo, nil for an unknown id.
        d["C_CreatureInfo.GetClassInfo"] = function(id)
            if type(_G.GetClassInfo) ~= "function" then return nil end
            local name, file, cid = _G.GetClassInfo(id)
            if name then return { className = name, classFile = file, classID = cid } end
            if client == "era" and id == 0 then return nil end
        end

        -- No target, no nameplates, no open dialog, no talents tree loaded, no auras by id.
        for _, name in ipairs({ "C_NamePlate.GetNamePlateForUnit", "C_Spell.IsSpellInRange", "C_Item.IsItemInRange", "C_Spell.GetSpellCharges",
            "C_Spell.GetSpellChargeDuration", "C_Spell.GetSpellLossOfControlCooldownInfo", "C_Item.GetItemIconByID", "C_Item.GetItemNameByID",
            "C_Item.GetItemQualityByID", "C_Item.GetCurrentItemLevel", "C_Item.GetItemFamily", "C_UnitAuras.GetPlayerAuraBySpellID",
            "C_UnitAuras.GetAuraDataByAuraInstanceID", "C_UnitAuras.GetAuraDataBySpellName", "C_UnitAuras.GetUnitAuraBySpellID",
            "C_Traits.GetConfigInfo", "C_Traits.GetNodeInfo", "C_Traits.GetEntryInfo", "C_Traits.GetDefinitionInfo", "C_Traits.GetTreeNodes",
            "C_Traits.GetGroupDisplayInfoByTreeID", "C_Traits.GetGroupCurrencyInfo", "C_ClassTalents.GetActiveConfigID",
            "C_SpecializationInfo.GetTalentInfo", "C_QuestLog.GetLogIndexForQuestID", "C_QuestLog.GetTitleForQuestID",
            "C_ChallengeMode.GetActiveChallengeMapID", "C_AzeriteItem.FindActiveAzeriteItem", "C_Map.GetMapGroupMembersInfo",
            "C_Reputation.GetWatchedFactionData", "C_Reputation.GetFactionDataByID", "C_BattleNet.GetGameAccountInfoByID",
            "C_BattleNet.GetAccountInfoByID", "C_GossipInfo.GetFriendshipReputation", "C_EncounterJournal.GetSectionInfo",
            "C_LFGList.GetSearchResultInfo", "C_LFGList.GetActivityInfoTable", "C_XMLUtil.GetTemplateInfo", "C_TooltipInfo.GetHyperlink",
            "C_TooltipInfo.GetUnit" }) do d[name] = nothing(name) end
        -- Lists: nothing to list (nameplates, gossip, equipment sets, chat bubbles, spell costs, pvp talents, quest objectives).
        for _, name in ipairs({ "C_NamePlate.GetNamePlates", "C_GossipInfo.GetOptions", "C_GossipInfo.GetAvailableQuests",
            "C_GossipInfo.GetActiveQuests", "C_EquipmentSet.GetEquipmentSetIDs", "C_ChatBubbles.GetAllChatBubbles", "C_Spell.GetSpellPowerCost",
            "C_SpecializationInfo.GetAllSelectedPvpTalentIDs", "C_QuestLog.GetQuestObjectives" }) do d[name] = empty(name) end
        d["C_IncomingSummon.IncomingSummonStatus"] = function() return 0 end -- SummonStatus.None
        d["C_EditMode.GetLayouts"] = function() return { layouts = {}, activeLayout = 1 } end
        -- CurrencyInfo (wiki: API C_CurrencyInfo.GetCurrencyInfo): a currency the character never earned: zero of it.
        d["C_CurrencyInfo.GetCurrencyInfo"] = function(id)
            if type(id) ~= "number" then return nil end
            return { name = "Currency " .. id, description = "", isHeader = false, isHeaderExpanded = false, isTypeUnused = false,
                isShowInBackpack = false, quantity = 0, trackedQuantity = 0, iconFileID = nil, maxQuantity = 0, canEarnPerWeek = false,
                quantityEarnedThisWeek = 0, isTradeable = false, quality = 1, maxWeeklyQuantity = 0, totalEarned = 0, discovered = false,
                useTotalEarnedForMaxQty = false }
        end
        -- The bool picks one of two colour values (wiki: API C_CurveUtil.EvaluateColorValueFromBoolean).
        d["C_CurveUtil.EvaluateColorValueFromBoolean"] = function(b, ifTrue, ifFalse) if b then return ifTrue end; return ifFalse end

        -- More idle answers from the same report (feat/l9-docobj). Nothing is open, tracked, queued or selected: a lookup of one thing
        -- answers nil, a list is empty, and a plain yes-or-no is no. The encounter, damage meter, scenario, widget, club and
        -- collection systems have no data on an idle character.
        for _, name in ipairs({
            "C_CreatureInfo.GetRaceInfo", "C_Secrets.GetSpellAuraSecrecy", "C_EncounterTimeline.GetEventTimeRemaining",
            "C_EncounterTimeline.GetEventState", "C_EncounterTimeline.GetEventInfo",
            "C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor", "C_BattleNet.GetGameAccountInfoByGUID",
            "C_PartyInfo.GetLootMethod", "C_FriendList.GetFriendInfo", "C_AssistedCombat.GetNextCastSpell", "GetUnitPowerBarInfo",
            "C_UnitAuras.GetAuraDuration", "C_Traits.GetTreeInfo", "C_Reputation.GetGuildFactionData", "C_Item.GetItemLink",
            "C_Item.GetItemIcon", "C_EncounterTimeline.GetViewType", "C_CooldownViewer.GetCooldownViewerCooldownInfo",
            "GetSpecializationSystem", "C_UIWidgetManager.GetScenarioHeaderDelvesWidgetVisualizationInfo",
            "C_UIWidgetManager.GetIconAndTextWidgetVisualizationInfo", "C_Spell.GetSpellLossOfControlCooldownDuration",
            "C_Secrets.GetSpellCooldownSecrecy", "C_ScenarioInfo.GetScenarioInfo",
            "C_Item.GetItemGUID", "C_Housing.GetTrackedHouseGuid", "C_EncounterJournal.GetSectionIconFlags",
            "C_DeathInfo.GetCorpseMapPosition", "C_DamageMeter.GetCombatSessionFromType", "C_DamageMeter.GetCombatSessionFromID",
            "C_AssistedCombat.GetActionSpell", "C_AreaPoiInfo.GetAreaPOIInfo", "C_ActionBar.FindAssistedCombatActionButtons",
            "C_UnitAuras.GetAuraDispelTypeColor", "C_PlayerInfo.GetPlayerMythicPlusRatingSummary",
            "C_ClassTalents.GetLastSelectedSavedConfigID", "C_ChallengeMode.GetDungeonScoreRarityColor",
            "C_SpellBook.FindBaseSpellByID", "C_EditMode.GetAccountSettings", "GetUnitPowerBarStringsByID",
            "C_UnitAuras.GetCooldownAuraBySpellID", "C_Traits.GetTreeHash", "C_Item.GetItemSpecInfo", "C_Item.GetItemQuality",
            "C_Item.GetItemName", "C_Item.GetItemMaxStackSizeByID", "C_Item.GetItemMaxStackSize", "C_Item.GetItemInventoryTypeByID",
            "C_Item.GetItemInventoryType", "C_Item.GetCurrentItemTransmogInfo", "C_Item.GetBaseItemTransmogInfo",
            "C_Item.GetAppliedItemTransmogInfo", "C_EncounterTimeline.GetTrackType", "C_EncounterTimeline.GetTrackMaxEventDuration",
            "C_EncounterTimeline.GetTrackInfo", "C_EncounterTimeline.GetEventTrack", "C_EncounterTimeline.GetEventTimer",
            "C_EncounterTimeline.GetEventTimeElapsed", "C_EncounterTimeline.GetEventHighlightTime", "C_EncounterTimeline.GetCurrentTime",
            "C_EncounterEvents.GetEventSound", "C_EncounterEvents.GetEventInfo", "C_EncounterEvents.GetEventColor",
            "C_CooldownViewer.GetCooldownViewerCategorySet", "C_ChallengeMode.GetMapScoreInfo",
            "C_ChallengeMode.GetChallengeCompletionInfo", "C_QuestLog.GetQuestWatchType", "C_QuestLog.GetQuestTagInfo",
            "C_PlayerInfo.GetContentDifficultyQuestForPlayer", "C_PlayerInfo.GetContentDifficultyCreatureForPlayer",
            "C_Item.GetItemLinkByGUID", "C_Item.GetItemIDByGUID", "C_InputInterfaceStyle.GetCurrentStyle", "UnitCreatureID",
            "UnitBattlePetType", "GetUnitPowerBarStrings", "C_VoiceChat.GetMemberName",
            "C_UIWidgetManager.GetTextWithSubtextWidgetVisualizationInfo", "C_UIWidgetManager.GetTextWithStateWidgetVisualizationInfo",
            "C_UIWidgetManager.GetStatusBarWidgetVisualizationInfo", "C_UIWidgetManager.GetDoubleStatusBarWidgetVisualizationInfo",
            "C_UIWidgetManager.GetDoubleStateIconRowVisualizationInfo", "C_TransmogCollection.GetSourceInfo",
            "C_Traits.GetTreeCurrencyInfo", "C_TradeSkillUI.GetItemReagentQualityInfo", "C_SpellBook.FindSpellOverrideByID",
            "C_ScenarioInfo.GetScenarioStepInfo", "C_MythicPlus.GetSeasonBestForMap", "C_MountJournal.GetMountFromSpell",
            "C_LFGInfo.GetDungeonInfo", "C_GossipInfo.GetFriendshipReputationRanks", "C_GamePad.GetDeviceMappedState",
            "C_EncounterTimeline.GetEventColor", "C_DamageMeter.GetSessionDurationSeconds", "C_DamageMeter.GetCombatSessionSourceFromType",
            "C_DamageMeter.GetCombatSessionSourceFromID", "C_CurrencyInfo.GetCurrencyInfoFromLink", "C_CurrencyInfo.GetBasicCurrencyInfo",
            "C_ClubFinder.GetPlayerClubApplicationStatus",
            "C_Club.GetInfoFromLastCommunityChatLine", "C_BattleNet.GetAccountInfoByGUID",
            "C_AzeriteEssence.GetEssenceInfo", "C_AreaPoiInfo.GetAreaPOIForMap", "PlayerGetTimerunningSeasonID", "GetResSicknessDuration",
            "C_VoiceChat.GetMemberGUID", "C_UnitAuras.GetAuraBaseDuration", "C_SuperTrack.GetSuperTrackedQuestID",
            "C_Soulbinds.GetSoulbindData", "C_PvP.GetMatchPVPStatColumns",
        }) do d[name] = nothing(name) end
        for _, name in ipairs({
            "C_EncounterTimeline.GetEventList", "C_ChallengeMode.GetMapTable", "C_MapExplorationInfo.GetExploredMapTextures",
            "C_Map.GetMapArtLayers", "C_MountJournal.GetMountIDs", "C_UnitAuras.GetUnitAuras", "C_QuestLog.GetAllCompletedQuestIDs",
            "C_Item.GetItemStats", "C_ClassTalents.GetConfigIDsBySpecID", "C_EquipmentSet.GetItemLocations", "C_TaskQuest.GetQuestsOnMap",
            "C_EncounterTimeline.GetTrackList", "C_EncounterTimeline.GetSortedEventList", "C_EncounterEvents.GetEventList",
            "C_ChallengeMode.GetGuildLeaders", "C_PetInfo.GetPetFoodTypes", "C_ContentTracking.GetTrackedIDs",
            "C_Engraving.GetRunesForCategory", "C_Engraving.GetRuneCategories", "C_VoiceChat.GetTtsVoices",
            "C_Traits.GetConfigsByType", "C_TaxiMap.GetAllTaxiNodes", "C_System.GetFrameStack", "C_QuestInfoSystem.GetQuestRewardSpells",
            "C_MythicPlus.GetRunHistory", "C_MythicPlus.GetCurrentAffixes", "C_MountJournal.GetCollectedDragonridingMounts",
            "C_MapExplorationInfo.GetExploredAreaIDsAtPosition", "C_DeathRecap.GetRecapEvents", "C_DamageMeter.GetAvailableCombatSessions",
            "C_Club.GetSubscribedClubs", "C_AzeriteEssence.GetMilestones", "C_AzeriteEssence.GetEssences",
            "C_AssistedCombat.GetRotationSpells",
        }) do d[name] = empty(name) end
        for _, name in ipairs({ "C_Item.IsCosmeticItem", "C_QuestLog.ReadyForTurnIn" }) do d[name] = function() return false end end
        -- UnitIsBattlePet answers one nil, not false (measured: CTProbe v16 /ctp values, Era 1.15.9, "player", "target" and "pet"; gap U5).
        d.UnitIsBattlePet = function() return nil end
        -- The table form (wiki: API C_Spell.GetSpellCooldown, SpellCooldownInfo).
        d["C_Spell.GetSpellCooldown"] = function(id)
            if id ~= nil and not (type(id) == "number" and id > 9999999) then return { startTime = 0, duration = 0, isEnabled = true, modRate = 1 } end
        end
        d["C_Item.GetItemCooldown"] = d.GetItemCooldown

        -- Experience (wiki: API UnitXP, UnitXPMax): the character starts its level with 0 points; the next level costs
        -- level * 1000 points (unmeasured, chosen, gap U3: level 10 costs 7600 on Era 1.15.9 and on Forever 1.60.1, which the character state
        -- answers for a level 10 character in tests/fake_character.lua; the profile's level is 60). Another unit has none.
        d.UnitXP = function() return 0 end
        d.UnitXPMax = function(u) if isPlayer(u) then return level * 1000 end; return 0 end

        -- The spellbook: the idle character has learned nothing, so one General tab with no spells (wiki: API GetSpellTabInfo:
        -- name, texture, offset, numSpells). No item answers: an index past the last spell is nil.
        d.GetNumSpellTabs = function() return 1 end
        d.GetSpellTabInfo = function(i)
            if i == 1 then return "General", client == "forever" and 136830 or 132219, 0, 0, false, 0, false, nil end -- the icon is measured (gap S2)
        end
        d.GetSpellBookItemInfo = function() return nil end
        d.GetSpellBookItemName = function() return nil end

        -- Talents on Era (wiki: API GetTalentTabInfo: name, iconTexture, pointsSpent, fileName, previewPointsSpent; #416).
        -- Names and icon file IDs measured for all 9 Era classes (CTProbe v19, gap S3, Era 1.15.9.71313); Warrior keeps its icon paths.
        local CLASS_TREES = {
            WARRIOR = { { "Arms", "Interface\\Icons\\Ability_Rogue_Eviscerate", "WarriorArms" },
                { "Fury", "Interface\\Icons\\Ability_Warrior_InnerRage", "WarriorFury" },
                { "Protection", "Interface\\Icons\\Ability_Warrior_DefensiveStance", "WarriorProtection" } },
            PALADIN = { { "Holy", 135920, "PaladinHoly" }, { "Protection", 135893, "PaladinProtection" }, { "Retribution", 135873, "PaladinCombat" } },
            HUNTER = { { "Beast Mastery", 132164, "HunterBeastMastery" }, { "Marksmanship", 132222, "HunterMarksmanship" }, { "Survival", 132215, "HunterSurvival" } },
            ROGUE = { { "Assassination", 132292, "RogueAssassination" }, { "Combat", 132090, "RogueCombat" }, { "Subtlety", 132320, "RogueSubtlety" } },
            PRIEST = { { "Discipline", 135987, "PriestDiscipline" }, { "Holy", 237542, "PriestHoly" }, { "Shadow", 136207, "PriestShadow" } },
            SHAMAN = { { "Elemental", 136048, "ShamanElementalCombat" }, { "Enhancement", 136051, "ShamanEnhancement" }, { "Restoration", 136052, "ShamanRestoration" } },
            MAGE = { { "Arcane", 135932, "MageArcane" }, { "Fire", 135810, "MageFire" }, { "Frost", 135846, "MageFrost" } },
            WARLOCK = { { "Affliction", 136145, "WarlockCurses" }, { "Demonology", 136172, "WarlockSummoning" }, { "Destruction", 136186, "WarlockDestruction" } },
            DRUID = { { "Balance", 136096, "DruidBalance" }, { "Feral Combat", 132276, "DruidFeralCombat" }, { "Restoration", 136041, "DruidRestoration" } },
        }
        local function classTrees()
            local uc = rawget(_G, "UnitClass")
            if type(uc) == "function" then
                local _, tok = uc("player")
                if tok and CLASS_TREES[tok] then return CLASS_TREES[tok] end
            end
            return CLASS_TREES.WARRIOR
        end
        d.GetNumTalentTabs = function() return #classTrees() end
        d.GetTalentTabInfo = function(i)
            local t = classTrees()[i]
            if t then return t[1], t[2], 0, t[3], 0 end
        end

        -- Key bindings (wiki: API SetBinding, SetBindingClick, GetBindingKey, GetBindingAction, SetOverrideBinding,
        -- ClearOverrideBindings, SaveBindings, LoadBindings, GetCurrentBindingSet). No key is bound at first. A binding an addon
        -- sets stays until it clears it. Keys are upper case with the modifiers in the order ALT, CTRL, SHIFT.
        local bound, order, saved, overrides = {}, {}, nil, {}
        local function normalize(key)
            if type(key) ~= "string" or key == "" then return nil end
            local mods, rest = {}, key:upper()
            while true do
                local m, r = rest:match("^(%u+)%-(.+)$")
                if m == "ALT" or m == "CTRL" or m == "SHIFT" then mods[m] = true; rest = r else break end
            end
            local out = {}
            for _, m in ipairs({ "ALT", "CTRL", "SHIFT" }) do if mods[m] then out[#out + 1] = m end end
            out[#out + 1] = rest
            return table.concat(out, "-")
        end
        local function unbind(key)
            if bound[key] then
                bound[key] = nil
                for i, k in ipairs(order) do if k == key then table.remove(order, i); break end end
            end
        end
        local function setBinding(key, command)
            key = normalize(key)
            if not key then return false end
            unbind(key)
            if type(command) == "string" and command ~= "" then bound[key] = command; order[#order + 1] = key end
            return true
        end
        d.SetBinding = setBinding
        d.SetBindingClick = function(key, name, button)
            if type(name) ~= "string" then return false end
            return setBinding(key, "CLICK " .. name .. ":" .. (button or "LeftButton"))
        end
        d.SetBindingSpell = function(key, spell) return setBinding(key, "SPELL " .. tostring(spell)) end
        d.SetBindingItem = function(key, item) return setBinding(key, "ITEM " .. tostring(item)) end
        d.SetBindingMacro = function(key, macro) return setBinding(key, "MACRO " .. tostring(macro)) end
        d.GetBindingKey = function(command)
            local keys = {}
            for _, k in ipairs(order) do if bound[k] == command then keys[#keys + 1] = k end end
            return unpack(keys)
        end
        -- An unbound key answers the empty string (wiki: API GetBindingAction). checkOverride looks at override bindings first.
        d.GetBindingAction = function(key, checkOverride)
            key = normalize(key)
            if checkOverride then
                for _, o in pairs(overrides) do if o[key] then return o[key] end end
            end
            return key and bound[key] or ""
        end
        -- An override binding belongs to an owner (a frame) and goes with ClearOverrideBindings(owner).
        local function override(owner, key, command)
            key = normalize(key)
            if owner == nil or not key then return end
            overrides[owner] = overrides[owner] or {}
            overrides[owner][key] = command
        end
        d.SetOverrideBinding = function(owner, _, key, command) override(owner, key, command) end
        d.SetOverrideBindingClick = function(owner, _, key, name, button)
            if type(name) == "string" then override(owner, key, "CLICK " .. name .. ":" .. (button or "LeftButton")) end
        end
        d.SetOverrideBindingSpell = function(owner, _, key, spell) override(owner, key, "SPELL " .. tostring(spell)) end
        d.SetOverrideBindingItem = function(owner, _, key, item) override(owner, key, "ITEM " .. tostring(item)) end
        d.SetOverrideBindingMacro = function(owner, _, key, macro) override(owner, key, "MACRO " .. tostring(macro)) end
        d.ClearOverrideBindings = function(owner) overrides[owner] = nil end
        -- SaveBindings keeps the current bindings; LoadBindings brings the saved ones back. 1 is the account set (ACCOUNT_BINDINGS).
        local bindingSet = 1 -- 1 is the account set, 2 the character set (wiki: API GetCurrentBindingSet; ACCOUNT_BINDINGS, CHARACTER_BINDINGS)
        d.SaveBindings = function(set)
            if set == 1 or set == 2 then bindingSet = set end
            saved = { bound = {}, order = { unpack(order) } }
            for k, v in pairs(bound) do saved.bound[k] = v end
        end
        d.LoadBindings = function(set)
            if set == 1 or set == 2 then bindingSet = set end
            bound, order = {}, {}
            if saved then
                for k, v in pairs(saved.bound) do bound[k] = v end
                order = { unpack(saved.order) }
            end
        end
        d.GetCurrentBindingSet = function() return bindingSet end
        -- GetBindingText(binding, prefix, returnAbbr): the localized text of a binding such as "ALT-CTRL-F1". The key comes from the
        -- census's string KEY_<key> (the prefix argument replaces "KEY_"), the modifiers from ALT_KEY_TEXT, CTRL_KEY_TEXT and
        -- SHIFT_KEY_TEXT; a name with no string stands for itself. The modifier form is unmeasured, chosen (gap C6).
        -- Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap C6): a second argument (the prefix "KEY_" or true) shortens the
        -- modifiers to "a-", "c-" and "s-" ("ALT-F1" reads "a-F1"); the left and right modifier keys read "Left SHIFT" and "Right CTRL"; a mouse button
        -- reads its name ("BUTTON3" is "Middle Mouse") and a key the client has no string for reads as written.
        local ABBR = { ALT = "a", CTRL = "c", SHIFT = "s" }
        d.GetBindingText = function(binding, abbreviate)
            if type(binding) == "number" then binding = tostring(binding) end
            if type(binding) ~= "string" then return "" end
            local out, rest = {}, binding
            while true do
                local m, r = rest:match("^(%u+)%-(.+)$")
                if m == "ALT" or m == "CTRL" or m == "SHIFT" then
                    local label = rawget(_G, m .. "_KEY_TEXT")
                    out[#out + 1] = (abbreviate and ABBR[m] or (type(label) == "string" and label or m)) .. "-"
                    rest = r
                else break end
            end
            local lone = rest:match("^(%u+)%-$") -- a modifier and a dash with no key ("ALT-")
            if lone and ABBR[lone] then
                local label = rawget(_G, lone .. "_KEY_TEXT")
                out[#out + 1] = (abbreviate and ABBR[lone] or (type(label) == "string" and label or lone)) .. "-"
                rest = ""
            end
            local text = rawget(_G, "KEY_" .. rest)
            if text == nil then
                local side, mod = rest:match("^([LR])(%u+)$")
                if side and ABBR[mod] then
                    local label = rawget(_G, mod .. "_KEY_TEXT")
                    text = (side == "L" and "Left " or "Right ") .. (type(label) == "string" and label or mod)
                end
            end
            return table.concat(out) .. (type(text) == "string" and text or rest)
        end

        -- Sound (measured by CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309, gaps C8 and P7): a sound kit or file id that is 0 or past the game's data
        -- and an addon file that is not on disk answer nothing, a file or kit that plays answers true and a handle, a name that is no number raises.
        -- The id limit is chosen (99999999 answered nothing; unmeasured below it, gap M12).
        d["C_CVar.RegisterCVar"] = function(name, value)
            if type(name) == "string" and loweredMap()[key(name)] == nil then
                loweredMap()[key(name)] = value == nil and "" or tostring(value)
            end
        end
        st.activeSounds = {}
        local function startSound(id, unique, volume, callback)
            if unique then
                for _, sound in pairs(st.activeSounds) do
                    if sound.kit == id then return false end
                end
            end
            local ok, h = play()
            st.activeSounds[h] = { kit = id, volume = volume or 1, runFinishCallback = callback == true or nil }
            return ok, h
        end
        -- Measured on both clients (#882, #1086) with the checkbox kit: a second call up to 0.05 s after the first returns nothing, on
        -- any channel. After 0.2 s it plays again. The limit between the two and other kits are not measured (gap C8).
        st.checkboxAt = nil
        d.PlaySound = function(id, channel, unique, callback, priority, volume)
            if type(id) == "string" and not tonumber(id) then
                error("bad argument #1 to '?' (outside of expected range -2147483648 to 2147483647 - Usage: local success, soundHandle = C_Sound.PlaySound(params))", 2)
            end
            id = tonumber(id)
            if not id or id <= 0 or id > 9999999 then return end
            if id == 856 and unique == nil and callback == nil and priority == nil and volume == nil then
                local now = _G.GetTime()
                local waited = st.checkboxAt and now - st.checkboxAt
                if waited and waited >= 0 and waited < 0.2 - 1e-6 then
                    if waited <= 0.05 + 1e-6 then return end
                    if st.onChosen then st.onChosen("PlaySound") end
                end
                st.checkboxAt = now
            end
            return startSound(id, unique, volume, callback)
        end
        d["C_Sound.PlaySound"] = d.PlaySound
        d["C_Sound.PlaySoundWithOptions"] = function(opts)
            return d.PlaySound(opts.soundKitID, opts.uiSoundSubType, opts.forceNoDuplicates, opts.runFinishCallback, opts.overridePriority, opts.volumeOverride)
        end
        d.PlaySoundFile = function(file)
            if type(file) == "number" then if file <= 0 then return end
            elseif type(file) ~= "string" or file == "" or not known(file) then return end
            return startSound()
        end
        -- SoundDocumentation on both clients declares no returns. Playback effects are unmeasured. (gap R7)
        local function soundEnumValue(value, bounds)
            return bounds and type(value) == "number" and value >= bounds.MinValue
                and value <= bounds.MaxValue and value % 1 == 0
        end
        d["C_Sound.PlayItemSound"] = function(soundType, location)
            if not soundEnumValue(soundType, _G.Enum.ItemSoundTypeMeta) then return end
            local itemID = _G.C_Item.GetItemID(location)
            if not itemID then return end
            local _, h = startSound()
            local sound = st.activeSounds[h]
            sound.itemID, sound.itemSoundType = itemID, soundType
        end
        d["C_Sound.PlayVocalErrorSound"] = function(voiceID)
            if not bool("Sound_EnableErrorSpeech") or not soundEnumValue(voiceID, _G.Enum.VocalerrorsoundsMeta) then return end
            local _, h = startSound()
            st.activeSounds[h].vocalErrorSoundID = voiceID
        end

        -- An empty action bar slot answers nothing (wiki: API GetActionInfo).
        d.GetActionInfo = function() return nil end

        -- A realm without a season (wiki: Enum.SeasonID NoSeason is 0).
        d["C_Seasons.GetActiveSeason"] = function()
            if env.level9 and client == "era" then return nil end -- measured
            local e = rawget(_G, "Enum")
            return type(e) == "table" and type(e.SeasonID) == "table" and e.SeasonID.NoSeason or 0
        end

        -- No guild (wiki: API GetGuildInfo: nil when the unit is in no guild).
        d.GetGuildInfo = function() return nil end

        -- The undocumented globals with a chosen answer (feat/l9-undoc; tools/clients/undocumented-returns.json has the wiki (gap U5)
        -- signatures). Each is (unmeasured, chosen, gap U5) where it says so.
        -- A naked character (unmeasured, chosen, gaps U1, I12): no item in any slot (wiki: API GetInventoryItemLink, GetInventoryItemID,
        -- GetInventoryItemTexture: nil when the slot is empty), no gold (wiki: API GetMoney: copper), no auras (wiki: API UnitAura:
        -- nil when no aura is at the index), no quests (wiki: API GetNumQuestLogEntries: numEntries, numQuests), not shapeshifted
        -- (wiki: API GetShapeshiftForm: 0 when in no form; GetNumShapeshiftForms: 0 without forms).
        d.GetMoney = function() return 0 end
        d.GetInventoryItemLink = function() return nil end
        d.GetInventoryItemID = function() return nil end
        d.GetInventoryItemTexture = function() return nil end
        d.UnitAura = function() return nil end
        d.GetNumQuestLogEntries = function() return 0, 0 end
        d.GetShapeshiftForm = function() return 0 end
        d.GetNumShapeshiftForms = function() return 0 end
        -- A unit that is not a boss or elite (wiki: API UnitClassification: "normal" among worldboss, elite, rare, ...).
        d.UnitClassification = function(u) if isPlayer(u) then return "normal" end end
        -- The payload of the last COMBAT_LOG_EVENT_UNFILTERED a test fired (wiki: API CombatLogGetCurrentEventInfo, which the client
        -- fires the event without arguments for); nothing before one is fired.
        d.CombatLogGetCurrentEventInfo = function()
            local p = env.combatLog and env.combatLog()
            if p then return unpack(p, 1, p.n) end
        end

        -- Measured (gap M15, CTProbe v19, Era 1.15.9.71313 and Forever 1.60.1.71309): GetNumLanguages read 2 for three characters.
        d.GetNumLanguages = function() return 2 end
        local LANGUAGES = { { "Common", 7 }, { "Darnassian", 2 } }
        d.GetLanguageByIndex = function(i) local l = LANGUAGES[i]; if l then return l[1], l[2] end end
        -- GetMoneyString(money, separateThousands, checkGoldThreshold, showZeroAsGold, color) of Blizzard_SharedXML/FormattingUtil.lua
        -- (forever 1.60.1; era 1.15.9 has the first two arguments): the gold, silver and copper parts as texture strings, a part left out
        -- when it is 0 (copper alone when the money is 0). Colorblind mode is off. An addon gsubs the result (Baganator).
        local function commas(n)
            local s = tostring(math.floor(n))
            local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
            return (out:gsub("^,", ""))
        end
        d.GetMoneyString = function(money, separateThousands, checkGoldThreshold, showZeroAsGold, color)
            if type(money) ~= "number" then return nil end
            local gold = math.floor(money / 10000)
            local silver = math.floor((money - gold * 10000) / 100)
            local copper = money % 100
            local G = rawget(_G, "GOLD_AMOUNT_TEXTURE") or "%d|TInterface\\MoneyFrame\\UI-GoldIcon:%d:%d:2:0|t"
            local GS = rawget(_G, "GOLD_AMOUNT_TEXTURE_STRING") or "%s|TInterface\\MoneyFrame\\UI-GoldIcon:%d:%d:2:0|t"
            local S = rawget(_G, "SILVER_AMOUNT_TEXTURE") or "%d|TInterface\\MoneyFrame\\UI-SilverIcon:%d:%d:2:0|t"
            local C = rawget(_G, "COPPER_AMOUNT_TEXTURE") or "%d|TInterface\\MoneyFrame\\UI-CopperIcon:%d:%d:2:0|t"
            local goldString = separateThousands and GS:format(commas(gold), 0, 0) or G:format(gold, 0, 0)
            local silverString, copperString = S:format(silver, 0, 0), C:format(copper, 0, 0)
            local wrap = function(s) return color and color.WrapTextInColorCode and color:WrapTextInColorCode(s) or s end
            if showZeroAsGold and money == 0 then return wrap(goldString) end
            local constants = rawget(_G, "Constants")
            local limit = type(constants) == "table" and type(constants.MoneyFormattingConstants) == "table"
                and constants.MoneyFormattingConstants.GOLD_REWARD_THRESHOLD_TO_HIDE_COPPER
            if checkGoldThreshold and type(limit) == "number" and gold > limit then copper = 0 end
            local text, sep = "", ""
            if gold > 0 then text = goldString; sep = " " end
            if silver > 0 then text = text .. sep .. silverString; sep = " " end
            if copper > 0 or text == "" then text = text .. sep .. copperString end
            return wrap(text)
        end
        -- === More undocumented globals (feat/l9-undoc2; tools/clients/undocumented-returns.json has the signatures). Unmeasured, (gap U5)
        -- chosen, unless a line cites a source (gap U5).
        -- UnitStat(unit, statID) -> stat, effectiveStat, posBuff, negBuff (wiki: API UnitStat; Blizzard_CharacterFrame/Wrath/
        -- PaperDollFrame.lua:419). The base stats of a naked Human Warrior at the profile's level: level 1 is 23 Strength, 20 Agility,
        -- 22 Stamina, 20 Intellect, 21 Spirit; each level adds a fixed step (chosen). No buff, no gear. Another unit has no stats (gap U1).
        -- Measured (CTProbe v19, Era 1.15.9 and Forever 1.60.1): the call answers four numbers (stat, effective stat, positive buff, negative buff), so the
        -- shape matches; the default progression is a chosen estimate, independent of measured profiles (gap U1).
        local STAT1, STEP = { 23, 20, 22, 20, 21 }, { 1.5, 1, 1.5, 0.5, 0.5 }
        d.UnitStat = function(u, id)
            id = tonumber(id)
            if not isPlayer(u) or not id or not STAT1[id] then return end
            local lvl = st.character and st.character.state().player.level or level
            if st.onChosen then st.onChosen("UnitStat") end
            local v = math.floor(STAT1[id] + STEP[id] * (lvl - 1))
            return v, v, 0, 0
        end
        -- UnitDefense(unit) -> base, modifier (wiki: API UnitDefense; PaperDollFrame.lua:635), no bonus. Measured on Era 1.15.9 (CTProbe v19, gap U2):
        -- 1 for a level 1 Warrior and 45 for a level 10 Hunter, so five for each level above the first and at least 1 (the two readings; the other levels
        -- are chosen, gap U2). Forever has no UnitDefense (the harness installs it only where the client has the name).
        d.UnitDefense = function(u)
            if not isPlayer(u) then return end
            local lvl = st.character and st.character.state().player.level or level
            if lvl ~= 1 and lvl ~= 10 and st.onChosen then st.onChosen("UnitDefense") end
            return math.max(1, (lvl - 1) * 5), 0
        end
        -- No unread mail (Blizzard_Minimap Minimap.lua:510 shows the mail icon only when HasNewMail() is true; the wiki has no page).
        d.HasNewMail = function() return false end
        d.IsMetaKeyDown = function() return false end
        -- No edit box has the keyboard (wiki: API GetCurrentKeyBoardFocus: the focused EditBox, nil when none).
        d.GetCurrentKeyBoardFocus = function() return nil end
        -- EnumerateFrames(frame) walks every frame the client created in the order of creation: the first one with no argument, the next
        -- after the given one, and nil after the last (wiki: API EnumerateFrames).
        d.GetFramesRegisteredForEvent = function(event)
            local out = {}
            for _, f in ipairs(st.frames or {}) do
                local events = rawget(f, "events")
                if events and events[event] then out[#out + 1] = f end
            end
            return unpack(out)
        end
        local walked, samples = {}, nil
        local REGIONS = { Texture = true, FontString = true, Font = true, AnimationGroup = true }
        d.EnumerateFrames = function(f)
            local list = st.frames or {}
            if not samples then
                -- Stock frames are built when something reads them. The walk starts with one plain frame of each widget type the client has, so
                -- an addon that adds methods to each type it meets reaches them all.
                samples = {}
                local from = #list
                local kinds = {}
                for kind in pairs(st.surface and st.surface.widgets or {}) do if not REGIONS[kind] then kinds[#kinds + 1] = kind end end
                table.sort(kinds)
                for _, kind in ipairs(kinds) do
                    local ok, sample = pcall(_G.CreateFrame, kind)
                    if ok and type(sample) == "table" then sample:Hide(); samples[#samples + 1] = sample; samples[sample] = #samples end
                end
                for i = from + 1, #list do samples[list[i]] = samples[list[i]] or 0 end -- and the parts they brought
            end
            if f ~= nil and samples[f] then return samples[samples[f] + 1] or list[1] end
            if f == nil then return samples[1] or list[1] end
            if list[walked[f] or 0] ~= f then for i = 1, #list do walked[list[i]] = i end end
            local at = walked[f] and walked[f] + 1
            while at and samples[list[at]] do at = at + 1 end
            return at and list[at]
        end
        -- A spell with no cost lists no power cost: an empty table (wiki: API GetSpellPowerCost: costs is a list; Blizzard code walks it
        -- with ipairs).
        d.GetSpellPowerCost = function() return {} end
        -- Lists the game always answers, empty for an idle character: the achievement and statistic categories (Blizzard_LegacySystem
        -- Blizzard_LegacyChallenges.lua:139 walks the table), the completed quests (a table passed in is filled and returned: wiki:
        -- API GetQuestsCompleted).
        d.GetCategoryList = function() return {} end
        d.GetStatisticsCategoryList = function() return {} end
        d.GetQuestsCompleted = function(t) return type(t) == "table" and t or {} end
        -- FillLocalizedClassList(table [, female]) fills the table with class token -> localized name and returns it (wiki: API
        -- FillLocalizedClassList), from the census strings; without them the table stays empty.
        d.FillLocalizedClassList = function(t, female)
            t = type(t) == "table" and t or {}
            local names = rawget(_G, female and "LOCALIZED_CLASS_NAMES_FEMALE" or "LOCALIZED_CLASS_NAMES_MALE")
            if type(names) == "table" then for token, name in pairs(names) do t[token] = name end end
            return t
        end
        -- strsplittable(delimiter, str [, pieces]) -> the pieces in a table; strcmputf8i(a, b) compares ignoring case: below 0, 0 or above 0
        -- (wiki: API strsplittable, strcmputf8i; the compare is by byte after lower casing, enough for ASCII). difftime(t2, t1) -> t2 - t1.
        d.strsplittable = function(delim, str, pieces)
            local out, from = {}, 1
            if type(delim) ~= "string" or type(str) ~= "string" or delim == "" then return { str } end
            while not pieces or #out < pieces - 1 do
                local a, b = str:find(delim, from, true)
                if not a then break end
                out[#out + 1] = str:sub(from, a - 1)
                from = b + 1
            end
            out[#out + 1] = str:sub(from)
            return out
        end
        d.strcmputf8i = function(a, b)
            a, b = tostring(a):lower(), tostring(b):lower()
            if a == b then return 0 end
            return a < b and -1 or 1
        end
        -- Measured on both clients (CTSample strings, #1108): the answer is the difference of the first two letters that differ, both as capital
        -- letters and by their code point ("a" and "ABC" give 0 - 66).
        if env.level10 then
            local function points(s)
                local out = {}
                for c in string.upper(tostring(s)):gmatch("[%z\1-\127\192-\255][\128-\191]*") do
                    local v = c:byte()
                    v = v < 128 and v or v < 224 and v % 32 or v < 240 and v % 16 or v % 8
                    for i = 2, #c do v = v * 64 + c:byte(i) % 64 end
                    out[#out + 1] = v
                end
                return out
            end
            d.strcmputf8i = function(a, b)
                a, b = points(a), points(b)
                for i = 1, math.max(#a, #b) do
                    if a[i] ~= b[i] then return (a[i] or 0) - (b[i] or 0) end
                end
                return 0
            end
        end
        d.difftime = function(t2, t1) return (tonumber(t2) or 0) - (tonumber(t1) or 0) end
    end

    -- These idle values and no-ops are assumptions. Wrap just the fallback so a mock,
    -- state model or measured answer installed later gets credit for its own calls.
    if env.level9 then
        for _, name in ipairs({
            "GetAutoCompleteRealms", "C_Map.GetFallbackWorldMapID",
            "C_ChatInfo.AreOutgoingAddonChatMessagesRestricted",
            "C_PetJournal.GetNumPets", "C_ToyBox.GetNumFilteredToys", "C_ToyBox.GetNumToys",
            "C_ToyBox.GetNumTotalDisplayedToys", "C_ToyBox.GetNumLearnedDisplayedToys",
            "GetCategoryList", "GetStatisticsCategoryList",
            "C_Texture.GetAtlasElements", "C_Item.IsCosmeticItem",
            "C_QuestLog.ReadyForTurnIn",
            "GameTooltipUnitHealthBarMixin.OnLoad",
            "SharedTooltip_OnLoad", "table.freeze",
            "ChatFrameEditBoxMixin.OnEditFocusGained", "ChatFrameEditBoxMixin.OnEditFocusLost",
            "ChatFrameEditBoxMixin.OnTextChanged", "ChatFrameEditBoxMixin.OnTextSet",
        }) do
            local answer = d[name]
            d[name] = function(...)
                if st.onChosen then st.onChosen(name) end
                return answer(...)
            end
        end
    end
    return d
end
