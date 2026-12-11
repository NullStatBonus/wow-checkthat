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
-- come from the harvest (env.data) and are a placeholder ("Item 6948") for an id it lacks: unmeasured (gap I5).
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
    "instance", "stats", "rest", "known", "active", "merchant", "loot", "screen", "location", "input", "markers", "casting", "questgiver", "craft",
    "lootRolls", "pvp", "bindings", "channels", "bnet", "mirror", "macros",
    "nameplates", "gossip", "encounters", "social", "lfg", "challenge", "traits", "secrets", "mirrors", "equipmentSets", "chatBubbles" }

local function copy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local out = {}
    seen[v] = out
    for k, x in pairs(v) do out[k] = copy(x, seen) end
    return out
end

-- Forever secret-value proxy (#476): raises on tainted arithmetic or comparisons while issecretvalue(v) is true.
local SECRET_VALUES = setmetatable({}, { __mode = "k" })
local function secretErr() error("attempt to perform arithmetic or comparison on a secret value", 2) end
local SECRET_MT = { __add = secretErr, __sub = secretErr, __mul = secretErr, __div = secretErr, __mod = secretErr,
    __pow = secretErr, __unm = secretErr, __lt = secretErr, __le = secretErr, __concat = secretErr, __len = secretErr,
    __tostring = function() return "<secret>" end }
local function makeSecret(v)
    local box = setmetatable({ _v = v }, SECRET_MT)
    SECRET_VALUES[box] = true
    return box
end
local function isSecRestricted(client, S, flag)
    if client == "era" then return false end
    local s = S.secrets
    if type(s) ~= "table" then return false end
    return s.all == true or (flag ~= nil and s[flag] == true)
end

return function(env)
    local st, client = env.st, env.client
    local p = env.profile or {}
    local guid = p.guid or "Player-0000-00000001"
    local level = p.level or 60
    local data = env.data or {}
    local spells = data.spells or {}
    local items = setmetatable({}, { __index = function(_, k) -- the harvested items, read (and decoded) on the first lookup (perf/surface-cache)
        local all = data.items
        return all and all[k]
    end })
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
    -- A cast (feat/bar-defaults2): { name, spellID, duration, elapsed, channel, stages, hold, notInterruptible }; the start time is when it was set.
    local function normalizeCast(c)
        if type(c) ~= "table" or type(c.name) ~= "string" or type(c.duration) ~= "number" or c.duration <= 0 then
            error("a cast is { name = \"Fireball\", duration = 2.5, elapsed = 0, channel = false } (seconds)", 0)
        end
        local out = copy(c)
        out.startTime = out.startTime or (now() - (out.elapsed or 0))
        return out
    end

    -- ===== records =====
    local function itemOf(spec)
        if spec == nil or spec == false then return nil end
        local r = type(spec) == "table" and copy(spec) or { id = spec }
        if type(r.id) ~= "number" then error("an item is an id or { id = n, count =, quality =, link =, texture = }", 0) end
        local h = items[r.id]
        r.name = r.name or (type(h) == "table" and h.name) or (type(h) == "string" and h) or ("Item " .. r.id)
        r.quality = r.quality or (type(h) == "table" and h.quality) or 1
        r.count = r.count or 1
        if r.tooltip ~= nil and type(r.tooltip) ~= "table" then error("an item's tooltip is a list of lines: text or { left =, right =, color = }", 0) end
        r.texture = r.texture or (type(h) == "table" and h.icon) or QM
        -- The link of a real item (measured, CTProbe gap I20, Era 1.15.9.71313 and Forever 1.60.1.71309): empty fields, the character's level in the 8th after the id.
        -- Era: |cffRRGGBB colour, 19 colons. Forever: the colour is a name, |cnIQ<quality>:, and the first field after the level holds 1482 (20 colons).
        if not r.link then
            local colour = client == "forever" and ("nIQ%d:"):format(r.quality) or (QUAL[r.quality] or QUAL[1])
            r.link = ("|c%s|Hitem:%d::::::::%d%s|h[%s]|h|r"):format(colour, r.id, level, client == "forever" and ":1482:::::::::" or "::::::::::", r.name)
        end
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
        if r.cast then r.cast = normalizeCast(r.cast) end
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
        local class = rec.class or file or "WARRIOR"
        -- A fresh Warrior has no rage: 0 of 100 (measured, Era 1.15.9 CTProbe v19, level 1; gap U4). The other powers start full.
        local rage = (rec.powerType or (POWER[class] or {})[1]) == 1
        local out = {
            exists = true, name = rec.name or name("player"), level = rec.level or level, guid = guid, player = true, connected = true,
            health = rec.health or 100, maxHealth = rec.maxHealth or rec.health or 100, power = rec.power or (rage and 0 or 100), maxPower = rec.maxPower or rec.power or 100,
            dead = rec.dead, ghost = rec.ghost, afk = rec.afk, class = class, powerType = rec.powerType, combat = rec.combat, pvp = rec.pvp,
            guild = S.guild and true or false, role = rec.role, isPlayer = true, sex = rec.sex, specID = rec.specID, lootSpecID = rec.lootSpecID,
            vehicle = rec.vehicle, deserter = rec.deserter, randomCooldown = rec.randomCooldown, threat = rec.threat, canAssist = true,
            cast = rec.cast, incomingHeal = rec.incomingHeal, realmRelation = rec.realmRelation, phaseReason = rec.phaseReason,
            pvpClassification = rec.pvpClassification, summonStatus = rec.summonStatus, chargedPowerPoints = rec.chargedPowerPoints,
        }
        for k, v in pairs(rec) do if out[k] == nil then out[k] = v end end -- the other fields a test set (tapDenied, absorb, honor, runSpeed, ...)
        return out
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
        local plate = u:match("^nameplate(%d+)$")
        if plate then
            local p = S.nameplates and S.nameplates[tonumber(plate)]
            if p then return p, u end
            return nil
        end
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
    def("issecretvalue", function(_, v) return SECRET_VALUES[v] == true end)
    def("canaccessvalue", function(_, v) return SECRET_VALUES[v] ~= true end)

    onUnit("UnitHealth", function(r)
        local v = r.dead and 0 or r.health
        return isSecRestricted(client, S, "health") and makeSecret(v) or v
    end, 0)
    onUnit("UnitHealthMax", function(r) return r.maxHealth end, 0)
    d.UnitHealthPercent = function(unit, _, curve)
        local r = unitRec(unit)
        local pct = r and (r.maxHealth > 0 and (r.dead and 0 or r.health) / r.maxHealth or 0) or 0
        if type(curve) == "table" and type(curve.Evaluate) == "function" then return curve:Evaluate(pct) end
        return pct
    end -- a ratio: measured, Era 1.15.9 (gap U4)
    local function powerOf(r) local t = POWER[r.class or ""] or { 0, "MANA" }; return r.powerType or t[1], t[2] end
    def("UnitPower", function(before, u, kind)
        local r = unitRec(u)
        if not r then return 0 end
        local v = (kind == nil or kind == powerOf(r)) and r.power or 0
        return isSecRestricted(client, S, "power") and makeSecret(v) or v
    end)
    def("UnitPowerMax", function(before, u, kind)
        local r = unitRec(u)
        if not r then return 0 end
        if kind == nil or kind == powerOf(r) then return r.maxPower end
        return 0
    end)
    onUnit("UnitPowerPercent", function(r) return r.maxPower > 0 and r.power / r.maxPower or 0 end, 0)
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
    for path, flag in pairs({ UnitIsBossMob = "boss", UnitIsBattlePetCompanion = "battlePetCompanion",
        UnitIsWildBattlePet = "wildBattlePet", UnitIsMercenary = "mercenary", UnitIsLieutenant = "lieutenant", UnitIsPVPSanctuary = "sanctuary",
        UnitHasVehiclePlayerFrameUI = "vehicle", UnitHasLFGDeserter = "deserter", UnitHasLFGRandomCooldown = "randomCooldown" }) do
        onUnit(path, function(r) return r[flag] and true or false end, false)
    end
    -- UnitIsBattlePet answers one nil for a unit that is no battle pet (measured: CTProbe v16, Era 1.15.9, gap U5), true for one the state marks.
    onUnit("UnitIsBattlePet", function(r) return r.battlePet and true or nil end)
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
    -- (unmeasured, chosen; matches UnitNameUnmodified gap U7): Forever returns the normalized realm for the player; Era returns nil.
    def("UnitName", function(before, u)
        local r = unitRec(u)
        if not r then return nil end
        if lower(u) == "player" then
            if client == "forever" then return r.name, r.realm or "Realm" end
            return r.name, nil
        end
        return r.name, r.realm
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
        -- Measured (CTProbe gaps, Era 1.15.9.71313 and Forever 1.60.1.71309, gap I3): away from a repair vendor one value; at one, two, and the second is true only when something costs money.
        if not (S.merchant and S.merchant.canRepair) then return cost end
        return cost, cost > 0
    end

    -- ===== bags, bank =====
    -- Measured (CTProbe gap I7, Era 1.15.9.71313 and Forever 1.60.1.71309, #412): bank container (-1) holds 24 slots on Era and 32 on Forever.
    local function bankSlots()
        return client == "forever" and 32 or (rawget(_G, "NUM_BANKGENERIC_SLOTS") or 24)
    end
    if rawget(_G, "BANK_CONTAINER") == nil then _G.BANK_CONTAINER = -1 end
    local function bagOf(bag) return S.bags[tonumber(bag)] end
    local function slotItem(bag, slot) local b = bagOf(bag); return b and b.slots[tonumber(slot)] end
    local function bagSize(bag)
        local b = bagOf(bag)
        if b then return b.size end
        if tonumber(bag) == -1 then return bankSlots() end
        return 0
    end
    local function free(bag)
        local b = bagOf(bag)
        if not b then
            if tonumber(bag) == -1 then return bankSlots(), 0 end
            return 0, 0
        end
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
    -- Measured (CTProbe v19, Era 1.15.9 and Forever 1.60.1, gap S1): the table form answers nothing for an id the game does not have, and an item id
    -- it does not have answers 0, 0, 0. An id past the game's data (more than 9999999, such as the probe's 999999999) stands for such an id here.
    local function pastData(k) return type(k) == "number" and k > 9999999 end
    d.GetSpellCooldown = function(s) local k = spellKey(s); if k == nil then return end; return cdOf("spells", k) end
    d["C_Spell.GetSpellCooldown"] = function(s)
        local k = spellKey(s); if k == nil or pastData(k) then return end
        local a, b, c, m = cdOf("spells", k)
        return { startTime = a, duration = b, isEnabled = c == 1, modRate = m }
    end
    d.GetItemCooldown = function(i) if i == nil then return end; local a, b = cdOf("items", tonumber(i)); return a, b, pastData(tonumber(i)) and 0 or 1 end
    d["C_Item.GetItemCooldown"] = d.GetItemCooldown
    d["C_Container.GetItemCooldown"] = d.GetItemCooldown
    -- An empty action slot is not enabled: 0, 0, false, 1 (measured, CTProbe v19, Era 1.15.9 and Forever 1.60.1, gap S1).
    d.GetActionCooldown = function(slot)
        if slot == nil then return end
        local n = tonumber(slot)
        if not S.actionbars[n] and not (S.cooldowns.actions and S.cooldowns.actions[n]) then return 0, 0, false, 1 end
        return cdOf("actions", n)
    end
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
            nameplateShowPersonal = a.nameplateShowPersonal and true or false, points = a.points or {}, timeMod = a.timeMod or 1,
            -- Measured (CTProbe v19, Era 1.15.9 and Forever 1.60.1, gap U10): these five booleans are in the table; charges and maxCharges are not.
            canActivePlayerDispel = false, hideOnPartyFrames = false, isDPSRoleAura = false, isHealerRoleAura = false, isTankRoleAura = false }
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

    -- ===== tooltip lines of gear, bag items and auras (gap T3) =====
    -- GameTooltip:SetInventoryItem, SetBagItem, SetUnitAura, SetUnitBuff and SetUnitDebuff show the item's or aura's lines (TOOLTIP9 in
    -- tests/harness.lua asks st.frames.charTooltip). Measured (CTProbe v19, Era 1.15.9.71313 and Forever 1.60.1.71309, gap T3): the name is the
    -- first line, white for a common item and the quality colour above it (green for an uncommon one), an aura name is gold (1, 0.82, 0 on Era,
    -- 1, 0.824, 0 on Forever) and every other line is white (an aura's own "Spell ID" and time lines are gold; a "Use:" line is green).
    -- Chosen, not measured (gap T3): the lines after the name are the test's own data (item or aura field tooltip = { "text", { left =, right =, color =,
    -- rightColor = } }), and an item or aura with no tooltip field shows its name alone. Forever shows an aura's dispel type at the right of the name.
    local QRGB = { [0] = { 0.616, 0.616, 0.616 }, [1] = { 1, 1, 1 }, [2] = { 0.118, 1, 0 }, [3] = { 0, 0.439, 0.867 }, [4] = { 0.639, 0.208, 0.933 },
        [5] = { 1, 0.502, 0 }, [6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 }, [8] = { 0, 0.8, 1 } }
    local function tipLines(first, extra)
        local out = { first }
        for _, l in ipairs(extra or {}) do
            local t = type(l) == "table" and l or { left = l }
            out[#out + 1] = { left = t.left, right = t.right, color = t.color or { 1, 1, 1 }, rightColor = t.right ~= nil and (t.rightColor or { 1, 1, 1 }) or nil }
        end
        return out
    end
    local function itemTip(it)
        if not it then return nil end
        return tipLines({ left = it.name, color = QRGB[it.quality] or QRGB[1] }, it.tooltip)
    end
    local function auraTip(a)
        if not a then return nil end
        local gold = { 1, client == "forever" and 0.824 or 0.82, 0 }
        local first = { left = a.name, color = gold }
        if client == "forever" and a.dispelName then first.right, first.rightColor = a.dispelName, gold end
        return tipLines(first, a.tooltip)
    end
    -- kind "inventory" (unit, slot), "bag" (bag, slot) or "aura" (unit, index, filter, whenNone); nil is no such thing.
    if st.frames then
        st.frames.charTooltip = function(kind, a, b, c, whenNone)
            if kind == "inventory" then return itemTip(worn(a, b)) end
            if kind == "bag" then return itemTip(slotItem(a, b)) end
            if kind == "aura" then return auraTip(pick(a, tonumber(b), c, whenNone)) end
        end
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
            -- The General tab has the icon 132219 on Era 1.15.9 and 136830 on Forever 1.60.1 (measured, CTProbe v19, gap S2).
            tabs[ti] = { name = tab.name or ("Tab " .. ti), texture = tab.texture or (tab.name == "General" and (client == "forever" and 136830 or 132219)) or QM, offset = off, n = #flat - off }
        end
        return flat, tabs
    end
    local function knows(id)
        if S.known[id] then return true end
        for _, s in ipairs((book())) do if s.id == id then return true end end
        return false
    end
    d.GetNumSpellTabs = function() local _, t = book(); return #t end
    -- Eight returns: name, texture, offset, numSpells, isGuild false, offSpecID 0, shouldHide false and a nil (measured, Era 1.15.9, CTProbe v19, gap S2).
    d.GetSpellTabInfo = function(i) local _, t = book(); t = t[i]; if t then return t.name, t.texture, t.offset, t.n, false, 0, false, nil end end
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
    -- Measured (Era 1.15.9.71313 and Forever 1.60.1.71309, gap M15): a character in no guild gets two values, 0 and 0, not three.
    d.GetNumGuildMembers = function()
        if not S.guild then return 0, 0 end
        local n = 0; for _, m in ipairs(members()) do if m.online then n = n + 1 end end; return #members(), n, n
    end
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
        if before then return before(id) end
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
    d.GetCursorPosition = function() local c = S.cursor; local pos = c and c.position or (S.input and S.input.pointer) or S.pointer; if pos then return pos[1], pos[2] end; return 960, 540 end

    -- ===== loot window, trainer, inspect, platform, movement =====
    local function lootSlots() return S.loot or {} end
    local function lootAt(slot) local x = lootSlots()[slot]; if x and x.looted then return nil end; return x end -- a taken slot stays empty
    d.GetNumLootItems = function() return #lootSlots() end
    d.LootSlotHasItem = function(slot) local x = lootAt(slot); return x ~= nil and not x.money and true or false end
    d.GetLootSlotInfo = function(slot)
        local x = lootAt(slot)
        if not x then return nil end
        if x.money then return x.texture or QM, "Money", x.money, 0, 1, false end
        local it = itemOf(x)
        -- Measured (CTProbe gap I9, Era 1.15.9.71313 and Forever 1.60.1.71309): icon, name, quantity, nil (currencyID), quality, locked, isQuestItem false, then nil, nil;
        -- Forever answers a tenth value, false.
        if client == "era" then return it.texture, it.name, it.count, nil, it.quality, it.locked and true or false, false, nil, nil end
        return it.texture, it.name, it.count, nil, it.quality, it.locked and true or false, false, nil, nil, false
    end
    d.GetLootSlotLink = function(slot) local x = lootAt(slot); return x and not x.money and itemOf(x).link or nil end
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

    -- ===== screen, location, input, markers (feat/bar-defaults) =====
    -- The screen is the machine's display: the census's GxWindowedResolution CVar ("1920x1080"), or the area's width and height; "auto"
    -- (what the census measured) leaves the fake client's own 1920x1080. The UI scale is the uiScale CVar when useUiScale is 1, else
    -- the automatic scale 768 / height (wiki: UI scaling; Blizzard_APIDocumentationGenerated ScreenDocumentation GetDefaultScale), so
    -- GetScreenHeight is 768 / scale (wiki: API GetScreenHeight: the height at UIParent scale) and the width keeps the aspect ratio.
    local function cvarValue(name)
        local f = rawget(_G, "GetCVar")
        if type(f) ~= "function" then return nil end
        local ok, v = pcall(f, name)
        if ok then return v end
    end
    local function physical()
        local s = S.screen or {}
        if s.width and s.height then return s.width, s.height end
        for _, name in ipairs({ "gxWindowedResolution", "gxFullscreenResolution" }) do
            local w, h = tostring(cvarValue(name)):match("^(%d+)x(%d+)$")
            if w then return tonumber(w), tonumber(h) end
        end
        return 1920, 1080
    end
    local function uiScale()
        local s = S.screen or {}
        if s.uiScale then return s.uiScale end
        local use, scale = cvarValue("useUiScale"), tonumber(cvarValue("uiScale"))
        if use == "1" and scale and scale > 0 then return scale end
        local _, h = physical()
        return 768 / h
    end
    d.GetPhysicalScreenSize = function() return physical() end
    d.GetScreenHeight = function() return 768 / uiScale() end
    d.GetScreenWidth = function() local w, h = physical(); return 768 / uiScale() * w / h end
    def("GetFramerate", function(before) local s = S.screen; if s and s.framerate then return s.framerate end; if before then return before() end end)

    -- The character's place: where the map says it is. A map id names the zone through the map tree (C_Map.GetMapInfo), so the zone
    -- texts follow it unless the state gives them. x and y are the position on that map (0 to 1, y down); the world position comes
    -- from the map's rectangle (C_Map.GetWorldPosFromMapPos) and goes back to any other map of the same instance.
    local function loc() return S.location or {} end
    local function vec(x, y)
        local mk = rawget(_G, "CreateVector2D")
        if type(mk) == "function" then return mk(x, y) end
        return { x = x, y = y, GetXY = function(self) return self.x, self.y end }
    end
    local function xyOf(v) if type(v.GetXY) == "function" then return v:GetXY() end; return v.x, v.y end
    local function cmap() local m = rawget(_G, "C_Map"); return type(m) == "table" and m or nil end
    local function mapName(id) local m = cmap(); local info = m and m.GetMapInfo and m.GetMapInfo(id); return info and info.name end
    local function zoneText(before)
        local l = loc()
        if l.zone then return l.zone end
        local n = l.mapID and mapName(l.mapID)
        if n then return n end
        if before then return before() end
    end
    def("GetZoneText", function(before) return zoneText(before) end)
    def("GetRealZoneText", function(before) return zoneText(before) end)
    def("GetSubZoneText", function(before) local l = loc(); if l.subzone ~= nil then return l.subzone end; if before then return before() end end)
    def("GetMinimapZoneText", function(before)
        local l = loc()
        if l.minimapZone then return l.minimapZone end
        if l.subzone and l.subzone ~= "" then return l.subzone end
        return zoneText(before)
    end)
    def("C_Map.GetBestMapForUnit", function(before, u)
        if lower(u) == "player" and loc().mapID then return loc().mapID end
        if before then return before(u) end
    end)
    local function worldPos() -- instance, x, y of the character, or nil without a located map
        local l, m = loc(), cmap()
        if not (l.mapID and m and m.GetWorldPosFromMapPos) then return nil end
        local inst, v = m.GetWorldPosFromMapPos(l.mapID, vec(l.x or 0.5, l.y or 0.5))
        if not v then return nil end
        local x, y = xyOf(v)
        return inst, x, y
    end
    def("UnitPosition", function(before, u)
        if lower(u) == "player" then
            local inst, x, y = worldPos()
            if inst ~= nil then return x, y, 0, inst end
        end
        if before then return before(u) end
    end)
    def("C_Map.GetPlayerMapPosition", function(before, map, u)
        local l, m = loc(), cmap()
        if lower(u) ~= "player" or not l.mapID then if before then return before(map, u) end end
        if map == l.mapID then return vec(l.x or 0.5, l.y or 0.5) end
        local inst, wx, wy = worldPos()
        if inst == nil or not m.GetWorldPosFromMapPos then return nil end
        -- the map's size is the distance between its top left (0, 0) and its bottom right (1, 1) corner in the world
        local oinst, o = m.GetWorldPosFromMapPos(map, vec(0, 0))
        local _, far = m.GetWorldPosFromMapPos(map, vec(1, 1))
        if oinst ~= inst or not o or not far then return nil end
        local ox, oy = xyOf(o)
        local fx, fy = xyOf(far)
        local w, h = oy - fy, ox - fx
        if w == 0 or h == 0 then return nil end
        local px, py = (oy - wy) / w, (ox - wx) / h
        if px < 0 or px > 1 or py < 0 or py > 1 then return nil end
        return vec(px, py)
    end)
    def("GetPlayerFacing", function(before) local f = loc().facing; if f ~= nil then return f end; if before then return before() end end)
    def("UnitOnTaxi", function(before, u)
        if lower(u) == "player" then return loc().taxi and true or false end
        if before then return before(u) end
    end)

    -- Experience (wiki: API UnitXP, UnitXPMax): the player's xp and xpMax; the level costs level * 1000 points without xpMax, except level 10,
    -- which costs 7600 (measured, Era 1.15.9 and Forever 1.60.1, CTProbe v19; gap U3: the other levels are chosen).
    local XP_MEASURED = { [10] = 7600 }
    def("UnitXP", function(before, u) if lower(u) == "player" and S.player.xp then return S.player.xp end; if before then return before(u) end end)
    def("UnitXPMax", function(before, u)
        if lower(u) == "player" then
            if S.player.xpMax then return S.player.xpMax end
            if S.player.level then return XP_MEASURED[S.player.level] or S.player.level * 1000 end
        end
        if before then return before(u) end
    end)
    def("GetMaxPlayerLevel", function(before) return S.player.maxLevel or (before and before()) end)
    -- The season (wiki: API C_Seasons.GetActiveSeason, Enum.SeasonID): the player's season, a number or a name of the census's enum.
    def("C_Seasons.GetActiveSeason", function(before)
        local s = S.player.season
        if type(s) == "string" then
            local e = rawget(_G, "Enum")
            s = type(e) == "table" and type(e.SeasonID) == "table" and e.SeasonID[s] or nil
        end
        if s ~= nil then return s end
        if before then return before() end
    end)
    -- Attributes and defense (wiki: API UnitStat, UnitDefense): the stats area's attributes ([statID] = value) and defense.
    def("UnitStat", function(before, u, id)
        local a = S.stats and S.stats.attributes
        local v = lower(u) == "player" and a and a[tonumber(id)]
        if v then return v, v, 0, 0 end
        if before then return before(u, id) end
    end)
    def("UnitDefense", function(before, u)
        local v = lower(u) == "player" and S.stats and S.stats.defense
        if v then return v[1] or v, v[2] or 0 end
        if before then return before(u) end
    end)
    onUnit("UnitGetIncomingHeals", function(r) return r.incomingHeal or 0 end)
    -- Range (wiki: API C_Spell.IsSpellInRange, C_Item.IsItemInRange): a unit's inRange flag; without one the range is unknown (nil).
    local function inRange(before, _, unit, ...)
        local r = unitRec(unit or "target")
        if r and r.inRange ~= nil then return r.inRange and true or false end
        if before then return before(_, unit, ...) end
    end
    def("C_Spell.IsSpellInRange", inRange)
    def("C_Item.IsItemInRange", inRange)
    -- Charges (wiki: API C_Spell.GetSpellCharges): cooldowns.spells[id].charges = { current =, max =, start =, duration = }.
    def("C_Spell.GetSpellCharges", function(before, s)
        local k = spellKey(s)
        local c = k ~= nil and S.cooldowns.spells and S.cooldowns.spells[k] and S.cooldowns.spells[k].charges
        if c then return { currentCharges = c.current or 0, maxCharges = c.max or 1, cooldownStartTime = c.start or 0, cooldownDuration = c.duration or 0, chargeModRate = 1 } end
        if before then return before(s) end
    end)
    -- Item data by id (wiki: API C_Item.GetItemIconByID, GetItemNameByID, GetItemQualityByID): an item the character wears or holds
    -- is known with the name, icon and quality its record has; so is an item of the harvest.
    local function knownItem(id)
        if type(id) ~= "number" then return nil end
        for _, it in pairs(S.equipment) do if it.id == id then return it end end
        for _, b in pairs(S.bags) do for _, it in pairs(b.slots or {}) do if it.id == id then return it end end end
        if items[id] then return itemOf(id) end
    end
    def("C_Item.GetItemIconByID", function(before, id) local it = knownItem(id); if it then return it.texture end; if before then return before(id) end end)
    def("C_Item.GetItemIcon", function(before, id)
        if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) or tonumber(id) end
        local it = knownItem(id)
        if it then return it.texture end
        if before then return before(id) end
    end)
    def("C_Item.GetItemNameByID", function(before, id) local it = knownItem(id); if it then return it.name end; if before then return before(id) end end)
    def("C_Item.GetItemQualityByID", function(before, id) local it = knownItem(id); if it then return it.quality end; if before then return before(id) end end)
    -- The completed quests fill the table a caller passes (wiki: API GetQuestsCompleted).
    d.GetQuestsCompleted = function(t)
        t = type(t) == "table" and t or {}
        for id in pairs(S.quests.completed or {}) do t[id] = true end
        return t
    end

    -- Raid target markers (wiki: API GetRaidTargetIndex, SetRaidTarget): ONE store, the markers area, a unit token to a symbol 1 to 8.
    -- A symbol sits on one unit and a unit carries one symbol; two tokens for the same unit (target and focus on one GUID) share it.
    local function sameUnit(token, u)
        if same(token, u) then return true end
        local a, b = unitRec(token), unitRec(u)
        return a ~= nil and b ~= nil and a.guid ~= nil and a.guid == b.guid
    end
    def("GetRaidTargetIndex", function(_, u)
        for token, index in pairs(S.markers or {}) do if sameUnit(token, u) then return index end end
        return nil
    end, true)
    d.SetRaidTarget = function(u, index)
        if not unitRec(u) then return end
        index = tonumber(index) or 0
        S.markers = S.markers or {}
        for token, i in pairs(S.markers) do if sameUnit(token, u) or i == index then S.markers[token] = nil end end
        if index > 0 then S.markers[lower(u)] = index end
        if st.fireEvent then st.fireEvent("RAID_TARGET_UPDATE") end
    end

    -- Mouse, keyboard focus and modified clicks (wiki: API IsMouseButtonDown, GetMouseFoci, GetCurrentKeyBoardFocus, IsModifiedClick,
    -- GetModifiedClick, SetModifiedClick, IsMetaKeyDown). input.buttons lists the buttons held; the mouse focus is the topmost frame
    -- under the cursor (input.pointer, in pixels) from the widget model; the keyboard focus is the edit box that holds it. A modified
    -- click action names modifier keys (ALT, CTRL, SHIFT, NONE, with an optional -BUTTONn) and is down when those keys are (st.mods,
    -- ctx.modifier). The default assignments are Blizzard's Bindings XML (below).
    local BUTTONS = { "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5" }
    local function buttonName(b) if type(b) == "number" then return BUTTONS[b] end; return b end
    def("IsMouseButtonDown", function(before, b)
        local held = (S.input or {}).buttons
        if held == nil then if before then return before(b) end; return false end
        if b == nil then return next(held) ~= nil end
        return held[buttonName(b)] == true
    end)
    -- The pointer lives in the input state; the widget model (tests/fake_widgetstate.lua) reads and writes it, so ctx.moveCursor and
    -- ctx.character({ input = { pointer = ... } }) move the one cursor, and its mouse focus answers GetMouseFoci.
    def("GetMouseFoci", function(before)
        local w9 = env.state9
        local f = w9 and w9.mouseFoci and w9.mouseFoci()[1]
        if f then return { f } end
        if before then return before() end
        return {}
    end)
    local w9 = env.state9
    if w9 then
        w9.pointerGet = function() local i = S.input; return i and i.pointer end
        w9.pointerSet = function(px, py)
            if px == nil then if S.input then S.input.pointer = nil end; return end
            S.input = S.input or { buttons = {} }
            S.input.pointer = { px, py }
        end
    end
    def("GetCurrentKeyBoardFocus", function(before)
        local w9 = env.state9
        if w9 and w9.keyboardFocus then return w9.keyboardFocus() end
        if before then return before() end
    end)
    -- ONE modified click store: the bindings area's modifiedClick (a test's value and what SetModifiedClick sets) over the defaults of
    -- Blizzard_FrameXML Bindings_Vanilla.xml (Classic Era) and Bindings_Standard.xml (the other client), <ModifiedClick action= default=>.
    local MODIFIED = { SELFCAST = "ALT", FOCUSCAST = "NONE", AUTOLOOTTOGGLE = "SHIFT", MAILAUTOLOOTTOGGLE = "SHIFT", STICKYCAMERA = "CTRL",
        CHATLINK = "SHIFT-BUTTON1", DRESSUP = "CTRL-BUTTON1", EXPANDITEM = "SHIFT-BUTTON2", SPLITSTACK = "SHIFT", PICKUPACTION = "SHIFT",
        PICKUPITEM = "SHIFT", COMPAREITEMS = "SHIFT", OPENALLBAGS = "SHIFT", QUESTWATCHTOGGLE = "SHIFT", TOKENWATCHTOGGLE = "SHIFT",
        SHOWITEMFLYOUT = "ALT", SHOWMULTICASTFLYOUT = "ALT" }
    if client ~= "era" then MODIFIED.EXPANDTOOLTIP, MODIFIED.MOUSEOVERCAST, MODIFIED.RECIPEWATCHTOGGLE = "SHIFT", "NONE", "SHIFT" end
    d.GetModifiedClick = function(action)
        local key = type(action) == "string" and action:upper() or ""
        local set = S.bindings and S.bindings.modifiedClick
        -- measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap C5): an action the client does not define (SHOWITEMFLASH, SOCKETITEM, a made-up name) answers nothing
        local value = set and set[key] or MODIFIED[key]
        if value == nil then return end
        return value
    end
    d.SetModifiedClick = function(action, key)
        if type(action) ~= "string" or type(key) ~= "string" then return end
        S.bindings = S.bindings or { list = {} }
        S.bindings.modifiedClick = S.bindings.modifiedClick or {}
        S.bindings.modifiedClick[action:upper()] = key:upper()
    end
    local function keyDown(name)
        local m = st.mods or {}
        if name == "SHIFT" then return m.shift == true elseif name == "CTRL" then return m.ctrl == true
        elseif name == "ALT" then return m.alt == true elseif name == "META" then return m.meta == true end
        return false
    end
    d.IsModifiedClick = function(action)
        if action == nil then return keyDown("SHIFT") or keyDown("CTRL") or keyDown("ALT") or keyDown("META") end
        local key = d.GetModifiedClick(action)
        if key == nil or key == "NONE" then return false end
        for part in key:gmatch("[^-]+") do if not part:match("^BUTTON") and not keyDown(part) then return false end end -- SHIFT-BUTTON1: the click is the button
        return true
    end
    d.IsMetaKeyDown = function() return keyDown("META") end

    -- ===== feat/bar-api: API answers that read the state (casting, cursor, stats, quest dialog, ...) =====
    -- Each function below answers from st.character (the areas casting, questgiver, craft, lootRolls, pvp, bindings, channels, bnet, mirror,
    -- macros and the player/stats/pet fields), from the census (class names, global strings) or from a rule Blizzard's source or the wiki gives.
    -- The signatures cite the wiki (API <name>). A value no state, census or rule gives stays nil: the test sets it with ctx.character.
    st.serverQueue = st.serverQueue or {}
    function st.settleServer()
        local ran = 0
        while #st.serverQueue > 0 do
            local fn = table.remove(st.serverQueue, 1)
            ran = ran + 1
            fn()
        end
        return ran
    end
    local function runOrQueue(fn)
        if st.delayedServer then
            st.serverQueue[#st.serverQueue + 1] = fn
        else
            fn()
        end
    end
    local function fire(name, ...)
        if st.fireEvent then
            local ok, err = st.fireEvent(name, ...)
            if ok == nil and err ~= nil then
                local h = rawget(_G, "geterrorhandler")
                if type(h) == "function" then pcall(h(), err) end
            end
        end
    end
    local function P() return S.player end
    -- unit flags a test sets on the unit (ctx.character target = { name =, tapDenied = true })
    for path, key in pairs({ UnitIsTapDenied = "tapDenied", UnitIsFeignDeath = "feignDeath", UnitIsCharmed = "charmed", UnitIsPVPFreeForAll = "ffa",
        UnitIsDND = "dnd", UnitIsOtherPlayersPet = "otherPlayersPet", UnitIsGameObject = "gameObject", UnitIsQuestBoss = "questBoss", UnitInPartyIsAI = "ai",
        UnitHasIncomingResurrection = "incomingRes", UnitInVehicle = "vehicle", UnitUsingVehicle = "vehicle", UnitHasVehicleUI = "vehicle",
        UnitHasEffectivelyTankAura = "tankAura", UnitHasRelicSlot = "relicSlot", UnitNameplateShowsWidgetsOnly = "widgetsOnly" }) do
        onUnit(path, function(r) return r[key] and true or false end, false)
    end
    onUnit("UnitInPhase", function(r) return not r.outOfPhase end, false)
    onUnit("UnitIsSameServer", function(r) return r.otherRealm ~= true end, false)
    d.UnitPlayerOrPetInRaid = function(u) return S.group ~= nil and S.group.type == "raid" and entryOf(u) ~= nil end
    onUnit("UnitPVPName", function(r) return r.pvpName or r.name end)
    onUnit("UnitCreatureFamily", function(r) if r.family then return r.family, r.familyID end end)
    onUnit("UnitHonor", function(r) return r.honor or 0 end, 0)
    onUnit("UnitHonorMax", function(r) return r.honorMax or 0 end, 0)
    onUnit("UnitHonorLevel", function(r) return r.honorLevel or 0 end, 0)
    onUnit("UnitPVPRank", function(r) return r.pvpRank or 0 end, 0)
    onUnit("UnitPowerBarID", function(r) return r.powerBarID or 0 end, 0)
    onUnit("UnitHealthMissing", function(r) return r.maxHealth - (r.dead and 0 or r.health) end, 0)
    d.UnitPowerMissing = function(u, kind)
        local r = unitRec(u)
        if not r or not (kind == nil or kind == powerOf(r)) then return 0 end
        return r.maxPower - r.power
    end
    onUnit("UnitGetTotalAbsorbs", function(r) return r.absorb or 0 end, 0)
    onUnit("UnitGetTotalHealAbsorbs", function(r) return r.healAbsorb or 0 end, 0)
    onUnit("UnitStagger", function(r) return r.stagger end)
    onUnit("GetReadyCheckStatus", function(r) return r.readyCheck end)
    -- Range (wiki: API UnitInRange: inRange, checkedRange; a unit outside the player's group is not checked), interact distance (wiki: API
    -- CheckInteractDistance: 1 inspect 28 yd, 2 trade 11.11, 3 duel 9.9, 4 follow 28) and the squared distance (wiki: API UnitDistanceSquared).
    d.UnitInRange = function(u)
        local r, k = unitRec(u)
        if k == "player" then return true, true end
        if r and entryOf(u) then return not r.outOfRange, true end
        return false, false
    end
    local INTERACT = { [1] = 28, [2] = 11.11, [3] = 9.9, [4] = 28 }
    d.CheckInteractDistance = function(u, index)
        local r = unitRec(u)
        local yd = INTERACT[tonumber(index) or 0]
        if not r or not yd then return false end
        return (r.distance or 0) <= yd
    end
    d.UnitDistanceSquared = function(u)
        local r = unitRec(u)
        if not r then return 0, false end
        local yd = r.distance or 0
        return yd * yd, true
    end
    -- Threat (wiki: API UnitDetailedThreatSituation: isTanking, status, scaledPercentage, rawPercentage, threatValue; nil when the unit has no threat)
    d.UnitDetailedThreatSituation = function(u)
        local r = unitRec(u)
        local t = r and r.threatDetail
        if not t then return nil end
        return t.tanking and true or false, t.status or 0, t.scaledPct or 0, t.rawPct or 0, t.value or 0
    end
    local THREAT = { [0] = { 0.69, 0.69, 0.69 }, { 1, 1, 0.47 }, { 1, 0.6, 0 }, { 1, 0, 0 } } -- wiki: API GetThreatStatusColor
    d.GetThreatStatusColor = function(status) local c = THREAT[tonumber(status) or -1]; if c then return c[1], c[2], c[3] end end
    -- Group assignments and roles (wiki: API GetPartyAssignment, UnitSetRole, InitiateRolePoll)
    d.GetPartyAssignment = function(assignment, u)
        local key = ({ MAINTANK = "mainTank", MAINASSIST = "mainAssist" })[tostring(assignment):upper()]
        local e = key and entryOf(u or "player")
        if not e then return false end
        return (e.rec[key] or (e.isPlayer and S.group.player and S.group.player[key])) and true or false
    end
    d.UnitSetRole = function(u, role)
        local r, k = unitRec(u)
        if not r then return false end
        if k == "player" then S.player.role = role else r.role = role end
        fire("PLAYER_ROLES_ASSIGNED")
        return true
    end
    d.InitiateRolePoll = function() if S.group then fire("ROLE_POLL_BEGIN", (BASE_NAME or function() return "Tester" end)("player")) end end
    d.TargetUnit = function(u)
        local r = unitRec(u)
        if r and S.target ~= r then S.target = r; fire("PLAYER_TARGET_CHANGED") end
    end
    -- The unit with a GUID, from the units the state holds (the player, target, focus, mouseover, pet, party and raid)
    local function byGuid(g)
        if type(g) ~= "string" then return nil end
        local list = { "player", "target", "focus", "mouseover", "pet", "targettarget" }
        for i = 1, 4 do list[#list + 1] = "party" .. i end
        for i = 1, 40 do list[#list + 1] = "raid" .. i end
        for _, t in ipairs(list) do local r = unitRec(t); if r and r.guid == g then return r, t end end
    end
    -- wiki: API GetPlayerInfoByGUID: localizedClass, englishClass, localizedRace, englishRace, sex, name, realm (nothing for a creature)
    d.GetPlayerInfoByGUID = function(g)
        local r, t = byGuid(g)
        if not r or not r.player then return nil end
        local file = r.class or "WARRIOR"
        local raceName, raceFile = r.raceName or r.race, r.race
        if t == "player" and not raceFile then
            local ur = rawget(_G, "UnitRace")
            if type(ur) == "function" then raceName, raceFile = ur("player") end
        end
        return classLocal(file), file, raceName, raceFile, r.sex or 2, r.name, r.realm or ""
    end
    d.UnitNameFromGUID = function(g) local r = byGuid(g); if r then return r.name, r.realm or "" end end

    -- ===== casts and channels: ONE cast model =====
    -- The casting area ([unit] = { name, spellID, duration, elapsed, channel, notInterruptible, empower = { stages, hold }, targetName,
    -- targetClass }) holds each unit's cast. A unit's own cast field (ctx.character({ target = { cast = {...} } }) or the player area's
    -- cast) is an alias of it; the casting area wins when both name a unit. Stages and hold (seconds) come from empower or from the cast
    -- (stages, hold). A cast runs from its start time for its duration on the virtual clock; after that the unit casts nothing.
    -- wiki: API UnitCastingInfo: name, text, texture, startTimeMs, endTimeMs, isTradeSkill, castID, notInterruptible, spellID (Mainline
    -- adds castBarID, delayTimeMs); API UnitChannelInfo: name, text, texture, startTimeMs, endTimeMs, isTradeSkill, notInterruptible,
    -- spellID, isEmpowered, numEmpowerStages, castBarID. The times are game time in milliseconds (GetTime() * 1000).
    local function castStages(c) return c.stages or (c.empower and c.empower.stages) end
    local function castHold(c) return c.hold or (c.empower and c.empower.hold) or 0 end
    local function castingNow(u)
        local k = lower(u)
        local c = k and S.casting and S.casting[k]
        if not c then local r = k and unitRec(u); c = r and r.cast end
        if not c or now() >= c.startTime + c.duration then return nil end
        return c
    end
    local function castOf(u, channel)
        local c = castingNow(u)
        if c and (c.channel and true or false) == channel then return c end
    end
    local function castTimes(c) return math.floor(c.startTime * 1000 + 0.5), math.floor((c.startTime + c.duration) * 1000 + 0.5) end
    d.UnitCastingInfo = function(u)
        local c = castOf(u, false)
        if not c then return nil end
        local a, b = castTimes(c)
        return c.name, c.text or c.name, c.texture or QM, a, b, (c.tradeskill or c.tradeSkill) and true or false,
            c.castID or ("Cast-3-0-0-0-%d-0000000000"):format(c.spellID or 0), c.notInterruptible and true or false, c.spellID or 0, c.castBarID, c.delay or 0
    end
    d.UnitChannelInfo = function(u)
        local c = castOf(u, true)
        if not c then return nil end
        local a, b = castTimes(c)
        local n = castStages(c) and #castStages(c) or 0
        return c.name, c.text or c.name, c.texture or QM, a, b, (c.tradeskill or c.tradeSkill) and true or false, c.notInterruptible and true or false,
            c.spellID or 0, n > 0, n, c.castBarID
    end
    -- wiki: API GetUnitEmpowerStageDuration (stage 0 based, milliseconds) and GetUnitEmpowerHoldAtMaxTime (milliseconds)
    d.GetUnitEmpowerStageDuration = function(u, stage)
        local c = castingNow(u)
        local sec = c and castStages(c) and castStages(c)[(tonumber(stage) or 0) + 1]
        return sec and math.floor(sec * 1000 + 0.5) or 0
    end
    d.GetUnitEmpowerHoldAtMaxTime = function(u)
        local c = castingNow(u)
        return c and castStages(c) and math.floor(castHold(c) * 1000 + 0.5) or 0
    end
    d.UnitSpellTargetName = function(u) local c = castingNow(u); return c and c.targetName end
    d.UnitSpellTargetClass = function(u) local c = castingNow(u); return c and c.targetClass end

    -- ===== the cursor (wiki: API ClearCursor, CursorHasItem, ResetCursor, SetCursor, DeleteCursorItem, PickupAction, PlaceAction, PickupSpell,
    -- PickupSpellBookItem, PickupMacro, PickupPetAction, PutItemInBag, PutItemInBackpack) =====
    local function setCursor(c)
        S.cursor = c
        fire("CURSOR_CHANGED")
    end
    d.ClearCursor = function() if S.cursor then setCursor(nil) end end
    d.CursorHasItem = function() return S.cursor ~= nil and S.cursor.type == "item" end
    d.DeleteCursorItem = function()
        local c = S.cursor
        if c and c.type == "item" then
            local srcBag = c.from and c.from.bag or c.bag
            local srcSlot = c.from and c.from.slot or c.slot
            runOrQueue(function()
                if srcBag ~= nil and srcSlot ~= nil then
                    local b = bagOf(srcBag)
                    if b and b.slots then b.slots[srcSlot] = nil end
                    fire("BAG_UPDATE", tonumber(srcBag))
                    fire("BAG_UPDATE_DELAYED")
                end
                setCursor(nil)
            end)
        end
    end
    d.SetCursor = function(name) S.cursorShape = name end
    d.ResetCursor = function() S.cursorShape = nil end
    -- Picking up an action puts what the cursor held into the slot, and what the slot held onto the cursor.
    local function swapAction(slot)
        slot = tonumber(slot)
        if not slot then return end
        local held, there = S.cursor, S.actionbars[slot]
        local nextSlot
        if held and (held.type == "spell" or held.type == "item" or held.type == "macro") then nextSlot = { type = held.type, id = held.id, text = held.text } end
        if not nextSlot and held then return end
        S.actionbars[slot] = nextSlot
        S.cursor = there and { type = there.type, id = there.id, text = there.text } or nil
        fire("ACTIONBAR_SLOT_CHANGED", slot)
        fire("CURSOR_CHANGED")
    end
    d.PickupAction = swapAction
    d.PlaceAction = swapAction
    local function spellFrom(spell)
        if type(spell) == "number" then return spell end
        if type(spell) == "string" then
            local plain = spell:match("^(.-)%(") or spell
            for _, s in ipairs((book())) do if s.name == plain then return s.id end end
            for id, sp in pairs(spells) do if sp.name == plain and S.known[id] then return id end end
        end
    end
    d.PickupSpell = function(spell, bookType)
        local id
        if type(spell) == "number" and bookType ~= nil then local s = (book())[spell]; id = s and s.id else id = spellFrom(spell) end
        if id and knows(id) then setCursor({ type = "spell", id = id, index = 1, bookType = "spell" }) end
    end
    d.PickupSpellBookItem = function(spell, bookType)
        local idx = type(spell) == "number" and spell or nil
        local s = idx and (book())[idx]
        if not s then local id = spellFrom(spell); if id then for i, x in ipairs((book())) do if x.id == id then idx, s = i, x end end end end
        if s then setCursor({ type = "spell", id = s.id, index = idx or 1, bookType = bookType or "spell" }) end
    end
    d.PickupPetAction = function(i) if S.pet and S.pet.actions and S.pet.actions[tonumber(i) or 0] then setCursor({ type = "petaction", id = i }) end end
    -- a bag's first empty slot takes the item the cursor holds
    local function putInBag(bag)
        local c = S.cursor
        local b = c and c.type == "item" and bagOf(bag)
        if not b then return end
        for i = 1, b.size do
            if not b.slots[i] then
                b.slots[i] = itemOf(c.id)
                S.cursor = nil
                fire("BAG_UPDATE", tonumber(bag))
                fire("BAG_UPDATE_DELAYED")
                fire("CURSOR_CHANGED")
                return
            end
        end
    end
    d.PutItemInBackpack = function() putInBag(0) end
    d.PutItemInBag = function(inventoryId) putInBag((tonumber(inventoryId) or 20) - 19) end -- ContainerIDToInventoryID: bag n is inventory id 19 + n

    -- ===== macros (the macros area: { { name =, icon =, body =, character = true } }) =====
    local function macroList(character)
        local out = {}
        for _, m in ipairs(S.macros or {}) do if (m.character and true or false) == character then out[#out + 1] = m end end
        return out
    end
    local function macroAt(i)
        if type(i) == "string" then for _, m in ipairs(S.macros or {}) do if m.name == i then return m end end; return nil end
        i = tonumber(i)
        if not i then return nil end
        if i > 120 then return macroList(true)[i - 120] end -- MAX_ACCOUNT_MACROS = 120 (Blizzard_MacroUI)
        return macroList(false)[i]
    end
    d.GetNumMacros = function() return #macroList(false), #macroList(true) end
    def("GetMacroInfo", function(before, i)
        if S.macros then local m = macroAt(i); if m then return m.name, m.icon or QM, m.body end; return nil end
        if before then return before(i) end
    end, true)
    d.GetMacroSpell = function(i)
        local m = macroAt(i)
        local name = m and m.body and (m.body:match("/cast%s+%b[]%s*([^\n;]+)") or m.body:match("/cast%s+([^\n;]+)"))
        if name then return spellFrom((name:gsub("%s+$", ""))) end
    end
    d.PickupMacro = function(i) local m = macroAt(i); if m then setCursor({ type = "macro", id = tonumber(i) or i, text = m.name }) end end

    -- ===== the player's own conditions (wiki: API IsFlying, IsSwimming, IsMounted, IsStealthed, IsPlayerMoving, GetComboPoints, ...) =====
    for path, key in pairs({ IsFlying = "flying", IsSwimming = "swimming", IsMounted = "mounted", IsStealthed = "stealthed", IsPlayerMoving = "moving",
        IsTrialAccount = "trial", IsXPUserDisabled = "xpDisabled", CanExitVehicle = "vehicle", PlayerVehicleHasComboPoints = "vehicleComboPoints" }) do
        d[path] = function() return S.player[key] and true or false end
    end
    d.VehicleExit = function()
        if S.player.vehicle then S.player.vehicle = nil; fire("UNIT_EXITED_VEHICLE", "player") end
    end
    d.GetComboPoints = function() return S.player.comboPoints or 0 end
    d.PlayerHasToy = function(id) return S.player.toys ~= nil and S.player.toys[id] and true or false end
    d.GetBindLocation = function() return S.player.bindLocation or "" end
    d.GetTrackingTexture = function() return S.player.trackingTexture end
    d.GetNetStats = function() local n = S.player.net or {}; return n.bandwidthIn or 0, n.bandwidthOut or 0, n.latencyHome or 0, n.latencyWorld or 0 end
    d.LoggingCombat = function(flag)
        if flag ~= nil then S.player.loggingCombat = flag and true or false end
        return S.player.loggingCombat and true or false
    end
    d.Screenshot = function() S.screenshots = (S.screenshots or 0) + 1; fire("SCREENSHOT_STARTED"); fire("SCREENSHOT_SUCCEEDED") end
    d.RequestTimePlayed = function()
        local t = S.player.timePlayed or {}
        local total, level = t.total or 0, t.level or 0
        local ct = rawget(_G, "C_Timer")
        if ct and type(ct.After) == "function" then
            ct.After(0, function() fire("TIME_PLAYED_MSG", total, level) end)
        else
            fire("TIME_PLAYED_MSG", total, level)
        end
    end
    d.FlashClientIcon = function() S.player.flashed = true end
    d.GetAddOnMemoryUsage = function(a) local m = S.player.addonMemory or {}; local k = type(a) == "number" and rawget(_G, "GetAddOnInfo") and (rawget(_G, "GetAddOnInfo")(a)) or a; return m[k] or 0 end
    d.GetAddOnCPUUsage = function(a) local m = S.player.addonCPU or {}; local k = type(a) == "number" and rawget(_G, "GetAddOnInfo") and (rawget(_G, "GetAddOnInfo")(a)) or a; return m[k] or 0 end
    d.UpdateAddOnMemoryUsage = function() S.player.memoryUpdates = (S.player.memoryUpdates or 0) + 1 end
    d.UpdateAddOnCPUUsage = function() S.player.cpuUpdates = (S.player.cpuUpdates or 0) + 1 end
    d.MuteSoundFile = function(f) S.player.mutedSounds = S.player.mutedSounds or {}; S.player.mutedSounds[f] = true end
    d.UnmuteSoundFile = function(f) if S.player.mutedSounds then S.player.mutedSounds[f] = nil end end
    d.StopMusic = function() S.player.music = nil end
    d.SetChatColorNameByClass = function(kind, on) S.player.chatColorByClass = S.player.chatColorByClass or {}; S.player.chatColorByClass[kind] = on and true or false end
    d.RepopMe = function()
        if S.player.dead then S.player.dead = false; S.player.ghost = true; fire("PLAYER_ALIVE") end -- Release Spirit fires PLAYER_ALIVE
    end
    d.IsGuildMember = function(g) for _, m in ipairs(members()) do if m.guid == g then return true end end; return false end
    -- fix/final-regress: the number of items the open vendor lists; 0 with no vendor open (wiki: API GetMerchantNumItems). The merchant
    -- area's items list ({ { name =, ... } }) sets it; Ellesmere's merchant skin divides by it at login.
    d.GetMerchantNumItems = function() local m = S.merchant; return m and type(m.items) == "table" and #m.items or 0 end
    d.GetMerchantItemInfo = function(index)
        local m = S.merchant
        local row = m and type(m.items) == "table" and m.items[tonumber(index) or 0]
        if not row then return nil end
        return row.name, row.texture or row.icon or 0, row.price or 0, row.quantity or 1, row.numAvailable or -1, row.isPurchasable ~= false, row.isUsable ~= false, row.extendedCost or false, row.currencyID
    end
    d["C_MerchantFrame.GetItemInfo"] = function(index)
        local m = S.merchant
        local row = m and type(m.items) == "table" and m.items[tonumber(index) or 0]
        if not row then return nil end
        return {
            name = row.name, texture = row.texture or row.icon or 0, price = row.price or 0,
            stackCount = row.quantity or 1, numAvailable = row.numAvailable or -1,
            isPurchasable = row.isPurchasable ~= false, isUsable = row.isUsable ~= false,
            hasExtendedCost = row.extendedCost or false, currencyID = row.currencyID,
        }
    end
    d.BuyMerchantItem = function(index, quantity)
        local m = S.merchant
        local row = m and type(m.items) == "table" and m.items[tonumber(index) or 0]
        if not row then return end
        if row.isPurchasable == false or row.numAvailable == 0 then return end
        local qty = math.max(1, tonumber(quantity) or 1)
        if type(row.numAvailable) == "number" and row.numAvailable > 0 and qty > row.numAvailable then return end
        local bundle = math.max(1, tonumber(row.quantity) or 1)
        local cost = (tonumber(row.price) or 0) * math.ceil(qty / bundle)
        runOrQueue(function()
            if (S.money or 0) < cost then
                fire("UI_ERROR_MESSAGE", 0, "You don't have enough money.")
                return
            end
            for bag = 0, 4 do
                local b = bagOf(bag)
                if b then
                    for slot = 1, b.size do
                        if not b.slots[slot] then
                            local it = itemOf(row.id or row.itemID or 0)
                            it.name = row.name or it.name
                            it.count = qty
                            it.sellPrice = row.sellPrice ~= nil and row.sellPrice or math.floor((tonumber(row.price) or 0) / 4)
                            b.slots[slot] = it
                            S.money = (S.money or 0) - cost
                            if type(row.numAvailable) == "number" and row.numAvailable > 0 then
                                row.numAvailable = row.numAvailable - qty
                            end
                            fire("PLAYER_MONEY")
                            fire("BAG_UPDATE", bag)
                            fire("BAG_UPDATE_DELAYED")
                            return
                        end
                    end
                end
            end
            fire("UI_ERROR_MESSAGE", 0, "Inventory is full.")
        end)
    end
    d.CanMerchantRepair = function() return S.merchant ~= nil and S.merchant.canRepair and true or false end
    d.RepairAllItems = function()
        local cost, can = d.GetRepairAllCost()
        if not can or cost <= 0 or (S.money or 0) < cost then return end
        for _, i in pairs(S.equipment) do if i.maxDurability then i.durability = i.maxDurability end end
        S.money = S.money - cost
        fire("PLAYER_MONEY"); fire("UPDATE_INVENTORY_DURABILITY")
    end
    -- wiki: API GetUnitSpeed: currentSpeed, runSpeed, flightSpeed, swimSpeed (yards per second; the base run speed is 7 and swim 4.722222)
    d.GetUnitSpeed = function(u)
        local r = unitRec(u)
        if not r then return 0, 0, 0, 0 end
        return r.currentSpeed or 0, r.runSpeed or 7, r.flightSpeed or 7, r.swimSpeed or 4.722222
    end

    -- ===== shapeshift forms, runes, totems (the player's forms, runes, totems lists) =====
    -- forms = { { name =, icon =, spellID =, formID =, active = true, castable = true } }; wiki: API GetShapeshiftFormInfo (Classic: icon, name, active, castable, spellID)
    -- ONE set of form fields: forms is the list, or a number (the count only); form (the index, 0 for none) wins over a list's active flag.
    local function forms() local f = S.player.forms; return type(f) == "table" and f or {} end
    d.GetNumShapeshiftForms = function() local f = S.player.forms; if type(f) == "number" then return f end; return #forms() end
    d.GetShapeshiftForm = function()
        if S.player.form ~= nil then return S.player.form end
        for i, f in ipairs(forms()) do if f.active then return i end end
        return 0
    end
    d.GetShapeshiftFormInfo = function(i)
        local f = forms()[tonumber(i) or 0]
        if f then return f.icon or QM, f.name, f.active and true or false, f.castable ~= false, f.spellID end
    end
    d.GetShapeshiftFormID = function() for _, f in ipairs(forms()) do if f.active then return f.formID end end end
    d.GetShapeshiftFormCooldown = function(i)
        local f = forms()[tonumber(i) or 0]
        if not f then return 0, 0, 0 end
        local a, b = cdOf("spells", f.spellID)
        return a, b, 1
    end
    -- runes = { { start =, duration =, ready = true, type = 1 } }; wiki: API GetRuneCooldown: start, duration, runeReady; GetRuneType
    d.GetRuneCooldown = function(i) local r = (S.player.runes or {})[tonumber(i) or 0]; if r then return r.start or 0, r.duration or 0, r.ready ~= false end end
    d.GetRuneType = function(i) local r = (S.player.runes or {})[tonumber(i) or 0]; return r and r.type end
    -- totems = { [slot] = { name =, start =, duration =, icon = } }; wiki: API GetTotemInfo: haveTotem, name, startTime, duration, icon
    d.GetTotemInfo = function(slot)
        local t = (S.player.totems or {})[tonumber(slot) or 0]
        if t then return true, t.name, t.start or 0, t.duration or 0, t.icon or QM end
        return false, "", 0, 0, nil
    end

    -- ===== combat statistics (the stats area and the player's own stats; wiki: API GetSpellCritChance, GetRangedCritChance, GetHaste,
    -- GetExpertise, GetManaRegen, GetCombatRating, UnitArmor, UnitAttackPower, UnitDamage, ...). A value the test did not set is 0. =====
    local function statv(key, arg, default)
        local v = (S.stats or {})[key]
        if type(v) == "table" then v = v[arg]; if v == nil then v = (S.stats[key]).default end end
        if v == nil then return default or 0 end
        return v
    end
    for path, key in pairs({ GetSpellCritChance = "spellCrit", GetSpellBonusDamage = "spellDamage", GetSpellBonusHealing = "spellHealing",
        GetCombatRating = "rating", GetCombatRatingBonus = "ratingBonus", GetSpellHitModifier = "spellHit", GetHitModifier = "hit" }) do
        d[path] = function(arg) return statv(key, arg) end
    end
    for path, key in pairs({ GetRangedCritChance = "rangedCrit", GetHaste = "haste", GetArmorPenetration = "armorPenetration", GetSpellPenetration = "spellPenetration",
        GetShieldBlock = "shieldBlock", GetLifesteal = "lifesteal", GetVersatilityBonus = "versatility", UnitSpellHaste = "spellHaste" }) do
        d[path] = function() return statv(key) end
    end
    -- a list of numbers a stat holds: expertise = { main, off, ranged }
    local function listStat(path, key, n, perUnit)
        d[path] = function(a, b)
            local src = S.stats or {}
            if perUnit then
                local r, k = unitRec(a)
                src = k == "player" and (S.stats or {}) or (r and r.stats) or {}
            end
            local v = src[key]
            if type(v) == "table" and perUnit == "school" then v = v[b] end
            local out = {}
            for i = 1, n do out[i] = type(v) == "table" and v[i] or (i == 1 and type(v) == "number" and v) or 0 end
            return unpack(out, 1, n)
        end
    end
    listStat("GetExpertise", "expertiseList", 3)
    listStat("GetManaRegen", "manaRegen", 2)
    listStat("GetRangedHaste", "rangedHasteList", 2)
    listStat("GetMasteryEffect", "masteryEffect", 2)
    -- UnitArmor answers five values on Era and four on Forever (measured, Era 1.15.9.71313 and Forever 1.60.1.71309, gap M15).
    listStat("UnitArmor", "armorList", client == "forever" and 4 or 5, true)
    listStat("UnitAttackPower", "attackPower", 3, true)
    listStat("UnitRangedAttackPower", "rangedAttackPower", 3, true)
    listStat("UnitAttackSpeed", "attackSpeed", 2, true)
    listStat("UnitRangedDamage", "rangedDamage", 6, true)
    listStat("UnitDamage", "damage", 7, true)
    listStat("UnitAttackBothHands", "attackBothHands", 4, true)
    listStat("UnitRangedAttack", "rangedAttack", 2, true)
    listStat("UnitDefenseSkill", "defenseSkill", 2, true)
    listStat("UnitResistance", "resistance", 4, "school")
    d.GetAverageItemLevel = function()
        local sum = 0
        for slot, i in pairs(S.equipment) do if slot ~= 4 and slot ~= 19 then sum = sum + (i.itemLevel or 0) end end
        local avg = math.floor(sum / 16 * 100 + 0.5) / 100
        return avg, avg
    end

    -- ===== the pet (wiki: API GetPetActionInfo, GetPetActionCooldown, PetHasActionBar, HasPetSpells, GetPetExperience) =====
    -- pet = { name =, actions = { { name =, texture =, isToken =, active =, autoCastAllowed =, autoCastEnabled =, spellID = } }, spells = n, xp =, xpMax = }
    d.GetPetActionInfo = function(i)
        local a = S.pet and S.pet.actions and S.pet.actions[tonumber(i) or 0]
        if a then return a.name, a.texture or QM, a.isToken and true or false, a.active and true or false, a.autoCastAllowed and true or false, a.autoCastEnabled and true or false, a.spellID end
    end
    d.GetPetActionCooldown = function(i) local a, b = cdOf("petactions", tonumber(i) or 0); return a, b, 1 end
    d.PetHasActionBar = function() return S.pet ~= nil and S.pet.actions ~= nil end
    d.HasPetSpells = function() local n = S.pet and S.pet.spells; if n and n > 0 then return n, "PET" end end
    d.GetPetExperience = function() local p = S.pet or {}; return p.xp or 0, p.xpMax or 0 end

    -- ===== spells (wiki: API GetSpellLink, GetSpellSubtext, IsPassiveSpell, IsUsableSpell, IsSpellKnownOrOverridesKnown, GetSpellCharges) =====
    local function bookSpell(spell)
        local id = spellFrom(spell)
        if not id then return nil end
        for _, s in ipairs((book())) do if s.id == id then return s end end
        return spellOf(id)
    end
    d.GetSpellLink = function(spell)
        local s = bookSpell(spell)
        if s then return ("|cff71d5ff|Hspell:%d:0|h[%s]|h|r"):format(s.id, s.name), s.id end
    end
    d.GetSpellSubtext = function(spell) local s = bookSpell(spell); return s and s.rank end
    -- The passive flag a test gave a spell; nil when no state has it (the recorded spell flags answer then, tests/fake_recorded.lua).
    d.IsPassiveSpell = function(spell) local s = bookSpell(spell); if s and s.passive ~= nil then return s.passive and true or false end; return nil end
    d.IsUsableSpell = function(spell)
        local id = spellFrom(spell)
        if not id or not knows(id) then return false, false end
        local s = bookSpell(id)
        return not (s and (s.passive or s.noMana)), s ~= nil and s.noMana and true or false
    end
    d.IsSpellKnownOrOverridesKnown = d.IsSpellKnown
    d.FindSpellBookSlotBySpellID = function(id) return slotFor(id) end
    d.GetSpellCharges = function(spell)
        local id = spellFrom(spell)
        local c = id and S.cooldowns.charges and S.cooldowns.charges[id]
        if c then return c.current or c.max or 1, c.max or 1, c.start or 0, c.duration or 0, 1 end
    end
    d.GetItemIcon = function(id) local n = tonumber(id); if n then return itemOf(n).texture end end

    -- ===== talent groups (wiki: API GetNumTalentGroups, GetActiveTalentGroup; one group unless the state says more) =====
    -- The talent groups (talents.groups, talents.activeGroup) are the spec groups of st.capi (tests/fake_capi.lua), one store: api.set passes them on.
    d.GetPrimaryTalentTree = function()
        local t, best, bestN = trees(), nil, 0
        for i, x in ipairs(t or {}) do local n = spent(x); if n > bestN then best, bestN = i, n end end
        return best
    end

    -- ===== the quest giver (the questgiver area) and the quest log (wiki: API GetNumAvailableQuests, GetNumActiveQuests, GetAvailableTitle,
    -- GetActiveTitle, GetAvailableQuestInfo, SelectAvailableQuest, SelectActiveQuest, AcceptQuest, CompleteQuest, GetQuestReward, ...) =====
    -- questgiver = { available = { { id =, title =, level =, repeatable = true } }, active = { { id =, title =, completable = true } } }
    local function giver() S.questgiver = S.questgiver or { available = {}, active = {} }; return S.questgiver end
    local function listOf(key) return (S.questgiver and S.questgiver[key]) or {} end
    d.GetNumAvailableQuests = function() return #listOf("available") end
    d.GetNumActiveQuests = function() return #listOf("active") end
    d.GetAvailableTitle = function(i) local q = listOf("available")[tonumber(i) or 0]; return q and q.title end
    d.GetActiveTitle = function(i)
        local q = listOf("active")[tonumber(i) or 0]
        return q and q.title
    end
    d.GetAvailableQuestInfo = function(i)
        local q = listOf("available")[tonumber(i) or 0]
        if q then return q.trivial and true or false, q.frequency or 0, q.repeatable and true or false, q.legendary and true or false, q.id end
    end
    d.GetActiveQuestID = function(i) local q = listOf("active")[tonumber(i) or 0]; return q and q.id end
    d.SelectAvailableQuest = function(i)
        local q = listOf("available")[tonumber(i) or 0]
        if q then giver().current = q; fire("QUEST_DETAIL") end
    end
    d.SelectActiveQuest = function(i)
        local q = listOf("active")[tonumber(i) or 0]
        if q then giver().current = q; fire("QUEST_PROGRESS") end
    end
    local function current() return S.questgiver and S.questgiver.current end
    d.GetQuestID = function() local q = current(); return q and q.id or 0 end
    d.IsQuestCompletable = function() local q = current(); return q ~= nil and q.completable ~= false end
    d.GetNumQuestChoices = function() local q = current(); return q and q.choices and #q.choices or 0 end
    -- type "choice", "reward" or "required"; wiki: API GetQuestItemInfo: name, texture, numItems, quality, isUsable, itemID
    local function rewardList(q, kind) return q and ({ choice = q.choices, reward = q.rewards, required = q.required })[tostring(kind)] or {} end
    local function rewardItem(q, kind, i)
        local x = rewardList(q, kind)[tonumber(i) or 0]
        return x and itemOf(x)
    end
    d.GetQuestItemInfo = function(kind, i) local it = rewardItem(current(), kind, i); if it then return it.name, it.texture, it.count, it.quality, true, it.id end end
    d.GetQuestItemLink = function(kind, i) local it = rewardItem(current(), kind, i); return it and it.link end
    d.GetQuestLogItemLink = function(kind, i) local it = rewardItem(logEntry(S.quests.selected or 0), kind, i); return it and it.link end
    d.GetQuestLogRewardXP = function(id)
        local q = logEntry(S.quests.selected or 0)
        if id then local _; _, q = byId(id) end
        return q and q.rewardXP or 0
    end
    d.GetQuestProgressBarPercent = function(id) local _, q = byId(id); return q and q.progress or 0 end
    d.SelectQuestLogEntry = function(i) S.quests.selected = tonumber(i); fire("QUEST_LOG_UPDATE") end
    d.RemoveQuestWatch = function(i) local q = logEntry(tonumber(i) or 0); if q then q.watched = false; fire("QUEST_WATCH_LIST_CHANGED") end end
    d.AcceptQuest = function()
        local q = current()
        local g = S.questgiver
        if not q or not g then return end
        for i, x in ipairs(g.available or {}) do if x == q then table.remove(g.available, i); break end end
        S.quests[#S.quests + 1] = { id = q.id, title = q.title, level = q.level or level, objectives = q.objectives or {}, choices = q.choices, rewards = q.rewards,
            rewardMoney = q.rewardMoney, rewardXP = q.rewardXP }
        g.current = nil
        if client == "era" then fire("QUEST_ACCEPTED", #S.quests, q.id) else fire("QUEST_ACCEPTED", q.id) end
        fire("QUEST_LOG_UPDATE"); fire("QUEST_FINISHED")
    end
    d.CompleteQuest = function() local q = current(); if q and q.completable ~= false then fire("QUEST_COMPLETE") end end
    -- wiki: API GetQuestReward: turns the quest in with the picked reward (needed when the quest offers choices)
    d.GetQuestReward = function(choice)
        local q, g = current(), S.questgiver
        if not q or not g or q.completable == false then return end
        if q.choices and #q.choices > 0 and not choice then return end
        for i, x in ipairs(g.active or {}) do if x == q then table.remove(g.active, i); break end end
        local idx = byId(q.id)
        if idx then table.remove(S.quests, idx) end
        S.quests.completed = S.quests.completed or {}
        if q.id then S.quests.completed[q.id] = true end
        g.current = nil
        if (q.rewardMoney or 0) > 0 then S.money = (S.money or 0) + q.rewardMoney; fire("PLAYER_MONEY") end
        fire("QUEST_TURNED_IN", q.id, q.rewardXP or 0, q.rewardMoney or 0); fire("QUEST_FINISHED"); fire("QUEST_LOG_UPDATE")
    end

    -- ===== loot (wiki: API LootSlot, CloseLoot, GetLootSlotType, GetLootRollItemInfo, GetLootRollItemLink, GetLootRollTimeLeft, RollOnLoot) =====
    d.CloseLoot = function() if S.loot ~= nil then S.loot = nil; fire("LOOT_CLOSED") end end
    -- Loot slot types (Blizzard_LootFrame / wiki: Enum.LootSlotType): 0 none, 1 item, 2 money, 3 currency
    d.GetLootSlotType = function(slot)
        local x = lootAt(slot)
        if not x then return 0 end
        return x.money and 2 or x.currency and 3 or 1
    end
    -- Taking a slot moves its item to the first free bag slot, or adds its money, and the slot stays empty (the other slots keep their numbers).
    d.LootSlot = function(slot)
        local x = lootAt(slot)
        if not x then return end
        if x.money then S.money = (S.money or 0) + x.money; fire("PLAYER_MONEY")
        elseif not x.currency then
            for bag = 0, 4 do
                local b = bagOf(bag)
                if b then
                    local done
                    for i = 1, b.size do if not b.slots[i] then b.slots[i] = itemOf(x); fire("BAG_UPDATE", bag); done = true; break end end
                    if done then break end
                end
            end
        end
        S.loot[slot] = { looted = true }
        fire("LOOT_SLOT_CLEARED", slot)
    end
    local function roll(id) return S.lootRolls and S.lootRolls[tonumber(id) or 0] end
    d.GetLootRollItemInfo = function(id)
        local r = roll(id)
        if not r then return nil end
        local it = itemOf(r.item)
        return it.texture, it.name, it.count, it.quality, r.bop and true or false, r.canNeed ~= false, r.canGreed ~= false, r.canDisenchant and true or false
    end
    d.GetLootRollItemLink = function(id) local r = roll(id); return r and itemOf(r.item).link end
    d.GetLootRollTimeLeft = function(id) local r = roll(id); return r and r.timeLeft or 0 end
    d.RollOnLoot = function(id, kind)
        local r = roll(id)
        if not r then return end
        r.choice = kind
        S.lootRolls[tonumber(id)] = nil
        fire("CANCEL_LOOT_ROLL", id)
    end

    -- ===== crafts and trade skills (the craft area has the shape of tradeskill) =====
    local function crafts() return S.craft and S.craft.recipes or {} end
    d.GetNumCrafts = function() return #crafts() end
    d.GetCraftDisplaySkillLine = function() return S.craft and S.craft.name end
    d.GetCraftInfo = function(i)
        local r = crafts()[tonumber(i) or 0]
        if r then return r.name, r.subName or "", r.header and "header" or (r.difficulty or "optimal"), r.available or 0, r.expanded and true or false, 0, r.requiredLevel or 0 end
    end
    d.GetCraftNumReagents = function(i) local r = crafts()[tonumber(i) or 0]; return r and #(r.reagents or {}) or 0 end
    local function reagent(r, n)
        local g = r and r.reagents and r.reagents[n]
        return g and itemOf(g.id and g or { id = g[1], count = g[2] })
    end
    d.GetCraftReagentInfo = function(i, n)
        local it = reagent(crafts()[tonumber(i) or 0], n)
        if it then return it.name, it.texture, it.count, count(it.id) end
    end
    d.GetCraftReagentItemLink = function(i, n) local it = reagent(crafts()[tonumber(i) or 0], n); return it and it.link end
    d.GetCraftItemLink = function(i) local r = crafts()[tonumber(i) or 0]; return r and r.item and itemOf(r.item).link end
    d.GetTradeSkillItemLink = function(i) local r = recipes()[tonumber(i) or 0]; return r and r.item and itemOf(r.item).link end
    d.GetTradeSkillReagentItemLink = function(i, n) local it = reagent(recipes()[tonumber(i) or 0], n); return it and it.link end
    d.CloseTradeSkill = function() if S.tradeskill.name ~= nil or #recipes() > 0 then S.tradeskill = {}; fire("TRADE_SKILL_CLOSE") end end

    -- ===== battlegrounds and arenas (the pvp area: queues, scores, arena opponents) =====
    -- pvp = { queues = { { status = "queued", mapName =, instanceID =, teamSize =, expires = ms } }, scores = { { name =, killingBlows =, ... } }, arena = { { specID =, gender = } } }
    local function queue(i) return S.pvp and S.pvp.queues and S.pvp.queues[tonumber(i) or 0] end
    d.GetBattlefieldStatus = function(i)
        local q = queue(i)
        if not q then return "none" end
        return q.status or "none", q.mapName or "", q.instanceID or 0, q.minLevel or 0, q.maxLevel or 0, q.teamSize or 0, q.registeredMatch and true or false
    end
    d.GetBattlefieldPortExpiration = function(i) local q = queue(i); return q and q.expires or 0 end
    d.GetNumBattlefieldScores = function() return S.pvp and S.pvp.scores and #S.pvp.scores or 0 end
    d.RequestBattlefieldScoreData = function() fire("UPDATE_BATTLEFIELD_SCORE") end
    d.GetBattlefieldScore = function(i)
        local s = S.pvp and S.pvp.scores and S.pvp.scores[tonumber(i) or 0]
        if s then return s.name, s.killingBlows or 0, s.honorableKills or 0, s.deaths or 0, s.honorGained or 0, s.faction or 0, s.rank or 0, s.race, s.class, s.classToken, s.damageDone or 0, s.healingDone or 0 end
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    end
    d.GetNumArenaOpponentSpecs = function() return S.pvp and S.pvp.arena and #S.pvp.arena or 0 end
    d.GetArenaOpponentSpec = function(i) local a = S.pvp and S.pvp.arena and S.pvp.arena[tonumber(i) or 0]; if a then return a.specID, a.gender or 2 end end

    -- ===== key bindings, modified clicks, chat channels, Battle.net friends, mirror timers (wiki: API GetNumBindings, GetBinding, GetModifiedClick,
    -- GetChannelName, GetChannelList, BNGetNumFriends, GetMirrorTimerInfo) =====
    -- bindings = { list = { { command =, category =, key1 =, key2 = } }, modifiedClick = { AUTOLOOTTOGGLE = "SHIFT" } }
    local function binds() return S.bindings and S.bindings.list or {} end
    -- ONE binding state, S.bindings: the commands the client defines (list, each with up to two keys) and the keys an addon binds or
    -- clears (bound: key -> command, false for a key cleared; order: the keys in the order they were bound; overrides: owner -> key ->
    -- command; saved; set). Every binding call below reads it, so a key bound by SetBinding shows in GetBinding, GetBindingKey,
    -- GetBindingAction, GetBindingFromClick and C_KeyBindings.GetBindingByKey. Keys are upper case, modifiers in the order ALT, CTRL, SHIFT.
    local function bs()
        S.bindings = S.bindings or { list = {} }
        local b = S.bindings
        b.list, b.bound, b.order, b.overrides = b.list or {}, b.bound or {}, b.order or {}, b.overrides or {}
        return b
    end
    local function normKey(key)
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
    local function actionOf(key) -- the command a key runs, nil when none
        local b = bs()
        if b.bound[key] ~= nil then return b.bound[key] or nil end
        for _, e in ipairs(b.list) do
            if normKey(e.key1) == key or normKey(e.key2) == key then return e.command end
        end
    end
    local function keysOf(command) -- the keys of a command: the defined ones that were not rebound, then the bound ones
        local b, keys = bs(), {}
        for _, e in ipairs(b.list) do
            if e.command == command then
                for _, k in ipairs({ e.key1, e.key2 }) do
                    k = normKey(k)
                    if k and b.bound[k] == nil then keys[#keys + 1] = k end
                end
            end
        end
        for _, k in ipairs(b.order) do if b.bound[k] == command then keys[#keys + 1] = k end end
        return keys
    end
    local function setBinding(key, command)
        local b = bs()
        key = normKey(key)
        if not key then return false end
        if b.bound[key] then for i, k in ipairs(b.order) do if k == key then table.remove(b.order, i); break end end end
        if type(command) == "string" and command ~= "" then
            b.bound[key] = command; b.order[#b.order + 1] = key
        else
            b.bound[key] = nil
            if actionOf(key) then b.bound[key] = false end -- a defined key is cleared; an addon's key is gone
        end
        return true
    end
    d.GetNumBindings = function() return #binds() end
    d.GetBinding = function(i)
        local e = binds()[tonumber(i) or 0]
        if e then local k = keysOf(e.command); return e.command, e.category or "", k[1], k[2] end
    end
    def("SetBinding", function(_, key, command) return setBinding(key, command) end, true)
    def("SetBindingClick", function(_, key, name, button)
        if type(name) ~= "string" then return false end
        return setBinding(key, "CLICK " .. name .. ":" .. (button or "LeftButton"))
    end, true)
    def("SetBindingSpell", function(_, key, spell) return setBinding(key, "SPELL " .. tostring(spell)) end, true)
    def("SetBindingItem", function(_, key, item) return setBinding(key, "ITEM " .. tostring(item)) end, true)
    def("SetBindingMacro", function(_, key, macro) return setBinding(key, "MACRO " .. tostring(macro)) end, true)
    def("GetBindingKey", function(_, command) return unpack(keysOf(command)) end, true)
    -- An unbound key answers the empty string (wiki: API GetBindingAction). checkOverride looks at override bindings first.
    local function actionAt(key, checkOverride)
        local b = bs()
        key = normKey(key)
        if checkOverride then
            for _, o in pairs(b.overrides) do if key and o[key] then return o[key] end end
        end
        return key and actionOf(key) or ""
    end
    def("GetBindingAction", function(_, key, checkOverride) return actionAt(key, checkOverride) end, true)
    -- GetBindingFromClick(input) (Blizzard_UIParent): the held modifiers and the mouse button name a key; the answer is the command on it.
    local BUTTON_KEY = { LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3" }
    def("GetBindingFromClick", function(_, input)
        local m, full = st.mods or {}, ""
        if m.alt then full = full .. "ALT-" end
        if m.ctrl then full = full .. "CTRL-" end
        if m.shift then full = full .. "SHIFT-" end
        local button = BUTTON_KEY[input] or (type(input) == "string" and input:match("^Button%d+$") and input:upper())
        return actionAt(button and full .. button or full, true)
    end, true)
    -- C_KeyBindings.GetBindingByKey(action): the first key of the command (documented as returning a binding), the empty string when none.
    def("C_KeyBindings.GetBindingByKey", function(_, command) return keysOf(command)[1] or "" end)
    local function override(owner, key, command)
        key = normKey(key)
        if owner == nil or not key then return end
        local o = bs().overrides
        o[owner] = o[owner] or {}
        o[owner][key] = command
    end
    def("SetOverrideBinding", function(_, owner, _, key, command) override(owner, key, command) end, true)
    def("SetOverrideBindingClick", function(_, owner, _, key, name, button)
        if type(name) == "string" then override(owner, key, "CLICK " .. name .. ":" .. (button or "LeftButton")) end
    end, true)
    def("SetOverrideBindingSpell", function(_, owner, _, key, spell) override(owner, key, "SPELL " .. tostring(spell)) end, true)
    def("SetOverrideBindingItem", function(_, owner, _, key, item) override(owner, key, "ITEM " .. tostring(item)) end, true)
    def("SetOverrideBindingMacro", function(_, owner, _, key, macro) override(owner, key, "MACRO " .. tostring(macro)) end, true)
    def("ClearOverrideBindings", function(_, owner) bs().overrides[owner] = nil end, true)
    -- SaveBindings keeps the current keys; LoadBindings brings them back (none when nothing was saved). 1 is the account set, 2 the character set.
    def("SaveBindings", function(_, set)
        local b = bs()
        if set == 1 or set == 2 then b.set = set end
        b.saved = { bound = copy(b.bound), order = copy(b.order) }
    end, true)
    def("LoadBindings", function(_, set)
        local b = bs()
        if set == 1 or set == 2 then b.set = set end
        b.bound, b.order = copy(b.saved and b.saved.bound or {}), copy(b.saved and b.saved.order or {})
    end, true)
    def("GetCurrentBindingSet", function() return bs().set or 1 end, true)
    -- channels = { { name =, instanceID = } }; the channel number is the index
    d.GetChannelName = function(which)
        for i, c in ipairs(S.channels or {}) do
            if i == which or c.name == which then return i, c.name, c.instanceID or 0 end
        end
        return 0, nil
    end
    d.GetChannelList = function()
        local out = {}
        for i, c in ipairs(S.channels or {}) do out[#out + 1] = i; out[#out + 1] = c.name; out[#out + 1] = c.disabled and true or false end
        return unpack(out)
    end
    -- ===== the Encounter Journal selection (wiki: API EJ_SelectTier, EJ_SelectInstance, EJ_SelectEncounter, EJ_SetDifficulty, EJ_GetCurrentTier) =====
    local function ej() S.ej = S.ej or {}; return S.ej end
    d.EJ_SelectTier = function(t) ej().tier = t; end
    d.EJ_GetCurrentTier = function() return ej().tier or 1 end
    d.EJ_SelectInstance = function(id) ej().instance = id; ej().encounter = nil end
    d.EJ_SelectEncounter = function(id) ej().encounter = id end
    d.EJ_SetDifficulty = function(id) ej().difficulty = id end

    -- Abandoning a quest (wiki: API SetAbandonQuest uses the selected quest log entry, API AbandonQuest removes it)
    d.SetAbandonQuest = function() S.quests.abandon = S.quests.selected end
    d.AbandonQuest = function()
        local i = S.quests.abandon
        if i and S.quests[i] then table.remove(S.quests, i); S.quests.abandon = nil; if S.quests.selected == i then S.quests.selected = nil end; fire("QUEST_LOG_UPDATE") end
    end
    -- weaponEnchants = { main = { expires = ms, charges =, id = }, off = {...} }; wiki: API GetWeaponEnchantInfo: hasMainHandEnchant, mainHandExpiration,
    -- mainHandCharges, mainHandEnchantID, hasOffHandEnchant, offHandExpiration, offHandCharges, offHandEnchantID, then the same four for thrown
    d.GetWeaponEnchantInfo = function()
        local e = S.player.weaponEnchants or {}
        local m, o, t = e.main, e.off, e.thrown
        return m ~= nil, m and m.expires or 0, m and m.charges or 0, m and m.id or 0, o ~= nil, o and o.expires or 0, o and o.charges or 0, o and o.id or 0,
            t ~= nil, t and t.expires or 0, t and t.charges or 0, t and t.id or 0
    end
    -- wiki: API CanInspect: a player unit within inspect range (CheckInteractDistance index 1, 28 yards)
    d.CanInspect = function(u)
        local r = unitRec(u)
        return r ~= nil and r.player == true and not r.outOfRange and (r.distance or 0) <= INTERACT[1]
    end
    d.SetAutoDeclineGuildInvites = function(v) S.player.autoDeclineGuild = v and true or false end
    d.GetAutoDeclineGuildInvites = function() return S.player.autoDeclineGuild and true or false end

    -- ===== data from the census and Blizzard's source =====
    -- The classes the client has, in class id order: the census's LOCALIZED_CLASS_NAMES_MALE lists them.
    local function classes()
        local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
        local out = {}
        if type(names) ~= "table" then return out end
        for token, id in pairs(CLASS_ID) do if names[token] then out[#out + 1] = { id = id, token = token, name = names[token] } end end
        table.sort(out, function(a, b) return a.id < b.id end)
        return out
    end
    d.GetNumClasses = function() return #classes() end
    -- wiki: API GetClassInfo(classID): className, classFile, classID (nil for a class the client does not have)
    d.GetClassInfo = function(classID)
        for _, c in ipairs(classes()) do if c.id == tonumber(classID) then return c.name, c.token, c.id end end
    end
    -- Expansion (wiki: API GetExpansionLevel; Blizzard_UIParent: MAX_PLAYER_LEVEL_TABLE[expansionLevel])
    local function expansion() return S.player.expansion or rawget(_G, "LE_EXPANSION_LEVEL_CURRENT") end
    d.GetExpansionLevel = function() return expansion() end
    d.ClassicExpansionAtLeast = function(n) local e = expansion(); return e ~= nil and tonumber(n) ~= nil and e >= n end
    d.GetMaxLevelForExpansionLevel = function(n)
        local t = rawget(_G, "MAX_PLAYER_LEVEL_TABLE")
        if type(t) == "table" and t[n] ~= nil then return t[n] end
        return 60
    end
    d.GetMaxLevelForPlayerExpansion = function()
        local t, e = rawget(_G, "MAX_PLAYER_LEVEL_TABLE"), expansion()
        if type(t) == "table" and e and t[e] then return t[e] end
        local f = rawget(_G, "GetMaxPlayerLevel")
        if S.player.maxLevel then return S.player.maxLevel end
        return type(f) == "function" and f() or rawget(_G, "MAX_PLAYER_LEVEL") or 0
    end
    -- AbbreviateNumbers: Blizzard_UIParent NUMBER_ABBREVIATION_DATA (the census global strings give the K and M)
    -- Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap M8): 1000 reads 1K, 1234 reads 1.2K, 1234567 reads 1.2M, a negative number
    -- stays as it is; from 10 billion Forever reads B and T (12345678901 is 12B, 1e12 is 1T) and Era, which has no such cap strings, reads the
    -- bare number (12 and 1). The rows between 1e9 and 1e12 follow that pattern (unmeasured, chosen, gap M6).
    local ABBREV = {
        { 1000000000000, "FOURTH", 100000000000, 10 }, { 10000000000, "THIRD", 1000000000, 1 }, { 1000000000, "THIRD", 100000000, 10 },
        { 100000000, "SECOND", 10000000, 1 }, { 10000000, "SECOND", 1000000, 1 }, { 1000000, "SECOND", 100000, 10 },
        { 10000, "FIRST", 1000, 1 }, { 1000, "FIRST", 100, 10 },
    }
    local BIG_CAP = { FOURTH = client == "forever" and "T" or "", THIRD = client == "forever" and "B" or "" }
    d.AbbreviateNumbers = function(value)
        value = tonumber(value) or 0
        local data = rawget(_G, "NUMBER_ABBREVIATION_DATA")
        if client == "era" then -- measured: from 1e10 Era reads the bare number, past the five rows of its own data
            for i = 1, 2 do
                if value >= ABBREV[i][1] then return (math.floor(value / ABBREV[i][3]) / ABBREV[i][4]) .. BIG_CAP[ABBREV[i][2]] end
            end
        end
        if type(data) == "table" then
            for _, row in ipairs(data) do
                if value >= row.breakpoint then return (math.floor(value / row.significandDivisor) / row.fractionDivisor) .. row.abbreviation end
            end
        else
            for _, row in ipairs(ABBREV) do
                if value >= row[1] then
                    local cap = BIG_CAP[row[2]] or rawget(_G, row[2] == "FIRST" and "FIRST_NUMBER_CAP_NO_SPACE" or "SECOND_NUMBER_CAP_NO_SPACE")
                    if cap then return (math.floor(value / row[3]) / row[4]) .. cap end
                end
            end
        end
        return tostring(value)
    end
    -- GetCoinTextureString(copper, fontHeight, separator): the GOLD_AMOUNT_TEXTURE, SILVER_AMOUNT_TEXTURE and COPPER_AMOUNT_TEXTURE global strings
    d.GetCoinTextureString = function(amount, height, sep)
        amount = math.floor(tonumber(amount) or 0)
        height = height or 14
        local gold, silver, copper = math.floor(amount / 10000), math.floor(amount % 10000 / 100), amount % 100
        local parts = {}
        local function add(n, key) local f = rawget(_G, key); if f then parts[#parts + 1] = f:format(n, height, height) end end
        if gold > 0 then add(gold, "GOLD_AMOUNT_TEXTURE") end
        if silver > 0 then add(silver, "SILVER_AMOUNT_TEXTURE") end
        if copper > 0 or #parts == 0 then add(copper, "COPPER_AMOUNT_TEXTURE") end
        return table.concat(parts, sep or " ")
    end
    -- GetText(token, gender): the global string; gender 3 (female) looks for the _FEMALE variant first (FACTION_STANDING_LABEL1_FEMALE)
    d.GetText = function(token, gender)
        if type(token) ~= "string" then return nil end
        if gender == 3 and rawget(_G, token .. "_FEMALE") ~= nil then return rawget(_G, token .. "_FEMALE") end
        local v = rawget(_G, token)
        if type(v) == "string" then return v end
    end
    d.DoesTemplateExist = function(name)
        local game = st.surface and st.surface.game
        if game and game.templateNames and game.templateNames[name] then return true end
        local t = st.frames and st.frames.templates8
        return t ~= nil and t[name] ~= nil
    end
    d.GetFactionInfoByID = function(id)
        for i, f in ipairs(S.reputation.factions or {}) do if f.id == id then return d.GetFactionInfo(i) end end
    end
    -- ===== casts, nameplates, gossip, encounters, social, LFG, challenge mode, traits, secrets (feat/bar-defaults2) =====
    -- Each answer comes from a state area a test fills (ctx.character); the idle character has none of them. Struct fields follow
    -- Blizzard_APIDocumentationGenerated; a field the test leaves out takes the idle value of its documented type.
    local function fill(t, defaults)
        local out = copy(t)
        for k, v in pairs(defaults) do if out[k] == nil then out[k] = copy(v) end end
        return out
    end
    local function list(t) return type(t) == "table" and t or {} end
    local function newDuration(start, total, mod)
        local u = rawget(_G, "C_DurationUtil")
        local mk = type(u) == "table" and u.CreateDuration
        if type(mk) ~= "function" then return nil end
        local o = mk()
        if start and total and total > 0 then o:SetTimeFromStart(start, total, mod or 1) end
        return o
    end
    -- The duration objects of the one cast model above (wiki: API UnitCastingDuration, UnitChannelDuration, UnitEmpoweredChannelDuration,
    -- UnitEmpoweredStagePercentages, UnitEmpoweredStageDurations); the hold counts only when the caller asks for it.
    local function castTotal(c, withHold) return c.duration + (withHold and castHold(c) or 0) end
    def("UnitCastingDuration", function(_, u) local c = castOf(u, false); return newDuration(c and c.startTime, c and c.duration) end)
    def("UnitChannelDuration", function(_, u) local c = castOf(u, true); return newDuration(c and c.startTime, c and c.duration) end)
    def("UnitEmpoweredChannelDuration", function(_, u, hold)
        local c = castOf(u, true)
        return newDuration(c and c.startTime, c and castTotal(c, hold))
    end)
    local function stages(u, hold)
        local c = castOf(u, true)
        local out = {}
        if c and castStages(c) then
            local total = castTotal(c, hold)
            local sum = 0
            for _, s in ipairs(castStages(c)) do sum = sum + s; out[#out + 1] = { duration = s, percent = sum / total } end
        end
        return out
    end
    def("UnitEmpoweredStagePercentages", function(_, u, hold) local out = {}; for i, s in ipairs(stages(u, hold)) do out[i] = s.percent end; return out end)
    def("UnitEmpoweredStageDurations", function(_, u, hold) local out = {}; for i, s in ipairs(stages(u, hold)) do out[i] = s.duration end; return out end)

    -- Nameplates (wiki: API C_NamePlate.GetNamePlateForUnit, GetNamePlates; Events NAME_PLATE_UNIT_ADDED): the nameplates area lists the
    -- units with a plate; plate n is the frame of unit token "nameplate<n>" (namePlateUnitToken, UnitFrame.unit).
    -- The default size is measured (CTProbe gap I15, Era 1.15.9.71313: 152 by 55, Forever 1.60.1.71309: 237.5 by 85).
    local plateFrames, plateSize = {}, client == "era" and { 152, 55 } or { 237.5, 85 }
    local function plateFrame(i)
        local f = plateFrames[i]
        if not f then
            local mk = rawget(_G, "CreateFrame")
            if type(mk) ~= "function" then return nil end
            local ok, made = pcall(mk, "Frame", nil, rawget(_G, "WorldFrame") or rawget(_G, "UIParent"))
            if not ok then return nil end
            f = made
            local ok2, uf = pcall(mk, "Frame", nil, f)
            f.UnitFrame = ok2 and uf or {}
            f.GetUnit = function() return f.namePlateUnitToken end
            plateFrames[i] = f
        end
        f.namePlateUnitToken, f.UnitFrame.unit = "nameplate" .. i, "nameplate" .. i
        return f
    end
    def("C_NamePlate.GetNamePlates", function()
        local out = {}
        for i = 1, #list(S.nameplates) do out[#out + 1] = plateFrame(i) end
        return out
    end)
    def("C_NamePlate.GetNamePlateForUnit", function(_, u)
        for i = 1, #list(S.nameplates) do if same(u, "nameplate" .. i) then return plateFrame(i) end end
        return nil
    end)
    def("C_NamePlate.GetNamePlateSize", function() return plateSize[1], plateSize[2] end)
    def("C_NamePlate.SetNamePlateSize", function(_, w, h) if type(w) == "number" and type(h) == "number" then plateSize = { w, h } end end)

    -- Gossip (wiki: API C_GossipInfo.GetOptions, GetAvailableQuests, GetActiveQuests, GetFriendshipReputation, SelectOption).
    local function gossip() return S.gossip or {} end
    local function numbered(items, defaults, base)
        local out = {}
        for i, o in ipairs(list(items)) do out[i] = fill(o, defaults(i)) end
        return out
    end
    local QUEST = { title = "", questLevel = 1, isTrivial = false, frequency = 0, repeatable = false, isComplete = false, isLegendary = false,
        isIgnored = false, questID = 0, isImportant = false, isMeta = false, questInfoID = 0 }
    def("C_GossipInfo.GetOptions", function()
        -- Measured (CTProbe gap I13, Era 1.15.9.71313 and Forever 1.60.1.71309): icon 132053, status 0, flags 0, selectOptionWhenOnlyOption false; `rewards` (a table) only on Forever.
        return numbered(gossip().options, function(i) local o = { gossipOptionID = i, name = "", icon = 132053, status = 0, flags = 0,
            selectOptionWhenOnlyOption = false, orderIndex = i - 1 }; if client ~= "era" then o.rewards = {} end; return o end)
    end)
    -- An available quest has no isComplete field (measured, gap I13: frequency, isIgnored, isImportant, isLegendary, isMeta, isTrivial, questID, questInfoID, questLevel, repeatable, title).
    local AVAILABLE = {}
    for k, v in pairs(QUEST) do if k ~= "isComplete" then AVAILABLE[k] = v end end
    def("C_GossipInfo.GetAvailableQuests", function() return numbered(gossip().availableQuests, function() return AVAILABLE end) end)
    def("C_GossipInfo.GetActiveQuests", function() return numbered(gossip().activeQuests, function() return QUEST end) end)
    def("C_GossipInfo.GetNumAvailableQuests", function() return #list(gossip().availableQuests) end)
    def("C_GossipInfo.GetNumActiveQuests", function() return #list(gossip().activeQuests) end)
    def("C_GossipInfo.GetFriendshipReputation", function()
        return fill(gossip().friendship or {}, { friendshipFactionID = 0, standing = 0, maxRep = 0, text = "", texture = 0, reaction = "",
            reactionThreshold = 0, reversedColor = false })
    end)
    -- What the player picked is kept in gossip.selected: { id, text, confirmed } for an option, available and active for a quest.
    local function selected() S.gossip = S.gossip or {}; S.gossip.selected = S.gossip.selected or {}; return S.gossip.selected end
    def("C_GossipInfo.SelectOption", function(_, id, text, confirmed)
        local sel = selected()
        sel.id, sel.text, sel.confirmed = id, text, confirmed and true or false
    end)
    def("C_GossipInfo.SelectAvailableQuest", function(_, id) selected().available = id end)
    def("C_GossipInfo.SelectActiveQuest", function(_, id) selected().active = id end)

    -- The encounter timeline: ONE list of events (the encounters area) that a test fills (ctx.character({ encounters = ... })) and the
    -- script calls add to (AddScriptEvent, AddEditModeEvents). An event { id, spellID, spellName, iconFileID, duration, elapsed, state,
    -- source } runs from its start time on the virtual clock. Its state is Enum.EncounterTimelineEventState (0 active, 1 paused, 2 finished,
    -- 3 canceled): an active event whose time has run out is finished, and the clock of a paused or finished event stands still. Its
    -- source is Enum.EncounterTimelineEventSource (0 encounter, the default for a test's event; 1 script; 2 edit mode).
    -- wiki: API C_EncounterTimeline.GetEventList, GetEventInfo, GetEventState, GetEventTimeElapsed, GetEventTimeRemaining, GetViewType,
    -- AddScriptEvent, AddEditModeEvents, CancelScriptEvent, CancelAllScriptEvents, CancelEditModeEvents, FinishScriptEvent, HasAnyEvents,
    -- HasActiveEvents; EncounterTimelineEventInfo.
    local ACTIVE, PAUSED, FINISHED, SCRIPT, EDITMODE = 0, 1, 2, 1, 2
    local function events() return list((S.encounters or {}).events) end
    local function timeline(id) for _, e in ipairs(events()) do if e.id == id then return e end end end
    local function eventState(e)
        local s = e.state or ACTIVE
        if s == ACTIVE and now() - e.startTime >= e.duration then return FINISHED end
        return s
    end
    local function elapsedOf(e)
        if (e.state or ACTIVE) ~= ACTIVE then return e.elapsed or 0 end
        return math.min(now() - e.startTime, e.duration)
    end
    local function addEvent(info, source)
        S.encounters = type(S.encounters) == "table" and S.encounters or {}
        S.encounters.events = S.encounters.events or {}
        local id = 1
        for _, e in ipairs(S.encounters.events) do if e.id >= id then id = e.id + 1 end end
        local e = copy(info)
        e.id, e.source, e.startTime, e.elapsed = id, source, now(), 0
        e.state, e.paused = info.paused and PAUSED or ACTIVE, nil
        S.encounters.events[#S.encounters.events + 1] = e
        return id
    end
    local function removeWhere(pred)
        local keep = {}
        for _, e in ipairs(events()) do if not pred(e) then keep[#keep + 1] = e end end
        if S.encounters then S.encounters.events = keep end
    end
    def("C_EncounterTimeline.AddScriptEvent", function(_, info)
        if type(info) ~= "table" or type(info.spellID) ~= "number" or type(info.iconFileID) ~= "number" or type(info.duration) ~= "number" then
            error("Usage: C_EncounterTimeline.AddScriptEvent(eventInfo): eventInfo needs spellID, iconFileID and duration", 2)
        end
        return addEvent(info, SCRIPT)
    end)
    -- Measured (CTProbe gap I17, Forever 1.60.1.71309, Edit Mode closed): AddEditModeEvents answers 0 and adds no event, also a frame later. The events Edit Mode
    -- shows while it is open are not measured, chosen (gap I17).
    def("C_EncounterTimeline.AddEditModeEvents", function() return 0 end)
    def("C_EncounterTimeline.CancelAllScriptEvents", function() removeWhere(function(e) return e.source == SCRIPT end) end)
    def("C_EncounterTimeline.CancelEditModeEvents", function() removeWhere(function(e) return e.source == EDITMODE end) end)
    def("C_EncounterTimeline.CancelScriptEvent", function(_, id) removeWhere(function(e) return e.id == id and e.source == SCRIPT end) end)
    def("C_EncounterTimeline.FinishScriptEvent", function(_, id)
        local e = timeline(id)
        if e and e.source == SCRIPT then e.elapsed = elapsedOf(e); e.state = FINISHED end
    end)
    def("C_EncounterTimeline.GetEventList", function() local out = {}; for _, e in ipairs(events()) do out[#out + 1] = e.id end; return out end)
    def("C_EncounterTimeline.HasAnyEvents", function() return #events() > 0 end)
    def("C_EncounterTimeline.HasActiveEvents", function()
        for _, e in ipairs(events()) do if eventState(e) == ACTIVE then return true end end
        return false
    end)
    def("C_EncounterTimeline.GetEventInfo", function(_, id)
        local e = timeline(id)
        if not e then return nil end
        local out = fill(e, { source = 0, spellName = "", spellID = 0, iconFileID = 0, duration = 0, maxQueueDuration = 0, icons = 0, severity = 0,
            isApproximate = false })
        out.state, out.elapsed, out.startTime = nil, nil, nil
        return out
    end)
    def("C_EncounterTimeline.GetEventState", function(_, id) local e = timeline(id); if e then return eventState(e) end end)
    def("C_EncounterTimeline.GetEventTimeElapsed", function(_, id) local e = timeline(id); if e then return elapsedOf(e) end end)
    def("C_EncounterTimeline.GetEventTimeRemaining", function(_, id) local e = timeline(id); if e then return math.max(0, e.duration - elapsedOf(e)) end end)
    def("C_EncounterTimeline.GetViewType", function() return (S.encounters or {}).viewType or 0 end)

    -- Friends and Battle.net (wiki: API C_FriendList.GetFriendInfo, C_BattleNet.GetAccountInfoByID, GetFriendAccountInfo,
    -- GetGameAccountInfoByID, BNGetNumFriends): social = { friends = { { name, level, className, connected, area } }, bnet = { { bnetAccountID,
    -- accountName, battleTag, games = { { gameAccountID, characterName, isOnline, playerGuid } } } } }. Both lists are empty until a test fills them.
    local FRIEND = { connected = false, name = "", level = 0, dnd = false, afk = false, guid = "", rafLinkType = 0 }
    local GAME = { gameAccountID = 0, clientProgram = "WoW", isOnline = false, isGameBusy = false, isGameAFK = false, isAppearOffline = false,
        hasRealmInfo = false, canSummon = false, hasFocus = false, regionID = 0, isInCurrentRegion = true }
    local function friends() return list((S.social or {}).friends) end
    local function bnet() return list((S.social or {}).bnet) end
    local function gameInfo(g) return fill(g, GAME) end
    local function accountInfo(a)
        local out = fill(a, { bnetAccountID = 0, accountName = "", battleTag = "", isFriend = true, isBattleTagFriend = false, lastOnlineTime = 0, isAFK = false,
            isDND = false, isFavorite = false, friendTags = {}, appearOffline = false, customMessage = "", customMessageTime = 0, note = "", rafLinkType = 0 })
        local games = a.games or {}
        out.games = nil
        out.gameAccountInfo = gameInfo(games[1] or {})
        return out
    end
    def("C_FriendList.GetFriendInfo", function(_, who)
        for i, f in ipairs(friends()) do if i == who or (type(who) == "string" and f.name == who) then return fill(f, FRIEND) end end
        return nil
    end)
    def("C_FriendList.GetFriendInfoByIndex", function(_, i) local f = friends()[i]; if f then return fill(f, FRIEND) end end)
    def("C_FriendList.GetNumFriends", function() return #friends() end)
    def("C_FriendList.GetNumOnlineFriends", function() local n = 0; for _, f in ipairs(friends()) do if f.connected then n = n + 1 end end; return n end)
    def("C_FriendList.IsFriend", function(_, guid) for _, f in ipairs(friends()) do if f.guid == guid then return true end end; return false end)
    -- An account is online when it says so (online) or when one of its games is; a favorite is isFavorite (or favorite).
    -- wiki: API BNGetNumFriends: numBNetTotal, numBNetOnline, numBNetFavorite, numBNetFavoriteOnline
    local function bnOnline(a)
        if a.online ~= nil then return a.online and true or false end
        for _, g in ipairs(a.games or {}) do if g.isOnline then return true end end
        return false
    end
    def("BNGetNumFriends", function()
        local on, fav, favOn = 0, 0, 0
        for _, a in ipairs(bnet()) do
            local o, f = bnOnline(a), (a.isFavorite or a.favorite) and true or false
            if o then on = on + 1 end
            if f then fav = fav + 1; if o then favOn = favOn + 1 end end
        end
        return #bnet(), on, fav, favOn
    end)
    def("C_BattleNet.GetFriendAccountInfo", function(_, i) local a = bnet()[i]; if a then return accountInfo(a) end end)
    def("C_BattleNet.GetAccountInfoByID", function(_, id)
        for _, a in ipairs(bnet()) do if a.bnetAccountID == id then return accountInfo(a) end end
    end)
    def("C_BattleNet.GetFriendNumGameAccounts", function(_, i) local a = bnet()[i]; return a and #list(a.games) or 0 end)
    def("C_BattleNet.GetFriendGameAccountInfo", function(_, i, j) local a = bnet()[i]; local g = a and list(a.games)[j]; if g then return gameInfo(g) end end)
    def("C_BattleNet.GetGameAccountInfoByID", function(_, id)
        for _, a in ipairs(bnet()) do for _, g in ipairs(list(a.games)) do if g.gameAccountID == id then return gameInfo(g) end end end
    end)
    def("C_BattleNet.GetGameAccountInfoByGUID", function(_, guid)
        for _, a in ipairs(bnet()) do for _, g in ipairs(list(a.games)) do if g.playerGuid == guid then return gameInfo(g) end end end
    end)

    -- The group finder (wiki: API C_LFGList.GetActivityInfoTable, GetSearchResultInfo): lfg = { activities = { [id] = { fullName, shortName,
    -- categoryID } }, results = { { searchResultID, activityIDs, name, leaderName, numMembers } } }.
    def("C_LFGList.GetActivityInfoTable", function(_, id)
        local a = list((S.lfg or {}).activities)[id]
        if a then return fill(a, { fullName = "", shortName = "", categoryID = 0, groupFinderActivityGroupID = 0, ilvlSuggestion = 0, minLevel = 0,
            maxNumPlayers = 0, displayType = 0, orderIndex = 0, useHonorLevel = false, showQuickJoinToast = false, isMythicPlusActivity = false,
            isRatedPvpActivity = false, isCurrentRaidActivity = false, isPvpActivity = false, isMythicActivity = false, allowCrossFaction = false }) end
    end)
    def("C_LFGList.GetSearchResultInfo", function(_, id)
        for _, r in ipairs(list((S.lfg or {}).results)) do
            if r.searchResultID == id then return fill(r, { activityIDs = {}, name = "", comment = "", voiceChat = "", requiredItemLevel = 0,
                requiredHonorLevel = 0, requiredDungeonScore = 0, requiredPvpRating = 0, age = 0, numMembers = 0, isDelisted = false, autoAccept = false,
                isWarMode = false, crossFactionListing = false, hasSelf = false }) end
        end
    end)
    def("C_LFGList.GetSearchResults", function()
        local ids = {}
        for _, r in ipairs(list((S.lfg or {}).results)) do ids[#ids + 1] = r.searchResultID end
        return #ids, ids
    end)

    -- Secrets (wiki: Secret values; Blizzard_APIDocumentationGenerated SecretPredicate documentation). The classic clients have no
    -- secret restrictions, so every predicate answers false there. On the other client a restriction is active when the secrets area
    -- says so: { all = true } or a flag per predicate name ({ auras = true, cooldowns = true, identity = true, ... }). The fake client
    -- hands an addon no secret value (issecretvalue stays false), which is what an unrestricted client does.
    local SECRET_FLAG = { ShouldAurasBeSecret = "auras", ShouldCooldownsBeSecret = "cooldowns", ShouldSpellAuraBeSecret = "auras",
        ShouldSpellCooldownBeSecret = "cooldowns", ShouldActionCooldownBeSecret = "cooldowns", ShouldSpellBookItemCooldownBeSecret = "cooldowns",
        ShouldUnitAuraIndexBeSecret = "auras", ShouldUnitAuraInstanceBeSecret = "auras", ShouldUnitAuraSlotBeSecret = "auras",
        ShouldUnitIdentityBeSecret = "identity", ShouldUnitComparisonBeSecret = "identity", ShouldUnitHealthMaxBeSecret = "health",
        ShouldUnitPowerBeSecret = "power", ShouldUnitPowerMaxBeSecret = "power", ShouldUnitSpellCastBeSecret = "casts",
        ShouldUnitSpellCastingBeSecret = "casts", ShouldUnitStatsBeSecret = "stats", ShouldUnitThreatStateBeSecret = "threat",
        ShouldUnitThreatValuesBeSecret = "threat", ShouldTotemSlotBeSecret = "totems", ShouldTotemSpellBeSecret = "totems" }
    local function restricted(flag)
        if client == "era" then return false end
        local s = S.secrets
        if type(s) ~= "table" then return false end
        return s.all == true or (flag ~= nil and s[flag] == true)
    end
    for name, flag in pairs(SECRET_FLAG) do def("C_Secrets." .. name, function() return restricted(flag) end) end
    def("C_Secrets.HasSecretRestrictions", function()
        if client == "era" or type(S.secrets) ~= "table" then return false end
        return next(S.secrets) ~= nil
    end)
    def("C_Secrets.CanCompareUnitTokens", function() return not restricted("identity") end)
    local function secrecy(kind) -- SecrecyLevel: 0 never, 1 always, 2 contextually (the restriction decides)
        return function(_, id)
            local s = type(S.secrets) == "table" and S.secrets[kind] or nil
            if client ~= "era" and type(s) == "table" and s[id] ~= nil then return s[id] end
            return 0
        end
    end
    def("C_Secrets.GetSpellAuraSecrecy", secrecy("spellAuras"))
    def("C_Secrets.GetSpellCastSecrecy", secrecy("spellCasts"))
    def("C_Secrets.GetSpellCooldownSecrecy", secrecy("spellCooldowns"))
    def("C_Secrets.GetPowerTypeSecrecy", secrecy("powerTypes"))

    -- Talent and trait trees (wiki: API C_Traits.GetConfigInfo, GetNodeInfo, GetEntryInfo, GetDefinitionInfo, GetTreeNodes, GetTreeInfo;
    -- C_ClassTalents.GetActiveConfigID): traits = { activeConfigID, configs = { [id] = info }, nodes = { [id] = info }, entries = { [id] = info },
    -- definitions = { [id] = info }, trees = { [id] = { nodes = { ids }, info = struct, display = struct } }, bySpec = { [specID] = { configIDs } },
    -- lastSelected = { [specID] = configID }, currencies = { [groupID] = list }, pvpTalents = { ids }, talents = { [talentID] = info } }. The trees
    -- are game data the harvest (docs/harvesting.md) will fill; a test gives the nodes it needs.
    local function traits() return S.traits or {} end
    local function byId(key) return function(_, a, b) local id = b ~= nil and b or a; return list(traits()[key])[id] end end
    def("C_Traits.GetConfigInfo", function(_, id) return list(traits().configs)[id] end)
    def("C_Traits.GetNodeInfo", byId("nodes"))
    def("C_Traits.GetEntryInfo", byId("entries"))
    def("C_Traits.GetDefinitionInfo", function(_, id) return list(traits().definitions)[id] end)
    def("C_Traits.GetTreeNodes", function(_, id) local t = list(traits().trees)[id]; return t and t.nodes or {} end)
    def("C_Traits.GetTreeInfo", function(_, _, id) local t = list(traits().trees)[id]; return t and t.info end)
    def("C_Traits.GetGroupDisplayInfoByTreeID", function(_, id) local t = list(traits().trees)[id]; return t and t.display end)
    def("C_Traits.GetGroupCurrencyInfo", function(_, id) return list(traits().currencies)[id] or {} end)
    def("C_ClassTalents.GetActiveConfigID", function() return traits().activeConfigID end)
    def("C_ClassTalents.GetConfigIDsBySpecID", function(_, spec) return list(traits().bySpec)[spec] or {} end)
    def("C_ClassTalents.GetLastSelectedSavedConfigID", function(_, spec) return list(traits().lastSelected)[spec] end)
    def("C_SpecializationInfo.GetAllSelectedPvpTalentIDs", function() return list(traits().pvpTalents) end)
    def("C_SpecializationInfo.GetTalentInfo", function(_, q)
        if type(q) == "table" and q.specializationIndex and q.talentIndex then -- the Era form (the query of the deprecated GetTalentInfo shim)
            local tabs = S.talents and S.talents.tabs
            local t = tabs and tabs[q.specializationIndex]
            local x = t and t.talents and t.talents[q.talentIndex]
            if not x then return nil end
            return { name = x.name or ("Talent " .. tostring(x.id or "")), icon = x.icon or 134400, tier = x.tier or 1, column = x.column or 1, rank = x.rank or 0,
                maxRank = x.maxRank or 1, meetsPrereq = true, previewRank = x.rank or 0, meetsPreviewPrereq = true, isExceptional = false, hasGoldBorder = false, talentID = x.id }
        end
        local id = type(q) == "table" and q.talentID or q
        return list(traits().talents)[id]
    end)

    -- Smaller state: mirror timers, equipment sets, spell costs, loss of control, loot method, summons, race, tooltip data, power bars.
    -- Mirror timers: ONE list, the mirror area (mirrors is another name for it): { timer = "BREATH", value =, maxvalue = (or max), scale =,
    -- paused =, label = }. "UNKNOWN" is the answer for no timer (Blizzard_UIParent MirrorTimer: if ( timer == "UNKNOWN" )).
    -- wiki: API GetMirrorTimerInfo: timer, initial, maxvalue, scale, paused, label; GetMirrorTimerProgress
    -- Measured (CTProbe gap I18, Era 1.15.9.71313 and Forever 1.60.1.71309, underwater): seven values, the last 0; the index is the timer's slot, not its place in a list:
    -- while BREATH ran, 1 and 3 answered "UNKNOWN", 0, 0, 0, 0, "", 0 and 2 answered BREATH. The slots are EXHAUSTION 1, BREATH 2, FEIGNDEATH 3 (only BREATH is measured);
    -- another timer takes its place in the list.
    local MIRROR_SLOT = { EXHAUSTION = 1, BREATH = 2, FEIGNDEATH = 3 }
    def("GetMirrorTimerInfo", function(_, i)
        i = tonumber(i) or 0
        for pos, m in ipairs(list(S.mirror)) do
            if (MIRROR_SLOT[m.timer] or pos) == i then
                return m.timer, m.initial or m.value or 0, m.maxvalue or m.max or 0, m.scale or -1, m.paused or 0, m.label or m.timer, 0
            end
        end
        return "UNKNOWN", 0, 0, 0, 0, "", 0
    end)
    def("GetMirrorTimerProgress", function(_, name)
        for _, m in ipairs(list(S.mirror)) do if m.timer == name then return m.value end end
        return nil
    end)
    def("RegionalUniqueNamesEnabled", function() return S.player.regionalNames and true or false end)
    local function costs(_, spell)
        local k = spellKey(spell)
        local out = {}
        for i, c in ipairs(k ~= nil and list(S.player.spellCosts)[k] or {}) do
            out[i] = fill(c, { type = 0, name = "", cost = 0, minCost = c.cost or 0, costPercent = 0, costPerSec = 0, requiredAuraID = 0, hasRequiredAura = true })
        end
        return out
    end
    def("C_Spell.GetSpellPowerCost", costs)
    def("GetSpellPowerCost", costs)
    def("C_Spell.GetSpellChargeDuration", function(_, s)
        local k = spellKey(s)
        local c = k ~= nil and S.cooldowns.spells and S.cooldowns.spells[k] and S.cooldowns.spells[k].charges
        return newDuration(c and c.start, c and c.duration)
    end)
    def("C_Spell.GetSpellLossOfControlCooldownInfo", function(_, s)
        local k = spellKey(s)
        local l = k ~= nil and S.cooldowns.spells and S.cooldowns.spells[k] and S.cooldowns.spells[k].lossOfControl
        return { startTime = l and l.start or 0, duration = l and l.duration or 0 }
    end)
    def("C_PartyInfo.GetLootMethod", function()
        local e = rawget(_G, "Enum")
        local m = type(e) == "table" and e.LootMethod
        if type(m) ~= "table" then return nil end
        local name = S.group and S.group.lootMethod
        -- Measured solo on Era 1.15.9 and Forever 1.60.1 (CTProbe v19, gap U14): Group, with nil for the two masters (three returns). A group
        -- loots as a group too (Blizzard default); Personal needs the state.
        if name then return m[name], nil, nil end
        return m.Group, nil, nil
    end)
    onUnit("UnitRealmRelationship", function(r) return r.realmRelation or 1 end)
    onUnit("UnitPhaseReason", function(r) return r.phaseReason end)
    onUnit("C_IncomingSummon.IncomingSummonStatus", function(r) return r.summonStatus or 0 end, 0)
    onUnit("GetUnitChargedPowerPoints", function(r) return r.chargedPowerPoints end)
    onUnit("UnitPvpClassification", function(r)
        local e = rawget(_G, "Enum")
        local m = type(e) == "table" and e.PvPUnitClassification
        local v = r.pvpClassification
        if type(v) == "string" and type(m) == "table" then return m[v] end
        return v
    end)
    def("C_AssistedCombat.GetNextCastSpell", function() return S.player.nextCast end)
    def("C_ChatBubbles.GetAllChatBubbles", function() return list(S.chatBubbles) end)
    def("C_Item.GetCurrentItemLevel", function(_, loc)
        if type(loc) ~= "table" then return nil end
        local ok, bag, slot = pcall(function() return loc:GetBagAndSlot() end)
        local it = ok and bag ~= nil and S.bags[bag] and S.bags[bag].slots[slot]
        if not it then
            local ok2, eq = pcall(function() return loc:GetEquipmentSlot() end)
            it = ok2 and eq ~= nil and S.equipment[eq]
        end
        return it and it.itemLevel or nil
    end)
    def("C_CreatureInfo.GetRaceInfo", function(_, id)
        local name, file, rid = nil, nil, nil
        if type(rawget(_G, "UnitRace")) == "function" then name, file, rid = _G.UnitRace("player") end
        if id ~= nil and rid == id then return { raceName = name, clientFileString = file, raceID = rid } end
        return nil
    end)
    -- Tooltip data (wiki: API C_TooltipInfo.GetUnit, GetHyperlink): a unit gives its name and level lines, an item link the item's name line.
    def("C_TooltipInfo.GetUnit", function(_, u)
        local r = unitRec(u)
        if not r then return nil end
        return { type = 2, guid = r.guid, lines = { { type = 2, leftText = r.name }, { type = 0, leftText = "Level " .. tostring(r.level) } } }
    end)
    def("C_TooltipInfo.GetHyperlink", function(_, link)
        local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
        local it = id and knownItem(id)
        if it then return { type = 0, id = id, hyperlink = link, lines = { { type = 0, leftText = it.name } } } end
        return nil
    end)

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
        return { player = {}, equipment = {}, bags = { [0] = { size = 20, slots = {} } }, auras = {}, quests = {}, spellbook = { tabs = { { name = "General", spells = {} } } },
            talents = nil, actionbars = {}, group = nil, money = 0, reputation = {}, skills = {}, professions = {}, tradeskill = {}, mail = {}, guild = nil,
            currencies = {}, cooldowns = {}, cursor = nil, instance = nil, stats = {}, rest = nil, known = {}, active = {}, merchant = nil }
    end
    S = idle()
    local function need(cond, text) if not cond then error(text, 0) end end
    local build = {}
    function build.player(v)
        need(type(v) == "table", "player is a table such as { health = 50, maxHealth = 100, level = 20 }")
        local e = rawget(_G, "Enum")
        if type(v.season) == "string" and type(e) == "table" and type(e.SeasonID) == "table" then
            need(e.SeasonID[v.season] ~= nil, "player.season " .. v.season .. " is not in Enum.SeasonID")
        end
        local out = copy(v)
        if out.cast ~= nil then out.cast = normalizeCast(out.cast) end
        return out
    end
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
        local out = { [0] = { size = 20, slots = {} } } -- the backpack is 20 slots (measured, CTProbe v3, Era 1.15.9 and Forever 1.60.1)
        for bag, spec in pairs(v) do
            need(type(bag) == "number" and type(spec) == "table", "bag " .. tostring(bag) .. " is { size = n, slots = { [slot] = item } }")
            local b = { size = spec.size or (out[bag] and out[bag].size) or (bag == -1 and bankSlots() or 16), slots = {}, bagType = spec.bagType }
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
                need(a.tooltip == nil or type(a.tooltip) == "table", "an aura's tooltip is a list of lines: text or { left =, right =, color = }")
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
    function build.screen(v)
        need(type(v) == "table", "screen is { width =, height =, uiScale =, framerate = } (the display in pixels)")
        for _, k in ipairs({ "width", "height", "uiScale", "framerate" }) do
            need(v[k] == nil or (type(v[k]) == "number" and v[k] > 0), "screen." .. k .. " is a positive number")
        end
        need((v.width == nil) == (v.height == nil), "screen needs width and height together")
        return copy(v)
    end
    function build.location(v)
        need(type(v) == "table", "location is { mapID =, zone =, subzone =, minimapZone =, x =, y =, facing =, taxi = }")
        for _, k in ipairs({ "mapID", "x", "y", "facing" }) do need(v[k] == nil or type(v[k]) == "number", "location." .. k .. " is a number") end
        for _, k in ipairs({ "zone", "subzone", "minimapZone" }) do need(v[k] == nil or type(v[k]) == "string", "location." .. k .. " is text") end
        return copy(v)
    end
    function build.input(v)
        need(type(v) == "table", "input is { buttons = { \"LeftButton\" }, pointer = { x, y } } (pointer in pixels from the lower left)")
        local out = { buttons = {} }
        if v.buttons ~= nil then
            need(type(v.buttons) == "table", "input.buttons is a list of button names")
            for k, b in pairs(v.buttons) do
                local name = type(k) == "number" and b or k
                need(type(name) == "string" and name ~= "", "input.buttons holds button names such as \"LeftButton\"")
                out.buttons[name] = true
            end
        end
        if v.pointer ~= nil then
            need(type(v.pointer) == "table" and type(v.pointer[1]) == "number" and type(v.pointer[2]) == "number", "input.pointer is { x, y } in pixels")
            out.pointer = { v.pointer[1], v.pointer[2] }
        end
        return out
    end
    function build.markers(v)
        need(type(v) == "table", "markers is a table of unit token to a symbol 1 to 8, such as { target = 8 }")
        local out = {}
        for token, index in pairs(v) do
            need(type(token) == "string" and type(index) == "number" and index >= 1 and index <= 8, "markers: " .. tostring(token) .. " needs a symbol 1 to 8")
            out[token:lower()] = index
        end
        return out
    end
    local function tableArea(what)
        return function(v) need(type(v) == "table", what); return copy(v) end
    end
    function build.nameplates(v)
        need(type(v) == "table", "nameplates is a list of units, such as { { name = \"Boar\", hostile = true } }")
        local out = {}
        for i, u in ipairs(v) do out[i] = unitOf(u, "nameplate " .. i) end
        return out
    end
    build.gossip = tableArea("gossip is { options = { { name, icon } }, availableQuests = { { title, questID } }, activeQuests = {}, friendship = {} }")
    -- A Battle.net friend is an account { bnetAccountID, accountName, battleTag, isFavorite, online, games = { { gameAccountID, characterName,
    -- isOnline, playerGuid } } }; the ctx.state shape { account = {...}, gameAccounts = {...} } is read as the same account.
    local function bnetAccounts(friends)
        local out = {}
        for i, f in ipairs(friends) do
            need(type(f) == "table", "Battle.net friend " .. i .. " is { bnetAccountID =, battleTag =, games = { { gameAccountID =, characterName = } } }")
            local a = copy(f.account or f)
            if f.account then
                a.games = copy(f.gameAccounts or f.games or {})
                for k, v in pairs(f) do if k ~= "account" and k ~= "gameAccounts" and a[k] == nil then a[k] = copy(v) end end
            end
            out[i] = a
        end
        return out
    end
    function build.social(v)
        need(type(v) == "table", "social is { friends = { { name, level, connected, guid } }, bnet = { { bnetAccountID, battleTag, games = { { gameAccountID, characterName, isOnline } } } } }")
        local out = copy(v)
        if out.bnet ~= nil then need(type(out.bnet) == "table", "social.bnet is a list of accounts"); out.bnet = bnetAccounts(out.bnet) end
        return out
    end
    build.lfg = tableArea("lfg is { activities = { [id] = { fullName, shortName } }, results = { { searchResultID, activityIDs, name } } }")
    build.traits = tableArea("traits is { activeConfigID, configs, nodes, entries, definitions, trees, bySpec, lastSelected, currencies, pvpTalents, talents }")
    function build.secrets(v)
        need(type(v) == "table", "secrets is { all = true } or a flag per predicate: auras, cooldowns, identity (or unitIdentity), health, power, casts, stats, threat, totems")
        local out = copy(v)
        if out.unitIdentity ~= nil then if out.identity == nil then out.identity = out.unitIdentity end; out.unitIdentity = nil end
        return out
    end
    build.chatBubbles = tableArea("chatBubbles is a list of frames")
    function build.encounters(v)
        need(type(v) == "table", "encounters is { events = { { id, spellID, spellName, duration, elapsed, state } }, viewType }")
        local out = copy(v)
        for i, e in ipairs(out.events or {}) do
            need(type(e) == "table" and type(e.id) == "number" and type(e.duration) == "number", "encounter event " .. i .. " is { id = n, duration = seconds }")
            e.startTime = e.startTime or (now() - (e.elapsed or 0))
            e.elapsed = e.elapsed or 0
        end
        return out
    end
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
    function build.casting(v)
        need(type(v) == "table", "casting is a table of unit to { name =, spellID =, duration = seconds, elapsed = seconds, channel = true }")
        local out = {}
        for unit, spec in pairs(v) do
            need(type(unit) == "string" and type(spec) == "table" and spec.name, "casting: " .. tostring(unit) .. " is { name =, spellID =, duration = seconds, elapsed = seconds, channel = true, notInterruptible = true }")
            local c = copy(spec)
            need(c.empower == nil or type(c.empower) == "table" and type(c.empower.stages) == "table", "casting: empower is { stages = { seconds, ... }, hold = seconds }")
            c.duration = c.duration or 1.5
            c.startTime = c.startTime or (now() - (c.elapsed or 0))
            c.spellID = c.spellID or 0
            c.texture = c.texture or (spells[c.spellID] and spells[c.spellID].icon) or QM
            if not c.channel then c.castID = c.castID or ("Cast-3-0-0-0-%d-0000000000"):format(c.spellID) end
            out[unit:lower()] = c
        end
        return out
    end
    function build.questgiver(v)
        need(type(v) == "table", "questgiver is { available = { { id =, title = } }, active = { { id =, title =, completable = true } } }")
        local out = copy(v)
        out.available, out.active = out.available or {}, out.active or {}
        for _, list in ipairs({ out.available, out.active }) do
            for i, q in ipairs(list) do need(type(q) == "table" and q.title, "questgiver quest " .. i .. " needs a title") end
        end
        return out
    end
    function build.craft(v) need(type(v) == "table", "craft is { name =, recipes = { { name =, reagents = { { id, count } } } } }"); return copy(v) end
    function build.lootRolls(v)
        need(type(v) == "table", "lootRolls is a list of { item = id, timeLeft = ms, canNeed = true, bop = true }")
        local out = copy(v)
        for i, r in ipairs(out) do need(type(r) == "table" and r.item, "loot roll " .. i .. " needs an item") end
        return out
    end
    function build.pvp(v) need(type(v) == "table", "pvp is { queues = { { status =, mapName = } }, scores = {}, arena = { { specID = } } }"); return copy(v) end
    function build.bindings(v) need(type(v) == "table", "bindings is { list = { { command =, category =, key1 = } }, modifiedClick = { AUTOLOOTTOGGLE = \"SHIFT\" } }"); return copy(v) end
    function build.channels(v) need(type(v) == "table", "channels is a list of { name = }"); return copy(v) end
    function build.mirror(v) need(type(v) == "table", "mirror is a list of { timer = \"BREATH\", value =, maxvalue =, scale =, paused =, label = }"); return copy(v) end
    function build.macros(v)
        need(type(v) == "table", "macros is a list of { name =, icon =, body =, character = true }")
        for i, m in ipairs(v) do need(type(m) == "table" and m.name, "macro " .. i .. " needs a name") end
        return copy(v)
    end
    function build.merchant(v) need(type(v) == "table", "merchant is { canRepair = true, items = { ... } }"); return copy(v) end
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
    function fires.nameplates(v, old)
        local function guids(list) local g = {}; for _, u in ipairs(list) do g[u.guid] = true end; return g end
        local was, is = guids(old), guids(v)
        for i, u in ipairs(old) do if not is[u.guid] then ev("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i) end end
        for i, u in ipairs(v) do
            if not was[u.guid] then
                local made = rawget(_G, "C_NamePlate") and _G.C_NamePlate.GetNamePlateForUnit and _G.C_NamePlate.GetNamePlateForUnit("nameplate" .. i)
                if made then ev("NAME_PLATE_CREATED", made) end
                ev("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
            end
        end
    end
    function fires.encounters(v, old)
        local was, is = {}, {}
        for _, e in ipairs(old.events or {}) do was[e.id] = true end
        for _, e in ipairs(v.events or {}) do is[e.id] = true end
        for id in pairs(was) do if not is[id] then ev("ENCOUNTER_TIMELINE_EVENT_REMOVED", id) end end
        for _, e in ipairs(v.events or {}) do if not was[e.id] then ev("ENCOUNTER_TIMELINE_EVENT_ADDED", { id = e.id, spellID = e.spellID, spellName = e.spellName, duration = e.duration }) end end
    end
    function fires.screen() ev("DISPLAY_SIZE_CHANGED"); ev("UI_SCALE_CHANGED") end
    function fires.markers() ev("RAID_TARGET_UPDATE") end
    function fires.location(v, old)
        if v.mapID ~= old.mapID or v.zone ~= old.zone then ev("ZONE_CHANGED_NEW_AREA") end
        if v.subzone ~= old.subzone then ev("ZONE_CHANGED") end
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
    function fires.loot() if client == "era" then ev("LOOT_OPENED", false) else ev("LOOT_OPENED", false, false) end end -- Forever has a second argument, isFromItem (measured, gap I9)
    function fires.casting(v, old)
        local seen, order = {}, {}
        for unit in pairs(v) do seen[unit] = true end
        for unit in pairs(old) do seen[unit] = true end
        for unit in pairs(seen) do order[#order + 1] = unit end
        table.sort(order)
        for _, unit in ipairs(order) do
            local c, was = v[unit], old[unit]
            if c then
                if c.channel then ev("UNIT_SPELLCAST_CHANNEL_START", unit, nil, c.spellID) else ev("UNIT_SPELLCAST_START", unit, c.castID, c.spellID) end
            elseif was then
                if was.channel then ev("UNIT_SPELLCAST_CHANNEL_STOP", unit, nil, was.spellID) else ev("UNIT_SPELLCAST_STOP", unit, was.castID, was.spellID) end
            end
        end
    end
    function fires.questgiver() ev("QUEST_GREETING") end
    function fires.lootRolls(v) for i, r in ipairs(v) do ev("START_LOOT_ROLL", i, r.timeLeft or 0) end end
    function fires.pvp() ev("UPDATE_BATTLEFIELD_STATUS", 1); ev("UPDATE_BATTLEFIELD_SCORE") end
    function fires.bindings() ev("UPDATE_BINDINGS") end
    function fires.channels() ev("CHANNEL_UI_UPDATE") end
    local function deepEq(a, b)
        if type(a) ~= "table" or type(b) ~= "table" then return a == b end
        for k, x in pairs(a) do if not deepEq(x, b[k]) then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    function fires.social(v, old)
        if not deepEq(v.friends, old.friends) then ev("FRIENDLIST_UPDATE") end
        if not deepEq(v.bnet, old.bnet) then ev("BN_FRIEND_LIST_SIZE_CHANGED") end
    end
    function fires.gossip(v) if next(v) ~= nil then ev("GOSSIP_SHOW") else ev("GOSSIP_CLOSED") end end
    function fires.macros() ev("UPDATE_MACROS") end

    local api = {}
    api.AREAS = AREAS
    -- Replaces each area the spec names, clears an area given as false, and returns the events to fire. A bad area raises first, and
    -- changes nothing.
    -- Areas that are another name for an area (one store per concept): bnet is the Battle.net half of social ({ friends = list }),
    -- mirrors is mirror. challenge and equipmentSets live in st.capi (tests/fake_capi_state.lua), beside the keystone and the set calls,
    -- and ctx.character passes them on.
    local FORWARD = { "challenge", "equipmentSets" }
    function api.set(spec)
        need(type(spec) == "table", "ctx.character takes a table such as { money = 5000, target = { name = \"Defias\" } }")
        local known = { reset = true }
        for _, a in ipairs(AREAS) do known[a] = true end
        for k in pairs(spec) do
            need(known[k], ("ctx.character: unknown area %s (%s)"):format(tostring(k), table.concat(AREAS, ", ")))
        end
        local given = spec
        spec = {}
        for k, v in pairs(given) do spec[k] = v end
        if spec.mirrors ~= nil then
            need(spec.mirror == nil, "ctx.character: mirror and mirrors are the same area; name one")
            spec.mirror, spec.mirrors = spec.mirrors, nil
        end
        if spec.bnet ~= nil then
            need(spec.bnet == false or type(spec.bnet) == "table", "ctx.character: bnet: bnet is { friends = { { online = true, favorite = true } } }")
            local soc = {}
            for k, x in pairs(type(spec.social) == "table" and spec.social or S.social or {}) do soc[k] = x end
            soc.bnet = spec.bnet ~= false and (spec.bnet.friends or spec.bnet) or nil
            spec.social, spec.bnet = soc, nil
        end
        local forward
        for _, a in ipairs(FORWARD) do
            if spec[a] ~= nil or spec.reset then forward = forward or {}; forward[a] = spec[a] == nil and false or spec[a]; spec[a] = nil end
        end
        -- talents.groups and talents.activeGroup are the spec groups of st.capi (GetNumTalentGroups, GetActiveSpecGroup, ...); a changed one goes on
        if (spec.talents ~= nil or spec.reset) and st.capi then
            local t = type(spec.talents) == "table" and spec.talents or {}
            local now9 = st.capi.get()
            local groups, active = t.groups or 1, t.activeGroup or 1
            if now9.numSpecGroups ~= groups then forward = forward or {}; forward.numSpecGroups = groups end
            if now9.specGroup ~= active then forward = forward or {}; forward.specGroup = active end
        end
        if forward then need(st.capi ~= nil, "ctx.character: challenge, equipmentSets and the talent groups need the C_* state (tests/fake_capi.lua)") end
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
        if forward then
            local ok, evs = pcall(st.capi.set, forward)
            if not ok then error("ctx.character: " .. tostring(evs), 0) end
            for _, e in ipairs(evs) do out[#out + 1] = e end
        end
        return out
    end
    function api.get() return copy(S) end
    function api.reset() S = idle() end
    -- A group of one unit state shared with the harness (the test reads it back): the table itself.
    api.state = function() return S end
    st.character = api
    return d
end
