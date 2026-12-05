-- Offline level 8 (#370): default answers for client functions that level 7 leaves as stubs answering nothing. The fake client
-- answers as an idle character of its own (H.stubClient: a Human Warrior of the Alliance), standing in Stormwind City, alone,
-- out of an instance, with the client's default settings, so an addon's file-scope and login code runs. A test mocks what it
-- checks; a mock replaces any of these.
--
-- return function(env) -> defs: { ["Name"] or ["Table.member"] = value }. The harness (H.level8) installs a def only where the
-- client has the name and level 7 left a stub. env: client ("era" or "forever"), st (the fake client's state: combat, cvars,
-- addonSent), addons (the H.addons list), events (the client's event set, or nil), profile ({ name, realm, guid, level, mapID,
-- zone }), cvars (the census's CVar defaults, or nil).
-- Values chosen without a measurement say "(unmeasured, chosen)"; the rest cite the wiki or Blizzard's source.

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
local ITEM_SUBCLASS = {
    [2] = { [0] = "One-Handed Axes", [1] = "Two-Handed Axes", [2] = "Bows", [3] = "Guns", [4] = "One-Handed Maces", [5] = "Two-Handed Maces",
        [6] = "Polearms", [7] = "One-Handed Swords", [8] = "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [14] = "Miscellaneous",
        [11] = "One-Handed Exotics", [12] = "Two-Handed Exotics", [15] = "Daggers", [16] = "Thrown", [18] = "Crossbows", [19] = "Wands",
        [20] = "Fishing Pole" },
    [4] = { [0] = "Miscellaneous", [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shields", [7] = "Librams",
        [8] = "Idols", [9] = "Totems" },
}

-- A small map tree around the character (uiMapIDs from the wiki's UiMapID list, the same on Era and Forever): Azeroth, the two
-- continents and the four capitals. #373 adds the measured tree.
-- Each continent and city has an instance and a world rectangle (top, left, width, height in yards; unmeasured, chosen: inside
-- its parent, so map code such as HereBeDragons builds its tables).
local MAPS = {
    [947] = { name = "Azeroth", mapType = 0, parentMapID = 0 },
    [1414] = { name = "Kalimdor", mapType = 2, parentMapID = 947, instance = 1, rect = { 10000, 6000, 17000, 12000 } },
    [1415] = { name = "Eastern Kingdoms", mapType = 2, parentMapID = 947, instance = 0, rect = { 4000, 5000, 20000, 16000 } },
    [1453] = { name = "Stormwind City", mapType = 3, parentMapID = 1415, instance = 0, rect = { -8000, 1000, 1700, 1200 } },
    [1455] = { name = "Ironforge", mapType = 3, parentMapID = 1415, instance = 0, rect = { -4000, -2000, 1000, 700 } },
    [1454] = { name = "Orgrimmar", mapType = 3, parentMapID = 1414, instance = 1, rect = { 2000, -3800, 1700, 1100 } },
    [1456] = { name = "Thunder Bluff", mapType = 3, parentMapID = 1414, instance = 1, rect = { -500, -1000, 1000, 700 } },
}

return function(env)
    local st, client = env.st, env.client
    local p = env.profile or {}
    local guid = p.guid or "Player-0000-00000001"
    local level = p.level or 60
    local mapID = p.mapID or 1453
    local zone = p.zone or "Stormwind City"
    local d = {}
    -- #373: the harvested map tree replaces the small built-in one; harvested spells give names and icons.
    local data = env.data or {}
    local MAPS = MAPS
    if data.maps and next(data.maps) then
        MAPS = {}
        for id, m in pairs(data.maps) do MAPS[id] = { name = m.name, mapType = m.mapType, parentMapID = m.parent or 0, instance = m.instance, rect = m.rect } end
    end
    local spells = data.spells or {}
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
    d.UnitHealth = function(u) if isPlayer(u) then return 100 end; return 0 end -- (unmeasured, chosen)
    d.UnitHealthMax = d.UnitHealth
    d.UnitPower = function(u) if isPlayer(u) then return 100 end; return 0 end -- (unmeasured, chosen)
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
    local function spell(id) return type(id) == "number" and spells[id] or nil end
    d["C_Spell.GetSpellName"] = function(id) local s = spell(id); return s and s.name end
    d["C_Spell.GetSpellTexture"] = function(id) local s = spell(id); if s then return s.icon, s.icon end end
    d["C_Spell.DoesSpellExist"] = function(id) return spell(id) ~= nil end
    d["C_Spell.GetSpellInfo"] = function(id)
        local s = spell(id)
        if s then return { name = s.name, iconID = s.icon, originalIconID = s.icon, castTime = 0, minRange = 0, maxRange = 0, spellID = id } end
    end
    -- Era's GetSpellInfo: name, rank, icon, castTime, minRange, maxRange, spellID (wiki: API GetSpellInfo)
    d.GetSpellInfo = function(id) local s = spell(id); if s then return s.name, nil, s.icon, 0, 0, 0, id end end
    d.GetSpellTexture = function(id) local s = spell(id); return s and s.icon end
    d.IsPlayerSpell = function() return false end
    d["C_SpellBook.IsSpellKnown"] = function() return false end
    d["C_SpellBook.IsSpellInSpellBook"] = function() return false end

    -- Where the character is (wiki: API GetInstanceInfo, IsInInstance; uiMapID 1453 is Stormwind City).
    d.IsInInstance = function() return false, "none" end
    d.GetInstanceInfo = function() return "Eastern Kingdoms", "none", 0, "", 0, 0, false, 0, 0, nil end
    d.GetRealZoneText = function() return zone end
    d.GetZoneText = function() return zone end
    d.GetSubZoneText = function() return "" end
    d.GetMinimapZoneText = function() return zone end
    d.GetDungeonDifficultyID = function() return 1 end
    d.GetRaidDifficultyID = function() return 14 end -- (unmeasured, chosen)
    d["C_Map.GetBestMapForUnit"] = function(u) if isPlayer(u) then return mapID end end
    d["C_Map.GetFallbackWorldMapID"] = function() return 947 end
    d["C_Map.GetMapInfo"] = function(id)
        local m = MAPS[id]
        if not m then return nil end
        return { mapID = id, name = m.name, mapType = m.mapType, parentMapID = m.parentMapID, flags = 0 }
    end
    d["C_Map.GetMapChildrenInfo"] = function(id, mapType, allDescendants)
        local out = {}
        local function walk(parent)
            for cid, m in pairs(MAPS) do
                if m.parentMapID == parent then
                    if mapType == nil or m.mapType == mapType then out[#out + 1] = { mapID = cid, name = m.name, mapType = m.mapType, parentMapID = parent, flags = 0 } end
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

    -- The machine (unmeasured, chosen: a 1920x1080 screen at UI scale 1 on Windows, 60 frames a second).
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
    -- (unmeasured, chosen). A known file gets a stable number as its file ID.
    local function known(path)
        if type(path) == "string" then
            local rel = path:gsub("\\", "/"):match("^[Ii]nterface/[Aa]dd[Oo]ns/(.+)$")
            if not rel then return path ~= "" end
            if env.addonsRoot and env.io then
                local f = env.io.open(env.addonsRoot .. "/" .. rel, "rb")
                if f then f:close(); return true end
                return false
            end
            return true
        end
        return type(path) == "number"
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
    for k, v in pairs(env.cvars or {}) do defaults[k] = v end
    local function key(n) return type(n) == "string" and n:lower() or n end
    local function get(n)
        local k = key(n)
        if st.cvars[k] ~= nil then return st.cvars[k] end
        for dn, v in pairs(defaults) do if dn:lower() == k then return v end end
        return nil
    end
    local function set(n, v)
        if type(n) ~= "string" then return false end
        st.cvars[key(n)] = v == nil and nil or tostring(v == true and "1" or v == false and "0" or v)
        if st.fireEvent then st.fireEvent("CVAR_UPDATE", n, st.cvars[key(n)]) end
        return true
    end
    local function bool(n) local v = get(n); return v ~= nil and v ~= "0" and v ~= "" end
    local function default(n) for dn, v in pairs(defaults) do if dn:lower() == key(n) then return v end end end
    d.GetCVar = get
    d.GetCVarBool = bool
    d.GetCVarDefault = default
    d.SetCVar = set
    d["C_CVar.GetCVar"] = get
    d["C_CVar.GetCVarBool"] = bool
    d["C_CVar.GetCVarDefault"] = default
    d["C_CVar.SetCVar"] = set

    -- Sound plays and gives a handle (wiki: API PlaySound: willPlay, soundHandle).
    local handle = 0
    local function play() handle = handle + 1; return true, handle end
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
    -- name, title, notes, loadable, reason, security, updateAvailable (wiki: API C_AddOns.GetAddOnInfo)
    d["C_AddOns.GetAddOnInfo"] = function(n)
        local a = find(n)
        if not a then return nil end
        return a.name, a.fields.title or a.name, a.fields.notes, true, nil, "INSECURE", false
    end
    d.GetAddOnInfo = d["C_AddOns.GetAddOnInfo"]
    d["C_AddOns.DoesAddOnExist"] = function(n) return find(n) ~= nil end
    d["C_AddOns.GetAddOnEnableState"] = function(n) if find(type(n) == "string" and n or nil) or find(n) then return 2 end; return 0 end
    -- The older global takes (character, addon); with one argument it is the addon (wiki: API GetAddOnEnableState).
    d.GetAddOnEnableState = function(a, b) if b ~= nil then return d["C_AddOns.GetAddOnEnableState"](b) end; return d["C_AddOns.GetAddOnEnableState"](a) end
    d["C_AddOns.IsAddOnLoadOnDemand"] = function() return false end
    d["C_AddOns.EnableAddOn"] = function() end
    d["C_AddOns.DisableAddOn"] = function() end
    d["C_AddOns.GetAddOnDependencies"] = function() end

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
    local function sendAddon(prefix, message, chatType, target)
        st.addonSent[#st.addonSent + 1] = { prefix = prefix, message = message, chatType = chatType, target = target }
        if client == "forever" then return 0 end
        return true
    end
    d["C_ChatInfo.SendAddonMessage"] = sendAddon
    d["C_ChatInfo.SendAddonMessageLogged"] = sendAddon
    d["C_ChatInfo.AreOutgoingAddonChatMessagesRestricted"] = function() return false end
    d.SendAddonMessage = sendAddon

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
    -- (unmeasured, chosen).
    local function hm() local t = _G.time and _G.time() or 0; return math.floor(t / 3600) % 24, math.floor(t / 60) % 60 end
    d.GetGameTime = hm
    d["C_DateAndTime.IsDayTime"] = function() local h = hm(); return h >= 6 and h < 18 end
    -- The calendar time is the virtual clock's UTC date (wiki: API C_DateAndTime.GetCurrentCalendarTime, CalendarTime).
    local function calendar()
        local t = _G.date and _G.date("!*t", _G.time and _G.time() or 0)
        if type(t) ~= "table" then return nil end
        return { year = t.year, month = t.month, monthDay = t.day, weekday = t.wday, hour = t.hour, minute = t.min }
    end
    d["C_DateAndTime.GetCurrentCalendarTime"] = calendar
    d["C_DateAndTime.GetServerTimeLocal"] = function() return _G.time and _G.time() or 0 end
    -- An atlas the client has answers its size; the fake client knows no texture, so every atlas is 16 by 16 (unmeasured, chosen).
    d["C_Texture.GetAtlasInfo"] = function(atlas)
        if type(atlas) ~= "string" or atlas == "" then return nil end
        return { width = 16, height = 16, rawSize = { x = 16, y = 16 }, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0,
            bottomTexCoord = 1, tilesHorizontally = false, tilesVertically = false, file = 0, filename = "" }
    end

    -- The Settings API (#361; Blizzard_Settings_Shared/Blizzard_Settings.lua and Blizzard_SettingsDefinitions): categories, layouts
    -- and settings an addon registers. A setting reads and writes its table (RegisterAddOnSetting) or its getter and setter
    -- (RegisterProxySetting); SetValue runs the value-changed callbacks. Nothing is drawn: an initializer or a layout answers
    -- any method with itself (unmeasured, chosen).
    local function anyObject(t)
        return setmetatable(t or {}, { __index = function(self, k) return function() return self end end })
    end
    local categories, nextID = {}, 0
    local function category(name, frame, parent)
        nextID = nextID + 1
        local c = { ID = nextID, name = name, frame = frame, parent = parent, subcategories = {} }
        function c:GetID() return self.ID end
        function c:GetName() return self.name end
        function c:SetName(n) self.name = n end
        function c:GetParentCategory() return self.parent end
        function c:GetSubcategories() return self.subcategories end
        -- SettingsCategoryMixin's other methods (wow-ui-source Blizzard_Settings_Shared/Blizzard_Category.lua, Forever 1.60.1 and
        -- Era 1.15.9; #410): an addon calls category:SetExpanded(true) and the like on the category it registered.
        c.order = c.ID
        function c:GetOrder() return self.order end
        function c:SetOrder(o) self.order = o end
        function c:SetParentCategory(p) self.parent = p end
        function c:HasParentCategory() return self:GetParentCategory() ~= nil end
        function c:HasSubcategories() return #self.subcategories > 0 end
        function c:GetQualifiedName() -- SETTINGS_SUBCATEGORY_FMT is not in the source checkouts: the format is chosen
            local p = self:GetParentCategory()
            if p then return (_G.SETTINGS_SUBCATEGORY_FMT or "%s > %s"):format(self:GetName(), p:GetName()) end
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
        if parent then table.insert(parent.subcategories, c) end
        categories[#categories + 1] = c
        return c, anyObject({ frame = frame })
    end
    local function setting(variable, name, default, getter, setter, vtype)
        local s = { variable = variable, name = name, default = default, callbacks = {}, vtype = vtype }
        function s:GetVariable() return self.variable end
        function s:GetName() return self.name end
        function s:GetVariableType() return self.vtype end
        function s:GetDefaultValue() return self.default end
        function s:GetValue() local v = getter(); if v == nil then return self.default end; return v end
        function s:SetValue(v)
            setter(v)
            for _, cb in ipairs(self.callbacks) do cb.fn(cb.owner or self, self, v) end
        end
        function s:SetValueChangedCallback(fn, owner) table.insert(self.callbacks, { fn = function(_, st2, v) return fn(st2, v) end }) end
        function s:SetValueToDefault() self:SetValue(self.default) end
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
    -- RegisterAddOnSetting(category, variable, variableKey, variableTbl, variableType, name, defaultValue); the older form
    -- (category, name, variable, variableType, defaultValue) keeps the value in the setting.
    d["Settings.RegisterAddOnSetting"] = function(cat, variable, key, tbl, vtype, name, default)
        if type(tbl) == "table" then
            return setting(variable, name, default, function() return tbl[key] end, function(v) tbl[key] = v end, vtype)
        end
        -- the older form: (category, name, variable, variableType, defaultValue) arrives as variable = name, key = variable,
        -- tbl = variableType, vtype = defaultValue
        local box = {}
        return setting(key, variable, vtype, function() return box.v end, function(v) box.v = v end, tbl)
    end
    d["Settings.RegisterProxySetting"] = function(cat, variable, vtype, name, default, getter, setter)
        return setting(variable, name, default, getter or function() end, setter or function() end, vtype)
    end
    local function initializer(s) return anyObject({ setting = s, GetSetting = function(self) return self.setting end }) end
    d["Settings.CreateCheckbox"] = function(cat, s) return initializer(s) end
    d["Settings.CreateSlider"] = function(cat, s) return initializer(s) end
    d["Settings.CreateDropdown"] = function(cat, s) return initializer(s) end
    d["Settings.CreateCheckboxWithOptions"] = function(cat, s) return initializer(s) end
    d["Settings.CreateSliderOptions"] = function(minValue, maxValue, step)
        return anyObject({ minValue = minValue, maxValue = maxValue, steps = step })
    end
    d["Settings.CreateControlTextContainer"] = function()
        local c = { data = {} }
        function c:Add(value, label, tooltip) table.insert(self.data, { value = value, label = label, tooltip = tooltip }) end
        function c:GetData() return self.data end
        return c
    end

    -- === Level 9 idle character (feat/l9-idle): the most-used functions the coverage report listed as stubs. Every answer is
    -- (unmeasured, chosen) unless it says otherwise; the census has no return for any of them. Level 8 keeps its stubs.
    if env.level9 then
        -- C_AddOns.LoadAddOn(name) -> loaded, reason (wiki: API C_AddOns.LoadAddOn). The run's addons (the list above) are
        -- installed and already loading or loaded, so they answer true; any other name is not installed: false, "MISSING".
        d["C_AddOns.LoadAddOn"] = function(n)
            if find(n) then return true end
            -- level 9 (#400): the runner loads a load-on-demand folder beside the addon; without it nothing else is installed
            if env.loadOnDemand then return env.loadOnDemand(n) end
            return false, "MISSING"
        end
        d.LoadAddOn = d["C_AddOns.LoadAddOn"]

        -- Cooldowns: nothing is on cooldown (wiki: API GetSpellCooldown, GetItemCooldown, GetActionCooldown: start 0 and duration 0
        -- mean ready, enabled 1, modRate 1). A missing argument is no spell: nothing.
        local function ready(...) if (...) ~= nil then return 0, 0, 1, 1 end end
        d.GetSpellCooldown = ready
        d.GetItemCooldown = function(i) if i ~= nil then return 0, 0, 1 end end
        d.GetActionCooldown = ready
        -- The table form (wiki: API C_Spell.GetSpellCooldown, SpellCooldownInfo).
        d["C_Spell.GetSpellCooldown"] = function(id)
            if id ~= nil then return { startTime = 0, duration = 0, isEnabled = true, modRate = 1 } end
        end
        d["C_Item.GetItemCooldown"] = d.GetItemCooldown

        -- Experience (wiki: API UnitXP, UnitXPMax): the character starts its level with 0 points; the next level costs
        -- level * 1000 points. Another unit has none.
        d.UnitXP = function() return 0 end
        d.UnitXPMax = function(u) if isPlayer(u) then return level * 1000 end; return 0 end

        -- The spellbook: the idle character has learned nothing, so one General tab with no spells (wiki: API GetSpellTabInfo:
        -- name, texture, offset, numSpells). No item answers: an index past the last spell is nil.
        d.GetNumSpellTabs = function() return 1 end
        d.GetSpellTabInfo = function(i)
            if i == 1 then return "General", "Interface\\Icons\\INV_Misc_QuestionMark", 0, 0 end
        end
        d.GetSpellBookItemInfo = function() return nil end
        d.GetSpellBookItemName = function() return nil end

        -- Talents on Era (wiki: API GetTalentTabInfo: name, iconTexture, pointsSpent, fileName, previewPointsSpent): the Warrior's
        -- three trees with no points.
        local TREES = { { "Arms", "Interface\\Icons\\Ability_Rogue_Eviscerate", "WarriorArms" },
            { "Fury", "Interface\\Icons\\Ability_Warrior_InnerRage", "WarriorFury" },
            { "Protection", "Interface\\Icons\\Ability_Warrior_DefensiveStance", "WarriorProtection" } }
        d.GetNumTalentTabs = function() return #TREES end
        d.GetTalentTabInfo = function(i)
            local t = TREES[i]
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
        d.SaveBindings = function()
            saved = { bound = {}, order = { unpack(order) } }
            for k, v in pairs(bound) do saved.bound[k] = v end
        end
        d.LoadBindings = function()
            bound, order = {}, {}
            if saved then
                for k, v in pairs(saved.bound) do bound[k] = v end
                order = { unpack(saved.order) }
            end
        end
        d.GetCurrentBindingSet = function() return 1 end

        -- An empty action bar slot answers nothing (wiki: API GetActionInfo).
        d.GetActionInfo = function() return nil end

        -- A realm without a season (wiki: Enum.SeasonID NoSeason is 0).
        d["C_Seasons.GetActiveSeason"] = function()
            local e = rawget(_G, "Enum")
            return type(e) == "table" and type(e.SeasonID) == "table" and e.SeasonID.NoSeason or 0
        end

        -- No guild (wiki: API GetGuildInfo: nil when the unit is in no guild).
        d.GetGuildInfo = function() return nil end
    end

    return d
end
