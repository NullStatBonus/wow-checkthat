-- Offline level 9 (feat/l9-charstate): the character state model. Every function below that reads the character answers FROM a state
-- table (st.character), so the coverage report counts it modeled (source "character-state"). The default state is the idle character
-- the other fake files describe: nothing equipped, empty bags, no auras, no quests, no target, no group. A test fills the state with
-- ctx.character({ ... }) (tools/entry_runner.lua) or the "state" option of ct.test; the matching events fire when it does.
--
-- return function(env) -> defs, as tests/fake_defaults.lua does, and sets env.st.character:
--   set(spec) -> events   replaces each area spec names ({ { name, arg1, ... }, ... } lists the events the change fires)
--   get() -> a copy of the state, reset() -> the idle state
-- An area given as false is cleared. Areas: player, equipment, bags, auras, quests, spellbook, talents, actionbars, group, target,
-- focus, mouseover, pet, targettarget, money, reputation, skills, professions, tradeskill, mail, guild, currencies, cooldowns, cursor,
-- instance, stats, rest, known, active, merchant. The signatures cite the wiki (API <name>) and Blizzard's source; item and spell names
-- come from the harvest (env.data) and are a placeholder ("Item 6948") for an id it lacks: unmeasured.
local MAXSLOT = 19
local QM = 134400 -- INV_Misc_QuestionMark
local QUAL = { [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000", [6] = "ffe6cc80", [7] = "ff00ccff", [8] = "ff00ccff" }
local CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8, WARLOCK = 9, MONK = 10,
    DRUID = 11, DEMONHUNTER = 12, EVOKER = 13 }
local POWER = { WARRIOR = { 1, "RAGE" }, ROGUE = { 3, "ENERGY" }, DEATHKNIGHT = { 6, "RUNIC_POWER" } }
local SLOT_NAMES = { AMMOSLOT = 0, HEADSLOT = 1, NECKSLOT = 2, SHOULDERSLOT = 3, SHIRTSLOT = 4, CHESTSLOT = 5, WAISTSLOT = 6, LEGSSLOT = 7,
    FEETSLOT = 8, WRISTSLOT = 9, HANDSSLOT = 10, FINGER0SLOT = 11, FINGER1SLOT = 12, TRINKET0SLOT = 13, TRINKET1SLOT = 14, BACKSLOT = 15,
    MAINHANDSLOT = 16, SECONDARYHANDSLOT = 17, RANGEDSLOT = 18, TABARDSLOT = 19 }
local SLOT_ART = { [0] = "Ammo", "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands", "Finger", "Finger",
    "Trinket", "Trinket", "Chest", "MainHand", "SecondaryHand", "Ranged", "Tabard" }
-- Areas that are single units and the events each area fires. Each name is fired only when the client has the event.
local UNIT_AREAS = { target = "PLAYER_TARGET_CHANGED", focus = "PLAYER_FOCUS_CHANGED", mouseover = "UPDATE_MOUSEOVER_UNIT", pet = "UNIT_PET",
    targettarget = "UNIT_TARGET" }
local AREAS = { "player", "equipment", "bags", "auras", "quests", "spellbook", "talents", "actionbars", "group", "target", "focus", "mouseover",
    "pet", "targettarget", "money", "reputation", "skills", "professions", "tradeskill", "mail", "guild", "currencies", "cooldowns", "cursor",
    "instance", "stats", "rest", "known", "active", "merchant", "loot" }

local function copy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local out = {}
    seen[v] = out
    for k, x in pairs(v) do out[k] = copy(x, seen) end
    return out
end

return function(env)
    local st, client = env.st, env.client
    local p = env.profile or {}
    local guid = p.guid or "Player-0000-00000001"
    local level = p.level or 60
    local data = env.data or {}
    local items, spells = data.items or {}, data.spells or {}
    local d, force = {}, {}
    local BASE_NAME, BASE_CLASS = rawget(_G, "UnitName"), rawget(_G, "UnitClass") -- the harness's answers for the player
    env.characterForce = force
    local S -- the state
    local pending -- the events a set() collects
    local function ev(name, ...) pending[#pending + 1] = { name, n = select("#", ...) + 1, ... } end
    local function prior(path) -- what an earlier fake file installed under this name (the idle answer)
        local ns, member = path:match("^([^%.]+)%.(.+)$")
        if ns then local t = rawget(_G, ns); return type(t) == "table" and rawget(t, member) or nil end
        return rawget(_G, path)
    end
    local function def(path, fn, wrapOnly)
        local before = prior(path)
        d[path] = function(...) return fn(before, ...) end
        if wrapOnly then force[path] = true end
    end
    local function now() local f = rawget(_G, "GetTime"); return type(f) == "function" and f() or 0 end
    local function lower(u) return type(u) == "string" and u:lower() or nil end

    -- ===== records =====
    local function itemOf(spec)
        if spec == nil or spec == false then return nil end
        local r = type(spec) == "table" and copy(spec) or { id = spec }
        if type(r.id) ~= "number" then error("an item is an id or { id = n, count =, quality =, link =, texture = }", 0) end
        local h = items[r.id]
        r.name = r.name or (type(h) == "table" and h.name) or (type(h) == "string" and h) or ("Item " .. r.id)
        r.quality = r.quality or (type(h) == "table" and h.quality) or 1
        r.count = r.count or 1
        r.texture = r.texture or (type(h) == "table" and h.icon) or QM
        r.link = r.link or ("|c%s|Hitem:%d:0:0:0:0:0:0:0:%d:0:0:0:0:0:0|h[%s]|h|r"):format(QUAL[r.quality] or QUAL[1], r.id, level, r.name)
        return r
    end
    local function spellOf(spec)
        local r = type(spec) == "table" and copy(spec) or { id = spec }
        if type(r.id) ~= "number" then error("a spell is an id or { id = n, name =, rank =, icon = }", 0) end
        local h = spells[r.id]
        r.name = r.name or (h and h.name) or ("Spell " .. r.id)
        r.icon = r.icon or (h and h.icon) or QM
        return r
    end
    local function classLocal(token)
        local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
        if type(names) == "table" and names[token] then return names[token] end
        return token:sub(1, 1) .. token:sub(2):lower()
    end
    local nextGuid = 0
    local function unitOf(spec, who, isPlayer)
        local r = copy(spec)
        if r.name == nil then error(who .. " needs a name", 0) end
        if r.player == nil then r.player = r.class ~= nil or isPlayer or false end
        if r.player and not r.class then r.class = "WARRIOR" end
        r.level = r.level or level
        r.maxHealth = r.maxHealth or 100
        r.health = r.health or r.maxHealth
        r.maxPower = r.maxPower or 100
        r.power = r.power or r.maxPower
        r.exists = true
        if not r.guid then
            nextGuid = nextGuid + 1
            r.guid = r.player and ("Player-0000-%08X"):format(0x100 + nextGuid) or ("Creature-0-0-0-0-%d-%010X"):format(r.npcID or 1, nextGuid)
        end
        return r
    end
    local function playerRec()
        local rec = S.player
        local name = BASE_NAME or function() return "Tester" end
        local _, file = BASE_CLASS and BASE_CLASS("player")
        return {
            exists = true, name = rec.name or name("player"), level = rec.level or level, guid = guid, player = true, connected = true,
            health = rec.health or 100, maxHealth = rec.maxHealth or rec.health or 100, power = rec.power or 100, maxPower = rec.maxPower or rec.power or 100,
            dead = rec.dead, ghost = rec.ghost, afk = rec.afk, class = rec.class or file or "WARRIOR", powerType = rec.powerType, combat = rec.combat, pvp = rec.pvp,
            guild = S.guild and true or false, role = rec.role, isPlayer = true, sex = rec.sex, specID = rec.specID, lootSpecID = rec.lootSpecID,
            vehicle = rec.vehicle, deserter = rec.deserter, randomCooldown = rec.randomCooldown, threat = rec.threat, canAssist = true,
        }
    end
    -- the group: members (others), the player's slot, and the unit tokens
    local function groupRoster() -- { { rec, isPlayer, leader, assist, subgroup, index, party } ... } in raid order, the player included
        local g = S.group
        if not g then return {} end
        local pr = playerRec()
        pr.role = (g.player and g.player.role) or pr.role
        local me = { rec = pr, isPlayer = true, leader = g.player and g.player.leader, assist = g.player and g.player.assist, subgroup = g.player and g.player.subgroup or 1 }
        local others, anyLeader = {}, me.leader
        for _, m in ipairs(g.members) do
            others[#others + 1] = { rec = m, leader = m.leader, assist = m.assist, subgroup = m.subgroup or 1 }
            anyLeader = anyLeader or m.leader
        end
        me.leader = me.leader or not anyLeader -- the player leads a group nobody else leads
        local list = {}
        if g.type == "raid" then -- the raid lists its leader first
            for _, e in ipairs(others) do if e.leader then list[#list + 1] = e end end
            if me.leader then table.insert(list, 1, me) else list[#list + 1] = me end
            for _, e in ipairs(others) do if not e.leader then list[#list + 1] = e end end
        else
            list[1] = me
            for _, e in ipairs(others) do list[#list + 1] = e end
        end
        local n = 0
        for i, e in ipairs(list) do
            e.index = i
            if not e.isPlayer then n = n + 1; e.party = n end
        end
        return list
    end
    local function unitRec(u)
        u = lower(u)
        if not u then return nil end
        if u == "player" then return playerRec(), "player" end
        local a = UNIT_AREAS[u] and S[u]
        if a then return a, u end
        local n = u:match("^party(%d)$")
        if n and S.group and S.group.type ~= "raid" then
            local m = S.group.members[tonumber(n)]
            if m then return m, u end
            return nil
        end
        n = u:match("^raid(%d+)$")
        if n and S.group and S.group.type == "raid" then
            for _, e in ipairs(groupRoster()) do if e.index == tonumber(n) then return e.rec, e.isPlayer and "player" or u end end
        end
        return nil
    end
    -- The roster entry a unit token names (the player is told by key: playerRec builds a new table each call).
    local function entryOf(u)
        local r, key = unitRec(u)
        if not r then return nil end
        for _, e in ipairs(groupRoster()) do
            if (key == "player" and e.isPlayer) or (key ~= "player" and e.rec == r) then return e end
        end
    end
    local function same(a, b)
        local x, kx = unitRec(a)
        local y, ky = unitRec(b)
        if not x or not y then return false end
        if x == y then return true end
        return kx == "player" and ky == "player" or (x.guid ~= nil and x.guid == y.guid)
    end

    -- ===== units =====
    local function onUnit(path, fn, absent, wrap)
        def(path, function(before, u, ...)
            local r = unitRec(u)
            if r then return fn(r, u, ...) end
            if absent ~= nil then return absent end
            if before then return before(u, ...) end
        end, wrap)
    end
    onUnit("UnitExists", function() return true end, false)
    onUnit("UnitGUID", function(r) return r.guid end)
    onUnit("UnitIsPlayer", function(r) return r.player and true or false end, false)
    d.UnitIsUnit = function(a, b) return same(a, b) end
    onUnit("UnitLevel", function(r) return r.level end, 0)
    onUnit("UnitEffectiveLevel", function(r) return r.level end, 0)
    onUnit("UnitSex", function(r) return r.sex or 2 end)
    onUnit("UnitHealth", function(r) return r.dead and 0 or r.health end, 0)
    onUnit("UnitHealthMax", function(r) return r.maxHealth end, 0)
    onUnit("UnitHealthPercent", function(r) return r.maxHealth > 0 and (r.dead and 0 or r.health) * 100 / r.maxHealth or 0 end, 0)
    local function powerOf(r) local t = POWER[r.class or ""] or { 0, "MANA" }; return r.powerType or t[1], t[2] end
    def("UnitPower", function(before, u, kind)
        local r = unitRec(u)
        if not r then return 0 end
        if kind == nil or kind == powerOf(r) then return r.power end
        return 0
    end)
    def("UnitPowerMax", function(before, u, kind)
        local r = unitRec(u)
        if not r then return 0 end
        if kind == nil or kind == powerOf(r) then return r.maxPower end
        return 0
    end)
    onUnit("UnitPowerPercent", function(r) return r.maxPower > 0 and r.power * 100 / r.maxPower or 0 end, 0)
    onUnit("UnitPowerType", function(r) local id, token = powerOf(r); return id, token end)
    onUnit("UnitIsDead", function(r) return r.dead and true or false end, false)
    onUnit("UnitIsGhost", function(r) return r.ghost and true or false end, false)
    onUnit("UnitIsDeadOrGhost", function(r) return (r.dead or r.ghost) and true or false end, false)
    onUnit("UnitAffectingCombat", function(r, u) if lower(u) == "player" then return st.combat or r.combat and true or false end; return r.combat and true or false end, false)
    onUnit("UnitIsConnected", function(r) return r.connected ~= false end, false)
    onUnit("UnitIsAFK", function(r) return r.afk and true or false end, false)
    onUnit("UnitIsPVP", function(r) return r.pvp and true or false end, false)
    onUnit("UnitIsVisible", function() return true end, false)
    onUnit("UnitPlayerControlled", function(r) return r.player and true or false end, false)
    onUnit("UnitClassification", function(r) return r.classification or "normal" end)
    onUnit("UnitCreatureType", function(r) return r.creatureType or (r.player and "Humanoid" or nil) end)
    onUnit("UnitIsInMyGuild", function(r) return r.sameGuild and true or false end, false)
    onUnit("UnitIsCorpse", function(r) return r.dead and r.corpse and true or false end, false)
    for path, flag in pairs({ UnitIsBossMob = "boss", UnitIsBattlePet = "battlePet", UnitIsBattlePetCompanion = "battlePetCompanion",
        UnitIsWildBattlePet = "wildBattlePet", UnitIsMercenary = "mercenary", UnitIsLieutenant = "lieutenant", UnitIsPVPSanctuary = "sanctuary",
        UnitHasVehiclePlayerFrameUI = "vehicle", UnitHasLFGDeserter = "deserter", UnitHasLFGRandomCooldown = "randomCooldown" }) do
        onUnit(path, function(r) return r[flag] and true or false end, false)
    end
    onUnit("UnitThreatSituation", function(r) return r.threat end)
    onUnit("UnitThreatPercentageOfLead", function() return nil end)
    local function hostile(r) return r.hostile and true or false end
    def("UnitCanAttack", function(before, a, b)
        local x, y = unitRec(a), unitRec(b)
        return x ~= nil and y ~= nil and x ~= y and hostile(y) ~= hostile(x)
    end)
    def("UnitCanAssist", function(before, a, b)
        local x, y = unitRec(a), unitRec(b)
        return x ~= nil and y ~= nil and hostile(y) == hostile(x)
    end)
    def("UnitIsFriend", function(before, a, b)
        local x, y = unitRec(a), unitRec(b)
        return x ~= nil and y ~= nil and hostile(y) == hostile(x)
    end)
    def("UnitIsEnemy", function(before, a, b)
        local x, y = unitRec(a), unitRec(b)
        return x ~= nil and y ~= nil and x ~= y and hostile(y) ~= hostile(x)
    end)
    def("UnitReaction", function(before, a, b)
        local x, y = unitRec(a), unitRec(b)
        if not x or not y then return nil end
        local r = (y.reaction or (hostile(y) and 2 or 5))
        if hostile(x) then r = x.reaction or 2 end
        return r
    end)
    def("UnitTokenFromGUID", function(before, g)
        if g == nil then return nil end
        for _, u in ipairs({ "player", "target", "focus", "mouseover", "pet" }) do
            local r = unitRec(u); if r and r.guid == g then return u end
        end
        for _, e in ipairs(groupRoster()) do
            if e.rec.guid == g then return e.isPlayer and "player" or ((S.group.type == "raid" and "raid" .. e.index) or ("party" .. e.party)) end
        end
    end)
    -- A unit that is not there has no name, class or race (wiki: API UnitName: nil when the unit does not exist).
    def("UnitName", function(before, u)
        local r = unitRec(u)
        if not r then return nil end
        return r.name, lower(u) ~= "player" and r.realm or nil
    end, true)
    def("GetUnitName", function(before, u, showServer)
        local r = unitRec(u)
        if not r then return nil end
        if showServer and r.realm and lower(u) ~= "player" then return r.name .. "-" .. r.realm end
        return r.name
    end)
    def("UnitClass", function(before, u)
        local r = unitRec(u)
        if r and r.class then return classLocal(r.class), r.class, CLASS_ID[r.class] end
    end, true)
    def("UnitClassBase", function(before, u)
        local r = unitRec(u)
        if r and r.class then return r.class, CLASS_ID[r.class] end
    end)
    def("UnitRace", function(before, u)
        local r = unitRec(u)
        if not r or not r.player then return nil end
        if lower(u) == "player" and before and not r.race then return before("player") end
        return r.race or "Human", r.raceFile or r.race or "Human", r.raceID or 1
    end, true)
    def("UnitFactionGroup", function(before, u)
        local r = unitRec(u)
        if not r then return nil end
        if r.faction then return r.faction, r.faction end
        if lower(u) == "player" and before then return before(u) end
        if r.player and before then return before("player") end
    end, true)

    -- ===== group =====
    local function inGroup() return S.group ~= nil end
    local function inRaid() return S.group ~= nil and S.group.type == "raid" end
    d.IsInGroup = function() return inGroup() end
    d.IsInRaid = function() return inRaid() end
    d.GetNumGroupMembers = function() return S.group and #S.group.members + 1 or 0 end
    d.GetNumSubgroupMembers = function()
        if not S.group then return 0 end
        if not inRaid() then return #S.group.members end
        local mine, n = (S.group.player and S.group.player.subgroup) or 1, 0
        for _, m in ipairs(S.group.members) do if (m.subgroup or 1) == mine then n = n + 1 end end
        return n
    end
    d.UnitInParty = function(u) return entryOf(u) ~= nil end
    d.UnitInRaid = function(u)
        if not inRaid() then return nil end
        local e = entryOf(u)
        if e then return e.index - 1 end
    end
    d.UnitPlayerOrPetInParty = d.UnitInParty
    d.UnitIsGroupLeader = function(u) local e = entryOf(u); return e ~= nil and e.leader and true or false end
    d.UnitIsGroupAssistant = function(u) local e = entryOf(u); return e ~= nil and inRaid() and e.assist and true or false end
    d.UnitGroupRolesAssigned = function(u) local r = unitRec(u); return r and r.role or "NONE" end
    d.IsEveryoneAssistant = function() return S.group ~= nil and S.group.everyoneAssist and true or false end
    d.GetRaidRosterInfo = function(i)
        if not inRaid() then return nil end
        for _, e in ipairs(groupRoster()) do
            if e.index == i then
                local r = e.rec
                local rank = e.leader and 2 or (e.assist and 1 or 0)
                return r.name, rank, e.subgroup, r.level or level, r.class and classLocal(r.class) or nil, r.class, r.zone or env.profile and env.profile.zone or "Stormwind City",
                    r.connected ~= false, (r.dead and true or false), r.raidRole, r.masterLooter and true or false, r.role
            end
        end
    end

    -- ===== money, rest, stats, instance, time =====
    d.GetMoney = function() return S.money or 0 end
    d.IsResting = function() if S.rest ~= nil then return S.rest.resting and true or false end; return true end
    d.GetRestState = function() local r = S.rest or {}; return r.id or 1, r.name or "Rested", r.multiplier or 2 end
    d.GetXPExhaustion = function() return S.rest and S.rest.exhaustion or nil end
    local function stat(name, default) return function() local s = S.stats or {}; local v = s[name]; if v == nil then return default end; return v end end
    d.GetMeleeHaste = stat("meleeHaste", 0)
    d.GetExpertisePercent = function() local s = S.stats or {}; return s.expertise or 0, s.offhandExpertise or s.expertise or 0 end
    d.GetPowerRegen = function() local s = S.stats or {}; return s.regenBase or 0, s.regenCombat or 0 end
    d.GetCritChance = stat("crit", 0)
    d.GetDodgeChance = stat("dodge", 0)
    d.GetParryChance = stat("parry", 0)
    d.GetBlockChance = stat("block", 0)
    d.GetLootSpecialization = function() return S.player.lootSpecID or 0 end
    d.GetInspectSpecialization = function(u) local r = unitRec(u); return r and r.specID or 0 end
    d.HasPetUI = function() local r = S.pet; return r ~= nil and true or false, r and r.canRename and true or false end
    d.IsInInstance = function() local i = S.instance; if not i then return false, "none" end; return true, i.type or "party" end
    d.GetInstanceInfo = function()
        local i = S.instance
        if not i then
            return "Eastern Kingdoms", "none", 0, "", 0, 0, false, 0, 0, nil -- the idle answer of tests/fake_defaults.lua
        end
        return i.name or "Instance", i.type or "party", i.difficultyID or 1, i.difficultyName or "Normal", i.maxPlayers or 5,
            i.dynamicDifficulty or 0, i.isDynamic and true or false, i.instanceID or 1, i.groupSize or 5, i.lfgDungeonID
    end
    d.IsActiveBattlefieldArena = function() local i = S.instance; return i ~= nil and i.type == "arena" or false, nil end
    d.IsArenaSkirmish = function() local i = S.instance; return i ~= nil and i.skirmish and true or false end
    d.GetGameTime = function() local t = S.time or {}; return t.hour or 12, t.minute or 0 end
    d.GetRealmID = function() return (S.player.realmID) or 1 end
    d.GetTickTime = function() return S.player.tick or (1 / 32) end

    -- ===== equipment =====
    local function worn(unit, slot)
        if lower(unit) ~= "player" then return nil end
        return S.equipment[tonumber(slot)]
    end
    d.GetInventoryItemLink = function(u, slot) local i = worn(u, slot); return i and i.link end
    d.GetInventoryItemID = function(u, slot) local i = worn(u, slot); return i and i.id end
    d.GetInventoryItemTexture = function(u, slot) local i = worn(u, slot); return i and i.texture end
    d.GetInventoryItemCount = function(u, slot) local i = worn(u, slot); return i and i.count or 0 end
    d.GetInventoryItemQuality = function(u, slot) local i = worn(u, slot); return i and i.quality end
    d.GetInventoryItemDurability = function(slot)
        local i = S.equipment[tonumber(slot)]
        if i and i.maxDurability then return i.durability or i.maxDurability, i.maxDurability end
    end
    local function cool(rec) if rec then return rec.start, rec.duration end; return 0, 0 end
    local function cdOf(kind, key)
        local c = S.cooldowns[kind]; local r = c and c[key]
        if not r then return 0, 0, 1, 1 end
        local dur = r.duration or 0
        local start = r.start or (r.remaining and (now() - (dur - r.remaining)) or 0)
        return start, dur, 1, r.modRate or 1
    end
    d.GetInventoryItemCooldown = function(u, slot)
        if lower(u) ~= "player" then return nil end
        local a, b = cdOf("inventory", tonumber(slot))
        return a, b, 1
    end
    d.GetInventorySlotInfo = function(name)
        local id = SLOT_NAMES[type(name) == "string" and name:upper() or ""]
        if not id then error("Usage: GetInventorySlotInfo(\"slot\"): unknown slot " .. tostring(name), 2) end
        return id, "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. SLOT_ART[id], false
    end
    d.GetRepairAllCost = function()
        local cost = 0
        for _, i in pairs(S.equipment) do
            if i.maxDurability then cost = cost + (i.maxDurability - (i.durability or i.maxDurability)) * (i.repairCost or 10) end
        end
        return cost, S.merchant and S.merchant.canRepair and true or false
    end

    -- ===== bags, bank =====
    local function bagOf(bag) return S.bags[tonumber(bag)] end
    local function slotItem(bag, slot) local b = bagOf(bag); return b and b.slots[tonumber(slot)] end
    local function bagSize(bag)
        local b = bagOf(bag)
        if b then return b.size end
        return 0
    end
    local function free(bag)
        local b = bagOf(bag)
        if not b then return 0, 0 end
        local n = 0
        for i = 1, b.size do if not b.slots[i] then n = n + 1 end end
        return n, b.bagType or 0
    end
    for _, path in ipairs({ "GetContainerNumSlots", "C_Container.GetContainerNumSlots" }) do d[path] = function(bag) return bagSize(bag) end end
    for _, path in ipairs({ "GetContainerNumFreeSlots", "C_Container.GetContainerNumFreeSlots" }) do d[path] = function(bag) return free(bag) end end
    d["C_Container.GetContainerItemInfo"] = function(bag, slot)
        local i = slotItem(bag, slot)
        if not i then return nil end
        return { iconFileID = i.texture, stackCount = i.count, isLocked = i.locked and true or false, quality = i.quality, isReadable = i.readable and true or false,
            hasLoot = i.lootable and true or false, hyperlink = i.link, isFiltered = false, hasNoValue = i.noValue and true or false, itemID = i.id,
            isBound = i.bound and true or false }
    end
    d.GetContainerItemInfo = function(bag, slot)
        local i = slotItem(bag, slot)
        if not i then return nil end
        return i.texture, i.count, i.locked and true or false, i.quality, i.readable and true or false, i.lootable and true or false, i.link, false,
            i.noValue and true or false, i.id, i.bound and true or false
    end
    for _, path in ipairs({ "GetContainerItemLink", "C_Container.GetContainerItemLink" }) do d[path] = function(b, s) local i = slotItem(b, s); return i and i.link end end
    for _, path in ipairs({ "GetContainerItemID", "C_Container.GetContainerItemID" }) do d[path] = function(b, s) local i = slotItem(b, s); return i and i.id end end
    for _, path in ipairs({ "GetContainerItemCooldown", "C_Container.GetContainerItemCooldown" }) do
        d[path] = function(b, s) local i = slotItem(b, s); if not i then return 0, 0, 0 end; local a, c = cdOf("items", i.id); return a, c, 1 end
    end
    local function wanted(item)
        if type(item) == "number" then return function(i) return i.id == item end end
        if type(item) ~= "string" then return function() return false end end
        local id = tonumber(item) or tonumber(item:match("item:(%d+)"))
        if id then return function(i) return i.id == id end end
        return function(i) return i.name == item end
    end
    local function count(item, includeBank)
        local match, n = wanted(item), 0
        for bag, b in pairs(S.bags) do
            if (bag >= 0 and bag <= 4) or includeBank then
                for i = 1, b.size do local it = b.slots[i]; if it and match(it) then n = n + it.count end end
            end
        end
        for _, it in pairs(S.equipment) do if match(it) then n = n + (it.count or 1) end end -- the game counts what is worn
        return n
    end
    d.GetItemCount = function(item, includeBank) return count(item, includeBank) end
    d["C_Item.GetItemCount"] = d.GetItemCount

    -- ===== cooldowns =====
    local function spellKey(s)
        if type(s) == "number" then return s end
        if type(s) == "string" then
            for id, h in pairs(spells) do if h.name == s then return id end end
            return tonumber(s:match("spell:(%d+)")) or s
        end
    end
    d.GetSpellCooldown = function(s) local k = spellKey(s); if k == nil then return end; return cdOf("spells", k) end
    d["C_Spell.GetSpellCooldown"] = function(s)
        local k = spellKey(s); if k == nil then return end
        local a, b, c, m = cdOf("spells", k)
        return { startTime = a, duration = b, isEnabled = c == 1, modRate = m }
    end
    d.GetItemCooldown = function(i) if i == nil then return end; local a, b = cdOf("items", tonumber(i)); return a, b, 1 end
    d["C_Item.GetItemCooldown"] = d.GetItemCooldown
    d["C_Container.GetItemCooldown"] = d.GetItemCooldown
    d.GetActionCooldown = function(slot) if slot == nil then return end; return cdOf("actions", tonumber(slot)) end
    d.IsCurrentSpell = function(s) local k = spellKey(s); return k ~= nil and S.active[k] and true or false end
    d["C_Spell.IsCurrentSpell"] = d.IsCurrentSpell
    d.GetActionLossOfControlCooldown = function() return 0, 0 end

    -- ===== auras =====
    local function auraList(unit) local r, key = unitRec(unit); if not r then return {} end; return S.auras[key] or {} end
    local function accepts(a, filter, whenNone)
        filter = type(filter) == "string" and filter:upper() or ""
        local h, hf = filter:find("HELPFUL", 1, true), filter:find("HARMFUL", 1, true)
        if not h and not hf then if whenNone == "helpful" then h = true end end
        if h and not hf and a.harmful then return false end
        if hf and not h and not a.harmful then return false end
        if filter:find("PLAYER", 1, true) and a.source ~= "player" and a.source ~= "pet" then return false end
        if filter:find("RAID", 1, true) and a.raid ~= true then return false end
        if filter:find("CANCELABLE", 1, true) and not filter:find("NOT_CANCELABLE", 1, true) and (a.harmful or a.cancelable == false) then return false end
        return true
    end
    local function pick(unit, index, filter, whenNone)
        local n = 0
        for _, a in ipairs(auraList(unit)) do
            if accepts(a, filter, whenNone) then n = n + 1; if n == index then return a end end
        end
    end
    local function tuple(a)
        if not a then return nil end
        return a.name, a.icon, a.count, a.dispelName, a.duration, a.expires, a.source, a.stealable and true or false, a.nameplateShowPersonal and true or false,
            a.spellId, a.canApply and true or false, a.boss and true or false, a.source == "player", a.nameplateShowAll and true or false, a.timeMod or 1
    end
    local function auraData(unit, a)
        if not a then return nil end
        return { name = a.name, icon = a.icon, applications = a.count, dispelName = a.dispelName, duration = a.duration, expirationTime = a.expires,
            sourceUnit = a.source, isStealable = a.stealable and true or false, spellId = a.spellId, auraInstanceID = a.instanceID,
            isHelpful = not a.harmful, isHarmful = a.harmful and true or false, canApplyAura = a.canApply and true or false,
            isFromPlayerOrPlayerPet = (a.source == "player" or a.source == "pet"), isBossAura = a.boss and true or false,
            isRaid = a.raid and true or false, isNameplateOnly = false, nameplateShowAll = a.nameplateShowAll and true or false,
            nameplateShowPersonal = a.nameplateShowPersonal and true or false, points = a.points or {}, timeMod = a.timeMod or 1, charges = 0, maxCharges = 0 }
    end
    d.UnitAura = function(u, i, f) return tuple(pick(u, i, f, "helpful")) end
    d.UnitBuff = function(u, i, f) return tuple(pick(u, i, (f or "") .. " HELPFUL")) end
    d.UnitDebuff = function(u, i, f) return tuple(pick(u, i, (f or "") .. " HARMFUL")) end
    d["C_UnitAuras.GetAuraDataByIndex"] = function(u, i, f) return auraData(u, pick(u, i, f, "helpful")) end
    d["C_UnitAuras.GetBuffDataByIndex"] = function(u, i, f) return auraData(u, pick(u, i, (f or "") .. " HELPFUL")) end
    d["C_UnitAuras.GetDebuffDataByIndex"] = function(u, i, f) return auraData(u, pick(u, i, (f or "") .. " HARMFUL")) end
    local function slots(u, f, max)
        local out = {}
        for i, a in ipairs(auraList(u)) do
            if accepts(a, f) and (not max or #out < max) then out[#out + 1] = i end
        end
        return out
    end
    d.UnitAuraSlots = function(u, f, max) local s = slots(u, f, max); return nil, unpack(s) end
    d["C_UnitAuras.GetAuraSlots"] = d.UnitAuraSlots
    d.UnitAuraBySlot = function(u, slot) return tuple(auraList(u)[slot]) end
    d["C_UnitAuras.GetAuraDataBySlot"] = function(u, slot) return auraData(u, auraList(u)[slot]) end
    d["C_UnitAuras.GetAuraDataByAuraInstanceID"] = function(u, id)
        for _, a in ipairs(auraList(u)) do if a.instanceID == id then return auraData(u, a) end end
    end
    d["C_UnitAuras.GetAuraDataBySpellName"] = function(u, name, f)
        for _, a in ipairs(auraList(u)) do if a.name == name and accepts(a, f) then return auraData(u, a) end end
    end
    d["C_UnitAuras.GetPlayerAuraBySpellID"] = function(id)
        for _, a in ipairs(auraList("player")) do if a.spellId == id then return auraData("player", a) end end
    end
    d["C_UnitAuras.GetUnitAuraBySpellID"] = function(u, id)
        for _, a in ipairs(auraList(u)) do if a.spellId == id then return auraData(u, a) end end
    end
    d["C_UnitAuras.GetUnitAuras"] = function(u, f, max)
        local out = {}
        for _, i in ipairs(slots(u, f, max)) do out[#out + 1] = auraData(u, auraList(u)[i]) end
        return out
    end

    -- ===== quests =====
    local function logEntry(i) return S.quests[i] end
    local function counts()
        local entries, quests = #S.quests, 0
        for _, q in ipairs(S.quests) do if not q.header then quests = quests + 1 end end
        return entries, quests
    end
    local function byId(id) for i, q in ipairs(S.quests) do if q.id == id and not q.header then return i, q end end end
    local function complete(q) if q.complete ~= nil then return q.complete end; for _, o in ipairs(q.objectives or {}) do if not o.done then return false end end; return #(q.objectives or {}) > 0 end
    d.GetNumQuestLogEntries = function() return counts() end
    d["C_QuestLog.GetNumQuestLogEntries"] = d.GetNumQuestLogEntries
    d.GetQuestLogTitle = function(i)
        local q = logEntry(i)
        if not q then return nil end
        local c = (not q.header) and (q.failed and -1 or (complete(q) and 1 or nil)) or nil
        return q.title, q.level or level, q.suggestedGroup or 0, q.header and true or false, q.collapsed and true or false, c, q.frequency or 1, q.id,
            nil, q.id, false, false, false, false, false, q.hidden and true or false, false
    end
    d["C_QuestLog.GetInfo"] = function(i)
        local q = logEntry(i)
        if not q then return nil end
        return { title = q.title, questLogIndex = i, questID = q.id or 0, campaignID = 0, level = q.level or level, difficultyLevel = q.level or level,
            suggestedGroup = q.suggestedGroup or 0, frequency = q.frequency or 0, isHeader = q.header and true or false, isCollapsed = q.collapsed and true or false,
            startEvent = false, isTask = false, isBounty = false, isStory = false, isScaling = false, isOnMap = false, hasLocalPOI = false,
            isHidden = q.hidden and true or false, isAutoComplete = false, overridesSortOrder = false, readyForTranslation = false }
    end
    d.GetQuestLogIndexByID = function(id) return (byId(id)) or 0 end
    d["C_QuestLog.GetLogIndexForQuestID"] = function(id) return (byId(id)) end
    d["C_QuestLog.GetTitleForQuestID"] = function(id) local _, q = byId(id); return q and q.title end
    d["C_QuestLog.IsOnQuest"] = function(id) return (byId(id)) ~= nil end
    d["C_QuestLog.IsComplete"] = function(id) local _, q = byId(id); return q ~= nil and complete(q) end
    d["C_QuestLog.ReadyForTurnIn"] = d["C_QuestLog.IsComplete"]
    d.IsQuestComplete = function(id) local _, q = byId(id); return q ~= nil and complete(q) end
    d["C_QuestLog.IsQuestFlaggedCompleted"] = function(id) return S.quests.completed ~= nil and S.quests.completed[id] and true or false end
    d["C_QuestLog.GetAllCompletedQuestIDs"] = function()
        local out = {}
        for id in pairs(S.quests.completed or {}) do out[#out + 1] = id end
        table.sort(out)
        return out
    end
    local function objectives(q)
        local out = {}
        for i, o in ipairs(q.objectives or {}) do
            out[i] = { text = o.text, type = o.type or "monster", finished = o.done and true or false, numFulfilled = o.have or (o.done and (o.need or 1)) or 0, numRequired = o.need or 1 }
        end
        return out
    end
    d["C_QuestLog.GetQuestObjectives"] = function(id) local _, q = byId(id); return q and objectives(q) or {} end
    d.GetNumQuestLeaderBoards = function(i) local q = logEntry(i or 1); return q and #(q.objectives or {}) or 0 end
    d.GetQuestLogLeaderBoard = function(n, i)
        local q = logEntry(i or 1); local o = q and q.objectives and q.objectives[n]
        if o then return o.text, o.type or "monster", o.done and true or false end
    end
    local function watched() local out = {}; for i, q in ipairs(S.quests) do if q.watched then out[#out + 1] = i end end; return out end
    d.GetNumQuestWatches = function() return #watched() end
    d.GetQuestIndexForWatch = function(n) return watched()[n] end
    d.IsQuestWatched = function(i) local q = logEntry(i); return q ~= nil and q.watched and true or false end
    d.GetQuestLogSelection = function() return S.quests.selected or 0 end
    d.GetQuestLink = function(id) -- Era takes the log index, the current client the quest id
        local q = logEntry(id)
        if not (q and q.id) then local _; _, q = byId(id) end
        if q and q.id then return ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(q.id, q.level or level, q.title) end
    end
    d.GetQuestLogRewardMoney = function(i) local q = logEntry(i or S.quests.selected or 0); return q and q.rewardMoney or 0 end
    d.GetQuestLogSpecialItemInfo = function(i) local q = logEntry(i); local it = q and q.specialItem and itemOf(q.specialItem); if it then return it.link, it.texture, it.count end end

    -- ===== spellbook, known spells =====
    local function book()
        local flat, tabs = {}, {}
        for ti, tab in ipairs(S.spellbook.tabs) do
            local off = #flat
            for _, s in ipairs(tab.spells or {}) do flat[#flat + 1] = s end
            tabs[ti] = { name = tab.name or ("Tab " .. ti), texture = tab.texture or QM, offset = off, n = #flat - off }
        end
        return flat, tabs
    end
    local function knows(id)
        if S.known[id] then return true end
        for _, s in ipairs((book())) do if s.id == id then return true end end
        return false
    end
    d.GetNumSpellTabs = function() local _, t = book(); return #t end
    d.GetSpellTabInfo = function(i) local _, t = book(); t = t[i]; if t then return t.name, t.texture, t.offset, t.n end end
    d.GetSpellBookItemName = function(i) local f = book(); local s = f[i]; if s then return s.name, s.rank end; return nil end
    d.GetSpellBookItemTexture = function(i) local f = book(); local s = f[i]; return s and s.icon end
    d.GetSpellBookItemInfo = function(i) local f = book(); local s = f[i]; if s then return "SPELL", s.id end; return nil end
    d["C_SpellBook.GetSpellBookItemName"] = d.GetSpellBookItemName
    d["C_SpellBook.GetSpellBookItemTexture"] = d.GetSpellBookItemTexture
    d["C_SpellBook.GetSpellBookItemInfo"] = function(i)
        local f, t = book(); local s = f[i]
        if not s then return nil end
        local line = 1
        for ti, tab in ipairs(t) do if i > tab.offset and i <= tab.offset + tab.n then line = ti end end
        return { actionID = s.id, spellID = s.id, itemType = 1, name = s.name, subName = s.rank or "", iconID = s.icon, isPassive = s.passive and true or false,
            isOffSpec = false, skillLineIndex = line }
    end
    d["C_SpellBook.GetNumSpellBookSkillLines"] = function() local _, t = book(); return #t end
    d["C_SpellBook.GetSpellBookSkillLineInfo"] = function(i)
        local _, t = book(); t = t[i]
        if t then return { name = t.name, iconID = t.texture, itemIndexOffset = t.offset, numSpellBookItems = t.n, isGuild = false, shouldHide = false } end
    end
    local function slotFor(id) for i, s in ipairs((book())) do if s.id == id then return i end end end
    d["C_SpellBook.FindSpellBookSlotForSpell"] = function(id) return slotFor(id) end
    d["C_SpellBook.FindSpellBookSlotBySpellID"] = function(id) return slotFor(id) end
    d.IsSpellKnown = function(id) return type(id) == "number" and knows(id) end
    d.IsPlayerSpell = d.IsSpellKnown
    d["C_SpellBook.IsSpellKnown"] = d.IsSpellKnown
    d["C_SpellBook.IsSpellInSpellBook"] = d.IsSpellKnown

    -- ===== talents (the tab form; Era) =====
    local function trees() return S.talents and S.talents.tabs end
    local function tab(i) local t = trees(); return t and t[i] end
    local function spent(t) local n = 0; for _, x in ipairs(t.talents or {}) do n = n + (x.rank or 0) end; return n end
    def("GetNumTalentTabs", function(before) local t = trees(); if t then return #t end; return before and before() or 0 end)
    def("GetTalentTabInfo", function(before, i)
        local t = tab(i)
        if t then return t.name, t.icon or QM, spent(t), t.fileName or t.name, 0 end
        if not trees() and before then return before(i) end
    end)
    d.GetNumTalents = function(i) local t = tab(i); return t and #(t.talents or {}) or 0 end
    local function talentName(x) return x.name or ("Talent " .. tostring(x.id or "")) end
    d.GetTalentInfo = function(i, j)
        local t = tab(i); local x = t and t.talents and t.talents[j]
        if x then return talentName(x), x.icon or QM, x.tier or 1, x.column or 1, x.rank or 0, x.maxRank or 1, false, true, x.rank or 0, true end
    end
    d.GetTalentLink = function(i, j) local t = tab(i); local x = t and t.talents and t.talents[j]; if x and x.id then return ("|cff4e96f7|Htalent:%d:%d|h[%s]|h|r"):format(x.id, x.rank or 0, talentName(x)) end end
    d.GetUnspentTalentPoints = function() return S.talents and S.talents.unspent or 0 end
    d.GetGroupPreviewTalentPointsSpent = function(i) local t = tab(i); return t and spent(t) or 0 end

    -- ===== action bars =====
    local function action(slot) return S.actionbars[tonumber(slot)] end
    d.GetActionInfo = function(slot)
        local a = action(slot)
        if not a then return nil end
        return a.type, a.id, a.subType or ""
    end
    d.HasAction = function(slot) return action(slot) ~= nil end
    d.GetActionTexture = function(slot)
        local a = action(slot)
        if not a then return nil end
        if a.texture then return a.texture end
        if a.type == "spell" then local s = spells[a.id]; return s and s.icon or QM end
        if a.type == "item" then local i = itemOf(a.id); return i.texture end
        return QM
    end
    d.GetActionText = function(slot) local a = action(slot); return a and a.type == "macro" and a.text or (a and a.text) or nil end
    d.GetActionCount = function(slot) local a = action(slot); if not a then return 0 end; if a.type == "item" then return count(a.id) end; return a.count or 0 end
    d.IsUsableAction = function(slot) local a = action(slot); if not a then return false, false end; return a.usable ~= false, a.noMana and true or false end
    d.IsConsumableAction = function(slot) local a = action(slot); return a ~= nil and a.type == "item" end
    d.IsStackableAction = function(slot) local a = action(slot); return a ~= nil and a.type == "item" end
    d.GetActionCharges = function(slot) local a = action(slot); if a and a.charges then return a.charges, a.maxCharges or a.charges, 0, 0, 1 end end

    -- ===== reputation, skills, professions, tradeskill =====
    local function faction(i) return S.reputation.factions and S.reputation.factions[i] end
    d.GetNumFactions = function() return S.reputation.factions and #S.reputation.factions or 0 end
    d["C_Reputation.GetNumFactions"] = d.GetNumFactions
    d.GetFactionInfo = function(i)
        local f = faction(i)
        if not f then return nil end
        return f.name, f.description or "", f.standingID or 4, f.min or 0, f.max or 3000, f.value or 0, f.atWar and true or false, f.canToggleAtWar and true or false,
            f.header and true or false, f.collapsed and true or false, f.hasRep and true or false, S.reputation.watched == i, f.child and true or false, f.id, false, false
    end
    d["C_Reputation.GetFactionDataByIndex"] = function(i)
        local f = faction(i)
        if not f then return nil end
        return { factionID = f.id or 0, name = f.name, description = f.description or "", reaction = f.standingID or 4, currentReactionThreshold = f.min or 0,
            nextReactionThreshold = f.max or 3000, currentStanding = f.value or 0, atWarWith = f.atWar and true or false, canToggleAtWar = f.canToggleAtWar and true or false,
            isChild = f.child and true or false, isHeader = f.header and true or false, isHeaderWithRep = f.header and f.hasRep and true or false,
            isCollapsed = f.collapsed and true or false, isWatched = S.reputation.watched == i, hasBonusRepGain = false, canSetInactive = false, isAccountWide = false }
    end
    d["C_Reputation.GetFactionDataByID"] = function(id)
        for i, f in ipairs(S.reputation.factions or {}) do if f.id == id then return d["C_Reputation.GetFactionDataByIndex"](i) end end
    end
    d["C_Reputation.GetWatchedFactionData"] = function() local w = S.reputation.watched; if w then return d["C_Reputation.GetFactionDataByIndex"](w) end end
    d.GetWatchedFactionInfo = function()
        local w = S.reputation.watched; local f = w and faction(w)
        if f then return f.name, f.standingID or 4, f.min or 0, f.max or 3000, f.value or 0, f.id end
    end
    d.GetNumSkillLines = function() return #S.skills end
    d.GetSkillLineInfo = function(i)
        local s = S.skills[i]
        if not s then return nil end
        return s.name, s.header and 1 or nil, s.expanded and 1 or nil, s.rank or 0, s.tempPoints or 0, s.modifier or 0, s.max or 0, s.abandonable and 1 or nil,
            0, 0, 0, 0, s.description or ""
    end
    local PROF_KEYS = { "prof1", "prof2", "archaeology", "fishing", "cooking" }
    d.GetProfessions = function()
        local out = {}
        for i, k in ipairs(PROF_KEYS) do out[i] = S.professions[k] and i or nil end
        return out[1], out[2], out[3], out[4], out[5]
    end
    d.GetProfessionInfo = function(i)
        local r = S.professions[PROF_KEYS[i] or ""]
        if r then return r.name, r.icon or QM, r.rank or 0, r.max or 0, r.numAbilities or 0, r.spellOffset or 0, r.skillLine or 0, r.modifier or 0, 0, 0 end
    end
    local function recipes() return S.tradeskill.recipes or {} end
    d.GetNumTradeSkills = function() return #recipes() end
    d.GetTradeSkillLine = function() return S.tradeskill.name, S.tradeskill.rank or 0, S.tradeskill.max or 0 end
    d.GetTradeSkillInfo = function(i)
        local r = recipes()[i]
        if r then return r.name, r.header and "header" or (r.difficulty or "optimal"), r.available or 0, r.expanded and true or false end
    end
    d.GetTradeSkillNumReagents = function(i) local r = recipes()[i]; return r and #(r.reagents or {}) or 0 end
    d.GetTradeSkillReagentInfo = function(i, n)
        local r = recipes()[i]; local g = r and r.reagents and r.reagents[n]
        if g then local it = itemOf(g.id and g or { id = g[1], count = g[2] }); return it.name, it.texture, g.count or g[2] or 1, count(it.id) end
    end

    -- ===== mail, guild, currencies, cursor =====
    local function mails() return S.mail or {} end
    d.HasNewMail = function() for _, m in ipairs(mails()) do if not m.read then return true end end; return false end
    d.GetInboxNumItems = function() return #mails(), #mails() end
    d.GetInboxHeaderInfo = function(i)
        local m = mails()[i]
        if m then return nil, nil, m.sender, m.subject, m.money or 0, m.cod or 0, m.daysLeft or 30, m.items and #m.items or 0, m.read and true or false, false, true, true, false end
    end
    d.GetInboxItem = function(i, n)
        local m = mails()[i]; local x = m and m.items and m.items[n]
        if x then local it = itemOf(x); return it.name, it.id, it.texture, it.count, it.quality, true end
    end
    d.GetInboxItemLink = function(i, n) local m = mails()[i]; local x = m and m.items and m.items[n]; return x and itemOf(x).link end
    d.IsInGuild = function() return S.guild ~= nil end
    d.GetGuildInfo = function(u)
        local r = unitRec(u)
        if not r then return nil end
        local g = lower(u) == "player" and S.guild or (r.guildName and { name = r.guildName, rank = r.guildRank, rankIndex = r.guildRankIndex })
        if g then return g.name, g.rank or "Member", g.rankIndex or 1 end
        return nil
    end
    local function members() return S.guild and S.guild.members or {} end
    d.GetNumGuildMembers = function() local n = 0; for _, m in ipairs(members()) do if m.online then n = n + 1 end end; return #members(), n, n end
    d.GetGuildRosterInfo = function(i)
        local m = members()[i]
        if m then return m.name, m.rank or "Member", m.rankIndex or 1, m.level or level, m.class and classLocal(m.class) or nil, m.zone or "", m.note or "", m.officerNote or "",
            m.online and true or false, m.status or 0, m.class, m.achievementPoints or 0, 0, false, false, 0, m.guid end
    end
    d.GuildControlGetNumRanks = function() return S.guild and S.guild.ranks and #S.guild.ranks or 0 end
    d.GuildControlGetRankName = function(i) return S.guild and S.guild.ranks and S.guild.ranks[i] end
    local function bankTabs() return S.guild and S.guild.bank and S.guild.bank.tabs or {} end
    d.GetNumGuildBankTabs = function() return #bankTabs() end
    d.GetGuildBankTabInfo = function(t) local x = bankTabs()[t]; if x then return x.name, x.icon or QM, true, true, 0, 0 end end
    d.GetGuildBankItemInfo = function(t, s)
        local x = bankTabs()[t]; local it = x and x.slots and itemOf(x.slots[s])
        if it then return it.texture, it.count, false, false, it.quality end
    end
    d.GetGuildBankItemLink = function(t, s) local x = bankTabs()[t]; local it = x and x.slots and itemOf(x.slots[s]); return it and it.link end
    d.GetGuildBankMoney = function() return S.guild and S.guild.bank and S.guild.bank.money or 0 end
    local function curList() return S.currencies.list or {} end
    local function curInfo(c)
        return { name = c.name, quantity = c.count or 0, iconFileID = c.icon or QM, maxQuantity = c.max or 0, discovered = true, isHeader = c.header and true or false,
            isTypeUnused = false, isShowInBackpack = c.watched and true or false, currencyTypesID = c.id, quantityEarnedThisWeek = 0, trackedQuantity = 0 }
    end
    local function curById(id) for _, c in ipairs(curList()) do if c.id == id then return c end end end
    def("C_CurrencyInfo.GetCurrencyInfo", function(before, id)
        local c = curById(id); if c then return curInfo(c) end
        return before and before(id)
    end)
    d["C_CurrencyInfo.GetCurrencyListSize"] = function() return #curList() end
    d.GetCurrencyListSize = d["C_CurrencyInfo.GetCurrencyListSize"]
    d["C_CurrencyInfo.GetCurrencyListInfo"] = function(i) local c = curList()[i]; return c and curInfo(c) end
    d.GetCurrencyListInfo = function(i)
        local c = curList()[i]
        if c then return c.name, c.header and true or false, c.expanded and true or false, false, c.watched and true or false, c.count or 0, c.icon or QM, c.max or 0 end
    end
    d.GetCurrencyInfo = function(id)
        local c = type(id) == "number" and curById(id) or curList()[id]
        if c then return c.name, c.count or 0, c.icon or QM, 0, 0, c.max or 0, true, 1 end
    end
    d.GetCursorInfo = function()
        local c = S.cursor
        if not c then return nil end
        if c.type == "item" then local it = itemOf(c.id); return "item", it.id, it.link end
        if c.type == "spell" then return "spell", c.index or 1, c.bookType or "spell", c.id end
        if c.type == "money" then return "money", c.amount or 0 end
        return c.type, c.id
    end
    d.GetCursorPosition = function() local c = S.cursor; local pos = c and c.position or S.pointer; if pos then return pos[1], pos[2] end; return 960, 540 end

    -- ===== loot window, trainer, inspect, platform, movement =====
    local function lootSlots() return S.loot or {} end
    d.GetNumLootItems = function() return #lootSlots() end
    d.LootSlotHasItem = function(slot) local x = lootSlots()[slot]; return x ~= nil and not x.money and true or false end
    d.GetLootSlotInfo = function(slot)
        local x = lootSlots()[slot]
        if not x then return nil end
        if x.money then return x.texture or QM, "Money", x.money, 0, 1, false end
        local it = itemOf(x)
        return it.texture, it.name, it.count, it.quality, it.locked and true or false
    end
    d.GetLootSlotLink = function(slot) local x = lootSlots()[slot]; return x and not x.money and itemOf(x).link or nil end
    d.IsTradeskillTrainer = function() return S.merchant ~= nil and S.merchant.tradeskillTrainer and true or false end
    d.NotifyInspect = function(u) S.inspecting = u end
    d.ClearInspectPlayer = function() S.inspecting = nil end
    d.IsFalling = function() return S.player.falling and true or false end
    d.IsWindowsClient = function() return (S.player.platform or "windows") == "windows" end
    d.IsMacClient = function() return S.player.platform == "mac" end
    d.IsLinuxClient = function() return S.player.platform == "linux" end
    d.IsPlayerAtEffectiveMaxLevel = function() return (S.player.level or level) >= (S.player.maxLevel or 60) end
    -- LearnTalent(tab, index) spends a point when one is unspent and the talent has room (wiki: API LearnTalent).
    d.LearnTalent = function(i, j)
        local tb = tab(i); local x = tb and tb.talents and tb.talents[j]
        if x and (S.talents.unspent or 0) > 0 and (x.rank or 0) < (x.maxRank or 1) then
            x.rank = (x.rank or 0) + 1
            S.talents.unspent = S.talents.unspent - 1
            if st.fireEvent then st.fireEvent("CHARACTER_POINTS_CHANGED", -1) end
        end
    end

    -- ===== functions with no state to read =====
    -- fastrandom(low, high) -> a whole number in the range, or a fraction in [0, 1) with no arguments (Blizzard's fastrandom, a Lua random).
    d.fastrandom = function(a, b)
        if a == nil then return math.random() end
        if b == nil then return math.random(a) end
        return math.random(a, b)
    end
    -- The fake client has no secret value (the wiki lists the 12.x functions for them), so no value is one.
    d.hasanysecretvalues = function() return false end

    -- ===== state =====
    local function idle()
        return { player = {}, equipment = {}, bags = { [0] = { size = 16, slots = {} } }, auras = {}, quests = {}, spellbook = { tabs = { { name = "General", spells = {} } } },
            talents = nil, actionbars = {}, group = nil, money = 0, reputation = {}, skills = {}, professions = {}, tradeskill = {}, mail = {}, guild = nil,
            currencies = {}, cooldowns = {}, cursor = nil, instance = nil, stats = {}, rest = nil, known = {}, active = {}, merchant = nil }
    end
    S = idle()
    local function need(cond, text) if not cond then error(text, 0) end end
    local build = {}
    function build.player(v) need(type(v) == "table", "player is a table such as { health = 50, maxHealth = 100, level = 20 }"); return copy(v) end
    function build.equipment(v)
        need(type(v) == "table", "equipment is a table of slot number to item")
        local out = {}
        for slot, spec in pairs(v) do
            need(type(slot) == "number" and slot >= 0 and slot <= MAXSLOT, "equipment slot " .. tostring(slot) .. " is not an inventory slot (0 to " .. MAXSLOT .. ")")
            out[slot] = itemOf(spec)
        end
        return out
    end
    function build.bags(v)
        need(type(v) == "table", "bags is a table of bag number to { size =, slots = { [n] = item } }")
        local out = { [0] = { size = 16, slots = {} } }
        for bag, spec in pairs(v) do
            need(type(bag) == "number" and type(spec) == "table", "bag " .. tostring(bag) .. " is { size = n, slots = { [slot] = item } }")
            local b = { size = spec.size or (out[bag] and out[bag].size) or (bag == -1 and 28 or 16), slots = {}, bagType = spec.bagType }
            for slot, it in pairs(spec.slots or {}) do
                need(type(slot) == "number" and slot >= 1 and slot <= b.size, ("bag %d slot %s is outside its %d slots"):format(bag, tostring(slot), b.size))
                b.slots[slot] = itemOf(it)
            end
            out[bag] = b
        end
        return out
    end
    function build.auras(v)
        need(type(v) == "table", "auras is a table of unit to a list of auras")
        local out, id, units = {}, 0, {}
        for unit in pairs(v) do units[#units + 1] = tostring(unit) end
        table.sort(units) -- the instance ids follow the unit names
        for _, unit in ipairs(units) do
            local list = v[unit]
            need(type(unit) == "string" and type(list) == "table", "auras: " .. tostring(unit) .. " is a list of { name =, spellId =, harmful =, count =, duration =, expires = }")
            out[unit] = {}
            for i, spec in ipairs(list) do
                need(type(spec) == "table" and spec.name, "an aura needs a name")
                local a = copy(spec)
                id = id + 1
                a.instanceID = a.instanceID or id
                a.icon = a.icon or (a.spellId and spells[a.spellId] and spells[a.spellId].icon) or QM
                a.count = a.count or 0
                a.duration = a.duration or 0
                a.expires = a.expires or 0
                a.spellId = a.spellId or 0
                out[unit][i] = a
            end
        end
        return out
    end
    function build.quests(v)
        need(type(v) == "table", "quests is a list of { id =, title =, level =, objectives = {}, watched = true }")
        local out = {}
        for i, q in ipairs(v) do
            need(type(q) == "table" and q.title, "quest " .. i .. " needs a title")
            out[i] = copy(q)
        end
        if v.completed then
            out.completed = {}
            for k, id in pairs(v.completed) do if type(k) == "number" and type(id) == "number" then out.completed[id] = true elseif id == true then out.completed[k] = true end end
        end
        out.selected = v.selected
        return out
    end
    function build.spellbook(v)
        need(type(v) == "table" and type(v.tabs) == "table", "spellbook is { tabs = { { name =, spells = { id, ... } } } }")
        local out = { tabs = {} }
        for i, t in ipairs(v.tabs) do
            out.tabs[i] = { name = t.name, texture = t.texture, spells = {} }
            for j, s in ipairs(t.spells or {}) do out.tabs[i].spells[j] = spellOf(s) end
        end
        return out
    end
    function build.talents(v) need(type(v) == "table", "talents is { tabs = { { name =, talents = { { name =, rank =, maxRank =, tier =, column = } } } }, unspent = n }"); return copy(v) end
    function build.actionbars(v)
        need(type(v) == "table", "actionbars is a table of slot to { type = \"spell\", id = n }")
        local out = {}
        for slot, a in pairs(v) do
            need(type(slot) == "number" and type(a) == "table" and a.type, "action slot " .. tostring(slot) .. " is { type = \"spell\"|\"item\"|\"macro\", id = n }")
            out[slot] = copy(a)
        end
        return out
    end
    function build.group(v)
        need(type(v) == "table" and type(v.members) == "table", "group is { type = \"party\"|\"raid\", members = { { name =, class =, role = } } }")
        local g = { type = v.type or "party", members = {}, player = copy(v.player), everyoneAssist = v.everyoneAssist }
        need(g.type == "party" or g.type == "raid", "group type is \"party\" or \"raid\"")
        for i, m in ipairs(v.members) do g.members[i] = unitOf(m, "group member " .. i, true) end
        need(#g.members <= (g.type == "raid" and 39 or 4), "a " .. g.type .. " has more members than the game allows")
        return g
    end
    local function buildUnit(v) need(type(v) == "table", "a unit is { name =, level =, health =, hostile = true }"); return unitOf(v, "the unit") end
    function build.money(v) need(type(v) == "number" and v >= 0, "money is a number of copper"); return v end
    function build.reputation(v) need(type(v) == "table", "reputation is { factions = { { name =, standingID =, min =, max =, value = } }, watched = index }"); return copy(v) end
    function build.skills(v) need(type(v) == "table", "skills is a list of { name =, rank =, max =, header = true }"); return copy(v) end
    function build.professions(v) need(type(v) == "table", "professions is { prof1 = { name =, rank =, max = }, prof2, archaeology, fishing, cooking }"); return copy(v) end
    function build.tradeskill(v) need(type(v) == "table", "tradeskill is { name =, rank =, max =, recipes = { { name =, reagents = { { id, count } } } } }"); return copy(v) end
    function build.mail(v)
        need(type(v) == "table", "mail is a list of { sender =, subject =, money =, items = { item } }")
        local out = copy(v)
        return out
    end
    function build.guild(v) need(type(v) == "table" and v.name, "guild is { name =, rank =, rankIndex =, ranks = {}, members = {}, bank = { tabs = {}, money = n } }"); return copy(v) end
    function build.currencies(v) need(type(v) == "table", "currencies is { list = { { id =, name =, count =, max =, header = true } } }"); return copy(v) end
    function build.cooldowns(v)
        need(type(v) == "table", "cooldowns is { spells = { [id] = { start =, duration =, remaining = } }, items =, actions =, inventory = }")
        return copy(v)
    end
    function build.cursor(v) need(type(v) == "table" and v.type, "cursor is { type = \"item\", id = n }"); local c = copy(v); if c.type == "item" then c.id = itemOf(c.id).id end; return c end
    function build.instance(v) need(type(v) == "table", "instance is { name =, type = \"party\", difficultyID =, maxPlayers =, instanceID = }"); return copy(v) end
    function build.stats(v) need(type(v) == "table", "stats is { crit =, dodge =, parry =, block =, meleeHaste =, expertise = }"); return copy(v) end
    function build.rest(v) need(type(v) == "table", "rest is { resting = true, id = 1, name = \"Rested\" }"); return copy(v) end
    function build.known(v)
        need(type(v) == "table", "known is a list of spell ids")
        local out = {}
        for _, id in ipairs(v) do need(type(id) == "number", "known holds spell ids"); out[id] = true end
        return out
    end
    function build.active(v)
        need(type(v) == "table", "active is a list of spell ids that are the current spell")
        local out = {}
        for _, id in ipairs(v) do out[id] = true end
        return out
    end
    function build.loot(v)
        need(type(v) == "table", "loot is a list of items, or { money = copper }")
        local out = {}
        for i, x in ipairs(v) do out[i] = type(x) == "table" and x.money and copy(x) or itemOf(x) end
        return out
    end
    function build.merchant(v) need(type(v) == "table", "merchant is { canRepair = true }"); return copy(v) end
    for key in pairs(UNIT_AREAS) do build[key] = buildUnit end

    -- the events each area fires (a candidate the client lacks is dropped by the caller)
    local fires = {}
    function fires.money() ev("PLAYER_MONEY") end
    function fires.player(v) ev("UNIT_HEALTH", "player"); ev("UNIT_MAXHEALTH", "player"); ev("UNIT_POWER_UPDATE", "player"); ev("UNIT_LEVEL", "player") end
    function fires.equipment(v, old)
        local seen = {}
        for slot in pairs(v) do seen[slot] = true end
        for slot in pairs(old) do seen[slot] = true end
        local order = {}
        for slot in pairs(seen) do order[#order + 1] = slot end
        table.sort(order)
        for _, slot in ipairs(order) do ev("PLAYER_EQUIPMENT_CHANGED", slot, v[slot] == nil) end
        ev("UNIT_INVENTORY_CHANGED", "player")
    end
    function fires.bags(v, old)
        local seen, order = {}, {}
        for bag in pairs(v) do seen[bag] = true end
        for bag in pairs(old) do seen[bag] = true end
        for bag in pairs(seen) do order[#order + 1] = bag end
        table.sort(order)
        for _, bag in ipairs(order) do ev("BAG_UPDATE", bag) end
        ev("BAG_UPDATE_DELAYED")
    end
    function fires.auras(v, old)
        local seen, order = {}, {}
        for unit in pairs(v) do seen[unit] = true end
        for unit in pairs(old) do seen[unit] = true end
        for unit in pairs(seen) do order[#order + 1] = unit end
        table.sort(order)
        for _, unit in ipairs(order) do ev("UNIT_AURA", unit) end
    end
    function fires.quests() ev("QUEST_LOG_UPDATE"); ev("UNIT_QUEST_LOG_CHANGED", "player") end
    function fires.spellbook() ev("SPELLS_CHANGED") end
    function fires.known() ev("SPELLS_CHANGED") end
    function fires.talents() ev("PLAYER_TALENT_UPDATE"); ev("CHARACTER_POINTS_CHANGED", 0) end
    function fires.actionbars(v, old)
        local seen, order = {}, {}
        for slot in pairs(v) do seen[slot] = true end
        for slot in pairs(old) do seen[slot] = true end
        for slot in pairs(seen) do order[#order + 1] = slot end
        table.sort(order)
        for _, slot in ipairs(order) do ev("ACTIONBAR_SLOT_CHANGED", slot) end
    end
    function fires.group() ev("GROUP_ROSTER_UPDATE"); ev("PARTY_MEMBERS_CHANGED"); ev("RAID_ROSTER_UPDATE") end
    for key, name in pairs(UNIT_AREAS) do
        fires[key] = function()
            if key == "pet" then ev(name, "player") elseif key == "targettarget" then ev(name, "target") else ev(name) end
        end
    end
    function fires.reputation() ev("UPDATE_FACTION") end
    function fires.skills() ev("SKILL_LINES_CHANGED") end
    function fires.professions() ev("SKILL_LINES_CHANGED") end
    function fires.tradeskill() ev("TRADE_SKILL_UPDATE") end
    function fires.mail() ev("UPDATE_PENDING_MAIL"); ev("MAIL_INBOX_UPDATE") end
    function fires.guild() ev("PLAYER_GUILD_UPDATE", "player"); ev("GUILD_ROSTER_UPDATE") end
    function fires.currencies() ev("CURRENCY_DISPLAY_UPDATE") end
    function fires.cooldowns() ev("SPELL_UPDATE_COOLDOWN"); ev("BAG_UPDATE_COOLDOWN"); ev("ACTIONBAR_UPDATE_COOLDOWN") end
    function fires.cursor() ev("CURSOR_CHANGED") end
    function fires.instance() ev("ZONE_CHANGED_NEW_AREA") end
    function fires.rest() ev("UPDATE_EXHAUSTION") end
    function fires.loot() ev("LOOT_OPENED", false) end

    local api = {}
    api.AREAS = AREAS
    -- Replaces each area the spec names, clears an area given as false, and returns the events to fire. A bad area raises first, and
    -- changes nothing.
    function api.set(spec)
        need(type(spec) == "table", "ctx.character takes a table such as { money = 5000, target = { name = \"Defias\" } }")
        local known = { reset = true }
        for _, a in ipairs(AREAS) do known[a] = true end
        for k in pairs(spec) do
            need(known[k], ("ctx.character: unknown area %s (%s)"):format(tostring(k), table.concat(AREAS, ", ")))
        end
        local nextS, olds = {}, {}
        for _, a in ipairs(AREAS) do
            if spec[a] ~= nil then
                local ok, v = pcall(function() if spec[a] == false then return idle()[a] end; return build[a](spec[a]) end)
                if not ok then error(("ctx.character: %s: %s"):format(a, tostring(v)), 0) end
                nextS[a] = { v = v }
            end
        end
        pending = {}
        if spec.reset then
            local fresh = idle()
            for _, a in ipairs(AREAS) do S[a] = fresh[a] end -- the unit areas, which the idle state leaves out, go too
        end
        for _, a in ipairs(AREAS) do
            if nextS[a] then
                olds[a] = S[a]
                S[a] = nextS[a].v
                if fires[a] then
                    local before = pending; pending = {}
                    fires[a](S[a] or {}, olds[a] or {})
                    for _, e in ipairs(pending) do before[#before + 1] = e end
                    pending = before
                end
            end
        end
        local out = pending
        pending = nil
        return out
    end
    function api.get() return copy(S) end
    function api.reset() S = idle() end
    -- A group of one unit state shared with the harness (the test reads it back): the table itself.
    api.state = function() return S end
    st.character = api
    return d
end
