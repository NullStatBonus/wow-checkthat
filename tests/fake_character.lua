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
local POWER = { WARRIOR = 1, ROGUE = 3, DEATHKNIGHT = 6 }
local POWER_TOKEN = { [0] = "MANA", "RAGE", "FOCUS", "ENERGY", [6] = "RUNIC_POWER" }
local function powerOf(r)
    local id = r.powerType or POWER[r.class] or 0
    return id, POWER_TOKEN[id] or POWER_TOKEN[POWER[r.class] or 0]
end
local function resource(r, kind)
    if not r or kind == nil or kind == powerOf(r) then return r end
    return r.powerByType and r.powerByType[kind]
end

local function need(cond, text) if not cond then error(text, 0) end end
local function isID(n) return type(n) == "number" and n > 0 and n % 1 == 0 end
local function validateMobThreat(rows)
    if rows == nil then return end
    need(type(rows) == "table", "threatByMob needs a table keyed by mob GUID")
    for guid, row in pairs(rows) do
        need(type(guid) == "string" and guid ~= "" and type(row) == "table", "threatByMob needs records keyed by mob GUID")
        for _, key in ipairs({ "status", "leadStatus" }) do
            local value = row[key]
            need(value == nil or value == 0 or (isID(value) and value <= 3), "threatByMob." .. key .. " needs a status from 0 to 3")
        end
        for _, key in ipairs({ "tanking", "leading" }) do
            need(row[key] == nil or type(row[key]) == "boolean", "threatByMob." .. key .. " needs a boolean")
        end
        for _, key in ipairs({ "scaledPct", "rawPct", "value", "percentageOfLead" }) do
            local value = row[key]
            need(value == nil or (type(value) == "number" and value >= 0 and value < math.huge), "threatByMob." .. key .. " needs a nonnegative number")
        end
    end
end
local function recordList(rows, key)
    need(type(rows) == "table", key.." needs a list")
    local count, last = 0, 0
    for i, row in pairs(rows) do
        need(isID(i) and type(row) == "table", key.." needs a list of records")
        count, last = count + 1, math.max(last, i)
    end
    need(count == last, key.." must be a list")
end
local function validateIDs(key,list)
    if list == nil then return end
    need(type(list) == "table",key.." needs a list of IDs")
    local n = 0
    for i,id in pairs(list) do
        need(isID(i) and isID(id),key.." needs positive integer IDs")
        n = n+1
    end
    for i=1,n do need(list[i] ~= nil,key.." needs a dense list") end
end

local function questRewards(q)
    if q.widgetSets ~= nil then
        need(type(q.widgetSets) == "table", "quest.widgetSets needs a map of widget set types to IDs")
        for kind, id in pairs(q.widgetSets) do
            need((kind == 0 or kind == 1 or kind == 2) and isID(id), "quest.widgetSets needs a MapIconUIWidgetSetType and a positive ID")
        end
    end
    for _, key in ipairs({ "hasShortExpirationWarning", "shouldToastCompletion", "inArea", "fromAreaTrigger",
        "hardWatched", "isStory", "isBreadcrumb", "hasLocalPOI" }) do
        need(q[key] == nil or type(q[key]) == "boolean", "quest." .. key .. " must be boolean")
    end
    need(q.poiBlobCount == nil or q.poiBlobCount == 0 or isID(q.poiBlobCount), "quest.poiBlobCount needs a nonnegative integer")
    for _, key in ipairs({ "rewardFavor", "rewardFavorRemaining" }) do
        local value = q[key]
        need(value == nil or (type(value) == "number" and value >= 0 and value < math.huge),
            "quest." .. key .. " must be a nonnegative amount")
    end
    if q.rewardSpellInfo == nil then return end
    need(type(q.rewardSpellInfo) == "table", "quest.rewardSpellInfo needs a table keyed by spell ID")
    validateIDs("quest.rewardSpells", q.rewardSpells)
    local listed = {}
    for _, id in ipairs(q.rewardSpells or {}) do listed[id] = true end
    for id, info in pairs(q.rewardSpellInfo) do
        need(listed[id], "quest.rewardSpellInfo keys must appear in rewardSpells")
        need(isID(id) and type(info) == "table" and type(info.name) == "string" and isID(info.texture),
            "quest.rewardSpellInfo needs a spell ID, name and texture")
        need(type(info.type) == "number" and info.type >= 0 and info.type <= 11 and info.type % 1 == 0,
            "quest.rewardSpellInfo.type must be a QuestCompleteSpellType")
        need(info.garrFollowerID == nil or isID(info.garrFollowerID), "quest.rewardSpellInfo.garrFollowerID must be an ID")
        for _, key in ipairs({ "isTradeskill", "isSpellLearned", "hideSpellLearnText", "isBoostSpell", "genericUnlock" }) do
            if info[key] == nil then info[key] = false end
            need(type(info[key]) == "boolean", "quest.rewardSpellInfo." .. key .. " must be boolean")
        end
    end
end

local function recipeField(r, key)
    if not r then return end
    if r[key] ~= nil then return r[key] end
    return (r.info or {})[key]
end

local function criteriaSpell(q)
    local r = q and q.criteriaSpell
    if r then return r.id, r.name, r.texture, r.finished == true end
end

local function artifactXP(q)
    return q and q.rewardArtifactXP or 0, q and q.artifactCategory
end

local function skillPoints(q)
    local s = q and q.rewardSkill
    if s then return s.name, s.icon, s.points end
end

local function validatePowerByType(rows)
    if rows == nil then return end
    if type(rows) ~= "table" then error("powerByType needs a table", 0) end
    for kind, row in pairs(rows) do
        if not (type(kind) == "number" and kind >= 0 and kind % 1 == 0 and type(row) == "table"
            and type(row.power) == "number" and type(row.maxPower) == "number"
            and row.power > -math.huge and row.power <= row.maxPower
            and row.maxPower >= 0 and row.maxPower < math.huge) then
            error("powerByType needs integer IDs and finite power <= maxPower", 0)
        end
    end
end

local SLOT_NAMES = { AMMOSLOT = 0, HEADSLOT = 1, NECKSLOT = 2, SHOULDERSLOT = 3, SHIRTSLOT = 4, CHESTSLOT = 5, WAISTSLOT = 6, LEGSSLOT = 7,
    FEETSLOT = 8, WRISTSLOT = 9, HANDSSLOT = 10, FINGER0SLOT = 11, FINGER1SLOT = 12, TRINKET0SLOT = 13, TRINKET1SLOT = 14, BACKSLOT = 15,
    MAINHANDSLOT = 16, SECONDARYHANDSLOT = 17, RANGEDSLOT = 18, TABARDSLOT = 19 }
local SLOT_ART = { [0] = "Ammo", "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands", "Finger", "Finger",
    "Trinket", "Trinket", "Chest", "MainHand", "SecondaryHand", "Ranged", "Tabard" }
-- Areas that are single units and the events each area fires. Each name is fired only when the client has the event.
local UNIT_AREAS = { target = "PLAYER_TARGET_CHANGED", focus = "PLAYER_FOCUS_CHANGED", mouseover = "UPDATE_MOUSEOVER_UNIT", pet = "UNIT_PET",
    targettarget = "UNIT_TARGET", softenemy = "PLAYER_SOFT_ENEMY_CHANGED", softfriend = "PLAYER_SOFT_FRIEND_CHANGED",
    softinteract = "PLAYER_SOFT_INTERACT_CHANGED" }
local AREAS = { "player", "equipment", "bags", "auras", "quests", "spellbook", "flyouts", "talents", "actionbars", "group", "invitation", "lockouts", "target", "focus", "mouseover",
    "pet", "targettarget", "money", "reputation", "skills", "professions", "tradeskill", "mail", "guild", "guildInvitation", "currencies", "cooldowns", "cursor",
    "instance", "stats", "rest", "known", "active", "merchant", "trade", "loot", "screen", "location", "input", "cinematic", "markers", "casting", "questgiver", "craft", "trainer",
    "lootRolls", "pvp", "bindings", "channels", "bnet", "mirror", "macros",
    "nameplates", "gossip", "interaction", "talkingHead", "splashScreen", "sounds", "journal", "encounters", "social", "lfg", "challenge", "traits", "secrets", "softenemy", "softfriend", "softinteract", "mirrors", "equipmentSets", "chatBubbles", "raidProfiles", "achievements", "titles", "titleIcons" }

local function atLeast(tiers, amount)
    local best
    for min in pairs(tiers or {}) do
        if type(min) == "number" and min <= amount and (not best or min > best) then best = min end
    end
    if best then return tiers[best] end
end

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
local SECRET_MT = { __metatable = false, __add = secretErr, __sub = secretErr, __mul = secretErr, __div = secretErr, __mod = secretErr,
    __pow = secretErr, __unm = secretErr, __lt = secretErr, __le = secretErr, __concat = secretErr, __len = secretErr,
    __tostring = function() return "<secret>" end }
local function makeSecret(v)
    if SECRET_VALUES[v] then return v end
    local box = setmetatable({}, SECRET_MT)
    SECRET_VALUES[box] = { value = v }
    return box
end
local function isSecRestricted(client, S, flag)
    if client == "era" then return false end
    local s = S.secrets
    if type(s) ~= "table" then return false end
    return s.all == true or (flag ~= nil and s[flag] == true)
end

local function clubInvited(n) return n == 2 or n == 4 end

local chatKinds = { SAY = true, YELL = true, EMOTE = true, WHISPER = true, GUILD = true,
    OFFICER = true, GROUP = true, RAID_WARNING = true, CHANNEL = "channel", CHANNEL_JOIN = "channel",
    CHANNEL_LEAVE = "channel", CHANNEL_NOTICE = "notice", CHANNEL_NOTICE_USER = "channel" }
for kind in ("LOOT MONEY CURRENCY SKILL TRADESKILLS COMBAT_HONOR_GAIN COMBAT_FACTION_CHANGE COMBAT_XP_GAIN COMBAT_MISC_INFO BG_SYSTEM_ALLIANCE BG_SYSTEM_HORDE BG_SYSTEM_NEUTRAL"):gmatch("%S+") do chatKinds[kind] = "notice" end
for kind in ("MONSTER_YELL MONSTER_SAY MONSTER_EMOTE MONSTER_PARTY MONSTER_WHISPER RAID_BOSS_EMOTE RAID_BOSS_WHISPER TEXT_EMOTE WHISPER_INFORM AFK DND"):gmatch("%S+") do chatKinds[kind] = true end
for kind in ("BN_WHISPER BN_WHISPER_INFORM BN BN_INLINE_TOAST_ALERT BN_INLINE_TOAST_BROADCAST"):gmatch("%S+") do
    chatKinds[kind] = "account"
end
chatKinds.COMMUNITIES_CHANNEL, chatKinds.GUILD_ACHIEVEMENT = "channel", true

local function deepEq(a, b, seen)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    seen = seen or {}
    seen[a] = seen[a] or {}
    if seen[a][b] then return true end
    seen[a][b] = true
    for k, x in pairs(a) do if not deepEq(x, b[k], seen) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function mirrorInfo(m)
    return m.timer, m.initial or m.value or 0, m.maxvalue or m.max or 0, m.scale or -1, m.paused or 0, m.label or m.timer
end

local function chatPayload(client, text, channel, index, line)
    local c, msg = channel or {}, line or {}
    local title = line and index and (index .. ". " .. c.name) or c.name or ""
    local payload = { text, msg.name or "", msg.language or "", title, msg.playerName2 or "", "", c.zoneChannelID or 0,
        index or 0, c.name or "", msg.languageID or 0, msg.lineID or c.lineID or 0, msg.guid or "", msg.bnSenderID or 0,
        false, false, false, false }
    if client == "forever" then payload[18] = copy(c.discordInfo or {}) end
    return unpack(payload)
end

local function autocast(s, enabled)
    if not s or not s.autoCastAllowed then return false end
    if enabled == nil then enabled = not s.autoCastEnabled end
    if (not not s.autoCastEnabled) == enabled then return false end
    s.autoCastEnabled = enabled
    return true
end

local function cursorChanged(dispatch, current, previous)
    local types = _G.Enum.UICursorType
    local function kind(row)
        if not row or not row.type then return types.Default end
        if row.type == "action" then return types.ActionBar end
        for name, id in pairs(types) do
            if type(name) == "string" and name:lower() == row.type then return id end
        end
    end
    local function grid(id)
        if id == types.PetAction then return "PET_BAR_" end
        if id == types.Spell or id == types.Macro or id == types.ActionBar then return "ACTIONBAR_" end
    end
    local old, new = kind(previous), kind(current)
    dispatch("CURSOR_CHANGED", new == types.Default, new, old, previous and previous.virtualID or 0)
    local before, after = grid(old), grid(new)
    if before ~= after then
        if before then dispatch(before .. "HIDEGRID") end
        if after then dispatch(after .. "SHOWGRID") end
    end
end

local function castStages(c) return c.stages or (c.empower and c.empower.stages) end
local function empowered(c) return c.channel and castStages(c) and #castStages(c) > 0 or false end

local function continuingCast(c, old, time)
    return old and c.castID and c.castID == old.castID and c.spellID == old.spellID
        and (not not c.channel) == (not not old.channel) and empowered(c) == empowered(old) and time < old.startTime + old.duration
end

local function channelStop(dispatch, unit, cast, cancelled)
    if empowered(cast) then
        local complete = not cancelled and not cast.interruptedBy
        if cast.castBarID ~= nil then
            dispatch("UNIT_SPELLCAST_EMPOWER_STOP", unit, cast.castID, cast.spellID, complete, cast.interruptedBy, cast.castBarID)
        else
            dispatch("UNIT_SPELLCAST_EMPOWER_STOP", unit, cast.castID, cast.spellID, complete, cast.interruptedBy)
        end
        return
    end
    -- Both CastingBarFrame handlers use nil interruptedBy to mean completion.
    if cast.castBarID ~= nil then
        dispatch("UNIT_SPELLCAST_CHANNEL_STOP", unit, cast.castID, cast.spellID, cast.interruptedBy, cast.castBarID)
    else
        dispatch("UNIT_SPELLCAST_CHANNEL_STOP", unit, cast.castID, cast.spellID, cast.interruptedBy)
    end
end

local generatedGroupGUID = setmetatable({}, { __mode = "k" })

local function tabardInteraction(row)
    local kinds = _G.Enum.PlayerInteractionType
    return row and row.type and not row.closed and (row.type == kinds.GuildTabardVendor or row.type == kinds.PersonalTabardVendor)
end

local function tabardCanSave(row)
    return tabardInteraction(row) and row.tabardCanSave == true and not row.tabardSavePending or false
end

local function interactionEvent(dispatch, kind, open, defs)
    dispatch(open and "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kind)
    if kind == _G.Enum.PlayerInteractionType.GuildBanker and defs["C_GuildBank.IsGuildBankEnabled"]() then
        dispatch(open and "GUILDBANKFRAME_OPENED" or "GUILDBANKFRAME_CLOSED")
    end
end

local alertSlots = { 1, 3, 5, 6, 7, 8, 9, 10, 16, 17, 18 }
local function alertStatus(item)
    if item and item.durability == 0 then return 2 end
    return item and item.alertStatus or 0
end

local function averageItemLevel(items)
    local sum = 0
    for slot, item in pairs(items) do
        if slot ~= 4 and slot ~= 19 then sum = sum + (item.itemLevel or 0) end
    end
    return math.floor(sum / 16 * 100 + 0.5) / 100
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
        if type(h) == "table" then r.maxStack = r.maxStack or h.maxStack or (h.info and h.info[8]) end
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
        validatePowerByType(spec.powerByType)
        validateMobThreat(spec.threatByMob)
        for _, key in ipairs({ "hasLoot", "canLoot", "lootInteraction" }) do
            need(spec[key] == nil or type(spec[key]) == "boolean", who .. "." .. key .. " needs a boolean")
        end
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
    local function playerRec(rec)
        rec = rec or S.player
        local name = BASE_NAME or function() return "Tester" end
        local _, file = BASE_CLASS and BASE_CLASS("player")
        local class = rec.class or file or "WARRIOR"
        -- A fresh Warrior has no rage: 0 of 100 (measured, Era 1.15.9 CTProbe v19, level 1; gap U4). The other powers start full.
        local rage = (rec.powerType or POWER[class]) == 1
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
    local function groupRoster(g) -- { { rec, isPlayer, leader, assist, subgroup, index, party } ... } in raid order, the player included
        g = g or S.group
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
    local function unitRec(u, depth)
        if depth and depth > 6 then return end
        u = lower(u)
        if not u then return nil end
        if u == "player" then return playerRec(), "player" end
        if u == "npc" and S.trade and not S.trade.request and S.trade.partner then return S.trade.partner, "npc" end
        local a = UNIT_AREAS[u] and S[u]
        if a then
            if a.guid == guid then return playerRec(), "player" end
            return a, u
        end
        local base = u:match("^(.+)target$")
        if base then
            local source = unitRec(base, (depth or 0) + 1)
            if source and source == S.pet and source.attackTarget then return source.attackTarget, "pettarget" end
            if source and source == S.target and S.targettarget then return S.targettarget, "targettarget" end
            if source and type(source.target) == "string" then return unitRec(source.target, (depth or 0) + 1) end
            return nil
        end
        local slot = u:match("^boss([1-5])$")
        if slot and S.encounters and S.encounters.bosses then
            local boss = S.encounters.bosses[tonumber(slot)]
            if boss then return boss, u end
        end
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
    -- UnitDocumentation: an existing unit can still be loading its model.
    d.IsUnitModelReadyForUI = function(unit)
        local r, key = unitRec(unit)
        if key == "player" then r = S.player end
        return type(r) == "table" and r.exists ~= false and r.modelReady ~= false
    end
    -- The roster entry a unit token names (the player is told by key: playerRec builds a new table each call).
    local function entryOf(u)
        local r, key = unitRec(u)
        if not r then return nil end
        for _, e in ipairs(groupRoster()) do
            if (key == "player" and e.isPlayer) or e.rec == r or (r.guid and e.rec.guid == r.guid) then return e end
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
    onUnit("CanBeRaidTarget", function(r)
        return r.canBeRaidTarget ~= false and r.visible ~= false and not r.outOfPhase
    end, false)
    onUnit("UnitGUID", function(r) return r.guid end)
    onUnit("UnitIsPlayer", function(r) return r.player and true or false end, false)
    local function realm(name) return (lower(name) or ""):gsub("[%s%-']", "") end
    d.UnitIsUnit = function(a, b)
        if same(a, b) then return true end
        -- READY_CHECK carries the initiator's group name instead of a unit
        -- token. Preserve token resolution and reject a different realm.
        if not S.group then return false end
        if lower(b) == "player" then a, b = b, a end
        if lower(a) ~= "player" or type(b) ~= "string" or unitRec(b) then return false end
        local name, server = lower(b):match("^([^%-]+)%-?(.*)$")
        return name == lower(playerRec().name) and (server == "" or realm(server) == realm(S.player.realm or p.realm))
    end
    onUnit("UnitLevel", function(r) return r.level end, 0)
    onUnit("UnitEffectiveLevel", function(r) return r.level end, 0)
    onUnit("UnitSex", function(r) return r.sex or 2 end)
    -- UnitDocumentation distinguishes the legacy UnitSex numbers from Enum.UnitSex.
    d.UnitSexBase = function(u)
        local sex = d.UnitSex(u)
        local values = _G.Enum.UnitSex
        if sex == 2 then return values.Male end
        if sex == 3 then return values.Female end
        if sex == 1 then return values.None end
        return nil
    end
    def("issecretvalue", function(_, v) return SECRET_VALUES[v] ~= nil end)
    def("canaccessvalue", function(_, v) return SECRET_VALUES[v] == nil end)

    -- FrameScriptDocumentation: preserve vararg counts, including trailing nils.
    d.canaccessallvalues = function(...)
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if SECRET_VALUES[v] then return false end
        end
        return true
    end
    d.mapvalues = function(fn, ...)
        local n, values = select("#", ...), { ... }
        for i = 1, n do values[i] = fn(values[i]) end
        return unpack(values, 1, n)
    end
    d.dumpobject = function(value)
        local mt = getmetatable(value)
        local dump = type(mt) == "table" and rawget(mt, "__dump")
        if type(dump) == "function" then return (dump(value)) end
        return nil
    end
    d["table.removemulti"] = function(t, pos, count)
        local n = #t
        pos, count = pos or n, count or 1
        if pos < 1 or pos > n or count <= 0 then return end
        count = math.min(count, n - pos + 1)
        local removed = {}
        for i = 1, count do removed[i] = t[pos+i-1] end
        for i = pos, n-count do t[i] = t[i+count] end
        for i = n-count+1, n do t[i] = nil end
        return unpack(removed, 1, count)
    end
    d["table.setn"] = function() error("'setn' is obsolete", 2) end
    if client == "forever" then
        -- FrameScriptDocumentation. Preserve shared keys and cycles, including function aliases.
        d.securecopy = function(value, opts)
            opts = opts or {}
            local seen, limit = {}, opts.maxTraversalDepth or 100
            local function clone(v, depth)
                if v == nil or SECRET_VALUES[v] then return v end
                if seen[v] then return seen[v] end
                if type(v) == "function" and opts.wrapUntrustedFunctions ~= false then
                    seen[v] = function(...) return v(...) end
                    return seen[v]
                end
                if type(v) ~= "table" then return v end
                if rawget(v, "_frames8") == st.frames then
                    if opts.permitScriptObjects then return v end
                    error("securecopy cannot copy script objects", 2)
                end
                if depth > limit then error("securecopy exceeded maxTraversalDepth", 2) end
                local out = {}
                seen[v] = out
                for key, item in next, v do out[clone(key, depth+1)] = clone(item, depth+1) end
                return out
            end
            return clone(value, 0)
        end
    end
    d.secretwrap = function(...)
        local values = {}
        for i = 1, select("#", ...) do values[i] = makeSecret(select(i, ...)) end
        return unpack(values, 1, select("#", ...))
    end
    d.scrub = function(...)
        local values = { ... }
        for i = 1, select("#", ...) do
            local v = values[i]
            local kind = type(v)
            if SECRET_VALUES[v] or (kind ~= "number" and kind ~= "string" and kind ~= "boolean") then values[i] = nil end
        end
        return unpack(values, 1, select("#", ...))
    end
    d.scrubsecretvalues = function(...)
        local values = { ... }
        for i = 1, select("#", ...) do if SECRET_VALUES[values[i]] then values[i] = nil end end
        return unpack(values, 1, select("#", ...))
    end
    d["C_CurveUtil.EvaluateColorFromBoolean"] = function(condition, yes, no)
        local secret = SECRET_VALUES[condition]
        if secret then condition = secret.value end
        local color = condition and yes or no
        local result = _G.CreateColor(color.r, color.g, color.b, color.a)
        if secret then result.r, result.g, result.b, result.a = d.secretwrap(result.r, result.g, result.b, result.a) end
        return result
    end
    onUnit("UnitHealth", function(r)
        local v = r.dead and 0 or r.health
        return isSecRestricted(client, S, "health") and makeSecret(v) or v
    end, 0)
    onUnit("UnitHealthMax", function(r) return r.maxHealth end, 0)
    if client == "era" then
        -- Original Era UI shows percentages for units whose exact health was hidden.
        onUnit("ShouldKnowUnitHealth", function(r, unit)
            if r.shouldKnowHealth ~= nil then return r.shouldKnowHealth == true end
            return same(unit, "player") or same(unit, "pet") or entryOf(unit) ~= nil
        end, false)
        onUnit("UnitIsCivilian", function(r) return r.civilian == true end, false)
        onUnit("UnitIgnoresVehicleComboPoints", function(r) return r.ignoresVehicleComboPoints == true end, false)
        onUnit("UnitVehicleSkinType", function(r) return r.vehicleSkinType end)
    end
    d.UnitHealthPercent = function(unit, _, curve)
        local r = unitRec(unit)
        local pct = r and (r.maxHealth > 0 and (r.dead and 0 or r.health) / r.maxHealth or 0) or 0
        if type(curve) == "table" and type(curve.Evaluate) == "function" then return curve:Evaluate(pct) end
        return pct
    end -- a ratio: measured, Era 1.15.9 (gap U4)
    def("UnitPower", function(before, u, kind)
        local r = unitRec(u)
        if not r then return 0 end
        r = resource(r, kind)
        local v = r and r.power or 0
        return isSecRestricted(client, S, "power") and makeSecret(v) or v
    end)
    def("UnitPowerMax", function(before, u, kind)
        local r = resource(unitRec(u), kind)
        return r and r.maxPower or 0
    end)
    onUnit("UnitPowerPercent", function(r, _, kind, unmodified, curve)
        r = resource(r, kind)
        local ratio = r and r.maxPower > 0 and r.power / r.maxPower or 0
        if curve then return curve:Evaluate(ratio) end
        return ratio
    end, 0)
    onUnit("UnitPowerType", function(r) local id, token = powerOf(r); return id, token end)
    onUnit("UnitIsDead", function(r) return r.dead and true or false end, false)
    onUnit("UnitIsGhost", function(r) return r.ghost and true or false end, false)
    onUnit("UnitIsDeadOrGhost", function(r) return (r.dead or r.ghost) and true or false end, false)
    onUnit("UnitAffectingCombat", function(r, u) if lower(u) == "player" then return st.combat or r.combat and true or false end; return r.combat and true or false end, false)
    onUnit("UnitIsConnected", function(r) return r.connected ~= false end, false)
    onUnit("UnitIsAFK", function(r) return r.afk and true or false end, false)
    onUnit("UnitIsPVP", function(r) return r.pvp and true or false end, false)
    onUnit("PlayerIsPVPInactive", function(r) return r.pvpInactive == true end, false)
    onUnit("UnitIsUnconscious", function(r) return r.unconscious == true end, false)
    onUnit("UnitIsControlling", function(r) return r.controlling == true end, false)
    onUnit("WorldLootObjectExists", function(r) return r.worldLootObject == true end, false)
    onUnit("UnitInVehicleHidesPetFrame", function(r) return r.vehicle == true and r.vehicleHidesPet == true end, false)
    onUnit("UnitTargetsVehicleInRaidUI", function(r) return r.vehicle == true and r.targetsVehicleInRaidUI == true end, false)
    d.PetUsesPetFrame = function() return S.pet ~= nil and S.pet.usesPetFrame == true end
    onUnit("IsUnitModelReadyForUI", function(r, unit)
        if same(unit, "player") then r = S.player end
        return r.modelReady ~= false and r.connected ~= false and not r.outOfPhase
    end, false)
    d.IsTargetLoose = function() return (S.target or {}).loose == true end
    d.GetCollapsingStarCost = function() return S.player.collapsingStarCost or 0 end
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
    -- UnitDocumentation and the unit popup: look up a species or check duel eligibility.
    onUnit("UnitBattlePetSpeciesID", function(r) return r.battlePetSpeciesID end)
    onUnit("UnitIsOtherPlayersBattlePet", function(r) return r.otherPlayersBattlePet == true end, false)
    def("UnitCanPetBattle", function(before, unit, target)
        local a, b = unitRec(unit), unitRec(target)
        return a ~= nil and b ~= nil and a.canPetBattle == true and b.canPetBattle == true and not same(unit, target)
    end)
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
    -- UnitDocumentation.lua distinguishes player-like NPCs, player
    -- minions and real players. A controlled unit can have several tokens.
    d.UnitIsHumanPlayer = function(u, partyIndex)
        local r = unitRec(u or partyIndex and "party" .. partyIndex)
        return r ~= nil and r.player == true and not r.ai and not r.npcAsPlayer
    end
    d.UnitCanCooperate = function(a, b)
        local x, y = unitRec(a), unitRec(b)
        return x ~= nil and y ~= nil and hostile(x) == hostile(y) and not x.outOfPhase and not y.outOfPhase and y.cooperative ~= false
    end
    d.UnitIsOwnerOrControllerOfUnit = function(owner, unit)
        local r = unitRec(unit)
        if not r then return false end
        return same(owner, r.owner) or same(owner, r.controller) or same(owner, "player") and same(unit, "pet")
    end
    onUnit("UnitIsMinion", function(r, u)
        return r.minion == true or r.otherPlayersPet == true or same(u, "pet") or d.UnitIsPlayer(r.owner)
    end, false)
    onUnit("UnitCreatureID", function(r)
        if r.player then return end
        if r.npcID then return r.npcID end
        if type(r.guid) == "string" then return tonumber((r.guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))) end
    end)
    onUnit("UnitTreatAsPlayerForDisplay", function(r) return r.player or r.npcAsPlayer == true end, false)
    onUnit("UnitShouldDisplayName", function(r) return r.showName ~= false end, false)
    onUnit("UnitWidgetSet", function(r) return r.widgetSet end)
    onUnit("UnitVehicleSeatCount", function(r) return #(r.seats or {}) end, 0)
    onUnit("UnitVehicleSkin", function(r) return r.vehicleSkin end)
    onUnit("UnitVehicleSeatInfo", function(r, _, index)
        local seat = r.seats and r.seats[index]
        if seat then return seat.controlType, seat.occupantName, seat.serverName, seat.ejectable, seat.canSwitchSeats end
    end)
    onUnit("UnitPartialPower", function(r, _, kind, unmodified)
        r = resource(r, kind)
        if not r then return 0 end
        return unmodified and r.rawPartialPower or r.partialPower or 0
    end, 0)
    onUnit("UnitTrialXP", function(r) return r.trialXP or 0 end, 0)
    onUnit("UnitTrialBankedLevels", function(r) return r.bankedLevels or 0, r.bankedLevelXP or 0, r.bankedLevelMaxXP or 0 end)
    onUnit("UnitCharacterPoints", function(r, u)
        if same(u, "player") then return d.GetUnspentTalentPoints() end
        return r.characterPoints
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
        for i, plate in ipairs(S.nameplates or {}) do if plate.guid == g then return "nameplate" .. i end end
        if S.targettarget and S.targettarget.guid == g then return "targettarget" end
        for slot, boss in pairs(S.encounters and S.encounters.bosses or {}) do
            if boss.guid == g then return "boss" .. slot end
        end
        for _, u in ipairs({ "softenemy", "softfriend", "softinteract" }) do
            if S[u] and S[u].guid == g then return u end
        end
    end)
    -- MainActionBarFrame queries the interaction offered by the addressed unit.
    onUnit("UnitHasLootInteraction", function(r) return r.lootInteraction == true end, false)
    -- PlayerScriptDocumentation: known units report loot and eligibility separately.
    d.CanLootUnit = function(targetGUID)
        local r = unitRec(d.UnitTokenFromGUID(targetGUID))
        if not r then return end
        local hasLoot = r.hasLoot == true
        return hasLoot, hasLoot and r.canLoot == true
    end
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
    d.IsPlayerNeutral = function() return d.UnitFactionGroup("player") == "Neutral" end

    -- ===== group =====
    -- PartyInfoDocumentation: an omitted category selects the active party. The fixture holds one roster.
    local function inGroup(category) return S.group ~= nil and (category == nil or category == S.group.category) end
    local function inRaid() return S.group ~= nil and S.group.type == "raid" end
    d.IsInGroup = inGroup
    -- PartyUtil excludes world PvP parties independently of instance type and LFG category.
    d.IsPartyWorldPVP = function() return S.group ~= nil and S.group.worldPVP == true end
    d.GroupHasOfflineMember = function(category)
        if inGroup(category) then
            for _, member in ipairs(S.group.members) do
                if member.connected == false then return true end
            end
        end
        return false
    end
    d.IsInRaid = function(category) return inGroup(category) and inRaid() end
    d.GetNumGroupMembers = function(category) return inGroup(category) and #S.group.members + 1 or 0 end
    d.GetNumSubgroupMembers = function(category)
        if not inGroup(category) then return 0 end
        if not inRaid() then return #S.group.members end
        local mine, n = (S.group.player and S.group.player.subgroup) or 1, 0
        for _, m in ipairs(S.group.members) do if (m.subgroup or 1) == mine then n = n + 1 end end
        return n
    end
    d.UnitInParty = function(u) return entryOf(u) ~= nil end
    d.UnitInRaid = function(u)
        if not inRaid() then return nil end
        local e = entryOf(u)
        if e then return e.index end
    end
    d.UnitPlayerOrPetInParty = d.UnitInParty
    d.UnitIsGroupLeader = function(u) local e = entryOf(u); return e ~= nil and e.leader and true or false end
    d.UnitIsGroupAssistant = function(u) local e = entryOf(u); return e ~= nil and inRaid() and (e.assist or (not e.leader and S.group.everyoneAssist)) and true or false end
    d.UnitGroupRolesAssigned = function(u) local r = unitRec(u); return r and r.role or "NONE" end
    d.IsEveryoneAssistant = function() return S.group ~= nil and S.group.everyoneAssist and true or false end
    d.GetRaidRosterInfo = function(i)
        if not inRaid() then return nil end
        for _, e in ipairs(groupRoster()) do
            if e.index == i then
                local r = e.rec
                local rank = e.leader and 2 or (e.assist and 1 or 0)
                local assigned = e.isPlayer and S.group.player or r
                local raidRole = assigned.mainTank and "MAINTANK" or assigned.mainAssist and "MAINASSIST" or r.raidRole
                local master = not not r.masterLooter
                if S.group.lootMethod ~= nil then
                    master = select(3, d["C_PartyInfo.GetLootMethod"]()) == i
                end
                return r.name, rank, e.subgroup, r.level or level, r.class and classLocal(r.class) or nil, r.class, r.zone or env.profile and env.profile.zone or "Stormwind City",
                    r.connected ~= false, (r.dead and true or false), raidRole, master, r.role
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
    -- EssenceFramePlayer.lua queries both rates for a specific resource.
    -- The older regenBase/regenCombat fields describe the current power.
    d.GetPowerRegenForPowerType = function(kind)
        local stats = S.stats
        local pair = stats.powerRegen and stats.powerRegen[kind]
        if pair then return pair[1], pair[2] end
        if kind == powerOf(playerRec()) and (stats.regenBase or stats.regenCombat) then return stats.regenBase, stats.regenCombat end
        if kind == 0 and stats.manaRegen then return d.GetManaRegen() end
    end
    d.GetPowerRegen = function()
        local base, combat = d.GetPowerRegenForPowerType(powerOf(playerRec()))
        return base or 0, combat or 0
    end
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
    st.inWorld = st.loggedIn
    d.IsPlayerInWorld = function() return st.inWorld end
    d.GetSessionTime = function() return st.now and st.now - st.sessionStart or 0 end
    d.GetRealmID = function() return (S.player.realmID) or 1 end
    d.GetNativeRealmID = function() return S.player.nativeRealmID or d.GetRealmID() end
    d.SelectedRealmName = function() return S.player.selectedRealmName or _G.GetRealmName() end
    def("GetLocale", function(before) return st.activeLocale and st.activeLocale() or before() end, true)
    d.GetTickTime = function() return S.player.tick or (1 / 32) end

    -- ===== equipment =====
    local function worn(unit, slot)
        if lower(unit) ~= "player" then return nil end
        local bag = tonumber(slot) and tonumber(slot) > 19 and S.bags[tonumber(slot) - 19]
        return bag and bag.item or S.equipment[tonumber(slot)]
    end
    d.GetInventoryItemLink = function(u, slot) local i = worn(u, slot); return i and i.link end
    d.GetInventoryItemID = function(u, slot) local i = worn(u, slot); return i and i.id end
    d.GetInventoryItemTexture = function(u, slot) local i = worn(u, slot); return i and i.texture end
    d.GetInventoryItemCount = function(u, slot) local i = worn(u, slot); return i and i.count or 0 end
    d.GetInventoryItemQuality = function(u, slot) local i = worn(u, slot); return i and i.quality end
    d.GetInventoryItemBroken = function(u, slot)
        local i = worn(u, slot)
        return i and i.durability == 0 or false
    end
    d.GetInventoryItemEquippedUnusable = function(u, slot)
        local i = worn(u, slot)
        return i and i.usable == false or false
    end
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
    -- DurabilityFrame indexes the silhouette, not the inventory slots.
    d.GetInventoryAlertStatus = function(index)
        return alertStatus(S.equipment[alertSlots[index]])
    end
    -- PaperDollFrame distinguishes a visible slot (which may contain a relic)
    -- from a ranged weapon, and dual wield capability from the actual loadout.
    do
        local function kind(slot)
            local it = S.equipment[slot]
            if it then return it.equipLoc or select(4, _G.C_Item.GetItemInfoInstant(it.id)) end
        end
        local function weapon(slot)
            local k = kind(slot)
            return k == "INVTYPE_WEAPON" or k == "INVTYPE_WEAPONMAINHAND" or k == "INVTYPE_WEAPONOFFHAND" or k == "INVTYPE_2HWEAPON"
        end
        d.CanDualWield = function() return S.player.dualWield == true end
        d.IsDualWielding = function() return weapon(16) and weapon(17) end
        d.IsRangedWeapon = function()
            local k = kind(18)
            return k == "INVTYPE_RANGED" or k == "INVTYPE_RANGEDRIGHT" or k == "INVTYPE_THROWN"
        end
        local function paper(name, fn) d["C_PaperDollInfo." .. name] = fn end
        paper("OffhandHasWeapon", function() return weapon(17) end)
        paper("AmmoNeeded", function() return S.player.ammoNeeded == true end)
        paper("GetMinItemLevel", function() return S.player.minItemLevel end)
        paper("IsInventorySlotEnabled", function(name)
            local slot = SLOT_NAMES[name:upper()]
            return slot ~= nil and not (S.player.disabledSlots or {})[slot]
        end)
        paper("GetInventorySlotInfoForInvSlot", function(slot)
            local names = { [0] = "Ammo", "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
                "Finger0", "Finger1", "Trinket0", "Trinket1", "Back", "MainHand", "SecondaryHand", "Ranged", "Tabard" }
            if names[slot] then
                local name = names[slot] .. "Slot"
                local id, icon, relic = d.GetInventorySlotInfo(name)
                return id, icon, relic, name
            end
        end)
        -- The UI converts the armor fraction to percent. Supply the scaling
        -- constant for each attacker level rather than assuming a client curve.
        local function mitigation(armor, attacker)
            local k = ((S.stats or {}).armorConstants or {})[attacker]
            if armor <= 0 then return 0 end
            if k and k > 0 then return math.min(0.75, armor / (armor + k)) end
        end
        paper("GetArmorEffectiveness", mitigation)
        paper("GetArmorEffectivenessAgainstTarget", function(armor)
            local target = unitRec("target")
            if target and target.level then return mitigation(armor, target.level) end
            return nil
        end)
        paper("GetStaggerPercentage", function(unit)
            local u = unitRec(unit) or {}
            return u.staggerPercentage or 0, S.target and u.staggerAgainstTarget or nil
        end)
        paper("GetInspectGuildInfo", function(unit)
            local u, token = unitRec(unit)
            if token == "player" and S.guild then
                return S.guild.achievementPoints or 0, #(S.guild.members or {}), S.guild.name, S.guild.realm
            end
            if u and u.guildName then return u.guildPoints or 0, u.guildMembers or 0, u.guildName, u.guildRealm end
        end)
        paper("GetInspectAzeriteItemEmpoweredChoices", function(unit, slot)
            local u, token = unitRec(unit)
            local choices = u and (u.azeriteChoices or {})[slot]
            if choices then return copy(choices) end
            local item = token == "player" and S.equipment[slot]
            if item and item.selectedPowers then
                local powers = {}
                for id, active in pairs(item.selectedPowers) do if active then powers[#powers + 1] = id end end
                table.sort(powers)
                return powers
            end
        end)
        for name, key in pairs({ GetInspectRatedBGData = "ratedBG", GetInspectRatedBGBlitzData = "ratedBGBlitz",
            GetInspectRatedSoloShuffleData = "ratedSoloShuffle" }) do
            paper(name, function()
                local u = S.inspecting and unitRec(S.inspecting)
                local row = copy(u and u[key] or {})
                row.rating = row.rating or 0
                if key == "ratedBG" then row.played, row.won = row.played or 0, row.won or 0
                else
                    row.gamesPlayed, row.gamesWon = row.gamesPlayed or 0, row.gamesWon or 0
                    row.roundsPlayed, row.roundsWon = row.roundsPlayed or 0, row.roundsWon or 0
                end
                return row
            end)
        end

        d["C_PaperDollInfo.OffhandHasShield"] = function() return kind(17) == "INVTYPE_SHIELD" end
        d["C_PaperDollInfo.IsRangedSlotShown"] = function()
            if S.player.rangedSlotShown ~= nil then return S.player.rangedSlotShown == true end
            return S.equipment[18] ~= nil
        end
        d["C_PaperDollInfo.GetInspectItemLevel"] = function(unit)
            local u = unitRec(unit)
            if u and u.inspectItemLevel then return u.inspectItemLevel end
            if unit == "player" then return (d.GetAverageItemLevel()) end
            return 0
        end
    end
    d.HasWandEquipped = function()
        local it = S.equipment[18]
        if not it then return false end
        local class, sub = select(6, _G.C_Item.GetItemInfoInstant(it.id))
        return (it.classID or class) == 2 and (it.subClassID or sub) == 19
    end
    d["C_PaperDollInfo.GetInventorySlotInfo"] = function(name)
        if SLOT_NAMES[name:upper()] then return d.GetInventorySlotInfo(name) end
    end
    d.IsInventoryItemProfessionBag = function(unit, slot)
        local bag = unit == "player" and slot > 19 and S.bags[slot - 19]
        return bag and (bag.bagType or 0) ~= 0 or false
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
    -- MainMenuBarBagButtons.lua (Classic and Camelot). Use only a configured
    -- keyring bag: Forever's Keyring enum also names the legacy -1 bank container.
    do
        local function ring() return bagOf(_G.Enum.BagIndex.Keyring) end
        d.IsKeyRingEnabled = function()
            if S.player.keyringEnabled ~= nil then return S.player.keyringEnabled == true end
            local b = ring()
            return b ~= nil and b.size > 0
        end
        d["C_ActionBar.ShouldShowKeyring"] = d.IsKeyRingEnabled
        -- MainMenuBar.lua and Camelot MainMenuBarBagButtons.lua trigger the
        -- keyring tutorial on bag updates when the player has a key.
        d.HasKey = function()
            local b = ring()
            return b ~= nil and next(b.slots) ~= nil
        end
        d.GetKeyRingSize = function()
            local b = ring()
            if not b then return 0 end
            local last, count = 0, 0
            for slot = 1, b.size do
                if b.slots[slot] then last, count = slot, count + 1 end
            end
            if last % 4 == 0 and count < last then return last end
            return math.min(b.size, last + 4 - last % 4)
        end
    end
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
    d["C_Container.GetBagName"] = function(bag)
        local b = bagOf(bag)
        local wornBag = bag > 0 and bag <= 4 and worn("player", 19 + bag)
        return (b and b.name) or (bag == 0 and rawget(_G, "BACKPACK")) or (wornBag and wornBag.name) or nil
    end
    do
        local function filtered(i)
            return S.itemSearch ~= nil and not tostring(i.name):lower():find(S.itemSearch, 1, true)
        end
        d["C_Container.HasContainerItem"] = function(bag, slot) return slotItem(bag, slot) ~= nil end
        d["C_Container.GetContainerFreeSlots"] = function(bag)
            if not bagOf(bag) and bag ~= -1 then return end
            local slots = {}
            for i = 1, bagSize(bag) do if not slotItem(bag, i) then slots[#slots + 1] = i end end
            return slots
        end
        d["C_Container.GetContainerItemDurability"] = function(bag, slot)
            local it = slotItem(bag, slot)
            if it and it.maxDurability then return it.durability or it.maxDurability, it.maxDurability end
        end
        d["C_Container.IsContainerFiltered"] = function(bag)
            local b = bagOf(bag)
            if not b or not S.itemSearch then return false end
            for _, it in pairs(b.slots) do if not filtered(it) then return false end end
            return true
        end
        d["C_Container.SetBagPortraitTexture"] = function(texture, bag)
            local b = bagOf(bag)
            local item = b and b.item or (bag > 0 and worn("player", 19 + bag))
            texture:SetTexture(type(item) == "table" and item.texture or (b and b.texture) or nil)
        end
        d["C_Container.IsBagSlotFlagEnabledOnOtherBankBags"] = function(bag, flag)
            local offset = rawget(_G, "ITEM_INVENTORY_BANK_BAG_OFFSET") or 4
            for id = offset + 1, offset + (rawget(_G, "NUM_BANKBAGSLOTS") or 6) do
                if id ~= bag and d["C_Container.GetBagSlotFlag"](id, flag) then return true end
            end
            return false
        end
        d["C_Container.GetContainerItemInfo"] = function(bag, slot)
            local i = slotItem(bag, slot)
            if not i then return nil end
            return { iconFileID = i.texture, stackCount = i.count, isLocked = i.locked and true or false, quality = i.quality, isReadable = i.readable and true or false,
                hasLoot = i.lootable and true or false, hyperlink = i.link, isFiltered = filtered(i), hasNoValue = i.noValue and true or false, itemID = i.id,
                isBound = i.bound and true or false }
        end
        d.GetContainerItemInfo = function(bag, slot)
            local i = slotItem(bag, slot)
            if not i then return nil end
            return i.texture, i.count, i.locked and true or false, i.quality, i.readable and true or false, i.lootable and true or false, i.link, filtered(i),
                i.noValue and true or false, i.id, i.bound and true or false
        end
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

    -- ===== auras =====
    -- AuraUtil.lua switches its provider in response to this event, leaving real aura data untouched.
    d["C_UnitAuras.SwitchAuraDataProvider"] = function()
        S.editAuras = not S.editAuras
        st.fireEvent("AURA_DATA_PROVIDER_SWITCH", not S.editAuras)
    end
    d["C_UnitAuras.ResetAuraDataProvider"] = function()
        if S.editAuras then d["C_UnitAuras.SwitchAuraDataProvider"]() end
    end
    if client == "forever" then
        -- AuraContainerUtilDocumentation and Blizzard_CustomAuraButton.lua.
        d["C_AuraContainerUtil.ProcessCustomAuraButtonApplicationBarOptions"] = function(options)
            assert(type(options) == "table" and type(options.maxApplications) == "number", "maxApplications must be a number")
            return { maxApplications = options.maxApplications, minApplications = options.minApplications or 0,
                interpolation = options.interpolation }
        end
        d["C_AuraContainerUtil.ProcessCustomAuraButtonApplicationCountOptions"] = function(options)
            return { formatter = options and options.formatter }
        end
        d["C_AuraContainerUtil.ProcessCustomAuraButtonCasterNameOptions"] = function(options)
            options = options or {}
            return { showRealmName = options.showRealmName == true, useClassColors = options.useClassColors == true }
        end
        local function dispelVisibility(options)
            return { showWhenHarmful = options.showWhenHarmful ~= false, showWhenHelpful = options.showWhenHelpful == true,
                showWithoutDispelType = options.showWithoutDispelType == true }
        end
        d["C_AuraContainerUtil.ProcessCustomAuraButtonDispelTypeTextOptions"] = function(options)
            options = options or {}
            local result = dispelVisibility(options)
            result.customDispelTextMap = copy(options.customDispelTextMap)
            return result
        end
        d["C_AuraContainerUtil.ProcessCustomAuraButtonDispelTypeTextureOptions"] = function(options)
            options = options or {}
            local result = dispelVisibility(options)
            result.showAlways = options.showAlways == true
            result.stealableFilter = options.stealableFilter
            result.style = options.style or _G.Enum.CustomAuraButtonDispelTypeTextureStyle.BorderWithIcon
            result.customDispelColorCurve = options.customDispelColorCurve
            if options.customDispelAssetMap then
                result.customDispelAssetMap = {}
                for kind, asset in pairs(options.customDispelAssetMap) do
                    local coords = asset.texCoords
                    result.customDispelAssetMap[kind] = {
                        asset = asset.asset, useAtlasSize = asset.useAtlasSize == true,
                        texCoords = coords and { left = coords.left or 0, right = coords.right or 1,
                            top = coords.top or 0, bottom = coords.bottom or 1 },
                    }
                end
            end
            if options.customDispelColorMap then
                result.customDispelColorMap = {}
                for kind, color in pairs(options.customDispelColorMap) do
                    result.customDispelColorMap[kind] = _G.CreateColor(color.r, color.g, color.b, 1)
                end
            end
            return result
        end
        d["C_AuraContainerUtil.ProcessCustomAuraButtonDurationBarOptions"] = function(options)
            options = options or {}
            return { interpolation = options.interpolation, direction = options.direction }
        end
    end
    d["C_AuraContainerUtil.ProcessCustomAuraButtonDurationTextOptions"] = function(options)
        options = options or {}
        local result = { binding = options.binding, textFormat = copy(options.textFormat), textColor = copy(options.textColor) }
        if not result.textFormat then result.textFormatter = options.textFormatter end
        return result
    end
    -- CombatLogConstantsDocumentation, Shared/CombatLogFilters.lua and Deprecated_CombatLog.lua.
    d["C_CombatLog.DoesObjectMatchFilter"] = function(flags, filter)
        if not flags or not filter or filter == 0 then return false end
        for _, mask in ipairs({ 15, 240, 768, 64512, 4294901760 }) do
            local wanted = bit.band(mask, filter)
            if wanted ~= 0 and bit.band(flags, wanted) == 0 then return false end
        end
        return true
    end
    d.CombatLog_Object_IsA = d["C_CombatLog.DoesObjectMatchFilter"]
    local function auraList(unit) local r, key = unitRec(unit); if not r then return {} end; return S.auras[key] or {} end
    local function accepts(a, filter, whenNone)
        filter = type(filter) == "string" and filter:upper() or ""
        local h, hf = filter:find("HELPFUL", 1, true), filter:find("HARMFUL", 1, true)
        if not h and not hf then if whenNone == "helpful" then h = true end end
        if h and not hf and a.harmful then return false end
        if hf and not h and not a.harmful then return false end
        if filter:find("PLAYER", 1, true) and a.source ~= "player" and a.source ~= "pet" then return false end
        if filter:find("RAID", 1, true) and a.raid ~= true then return false end
        if filter:find("CANCELABLE", 1, true) then
            local cancelable = not a.harmful and a.cancelable ~= false
            if cancelable == (filter:find("NOT_CANCELABLE", 1, true) ~= nil) then return false end
        end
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
    -- UnitAuraDocumentation, unsorted instance IDs use the same filtered list as GetUnitAuras.
    d["C_UnitAuras.GetUnitAuraInstanceIDs"] = function(u, f, max)
        local ids, list = {}, auraList(u)
        for i, slot in ipairs(slots(u, f, max)) do ids[i] = list[slot].instanceID end
        return ids
    end
    d["C_UnitAuras.WantsAlteredForm"] = function(u)
        local r = unitRec(u)
        return r ~= nil and r.wantsAlteredForm == true
    end
    d.UnitAuraSlots = function(u, f, max) local s = slots(u, f, max); return nil, unpack(s) end
    d["C_UnitAuras.GetAuraSlots"] = d.UnitAuraSlots
    d.UnitAuraBySlot = function(u, slot) return tuple(auraList(u)[slot]) end
    d["C_UnitAuras.GetAuraDataBySlot"] = function(u, slot) return auraData(u, auraList(u)[slot]) end
    local function auraInstance(u, id)
        for _, a in ipairs(auraList(u)) do if a.instanceID == id then return a end end
    end
    d["C_UnitAuras.GetAuraDataByAuraInstanceID"] = function(u, id) return auraData(u, auraInstance(u, id)) end
    d["C_UnitAuras.GetAuraApplicationDisplayCount"] = function(u, id, min, max)
        local a = auraInstance(u, id)
        if not a or a.count < (min or 2) then return "" end
        return max and a.count > max and "*" or tostring(a.count)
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
            out[#out + 1] = { type = t.type, left = t.left, right = t.right, color = t.color or { 1, 1, 1 }, rightColor = t.right ~= nil and (t.rightColor or { 1, 1, 1 }) or nil }
        end
        return out
    end
    local function itemTip(it)
        if not it then return nil end
        local lines = tipLines({ left = it.name, color = QRGB[it.quality] or QRGB[1] }, it.tooltip)
        lines.item = { id = it.id, name = it.name, link = it.link, equipLoc = it.equipLoc }
        return lines
    end
    local tipSource = {}
    do
        local function auraTip(a)
            if not a then return nil end
            local gold = { 1, client == "forever" and 0.824 or 0.82, 0 }
            local first = { left = a.name, color = gold }
            if client == "forever" and a.dispelName then first.right, first.rightColor = a.dispelName, gold end
            return tipLines(first, a.tooltip)
        end
        tipSource.aura = auraTip
        -- TooltipDataHandler maps setters to the same records as C_TooltipInfo.
        function tipSource.title(row)
            if row and row.name and not row.header then
                return tipLines({ left = row.name, color = { 1, 0.82, 0 } }, row.tooltip or { row.description })
            end
        end
        for method, filter in pairs({ SetUnitAuraByAuraInstanceID = "", SetUnitBuffByAuraInstanceID = "HELPFUL", SetUnitDebuffByAuraInstanceID = "HARMFUL" }) do
            tipSource[method] = function(unit, id, extra)
                local a = auraInstance(unit, id)
                if a and accepts(a, filter) and accepts(a, extra) then return auraTip(a), a end
            end
        end
        tipSource.SetTrainerService = function(i)
            local name = _G.GetTrainerServiceInfo(i)
            if name then return tipSource.title({ name = name, description = _G.GetTrainerServiceDescription(i) }) end
        end
        tipSource.SetEquipmentSet = function(value)
            local sets = _G.C_EquipmentSet
            local id = type(value) == "string" and sets.GetEquipmentSetID(value) or value
            return tipSource.title({ name = sets.GetEquipmentSetInfo(id) })
        end
        tipSource.SetTrackingSpell = function()
            local m = _G.C_Minimap
            if m and m.GetNumTrackingTypes then
                for i = 1, m.GetNumTrackingTypes() do
                    local info = m.GetTrackingInfo(i)
                    if info and info.active then return tipSource.title(info) end
                end
            end
            return tipSource.title(S.player.trackingSpell)
        end
        -- kind "inventory" (unit, slot), "bag" (bag, slot) or "aura" (unit, index, filter, whenNone); nil is no such thing.
        if st.frames then
            st.frames.charTooltip = function(kind, a, b, c, whenNone)
                if kind == "inventory" then
                    local lines = itemTip(worn(a, b))
                    if lines then lines.item.slot = b end
                    return lines
                end
                if kind == "bag" then return itemTip(slotItem(a, b)) end
                if kind == "aura" then return auraTip(pick(a, tonumber(b), c, whenNone)) end
                if tipSource[kind] then return tipSource[kind](a, b, c) end
            end
        end

    end

    -- ===== quests =====
    -- Selection and abandon pins use storage indices. Only public row numbers skip collapsed sections.
    local function questRow(index, toStorage)
        if not index then return nil end
        local hidden, row = false, 0
        for i, q in ipairs(S.quests) do
            if q.header or not hidden then
                row = row + 1
                if (toStorage and row or i) == index then return toStorage and i or row end
            end
            if q.header then hidden = q.collapsed end
        end
        return nil
    end
    local function logEntry(i) return S.quests[questRow(i, true)] end
    local function counts()
        local entries, quests, hidden = 0, 0, false
        for _, q in ipairs(S.quests) do
            if q.header or not hidden then entries = entries + 1 end
            if q.header then hidden = q.collapsed else quests = quests + 1 end
        end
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
    -- QuestTaskInfoDocumentation and QuestLogDocumentation. Era QuestTimerMixin consumes seconds as varargs.
    local function task(q) return q ~= nil and (q.isTask == true or q.isWorldQuest == true) end
    local function onMap(q) return q.mapID ~= nil and q.mapID == (S.questMapID or (S.location and S.location.mapID)) end
    do
        local function timeLeft(q)
            if q and q.expiresAt then return math.max(0, math.ceil(q.expiresAt - now())) end
        end
        d.GetQuestLogTimeLeft = function(i)
            if i ~= nil then return timeLeft(logEntry(i)) end
            if S.quests.selected then return timeLeft(S.quests[S.quests.selected]) end
            if S.quests.selectedQuestID then return timeLeft(select(2,byId(S.quests.selectedQuestID))) end
            return nil
        end
        d["C_QuestLog.GetQuestTimers"] = function()
            local out = {}
            for _, q in ipairs(S.quests) do
                local t = timeLeft(q)
                if t and t > 0 then out[#out + 1] = { questID = q.id, questTimer = t } end
            end
            return out
        end
        d.GetQuestTimers = function()
            local out = {}
            for i, t in ipairs(d["C_QuestLog.GetQuestTimers"]()) do out[i] = t.questTimer end
            return unpack(out)
        end
        d["C_TaskQuest.GetQuestTimeLeftSeconds"] = function(id) local _, q = byId(id); if task(q) then return timeLeft(q) end end
        d["C_TaskQuest.GetQuestTimeLeftMinutes"] = function(id)
            local t = d["C_TaskQuest.GetQuestTimeLeftSeconds"](id)
            if t then return math.ceil(t / 60) end
        end
        local function activeTask(q) return task(q) and timeLeft(q) ~= 0 end
        d["C_TaskQuest.IsActive"] = function(id) local _, q = byId(id); return activeTask(q) end
        -- BonusObjectiveTracker reads all five results. WorldQuestObjectiveTracker sorts the first two.
        d.GetTasksTable = function()
            local ids = {}
            for _, q in ipairs(S.quests) do
                if q.id and not q.header and activeTask(q) then ids[#ids+1] = q.id end
            end
            return ids
        end
        d.GetTaskInfo = function(id)
            local _, q = byId(id)
            if activeTask(q) then
                return q.inArea == true, onMap(q), #(q.objectives or {}), q.title, q.displayAsObjective == true
            end
        end
        d["C_TaskQuest.GetQuestInfoByQuestID"] = function(id)
            local _, q = byId(id)
            if task(q) then return q.title, q.factionID, q.capped == true, q.displayAsObjective == true end
        end
        d["C_TaskQuest.GetQuestLocation"] = function(id, map)
            local _, q = byId(id)
            if task(q) and map == q.mapID then return q.x, q.y end
        end
        d["C_QuestLog.IsWorldQuest"] = function(id) local _, q = byId(id); return q ~= nil and q.isWorldQuest == true end
        d["C_QuestLog.SetMapForQuestPOIs"] = function(map) S.questMapID = map end
        d["C_QuestLog.GetMapForQuestPOIs"] = function() return S.questMapID or (S.location and S.location.mapID) end
        d.GetQuestUiMapID = function(id, ignoreWaypoints)
            local _, q = byId(id)
            if q then return not ignoreWaypoints and q.waypoint and q.waypoint.mapID or q.mapID end
        end
        d["C_QuestLog.GetNextWaypoint"] = function(id)
            local _, q = byId(id)
            local w = q and q.waypoint
            if w then return w.mapID, w.x, w.y end
        end
        d["C_QuestLog.GetNextWaypointForMap"] = function(id, map)
            local m, x, y = d["C_QuestLog.GetNextWaypoint"](id)
            if m and map == m then return x, y end
        end
        local function pois(map, tasks)
            local out = {}
            for _, q in ipairs(S.quests) do
                if not q.header and task(q) == tasks and q.mapID == map and q.x and q.y and timeLeft(q) ~= 0 then
                    out[#out + 1] = { questID = q.id, mapID = map, x = q.x, y = q.y, numObjectives = #(q.objectives or {}),
                        childDepth = 0, questTagType = q.questTagType, isQuestStart = false, isDaily = q.daily == true, inProgress = true, isMapIndicatorQuest = q.isMapIndicatorQuest == true }
                end
            end
            return out
        end
        d["C_TaskQuest.GetQuestsOnMap"] = function(map) return pois(map, true) end
        d["C_QuestLog.GetQuestsOnMap"] = function(map) return pois(map, false) end
    end
    d["C_QuestLog.GetInfo"] = function(i)
        local q = logEntry(i)
        if not q then return nil end
        local info = { title = q.title, questLogIndex = i, questID = q.id or 0, campaignID = q.campaignID or 0, level = q.level or level, difficultyLevel = q.difficultyLevel or q.level or level,
            suggestedGroup = q.suggestedGroup or 0, frequency = q.frequency or 0, isHeader = q.header and true or false, isCollapsed = q.collapsed and true or false,
            startEvent = false, isTask = task(q), isBounty = q.isBounty == true, isStory = q.isStory == true, isScaling = false, isOnMap = onMap(q), hasLocalPOI = onMap(q) and q.x ~= nil and q.y ~= nil,
            isHidden = q.hidden and true or false, isAutoComplete = q.isAutoComplete == true, overridesSortOrder = false, readyForTranslation = false }
        if client == "forever" then
            info.questClassification,info.useMinimalHeader = q.classification,q.useMinimalHeader
            info.headerSortKey = q.headerSortKey or (q.header and q.title or nil)
        end
        return info
    end
    d.GetQuestLogIndexByID = function(id) return questRow((byId(id))) or 0 end
    d["C_QuestLog.GetLogIndexForQuestID"] = function(id) return questRow((byId(id))) end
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
    -- Blizzard_GameTooltip/Mainline/GameTooltip.lua uses the quest ID and one-based objective index.
    d.GetQuestObjectiveInfo = function(id, index)
        local _, q = byId(id)
        local o = q and objectives(q)[index]
        if o then return o.text, o.type, o.finished, o.numFulfilled, o.numRequired end
    end
    do
        local function objectiveEntry(i)
            if i == nil and S.quests.selected then return S.quests[S.quests.selected] end
            if i == nil and S.quests.selectedQuestID then return select(2,byId(S.quests.selectedQuestID)) end
            return logEntry(i or 1)
        end
        d.GetNumQuestLeaderBoards = function(i) local q = objectiveEntry(i); return q and #(q.objectives or {}) or 0 end
        d.GetQuestLogLeaderBoard = function(n, i)
            local q = objectiveEntry(i); local o = q and q.objectives and q.objectives[n]
            if o then return o.text, o.type or "monster", o.done and true or false end
        end
    end
    local function removeQuest(index)
        local qs = S.quests
        local removed = table.remove(qs, index)
        for _, key in ipairs({ "selected", "abandon" }) do
            local i = qs[key]
            if i == index then qs[key] = nil
            elseif type(i) == "number" and i > index then qs[key] = i - 1 end
        end
        if removed.id == qs.selectedQuestID then qs.selectedQuestID = nil end
        if removed.id and removed.id == qs.abandonID then qs.abandonID = 0 end
    end
    d["C_QuestLog.GetNumQuestObjectives"] = function(id)
        local _, q = byId(id)
        return q and #(q.objectives or {}) or 0
    end
    d["C_QuestLog.GetQuestIDForLogIndex"] = function(i)
        local q = logEntry(i)
        if q and not q.header then return q.id end
    end
    -- ObjectiveTracker sorts on zone changes. Keep the log order within each group of watched quests.
    d["C_QuestLog.SortQuestWatches"] = function() S.quests.watchMap = _G.C_Map.GetBestMapForUnit("player") end
    local function watched()
        local out, others = {}, {}
        for i, q in ipairs(S.quests) do
            if q.watched and not q.header then
                if S.quests.watchMap and q.mapID ~= S.quests.watchMap then others[#others + 1] = i else out[#out + 1] = i end
            end
        end
        for _, i in ipairs(others) do out[#out + 1] = i end
        return out
    end
    d.GetQuestSortIndex = function(row)
        local i = questRow(row, true)
        if not i then return end
        for n = i, 1, -1 do if S.quests[n].header then return questRow(n) end end
    end
    d.GetQuestGreenRange = function() return S.player.questTrivialRange or (client == "forever" and 4 or nil) end
    d["C_QuestLog.GetTrivialRange"] = d.GetQuestGreenRange
    d.UnitQuestTrivialLevelRange = function(u) local r = unitRec(u); return r and r.questTrivialRange end
    onUnit("UnitQuestTrivialLevelRangeScaling", function(r) return r.questTrivialRangeScaling or 0 end, 0)
    d.GetNumQuestWatches = function() return #watched() end
    d["C_QuestLog.GetNumQuestWatches"] = d.GetNumQuestWatches
    d["C_QuestLog.GetQuestIDForQuestWatchIndex"] = function(n)
        local q = S.quests[watched()[n]]
        return q and q.id
    end
    -- Era CTProbe: 18 slots for a tracked quest, no values for an absent watch.
    -- Last three flags are unnamed. Preserve their observed false defaults.
    d.GetQuestWatchInfo = function(n)
        local index = watched()[n]
        local q = S.quests[index]
        if not q then return end
        local poi = q.hasLocalPOI
        if poi == nil then poi = onMap(q) and q.x ~= nil and q.y ~= nil end
        local flags = q.watchFlags or {}
        return q.id, q.title, questRow(index), #(q.objectives or {}), q.requiredMoney or 0,
            q.failed and -1 or (complete(q) and 1 or nil), q.startEvent == true, q.isAutoComplete == true,
            q.failureTime, q.timeElapsed, q.questType or 0, task(q), q.isStory == true, onMap(q), poi,
            flags[1] == true, flags[2] == true, flags[3] == true
    end
    d.GetQuestIndexForWatch = function(n) return questRow(watched()[n]) end
    d.IsQuestWatched = function(i) local q = logEntry(i); return q ~= nil and not q.header and q.watched and true or false end
    if client == "era" then
        d.IsQuestHardWatched = function(i)
            local q = logEntry(i)
            return q ~= nil and not q.header and q.watched == true and q.hardWatched ~= false
        end
    end
    d.GetQuestLogSelectedID = function() local q = S.quests[S.quests.selected]; return q and q.id end
    d.GetQuestLogSelection = function() return questRow(S.quests.selected) or 0 end
    d.GetQuestLink = function(id) -- Era takes the log index, the current client the quest id
        local q = logEntry(id)
        if not (q and q.id) then local _; _, q = byId(id) end
        if q and q.id then return ("|cffffff00|Hquest:%d:%d|h[%s]|h|r"):format(q.id, q.level or level, q.title) end
    end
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
            isOffSpec = s.offSpec == true or S.spellbook.tabs[line].offSpecID ~= nil, skillLineIndex = line }
    end
    d["C_SpellBook.GetNumSpellBookSkillLines"] = function() local _, t = book(); return #t end
    d["C_SpellBook.GetSpellBookSkillLineInfo"] = function(i)
        local _, t = book(); t = t[i]
        local tab = S.spellbook.tabs[i]
        if t then return { name = t.name, iconID = t.texture, itemIndexOffset = t.offset, numSpellBookItems = t.n,
            isGuild = tab.isGuild == true, shouldHide = tab.shouldHide == true, specID = tab.specID, offSpecID = tab.offSpecID } end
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
    -- Classic TalentFrameBase.lua subtracts pending points from the budget.
    -- A prereq is the tier and column of another talent in the same tab.
    local function preview(t)
        local n = 0
        for _, x in ipairs(t and t.talents or {}) do n = n + (x.preview or 0) end
        return n
    end
    local function meets(t, req, pending)
        for _, x in ipairs(t.talents) do
            if x.tier == req.tier and x.column == req.column then
                return (x.rank or 0) + (pending and x.preview or 0) >= (req.rank or x.maxRank or 1)
            end
        end
        return false
    end
    local function eligible(t, x, pending)
        for _, req in ipairs(x.prereqs or {}) do if not meets(t, req, pending) then return false end end
        return true
    end
    def("GetNumTalentTabs", function(before) local t = trees(); if t then return #t end; return before and before() or 0 end)
    def("GetTalentTabInfo", function(before, i)
        local t = tab(i)
        if t then return t.name, t.icon or QM, spent(t), t.fileName or t.name, preview(t) end
        if not trees() and before then return before(i) end
    end)
    d.GetNumTalents = function(i) local t = tab(i); return t and #(t.talents or {}) or 0 end
    local function talentName(x) return x.name or ("Talent " .. tostring(x.id or "")) end
    d.GetTalentInfo = function(i, j)
        local t = tab(i); local x = t and t.talents and t.talents[j]
        if x then return talentName(x), x.icon or QM, x.tier or 1, x.column or 1, x.rank or 0, x.maxRank or 1, false, eligible(t, x), (x.rank or 0) + (x.preview or 0), eligible(t, x, true) end
    end
    d.GetTalentLink = function(i, j) local t = tab(i); local x = t and t.talents and t.talents[j]; if x and x.id then return ("|cff4e96f7|Htalent:%d:%d|h[%s]|h|r"):format(x.id, x.rank or 0, talentName(x)) end end
    d.GetUnspentTalentPoints = function() return S.talents and S.talents.unspent or 0 end
    d.GetNumUnspentTalents = d.GetUnspentTalentPoints
    d.GetTalentPrereqs = function(i, j)
        local t, out = tab(i), {}
        local x = t and t.talents and t.talents[j]
        for _, req in ipairs(x and x.prereqs or {}) do
            out[#out + 1], out[#out + 2], out[#out + 3] = req.tier, req.column, meets(t, req)
        end
        return unpack(out)
    end
    d.GetPreviewTalentPointsSpent = function(i) return preview(tab(i)) end
    d.GetGroupPreviewTalentPointsSpent = function(pet, group)
        if pet or group and group ~= st.capi.get().specGroup then return 0 end
        local n = 0
        for _, t in ipairs(trees() or {}) do n = n + preview(t) end
        return n
    end
    d.AddPreviewTalentPoints = function(i, j, delta, pet, group)
        local t = tab(i)
        local x = t and t.talents and t.talents[j]
        if not x or pet or group and group ~= st.capi.get().specGroup or type(delta) ~= "number" or delta % 1 ~= 0 then return end
        local old = x.preview or 0
        local cap = (x.maxRank or 5) - (x.rank or 0)
        if S.talents.unspent then cap = math.min(cap, S.talents.unspent - d.GetGroupPreviewTalentPointsSpent() + old) end
        x.preview = math.max(0, math.min(cap, old + delta))
        for _, y in ipairs(t.talents) do
            if (y.preview or 0) > 0 and not eligible(t, y, true) then x.preview = old; return end
        end
        S.talentPreview = S.talentPreview or {}
        S.talentPreview[i .. ":" .. j] = x.preview
        if st.fireEvent then st.fireEvent("PREVIEW_TALENT_POINTS_CHANGED", i, j, x.preview) end
    end
    d.ResetPreviewTalentPoints = function(i, pet, group)
        local t = tab(i)
        if not t or pet or group and group ~= st.capi.get().specGroup then return end
        for j, x in ipairs(t.talents or {}) do
            x.preview = nil
            if S.talentPreview then S.talentPreview[i .. ":" .. j] = nil end
        end
    end
    d.ResetGroupPreviewTalentPoints = function(pet, group)
        for i in ipairs(trees() or {}) do d.ResetPreviewTalentPoints(i, pet, group) end
    end
    d.LearnPreviewTalents = function(pet)
        local n = d.GetGroupPreviewTalentPointsSpent(pet)
        if n == 0 or n > d.GetUnspentTalentPoints() then return end
        for _, t in ipairs(trees()) do
            for _, x in ipairs(t.talents or {}) do
                if x.preview then x.rank, x.preview = (x.rank or 0) + x.preview, nil end
            end
        end
        S.talentPreview = nil
        S.talents.unspent = S.talents.unspent - n
        if st.fireEvent then st.fireEvent("CHARACTER_POINTS_CHANGED", -n) end
    end
    -- SpecializationSharedDocumentation. A fixture can select the system independently of invested points.
    d.GetSpecializationSystem = function()
        local t = S.talents or {}
        if t.system ~= nil then return t.system end
        if _G.GetNumTalentTabs then return _G.Enum.SpecializationSystem.TalentTab end
        return _G.Enum.SpecializationSystem.ChrSpecialization
    end
    d["C_SpecializationInfo.IsSpecSelectionEnabled"] = function(classID)
        local enabled = (S.talents or {}).selectionEnabled or {}
        if enabled[classID] ~= nil then return enabled[classID] end
        return d.GetSpecializationSystem() == _G.Enum.SpecializationSystem.ChrSpecialization
            and _G.C_SpecializationInfo.GetNumSpecializationsForClassID(classID) > 0
    end
    d.CheckTalentMasterDist = function() return (S.talents or {}).masterInRange == true end
    d.ConfirmTalentWipe = function()
        local t = S.talents
        if not d.CheckTalentMasterDist() or not t.wipePending then return end
        local cost = t.wipeCost or 0
        if cost < 0 or cost > S.money then return end
        local refund = 0
        for _, tree in ipairs(trees() or {}) do
            refund = refund + spent(tree)
            for _, talent in ipairs(tree.talents or {}) do talent.rank, talent.preview = 0, nil end
        end
        t.unspent, t.wipePending, S.talentPreview = d.GetUnspentTalentPoints() + refund, false, nil
        if cost > 0 then S.money = S.money - cost; st.fireEvent("PLAYER_MONEY") end
        st.fireEvent("CHARACTER_POINTS_CHANGED", refund)
        st.fireEvent("PLAYER_TALENT_UPDATE")
    end
    d["C_SpecializationInfo.CanPlayerUseTalentUI"] = function()
        local t = S.talents or {}
        if t.canUseUI ~= nil then return t.canUseUI, t.failureReason or "" end
        return trees() ~= nil and #trees() > 0, t.failureReason or ""
    end
    d.GetTalentTreeRoles = function(i) local t = tab(i); if t then return t.role, t.secondaryRole end end
    d.GetMaxTalentTier = function() return #(S.talents and S.talents.tiers or {}) end
    d.GetTalentTierInfo = function(i)
        local t = S.talents and S.talents.tiers and S.talents.tiers[i]
        if t then return (S.player.level or level) >= t.level, t.column, t.level end
    end
    d.GetNextTalentLevel = function(current)
        for _, t in ipairs(S.talents and S.talents.tiers or {}) do if t.level > (current or S.player.level or level) then return t.level end end
    end
    d.SetLootSpecialization = function(id)
        if type(id) ~= "number" or id < 0 or id % 1 ~= 0 then return end
        S.player.lootSpecID = id
        if st.fireEvent then st.fireEvent("PLAYER_LOOT_SPEC_UPDATED") end
    end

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
    d.GetActionCharges = function(slot) local a = action(slot); if a and a.charges then return a.charges, a.maxCharges or a.charges, 0, 0, 1 end end

    -- Blizzard_DeprecatedActionBar/Deprecated_ActionBar.lua delegates these global queries to C_ActionBar.
    d["C_ActionBar.GetActionText"] = function(slot)
        local text = d.GetActionText(slot)
        if text ~= nil then return text end
    end
    d["C_ActionBar.GetActionUseCount"] = d.GetActionCount
    d["C_ActionBar.IsUsableAction"] = d.IsUsableAction
    d["C_ActionBar.IsItemAction"] = function(slot)
        local a = action(slot)
        return a ~= nil and a.type == "item"
    end
    d["C_ActionBar.IsEquippedAction"] = function(slot)
        local a = action(slot)
        if a and a.type == "item" then
            for _, it in pairs(S.equipment) do if it.id == a.id then return true end end
        end
        return false
    end
    d.IsItemAction = d["C_ActionBar.IsItemAction"]
    d.IsEquippedAction = d["C_ActionBar.IsEquippedAction"]
    -- Blizzard_ActionBar/Shared/ActionButton.lua resolves an item action's spell before comparing spell IDs.
    d["C_ActionBar.GetSpell"] = function(slot)
        local a = action(slot)
        if not a then return end
        if a.type == "spell" then return a.id end
        if a.type == "item" then
            local item = items[a.id]
            if type(item) == "table" and item.spellID then return item.spellID end
        end
    end
    -- ActionBarFrameDocumentation.lua: matching action slot indices, or no return. Sort for repeatable tests.
    do
        local function findSlots(rows, set, test)
            local slots = {}
            for slot, a in pairs(rows or {}) do
                if (client == "era" or set == nil or set == 3 or (a.barSet or 1) == set) and test(a) then
                    slots[#slots + 1] = slot
                end
            end
            if #slots > 0 then table.sort(slots); return slots end
        end
        local function search(name, fn)
            d["C_ActionBar." .. name] = fn
            d["C_ActionBar.Has" .. name:gsub("^Find", ""):gsub("^Get", "")] = function(...) return fn(...) ~= nil end
        end
        search("FindSpellActionButtons", function(spell, set)
            local id = spellKey(spell)
            return findSlots(S.actionbars, set, function(a) return a.type == "spell" and (a.baseSpellID or a.id) == id end)
        end)
        search("FindAssistedCombatActionButtons", function(set)
            return findSlots(S.actionbars, set, function(a) return a.assisted == true end)
        end)
        search("FindFlyoutActionButtons", function(id, set)
            return findSlots(S.actionbars, set, function(a) return a.type == "flyout" and a.id == id end)
        end)
        search("FindPetActionButtons", function(id, set)
            return findSlots(S.actionbars, set, function(a) return a.type == "petaction" and a.id == id end)
        end)
        -- ActionButtonUtil distinguishes the pet command ID from its spell ID.
        search("GetPetActionPetBarIndices", function(id, set)
            return findSlots(S.pet and S.pet.actions, set, function(a) return a.actionID == id end)
        end)
        d["C_ActionBar.GetActionLossOfControlCooldown"] = function(slot)
            local info = _G.C_ActionBar.GetActionLossOfControlCooldownInfo(slot)
            if info then return info.startTime, info.duration end
        end
        d.GetActionLossOfControlCooldown = d["C_ActionBar.GetActionLossOfControlCooldown"]
        d["C_ActionBar.GetBonusBarIndexForSlot"] = function(slot) return (action(slot) or {}).bonusBarIndex end
        d["C_ActionBar.GetItemActionOnEquipSpellID"] = function(slot)
            local a = action(slot)
            if a and a.type == "item" then return a.onEquipSpellID or (items[a.id] or {}).onEquipSpellID end
            return nil
        end
        d["C_ActionBar.GetProfessionQuality"] = function(slot)
            local a = action(slot)
            return a and (a.professionQuality or (a.type == "item" and items[a.id] or {}).professionQuality)
        end
        d["C_ActionBar.UsesActionText"] = function(slot)
            local a = action(slot)
            return a ~= nil and a.usesText ~= false and (a.usesText == true or a.type == "macro" or a.text ~= nil)
        end
        d["C_ActionBar.IsInterruptAction"] = function(slot) return (action(slot) or {}).interrupt == true end
        d["C_ActionBar.IsHighestSpellRank"] = function(spell)
            local id = spellKey(spell)
            for _, a in pairs(S.actionbars) do
                if a.type == "spell" and a.id == id then return a.highestRank ~= false end
            end
            return spells[id] ~= nil and spells[id].highestRank ~= false
        end
        for name, field in pairs({ IsHarmfulAction = "harmful", IsHelpfulAction = "helpful" }) do
            d["C_ActionBar." .. name] = function(slot, useNeutral)
                local a = action(slot)
                if not a then return false end
                if useNeutral and a.neutral then return true end
                if a[field] ~= nil then return a[field] == true end
                local id = d["C_ActionBar.GetSpell"](slot)
                local f = field == "harmful" and _G.C_Spell.IsSpellHarmful or _G.C_Spell.IsSpellHelpful
                return id ~= nil and f(id) == true
            end
        end
        d["C_ActionBar.ForceUpdateAction"] = function(slot, suppress)
            if not suppress and st.fireEvent then st.fireEvent("ACTIONBAR_SLOT_CHANGED", slot) end
        end
    end

    -- ===== reputation, skills, professions, tradeskill =====
    local function fire(name, ...)
        if st.fireEvent then
            local ok, err = st.fireEvent(name, ...)
            if ok == nil and err ~= nil then
                local h = rawget(_G, "geterrorhandler")
                if type(h) == "function" then pcall(h(), err) end
            end
        end
    end
    -- NewItemsDocumentation and ContainerFrame: the highlight belongs to a copy.
    d["C_NewItems.IsNewItem"] = function(bag, slot)
        local it = slotItem(bag, slot)
        return it and it.isNew == true or false
    end
    d["C_NewItems.RemoveNewItem"] = function(bag, slot)
        local it = slotItem(bag, slot)
        if it and it.isNew then it.isNew = nil; fire("BAG_NEW_ITEMS_UPDATED") end
    end
    d["C_NewItems.ClearAll"] = function()
        local changed
        for _, bag in pairs(S.bags) do
            for _, it in pairs(bag.slots) do
                if it.isNew then it.isNew, changed = nil, true end
            end
        end
        if changed then fire("BAG_NEW_ITEMS_UPDATED") end
    end
    do
        local function removeCancelableAura(unit, row)
            if not row or not accepts(row, "CANCELABLE") then return end
            local rows = auraList(unit)
            for i, aura in ipairs(rows) do
                if aura == row then
                    table.remove(rows, i)
                    fire("UNIT_AURA", unit, { isFullUpdate = row.instanceID == nil,
                        removedAuraInstanceIDs = row.instanceID and { row.instanceID } or nil })
                    if row.powerBarID then fire("UNIT_POWER_BAR_TIMER_UPDATE", unit) end
                    return
                end
            end
        end
        -- BuffFrame and SecureTemplates supply an index in the caller's filtered list.
        d.CancelUnitBuff = function(unit, index, filter)
            if same(unit, "player") then removeCancelableAura(unit, pick(unit, index, filter, "helpful")) end
        end
        d.CancelSpellByName = function(name)
            if type(name) ~= "string" or name == "" then return end
            local key = name:lower()
            for _, aura in ipairs(auraList("player")) do
                if aura.name and aura.name:lower() == key and accepts(aura, "CANCELABLE") then
                    removeCancelableAura("player", aura)
                    return
                end
            end
        end
        d["C_UnitAuras.CancelAuraByInstanceID"] = function(u, id)
            if not (same(u, "player") or same(u, "pet") or same(u, "vehicle")) then return end
            for _, a in ipairs(auraList(u)) do
                if a.instanceID == id and accepts(a, "CANCELABLE") then
                    removeCancelableAura(u, a)
                    return
                end
            end
        end
    end
    do
        -- Indices address visible rows. ID, watch and selection queries refer to the underlying records.
        -- An addon commonly scans every row after an update. Rebuild once per changed list.
        local visible = setmetatable({}, { __mode = "k" })
        local function visibleRows(rows)
            if not rows then return {} end
            if visible[rows] then return visible[rows] end
            local out, hidden, nested = {}, false, false
            local rep = rows == S.reputation.factions and S.reputation
            local inactive = {}
            for i, row in ipairs(rows) do
                if row.header and not row.child then hidden, nested = false, false end
                if not row.child or row.header then nested = false end
                local filter = rows == S.currencies.list and S.currencies.filter
                local show = not filter or filter == 0 or row.header or row.discovered ~= false or filter == 2 and row.isAccountTransferable
                if rep and not row.header then
                    show = (rep.showLegacy ~= false or not row.legacy) and
                        (rep.sortType ~= 1 or row.accountWide) and (rep.sortType ~= 2 or not row.accountWide)
                end
                if show and not hidden and not nested then
                    local list = rep and row.active == false and inactive or out
                    list[#list + 1] = i
                end
                if row.header then
                    local closed = row.collapsed == true or row.expanded == false
                    if row.child then nested = closed else hidden = closed end
                end
            end
            for _, n in ipairs(inactive) do out[#out + 1] = n end
            visible[rows] = out
            return out
        end
        do
            local function rows() return S.reputation.factions or {} end
            local function index(i) return visibleRows(rows())[i] end
            local function byID(id)
                for i, f in ipairs(rows()) do if id and f.id == id then return f, i end end
            end
            local function legacy(f, i)
                if not f then return nil end
                return f.name, f.description or "", f.standingID or 4, f.min or 0, f.max or 3000, f.value or 0, f.atWar == true,
                    f.canToggleAtWar == true, f.header == true, f.collapsed == true, f.hasRep == true, S.reputation.watched == i,
                    f.child == true, f.id, f.hasBonusRepGain == true, f.canSetInactive == true
            end
            local function data(f, i)
                if not f then return nil end
                return { factionID = f.id or 0, name = f.name, description = f.description or "", reaction = f.standingID or 4,
                    currentReactionThreshold = f.min or 0, nextReactionThreshold = f.max or 3000, currentStanding = f.value or 0,
                    atWarWith = f.atWar == true, canToggleAtWar = f.canToggleAtWar == true, isChild = f.child == true,
                    isHeader = f.header == true, isHeaderWithRep = f.header == true and f.hasRep == true,
                    isCollapsed = f.collapsed == true, isWatched = S.reputation.watched == i, hasBonusRepGain = f.hasBonusRepGain == true,
                    canSetInactive = f.canSetInactive == true, isAccountWide = f.accountWide == true }
            end
            d.GetNumFactions = function() return #visibleRows(rows()) end
            d.GetFactionInfo = function(i) local n = index(i); return legacy(rows()[n], n) end
            d.GetFactionInfoByID = function(id) return legacy(byID(id)) end
            d["C_Reputation.GetFactionDataByIndex"] = function(i) local n = index(i); return data(rows()[n], n) end
            d["C_Reputation.GetFactionDataByID"] = function(id) return data(byID(id)) end
            d["C_Reputation.GetWatchedFactionData"] = function() local n = S.reputation.watched; return data(rows()[n], n) end
            d.GetWatchedFactionInfo = function()
                local f = rows()[S.reputation.watched]
                if f then return f.name, f.standingID or 4, f.min or 0, f.max or 3000, f.value or 0, f.id end
            end
            local function setWatch(n)
                local f = rows()[n]
                if n and (not f or f.header and not f.hasRep) then return end
                if S.reputation.watched ~= n then S.reputation.watched = n; fire("UPDATE_FACTION") end
            end
            d.SetWatchedFactionIndex = function(i)
                local n = index(i)
                if i == 0 or n then setWatch(n) end
            end
            d["C_Reputation.SetWatchedFactionByIndex"] = d.SetWatchedFactionIndex
            d["C_Reputation.SetWatchedFactionByID"] = function(id)
                local _, n = byID(id)
                if id == 0 or n then setWatch(n) end
            end
            d.SetSelectedFaction = function(i) S.reputation.selected = index(i) end
            d.GetSelectedFaction = function()
                for i, n in ipairs(visibleRows(rows())) do if n == S.reputation.selected then return i end end
                return 0
            end
            local function fold(i, closed)
                local n, changed = index(i), false
                for j, f in ipairs(rows()) do
                    if f.header and (i == 0 or j == n) and (f.collapsed == true) ~= closed then
                        f.collapsed, changed = closed, true
                    end
                end
                if changed then visible[rows()] = nil; fire("UPDATE_FACTION") end
            end
            d.ExpandFactionHeader = function(i) fold(i, false) end
            d.CollapseFactionHeader = function(i) fold(i, true) end
            d.ExpandAllFactionHeaders = function() fold(0, false) end
            d.CollapseAllFactionHeaders = function() fold(0, true) end
            for _, name in ipairs({ "GetNumFactions", "SetSelectedFaction", "GetSelectedFaction", "CollapseFactionHeader",
                "ExpandFactionHeader", "ExpandAllFactionHeaders", "CollapseAllFactionHeaders" }) do
                d["C_Reputation." .. name] = d[name]
            end
            local function paragon(id) local f = byID(id); return f and f.paragon end
            -- ReputationInfoDocumentation and Camelot ReputationFrame: sort indices refer to visible rows.
            d["C_Reputation.IsAccountWideReputation"] = function(id)
                local f = byID(id)
                return f ~= nil and f.accountWide == true
            end
            d["C_Reputation.RequestFactionParagonPreloadRewardData"] = function(id)
                local p = paragon(id)
                if p and p.rewardQuestID then d["C_TaskQuest.RequestPreloadRewardData"](p.rewardQuestID) end
            end
            local function changed()
                visible[rows()] = nil
                fire("UPDATE_FACTION")
            end
            d["C_Reputation.GetGuildRepExpirationTime"] = function() return S.reputation.guildRepExpirationTime end
            d["C_Reputation.GetReputationSortType"] = function() return S.reputation.sortType or 0 end
            d["C_Reputation.SetReputationSortType"] = function(value)
                if (value == 0 or value == 1 or value == 2) and value ~= (S.reputation.sortType or 0) then
                    S.reputation.sortType = value
                    changed()
                end
            end
            d["C_Reputation.AreLegacyReputationsShown"] = function() return S.reputation.showLegacy ~= false end
            d["C_Reputation.SetLegacyReputationsShown"] = function(show)
                if show ~= (S.reputation.showLegacy ~= false) then
                    S.reputation.showLegacy = show
                    changed()
                end
            end
            d["C_Reputation.IsFactionActive"] = function(i)
                local f = rows()[index(i)]
                return f ~= nil and f.active ~= false
            end
            d.IsFactionInactive = function(i)
                local f = rows()[index(i)]
                return f ~= nil and f.active == false
            end
            local function setActive(i, active)
                local f = rows()[index(i)]
                if not f or active == (f.active ~= false) then return end
                -- Era's checkbox is available for faction rows without the modern capability flag.
                if f.canSetInactive or client == "era" and (not f.header or f.hasRep) then
                    f.active = active
                    changed()
                end
            end
            d["C_Reputation.SetFactionActive"] = setActive
            d.SetFactionActive = function(i) setActive(i, true) end
            d.SetFactionInactive = function(i) setActive(i, false) end
            d.FactionToggleAtWar = function(i)
                local f = rows()[index(i)]
                if f and f.canToggleAtWar then f.atWar = not f.atWar; fire("UPDATE_FACTION") end
            end
            d["C_Reputation.ToggleFactionAtWar"] = d.FactionToggleAtWar
            d["C_Reputation.IsFactionParagon"] = function(id) return paragon(id) ~= nil end
            d["C_Reputation.IsFactionParagonForCurrentPlayer"] = function(id)
                local p = paragon(id)
                return p ~= nil and not p.tooLowLevelForParagon and p.eligible ~= false
            end
            d["C_Reputation.GetFactionParagonInfo"] = function(id)
                local p = paragon(id)
                if p then return p.currentValue, p.threshold, p.rewardQuestID, p.hasRewardPending == true,
                    p.tooLowLevelForParagon == true, p.paragonStorageLevel end
            end
            d["C_Reputation.IsMajorFaction"] = function(id) local f = byID(id); return f ~= nil and f.major ~= nil end
            d["C_MajorFactions.GetMajorFactionData"] = function(id)
                local f = byID(id)
                if not f or not f.major then return nil end
                local m = copy(f.major)
                m.factionID, m.name = id, m.name or f.name
                return m
            end
            d["C_MajorFactions.GetCurrentRenownLevel"] = function(id)
                local f = byID(id)
                return f and f.major and f.major.renownLevel
            end
            d["C_MajorFactions.HasMaximumRenown"] = function(id)
                local f = byID(id)
                local m = f and f.major
                return m and m.maxLevel and m.renownLevel and m.renownLevel >= m.maxLevel or false
            end
            -- MajorFactionsDocumentation, Camelot PVPRankFrame and LegacyRewardTrack.
            local function major(id)
                local f = byID(id)
                return f and f.major
            end
            d["C_MajorFactions.GetMajorFactionIDs"] = function(expansionID)
                local out = {}
                for _, f in ipairs(rows()) do
                    if f.major and (expansionID == nil or f.major.expansionID == expansionID) then out[#out + 1] = f.id end
                end
                return out
            end
            d["C_MajorFactions.GetRenownNPCFactionID"] = function() return S.reputation.renownNPCFactionID or 0 end
            local function renown(m)
                return { renownLevel = m.renownLevel or 0, renownReputationEarned = m.renownReputationEarned or 0,
                    renownLevelThreshold = m.renownLevelThreshold or 0 }
            end
            d["C_MajorFactions.GetMajorFactionRenownInfo"] = function(id)
                local m = major(id)
                return m and renown(m)
            end
            d["C_MajorFactions.GetMajorFactionProgressionInfo"] = function(id)
                local m = major(id)
                if not m then return nil end
                local out = renown(m)
                out.maxLevel, out.weekNumber = m.maxLevel or 0, m.weekNumber or 0
                out.previousWeekProgressiveMaxLevel = m.previousWeekProgressiveMaxLevel or 0
                out.currentWeekProgressiveMaxLevel = m.currentWeekProgressiveMaxLevel or out.maxLevel
                return out
            end
            d["C_MajorFactions.GetRenownLevels"] = function(id)
                local m, out = major(id), {}
                if not m then return out end
                for i = 1, m.maxLevel or #(m.levels or {}) do
                    local level = copy(m.levels and m.levels[i] or {})
                    level.factionID, level.level = id, level.level or i
                    if level.locked == nil then level.locked = level.level > (m.renownLevel or 0) end
                    level.isMilestone, level.isCapstone = level.isMilestone == true, level.isCapstone == true
                    out[i] = level
                end
                return out
            end
            d["C_MajorFactions.GetRenownRewardsForLevel"] = function(id, level)
                local m = major(id)
                return copy(m and m.rewards and m.rewards[level] or {})
            end
            d["C_MajorFactions.GetTotalReputationForRenownLevel"] = function(id, level)
                local m = major(id)
                if not m or not level or level < 1 then return 0 end
                return m.totalReputation and m.totalReputation[level] or (level - 1) * (m.renownLevelThreshold or 0)
            end
            d["C_MajorFactions.IsWeeklyRenownCapped"] = function(id)
                local m = major(id)
                if not m then return false end
                if m.weeklyCapped ~= nil then return m.weeklyCapped end
                return m.currentWeekProgressiveMaxLevel ~= nil and (m.renownLevel or 0) >= m.currentWeekProgressiveMaxLevel
            end
            for name, field in pairs({ IsMajorFactionHiddenFromExpansionPage = "hiddenFromExpansionPage",
                ShouldDisplayMajorFactionAsJourney = "displayAsJourney", ShouldUseJourneyRewardTrack = "useJourneyRewardTrack" }) do
                d["C_MajorFactions." .. name] = function(id)
                    local m = major(id)
                    return m ~= nil and m[field] == true
                end
            end
            d["C_GossipInfo.GetFriendshipReputationRanks"] = function(id)
                local f = byID(id)
                local g = S.gossip and S.gossip.friendship
                local r = (f and f.friendship) or (g and g.friendshipFactionID == id and g)
                if r then return { currentLevel = r.currentLevel, maxLevel = r.maxLevel } end
            end
        end
        local function curList() return S.currencies.list or {} end
        local function curInfo(c)
            return { name = c.name, description = c.description or "", quantity = c.count or 0, iconFileID = c.icon or QM,
                maxQuantity = c.max or 0, discovered = c.discovered ~= false, isHeader = c.header == true,
                isTypeUnused = c.isTypeUnused == true, isShowInBackpack = c.watched == true, currencyTypesID = c.id, currencyID = c.id,
                isHeaderExpanded = c.header == true and c.expanded ~= false, quantityEarnedThisWeek = c.quantityEarnedThisWeek or 0,
                trackedQuantity = c.trackedQuantity or 0, totalEarned = c.totalEarned or c.count or 0, maxWeeklyQuantity = c.maxWeeklyQuantity or 0,
                canEarnPerWeek = (c.maxWeeklyQuantity or 0) > 0, useTotalEarnedForMaxQty = c.useTotalEarnedForMaxQty == true,
                quality = c.quality, isAccountWide = c.isAccountWide == true, isAccountTransferable = c.isAccountTransferable == true,
                transferPercentage = c.transferPercentage, isTradeable = c.isTradeable == true, currencyListDepth = c.currencyListDepth or 0 }
        end
        local function curById(id) for _, c in ipairs(curList()) do if id and c.id == id then return c end end end
        def("C_CurrencyInfo.GetCurrencyInfo", function(before, id)
            local c = curById(id); if c then return curInfo(c) end
            if before then return before(id) end
        end)
        local function at(i) local rows = curList(); return rows[visibleRows(rows)[i]] end
        local function backpack(index)
            for _, c in ipairs(curList()) do
                if c.watched and not c.header then
                    index = index - 1
                    if index == 0 then return c end
                end
            end
        end
        tipSource.SetCurrencyToken = function(i) return tipSource.title(at(i)) end
        tipSource.SetBackpackToken = function(i) return tipSource.title(backpack(i)) end
        tipSource.SetCurrencyTokenByID = function(id) return tipSource.title(curById(id)) end
        tipSource.SetCurrencyByID = tipSource.SetCurrencyTokenByID
        d.GetBackpackCurrencyInfo = function(i)
            local c = backpack(i)
            if c then return c.name, c.count or 0, c.icon or QM, c.id end
        end
        d["C_CurrencyInfo.GetBackpackCurrencyInfo"] = function(i)
            local c = backpack(i)
            if c then return { name = c.name, quantity = c.count or 0, iconFileID = c.icon or QM, currencyTypesID = c.id } end
        end
        local function watchCurrency(c, on)
            on = on == true or on == 1
            if c and not c.header and (c.watched == true) ~= on then
                c.watched = on
                fire("CURRENCY_DISPLAY_UPDATE", c.id)
            end
        end
        d.SetCurrencyBackpack = function(i, on) watchCurrency(at(i), on) end
        d["C_CurrencyInfo.SetCurrencyBackpack"] = d.SetCurrencyBackpack
        d["C_CurrencyInfo.SetCurrencyBackpackByID"] = function(id, on) watchCurrency(curById(id), on) end
        d.ExpandCurrencyList = function(i, expand)
            expand = expand == true or expand == 1
            local c = at(i)
            if c and c.header and (c.expanded ~= false) ~= expand then
                c.expanded = expand
                visible[curList()] = nil
                fire("CURRENCY_DISPLAY_UPDATE")
            end
        end
        d["C_CurrencyInfo.ExpandCurrencyList"] = d.ExpandCurrencyList
        d["C_CurrencyInfo.GetBasicCurrencyInfo"] = function(id, amount)
            local c = curById(id)
            if c then
                amount = amount or c.count or 0
                return { name = c.name, icon = c.icon or QM, description = c.description or "", quality = c.quality,
                    actualAmount = amount, displayAmount = amount }
            end
        end
        local function link(c, amount)
            if not c or not c.id or c.header then return end
            if c.link then return c.link end
            return ("|Hcurrency:%d%s|h[%s]|h"):format(c.id, amount and ":" .. amount or "", c.name or "")
        end
        local function currencyID(text)
            if type(text) == "string" then
                local id = text:match("|Hcurrency:(%d+)[|:]") or text:match("^currency:(%d+)$") or text:match("^currency:(%d+):")
                return tonumber(id)
            end
        end
        d["C_CurrencyInfo.GetCurrencyListLink"] = function(i) return link(at(i)) end
        d["C_CurrencyInfo.GetCurrencyInfoFromLink"] = function(text)
            local c = curById(currencyID(text))
            if c then return curInfo(c) end
        end
        local function installCurrencies()
            local function api(name, fn) d["C_CurrencyInfo." .. name] = fn end
            local function flag(name, field)
                api(name, function(id) local c = curById(id); return c ~= nil and c[field] == true end)
            end
            flag("IsAccountWideCurrency", "isAccountWide")
            flag("IsAccountTransferableCurrency", "isAccountTransferable")
            api("DoesWarModeBonusApply", function(id)
                local c = curById(id) or {}
                return c.warModeApplies == true, c.limitOncePerTooltip == true
            end)
            api("GetFactionGrantedByCurrency", function(id) local c = curById(id); if c then return c.factionID end end)
            api("GetCurrencyDescription", function(id) local c = curById(id); if c then return c.description or "" end end)
            api("GetAzeriteCurrencyID", function() return S.currencies.azeriteID or 1553 end)
            api("GetDragonIslesSuppliesCurrencyID", function() return 2003 end)
            api("GetWarResourcesCurrencyID", function() return 1560 end)
            local function capped(c, delta)
                local earned = c.useTotalEarnedForMaxQty and c.totalEarned or c.count or 0
                return (c.max or 0) > 0 and earned + delta >= c.max
            end
            api("PlayerHasMaxQuantity", function(id) return capped(curById(id) or {}, 0) end)
            api("PlayerHasMaxWeeklyQuantity", function(id)
                local c = curById(id) or {}
                return (c.maxWeeklyQuantity or 0) > 0 and (c.quantityEarnedThisWeek or 0) >= c.maxWeeklyQuantity
            end)
            api("GetPlayerCurrencyCategoryInfo", function(id, includeAccountWide)
                local cat = (S.currencies.categories or {})[id]
                if not cat then return end
                local out = { categoryName = cat.categoryName, currencyTypes = {}, childCategories = copy(cat.childCategories or {}) }
                for _, currencyID in ipairs(cat.currencyTypes or {}) do
                    local c = curById(currencyID)
                    if includeAccountWide ~= false or not (c and c.isAccountWide) then table.insert(out.currencyTypes, currencyID) end
                end
                return out
            end)
            api("GetCurrencyFilter", function() return S.currencies.filter or 0 end)
            api("DoesCurrentFilterRequireAccountCurrencyData", function() return S.currencies.filter == 2 end)
            api("SetCurrencyFilter", function(filter)
                if (filter == 0 or filter == 1 or filter == 2) and filter ~= (S.currencies.filter or 0) then
                    S.currencies.filter = filter
                    visible[curList()] = nil
                    fire("CURRENCY_DISPLAY_UPDATE")
                end
            end)
            api("SetCurrencyUnused", function(i, unused)
                local c = at(i)
                unused = unused == true or unused == 1
                if c and not c.header and (c.isTypeUnused == true) ~= unused then
                    c.isTypeUnused = unused
                    fire("CURRENCY_DISPLAY_UPDATE", c.id)
                end
            end)
            d.SetCurrencyUnused = d["C_CurrencyInfo.SetCurrencyUnused"]
            local function container(id, amount)
                local c = curById(id)
                if c and type(amount) == "number" then return atLeast(c.containers, amount) end
            end
            api("IsCurrencyContainer", function(id, amount) return container(id, amount) ~= nil end)
            api("GetCurrencyContainerInfo", function(id, amount)
                local entry = container(id, amount)
                if entry then
                    local out = d["C_CurrencyInfo.GetBasicCurrencyInfo"](id, amount)
                    for k, v in pairs(entry) do out[k] = copy(v) end
                    return out
                end
            end)
            d.GetNumWatchedTokens = function()
                local n = 0
                for _, c in ipairs(curList()) do if c.watched and not c.header then n = n + 1 end end
                return n
            end
            d.PickupCurrency = function(id)
                local c = curById(id)
                if c and not c.header then S.cursor = { type = "currency", id = id }; fire("CURSOR_CHANGED") end
            end
            api("PickupCurrency", d.PickupCurrency)
            d.GetCurrencyLink = function(id, amount) return link(curById(tonumber(id)), amount) end
            api("GetCurrencyLink", d.GetCurrencyLink)
            api("GetCurrencyIDFromLink", currencyID)

            -- Account snapshots become readable on request. Explicit pending fixtures stay pending.
            api("IsAccountCharacterCurrencyDataReady", function() return S.currencies.accountReady == true end)
            api("IsCurrencyTransferTransactionDataReady", function() return S.currencies.logReady == true end)
            api("IsCurrencyTransferInProgress", function() return S.currencies.transferring == true end)
            api("RequestCurrencyDataForAccountCharacters", function()
                local s = S.currencies
                if s.pending or (s.accountReady and s.logReady) then return end
                s.accountReady, s.logReady = true, true
                fire("ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED")
                fire("CURRENCY_TRANSFER_LOG_UPDATE")
            end)
            api("FetchCurrencyDataFromAccountCharacters", function(id)
                local out = {}
                if S.currencies.accountReady then
                    for _, row in ipairs(S.currencies.account or {}) do
                        if row.currencyID == id then table.insert(out, copy(row)) end
                    end
                end
                return out
            end)
            api("FetchCurrencyTransferTransactions", function()
                return copy(S.currencies.logReady and S.currencies.transactions or {})
            end)
            local function rate(c)
                if c and c.isAccountTransferable then
                    local pct = c.transferPercentage or 100
                    if pct > 0 and pct <= 100 then return pct end
                end
            end
            local function cost(id, amount)
                local pct = rate(curById(id))
                if pct then return math.ceil(amount * 100 / pct) end
            end
            api("GetCostToTransferCurrency", cost)
            api("GetMaxTransferableAmountFromQuantity", function(id, amount)
                local pct = rate(curById(id))
                if pct then return math.floor(amount * pct / 100) end
            end)
            -- AccountCurrencyTransferResult, CurrencyConstantsDocumentation.
            local function canTransfer(id)
                local s, c = S.currencies, curById(id)
                if not rate(c) then return false, 5 end
                if s.transferring then return false, 9 end
                if s.transferDisabled then return false, 10 end
                if c.transferFailure then return false, c.transferFailure end
                if capped(c, 0) then return false, 4 end
                if s.accountReady then
                    for _, row in ipairs(s.account or {}) do
                        if row.currencyID == id and row.characterGUID ~= guid and (row.quantity or 0) >= cost(id, 1) then return true end
                    end
                end
                return false, 6
            end
            api("CanTransferCurrency", canTransfer)
            api("RequestCurrencyFromAccountCharacter", function(source, id, amount)
                local s, c = S.currencies, curById(id)
                local function fail(reason) fire("CURRENCY_TRANSFER_FAILED", reason) end
                local ok, reason = canTransfer(id)
                if not ok then return fail(reason) end
                local from
                for _, row in ipairs(s.account) do
                    if row.currencyID == id and row.characterGUID == source then from = row; break end
                end
                if not from or not source or source == guid then return fail(1) end
                if from.loggedIn then return fail(2) end
                if type(amount) ~= "number" or amount <= 0 or amount % 1 ~= 0 then return fail(3) end
                local debit = cost(id, amount)
                if debit > (from.quantity or 0) then return fail(3) end
                if capped(c, amount - 1) then return fail(4) end
                s.transferring = true
                fire("CURRENCY_TRANSFER_INITIATED")
                from.quantity = from.quantity - debit
                c.count, c.discovered = (c.count or 0) + amount, true
                if c.useTotalEarnedForMaxQty then c.totalEarned = (c.totalEarned or c.count - amount) + amount end
                visible[curList()] = nil
                s.transactions = s.transactions or {}
                local dest = playerRec()
                table.insert(s.transactions, { currencyType = id, quantityTransferred = amount, totalQuantityConsumed = debit,
                    sourceCharacterGUID = source, sourceCharacterName = from.characterName, fullSourceCharacterName = from.fullCharacterName or from.characterName,
                    destinationCharacterGUID = guid, destinationCharacterName = dest.name, fullDestinationCharacterName = _G.GetUnitName("player", true),
                    timestamp = _G.GetServerTime() })
                s.transferring, s.logReady = false, true
                fire("CURRENCY_DISPLAY_UPDATE", id, c.count, amount)
                fire("CURRENCY_TRANSFER_SUCCESS")
                fire("CURRENCY_TRANSFER_LOG_UPDATE")
            end)
        end
        installCurrencies()
        d["C_CurrencyInfo.GetCurrencyListSize"] = function() return #visibleRows(curList()) end
        d.GetCurrencyListSize = d["C_CurrencyInfo.GetCurrencyListSize"]
        d["C_CurrencyInfo.GetCurrencyListInfo"] = function(i) local c = at(i); return c and curInfo(c) end
        d.GetCurrencyListInfo = function(i)
            local c = at(i)
            if c then return c.name, c.header == true, c.header == true and c.expanded ~= false, c.isTypeUnused == true, c.watched and true or false, c.count or 0, c.icon or QM, c.max or 0 end
        end
        d.GetCurrencyInfo = function(id)
            local c = curById(id)
            if c then return c.name, c.count or 0, c.icon or QM, c.quantityEarnedThisWeek or 0, c.maxWeeklyQuantity or 0, c.max or 0, c.discovered ~= false, c.quality or 1 end
        end
    end
    do
        -- SkillsFrame addresses visible rows. Keep the underlying selection while a header hides it.
        local function rows()
            local visible, hidden = {}, false
            for i, s in ipairs(S.skills) do
                if s.header then hidden = s.expanded == false end
                if s.header or not hidden then visible[#visible + 1] = i end
            end
            return visible
        end
        local function expand(index, value)
            local s = S.skills[rows()[index]]
            if s and s.header and (s.expanded ~= false) ~= value then
                s.expanded = value
                fire("SKILL_LINES_CHANGED")
            end
        end
        d.GetNumSkillLines = function() return #rows() end
        d.ExpandSkillHeader = function(i) expand(i, true) end
        d.CollapseSkillHeader = function(i) expand(i, false) end
        d.SetSelectedSkill = function(i) S.selectedSkill = rows()[i] end
        d.GetSelectedSkill = function()
            for i, index in ipairs(rows()) do if index == S.selectedSkill then return i end end
            return 0
        end
        local function abandon(index, id)
            local skill = S.skills[index]
            if skill and (skill.header or not skill.abandonable) then return end
            local removed
            for key, profession in pairs(S.professions) do
                if (skill or key == "prof1" or key == "prof2") and
                    ((id and profession.skillLine == id) or (not id and skill and skill.name == profession.name)) then
                    S.professions[key] = nil
                    removed = true
                end
            end
            if index then
                table.remove(S.skills, index)
                if S.selectedSkill == index then
                    S.selectedSkill = nil
                elseif S.selectedSkill and S.selectedSkill > index then
                    S.selectedSkill = S.selectedSkill - 1
                end
            end
            if index or removed then fire("SKILL_LINES_CHANGED") end
        end
        d.AbandonSkill = function(i)
            local index = rows()[i]
            if index then abandon(index, S.skills[index].id) end
        end
        d["C_SkillInfo.AbandonSkill"] = function(id)
            if type(id) ~= "number" or id <= 0 then return end
            for index, skill in ipairs(S.skills) do
                if skill.id == id then abandon(index, id); return end
            end
            abandon(nil, id)
        end
        for _, name in ipairs({ "GetNumSkillLines", "ExpandSkillHeader", "CollapseSkillHeader", "SetSelectedSkill", "GetSelectedSkill" }) do
            d["C_SkillInfo." .. name] = d[name]
        end
        d.GetSkillLineInfo = function(i)
            local s = S.skills[rows()[i]]
            if not s then return nil end
            return s.name, s.header and 1 or nil, s.header and s.expanded ~= false and 1 or nil, s.rank or 0, s.tempPoints or 0,
                s.modifier or 0, s.max or 0, s.abandonable and 1 or nil, s.stepCost or 0, s.rankCost or 0, s.minLevel or 0, s.costType or 0, s.description or ""
        end
        local function attributes(s)
            if not s then return nil end
            return { skillID = s.id or 0, name = s.name, isHeader = not not s.header, isCollapsed = s.expanded == false,
                rank = s.rank or 0, tempPoints = s.tempPoints or 0, modifier = s.modifier or 0, maxRank = s.max or 0,
                isAbandonable = not not s.abandonable, stepCost = s.stepCost or 0, rankCost = s.rankCost or 0, minLevel = s.minLevel or 0,
                costType = s.costType or 0, parentSkillLineID = s.parentSkillLineID or 0, skillLineCategoryID = s.skillLineCategoryID or 0,
                description = s.description or "" }
        end
        d["C_SkillInfo.GetSkillLineInfo"] = function(i) return attributes(S.skills[rows()[i]]) end
        d["C_SkillInfo.GetSkillLineInfoByID"] = function(id)
            for _, s in ipairs(S.skills) do if s.id and s.id == id then return attributes(s) end end
            return nil
        end
    end
    local PROF_KEYS = { "prof1", "prof2", "archaeology", "fishing", "cooking" }
    d.GetNumPrimaryProfessions = function() return (S.professions.prof1 and 1 or 0) + (S.professions.prof2 and 1 or 0) end
    d.GetProfessions = function()
        local out = {}
        for i, k in ipairs(PROF_KEYS) do out[i] = S.professions[k] and i or nil end
        return out[1], out[2], out[3], out[4], out[5]
    end
    d.GetProfessionInfo = function(i)
        local r = S.professions[PROF_KEYS[i] or ""]
        if r then return r.name, r.icon or QM, r.rank or 0, r.max or 0, r.numAbilities or 0, r.spellOffset or 0, r.skillLine or 0, r.modifier or 0, 0, 0 end
    end
    -- Classic addresses the visible list by row. Keep the selection on the recipe across list changes.
    local function recipes()
        local t = S.tradeskill
        local search, minLevel, maxLevel = "", 0, 0
        local makeable, skillUp
        if client == "era" then
            search = (t.nameFilter or ""):lower()
            minLevel, maxLevel = t.minLevel or 0, t.maxLevel or 0
            makeable, skillUp = t.makeable, t.skillUp
        end
        if not t.subFilter and not t.slotFilter and not t.hasHeaders
            and search == "" and minLevel == 0 and maxLevel == 0 and not makeable and not skillUp then return t.recipes or {} end
        local rows, hidden = {}, false
        for _, r in ipairs(t.recipes or {}) do
            if r.header then hidden = r.expanded == false end
            local level = r.itemLevel or 0
            if r.header or (not hidden and (not t.subFilter or t.subFilter[r.subClass])
                and (not t.slotFilter or t.slotFilter[r.invSlot])
                and (search == "" or (r.name or ""):lower():find(search, 1, true))
                and level >= minLevel and (maxLevel == 0 or level <= maxLevel)
                and (not makeable or (r.available or 0) > 0)
                and (not skillUp or r.canSkillUp)) then rows[#rows + 1] = r end
        end
        return rows
    end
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
    -- Minimap.lua uses the first three unread senders as separate results, in inbox order.
    d.GetLatestThreeSenders = function()
        local names = {}
        for _, m in ipairs(mails()) do
            if not m.read and m.sender then
                names[#names + 1] = m.sender
                if #names == 3 then break end
            end
        end
        return unpack(names)
    end
    d.HasNewMail = function() for _, m in ipairs(mails()) do if not m.read then return true end end; return false end
    d.GetInboxNumItems = function() return #mails(), #mails() end
    d.GetInboxHeaderInfo = function(i)
        local m = mails()[i]
        local count = 0
        for _, item in pairs(m and m.items or {}) do if item then count = count + 1 end end
        if m then return m.packageIcon, m.stationeryIcon, m.sender, m.subject, m.money or 0, m.cod or 0, m.daysLeft or 30, count,
            m.read == true, m.wasReturned == true, m.textCreated ~= false, m.canReply ~= false, m.isGM == true end
    end
    d.GetInboxItem = function(i, n)
        local m = mails()[i]; local x = m and m.items and m.items[n]
        if x then local it = itemOf(x); return it.name, it.id, it.texture, it.count, it.quality, true end
    end
    d.GetInboxItemLink = function(i, n) local m = mails()[i]; local x = m and m.items and m.items[n]; return x and itemOf(x).link end
    d.IsInGuild = function() return S.guild ~= nil end
    d.IsInAuthenticatedRank = function()
        local g = S.guild or {}
        -- Blizzard_GuildControlUI assigns rank permission 18 to the authenticator checkbox.
        local flags = (g.rankFlags or {})[(g.rankIndex or 1) + 1]
        return flags ~= nil and flags[18] == true
    end
    d.GetGuildInfo = function(u)
        local r = unitRec(u)
        if not r then return nil end
        local g = lower(u) == "player" and S.guild or (r.guildName and { name = r.guildName, rank = r.guildRank, rankIndex = r.guildRankIndex })
        if g then return g.name, g.rank or "Member", g.rankIndex or 1 end
        return nil
    end
    local function members() return S.guild and S.guild.members or {} end
    -- API SendSystemMessage and SlashCommands.lua's /ignore friend branch.
    d.SendSystemMessage = function(text)
        assert(type(text) == "string", "SendSystemMessage: expected text")
        fire("CHAT_MSG_SYSTEM", chatPayload(client, text))
    end
    -- /ginfo prints the guild name and creation statistics in system chat.
    d.GuildInfo = function()
        local g = S.guild
        if not g then return end
        fire("CHAT_MSG_SYSTEM", chatPayload(client, GUILD_NAME_TEMPLATE:format(g.name)))
        local date = g.creationDate
        if date then
            local text = GUILD_INFO_TEMPLATE:format(date[1], date[2], date[3], #members(), g.accountCount)
            fire("CHAT_MSG_SYSTEM", chatPayload(client, text))
        end
    end
    -- Measured (Era 1.15.9.71313 and Forever 1.60.1.71309, gap M15): a character in no guild gets two values, 0 and 0, not three.
    d.GetNumGuildMembers = function()
        if not S.guild then return 0, 0 end
        local n = 0; for _, m in ipairs(members()) do if m.online then n = n + 1 end end; return #members(), n, n
    end
    d.GetGuildRosterInfo = function(i)
        local m = members()[i]
        if m then return m.name, m.rank or "Member", m.rankIndex or 1, m.level or level, m.class and classLocal(m.class) or nil, m.zone or "", m.note or "", (S.guild.rankIndex == 0 or S.guild.canViewOfficerNote ~= false) and m.officerNote or "",
            m.online and true or false, m.status or 0, m.class, m.achievementPoints or 0, 0, false, false, 0, m.guid end
    end
    d.GuildControlGetNumRanks = function() return S.guild and S.guild.ranks and #S.guild.ranks or 0 end
    d.GuildControlGetRankName = function(i) return S.guild and S.guild.ranks and S.guild.ranks[i] end
    -- GuildControlUI checks the client feature before guild permissions. A bank fixture enables it on Era.
    d["C_GuildBank.IsGuildBankEnabled"] = function()
        local enabled = st.capi.get().flags.guildBankEnabled
        if enabled ~= nil then return enabled == true end
        return client == "forever" or (S.guild and S.guild.bank) ~= nil
    end
    local function bankTabs()
        return d["C_GuildBank.IsGuildBankEnabled"]() and S.guild and S.guild.bank and S.guild.bank.tabs or {}
    end
    d.GetNumGuildBankTabs = function() return #bankTabs() end
    -- Both idle captures have seven tab fields, including a trailing filter flag.
    d.GetGuildBankTabInfo = function(t)
        local x = bankTabs()[t]
        if not x then return nil, nil, nil, nil, 0, 0, false end
        return x.name, x.icon or QM, x.canView ~= false, x.canDeposit ~= false,
            x.numWithdrawals or 0, x.remainingWithdrawals or 0, x.filtered == true
    end
    d.GetGuildBankItemInfo = function(t, s)
        local x = bankTabs()[t]; local it = x and x.canView ~= false and x.slots and itemOf(x.slots[s])
        if it then return it.texture, it.count, it.locked == true, it.filtered == true, it.quality end
        if t and s and #bankTabs() == 0 then return nil, 0, false, false, nil end
    end
    d.GetGuildBankItemLink = function(t, s)
        if not t or not s then return end
        local x = bankTabs()[t]
        local it = x and x.canView ~= false and x.slots and itemOf(x.slots[s])
        if it then return it.link end
    end
    -- Classic FriendsFrame filters the roster in the UI. The total and online counts remain independent.
    d["C_GuildInfo.GetMOTD"] = function() return S.guild and S.guild.motd or "" end
    d.GetGuildRosterMOTD = d["C_GuildInfo.GetMOTD"]
    d["C_GuildInfo.CanSpeakInGuildChat"] = function() return S.guild ~= nil and S.guild.canSpeak == true end
    d.CanGuildInvite = function() return S.guild ~= nil and S.guild.canInvite == true end
    -- GuildInfoDocumentation. Outgoing invitations are requests, not new roster entries.
    d["C_GuildInfo.Invite"] = function(name)
        if not d.CanGuildInvite() or type(name) ~= "string" or name == "" then return end
        S.guild.invites = S.guild.invites or {}
        table.insert(S.guild.invites, name)
    end
    d.GuildInvite = d["C_GuildInfo.Invite"]
    -- The invite UI handles dismissal. Accepting consumes the pending invite and updates membership.
    d.DeclineGuild = function() S.guildInvitation = nil end
    d.AcceptGuild = function()
        local invite = S.guildInvitation
        if not invite or S.guild then return end
        S.guild, S.guildInvitation = invite.guild, nil
        fire("PLAYER_GUILD_UPDATE", "player")
        fire("GUILD_ROSTER_UPDATE", false)
    end
    -- GuildInfoDocumentation, Classic FriendsFrame and Communities/GuildRoster.
    -- Rank orders are one-based. Roster rank indices are zero-based.
    do
        local function installGuild()
            local api = {}
            local function guild() return S.guild or {} end
            local function ranks() return guild().ranks or {} end
            local function leader() return guild().rankIndex == 0 end
            local function can(key) return leader() or guild()[key] == true end
            local function update() fire("GUILD_ROSTER_UPDATE", false) end
            local function find(value, byName)
                if not value then return end
                local match, pos
                for i, m in ipairs(members()) do
                    if not byName and m.guid == value then return m, i end
                    if byName and m.name then
                        local name = lower(m.name)
                        if name == lower(value) then return m, i end
                        if name:match("^[^-]+") == lower(value) then
                            if pos then match = nil else match, pos = m, i end
                        end
                    end
                end
                return match, pos
            end
            local function self(m) return m and (m.isSelf or m.guid and m.guid == S.player.guid) end
            local function order(m) return (m.rankIndex or 1) + 1 end
            local function assign(m, rank)
                m.rankIndex, m.rank = rank - 1, ranks()[rank]
                if self(m) then S.guild.rankIndex, S.guild.rank = m.rankIndex, m.rank end
            end
            d.IsGuildLeader = leader
            api.IsGuildOfficer = function() return can("isOfficer") end
            api.MemberExistsByName = function(name) return find(name, true) ~= nil end
            d.IsPlayerInGuildFromGUID = function(guid) return find(guid) ~= nil end
            d.IsInGuildGroup = function() return (d.InGuildParty()) end
            api.CanEditOfficerNote = function() return can("canEditOfficerNote") end
            for name, key in pairs({ CanEditMOTD = "canEditMOTD", CanEditGuildInfo = "canEditGuildInfo", CanEditPublicNote = "canEditPublicNote", CanEditGuildEvent = "canEditGuildEvent",
                CanGuildPromote = "canPromote", CanGuildDemote = "canDemote", CanGuildRemove = "canRemove", CanViewGuildRecipes = "canViewRecipes" }) do
                d[name] = function() return can(key) end
            end
            d.CanReplaceGuildMaster = function() return not leader() and guild().canReplaceMaster == true end
            for name, key in pairs({ AreGuildEventsEnabled = "eventsEnabled", IsEncounterGuildNewsEnabled = "encounterNewsEnabled",
                IsGuildReputationEnabled = "reputationEnabled", IsDiscordStreamSeparate = "discordStreamSeparate" }) do
                api[name] = function() return guild()[key] == true end
            end
            -- Older snapshots supplied the already visible note without a permission field.
            api.CanViewOfficerNote = function()
                if can("canViewOfficerNote") then return true end
                if guild().canViewOfficerNote == nil then
                    for _, m in ipairs(members()) do if m.officerNote then return true end end
                end
                return false
            end
            api.GetInfoText = function() return guild().infoText or "" end
            api.SetInfoText = function(text) if d.CanEditGuildInfo() then S.guild.infoText = text; update() end end
            api.SetMOTD = function(text) if can("canEditMOTD") then S.guild.motd = text; fire("GUILD_MOTD", text) end end
            api.SetNote = function(guid, note, public)
                local m = find(guid)
                if m and can(public and "canEditPublicNote" or "canEditOfficerNote") then
                    m[public and "note" or "officerNote"] = note
                    update()
                end
            end
            api.GetGuildTabardInfo = function(unit)
                if not unit or unit == "player" or d.UnitIsInMyGuild(unit) then return copy(guild().tabard) end
                return copy((unitRec(unit) or {}).tabard)
            end
            d.GetGuildFactionGroup = function() return guild().faction end
            d.GetGuildTabardFiles = function() return unpack(guild().tabardFiles or {}) end
            d.GetGuildLogoInfo = function()
                local t = guild().tabard
                if not t then return end
                local a, b, c = t.backgroundColor or {}, t.borderColor or {}, t.emblemColor or {}
                return a.r, a.g, a.b, b.r, b.g, b.b, c.r, c.g, c.b, t.emblemFileID
            end
            d.GetGuildRosterSelection = function() return guild().selection or 0 end
            d.SetGuildRosterSelection = function(i) if S.guild then S.guild.selection = members()[i] and i or 0 end end
            d.CloseGuildRoster = function() d.SetGuildRosterSelection(0) end
            d.GetGuildRosterLargestAchievementPoints = function()
                local n = 0
                for _, m in ipairs(members()) do n = math.max(n, m.achievementPoints or 0) end
                return n
            end
            d.GetGuildRosterLastOnline = function(i)
                local m = members()[i]
                if m and not m.online and m.lastOnline then return unpack(m.lastOnline, 1, 4) end
            end
            local function restore(selected)
                if not S.guild then return end
                S.guild.selection = 0
                for i, m in ipairs(members()) do if m == selected then S.guild.selection = i end end
                update()
            end
            d.SortGuildRoster = function(key)
                local g = S.guild
                if not g then return end
                local selected = members()[g.selection]
                local field = ({ rank = "rankIndex", achievement = "achievementPoints" })[key] or key
                g.reverse = g.sortKey == key and not g.reverse
                g.sortKey = key
                table.sort(members(), function(a, b)
                    if g.reverse then a, b = b, a end
                    local x, y = a[field], b[field]
                    if x == y then return (a.name or "") < (b.name or "") end
                    if type(x) == "number" and type(y) == "number" then return x < y end
                    return tostring(x or ""):lower() < tostring(y or ""):lower()
                end)
                restore(selected)
            end
            api.GetGuildRankOrder = function(guid) local m = find(guid); if m then return order(m) end end
            local function allowed(m, rank)
                if not m or self(m) or not ranks()[rank] or rank <= order(S.guild) or order(m) <= order(S.guild) then return false end
                if m.hasAuthenticator == false and ((S.guild.rankFlags or {})[rank] or {})[18] then return false end
                if rank < order(m) then return d.CanGuildPromote() end
                return rank > order(m) and d.CanGuildDemote()
            end
            api.IsGuildRankAssignmentAllowed = function(guid, rank) return allowed(find(guid), rank) end
            local function nextRank(index, offset)
                local m = members()[index]
                if not m then return nil end
                local rank = order(m) + offset
                if allowed(m, rank) then return rank - 1 end
                return nil
            end
            d.GetPromotionRank = function(index) return nextRank(index, -1) end
            d.GetDemotionRank = function(index) return nextRank(index, 1) end
            local function change(m, rank) if allowed(m, rank) then assign(m, rank); update() end end
            api.SetGuildRankOrder = function(guid, rank) change(find(guid), rank) end
            api.Promote = function(name) local m = find(name, true); if m then change(m, order(m) - 1) end end
            api.Demote = function(name) local m = find(name, true); if m then change(m, order(m) + 1) end end
            local function remove(m, i)
                if not m or self(m) or not d.CanGuildRemove() or order(m) <= order(S.guild) then return end
                local selected = members()[S.guild.selection]
                table.remove(members(), i)
                restore(selected)
            end
            api.RemoveFromGuild = function(guid) remove(find(guid)) end
            api.Uninvite = function(name) remove(find(name, true)) end
            local function leaderChanged()
                fire("GUILD_RANKS_UPDATE_ACTIVE_PLAYER")
                update()
            end
            api.SetLeader = function(name)
                local m = find(name, true)
                if not leader() or not m or self(m) then return end
                for _, row in ipairs(members()) do if order(row) == 1 then assign(row, 2) end end
                assign(S.guild, 2)
                assign(m, 1)
                leaderChanged()
            end
            d.ReplaceGuildMaster = function()
                if not d.CanReplaceGuildMaster() or #ranks() < 2 then return end
                for _, row in ipairs(members()) do
                    if self(row) then assign(row, 1)
                    elseif order(row) == 1 then assign(row, #ranks()) end
                end
                assign(S.guild, 1)
                S.guild.canReplaceMaster = false
                leaderChanged()
            end
            local function leave()
                S.guild = nil
                fire("PLAYER_GUILD_UPDATE", "player")
                update()
            end
            api.Leave = function() if S.guild and not leader() then leave() end end
            api.Disband = function() if leader() then leave() end end
            for name, key in pairs({ GuildPromote = "Promote", GuildDemote = "Demote", GuildSetLeader = "SetLeader", GuildLeave = "Leave",
                GuildDisband = "Disband", GuildUninvite = "Uninvite", GuildSetMOTD = "SetMOTD", GetGuildInfoText = "GetInfoText",
                SetGuildInfoText = "SetInfoText", IsGuildRankAssignmentAllowed = "IsGuildRankAssignmentAllowed", SetGuildMemberRank = "SetGuildRankOrder" }) do
                d[name] = api[key]
            end

            -- GuildControlUI stages checkboxes until SaveRank. Shift flags and
            -- member indices with the rank, including the selected row.
            d.GuildControlGetRank = function() return S.guild and (S.guild.selectedRank or 1) or 0 end
            d.GetNumMembersInRank = function(i)
                local n = 0
                for _, m in ipairs(members()) do if order(m) == i then n = n + 1 end end
                return n
            end
            -- GuildControlUI uses one-based tabs on the selected rank. Gold
            -- limits are in gold, tab prices in copper, and -1 means unlimited.
            local function bankRights(write)
                local bank, i = guild().bank, d.GuildControlGetRank()
                if not bank or not ranks()[i] or not d["C_GuildBank.IsGuildBankEnabled"]() then return end
                if write then
                    if not leader() then return end
                    bank.rankPermissions = bank.rankPermissions or {}
                    bank.rankPermissions[i] = bank.rankPermissions[i] or {}
                end
                return bank.rankPermissions and bank.rankPermissions[i]
            end
            local function tabRights(index, write)
                if not bankTabs()[index] then return end
                local rights = bankRights(write)
                if not rights then return end
                if write then
                    rights.tabs = rights.tabs or {}
                    rights.tabs[index] = rights.tabs[index] or {}
                end
                return rights.tabs and rights.tabs[index]
            end
            d.GetGuildBankTabCost = function()
                if d["C_GuildBank.IsGuildBankEnabled"]() and guild().bank then return guild().bank.tabCost end
            end
            d.GetGuildBankWithdrawGoldLimit = function() return (bankRights() or {}).goldLimit or 0 end
            d.SetGuildBankWithdrawGoldLimit = function(value)
                local rights = bankRights(true)
                if rights and tonumber(value) then rights.goldLimit = tonumber(value) end
            end
            d.GetGuildBankTabPermissions = function(index)
                local t = tabRights(index) or {}
                return t.canView == true, t.canDeposit == true, t.canUpdateText == true, t.numWithdrawals or 0
            end
            d.SetGuildBankTabPermissions = function(index, flag, value)
                local key = ({ "canView", "canDeposit", "canUpdateText" })[flag]
                local t = tabRights(index, true)
                if key and t then t[key] = value == true or value == 1 end
            end
            d.SetGuildBankTabItemWithdraw = function(index, value)
                local t = tabRights(index, true)
                if t and tonumber(value) then t.numWithdrawals = tonumber(value) end
            end
            api.GuildControlGetRankFlags = function(i) return copy((guild().rankFlags or {})[i] or {}) end
            d.GuildControlSetRank = function(i)
                if ranks()[i] then S.guild.selectedRank, S.guild.draftFlags = i, nil end
            end
            d.GuildControlSetRankFlag = function(i, value)
                if not leader() then return end
                local g = S.guild
                g.draftFlags = g.draftFlags or api.GuildControlGetRankFlags(d.GuildControlGetRank())
                g.draftFlags[i] = value == true or value == 1
            end
            local function refresh()
                for _, m in ipairs(members()) do assign(m, order(m)) end
                fire("GUILD_RANKS_UPDATE")
                update()
            end
            d.GuildControlSaveRank = function(name)
                local i = d.GuildControlGetRank()
                if not leader() or not ranks()[i] then return end
                if name ~= nil then ranks()[i] = name end
                local g = S.guild
                g.rankFlags = g.rankFlags or {}
                g.rankFlags[i], g.draftFlags = g.draftFlags or g.rankFlags[i], nil
                refresh()
            end
            d.GuildControlAddRank = function(name)
                if not leader() or not name or name == "" or #ranks() >= (guild().maxRanks or 10) then return end
                S.guild.ranks = S.guild.ranks or {}
                table.insert(ranks(), name)
                d.GuildControlSetRank(#ranks())
                refresh()
            end
            d.GuildControlDelRank = function(i)
                if not leader() or i == 1 or not ranks()[i] or #ranks() <= (S.guild.minRanks or 5) then return end
                if d.GetNumMembersInRank(i) > 0 then return end
                local bank = S.guild.bank
                for _, rows in ipairs({ S.guild.rankFlags or {}, bank and bank.rankPermissions or {} }) do
                    for j = i, #ranks() do rows[j] = rows[j + 1] end
                end
                table.remove(ranks(), i)
                for _, m in ipairs(members()) do if order(m) > i then assign(m, order(m) - 1) end end
                d.GuildControlSetRank(math.min(i, #ranks()))
                refresh()
            end
            d.GuildControlGetAllowedShifts = function(i)
                local valid = leader() and ranks()[i] ~= nil
                return valid and i > 2, valid and i > 1 and i < #ranks()
            end
            local function shift(i, step)
                local up, down = d.GuildControlGetAllowedShifts(i)
                if step < 0 and not up or step > 0 and not down then return end
                local j, r, flags = i + step, ranks(), S.guild.rankFlags or {}
                r[i], r[j], flags[i], flags[j] = r[j], r[i], flags[j], flags[i]
                local rights = S.guild.bank and S.guild.bank.rankPermissions
                if rights then rights[i], rights[j] = rights[j], rights[i] end
                for _, m in ipairs(members()) do
                    if order(m) == i then assign(m, j) elseif order(m) == j then assign(m, i) end
                end
                d.GuildControlSetRank(j)
                refresh()
            end
            d.GuildControlShiftRankUp = function(i) shift(i, -1) end
            d.GuildControlShiftRankDown = function(i) shift(i, 1) end

            -- Communities/GuildNews and GuildInfo. Filtering does not discard history.
            local function news()
                local g, rows = guild(), {}
                for _, n in ipairs(g.news or {}) do
                    if (g.newsFilters or {})[n.newsType] ~= false then rows[#rows + 1] = n end
                end
                return rows
            end
            api.GetGuildNewsInfo = function(i) return copy(news()[i]) end
            d.GetNumGuildNews = function() return #news() end
            d.GetGuildNewsSort = function() return guild().newsSort or 0 end
            d.QueryGuildNews = function() if S.guild then fire("GUILD_NEWS_UPDATE") end end
            d.GuildNewsSort = function(mode)
                if not S.guild then return end
                local sorted = {}
                for _, sticky in ipairs({ true, false }) do
                    for _, row in ipairs(S.guild.news or {}) do
                        if (row.isSticky == true) == sticky then sorted[#sorted + 1] = row end
                    end
                end
                S.guild.news, S.guild.newsSort = sorted, mode
                d.QueryGuildNews()
            end
            d.GuildNewsSetSticky = function(i, sticky)
                local row = news()[i]
                if row and can("canEditGuildInfo") then row.isSticky = sticky == true or sticky == 1; d.QueryGuildNews() end
            end
            d.GetGuildNewsFilters = function()
                local flags = {}
                for i = 1, (guild().numNewsFilters or 10) do flags[i] = (guild().newsFilters or {})[i] ~= false end
                return unpack(flags)
            end
            d.SetGuildNewsFilter = function(i, on)
                if not S.guild then return end
                S.guild.newsFilters = S.guild.newsFilters or {}
                S.guild.newsFilters[i] = on == true or on == 1
                d.QueryGuildNews()
            end
            d.GetGuildNewsMemberName = function(i, j)
                local row = news()[i]
                return row and (row.members or {})[j]
            end
            d.QueryGuildEventLog = function() if S.guild then fire("GUILD_EVENT_LOG_UPDATE") end end
            d.RequestGuildChallengeInfo = function() if S.guild then fire("GUILD_CHALLENGE_UPDATED") end end
            d.RequestGuildRewards = function() if S.guild then fire("GUILD_REWARDS_LIST") end end
            for kind, key in pairs({ Event = "events", Perk = "perks", Reward = "rewards", Challenge = "challenges" }) do
                d["GetNumGuild" .. kind .. "s"] = function() return #(guild()[key] or {}) end
                d["GetGuild" .. kind .. "Info"] = function(i)
                    local r = (guild()[key] or {})[i]
                    if not r then return end
                    if kind == "Event" then return r.type, r.player1, r.player2, r.rank, r.year, r.month, r.day, r.hour end
                    if kind == "Reward" then return r.achievementID, r.itemID, r.itemName, r.iconTexture, r.repLevel, r.moneyCost end
                    if kind == "Perk" then return r.name, r.spellID, r.iconTexture end
                    return r.id, r.current, r.max, r.description
                end
            end
            api.QueryGuildMemberRecipes = function(guid, skill)
                local m = find(guid)
                if not S.guild then return end
                S.guild.memberRecipes = copy(m and (m.recipes or {})[skill] or {})
                fire("GUILD_TRADESKILL_UPDATE")
            end
            -- Communities requests the roster's recipe data when it opens the guild.
            local function tradeSkills()
                return S.tradeskill.guildEnabled and guild().tradeSkills or {}
            end
            d.QueryGuildRecipes = function()
                if S.guild and S.tradeskill.guildEnabled then fire("GUILD_TRADESKILL_UPDATE") end
            end
            d.GetNumGuildTradeSkill = function() return #tradeSkills() end
            d.GetGuildTradeSkillInfo = function(index)
                local row = tradeSkills()[index]
                if row then
                    return row.skillID, row.isCollapsed, row.iconTexture, row.headerName, row.numOnline, row.numVisible, row.numPlayers,
                        row.playerName, row.playerNameWithRealm, row.class, row.online, row.zone, row.skill, row.classFileName, row.isMobile, row.isAway
                end
            end
            d.GetGuildMemberRecipes = function() return copy(guild().memberRecipes) end
            api.QueryGuildMembersForRecipe = function(skill, recipe, level)
                if not S.guild then return end
                local q = { skill = skill, recipe = recipe, rows = {} }
                for _, m in ipairs(members()) do
                    local rank = ((m.recipes or {})[skill] or {})[recipe]
                    if rank == true or type(rank) == "number" and rank >= (level or 1) then q.rows[#q.rows + 1] = m end
                end
                S.guild.recipeQuery = q
                fire("GUILD_RECIPE_KNOWN_BY_MEMBERS")
                return recipe
            end
            d.GetGuildRecipeInfoPostQuery = function()
                local q = guild().recipeQuery
                if q then return q.skill, q.recipe, #q.rows end
            end
            d.GetGuildRecipeMember = function(i)
                local q = guild().recipeQuery
                local m = q and q.rows[i]
                if m then return m.name:match("^[^-]+"), m.name, m.class, m.online == true end
            end

            local function preferred() return guild().preferred or {} end
            api.GetPreferredPlaySettingsFeatures = function()
                local p = preferred()
                return p.canChangeLocale == true, p.canChangeDatacenterLocality == true
            end
            api.GetPreferredPlaySettings = function()
                local p = preferred()
                return p.loaded == true, p.preferredLocaleID or 0, p.preferredDatacenterLocalityID or 0, p.lastPreferredLocaleChangeDate or 0,
                    p.lastPreferredDatacenterLocalityChangeDate or 0, p.changeCooldownDays or 0
            end
            api.RequestPreferredPlaySettings = function()
                if not guild().preferred then return false end
                local p = preferred()
                p.loaded = true
                fire("GUILD_PREFERRED_PLAY_SETTINGS_UPDATED", p.status or 0, p.preferredLocaleID, p.preferredDatacenterLocalityID,
                    p.lastPreferredLocaleChangeDate, p.lastPreferredDatacenterLocalityChangeDate)
                return true
            end
            api.SetPreferredPlaySettings = function(locale, region)
                local p = preferred()
                if not leader() or not p.loaded then return false end
                -- GuildPreferredPlaySettings.lua passes zero for the setting left unchanged.
                local l = (locale or 0) ~= 0 and locale ~= p.preferredLocaleID
                local r = (region or 0) ~= 0 and region ~= p.preferredDatacenterLocalityID
                if l and not p.canChangeLocale or r and not p.canChangeDatacenterLocality then return false end
                if l then p.preferredLocaleID, p.lastPreferredLocaleChangeDate = locale, _G.GetServerTime() end
                if r then p.preferredDatacenterLocalityID, p.lastPreferredDatacenterLocalityChangeDate = region, _G.GetServerTime() end
                return api.RequestPreferredPlaySettings()
            end
            local function rename() return guild().rename end
            d.GetGuildRenameRequired = function() return guild().renameRequired == true end
            -- The panel registers pending callbacks after making each request.
            local function respond(event, ...)
                local args, n = {...}, select("#", ...)
                _G.C_Timer.After(0, function() fire(event, unpack(args, 1, n)) end)
            end
            api.RequestRenameStatus = function()
                if not rename() then return false end
                local status = copy(rename())
                status.isPlayerGuildMaster = leader()
                status.refundEligibleEndTime = status.refundEligibleEndTime or 0
                status.nextRenameTime = status.nextRenameTime or 0
                status.reservedNameExpirationTime = status.reservedNameExpirationTime or 0
                status.currentGuildMoney = status.currentGuildMoney or d.GetGuildBankMoney()
                respond("GUILD_RENAME_STATUS_UPDATE", status)
                return true
            end
            local function result(name)
                if not S.guild then return 9 end
                if not leader() then return 8 end
                if type(name) ~= "string" or not name:find("%S") then return 6 end
                local t = rename() or {}
                return (t.nameErrors or {})[name] or t.result or 0
            end
            api.RequestRenameNameCheck = function(name)
                respond("GUILD_RENAME_NAME_CHECK", name, result(name), ((rename() or {}).errorTokens or {})[name])
            end
            api.RequestGuildRename = function(name)
                if not rename() or not rename().isNameChangeEnabled then return end
                local status = result(name)
                if status == 0 then rename().oldGuildName, S.guild.name = S.guild.name, name; respond("PLAYER_GUILD_UPDATE", "player") end
                respond("REQUESTED_GUILD_RENAME_RESULT", name, status)
            end
            api.RequestGuildRenameRefund = function()
                local r = rename()
                if not r or not leader() or not r.oldGuildName or not r.refundEligibleEndTime then return end
                if r.refundEligibleEndTime <= _G.GetTime() then return end
                local status = r.refundResult or 0
                if status == 0 then r.refundEligibleEndTime = 0 end
                respond("GUILD_RENAME_REFUND_RESULT", S.guild.name, status)
            end
            d.SubmitRequiredGuildRename = function(name)
                if not d.GetGuildRenameRequired() then return end
                local ok = result(name) == 0
                if ok then S.guild.name, S.guild.renameRequired = name, false; fire("PLAYER_GUILD_UPDATE", "player") end
                fire("REQUIRED_GUILD_RENAME_RESULT", ok)
            end
            for name, fn in pairs(api) do d["C_GuildInfo." .. name] = fn end
        end
        installGuild()
    end
    d.RequestGuildPartyState = function() fire("GUILD_PARTY_STATE_UPDATED", (d.InGuildParty())) end
    d.GetGuildRosterShowOffline = function() return S.player.showOffline == true end
    d.SetGuildRosterShowOffline = function(show) S.player.showOffline = show and true or false end
    d.InGuildParty = function()
        local p = S.guild and S.guild.party
        if not p then return false, 0, 0, 0 end
        return p.present >= p.required, p.present, p.required, p.xpMultiplier
    end
    do
        local function bank()
            if d["C_GuildBank.IsGuildBankEnabled"]() then return S.guild and S.guild.bank end
        end
        -- Blizzard_GuildBankUI uses one-based tabs. Reading a tab and
        -- editing its note are separate from renaming the tab itself.
        local function visible(i)
            local t = bankTabs()[i]
            if t and t.canView ~= false then return t end
        end
        d.CanEditGuildBankTabInfo = function()
            local b = bank()
            return b ~= nil and (S.guild.rankIndex == 0 or b.canEditTabInfo == true)
        end
        d.CanEditGuildTabInfo = function(i)
            local t = visible(i)
            return t ~= nil and (S.guild.rankIndex == 0 or t.canUpdateText == true)
        end
        d.SetGuildBankTabInfo = function(i, name, icon)
            local t = bankTabs()[i]
            if not t or not d.CanEditGuildBankTabInfo() or type(name) ~= "string" or not name:find("%S") then return end
            t.name, t.icon = name, icon or t.icon
            fire("GUILDBANK_UPDATE_TABS")
        end
        d.GetGuildBankText = function(i) local t = visible(i); return t and t.text end
        d.QueryGuildBankText = function(i)
            if visible(i) then fire("GUILDBANK_UPDATE_TEXT", i) end
        end
        d.SetGuildBankText = function(i, text)
            if not d.CanEditGuildTabInfo(i) or type(text) ~= "string" then return end
            bankTabs()[i].text = text
            fire("GUILDBANK_TEXT_CHANGED", i)
        end
        d.QueryGuildBankLog = function(i)
            if bank() and (visible(i) or i == _G.MAX_GUILDBANK_TABS + 1) then fire("GUILDBANKLOG_UPDATE") end
        end
        local function log(i)
            local t = visible(i)
            return t and t.transactions or {}
        end
        local function moneyLog() return bank() and bank().moneyTransactions or {} end
        local function age(row) return row.year or 0, row.month or 0, row.day or 0, row.hour or 0 end
        d.GetNumGuildBankTransactions = function(i) return #log(i) end
        d.GetGuildBankTransaction = function(i, index)
            local row = log(i)[index]
            if row then return row.type, row.name, row.itemLink, row.count, row.tab1, row.tab2, age(row) end
        end
        d.GetNumGuildBankMoneyTransactions = function() return #moneyLog() end
        d.GetGuildBankMoneyTransaction = function(index)
            local row = moneyLog()[index]
            if row then return row.type, row.name, row.amount, age(row) end
        end
        d.GetGuildBankMoney = function() local b = bank(); return b and b.money or 0 end
        if client == "forever" then
            d.GetGuildBankBonusDepositMoney = function() local b = bank(); return b and b.bonusDepositMoney or 0 end
        end
        d.CanGuildBankRepair = function() return bank() and bank().canRepair == true or false end
        d.CanWithdrawGuildBankMoney = function() return bank() and bank().canWithdraw == true or false end
        d.GetGuildBankWithdrawMoney = function() return bank() and bank().withdrawLimit or 0 end
        d.GetCurrentGuildBankTab = function() return bank() and bank().currentTab or 1 end
        d.SetCurrentGuildBankTab = function(tab) if bankTabs()[tab] then bank().currentTab = tab end end
    end
    d.GetCursorInfo = function()
        local c = S.cursor
        if not c then return nil end
        if c.type == "item" then local it = itemOf(c.id); return "item", it.id, c.link or it.link end
        if c.type == "spell" then return "spell", c.index or 1, c.bookType or "spell", c.id end
        if c.type == "money" or c.type == "guildbankmoney" then return c.type, c.amount or 0 end
        return c.type, c.id
    end
    function d.GetCursorPosition()
        local pos = (S.input and S.input.pointer) or (S.cursor and S.cursor.position) or S.pointer
        if pos then return pos[1], pos[2] end
        return 960, 540
    end
    -- InputDocumentation, UIParent.GetScaledCursorDelta and InputUtil.GetCursorDelta.
    -- All handlers see the same displacement until the frame finishes.
    function st.finishPointerFrame()
        S.lastPointerX, S.lastPointerY = d.GetCursorPosition()
    end
    function d.GetCursorDelta()
        local x, y = d.GetCursorPosition()
        return x - (S.lastPointerX or 960), y - (S.lastPointerY or 540)
    end

    -- ===== loot window, trainer, inspect, platform, movement =====
    local function lootSlots() return S.loot or {} end
    local function lootAt(slot) local x = lootSlots()[slot]; if x and x.looted then return nil end; return x end -- a taken slot stays empty
    if client == "forever" then
        -- GamepadActionBars sets the override before interacting and expects it to reset after autoloot.
        d["C_AutoLoot.SetUseAutoLootToggle"] = function(enabled)
            if type(enabled) == "boolean" then S.useAutoLootToggle = enabled end
        end
    end
    tipSource.SetLootCurrency = function(slot)
        local x = lootAt(slot)
        if x and x.currencyID then return tipSource.SetCurrencyTokenByID(x.currencyID) or tipSource.title(x) end
    end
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
    -- Warcraft Wiki GetLootInfo and the slot-indexed AutoLootTable fields in Classic LootFrame.lua.
    d.GetLootInfo = function()
        local rows = {}
        for slot = 1, d.GetNumLootItems() do
            local x = lootAt(slot)
            if x then
                local texture, name, quantity, _, quality, locked, isQuestItem = d.GetLootSlotInfo(slot)
                rows[slot] = {
                    texture = texture, item = x.money and d.GetCoinText(x.money) or name,
                    quantity = x.money and 0 or quantity, quality = quality, locked = locked,
                    roll = x.roll == true, isQuestItem = isQuestItem,
                }
            end
        end
        return rows
    end
    d.GetLootSlotLink = function(slot) local x = lootAt(slot); return x and not x.money and itemOf(x).link or nil end
    d.IsTradeskillTrainer = function() return S.merchant ~= nil and S.merchant.tradeskillTrainer and true or false end
    d.NotifyInspect = function(u)
        S.inspecting = u
        local id = d.CanInspect(u) and d.UnitGUID(u)
        local request = { guid = id }
        S.inspectRequest = request
        if id then
            _G.C_Timer.After(0, function()
                if S.inspectRequest == request and d.CanInspect(u) and d.UnitGUID(u) == id then
                    fire("INSPECT_READY", id)
                end
            end)
        end
    end
    d.ClearInspectPlayer = function() S.inspecting, S.inspectRequest = nil, nil end
    d.IsFalling = function() return S.player.falling and true or false end
    d.IsWindowsClient = function() return (S.player.platform or "windows") == "windows" end
    d.IsMacClient = function() return S.player.platform == "mac" end
    d.IsLinuxClient = function() return S.player.platform == "linux" end
    d.IsPlayerAtEffectiveMaxLevel = function() return (S.player.level or level) >= (S.player.maxLevel or 60) end
    -- LearnTalent(tab, index) spends a point when one is unspent and the talent has room (wiki: API LearnTalent).
    d.LearnTalent = function(i, j)
        local tb = tab(i); local x = tb and tb.talents and tb.talents[j]
        if x and (S.talents.unspent or 0) > d.GetGroupPreviewTalentPointsSpent() and (x.rank or 0) + (x.preview or 0) < (x.maxRank or 1) and eligible(tb, x) then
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
    d.GetDefaultScale = function()
        local _, h = physical()
        return 768 / h
    end
    local function uiScale()
        local s = S.screen or {}
        if s.uiScale then return s.uiScale end
        local use, scale = cvarValue("useUiScale"), tonumber(cvarValue("uiScale"))
        if use == "1" and scale and scale > 0 then return scale end
        return d.GetDefaultScale()
    end
    -- SettingsPanel:FinalizeCommit treats RestartGx and UpdateWindow as separate operations.
    -- Capture the configuration at restart, without firing a window change or reloading the UI.
    d.RestartGx = function()
        S.screen = S.screen or {}
        local w, h = physical()
        S.screen.gxRestarts = (S.screen.gxRestarts or 0) + 1
        S.screen.gx = { width = w, height = h, uiScale = uiScale() }
    end
    d.SetupFullscreenScale = function()
        local root = rawget(_G, "UIParent")
        if root and root.SetScale then root:SetScale(uiScale()) end
    end
    d.GetPhysicalScreenSize = function() return physical() end
    if client == "forever" then
        -- GamepadReticle:Recenter anchors from the bottom in physical pixels.
        d.GetCursorCenterPosition = function()
            local w, h = physical()
            return w / 2, h / 2
        end
    end
    d.GetScreenHeight = function() return 768 / uiScale() end
    d.GetScreenWidth = function() local w, h = physical(); return 768 / uiScale() * w / h end
    def("GetFramerate", function(before) local s = S.screen; if s and s.framerate then return s.framerate end; if before then return before() end end)

    -- The character's place: where the map says it is. A map id names the zone through the map tree (C_Map.GetMapInfo), so the zone
    -- texts follow it unless the state gives them. x and y are the position on that map (0 to 1, y down); the world position comes
    -- from the map's rectangle (C_Map.GetWorldPosFromMapPos) and goes back to any other map of the same instance.
    local function loc() return S.location or {} end
    local function externalEvent(location)
        local minimap = location.minimap
        if type(minimap) == "table" then return minimap.externalEvent end
    end
    do
        local function flag(key)
            local event = externalEvent(loc())
            return event ~= nil and event[key] == true
        end
        if client == "forever" then
            d["C_ExternalEventURL.CanShow"] = function() return flag("canShow") end
        end
        d["C_ExternalEventURL.HasURL"] = function() return flag("hasURL") end
        d["C_ExternalEventURL.IsNew"] = function() return flag("isNew") end
        d["C_ExternalEventURL.LaunchURL"] = function()
            local event = externalEvent(loc())
            if not event or not event.hasURL then return end
            -- A fixture supplies the outcome. A request never opens anything or changes novelty.
            event.launchRequested = true
            if client == "forever" and event.launchResult ~= nil then
                fire("EXTERNAL_EVENT_LAUNCH_URL_RESULT", event.launchResult)
            end
        end
    end
    d.IsIndoors = function() return loc().indoors == true end
    d.IsOutdoors = function() return loc().indoors == false end
    d["C_PlayerInfo.GetGlidingInfo"] = function()
        local l = loc()
        return l.gliding == true, l.gliding == true or l.canGlide == true, l.forwardSpeed or 0
    end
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
    -- Camelot FriendsFrame uses this for the zone term in its default /who search.
    d.GetAreaText = function() return _G.GetZoneText() end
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
    local function project(map, inst, wx, wy)
        local m = cmap()
        if not (m and m.GetWorldPosFromMapPos and inst and wx and wy) then return end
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
    end
    def("C_Map.GetPlayerMapPosition", function(before, map, u)
        local l, m = loc(), cmap()
        if lower(u) ~= "player" or not l.mapID then if before then return before(map, u) end end
        if map == l.mapID then return vec(l.x or 0.5, l.y or 0.5) end
        local inst, wx, wy = worldPos()
        if inst == nil or not m.GetWorldPosFromMapPos then return nil end
        return project(map, inst, wx, wy)
    end)
    -- MapDocumentation: prefer an explicit map. Otherwise use the smallest containing rectangle in the same instance.
    do
        local function containing(inst, world, parent)
            local best, size
            local function consider(id)
                local _, a = cmap().GetWorldPosFromMapPos(id, vec(0, 0))
                local _, b = cmap().GetWorldPosFromMapPos(id, vec(1, 1))
                if not (a and b) then return end
                local w, h = a.y - b.y, a.x - b.x
                if w and h and w > 0 and h > 0 and (not best or w * h < size or (w * h == size and id < best))
                    and project(id, inst, xyOf(world)) then best, size = id, w * h end
            end
            if parent then
                consider(parent)
                for _, m in ipairs(cmap().GetMapChildrenInfo(parent, nil, true) or {}) do consider(m.mapID) end
            else
                for id in pairs((env.data or {}).maps or {}) do consider(id) end
                if not best then consider(cmap().GetBestMapForUnit("player")) end
            end
            return best
        end
        d["C_Map.GetMapPosFromWorldPos"] = function(inst, world, override)
            if type(world) ~= "table" then return end
            local id = override or containing(inst, world)
            local pos = id and project(id, inst, xyOf(world))
            if pos then return id, pos end
        end
        d["C_Map.GetMapInfoAtPosition"] = function(id, x, y)
            local inst, world = cmap().GetWorldPosFromMapPos(id, vec(x, y))
            if world then return cmap().GetMapInfo(containing(inst, world, id)) end
        end
        local function convert(from, position, to)
            if not position then return end
            if from == to then return vec(xyOf(position)) end
            local inst, world = cmap().GetWorldPosFromMapPos(from, position)
            if world then return project(to, inst, xyOf(world)) end
        end
        d["C_Map.GetUserWaypointPositionForMap"] = function(id)
            local p = cmap().GetUserWaypoint()
            if p then return convert(p.uiMapID, p.position, id) end
        end
        d.GetCorpseRecoveryDelay = function()
            local c = loc().corpse
            return c and c.recoverAt and math.max(0, c.recoverAt - now()) or 0
        end
        d["C_DeathInfo.GetCorpseMapPosition"] = function(id)
            local c = loc().corpse
            if c then return convert(c.mapID, c, id) end
        end
        local function layer(id) return (loc().maps or {})[id] or {} end
        d["C_Map.GetMapArtID"] = function(id) return layer(id).artID end
        d["C_Map.MapHasArt"] = function(id) return (layer(id).artID or 0) > 0 end
        local function pin(r)
            local p = copy(r)
            if p.position then p.position = vec(xyOf(p.position)) end
            return p
        end
        -- DeathMapDataProvider tracks release and corpse separately. Graveyard pins belong to one map.
        d["C_DeathInfo.GetDeathReleasePosition"] = function(id)
            local pos = loc().deathRelease
            if pos then return convert(pos.mapID, pos, id) end
        end
        d["C_DeathInfo.GetGraveyardsForMap"] = function(id)
            local pins = {}
            for i, row in ipairs(layer(id).graveyards or {}) do pins[i] = pin(row) end
            return pins
        end
        d.GetCemeteryPreference = function() return loc().cemeteryPreference end
        d.IsCemeterySelectionAvailable = function()
            for _, row in ipairs(layer(loc().mapID).graveyards or {}) do
                if row.isGraveyardSelectable then return true end
            end
            return false
        end
        d.SetCemeteryPreference = function(id)
            if id == loc().cemeteryPreference then return end
            for _, row in ipairs(layer(loc().mapID).graveyards or {}) do
                if row.graveyardID == id and row.isGraveyardSelectable then
                    loc().cemeteryPreference = id
                    fire("CEMETERY_PREFERENCE_UPDATED")
                    return
                end
            end
        end
        -- GossipDataProvider keeps the selected map pin after closing the conversation.
        d["C_GossipInfo.GetPoiForUiMapID"] = function(map) return (layer(map).gossipPoi or {}).id end
        d["C_GossipInfo.GetPoiInfo"] = function(map, id)
            local poi = layer(map).gossipPoi
            if not poi or not id or id ~= poi.id then return nil end
            local row = pin(poi)
            row.id, row.inBattleMap = nil, row.inBattleMap == true
            return row
        end
        -- MapDocumentation and AreaLabelDataProvider. Art textures use
        -- 1-based layer indices. Missing layers and highlights have no returns.
        do
            local function api(name, fn) d["C_Map." .. name] = fn end
            api("GetFallbackWorldMapID", function() return loc().fallbackMapID or 947 end)
            api("GetBountySetIDForMap", function(id) return layer(id).bountySetID or 0 end)
            api("GetBountySetMaps", function(setID)
                local ids = {}
                for id, map in pairs(loc().maps or {}) do
                    if setID and map.bountySetID == setID then ids[#ids + 1] = id end
                end
                table.sort(ids)
                return ids
            end)
            api("GetMapArtBackgroundAtlas", function(id) return layer(id).backgroundAtlas or "" end)
            api("GetMapArtHelpTextPosition", function(id) return layer(id).helpTextPosition or 0 end)
            api("GetMapArtZoneTextPosition", function(id) return layer(id).zoneTextPosition or 0 end)
            api("GetMapArtLayerTextures", function(id, index)
                local textures = (layer(id).layerTextures or {})[index]
                if textures then return copy(textures) end
            end)
            api("GetMapBannersForMap", function(id) return copy(layer(id).banners or {}) end)
            api("GetMapLinksForMap", function(id)
                local out = {}
                for i, link in ipairs(layer(id).links or {}) do out[i] = pin(link) end
                return out
            end)
            api("GetMapDisplayInfo", function(id)
                local hide = layer(id).hideIcons
                if hide ~= nil then return hide end
            end)
            api("GetMapLevels", function(id)
                local r = layer(id).levels
                if r then return r.playerMinLevel, r.playerMaxLevel, r.petMinLevel or 0, r.petMaxLevel or 0 end
            end)
            local function texture(r)
                if r then
                    return r.fileDataID, r.atlasID, r.texturePercentageX, r.texturePercentageY,
                        r.textureX, r.textureY, r.scrollChildX, r.scrollChildY
                end
            end
            api("GetMapHighlightPulseInfo", function(id) return texture(layer(id).pulse) end)
            api("GetMapHighlightInfoAtPosition", function(id, x, y)
                for _, r in ipairs(layer(id).highlights or {}) do
                    if x >= r.left and x <= r.right and y >= r.top and y <= r.bottom then return texture(r) end
                end
            end)
            api("IsCityMap", function(id) return layer(id).city == true end)
            api("IsMapValidForNavBarDropdown", function(id) return layer(id).navBar == true end)
            api("RequestPreloadMap", function(id)
                if not id then return end
                S.location = loc()
                S.location.preloaded = S.location.preloaded or {}
                S.location.preloaded[id] = true
            end)
            api("CloseWorldMapInteraction", function()
                if S.location then S.location.worldMapInteraction = false end
            end)
        end
        do
            local function mini()
                S.location = loc()
                S.location.minimap = S.location.minimap or {}
                return S.location.minimap
            end
            d["C_Minimap.GetUiMapID"] = function() return mini().mapID or loc().mapID end
            d["C_Minimap.GetNumQuestPOIWorldEffects"] = function() return mini().worldEffectCount or 0 end
            d["C_Minimap.IsInsideQuestBlob"] = function(id) return (mini().questBlobs or {})[id] == true end
            d["C_Minimap.ShouldUseHybridMinimap"] = function() return mini().hybrid == true end
            d["C_Minimap.GetDrawGroundTextures"] = function() return mini().groundTextures ~= false end
            d["C_Minimap.SetDrawGroundTextures"] = function(on) mini().groundTextures = on == true end
            d["C_Minimap.IsRotateMinimapIgnored"] = function() return mini().ignoreRotate == true end
            d["C_Minimap.SetIgnoreRotateMinimap"] = function(on) mini().ignoreRotate = on == true end
        end
        if client == "forever" then
            d["C_AreaPoiInfo.GetQuestHubsForMap"] = function(id)
                local ids = {}
                for _,r in ipairs(layer(id).pois or {}) do if r.hub then ids[#ids+1] = r.areaPoiID end end
                return ids
            end
            for name,field in pairs({IsAreaPOICurrentlyRelatedToHub="pois",IsQuestCurrentlyRelatedToHub="quests"}) do
                d["C_QuestHub."..name] = function(id,hub)
                    for _,map in pairs(loc().maps or {}) do
                        for _,poi in ipairs(map.pois or {}) do
                            if poi.areaPoiID == hub and poi.hub then
                                for _,linked in ipairs(poi.hub[field] or {}) do if linked == id then return true end end
                            end
                        end
                    end
                    return false
                end
            end
        end
        if client=="forever" then
            local function filteredPOIs(field)
                return function(id)
                    local ids={}
                    for _,row in ipairs(layer(id).pois or {}) do
                        if row[field] then ids[#ids+1]=row.areaPoiID end
                    end
                    return ids
                end
            end
            d["C_AreaPoiInfo.GetEventsForMap"]=filteredPOIs("isEvent")
            d["C_AreaPoiInfo.GetDragonridingRacesForMap"]=filteredPOIs("isDragonridingRace")
            d["C_FogOfWar.GetFogOfWarForMap"]=function(id)
                local fog=layer(id).fogOfWar
                return fog and fog.fogOfWarID
            end
            d["C_FogOfWar.GetFogOfWarInfo"]=function(id)
                for _,map in pairs(loc().maps or {}) do
                    if map.fogOfWar and map.fogOfWar.fogOfWarID==id then return copy(map.fogOfWar) end
                end
            end
        end
        d["C_AreaPoiInfo.GetAreaPOIForMap"] = function(id)
            local ids = {}
            for i, r in ipairs(layer(id).pois or {}) do ids[i] = r.areaPoiID end
            return ids
        end
        d["C_AreaPoiInfo.GetAreaPOIInfo"] = function(id, poi)
            for _, r in ipairs(layer(id).pois or {}) do if r.areaPoiID == poi then return pin(r) end end
        end
        -- Timed status is static. A server countdown can be absent even on a timed POI.
        local function areaRecord(id)
            for _,map in pairs(loc().maps or {}) do
                for _,r in ipairs(map.pois or {}) do
                    if r.areaPoiID==id then return r end
                end
            end
        end
        d["C_AreaPoiInfo.IsAreaPOITimed"]=function(id)
            local r=areaRecord(id)
            local timed=r~=nil and (r.isTimed==true or r.timerSeconds~=nil)
            if client=="era" then return timed end
            return timed,r and r.hideTimerInTooltip
        end
        local timer=client=="era" and "GetAreaPOITimeLeft" or "GetAreaPOISecondsLeft"
        d["C_AreaPoiInfo."..timer]=function(id)
            local r=areaRecord(id)
            if r and r.timerSeconds then
                local seconds=math.max(0,r.timerEnd-now())
                return client=="era" and math.ceil(seconds/60) or math.ceil(seconds)
            end
        end
        -- MapExplorationDocumentation uses normalized coordinates. Fixtures supply explored hit rectangles.
        d["C_MapExplorationInfo.GetExploredAreaIDsAtPosition"] = function(id, position)
            local x, y = xyOf(position)
            local out = {}
            for _, r in ipairs(layer(id).explored or {}) do
                if x >= r.left and x <= r.right and y >= r.top and y <= r.bottom then out[#out + 1] = r.areaID end
            end
            if #out > 0 then return out end
        end
        d["C_Minimap.SetMinimapInsetInfo"] = function(low, high, scalar)
            S.minimapInset = { minAngle = low, maxAngle = high, scalar = scalar }
        end
        d["C_Minimap.ClearMinimapInsetInfo"] = function() S.minimapInset = nil end
        local function vignette(guid)
            for _, row in ipairs(loc().vignettes or {}) do if row.vignetteGUID == guid then return row end end
        end
        d["C_VignetteInfo.GetVignettes"] = function()
            local ids = {}
            for i, row in ipairs(loc().vignettes or {}) do ids[i] = row.vignetteGUID end
            return ids
        end
        d["C_VignetteInfo.GetVignetteInfo"] = function(guid) return copy(vignette(guid)) end
        d["C_VignetteInfo.GetVignettePosition"] = function(guid, map)
            local row = vignette(guid)
            if row and row.mapID == map and row.x and row.y then return vec(row.x, row.y), row.facing end
        end
        d["C_VignetteInfo.GetHealthPercent"] = function(guid)
            local row = vignette(guid)
            return row and row.healthPct
        end
        d["C_VignetteInfo.GetRecommendedGroupSize"] = function(guid)
            local row = vignette(guid)
            if row then return row.minGroupSize or 0, row.maxGroupSize or 0 end
        end
        d["C_Minimap.GetPOITextureCoords"] = function(index)
            local coords = (loc().poiTextureCoords or {})[index]
            if coords then return unpack(coords, 1, 4) end
        end
        d["C_ResearchInfo.GetDigSitesForMap"] = function(id)
            local out = {}
            for i, r in ipairs(layer(id).digSites or {}) do out[i] = pin(r) end
            return out
        end
        d["C_ZoneAbility.GetActiveAbilities"] = function() return copy(layer(loc().mapID).zoneAbilities or {}) end
        -- Blizzard_WorldMap and ItemRefHandlers: the chat link carries the point after the waypoint is cleared.
        d["C_Map.GetUserWaypointHyperlink"] = function()
            local p = cmap().GetUserWaypoint()
            if not (p and p.position) then return end
            local x, y = xyOf(p.position)
            return ("|Hworldmap:%d:%d:%d|h[%s]|h"):format(p.uiMapID, math.floor(x * 10000 + .5), math.floor(y * 10000 + .5),
                _G.MAP_PIN_HYPERLINK or "Map Pin Location")
        end
        d["C_Map.GetUserWaypointFromHyperlink"] = function(link)
            if type(link) ~= "string" then return end
            local raw = link:match("|H(worldmap:[^|]+)|h") or link
            local id, x, y = raw:match("^worldmap:(%d+):(%d+):(%d+)$")
            if not id or tonumber(x) > 10000 or tonumber(y) > 10000 or not cmap().CanSetUserWaypointOnMap(tonumber(id)) then return end
            return { uiMapID = tonumber(id), position = vec(tonumber(x) / 10000, tonumber(y) / 10000) }
        end
        local function worldMap()
            local rule = _G.Enum.GameRule and _G.Enum.GameRule.WorldMapDisabled
            if rule and _G.C_GameRules and _G.C_GameRules.IsGameRuleActive(rule) then return end
            return _G.WorldMapFrame
        end
        d["C_Map.OpenWorldMap"] = function(id)
            local frame = worldMap()
            if not frame then return end
            if frame.SetMapID then frame:SetMapID(id or cmap().GetBestMapForUnit("player")) end
            frame:Show()
        end
        d.ToggleWorldMap = function()
            local frame = worldMap()
            if frame then frame:SetShown(not frame:IsShown()) end
        end
        -- TaxiMapDocumentation separates the current flight master's slots from all known map pins.
        local function nodes(id) return layer(id).taxiNodes or {} end
        d["C_TaxiMap.GetAllTaxiNodes"] = function(id)
            local out = {}
            for i, r in ipairs(nodes(id)) do out[i] = pin(r); out[i].slotIndex = r.slotIndex or i end
            return out
        end
        d["C_TaxiMap.GetTaxiNodesForMap"] = function(id)
            local out = {}
            for i, r in ipairs(layer(id).mapTaxiNodes or nodes(id)) do
                out[i] = pin({ nodeID = r.nodeID, position = r.position, name = r.name, faction = r.faction, atlasName = r.atlasName,
                    textureKit = r.textureKit, isUndiscovered = r.isUndiscovered == true })
            end
            return out
        end
        d["C_TaxiMap.ShouldMapShowTaxiNodes"] = function(id) return #(layer(id).mapTaxiNodes or nodes(id)) > 0 end
        d.IsFlyableArea = function() return loc().flyable == true end
        d.IsAdvancedFlyableArea = function() return loc().advancedFlyable == true end
        d.GetTaxiBenchmarkMode = function() return S.taxiBenchmark == true end
        d.SetTaxiBenchmarkMode = function(enable) S.taxiBenchmark = enable == true end
        d.SetTaxiMap = function(texture)
            local id = loc().taxiMapID
            local file = id and layer(id).taxiTexture
            if file then texture:SetTexture(file) end
        end
        d.GetTaxiMapID = function() return loc().taxiMapID end
        d.NumTaxiNodes = function() return #nodes(loc().taxiMapID) end
        local function node(slot)
            for i, r in ipairs(nodes(loc().taxiMapID)) do if (r.slotIndex or i) == slot then return r end end
        end
        d.TaxiNodeName = function(slot) local r = node(slot); return r and r.name end
        d.TaxiNodeCost = function(slot) local r = node(slot); return r and r.cost end
        d.TaxiNodePosition = function(slot) local r = node(slot); if r and r.position then return xyOf(r.position) end end
        d.TaxiNodeGetType = function(slot)
            local r = node(slot)
            if r then return r.type or ({ [0] = "CURRENT", "REACHABLE", "UNREACHABLE" })[r.state] end
        end
        -- TaxiFrame and FM_FlightPathDataProvider index route legs from one, with separate source and destination slots.
        local function route(slot)
            local r = node(slot)
            if not r or d.TaxiNodeGetType(slot) ~= "REACHABLE" then return {} end
            if r.route then return r.route end
            for i, src in ipairs(nodes(loc().taxiMapID)) do
                if d.TaxiNodeGetType(src.slotIndex or i) == "CURRENT" then return { src.slotIndex or i, slot } end
            end
            return {}
        end
        d.GetNumRoutes = function(slot) return math.max(0, #route(slot) - 1) end
        d.TaxiIsDirectFlight = function(slot) return d.GetNumRoutes(slot) == 1 end
        d.TaxiGetNodeSlot = function(slot, leg, source)
            local path = route(slot)
            if leg and leg >= 1 and leg < #path then return path[source and leg or leg + 1] end
        end
        for _, side in ipairs({ "Src", "Dest" }) do
            local function endpoint(slot, leg) return node(d.TaxiGetNodeSlot(slot, leg, side == "Src")) end
            d["TaxiGet" .. side .. "X"] = function(slot, leg) local r = endpoint(slot, leg); return r and r.position and r.position.x end
            d["TaxiGet" .. side .. "Y"] = function(slot, leg) local r = endpoint(slot, leg); return r and r.position and r.position.y end
        end
        d.CloseTaxiMap = function()
            if loc().taxiMapID then S.location.taxiMapID = nil; fire("TAXIMAP_CLOSED") end
        end
        d.TakeTaxiNode = function(slot)
            local l, r, path = loc(), node(slot), route(slot)
            if l.taxi or #path < 2 or path[#path] ~= slot or d.TaxiNodeGetType(path[1]) ~= "CURRENT" then return end
            if not r.cost or r.cost < 0 or r.cost > S.money - d.GetPlayerTradeMoney() - d.GetCursorMoney() then return end
            local stops = {}
            for i = 2, #path do
                local stop = node(path[i])
                if not stop then return end
                stops[#stops + 1] = stop
            end
            local map = l.taxiMapID
            S.money, l.taxi, l.taxiEarlyLanding, l.taxiMapID = S.money - r.cost, true, nil, nil
            if r.cost > 0 then fire("PLAYER_MONEY") end
            fire("TAXIMAP_CLOSED")
            fire("PLAYER_CONTROL_LOST")
            if not r.legSeconds then return end
            for i, stop in ipairs(stops) do
                _G.C_Timer.After(i * r.legSeconds, function()
                    if S.location ~= l or not l.taxi then return end
                    l.taxiNodeID = stop.nodeID
                    if stop.position and map == l.mapID then l.x, l.y = xyOf(stop.position) end
                    if l.taxiEarlyLanding or i == #stops then
                        l.taxi, l.taxiEarlyLanding = false, nil
                        fire("PLAYER_CONTROL_GAINED")
                    end
                end)
            end
        end
    end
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
    -- SpellDocumentation: notify only on transitions, including loss of a
    -- checked target. Keep the registered identifier in the event payload.
    -- SwingTimerDocumentation distinguishes an unchecked target from one outside swing range.
    d["C_SwingTimer.IsTargetWithinSwingRange"] = function(kind)
        local target = unitRec("target")
        if target and not target.dead and d.UnitCanAttack("player", "target") then return (target.swingRange or {})[kind] end
    end
    d["C_SwingTimer.EnableRangeCheck"] = function(kind, enabled)
        S.swingRanges = S.swingRanges or {}
        S.swingRanges[kind] = enabled and { value = d["C_SwingTimer.IsTargetWithinSwingRange"](kind) } or nil
    end
    local function spellRanges(emit)
        for kind, previous in pairs(S.swingRanges or {}) do
            local current = d["C_SwingTimer.IsTargetWithinSwingRange"](kind)
            if previous.value ~= current then
                previous.value = current
                emit("PLAYER_SWING_RANGE_UPDATE", kind, current == true, current ~= nil)
            end
        end
        for id, previous in pairs(S.spellRanges or {}) do
            local current = d["C_Spell.IsSpellInRange"](id, "target")
            if previous.value ~= current then
                previous.value = current
                emit("SPELL_RANGE_CHECK_UPDATE", id, current == true, current ~= nil)
            end
        end
    end
    d["C_Spell.EnableSpellRangeCheck"] = function(id, enable)
        S.spellRanges = S.spellRanges or {}
        S.spellRanges[id] = enable and { value = d["C_Spell.IsSpellInRange"](id, "target") } or nil
    end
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
    local function knownItem(id, ownedOnly)
        if type(id) ~= "number" then return nil end
        for _, it in pairs(S.equipment) do if it.id == id then return it end end
        for _, b in pairs(S.bags) do for _, it in pairs(b.slots or {}) do if it.id == id then return it end end end
        if not ownedOnly and items[id] then return itemOf(id) end
    end
    tipSource.SetInventoryItemByID = function(id) return itemTip(knownItem(id)) end
    function tipSource.itemRef(link)
        local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
        local it = id and knownItem(id)
        if not it then return end
        -- CTProbe W24 measured four Hearthstone lines. T3 supplies the binding and use text.
        if id == 6948 and not it.tooltip then
            it = copy(it)
            local home = S.player.bindLocation
            local use = home and home ~= "" and ("Use: Returns you to " .. home ..
                ".  Speak to an Innkeeper in a different place to change your home location. (1 Hr Cooldown)") or "Use:"
            it.tooltip = { "Soulbound", "Unique", { left = use, color = { 0, 1, 0 } } }
        end
        local lines = itemTip(it)
        lines.item.referenceLink = link
        return lines
    end
    -- TooltipDataHandler and Classic item buttons request the same records as the corresponding window.
    function tipSource.item(row)
        if not row then return end
        if type(row) == "number" then return itemTip(knownItem(row) or itemOf(row)) end
        if row.id then return itemTip(itemOf(row)) end
        local id = row.itemID or (row.link and tonumber(row.link:match("item:(%d+)")))
        if id then
            local it = copy(row)
            it.id, it.quality = id, row.quality or row.qualityID
            return itemTip(itemOf(it))
        end
        return tipSource.title(row)
    end
    tipSource.SetHeirloomByItemID = tipSource.SetInventoryItemByID
    tipSource.SetToyByItemID = tipSource.SetInventoryItemByID
    tipSource.SetItemKey = tipSource.SetInventoryItemByID
    function tipSource.SetBagItemChild(bag, slot)
        local it = slotItem(bag, slot)
        return tipSource.item(it and it.childItem)
    end
    function tipSource.equipped(it)
        local e = it.slot and worn("player", it.slot)
        if e then return e.link == it.link end
        for _, x in pairs(S.equipment) do
            if x.link == it.link or not it.link and x.id == it.id then return true end
        end
        return false
    end
    function tipSource.SetUnit(token)
        local u = unitRec(token)
        local lines = u and u.exists ~= false and tipSource.title(u)
        if lines then lines.unit = { name = u.name, token = token, guid = u.guid }; return lines end
    end
    function tipSource.SetInboxItem(i, n)
        local m = mails()[i]
        return tipSource.item(m and m.items and m.items[n])
    end
    function tipSource.SetGuildBankItem(i, n)
        local t = bankTabs()[i]
        return tipSource.item(t and t.canView ~= false and t.slots and t.slots[n])
    end
    function tipSource.SetLootItem(slot)
        local x = lootAt(slot)
        return tipSource.item(x and not x.money and not x.currencyID and x)
    end
    function tipSource.SetTradeSkillItem(i, n)
        local r = recipes()[i]
        if r and not r.header then
            if not n then return tipSource.item(r.item) end
            local g = r.reagents and r.reagents[n]
            return tipSource.item(g and (g.id and g or g[1]))
        end
    end
    function tipSource.SetQuestLogSpecialItem(i)
        local q = logEntry(i)
        return tipSource.item(q and q.specialItem)
    end
    function tipSource.SetTalent(i, j) return tipSource.title({ name = d.GetTalentInfo(i, j) }) end
    function tipSource.SetSpellBookItem(i) return tipSource.title((book())[i]) end
    function tipSource.SetTotem(i) return tipSource.title((S.player.totems or {})[i]) end
    function tipSource.SetAction(i)
        local a = action(i)
        if a and a.type == "item" then return tipSource.SetInventoryItemByID(a.id) end
        return tipSource.title(a) or tipSource.title(a and a.type == "spell" and spells[a.id])
    end
    function tipSource.SetAchievementByID(id)
        if type(_G.GetAchievementInfo) ~= "function" then return end
        local found, name, _, _, _, _, _, description = _G.GetAchievementInfo(id)
        if found == id then return tipSource.title({ name = name, description = description }) end
    end
    def("C_Item.GetItemIconByID", function(before, id) local it = knownItem(id); if it then return it.texture end; if before then return before(id) end end)
    def("C_Item.GetItemIcon", function(before, id)
        if type(id) == "string" then id = tonumber(id:match("item:(%d+)")) or tonumber(id) end
        local it = knownItem(id)
        if it then return it.texture end
        if before then return before(id) end
    end)
    def("C_Item.GetItemMaxStackSizeByID", function(_, item)
        local id = _G.C_Item.GetItemIDForItemInfo(item)
        if not id or not _G.C_Item.IsItemDataCachedByID(id) then return nil end
        local it = knownItem(id)
        return it and it.maxStack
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
        local r = unitRec(u)
        return r ~= nil and (r.guid == token or same(token, u))
    end
    -- RaidMarkersDocumentation and Blizzard_GamepadTargeting/TargetLogic.lua.
    d.GetNextAvailableRaidTargetMarkerIndex = function(start, reverse, wrap, reuseDead)
        local limit = Constants.RaidMarkerConsts.MAX_RAID_TARGETS_USER
        local used = {}
        for token, index in pairs(S.markers or {}) do
            local u = unitRec(token) and token or d.UnitTokenFromGUID(token)
            if not (reuseDead and u and d.UnitIsDead(u) and not d.UnitIsFriend("player", u)) then used[index] = true end
        end
        local step = reverse and -1 or 1
        for offset = 0, limit - 1 do
            local index = start + step * offset
            if not wrap and (index < 1 or index > limit) then break end
            index = (index - 1) % limit + 1
            if not used[index] then return index end
        end
        return 0
    end
    -- Observe actual target changes during the gamepad selection window.
    d["C_GamepadTargeting.Enable"] = function()
        st.gamepadTargeting = { filter = st.gamepadFilter, selected = false }
    end
    d["C_GamepadTargeting.SetFilter"] = function(filter)
        st.gamepadFilter = filter
        if st.gamepadTargeting then st.gamepadTargeting.filter = filter end
    end
    d["C_GamepadTargeting.Disable"] = function()
        local active = st.gamepadTargeting
        st.gamepadTargeting = nil
        return active ~= nil and active.selected
    end
    d.RemoveRaidTargets = function()
        if not next(S.markers or {}) then return end
        S.markers = {}
        fire("RAID_TARGET_UPDATE")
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
        if index > 0 then S.markers[unitRec(u).guid] = index end
        if st.fireEvent then st.fireEvent("RAID_TARGET_UPDATE") end
    end

    -- Mouse, keyboard focus and modified clicks (wiki: API IsMouseButtonDown, GetMouseFoci, GetCurrentKeyBoardFocus, IsModifiedClick,
    -- GetModifiedClick, SetModifiedClick, IsMetaKeyDown). input.buttons lists the buttons held; the mouse focus is the topmost frame
    -- under the cursor (input.pointer, in pixels) from the widget model; the keyboard focus is the edit box that holds it. A modified
    -- click action names modifier keys (ALT, CTRL, SHIFT, NONE, with an optional -BUTTONn) and is down when those keys are (st.mods,
    -- ctx.modifier). The default assignments are Blizzard's Bindings XML (below).
    local BUTTONS = { "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5" }
    local function buttonName(b) if type(b) == "number" then return BUTTONS[b] end; return b end
    d.GetMouseButtonName = buttonName
    -- InputDocumentation describes two boolean queries. Fixture state selects the current device.
    d.IsUsingMouse = function() return (S.input or {}).device == "mouse" end
    d.IsUsingGamepad = function() return (S.input or {}).device == "gamepad" end
    def("IsMouseButtonDown", function(before, b)
        if st.clickButton and (b == nil or buttonName(b) == st.clickButton) then return true end
        local held = (S.input or {}).buttons
        if held == nil then if before then return before(b) end; return false end
        if b == nil then return next(held) ~= nil end
        return held[buttonName(b)] == true
    end)
    -- GamePadDocumentation. Device state includes ordered button, axis and stick arrays.
    -- InputDeviceIconSetManager asks for a specific device. HoldBindings omits its ID.
    do
        local function pad()
            S.input = S.input or { buttons = {} }
            S.input.gamepad = S.input.gamepad or {}
            return S.input.gamepad
        end
        d["C_GamePad.IsEnabled"] = function() return pad().enabled == true end
        -- Global cursor capability and free-look controls (9.0.1 Consolidated UI Changes).
        d.CanGamePadControlCursor = d["C_GamePad.IsEnabled"]
        d.IsGamePadCursorControlEnabled = function() return pad().cursorControl == true end
        d.SetGamePadCursorControl = function(enabled)
            local p = pad()
            p.cursorControl = p.enabled == true and enabled == true
        end
        d.CanAutoSetGamePadCursorControl = function(enabled)
            return d["C_GamePad.IsEnabled"]() and _G.GetCVarBool("GamePadCursorAutoEnable")
                and d.IsGamePadCursorControlEnabled() ~= enabled
        end
        d.IsGamePadFreelookEnabled = function() return pad().freeLook == true end
        d.SetGamePadFreeLook = function(enabled) pad().freeLook = enabled == true end
        d["C_GamePad.GetActiveDeviceID"] = function() return pad().activeDeviceID or 0 end
        local function installPad()
            local function api(name, fn) d["C_GamePad." .. name] = fn end
            local function device(id)
                local p = pad()
                return (p.devices or {})[id or p.activeDeviceID]
            end
            api("GetAllDeviceIDs", function()
                local ids = {}
                for id in pairs(pad().devices or {}) do ids[#ids + 1] = id end
                table.sort(ids)
                return ids
            end)
            api("GetCombinedDeviceID", function() return pad().combinedDeviceID or 0 end)
            api("GetPowerLevel", function(id) return (device(id) or {}).powerLevel or _G.Enum.GamePadPowerLevel.Unknown end)
            api("GetDeviceRawState", function(id)
                local r = device(id)
                if not r or not r.raw then return end
                local out = copy(r.raw)
                out.name = out.name or r.name
                out.rawButtons, out.rawAxes = out.rawButtons or {}, out.rawAxes or {}
                out.rawButtonCount, out.rawAxisCount = #out.rawButtons, #out.rawAxes
                return out
            end)
            for kind, field in pairs({ Button = "buttonNames", Axis = "axisNames", Stick = "stickNames" }) do
                api(kind .. "IndexToConfigName", function(i) return (pad()[field] or {})[i] end)
            end
            local function config(id, configs)
                if not id then return end
                for i, c in ipairs(configs or {}) do
                    if c.configID.vendorID == id.vendorID and c.configID.productID == id.productID then return c, i end
                end
            end
            api("GetAllConfigIDs", function()
                local ids = {}
                for i, c in ipairs(pad().configs or {}) do ids[i] = copy(c.configID) end
                return ids
            end)
            api("GetConfig", function(id) return copy((config(id, pad().configs))) end)
            api("SetConfig", function(c)
                local p = pad()
                if not (c and c.configID) then return end
                p.configs = p.configs or {}
                local _, i = config(c.configID, p.configs)
                p.configs[i or #p.configs + 1] = copy(c)
            end)
            api("DeleteConfig", function(id)
                local p = pad()
                local _, i = config(id, p.configs)
                if i then table.remove(p.configs, i) end
            end)
            api("ApplyConfigs", function()
                local p = pad()
                p.appliedConfigs = copy(p.configs or {})
                fire("GAME_PAD_CONFIGS_CHANGED")
            end)
            local function map(out, names, mappings, field, raw, empty)
                for _, mapping in ipairs(mappings or {}) do
                    for index, name in pairs(names or {}) do
                        if name == mapping[field] and raw and raw[mapping.rawIndex + 1] ~= nil then
                            for j = #out + 1, index do out[j] = empty end
                            out[index + 1] = raw[mapping.rawIndex + 1]
                        end
                    end
                end
            end
            api("GetDeviceMappedState", function(id)
                local p, r = pad(), device(id)
                if not r then return nil end
                local out = { name = r.name, labelStyle = r.labelStyle, buttons = copy(r.buttons or {}), axes = copy(r.axes or {}), sticks = copy(r.sticks or {}) }
                local c = config(r.raw, p.appliedConfigs)
                if c then
                    out.labelStyle = c.labelStyle or out.labelStyle
                    map(out.buttons, p.buttonNames, c.rawButtonMappings, "button", r.raw.rawButtons, false)
                    map(out.axes, p.axisNames, c.rawAxisMappings, "axis", r.raw.rawAxes, 0)
                end
                out.buttonCount, out.axisCount, out.stickCount = #out.buttons, #out.axes, #out.sticks
                return out
            end)
            api("GetAllowHoverEventsWithFreeLook", function() return pad().hover == true end)
            api("SetAllowHoverEventsWithFreeLook", function(on)
                local p = pad()
                if (p.hover == true) ~= on then
                    p.hover = on
                    fire("GAME_PAD_ALLOW_HOVER_EVENTS_WITH_FREE_LOOK_CHANGED", on)
                end
            end)
            api("SetLedColor", function(c) pad().ledColor = { r = c.r, g = c.g, b = c.b } end)
            api("GetLedColor", function()
                local c = pad().ledColor or pad().defaultLedColor or {}
                return _G.CreateColor(c.r or 0, c.g or 0, c.b or 0)
            end)
            api("ClearLedColor", function() pad().ledColor = nil end)
            api("AddSDLMapping", function(platform, mapping)
                local id = type(mapping) == "string" and mapping:match("^(%x+),[^,]+,%w+:[^,]+")
                if not id or #id ~= 32 or type(platform) ~= "number" then return false end
                local p = pad()
                p.sdlMappings = p.sdlMappings or {}
                p.sdlMappings[platform] = p.sdlMappings[platform] or {}
                p.sdlMappings[platform][id] = mapping
                return true
            end)
        end
        installPad()
        d["C_GamePad.ButtonIndexToBinding"] = function(i) return (pad().bindings or {})[i] end
        d["C_GamePad.ButtonBindingToIndex"] = function(binding)
            for i, name in pairs(pad().bindings or {}) do if name == binding then return i end end
            return nil
        end
        d.IsBindingForGamePad = function(binding)
            local key = type(binding) == "string" and binding:upper():match("([^-]+)$")
            return key and (key:match("^PAD[%w_]+$") ~= nil or d["C_GamePad.ButtonBindingToIndex"](key) ~= nil) or false
        end
        d["C_GamePad.SetVibration"] = function(kind, intensity)
            local p = pad()
            if not p.enabled then return end
            p.vibration = p.vibration or {}
            p.vibration[kind] = intensity
        end
        d["C_GamePad.StopVibration"] = function() pad().vibration = {} end
        d["C_GamepadUI.GetFirstGamepadActionStorageSlotIndex"] = function() return pad().firstStorageSlot or 0 end
        if client=="forever" then
            -- GamepadUIDocumentation and ActionBindingUtil. Reserved UI
            -- buttons do not consume storage on any standard page.
            local function inSlots(slot,first,size)
                return isID(first) and isID(slot) and slot>=first and slot-first<size
            end
            d["C_GamepadUI.GetFirstGamepadPetActionStorageSlotIndex"]=function() return pad().firstPetStorageSlot end
            d["C_GamepadUI.GetFirstGamepadActionBarStorageSlotIndexForActiveStance"]=function() return pad().firstActiveStanceSlot end
            d["C_GamepadUI.IsValidGamepadActionStorageSlotIndex"]=function(slot)
                local c,p=Constants.GamepadActionBarConstants,pad()
                local usable=c.NUM_PAGEABLE_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT_STANDARD_PAGE
                    -c.NUM_RESERVED_SLOTS_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT
                return inSlots(slot,p.firstStorageSlot,usable*c.NUM_STANDARD_PAGES_PER_GAMEPAD_ACTION_BAR_PAGE_UNIT)
                    or inSlots(slot,p.firstActiveStanceSlot,c.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR)
            end
            d["C_GamepadUI.IsValidGamepadPossessBarStorageSlotIndex"]=function(slot)
                return inSlots(slot,pad().firstPetStorageSlot,Constants.GamepadActionBarConstants.NUM_SLOTS_PER_GAMEPAD_ACTION_BAR)
            end
        end
    end
    d.GetMouseButtonClicked = function() return (S.input or {}).clickedButton or "" end
    -- Integrate movement on reads and changes so the test clock, not wall time,
    -- controls the view. The camera has no collision geometry offline.
    do
        local function zoom(input, delta)
            local maximum = math.min(50, 15 * (tonumber(_G.GetCVar("cameraDistanceMaxZoomFactor")) or 1))
            input.zoom = math.max(0, math.min(maximum, (input.zoom or 0) + delta))
        end
        local function camera()
            S.input = S.input or { buttons = {} }
            local input = S.input
            if input.viewTime then
                local t = now()
                local dt = t - input.viewTime
                input.viewTime = t
                if dt > 0 then
                    local function change(plus, minus, cvar)
                        return ((plus or 0) - (minus or 0)) * dt * (tonumber(_G.GetCVar(cvar)) or 0)
                    end
                    if input.viewIn or input.viewOut then zoom(input, change(input.viewOut, input.viewIn, "cameraZoomSpeed")) end
                    if input.viewUp or input.viewDown then
                        input.pitch = (input.pitch or 0) + change(input.viewUp, input.viewDown, "cameraPitchMoveSpeed")
                    end
                    if input.viewLeft or input.viewRight then
                        input.yaw = ((input.yaw or 0) + change(input.viewLeft, input.viewRight, "cameraYawMoveSpeed")) % 360
                    end
                end
            end
            return input
        end
        function st.syncCamera()
            if S.input and S.input.viewTime then camera() end
        end
        for _, direction in ipairs({ "Left", "Right", "Up", "Down", "In", "Out" }) do
            local key = "view" .. direction
            d["MoveView" .. direction .. "Start"] = function(speed)
                local input = camera()
                input.viewTime = now()
                input[key] = speed or 1
            end
            d["MoveView" .. direction .. "Stop"] = function() camera()[key] = nil end
        end
        d.GetCameraZoom = function() return S.input and camera().zoom or 0 end
        d.CameraZoomIn = function(amount) zoom(camera(), -(amount or 1)) end
        d.CameraZoomOut = function(amount) zoom(camera(), amount or 1) end
        d.FlipCameraYaw = function(angle)
            local input = camera()
            input.yaw = ((input.yaw or 0) + angle) % 360
        end
        -- Bindings_Standard and Bindings_Camelot name five views. Slot one
        -- stays first person. Unrecorded presets use the fixture's initial zoom.
        d.SaveView = function(index)
            if index < 2 or index > 5 then return end
            local input = camera()
            S.views = S.views or {}
            S.views[index] = { zoom = input.zoom or 0, yaw = input.yaw, pitch = input.pitch }
        end
        d.ResetView = function(index) if S.views then S.views[index] = nil end end
        d.SetView = function(index)
            if index < 1 or index > 5 then return end
            local input = camera()
            local view = S.views and S.views[index]
            input.zoom = index == 1 and 0 or (view and view.zoom or input.initialZoom or 0)
            input.yaw, input.pitch = view and view.yaw or 0, view and view.pitch or 0
            _G.SetCVar("cameraView", index)
        end
        local function cycle(delta)
            local current = tonumber(_G.GetCVar("cameraView")) or 1
            d.SetView((current - 1 + delta) % 5 + 1)
        end
        d.NextView = function() cycle(1) end
        d.PrevView = function() cycle(-1) end
    end
    d.MouselookStart = function() S.input = S.input or {}; S.input.mouselooking = true end
    d.MouselookStop = function() if S.input then S.input.mouselooking = false end end
    d.IsMouselooking = function()
        local input = S.input or {}
        return input.mouselooking == true or input.worldLeft == true or input.worldRight == true
    end
    if client == "forever" then
        -- GamepadReticle uses visibility to show its aiming icons when the cursor is hidden.
        d.IsCursorVisible = function()
            return not d.IsMouselooking() and (not d.IsUsingGamepad() or d.IsGamePadCursorControlEnabled())
        end
    end
    -- Blizzard_NamePlates and GamepadActionBars query the result before displaying the icon.
    d.SetUnitCursorTexture = function(texture, unit, style, includeLowPriority, preferGamepadIcon)
        local u = unitRec(unit)
        if not u or (u.cursorLowPriority and not includeLowPriority) then return false end
        local icon = preferGamepadIcon and u.gamepadCursorTexture or u.cursorTexture
        if not icon then return false end
        texture:SetTexture(icon)
        return true
    end
    -- CinematicDocumentation. A cancellable in-world scene and an opening cinematic
    -- have separate checks in Gamepad/UI/CinematicMovie.lua. StopCinematic shares this state.
    d.InCinematic = function() return (S.cinematic or {}).playing == true end
    d.IsInCinematicScene = function() return (S.cinematic or {}).scene == true end
    d.CanCancelScene = function() return d.IsInCinematicScene() and S.cinematic.canBeCancelled == true end
    d.CancelScene = function() if d.CanCancelScene() then S.cinematic.scene = false end end
    d.OpeningCinematic = function()
        if d.InCinematic() then return end
        S.cinematic = S.cinematic or {}
        S.cinematic.playing = true
        fire("CINEMATIC_START", S.cinematic.canBeCancelled ~= false, S.cinematic.forcedAspectRatio or 0)
    end
    -- MovieFrame can still be playing when an opening cinematic stops.
    do
        local function movie(id)
            local c = S.cinematic
            return c and c.movies and c.movies[id]
        end
        d.CinematicStarted = function(kind, id, canCancel)
            S.cinematic = S.cinematic or {}
            S.cinematic.currentMovie = { kind = kind, id = id, canCancel = canCancel ~= false }
        end
        d.CinematicFinished = function(kind, canceled, failed)
            local c = S.cinematic
            local current = c and c.currentMovie
            if not current or current.kind ~= kind then return end
            current.userCanceled, current.didError = canceled == true, failed == true
            c.lastMovie, c.currentMovie = current, nil
        end
        d.GetCurrentCinematicSummary = function()
            local current = S.cinematic and S.cinematic.currentMovie
            local row = current and movie(current.id)
            return row and row.summary or ""
        end
        d.GetMovieDownloadProgress = function(id)
            local row = movie(id)
            if not row then return false, 0, 0 end
            return row.inProgress == true, row.downloaded or 0, row.total or 0
        end
        d.PreloadMovie = function(id)
            local row = movie(id)
            if row and not row.isLocal and (row.downloaded or 0) < (row.total or 0) then row.inProgress = true end
        end
        d.CancelPreloadingMovie = function(id)
            local row = movie(id)
            if row then row.inProgress = false end
        end
        for name, field in pairs({ IsMovieLocal = "isLocal", IsMoviePlayable = "playable", IsMovieReadable = "readable" }) do
            d[name] = function(id) return (movie(id) or {})[field] == true end
        end
    end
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
    -- Blizzard_FrameXML Bindings_Vanilla.xml and Bindings_Camelot.xml.
    -- Numeric entries preserve declaration order. Named entries hold defaults.
    local MODIFIED = st.modifiedClicks or {}
    if not st.modifiedClicks then
        local function add(action, key)
            MODIFIED[#MODIFIED+1], MODIFIED[action] = action, key
        end
        add("SELFCAST", "ALT")
        if client ~= "era" then add("EXPANDTOOLTIP", "SHIFT") end
        add("FOCUSCAST", "NONE")
        if client ~= "era" then add("MOUSEOVERCAST", "NONE") end
        add("AUTOLOOTTOGGLE", "SHIFT")
        add("MAILAUTOLOOTTOGGLE", "SHIFT")
        add("STICKYCAMERA", "CTRL")
        add("CHATLINK", "SHIFT-BUTTON1")
        add("DRESSUP", "CTRL-BUTTON1")
        add("EXPANDITEM", "SHIFT-BUTTON2")
        add("SPLITSTACK", "SHIFT")
        add("PICKUPACTION", "SHIFT")
        add("PICKUPITEM", "SHIFT")
        add("COMPAREITEMS", "SHIFT")
        add("OPENALLBAGS", "SHIFT")
        add("QUESTWATCHTOGGLE", "SHIFT")
        if client ~= "era" then add("RECIPEWATCHTOGGLE", "SHIFT") end
        add("TOKENWATCHTOGGLE", "SHIFT")
        add("SHOWITEMFLYOUT", "ALT")
        add("SHOWMULTICASTFLYOUT", "ALT")
    end
    d.GetNumModifiedClickActions = function() return #MODIFIED end
    d.GetModifiedClickAction = function(i)
        if type(i) == "number" then return MODIFIED[i] end
    end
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
    d.IsLeftMetaKeyDown = function()
        local keys = S.input and S.input.keys
        return (st.mods and st.mods.meta) == true or (keys and (keys.LMETA or keys.META)) == true
    end
    d.IsRightMetaKeyDown = function() return (S.input and S.input.keys and S.input.keys.RMETA) == true end
    d.IsMetaKeyDown = function() return d.IsLeftMetaKeyDown() or d.IsRightMetaKeyDown() end
    local function keyDown(name)
        local m = st.mods or {}
        if name == "SHIFT" then return m.shift == true elseif name == "CTRL" then return m.ctrl == true
        elseif name == "ALT" then return m.alt == true elseif name == "META" then return d.IsMetaKeyDown() end
        return false
    end
    d.IsKeyDown = function(key)
        if type(key) ~= "string" then return false end
        key = key:upper()
        return keyDown(key) or (S.input and S.input.keys and S.input.keys[key]) == true
    end
    d.IsModifiedClick = function(action)
        if action == nil then return keyDown("SHIFT") or keyDown("CTRL") or keyDown("ALT") or keyDown("META") end
        local key = d.GetModifiedClick(action)
        if key == nil or key == "NONE" then return false end
        for part in key:gmatch("[^-]+") do if not part:match("^BUTTON") and not keyDown(part) then return false end end -- SHIFT-BUTTON1: the click is the button
        return true
    end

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
    -- ActionBarFrameDocumentation and Deprecated_ActionBar.lua on both clients. The numbered page is independent
    -- of the special indices selected by ActionBarController. Their values are fixture data, not portable constants.
    do
        local function bar() return S.player.actionBar or {} end
        d.GetActionBarPage = function() return bar().page or 1 end
        d.ChangeActionBarPage = function(page)
            if type(page) ~= "number" or page % 1 ~= 0 or page < 1 or page > _G.NUM_ACTIONBAR_PAGES or page == d.GetActionBarPage() then return end
            S.player.actionBar = bar()
            S.player.actionBar.page = page
            fire("ACTIONBAR_PAGE_CHANGED")
        end
        d["C_ActionBar.SetActionBarPage"] = d.ChangeActionBarPage
        -- Blizzard_SettingsDefinitions_Frame/ActionBars.lua mirrors toggles for bars 2 through 8.
        d.GetActionBarToggles = function()
            local t = bar().toggles or {}
            return unpack(t, 1, 7)
        end
        d.SetActionBarToggles = function(...)
            local t = { ... }
            runOrQueue(function()
                S.player.actionBar = bar()
                S.player.actionBar.toggles = t
            end)
        end
        d.GetBonusBarOffset = function() return bar().bonusOffset or 0 end
        d.HasBonusActionBar = function() return d.GetBonusBarOffset() > 0 end
        d.HasExtraActionBar = function() return bar().extra == true end
        d.HasOverrideActionBar = function() return bar().override == true end
        d.HasTempShapeshiftActionBar = function() return bar().tempShapeshift == true end
        d.HasVehicleActionBar = function() return S.player.vehicle == true end
        d["C_ActionBar.ShouldOverrideBarShowHealthBar"] = function() return bar().showHealth == true end
        d["C_ActionBar.ShouldOverrideBarShowManaBar"] = function() return bar().showMana == true end
        d.GetOverrideBarSkin = function() return bar().overrideSkin end
        d["C_ActionBar.GetOverrideBarSkin"] = d.GetOverrideBarSkin
        d.ActionBarController_GetCurrentActionBarState = function()
            local skin = S.player.vehicleSkin
            if d.HasVehicleActionBar() and skin and skin ~= "" or d.HasOverrideActionBar() and (bar().overrideSkin or 0) ~= 0 then
                return _G.LE_ACTIONBAR_STATE_OVERRIDE
            end
            return _G.LE_ACTIONBAR_STATE_MAIN
        end
        d.ActionBarController_UpdateAllSpellHighlights = function()
            for _, frame in pairs((_G.ActionBarButtonEventsFrame or {}).frames or {}) do frame:UpdateSpellHighlightMark() end
        end
        function tipSource.SetPossession(i)
            local a = bar().possess and (bar().possessActions or {})[i]
            return tipSource.title(a) or tipSource.title(a and spells[a.spellID])
        end
        d.GetPossessInfo = function(i)
            local a = bar().possess and (bar().possessActions or {})[i]
            if a then return a.texture, a.spellID, a.enabled ~= false end
        end
        d.CancelPetPossess = function()
            if not bar().possess then return end
            bar().possess = false
            if S.pet then S.pet.possessed = false end
            fire("UPDATE_POSSESS_BAR")
        end
        d["C_LevelLink.IsActionLocked"] = function(slot) return (action(slot) or {}).levelLinkLocked == true end
        local buttons = setmetatable({}, { __mode = "k" })
        d["C_ActionBar.RegisterActionUIButton"] = function(frame, slot, cooldown)
            buttons[frame] = { slot = slot, cooldown = cooldown }
        end
        d["C_ActionBar.UnregisterActionUIButton"] = function(frame) buttons[frame] = nil end
        d.IsPlayerAttacking = function(unit)
            local target = unitRec(unit)
            return target ~= nil and target.exists ~= false and S.player.meleeTargetGUID == target.guid
                and target.guid ~= nil
        end
        local function setAttack(active)
            local changed = false
            for slot, a in pairs(S.actionbars) do
                if a.attack then
                    local spell = a.type == "spell" and spellKey(a.id)
                    if d.IsCurrentAction(slot) ~= active or spell and d.IsCurrentSpell(spell) ~= active then
                        a.current, changed = active, true
                        if spell then S.active[spell] = active and true or nil end
                    end
                end
            end
            for frame, registration in pairs(buttons) do
                if d.IsAttackAction(registration.slot) then frame:SetChecked(active) end
            end
            if changed then
                fire("ACTIONBAR_UPDATE_STATE")
                fire(active and "PLAYER_ENTER_COMBAT" or "PLAYER_LEAVE_COMBAT")
            end
        end
        -- PlayerScriptDocumentation and SlashCommands.lua on both clients.
        d.StartAttack = function(name, exactMatch)
            if name == nil or name == "" then name = "target" end
            local target = unitRec(name)
            if not target then
                local current = unitRec("target")
                local search, currentName = lower(name), current and lower(current.name)
                if search and currentName and (search == currentName or not exactMatch and currentName:sub(1, #search) == search) then
                    name, target = "target", current
                end
            end
            if target and target.exists ~= false and not target.dead and not target.ghost
                and not target.outOfPhase and d.UnitCanAttack("player", name) then
                S.player.meleeTargetGUID = target.guid
                setAttack(true)
            end
        end
        d.AttackTarget = function() d.StartAttack() end
        d.StopAttack = function()
            S.player.meleeTargetGUID = nil
            setAttack(false)
        end
        d.IsPossessBarVisible = function() return bar().possess == true end
        for name, key in pairs({ Bonus = "bonusIndex", Extra = "extraIndex", Override = "overrideIndex", Vehicle = "vehicleIndex",
            TempShapeshift = "tempShapeshiftIndex", MultiCast = "multiCastIndex" }) do
            d["C_ActionBar.Get" .. name .. "BarIndex"] = function() return bar()[key] end
        end
        d.IsAttackAction = function(slot) local a = action(slot); return a ~= nil and a.attack == true end
        d.IsAutoRepeatAction = function(slot) local a = action(slot); return a ~= nil and a.autoRepeat == true end
        d.IsCurrentAction = function(slot)
            local a = action(slot)
            if not a then return false end
            if a.current ~= nil then return a.current == true end
            return a.type == "spell" and d.IsCurrentSpell(a.id)
        end
        d.IsConsumableAction = function(slot)
            local a = action(slot)
            if not a then return false end
            if a.consumable ~= nil then return a.consumable == true end
            if a.type ~= "item" then return false end
            local it = knownItem(a.id)
            if it and it.classID then return it.classID == _G.Enum.ItemClass.Consumable end
            return not d.IsEquippedAction(slot)
        end
        d.IsStackableAction = function(slot)
            local a = action(slot)
            if not a then return false end
            if a.stackable ~= nil then return a.stackable == true end
            if a.type ~= "item" then return false end
            local it = knownItem(a.id)
            if it and it.maxStack then return it.maxStack > 1 end
            return not d.IsEquippedAction(slot)
        end
        d["C_ActionBar.IsOnBarOrSpecialBar"] = function(spell, set)
            local id = spellKey(spell)
            if not id then return false end
            local sets = _G.Enum.ActionBarSet
            for _, a in pairs(S.actionbars) do
                if a.type == "spell" and a.id == id and (not sets or set == nil or set == sets.All or set == (a.gamepad and sets.Gamepad or sets.Mkb)) then
                    return true
                end
            end
            return false
        end
        -- ActionButton.lua uses an action slot here, not the corresponding pet bar index.
        local function petButton(slot)
            local a = action(slot)
            if not a then return end
            if a.petSlot then return S.pet and S.pet.actions and S.pet.actions[a.petSlot] end
            return a
        end
        d.GetActionAutocast = function(slot)
            local a = petButton(slot)
            local allowed = a ~= nil and a.autoCastAllowed == true
            return allowed, allowed and a.autoCastEnabled == true
        end
        d["C_ActionBar.IsAutoCastPetAction"] = function(slot) return (d.GetActionAutocast(slot)) end
        d["C_ActionBar.IsEnabledAutoCastPetAction"] = function(slot) return select(2, d.GetActionAutocast(slot)) end
        d["C_ActionBar.ToggleAutoCastPetAction"] = function(slot)
            local button = action(slot)
            if button and button.petSlot then return d.TogglePetAutocast(button.petSlot) end
            if button and button.autoCastAllowed then button.autoCastEnabled = not button.autoCastEnabled end
        end
        for _, name in ipairs({ "GetActionBarPage", "GetBonusBarOffset", "HasBonusActionBar", "HasExtraActionBar", "HasOverrideActionBar",
            "HasTempShapeshiftActionBar", "HasVehicleActionBar", "IsPossessBarVisible", "IsAttackAction", "IsAutoRepeatAction",
            "IsCurrentAction", "IsConsumableAction", "IsStackableAction", "GetActionAutocast" }) do
            d["C_ActionBar." .. name] = d[name]
        end
    end
    local function P() return S.player end
    -- unit flags a test sets on the unit (ctx.character target = { name =, tapDenied = true })
    for path, key in pairs({ UnitIsTapDenied = "tapDenied", UnitIsFeignDeath = "feignDeath", UnitIsCharmed = "charmed", UnitIsPVPFreeForAll = "ffa",
        UnitIsNPCAsPlayer = "npcAsPlayer", UnitIsInteractable = "interactable", UnitIsPossessed = "possessed",
        UnitInPartyShard = "inPartyShard", UnitIsInInteractRange = "inInteractRange", UnitUsesAmmo = "usesAmmo",
        UnitControllingVehicle = "controllingVehicle", UnitIsTrivial = "trivial", UnitIsDND = "dnd", UnitIsOtherPlayersPet = "otherPlayersPet", UnitIsGameObject = "gameObject", UnitIsQuestBoss = "questBoss", UnitInPartyIsAI = "ai",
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
        local r = resource(unitRec(u), kind)
        if not r then return 0 end
        return r.maxPower - r.power
    end
    onUnit("UnitGetTotalAbsorbs", function(r) return r.absorb or 0 end, 0)
    onUnit("UnitGetTotalHealAbsorbs", function(r) return r.healAbsorb or 0 end, 0)
    onUnit("UnitStagger", function(r) return r.stagger end)
    -- PartyInfoDocumentation and CompactUnitFrame: unanswered members become notready when the check expires.
    local function finishReady(g)
        if S.group ~= g or not g.readyUntil then return end
        g.readyUntil = nil
        for key, value in pairs(g.answers) do if value == "waiting" then g.answers[key] = "notready" end end
        fire("READY_CHECK_FINISHED", false)
    end
    local function startReady(name, emit)
        local g = S.group
        if not g or g.readyUntil then return end
        local duration = g.readyDuration or 30
        g.readyUntil, g.answers = now() + duration, {}
        for _, e in ipairs(groupRoster()) do
            g.answers[e.rec.guid] = e.rec.name == name and "ready" or "waiting"
        end
        local answers = g.answers
        _G.C_Timer.After(duration, function() if g.answers == answers then finishReady(g) end end)
        emit("READY_CHECK", name, duration)
    end
    d.GetReadyCheckTimeLeft = function()
        local deadline = S.group and S.group.readyUntil
        return deadline and math.max(0, deadline - now()) or 0
    end
    onUnit("GetReadyCheckStatus", function(r)
        local answers = S.group and S.group.answers
        return answers and answers[r.guid] or r.readyCheck
    end)
    d.DoReadyCheck = function()
        if d.UnitIsGroupLeader("player") or d.UnitIsGroupAssistant("player") then startReady(playerRec().name, fire) end
    end
    d["C_PartyInfo.DoReadyCheck"] = d.DoReadyCheck
    d["C_PartyInfo.ConfirmReadyCheck"] = function(ready)
        local g, id = S.group, playerRec().guid
        if not g or not g.readyUntil or g.answers[id] ~= "waiting" then return end
        g.answers[id] = ready and "ready" or "notready"
        fire("READY_CHECK_CONFIRM", "player", ready)
        for _, answer in pairs(g.answers) do if answer == "waiting" then return end end
        finishReady(g)
    end
    d.ConfirmReadyCheck = d["C_PartyInfo.ConfirmReadyCheck"]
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
    -- SlashCommands accepts a name prefix. UnitPopup supplies a full name with exactMatch.
    d.FollowUnit = function(name, exactMatch)
        local key = lower(name)
        if not key or key == "" or key == "0" then key = "target" end
        local r = unitRec(key)
        if not r then
            local function matches(candidate)
                if not candidate then return false end
                local short = lower(candidate.name)
                local full = candidate.realm and short .. "-" .. lower(candidate.realm) or short
                return short == key or full == key or (not exactMatch and full:sub(1, #key) == key)
            end
            if matches(S.target) then r = S.target end
            for _, entry in ipairs(groupRoster()) do
                if not r and not entry.isPlayer and matches(entry.rec) then r = entry.rec end
            end
        end
        if not r or not r.player or r.guid == guid or r.hostile or r.dead or r.connected == false
            or (r.distance or 0) > INTERACT[4] or S.following == r.guid then return end
        if S.following then fire("AUTOFOLLOW_END") end
        S.following = r.guid
        fire("AUTOFOLLOW_BEGIN", r.name)
    end
    d.UnitDistanceSquared = function(u)
        local r = unitRec(u)
        if not r then return 0, false end
        local yd = r.distance or 0
        return yd * yd, true
    end
    do
        -- UnitDocumentation (Era and Forever): threat queries take a mob token.
        -- Fixtures key threatByMob by mob GUID so aliases see the same encounter.
        local function mobThreat(r, mob)
            local target = unitRec(mob)
            return target and r.threatByMob and r.threatByMob[target.guid]
        end
        onUnit("UnitThreatSituation", function(r, _, mob)
            if not r.threatByMob then return r.threat end
            if mob ~= nil then
                local t = mobThreat(r, mob)
                return t and t.status
            end
            -- CompactUnitFrame uses the one-argument form for the unit's maximum status.
            local status = r.threat
            for _, t in pairs(r.threatByMob) do
                if t.status and (not status or t.status > status) then status = t.status end
            end
            return status
        end)
        onUnit("UnitThreatLeadSituation", function(r, _, mob)
            local t = mobThreat(r, mob)
            if t and t.leading == false then return 3 end
            return t and t.leadStatus
        end)
        onUnit("UnitThreatPercentageOfLead", function(r, _, mob)
            local t = mobThreat(r, mob)
            return t and t.percentageOfLead
        end)
        d.UnitDetailedThreatSituation = function(u, mob)
            local r = unitRec(u)
            local t = r and r.threatDetail
            if r and mob ~= nil and r.threatByMob then t = mobThreat(r, mob) end
            if not t then
                if mob ~= nil then return end
                return nil
            end
            return t.tanking and true or false, t.status or 0, t.scaledPct or 0, t.rawPct or 0, t.value or 0
        end
        local THREAT = { [0] = { 0.69, 0.69, 0.69 }, { 1, 1, 0.47 }, { 1, 0.6, 0 }, { 1, 0, 0 } } -- wiki: API GetThreatStatusColor
        d.GetThreatStatusColor = function(status) local c = THREAT[tonumber(status) or -1]; if c then return c[1], c[2], c[3] end end
    end
    -- Group assignments and roles (wiki: API GetPartyAssignment, UnitSetRole, InitiateRolePoll)
    d.UnitSetRole = function(u, role)
        local r, k = unitRec(u)
        if not r then return false end
        local priorRole = r.role or "NONE"
        if k == "player" then S.player.role = role else r.role = role end
        if role and role ~= priorRole then fire("ROLE_CHANGED_INFORM", r.name, d.UnitName("player"), priorRole, role) end
        fire("PLAYER_ROLES_ASSIGNED")
        return true
    end
    d.InitiateRolePoll = function() if S.group then fire("ROLE_POLL_BEGIN", (BASE_NAME or function() return "Tester" end)("player")) end end
    -- PartyInfoDocumentation, UnitDocumentation and Blizzard_RaidUI. Roster mutations are immediate in this client.
    do
        local function byGUID(id)
            if id then for _, e in ipairs(groupRoster()) do if e.rec.guid == id then return e.rec end end end
        end
        d.IsGUIDInGroup = function(id, category) return inGroup(category) and byGUID(id) ~= nil end
        d["C_PartyInfo.IsGUIDInGroup"] = d.IsGUIDInGroup
        d["C_PlayerInfo.GUIDIsPlayer"] = function(id) return type(id) == "string" and id:match("^Player%-") ~= nil end
        d.UnitClassFromGUID = function(id)
            local r = byGUID(id) or unitRec(d.UnitTokenFromGUID(id))
            if r and r.class then return classLocal(r.class), r.class, CLASS_ID[r.class] end
        end
        d.UnitOwnerGUID = function(u)
            local r = unitRec(u)
            if r then return r.ownerGUID or (lower(u) == "pet" and playerRec().guid or nil) end
        end
        d.UnitIsPlayerControlledOrGroupMember = function(u)
            local token = lower(u) or ""
            local owner = token:gsub("^(%a+)pet(%d+)$", "%1%2")
            return token == "player" or (token == "pet" and S.pet ~= nil) or (token == "vehicle" and S.player.vehicle == true)
                or entryOf(owner) ~= nil
        end
        d.UnitSetRoleEnum = function(u,role)
            local roles = _G.Enum.LFGRole
            local key = ({ [roles.Tank]="TANK", [roles.Healer]="HEALER", [roles.Damage]="DAMAGER" })[role]
            if role ~= nil and not key then return false end
            return d.UnitSetRole(u,key)
        end
        local function roleEnum(role)
            local roles = _G.Enum.LFGRole
            return ({ TANK = roles.Tank, HEALER = roles.Healer, DAMAGER = roles.Damage })[role]
        end
        d.UnitGroupRolesAssignedEnum = function(u) return roleEnum(d.UnitGroupRolesAssigned(u)) end
        local function specialization(id, gender)
            local found, name, _, _, role = _G.GetSpecializationInfoForSpecID(id, gender)
            if found then return name, role end
            local spec = st.specByID and st.specByID[id]
            if spec then return spec.name, spec.role end
        end
        d.GetSpecializationNameForSpecID = function(id, gender)
            return (specialization(id, gender))
        end
        d.GetSpecializationRoleByID = function(id)
            local _, role = specialization(id)
            return role
        end
        d.GetSpecializationRoleEnumByID = function(id) return roleEnum(d.GetSpecializationRoleByID(id)) end
        d.GetSpecializationRoleEnum = function(index) return roleEnum(_G.GetSpecializationRole(index)) end
        d.UnitInSubgroup = function(u, category)
            local e = entryOf(u)
            return inGroup(category) and e ~= nil and (not inRaid() or e.subgroup == (S.group.player.subgroup or 1))
        end
        d.UnitInOtherParty = function(u) local e = entryOf(u); return e ~= nil and e.rec.otherParty == true end
        d.UnitLeadsAnyGroup = d.UnitIsGroupLeader
        d.UnitIsRaidOfficer = function(u) return inRaid() and (d.UnitIsGroupLeader(u) or d.UnitIsGroupAssistant(u)) end
        d.IsPartyLFG = function() return inGroup() and S.group.lfg == true end
        d.IsInScenarioGroup = function() return inGroup(2) and S.instance ~= nil and S.instance.type == "scenario" end
        d["C_PartyInfo.IsPartyWalkIn"] = function() return inGroup() and S.group.walkIn == true end
        d["C_PartyInfo.IsPartyFull"] = function(category) return d.GetNumGroupMembers(category) >= (inRaid() and 40 or 5) end
        d["C_PartyInfo.GetActiveCategories"] = function() if S.group then return { S.group.category } end end
        local function leader() return d.UnitIsGroupLeader("player") end
        local function changed() fire("GROUP_ROSTER_UPDATE") end
        d.AcceptGroup = function()
            local invite = S.invitation
            if not invite or inGroup() then return end
            S.invitation = nil
            S.group = { type = "party", category = 1, player = {}, members = { invite }, partyGUID = invite.partyGUID }
            if invite.partyGUID then fire("GROUP_JOINED", 1, invite.partyGUID) end
            changed()
        end
        d.DeclineGroup = function() S.invitation = nil end
        d["C_PartyInfo.RequestInviteFromUnit"] = function(name, tank, healer, dps)
            if type(name) == "string" and name ~= "" then
                S.inviteRequest = { name = name, tank = tank == true, healer = healer == true, dps = dps == true }
            end
        end
        d.RequestInviteFromUnit = d["C_PartyInfo.RequestInviteFromUnit"]
        -- The compact raid manager refreshes world markers on RAID_TARGET_UPDATE.
        local function canManageRaidMarkers() return leader() or d.UnitIsGroupAssistant("player") end
        d.IsRaidMarkerSystemEnabled = function() return inGroup() and S.group.raidMarkerSystemEnabled == true end
        d.IsRaidMarkerActive = function(i) return inGroup() and S.group.raidMarkers ~= nil and S.group.raidMarkers[i] == true end
        d.PlaceRaidMarker = function(i)
            if type(i) ~= "number" or i < 1 or i > 8 or i % 1 ~= 0
                or not canManageRaidMarkers() or d.IsRaidMarkerActive(i) then return end
            S.group.raidMarkers = S.group.raidMarkers or {}
            S.group.raidMarkers[i] = true
            fire("RAID_TARGET_UPDATE")
        end
        d.ClearRaidMarker = function(i)
            if not canManageRaidMarkers() or not S.group.raidMarkers then return end
            local markers, active = S.group.raidMarkers, false
            if i then
                active = markers[i] == true
                markers[i] = nil
            else
                for _, marked in pairs(markers) do
                    if marked == true then active = true; break end
                end
                S.group.raidMarkers = nil
            end
            if active then fire("RAID_TARGET_UPDATE") end
        end
        -- InstanceDocumentation and UnitPopup. The legacy size pairs are
        -- 10/25 normal (3/4) and heroic (5/6) on both client tracks.
        d.IsLegacyDifficulty = function(id) return id == 3 or id == 4 or id == 5 or id == 6 end
        d.CanMapChangeDifficulty = function(mapID)
            local i = S.instance
            return i ~= nil and i.isDynamic == true and (mapID == nil or mapID == i.instanceID)
        end
        d.CanChangePlayerDifficulty = function()
            local i = S.instance
            local ready = not i or not i.difficultyCooldownUntil or now() >= i.difficultyCooldownUntil
            return ready and (not i or d.CanMapChangeDifficulty()) and (not inGroup() or leader()), ready
        end
        -- Keep selected preferences separate. Only a matching dynamic
        -- instance changes in place. Never bypass party authority with force.
        for kind, instanceType in pairs({ Dungeon = "party", Raid = "raid", LegacyRaid = "raid" }) do
            local get, key = "Get" .. kind .. "DifficultyID", kind .. "DifficultyID"
            local legacy = kind == "LegacyRaid"
            def(get, function(before)
                local i = S.instance
                if i and i.type == instanceType and i.difficultyID and (not legacy or d.IsLegacyDifficulty(i.difficultyID)) then
                    return i.difficultyID
                end
                if S.player[key] then return S.player[key] end
                if legacy then
                    -- CTProbe U11 reports no values on Era and zero on Forever.
                    if client == "forever" then return 0 end
                    return
                end
                if before then return before() end
            end, not legacy)
            d["Set" .. kind .. "DifficultyID"] = function(id)
                if not isID(id) or legacy and not d.IsLegacyDifficulty(id) or not d.CanChangePlayerDifficulty() or d[get]() == id then return end
                local i = S.instance
                if i then
                    if i.type ~= instanceType then return end
                    if i.difficulties then
                        local allowed = false
                        for _, candidate in ipairs(i.difficulties) do
                            if candidate == id then allowed = true; break end
                        end
                        if not allowed then return end
                    end
                    i.difficultyID = id
                end
                S.player[key] = id
                fire("PLAYER_DIFFICULTY_CHANGED")
            end
        end
        local function allowed(toRaid)
            return inGroup(1) and leader() and toRaid ~= inRaid() and (toRaid or #S.group.members <= 4)
        end
        d["C_PartyInfo.AllowedToDoPartyConversion"] = allowed
        d["C_PartyInfo.ConvertToRaid"] = function() if allowed(true) then S.group.type = "raid"; changed() end end
        d["C_PartyInfo.ConvertToParty"] = function()
            if not allowed(false) then return end
            S.group.type, S.group.everyoneAssist = "party", false
            S.group.player.subgroup = nil
            for _, m in ipairs(S.group.members) do m.assist, m.subgroup = nil, nil end
            changed()
        end
        d["C_PartyInfo.LeaveParty"] = function(category)
            if not inGroup(category) then return end
            local group = S.group
            S.group = nil
            if group.partyGUID then fire("GROUP_LEFT", group.category, group.partyGUID) end
            changed()
        end
        d.LeaveParty = d["C_PartyInfo.LeaveParty"]
        d["C_PartyInfo.GetRestrictPings"] = function() return S.group and S.group.restrictPings or _G.Enum.RestrictPingsTo.None end
        d["C_PartyInfo.SetRestrictPings"] = function(mode)
            if leader() and type(mode) == "number" and mode >= 0 and mode <= 3 and mode % 1 == 0 then S.group.restrictPings = mode end
        end
        d.SetEveryoneIsAssistant = function(value)
            if inRaid() and leader() and d.IsEveryoneAssistant() ~= value then S.group.everyoneAssist = value; changed() end
        end
        d["C_PartyInfo.SetEveryoneIsAssistant"] = d.SetEveryoneIsAssistant
        local function member(name)
            if S.group then
                for i, m in ipairs(S.group.members) do
                    if m.name == name or (m.realm and m.name .. "-" .. m.realm == name) then return m, i end
                end
            end
        end
        d["C_PartyInfo.UninviteUnit"] = function(name)
            local m, i = member(name)
            if not m or m.leader or not (leader() or d.UnitIsGroupAssistant("player")) then return end
            table.remove(S.group.members, i)
            if not inRaid() and #S.group.members == 0 then S.group = nil end
            changed()
        end
        d.UninviteUnit = d["C_PartyInfo.UninviteUnit"]
        local function assist(name, value)
            local m = member(name)
            if inRaid() and leader() and m and not m.leader and (m.assist == true) ~= value then m.assist = value; changed() end
        end
        d.PromoteToAssistant = function(name) assist(name, true) end
        d.DemoteAssistant = function(name) assist(name, false) end
        d["C_PartyInfo.PromoteToAssistant"], d["C_PartyInfo.DemoteAssistant"] = d.PromoteToAssistant, d.DemoteAssistant
        local function move(e, n) (e.isPlayer and S.group.player or e.rec).subgroup = n end
        d.SetRaidSubgroup = function(index, n)
            if not d.UnitIsRaidOfficer("player") or type(n) ~= "number" or n < 1 or n > 8 or n % 1 ~= 0 then return end
            local roster, count = groupRoster(), 0
            for _, e in ipairs(roster) do if e.subgroup == n then count = count + 1 end end
            if roster[index] and roster[index].subgroup ~= n and count < 5 then move(roster[index], n); changed() end
        end
        d.SwapRaidSubgroup = function(i, j)
            if not d.UnitIsRaidOfficer("player") then return end
            local roster = groupRoster()
            local a, b = roster[i], roster[j]
            if a and b and a.subgroup ~= b.subgroup then move(a, b.subgroup); move(b, a.subgroup); changed() end
        end
        -- PartyInfoDocumentation, PartyUtil, Blizzard_RaidUI and LFGUtil. A promotion
        -- changes the raid indices, so keep a loot master by identity, not position.
        local function installParty()
            local function api(name, fn) d["C_PartyInfo." .. name] = fn end
            local function group() return S.group or {} end
            local function record(e) return e.isPlayer and S.group.player or e.rec end
            local function byName(name, exact)
                if type(name) ~= "string" or name == "" then return end
                local token = entryOf(name)
                if token then return token end
                local key = name:lower()
                local partial
                for _, e in ipairs(groupRoster()) do
                    local short = e.rec.name:lower()
                    local full = e.rec.realm and short .. "-" .. e.rec.realm:lower() or short
                    if key == short or key == full then return e end
                    if not exact and not partial and full:sub(1, #key) == key then partial = e end
                end
                return partial
            end
            d.PromoteToLeader = function(name, exact)
                local e = byName(name, exact)
                if not e or e.isPlayer or not leader() then return end
                S.group.player.leader = false
                e.rec.leader, e.rec.assist = true, nil
                fire("PARTY_LEADER_CHANGED")
                changed()
            end
            api("PromoteToLeader", d.PromoteToLeader)
            -- UnitPopup checks assignments by full name before clearing them.
            d.GetPartyAssignment = function(assignment, u, exact)
                local key = ({ MAINTANK = "mainTank", MAINASSIST = "mainAssist" })[tostring(assignment):upper()]
                local e = key and byName(u or "player", exact)
                if not e then return false end
                return (e.rec[key] or (e.isPlayer and S.group.player and S.group.player[key])) and true or false
            end
            local function assignment(which, name, exact, value)
                local key = ({ MAINTANK = "mainTank", MAINASSIST = "mainAssist" })[which]
                if not key or not d.UnitIsRaidOfficer("player") then return end
                local e = byName(name, exact)
                if e then record(e)[key] = value; changed() end
            end
            d.SetPartyAssignment = function(which, name, exact) assignment(which, name, exact, true) end
            d.ClearPartyAssignment = function(which, name, exact) assignment(which, name, exact, false) end
            d.GetGroupMemberCounts = function()
                local result = { TANK = 0, HEALER = 0, DAMAGER = 0, NOROLE = 0 }
                for _, e in ipairs(groupRoster()) do
                    local role = result[e.rec.role] and e.rec.role or "NOROLE"
                    result[role] = result[role] + 1
                end
                return result
            end
            d.GetHomePartyInfo = function(out)
                out = out or {}
                for i = #out, 1, -1 do out[i] = nil end
                if inGroup(1) then for i, m in ipairs(S.group.members) do out[i] = m.realm and m.name .. "-" .. m.realm or m.name end end
                return out
            end
            d.UnitInAnyGroup = function(unit) return entryOf(unit) ~= nil end
            d.ConvertToRaid, d.ConvertToParty = d["C_PartyInfo.ConvertToRaid"], d["C_PartyInfo.ConvertToParty"]
            api("ConfirmConvertToRaid", d.ConvertToRaid)
            api("ConfirmLeaveParty", d.LeaveParty)
            api("ConfirmRequestInviteFromUnit", d.RequestInviteFromUnit)
            local function canInvite()
                if not S.group then return true end
                return not d["C_PartyInfo.IsPartyFull"]() and S.group.canInvite ~= false
                    and (leader() or d.UnitIsGroupAssistant("player") or S.group.canInvite == true)
            end
            api("CanInvite", canInvite)
            api("ConfirmInviteUnit", function(name)
                if canInvite() and not byName(name, true) then _G.C_PartyInfo.InviteUnit(name) end
            end)
            api("ConfirmInviteTravelPass", function(name, id)
                if canInvite() and not byGUID(id) then
                    S.inviteTravelPass = { name = name, guid = id }
                    _G.C_PartyInfo.InviteUnit(name)
                end
            end)
            api("GetMinLevel", function(category)
                local min = playerRec().level
                if inGroup(category) then for _, m in ipairs(S.group.members) do min = math.min(min, m.level) end end
                return min
            end)
            api("GetMinItemLevel", function(category)
                local min, name
                local function check(r, label)
                    local n = (r.itemLevels or {})[category] or r.itemLevel
                    if n and (not min or n < min) then min, name = n, label end
                end
                check(group().player or S.player, playerRec().name)
                for _, r in ipairs(group().members or {}) do check(r, r.name) end
                return min, name
            end)
            api("CanFormCrossFactionParties", function() return group().canCrossFaction == true or S.player.canCrossFaction == true end)
            api("IsCrossFactionParty", function(category)
                if not inGroup(category) then return false end
                if S.group.crossFaction ~= nil then return S.group.crossFaction end
                local faction = S.group.player.faction or S.player.faction
                for _, m in ipairs(S.group.members) do if faction and m.faction and m.faction ~= faction then return true end end
                return false
            end)
            -- SocialUI gates its raid tab by feature support and access, even when solo.
            api("IsRaidListSupported", function() return group().raidListSupported ~= false end)
            api("IsRaidListEnabled", function() return d["C_PartyInfo.IsRaidListSupported"]() and group().raidListEnabled ~= false end)
            local function confirmations() return group().confirmations or S.player.confirmations or {} end
            local function confirmation(id)
                for i, r in ipairs(confirmations()) do if r.id == id or r.guid == id then return r, i end end
            end
            d.GetPendingInviteConfirmations = function()
                local ids = {}
                for i, r in ipairs(confirmations()) do ids[i] = r.id end
                return ids
            end
            d.GetNextPendingInviteConfirmation = function() return (confirmations()[1] or {}).id end
            d.GetInviteConfirmationInfo = function(id)
                local r = confirmation(id)
                if r then
                    local roles = r.rolesInvalid
                    if roles == nil then roles = copy(r.roles) end
                    return r.confirmationType, r.name, r.guid, roles, r.willConvertToRaid, r.level,
                        r.spec, r.itemLevel, r.isCrossFaction, r.playerFactionGroup, r.localizedFaction
                end
            end
            d.GetPartyInviteString = function(realm, shard)
                if realm then return _G.INVITATION_XREALM end
                if shard and _G.INVITATION_XSHARD then return _G.INVITATION_XSHARD end
                return _G.INVITATION
            end
            api("GetInviteConfirmationInvalidQueues", function(id)
                local r = confirmation(id)
                if r then return copy(r.invalidQueues or {}) end
            end)
            api("GetInviteReferralInfo", function(id)
                local r = confirmation(id)
                if r then return r.referredByGuid, r.referredByName, r.relationType, r.isQuickJoin, r.clubId end
            end)
            d.GetInviteReferralInfo = d["C_PartyInfo.GetInviteReferralInfo"]
            -- Blizzard_Channels/VoiceUtils uses home for private channels and instance for public.
            d.GetChannelTypeFromPartyCategory = function(category)
                local c = _G.Enum.ChatChannelType
                if category == 1 then return c.PrivateParty elseif category == 2 then return c.PublicParty end
            end
            d.GetPartyCategoryFromChannelType = function(channel)
                local c = _G.Enum.ChatChannelType
                if channel == c.PrivateParty or channel and channel == c.DiscordParty then return 1 end
                if channel == c.PublicParty then return 2 end
            end
            d.RespondToInviteConfirmation = function(id, accept)
                local r, i = confirmation(id)
                if not r then return end
                table.remove(confirmations(), i)
                if accept then
                    if r.willConvertToRaid then d.ConvertToRaid() end
                    if r.name then d["C_PartyInfo.ConfirmInviteUnit"](r.name) end
                end
            end

            local function methods()
                local m = _G.Enum.LootMethod
                return group().lootMethods or { m.Freeforall, m.Roundrobin, m.Masterlooter, m.Group, m.Needbeforegreed }
            end
            api("GetAvailableLootMethods", function() return copy(methods()) end)
            local function available(value)
                for _, method in ipairs(methods()) do if method == value then return true end end
                return false
            end
            api("IsLootMethodAvailable", available)
            api("GetLootMethodStyle", function() return group().lootMethodStyle or _G.Enum.LootMethodStyles.Vanilla end)
            api("SetLootMethod", function(value, name)
                if not leader() or not available(value) then return end
                local master
                if value == _G.Enum.LootMethod.Masterlooter then
                    local e = byName(name or "player", true)
                    if not e then return end
                    master = e.isPlayer and "player" or e.rec.name
                end
                S.group.lootMethod, S.group.lootMaster = value, master
                fire("PARTY_LOOT_METHOD_CHANGED")
                changed()
            end)
            -- CTProbe v19 gap U14: solo returns Group, nil, nil on both clients.
            def("C_PartyInfo.GetLootMethod", function()
                local m, value = _G.Enum.LootMethod, group().lootMethod
                value = type(value) == "number" and value or m[value] or m.Group
                if value == m.Masterlooter then
                    local e = byName(group().lootMaster or "player", true)
                    if e then return value, e.party or 0, inRaid() and e.index or nil end
                end
                return value, nil, nil
            end)
            d.IsMasterLooter = function()
                local _, party = d["C_PartyInfo.GetLootMethod"]()
                return party == 0
            end
            local function challenge()
                local c = st.capi.get()
                return c.challengeMode == true or c.challenge.active ~= nil
            end
            local function owner()
                local active = st.capi.get().challenge.active
                return challenge() and (group().keystoneOwner == true or type(active) == "table" and active.ownerGUID == guid)
            end
            api("IsChallengeModeActive", challenge)
            api("IsChallengeModeKeystoneOwner", owner)
            api("ChallengeModeRestrictionsActive", function()
                return group().challengeRestrictions == true or challenge() and group().challengeRestrictions ~= false
            end)
            api("IsPartyInJailersTower", function() return (S.instance or {}).jailersTower == true end)
            api("IsDelveComplete", function() return (S.instance or {}).delveComplete == true end)
            api("IsDelveInProgress", function() return (S.instance or {}).delveInProgress == true end)
            api("DelveTeleportOut", function()
                if S.instance and (S.instance.delveInProgress or S.instance.delveComplete) then
                    S.instance = nil
                    fire("ZONE_CHANGED_NEW_AREA")
                end
            end)

            -- The vote only runs for groups with a configured vote fixture. A timer
            -- belonging to an old roster cannot finish the replacement group's vote.
            local function vote() return group().abandonVote or {} end
            local function timer(key)
                return function()
                    local v = vote()
                    return v[key] or 0, math.max(0, (v[key .. "End"] or 0) - now())
                end
            end
            api("GetInstanceAbandonVoteTime", timer("duration"))
            api("GetInstanceAbandonVoteCooldownTime", timer("cooldown"))
            api("GetInstanceAbandonShutdownTime", timer("shutdown"))
            local function requirements()
                return vote().votesRequired or d.GetNumGroupMembers(), vote().ownerWeight or 1
            end
            api("GetInstanceAbandonVoteRequirements", requirements)
            local function canStart()
                local v = vote()
                return v.duration ~= nil and v.enabled ~= false and not v.durationEnd and not v.passed and (v.cooldownEnd or 0) <= now()
            end
            api("CanStartInstanceAbandonVote", canStart)
            local function finishVote(v, passed)
                v.durationEnd, v.response, v.passed = nil, nil, passed
                if passed then v.shutdownEnd = now() + (v.shutdown or 0) else v.cooldownEnd = now() + (v.cooldown or 0) end
                fire("INSTANCE_ABANDON_VOTE_FINISHED", passed)
            end
            api("StartInstanceAbandonVote", function()
                if not canStart() then return end
                local v = vote()
                local expires = now() + v.duration
                v.durationEnd = expires
                _G.C_Timer.After(v.duration, function()
                    if vote() == v and v.durationEnd == expires then finishVote(v, false) end
                end)
                fire("INSTANCE_ABANDON_VOTE_STARTED")
            end)
            api("GetInstanceAbandonVoteResponse", function() return vote().response end)
            local function responses()
                local v = vote()
                if not v.durationEnd then return 0 end
                local n = v.response ~= nil and 1 or 0
                for _, m in ipairs(S.group.members) do if m.abandonResponse ~= nil then n = n + 1 end end
                return n
            end
            api("GetNumInstanceAbandonGroupVoteResponses", responses)
            api("SetInstanceAbandonVoteResponse", function(response)
                local v = vote()
                if not v.durationEnd or v.response ~= nil or type(response) ~= "boolean" then return end
                v.response = response
                local needed, weight = requirements()
                local yes = response and (owner() and weight or 1) or 0
                for _, m in ipairs(S.group.members) do
                    if m.abandonResponse then yes = yes + (m.keystoneOwner and weight or 1) end
                end
                fire("INSTANCE_ABANDON_VOTE_UPDATED")
                if vote() == v and (yes >= needed or responses() >= d.GetNumGroupMembers()) then finishVote(v, yes >= needed) end
            end)
        end
        installParty()
    end
    -- SlashCommands.lua uses the current target for /focus and /assist
    -- without an argument. History refers to the old unit, not its token.
    do
        local function selectUnit(key, r)
            local old = S[key]
            if old == r or old and r and old.guid == r.guid then return end
            if old and S.markers and S.markers[key] then
                S.markers[old.guid], S.markers[key] = S.markers[key], nil
            end
            if key == "target" then
                if old then
                    S.lastTarget = old
                    if hostile(old) then S.lastEnemy = old else S.lastFriend = old end
                end
                S.targettarget = nil
            end
            S[key] = r
            if key == "target" and r and st.gamepadTargeting then st.gamepadTargeting.selected = true end
            fire(UNIT_AREAS[key])
            if key == "target" then spellRanges(fire) end
        end
        -- World button bindings change the mouse state without dispatching a protected click.
        for name, side in pairs({ CameraOrSelectOrMove = "Left", TurnOrAction = "Right" }) do
            local key, button = "world" .. side, side .. "Button"
            d[name.."Start"] = function()
                S.input = S.input or {}
                local input = S.input
                input.buttons = input.buttons or {}
                input[key], input.buttons[button] = true, true
                selectUnit("mouseover", nil)
            end
            d[name.."Stop"] = function()
                local input = S.input
                if input and input[key] then input[key], input.buttons[button] = nil, nil end
            end
        end
        local function target(r) if r then selectUnit("target", r) end end
        -- TotemDocumentation. Use the same target history and events as TargetUnit.
        local units = setmetatable({}, { __mode = "k" })
        local function totem(slot) return (S.player.totems or {})[slot] end
        d.TargetTotem = function(slot)
            local t = totem(slot)
            if not t or not t.name then return end
            units[t] = units[t] or unitOf({name=t.name, guid=t.guid}, "totem")
            target(units[t])
        end
        local function detach(t)
            local unit = units[t]
            if not unit then return end
            if S.target == unit then selectUnit("target", nil) end
            if S.focus == unit then selectUnit("focus", nil) end
            if S.lastTarget == unit then S.lastTarget = nil end
            if S.lastFriend == unit then S.lastFriend = nil end
            units[t] = nil
        end
        local function remove(slot, t)
            if totem(slot) ~= t then return end
            S.player.totemSlots = d.GetNumTotemSlots()
            S.player.totems[slot] = nil
            detach(t)
            fire("PLAYER_TOTEM_UPDATE", slot)
        end
        d.DestroyTotem = function(slot)
            local t = totem(slot)
            if t and not t.cannotDismiss then remove(slot, t) end
        end
        d.GetTotemCannotDismiss = function(slot)
            local t = totem(slot)
            if t then return t.cannotDismiss == true end
        end
        d.GetTotemTimeLeft = function(slot)
            local duration = _G.GetTotemDuration(slot)
            if duration then return duration:GetRemainingDuration() end
        end
        function st.updateTotems(player, old)
            if not old.totems and not player.totems then return end
            local slots = {}
            for slot, t in pairs(old.totems or {}) do
                detach(t)
                if not totem(slot) then slots[#slots+1] = slot end
            end
            for slot in pairs(player.totems or {}) do slots[#slots+1] = slot end
            table.sort(slots)
            for _, slot in ipairs(slots) do
                ev("PLAYER_TOTEM_UPDATE", slot)
                local t = totem(slot)
                if t and t.duration and t.duration > 0 and _G.C_Timer and _G.C_Timer.After then
                    -- CooldownViewerItemData caches start + duration separately from modRate.
                    local delay = (t.start or 0) + t.duration - now()
                    _G.C_Timer.After(math.max(0, delay), function() remove(slot, t) end)
                end
            end
        end
        d.TargetUnit = function(u) target(unitRec(u)) end
        d.FocusUnit = function(u)
            local r = unitRec(u or "target")
            if r then selectUnit("focus", r) end
        end
        d.AssistUnit = function(u) target(unitRec((u or "target") .. "target")) end
        d.ClearFocus = function() selectUnit("focus", nil) end
        d.ClearTarget = function() selectUnit("target", nil) end
        d.TargetLastTarget = function() target(S.lastTarget) end
        d.TargetLastEnemy = function() target(S.lastEnemy) end
        d.TargetLastFriend = function() target(S.lastFriend) end
        d.ToggleSelfHighlight = function()
            S.selfHighlight = not S.selfHighlight
            return S.selfHighlight
        end
        -- Only observed units participate. Distance wins, then fixture order.
        local function nearest(enemy, players, group, scan)
            return function(reverse)
                local candidates, seen = {}, {}
                local function add(r)
                    if seen[r.guid] or r.guid == guid or r.dead or r.ghost or r.outOfPhase or r.connected == false
                        or r.targetable == false or r.visible == false or hostile(r) ~= enemy or players and not r.player then return end
                    seen[r.guid] = true
                    candidates[#candidates + 1] = { unit = r, distance = r.distance or math.huge, order = #candidates + 1 }
                end
                if not group then for _, r in ipairs(S.nameplates or {}) do add(r) end end
                if S.group and (not group or S.group.type == group) then for _, r in ipairs(S.group.members) do add(r) end end
                local n = #candidates
                if n == 0 then return end
                table.sort(candidates, function(a, b) return a.distance < b.distance or a.distance == b.distance and a.order < b.order end)
                local index = 1
                for i, v in ipairs(candidates) do
                    if not scan and S.target and v.unit.guid == S.target.guid then index = (i - 1 + (reverse and -1 or 1)) % n + 1; break end
                end
                target(candidates[index].unit)
            end
        end
        d.TargetNearestEnemy, d.TargetNearestEnemyPlayer = nearest(true), nearest(true, true)
        d.TargetNearestFriend, d.TargetNearestFriendPlayer = nearest(false), nearest(false, true)
        d.TargetNearestPartyMember, d.TargetNearestRaidMember = nearest(false, false, "party"), nearest(false, false, "raid")
        local scanEnemy = nearest(true, false, nil, true)
        -- The instant scan binding selects on release. The delayed binding's
        -- initial selection already happens through TargetNearestEnemy on key-down.
        d.TargetPriorityHighlightStart = function(useStartDelay)
            S.targetPriorityHighlight = not useStartDelay
        end
        d.TargetPriorityHighlightEnd = function()
            local scanning = S.targetPriorityHighlight
            S.targetPriorityHighlight = nil
            if scanning then scanEnemy() end
        end
    end
    -- The unit with a GUID, from the units the state holds (the player, target, focus, mouseover, pet, party and raid)
    local function byGuid(g)
        if type(g) ~= "string" then return nil end
        local token = d.UnitTokenFromGUID(g)
        if token then return unitRec(token) end
    end
    d["C_PlayerInfo.ShouldDisplaySurname"] = function() return S.player.displaySurname == true end
    d["C_CreatureInfo.GetCreatureID"] = function(g)
        if type(g) ~= "string" then return nil end
        local r = byGuid(g)
        if r and r.player then return nil end
        if r and r.npcID then return r.npcID end
        local kind, id = g:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-%x+$")
        if kind == "Creature" or kind == "Vehicle" or kind == "Pet" then return tonumber(id) end
        return nil
    end
    do
        -- CreatureInfoDocumentation. Explicit rows win over the visible units in this location.
        local function catalog(kind, key, field)
            local function visible()
                local out = {}
                local function add(r)
                    local id = r and r[field .. "ID"]
                    if type(id) == "number" and r[field] and not out[id] then out[id] = { name = r[field] } end
                end
                for _, token in ipairs({ "target", "focus", "mouseover", "pet", "targettarget" }) do add(unitRec(token)) end
                for _, plate in ipairs(S.nameplates or {}) do add(plate) end
                return out
            end
            local path = "C_CreatureInfo.GetCreature" .. kind
            d[path .. "IDs"] = function()
                local ids = {}
                local rows = visible()
                for id in pairs(loc()[key] or {}) do rows[id] = true end
                for id in pairs(rows) do ids[#ids + 1] = id end
                table.sort(ids)
                return ids
            end
            d[path .. "Info"] = function(id)
                local row = copy((loc()[key] or {})[id]) or visible()[id]
                if row then row.id = id end
                return row
            end
        end
        catalog("Family", "creatureFamilies", "family")
        catalog("Type", "creatureTypes", "creatureType")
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
    local function castHold(c) return c.hold or (c.empower and c.empower.hold) or 0 end
    local function castingNow(u)
        local k = lower(u)
        local c = k and S.casting and S.casting[k]
        if not c then local r = k and unitRec(u); c = r and r.cast end
        if not c or now() >= c.startTime + c.duration then return nil end
        return c
    end
    -- SpellDocumentation includes queued spells. Only an explicit fixture seeds the queue.
    d.IsCurrentSpell = function(s)
        local k, cast = spellKey(s), castingNow("player")
        return k ~= nil and (S.active[k] == true or cast ~= nil and (cast.spellID == k or cast.queuedSpellID == k))
    end
    d["C_Spell.IsCurrentSpell"] = d.IsCurrentSpell
    d.SpellCancelQueuedSpell = function()
        local cast = castingNow("player")
        if cast then cast.queuedSpellID = nil end
    end
    d.PlayerIsSpellTarget = function(unit)
        local cast = castingNow(unit)
        return cast ~= nil and same(cast.target, "player")
    end
    d.UnitShouldDisplaySpellTargetName = function(unit)
        local cast = castingNow(unit)
        return cast ~= nil and cast.showTargetName ~= false and unitRec(cast.target) ~= nil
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
    -- Blizzard_DeprecatedUnitScript/Classic/Deprecated_UnitScriptOverrides.lua checks loadDeprecationFallbacks at startup.
    -- Only the Era census has these wrappers. Resolve the player's unit API on each call, including addon overrides.
    d.CastingInfo = function() return _G.UnitCastingInfo("player") end
    d.ChannelInfo = function() return _G.UnitChannelInfo("player") end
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
    local function setCursor(c, slot)
        local previous = S.cursor
        S.cursor = c
        if slot then fire("ACTIONBAR_SLOT_CHANGED", slot) end
        cursorChanged(fire, c, previous)
    end
    -- ContainerDocumentation: search changes are synchronous. The offline search covers literal item names.
    d["C_Container.SetItemSearch"] = function(text)
        local search = text and text ~= "" and text:lower() or nil
        if S.itemSearch ~= search then S.itemSearch = search; fire("INVENTORY_SEARCH_UPDATE") end
    end
    d["C_Container.SetBagSlotFlag"] = function(bag, flag, enabled)
        S.bagFlags = S.bagFlags or {}
        local flags = S.bagFlags[bag] or {}
        S.bagFlags[bag] = flags
        if (flags[flag] or false) ~= enabled then
            flags[flag] = enabled or nil
            local offset = _G.NUM_BAG_SLOTS
            if client == "era" and bag > offset and bag <= offset + _G.NUM_BANKBAGSLOTS then
                fire("BANK_BAG_SLOT_FLAGS_UPDATED", bag - offset)
            else
                fire("BAG_SLOT_FLAGS_UPDATED", bag)
            end
        end
    end
    d["C_Container.GetBagSlotFlag"] = function(bag, flag)
        return (S.bagFlags and S.bagFlags[bag] and S.bagFlags[bag][flag]) or false
    end
    d.ClearCursor = function() if S.cursor then setCursor(nil) end end
    if client == "forever" then
        d.SetCursorHoveredItem = function(loc)
            if not _G.C_Item.DoesItemExist(loc) then return end
            S.cursorHoveredItem = { bagID = loc.bagID, slotIndex = loc.slotIndex, equipmentSlotIndex = loc.equipmentSlotIndex }
        end
        d.ClearCursorHoveredItem = function() S.cursorHoveredItem = nil end
        d.SetCursorHoveredItemTradeItem = function(enabled) S.cursorHoveredTradeItem = enabled end
    end
    -- MoneyFrame.lua subtracts both cursor and trade amounts from the player's total.
    d.GetCursorMoney = function()
        local c = S.cursor
        return c and (c.type == "money" or c.type == "guildbankmoney") and c.amount or 0
    end
    local function spendable(includeOffer)
        local held = S.cursor and S.cursor.type == "money" and S.cursor.amount or 0
        return S.money - (includeOffer and 0 or d.GetPlayerTradeMoney()) - held
    end
    local function copper(n) return type(n) == "number" and n >= 0 and n % 1 == 0 end
    local function cursorSource(c, take, destinationTab)
        local from = c.from or c
        if from.equip then
            local it = worn("player", from.equip)
            if not it or it.id ~= c.id or it.locked then return end
            if take then
                if from.equip > 19 then
                    local bag = S.bags[from.equip - 19]
                    if next(bag.slots) then return end
                    S.bags[from.equip - 19] = nil
                else
                    local before = averageItemLevel(S.equipment)
                    S.equipment[from.equip] = nil
                    if before ~= averageItemLevel(S.equipment) then fire("PLAYER_AVG_ITEM_LEVEL_UPDATE") end
                end
            end
            return it
        end
        local bag = bagOf(from.bag)
        if from.guildTab then
            bag = bankTabs()[from.guildTab]
            if not bag or not bag.slots or bag.canView == false or bag.remainingWithdrawals == 0 then return end
        end
        local item = bag and bag.slots[from.slot]
        if from.guildTab then item = itemOf(item) end
        if not item or item.id ~= c.id or (c.split and (c.split <= 0 or c.split > item.count)) then return end
        if from.guildTab and item.locked then return end
        if not take then return item end
        if from.guildTab and from.guildTab ~= destinationTab and (bag.remainingWithdrawals or 0) > 0 then
            bag.remainingWithdrawals = bag.remainingWithdrawals - 1
        end
        -- Defer subtraction until a destination is known, so ClearCursor can cancel a split.
        if c.split and c.split < item.count then
            local part = copy(item)
            part.count, item.count = c.split, item.count - c.split
            bag.slots[from.slot] = item
            return part
        end
        bag.slots[from.slot] = nil
        return item
    end
    do
        -- TradeFrame and the TRADE popup. An incoming request does not expose an open offer.
        local function openTrade() return S.trade and not S.trade.request end
        local function acceptState(player, target)
            local t = S.trade
            if not openTrade() or (not not t.playerAccepted == player and not not t.targetAccepted == target) then return end
            t.playerAccepted, t.targetAccepted = player, target
            fire("TRADE_ACCEPT_UPDATE", player and 1 or 0, target and 1 or 0)
        end
        local function resetAcceptance() acceptState(false, false) end
        -- SlashCommands and UnitPopupTradeButtonMixin pass a unit token. The
        -- offline partner auto-accepts so TradeFrame can read it through NPC.
        d.InitiateTrade = function(unit)
            if S.trade or same("player", unit) or not d.UnitIsHumanPlayer(unit) or not d.UnitCanCooperate("player", unit)
                or not d.UnitIsConnected(unit) or d.UnitIsDeadOrGhost(unit) or d.UnitIsDeadOrGhost("player")
                or not d.CheckInteractDistance(unit, 2) then return end
            local partner = unitRec(unit)
            S.trade = { partner = copy(partner) }
            fire("TRADE_SHOW")
        end
        d.BeginTrade = function()
            if not S.trade or not S.trade.request then return end
            S.trade.request = nil
            fire("TRADE_SHOW")
        end
        d.CancelTrade = function()
            if not S.trade or not S.trade.request then return end
            S.trade = nil
            fire("TRADE_REQUEST_CANCEL")
        end
        d.CloseTrade = function()
            if not openTrade() then return end
            S.trade = nil
            fire("TRADE_CLOSED")
        end
        d.AcceptTrade = function()
            if not openTrade() then return end
            -- Revalidate the source after a bag update, before accepting the snapshot.
            for slot, row in pairs(S.trade.playerItems or {}) do
                if row.offerBag then
                    local bag = bagOf(row.offerBag)
                    local item = bag and bag.slots[row.offerSlot]
                    if not item or item.id ~= row.id or item.guid ~= row.guid or item.link ~= row.link
                        or item.count < row.count or item.locked then
                        S.trade.playerItems[slot] = nil
                        resetAcceptance()
                        fire("TRADE_PLAYER_ITEM_CHANGED", slot)
                        return
                    end
                end
            end
            acceptState(true, not not S.trade.targetAccepted)
        end
        d.CancelTradeAccept = function()
            if openTrade() then acceptState(false, not not S.trade.targetAccepted) end
        end
        d["C_TradeInfo.ShouldShowTradeOfferWarning"] = function()
            return openTrade() and S.trade.offerChanged == true or false
        end
        local function playerOffer(slot)
            return openTrade() and S.trade.playerItems and S.trade.playerItems[slot] or nil
        end
        d.GetTradePlayerItemInfo = function(slot)
            local item = playerOffer(slot)
            if item then return item.name, item.texture, item.count or 1, item.quality, item.enchantment,
                item.canLoseTransmog == true, item.isBound == true, item.id end
        end
        d.GetTradePlayerItemLink = function(slot) local item = playerOffer(slot); return item and item.link end
        d.GetPlayerTradeMoney = function() return openTrade() and S.trade.playerMoney or 0 end
        -- TradeFrame.xml clicks a recipient slot. TradeFrame_UpdateTargetItem shows the pending
        -- enchant only in TRADE_ENCHANT_SLOT. The item stays with its owner.
        do
            local function offered(slot) return openTrade() and S.trade.targetItems and S.trade.targetItems[slot] end
            function tipSource.SetTradeTargetItem(slot) return tipSource.item(offered(slot)) end
            function tipSource.SetTradePlayerItem(slot) return tipSource.item(playerOffer(slot)) end
            d.GetTradeTargetItemInfo = function(slot)
                local item = offered(slot)
                if item then return item.name, item.texture, item.count or 1, item.quality, item.isUsable ~= false, item.enchantment, item.id end
            end
            d.GetTradeTargetItemLink = function(slot) local item = offered(slot); return item and item.link end
            d.ClickTargetTradeButton = function(slot)
                local item, spell = offered(slot), S.pendingSpell
                if slot ~= _G.TRADE_ENCHANT_SLOT or not item or item.enchantable == false or not spell or not spell.tradeEnchant then return end
                item.enchantment = spell.name
                st.finishSpellTarget()
                resetAcceptance()
                fire("TRADE_TARGET_ITEM_CHANGED", slot)
            end
        end
        d.GetTargetTradeMoney = function() return openTrade() and S.trade.targetMoney or 0 end
        d.PickupPlayerMoney = function(n)
            if not S.cursor and copper(n) and n > 0 and n <= spendable() then setCursor({ type = "money", amount = n }) end
        end
        d.DropCursorMoney = function() if d.GetCursorMoney() > 0 then setCursor(nil) end end
        d["C_TradeInfo.SetTradeMoney"] = function(n)
            if not openTrade() or not copper(n) or n > spendable(true) or n == d.GetPlayerTradeMoney() then return end
            S.trade.playerMoney = n
            resetAcceptance()
            fire("PLAYER_TRADE_MONEY")
        end
        d["C_TradeInfo.AddTradeMoney"] = function()
            if not openTrade() or not S.cursor or S.cursor.type ~= "money" or d.GetCursorMoney() == 0 or spendable() < 0 then return end
            S.trade.playerMoney = d.GetPlayerTradeMoney() + d.GetCursorMoney()
            setCursor(nil)
            resetAcceptance()
            fire("PLAYER_TRADE_MONEY")
        end
        d.PickupTradeMoney = function(n)
            if not openTrade() or S.cursor or not copper(n) or n == 0 or n > d.GetPlayerTradeMoney() then return end
            S.trade.playerMoney = d.GetPlayerTradeMoney() - n
            setCursor({ type = "money", amount = n })
            resetAcceptance()
            fire("PLAYER_TRADE_MONEY")
        end
        d["C_TradeInfo.PickupTradeMoney"] = d.PickupTradeMoney
        d.CursorHasItem = function() return S.cursor ~= nil and S.cursor.type == "item" end
        d.CursorHasMacro = function() return S.cursor ~= nil and S.cursor.type == "macro" end
        d.CursorHasMoney = function() return S.cursor ~= nil and S.cursor.type == "money" end
        -- Offer a snapshot. Only the server can settle a trade, so the bag retains the item.
        d.ClickTradeButton = function(slot, remove)
            if not openTrade() or not copper(slot) or slot < 1 or slot > _G.TRADE_ENCHANT_SLOT then return end
            local t, c = S.trade, S.cursor
            if remove or not c then
                if not playerOffer(slot) then return end
                t.playerItems[slot] = nil
            else
                local from = c.from
                if c.type ~= "item" or not from or not from.bag or from.bag < 0 or from.guildTab then return end
                local item = cursorSource(c, false)
                if not item or item.locked or (slot ~= _G.TRADE_ENCHANT_SLOT and item.tradeable == false) then return end
                t.playerItems = t.playerItems or {}
                for _, other in pairs(t.playerItems) do
                    if other.offerBag == from.bag and other.offerSlot == from.slot then return end
                end
                local row = copy(item)
                row.offerBag, row.offerSlot, row.count = from.bag, from.slot, c.split or item.count
                t.playerItems[slot] = row
                setCursor(nil)
            end
            resetAcceptance()
            fire("TRADE_PLAYER_ITEM_CHANGED", slot)
        end
    end
    do
        local function removePickup(cur)
            local from = cur.from or cur
            if from.bag == nil and not from.equip then return not from.guildTab end
            local item = cursorSource(cur, false)
            if not item or item.locked or not cursorSource(cur, true) then return false end
            if from.equip then
                fire("PLAYER_EQUIPMENT_CHANGED", from.equip, false)
                fire("UNIT_INVENTORY_CHANGED", "player")
            else
                fire("BAG_UPDATE", tonumber(from.bag))
                fire("BAG_UPDATE_DELAYED")
            end
            return true
        end
        if client == "forever" then
            d["C_Item.DeleteItem"] = function(guid)
                runOrQueue(function()
                    local loc = _G.C_Item.GetItemLocation(guid)
                    if not loc then return end
                    local bag, slot = loc:GetBagAndSlot()
                    local from = { bag=bag, slot=slot, equip=loc:GetEquipmentSlot() }
                    local cur = S.cursor
                    local held = cur and cur.type=="item" and cur.from and cursorSource(cur,false)
                    local pickup = { id=_G.C_Item.GetItemID(loc), from=from }
                    local same = held and held == cursorSource(pickup,false)
                    if removePickup(pickup) and same then setCursor(nil) end
                end)
            end
        end
        d.DeleteCursorItem = function()
            local cur = S.cursor
            if cur and cur.type == "item" then
                runOrQueue(function()
                    if S.cursor == cur and removePickup(cur) then setCursor(nil) end
                end)
            end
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
        setCursor(there and { type = there.type, id = there.id, text = there.text } or nil, slot)
    end
    d.PickupAction = function(slot, ignoreActionRemoval)
        if not ignoreActionRemoval then return swapAction(slot) end
        -- ActionButton.lua copies the icon to the cursor while an icon selector is open.
        local action = S.actionbars[tonumber(slot)]
        if action then setCursor({ type=action.type, id=action.id, text=action.text }) end
    end
    d.PlaceAction = swapAction
    d["C_ActionBar.PutActionInSlot"] = function(slot)
        if S.cursor and type(slot) == "number" and slot > 0 and slot % 1 == 0 then swapAction(slot) end
    end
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
    -- SpellBookDocumentation and SpellBookConstantsDocumentation, player bank 0.
    do
        local function entry(slot, bank)
            if bank == 0 or bank == nil then return (book())[slot] end
        end
        d["C_SpellBook.PickupSpellBookItem"] = function(slot, bank)
            if entry(slot, bank) then d.PickupSpellBookItem(slot, "spell") end
        end
        d.CursorHasSpell = function() return S.cursor ~= nil and S.cursor.type == "spell" end
        d["C_SpellBook.IsAutoAttackSpellBookItem"] = function(slot, bank)
            local s = entry(slot, bank)
            return s ~= nil and s.autoAttack == true
        end
        d["C_SpellBook.IsSpellBookItemPassive"] = function(slot, bank)
            local s = entry(slot, bank)
            return s ~= nil and s.passive == true
        end
        local function rank(s) return s and tonumber(tostring(s.rank):match("(%d+)$")) end
        d["C_SpellBook.IsSpellBookItemLowRank"] = function(slot, bank)
            local s = entry(slot, bank)
            local n = rank(s)
            if not n then return false end
            for _, other in ipairs((book())) do
                if other.name == s.name and (rank(other) or 0) > n then return true end
            end
            return false
        end
    end
    d.PickupPetAction = function(i) if S.pet and S.pet.actions and S.pet.actions[tonumber(i) or 0] then setCursor({ type = "petaction", id = i }) end end
    -- a bag's first empty slot takes the item the cursor holds
    local function putInBag(bag, autoStore)
        local c = S.cursor
        local b = c and c.type == "item" and bagOf(bag)
        if not b or (c.from and c.from.equip == 19 + bag and bag > 0) then return end
        for i = 1, b.size do
            if not b.slots[i] then
                local from = c.from
                if from then
                    b.slots[i] = cursorSource(c, true)
                    if not b.slots[i] then return end
                else
                    b.slots[i] = itemOf({ id = c.id, count = c.count, link = c.link })
                end
                S.cursor = nil
                if from and from.guildTab then fire("GUILDBANKBAGSLOTS_CHANGED")
                elseif from and from.equip then
                    fire("PLAYER_EQUIPMENT_CHANGED", from.equip, false)
                    fire("UNIT_INVENTORY_CHANGED", "player")
                elseif from and tonumber(from.bag) ~= bag then fire("BAG_UPDATE", tonumber(from.bag)) end
                fire("BAG_UPDATE", bag)
                fire("BAG_UPDATE_DELAYED")
                -- Explicit placement has the same item-to-default transition as a slot drop (I10).
                if autoStore then fire("CURSOR_CHANGED")
                else fire("CURSOR_CHANGED", true, 0, 1, 0) end
                return
            end
        end
    end
    d.AutoStoreGuildBankItem = function(tab, slot)
        if S.cursor or type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > 98 then return end
        local src = bankTabs()[tab]
        local item = src and src.slots and itemOf(src.slots[slot])
        if not item or item.locked or src.canView == false or src.remainingWithdrawals == 0 then return end
        for bag = 0, _G.NUM_BAG_SLOTS do
            local b = bagOf(bag)
            if b and (b.family or 0) == 0 then
                S.cursor = { type = "item", id = item.id, from = { guildTab = tab, slot = slot } }
                putInBag(bag, true)
                if not S.cursor then return end
                S.cursor = nil
            end
        end
    end
    d.PutItemInBackpack = function() putInBag(0) end
    d.PutItemInBag = function(inventoryId)
        local id = tonumber(inventoryId)
        if id and id > 19 then putInBag(id - 19) end
    end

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
    d["C_ActionBar.IsMacroActionWithShowTooltip"] = function(slot)
        local a = action(slot)
        local m = a and a.type == "macro" and macroAt(a.id)
        for line in (m and m.body or ""):gmatch("[^\r\n]+") do
            if line:lower():match("^%s*#showtooltip%f[%s%z]") then return true end
        end
        return false
    end
    d.GetNumMacros = function() return #macroList(false), #macroList(true) end
    -- Blizzard_MacroIconSelector passes the account or character data index to both queries.
    d["C_Macro.GetMacroName"] = function(i)
        local m = macroAt(i)
        return m and m.name
    end
    d["C_Macro.GetSelectedMacroIcon"] = function(i)
        local m = macroAt(i)
        return m and m.icon or QM
    end
    def("GetMacroInfo", function(before, i)
        if S.macros then local m = macroAt(i); if m then return m.name, m.icon or QM, m.body end; return nil end
        if before then return before(i) end
    end, true)
    d.GetMacroBody = function(i)
        local _, _, body = _G.GetMacroInfo(i)
        if body then return body end
    end
    -- MacroFrameMixin uses separate account and character index ranges.
    def("GetMacroIndexByName", function(before, name)
        if not S.macros then return before and before(name) or 0 end
        for _, char in ipairs({ false, true }) do
            for i, m in ipairs(macroList(char)) do if m.name == name then return (char and 120 or 0) + i end end
        end
        return 0
    end, true)
    -- These setters select macro feedback. Clearing restores the snapshot or body default.
    d.SetMacroSpell = function(i, spell)
        local m = macroAt(i)
        if not m then return end
        local id = spellFrom(spell)
        if id and id > 0 and id % 1 == 0 then
            m.feedbackSpell, m.feedbackItem = id, nil
        elseif spell == nil or spell == "" then
            m.feedbackSpell, m.feedbackItem = nil, nil
        end
    end
    d.SetMacroItem = function(i, item)
        local m = macroAt(i)
        if not m then return end
        if item == nil or item == "" then
            m.feedbackSpell, m.feedbackItem = nil, nil
        elseif type(item) == "string" or (type(item) == "number" and item > 0 and item % 1 == 0) then
            m.feedbackSpell, m.feedbackItem = nil, item
        end
    end
    d.GetMacroItem = function(i)
        local m = macroAt(i)
        if not m or m.feedbackSpell then return end
        local token = m.feedbackItem or m.item or (m.body or ""):match("/use%s+([^\n;]+)")
        if not token then return end
        token = tostring(token):gsub("^%b[]%s*", ""):gsub("%s+$", "")
        local id = tonumber(token:match("item:(%d+)") or token)
        local function find(slots)
            for _, it in pairs(slots) do if it.name == token or it.id == id or it.link == token then return it end end
        end
        local it = find(S.equipment)
        for bag = 0, 4 do if not it and S.bags[bag] then it = find(S.bags[bag].slots) end end
        if it then return it.name, it.link end
        local name, link = _G.C_Item.GetItemInfo(token)
        if name then return name, link end
    end
    d.DeleteMacro = function(index)
        local m = macroAt(index)
        if not m then return end
        if type(index) == "string" then index = d.GetMacroIndexByName(index) end
        for i, x in ipairs(S.macros) do if x == m then table.remove(S.macros, i); break end end
        for slot, a in pairs(S.actionbars) do
            if a.type == "macro" and type(a.id) == "number" and a.id >= index and (a.id > 120) == (index > 120) then
                if a.id == index then S.actionbars[slot] = nil else a.id = a.id - 1 end
                fire("ACTIONBAR_SLOT_CHANGED", slot)
            end
        end
        fire("UPDATE_MACROS")
    end
    d.GetMacroSpell = function(i)
        local m = macroAt(i)
        if not m or m.feedbackItem then return end
        if m.feedbackSpell then return m.feedbackSpell end
        local name = m.body and (m.body:match("/cast%s+%b[]%s*([^\n;]+)") or m.body:match("/cast%s+([^\n;]+)"))
        if name then return spellFrom((name:gsub("%s+$", ""))) end
    end
    d.PickupMacro = function(i) local m = macroAt(i); if m then setCursor({ type = "macro", id = tonumber(i) or i, text = m.name }) end end

    -- ===== the player's own conditions (wiki: API IsFlying, IsSwimming, IsMounted, IsStealthed, IsPlayerMoving, GetComboPoints, ...) =====
    for path, key in pairs({ IsFlying = "flying", IsSwimming = "swimming", IsStealthed = "stealthed", IsPlayerMoving = "moving",
        IsCharacterNewlyBoosted = "newlyBoosted", IsOutOfBounds = "outOfBounds", IsThreatWarningEnabled = "threatWarnings",
        IsTrialAccount = "trial", IsXPUserDisabled = "xpDisabled", CanExitVehicle = "vehicle", PlayerVehicleHasComboPoints = "vehicleComboPoints" }) do
        d[path] = function() return S.player[key] and true or false end
    end
    d.IsSubmerged = function(unit)
        local target = unitRec(unit or "player")
        return target ~= nil and target.exists ~= false and target.submerged == true
    end
    -- Binding scripts pair key down/up. A player snapshot supersedes held keys.
    do
        local owner, moving, turning
        local function held()
            if owner ~= S.player then owner, moving, turning = S.player, {}, {} end
            return moving, turning
        end
        local function press(name, down, turn)
            held()
            local keys = turn and turning or moving
            if (keys[name] == true) == down then return end
            keys[name] = down or nil
            local active = next(keys) ~= nil
            local field = turn and "turning" or "moving"
            if (owner[field] == true) == active then return end
            owner[field] = active
            fire((active and "PLAYER_STARTED_" or "PLAYER_STOPPED_") .. field:upper())
        end
        for _, name in ipairs({"MoveForward","MoveBackward","StrafeLeft","StrafeRight","MoveAndSteer","TurnLeft","TurnRight","PitchUp","PitchDown"}) do
            local turn = name == "TurnLeft" or name == "TurnRight" or name == "PitchUp" or name == "PitchDown"
            d[name.."Start"] = function() press(name, true, turn) end
            d[name.."Stop"] = function() press(name, false, turn) end
        end
        d.ToggleRun = function() S.player.walking = not S.player.walking end
        d.ToggleSit = function() S.player.sitting = not S.player.sitting end
        d.JumpOrAscendStart = function()
            S.player.sitting = false
            if d.IsFlying() or d.IsSwimming() then press("Ascend", true)
            else S.player.jumping = true end
        end
        d.AscendStop = function()
            S.player.jumping = false
            press("Ascend", false)
        end
        d.SitStandOrDescendStart = function()
            if d.IsFlying() or d.IsSwimming() then press("Descend", true)
            else d.ToggleSit() end
        end
        d.DescendStop = function() press("Descend", false) end
        d.GetSheathState = function() return S.player.sheathState or 1 end
        d.ToggleSheath = function()
            local p = S.player
            if d.GetSheathState() == 1 then p.sheathState = p.drawnWeapon or 2
            else p.drawnWeapon, p.sheathState = p.sheathState, 1 end
        end
        d.StartAutoRun = function() press("AutoRun", true) end
        d.StopAutoRun = function() press("AutoRun", false) end
        d.ToggleAutoRun = function() press("AutoRun", not held().AutoRun) end
    end
    d.HasFullControl = function() return S.player.fullControl ~= false end
    d.PartialPlayTime = function() return S.player.playTime == "partial" end
    d.NoPlayTime = function() return S.player.playTime == "none" end
    d.GetBillingTimeRested = function() return S.player.billingRestMinutes or 0 end
    d.IsMounted = function()
        if S.player.mounted then return true end
        for _, m in ipairs(st.capi and st.capi.get().mounts or {}) do if m.isActive then return true end end
        return false
    end
    do
        local function playerSeat()
            if not S.player.vehicle then return end
            local name, realm = d.UnitName("player")
            for index, seat in ipairs(S.player.seats or {}) do
                if seat.occupantName == name and (not seat.serverName or seat.serverName == ""
                    or seat.serverName == (realm or _G.GetNormalizedRealmName())) then return seat, index end
            end
        end
        d.GetVehicleUIIndicator = function(id)
            local layout = S.player.vehicleIndicator
            if layout and layout.id == id then return layout.texture, #layout.positions end
        end
        d.GetVehicleUIIndicatorSeat = function(id, index)
            local layout = S.player.vehicleIndicator
            local pos = layout and layout.id == id and layout.positions[index]
            if pos then return pos.seat, pos.x, pos.y end
        end
        d.UnitInVehicleControlSeat = function(unit)
            local r = unitRec(unit or "player")
            if not r or not r.vehicle then return false end
            local seat = r.player and r.guid == guid and playerSeat()
            if seat and seat.controlType == "Root" then return true end
            if seat and (seat.controlType == "None" or seat.controlType == "Child") then return false end
            return r.controllingVehicle == true
        end
        d.CanSwitchVehicleSeat = function()
            local seat = playerSeat()
            return seat ~= nil and seat.canSwitchSeats == true
        end
        d.CanSwitchVehicleSeats = d.CanSwitchVehicleSeat
        d.IsUsingVehicleControls = function() return d.UnitInVehicleControlSeat("player") end
        d.IsVehicleAimAngleAdjustable = function()
            return d.IsUsingVehicleControls() and S.player.vehicleAimAngleAdjustable == true
        end
        d.IsVehicleAimPowerAdjustable = function()
            return d.IsUsingVehicleControls() and S.player.vehicleAimPowerAdjustable == true
        end
        d.CanEjectPassengerFromSeat = function(index)
            local seat = S.player.seats and S.player.seats[index]
            return S.player.vehicle == true and seat ~= nil and seat.ejectable == true
                and seat.occupantName ~= nil and seat ~= playerSeat()
        end
        d.EjectPassengerFromSeat = function(index)
            if not d.CanEjectPassengerFromSeat(index) then return end
            local seat = S.player.seats[index]
            seat.occupantName, seat.serverName = nil, nil
            fire("VEHICLE_PASSENGERS_CHANGED")
        end
        local function canEnterSeat(seat)
            return seat and not seat.occupantName and seat.canSwitchSeats == true
        end
        local function switchVehicleSeat(prev, seat)
            seat.occupantName, seat.serverName = prev.occupantName, prev.serverName
            prev.occupantName, prev.serverName = nil, nil
            S.player.controllingVehicle = seat.controlType == "Root"
            fire("VEHICLE_PASSENGERS_CHANGED")
        end
        d.UnitSwitchToVehicleSeat = function(unit, index)
            if not same(unit, "player") then return end
            local prev = playerSeat()
            if not prev or prev.canSwitchSeats ~= true then return end
            local seat = S.player.seats[index]
            if canEnterSeat(seat) then switchVehicleSeat(prev, seat) end
        end
        local function cycleVehicleSeat(direction)
            local prev, index = playerSeat()
            if not prev or prev.canSwitchSeats ~= true then return end
            local seats = S.player.seats
            for offset = 1, #seats - 1 do
                local seat = seats[(index - 1 + offset * direction) % #seats + 1]
                if canEnterSeat(seat) then return switchVehicleSeat(prev, seat) end
            end
        end
        d.VehicleNextSeat = function() cycleVehicleSeat(1) end
        d.VehiclePrevSeat = function() cycleVehicleSeat(-1) end
    end
    d.VehicleExit = function()
        local p = S.player
        if not p.vehicle then return end
        fire("UNIT_EXITING_VEHICLE", "player")
        local indicator = p.vehicleIndicator
        p.vehicle, p.controllingVehicle, p.seats, p.vehicleIndicator, p.vehicleSkin = nil, nil, nil, nil, nil
        p.vehicleEntry, p.vehicleSkinType = nil, nil
        fire("UNIT_EXITED_VEHICLE", "player")
        fire("UPDATE_VEHICLE_ACTIONBAR")
        fire("VEHICLE_UPDATE")
        if indicator then fire("PLAYER_LOSES_VEHICLE_DATA", "player") end
    end
    d.GetComboPoints = function() return S.player.comboPoints or 0 end
    d.PlayerHasToy = function(id) return S.player.toys ~= nil and S.player.toys[id] and true or false end
    d.ConfirmBinder = function()
        if not S.player.pendingBindLocation then return end
        S.player.bindLocation, S.player.pendingBindLocation = S.player.pendingBindLocation, nil
        fire("HEARTHSTONE_BOUND")
    end
    d.GetBindLocation = function() return S.player.bindLocation or "" end
    d.GetTrackingTexture = function() return S.player.trackingTexture end
    d.CancelTrackingBuff = function()
        local p = S.player
        if not p.trackingTexture and not p.trackingSpell then return end
        p.trackingTexture, p.trackingSpell = nil, nil
        fire("MINIMAP_UPDATE_TRACKING")
    end
    d.GetNetIpTypes = function()
        local net = S.player.net or {}
        if net.ipHome or net.ipWorld then return net.ipHome, net.ipWorld end
    end
    d.GetAvailableBandwidth = function() return (S.player.net or {}).availableBandwidth or 0 end
    d.GetDownloadedPercentage = function() return (S.player.net or {}).downloaded or 1 end
    d.GetFileStreamingStatus = function() return (S.player.net or {}).streaming or 0 end
    d.GetBackgroundLoadingStatus = function() return (S.player.net or {}).background or 0 end
    d.IsDebugBuild = function() return S.player.debugBuild == true end
    d.IsPublicTestClient = function() return S.player.publicTest == true end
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
    -- AddOnProfilerDocumentation: millisecond values and counts are per metric.
    -- Overall and application samples are separate from individual addon samples.
    do
        local function profiler() return S.player.profiler or {} end
        d["C_AddOnProfiler.IsEnabled"] = function() return profiler().enabled ~= false end
        -- BenchmarkUtil uses the virtual clock. Heap changes between samples
        -- approximate Lua allocation, not the client's native allocator.
        local active, frequency, gc = {}, 1000000, collectgarbage
        local function heap() return math.floor(gc("count") * 1024) end
        local function snapshot(call, bytes)
            local delta = bytes - call.bytes
            call.bytes = bytes
            call.allocated = call.allocated + math.max(0, delta)
            call.freed = call.freed + math.max(0, -delta)
            local ticks = math.floor((now() - call.start) * frequency + .5)
            return { elapsedTicks = ticks, elapsedMilliseconds = ticks * 1000 / frequency,
                allocatedBytes = call.allocated, deallocatedBytes = call.freed }
        end
        d["C_AddOnProfiler.GetTicksPerSecond"] = function() return frequency end
        d["C_AddOnProfiler.AddMeasuredCallEvent"] = function(name)
            need(type(name) == "string", "Usage: C_AddOnProfiler.AddMeasuredCallEvent(name)")
            if #active == 0 then return end
            local bytes = heap()
            for _, call in ipairs(active) do
                local event = snapshot(call, bytes)
                event.name = name
                call.events[#call.events + 1] = event
            end
        end
        local function finish(ok, ...)
            local call = active[#active]
            active[#active] = nil
            if not ok then error((...), 0) end
            local result = snapshot(call, heap())
            result.events = call.events
            return result, ...
        end
        d["C_AddOnProfiler.MeasureCall"] = function(fn, ...)
            local call = { start = now(), allocated = 0, freed = 0, events = {} }
            active[#active + 1] = call
            call.bytes = heap()
            return finish(pcall(fn, ...))
        end
        -- The engine decides when to warn. Keep the supplied observation
        -- until the next player update. Blizzard's UI suppresses repeats.
        d["C_AddOnProfiler.CheckForPerformanceMessage"] = function()
            local p = profiler()
            if p.enabled ~= false and p.message then return copy(p.message) end
        end
        d["C_AddOnProfiler.GetAddOnMetric"] = function(name, metric)
            return ((profiler().addons or {})[name] or {})[metric] or 0
        end
        d["C_AddOnProfiler.GetOverallMetric"] = function(metric) return (profiler().overall or {})[metric] or 0 end
        d["C_AddOnProfiler.GetApplicationMetric"] = function(metric) return (profiler().application or {})[metric] or 0 end
        d["C_AddOnProfiler.GetTopKAddOnsForMetric"] = function(metric, k)
            local rows = {}
            for name, values in pairs(profiler().addons or {}) do
                if values[metric] ~= nil then rows[#rows + 1] = { addOnName = name, metricValue = values[metric] } end
            end
            table.sort(rows, function(a, b)
                if a.metricValue == b.metricValue then return a.addOnName < b.addOnName end
                return a.metricValue > b.metricValue
            end)
            for i = #rows, math.max(0, k) + 1, -1 do rows[i] = nil end
            return rows
        end
        d.GetFunctionCPUUsage = function(fn, includeChildren)
            local r = (S.player.functionCPU or {})[fn] or {}
            return includeChildren and r.totalMS or r.ms or 0, r.calls or 0
        end
        d.GetEventCPUUsage = function()
            local sample = S.player.eventCPU or {}
            return sample.ms or 0, sample.calls or 0
        end
        -- Frame totals attribute the samples of their current handlers.
        local function frameCPU(frame, includeChildren)
            local ms, calls = 0, 0
            for script, handler in pairs(rawget(frame, "scripts")) do
                if script ~= "OnUpdate" then
                    local time, count = d.GetFunctionCPUUsage(handler)
                    ms, calls = ms + time, calls + count
                end
            end
            if includeChildren then
                for _, child in ipairs({ frame:GetChildren() }) do
                    local time, count = frameCPU(child, true)
                    ms, calls = ms + time, calls + count
                end
            end
            return ms, calls
        end
        d.GetFrameCPUUsage = function(frame, includeChildren)
            need(type(frame) == "table" and rawget(frame, "_frames8") and frame:IsObjectType("Frame")
                and (includeChildren == nil or type(includeChildren) == "boolean"),
                "Usage: GetFrameCPUUsage(frame [, includeChildren])")
            return frameCPU(frame, includeChildren)
        end
        d.GetScriptCPUUsage = function() return S.player.scriptCPU or 0 end
        d.ResetCPUUsage = function()
            S.player.functionCPU, S.player.addonCPU, S.player.scriptCPU, S.player.eventCPU = nil, nil, nil, nil
        end
    end
    d.GetAddOnCPUUsage = function(a) local m = S.player.addonCPU or {}; local k = type(a) == "number" and rawget(_G, "GetAddOnInfo") and (rawget(_G, "GetAddOnInfo")(a)) or a; return m[k] or 0 end
    d.UpdateAddOnMemoryUsage = function() S.player.memoryUpdates = (S.player.memoryUpdates or 0) + 1 end
    d.UpdateAddOnCPUUsage = function() S.player.cpuUpdates = (S.player.cpuUpdates or 0) + 1 end
    d.MuteSoundFile = function(f) S.player.mutedSounds = S.player.mutedSounds or {}; S.player.mutedSounds[f] = true end
    d.UnmuteSoundFile = function(f) if S.player.mutedSounds then S.player.mutedSounds[f] = nil end end
    d.StopMusic = function() S.player.music = nil end
    d.SetChatColorNameByClass = function(kind, on) S.player.chatColorByClass = S.player.chatColorByClass or {}; S.player.chatColorByClass[kind] = on and true or false end
    -- TutorialFrame flags a tutorial when displayed. Triggering only requests
    -- display. Clear suppresses all alerts until the settings reset.
    do
        local flagged, cleared = {}, false
        d.GetTutorialsEnabled = function() return _G.GetCVarBool("showTutorials") end
        d.IsTutorialFlagged = function(id) return cleared or flagged[id] == true end
        d.FlagTutorial = function(id) flagged[id] = true end
        d.ClearTutorials = function() cleared = true end
        d.ResetTutorials = function() flagged, cleared = {}, false end
        local function adjacentCompleted(id, direction)
            local closest, distance
            for completed in pairs(flagged) do
                if type(completed) == "number" then
                    local gap = (completed - id) * direction
                    if gap > 0 and (not distance or gap < distance) then
                        closest, distance = completed, gap
                    end
                end
            end
            return closest
        end
        d.GetNextCompleatedTutorial = function(id) return adjacentCompleted(id, 1) end
        d.GetPrevCompleatedTutorial = function(id) return adjacentCompleted(id, -1) end
        d.TriggerTutorial = function(id)
            if d.GetTutorialsEnabled() and not d.IsTutorialFlagged(id) then
                fire("TUTORIAL_TRIGGER", id, false)
            end
        end
    end
    -- Both UIParent and GameEvent use the offerer's truthiness. An empty
    -- string would block release and display a request when none is pending.
    do
        local function offer()
            local p = S.player
            if p.dead or p.ghost then return p.resurrectOffer end
        end
        d.ResurrectGetOfferer = function() return (offer() or {}).name end
        d.ResurrectHasTimer = function() return (offer() or {}).timer == true end
        d.ResurrectHasSickness = function() return (offer() or {}).sickness == true end
        d.GetReleaseTimeRemaining = function()
            local p = S.player
            if not p.dead or p.ghost then return 0 end
            return p.releaseAt and math.max(0, p.releaseAt - now()) or -1
        end
        d.HasNoReleaseAura = function()
            local p = S.player
            if not p.dead or p.ghost then return false, 0, false end
            local left = p.noReleaseUntil and math.max(0, p.noReleaseUntil - now()) or 0
            local indefinite = p.noReleaseUntilCancelled == true
            return indefinite or left > 0, left, indefinite
        end
        d.CannotBeResurrected = function() return S.player.cannotBeResurrected == true end
        local function revive(health)
            local p = S.player
            if d.CannotBeResurrected() then return end
            local ghost, choices = p.ghost, p.selfResurrectOptions
            p.dead, p.ghost, p.selfResurrectOptions, p.resurrectOffer = false, false, nil, nil
            p.health = math.min(p.maxHealth or 100, math.max(1, health or 1))
            local inRange = p.areaHealAt ~= nil
            p.areaHealAt, p.areaHealPending = nil, nil
            loc().corpse, loc().deathRelease = nil, nil
            if inRange then fire("AREA_SPIRIT_HEALER_OUT_OF_RANGE") end
            fire(ghost and "PLAYER_UNGHOST" or "PLAYER_ALIVE")
            fire("UNIT_HEALTH", "player")
            if client == "era" then fire("UNIT_HEALTH_FREQUENT", "player") end
            if choices then fire("SELF_RES_SPELL_CHANGED") end
        end
        -- UIParent accepts the next wave on entering range. The popup can cancel it.
        d.GetResSicknessDuration = function()
            if S.player.resSicknessDuration then return S.player.resSicknessDuration end
        end
        d.GetAreaSpiritHealerTime = function()
            return math.max(0, (S.player.areaHealAt or 0) - now())
        end
        d.AcceptAreaSpiritHeal = function()
            local p = S.player
            if not p.areaHealAt or p.areaHealAt <= now() or p.areaHealPending or p.cannotBeResurrected then return end
            local request = {}
            p.areaHealPending = request
            _G.C_Timer.After(d.GetAreaSpiritHealerTime(), function()
                if S.player == p and p.areaHealPending == request then
                    p.areaHealPending = nil
                    if p.ghost then revive() end
                end
            end)
        end
        d.CancelAreaSpiritHeal = function() S.player.areaHealPending = nil end
        d.CanHearthAndResurrectFromArea = function()
            return loc().hearthDestination ~= nil and not d.CannotBeResurrected()
        end
        d.HearthAndResurrectFromArea = function()
            if not d.CanHearthAndResurrectFromArea() then return end
            local dest = loc().hearthDestination
            if S.player.ghost or S.player.dead then revive() end
            st.character.set({location=dest})
        end
        d.DeclineResurrect = function()
            if offer() then S.player.resurrectOffer = nil end
        end
        d.TimeoutResurrect = d.DeclineResurrect
        d.AcceptResurrect = function()
            local row = offer()
            if row and (not (row.timer or row.sickness) or d.GetCorpseRecoveryDelay() == 0) then revive() end
        end
        d.RetrieveCorpse = function()
            if S.player.ghost and loc().corpse and d.GetCorpseRecoveryDelay() == 0 then revive() end
        end
        -- GameDialogDefsUtil rechecks the complete choice just before use.
        d["C_DeathInfo.GetSelfResurrectOptions"] = function()
            local p = S.player
            if p.dead and not p.ghost and p.selfResurrectOptions and #p.selfResurrectOptions > 0 then
                return copy(p.selfResurrectOptions)
            end
        end
        d["C_DeathInfo.UseSelfResurrectOption"] = function(kind, id)
            for _, row in ipairs(d["C_DeathInfo.GetSelfResurrectOptions"]() or {}) do
                if row.optionType == kind and row.id == id and row.canUse then
                    return revive(row.health)
                end
            end
        end
    end
    d.RepopMe = function()
        if not S.player.dead or d.HasNoReleaseAura() then return end
        if _G.C_InstanceEncounter.IsEncounterSuppressingRelease() then return end
        S.player.dead, S.player.ghost = false, true
        fire("PLAYER_ALIVE") -- Release Spirit fires PLAYER_ALIVE
    end
    d.IsGuildMember = function(g) for _, m in ipairs(members()) do if m.guid == g then return true end end; return false end
    -- fix/final-regress: the number of items the open vendor lists; 0 with no vendor open (wiki: API GetMerchantNumItems). The merchant
    -- area's items list ({ { name =, ... } }) sets it; Ellesmere's merchant skin divides by it at login.
    local merchantRow
    do
        local function merchantRows()
            local m = S.merchant
            if not m or type(m.items) ~= "table" then return {} end
            if client ~= "forever" or not m.filter or m.filter == _G.LE_LOOT_FILTER_ALL then return m.items end
            local rows = {}
            for _, row in ipairs(m.items) do
                if not row.filters or row.filters[m.filter] then rows[#rows + 1] = row end
            end
            return rows
        end
        d.GetMerchantNumItems = function() return #merchantRows() end
        merchantRow = function(index)
            return merchantRows()[tonumber(index) or 0]
        end
    end
    if client == "forever" then
        d.GetMerchantFilter = function()
            return (S.merchant and S.merchant.filter) or _G.LE_LOOT_FILTER_ALL
        end
        d.SetMerchantFilter = function(filter)
            if S.merchant and type(filter) == "number" and filter % 1 == 0
                and filter >= _G.LE_LOOT_FILTER_ALL and filter <= _G.LE_LOOT_FILTER_BOE then
                S.merchant.filter = filter
            end
        end
        d.ResetSetMerchantFilter = function()
            if S.merchant then S.merchant.filter = nil end
        end
        d["C_MerchantFrame.GetMerchantCurrencies"] = function()
            return copy((S.merchant and S.merchant.currencies) or {})
        end
        d.GetMerchantCurrencies = function() return unpack(d["C_MerchantFrame.GetMerchantCurrencies"]()) end
        d["C_MerchantFrame.IsMerchantItemRefundable"] = function(index)
            local row = merchantRow(index)
            return row ~= nil and row.refundable ~= false
        end
    end
    local function hasExtendedCost(row)
        return row.extendedCost or (row.costs and #row.costs > 0) or false
    end
    function tipSource.SetMerchantItem(i) return tipSource.item(merchantRow(i)) end
    function tipSource.SetMerchantCostItem(i, n)
        local row = merchantRow(i)
        local cost = row and row.costs and row.costs[n]
        if cost and cost.currencyName then return tipSource.title({ name = cost.currencyName }) end
        return tipSource.item(cost)
    end
    d.GetMerchantItemID = function(index)
        local row = merchantRow(index)
        return row and (row.id or row.itemID)
    end
    d.GetMerchantItemCostInfo = function(index)
        local row = merchantRow(index)
        if row and row.costs then return #row.costs end
        if row and not row.extendedCost then return 0 end
        return nil
    end
    d.GetMerchantItemCostItem = function(index, i)
        local row = merchantRow(index)
        local cost = row and row.costs and row.costs[tonumber(i)]
        if not cost then return nil end
        return cost.texture, cost.count, cost.link, cost.currencyName
    end
    d.GetMerchantItemInfo = function(index)
        local row = merchantRow(index)
        if not row then return nil end
        return row.name, row.texture or row.icon or 0, row.price or 0, row.quantity or 1, row.numAvailable or -1, row.isPurchasable ~= false, row.isUsable ~= false, hasExtendedCost(row), row.currencyID
    end
    d["C_MerchantFrame.GetItemInfo"] = function(index)
        local row = merchantRow(index)
        if not row then return nil end
        return {
            name = row.name, texture = row.texture or row.icon or 0, price = row.price or 0,
            stackCount = row.quantity or 1, numAvailable = row.numAvailable or -1,
            isPurchasable = row.isPurchasable ~= false, isUsable = row.isUsable ~= false,
            hasExtendedCost = hasExtendedCost(row), currencyID = row.currencyID,
            spellID = row.spellID, isQuestStartItem = row.isQuestStartItem == true,
        }
    end
    -- A merchant drag is a pending purchase. No stock or money changes before a successful drop.
    d.PickupMerchantItem = function(i)
        local row = merchantRow(i)
        if not S.cursor and row and row.numAvailable ~= 0 and row.isPurchasable ~= false then
            setCursor({ type = "merchant", id = i, row = row })
        end
    end
    d.CloseMerchant = function()
        if not S.merchant then return end
        S.merchant = nil
        if S.cursor and S.cursor.type == "merchant" then setCursor(nil) end
        fire("MERCHANT_CLOSED")
    end
    d.GetMerchantItemMaxStack = function(index)
        local row = merchantRow(index)
        if not row then return nil end
        local id = row.id or row.itemID
        local info = id and items[id]
        return row.maxStack or (type(info) == "table" and (info.maxStack or (info.info and info.info[8])) or nil)
    end
    local purchase = {}
    -- Reserve all costs before mutating anything. Multiple lines may draw on the same stack.
    function purchase.payment(row, bundles)
        if not hasExtendedCost(row) then return {} end
        if not row.costs or #row.costs == 0 then return nil end
        local debits = {}
        local held = S.cursor and S.cursor.from
        for _, line in ipairs(row.costs) do
            if not copper(line.count) or line.count == 0 then return nil end
            local need = line.count * bundles
            local link = type(line.link) == "string" and line.link or ""
            local currency = line.currencyID or tonumber(link:match("currency:(%d+)"))
            if currency or line.currencyName then
                for _, c in ipairs(S.currencies.list or {}) do
                    if not c.header and (currency and currency == c.id or not currency and line.currencyName == c.name) then
                        debits[c] = (debits[c] or 0) + need
                        if debits[c] > (c.count or 0) then return false end
                        need = 0
                        break
                    end
                end
            else
                local id = line.id or line.itemID or tonumber(link:match("item:(%d+)"))
                if not id then return nil end
                for bag = 0, 4 do
                    local b = bagOf(bag)
                    for slot = 1, b and b.size or 0 do
                        local it = b.slots[slot]
                        if it and it.id == id and not it.locked and not (held and held.bag == bag and held.slot == slot) then
                            local used = debits[it] or 0
                            local n = math.min(need, it.count - used)
                            need, debits[it] = need - n, used + n
                        end
                        if need == 0 then break end
                    end
                    if need == 0 then break end
                end
            end
            if need > 0 then return false end
        end
        return debits
    end
    function purchase.charge(debits, destination)
        for record, amount in pairs(debits) do record.count = record.count - amount end
        for id = 0, 4 do
            local source, changed = bagOf(id), false
            for n = 1, source and source.size or 0 do
                local token = source.slots[n]
                if token and debits[token] then
                    if token.count == 0 then source.slots[n] = nil end
                    changed = true
                end
            end
            if changed and id ~= destination then fire("BAG_UPDATE", id) end
        end
        for _, currency in ipairs(S.currencies.list or {}) do
            if debits[currency] then fire("CURRENCY_DISPLAY_UPDATE", currency.id, currency.count, -debits[currency]) end
        end
    end
    d.CanAffordMerchantItem = function(index)
        local row = merchantRow(index)
        if not row then return nil end
        if spendable() < (row.price or 0) then return false end
        local cost = purchase.payment(row, 1)
        if cost == nil then return nil end
        return not not cost
    end
    function purchase.buy(index, quantity, targetBag, targetSlot, cursor)
        local row = merchantRow(index)
        if not row or row.isPurchasable == false or row.numAvailable == 0 or (cursor and cursor.row ~= row) then return end
        local qty = tonumber(quantity) or 1
        if qty < 1 or qty % 1 ~= 0 then return end
        local bundle = math.max(1, tonumber(row.quantity) or 1)
        local cost = (tonumber(row.price) or 0) * math.ceil(qty / bundle)
        runOrQueue(function()
            if merchantRow(index) ~= row or row.isPurchasable == false or (cursor and S.cursor ~= cursor) then return end
            if row.numAvailable and row.numAvailable >= 0 and qty > row.numAvailable then return end
            if spendable() < cost then
                fire("UI_ERROR_MESSAGE", 0, "You don't have enough money.")
                return
            end
            local debits = purchase.payment(row, math.ceil(qty / bundle))
            if not debits then return end
            for bag = targetBag or 0, targetBag or 4 do
                local b = bagOf(bag)
                if b and (b.bagType or 0) == 0 then
                    for slot = targetSlot or 1, targetSlot or b.size do
                        local old = b.slots[slot]
                        if not old or debits[old] == old.count then
                            local it = itemOf({ id = row.id or row.itemID or 0, name = row.name, quality = row.quality, texture = row.texture, count = qty })
                            it.sellPrice = row.sellPrice ~= nil and row.sellPrice or math.floor((tonumber(row.price) or 0) / 4)
                            if next(debits) then purchase.charge(debits, bag) end
                            b.slots[slot] = it
                            S.money = S.money - cost
                            if row.numAvailable and row.numAvailable > 0 then row.numAvailable = row.numAvailable - qty end
                            if cursor then setCursor(nil) end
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
    d.BuyMerchantItem = function(index, quantity) purchase.buy(index, quantity) end
    local function dropMerchant(bag, slot)
        local c, b = S.cursor, bagOf(bag)
        if not c or c.type ~= "merchant" or not b or bag < 0 or bag > 4 or type(slot) ~= "number"
            or slot < 1 or slot > b.size or slot % 1 ~= 0 or b.slots[slot] or not c.row then return end
        purchase.buy(c.id, c.row.quantity, bag, slot, c)
    end
    d.CanMerchantRepair = function() return S.merchant ~= nil and S.merchant.canRepair and true or false end
    -- MerchantFrame_OnUpdate sets the hover cursor before checking repair mode.
    -- Keep the mode on the open merchant so hover changes leave it alone.
    d.ShowRepairCursor = function() if d.CanMerchantRepair() then S.merchant.repairMode = 1 end end
    d.HideRepairCursor = function() if S.merchant then S.merchant.repairMode = nil end end
    d.InRepairMode = function() return S.merchant and S.merchant.repairMode end
    do
        -- GuildBankFrameMixin:UpdateTabBuyingInfo checks the treasury, and UpdateTabs gates purchases to the leader.
        d.BuyGuildBankTab = function()
            local price = d.GetGuildBankTabCost()
            if not d.IsGuildLeader() or not copper(price) or price > d.GetGuildBankMoney() then return end
            local bank, index = S.guild.bank, d.GetNumGuildBankTabs() + 1
            local limit = _G.MAX_BUY_GUILDBANK_TABS or 6
            if index > limit then return end
            bank.tabs = bank.tabs or {}
            bank.tabs[index] = { slots = {} }
            bank.money = d.GetGuildBankMoney() - price
            bank.tabCost = index < limit and bank.tabCosts and bank.tabCosts[index + 1] or nil
            fire("GUILDBANK_UPDATE_TABS")
            fire("GUILDBANK_UPDATE_MONEY")
        end
        local function transfer(action, amount)
            if not copper(amount) or amount == 0 or not d["C_GuildBank.IsGuildBankEnabled"]() then return false end
            local b = S.guild and S.guild.bank
            if not b then return false end
            local limit = d.GetGuildBankWithdrawMoney()
            if action == "deposit" then
                if amount > spendable() then return false end
                S.money, b.money = S.money - amount, (b.money or 0) + amount
            else
                if action == "repair" and not b.canRepair or action == "withdraw" and not b.canWithdraw then return false end
                if amount > (b.money or 0) or limit >= 0 and amount > limit then return false end
                if limit >= 0 then b.withdrawLimit = limit - amount end
                b.money = b.money - amount
                if action == "withdraw" then S.money = S.money + amount end
            end
            b.moneyTransactions = b.moneyTransactions or {}
            table.insert(b.moneyTransactions, { type = action, name = S.player.name, amount = amount })
            fire("GUILDBANK_UPDATE_MONEY")
            if action ~= "deposit" and limit >= 0 then fire("GUILDBANK_UPDATE_WITHDRAWMONEY") end
            if action ~= "repair" then fire("PLAYER_MONEY") end
            return true
        end
        d.PickupGuildBankMoney = function(amount)
            if S.cursor or not copper(amount) or amount == 0 or not d.CanWithdrawGuildBankMoney() then return end
            local limit = d.GetGuildBankWithdrawMoney()
            if amount > d.GetGuildBankMoney() or limit >= 0 and amount > limit then return end
            setCursor({ type = "guildbankmoney", amount = amount })
        end
        d.DepositGuildBankMoney = function(amount) transfer("deposit", amount) end
        d.WithdrawGuildBankMoney = function(amount) transfer("withdraw", amount) end
        d.RepairAllItems = function(useGuild)
            local cost, can = d.GetRepairAllCost()
            if not can or cost <= 0 then return end
            if useGuild then
                if not transfer("repair", cost) then return end
            elseif (S.money or 0) < cost then return end
            local refreshed
            for _, i in pairs(S.equipment) do
                if i.maxDurability then
                    if alertStatus(i) ~= 0 then refreshed = true end
                    i.durability, i.alertStatus = i.maxDurability, nil
                end
            end
            if refreshed then fire("UPDATE_INVENTORY_ALERTS") end
            if not useGuild then S.money = S.money - cost; fire("PLAYER_MONEY") end
            fire("UPDATE_INVENTORY_DURABILITY")
        end
    end
    -- wiki: API GetUnitSpeed: currentSpeed, runSpeed, flightSpeed, swimSpeed (yards per second; the base run speed is 7 and swim 4.722222)
    d.GetUnitSpeed = function(u)
        local r, token = unitRec(u)
        if not r then return 0, 0, 0, 0 end
        local speed = r.currentSpeed
        if speed == nil and token == "player" and r.moving then
            speed = r.flying and (r.flightSpeed or 7) or r.swimming and (r.swimSpeed or 4.722222)
                or r.walking and (r.walkSpeed or 2.5) or r.runSpeed or 7
        end
        return speed or 0, r.runSpeed or 7, r.flightSpeed or 7, r.swimSpeed or 4.722222
    end

    -- ===== shapeshift forms, runes, totems (the player's forms, runes, totems lists) =====
    -- forms = { { name =, icon =, spellID =, formID =, active = true, castable = true } }; wiki: API GetShapeshiftFormInfo (Classic: icon, name, active, castable, spellID)
    -- ONE set of form fields: forms is the list, or a number (the count only); form (the index, 0 for none) wins over a list's active flag.
    local function forms() local f = S.player.forms; return type(f) == "table" and f or {} end
    tipSource.SetShapeshift = function(i) return tipSource.title(forms()[i]) end
    d.GetNumShapeshiftForms = function() local f = S.player.forms; if type(f) == "number" then return f end; return #forms() end
    d.GetShapeshiftForm = function()
        if S.player.form ~= nil then return S.player.form end
        for i, f in ipairs(forms()) do if f.active then return i end end
        return 0
    end
    d.GetShapeshiftFormInfo = function(i)
        local f = forms()[tonumber(i) or 0]
        if f then return f.icon or QM, f.name, d.GetShapeshiftForm() == tonumber(i), f.castable ~= false, f.spellID end
    end
    d.GetShapeshiftFormID = function()
        local form = forms()[d.GetShapeshiftForm()]
        if form then return form.formID end
    end
    d.GetShapeshiftFormCooldown = function(i)
        local f = forms()[tonumber(i) or 0]
        if not f then return 0, 0, 0 end
        local a, b = cdOf("spells", f.spellID)
        return a, b, 1
    end
    do
        local function changeForm(index)
            if d.GetShapeshiftForm() == index then return end
            S.player.form = index
            for i, form in ipairs(forms()) do form.active = i == index end
            fire("UPDATE_SHAPESHIFT_FORM")
        end
        d.CastShapeshiftForm = function(index)
            index = tonumber(index)
            local form = forms()[index]
            if not form or form.castable == false then return end
            local start, duration = d.GetShapeshiftFormCooldown(index)
            if duration <= 0 or now() >= start + duration then changeForm(index) end
        end
        d.CancelShapeshiftForm = function() changeForm(0) end
    end
    -- runes = { { start =, duration =, ready = true, type = 1 } }; wiki: API GetRuneCooldown: start, duration, runeReady; GetRuneType
    d.GetRuneCooldown = function(i) local r = (S.player.runes or {})[tonumber(i) or 0]; if r then return r.start or 0, r.duration or 0, r.ready ~= false end end
    d.GetRuneType = function(i) local r = (S.player.runes or {})[tonumber(i) or 0]; return r and r.type end
    d.GetRuneCount = function(i)
        local r = (S.player.runes or {})[i]
        if r and r.count ~= nil then return r.count end
    end
    -- TotemDocumentation and MultiCastActionBarFrame: the flyout takes spell IDs
    -- as varargs. Choices belong to the slot, independent of its active totem.
    d.GetNumTotemSlots = function()
        if S.player.totemSlots then return S.player.totemSlots end
        local n = 0
        for slot in pairs(S.player.totems or {}) do if type(slot) == "number" then n = math.max(n, slot) end end
        return n
    end
    d.GetMultiCastTotemSpells = function(slot) return unpack((S.player.multiCastTotemSpells or {})[slot] or {}) end
    -- MultiCastActionBarFrame uses four slots per page and spell 0 to
    -- clear one. Limit this simulation to explicitly seeded bar choices.
    d.SetMultiCastSpell = function(slot, id)
        local page = S.player.actionBar and S.player.actionBar.multiCastIndex
        if not page or type(slot) ~= "number" or slot % 1 ~= 0 then return end
        local index = slot - (page - 1) * NUM_ACTIONBAR_BUTTONS
        if index < 1 or index > NUM_ACTIONBAR_BUTTONS then return end
        local choices = (S.player.multiCastTotemSpells or {})[(index - 1) % 4 + 1]
        if not choices then return end
        local allowed = id == 0
        for _, spell in ipairs(choices) do if id == spell then allowed = true end end
        if not allowed then return end
        local old = action(slot)
        if id == 0 and not old or old and old.type == "spell" and old.id == id then return end
        S.actionbars[slot] = id ~= 0 and { type = "spell", id = id } or nil
        fire("ACTIONBAR_SLOT_CHANGED", slot)
    end
    -- totems = { [slot] = { name =, start =, duration =, icon = } }; wiki: API GetTotemInfo: haveTotem, name, startTime, duration, icon
    d.GetTotemInfo = function(slot)
        local t = (S.player.totems or {})[tonumber(slot) or 0]
        if client == "forever" and t and (t.modRate ~= nil or t.spellID ~= nil) then
            return true, t.name, t.start or 0, t.duration or 0, t.icon or QM, t.modRate, t.spellID
        end
        if t then return true, t.name, t.start or 0, t.duration or 0, t.icon or QM end
        return false, "", 0, 0, nil
    end

    d.GetEclipseDirection = function() return S.player.eclipseDirection end

    -- PaperDollFrame uses stat contributions and rating caps separately
    -- from totals. Only answer conversions for supplied input values.
    do
        for path, key in pairs({ GetSpeed = "speed", GetMastery = "mastery", GetAvoidance = "avoidance", GetRangedHitModifier = "rangedHit",
            GetModResilienceDamageReduction = "resilienceReduction", GetPvpPowerDamage = "pvpPowerDamage", GetPvpPowerHealing = "pvpPowerHealing" }) do
            d[path] = stat(key)
        end
        for path, key in pairs({ GetCritChanceFromAgility = "critFromAgility", GetSpellCritChanceFromIntellect = "spellCritFromIntellect",
            GetUnitHealthRegenRateFromSpirit = "spiritHealthRegen", GetUnitManaRegenRateFromSpirit = "spiritManaRegen",
            GetUnitHealthModifier = "healthModifier", GetUnitPowerModifier = "powerModifier",
            UnitHPPerStamina = "hpPerStamina", GetUnitMaxHealthModifier = "maxHealthModifier" }) do
            onUnit(path, function(r, unit)
                local stats = same(unit, "player") and S.stats or r.stats
                return stats and stats[key]
            end)
        end
        local function sample(key, index, value)
            local row = (S.stats[key] or {})[index]
            if row then return row[value] end
        end
        d.GetCritChanceFromStat = function(index, value) return sample("critByStat", index, value) end
        d.GetAttackPowerForStat = function(index, value) return sample("attackPowerByStat", index, value) end
        d.GetRangedAttackPowerForStat = function(index, value) return sample("rangedAttackPowerByStat", index, value) end
        d.GetSpellCritChanceFromStat = function(index, value) return sample("spellCritByStat", index, value) end
        for path, key in pairs({ GetGlancingBlowChance = "glancingChanceBySkill", GetGlancingBlowPenalty = "glancingPenaltyBySkill" }) do
            d[path] = function(weaponSkill, defenseSkill)
                if weaponSkill == nil then weaponSkill = S.stats.mainHandWeaponSkill end
                return sample(key, weaponSkill, defenseSkill) or 0
            end
        end
        d.GetMaxCombatRatingBonus = function(index) return (S.stats.maxRatingBonus or {})[index] end
        d.GetCombatRatingBonusForCombatRatingValue = function(index, value)
            local exact = sample("ratingBonusByValue", index, value)
            if exact ~= nil then return exact end
            local current, bonus = S.stats.rating, S.stats.ratingBonus
            if type(current) == "table" and type(bonus) == "table" and current[index] == value then return bonus[index] end
        end
    end

    -- UnitPowerBarAlt.lua reads the same bar by unit token or bar ID.
    -- Texture selection can refer to a timer rather than the main bar.
    do
        local function timers(unit, index)
            local count, time = 0, now()
            for _, a in ipairs(auraList(unit)) do
                if a.powerBarID and a.expires > time then
                    count = count + 1
                    if count == index then return a end
                end
            end
            if not index then return count end
        end
        d.UnitNumPowerBarTimers = function(unit) return timers(unit) end
        d.UnitPowerBarTimerInfo = function(unit, index)
            local a = timers(unit, index or 0)
            if not a then return end
            if isSecRestricted(client, S, "auras") then
                return d.secretwrap(a.duration, a.expires, a.powerBarID, a.instanceID)
            end
            return a.duration, a.expires, a.powerBarID, a.instanceID
        end
        local function bar(id) return (S.stats.powerBars or {})[id] end
        d.GetUnitPowerBarInfoByID = function(id)
            local b = bar(id)
            if not b then return end
            local info = copy(b.info or {})
            info.ID = id
            return info
        end
        d.GetUnitPowerBarStringsByID = function(id)
            local b = bar(id)
            if b then return b.name, b.tooltip, b.cost end
        end
        d.GetUnitPowerBarTextureInfoByID = function(id, index)
            local b = bar(id)
            local texture = b and b.textures and b.textures[index]
            if texture then return unpack(texture, 1, 5) end
        end
        onUnit("GetUnitPowerBarInfo", function(r) return d.GetUnitPowerBarInfoByID(r.powerBarID) end)
        onUnit("GetUnitPowerBarStrings", function(r) return d.GetUnitPowerBarStringsByID(r.powerBarID) end)
        onUnit("GetUnitPowerBarTextureInfo", function(r, unit, index, timer)
            local id = r.powerBarID
            if timer then
                local a = timers(unit, timer)
                id = a and a.powerBarID or r.timerBarIDs and r.timerBarIDs[timer]
            end
            return d.GetUnitPowerBarTextureInfoByID(id, index)
        end)
    end
    -- CombatText.lua switches between player and vehicle. COMBAT_TEXT_UPDATE
    -- carries the message type; GetCurrentEventInfo supplies the data.
    d["C_CombatText.SetActiveUnit"] = function(unit) S.combatTextUnit = unit end
    d["C_CombatText.GetActiveUnit"] = function() return S.combatTextUnit end
    d["C_CombatText.GetCurrentEventInfo"] = function()
        local event = S.stats.combatText
        if event and event.unit == S.combatTextUnit and event.data then return unpack(event.data, 1, event.data.n or #event.data) end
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
    listStat("GetHealthRegen", "healthRegen", 2)
    listStat("PlayerEffectiveAttackPower", "effectiveAttackPower", 5)
    listStat("UnitWeaponAttackPower", "weaponAttackPower", 3, true)
    d.PlayerIsInCombat = function() return d.UnitAffectingCombat("player") end
    d.UnitPercentHealthFromGUID = function(id)
        local unit = d.UnitTokenFromGUID(id)
        if not unit then return nil end
        local fraction = d.UnitHealthPercent(unit)
        return client == "forever" and makeSecret(fraction) or fraction
    end
    d.GetHealthRegenFromSpirit = function() return statv("spiritHealthRegen"), statv("combatSpiritHealthRegen") end
    d.GetManaRegenFromSpirit = function() return statv("spiritManaRegen"), statv("combatSpiritManaRegen") end
    for path, key in pairs({ HasDualWieldPenalty = "dualWieldPenalty", HasIgnoreDualWieldWeapon = "ignoreDualWieldWeapon",
        GetCritChanceProvidesParryEffect = "critProvidesParry", HasAPEffectsSpellPower = "apAffectsSpellPower",
        HasSPEffectsAttackPower = "spAffectsAttackPower", GetPVPGearStatRules = "pvpGearRules" }) do
        d[path] = function() return (S.stats or {})[key] == true end
    end
    do
        local function restricted(...)
            if (...) ~= nil and isSecRestricted(client, S, "stats") then return d.secretwrap(...) end
            return ...
        end
        for _, path in ipairs({ "GetCritChanceFromStat", "GetRangedAttackPowerForStat", "GetSpellCritChanceFromStat",
            "GetGlancingBlowChance", "GetGlancingBlowPenalty", "PlayerEffectiveAttackPower", "UnitWeaponAttackPower" }) do
            local read = d[path]
            d[path] = function(...) return restricted(read(...)) end
        end
        for path, key in pairs({ GetDodgeChanceFromAttribute = "dodgeFromAttribute", GetParryChanceFromAttribute = "parryFromAttribute",
            GetOffhandHitModifier = "offhandHit", GetSturdiness = "sturdiness", GetOverrideAPBySpellPower = "overrideAPBySpellPower",
            GetOverrideSpellPowerByAP = "overrideSpellPowerByAP" }) do
            d[path] = function() return restricted(statv(key)) end
        end
        local function petStat(key) return S.pet and S.pet.stats and S.pet.stats[key] or 0 end
        for path, key in pairs({ GetPetMeleeHaste = "meleeHaste", GetPetSpellBonusDamage = "spellDamage",
            GetPetDodgeChance = "dodge", GetPetHitChanceModifier = "hit", GetPetSpellHitChanceModifier = "spellHit" }) do
            d[path] = function() return restricted(petStat(key)) end
        end
        d.GetPetCritChance = function() return restricted(petStat("crit"), petStat("spellCrit")) end
    end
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
        local avg = averageItemLevel(S.equipment)
        return avg, avg
    end

    -- PaperDollFrame uses the RGB tuple for the equipped level. Icon IDs and color cutoffs
    -- are client data, supplied by fixtures as [minimum copper or level] = fileID or RGB.
    do
        d.GetItemLevelColor = function()
            local color = atLeast(S.stats.itemLevelColors, d.GetAverageItemLevel())
            if color then return color[1], color[2], color[3] end
            if st.onDefault then st.onDefault("GetItemLevelColor") end
        end
        -- CurrencyInfoDocumentation and Deprecated_CurrencyScript (Classic alias).
        for _, name in ipairs({ "C_CurrencyInfo.GetCoinIcon", "GetCoinIcon" }) do
            d[name] = function(amount)
                local icon = atLeast(S.currencies.coinIcons, amount)
                if icon then return icon end
                if st.onDefault then st.onDefault(name, amount) end
            end
        end
    end

    -- ===== the pet (wiki: API GetPetActionInfo, GetPetActionCooldown, PetHasActionBar, HasPetSpells, GetPetExperience) =====
    -- pet = { name =, actions = { { name =, texture =, isToken =, active =, autoCastAllowed =, autoCastEnabled =, spellID = } }, spells = n, xp =, xpMax = }
    d.IsPetActive = function() return S.pet ~= nil end
    d.GetPetIcon = function() return S.pet and S.pet.icon end
    d.GetPetTimeRemaining = function()
        if S.pet and S.pet.expiresAt then return math.max(0, (S.pet.expiresAt - st.now) * 1000) end
        return nil
    end
    d.PetHasSpellbook = function() return S.pet ~= nil and (S.pet.spells or 0) > 0 end
    d.UnitBattlePetType = function(unit) local r = unitRec(unit); return r and r.battlePetType end
    d.PetDismiss = function()
        if not S.pet then return end
        if S.casting then S.casting.pet = nil end
        S.pet = nil
        fire("UNIT_PET", "player")
    end
    -- PetInfoDocumentation and Classic PetStable.lua: the modern diet is
    -- an array, the legacy diet is a sequence of individual return values.
    d.GetPetHappiness = function()
        local p = S.pet
        if p and p.happiness then return p.happiness, p.damagePercentage or 100, p.loyaltyRate or 0 end
    end
    d.GetPetLoyalty = function() return S.pet and S.pet.loyaltyName end
    d.GetPetTalentTree = function() return S.pet and S.pet.specialization end
    d.GetPetTrainingPoints = function()
        local p = S.pet
        if p and p.totalPoints then return p.totalPoints, p.usedPoints end
    end
    if client == "era" then
        d.ConfirmPetUnlearn = function()
            local p = S.pet
            if not p or not p.unlearnPending or not d.CheckTalentMasterDist() then return end
            local cost = p.unlearnCost or 0
            if type(cost) ~= "number" or cost % 1 ~= 0 or cost < 0 or cost > S.money then return end
            p.unlearnPending, p.spells, p.usedPoints = false, 0, 0
            for slot, action in pairs(p.actions or {}) do
                if action.spellID and not action.isToken then p.actions[slot] = nil end
            end
            S.money = S.money - cost
            if cost > 0 then fire("PLAYER_MONEY") end
            fire("UNIT_PET_TRAINING_POINTS", "pet")
            fire("PET_BAR_UPDATE")
            fire("SPELLS_CHANGED")
        end
    end
    for _, name in ipairs({ "GetPetHappiness", "GetPetLoyalty", "GetPetTalentTree", "GetPetTrainingPoints" }) do
        d["C_PetInfo." .. name] = d[name]
    end
    d.GetPetFoodTypes = function() return unpack(S.pet and S.pet.foodTypes or {}) end
    d["C_PetInfo.GetPetFoodTypes"] = function() return copy(S.pet and S.pet.foodTypes or {}) end
    tipSource.SetPetAction = function(i) return tipSource.title(S.pet and S.pet.actions and S.pet.actions[i]) end
    d.GetPetActionInfo = function(i)
        local a = S.pet and S.pet.actions and S.pet.actions[tonumber(i) or 0]
        if a then return a.name, a.texture or QM, a.isToken and true or false, a.active and true or false, a.autoCastAllowed and true or false, a.autoCastEnabled and true or false, a.spellID end
    end
    d.GetPetActionCooldown = function(i) local a, b = cdOf("petactions", tonumber(i) or 0); return a, b, 1 end
    d.GetPetActionsUsable = function() return d.PetHasActionBar() and S.pet.actionsUsable ~= false and not S.pet.dead end
    d.IsPetAssistAvailable = function()
        if d.GetPetActionsUsable() then
            for _, action in pairs(S.pet.actions) do
                if action.name == "PET_MODE_ASSIST" then return true end
            end
        end
        return false
    end
    d.GetPetActionSlotUsable = function(i)
        local a = S.pet and S.pet.actions and S.pet.actions[i]
        return a ~= nil and a.usable ~= false and d.GetPetActionsUsable()
    end
    d.IsPetAttackAction = function(i)
        local a = S.pet and S.pet.actions and S.pet.actions[i]
        return a ~= nil and (a.attack == true or a.name == "PET_ACTION_ATTACK")
    end
    d.TogglePetAutocast = function(slot)
        local a = S.pet and S.pet.actions and S.pet.actions[slot]
        if not a or not a.autoCastAllowed then return end
        a.autoCastEnabled = not a.autoCastEnabled
        fire("PET_BAR_UPDATE")
    end
    do
        local function attacking()
            if not S.pet or S.pet.dead then return false end
            for i, a in pairs(S.pet.actions or {}) do
                if d.IsPetAttackAction(i) and a.active then return true end
            end
            return S.pet.attackTarget ~= nil
        end
        local function changeTarget(target)
            local was, active = attacking(), target ~= nil
            S.pet.target, S.pet.attackTarget = nil, target
            for i, a in pairs(S.pet.actions or {}) do
                if d.IsPetAttackAction(i) then a.active = active end
            end
            if active ~= was then
                fire(active and "PET_ATTACK_START" or "PET_ATTACK_STOP")
                fire("PET_BAR_UPDATE")
            end
        end
        d.IsPetAttackActive = attacking
        d.PetAttack = function(unit)
            if not d.GetPetActionsUsable() then return end
            if not unit or unit == "" then unit = "target" end
            local target = unitRec(unit)
            if target and not target.dead and not target.outOfPhase and d.UnitCanAttack("pet", unit) then
                changeTarget(target)
            end
        end
        d.PetStopAttack = function() if S.pet then changeTarget(nil) end end
    end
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
    -- SpellDocumentation and UnitAuraDocumentation. Keep spell metadata separate from active aura instances.
    d["C_LevelLink.IsSpellLocked"] = function(id)
        local s = bookSpell(id)
        if s and s.levelLinkLocked ~= nil then return s.levelLinkLocked == true end
        for _, a in pairs(S.actionbars) do
            if a.type == "spell" and a.id == id and a.levelLinkLocked then return true end
        end
        return false
    end
    d["C_Spell.IsAutoAttackSpell"] = function(x) local s = bookSpell(x); return s ~= nil and s.autoAttack == true end
    d["C_Spell.IsPressHoldReleaseSpell"] = function(x) local s = bookSpell(x); return s ~= nil and s.pressHoldRelease == true end
    d["C_Spell.IsConsumableSpell"] = function(x) local s = bookSpell(x); return s ~= nil and s.consumable == true end
    d["C_Spell.GetSpellAutoCast"] = function(x)
        local s = bookSpell(x)
        if s and not pastData(s.id) then return s.autoCastAllowed == true, s.autoCastEnabled == true end
    end
    d["C_Spell.GetSpellDisplayCount"] = function(x, max, replacement)
        local s = bookSpell(x)
        if not s then return "" end
        local cd = S.cooldowns.spells and S.cooldowns.spells[s.id]
        local count = cd and cd.charges and cd.charges.current or s.useCount
        if not count then return "" end
        return count > (max or 9999) and (replacement or "*") or tostring(count)
    end
    d["C_UnitAuras.AuraIsPrivate"] = function(x) local s = bookSpell(x); return s ~= nil and s.privateAura == true end
    d["C_UnitAuras.GetCooldownAuraBySpellID"] = function(x) local s = bookSpell(x); return s and s.cooldownAuraID end
    -- UnitAuraDocumentation. Only selected aura queries are restricted; preserve absent predictions.
    do
        local function result(value)
            if value ~= nil and isSecRestricted(client, S, "auras") then return makeSecret(value) end
            return value
        end
        d["C_UnitAuras.AuraIsBigDefensive"] = function(x)
            local spell = bookSpell(x)
            return spell ~= nil and spell.bigDefensive == true
        end
        d["C_UnitAuras.DoesAuraHaveExpirationTime"] = function(u, id)
            local a = auraInstance(u, id)
            return result(a ~= nil and a.expires > 0)
        end
        d["C_UnitAuras.GetAuraCasterGUID"] = function(u, id)
            local a = auraInstance(u, id)
            if not a then return nil end
            local source = a.source and unitRec(a.source)
            return result(a.casterGUID or (source and source.guid))
        end
        local function base(a, s) return a.baseDuration or (s and s.baseDuration) or a.duration end
        local function extended(a, s) return a.refreshDuration or (s and s.refreshDuration) end
        for name, query in pairs({GetAuraBaseDuration = base, GetRefreshExtendedDuration = extended,
            GetRefreshCarryOverDuration = function(a, s)
                local carry = a.carryOverDuration or (s and s.carryOverDuration)
                if carry then return carry end
                local duration = extended(a, s)
                if duration then return math.max(0, duration - base(a, s)) end
            end}) do
            d["C_UnitAuras." .. name] = function(u, id, spell)
                local a = auraInstance(u, id)
                if not a then return nil end
                return result(query(a, bookSpell(spell or a.spellId)))
            end
        end

        -- Blizzard_PrivateAurasUI consumes the block events. Blocking does not remove the aura.
        local function private()
            S.privateAuras = S.privateAuras or {}
            return S.privateAuras
        end
        d["C_UnitAuras.TriggerPrivateAuraShowDispelType"] = function(show) private().showDispelType = show == true end
        d["C_UnitAuras.AddBlockedAura"] = function(u, id)
            local _, key = unitRec(u)
            if not key or id == nil then return end
            local state = private()
            state.blocked = state.blocked or {}
            state.blocked[key] = state.blocked[key] or {}
            state.blocked[key][id] = true
            fire("UNIT_AURA_BLOCKED", u, client == "forever" and makeSecret(id) or id)
        end
        d["C_UnitAuras.ClearBlockedAuras"] = function(u)
            local _, key = unitRec(u)
            if not key then return end
            local state = private()
            if state.blocked then state.blocked[key] = nil end
            fire("UNIT_AURA_BLOCK_LIST_CLEARED", u)
        end

        -- GroupBuffFilter.lua sets preferences by spell. The client reports linked ranks in both getters and events.
        local function preferences(name, event, alerts)
            d["C_UnitAuras.Get" .. name] = function() return copy(S[name] or {}) end
            d["C_UnitAuras.Set" .. name] = function(values)
                local seen, out = {}, {}
                local function add(id, value)
                    if type(id) ~= "number" or (alerts and type(value) ~= "number") then error("invalid group buff", 3) end
                    if not seen[id] then
                        out[#out + 1] = alerts and {spellID = id, visualValue = value} or id
                        seen[id] = true
                    end
                end
                for _, row in ipairs(values) do
                    local id, value = alerts and row.spellID or row, alerts and row.visualValue
                    add(id, value)
                    for _, linked in ipairs(bookSpell(id).linkedSpellIDs or {}) do add(linked, value) end
                end
                S[name] = out
                fire(event, copy(out))
            end
        end
        preferences("HiddenGroupBuffs", "HIDDEN_GROUP_BUFFS_CHANGED", false)
        preferences("GroupBuffVisualAlerts", "GROUP_BUFF_VISUAL_ALERTS_CHANGED", true)
    end
    d.GetSpellLink = function(spell)
        local s = bookSpell(spell)
        if s then return ("|cff71d5ff|Hspell:%d:0|h[%s]|h|r"):format(s.id, s.name), s.id end
    end
    d.GetSpellSubtext = function(spell) local s = bookSpell(spell); return s and s.rank end
    -- The passive flag a test gave a spell; nil when no state has it (the recorded spell flags answer then, tests/fake_recorded.lua).
    d.IsPassiveSpell = function(spell) local s = bookSpell(spell); if s and s.passive ~= nil then return s.passive and true or false end; return nil end
    function st.spellUsability(s)
        return not (s and (s.passive or s.disabled or s.noMana)), s ~= nil and s.noMana and true or false
    end
    d.IsUsableSpell = function(spell)
        local id = spellFrom(spell)
        if not id or not knows(id) then return false, false end
        return st.spellUsability(bookSpell(id))
    end
    -- SecureTemplates and SlashCommands issue casts by slot, name or ID.
    -- A targeted spell waits for an eligible unit, item or quest. Cast duration is in ms on
    -- the spell, seconds in the existing casting area. No macro is executed.
    do
        local function needsNonUnitTarget(s)
            return s.tradeEnchant or type(s.targetItemID) == "number"
                or (client == "forever" and type(s.targetQuestIDs) == "table")
        end
        local function acceptsTarget(s, unit)
            local r = unitRec(unit)
            if needsNonUnitTarget(s) or not r or r.dead or r.outOfPhase or r.inRange == false then return false end
            if s.harmful and not s.helpful then return d.UnitCanAttack("player", unit) end
            if s.helpful and not s.harmful then return d.UnitCanAssist("player", unit) end
            return true
        end
        local function nextCastID(s)
            S.castSequence = (S.castSequence or 0) + 1
            return ("Cast-3-0-0-0-%d-%010X"):format(s.id, S.castSequence)
        end
        local function targeting(s, cancelled)
            local previous, id = S.pendingSpell, S.reticleID
            if previous == s then return end
            S.pendingSpell, S.reticleID = s, s and s.groundTarget and nextCastID(s) or nil
            if id then fire("UNIT_SPELLCAST_RETICLE_CLEAR", "player", id, previous.id) end
            if S.reticleID then fire("UNIT_SPELLCAST_RETICLE_TARGET", "player", S.reticleID, s.id) end
            fire("CURRENT_SPELL_CAST_CHANGED", cancelled == true)
            return id
        end
        st.finishSpellTarget = targeting
        local function beginCast(caster, s, unit, id)
            local r = unitRec(unit)
            id = id or nextCastID(s)
            if caster == "player" then fire("UNIT_SPELLCAST_SENT", caster, r and r.name or "", id, s.id) end
            if not s.castTime or s.castTime <= 0 then
                fire("UNIT_SPELLCAST_SUCCEEDED", caster, id, s.id)
                return
            end
            S.casting = S.casting or {}
            S.casting[caster] = { name = s.name, spellID = s.id, castID = id, startTime = now(), duration = s.castTime / 1000,
                texture = s.icon, target = unit, targetName = r and r.name, targetClass = r and r.class, channel = s.channel }
            fire(s.channel and "UNIT_SPELLCAST_CHANNEL_START" or "UNIT_SPELLCAST_START", caster, id, s.id)
        end
        local function cast(s, unit)
            if not s or not d.IsUsableSpell(s.id) or castingNow("player") then return end
            if needsNonUnitTarget(s) or (s.groundTarget and not unit) then targeting(s); return end
            if s.harmful or s.helpful or s.requiresTarget then
                unit = unit or "target"
                if not acceptsTarget(s, unit) then targeting(s); return end
            end
            local placing = s == S.pendingSpell
            local id = targeting(nil, not placing)
            beginCast("player", s, unit, placing and id or nil)
        end
        -- Shared/PetActionBar.lua passes a pet slot. SecureTemplates can also supply a unit.
        local orders = { PET_ACTION_WAIT = "PetWait", PET_ACTION_FOLLOW = "PetFollow", PET_ACTION_MOVE_TO = "PetMoveTo",
            PET_MODE_PASSIVE = "PetPassiveMode", PET_MODE_DEFENSIVE = "PetDefensiveMode", PET_MODE_AGGRESSIVE = "PetAggressiveMode" }
        if client == "forever" then orders.PET_DEFENSIVEASSIST = "PetDefensiveAssistMode" end
        d.CastPetAction = function(slot, unit)
            if not d.GetPetActionSlotUsable(slot) then return end
            local a = S.pet.actions[slot]
            if a.passive then return end
            if d.IsPetAttackAction(slot) then return d.PetAttack(unit) end
            if a.name == "PET_MODE_ASSIST" then return _G.C_PetInfo.PetAssistMode() end
            local order = orders[a.name]
            if order then return _G[order](unit) end
            if type(a.spellID) ~= "number" or a.spellID <= 0 or castingNow("pet") then return end
            local start, duration = d.GetPetActionCooldown(slot)
            if duration > 0 and now() < start + duration then return end
            if a.harmful or a.helpful or a.requiresTarget then
                unit = unit or "target"
                if not acceptsTarget(a, unit) then return end
            end
            beginCast("pet", { id = a.spellID, name = a.name, icon = a.texture,
                castTime = a.castTime, channel = a.channel }, unit)
        end
        d.CastSpell = function(index, bank) if bank ~= "pet" then cast((book())[index]) end end
        d.CastSpellByID = function(id, unit) cast(bookSpell(id), unit) end
        d.CastSpellByName = d.CastSpellByID
        d.SpellIsTargeting = function() return S.pendingSpell ~= nil end
        d.SpellCanTargetItem = function() return S.pendingSpell ~= nil and S.pendingSpell.tradeEnchant == true end
        d.SpellCanTargetItemID = function() return S.pendingSpell ~= nil and type(S.pendingSpell.targetItemID) == "number" end
        local function commitTarget(s)
            targeting(nil)
            beginCast("player", s)
        end
        d.SpellTargetItem = function(item)
            local s = S.pendingSpell
            if not s then return end
            local match = wanted(item)
            if d.SpellCanTargetItemID() and match(knownItem(s.targetItemID) or { id = s.targetItemID }) then
                commitTarget(s)
                return
            end
            if not s.tradeEnchant then return end
            local function enchant(items)
                for _, it in pairs(items) do
                    if it.enchantable ~= false and not it.locked and match(it) then
                        it.enchantment = s.name
                        commitTarget(s)
                        return true
                    end
                end
            end
            if enchant(S.equipment) then return end
            for bag = 0, 4 do
                local b = bagOf(bag)
                if b and enchant(b.slots) then return end
            end
        end
        if client == "forever" then
            d.SpellCanTargetQuest = function() return S.pendingSpell ~= nil and type(S.pendingSpell.targetQuestIDs) == "table" end
            d.IsQuestIDValidSpellTarget = function(id)
                return d.SpellCanTargetQuest() and S.pendingSpell.targetQuestIDs[id] == true
            end
            d.UseWorldMapActionButtonSpellOnQuest = function(id)
                if d.IsQuestIDValidSpellTarget(id) then commitTarget(S.pendingSpell) end
            end
        end
        d.SpellCanTargetUnit = function(unit) return S.pendingSpell ~= nil and acceptsTarget(S.pendingSpell, unit) end
        d.SpellTargetUnit = function(unit) if d.SpellCanTargetUnit(unit) then cast(S.pendingSpell, unit) end end
        d.SpellStopTargeting = function()
            local was = S.pendingSpell ~= nil
            targeting(nil, true)
            return was
        end
        d.SpellStopCasting = function()
            local c = castingNow("player")
            if not c then return false end
            if S.casting and S.casting.player == c then S.casting.player = nil else S.player.cast = nil end
            if c.channel then channelStop(fire, "player", c, true)
            else fire("UNIT_SPELLCAST_STOP", "player", c.castID, c.spellID) end
            return true
        end
        d.IsSelectedSpellBookItem = function(i, bank)
            local s = (book())[i]
            return bank ~= "pet" and s ~= nil and (s == S.pendingSpell or d.IsCurrentSpell(s.id))
        end
        local function legacySpell(x, bank)
            local pets = S.pet and S.pet.actions
            if bank == "pet" then return pets and pets[x], true end
            if bank then return (book())[x] end
            for _, pet in pairs(pets or {}) do
                if x and (pet.name == x or pet.spellID == x) then return pet, true end
            end
            return bookSpell(x)
        end
        d.GetSpellAutocast = function(x, bank)
            local s = legacySpell(x, bank)
            if s then return s.autoCastAllowed == true, s.autoCastEnabled == true end
        end
        local function setAuto(x, bank, enabled)
            local s, pet = legacySpell(x, bank)
            if autocast(s, enabled) and pet then fire("PET_BAR_UPDATE") end
        end
        d.EnableSpellAutocast = function(x, bank) setAuto(x, bank, true) end
        d.DisableSpellAutocast = function(x, bank) setAuto(x, bank, false) end
        d.ToggleSpellAutocast = function(x, bank) setAuto(x, bank) end
        d.IsSpellHidden = function(slot, bank)
            local s = legacySpell(slot, bank or "spell")
            return s ~= nil and s.hidden == true
        end
        d.GetSpellTradeSkillLink = function(x) local s = bookSpell(x); return s and s.tradeSkillLink end
        d.ActionHasRange = function(slot)
            local a = action(slot)
            if not a then return false end
            if a.hasRange ~= nil then return a.hasRange end
            if a.inRange ~= nil then return true end
            local s = a.type == "spell" and bookSpell(a.id)
            return s and (s.hasRange == true or (s.maxRange or 0) > 0) or false
        end
        d["C_ActionBar.HasRangeRequirements"] = d.ActionHasRange
        d["C_ActionBar.GetProfessionQualityInfo"] = function(slot)
            local a = action(slot)
            return copy(a and a.professionQuality)
        end
        d["C_ActionBar.IsEquippedGearOutfitAction"] = function(slot)
            local a = action(slot)
            return a ~= nil and a.type == "outfit" and a.id ~= nil and a.id == S.player.gearOutfitID
        end
        d["C_AssistedCombat.IsAvailable"] = function()
            local a = S.player.assistedCombat or {}
            if a.available ~= nil then return a.available, a.failureReason or "" end
            return a.actionSpell ~= nil or #(a.rotation or {}) > 0, a.failureReason or ""
        end
        d["C_AssistedCombat.GetActionSpell"] = function() return (S.player.assistedCombat or {}).actionSpell end
        d["C_AssistedCombat.GetRotationSpells"] = function() return copy((S.player.assistedCombat or {}).rotation or {}) end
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
    d.GetGreetingText = function() return S.questgiver and S.questgiver.greeting end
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
        if not q then return end
        local _, logged = byId(q.id)
        if logged then
            for _, key in ipairs({ "rewards", "choices", "rewardXP", "rewardMoney", "required", "requiredMoney", "requiredCurrencies",
                "description", "objectiveText", "rewardText", "rewardHonor", "rewardTitle", "frequency", "weekly", "daily",
                "rewardSpells", "showRewards", "rewardData", "trivial", "suggestedGroup", "criteriaSpell",
                "rewardArtifactXP", "artifactCategory", "rewardSkill", "hideRequiredItems", "reputationRewards", "choiceCurrencies",
                "rewardSpellInfo", "rewardCurrencies", "rewardFavor", "rewardFavorRemaining", "hasShortExpirationWarning", "shouldToastCompletion" }) do
                if q[key] == nil then q[key] = logged[key] end
            end
        end
        giver().current = q
        fire("QUEST_PROGRESS")
    end
    local function current() return S.questgiver and S.questgiver.current end
    d.GetQuestID = function() local q = current(); return q and q.id or 0 end
    d.IsQuestCompletable = function() local q = current(); return q ~= nil and q.completable ~= false end
    d.GetNumQuestChoices = function() local q = current(); return q and q.choices and #q.choices or 0 end
    do
        d.GetCriteriaSpell = function() return criteriaSpell(current()) end
        local function rewardQuest(id)
            if id == nil and S.quests.selected then return S.quests[S.quests.selected] end
            id = id or S.quests.selectedQuestID
            if id then local _, q = byId(id); return q end
        end
        tipSource.quest = rewardQuest
        local function questTextEntry(index)
            local q = index == nil and rewardQuest() or logEntry(index)
            if q and not q.header then return q end
        end
        if client == "forever" then
            -- QuestMapFrame refreshes the map icons after changing the POI map.
            d.QuestPOIUpdateIcons = function()
                if _G.ClearCachedQuestsForPlayer then _G.ClearCachedQuestsForPlayer() end
                fire("QUEST_POI_UPDATE")
            end
            -- ObjectiveTrackerShared uses a visible quest log row and reads back its item cooldown.
            d.UseQuestLogSpecialItem = function(index)
                local item = index and (questTextEntry(index) or {}).specialItem
                if type(item) ~= "table" or item.inRange == false or not item.cooldown then return end
                local start, duration = cdOf("items", item.id)
                if start + duration > now() then return end
                S.cooldowns.items = S.cooldowns.items or {}
                S.cooldowns.items[item.id] = { start = now(), duration = item.cooldown }
                fire("BAG_UPDATE_COOLDOWN")
            end
        end
        -- QuestInfo.lua reads log status from the selection, but offer fields from the open dialog.
        local function knownQuest(id)
            local q = current()
            if id == nil then return q or questTextEntry() end
            if q and q.id == id then return q end
            local logged = rewardQuest(id)
            if logged then return logged end
            for _, key in ipairs({ "available", "active" }) do
                for _, entry in ipairs(listOf(key)) do if entry.id == id then return entry end end
            end
        end
        if client == "forever" then
            d.IsStoryQuest = function(id) return id ~= nil and (knownQuest(id) or {}).isStory == true end
            d.IsBreadcrumbQuest = function(id) return id ~= nil and (knownQuest(id) or {}).isBreadcrumb == true end
            d.GetQuestExpansion = function(id) if id ~= nil then return (knownQuest(id) or {}).expansion end end
            d.GetQuestPOIBlobCount = function(id) return id ~= nil and (knownQuest(id) or {}).poiBlobCount or 0 end
            d.QuestHasPOIInfo = function(id)
                local q = id ~= nil and knownQuest(id) or {}
                return (q.poiBlobCount or 0) > 0 or q.hasLocalPOI == true or (q.mapID ~= nil and q.x ~= nil and q.y ~= nil)
            end
        end
        -- QuestLogDocumentation, QuestMapFrame and QuestObjectiveTracker. Log indices
        -- use the visible rows. ID queries can still see a quest under a folded header.
        local function installQuestQueries()
            local function api(name, fn) d["C_QuestLog." .. name] = fn end
            local function active(q) return not q.header and (not q.expiresAt or q.expiresAt > now()) end
            api("GetMaxNumQuests", function()
                -- CTProbe 71313/71346: total log capacity includes more than the acceptance limit.
                local _, n = counts()
                return S.quests.maxNumQuests or math.max(n, client == "era" and 25 or 175)
            end)
            api("GetTitleForLogIndex", function(index) local q = logEntry(index); if q then return q.title end end)
            api("GetQuestType", function(id)
                local q = knownQuest(id)
                if q then return q.questType or (q.tag or {}).tagID end
            end)
            api("GetQuestDetailsTheme", function(id) return copy((knownQuest(id) or {}).theme) end)
            api("GetSuggestedGroupSize", function(id) return (knownQuest(id) or {}).suggestedGroup or 0 end)
            api("IsUnitOnQuest", function(unit, id)
                local q = rewardQuest(id)
                return q ~= nil and not q.header and (unit == "player" or (q.party or {})[unit] == true)
            end)
            api("IsQuestTask", function(id) return task(knownQuest(id)) end)
            api("IsQuestTrivial", function(id)
                local q = knownQuest(id)
                if not q then return false end
                if q.trivial ~= nil then return q.trivial end
                local n, range = q.difficultyLevel or q.level, S.player.questTrivialRange
                return n ~= nil and range ~= nil and n > 0 and n <= playerRec().level - range
            end)
            api("IsRepeatableQuest", function(id)
                local q = knownQuest(id) or {}
                return q.repeatable == true or q.daily == true or (q.frequency or 0) > 0
            end)
            for name, key in pairs({ IsAccountQuest = "isAccountQuest", IsImportantQuest = "isImportant", IsMetaQuest = "isMeta",
                IsQuestBounty = "isBounty", IsQuestFromContentPush = "fromContentPush", IsQuestInvasion = "isInvasion",
                IsQuestReplayable = "replayable", IsQuestReplayedRecently = "recentlyReplayed", IsThreatQuest = "isThreat",
                QuestCanHaveWarModeBonus = "canHaveWarModeBonus", QuestContainsFirstTimeRepBonusForPlayer = "firstTimeRepBonus",
                QuestHasQuestSessionBonus = "hasQuestSessionBonus", QuestIgnoresAccountCompletedFiltering = "ignoreAccountCompleted" }) do
                api(name, function(id) local q = knownQuest(id); return q ~= nil and q[key] == true end)
            end
            api("QuestHasWarModeBonus", function(id) return (rewardQuest(id) or {}).hasWarModeBonus == true end)
            api("DoesQuestAwardReputationWithFaction", function(id, faction)
                for _, r in ipairs((knownQuest(id) or {}).reputationRewards or {}) do
                    if r.factionID == faction then return true end
                end
                return false
            end)
            api("GetTimeAllowed", function(id)
                local q = rewardQuest(id)
                if q and q.expiresAt then
                    local total = q.totalTime or q.timeLeft
                    if total then return total, math.max(0, total - math.max(0, q.expiresAt - now())) end
                end
            end)
            api("ShouldDisplayTimeRemaining", function(id)
                local q = rewardQuest(id)
                return q ~= nil and q.expiresAt ~= nil and active(q) and (q.tag or {}).displayTimeLeft ~= false
            end)
            api("IsOnMap", function(id)
                local q = rewardQuest(id)
                local here = q ~= nil and onMap(q)
                return here, here and q.x ~= nil and q.y ~= nil
            end)
            api("GetDistanceSqToQuest", function(id)
                local q = rewardQuest(id)
                if not q then return end
                if q.distanceSq then return q.distanceSq, q.onContinent ~= false end
                local p = q.waypoint or q
                if not (p.mapID and p.x and p.y) then return end
                local pos = _G.C_Map.GetPlayerMapPosition(p.mapID, "player")
                local w, h = _G.C_Map.GetMapWorldSize(p.mapID)
                if pos and w and h and w > 0 and h > 0 then return ((p.x - pos.x) * w)^2 + ((p.y - pos.y) * h)^2, true end
            end)
            api("GetQuestAdditionalHighlights", function(id)
                local q = knownQuest(id) or {}
                local h = q.highlights or {}
                return h.mapID or q.mapID, h.worldQuests == true, h.worldQuestsElite == true, h.dungeons == true, h.treasures == true
            end)
            api("GetZoneStoryInfo", function(map)
                local r = (S.quests.zoneStories or {})[map]
                if r then return r.achievementID, r.storyMapID end
            end)
            api("GetActivePreyQuest", function()
                for _, q in ipairs(S.quests) do if q.isPrey and active(q) then return q.id end end
            end)
            local function threats()
                local seen, out = {}, {}
                for _, q in ipairs(S.quests) do
                    if active(q) and q.isThreat and q.mapID and not seen[q.mapID] then
                        seen[q.mapID], out[#out + 1] = true, q.mapID
                    end
                end
                return out
            end
            api("GetActiveThreatMaps", threats)
            api("HasActiveThreats", function() return #threats() > 0 end)
            api("GetBountySetInfoForMapID", function(map)
                local r = (S.quests.bountySets or {})[map]
                if r then return r.displayLocation, r.lockQuestID, r.bountySetID, r.isActivitySet == true end
            end)
            api("IsQuestCriteriaForBounty", function(id, bounty)
                for _, quest in ipairs((knownQuest(bounty) or {}).criteriaQuestIDs or {}) do if id == quest then return true end end
                return false
            end)
            api("GetBountiesForMapID", function(map)
                local out = {}
                for _, q in ipairs(S.quests) do
                    if active(q) and q.isBounty and q.mapID == map then
                        out[#out + 1] = { questID = q.id, factionID = q.factionID, icon = q.icon,
                            numObjectives = #(q.objectives or {}), turninRequirementText = q.turninRequirementText }
                    end
                end
                if #out > 0 then return out end
            end)
            api("UpdateCampaignHeaders", function()
                local changed = false
                for _, q in ipairs(S.quests) do
                    local title = q.header and (S.quests.campaignHeaders or {})[q.campaignID]
                    if title and title ~= q.title then q.title = title; changed = true end
                end
                if changed then fire("QUEST_LOG_UPDATE") end
            end)

            -- QuestInfo, QuestLogFrame and TrackerShared use the same selected reward as the namespaced APIs.
            d.GetQuestLogGroupNum = function() return (questTextEntry() or {}).suggestedGroup or 0 end
            d.GetQuestLogIsAutoComplete = function(i) return (questTextEntry(i) or {}).isAutoComplete == true end
            d.GetQuestLogQuestType = function(i)
                local q = questTextEntry(i)
                if q then return q.questType or (q.tag or {}).tagID end
            end
            d.GetQuestWatchIndex = function(i)
                local slot = questRow(i, true)
                for n, row in ipairs(watched()) do if row == slot then return n end end
            end
            d.GetQuestLogPortraitGiver = function(i)
                local q = questTextEntry(i)
                if q and q.portraitGiver then
                    return q.portraitGiver, q.portraitGiverText, q.portraitGiverName, q.portraitGiverMount, q.portraitGiverModelSceneID
                end
            end
            api("GetQuestLogPortraitGiver", d.GetQuestLogPortraitGiver)
            d.GetQuestLogPortraitTurnIn = function(i)
                local q = questTextEntry(i)
                if q and q.portraitTurnIn then return q.portraitTurnIn, q.portraitTurnInText, q.portraitTurnInName end
            end
            d.QuestLogShouldShowPortrait = function()
                local q = questTextEntry() or {}
                return q.showPortrait ~= false and (q.portraitGiver or q.portraitTurnIn or 0) ~= 0
            end
            d.GetQuestLogItemDrop = function(n, i)
                local row = ((questTextEntry(i) or {}).itemDrops or {})[n]
                if row then return row.text, row.type, row.done == true end
            end
            d.GetQuestLogSpecialItemCooldown = function(i)
                local item = (questTextEntry(i) or {}).specialItem
                if item then return d.GetItemCooldown(itemOf(item).id) end
            end
            d.IsQuestLogSpecialItemInRange = function(i)
                local item = (questTextEntry(i) or {}).specialItem
                if type(item) == "table" and item.inRange ~= nil then return item.inRange and 1 or 0 end
            end
            d.GetNumQuestLogTasks = function()
                local n = 0
                for _, q in ipairs(S.quests) do if task(q) and active(q) then n = n + 1 end end
                return n
            end
            for key, field in pairs({ Honor = "rewardHonor", ArenaPoints = "rewardArenaPoints", Talents = "rewardTalents" }) do
                d["GetQuestLogReward" .. key] = function(id) return (rewardQuest(id) or {})[field] or 0 end
            end
            d.GetQuestLogRewardTitle = function(id) return (rewardQuest(id) or {}).rewardTitle end
            d.GetQuestLogRewardArtifactXP = function(id)
                return artifactXP(rewardQuest(id))
            end
            d.GetQuestLogRewardSkillPoints = function(id)
                return skillPoints(rewardQuest(id))
            end
            d.QuestLogRewardHasTreasurePicker = function(id) return (rewardQuest(id) or {}).treasurePicker == true end
            d.GetNumQuestLogRewardFactions = function(id) return #((rewardQuest(id) or {}).reputationRewards or {}) end
            -- Forever CTProbe returned two zeros at 1 and 999. Populated
            -- rows use the documented QuestRewardReputationInfo fields.
            d.GetQuestLogRewardFactionInfo = function(i, id)
                local row = ((rewardQuest(id) or {}).reputationRewards or {})[i] or {}
                return row.factionID or 0, row.rewardAmount or 0
            end
            d.GetNumQuestLogRewardCurrencies = function(id) return #((rewardQuest(id) or {}).rewardCurrencies or {}) end
            d.GetQuestLogRewardCurrencyInfo = function(i, id)
                local r = ((rewardQuest(id) or {}).rewardCurrencies or {})[i]
                if r then return r.name, r.texture, r.totalRewardAmount or r.count, r.currencyID end
            end
            d.GetQuestLogCriteriaSpell = function(i)
                return criteriaSpell(questTextEntry(i))
            end
        end
        installQuestQueries()
        -- WatchFrame passes a visible row to ShowQuestComplete. AutoQuestPopUpTracker passes the quest ID.
        d.ShowQuestComplete = function(key)
            local q
            if client == "era" then q = logEntry(key) else q = rewardQuest(key) end
            if not q or q.header or q.failed or not complete(q) then return end
            giver().current = copy(q)
            fire("QUEST_COMPLETE")
        end
        d.QuestLogPushQuest = function(row)
            local q = logEntry(row)
            if q and not q.header and q.pushable and inGroup() then S.quests.pushedID = q.id end
        end
        d["C_TaskQuest.RequestPreloadRewardData"] = function(id)
            local q = knownQuest(id)
            if not id or not q or q.rewardData ~= false then return end
            _G.C_Timer.After(0, function()
                if knownQuest(id) ~= q or q.rewardData ~= false then return end
                q.rewardData = true
                fire("QUEST_DATA_LOAD_RESULT", id, true)
            end)
        end
        -- AM_QuestDialog offers only the adventures marked on the quest giver.
        local function adventure(id)
            for _, q in ipairs(listOf("available")) do if q.adventure and q.id == id then return q end end
        end
        d["C_TaskQuest.GetQuestUIWidgetSetByType"] = function(id, kind)
            local _, q = byId(id)
            q = q or adventure(id)
            if q and q.widgetSets and q.widgetSets[kind] then return q.widgetSets[kind] end
        end
        d["C_AdventureMap.GetQuestInfo"] = function(id)
            local q = adventure(id)
            if q then return q.title, q.description, q.objectiveText end
        end
        d["C_AdventureMap.StartQuest"] = function(id)
            local q = adventure(id)
            if q and not byId(id) and not current() then giver().current = q; d.AcceptQuest() end
        end
        local function fold(row, collapsed)
            local target = logEntry(row)
            local changed = false
            for _, q in ipairs(S.quests) do
                if q.header and (row == 0 or q == target) and (q.collapsed == true) ~= collapsed then
                    q.collapsed, changed = collapsed, true
                end
            end
            if changed then fire("QUEST_LOG_UPDATE") end
        end
        d.CollapseQuestHeader = function(row) fold(row, true) end
        d.ExpandQuestHeader = function(row) fold(row, false) end
        d.IsUnitOnQuest = function(row, unit)
            local q = logEntry(row)
            return q ~= nil and not q.header and (unit == "player" or (q.party or {})[unit] == true)
        end
        d.GetAbandonQuestItems = function()
            local q = S.quests[S.quests.abandon]
            return q and q.abandonText
        end
        d.GetQuestTagInfo = function(id)
            local q = knownQuest(id)
            local t = q and q.tag
            if t then return t.tagID, t.tagName, t.worldQuestType, t.rarity, t.isElite, t.tradeskillLineIndex, t.displayTimeLeft end
        end
        d.GetQuestResetTime = function() return _G.C_DateAndTime.GetSecondsUntilDailyReset() end
        d.GetDailyQuestsCompleted = function()
            local qs, t = S.quests, _G.GetServerTime()
            if qs.dailyReset and t >= qs.dailyReset then qs.dailyCompleted = 0 end
            qs.dailyReset = t + d.GetQuestResetTime()
            return qs.dailyCompleted or 0
        end
        d.GetNumAutoQuestPopUps = function() return #(S.quests.popups or {}) end
        d.GetAutoQuestPopUp = function(i)
            local p = (S.quests.popups or {})[i]
            if p then return p.id, p.kind end
        end
        d.AddAutoQuestPopUp = function(id, kind)
            local qs = S.quests
            qs.popups = qs.popups or {}
            for _, p in ipairs(qs.popups) do if p.id == id then return false end end
            qs.popups[#qs.popups + 1] = { id = id, kind = kind }
            return true
        end
        d.RemoveAutoQuestPopUp = function(id)
            for i, p in ipairs(S.quests.popups or {}) do
                if p.id == id then table.remove(S.quests.popups, i); return end
            end
        end
        d["C_QuestLog.IsQuestFlaggedCompletedOnAccount"] = function(id)
            return (S.quests.accountCompleted or {})[id] == true or d["C_QuestLog.IsQuestFlaggedCompleted"](id)
        end
        -- WarCampaignDocumentation and ObjectAPI/Mainline/CampaignChapter.
        -- A chapter is also a quest line. Preserve fixture order in all lists.
        if client == "forever" then
            local function campaign(id) return (S.quests.campaigns or {})[id] end
            local function chapter(id) return (S.quests.chapters or {})[id] end
            local function campaignID(id)
                local q = knownQuest(id)
                return q and q.campaignID or 0
            end
            d["C_CampaignInfo.GetAvailableCampaigns"] = function() return copy(S.quests.availableCampaigns or {}) end
            d["C_CampaignInfo.GetCampaignID"] = campaignID
            d["C_CampaignInfo.IsCampaignQuest"] = function(id) return campaignID(id) ~= 0 end
            d["C_CampaignInfo.GetState"] = function(id)
                local c = campaign(id)
                return c and c.state or _G.Enum.CampaignState.Invalid
            end
            for key,field in pairs({GetCampaignInfo="info",GetChapterIDs="chapterIDs",
                GetCurrentChapterID="currentChapterID",GetFailureReason="failureReason"}) do
                d["C_CampaignInfo."..key] = function(id)
                    local c = campaign(id)
                    return c and copy(c[field])
                end
            end
            d["C_CampaignInfo.SortAsNormalQuest"] = function(id)
                local c = campaign(id)
                return c ~= nil and c.info ~= nil and c.info.sortAsNormalQuest == true
            end
            d["C_CampaignInfo.GetCampaignChapterInfo"] = function(id)
                local c = chapter(id)
                return c and copy(c.info)
            end
            d["C_QuestLine.GetQuestLineQuests"] = function(id)
                local c = chapter(id)
                return copy(c and c.questIDs or {})
            end
            d["C_QuestLine.IsComplete"] = function(id)
                local c = chapter(id)
                return c ~= nil and c.complete == true
            end
            -- QuestLineInfoDocumentation and QuestOfferDataProvider. A forced
            -- quest may be absent from the list of normally displayed offers.
            d["C_QuestLine.GetAvailableQuestLines"] = function(mapID)
                local out = {}
                for _,row in ipairs(S.quests.questLines or {}) do
                    if row.mapID == mapID and row.available ~= false then out[#out+1] = copy(row.info) end
                end
                return out
            end
            d["C_QuestLine.GetForceVisibleQuests"] = function(mapID)
                local out = {}
                for _,row in ipairs(S.quests.questLines or {}) do
                    if row.mapID == mapID and row.forceVisible then out[#out+1] = row.info.questID end
                end
                return out
            end
            d["C_QuestLine.GetQuestLineInfo"] = function(id,mapID,displayableOnly)
                for _,row in ipairs(S.quests.questLines or {}) do
                    if row.info.questID == id and (not mapID or row.mapID == mapID)
                        and (not displayableOnly or row.available ~= false) then return copy(row.info) end
                end
            end
            d["C_QuestLine.QuestLineIgnoresAccountCompletedFiltering"] = function(mapID,lineID)
                for _,row in ipairs(S.quests.questLines or {}) do
                    if row.mapID == mapID and row.info.questLineID == lineID and row.ignoreAccountCompleted then return true end
                end
                return false
            end
            d["C_QuestLine.RequestQuestLinesForMap"] = function(mapID)
                if type(mapID) ~= "number" then return end
                _G.C_Timer.After(0,function() fire("QUESTLINE_UPDATE",false) end)
            end
            d["C_QuestInfoSystem.GetQuestClassification"] = function(id,infoID)
                local q = knownQuest(id)
                if infoID and not id then
                    q = nil
                    for _,row in ipairs(S.quests) do if row.questInfoID == infoID then q = row; break end end
                end
                local kind = _G.Enum.QuestClassification
                if not q then
                    for _,row in ipairs(S.quests.questLines or {}) do
                        if row.info.questID == id and row.classification then return row.classification end
                    end
                    return kind.Normal
                end
                if q.classification ~= nil then return q.classification end
                if q.calling then return kind.Calling end
                if q.campaignID and q.campaignID ~= 0 then return kind.Campaign end
                return kind.Normal
            end
        end
        d["C_QuestLog.IsQuestDisabledForSession"] = function(id) return (S.quests.disabled or {})[id] == true end
        d["C_QuestLog.IsQuestCalling"] = function(id) local q = knownQuest(id); return q ~= nil and q.calling == true end
        d["C_QuestLog.UnitIsRelatedToActiveQuest"] = function(unit)
            for _, q in ipairs(S.quests) do
                if not q.header and q.relatedUnits and q.relatedUnits[unit] then return true end
            end
            return false
        end
        d["C_QuestLog.GetQuestLogMajorFactionReputationRewards"] = function(id)
            local q = knownQuest(id)
            return copy(q and q.reputationRewards or {})
        end
        d["C_QuestLog.GetQuestRewardCurrencies"] = function(id)
            local q = knownQuest(id)
            return copy(q and q.rewardCurrencies or {})
        end
        d["C_QuestInfoSystem.GetQuestRewardCurrencies"] = d["C_QuestLog.GetQuestRewardCurrencies"]
        d["C_QuestLog.GetQuestRewardCurrencyInfo"] = function(id, i, choice)
            local q = knownQuest(id)
            local rows = q and q[choice and "choiceCurrencies" or "rewardCurrencies"]
            return rows and copy(rows[i])
        end
        d.GetQuestLogChoiceInfoLootType = function(i)
            local q = rewardQuest()
            local choice = q and q.choices and q.choices[i]
            if choice then return type(choice) == "table" and choice.lootType or 0 end
        end
        d.HaveQuestData = function(id) return id ~= nil and knownQuest(id) ~= nil end
        d.HaveQuestRewardData = function(id)
            local q = knownQuest(id)
            return q ~= nil and q.rewardData ~= false
        end
        d["C_QuestLog.ShouldShowQuestRewards"] = function(id)
            local q = knownQuest(id)
            return q ~= nil and q.rewardData ~= false and q.showRewards ~= false
        end
        d["C_QuestInfoSystem.GetQuestRewardSpells"] = function(id)
            local q = knownQuest(id)
            if q and q.rewardSpells then return copy(q.rewardSpells) end
        end
        -- QuestInfoSystemDocumentation and QuestRewardsDocumentation. QuestInfo.lua
        -- appends spellID to the returned record, so each read needs a separate copy.
        d["C_QuestInfoSystem.GetQuestRewardSpellInfo"] = function(id, spellID)
            local q = knownQuest(id)
            return copy(q and q.rewardSpellInfo and q.rewardSpellInfo[spellID])
        end
        d["C_QuestInfoSystem.HasQuestRewardSpells"] = function(id)
            local q = knownQuest(id)
            return q ~= nil and q.rewardSpells ~= nil and #q.rewardSpells > 0
        end
        d["C_QuestInfoSystem.HasQuestRewardCurrencies"] = function(id)
            local q = knownQuest(id)
            return q ~= nil and q.rewardCurrencies ~= nil and #q.rewardCurrencies > 0
        end
        d["C_QuestInfoSystem.GetQuestHasShortExpirationWarning"] = function(id)
            local q = knownQuest(id)
            return q ~= nil and q.hasShortExpirationWarning == true
        end
        d["C_QuestInfoSystem.GetQuestShouldToastCompletion"] = function(id)
            local q = knownQuest(id)
            return q ~= nil and q.shouldToastCompletion == true
        end
        if client == "forever" then
            d.GetRewardArtifactXP = function() return artifactXP(current()) end
            d.GetRewardSkillPoints = function() return skillPoints(current()) end
            d.GetSuggestedGroupSize = function() return (current() or {}).suggestedGroup or 0 end
            d["C_QuestOffer.GetHideRequiredItems"] = function() return (current() or {}).hideRequiredItems == true end
            d["C_QuestOffer.GetQuestOfferMajorFactionReputationRewards"] = function()
                local rows = (current() or {}).reputationRewards
                if rows and #rows > 0 then return copy(rows) end
            end
            d["C_QuestOffer.GetQuestRequiredCurrencyInfo"] = function(i)
                local rows = (current() or {}).requiredCurrencies or {}
                if type(rows[i]) == "table" then return copy(rows[i]) end
            end
            d["C_QuestOffer.GetQuestRewardCurrencyInfo"] = function(kind, i)
                local field = ({ choice = "choiceCurrencies", reward = "rewardCurrencies" })[kind]
                local rows = (current() or {})[field]
                if rows then return copy(rows[i]) end
            end
            d["C_QuestInfoSystem.GetQuestLogRewardFavor"] = function(id, clamp)
                local q = knownQuest(id)
                local amount = q and q.rewardFavor or 0
                if clamp and q and q.rewardFavorRemaining then return math.min(amount, q.rewardFavorRemaining) end
                return amount
            end
        end
        d.IsCurrentQuestFailed = function() local q = questTextEntry(); return q ~= nil and q.failed == true end
        d.IsActiveQuestTrivial = function(i) local q = listOf("active")[i]; return q ~= nil and q.trivial == true end
        d.GetTitleText = function() local q = current(); return q and q.title end
        d.GetProgressText = function() local q = current(); return q and q.progressText end
        d.GetQuestText = function() local q = current(); return q and q.description end
        d.GetObjectiveText = function() local q = current(); return q and q.objectiveText or "" end
        d.GetRewardHonor = function() local q = current(); return q and q.rewardHonor or 0 end
        d.GetRewardTitle = function() local q = current(); if q and q.rewardTitle then return q.rewardTitle end end
        d.GetRewardMoney = function() local q = current(); return q and q.rewardMoney or 0 end
        d.GetProgressText = function() local q = current(); return q and q.progressText end
        d.GetRewardText = function() local q = current(); return q and q.rewardText end
        d.GetRewardXP = function() local q = current(); return q and q.rewardXP or 0 end
        d.GetQuestMoneyToGet = function() local q = current(); return q and q.requiredMoney or 0 end
        d.GetNumQuestCurrencies = function() local q = current(); return q and #(q.requiredCurrencies or {}) or 0 end
        d.QuestIsFromAdventureMap = function() local q = current(); return q ~= nil and q.adventure == true end
        d.QuestIsFromAreaTrigger = function() local q = current(); return q ~= nil and q.fromAreaTrigger == true end
        d.QuestGetAutoAccept = function() local q = current(); return q ~= nil and q.autoAccept == true end
        d.QuestIsDaily = function() local q = current(); return q ~= nil and (q.daily == true or q.frequency == _G.Enum.QuestFrequency.Daily) end
        d.QuestIsWeekly = function() local q = current(); return q ~= nil and (q.weekly == true or q.frequency == _G.Enum.QuestFrequency.Weekly) end
        d.CloseQuest = function()
            if current() then S.questgiver.current = nil; fire("QUEST_FINISHED") end
        end
        d.DeclineQuest = d.CloseQuest
        d.GetQuestLogQuestText = function(index)
            local q = questTextEntry(index)
            if q then return q.description, q.objectiveText end
        end
        d.GetQuestLogCompletionText = function(index)
            local q = questTextEntry(index)
            return q and q.completionText
        end
        d.GetQuestLogRequiredMoney = function() local q = questTextEntry(); return q and q.requiredMoney or 0 end
        d.GetQuestLogPushable = function() local q = questTextEntry(); return q and q.pushable == true end
        d.GetQuestLogRewardMoney = function(id) local q = rewardQuest(id); return q and q.rewardMoney or 0 end
        -- type "choice", "reward" or "required"; wiki: API GetQuestItemInfo: name, texture, numItems, quality, isUsable, itemID
        local function rewardList(q, kind) return q and ({ choice = q.choices, reward = q.rewards, required = q.required })[tostring(kind)] or {} end
        if client == "forever" then
            d.GetQuestItemInfoLootType = function(kind, i)
                local row = rewardList(current(), kind)[i]
                if row then return type(row) == "table" and row.lootType or 0 end
            end
        end
        local function rewardItem(q, kind, i)
            local x = rewardList(q, kind)[tonumber(i) or 0]
            return x and itemOf(x)
        end
        function tipSource.SetQuestItem(kind, i) return itemTip(rewardItem(current(), kind, i)) end
        function tipSource.SetQuestCurrency(kind, i)
            local q = current()
            local list = q and q[kind == "choice" and "choiceCurrencies" or "rewardCurrencies"]
            local row = list and list[i]
            if row then return tipSource.title(row) or tipSource.SetCurrencyTokenByID(row.currencyID) end
        end
        tipSource.SetQuestLogItem = function(kind, i, id) return itemTip(rewardItem(rewardQuest(id), kind, i)) end
        tipSource.SetQuestLogCurrency = function(kind, i, id)
            local q = rewardQuest(id)
            local list = q and q[kind == "choice" and "choiceCurrencies" or "rewardCurrencies"]
            local row = list and list[i]
            if row then return tipSource.title(row) or tipSource.SetCurrencyTokenByID(row.currencyID) end
        end
        d.GetNumQuestItems = function() return #rewardList(current(), "required") end
        d.GetNumQuestRewards = function() return #rewardList(current(), "reward") end
        d.IsQuestItemHidden = function(i)
            local item = rewardList(current(), "required")[i]
            return type(item) == "table" and item.hidden == true
        end
        d.GetQuestItemInfo = function(kind, i) local it = rewardItem(current(), kind, i); if it then return it.name, it.texture, it.count, it.quality, true, it.id end end
        d.GetQuestItemLink = function(kind, i) local it = rewardItem(current(), kind, i); return it and it.link end
        d.GetQuestLogItemLink = function(kind, i, id) local it = rewardItem(rewardQuest(id), kind, i); return it and it.link end
        d.GetNumQuestLogChoices = function(id) return #rewardList(rewardQuest(id), "choice") end
        d.GetNumQuestLogRewards = function(id) return #rewardList(rewardQuest(id), "reward") end
        d.GetQuestLogChoiceInfo = function(i, id)
            local it = rewardItem(rewardQuest(id), "choice", i)
            if it then return it.name, it.texture, it.count, it.quality, it.usable ~= false, it.id end
        end
        d.GetQuestLogRewardInfo = function(i, id)
            local it = rewardItem(rewardQuest(id), "reward", i)
            if it then return it.name, it.texture, it.count, it.quality, it.usable ~= false, it.id, it.itemLevel end
        end
        d.GetQuestLogRewardXP = function(id) local q = rewardQuest(id); return q and q.rewardXP or 0 end
        d.GetQuestProgressBarPercent = function(id) local _, q = byId(id); return q and q.progress or 0 end
        d.SelectQuestLogEntry = function(i) S.quests.selected = questRow(tonumber(i), true); fire("QUEST_LOG_UPDATE") end
        local function setQuestWatch(i, on)
            local q = logEntry(tonumber(i))
            if q and not q.header and (q.watched == true) ~= on then
                q.watched = on
                fire("QUEST_WATCH_LIST_CHANGED", q.id, on)
            end
        end
        d.AddQuestWatch = function(i) setQuestWatch(i, true) end
        d.RemoveQuestWatch = function(i) setQuestWatch(i, false) end
    end
    d.AcceptQuest = function()
        local q = current()
        local g = S.questgiver
        if not q or not g then return end
        for i, x in ipairs(g.available or {}) do if x == q then table.remove(g.available, i); break end end
        local logged = copy(q)
        logged.level, logged.objectives = q.level or level, logged.objectives or {}
        S.quests[#S.quests + 1] = logged
        g.current = nil
        if client == "era" then fire("QUEST_ACCEPTED", #S.quests, q.id) else fire("QUEST_ACCEPTED", q.id) end
        fire("QUEST_LOG_UPDATE"); fire("QUEST_FINISHED")
    end
    d.CompleteQuest = function() local q = current(); if q and q.completable ~= false then fire("QUEST_COMPLETE") end end
    local makeRecipe
    do
        -- Stage the entire payout before touching live slots. Fill existing stacks before using empty slots.
        local function place(changes, spec)
            local item = itemOf(spec)
            local limit = item.maxStack
            local remaining = item.count
            if remaining <= 0 or remaining % 1 ~= 0 or (limit and (limit <= 0 or limit % 1 ~= 0)) then
                error("item count and maxStack must be positive integers", 0)
            end
            local from = S.cursor and S.cursor.from
            for pass = 1, 2 do
                for bag = 0, 4 do
                    local b = bagOf(bag)
                    if b and (b.bagType or 0) == 0 then
                        for slot = 1, b.size do
                            local old = changes[bag] and changes[bag][slot]
                            if old == nil then old = b.slots[slot] end -- false marks a consumed stack
                            local held = from and from.bag == bag and from.slot == slot
                            local merge = old and old.id == item.id and old.link == item.link and not old.locked and not held
                            if (pass == 1 and merge) or (pass == 2 and not old) then
                                local count = old and old.count or 0
                                local cap = (old and old.maxStack) or limit or (old and count or remaining)
                                local add = math.min(remaining, cap - count)
                                if add > 0 then
                                    local nextItem = copy(old or item)
                                    nextItem.count = count + add
                                    changes[bag] = changes[bag] or {}
                                    changes[bag][slot] = nextItem
                                    remaining = remaining - add
                                    if remaining == 0 then return true end
                                end
                            end
                        end
                    end
                end
            end
            return false
        end
        local function commitBags(changes)
            for bag, slots in pairs(changes) do
                for slot, item in pairs(slots) do S.bags[bag].slots[slot] = item or nil end
            end
        end
        local function bagEvents(changes)
            for bag = 0, 4 do if changes[bag] then fire("BAG_UPDATE", bag) end end
            if next(changes) then fire("BAG_UPDATE_DELAYED") end
        end

        -- Both GuildRegistrarFrame.lua variants display copper and submit the guild name.
        local function charterCost()
            if d["C_PlayerInteractionManager.IsValidNPCInteraction"](_G.Enum.PlayerInteractionType.Registrar) then
                return S.interaction.guildCharterCost
            end
        end
        d.GetGuildCharterCost = function() return charterCost() or 0 end
        d.BuyGuildCharter = function(name)
            local cost = charterCost()
            if cost == nil or S.guild or type(name) ~= "string" or not name:find("%S") then return end
            if spendable() < cost or d.GetItemCount(5863) > 0 then return end
            local changes = {}
            if not place(changes, { id = 5863, maxStack = 1, bound = true, guildCharterName = name }) then return end
            commitBags(changes)
            S.money = S.money - cost
            if cost > 0 then fire("PLAYER_MONEY") end
            bagEvents(changes)
        end

        -- MerchantFrame indexes the oldest buyback row first. Recheck its identity after simulated latency.
        local function buyback() return S.merchant and S.merchant.buyback or {} end
        d.GetNumBuybackItems = function() return #buyback() end
        d.ShowBuybackSellCursor = function(i)
            if buyback()[i] and not S.cursorShape and not S.pendingSpell then
                S.cursorShape = "BUY_CURSOR"
            end
        end
        function tipSource.SetBuybackItem(i) local r = buyback()[i]; return tipSource.item(r and r.item) end
        d.GetBuybackItemLink = function(i) local r = buyback()[i]; return r and r.item.link end
        d["C_MerchantFrame.GetBuybackItemID"] = function(i) local r = buyback()[i]; return r and r.item.id end
        d.GetBuybackItemInfo = function(i)
            local r = buyback()[i]
            if not r then return end
            local it = r.item
            if client == "era" then return it.name, it.texture, r.price, it.count, 1, it.isUsable ~= false end
            return it.name, it.texture, r.price, it.count, 1, it.isUsable ~= false, it.bound == true
        end
        d.BuybackItem = function(i)
            local r = buyback()[i]
            if not r then return end
            runOrQueue(function()
                if buyback()[i] ~= r or spendable() < r.price then return end
                local changes = {}
                if not place(changes, r.item) then return end
                commitBags(changes)
                table.remove(buyback(), i)
                S.money = S.money - r.price
                fire("PLAYER_MONEY")
                bagEvents(changes)
                fire("MERCHANT_UPDATE")
            end)
        end

        -- Reserve reagents and finished items in the same transaction, including any slots freed by this batch.
        function makeRecipe(r, n, event)
            n = n or 1
            if not r or not r.item or r.header or r.learned == false or (r.readyAt and r.readyAt > now())
                or type(n) ~= "number" or n < 1 or n % 1 ~= 0 or (r.available and r.available < n) then return end
            local changes, required = {}, {}
            for _, g in ipairs(r.reagents or {}) do
                local id, qty = g.id or g[1], g.count or g[2] or 1
                if not id or qty <= 0 or qty % 1 ~= 0 then return end
                required[id] = (required[id] or 0) + qty * n
            end
            for bag = 0, 4 do
                local b = bagOf(bag)
                for slot = 1, b and b.size or 0 do
                    local it = b.slots[slot]
                    local amount = it and required[it.id]
                    if amount and not it.locked then
                        local used = math.min(amount, it.count)
                        changes[bag] = changes[bag] or {}
                        changes[bag][slot] = false
                        if used < it.count then
                            local leftover = copy(it)
                            leftover.count = it.count - used
                            changes[bag][slot] = leftover
                        end
                        required[it.id] = amount > used and amount - used or nil
                    end
                end
            end
            if next(required) then return end
            local product = itemOf(r.item)
            product.count = (r.minMade or product.count) * n
            if not place(changes, product) then return end
            commitBags(changes)
            if r.available then r.available = r.available - n end
            bagEvents(changes)
            if event then fire(event) end
        end

        -- MailInfoDocumentation and the Classic and Mainline inbox panels. Pending work belongs to this mailbox.
        local function mailCommand(fn)
            local box = S.mail
            if box.open == false then return end
            box.pendingCommands = (box.pendingCommands or 0) + 1
            runOrQueue(function()
                if S.mail ~= box or box.open == false then return end
                box.pendingCommands = box.pendingCommands - 1
                fn()
            end)
        end
        d["C_Mail.IsCommandPending"] = function()
            return (S.mail.pendingCommands or 0) > 0 or (S.mail.draft and S.mail.draft.pending) == true
        end
        d["C_Mail.HasInboxMoney"] = function(i)
            local m = mails()[i]
            return m ~= nil and (m.money or 0) > 0
        end
        d["C_Mail.GetCraftingOrderMailInfo"] = function(i)
            local m = mails()[i]
            return m and copy(m.craftingOrder)
        end
        d["C_Mail.IsCODEnabled"] = function() return S.mail.codEnabled == true end
        d["C_Mail.SetOpeningAll"] = function(enabled)
            if S.mail.open then S.mail.openingAll = enabled == true end
        end
        local function canCheck()
            if not S.mail.open then return false, 0 end
            local wait = math.max(0, (S.mail.nextCheck or 0) - now())
            return wait == 0 and not S.mail.checking, wait
        end
        d["C_Mail.CanCheckInbox"] = canCheck
        d.CheckInbox = function()
            if not canCheck() then return end
            S.mail.checking = true
            S.mail.nextCheck = now() + (S.mail.checkInterval or 0)
            mailCommand(function()
                S.mail.checking = nil
                fire("MAIL_INBOX_UPDATE")
            end)
        end
        local function unlockSendItem(v)
            if not v or not v.lockedItem then return end
            v.lockedItem = nil
            fire("MAIL_UNLOCK_SEND_ITEMS")
        end
        d.CloseMail = function()
            local box = S.mail
            if not box.open then return end
            box.open, box.checking, box.pendingCommands = false, nil, nil
            box.sendShowing = false
            unlockSendItem(box.draft)
            if box.openingAll then box.openingAll = false; fire("MAIL_OPEN_ALL_CANCELED") end
            fire("MAIL_CLOSED")
        end
        d.InboxItemCanDelete = function(i)
            local m = mails()[i]
            return m ~= nil and (m.canDelete == true or (m.canDelete == nil and m.wasReturned == true))
        end
        d.CanComplainInboxItem = function(i)
            local m = mails()[i]
            return m ~= nil and m.canComplain == true
        end
        local function removeMail(i, deleting)
            local m = mails()[i]
            if not m or d.InboxItemCanDelete(i) ~= deleting then return end
            mailCommand(function()
                if mails()[i] ~= m then return end
                table.remove(S.mail, i)
                fire("MAIL_INBOX_UPDATE")
                fire("MAIL_SUCCESS")
            end)
        end
        d.DeleteInboxItem = function(i) removeMail(i, true) end
        d.ReturnInboxItem = function(i) removeMail(i, false) end

        -- Recheck the source after simulated latency. Commit before calling any addon handler.
        local function claim(i, slot, all)
            local m = mails()[i]
            if not m or (all and (m.isGM or (m.cod or 0) > 0)) then return end
            local item = slot and m.items and m.items[slot]
            if slot and not item then return end
            if not slot and not all and (m.money or 0) == 0 then return end
            mailCommand(function()
                if mails()[i] ~= m then return end
                local changes, delta = {}, m.money or 0
                if all then
                    local slots = {}
                    for n, x in pairs(m.items or {}) do if x then slots[#slots + 1] = n end end
                    if #slots == 0 and delta == 0 then return end
                    table.sort(slots)
                    for _, n in ipairs(slots) do
                        if not place(changes, m.items[n]) then fire("MAIL_FAILED", itemOf(m.items[n]).id); return end
                    end
                    m.items, m.money = {}, 0
                    commitBags(changes)
                elseif slot then
                    if m.items[slot] ~= item then return end
                    delta = -(m.cod or 0)
                    if S.money + delta < 0 or not place(changes, item) then fire("MAIL_FAILED", itemOf(item).id); return end
                    m.items[slot], m.cod = nil, 0
                    commitBags(changes)
                elseif delta > 0 then m.money = 0
                else return end
                m.read = true
                S.money = S.money + delta
                if delta ~= 0 then fire("PLAYER_MONEY") end
                bagEvents(changes)
                fire("MAIL_INBOX_UPDATE")
                if item then fire("MAIL_SUCCESS", itemOf(item).id) else fire("MAIL_SUCCESS") end
            end)
        end
        d.TakeInboxItem = function(i, slot) claim(i, slot or 1) end
        d.TakeInboxMoney = function(i) claim(i) end
        d.AutoLootMailItem = function(i) claim(i, nil, true) end
        d.HasInboxItem = function(i, slot)
            local m = mails()[i]
            return m ~= nil and m.items ~= nil and m.items[slot or 1] ~= nil
        end
        d.GetInboxText = function(i)
            local m = mails()[i]
            if not m then return nil end
            m.read = true
            if client == "era" then return m.text, m.stationeryID1, m.stationeryID2, m.takeable == true, m.invoice ~= nil end
            return m.text, m.stationeryID1, m.stationeryID2, m.takeable == true, m.invoice ~= nil, m.consortium == true or m.craftingOrder ~= nil
        end
        d.GetInboxInvoiceInfo = function(i)
            local m = mails()[i]
            local v = m and m.invoice
            if not v then return nil end
            return v.invoiceType, v.itemName, v.playerName, v.bid, v.buyout, v.deposit, v.consignment, v.moneyDelay,
                v.etaHour, v.etaMin, v.count, v.commerceAuction
        end
        -- A draft can start with fixture attachments. Track items moved from bags so clearing returns them.
        local function draft() return S.mail.draft or {} end
        local function attachment(slot) return (draft().items or {})[slot] end
        local function attach(v, slot, cursor, unrefundable)
            local item = cursorSource(cursor, true)
            if not item then return end
            if unrefundable then item.purchase = nil end
            v.items, v.bagAttachments = v.items or {}, v.bagAttachments or {}
            v.items[slot], v.bagAttachments[slot], S.mail.draft = item, true, v
            setCursor(nil)
            bagEvents({ [cursor.from.bag] = true })
        end
        d.SetSendMailShowing = function(showing) S.mail.sendShowing = showing == true and S.mail.open == true end
        d.ClickSendMailItemButton = function(slot, clear)
            local v, cursor = draft(), S.cursor
            if not S.mail.sendShowing or v.pending or v.lockedItem then return end
            if slot == nil then
                if clear then return end
                for i = 1, 12 do
                    if not attachment(i) then slot = i; break end
                end
            end
            if type(slot) ~= "number" or slot < 1 or slot > 12 or slot % 1 ~= 0 then return end
            local current = attachment(slot)
            if clear then
                if not current then return end
                local changes = {}
                if not place(changes, current) then return end
                v.items[slot] = nil
                if v.bagAttachments then v.bagAttachments[slot] = nil end
                commitBags(changes)
                bagEvents(changes)
            else
                local from = cursor and cursor.from
                if current or not cursor or cursor.type ~= "item" or not from or not from.bag
                    or from.bag < 0 or from.bag > 4 then return end
                local source = cursorSource(cursor, false)
                if not source or source.locked or source.bound then return end
                if _G.C_Item.CanBeRefunded({ bagID = from.bag, slotIndex = from.slot }) then
                    v.lockedItem, S.mail.draft = { slot = slot, cursor = cursor, source = source }, v
                    fire("MAIL_LOCK_SEND_ITEMS", slot, source.link)
                    return
                end
                attach(v, slot, cursor)
            end
            fire("MAIL_SEND_INFO_UPDATE")
        end
        d.RespondMailLockSendItem = function(slot, accepted)
            local v = draft()
            local pending = v.lockedItem
            if not pending or pending.slot ~= slot or type(accepted) ~= "boolean" then return end
            if accepted and S.cursor == pending.cursor and cursorSource(pending.cursor, false) == pending.source
                and not pending.source.locked and not pending.source.bound then
                attach(v, slot, pending.cursor, true)
                fire("MAIL_SEND_INFO_UPDATE")
            end
            unlockSendItem(v)
        end
        d.HasSendMailItem = function(slot) return attachment(slot) ~= nil end
        d.GetSendMailItem = function(slot)
            local it = itemOf(attachment(slot))
            if it then return it.name, it.id, it.texture, it.count, it.quality end
        end
        function tipSource.SetSendMailItem(slot) return tipSource.item(attachment(slot)) end
        d.GetSendMailItemLink = function(slot) local it = itemOf(attachment(slot)); return it and it.link end
        d.GetSendMailMoney = function() return draft().money or 0 end
        d.GetSendMailCOD = function() return draft().cod or 0 end
        d.GetSendMailPrice = function() return draft().price end
        local function sendAmountsChanged(money, cod)
            local moneyChanged = money ~= d.GetSendMailMoney()
            local codChanged = cod ~= d.GetSendMailCOD()
            if moneyChanged then fire("SEND_MAIL_MONEY_CHANGED") end
            if codChanged then fire("SEND_MAIL_COD_CHANGED") end
        end
        local function amount(key, other, n)
            if type(n) ~= "number" or n < 0 or n % 1 ~= 0 then return end
            local v = draft()
            if v.pending then return end
            local money, cod = v.money or 0, v.cod or 0
            v[key] = n
            if n > 0 then v[other] = 0 end
            S.mail.draft = v
            sendAmountsChanged(money, cod)
        end
        d.SetSendMailMoney = function(n) amount("money", "cod", n) end
        d.SetSendMailCOD = function(n) amount("cod", "money", n) end
        d.ClearSendMail = function()
            local v = S.mail.draft
            if not v then return end
            local changes = {}
            for slot = 1, 12 do
                if v.bagAttachments and v.bagAttachments[slot] and not place(changes, v.items[slot]) then return end
            end
            S.mail.draft = nil
            unlockSendItem(v)
            commitBags(changes)
            bagEvents(changes)
            sendAmountsChanged(v.money or 0, v.cod or 0)
            if next(changes) then fire("MAIL_SEND_INFO_UPDATE") end
        end
        d.SendMail = function(recipient, subject, body, replyID)
            local v = draft()
            if v.pending or v.lockedItem then return end
            if type(recipient) ~= "string" or recipient == "" or not v.price then fire("MAIL_FAILED"); return end
            v.pending = true
            runOrQueue(function()
                if S.mail.draft ~= v then return end
                v.pending = nil
                local cost = v.price + (v.money or 0)
                if cost > S.money or v.rejected then fire("MAIL_FAILED"); return end
                S.money, S.mail.draft = S.money - cost, nil
                v.recipient, v.subject, v.body, v.replyID = recipient, subject, body, replyID
                v.bagAttachments = nil
                S.mail.sent = S.mail.sent or {}
                S.mail.sent[#S.mail.sent + 1] = v
                sendAmountsChanged(v.money or 0, v.cod or 0)
                if cost > 0 then fire("PLAYER_MONEY") end
                fire("MAIL_SEND_SUCCESS")
            end)
        end
        local function turnIn(q, g, choice)
            if g ~= S.questgiver or g.current ~= q then return end
            local changes = {}
            for _, reward in ipairs(q.rewards or {}) do
                if not place(changes, reward) then fire("UI_ERROR_MESSAGE", 0, "Inventory is full."); return end
            end
            if choice and not place(changes, choice) then fire("UI_ERROR_MESSAGE", 0, "Inventory is full."); return end

            local player = S.player
            local start, cap = player.level or level, player.maxLevel or 60
            local earned = start < cap and (q.rewardXP or 0) or 0
            local money = q.rewardMoney or 0
            local lvl, xp = start, (player.xp or 0) + earned
            while earned > 0 and lvl < cap do
                local cost = (lvl == start and player.xpMax) or XP_MEASURED[lvl] or lvl * 1000
                if cost <= 0 or xp < cost then break end
                xp, lvl = xp - cost, lvl + 1
            end
            if earned > 0 then player.xp = lvl == cap and 0 or xp end
            if lvl ~= start then player.level, player.xpMax = lvl, nil end
            if money > 0 then S.money = (S.money or 0) + money end
            commitBags(changes)
            for i, x in ipairs(g.active or {}) do if x == q then table.remove(g.active, i); break end end
            local idx = byId(q.id)
            if idx then removeQuest(idx) end
            S.quests.completed = S.quests.completed or {}
            if q.id then S.quests.completed[q.id] = true end
            if q.daily or (q.frequency and q.frequency == _G.Enum.QuestFrequency.Daily) then
                S.quests.dailyCompleted = d.GetDailyQuestsCompleted() + 1
            end
            g.current = nil

            if money > 0 then fire("PLAYER_MONEY") end
            bagEvents(changes)
            for l = start + 1, lvl do
                if client == "era" then fire("PLAYER_LEVEL_CHANGED", l - 1, l)
                else fire("PLAYER_LEVEL_CHANGED", l - 1, l, true) end
                fire("PLAYER_LEVEL_UP", l, 0, 0, 0, 0, 0, 0, 0, 0, 0)
                fire("UNIT_LEVEL", "player")
            end
            if earned > 0 then fire("PLAYER_XP_UPDATE", "player") end
            fire("QUEST_TURNED_IN", q.id, earned, money)
            fire("QUEST_FINISHED")
            fire("QUEST_LOG_UPDATE")
        end
        d.GetQuestReward = function(choice)
            local q, g = current(), S.questgiver
            if not q or q.completable == false then return end
            for _, offered in ipairs(g.available or {}) do if offered == q then return end end
            local item
            if q.choices and #q.choices > 0 then
                item = q.choices[tonumber(choice)]
                if not item then return end
            end
            runOrQueue(function() turnIn(q, g, item) end)
        end
        -- GameDialogDefs.lua passes back the slot. A replacement loot window
        -- must receive its own prompt before a confirmation can take the item.
        local function loot(slot, confirm)
            local x = lootAt(slot)
            if not x or x.locked or x.currency then return end
            if confirm then
                if not x.pendingBind then return end
                x.pendingBind = nil
            elseif x.bindConfirm then
                if not x.pendingBind then x.pendingBind = true; fire("LOOT_BIND_CONFIRM", slot) end
                return
            end
            local changes = {}
            if x.money then S.money = S.money + x.money
            elseif not place(changes, x) then fire("UI_ERROR_MESSAGE", 0, "Inventory is full."); return
            else commitBags(changes) end
            S.loot[slot] = { looted = true }
            if x.money then fire("PLAYER_MONEY") else bagEvents(changes) end
            fire("LOOT_SLOT_CLEARED", slot)
        end
        d.LootSlot = function(slot) loot(slot, false) end
        d.ConfirmLootSlot = function(slot) loot(slot, true) end
        -- The Forever LootFrame footer offers this action as Loot All.
        d["C_LootFrame.TryAutoLoot"] = function()
            local window = lootSlots()
            for slot = 1, #window do
                if S.loot ~= window then break end
                loot(slot, false)
            end
        end
    end
    d.CloseLoot = function() if S.loot ~= nil then S.loot = nil; fire("LOOT_CLOSED") end end
    d.GetLootSlotType = function(slot)
        local x = lootAt(slot)
        if not x then return 0 end
        return x.money and 2 or x.currency and 3 or 1
    end
    d.IsFishingLoot = function() return lootSlots().fishing == true end
    d.GetLootSourceInfo = function(slot) local x = lootAt(slot); if x and x.sources then return unpack(x.sources) end end
    d.GetMasterLootCandidate = function(slot, i)
        local x = lootAt(slot)
        local r = x and x.candidates and x.candidates[i]
        if r then return r.name, r.class, r.className end
    end
    d.GiveMasterLoot = function(slot, i)
        local x = lootAt(slot)
        local r = x and x.candidates and x.candidates[i]
        if not r or x.locked or r.eligible == false then return end
        if r.player then return d.LootSlot(slot) end
        S.loot[slot] = { looted = true, recipient = r.name }
        fire("LOOT_SLOT_CLEARED", slot)
    end
    d.GetLootThreshold = function() return S.player.lootThreshold or 2 end
    d.SetLootThreshold = function(n)
        if type(n) == "number" and n % 1 == 0 and n >= 2 and n <= 6 and n ~= d.GetLootThreshold() then
            S.player.lootThreshold = n
            fire("PARTY_LOOT_METHOD_CHANGED")
        end
    end
    d.GetActiveLootRollIDs = function()
        local ids = {}
        for id in pairs(S.lootRolls or {}) do if type(id) == "number" then ids[#ids + 1] = id end end
        table.sort(ids)
        return ids
    end
    local function roll(id) return S.lootRolls and S.lootRolls[tonumber(id) or 0] end
    d.GetLootRollItemInfo = function(id)
        local r = roll(id)
        if not r then return nil end
        local it = itemOf(r.item)
        return it.texture, it.name, it.count, it.quality, r.bop and true or false, r.canNeed ~= false, r.canGreed ~= false, r.canDisenchant and true or false
    end
    function tipSource.SetLootRollItem(id) local r = roll(id); return tipSource.item(r and r.item) end
    d.GetLootRollItemLink = function(id) local r = roll(id); return r and itemOf(r.item).link end
    d.GetLootRollTimeLeft = function(id) local r = roll(id); return r and r.timeLeft or 0 end
    d["C_Loot.IsLegacyLootModeEnabled"] = function() return S.player.legacyLoot == true end
    -- GroupLootFrame requests a roll without assigning the item. The fixture
    -- supplies the server's roll ID and timer, independent of the loot slot.
    d.DoMasterLootRoll = function(slot)
        local x = lootAt(slot)
        local r = x and x.masterRoll
        if not r or not r.rollID or x.locked or roll(r.rollID) then return end
        S.lootRolls = S.lootRolls or {}
        local active = copy(r)
        active.item = copy(x)
        S.lootRolls[r.rollID] = active
        fire("START_LOOT_ROLL", r.rollID, r.timeLeft or 0)
    end
    d.ConfirmLootRoll = function(id, kind)
        local r = roll(id)
        if not r or kind == nil or r.pendingChoice ~= kind then return end
        r.choice = kind
        S.lootRolls[tonumber(id)] = nil
        fire("CANCEL_LOOT_ROLL", id)
    end
    d.RollOnLoot = function(id, kind)
        local r = roll(id)
        if not r or r.pendingChoice ~= nil then return end
        if kind == 1 and r.canNeed == false or kind == 2 and r.canGreed == false or kind == 3 and not r.canDisenchant then return end
        r.pendingChoice = kind
        if kind ~= 0 and r.confirmReason then fire("CONFIRM_LOOT_ROLL", id, kind, r.confirmReason)
        else d.ConfirmLootRoll(id, kind) end
    end
    -- SlashCommands.lua supplies numeric strings. A fixture can pin the result.
    d.RandomRoll = function(low, high)
        low, high = tonumber(low), tonumber(high)
        if not low or not high or low > high or low % 1 ~= 0 or high % 1 ~= 0 then return end
        local result = S.player.randomRoll
        if type(result) ~= "number" or result < low or result > high or result % 1 ~= 0 then result = math.random(low, high) end
        S.player.lastRoll = { min = low, max = high, result = result }
        local format = rawget(_G, "RANDOM_ROLL_RESULT") or "%s rolls %d (%d-%d)"
        fire("CHAT_MSG_SYSTEM", chatPayload(client, format:format(d.UnitName("player"), result, low, high)))
    end

    -- ===== crafts and trade skills (the craft area has the shape of tradeskill) =====
    local function crafts()
        local craft = S.craft
        local rows = craft and craft.recipes or {}
        if client ~= "era" or not craft or not craft.hasHeaders then return rows end
        local visible, hidden = {}, false
        for _, row in ipairs(rows) do
            if row.header then hidden = row.expanded == false end
            if row.header or not hidden then visible[#visible + 1] = row end
        end
        return visible
    end
    if client == "era" then
        d.GetCraftName = function() return S.craft and S.craft.name end
        local function expand(i, expanded)
            local craft = S.craft
            if not craft then return end
            local rows, changed = crafts(), false
            for n, row in ipairs(rows) do
                if row.header and (i == 0 or i == n) and (row.expanded ~= false) ~= expanded then
                    row.expanded = expanded
                    changed = true
                end
            end
            if changed then
                if type(craft.selected) == "number" then craft.selected = rows[craft.selected] end
                fire("CRAFT_UPDATE")
            end
        end
        d.CollapseCraftSkillLine = function(i) expand(i, false) end
        d.ExpandCraftSkillLine = function(i) expand(i, true) end
    end
    function tipSource.SetCraftSpell(i) return tipSource.title(crafts()[i]) end
    tipSource.SetCraftItem = function(index, reagent)
        local r = crafts()[index]
        if r and not r.header then
            if reagent then return itemTip(itemOf(r.reagents and r.reagents[reagent])) end
            return itemTip(itemOf(r.item))
        end
    end
    d.GetNumCrafts = function() return #crafts() end
    d.GetCraftDisplaySkillLine = function()
        local craft = S.craft
        if client == "era" and craft and craft.name then return craft.name, craft.rank or 0, craft.max or 0 end
        return craft and craft.name
    end
    d.GetCraftInfo = function(i)
        local r = crafts()[tonumber(i) or 0]
        if r then
            local expanded = r.expanded or (client == "era" and r.header and r.expanded == nil)
            return r.name, r.subName or "", r.header and "header" or (r.difficulty or "optimal"), r.available or 0, expanded and true or false, 0, r.requiredLevel or 0
        end
    end
    -- Blizzard_CraftUI uses an index for selection and seconds remaining for cooldowns.
    d.GetCraftButtonToken = function() return S.craft and S.craft.buttonToken end
    d.GetCraftSlots = function() return unpack(S.craft and S.craft.slots or {}) end
    d.SelectCraft = function(i)
        local r = crafts()[i]
        if r and not r.header then S.craft.selected = client == "era" and r or i end
    end
    d.GetCraftSelectionIndex = function()
        local selected = S.craft and S.craft.selected
        if type(selected) ~= "table" then return selected or 0 end
        for i, row in ipairs(crafts()) do if row == selected then return i end end
        return 0
    end
    d.GetCraftIcon = function(i) local r = crafts()[i]; return r and (r.icon or (r.item and itemOf(r.item).texture)) end
    d.GetCraftRecipeLink = function(i) local r = crafts()[i]; return r and r.recipeLink end
    d.GetCraftDescription = function(i) local r = crafts()[i]; return r and r.description end
    d.GetCraftNumMade = function(i)
        local r = crafts()[i]
        if r and not r.header then return r.minMade or 1, r.maxMade or r.minMade or 1 end
    end
    d.GetCraftSpellFocus = function(i) local r = crafts()[i]; if r and r.tools then return unpack(r.tools) end end
    d.GetCraftCooldown = function(i)
        local r = crafts()[i]
        if r and r.readyAt and r.readyAt > now() then return r.readyAt - now() end
    end
    d.DoCraft = function(i) makeRecipe(crafts()[i], 1, "CRAFT_UPDATE") end
    d.DoTradeSkill = function(i, n)
        if not S.tradeskill.linked and S.tradeskill.learned ~= false then makeRecipe(recipes()[i], n, "TRADE_SKILL_UPDATE") end
    end
    d.CloseCraft = function() if S.craft then S.craft = nil; fire("CRAFT_CLOSE") end end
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
    do
        d.GetFirstTradeSkill = function()
            for i, r in ipairs(recipes()) do if not r.header then return i end end
            return 0
        end
        d.SelectTradeSkill = function(i)
            local r = recipes()[i]
            if r and not r.header then S.tradeskill.selected = r end
        end
        d.GetTradeSkillSelectionIndex = function()
            for i, r in ipairs(recipes()) do if r == S.tradeskill.selected then return i end end
            return 0
        end
        local function expand(i, on)
            for n, r in ipairs(recipes()) do if r.header and (i == 0 or n == i) then r.expanded = on end end
            fire("TRADE_SKILL_UPDATE")
        end
        d.ExpandTradeSkillSubClass = function(i) expand(i, true) end
        d.CollapseTradeSkillSubClass = function(i) expand(i, false) end
        local function filters(kind, names, key)
            d["GetTradeSkill" .. kind .. "Filter"] = function(i)
                local filter = S.tradeskill[key]
                return ((not filter and i == 0) or (filter and filter[i])) and 1 or 0
            end
            d["SetTradeSkill" .. kind .. "Filter"] = function(i, on, exclusive)
                local t = S.tradeskill
                if i == 0 then t[key] = nil
                elseif (t[names] or {})[i] then
                    if exclusive == 1 or exclusive == true then t[key] = {} end
                    local f = t[key] or {}
                    f[i] = (on == 1 or on == true) or nil
                    t[key] = next(f) and f or nil
                else return end
                fire("TRADE_SKILL_FILTER_UPDATE")
            end
        end
        filters("SubClass", "subClasses", "subFilter")
        filters("InvSlot", "invSlots", "slotFilter")
        if client == "era" then
            local function changed() fire("TRADE_SKILL_FILTER_UPDATE") end
            d.GetTradeSkillItemNameFilter = function() return S.tradeskill.nameFilter or "" end
            d.SetTradeSkillItemNameFilter = function(name) S.tradeskill.nameFilter = name; changed() end
            d.GetTradeSkillItemLevelFilter = function() return S.tradeskill.minLevel or 0, S.tradeskill.maxLevel or 0 end
            d.SetTradeSkillItemLevelFilter = function(lo, hi)
                S.tradeskill.minLevel, S.tradeskill.maxLevel = tonumber(lo) or 0, tonumber(hi) or 0
                changed()
            end
            for suffix, key in pairs({ Makeable = "makeable", SkillUps = "skillUp" }) do
                d["GetOnlyShow" .. suffix] = function() return S.tradeskill[key] == true end
                d["TradeSkillOnlyShow" .. suffix] = function(on) S.tradeskill[key] = on == true or on == 1; changed() end
            end
        end
        d.GetTradeSkillSubClasses = function() return unpack(S.tradeskill.subClasses or {}) end
        d.GetTradeSkillInvSlots = function() return unpack(S.tradeskill.invSlots or {}) end
        d.GetTradeSkillIcon = function(i)
            local r = recipes()[i]
            return r and (r.icon or (r.item and itemOf(r.item).texture))
        end
        d.GetTradeSkillNumMade = function(i)
            local r = recipes()[i]
            if r and not r.header then return r.minMade or 1, r.maxMade or r.minMade or 1 end
        end
        d.GetTradeSkillTools = function(i) local r = recipes()[i]; if r and r.tools then return unpack(r.tools) end end
        d.GetTradeSkillCooldown = function(i)
            local r = recipes()[i]
            if r and r.readyAt and r.readyAt > now() then return r.readyAt - now() end
        end
        d.GetTradeSkillDescription = function(i) local r = recipes()[i]; return r and r.description end
        d.GetTradeSkillRecipeLink = function(i) local r = recipes()[i]; return r and r.recipeLink end
        d.GetTradeSkillListLink = function() return S.tradeskill.listLink end
        d.GetTradeskillRepeatCount = function() return S.tradeskill.repeatCount or 1 end
        d.IsTradeSkillLinked = function() return S.tradeskill.linked == true end

        local function profession(id)
            if S.tradeskill.skillLine == id then return S.tradeskill end
            for _, p in pairs(S.professions) do if p.skillLine == id then return p end end
        end
        d["C_TradeSkillUI.GetTradeSkillDisplayName"] = function(id) local p = profession(id); return p and p.name end
        d["C_TradeSkillUI.GetTradeSkillTexture"] = function(id) local p = profession(id); return p and p.icon end
        local function recipe(id)
            for _, r in ipairs(S.tradeskill.recipes or {}) do if r.recipeID and r.recipeID == id then return r end end
        end
        local function ids(key)
            local out = {}
            for _, r in ipairs(S.tradeskill.recipes or {}) do
                if r.recipeID and (not key or r[key]) then out[#out + 1] = r.recipeID end
            end
            return out
        end
        -- TradeSkillUIDocumentation and TradeSkillUITypesDocumentation. Basic item reagents only.
        d["C_TradeSkillUI.GetItemReagentQualityInfo"] = function(item)
            local match = wanted(item)
            for _, rows in ipairs({ S.tradeskill.recipes or {}, crafts() }) do
                for _, r in ipairs(rows) do
                    for i, g in ipairs(r.reagents or {}) do if g.qualityInfo and match(reagent(r, i)) then return copy(g.qualityInfo) end end
                end
            end
        end
        d["C_TradeSkillUI.GetRecipeSchematic"] = function(id, recraft)
            local r = recipe(id)
            if not r then return end
            if recraft then return copy(r.recraftSchematic) end
            if r.schematic then return copy(r.schematic) end
            local product = r.item and itemOf(r.item)
            local slots = {}
            for i, g in ipairs(r.reagents or {}) do
                slots[i] = { reagents = { { itemID = g.id or g[1] } }, reagentType = _G.Enum.CraftingReagentType.Basic,
                    quantityRequired = g.count or g[2] or 1, required = true, dataSlotIndex = i, slotIndex = i }
            end
            return { recipeID = id, name = r.name, icon = r.icon or (product and product.texture), outputItemID = product and product.id,
                quantityMin = r.minMade or 1, quantityMax = r.maxMade or r.minMade or 1, recipeType = r.recipeType or _G.Enum.TradeskillRecipeType.Item,
                reagentSlotSchematics = slots, isRecraft = false, hasCraftingOperationInfo = r.operationInfo ~= nil }
        end
        d["C_TradeSkillUI.OpenRecipe"] = function(id)
            local r = recipe(id)
            if r then S.tradeskill.selected = r; fire("TRADE_SKILL_SHOW") end
        end
        d["C_TradeSkillUI.CraftRecipe"] = function(id, n, reagents, level, order, concentration)
            local r = recipe(id)
            if S.tradeskill.linked or S.tradeskill.learned == false or not r or r.learned == false then return end
            if order then
                if r.learned and st.capi.craftOrder then st.capi.craftOrder(order, id, n, reagents, level, concentration) end
                return
            end
            if concentration or (reagents and next(reagents)) then return end
            makeRecipe(r, n)
        end
        d["C_TradeSkillUI.GetAllRecipeIDs"] = function() return ids() end
        d["C_TradeSkillUI.GetRecipeLink"] = function(id) local r = recipe(id); return r and r.recipeLink end
        d["C_TradeSkillUI.GetRecipeInfo"] = function(id)
            local r = recipe(id)
            if not r then return nil end
            local info = copy(r.info or {})
            info.recipeID, info.name, info.icon = id, r.name or info.name, r.icon or info.icon
            info.skillLineAbilityID = r.skillLineAbilityID or info.skillLineAbilityID
            if r.learned ~= nil then info.learned = r.learned end
            if r.favorite ~= nil then info.favorite = r.favorite end
            return info
        end
        d["C_TradeSkillUI.GetTradeSkillLineForRecipe"] = function(id)
            local t = S.tradeskill
            if recipe(id) then return t.skillLine, t.name, t.parentSkillLine end
        end
        d["C_TradeSkillUI.IsRecipeProfessionLearned"] = function(id)
            return recipe(id) ~= nil and S.tradeskill.learned ~= false and not S.tradeskill.linked
        end
        local function tracking(recraft) return recraft and "trackedRecraft" or "tracked" end
        d["C_TradeSkillUI.GetRecipesTracked"] = function(recraft) return ids(tracking(recraft)) end
        d["C_TradeSkillUI.IsRecipeTracked"] = function(id, recraft)
            local r = recipe(id)
            return r ~= nil and r[tracking(recraft)] == true
        end
        d["C_TradeSkillUI.SetRecipeTracked"] = function(id, on, recraft)
            local r, key = recipe(id), tracking(recraft)
            if r and (r[key] == true) ~= on then
                r[key] = on
                fire("TRACKED_RECIPE_UPDATE", id, on)
            end
        end
        -- TradeSkillUIDocumentation, TradeSkillUITypesDocumentation and Blizzard_ProfessionsTemplates.
        -- Queries read complete recipe records even when the current display hides them.
        local function installTrade()
            local function api(name, fn) d["C_TradeSkillUI." .. name] = fn end
            local function t() return S.tradeskill end
            local function rows() return t().recipes or {} end
            local field = recipeField
            local function find(key, id)
                if id == nil then return end
                for _, r in ipairs(rows()) do if field(r, key) == id then return r end end
            end
            local function appendUnique(a, v)
                for _, entry in ipairs(a) do if entry == v then return end end
                a[#a + 1] = v
            end
            local function contains(a, v)
                for _, entry in ipairs(a or {}) do if entry == v then return true end end
                return false
            end
            local function craftable(id)
                local r = recipe(id)
                if not r or field(r, "learned") == false or t().learned == false or t().linked or r.readyAt and r.readyAt > now() then return 0 end
                local need, n = {}, r.available
                if not r.noReagentCost then
                    for _, g in ipairs(r.reagents or {}) do
                        local key = g.id or g[1]
                        if not key then return 0 end
                        need[key] = (need[key] or 0) + (g.count or g[2] or 1)
                    end
                end
                for key, qty in pairs(need) do
                    local have = 0
                    for bag = 0, 4 do
                        for _, item in pairs((bagOf(bag) or {}).slots or {}) do
                            if item.id == key and not item.locked then have = have + item.count end
                        end
                    end
                    if qty <= 0 then return 0 end
                    n = math.min(n or math.huge, math.floor(have / qty))
                end
                return n or 1
            end
            api("GetCraftableCount", craftable)
            api("GetRecipeCooldown", function(id)
                local r = recipe(id)
                if r then return r.readyAt and r.readyAt > now() and r.readyAt - now() or nil, r.isDayCooldown, r.charges, r.maxCharges end
            end)
            api("GetRecipeItemLink", function(id) local r = recipe(id); if r and r.item then return itemOf(r.item).link end end)
            api("GetRecipeInfoForSkillLineAbility", function(id)
                local r = find("skillLineAbilityID", id)
                if r then return d["C_TradeSkillUI.GetRecipeInfo"](r.recipeID) end
            end)
            for name, key in pairs({ GetRecipeSourceText = "sourceText", GetRecipeDescription = "description",
                GetFactionSpecificOutputItem = "factionItemID", GetGatheringOperationInfo = "gatheringInfo",
                GetRecipeQualityItemIDs = "qualityItems", GetQualitiesForRecipe = "qualityIDs" }) do
                api(name, function(id) return copy(field(recipe(id), key)) end)
            end
            api("GetRecipeRequirements", function(id) return copy(field(recipe(id), "requirements") or {}) end)
            api("GetHideUnownedFlags", function(id)
                local r = recipe(id) or {}
                return r.cannotModifyHideUnowned == true, r.alwaysShowUnowned == true
            end)
            api("HasNoReagentCost", function(id) return field(recipe(id), "noReagentCost") == true end)
            api("IsRecipeFirstCraft", function(id) return field(recipe(id), "firstCraft") == true end)
            api("IsRecipeFavorite", function(id) return field(recipe(id), "favorite") == true end)
            api("SetRecipeFavorite", function(id, on)
                local r = recipe(id)
                if r then r.favorite = on; fire("TRADE_SKILL_LIST_UPDATE") end
            end)
            api("HasFavoriteOrderRecipes", function()
                for _, r in ipairs(rows()) do if r.favorite and r.availableForOrders then return true end end
                return false
            end)
            api("GetRecipeItemQualityInfo", function(id, index) return copy((field(recipe(id), "qualityInfo") or {})[index]) end)
            local function crafted(item)
                local match = wanted(item)
                for _, r in ipairs(rows()) do
                    for i, id in ipairs(r.qualityItems or {}) do
                        if match(itemOf(id)) then return copy((r.qualityInfo or {})[i] or { quality = i }) end
                    end
                end
            end
            api("GetItemCraftedQualityInfo", crafted)
            api("GetItemCraftedQualityByItemInfo", function(item) return (crafted(item) or {}).quality end)
            api("GetItemReagentQualityByItemInfo", function(item)
                return (d["C_TradeSkillUI.GetItemReagentQualityInfo"](item) or {}).quality
            end)
            api("GetRecipeQualityReagentLink", function(id, index, quality)
                local g = (field(recipe(id), "reagents") or {})[index]
                local it = g and (g.qualityItems or {})[quality]
                if it then return itemOf(it).link end
            end)
            api("GetRecipeOutputItemData", function(id, inputs, guid, quality, order)
                local r = recipe(id)
                if not r then return end
                local output = (r.orderOutputs or {})[order] or (r.qualityOutputs or {})[quality] or r.output
                if output then return copy(output) end
                local item = itemOf((r.qualityItems or {})[quality] or r.factionItemID or r.item)
                if item then return { icon = item.texture, hyperlink = item.link, itemID = item.id } end
            end)
            api("GetCraftingOperationInfo", function(id, inputs, guid, concentrate)
                local r = recipe(id)
                if r then return copy(concentrate and r.concentratedOperation or r.operationInfo) end
            end)
            api("GetCraftingOperationInfoForOrder", function(id, inputs, order, concentrate)
                local r = recipe(id)
                if r then return copy((concentrate and r.concentratedOrders or r.orderOperations or {})[order]) end
            end)
            api("GetCraftingReagentBonusText", function(id, index) return ((field(recipe(id), "reagents") or {})[index] or {}).bonusText end)
            api("GetReagentDifficultyText", function(index) return (t().reagentDifficulty or {})[index] end)
            api("GetReagentSlotStatus", function(slot, id)
                local reason = (field(recipe(id), "lockedSlots") or {})[slot]
                return reason ~= nil, reason or ""
            end)
            api("GetDependentReagents", function(g) return copy((t().dependencies or {})[g.itemID or g.currencyID] or {}) end)

            -- Filters are exclusion flags in Blizzard_Professions. A search never discards the backing list.
            local function changed() fire("TRADE_SKILL_FILTER_UPDATE") end
            for name, key in pairs({ ShowLearned = "showLearned", ShowUnlearned = "showUnlearned",
                OnlyShowMakeableRecipes = "makeable", OnlyShowFirstCraftRecipes = "firstOnly", OnlyShowSkillUpRecipes = "skillUp" }) do
                api("Set" .. name, function(on) t()[key] = on; changed() end)
                api("Get" .. name, function()
                    if key == "showLearned" or key == "showUnlearned" then return t()[key] ~= false end
                    return t()[key] == true
                end)
            end
            api("SetOnlyShowAvailableForOrders", function(on) t().ordersOnly = on; changed() end)
            api("SetRecipeItemNameFilter", function(text) t().nameFilter = text; changed() end)
            api("GetRecipeItemNameFilter", function() return t().nameFilter or "" end)
            api("SetRecipeItemLevelFilter", function(lo, hi) t().minLevel, t().maxLevel = lo, hi; changed() end)
            api("GetRecipeItemLevelFilter", function() return t().minLevel or 0, t().maxLevel or 0 end)
            api("GetSourceTypeFilter", function() return t().sourceTypeFilter or 0 end)
            api("SetSourceTypeFilter", function(mask) t().sourceTypeFilter = mask; changed() end)
            for name, key in pairs({ InventorySlot = "slotExclusions", RecipeCategory = "categoryExclusions", RecipeSourceType = "sourceExclusions" }) do
                api("Set" .. name .. "Filter", function(i, filtered, exclusive)
                    local x = t()
                    if exclusive or not x[key] then x[key] = {} end
                    x[key][i] = filtered or nil
                    changed()
                end)
                api("Clear" .. name .. "Filter", function() t()[key] = nil; changed() end)
                api("Is" .. name .. "Filtered", function(i) return (t()[key] or {})[i] == true end)
            end
            api("AnyRecipeCategoriesFiltered", function() return next(t().categoryExclusions or {}) ~= nil end)
            api("AreAnyInventorySlotsFiltered", function() return next(t().slotExclusions or {}) ~= nil end)
            api("GetAllFilterableInventorySlotsCount", function() return #(t().invSlots or {}) end)
            api("GetFilterableInventorySlotName", function(i) return (t().invSlots or {})[i] end)
            api("GetAllFilterableInventorySlots", function() return unpack(t().invSlots or {}) end)
            api("GetFilterableInventorySlots", function()
                local out = {}
                for i, name in ipairs(t().invSlots or {}) do if find("invSlot", i) then out[#out + 1] = name end end
                return unpack(out)
            end)
            api("IsAnyRecipeFromSource", function(i) return find("sourceType", i) ~= nil end)
            local function categories(parent)
                local out = {}
                for _, c in ipairs(t().categories or {}) do
                    if c.parentCategoryID == parent then out[#out + 1] = c.categoryID end
                end
                return unpack(out)
            end
            api("GetCategories", function() return categories(nil) end)
            api("GetSubCategories", categories)
            api("GetCategoryInfo", function(id)
                for _, c in ipairs(t().categories or {}) do if c.categoryID == id then return copy(c) end end
            end)
            local function visible(r)
                local s, level, src = t(), field(r, "itemLevel") or 0, field(r, "sourceType")
                if not r.recipeID or s.childSkillLine and field(r, "skillLine") ~= s.childSkillLine then return false end
                if (s.slotExclusions or {})[field(r, "invSlot")] or (s.categoryExclusions or {})[field(r, "categoryID")] or (s.sourceExclusions or {})[src] then return false end
                if src and s.sourceTypeFilter and s.sourceTypeFilter ~= 0 and bit.band(s.sourceTypeFilter, bit.lshift(1, src)) == 0 then return false end
                if s.makeable and craftable(r.recipeID) == 0 or s.firstOnly and not field(r, "firstCraft")
                    or s.skillUp and not field(r, "canSkillUp") or s.ordersOnly and not field(r, "availableForOrders") then return false end
                if field(r, "learned") == false then
                    if s.showUnlearned == false then return false end
                elseif s.showLearned == false then return false end
                if level < (s.minLevel or 0) or (s.maxLevel or 0) > 0 and level > s.maxLevel then return false end
                return (field(r, "name") or ""):lower():find((s.nameFilter or ""):lower(), 1, true)
            end
            api("GetFilteredRecipeIDs", function()
                local out = {}
                for _, r in ipairs(rows()) do if visible(r) then out[#out + 1] = r.recipeID end end
                return out
            end)
            local function lines()
                local out = {}
                for _, p in pairs(S.professions) do if p.skillLine then appendUnique(out, p.skillLine) end end
                if t().skillLine then appendUnique(out, t().skillLine) end
                for _, p in ipairs(t().children or {}) do appendUnique(out, p.skillLine) end
                table.sort(out)
                return out
            end
            local function line(id)
                if id == nil then return end
                for _, p in ipairs(t().children or {}) do if p.skillLine == id then return p end end
                return profession(id)
            end
            local function byProfession(id)
                for _, skill in ipairs(lines()) do
                    local p = line(skill)
                    if p.profession == id then return p end
                end
            end
            local function info(id)
                local p = line(id)
                if not p then return end
                local parent = line(p.parentSkillLine)
                return { profession = p.profession, professionID = id, sourceCounter = p.sourceCounter or 0, professionName = p.name,
                    expansionName = p.expansionName or "", skillLevel = p.rank or 0, maxSkillLevel = p.max or 0, skillModifier = p.modifier or 0,
                    isPrimaryProfession = p.primary == true, parentProfessionID = p.parentSkillLine, parentProfessionName = parent and parent.name }
            end
            local function child() return t().childSkillLine or (t().parentSkillLine and t().skillLine) end
            api("GetAllProfessionTradeSkillLines", lines)
            api("GetBaseProfessionInfo", function() return info(t().parentSkillLine or t().skillLine) end)
            api("GetChildProfessionInfo", function() return info(child()) end)
            api("GetChildProfessionInfos", function()
                local out = {}
                for _, id in ipairs(lines()) do
                    if line(id).parentSkillLine == (t().parentSkillLine or t().skillLine) and line(id).parentSkillLine then out[#out + 1] = info(id) end
                end
                return out
            end)
            api("GetProfessionChildSkillLineID", child)
            api("SetProfessionChildSkillLineID", function(id)
                if not id or id == 0 or line(id) then t().childSkillLine = id ~= 0 and id or nil; changed() end
            end)
            api("GetProfessionInfoBySkillLineID", info)
            local function skill(r) return field(r, "skillLine") or t().skillLine end
            api("GetProfessionInfoByRecipeID", function(id) local r = recipe(id); if r then return info(skill(r)) end end)
            api("GetProfessionNameForSkillLineAbility", function(id)
                local r = find("skillLineAbilityID", id)
                if r then return (line(skill(r)) or {}).name end
            end)
            api("GetProfessionSkillLineID", function(id) return (byProfession(id) or {}).skillLine end)
            api("GetProfessionSlots", function(id) return copy((byProfession(id) or {}).slots or {}) end)
            api("GetProfessionInventorySlots", function()
                local out = {}
                for _, id in ipairs(lines()) do for _, slot in ipairs(line(id).slots or {}) do appendUnique(out, slot) end end
                return out
            end)
            api("GetProfessionByInventorySlot", function(slot)
                for _, id in ipairs(lines()) do local p = line(id); if contains(p.slots, slot) then return p.profession end end
            end)
            api("GetProfessionSpells", function(id, skillID) return copy((line(skillID) or line(id) or {}).spells or {}) end)
            api("GetConcentrationCurrencyID", function(id) return (line(id) or {}).concentrationCurrencyID end)
            api("IsNearProfessionSpellFocus", function(id) return (byProfession(id) or {}).nearFocus == true end)
            api("CanTradeSkillShowCraftingUI", function(id)
                for _, key in ipairs(lines()) do local p = line(key); if p.spellID == id or contains(p.spells, id) then return p.canOpen ~= false end end
                return false
            end)
            api("IsRecipeInBaseSkillLine", function(id)
                local r = recipe(id)
                return r ~= nil and skill(r) == (t().parentSkillLine or t().skillLine)
            end)
            api("IsRecipeInSkillLine", function(id, skillID) local r = recipe(id); return r ~= nil and skill(r) == skillID end)
            api("GetSkillLineForGear", function(item)
                local match = wanted(item)
                for _, id in ipairs(lines()) do for _, n in ipairs(line(id).gear or {}) do if match(itemOf(n)) then return id end end end
            end)
            api("GetProfessionForCursorItem", function()
                local c = S.cursor
                if c and c.type == "item" then return (line(d["C_TradeSkillUI.GetSkillLineForGear"](c.id)) or {}).profession end
            end)
            api("IsTradeSkillLinked", function() return t().linked == true, t().linkedName end)
            api("GetTradeSkillListLink", function() return t().listLink end)
            api("CanTradeSkillListLink", function() return t().listLink ~= nil and not t().linked end)
            for name, key in pairs({ IsGuildTradeSkillsEnabled = "guildEnabled", IsTradeSkillGuild = "guild", IsTradeSkillGuildMember = "guildMember",
                IsNPCCrafting = "npcCrafting", IsRuneforging = "runeforging", IsDataSourceChanging = "changing", IsRecipeSearchInProgress = "searching",
                CheckRespecNPC = "canRespec" }) do api(name, function() return t()[key] == true end) end
            api("IsTradeSkillReady", function() return t().name ~= nil and not t().changing and t().ready ~= false end)
            api("OpenTradeSkill", function(id)
                local p = line(id)
                if not p or p.canOpen == false then return false end
                if p ~= t() then S.tradeskill = copy(p) end
                fire("TRADE_SKILL_SHOW")
                return true
            end)
            api("CloseTradeSkill", function() d.CloseTradeSkill() end)
            api("CancelProfessionRespec", function() t().pendingRespec = nil end)
            api("ConfirmProfessionRespec", function()
                if t().canRespec and t().pendingRespec then t().specialization, t().pendingRespec = t().pendingRespec, nil; fire("TRADE_SKILL_LIST_UPDATE") end
            end)
            api("IsRecipeRepeating", function() return (t().remainingRecasts or 0) > 0 end)
            api("StopRecipeRepeat", function() t().remainingRecasts = 0 end)
            api("GetRemainingRecasts", function() return t().remainingRecasts or 0 end)

            -- Resolve targets through the same slot GUIDs as C_Item. Record specialty requests without inventing a result.
            local function at(loc)
                if not loc then return end
                if loc.equipmentSlotIndex then return S.equipment[loc.equipmentSlotIndex] end
                return slotItem(loc.bagID, loc.slotIndex)
            end
            local function byGUID(guid) return at(_G.C_Item.GetItemLocation(guid)) end
            local function targets(items, guids)
                local out = {}
                local function add(it, loc)
                    if it and contains(items, it.id) and not it.locked then
                        local guid = _G.C_Item.GetItemGUID(loc)
                        out[#out + 1] = guids and guid or { itemID = it.id, itemGUID = guid, hyperlink = it.link, quantity = it.count }
                    end
                end
                for i = 1, 19 do add(S.equipment[i], { equipmentSlotIndex = i }) end
                for b = 0, 4 do for i = 1, (bagOf(b) or {}).size or 0 do add(slotItem(b, i), { bagID = b, slotIndex = i }) end end
                return out
            end
            api("GetCraftingTargetItems", targets)
            api("GetEnchantItems", function(id) return targets(field(recipe(id), "enchantItems"), true) end)
            api("GetRecraftItems", function(id) return targets(field(recipe(id), "recraftItems"), true) end)
            api("GetSalvagableItemIDs", function(id) return copy(field(recipe(id), "salvageItems") or {}) end)
            api("CanStoreEnchantInItem", function(guid) return (byGUID(guid) or {}).canStoreEnchant == true end)
            api("IsEnchantTargetValid", function(id, guid) return contains(targets(field(recipe(id), "enchantItems"), true), guid) end)
            api("DoesRecraftingRecipeAcceptItem", function(loc, id)
                local item = at(loc)
                return item ~= nil and not item.locked and contains(field(recipe(id), "recraftItems"), item.id)
            end)
            api("IsRecraftItemEquipped", function(guid) return (_G.C_Item.GetItemLocation(guid) or {}).equipmentSlotIndex ~= nil end)
            api("GetOriginalCraftRecipeID", function(guid)
                local id = (byGUID(guid) or {}).originalRecipeID
                if id then return id, field(recipe(id), "skillLineAbilityID") end
            end)
            api("IsOriginalCraftRecipeLearned", function(guid) return field(recipe((byGUID(guid) or {}).originalRecipeID), "learned") == true end)
            api("GetItemSlotModifications", function(guid) return copy((byGUID(guid) or {}).slotMods or {}) end)
            api("GetItemSlotModificationsForOrder", function(id) return copy((t().orderSlotMods or {})[id] or {}) end)
            api("GetRecraftRemovalWarnings", function(guid) return copy((byGUID(guid) or {}).warnings or {}) end)
            api("RecraftLimitCategoryValid", function(g) return not contains(t().invalidReagents, g.itemID) end)
            api("IsRecraftReagentValid", function(guid, g) return contains((byGUID(guid) or {}).validReagents, g.itemID) end)
            local function request(id, key, loc, n, inputs, concentration)
                local r, it = recipe(id), at(loc)
                if not it or it.locked or not r or field(r, "learned") == false or t().linked or t().learned == false
                    or not contains(r[key], it.id) or n <= 0 or n % 1 ~= 0 then return false end
                t().request = { recipeID = id, kind = key, itemGUID = _G.C_Item.GetItemGUID(loc), count = n, reagents = copy(inputs), concentration = concentration }
                return true
            end
            api("CraftEnchant", function(id, n, inputs, loc, concentration) request(id, "enchantItems", loc, n or 1, inputs, concentration) end)
            api("CraftSalvage", function(id, n, loc, inputs, concentration) request(id, "salvageItems", loc, n or 1, inputs, concentration) end)
            local function recraft(guid, inputs, mods, concentration, order)
                local id = (byGUID(guid) or {}).originalRecipeID
                if not id or not request(id, "recraftItems", _G.C_Item.GetItemLocation(guid), 1, inputs, concentration) then return false end
                t().request.removedModifications, t().request.orderID = copy(mods), order
                return true
            end
            api("RecraftRecipe", recraft)
            api("RecraftRecipeForOrder", function(order, guid, inputs, mods, concentration) return recraft(guid, inputs, mods, concentration, order) end)
            local function canDrop()
                local c = S.cursor
                return c ~= nil and c.type == "item" and contains(t().obliterateItems, c.id)
            end
            api("CanObliterateCursorItem", canDrop)
            api("DropPendingObliterateItemFromCursor", function()
                if canDrop() then t().pendingItem, S.cursor = S.cursor, nil end
            end)
            api("GetPendingObliterateItemID", function() return (t().pendingItem or {}).id end)
            api("GetPendingObliterateItemLink", function() return (t().pendingItem or {}).link end)
            api("GetObliterateSpellID", function() return t().obliterateSpellID end)
            api("ClearPendingObliterateItem", function() t().pendingItem = nil end)
            api("CloseObliterumForge", function() t().pendingItem, t().forgeOpen = nil, false end)
            api("ObliterateItem", function()
                if t().pendingItem then t().obliterateRequest, t().pendingItem = t().pendingItem, nil end
            end)
        end
        installTrade()
    end
    d.GetTradeSkillItemLink = function(i) local r = recipes()[tonumber(i) or 0]; return r and r.item and itemOf(r.item).link end
    d.GetTradeSkillReagentItemLink = function(i, n) local it = reagent(recipes()[tonumber(i) or 0], n); return it and it.link end
    d.CloseTradeSkill = function() if S.tradeskill.open or S.tradeskill.name ~= nil or #(S.tradeskill.recipes or {}) > 0 then S.tradeskill = {}; fire("TRADE_SKILL_CLOSE") end end

    -- ===== battlegrounds and arenas (the pvp area: queues, scores, arena opponents) =====
    -- pvp = { queues = { { status = "queued", mapName =, instanceID =, teamSize =, expires = ms } }, scores = { { name =, killingBlows =, ... } }, arena = { { specID =, gender = } } }
    local function queue(i) return S.pvp and S.pvp.queues and S.pvp.queues[tonumber(i) or 0] end
    d.GetBattlefieldStatus = function(i)
        local q = queue(i)
        if not q then return "none" end
        return q.status or "none", q.mapName or "", q.instanceID or 0, q.minLevel or 0, q.maxLevel or 0, q.teamSize or 0, q.registeredMatch and true or false
    end
    -- Classic Minimap passes this value to SecondsToTime. Keep the previous static expires field for existing fixtures.
    d.GetBattlefieldPortExpiration = function(i)
        local q = queue(i)
        if q and q.portSeconds then return math.max(0, math.ceil(q.portSeconds - (now() - S.pvp.snapshotTime))) end
        return q and q.expires or 0
    end
    d.AcceptBattlefieldPort = function(i, accept)
        if accept ~= true and accept ~= 1 and accept ~= false and accept ~= nil and accept ~= 0 then return false end
        local q = queue(i)
        if not q or (q.status ~= "queued" and q.status ~= "confirm") then return false end
        if accept == true or accept == 1 then
            if q.status ~= "confirm" or (q.portSeconds ~= nil and d.GetBattlefieldPortExpiration(i) == 0) then return false end
            q.status, q.portSeconds, q.expires = "active", nil, nil
        else
            S.pvp.queues[tonumber(i)] = nil
        end
        fire("UPDATE_BATTLEFIELD_STATUS", tonumber(i))
        return true
    end
    do
        local filteredScores, filteredSource, factionFilter
        local sortedScores, sortedSource
        local function scores()
            local rows = S.pvp and S.pvp.scores
            if filteredSource == rows and filteredScores then return filteredScores end
            if sortedSource == rows and sortedScores then return sortedScores end
            return rows
        end
        local function score(i)
            local rows = scores()
            return rows and rows[tonumber(i) or 0]
        end
        if client == "era" or client == "forever" then
            -- Vanilla WorldStateFrame and Camelot PVPMatch use the same team IDs, with different All tabs.
            local all = client == "forever" and -1 or nil
            d.SetBattlefieldScoreFaction = function(faction)
                local rows = S.pvp and S.pvp.scores
                if not rows or (faction ~= all and faction ~= 0 and faction ~= 1) then return end
                filteredSource, filteredScores, factionFilter = rows, nil, faction
                if faction ~= all then
                    filteredScores = {}
                    for _, row in ipairs(sortedSource == rows and sortedScores or rows) do
                        if (row.faction or 0) == faction then filteredScores[#filteredScores + 1] = row end
                    end
                end
                if client == "era" then fire("UPDATE_BATTLEFIELD_SCORE") end
            end
        end
        if client == "forever" then
            local columns = {
                honorLevel = "honorLevel", name = "name", kills = "killingBlows", hk = "honorableKills",
                deaths = "deaths", damage = "damageDone", healing = "healingDone", mmrPre = "prematchMMR",
                bgratingPre = "rating", bgratingChange = "ratingChange",
            }
            d.SortBattlefieldScoreData = function(key)
                local rows = S.pvp and S.pvp.scores
                if not rows or type(key) ~= "string" then return end
                local field = columns[key]
                local statIndex = tonumber(key:match("^stat(%d+)$"))
                if not field and not statIndex and key ~= "bgratingPost" then return end
                local order = {}
                for i, row in ipairs(rows) do
                    local value = row[field]
                    if statIndex then
                        local stat = row.stats and row.stats[statIndex]
                        value = stat and stat.pvpStatValue
                    elseif key == "bgratingPost" then
                        value = (row.rating or 0) + (row.ratingChange or 0)
                    end
                    order[i] = { row = row, index = i, value = key == "name" and (value or ""):lower() or value or 0 }
                end
                table.sort(order, function(a, b)
                    if a.value == b.value then return a.index < b.index end
                    if key == "name" then return a.value < b.value end
                    return a.value > b.value
                end)
                sortedSource, sortedScores = rows, {}
                for i, entry in ipairs(order) do sortedScores[i] = entry.row end
                if filteredSource == rows then d.SetBattlefieldScoreFaction(factionFilter) end
                fire("UPDATE_BATTLEFIELD_SCORE")
            end
        end
        d.GetNumBattlefieldScores = function() local rows = scores(); return rows and #rows or 0 end
        d.RequestBattlefieldScoreData = function() fire("UPDATE_BATTLEFIELD_SCORE") end
        d.GetBattlefieldScore = function(i)
            local s = score(i)
            if s then return s.name, s.killingBlows or 0, s.honorableKills or 0, s.deaths or 0, s.honorGained or 0, s.faction or 0, s.rank or 0, s.race, s.class, s.classToken, s.damageDone or 0, s.healingDone or 0 end
            return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
        end
        d.GetBattlefieldStatData = function(i, col)
            local row = score(i)
            local stat = row and row.stats and row.stats[col]
            return stat and stat.pvpStatValue
        end
        d["C_PvP.GetScoreInfo"] = function(i) return copy(score(i)) end
    end
    d.GetNumArenaOpponentSpecs = function() return S.pvp and S.pvp.arena and #S.pvp.arena or 0 end
    d.GetArenaOpponentSpec = function(i) local a = S.pvp and S.pvp.arena and S.pvp.arena[tonumber(i) or 0]; if a then return a.specID, a.gender or 2 end end

    -- BattlefieldFrame and PvpInfoDocumentation: the list of battlegrounds is distinct from occupied queue slots.
    do
        local function catalog() return S.pvp and S.pvp.battlegrounds or {} end
        local function battlemaster()
            return catalog()[S.pvp and S.pvp.battlemasterIndex] or {}
        end
        d.GetNumBattlefields = function() return #(battlemaster().instances or {}) end
        d.GetBattlefieldInstanceInfo = function(i) return (battlemaster().instances or {})[i] end
        d.CanJoinBattlefieldAsGroup = function() return battlemaster().groupsAllowed == true end
        d.GetNumBattlegroundTypes = function() return #catalog() end
        d["C_PvP.GetBattlegroundInfo"] = function(i) return copy(catalog()[i]) end
        d.GetBattlegroundInfo = function(i)
            local r = catalog()[i]
            if r then return r.name, r.canEnter == true, r.isHoliday == true, r.isRandom == true, r.battlegroundID, r.mapDescription,
                r.mapID, r.maxPlayers, r.gameType, r.icon, r.shortDescription, r.longDescription, r.hasControllingHoliday == true end
        end
        d.GetMaxBattlefieldID = function()
            local limit = S.pvp and S.pvp.queueLimit or _G.MAX_BATTLEFIELD_QUEUES or 0
            for i in pairs(S.pvp and S.pvp.queues or {}) do if type(i) == "number" and i > limit then limit = i end end
            return limit
        end
        d.IsInActiveWorldPVP = function(unit)
            local r = unitRec(unit or "player")
            return r ~= nil and r.worldPVP == true
        end
        -- Classic HonorFrame_Shared and PVPFrameBase. Forever uses slot 12 for rounds instead of the team size.
        local function honor() return S.pvp and S.pvp.honor or {} end
        d.GetPVPThisWeekStats = function()
            local r = honor().thisWeek
            if r then return r.honorableKills, r.contribution end
        end
        d.GetPVPLastWeekStats = function()
            local r = honor().lastWeek
            if r then return r.honorableKills, r.dishonorableKills, r.contribution, r.rank end
        end
        d.GetPVPYesterdayStats = function()
            local r = honor().yesterday
            if r then return r.honorableKills, r.dishonorableKills, r.contribution end
        end
        d.GetPVPSessionStats = function()
            local r = honor().session
            if r then return r.honorableKills, r.dishonorableKills end
        end
        d.GetPVPLifetimeStats = function()
            local r = honor().lifetime
            if r then return r.honorableKills, r.dishonorableKills, r.highestRank end
        end
        d.GetPVPRankInfo = function(rank, faction)
            local r = (honor().ranks or {})[rank]
            if r then return (r.names and r.names[faction]) or r.name, r.number end
        end
        local function inspect() return S.pvp and S.pvp.inspect end
        -- Vanilla InspectHonorFrame and Camelot InspectPVPFrame read different honor tuples.
        d.GetInspectHonorData = function()
            local r = inspect()
            if not r then
                if client ~= "era" then return 0, 0, 0, 0, 0, 0 end -- Preserve the unconfigured typed default.
                return
            end
            local session, yesterday, lifetime = r.session or {}, r.yesterday or {}, r.lifetime or {}
            if client == "era" then
                local thisWeek, lastWeek = r.thisWeek or {}, r.lastWeek or {}
                return session.honorableKills, session.dishonorableKills, yesterday.honorableKills, yesterday.contribution,
                    thisWeek.honorableKills, thisWeek.contribution, lastWeek.honorableKills, lastWeek.contribution,
                    lastWeek.standing, lifetime.honorableKills, lifetime.dishonorableKills, lifetime.highestRank
            end
            return session.honorableKills, session.contribution, yesterday.honorableKills, yesterday.contribution,
                lifetime.honorableKills, lifetime.highestRank, r.honorLevel, r.honorCurrent, r.honorNextLevel
        end
        if client == "era" then
            -- Vanilla's honor tab requests a separate update before showing the inspect fixture.
            d.HasInspectHonorData = function()
                local r, request = inspect(), S.inspectRequest
                return r ~= nil and request ~= nil and request.honor == r
                    and d.UnitGUID(S.inspecting) == request.guid
            end
            d.RequestInspectHonorData = function()
                local r, request, unit = inspect(), S.inspectRequest, S.inspecting
                if not r or not request or not request.guid or request.honor == r or request.pendingHonor == r then return end
                request.pendingHonor = r
                _G.C_Timer.After(0, function()
                    if request.pendingHonor == r then request.pendingHonor = nil end
                    if S.inspectRequest == request and inspect() == r and d.CanInspect(unit) and d.UnitGUID(unit) == request.guid then
                        request.honor = r
                        fire("INSPECT_HONOR_UPDATE")
                    end
                end)
            end
            d.HonorSystemEnabled = function() return honor().enabled ~= false end
            d.GetPVPRankProgress = function() return honor().progress end
            d.GetInspectPVPRankProgress = function() local r = inspect(); return r and r.progress end
        end
        d["C_PvP.GetHonorRewardInfo"] = function(level) return copy((honor().rewards or {})[level]) end
        d.GetPersonalRatedInfo = function(bracket)
            local cfg = S.pvp or {}
            local r = (cfg.ratings or {})[bracket]
            if not r and cfg.match and cfg.match.bracket == bracket then r = cfg.match.personalRatedInfo end
            if not r then return end
            if client == "era" then
                return r.personalRating, r.bestSeasonRating, r.bestWeeklyRating, r.seasonPlayed, r.seasonWon, r.weeklyPlayed, r.weeklyWon,
                    r.lastWeeksBestRating, r.hasWonBracketToday, r.tier, r.ranking, r.teamSize
            end
            return r.personalRating, r.bestSeasonRating, r.bestWeeklyRating, r.seasonPlayed, r.seasonWon, r.weeklyPlayed, r.weeklyWon,
                r.lastWeeksBestRating, r.hasWonBracketToday, r.tier, r.ranking, r.roundsSeasonPlayed, r.roundsSeasonWon, r.roundsWeeklyPlayed, r.roundsWeeklyWon
        end
    end

    local function newDuration(start, total, mod)
        local u = rawget(_G, "C_DurationUtil")
        local mk = type(u) == "table" and u.CreateDuration
        if type(mk) ~= "function" then return nil end
        local o = mk()
        if start and total and total > 0 then o:SetTimeFromStart(start, total, mod or 1) end
        return o
    end
    -- PvpInfoDocumentation.lua and PVPMatchUtil.lua. Match timestamps use seconds. Queue and flag timers use ms.
    do
        local function elapsedMS() return math.floor((now() - S.pvp.snapshotTime) * 1000 + 0.5) end
        d.GetBattlefieldTimeWaited = function(i)
            local q = queue(i)
            if not q then return 0 end
            return (q.waitedMS or 0) + (q.status == "queued" and (elapsedMS() - (q.joinedMS or 0)) or 0)
        end
        d.GetPVPTimer = function()
            if S.pvp and S.pvp.timerMS then return math.max(0, S.pvp.timerMS - elapsedMS()) end
            return 0
        end
        d.IsPVPTimerRunning = function() return d.GetPVPTimer() > 0 end
        d["C_PvP.GetArenaCrowdControlInfo"] = function(unit)
            local i = type(unit) == "string" and tonumber(unit:match("^arena(%d+)$"))
            local a = i and S.pvp and S.pvp.arena and S.pvp.arena[i]
            local cc = a and a.crowdControl
            if cc then
                if client == "era" then return cc.spellID, cc.itemID, cc.startTime, cc.duration end
                return cc.spellID, cc.startTime, cc.duration
            end
        end
        -- UnitDocumentation supplies the item ID only on Era.
        d["C_PvP.RequestCrowdControlSpell"] = function(unit)
            local spell, item = d["C_PvP.GetArenaCrowdControlInfo"](unit)
            if not spell then return end
            if client == "era" then fire("ARENA_CROWD_CONTROL_SPELL_UPDATE", unit, spell, item or 0)
            else fire("ARENA_CROWD_CONTROL_SPELL_UPDATE", unit, spell) end
        end
        local states = _G.Enum.PvPMatchState
        local function match()
            local m = S.pvp and S.pvp.match
            if m and m.state ~= states.Inactive then return m end
        end
        local function active() local m = match(); return m ~= nil and m.state ~= states.Complete end
        local function complete() local m = match(); return m ~= nil and m.state == states.Complete end
        -- GroupMembersDataProvider's report menu submits a roster unit. Keep the request
        -- in the fixture without simulating the server's AFK verdict.
        d.ReportPlayerIsPVPAFK = function(unit)
            local m = match()
            local battleground = m and m.kind == "battleground" or S.instance and S.instance.type == "pvp"
            if not battleground and (client ~= "forever" or not d.IsInActiveWorldPVP()) then return end
            local member = entryOf(unit)
            if not member or member.isPlayer then return end
            S.pvp = S.pvp or { snapshotTime = now() }
            local pvp = S.pvp
            pvp.afkReports = pvp.afkReports or {}
            table.insert(pvp.afkReports, member.rec.guid)
        end
        if client == "forever" then
            -- Camelot/PVPRankFrame polls the current season and hides an unknown or expired countdown.
            d.GetCurrentArenaSeason = function() return S.pvp and S.pvp.season or 0 end
            d["C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd"] = function()
                local pvp = S.pvp
                if not pvp or not pvp.seasonSecondsLeft then return 0 end
                return math.max(0, math.ceil(pvp.seasonSecondsLeft - (now() - pvp.snapshotTime)))
            end
        end
        local function arena()
            local m = match()
            if m then return m.kind == "arena" or m.kind == "soloShuffle" end
            return S.instance ~= nil and S.instance.type == "arena"
        end
        local function rated() local m = match(); return m ~= nil and m.rated == true and not m.brawl end
        d["C_PvP.GetActiveMatchState"] = function() local m = match(); return m and m.state or states.Inactive end
        d["C_PvP.IsMatchComplete"] = complete
        d["C_PvP.IsMatchActive"] = active
        d["C_PvP.IsActiveBattlefield"] = function()
            if match() then return true end
            for _, q in pairs(S.pvp and S.pvp.queues or {}) do if q.status == "active" then return true end end
            return false
        end
        d["C_PvP.GetActiveMatchDuration"] = function()
            local m = match()
            if not m then return 0 end
            local extra = m.state == states.Engaged and math.floor(now() - S.pvp.snapshotTime) or 0
            return (m.duration or 0) + extra
        end
        d["C_PvP.GetActiveMatchWinner"] = function() if complete() then return match().winner end end
        d["C_PvP.IsArena"] = arena
        d["C_PvP.IsMatchConsideredArena"] = arena
        d["C_PvP.IsRatedMap"] = rated
        d["C_PvP.IsRatedBattleground"] = function() return rated() and not arena() end
        d["C_PvP.IsMatchFactional"] = function() local m = match(); return m ~= nil and m.factional == true end
        d["C_PvP.DoesMatchOutcomeAffectRating"] = function() return rated() and match().affectsRating ~= false end
        d["C_PvP.IsInRatedMatchWithDeserterPenalty"] = function() return active() and rated() and match().deserterPenalty == true end
        d["C_PvP.CanSurrenderArena"] = function() return active() and arena() and match().canSurrender == true end
        -- WorldStateFrame and PVPMatchResults convert the instance timers from milliseconds.
        d.GetBattlefieldWinner = d["C_PvP.GetActiveMatchWinner"]
        d.GetBattlefieldInstanceRunTime = function() return d["C_PvP.GetActiveMatchDuration"]() * 1000 end
        d.GetBattlefieldInstanceExpiration = function()
            local m = match()
            return m and m.expiresMS and math.max(0, m.expiresMS - elapsedMS()) or 0
        end
        d.IsWargame = function() return (match() or S.instance or {}).wargame == true end
        d["C_Commentator.GetDampeningPercent"] = function() return (match() or {}).dampeningPercent or 0 end
        d.IsArenaSkirmish = function()
            local m = match()
            if m then return m.kind == "arena" and not rated() and m.skirmish == true end
            return S.instance ~= nil and S.instance.skirmish == true
        end
        d.IsActiveBattlefieldArena = function()
            if match() then return arena(), rated() end
            return arena(), nil
        end
        d.SurrenderArena = function()
            local m = match()
            if not d["C_PvP.CanSurrenderArena"]() or m.kind ~= "arena" or (m.faction ~= 0 and m.faction ~= 1) then return end
            m.duration, m.winner, m.state = d["C_PvP.GetActiveMatchDuration"](), 1 - m.faction, states.Complete
            fire("PVP_MATCH_STATE_CHANGED")
            fire("PVP_MATCH_COMPLETE", m.winner, m.duration)
        end
        d.RequeueSkirmish = function()
            if not complete() or not d.IsArenaSkirmish() or match().requeued then return end
            local m = match()
            local slot = 1
            while queue(slot) and queue(slot).status ~= "none" do slot = slot + 1 end
            if S.pvp.queueLimit and slot > S.pvp.queueLimit then return end
            S.pvp.queues = S.pvp.queues or {}
            S.pvp.queues[slot] = { status = "queued", teamSize = m.teamSize, mapName = m.mapName, joinedMS = elapsedMS() }
            m.requeued = true
            fire("UPDATE_BATTLEFIELD_STATUS", slot)
        end
        d.LeaveBattlefield = function()
            local cfg, m = S.pvp, match()
            if not cfg then return end
            local removed = {}
            for i, q in pairs(cfg.queues or {}) do if q.status == "active" then removed[#removed + 1] = i end end
            if not m and #removed == 0 then return end
            table.sort(removed)
            for _, i in ipairs(removed) do cfg.queues[i] = nil end
            cfg.match, cfg.scores, cfg.arena = nil, nil, nil
            if S.instance and (S.instance.type == "arena" or S.instance.type == "pvp") then S.instance = nil end
            if m and st.surface.namespaces.C_PvP and st.surface.namespaces.C_PvP.GetActiveMatchState then
                fire("PVP_MATCH_STATE_CHANGED")
                fire("PVP_MATCH_INACTIVE")
            end
            for _, i in ipairs(removed) do fire("UPDATE_BATTLEFIELD_STATUS", i) end
            fire("UPDATE_BATTLEFIELD_SCORE")
        end
        d["C_PvP.IsInBrawl"] = function() local m = match(); return m ~= nil and m.brawl ~= nil end
        d["C_PvP.GetActiveBrawlInfo"] = function() local m = match(); return m and copy(m.brawl) end
        for kind, suffix in pairs({ soloRBG = "SoloRBG", soloShuffle = "SoloShuffle" }) do
            local function solo() local m = match(); return m ~= nil and m.kind == kind end
            d["C_PvP.Is" .. suffix] = solo
            d["C_PvP.IsRated" .. suffix] = function() return solo() and rated() end
            d["C_PvP.IsBrawl" .. suffix] = function() return solo() and match().brawl ~= nil end
        end
        d.GetBattlefieldArenaFaction = function() local m = match(); return m and m.faction end
        d["C_PvP.GetTeamInfo"] = function(i) local m = match(); return m and m.teams and copy(m.teams[i]) end
        d["C_PvP.GetMatchPVPStatColumns"] = function() local m = match(); return copy(m and m.columns or {}) end
        d["C_PvP.GetCustomVictoryStatID"] = function() local m = match(); return m and m.victoryStatID end
        d["C_PvP.GetPVPActiveMatchPersonalRatedInfo"] = function() if rated() then return copy(match().personalRatedInfo) end end
        d["C_PvP.GetPostMatchCurrencyRewards"] = function() return copy(complete() and match().currencyRewards or {}) end
        d["C_PvP.GetPostMatchItemRewards"] = function() return copy(complete() and match().itemRewards or {}) end
        d["C_PvP.GetScoreInfoByPlayerGuid"] = function(guid)
            for _, row in ipairs(S.pvp and S.pvp.scores or {}) do
                if guid and row.guid == guid then return copy(row) end
            end
            return nil
        end

        -- PvpInfoDocumentation, BattlefieldFrame, Blizzard_PVPUI and QueueStatusFrame.
        -- Catalog, lock list, live queues and active matches have independent indices.
        local function installBattlefields()
            local function p() return S.pvp or {} end
            local function api(k, fn) d["C_PvP." .. k] = fn end
            local function zone() return st.capi.get().zonePvP or {} end
            local function rows(key) return p()[key] or {} end
            local function battlegrounds() return rows("battlegrounds") end
            local function bg() return not arena() and (match() ~= nil or S.instance ~= nil and S.instance.type == "pvp") end
            local function pvpMap() return arena() or bg() or zone().pvpMap == true end
            api("IsBattleground", bg)
            api("IsPVPMap", pvpMap)
            api("IsSubZonePVPPOI", function() return zone().subZonePOI == true end)
            api("IsRatedArena", function() return rated() and arena() end)
            api("GetActiveMatchBracket", function() return (match() or {}).bracket end)
            api("HasMatchStarted", function() local m = match(); return m ~= nil and m.state >= states.Engaged end)
            api("IsActiveMatchRegistered", function() return (match() or {}).registered == true end)
            api("CanDisplayDeaths", function() return match() ~= nil and match().displayDeaths ~= false end)
            api("CanDisplayHonorableKills", function() return bg() and (match() or {}).displayHonorableKills ~= false end)
            api("GetPVPActiveRatedMatchDeserterPenalty", function() if rated() then return copy(match().deserterPenalty) end end)
            api("GetMatchPVPStatColumn", function(id)
                for _, col in ipairs((match() or {}).columns or {}) do if col.pvpStatID == id then return copy(col) end end
            end)
            d.GetNumBattlefieldStats = function() return #((match() or {}).columns or {}) end
            d.GetBattlefieldStatInfo = function(i)
                local col = ((match() or {}).columns or {})[i]
                if col then return col.name, col.icon, col.tooltip end
            end
            d.GetBattlefieldTeamInfo = function(i)
                local t = ((match() or {}).teams or {})[i]
                if t then return t.name, t.rating, t.ratingNew, t.ratingMMR, t.size end
            end
            d.IsBattlefieldArena = arena
            d.IsRatedBattleground = d["C_PvP.IsRatedBattleground"]
            d.InActiveBattlefield = d["C_PvP.IsActiveBattlefield"]
            api("GetArenaCrowdControlDuration", function(token)
                local i = type(token) == "string" and tonumber(token:match("^arena(%d+)$"))
                local cc = (rows("arena")[i] or {}).crowdControl
                if cc then return newDuration((cc.startTime or 0) / 1000, (cc.duration or 0) / 1000) end
            end)
            local function mapRows(field, map)
                return rows(field)[map or (match() or {}).mapID or (S.location or {}).mapID] or {}
            end
            api("GetBattlefieldVehicles", function(map) return copy(mapRows("vehicles", map)) end)
            api("GetBattlefieldVehicleInfo", function(i, map) return copy(mapRows("vehicles", map)[i]) end)
            d.GetNumBattlefieldVehicles = function() return #mapRows("vehicles") end
            d.GetNumBattlefieldFlagPositions = function() return #mapRows("flags") end
            d.GetBattlefieldFlagPosition = function(i, map)
                local flag = mapRows("flags", map)[i]
                if flag then return flag.x, flag.y, flag.texture end
            end
            api("GetBattlefieldFlagPosition", d.GetBattlefieldFlagPosition)
            api("GetWorldPVPAreaInfo", function(i) return copy(rows("worldAreas")[i]) end)
            api("GetWorldPvPWaitTime", function(i) return (rows("worldAreas")[i] or {}).wait end)
            api("GetOutdoorPvPWaitTime", function(map) return rows("outdoorWait")[map] end)
            d.GetWorldPVPQueueStatus = function(i)
                local q = rows("worldQueues")[i]
                if q then return q.status, q.mapName, q.queueID, q.expireTime, q.averageWaitTime, q.queuedTime, q.suspended end
                return "none"
            end
            d.GetWorldPVPQueueMapName = function(isEntry)
                return rows("worldQueueNames")[isEntry and "entry" or "queue"]
            end
            d.GetPVPDesired = function()
                if S.player.pvpDesired ~= nil then return S.player.pvpDesired end
                return S.player.pvp == true
            end
            d.SetPVP = function(on)
                on = on == true
                S.player.pvpDesired = on
                if not on and (d.IsPVPTimerRunning() or pvpMap()) then return end
                if (S.player.pvp == true) ~= on then
                    S.player.pvp = on
                    fire("UNIT_FLAGS", "player")
                    if client == "forever" then fire("PLAYER_PVP_FLAG_CHANGED", on) end
                end
            end
            d.TogglePVP = function() d.SetPVP(not d.GetPVPDesired()) end
            api("SetPVP", d.SetPVP)
            api("TogglePVP", d.TogglePVP)
            api("IsWarModeFeatureEnabled", function() return st.capi.get().zonePvP ~= nil and zone().featureEnabled ~= false end)
            api("GetWarModeRewardBonusDefault", function() return zone().defaultBonus or 0 end)
            local function setWarMode(on)
                local c = st.capi.get()
                if on == c.warMode or zone().featureEnabled == false or not zone()[on and "canEnable" or "canDisable"] then return end
                c.warMode = on
                fire("PLAYER_FLAGS_CHANGED", "player")
            end
            api("SetWarModeDesired", setWarMode)
            api("ToggleWarMode", function() setWarMode(not st.capi.get().warMode) end)

            local function config()
                S.pvp = S.pvp or { snapshotTime = now() }
                return S.pvp
            end
            api("SetSelectedBattlefieldByIndex", function(i) config().selectedIndex = i end)
            api("GetSelectedBattlefieldIndex", function() return p().selectedIndex or 0 end)
            api("SetLocklistMap", function(id)
                local locks = rows("locklist")
                if #locks >= 2 then return end
                for _, map in ipairs(locks) do if map == id then return end end
                locks[#locks + 1] = id
                config().locklist = locks
            end)
            api("ClearLocklistMap", function(id)
                local locks = rows("locklist")
                for i, map in ipairs(locks) do if map == id then table.remove(locks, i); return end end
            end)
            api("GetLocklistMap", function(i) return rows("locklist")[i] end)
            api("GetLocklistMapName", function(i)
                local id = rows("locklist")[i]
                for _, b in ipairs(battlegrounds()) do if id and b.mapID == id then return b.name end end
            end)
            local function join(kind, id, r, group, instance)
                if not r or r.canQueue == false or r.canEnter == false or group and r.groupsAllowed == false then return end
                if not r.canQueue and not r.canEnter then return end
                local queues = rows("queues")
                for _, q in pairs(queues) do
                    if q.status ~= "none" and q.kind == kind and q.queueID == id then return end
                end
                local slot = 1
                while queue(slot) and queue(slot).status ~= "none" do slot = slot + 1 end
                if slot > (p().queueLimit or _G.MAX_BATTLEFIELD_QUEUES or 3) then return end
                queues[slot] = { status = "queued", kind = kind, queueID = id, mapName = r.name, instanceID = (r.instances or {})[instance],
                    joinAsGroup = group, minLevel = r.minLevel, maxLevel = r.maxLevel, joinedMS = elapsedMS(), teamSize = r.teamSize,
                    estimatedWaitMS = r.estimatedWaitMS, assignedSpecID = r.assignedSpecID }
                config().queues = queues
                fire("UPDATE_BATTLEFIELD_STATUS", slot)
            end
            api("JoinBattlefield", function(id, group, instance)
                for _, r in ipairs(battlegrounds()) do if r.battlegroundID == id then join("bg", id, r, group, instance); return end end
            end)
            d.GetBattlefieldEstimatedWaitTime = function(i) return (queue(i) or {}).estimatedWaitMS or 0 end
            api("GetAssignedSpecForBattlefieldQueue", function(i) return (queue(i) or {}).assignedSpecID end)
            api("GetLevelUpBattlegrounds", function(n)
                local out = {}
                for _, r in ipairs(battlegrounds()) do
                    if r.minLevel == n then out[#out + 1] = { id = r.battlegroundID or r.lfgDungeonID, name = r.name, icon = r.icon, isEpic = r.isEpic == true } end
                end
                return out
            end)
            for kind, field in pairs({ RandomBG = "isRandom", RandomEpicBG = "isEpic", HolidayBG = "isHoliday" }) do
                api("Get" .. kind .. "Info", function()
                    for i, r in ipairs(battlegrounds()) do
                        if r[field] and (kind ~= "RandomBG" or not r.isEpic) then
                            return { canQueue = r.canEnter == true, bgID = r.battlegroundID, bgIndex = i, name = r.name,
                                minLevel = r.minLevel or 0, maxLevel = r.maxLevel or 0, hasRandomWinToday = r.hasRandomWinToday == true }
                        end
                    end
                    return { canQueue = false, minLevel = 0, maxLevel = 0, hasRandomWinToday = false }
                end)
            end
            api("GetSkirmishInfo", function(bracket) return copy(rows("skirmishes")[bracket]) end)
            api("GetAvailableBrawlInfo", function() return copy(p().brawl) end)
            api("GetSpecialEventBrawlInfo", function() return copy(p().specialBrawl) end)
            api("JoinBrawl", function(special)
                local b = p()[special and "specialBrawl" or "brawl"]
                if b then join("brawl", b.brawlID, b) end
            end)
            api("JoinRatedBGBlitz", function() if p().ratedAllowed then join("blitz", 1, p().blitz) end end)
            api("AreTrainingGroundsEnabled", function() return p().trainingEnabled == true end)
            api("CanPlayerUseTrainingGroundsUI", function() return p().trainingEnabled == true, p().trainingReason end)
            api("CanPlayerUseRatedPVPUI", function() return p().ratedAllowed == true, p().ratedReason end)
            api("GetTrainingGrounds", function()
                local out = {}
                for _, b in ipairs(battlegrounds()) do if b.isTrainingGround then out[#out + 1] = copy(b) end end
                return out
            end)
            local function training(id)
                for _, b in ipairs(battlegrounds()) do if b.isTrainingGround and b.lfgDungeonID == id then return b end end
            end
            api("JoinTrainingGround", function(id) if p().trainingEnabled then join("training", id, training(id)) end end)
            for _, suffix in ipairs({ "Arena", "BG" }) do
                api("IsTrainingGrounds" .. suffix, function(id)
                    local b = training(id)
                    return b ~= nil and (b.isArena == true) == (suffix == "Arena")
                end)
                api("JoinRandomTrainingGround" .. suffix, function()
                    if p().trainingEnabled then join("random", suffix, rows("randomTraining")[suffix]) end
                end)
            end

            -- Reward tables are supplied by the fixture, including optional loss and shortage rewards.
            local function reward(r)
                r = r or {}
                return r.honor or 0, r.experience or 0, copy(r.itemRewards), copy(r.currencyRewards), copy(r.roleShortageBonus)
            end
            for _, mode in ipairs({ "RandomBG", "RandomBGLoss", "HolidayBG", "HolidayBGLoss", "RandomEpicBG", "RatedBG",
                "ArenaSkirmish", "RatedSoloRBG", "RatedSoloShuffle", "RandomTrainingGroundArena", "RandomTrainingGroundBG" }) do
                local key = mode:sub(1, 1):lower() .. mode:sub(2)
                api("Get" .. mode .. "Rewards", function() return reward(rows("rewards")[key]) end)
                if mode == "ArenaSkirmish" or mode:find("TrainingGround") then
                    api("Has" .. mode .. "WinToday", function() return (rows("rewards")[key] or {}).wonToday == true end)
                end
            end
            api("GetArenaRewards", function(size) return reward((rows("rewards").arena or {})[size]) end)
            api("GetBrawlRewards", function(kind)
                local r = (rows("rewards").brawl or {})[kind] or {}
                local honor, xp, items, currency, bonus = reward(r)
                return honor, xp, items, currency, bonus, r.wonToday == true
            end)
            api("IsBattlegroundEnlistmentBonusActive", function() return p().bgBonus == true, p().brawlBonus == true end)
            for _, mode in ipairs({ "RatedSoloShuffle", "RatedSoloRBG", "BrawlSoloRBG" }) do
                api("Get" .. mode .. "MinItemLevel", function() return rows("minItemLevel")[mode] or 0 end)
            end
            api("GetPvpTalentsUnlockedLevel", function() return p().talentLevel or 20 end)
            api("ArePvpTalentsUnlocked", function() return p().talentLevel ~= nil and (S.player.level or level) >= p().talentLevel end)
            api("GetGlobalPvpScalingInfoForSpecID", function(spec) return copy(rows("scaling")[spec]) end)
            api("GetNextHonorLevelForReward", function(n)
                local nextLevel
                for index in pairs(rows("honor").rewards or {}) do
                    if index > n and (not nextLevel or index < nextLevel) then nextLevel = index end
                end
                return nextLevel
            end)
            api("GetPvpTierInfo", function(id) return copy(rows("tiers")[id]) end)
            api("GetPvpTierID", function(tier, bracket)
                for id, r in pairs(rows("tiers")) do if r.pvpTierEnum == tier and r.bracket == bracket then return id end end
            end)
            api("GetRewardItemLevelsByTierEnum", function(tier)
                local r = rows("rewardLevels")[tier]
                if r then return r.activityItemLevel, r.weeklyItemLevel end
            end)
            api("GetSeasonBestInfo", function() local s = rows("season"); return s.tierID or 0, s.nextTierID end)
            api("GetUIDisplaySeason", function() return rows("season").display or 0 end)
            api("GetPVPSeasonRewardAchievementID", function()
                local id = rows("season").achievementID
                if id then return id end
            end)
            api("GetPersonalRatedBGBlitzSpecStats", function() return copy(rows("season").blitz) end)
            api("GetPersonalRatedSoloShuffleSpecStats", function() return copy(rows("season").soloShuffle) end)
            api("GetWeeklyChestInfo", function()
                local c = rows("weeklyChest")
                return c.rewardAchieved == true, c.lastWeekRewardAchieved == true, c.lastWeekRewardClaimed == true, c.pvpTierMaxFromWins or 0
            end)
            -- Record requests only. A match must arrive in a separate snapshot.
            api("StartSoloRBGWarGameByName", function(args)
                config().warGameRequest = { args = args }
                return p().warGameResult or 0
            end)
            api("StartSpectatorSoloRBGWarGame", function(a, b, map, rules)
                config().warGameRequest = { opaqueID1 = a, opaqueID2 = b, specifiedMap = map, tournamentRules = rules }
                return p().warGameResult or 0
            end)
        end
        installBattlefields()
    end

    -- ===== key bindings, modified clicks, chat channels, Battle.net friends, mirror timers (wiki: API GetNumBindings, GetBinding, GetModifiedClick,
    -- GetChannelName, GetChannelList, BNGetNumFriends, GetMirrorTimerInfo) =====
    -- bindings = { list = { { command =, category =, key1 =, key2 = } }, modifiedClick = { AUTOLOOTTOGGLE = "SHIFT" } }
    local function binds() return S.bindings and S.bindings.list or {} end
    -- ONE binding state, S.bindings: the commands the client defines (list, each with up to two keys) and the keys an addon binds or
    -- clears (bound: key -> command, false for a key cleared; order: the keys in the order they were bound; overrides: owner -> key ->
    -- command; saved; set). Every binding call below reads it, so a key bound by SetBinding shows in GetBinding, GetBindingKey,
    -- GetBindingAction, GetBindingFromClick and C_KeyBindings.GetBindingByKey. Keys are upper case, modifiers in the order ALT, CTRL, SHIFT.
    -- Blizzard_Keybindings and HousingEventHandler keep contextual edits
    -- separate from base bindings, even when they share the same key.
    local function bs(context)
        S.bindings = S.bindings or { list = {} }
        local b = S.bindings
        b.list, b.bound, b.order, b.overrides = b.list or {}, b.bound or {}, b.order or {}, b.overrides or {}
        if context and context ~= 0 then
            b.layers = b.layers or {}
            b.layers[context] = b.layers[context] or { bound = {}, order = {} }
            return b.layers[context]
        end
        return b
    end
    -- Model two bits per modifier. Use the binding
    -- prefix order and separator from Blizzard_SharedXML/KeyCommand.lua.
    d.MakeModifiers = function()
        local mods = st.mods
        return (mods.shift and 3 or 0) + (mods.ctrl and 12 or 0) +
            (mods.alt and 48 or 0) + (d.IsMetaKeyDown() and 192 or 0)
    end
    d.GetStringFromModifiers = function(mask)
        local names = {}
        if bit.band(mask, 48) ~= 0 then names[#names + 1] = "ALT" end
        if bit.band(mask, 12) ~= 0 then names[#names + 1] = "CTRL" end
        if bit.band(mask, 3) ~= 0 then names[#names + 1] = "SHIFT" end
        if bit.band(mask, 192) ~= 0 then names[#names + 1] = "META" end
        return table.concat(names, "-")
    end
    -- Blizzard_ClickBindingUI_Bootstrap.lua and Blizzard_ClickBindingUI.lua.
    -- The editor reads a fresh profile after reset and supplies missing interactions itself.
    d.InClickBindingMode = function()
        local f = rawget(_G, "ClickBindingFrame")
        return f and f:IsShown()
    end
    d["C_ClickBindings.GetProfileInfo"] = function() return copy(bs().clickProfile or {}) end
    d["C_ClickBindings.SetProfileByInfo"] = function(rows) bs().clickProfile = copy(rows) end
    d["C_ClickBindings.ResetCurrentProfile"] = function() bs().clickProfile = nil end
    d["C_ClickBindings.GetTutorialShown"] = function() return bs().clickTutorialShown == true end
    d["C_ClickBindings.SetTutorialShown"] = function() bs().clickTutorialShown = true end
    do
        local function clickBinding(button, modifiers)
            for _, r in ipairs(bs().clickProfile or {}) do
                if r.button == button and r.modifiers == modifiers then return r end
            end
        end
        d["C_ClickBindings.GetBindingType"] = function(button, modifiers)
            local binding = clickBinding(button, modifiers)
            return binding and binding.type or 0
        end
        -- SecureUnitButton_OnClick retrieves the frame's attributes from the default button for the interaction.
        d["C_ClickBindings.GetEffectiveInteractionButton"] = function(button, modifiers)
            local binding = clickBinding(button, modifiers)
            if binding and binding.type == Enum.ClickBindingType.Interaction then
                if binding.actionID == Enum.ClickBindingInteraction.Target then return "LeftButton" end
                if binding.actionID == Enum.ClickBindingInteraction.OpenContextMenu then return "RightButton" end
            end
            return nil
        end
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
    local function actionOf(key, context)
        local b = bs(context)
        if not key then return end
        if b.bound[key] ~= nil then return b.bound[key] or nil end
        for _, e in ipairs(binds()) do
            if (e.context or 0) == (context or 0) and (normKey(e.key1) == key or normKey(e.key2) == key) then return e.command end
        end
    end
    local function keysOf(command, context)
        local b, keys = bs(context), {}
        for _, e in ipairs(binds()) do
            if e.command == command and (e.context or 0) == (context or 0) then
                for i = 1, 2 do
                    local k = normKey(e["key" .. i])
                    if k and b.bound[k] == nil then keys[#keys + 1] = k end
                end
            end
        end
        for _, k in ipairs(b.order) do if b.bound[k] == command then keys[#keys + 1] = k end end
        return keys
    end
    local function setBinding(key, command, context)
        local b = bs(context)
        key = normKey(key)
        if not key then return false end
        if b.bound[key] then for i, k in ipairs(b.order) do if k == key then table.remove(b.order, i); break end end end
        if type(command) == "string" and command ~= "" then
            b.bound[key] = command; b.order[#b.order + 1] = key
        else
            b.bound[key] = nil
            if actionOf(key, context) then b.bound[key] = false end
        end
        return true
    end
    d.GetNumBindings = function() return #binds() end
    d.GetBinding = function(i)
        local e = binds()[tonumber(i) or 0]
        if e then local k = keysOf(e.command, e.context); return e.command, e.category or "", k[1], k[2] end
    end
    def("SetBinding", function(_, key, command, context) return setBinding(key, command, context) end, true)
    def("SetBindingClick", function(_, key, name, button)
        if type(name) ~= "string" then return false end
        return setBinding(key, "CLICK " .. name .. ":" .. (button or "LeftButton"))
    end, true)
    def("SetBindingSpell", function(_, key, spell) return setBinding(key, "SPELL " .. tostring(spell)) end, true)
    def("SetBindingItem", function(_, key, item) return setBinding(key, "ITEM " .. tostring(item)) end, true)
    def("SetBindingMacro", function(_, key, macro) return setBinding(key, "MACRO " .. tostring(macro)) end, true)
    def("GetBindingKey", function(_, command, _, context) return unpack(keysOf(command, context)) end, true)
    -- An unbound key answers the empty string (wiki: API GetBindingAction). checkOverride looks at override bindings first.
    local function actionAt(key, checkOverride)
        local b = bs()
        key = normKey(key)
        if checkOverride then
            for _, o in pairs(b.overrides) do if key and o[key] then return o[key] end end
        end
        local active = b.activeContexts or {}
        for i = #active, 1, -1 do
            local command = key and actionOf(key, active[i])
            if command then return command end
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
    do
        local function binding(command)
            for i, row in ipairs(binds()) do if row.command == command then return i, row end end
        end
        d["C_KeyBindings.GetBindingIndex"] = function(command) return (binding(command)) end
        d["C_KeyBindings.GetBindingContextForAction"] = function(command)
            local _, row = binding(command)
            return row and (row.context or 0)
        end
        d["C_KeyBindings.GetCustomBindingType"] = function(index) return (binds()[index] or {}).customBindingType end
        d["C_KeyBindings.GetSearchTagsForAction"] = function(command)
            local _, row = binding(command)
            return row and copy(row.searchTags)
        end
        d["C_KeyBindings.GetBindingByKey"] = function(key, context)
            if context ~= nil then return actionOf(normKey(key), context) or "" end
            -- Also accept the legacy simulator's command-to-key lookup.
            return keysOf(key)[1] or actionAt(key)
        end
        local function active(context)
            for i, id in ipairs(bs().activeContexts or {}) do if context == id then return i end end
        end
        d["C_KeyBindings.IsBindingContextActive"] = function(context)
            return context == 0 or active(context) ~= nil
        end
        d["C_KeyBindings.ActivateBindingContext"] = function(context)
            if context == 0 or active(context) then return end
            local b = bs()
            b.activeContexts = b.activeContexts or {}
            table.insert(b.activeContexts, context)
        end
        d["C_KeyBindings.DeactivateBindingContext"] = function(context)
            local i = active(context)
            if i then table.remove(bs().activeContexts, i) end
        end
        local function style()
            local e = _G.Enum.TurnStrafeStyle
            if bs().turnStrafeStyle then return bs().turnStrafeStyle end
            local left, right = actionOf("A"), actionOf("D")
            if left == "STRAFELEFT" and right == "STRAFERIGHT" then return e.Modern end
            if left == "TURNLEFT" and right == "TURNRIGHT" then return e.Legacy end
            return e.Custom
        end
        d["C_KeyBindings.GetTurnStrafeStyle"] = style
        d["C_KeyBindings.SetTurnStrafeStyle"] = function(value)
            local e = _G.Enum.TurnStrafeStyle
            if value == e.Modern or value == e.Legacy then bs().turnStrafeStyle = value end
        end
        d["C_KeyBindings.UpdateTurnStrafeBindingsForCharacter"] = function()
            local value, e = style(), _G.Enum.TurnStrafeStyle
            if value == e.Custom then return end
            local prefix = value == e.Modern and "STRAFE" or "TURN"
            setBinding("A", prefix .. "LEFT")
            setBinding("D", prefix .. "RIGHT")
            fire("UPDATE_BINDINGS")
        end
    end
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
    -- FloatingChatFrame.lua stores ten values per window. ChatFrameMixin registers
    -- message groups by name and channels as alternating name and zone ID.
    do
        local function window(id)
            id = tonumber(id) or 1
            S.chatWindows = S.chatWindows or {}
            if not S.chatWindows[id] then
                local name = id == 1 and "General" or (id == 2 and "Combat Log" or "")
                S.chatWindows[id] = { name, 14, 0, 0, 0, .16, id <= 2, false, id <= 2 and id or nil, false,
                    messages = {}, channels = {} }
            end
            return S.chatWindows[id]
        end
        d.GetChatWindowInfo = function(id) return unpack(window(id), 1, 10) end
        for suffix, index in pairs({ Name = 1, Size = 2, Alpha = 6, Shown = 7, Locked = 8, Docked = 9, Uninteractable = 10 }) do
            d["SetChatWindow" .. suffix] = function(id, value) window(id)[index] = value end
        end
        d.SetChatWindowColor = function(id, r, g, b)
            local w = window(id)
            w[3], w[4], w[5] = r, g, b
        end
        d.SetChatWindowSavedPosition = function(id, point, x, y) window(id).position = { point, x, y } end
        d.SetChatWindowSavedDimensions = function(id, width, height) window(id).size = { width, height } end
        d.GetChatWindowSavedPosition = function(id) return unpack(window(id).position or {}) end
        d.GetChatWindowSavedDimensions = function(id) return unpack(window(id).size or {}) end
        local function find(list, name, step)
            for i = 1, #list, step do if lower(list[i]) == lower(name) then return i end end
        end
        d.AddChatWindowMessages = function(id, group)
            local list = window(id).messages
            if not find(list, group, 1) then list[#list + 1] = group end
        end
        d.RemoveChatWindowMessages = function(id, group)
            local list = window(id).messages
            local i = find(list, group, 1)
            if i then table.remove(list, i) end
        end
        d.GetChatWindowMessages = function(id) return unpack(window(id).messages) end

        -- ChatFrameMenuButton compares language IDs. Keep the measured idle pair (M15)
        -- when a fixture does not specify which languages the character knows.
        def("GetNumLanguages", function(before)
            if S.player.languages then return #S.player.languages end
            return before()
        end)
        def("GetLanguageByIndex", function(before, i)
            if not S.player.languages then return before(i) end
            local l = S.player.languages[i]
            if l then return l.name, l.id end
        end)
        d.GetDefaultLanguage = function()
            for _, l in ipairs(S.player.languages or {}) do
                if l.id == S.player.defaultLanguageID then return l.name, l.id end
            end
            return d.GetLanguageByIndex(1)
        end
        d.GetAlternativeDefaultLanguage = function()
            for _, l in ipairs(S.player.languages or {}) do
                if l.id == S.player.alternativeDefaultLanguageID then return l.name end
            end
        end
        -- ChatInfoDocumentation.lua and ChatChannelInfo distinguish the local list
        -- index from a zone channel ID. Only the local index changes in a swap.
        local function channel(which)
            local name = lower(which)
            for i, c in ipairs(S.channels or {}) do
                if i == tonumber(which) or name and (name == lower(c.name) or name == lower(c.shortcut)) then return c, i end
            end
        end
        d.ListChannelByName = function(which)
            local c, i = channel(which)
            if c and c.memberList then
                fire("CHAT_MSG_CHANNEL_LIST", chatPayload(client, c.memberList, c, i))
            end
        end
        local function byZone(id)
            for _, c in ipairs(S.channels or {}) do if c.zoneChannelID == id then return c end end
        end
        d.GetChannelName = function(which)
            local c, i = channel(which)
            if c then return i, c.name, c.instanceID or 0 end
            return 0, nil
        end
        d.GetChannelList = function()
            local out = {}
            for i, c in ipairs(S.channels or {}) do out[#out + 1] = i; out[#out + 1] = c.name; out[#out + 1] = c.disabled and true or false end
            return unpack(out)
        end
        -- ChatInfoDocumentation, ChannelRoster and TextToSpeechFrame. The
        -- roster belongs to the local channel, even after a channel swap.
        do
            local function api(name, fn) d["C_ChatInfo." .. name] = fn end
            local function chat() return st.capi.get().chat end
            -- ChannelList and ChannelRoster index display rows. ChatFrameUtil uses
            -- the fourth return as the local channel number, skipping headers.
            local function display()
                local list = S.channels or {}
                if not list.display then return list end
                local rows, seen = {}, {}
                for _, entry in ipairs(list.display) do
                    local row = type(entry) == "table" and entry or channel(entry)
                    if row and not seen[row] then rows[#rows + 1], seen[row] = row, true end
                end
                for _, row in ipairs(list) do if not seen[row] then rows[#rows + 1] = row end end
                return rows
            end
            d.GetNumDisplayChannels = function()
                if not S.channels and st.onChosen then st.onChosen("GetNumDisplayChannels") end
                return #display()
            end
            d.GetNumGroupChannels = function()
                local rows = display()
                for i, row in ipairs(rows) do
                    if row.category ~= "CHANNEL_CATEGORY_GROUP" then return i - 1 end
                end
                return #rows
            end
            d.GetChannelDisplayInfo = function(index)
                local row = display()[index]
                if not row then return end
                local id = 0
                for i, c in ipairs(S.channels) do if c == row then id = i; break end end
                local active = row.active
                if active == nil then active = id > 0 and not row.disabled end
                local world = (row.zoneChannelID or 0) > 0
                return row.name, row.header == true, row.collapsed == true, id, row.count or #(row.roster or {}),
                    active, row.category or (world and "CHANNEL_CATEGORY_WORLD" or "CHANNEL_CATEGORY_CUSTOM"),
                    row.displayType or (row.header and _G.Enum.ChatChannelType.None or _G.Enum.ChatChannelType.Custom)
            end
            local selected
            d.SetSelectedDisplayChannel = function(index)
                local row = display()[index]
                selected = row and not row.header and row or nil
            end
            d.GetSelectedDisplayChannel = function()
                if selected then
                    for i, row in ipairs(display()) do if selected == row then return i end end
                    selected = nil
                end
                return 0
            end
            d.IsDisplayChannelOwner = function()
                return d.GetSelectedDisplayChannel() > 0 and selected.owner == true
            end
            d.IsDisplayChannelModerator = function()
                return d.GetSelectedDisplayChannel() > 0 and (selected.owner == true or selected.moderator == true)
            end
            local function roster(id)
                local row = type(id) == "number" and display()[id] or type(id) == "string" and channel(id)
                return row and row.roster or {}
            end
            d.GetNumChannelMembers = function(id) return #roster(id) end
            api("GetChannelRosterInfo", function(id, index)
                local r = roster(id)[index]
                if r then return r.name, r.owner == true, r.moderator == true, r.guid end
            end)
            api("GetGeneralChannelID", function() return chat().generalChannelID or 1 end)
            api("GetMentorChannelID", function() return chat().mentorChannelID or 0 end)
            api("GetGeneralChannelLocalID", function()
                if not S.channels and st.onChosen then st.onChosen("C_ChatInfo.GetGeneralChannelLocalID") end
                local id = d["C_ChatInfo.GetGeneralChannelID"]()
                for i, c in ipairs(S.channels or {}) do if c.zoneChannelID == id then return i end end
                return nil -- ChatInfoDocumentation declares one nullable localID.
            end)
            api("ResetDefaultZoneChannels", function()
                if not chat().defaultZoneChannels then return end
                local channels = {}
                for _, c in ipairs(S.channels or {}) do
                    if (c.zoneChannelID or 0) == 0 then channels[#channels + 1] = c end
                end
                for _, c in ipairs(chat().defaultZoneChannels) do channels[#channels + 1] = copy(c) end
                S.channels = channels
                fire("CHANNEL_UI_UPDATE")
            end)
            api("GetClubStreamIDs", function(id)
                local ids = {}
                for _, r in ipairs(_G.C_Club.GetStreams(id)) do ids[#ids + 1] = r.streamId end
                return ids
            end)
            api("CanPlayerSpeakLanguage", function(id)
                for i = 1, d.GetNumLanguages() do
                    if select(2, d.GetLanguageByIndex(i)) == id then return true end
                end
                return false
            end)
            api("GetNumReservedChatWindows", function() return chat().reservedWindows or 3 end)
            api("GetChatTypeName", function(id)
                for name, info in pairs(_G.ChatTypeInfo) do if info.id == id then return name end end
            end)
            api("GetColorForChatType", function(name)
                local c = _G.ChatTypeInfo[name]
                if c then return _G.CreateColor(c.r, c.g, c.b) end
            end)
            api("IsPartyChannelType", function(kind)
                local t = _G.Enum.ChatChannelType
                return kind == t.PrivateParty or kind == t.PublicParty or kind ~= nil and kind == t.DiscordParty
            end)
            -- CTProbe 71313/71346. ChatInfoDocumentation makes the outgoing restriction
            -- realm-specific. InChatMessagingLockdown tracks a separate temporary state.
            api("IsRegionalServiceAvailable", function() return chat().regionalService ~= false end)
            api("AreOutgoingAddonChatMessagesRestricted", function()
                return chat().addonRestricted ~= false
            end)
            api("IsValidCombatFilterName", function(name)
                return type(name) == "string" and name:find("%S") ~= nil and not name:find("[%c|]") and not (chat().invalidFilters or {})[name]
            end)
            api("CanReportPlayer", function(loc)
                if type(loc) ~= "table" then return false end
                local guid = loc.guid or (loc.unit and _G.UnitGUID(loc.unit)) or ((chat().lines or {})[loc.chatLineID] or {}).guid
                return guid ~= nil and guid ~= "" and guid ~= _G.UnitGUID("player") and (chat().reportable or {})[guid] ~= false
            end)
            api("ReportServerLag", function() chat().lagReports = (chat().lagReports or 0) + 1 end)
            api("RequestCanLocalWhisperTarget", function(guid)
                local status = (chat().whisperStatus or {})[guid]
                if status == nil then status = byGuid(guid) and _G.Enum.ChatWhisperTargetStatus.CanWhisper or _G.Enum.ChatWhisperTargetStatus.Offline end
                fire("CAN_LOCAL_WHISPER_TARGET_RESPONSE", guid, status)
            end)
            api("PerformEmote", function(name, target, suppress)
                if type(name) ~= "string" then return false end
                local token = name:upper()
                for i = 1, _G.MAXEMOTEINDEX do
                    if rawget(_G, "EMOTE" .. i .. "_TOKEN") == token then
                        chat().emote = { token = token, target = target, suppressMoveError = suppress == true }
                        return true
                    end
                end
                return false
            end)
            api("CancelEmote", function() chat().emote = nil end)
            api("ReplaceIconAndGroupExpressions", function(text, noIcons, noGroups)
                return (text:gsub("{([^{}]+)}", function(key)
                    local tag = key:lower()
                    local index = not noIcons and _G.ICON_TAG_LIST[tag]
                    if index then return _G.ICON_LIST[index] .. "0|t" end
                    if not noGroups then return (chat().groupExpressions or {})[tag] end
                end))
            end)
            api("DropCautionaryChatMessage", function(id)
                if chat().cautionary then chat().cautionary[id] = nil end
            end)
            api("SendCautionaryChatMessage", function(id)
                local state = chat()
                local message = (state.cautionary or {})[id]
                if not message then return end
                state.sent = state.sent or {}
                state.sent[#state.sent + 1], state.cautionary[id] = message, nil
            end)
        end
        d["C_ChatInfo.GetNumActiveChannels"] = function()
            if not S.channels and st.onChosen then st.onChosen("C_ChatInfo.GetNumActiveChannels") end
            return #(S.channels or {})
        end
        d["C_ChatInfo.GetChannelInfoFromIdentifier"] = function(which)
            local c, i = channel(which)
            if not c then return end
            local zone = c.zoneChannelID or 0
            local kinds = _G.Enum.PermanentChatChannelType
            return { name = c.name, shortcut = c.shortcut or c.name, localID = i, instanceID = c.instanceID or 0,
                zoneChannelID = zone, clubId = c.clubId, streamId = c.streamId, channelType = c.channelType or (zone > 0 and kinds.Zone or kinds.Custom) }
        end
        for suffix, lookup in pairs({ [""] = channel, ForChannelID = byZone }) do
            d["C_ChatInfo.GetChannelShortcut" .. suffix] = function(id)
                local c = lookup(id)
                return c and (c.shortcut or c.name)
            end
            d["C_ChatInfo.GetChannelRuleset" .. suffix] = function(id)
                local c = lookup(id)
                if c then return c.ruleset or _G.Enum.ChatChannelRuleset.None end
            end
            d["C_ChatInfo.IsChannelRegional" .. suffix] = function(id)
                local c = lookup(id)
                if c then return c.regional == true end
            end
        end
        -- FloatingChatFrame.lua listens for the type and its three color components.
        d.ChangeChatColor = function(kind, r, g, b)
            local info = _G.ChatTypeInfo[kind]
            if not info then return end
            info.r, info.g, info.b = r, g, b
            fire("UPDATE_CHAT_COLOR", kind, r, g, b)
        end
        d["C_ChatInfo.SwapChatChannelsByChannelIndex"] = function(a, b)
            local list = S.channels
            if not list or a == b or not list[a] or not list[b] then return end
            list[a], list[b] = list[b], list[a]
            fire("CHANNEL_UI_UPDATE")
        end
        d.AddChatWindowChannel = function(id, name)
            if not lower(name) or name == "" then return end
            local list, c = window(id).channels, channel(name)
            local zone = c and c.zoneChannelID or 0
            if not find(list, name, 2) then list[#list + 1], list[#list + 2] = name, zone end
            return zone
        end
        d.RemoveChatWindowChannel = function(id, name)
            local list = window(id).channels
            local i = find(list, name, 2)
            if i then table.remove(list, i); table.remove(list, i) end
        end
        d.GetChatWindowChannels = function(id) return unpack(window(id).channels) end
        -- UIParent/GameEvent and the chat invite popup decline by channel name.
        local function clearChannelInvite(name)
            name = lower(name)
            local invites = S.channels and S.channels.invites
            if not name or not invites then return end
            for i, invite in ipairs(invites) do
                if lower(invite.channel) == name then
                    table.remove(invites, i)
                    return
                end
            end
        end
        d.DeclineChannelInvite = clearChannelInvite
        -- SlashCommands.lua and the invite popup consume zone ID and canonical
        -- name. Model local joins with no server authentication or reconnect.
        local function join(name, _, id)
            if type(name) ~= "string" or not name:find("%S") then return end
            local c = channel(name)
            local fresh = not c
            if fresh then
                S.channels = S.channels or {}
                if #S.channels >= 20 then return end
                c = { name = name }
                S.channels[#S.channels + 1] = c
            end
            clearChannelInvite(c.name)
            if id then d.AddChatWindowChannel(id, c.shortcut or c.name) end
            if fresh then fire("CHANNEL_UI_UPDATE") end
            return c.zoneChannelID or 0, c.name
        end
        d.JoinPermanentChannel, d.JoinTemporaryChannel, d.JoinChannelByName = join, join, join
        d.LeaveChannelByName = function(name)
            local c, i = channel(name)
            if not c then return end
            for id in pairs(S.chatWindows or {}) do
                d.RemoveChatWindowChannel(id, c.name)
                if c.shortcut then d.RemoveChatWindowChannel(id, c.shortcut) end
            end
            table.remove(S.channels, i)
            fire("CHANNEL_UI_UPDATE")
        end
        d.LoggingChat = function(flag)
            if flag ~= nil then S.player.loggingChat = not not flag end
            return S.player.loggingChat == true
        end
        d["C_ChatInfo.IsLoggingChat"] = function() return d.LoggingChat() end
        d["C_ChatInfo.IsLoggingCombat"] = function() return d.LoggingCombat(), _G.GetCVarBool("advancedCombatLogging") end
        d.IsChatAFK = function() return S.player.afk == true end
        d.IsChatDND = function() return S.player.dnd == true end
    end
    -- RaidFrame.lua reads lockout durations in seconds; extended saves remain visible after the original reset.
    do
        -- Pending instance prompts have a separate deadline from saved raid resets.
        d.GetInstanceBootTimeRemaining = function()
            return math.max(0, ((S.lockouts or {}).bootAt or 0) - now())
        end
        local function pendingLock()
            local p = S.lockouts and S.lockouts.pending
            if p and p.response == nil and p.expiresAt > now() then return p end
        end
        d.GetInstanceLockTimeRemaining = function()
            local p = pendingLock()
            if not p then return 0, false, 0, 0 end
            local killed = 0
            for _, e in ipairs(p.encounters) do if e.killed then killed = killed + 1 end end
            return p.expiresAt - now(), p.extending == true, #p.encounters, killed
        end
        d.GetInstanceLockTimeRemainingEncounter = function(index)
            local p = pendingLock()
            local e = p and p.encounters[index]
            if e then return e.name, e.texture or "", e.killed == true, e.ineligible == true end
        end
        d.RespondInstanceLock = function(accept)
            local p = pendingLock()
            if p then p.response = accept end
        end
        local function available(row)
            local remaining = math.max(0, math.ceil(row.resetAt - now()))
            if remaining > 0 or row.extended then return remaining end
        end
        local function active(key, index)
            local n = 0
            for _, row in ipairs((S.lockouts or {})[key] or {}) do
                local remaining = available(row)
                if remaining then
                    n = n + 1
                    if n == index then return row, remaining end
                end
            end
            if index == "count" then return n end
        end
        -- RaidLocksDocumentation, LFGVanilla_Listing and EncounterJournal. Shared difficulties are map-specific.
        local function redirect(map, difficulty)
            local redirects = S.lockouts and S.lockouts.redirects
            return redirects and redirects[map] and redirects[map][difficulty] or difficulty
        end
        d["C_RaidLocks.GetRedirectedDifficultyID"] = redirect
        d["C_RaidLocks.IsEncounterComplete"] = function(map, encounter, difficulty)
            for _, row in ipairs(S.lockouts and S.lockouts.instances or {}) do
                if row.mapID == map and available(row)
                    and (difficulty == nil or redirect(map, difficulty) == redirect(map, row.difficultyID)) then
                    for _, e in ipairs(row.encounters or {}) do
                        if e.id == encounter and e.killed then return true end
                    end
                end
            end
            return false
        end
        local function extensionSupported()
            local l = S.lockouts or {}
            if l.extendSupported ~= nil then return l.extendSupported == true end
            return l.extendEnabled == true
        end
        local function extensionEnabled()
            return extensionSupported() and S.lockouts.extendEnabled == true
        end
        d["C_RaidLocks.IsRaidLockExtendFeatureSupported"] = extensionSupported
        d["C_RaidLocks.IsRaidLockExtendFeatureEnabled"] = extensionEnabled
        -- RaidFrame calls RequestRaidInfo separately. Keep the original reset time for cancellation.
        d.SetSavedInstanceExtend = function(index, extend)
            local row = active("instances", index)
            if row and not row.extendDisabled and extensionEnabled() then row.extended = extend == true end
        end
        d.GetNumSavedInstances = function() return active("instances", "count") end
        -- Both clients hide the self-menu action in instances and for non-leaders.
        d.CanShowResetInstances = function()
            return not d.IsInInstance() and (not d.IsInGroup() or d.UnitIsGroupLeader("player"))
        end
        d.ResetInstances = function()
            if not d.CanShowResetInstances() or _G.HasLFGRestrictions() then return end
            local rows = (S.lockouts or {}).instances or {}
            for i = #rows, 1, -1 do
                local row = rows[i]
                if row.resettable == true and not (row.isRaid or row.locked or row.extended) then
                    table.remove(rows, i)
                end
            end
        end
        d.GetNumSavedWorldBosses = function() return active("bosses", "count") end
        d.GetSavedWorldBossInfo = function(i)
            local b, reset = active("bosses", i)
            if b then return b.name, b.id, reset end
        end
        d.GetSavedInstanceInfo = function(i)
            local r, reset = active("instances", i)
            if not r then return end
            local killed = 0
            for _, e in ipairs(r.encounters or {}) do if e.killed then killed = killed + 1 end end
            return r.name, r.instanceID, reset, r.difficultyID, r.locked == true, r.extended == true, r.instanceIDMostSig or 0,
                r.isRaid == true, r.maxPlayers, r.difficultyName, #(r.encounters or {}), killed, r.extendDisabled == true, r.mapID
        end
        d.GetSavedInstanceEncounterInfo = function(i, n)
            local r = active("instances", i)
            local e = r and r.encounters and r.encounters[n]
            if e then return e.name, e.id, e.killed == true end
        end
        function tipSource.SetInstanceLockEncountersComplete(i)
            local r = active("instances", i)
            local lines = tipSource.title(r)
            if lines then
                for _, e in ipairs(r.encounters or {}) do
                    lines[#lines + 1] = { left = e.name, color = e.killed and { 1, 0, 0 } or { 0, 1, 0 } }
                end
                return lines
            end
        end
        d.GetSavedInstanceChatLink = function(i) local r = active("instances", i); return r and r.link end
        d.RequestRaidInfo = function() _G.C_Timer.After(0, function() fire("UPDATE_INSTANCE_INFO") end) end
    end

    -- DeathRecapDocumentation and Deprecated_CombatLog. The saved death can
    -- predate the current health pool and the active corpse timer.
    do
        local function recap(id)
            local e = S.encounters or {}
            return (e.recaps or {})[id or e.latestRecapID] or {}
        end
        d["C_DeathRecap.GetRecapEvents"] = function(id) return copy(recap(id).events or {}) end
        d.DeathRecap_GetEvents = d["C_DeathRecap.GetRecapEvents"]
        -- Blizzard_DeathRecap_Bootstrap.lua. Vanilla UIParent disables this body.
        if client == "forever" then
            d.OpenDeathRecapUI = function(id)
                if _G.DeathRecap_LoadUI and _G.DeathRecap_LoadUI() and _G.DeathRecapFrame then
                    _G.DeathRecapFrame:OpenRecap(id)
                end
            end
        end
        d["C_DeathRecap.GetRecapMaxHealth"] = function(id) return recap(id).maxHealth or 0 end
        d["C_DeathRecap.GetRecapLink"] = function(id) return recap(id).link or "" end
        d["C_DeathRecap.HasRecapEvents"] = function(id) return #(recap(id).events or {}) > 0 end
    end
    d["C_LFGInfo.IsInLFGFollowerDungeon"] = function() return (S.instance or {}).followerDungeon == true end
    d["C_ModifiedInstance.GetModifiedInstanceInfoFromMapID"] = function(id)
        local i = S.instance
        if i and i.instanceID == id and i.modified then return copy(i.modified) end
    end

    -- ===== the Encounter Journal selection (wiki: API EJ_SelectTier, EJ_SelectInstance, EJ_SelectEncounter, EJ_SetDifficulty, EJ_GetCurrentTier) =====
    local function ej() S.journal = S.journal or { tiers = {} }; return S.journal end
    d.EJ_SelectTier = function(t)
        local j = ej()
        j.tier, j.instanceID, j.encounterID = t, nil, nil
    end
    d.EJ_GetCurrentTier = function() return ej().tier or 1 end
    d.EJ_SelectInstance = function(id) ej().instanceID = id; ej().encounterID = nil end
    d.EJ_SelectEncounter = function(id) ej().encounterID = id end
    d.EJ_GetDifficulty = function() return ej().difficulty end
    d.EJ_GetInstanceForMap = function(map)
        if S.instance and S.instance.journalID and S.instance.instanceID == map then return S.instance.journalID end
        for _, t in ipairs(S.journal and S.journal.tiers or {}) do
            for _, r in ipairs(t.instances or {}) do if r.mapID == map then return r.id end end
        end
    end
    d["C_EncounterJournal.GetInstanceForGameMap"] = d.EJ_GetInstanceForMap
    d.EJ_IsValidInstanceDifficulty = function(id)
        local selected, instance = ej().instanceID, S.instance
        if not selected then return false end
        for _, t in ipairs(S.journal and S.journal.tiers or {}) do
            for _, r in ipairs(t.instances or {}) do if r.id == selected then instance = r end end
        end
        if instance and (instance.journalID or instance.id) == selected then
            for _, value in ipairs(instance.difficulties or {}) do if value == id then return true end end
        end
        return false
    end
    d.EJ_SetDifficulty = function(id) ej().difficulty = id end

    -- Abandoning a quest (wiki: API SetAbandonQuest uses the selected quest log entry, API AbandonQuest removes it)
    d.SetAbandonQuest = function() S.quests.abandon = S.quests.selected end
    d.GetAbandonQuestName = function()
        local q = S.quests[S.quests.abandon]
        if q and not q.header then return q.title end
    end
    d.AbandonQuest = function()
        local i = S.quests.abandon
        local quest = S.quests[i]
        if quest and not quest.header then
            removeQuest(i)
            if quest.id then fire("QUEST_REMOVED", quest.id) end
            fire("QUEST_LOG_UPDATE")
        end
    end
    -- weaponEnchants = { main = { expires = ms, charges =, id = }, off = {...} }; wiki: API GetWeaponEnchantInfo: hasMainHandEnchant, mainHandExpiration,
    -- mainHandCharges, mainHandEnchantID, hasOffHandEnchant, offHandExpiration, offHandCharges, offHandEnchantID, then the same four for thrown
    -- Era BuffFrame passes one-based indices. Forever supplies a Blizzard_Deprecated wrapper.
    if client == "era" then
        d.CancelItemTempEnchantment = function(index)
            local key = ({ "main", "off", "thrown" })[index]
            if key and S.player.weaponEnchants and S.player.weaponEnchants[key] then
                S.player.weaponEnchants[key] = nil
                fire("WEAPON_ENCHANT_CHANGED")
            end
        end
    end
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
    -- PlayerScriptDocumentation and ExpansionDocumentation. Cap values are fixture data.
    d.IsAccountSecured = function() return S.player.accountSecured == true end
    d.IsRestrictedAccount = function() return S.player.restricted == true end
    d.IsVeteranTrialAccount = function() return S.player.veteranTrial == true end
    d.GetRestrictedAccountData = function()
        local r = S.player.restrictedAccount or {}
        return r.maxLevel or 0, r.maxMoney or 0, r.professionCap or 0
    end
    d.SetAutoDeclineNeighborhoodInvites = function(v) S.player.autoDeclineNeighborhood = v == true end
    d.GetAutoDeclineNeighborhoodInvites = function() return S.player.autoDeclineNeighborhood == true end
    d.SetAutoDeclineGuildInvites = function(v) S.player.autoDeclineGuild = v and true or false end
    d.GetAutoDeclineGuildInvites = function() return S.player.autoDeclineGuild and true or false end
    d.GetAllowLowLevelRaid = function() return S.player.allowLowLevelRaid == true end
    d.SetAllowLowLevelRaid = function(allow) S.player.allowLowLevelRaid = allow == true end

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
    do
        local function expansion() return S.player.expansion or rawget(_G, "LE_EXPANSION_LEVEL_CURRENT") end
        d.GetExpansionLevel = function() return expansion() end
        d.ClassicExpansionAtMost = function(n) local e = expansion(); return e ~= nil and tonumber(n) ~= nil and e <= tonumber(n) end
        d.GetAccountExpansionLevel = function() return S.player.accountExpansion or expansion() end
        d.GetServerExpansionLevel = function() return S.player.serverExpansion or expansion() end
        d.GetClientDisplayExpansionLevel = function() return S.player.displayExpansion or expansion() end
        d.GetMaximumExpansionLevel = function() return S.player.maximumExpansion or expansion() end
        d.GetExpansionDisplayInfo = function(level, release)
            local info = (S.player.expansions or {})[level]
            if release ~= nil and info and info.releases then info = info.releases[release] end
            return copy(info)
        end
        d.ClassicExpansionAtLeast = function(n) local e = expansion(); return e ~= nil and tonumber(n) ~= nil and e >= n end
        local function expansionLevelCap(n)
            local fixture = S.player.expansionLevelCaps
            if fixture and fixture[n] then return fixture[n] end
            local t = rawget(_G, "MAX_PLAYER_LEVEL_TABLE")
            return type(t) == "table" and t[n] or nil
        end
        d.GetMaxLevelForExpansionLevel = function(n) return expansionLevelCap(n) or 60 end
        d.GetMaxLevelForPlayerExpansion = function()
            local cap = expansionLevelCap(expansion())
            if cap then return cap end
            local f = rawget(_G, "GetMaxPlayerLevel")
            if S.player.maxLevel then return S.player.maxLevel end
            return type(f) == "function" and f() or rawget(_G, "MAX_PLAYER_LEVEL") or 0
        end
        -- ExpansionDocumentation. The optional fixture caps supply progression data beyond the Classic cap.
        d.GetMaxLevelForLatestExpansion = function()
            return d.GetMaxLevelForExpansionLevel(d.GetMaximumExpansionLevel())
        end
        d.GetMinimumExpansionLevel = function()
            return S.player.minimumExpansion or rawget(_G, "LE_EXPANSION_CLASSIC") or 0
        end
        d.GetExpansionForLevel = function(n)
            if not isID(n) then return end
            local minimum, maximum = d.GetMinimumExpansionLevel(), d.GetMaximumExpansionLevel()
            if minimum == 0 and n <= d.GetMaxLevelForExpansionLevel(0) then return 0 end
            local result
            for _, caps in pairs({ rawget(_G, "MAX_PLAYER_LEVEL_TABLE"), S.player.expansionLevelCaps }) do
                for id in pairs(caps) do
                    if type(id) == "number" and id >= minimum and id <= maximum and (not result or id < result)
                        and n <= expansionLevelCap(id) then
                        result = id
                    end
                end
            end
            if result then return result end
        end
        -- Blizzard_LevelUpDisplay/Cata consumes the unlocked spell IDs as separate returns.
        d.GetCurrentLevelFeatures = function(n)
            return unpack((S.player.levelFeatures or {})[n] or {})
        end
        if client == "forever" then
            d["C_SeasonInfo.GetCurrentDisplaySeasonExpansion"] = function() return S.player.seasonDisplayExpansion end
        end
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
    d["C_StringUtil.GetDefaultAbbreviationBreakpoints"] = function()
        local out = {}
        for _, row in ipairs(ABBREV) do
            local key = row[2] .. "_NUMBER_CAP_NO_SPACE"
            if rawget(_G, key) then
                out[#out + 1] = { breakpoint = row[1], abbreviation = key, abbreviationIsGlobal = true,
                    significandDivisor = row[3], fractionDivisor = row[4] }
            end
        end
        return out
    end
    d["C_StringUtil.CreateAbbreviatedNumberFormatter"] = function()
        local points = d["C_StringUtil.GetDefaultAbbreviationBreakpoints"]()
        local f = {}
        function f:GetBreakpoints() return copy(points) end
        function f:SetBreakpoints(rows) points = copy(rows) end
        function f:AddBreakpoint(row) points[#points + 1] = copy(row) end
        function f:ClearBreakpoints() points = {} end
        function f:ResetBreakpoints() points = d["C_StringUtil.GetDefaultAbbreviationBreakpoints"]() end
        function f:Copy()
            local other = d["C_StringUtil.CreateAbbreviatedNumberFormatter"]()
            other:SetBreakpoints(points)
            return other
        end
        function f:FormatNumber(value)
            local best
            for _, row in ipairs(points) do
                if row.breakpoint <= value and (not best or row.breakpoint > best.breakpoint) then best = row end
            end
            if not best then return tostring(value) end
            local suffix = best.abbreviation
            if best.abbreviationIsGlobal ~= false then suffix = rawget(_G, suffix) end
            return (math.floor(value / best.significandDivisor) / best.fractionDivisor) .. (suffix or "")
        end
        return f
    end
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
    do
        local function coinString(amount, height, sep, text)
            amount = math.floor(tonumber(amount) or 0)
            height = height or 14
            local gold, silver, copper = math.floor(amount / 10000), math.floor(amount % 10000 / 100), amount % 100
            local parts = {}
            local function add(n, key)
                local f = rawget(_G, text and key or key .. "_TEXTURE")
                if f then parts[#parts + 1] = f:format(n, height, height) end
            end
            if gold > 0 then add(gold, "GOLD_AMOUNT") end
            if silver > 0 then add(silver, "SILVER_AMOUNT") end
            if copper > 0 or #parts == 0 then add(copper, "COPPER_AMOUNT") end
            return table.concat(parts, sep or " ")
        end
        d.GetCoinTextureString = function(amount, height, sep) return coinString(amount, height, sep) end
        d.GetCoinText = function(amount, sep) return coinString(amount, nil, sep or ", ", true) end
        d["C_CurrencyInfo.GetCoinText"] = d.GetCoinText
        d.LootMoneyNotify = function(amount, soleLooter)
            if type(amount) ~= "number" or not (amount >= 0 and amount < math.huge) then return end
            local format = soleLooter and YOU_LOOT_MONEY or LOOT_MONEY_SPLIT
            fire("CHAT_MSG_MONEY", chatPayload(client, format:format(d.GetCoinText(amount))))
        end
    end
    d.NotWhileDeadError = function() fire("UI_ERROR_MESSAGE", LE_GAME_ERR_PLAYER_DEAD, ERR_PLAYER_DEAD) end
    d.QuestChooseRewardError = function() fire("UI_ERROR_MESSAGE", LE_GAME_ERR_QUEST_MUST_CHOOSE, ERR_QUEST_MUST_CHOOSE) end
    -- VoiceUtils resolves the returned token in _G. UIErrorsFrame also uses optional sound and voice IDs.
    do
        local names
        d.GetGameMessageInfo = function(id)
            if not names then
                names = {}
                local game = st.surface.game
                for key, index in pairs(game.values or {}) do
                    local token = key:match("^LE_GAME_(ERR_.+)$")
                    if token and game.strings[token] then names[index] = token end
                end
            end
            local row = S.channels and S.channels.gameMessages and S.channels.gameMessages[id] or {}
            local token = row.errorName or names[id]
            if token then return token, row.soundKitID, row.voiceID end
        end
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
    -- ===== casts, nameplates, gossip, encounters, social, LFG, challenge mode, traits, secrets (feat/bar-defaults2) =====
    -- Each answer comes from a state area a test fills (ctx.character); the idle character has none of them. Struct fields follow
    -- Blizzard_APIDocumentationGenerated; a field the test leaves out takes the idle value of its documented type.
    local function fill(t, defaults)
        local out = copy(t)
        for k, v in pairs(defaults) do if out[k] == nil then out[k] = copy(v) end end
        return out
    end
    local function list(t) return type(t) == "table" and t or {} end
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
    -- Blizzard_Commentator toggles nameplates without changing UIParent.
    d.SetUIVisibility = function(visible) _G.UIParent:SetShown(visible) end
    d.SetInWorldUIVisibility = function(visible)
        S.worldUIVisible = visible
        for i, f in pairs(plateFrames) do f:SetShown(visible and S.nameplates and S.nameplates[i] ~= nil) end
    end
    local function plateFrame(i)
        local f = plateFrames[i]
        if not f then
            local mk = rawget(_G, "CreateFrame")
            if type(mk) ~= "function" then return nil end
            local ok, made = pcall(mk, "Frame", nil, rawget(_G, "WorldFrame") or rawget(_G, "UIParent"))
            if not ok then return nil end
            f = made
            if not st.attachNamePlate then
                local ok2, uf = pcall(mk, "Frame", nil, f)
                f.UnitFrame = ok2 and uf or {}
                f.GetUnit = function() return f.namePlateUnitToken end
            end
            plateFrames[i] = f
            if S.worldUIVisible == false then f:Hide() end
        end
        f.isSimplified = S.nameplates[i].simplified == true
        f.namePlateUnitToken = "nameplate" .. i
        if not st.attachNamePlate then f.UnitFrame.unit = f.namePlateUnitToken end
        return f
    end
    d["C_NamePlateManager.IsNamePlateUnitBehindCamera"] = function(unit)
        local plate, key = unitRec(unit)
        return plate ~= nil and key:match("^nameplate%d+$") ~= nil and plate.behindCamera == true
    end
    d["C_NamePlateManager.SetNamePlateSimplified"] = function(unit, simplified)
        for i, row in ipairs(list(S.nameplates)) do
            if same(unit, "nameplate" .. i) then
                row.simplified = simplified
                if plateFrames[i] then plateFrames[i].isSimplified = simplified end
                return
            end
        end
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
    def("C_GossipInfo.GetFriendshipReputation", function(_, id)
        local data = gossip().friendship
        if id and data and data.friendshipFactionID and data.friendshipFactionID ~= id then data = nil end
        if id then
            for _, faction in ipairs(S.reputation.factions or {}) do
                if faction.id == id and faction.friendship then
                    data = fill(faction.friendship, data or {})
                    data.friendshipFactionID = data.friendshipFactionID or id
                    data.name = data.name or faction.name
                    break
                end
            end
        end
        return fill(data or {}, { friendshipFactionID = 0, standing = 0, maxRep = 0, text = "", texture = 0, reaction = "",
            reactionThreshold = 0, reversedColor = false })
    end)
    -- What the player picked is kept in gossip.selected: { id, text, confirmed } for an option, available and active for a quest.
    local function selected() S.gossip = S.gossip or {}; S.gossip.selected = S.gossip.selected or {}; return S.gossip.selected end
    def("C_GossipInfo.SelectOption", function(_, id, text, confirmed)
        local sel = selected()
        sel.id, sel.text, sel.confirmed = id, text, confirmed and true or false
    end)
    d["C_GossipInfo.ForceGossip"] = function() return gossip().force == true end
    d["C_GossipInfo.GetCompletedOptionDescriptionString"] = function() return gossip().completedDescription end
    d["C_GossipInfo.GetCustomGossipDescriptionString"] = function() return gossip().customDescription end
    d["C_GossipInfo.GetOptionUIWidgetSetsAndTypesByOptionID"] = function(id)
        for i, option in ipairs(gossip().options or {}) do
            if (option.gossipOptionID or i) == id then return copy((gossip().widgets or {})[id]) end
        end
        return nil
    end
    d["C_GossipInfo.RefreshOptions"] = function()
        if next(gossip()) then fire("GOSSIP_OPTIONS_REFRESHED") end
    end
    d["C_GossipInfo.CloseGossip"] = function()
        if not next(gossip()) then return end
        S.gossip = {}
        d["C_PlayerInteractionManager.ClearInteraction"](_G.Enum.PlayerInteractionType.Gossip)
        fire("GOSSIP_CLOSED", false)
    end
    d["C_GossipInfo.GetText"] = function() return gossip().text end
    -- GossipFrameShared sends orderIndex (zero based), not the option ID or the Lua row index.
    d["C_GossipInfo.SelectOptionByIndex"] = function(index, text, confirmed)
        for i, o in ipairs(list(gossip().options)) do
            if (o.orderIndex or i - 1) == index then
                d["C_GossipInfo.SelectOption"](o.gossipOptionID or i, text, confirmed)
                return
            end
        end
    end
    -- PlayerInteractionManagerDocumentation and Blizzard_PlayerChoice. Only enabled button IDs are responses.
    do
        local function active(kind)
            local r = S.interaction
            return r ~= nil and not r.closed and (not kind or r.type == kind)
        end
        local function close(kind)
            if not active(kind) then return end
            local r = S.interaction
            r.closed = true
            if r.choice then fire("PLAYER_CHOICE_CLOSE") end
            interactionEvent(fire, r.type, false, d)
        end
        local function reopen()
            local r = S.interaction
            if not r or not r.closed or r.valid == false or (r.unit and not unitRec(r.unit)) then return end
            r.closed = false
            interactionEvent(fire, r.type, true, d)
            if r.choice then fire("PLAYER_CHOICE_UPDATE") end
        end
        -- The fixture supplies the NPC and interaction. No world targeting search runs here.
        d["C_PlayerInteractionManager.InteractUnit"] = function(unit)
            local r = S.interaction
            if unit == "anyinteract" then unit = r and r.unit or "target" end
            local npc = unitRec(unit)
            if not npc or npc.interactable == false then return false end
            if r and r.unit and same(unit, r.unit) then
                if r.valid == false then return false end
                reopen()
                return true
            end
            return npc.interactable == true
        end
        d["C_PlayerInteractionManager.ReopenInteraction"] = reopen
        d["C_PlayerInteractionManager.IsReplacingUnit"] = function() return active() and S.interaction.replacing == true end
        d["C_PlayerInteractionManager.IsInteractingWithNpcOfType"] = active
        d["C_PlayerInteractionManager.IsValidNPCInteraction"] = function(kind) return active(kind) and S.interaction.valid ~= false end
        d["C_PlayerInteractionManager.ClearInteraction"] = close
        d.CloseGuildBankFrame = function() close(_G.Enum.PlayerInteractionType.GuildBanker) end
        local closeRegistrar = client == "era" and "ClosePetitionRegistrar" or "CloseGuildRegistrar"
        d[closeRegistrar] = function() close(_G.Enum.PlayerInteractionType.Registrar) end
        function d.CloseTabardCreation()
            if tabardInteraction(S.interaction) then close(S.interaction.type) end
        end
        function d.GetTabardCreationCost()
            return tabardInteraction(S.interaction) and S.interaction.tabardCost or 0
        end
        local tabardModel = {
            IsGuildTabard = function() return active(_G.Enum.PlayerInteractionType.GuildTabardVendor) end,
            CanSaveTabardNow = function() return tabardCanSave(S.interaction) end,
            Save = function()
                if not tabardCanSave(S.interaction) then return end
                S.interaction.tabardSavePending = true
                fire("TABARD_SAVE_PENDING")
            end,
        }
        env.widgets9.tabardmodel = tabardModel
        env.widgets9["census9:tabardmodel"] = tabardModel
        d["C_PlayerInteractionManager.ConfirmationInteraction"] = function(kind)
            if active(kind) then S.interaction.confirmed = true end
        end
        local function choice() if active() then return S.interaction.choice end end
        local function waitingForResponse()
            return not not choice() and S.interaction.waitingForResponse == true
        end
        local function remainingTime()
            local expiresAt = choice() and S.interaction.expiresAt
            local remaining = expiresAt and expiresAt - now()
            if remaining and remaining > 0 then return remaining end
            return nil
        end
        d["C_PlayerChoice.GetCurrentPlayerChoiceInfo"] = function() return copy((choice())) end
        if client == "forever" then
            local function numRerolls() return choice() and S.interaction.numRerolls or 0 end
            d["C_PlayerChoice.GetNumRerolls"] = numRerolls
            d["C_PlayerChoice.RequestRerollPlayerChoice"] = function()
                if numRerolls() > 0 then S.interaction.rerollRequested = true end
            end
            d["C_SplashScreen.CanViewSplashScreen"] = function()
                return (S.splashScreen or {}).canView == true
            end
            d["C_SplashScreen.AcknowledgeSplash"] = function()
                if S.splashScreen then S.splashScreen.acknowledged = true end
            end
        end
        d["C_PlayerChoice.GetRemainingTime"] = remainingTime
        d["C_PlayerChoice.IsWaitingForPlayerChoiceResponse"] = waitingForResponse
        d["C_PlayerChoice.OnUIClosed"] = function()
            if choice() and not waitingForResponse() and not remainingTime() then close() end
        end
        d["C_PlayerChoice.SendPlayerChoiceResponse"] = function(id)
            local info = choice()
            if not info or not id then return end
            for _, option in ipairs(info.options or {}) do
                for _, button in ipairs(option.buttons or {}) do
                    if button.id == id and not button.disabled and not option.disabledOption then
                        S.interaction.responseID = id
                        if S.interaction.waitingForResponse then S.interaction.waitingForResponse = false end
                        if not info.keepOpenAfterChoice then close() end
                        return
                    end
                end
            end
        end
        -- TalkingHeadUI.lua requests the current line after the splash screen releases deferred conversations.
        local function currentTalkingHead()
            local line = S.talkingHead
            if line and not line.ignored and not S.conversationsDeferred then return line end
        end
        d["C_TalkingHead.SetConversationsDeferred"] = function(defer)
            local old = S.conversationsDeferred
            S.conversationsDeferred = defer == true
            local line = currentTalkingHead()
            if old and line and next(line) then fire("TALKINGHEAD_REQUESTED") end
        end
        d["C_TalkingHead.GetCurrentLineInfo"] = function()
            local r = currentTalkingHead()
            if r then
                return r.displayInfo, r.cameraID, r.vo, r.duration, r.lineNumber, r.numLines, r.name, r.text, r.isNewTalkingHead, r.textureKit
            end
        end
        d["C_TalkingHead.GetCurrentLineAnimationInfo"] = function()
            local line = currentTalkingHead()
            if line and line.animKit ~= nil then return line.animKit, line.animIntro, line.animLoop, line.duration end
        end
        d["C_TalkingHead.IgnoreCurrentTalkingHead"] = function()
            local line = S.talkingHead
            if line and next(line) then line.ignored = true end
        end
    end
    def("C_GossipInfo.SelectAvailableQuest", function(_, id) selected().available = id end)
    def("C_GossipInfo.SelectActiveQuest", function(_, id) selected().active = id end)

    -- EncounterEventsDocumentation: the configurable encounter catalog is independent of the live timeline.
    do
        local function catalog() return list((S.encounters or {}).eventInfo) end
        local function record(id)
            for _, e in ipairs(catalog()) do if e.encounterEventID == id then return e end end
        end
        d["C_EncounterEvents.GetEventList"] = function()
            local ids = {}
            for i, e in ipairs(catalog()) do ids[i] = e.encounterEventID end
            return ids
        end
        d["C_EncounterEvents.HasEventInfo"] = function(id) return record(id) ~= nil end
        d["C_EncounterEvents.GetEventInfo"] = function(id)
            local e = record(id)
            if e then return fill(e, { enabled = true, spellID = 0, iconFileID = 0, severity = 0, icons = 0 }) end
        end
        local function overrides(kind, id)
            S.encounterEvents = S.encounterEvents or {}
            local t = S.encounterEvents
            t[kind] = t[kind] or {}
            t[kind][id] = t[kind][id] or {}
            return t[kind][id]
        end
        d["C_EncounterEvents.SetEventColor"] = function(id, trigger, color)
            if type(trigger) == "table" then color, trigger = trigger, 0 end -- previous two-argument shorthand
            overrides("colors", id)[trigger or 0] = color and { r = color.r, g = color.g, b = color.b, a = color.a }
        end
        d["C_EncounterEvents.GetEventColor"] = function(id, trigger)
            local c = overrides("colors", id)[trigger or 0]
            if c then return _G.CreateColor(c.r, c.g, c.b, c.a or 1) end
        end
        d["C_EncounterEvents.SetEventSound"] = function(id, trigger, sound) overrides("sounds", id)[trigger] = copy(sound) end
        d["C_EncounterEvents.GetEventSound"] = function(id, trigger) return copy(overrides("sounds", id)[trigger]) end
        d["C_EncounterEvents.PlayEventSound"] = function(id, trigger)
            local sound = overrides("sounds", id)[trigger]
            if sound then
                local played, handle = _G.PlaySoundFile(sound.file, sound.channel)
                if played then return handle end
            end
            return 0
        end
    end

    -- DamageMeterDocumentation, DamageMeterSessionWindow and DamageMeterSourceWindow. Sessions hold metrics
    -- keyed by DamageMeterType. DPS/HPS display the same rows with the rate first. Only the running session ticks.
    do
        local function meter() return (S.encounters or {}).damageMeter or {} end
        local function sessions() return list(meter().sessions) end
        local function duration(s)
            if s.started then return now() - s.started end
            return s.durationSeconds
        end
        local function selectSessions(kind, id)
            local m, types = meter(), _G.Enum.DamageMeterSessionType
            if kind == types.Overall then return sessions() end
            if kind == types.Current then id = m.currentID elseif kind == types.Expired then id = m.expiredID end
            for _, s in ipairs(sessions()) do if s.sessionID == id then return { s } end end
            return {}
        end
        local function seconds(rows)
            local sum
            for _, s in ipairs(rows) do
                local n = duration(s)
                if n then sum = (sum or 0) + n end
            end
            return sum
        end
        d["C_DamageMeter.IsDamageMeterAvailable"] = function()
            local m = (S.encounters or {}).damageMeter
            return m ~= nil and m.available ~= false, m and m.failureReason or ""
        end
        d["C_DamageMeter.GetAvailableCombatSessions"] = function()
            local out = {}
            for i, s in ipairs(sessions()) do out[i] = { sessionID = s.sessionID, name = s.name or "", durationSeconds = duration(s) } end
            return out
        end
        d["C_DamageMeter.GetSessionDurationSeconds"] = function(kind) return seconds(selectSessions(kind)) end
        local function aggregate(rows, metric, detail, guid, creature)
            local types, elapsed = _G.Enum.DamageMeterType, seconds(rows)
            local items, index = {}, {}
            local function add(key, row, amount)
                local r = index[key]
                if not r then
                    r = copy(row)
                    r.totalAmount, r.combatSpells = 0, nil
                    if not detail then r.isLocalPlayer = row.sourceGUID == playerRec().guid end
                    index[key], items[#items + 1] = r, r
                end
                r.totalAmount = r.totalAmount + amount
            end
            for _, s in ipairs(rows) do
                local data = s.metrics
                local sources = data[metric]
                if not sources and metric == types.Dps then sources = data[types.DamageDone] end
                if not sources and metric == types.Hps then sources = data[types.HealingDone] end
                for _, src in ipairs(sources or {}) do
                    if not detail then
                        add(src.sourceGUID or src.sourceCreatureID, src, src.totalAmount)
                    elseif (guid or creature) and (not guid or src.sourceGUID == guid) and (not creature or src.sourceCreatureID == creature) then
                        for _, spell in ipairs(src.combatSpells or {}) do add(spell.spellID, spell, spell.totalAmount) end
                    end
                end
            end
            local out = { totalAmount = 0, maxAmount = 0 }
            if detail then out.combatSpells = items else out.combatSources, out.durationSeconds = items, elapsed end
            for _, r in ipairs(items) do
                r.amountPerSecond = elapsed and elapsed > 0 and r.totalAmount / elapsed or 0
                out.totalAmount = out.totalAmount + r.totalAmount
                out.maxAmount = math.max(out.maxAmount, r.totalAmount)
            end
            table.sort(items, function(a, b)
                if a.totalAmount ~= b.totalAmount then return a.totalAmount > b.totalAmount end
                return tostring(a.spellID or a.sourceGUID or a.sourceCreatureID) < tostring(b.spellID or b.sourceGUID or b.sourceCreatureID)
            end)
            return out
        end
        d["C_DamageMeter.GetCombatSessionFromID"] = function(id, metric) return aggregate(selectSessions(nil, id), metric) end
        d["C_DamageMeter.GetCombatSessionFromType"] = function(kind, metric) return aggregate(selectSessions(kind), metric) end
        d["C_DamageMeter.GetCombatSessionSourceFromID"] = function(id, metric, guid, creature)
            return aggregate(selectSessions(nil, id), metric, true, guid, creature)
        end
        d["C_DamageMeter.GetCombatSessionSourceFromType"] = function(kind, metric, guid, creature)
            return aggregate(selectSessions(kind), metric, true, guid, creature)
        end
        d["C_DamageMeter.ResetAllCombatSessions"] = function()
            local m = meter()
            m.sessions, m.currentID, m.expiredID, m.running = {}, nil, nil, false
            fire("DAMAGE_METER_RESET")
        end
    end

    -- The encounter timeline: ONE list of events (the encounters area) that a test fills (ctx.character({ encounters = ... })) and the
    -- script calls add to (AddScriptEvent, AddEditModeEvents). An event { id, spellID, spellName, iconFileID, duration, elapsed, state,
    -- source } runs from its start time on the virtual clock. Its state is Enum.EncounterTimelineEventState (0 active, 1 paused, 2 finished,
    -- 3 canceled): an active event whose time has run out is finished, and the clock of a paused or finished event stands still. Its
    -- source is Enum.EncounterTimelineEventSource (0 encounter, the default for a test's event; 1 script; 2 edit mode).
    -- wiki: API C_EncounterTimeline.GetEventList, GetEventInfo, GetEventState, GetEventTimeElapsed, GetEventTimeRemaining, GetViewType,
    -- AddScriptEvent, AddEditModeEvents, CancelScriptEvent, CancelAllScriptEvents, CancelEditModeEvents, FinishScriptEvent, HasAnyEvents,
    -- HasActiveEvents; EncounterTimelineEventInfo.
    do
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
            for _, e in ipairs(events()) do
                if pred(e) then e.elapsed, e.state = elapsedOf(e), 3
                else keep[#keep + 1] = e end
            end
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
        -- EncounterTimelineDocumentation: the returned duration follows the event even if paused later.
        local function pause(id, on)
            local e = timeline(id)
            if not e or e.source ~= SCRIPT or eventState(e) ~= (on and ACTIVE or PAUSED) then return end
            if on then e.elapsed, e.state = elapsedOf(e), PAUSED
            else e.startTime, e.state = now() - e.elapsed, ACTIVE end
            fire("ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED", id)
        end
        d["C_EncounterTimeline.PauseScriptEvent"] = function(id) pause(id, true) end
        d["C_EncounterTimeline.ResumeScriptEvent"] = function(id) pause(id, false) end
        d["C_EncounterTimeline.GetCurrentTime"] = now
        d["C_EncounterTimeline.GetEventTimer"] = function(id)
            local e = timeline(id)
            if not e then return nil end
            local timer = newDuration(e.startTime, e.duration)
            if timer then st.bindDurationClock(timer, function() return elapsedOf(e) end) end
            return timer
        end
        d["C_EncounterTimeline.GetEventCountBySource"] = function(source)
            local n = 0
            for _, e in ipairs(events()) do if (e.source or 0) == source then n = n + 1 end end
            return n
        end
        d["C_EncounterTimeline.HasPausedEvents"] = function()
            for _, e in ipairs(events()) do if eventState(e) == PAUSED then return true end end
            return false
        end
        d["C_EncounterTimeline.IsFeatureEnabled"] = function()
            local cfg = S.encounters or {}
            return cfg.enabled == true and _G.C_EncounterTimeline.IsFeatureAvailable() == true
        end
        d["C_EncounterTimeline.IsEventBlocked"] = function(id) local e = timeline(id); return e ~= nil and e.blocked == true end
        d["C_EncounterTimeline.GetEventHighlightTime"] = function() return (S.encounters or {}).highlightTime end
        d["C_EncounterTimeline.GetEventColor"] = function(id, trigger)
            local e = timeline(id)
            local c = e and ((e.colors and e.colors[trigger]) or e.color)
            if c then return _G.CreateColor(c.r, c.g, c.b, c.a or 1) end
        end
        local function tracks() return list((S.encounters or {}).tracks) end
        local function track(id)
            for _, t in ipairs(tracks()) do if t.id == id then return t end end
        end
        d["C_EncounterTimeline.GetTrackList"] = function() return copy(tracks()) end
        d["C_EncounterTimeline.GetTrackInfo"] = function(id) return copy((track(id))) end
        d["C_EncounterTimeline.GetTrackType"] = function(id) local t = track(id); return t and t.type end
        d["C_EncounterTimeline.GetTrackMaxEventDuration"] = function(id) local t = track(id); return t and t.maximumDuration end
        local function remaining(e) return math.max(0, e.duration - elapsedOf(e)) end
        local function eventTrack(e)
            if e.track then return track(e.track) end
            local left = remaining(e)
            for _, t in ipairs(tracks()) do
                if left >= (t.minimumDuration or 0) and left <= t.maximumDuration then return t end
            end
        end
        local function visible(e)
            local t = eventTrack(e)
            return not e.hidden and (t and t.type ~= 0 or not t and #tracks() == 0)
        end
        local function sorted(limit, maxTime, excludeTerminal, excludeHidden, onlyTrack)
            local rows = {}
            for i, e in ipairs(events()) do
                local left = remaining(e)
                if (excludeTerminal == false or eventState(e) < FINISHED) and (excludeHidden == false or visible(e))
                    and (not maxTime or left <= maxTime) and (not onlyTrack or eventTrack(e) == onlyTrack) then
                    rows[#rows + 1] = { id = e.id, left = left, order = i }
                end
            end
            table.sort(rows, function(a, b)
                if a.left == b.left then return a.order < b.order end
                if onlyTrack and onlyTrack.sortDirection == 0 then return a.left > b.left end
                return a.left < b.left
            end)
            local ids = {}
            for i = 1, math.min(limit or #rows, #rows) do ids[i] = rows[i].id end
            return ids
        end
        d["C_EncounterTimeline.GetSortedEventList"] = function(n, seconds, terminal, hidden)
            return sorted(n, seconds, terminal, hidden)
        end
        d["C_EncounterTimeline.HasVisibleEvents"] = function()
            for _, e in ipairs(events()) do if eventState(e) < FINISHED and visible(e) then return true end end
            return false
        end
        d["C_EncounterTimeline.GetEventTrack"] = function(id)
            local e = timeline(id)
            local t = e and eventTrack(e)
            if not t then return nil end
            if t.type == 1 then
                for index, other in ipairs(sorted(nil, nil, true, false, t)) do if id == other then return t.id, index end end
            end
            return t.id, nil
        end
    end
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
    d["C_FriendList.SetFriendNotes"] = function(name, notes)
        for _, f in ipairs(friends()) do
            if f.name == name then
                if f.notes ~= notes then f.notes = notes; fire("FRIENDLIST_UPDATE") end
                return true
            end
        end
        return false
    end
    d["C_FriendList.GetNumWhoResults"] = function()
        local social = S.social or {}
        local n = #list(social.who)
        return n, social.totalWho or n
    end
    d["C_FriendList.GetWhoInfo"] = function(i)
        local who = list((S.social or {}).who)[i]
        if who then
            return fill(who, { fullName = "", fullGuildName = "", level = 0, raceStr = "", classStr = "", area = "", gender = 0 })
        end
    end
    -- An account is online when it says so (online) or when one of its games is; a favorite is isFavorite (or favorite).
    -- wiki: API BNGetNumFriends: numBNetTotal, numBNetOnline, numBNetFavorite, numBNetFavoriteOnline
    local function bnOnline(a)
        if a.online ~= nil then return a.online and true or false end
        for _, g in ipairs(a.games or {}) do if g.isOnline then return true end end
        return false
    end
    do
        local function selfAccount() return (S.social or {}).self or {} end
        -- Account GUIDs are explicitly linked to Battle.net IDs in the social fixture.
        d["C_AccountInfo.GetIDFromBattleNetAccountGUID"] = function(guid)
            if type(guid) ~= "string" or guid == "" then return nil end
            local own = selfAccount()
            if own.guid == guid then return own.bnetAccountID end
            for _, account in ipairs(bnet()) do
                if account.guid == guid then return account.bnetAccountID end
            end
        end
        d["C_AccountInfo.IsGUIDBattleNetAccountType"] = function(guid)
            return d["C_AccountInfo.GetIDFromBattleNetAccountGUID"](guid) ~= nil
        end
        d["C_AccountInfo.IsGUIDRelatedToLocalAccount"] = function(guid)
            if type(guid) ~= "string" or guid == "" then return false end
            local own = selfAccount()
            if guid == d.UnitGUID("player") or guid == own.guid then return true end
            for _, game in ipairs(list(own.games)) do
                if game.playerGuid == guid then return true end
            end
            return false
        end
        d.BNConnected = function() return (S.social or {}).connected == true end
        d.BNFeaturesEnabled = function() return (S.social or {}).featuresEnabled == true end
        d.IsBNLogin = function() return (S.social or {}).bnLogin == true end
        d.BNIsSelf = function(id) return id ~= nil and selfAccount().bnetAccountID == id end
        d.BNGetInfo = function()
            local a = selfAccount()
            return a.bnetAccountID, a.battleTag, a.opaqueID, a.customMessage, a.isAFK == true, a.isDND == true,
                a.isRealIDEnabled == true, a.appearOffline == true
        end
        d.BNGetNumFriendInvites = function() return #list((S.social or {}).invites) end
        d.BNGetFriendIndex = function(id)
            for i, a in ipairs(bnet()) do if id ~= nil and a.bnetAccountID == id then return i end end
        end
        d.BNRemoveFriend = function(id)
            local i = d.BNGetFriendIndex(id)
            if not i then return end
            table.remove(bnet(), i)
            fire("BN_FRIEND_LIST_SIZE_CHANGED")
        end
        d.BNSetFriendNote = function(id, note)
            local i = d.BNGetFriendIndex(id)
            if i and bnet()[i].note ~= note then
                bnet()[i].note = note
                fire("BN_FRIEND_INFO_CHANGED", i)
            end
        end
        -- Classic FriendsFrame.lua reads the old tuple positions. Missing details must not shift later IDs.
        d.BNGetFriendInfo = function(i)
            local friend = bnet()[i]
            if not friend then return end
            local a = accountInfo(friend)
            local g = (friend.games or {})[1] and a.gameAccountInfo or {}
            return a.bnetAccountID, a.accountName, a.battleTag, a.isBattleTagFriend, g.characterName, g.gameAccountID,
                g.clientProgram, bnOnline(friend), a.lastOnlineTime, a.isAFK, a.isDND,
                a.customMessage, a.note, a.isRIDFriend, a.customMessageTime, a.canSoR, a.isReferAFriend, g.canSummon
        end
        d.BNGetFriendInfoByID = function(id) return d.BNGetFriendInfo((d.BNGetFriendIndex(id))) end
        local function legacyGame(g, account)
            if not g then return end
            return g.hasFocus, g.characterName, g.clientProgram, g.realmName, g.realmID, g.factionName, g.raceName,
                g.className, nil, g.areaName, g.characterLevel, g.richPresence,
                account and account.customMessage, account and account.customMessageTime, account and g.isOnline, g.gameAccountID,
                account and account.bnetAccountID, account and g.isGameAFK, account and g.isGameBusy,
                g.playerGuid, g.wowProjectID, g.realmDisplayName
        end
        d.BNGetFriendGameAccountInfo = function(i, j) return legacyGame(d["C_BattleNet.GetFriendGameAccountInfo"](i, j)) end
        d.BNGetGameAccountInfo = function(id) return legacyGame(d["C_BattleNet.GetGameAccountInfoByID"](id)) end
        if client == "era" then
            -- Vanilla UIParent.lua needs the matching game and its parent account ID.
            d.BNGetGameAccountInfoByGUID = function(guid)
                local account = d["C_BattleNet.GetAccountInfoByGUID"](guid)
                if account then return legacyGame(account.gameAccountInfo, account) end
            end
        end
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
    do
        -- FriendsFriendsFrame on both clients reads counts by account and rows from the last response.
        -- social.friendsOfFriends[accountID] is an ordered list of { friendID, accountName, isMutual }.
        local function responses() return (S.social or {}).friendsOfFriends end
        local currentResponses, currentRows
        d.BNRequestFOFInfo = function(id)
            local supplied = responses()
            local rows = supplied and supplied[id]
            if not rows then return end
            _G.C_Timer.After(0, function()
                if responses() ~= supplied then return end
                currentResponses, currentRows = supplied, rows
                fire("BN_REQUEST_FOF_SUCCEEDED")
            end)
        end
        d.BNGetNumFOF = function(id)
            local supplied = responses()
            local rows = supplied and supplied[id]
            if not rows then return end
            local mutual = 0
            for _, row in ipairs(rows) do
                if row.isMutual then mutual = mutual + 1 end
            end
            return mutual, #rows - mutual
        end
        d.BNGetFOFInfo = function(showMutual, showPotential, index)
            if not currentRows or responses() ~= currentResponses or type(index) ~= "number" then return end
            for _, row in ipairs(currentRows) do
                local mutual = row.isMutual == true
                if (mutual and showMutual) or (not mutual and showPotential) then
                    if index == 1 then return row.friendID, row.accountName, mutual end
                    index = index - 1
                end
            end
        end
    end
    def("C_BattleNet.GetFriendAccountInfo", function(_, i) local a = bnet()[i]; if a then return accountInfo(a) end end)
    -- AutoCompleteSharedDocumentation. Resolve overlapping roster entries
    -- before exclusions so e.g. a friend in the group cannot appear twice.
    do
        local function search(name,limit,cursor,full,include,exclude,exact)
            local out={}
            if type(name)~="string" or not limit or limit<1 then return out end
            if cursor and cursor>0 and cursor<#name then
                local n=0
                for pos in name:gmatch("()[%z\1-\127\194-\244]") do
                    if n==cursor then name=name:sub(1,pos-1) break end
                    n=n+1
                end
            end
            local needle=name:lower()
            local flags,priority=Enum.AutoCompleteEntryFlag,Enum.AutoCompletePriority
            local byName={}
            local function add(text,flag,rank,online,id)
                if type(text)~="string" or text=="" then return end
                local key=text:lower()
                if key:sub(1,#needle)~=needle or (exact and key~=needle) or (not full and key==needle) then return end
                local k=key.."\0"..(id or 0)
                local r=byName[k]
                if not r then
                    r={name=text,priority=rank,bnetID=id or 0,flags=0}
                    byName[k]=r
                end
                if rank>r.priority then r.priority,r.name=rank,text end
                r.flags=bit.bor(r.flags,flag,online and flags.Online or 0)
            end
            for _,f in ipairs(friends()) do add(f.name,flags.Friend,priority.Friend,f.connected) end
            for _,m in ipairs((S.guild or {}).members or {}) do add(m.name,flags.InGuild,priority.Guild,m.online) end
            for _,m in ipairs((S.group or {}).members or {}) do
                add(m.name,flags.InGroup,priority.InGroup,m.connected~=false and not m.offline)
            end
            for _,a in ipairs(bnet()) do
                local text=a.accountName
                if not text or text=="" then text=(a.battleTag or ""):match("^[^#]+") end
                add(text,flags.Bnet,priority.Friend,bnOnline(a),a.bnetAccountID)
            end
            for _,r in pairs(byName) do
                if bit.band(r.flags,include or 0xffffffff)~=0 and bit.band(r.flags,exclude or 0)==0 then
                    r.flags=nil
                    out[#out+1]=r
                end
            end
            table.sort(out,function(a,b)
                if a.priority~=b.priority then return a.priority>b.priority end
                if a.name:lower()~=b.name:lower() then return a.name:lower()<b.name:lower() end
                return a.bnetID<b.bnetID
            end)
            while #out>limit do out[#out]=nil end
            return out
        end
        d["C_AutoComplete.GetAutoCompleteResults"]=function(name,n,cursor,full,include,exclude)
            if type(full)~="boolean" then error("allowFullMatch must be boolean",2) end
            return search(name,n,cursor,full,include,exclude)
        end
        d["C_AutoComplete.IsRecognizedName"]=function(name,include,exclude)
            return #search(name,1,0,true,include,exclude,true)>0
        end
        -- Blizzard_DeprecatedAutoComplete/Deprecated_AutoComplete.lua.
        d.GetAutoCompleteResults=function(name,n,cursor,full,include,exclude)
            return C_AutoComplete.GetAutoCompleteResults(name,n,cursor,not not full,include,exclude)
        end
        d.IsRecognizedName=function(...) return C_AutoComplete.IsRecognizedName(...) end
        d.GetAutoCompletePresenceID=function(name) return C_AutoComplete.GetAutoCompletePresenceID(name) end
    end
    def("C_AutoComplete.GetAutoCompletePresenceID", function(_, name)
        if type(name) ~= "string" or name == "" then return end
        local wanted = name:lower()
        for _, friend in ipairs(bnet()) do
            local tag = _G.BNet_GetTruncatedBattleTag(friend.battleTag)
            if tag:lower() == wanted or (friend.accountName or ""):lower() == wanted then
                return friend.bnetAccountID
            end
        end
    end)
    def("C_BattleNet.GetAccountInfoByID", function(_, id)
        for _, a in ipairs(bnet()) do if a.bnetAccountID == id then return accountInfo(a) end end
    end)
    def("C_BattleNet.GetFriendNumGameAccounts", function(_, i) local a = bnet()[i]; return a and #list(a.games) or 0 end)
    d.BNGetNumFriendGameAccounts = d["C_BattleNet.GetFriendNumGameAccounts"]
    def("C_BattleNet.GetFriendGameAccountInfo", function(_, i, j) local a = bnet()[i]; local g = a and list(a.games)[j]; if g then return gameInfo(g) end end)
    def("C_BattleNet.GetGameAccountInfoByID", function(_, id)
        for _, a in ipairs(bnet()) do for _, g in ipairs(list(a.games)) do if g.gameAccountID == id then return gameInfo(g) end end end
    end)
    def("C_BattleNet.GetGameAccountInfoByGUID", function(_, guid)
        for _, a in ipairs(bnet()) do for _, g in ipairs(list(a.games)) do if g.playerGuid == guid then return gameInfo(g) end end end
    end)

    -- BattleNetDocumentation and Deprecated_BattleNet. A character GUID can identify a
    -- secondary game account. Whispers use the parent account, invitations a game ID.
    do
        d["C_BattleNet.GetAccountInfoByGUID"] = function(guid)
            if guid then
                for _, a in ipairs(bnet()) do
                    for _, g in ipairs(list(a.games)) do
                        if g.playerGuid == guid then
                            local info = accountInfo(a)
                            info.gameAccountInfo = gameInfo(g)
                            return info
                        end
                    end
                end
            end
            return nil
        end
        d["C_BattleNet.IsGameAccountOnSameRealm"] = function(id)
            local g = d["C_BattleNet.GetGameAccountInfoByID"](id)
            return g ~= nil and g.realmID == d.GetRealmID()
        end
        -- Classic FriendsFrame passes a game account ID. Camelot passes an account record.
        d.CanCooperateWithGameAccount = function(account)
            if type(account) == "number" then
                local g = d["C_BattleNet.GetGameAccountInfoByID"](account)
                return g ~= nil and (g.realmID or 0) > 0 and g.factionName == d.UnitFactionGroup("player")
            end
            local g = account and account.gameAccountInfo
            return g ~= nil and g.hasRealmInfo == true and g.factionName == d.UnitFactionGroup("player")
        end
        local function invite(id, request, roles)
            if id == nil then return end
            local g = d["C_BattleNet.GetGameAccountInfoByID"](id)
            if not g or not g.isOnline or S.social.connected == false then return end
            S.social.gameInvites = S.social.gameInvites or {}
            local entry = roles or {}
            entry.gameAccountID, entry.request = id, request
            table.insert(S.social.gameInvites, entry)
        end
        d["C_BattleNet.InviteFriend"] = function(id) invite(id, false) end
        d.BNInviteFriend = d["C_BattleNet.InviteFriend"]
        d.BNRequestInviteFriend = function(id) invite(id, true) end
        if client == "forever" then
            -- QuestSession.lua confirms a request to join with the selected roles.
            d.ConfirmBNRequestInviteFriend = function(id, tank, healer, dps)
                invite(id, true, { tank = tank == true, healer = healer == true, dps = dps == true })
            end
        end
        -- BattleNetDocumentation, FriendsListTemplates and Deprecated_BattleNet.
        -- Account mutations take a Battle.net ID. Search returns friend indices.
        local function installBattleNet()
            local function api(name, fn) d["C_BattleNet." .. name] = fn end
            local function social() S.social = S.social or {}; return S.social end
            local function account(id) return bnet()[d.BNGetFriendIndex(id)] end
            local function append(key, row)
                local s = social()
                s[key] = s[key] or {}
                s[key][#s[key] + 1] = row
            end
            api("AreRealIDFriendsEnabled", function() return (social().self or {}).isRealIDEnabled == true end)
            api("IsBattleNetFriendsListSupported", function() return social().friendsListSupported ~= false end)
            api("IsBattleNetFriendsListEnabled", function()
                return social().friendsListSupported ~= false and d.BNFeaturesEnabled() and social().friendsListEnabled ~= false
            end)
            for name, key in pairs({ AreFriendTagsEnabled = "friendTagsEnabled", AreTitleFriendsEnabled = "titleFriendsEnabled",
                AreTitleFriendCustomNamesEnabled = "titleFriendCustomNamesEnabled", AreHighResTexturesInstalled = "highResTextures",
                CanToggleHighResTexturesWithoutClientReload = "canToggleHighResTextures" }) do
                api(name, function() return social()[key] == true end)
            end
            api("InstallHighResTextures", function() social().highResTextures = true end)
            api("IsFriendTagSupportedForCurrentGameType", function(tag)
                if social().supportedTags then return social().supportedTags[tag] == true end
                for _, id in pairs(_G.Enum.BattleNetFriendTag) do if tag == id then return true end end
                return false
            end)
            for name, key in pairs({ SetAFK = "isAFK", SetDND = "isDND", SetAppearOffline = "appearOffline" }) do
                api(name, function(value)
                    if not d.BNConnected() then return end
                    S.social.self = S.social.self or {}
                    local a = S.social.self
                    if (a[key] == true) == value then return end
                    a[key] = value
                    if value and key == "isDND" then a.isAFK = false end
                    if value and key == "isAFK" then a.isDND = false end
                    fire("BN_INFO_CHANGED")
                end)
            end
            api("GetFriendInviteInfo", function(i) return copy(list(social().invites)[i]) end)
            d.BNGetFriendInviteInfo = function(i)
                local r = list(social().invites)[i]
                if r then return r.inviteID, r.accountName, r.friendLevel == 1, nil, r.creationTimestamp end
            end
            api("GetFriendLevelFromInviteText", function(text)
                local level = _G.Enum.BattleNetFriendLevel
                if text:find("@", 1, true) then return level.RealID end
                if text:find("#", 1, true) then return level.BattleTag end
                return level.Title
            end)
            api("BNCheckBattleTagInviteToRecentAlly", function(guid)
                social().pendingInvite = guid and { guid = guid, friendLevel = 1 } or nil
            end)
            api("BNCheckTitleFriendInviteToUnit", function(unit)
                local guid = _G.UnitGUID(unit)
                social().pendingInvite = guid and { guid = guid, friendLevel = 3 } or nil
            end)
            api("SendVerifiedBattleNetFriendInvite", function()
                local r = social().pendingInvite
                if not r or not d.BNConnected() then return end
                append("sentInvites", r)
                social().pendingInvite = nil
            end)
            api("SendTitleFriendInviteByName", function(name)
                if d.BNConnected() and name and name ~= "" then append("sentInvites", { name = name, friendLevel = 3 }) end
            end)
            api("GetDefaultTitleWhisperTarget", function(id)
                local a = account(id)
                if a and a.friendLevel == 3 then return a.whisperTarget or (list(a.games)[1] or {}).characterName end
            end)
            api("GetCustomTitleFriendName", function(id) return (account(id) or {}).customName end)
            for name, key in pairs({ SetCustomTitleFriendName = "customName", SetFriendTags = "friendTags" }) do
                api(name, function(id, value)
                    local i = d.BNGetFriendIndex(id)
                    if not i or key == "customName" and bnet()[i].friendLevel ~= 3 then return end
                    if value == "" then value = nil end
                    bnet()[i][key] = copy(value)
                    fire("BN_FRIEND_INFO_CHANGED", i)
                end)
            end
            local function matches(a, filter)
                local online = bnOnline(a) and not a.appearOffline
                if filter.isOnline or filter.isOffline or filter.isDND or filter.isAFK then
                    local key = not online and "isOffline" or a.isDND and "isDND" or a.isAFK and "isAFK" or "isOnline"
                    if not filter[key] then return false end
                end
                if filter.isInQueue and not a.isInQueue or filter.isAvailableForQueue and not a.isAvailableForQueue then return false end
                for _, tag in ipairs(filter.tags or {}) do
                    local found = false
                    for _, id in ipairs(a.friendTags or {}) do if id == tag then found = true; break end end
                    if not found then return false end
                end
                local text = lower(filter.searchText)
                if not text or text == "" then return true end
                for _, key in ipairs({ "accountName", "battleTag", "customName", "note" }) do
                    if (lower(a[key]) or ""):find(text, 1, true) then return true end
                end
                for _, game in ipairs(list(a.games)) do
                    if (lower(game.characterName) or ""):find(text, 1, true) then return true end
                end
                return false
            end
            api("SearchFriends", function(filter)
                local out = {}
                for i, a in ipairs(bnet()) do if matches(a, filter) then out[#out + 1] = i end end
                return out
            end)
            local function blocked(id)
                for i, r in ipairs(list(social().blocked)) do if r.bnetAccountID == id then return i end end
            end
            d.BNIsBlocked = function(id) return blocked(id) ~= nil end
            d.BNGetNumBlocked = function() return #list(social().blocked) end
            -- FriendsFrame_SelectSquelched uses a row index, independent of character ignores.
            d.BNGetSelectedBlock = function() return social().selectedBlock or 0 end
            d.BNSetSelectedBlock = function(i) social().selectedBlock = list(social().blocked)[i] and i or 0 end
            d.BNGetBlockedInfo = function(i)
                local r = list(social().blocked)[i]
                if r then return r.bnetAccountID, r.accountName end
            end
            d.BNSetBlocked = function(id, block)
                local i = blocked(id)
                if not id or (i ~= nil) == block then return end
                if block then
                    local a = account(id) or {}
                    append("blocked", { bnetAccountID = id, accountName = a.accountName or a.battleTag })
                else
                    local s = social()
                    table.remove(s.blocked, i)
                    if (s.selectedBlock or 0) >= i then s.selectedBlock = s.selectedBlock - 1 end
                end
                fire("BN_BLOCK_LIST_UPDATED")
            end
            api("SetBlocked", d.BNSetBlocked)
            api("SendGameData", function(id, prefix, data)
                local r = _G.Enum.SendAddonMessageResult
                if type(prefix) ~= "string" or #prefix == 0 or #prefix > 16 then return r.InvalidPrefix end
                if type(data) ~= "string" or #data > 255 then return r.InvalidMessage end
                if d["C_ChatInfo.AreOutgoingAddonChatMessagesRestricted"]() or st.capi.get().flags.chatLockdown then
                    return r.AddOnMessageLockdown
                end
                local game = d["C_BattleNet.GetGameAccountInfoByID"](id)
                if not d.BNConnected() or not game or not game.isOnline then return r.TargetOffline end
                append("gameData", { gameAccountID = id, prefix = prefix, data = data })
                return r.Success
            end)
            d.BNSendGameData = function(...) d["C_BattleNet.SendGameData"](...) end
        end
        installBattleNet()
        d["C_BattleNet.SetCustomMessage"] = function(text)
            if not d.BNConnected() then return false end
            S.social.self = S.social.self or {}
            local a = S.social.self
            if a.customMessage ~= text then
                a.customMessage = text
                fire("BN_CUSTOM_MESSAGE_CHANGED", a.bnetAccountID)
            end
            return true
        end
    end

    local function quickJoinEnabled(social)
        return social.quickJoinSupported == true and social.quickJoinEnabled == true
    end
    -- SocialQueueDocumentation: nil for an unknown group, empty lists for a known
    -- group with no members or queues. Filters are independent in GetAllGroups.
    do
        d["C_SocialUI.IsSystemEnabled"] = function() return (S.social or {}).socialUIEnabled == true end
        d["C_SocialQueue.IsSystemSupported"] = function() return (S.social or {}).quickJoinSupported == true end
        d["C_SocialQueue.IsSystemEnabled"] = function()
            return quickJoinEnabled(S.social or {})
        end
        local function groups() return list((S.social or {}).groups) end
        local function group(id)
            for _, g in ipairs(groups()) do if g.groupGUID == id then return g end end
        end
        d["C_SocialQueue.GetAllGroups"] = function(allowNonJoinable, allowNonQueued)
            local out = {}
            for _, g in ipairs(groups()) do
                if (allowNonJoinable or g.canJoin) and (allowNonQueued or #list(g.queues) > 0) then out[#out + 1] = g.groupGUID end
            end
            return out
        end
        d["C_SocialQueue.GetGroupMembers"] = function(id) local g = group(id); if g then return copy(list(g.members)) end end
        d["C_SocialQueue.GetGroupQueues"] = function(id) local g = group(id); if g then return copy(list(g.queues)) end end
        d["C_SocialQueue.GetGroupForPlayer"] = function(guid)
            for _, g in ipairs(groups()) do
                for _, m in ipairs(list(g.members)) do if m.guid == guid then return g.groupGUID, g.isSoloQueueParty == true end end
            end
        end
        d["C_SocialQueue.GetGroupInfo"] = function(id)
            local g = group(id)
            if g then
                return g.canJoin == true, #list(g.queues), g.needTank == true, g.needHealer == true, g.needDamage == true,
                    g.isSoloQueueParty == true, g.questSessionActive == true, g.leaderGUID
            end
        end
        if client == "forever" then
            d.ShouldDisplayRaidRolesInSocialFrame = function() return (S.social or {}).displayRaidRoles == true end
            d.ShouldDisplayStoryModeTooltipInSocialFrame = function()
                return (S.social or {}).displayStoryModeTooltip == true
            end
            -- A fixture supplies the request result. The model only records
            -- what the client asked for and leaves the group unchanged.
            d["C_SocialQueue.RequestToJoin"] = function(id, tank, healer, damage)
                local g = group(id)
                if not g then return false end
                g.lastJoinRequest = { applyAsTank = tank == true, applyAsHealer = healer == true, applyAsDamage = damage == true }
                return g.requestSuccessful == true
            end
            d["C_SocialQueue.SignalToastDisplayed"] = function(id, priority)
                local g = group(id)
                if g and type(priority) == "number" and priority > -math.huge and priority < math.huge then
                    g.lastToastPriority = priority
                end
            end
        end
    end

    -- FriendList, Club and ClubFinder documentation. Applications stay pending
    -- until the fixture supplies a server response or new subscriptions.
    do
        local function social() S.social = S.social or {}; return S.social end
        d["C_FriendList.ShowFriends"] = function() fire("FRIENDLIST_UPDATE") end
        d["C_FriendList.GetNumIgnores"] = function() return #list(social().ignores) end
        d["C_FriendList.GetIgnoreName"] = function(index) return list(social().ignores)[index] end
        local function installIdentity()
            local function player(loc)
                if type(loc) ~= "table" then return end
                local id = loc.guid or loc.communityClubInviterGUID
                if loc.chatLineID then
                    id = ((st.capi.get().chat.lines or {})[loc.chatLineID] or {}).guid
                elseif loc.voiceMemberID and _G.C_VoiceChat and _G.C_VoiceChat.GetMemberInfo then
                    id = (_G.C_VoiceChat.GetMemberInfo(loc.voiceMemberID, loc.voiceChannelID) or {}).guid
                elseif loc.communityClubID and loc.communityStreamID and _G.C_Club and _G.C_Club.GetMessageInfo then
                    local msg = _G.C_Club.GetMessageInfo(loc.communityClubID, loc.communityStreamID,
                        { epoch = loc.communityEpoch, position = loc.communityPosition })
                    id = msg and msg.author and msg.author.guid
                end
                local r = unitRec(loc.unit) or byGuid(id)
                if r then
                    if r.player then return r end
                elseif id and id ~= "" then
                    for _, f in ipairs(friends()) do if f.guid == id then return f end end
                end
            end
            local function home() return realm(S.player.realm or p.realm) end
            local function key(name)
                local n, server = (lower(name) or ""):match("^([^%-]+)%-?(.*)$")
                if n then return n .. "-" .. (server == "" and home() or realm(server)) end
            end
            local function sex(r) if r and r.sex then return r.sex - 2 end end
            local function api(name, fn) d["C_PlayerInfo." .. name] = fn end
            api("IsConnected", function(loc) local r = player(loc); return r ~= nil and r.connected ~= false end)
            api("GetName", function(loc) local r = player(loc); if r then return r.name end end)
            api("GetRace", function(loc)
                local r = player(loc)
                if r and r.guid == guid and not r.raceID then return select(3, _G.UnitRace("player")) end
                if r then return r.raceID end
            end)
            api("GetClass", function(loc)
                local r = player(loc)
                if r and r.class then return classLocal(r.class), r.class, CLASS_ID[r.class] end
            end)
            api("GetSex", function(loc) return sex(player(loc)) end)
            api("UnitIsSameServer", function(loc)
                local r = player(loc)
                return r ~= nil and (not r.realm or r.realm == "" or realm(r.realm) == home())
            end)
            api("GetPlayerCharacterData", function()
                local name, file = _G.UnitRace("player")
                return { name = name, fileName = file, sex = sex(S.player), alternateFormRaceData = copy(S.player.alternateFormRaceData),
                    createScreenIconAtlas = S.player.createScreenIconAtlas }
            end)
            api("GetAlternateFormInfo", function()
                return S.player.alternateFormRaceData ~= nil or S.player.hasAlternateForm == true, S.player.inAlternateForm == true
            end)
            api("IsDisplayRaceNative", function() return not S.player.inAlternateForm and S.player.displayRaceNative ~= false end)
            api("GetDisplayID", function() return S.player.displayID or S.player.nativeDisplayID end)
            api("GetNativeDisplayID", function() return S.player.nativeDisplayID end)
            api("HasVisibleInvSlot", function(slot) return S.equipment[slot] ~= nil and not list(S.player.hiddenSlots)[slot] end)
            for name, field in pairs({ IsMirrorImage = "mirrorImage", IsSelfFoundActive = "selfFound", IsXPUserDisabled = "xpDisabled",
                IsPlayerInRPE = "inRPE", IsPlayerNPERestricted = "npeRestricted", CanPlayerUseAreaLoot = "areaLoot",
                HasAccountInventoryLock = "accountInventoryLock", IsAccountBankEnabled = "accountBank", IsCharacterBankEnabled = "characterBank",
                IsPlayerInTimerunningHeroicWorldTier = "timerunningHeroic", IsReturningCharacter = "returningCharacter",
                IsTradingPostAvailable = "tradingPost", IsTravelersLogAvailable = "travelersLog", IsTutorialsTabAvailable = "tutorialsTab" }) do
                api(name, function() return S.player[field] == true end)
            end
            api("GetInstancesUnlockedAtLevel", function(level, raid)
                return copy((list(S.player.unlockedInstances)[level] or {})[raid and "raids" or "dungeons"] or {})
            end)
            api("IsExpansionLandingPageUnlockedForPlayer", function(id) return list(S.player.unlockedExpansions)[id] == true end)
            for _, field in ipairs({ "npe", "npeV2" }) do
                api(field == "npe" and "IsPlayerEligibleForNPE" or "IsPlayerEligibleForNPEv2", function()
                    return S.player[field] == true, S.player[field .. "Reason"] or ""
                end)
            end

            local function friend(name, fn) d["C_FriendList." .. name] = fn end
            local function find(rows, name)
                local k = key(name)
                if not k then return end
                for i, row in ipairs(rows) do
                    if key(type(row) == "table" and row.name or row) == k then return i end
                end
            end
            local function full(r)
                if r and r.name then return r.name .. (r.realm and r.realm ~= "" and "-" .. r.realm or "") end
            end
            local function ignored(name) return find(list(social().ignores), name) ~= nil end
            friend("IsOnIgnoredList", ignored)
            friend("IsIgnored", function(name) return ignored(full(unitRec(name)) or name) end)
            friend("IsIgnoredByGuid", function(id) return ignored(full(player({ guid = id }))) end)
            for _, kind in ipairs({ "Friend", "Ignore" }) do
                local isFriend = kind == "Friend"
                local rows, selected = isFriend and "friends" or "ignores", "selected" .. kind
                local event = isFriend and "FRIENDLIST_UPDATE" or "IGNORELIST_UPDATE"
                local function add(name, notes)
                    local s = social()
                    s[rows] = s[rows] or {}
                    if not key(name) or find(s[rows], name) then return false end
                    local row = name
                    if isFriend then
                        row = { name = name, notes = notes }
                        local r = unitRec("target")
                        if r and r.player and key(full(r)) == key(name) then
                            row.guid, row.connected, row.level = r.guid, r.connected ~= false, r.level
                            row.className = r.class and classLocal(r.class)
                        end
                    end
                    table.insert(s[rows], row)
                    fire(event)
                    return true
                end
                local function remove(i)
                    local s = social()
                    if not list(s[rows])[i] then return false end
                    table.remove(s[rows], i)
                    if (s[selected] or 0) >= i then s[selected] = s[selected] - 1 end
                    fire(event)
                    return true
                end
                friend("Add" .. kind, isFriend and function(name, notes) add(name, notes) end or add)
                friend("GetSelected" .. kind, function() return social()[selected] or 0 end)
                friend("SetSelected" .. kind, function(i) social()[selected] = list(social()[rows])[i] and i or 0 end)
                local del = isFriend and "RemoveFriend" or "DelIgnore"
                friend(del .. "ByIndex", function(i) remove(i) end)
                friend(del, function(name) return remove(find(list(social()[rows]), name)) end)
                friend(isFriend and "AddOrRemoveFriend" or "AddOrDelIgnore", function(name, notes)
                    local i = find(list(social()[rows]), name)
                    if i then remove(i) else add(name, notes) end
                end)
            end
            friend("SetFriendNotesByIndex", function(i, notes)
                local f = friends()[i]
                if f then d["C_FriendList.SetFriendNotes"](f.name, notes) end
            end)
            friend("GetWhoRaceFilters", function() return copy(social().whoRaceFilters or {}) end)
            friend("IsLegacyFriendSystemEnabled", function() return social().legacyFriends ~= false end)
            friend("SetWhoToUi", function(enabled) social().whoToUi = enabled end)
            local fields = { name = "fullName", guild = "fullGuildName", race = "raceStr", class = "classStr", zone = "area", level = "level" }
            local tags = { n = "name", g = "guild", r = "race", c = "class", z = "zone" }
            local function matches(r, query, filters)
                for _, field in ipairs({ "classID", "raceID", "uiMapID" }) do
                    local ids = list(filters[field .. "s"])
                    local found = #ids == 0
                    for _, id in ipairs(ids) do if id == r[field] then found = true end end
                    if not found then return false end
                end
                for token in query:gmatch("%S+") do
                    local tag, value = token:match("^(%a)%-(.*)$")
                    local lo, hi = token:match("^(%d+)%-(%d+)$")
                    if lo then
                        if not r.level or r.level < tonumber(lo) or r.level > tonumber(hi) then return false end
                    elseif tag == "x" then
                        if lower(r.fullName) ~= value then return false end
                    elseif tags[tag] then
                        if not (lower(r[fields[tags[tag]]]) or ""):find(value, 1, true) then return false end
                    else
                        local found = false
                        for _, field in pairs(fields) do
                            if (lower(r[field]) or ""):find(token, 1, true) then found = true end
                        end
                        if not found then return false end
                    end
                end
                return true
            end
            friend("SendWho", function(query, _, filters)
                local s = social()
                s.whoDirectory = s.whoDirectory or s.who or {}
                s.who = {}
                for _, r in ipairs(s.whoDirectory) do
                    if matches(r, lower(query) or "", filters or {}) then table.insert(s.who, r) end
                end
                s.totalWho = #s.who
                if s.whoToUi then fire("WHO_LIST_UPDATE") end
            end)
            friend("SortWho", function(sort, asc)
                local s, field = social(), fields[lower(sort)]
                if not field then return end
                if asc == nil then asc = field ~= s.whoSort or not s.whoAsc end
                s.whoSort, s.whoAsc = field, asc
                table.sort(list(s.who), function(a, b)
                    local x, y = a[field], b[field]
                    if field ~= "level" then x, y = lower(x), lower(y) end
                    if x == y then return (a.fullName or "") < (b.fullName or "") end
                    if not x or not y then return y == nil end
                    if asc then return x < y end
                    return x > y
                end)
            end)
        end
        installIdentity()
        d["C_Club.GetSubscribedClubs"] = function() return copy(list(social().clubs)) end
        d["C_Club.IsEnabled"] = function() return social().clubsEnabled == true end
        d.IsCommunitiesUIDisabledByTrialAccount = function()
            return d.IsTrialAccount() or (not d["C_Club.IsEnabled"]() and d.IsVeteranTrialAccount() and not d.IsInGuild())
        end
        local function installFinder()
            -- ClubFinderDocumentation and Blizzard_Communities/ClubFinder.lua. The fixture
            -- holds server records. Queries populate independent, disposable client views.
            local function finder()
                local s = social()
                s.finder = s.finder or {}
                return s.finder
            end
            local function api(name, fn) d["C_ClubFinder." .. name] = fn end
            local function posting(key, id)
                if id == nil then return end
                for _, row in ipairs(finder().postings or {}) do if row[key] == id then return row end end
            end
            local function byGUID(guid) return posting("clubFinderGUID", guid) end
            local function kind(r) return r and (r.isGuild and 1 or 2) or 0 end
            local function member(id)
                for _, c in ipairs(social().clubs or {}) do if c.clubId == id then return c end end
            end
            local function enabled()
                local f = finder()
                if f.enabled ~= nil then return f.enabled end
                return social().clubsEnabled == true
            end
            api("IsEnabled", enabled)
            api("ShouldShowClubFinder", function() return enabled() and finder().visible ~= false end)
            api("IsCommunityFinderEnabled", function() return enabled() and finder().communitiesEnabled ~= false end)
            api("GetClubFinderDisableReason", function() return finder().disableReason end)
            api("IsValidSearchString", function(text)
                return type(text) == "string" and not text:find("%c") and not (finder().invalidSearches or {})[text]
            end)
            -- ClubFinderSettingFlags are indices. ClubSettingsInfo is a fresh boolean table.
            local fields = { "playStyleDungeon", "playStyleRaids", "playStylePvp", "playStyleRP", "playStyleSocial",
                "sizeSmall", "sizeMedium", "sizeLarge", "roleTank", "roleHealer", "roleDps", "enableListing",
                "maxLevelOnly", "autoAccept", [18] = "sortRelevance", [19] = "sortMembers", [20] = "sortNewest" }
            local function has(mask, i) return bit.band(mask or 0, bit.lshift(1, i)) ~= 0 end
            local function settings(mask)
                local t = { crossFaction = finder().crossFaction == true }
                for i, field in pairs(fields) do t[field] = has(mask, i) end
                return t
            end
            local function toggle(key)
                return function(i, on)
                    local f, mask = finder(), bit.lshift(1, i)
                    local old = f[key] or 0
                    if on and i >= 18 and i <= 20 then old = bit.band(old, bit.bnot(bit.lshift(7, 18))) end
                    f[key] = on and bit.bor(old, mask) or bit.band(old, bit.bnot(mask))
                end
            end
            api("SetPlayerApplicantSettings", toggle("filters"))
            api("SetRecruitmentSettings", toggle("flags"))
            api("SetAllRecruitmentSettings", function(v) finder().flags = v end)
            api("GetClubRecruitmentSettings", function() return settings(finder().flags) end)
            api("GetPlayerApplicantSettings", function() return settings(finder().filters) end)
            api("SetRecruitmentLocale", function(v) finder().locale = v end)
            api("SetPlayerApplicantLocaleFlags", function(v) finder().locales = v end)
            api("GetPlayerApplicantLocaleFlags", function() return finder().locales or 0 end)
            api("CheckAllPlayerApplicantSettings", function() finder().filters = bit.bor(finder().filters or 0, 4094) end)
            api("GetPlayerSettingsFocusFlagsSelectedCount", function()
                local n = 0
                for i = 1, 5 do if has(finder().filters, i) then n = n + 1 end end
                return n
            end)
            api("GetFocusIndexFromFlag", function(mask)
                for i = 1, 5 do if has(mask, i) then return i end end
                return 0
            end)
            api("IsListingEnabledFromFlags", function(mask) return has(mask, 12) end)
            api("GetClubTypeFromFinderGUID", function(guid) return kind(byGUID(guid)) end)
            api("GetPostingIDFromClubFinderGUID", function(guid)
                local r = byGUID(guid)
                if r then return r.postingID end
            end)
            local function statusFlags(id)
                local r = posting("postingID", id) or posting("clubId", id)
                return r and r.postingFlags or {}
            end
            local function contains(rows, v)
                for _, id in ipairs(rows or {}) do if id == v then return true end end
                return false
            end
            api("GetStatusOfPostingFromClubId", function(id) return copy(statusFlags(id)) end)
            api("IsPostingBanned", function(id) return contains(statusFlags(id), 5) end)
            api("HasPostingBeenDelisted", function(id) return contains(statusFlags(id), 8) end)
            local function cache(r)
                local f = finder()
                if not f.cached then return end
                f.cached[r.clubId] = true
            end
            local function cached(r)
                if r and (finder().cached == nil or finder().cached[r.clubId]) then return copy(r) end
            end
            api("GetRecruitingClubInfoFromClubID", function(id) return cached(posting("clubId", id)) end)
            api("GetRecruitingClubInfoFromFinderGUID", function(guid) return cached(byGUID(guid)) end)
            api("LookupClubPostingFromClubFinderGUID", function(guid, linked)
                local r = byGUID(guid)
                if r then
                    cache(r)
                    if linked then fire("CLUB_FINDER_LINKED_CLUB_RETURNED", copy(r)) end
                end
            end)
            api("RequestPostingInformationFromClubId", function(id)
                local r = posting("clubId", id)
                if not r then return false end
                cache(r)
                -- The settings dialog starts listening for this response after the call returns.
                local requestType = kind(r)
                _G.C_Timer.After(0, function() fire("CLUB_FINDER_RECRUITMENT_POST_RETURNED", requestType) end)
                return true
            end)
            api("RequestSubscribedClubPostingIDs", function()
                local ids = {}
                for _, r in ipairs(finder().postings or {}) do
                    if member(r.clubId) then cache(r); ids[#ids + 1] = r.clubFinderGUID end
                end
                fire("CLUB_FINDER_POST_UPDATED", ids)
            end)
            api("ResetClubPostingMapCache", function() finder().cached = {} end)
            local function matches(r, text, specs)
                if contains(r.postingFlags, 5) or contains(r.postingFlags, 8) then return false end
                if not (r.name or ""):lower():find(text, 1, true) then return false end
                if r.recruitmentFlags then
                    if not has(r.recruitmentFlags, 12) then return false end
                    for _, mask in ipairs({ 62, 448, 3584 }) do
                        local wanted = bit.band(finder().filters or 0, mask)
                        if wanted ~= 0 and bit.band(wanted, r.recruitmentFlags) == 0 then return false end
                    end
                end
                if r.localeSet and (finder().locales or 0) ~= 0 and not has(finder().locales, r.recruitmentLocale) then return false end
                if not specs or #specs == 0 or #(r.recruitingSpecIds or {}) == 0 then return true end
                for _, id in ipairs(specs) do if contains(r.recruitingSpecIds, id) then return true end end
                return false
            end
            local function page(k, first, size)
                local q = (finder().queries or {})[k]
                if not q then return end
                for i = math.max(1, first), math.min(#q.all, first + size - 1) do
                    local r = q.all[i]
                    if not q.seen[i] then
                        q.seen[i] = true
                        q.loaded[#q.loaded + 1] = r
                        cache(r)
                    end
                end
                fire("CLUB_FINDER_CLUB_LIST_RETURNED", k)
            end
            api("RequestClubsList", function(guild, text, specs)
                local f, k = finder(), guild and 1 or 2
                local q = { all = {}, loaded = {}, seen = {} }
                f.queries = f.queries or {}
                f.queries[k] = q
                text = (text or ""):lower()
                for _, r in ipairs(f.postings or {}) do
                    if kind(r) == k and matches(r, text, specs) then q.all[#q.all + 1] = r end
                end
                local key = has(f.filters, 19) and "numActiveMembers" or has(f.filters, 20) and "lastUpdatedTime"
                if key then table.sort(q.all, function(a, b) return (a[key] or 0) > (b[key] or 0) end) end
                page(k, 1, f.pageSize or #q.all)
            end)
            for k, name in ipairs({ "Guild", "Community" }) do
                api("RequestNext" .. name .. "Page", function(first, size) page(k, first, size) end)
                api("GetTotalMatching" .. name .. "ListSize", function()
                    local q = (finder().queries or {})[k]
                    return q and #q.all or 0
                end)
                api("ReturnMatching" .. name .. "List", function()
                    local q = (finder().queries or {})[k]
                    return q and copy(q.loaded) or {}
                end)
            end
            local function status(guid)
                local a = list(social().applications)[guid]
                return a and a.status or 0
            end
            local function applied(guid) local n = status(guid); return n == 1 or clubInvited(n) end
            api("GetPlayerClubApplicationStatus", status)
            api("HasAlreadyAppliedToLinkedPosting", applied)
            api("DoesPlayerBelongToClubFromClubGUID", function(guid)
                local r = byGUID(guid)
                return r ~= nil and member(r.clubId) ~= nil
            end)
            local function changed(guid)
                fire("CLUB_FINDER_APPLICATIONS_UPDATED", kind(byGUID(guid)), { guid })
            end
            api("RequestMembershipToClub", function(guid, comment, specIDs)
                if applied(guid) or status(guid) == 5 then return end
                local s = social()
                s.applications = s.applications or {}
                s.applications[guid] = { status = 1, comment = comment, specIDs = copy(specIDs) }
                changed(guid)
            end)
            api("CancelMembershipRequest", function(guid)
                if status(guid) == 1 then social().applications[guid].status = 7; changed(guid) end
            end)
            api("ApplicantDeclineClubInvite", function(guid)
                if clubInvited(status(guid)) then social().applications[guid].status = 3; changed(guid) end
            end)
            api("ApplicantAcceptClubInvite", function(guid)
                local r, s = byGUID(guid), social()
                if not r or not clubInvited(status(guid)) then return end
                s.applications[guid].status = 5
                st.capi.joinClub(r.club or { clubId = r.clubId, name = r.name, clubType = r.isGuild and 2 or 1 })
                changed(guid)
                fire("CLUB_FINDER_MEMBERSHIP_LIST_CHANGED")
            end)
            local function applications(k)
                local out = {}
                for _, r in ipairs(finder().postings or {}) do
                    local n = status(r.clubFinderGUID)
                    if (not k and clubInvited(n)) or (kind(r) == k and n == 1) then out[#out + 1] = copy(r) end
                end
                return out
            end
            api("PlayerGetClubInvitationList", function() return applications() end)
            api("PlayerRequestPendingClubsList", function(k)
                local f = finder()
                f.pending = bit.bor(f.pending or 0, k)
                fire("CLUB_FINDER_PLAYER_PENDING_LIST_RECIEVED", k)
            end)
            for k, name in ipairs({ "Guilds", "Communities" }) do
                api("PlayerReturnPending" .. name .. "List", function()
                    local requested = finder().pending
                    if bit.band(requested or 0, k) ~= 0 then return applications(k) end
                    return {}
                end)
            end
            api("PostClub", function(id, level, name, comment, avatar, specs, k, cross)
                local f, r = finder(), posting("clubId", id)
                if not member(id) or f.disableReason or (r and contains(r.postingFlags, 5)) then return false end
                if not r then
                    f.postings = f.postings or {}
                    r = { clubId = id, clubFinderGUID = "ClubFinder-" .. id }
                    f.postings[#f.postings + 1] = r
                end
                r.name, r.comment, r.emblemInfo, r.minILvl = name, comment, avatar, level
                r.recruitmentFlags, r.recruitingSpecIds, r.isGuild = f.flags or 0, copy(specs), k == 1
                r.localeSet, r.recruitmentLocale, r.isCrossFaction = f.locale ~= nil, f.locale, cross
                cache(r)
                fire("CLUB_FINDER_POST_UPDATED", { r.clubFinderGUID })
                return true
            end)
            api("RequestApplicantList", function(k)
                local f = finder()
                f.loaded = f.loaded or {}
                for id in pairs(f.applicants or {}) do
                    if k == 3 or kind(posting("clubId", id)) == k then f.loaded[id] = true end
                end
                fire("CLUB_FINDER_RECRUITS_UPDATED", k)
            end)
            local function applicants(id, history)
                local f, out = finder(), {}
                if (f.loaded or {})[id] then
                    for _, a in ipairs(f.applicants[id]) do
                        if (a.closed == true) == history then out[#out + 1] = copy(a) end
                    end
                end
                return out
            end
            api("ReturnClubApplicantList", function(id) return applicants(id, false) end)
            api("ReturnPendingClubApplicantList", function(id) return applicants(id, true) end)
            local function applicant(guid, player)
                local r = byGUID(guid)
                for _, a in ipairs(r and (finder().applicants or {})[r.clubId] or {}) do
                    if a.playerGUID == player then return a end
                end
            end
            api("RespondToApplicant", function(guid, player, accept, k, name, force, reported)
                local a = applicant(guid, player)
                if not a or a.closed and not force then return end
                a.closed, a.requestStatus, a.reported = true, accept and 4 or 3, reported
                fire("CLUB_FINDER_RECRUITS_UPDATED", k)
            end)
            api("SendChatWhisper", function(guid, player)
                local a = applicant(guid, player)
                if a and a.lookupSuccess ~= false then fire("CLUB_FINDER_CAN_WHISPER_APPLICANT", copy(a)) end
            end)
            local function clearSearch() finder().queries, finder().cached = nil, {} end
            api("ClearClubFinderPostingsCache", clearSearch)
            api("ClearClubApplicantsCache", function() finder().loaded = nil end)
            api("ClearAllFinderCache", function()
                clearSearch()
                finder().loaded, finder().pending = nil, nil
            end)
        end
        installFinder()
    end

    -- Blizzard_GroupFinder/Shared/LFGFrame.lua, RaidFinder.lua and Blizzard_QueueStatusFrame. Random and raid
    -- slots refer to the same dungeon IDs as the queue and proposal. Completion has its own earned rewards.
    do
        local function lfg() return S.lfg or {} end
        local function dungeon(id) return list(lfg().dungeons)[id] end
        local function activeExpiration(expiration)
            if expiration and expiration > now() then return expiration end
        end
        d.GetLFGDeserterExpiration = function() return activeExpiration(lfg().deserterExpiration) end
        d.GetLFGRandomCooldownExpiration = function() return activeExpiration(lfg().randomCooldownExpiration) end
        -- LFDFrame reads the vote and GameDialogDefs supplies a boolean response.
        local function bootProposal()
            local vote = lfg().bootProposal
            if vote and (not vote.expiration or activeExpiration(vote.expiration)) then return vote end
        end
        d.GetLFGBootProposal = function()
            local vote = bootProposal()
            if not vote then return false end
            return true, vote.myVote ~= nil, vote.myVote == true, vote.targetName, vote.totalVotes or 0,
                vote.bootVotes or 0, vote.expiration and vote.expiration - now(), vote.reason
        end
        d.SetLFGBootVote = function(accept)
            local vote = bootProposal()
            if not vote or vote.myVote ~= nil or type(accept) ~= "boolean" then return end
            vote.myVote = accept
            vote.totalVotes = (vote.totalVotes or 0) + 1
            if accept then vote.bootVotes = (vote.bootVotes or 0) + 1 end
            fire("LFG_BOOT_PROPOSAL_UPDATE")
        end
        d.GetLFGRoleUpdate = function()
            local r = lfg().roleCheck
            if not r then return false end
            return true, #list(r.slots), #list(r.members), r.category, r.id, r.battlegroundName ~= nil
        end
        d.GetLFGRoleUpdateSlot = function(i)
            local id = list((lfg().roleCheck or {}).slots)[i]
            local r = dungeon(id)
            if r then return id, r.typeID, r.subtypeID end
        end
        d.GetLFGRoleUpdateBattlegroundInfo = function()
            return (lfg().roleCheck or {}).battlegroundName
        end
        -- LFGConstructDeclinedMessage treats index one as SELF, even when another player leads.
        local function lockFor(locks, id)
            local first, hide = nil, false
            for _, lock in ipairs(list(locks)) do
                if lock.lfgID == id and lock.reason ~= 0 then
                    first, hide = first or lock, hide or lock.hideEntry == true
                end
            end
            return first, hide
        end
        d.GetLFDLockPlayerCount = function() return S.group and #S.group.members + 1 or 1 end
        d.GetLFDLockInfo = function(id, i)
            local name, lock
            if i == 1 then
                name, lock = d.UnitName("player"), lockFor(lfg().locks, id)
            else
                local m = S.group and type(i) == "number" and S.group.members[i-1]
                if not m then return end
                name, lock = m.name, lockFor(m.lfgLocks, id)
            end
            if not lock then return name, 0 end
            return name, lock.reason, lock.subReason1, lock.subReason2, lock.secondReasonID, lock.secondReasonString
        end
        d.IsLFGDungeonJoinable = function(id)
            local row = dungeon(id)
            if not row then return false, false, true, nil end
            local lock, hide = lockFor(lfg().locks, id)
            local player = row.playerEligible ~= false and not lock
            local group = player and row.groupEligible ~= false
            if S.group then
                for _, m in ipairs(S.group.members) do
                    if lockFor(m.lfgLocks, id) then group = false; break end
                end
            end
            return group, player, row.hideIfNotJoinable == true or hide, row.minPlayers
        end
        local function roleLocks(id, role)
            local row = dungeon(id)
            return row and row.roleLocks and row.roleLocks[role] or {}
        end
        d.GetLFDRoleLockInfo = function(id, role) return copy(roleLocks(id, role)) end
        d.GetLFDRoleRestrictions = function(id)
            return #roleLocks(id, 1) > 0, #roleLocks(id, 2) > 0, #roleLocks(id, 3) > 0
        end
        local function inviteSlots() return list((lfg().roleCheck or {}).slots) end
        d.GetLFGInviteRoleAvailability = function(role)
            local slots, locked = inviteSlots(), 0
            for _, id in ipairs(slots) do
                if #roleLocks(id, role) > 0 then locked = locked + 1 end
            end
            return locked == 0 or locked < #slots, locked > 0 and locked < #slots
        end
        d.GetLFGInviteRoleRestrictions = function(role)
            local ids, seen = {}, {}
            for _, id in ipairs(inviteSlots()) do
                for _, row in ipairs(roleLocks(id, role)) do
                    local reason = row.reason_id
                    if not seen[reason] then ids[#ids+1], seen[reason] = reason, true end
                end
            end
            return ids
        end
        -- Keep the original single-queue fixture as the primary row. QueueStatusFrame
        -- also asks for each individual dungeon when multiple slots are active.
        local function queued()
            local state = lfg()
            local rows = {state.queue}
            for _, row in ipairs(state.otherQueues or {}) do rows[#rows+1] = row end
            return rows
        end
        local function queue(category, id)
            local s = lfg()
            local q = s.queue
            if client ~= "forever" then
                if q and q.category == category and (not id or q.id == id) then return q end
                return
            end
            if q and (not category or q.category == category) and (not id or q.id == id) then return q end
            for _, row in ipairs(list(s.otherQueues)) do
                if (not category or row.category == category) and (not id or row.id == id) then return row end
            end
        end
        -- Queue selection alone never identifies the party the player joined.
        d.GetPartyLFGID = function()
            if d.IsPartyLFG() then return lfg().partyID or (S.instance or {}).lfgDungeonID end
        end
        d.GetLFGCategoryForID = function(id)
            local state = lfg()
            local q = client == "forever" and id and queue(nil, id) or state.queue
            if q and q.id == id then return q.category end
            if state.proposal and state.proposal.id == id then return state.proposal.category end
            if id and id == d.GetPartyLFGID() then return (dungeon(id) or {}).category end
        end
        d.IsInLFGDungeon = function()
            local id = d.GetPartyLFGID()
            if not id or (S.instance or {}).lfgDungeonID ~= id then return false end
            local category = d.GetLFGCategoryForID(id)
            return not category or (category ~= _G.LE_LFG_CATEGORY_BATTLEFIELD and category ~= _G.LE_LFG_CATEGORY_WORLDPVP)
        end
        d.IsAllowedToUserTeleport = function()
            return d.GetPartyLFGID() ~= nil and lfg().canTeleport == true
        end
        d.LFGTeleport = function(out)
            if d.IsAllowedToUserTeleport() and out == d.IsInLFGDungeon() then lfg().teleportOut = out end
        end
        d.IsServerControlledBackfill = function() return lfg().serverControlledBackfill == true end
        d.GetLFGReadyCheckUpdate = function()
            local check = lfg().readyCheck
            return check ~= nil, (check or {}).battlegroundName ~= nil
        end
        d.GetLFGReadyCheckUpdateBattlegroundInfo = function() return (lfg().readyCheck or {}).battlegroundName end
        d.CompleteLFGReadyCheck = function(accept)
            if not lfg().readyCheck or type(accept) ~= "boolean" then return end
            lfg().readyCheck = nil
            fire(accept and "LFG_READY_CHECK_PLAYER_IS_READY" or "LFG_READY_CHECK_DECLINED", (d.UnitName("player")))
            fire("LFG_READY_CHECK_HIDE")
        end
        d.IsLFGComplete = function()
            local id, completion = d.GetPartyLFGID(), lfg().completion
            return id ~= nil and completion ~= nil and completion.id == id
        end
        d["C_LFGInfo.GetDungeonInfo"] = function(id)
            local r = dungeon(id)
            if r then return { name = r.name, iconID = r.iconID, link = r.link } end
        end
        d.GetLFGDungeonInfo = function(id)
            local r = dungeon(id)
            if r then
                return r.name, r.typeID, r.subtypeID, r.minLevel, r.maxLevel, r.recLevel, r.minRecLevel, r.maxRecLevel, r.expansionLevel,
                    r.groupID, r.textureFilename or r.iconID, r.difficulty, r.maxPlayers, r.description, r.isHoliday == true, r.bonusRepAmount,
                    r.minPlayers, r.isRandomTimewalker == true, r.mapName, r.minGear, r.isScalingDungeon == true, r.mapID
            end
        end
        local function slot(ids, i)
            local id = list(ids)[i]
            if id and dungeon(id) then return id, d.GetLFGDungeonInfo(id) end
        end
        d.GetNumRandomDungeons = function() return #list(lfg().random) end
        d.GetNumRFDungeons = function() return #list(lfg().raids) end
        d.GetLFGRandomDungeonInfo = function(i) return slot(lfg().random, i) end
        d.GetRFDungeonInfo = function(i) return slot(lfg().raids, i) end
        local function rewards(id, shortage)
            local r = dungeon(id)
            if r then
                if shortage then return list(r.shortages)[shortage] end
                return r.rewards
            end
        end
        d.GetLFGDungeonRewards = function(id)
            local r = rewards(id)
            if r then return r.doneToday == true, r.money or 0, r.moneyVar or 0, r.xp or 0, r.xpVar or 0, #list(r.items), r.spellID end
        end
        d.GetLFGRoleShortageRewards = function(id, i)
            local r = rewards(id, i)
            if r then return r.eligible == true, r.tank == true, r.healer == true, r.damage == true, #list(r.items), r.money or 0, r.xp or 0 end
        end
        local function reward(r, i)
            local item = r and list(r.items)[i]
            if item then return item.name, item.texture, item.quantity, item.isBonus == true, item.rewardType, item.id, item.quality end
        end
        function tipSource.SetLFGDungeonReward(id, i)
            local r = rewards(id)
            return tipSource.item(r and list(r.items)[i])
        end
        function tipSource.SetLFGDungeonShortageReward(id, shortage, i)
            local r = rewards(id, shortage)
            return tipSource.item(r and list(r.items)[i])
        end
        d.GetLFGDungeonRewardInfo = function(id, i) return reward(rewards(id), i) end
        d.GetLFGDungeonShortageRewardInfo = function(id, shortage, i) return reward(rewards(id, shortage), i) end
        if client == "forever" then
            local function rewardLink(r, i)
                local item = r and list(r.items)[i]
                if item then return item.link end
            end
            d.GetLFGDungeonRewardLink = function(id, i) return rewardLink(rewards(id), i) end
            d.GetLFGDungeonShortageRewardLink = function(id, shortage, i) return rewardLink(rewards(id, shortage), i) end
            d.GetLFGDungeonNumEncounters = function(id)
                local r = dungeon(id)
                if not r then return end
                local encounters, done = list(r.encounters), 0
                for _, e in ipairs(encounters) do if e.killed then done = done + 1 end end
                return #encounters, done
            end
            d.GetLFGDungeonEncounterInfo = function(id, i)
                local e = list((dungeon(id) or {}).encounters)[i]
                if e then return e.name, e.texture, e.killed == true end
            end
            d.GetRandomDungeonBestChoice = function() return lfg().bestChoice end
            d.DungeonAppearsInRandomLFD = function(id) return (dungeon(id) or {}).randomCategory end
            d.GetNumDungeonForRandomSlot = function(id)
                local r = dungeon(id)
                if r then return #list(r.pool) end
            end
            d.GetDungeonForRandomSlot = function(id, i) return list((dungeon(id) or {}).pool)[i] end
        end
        do
            local function state()
                S.lfg = S.lfg or {}
                return S.lfg
            end
            local function refill(out, values)
                out = out or {}
                for key in pairs(out) do out[key] = nil end
                for key, value in pairs(values or {}) do out[key] = value end
                return out
            end
            if client == "forever" then
                d.GetLFDChoiceOrder = function()
                    return copy(lfg().choiceOrder or _G.C_LFGInfo.GetAllEntriesForCategory(_G.LE_LFG_CATEGORY_LFD))
                end
                d.GetLFDChoiceEnabledState = function(out) return refill(out, lfg().choices) end
                d.GetLFDChoiceCollapseState = function(out) return refill(out, lfg().collapsed) end
                d.SetLFGDungeonEnabled = function(id, enabled)
                    if not dungeon(id) then return end
                    local s = state()
                    s.choices = s.choices or {}
                    s.choices[id] = enabled == true
                end
                d.SetLFGHeaderCollapsed = function(header, collapsed)
                    local s = state()
                    s.collapsed = s.collapsed or {}
                    s.collapsed[header] = collapsed == true
                    for id, row in pairs(s.dungeons or {}) do
                        if row.groupID == header then s.collapsed[id] = collapsed == true end
                    end
                end
                -- The UI keeps checkbox preferences, pending selections and live queues separate.
                d.ClearAllLFGDungeons = function(category)
                    local s = state()
                    s.selected = s.selected or {}
                    s.selected[category] = {}
                end
                d.SetLFGDungeon = function(category, id)
                    if not dungeon(id) then return end
                    local s = state()
                    if not (s.selected and s.selected[category]) then d.ClearAllLFGDungeons(category) end
                    local ids = s.selected[category]
                    if not _G.tContains(ids, id) then ids[#ids+1] = id end
                end
            end
            d.GetLFGQueuedList = function(category, out)
                out = refill(out)
                for _, row in ipairs(queued()) do
                    if row.category == category then out[row.id] = true end
                end
                return out
            end
            local function publish(rows)
                local s = state()
                s.queue = table.remove(rows, 1)
                s.otherQueues = rows[1] and rows or nil
                fire("LFG_UPDATE")
                fire("LFG_QUEUE_STATUS_UPDATE")
            end
            if client == "forever" then
                local function join(category, ids)
                    if category == _G.LE_LFG_CATEGORY_LFD and not _G.C_LFGInfo.IsLFDEnabled() then return end
                    if (category == _G.LE_LFG_CATEGORY_RF or category == _G.LE_LFG_CATEGORY_LFR)
                        and not _G.C_LFGInfo.IsLFREnabled() then return end
                    local rows, active = queued(), d.GetLFGQueuedList(category)
                    local count = #rows
                    for _, id in ipairs(ids) do
                        local row = dungeon(id)
                        if row and (not row.category or row.category == category)
                            and not active[id] and d.IsLFGDungeonJoinable(id) then
                            active[id] = true
                            rows[#rows+1] = {category=category, id=id, queuedTime=now()}
                        end
                    end
                    if #rows > count then publish(rows) end
                end
                d.JoinLFG = function(category) join(category, (lfg().selected or {})[category] or {}) end
                d.JoinSingleLFG = function(category, id) join(category, {id}) end
            end
            local function leave(category, id)
                local rows = queued()
                local count = #rows
                for i = count, 1, -1 do
                    local row = rows[i]
                    if (not category or row.category == category) and (not id or row.id == id) then table.remove(rows, i) end
                end
                if #rows < count then publish(rows) end
            end
            d.LeaveLFG = function(category) leave(category) end
            d.LeaveSingleLFG = function(category, id) leave(category, id) end
        end
        -- QueueStatusFrame uses the category in position eight and selected roles in 9..12.
        d.GetLFGInfoServer = function(category, id)
            local q = queue(category, id)
            local mode = q and (q.mode or "queued")
            local joined = mode == "queued" or mode == "suspended" or mode == "listed"
            local count = 0
            for _ in pairs(d.GetLFGQueuedList(category)) do count = count + 1 end
            return inGroup(), joined, mode == "queued", (q or {}).noPartialClear == true, (q or {}).achievements,
                (q or {}).comment, count, category, d.GetLFGRoles()
        end
        d.GetLFGSuspendedPlayers = function(category)
            local q = queue(category)
            return q and q.mode == "suspended" and copy(q.suspendedPlayers or {}) or {}
        end
        def("GetLFGMode", function(_, category, id)
            local q = queue(category, id)
            if st.stockLFGMode and not id and not (q and (q.mode or q.submode)) then
                return st.stockLFGMode(category)
            end
            local p = lfg().proposal
            if p and p.category == category and (not id or id == p.id) then
                return "proposal", p.responded and "accepted" or "unaccepted"
            end
            if q then return q.mode or "queued", q.submode end
        end, true)
        d.AcceptProposal = function()
            local p = lfg().proposal
            if not p or p.responded then return end
            p.responded = true
            for _, m in ipairs(list(p.members)) do
                if m.isPlayer then m.responded, m.accepted = true, true end
            end
            fire("LFG_PROPOSAL_UPDATE")
        end
        d.RejectProposal = function(category)
            local p = lfg().proposal
            if not p or p.responded or (category and p.category ~= category) then return end
            lfg().proposal = nil
            fire("LFG_PROPOSAL_DONE")
        end
        d.GetLFGQueueStats = function(category, id)
            local q = queue(category, id)
            if not q then return false end
            local r = dungeon(q.id)
            return true, q.leaderNeeds, q.tankNeeds, q.healerNeeds, q.dpsNeeds, q.totalTanks, q.totalHealers, q.totalDPS,
                r.typeID, r.subtypeID, r.name, q.averageWait, q.tankWait, q.healerWait, q.damageWait, q.myWait, q.queuedTime, q.id
        end
        d.GetLFGProposal = function()
            local p = lfg().proposal
            if not p then return false end
            local r, done = dungeon(p.id), 0
            for _, e in ipairs(list(p.encounters)) do if e.killed then done = done + 1 end end
            return true, p.id, r.typeID, r.subtypeID, r.name, r.textureFilename or r.iconID, p.role, p.responded == true, #list(p.encounters),
                done, #list(p.members), p.isLeader == true, r.isHoliday == true, p.category, p.silent == true
        end
        d.GetLFGProposalMember = function(i)
            local m = list((lfg().proposal or {}).members)[i]
            if m then return m.isLeader == true, m.role, m.level, m.responded == true, m.accepted == true, m.name, m.class end
        end
        d.GetLFGProposalEncounter = function(i)
            local e = list((lfg().proposal or {}).encounters)[i]
            if e then return e.name, e.texture, e.killed == true end
        end
        -- GroupFinder LFDFrame.lua reads queue choices apart from premade role availability.
        d.GetLFGRoles = function()
            local r = lfg().queueRoles or {}
            return r.leader == true, r.tank == true, r.healer == true, r.damage == true
        end
        d.SetLFGRoles = function(leader, tank, healer, damage)
            if type(leader) ~= "boolean" or type(tank) ~= "boolean" or type(healer) ~= "boolean" or type(damage) ~= "boolean" then return end
            local oldLeader, oldTank, oldHealer, oldDamage = d.GetLFGRoles()
            if oldLeader == leader and oldTank == tank and oldHealer == healer and oldDamage == damage then return end
            S.lfg = S.lfg or {}
            S.lfg.queueRoles = { leader = leader, tank = tank, healer = healer, damage = damage }
            fire("LFG_ROLE_UPDATE")
        end
        d.GetPVPRoles = function()
            local r = lfg().pvpRoles or {}
            return r.tank == true, r.healer == true, r.damage == true
        end
        d.SetPVPRoles = function(tank, healer, damage)
            if type(tank) ~= "boolean" or type(healer) ~= "boolean" or type(damage) ~= "boolean" then return end
            local oldTank, oldHealer, oldDamage = d.GetPVPRoles()
            if oldTank == tank and oldHealer == healer and oldDamage == damage then return end
            S.lfg = S.lfg or {}
            S.lfg.pvpRoles = {tank=tank, healer=healer, damage=damage}
            fire("PVP_ROLE_UPDATE")
        end
        d.CompleteLFGRoleCheck = function(accept)
            local check = lfg().roleCheck
            if not check or type(accept) ~= "boolean" then return false end
            local _, tank, healer, damage
            if check.battlegroundName ~= nil then tank, healer, damage = d.GetPVPRoles()
            else _, tank, healer, damage = d.GetLFGRoles() end
            if accept and not (tank or healer or damage) then return false end
            lfg().roleCheck = nil
            if accept then fire("LFG_ROLE_CHECK_ROLE_CHOSEN", d.UnitName("player"), tank, healer, damage)
            else fire("LFG_ROLE_CHECK_DECLINED") end
            fire("LFG_ROLE_CHECK_HIDE")
            return true
        end
        d.GetLFGCompletionReward = function()
            local c = lfg().completion
            if not c then return end
            local r = dungeon(c.id)
            return r.name, r.typeID, r.subtypeID, r.iconID, c.money or 0, c.moneyVar or 0, c.xp or 0, c.xpVar or 0, c.strangers or 0, #list(c.items)
        end
        local function earned(i) return list((lfg().completion or {}).items)[i] end
        d.GetLFGCompletionRewardItem = function(i)
            local r = earned(i)
            if r then return r.texture, r.quantity, r.isBonus == true, r.bonusQuantity or 0, r.name, r.quality, r.id, r.rewardType end
        end
        d.GetLFGCompletionRewardItemLink = function(i) local r = earned(i); if r then return r.link end end
    end

    -- The group finder (wiki: API C_LFGList.GetActivityInfoTable, GetSearchResultInfo): lfg = { activities = { [id] = { fullName, shortName,
    -- categoryID } }, results = { { searchResultID, activityIDs, name, leaderName, numMembers } } }.
    def("C_LFGList.GetActivityInfoTable", function(_, id)
        local a = list((S.lfg or {}).activities)[id]
        if a then return fill(a, { fullName = "", shortName = "", categoryID = 0, groupFinderActivityGroupID = 0, ilvlSuggestion = 0, minLevel = 0,
            filters = 0, minLevelSuggestion = 0, maxLevelSuggestion = 0, isHeroicActivity = false, isNormalActivity = false,
            mapID = 0, difficultyID = 0, redirectedDifficultyID = 0, useDungeonRoleExpectations = false,
            maxNumPlayers = 0, displayType = 0, orderIndex = 0, useHonorLevel = false, showQuickJoinToast = false, isMythicPlusActivity = false,
            isRatedPvpActivity = false, isCurrentRaidActivity = false, isPvpActivity = false, isMythicActivity = false, allowCrossFaction = false }) end
    end)
    def("C_LFGList.GetSearchResultInfo", function(_, id)
        for _, r in ipairs(list((S.lfg or {}).results)) do
            if r.searchResultID == id and (not S.lfg.cleared or r.application) then return fill(r, { activityIDs = {}, name = "", comment = "", voiceChat = "", requiredItemLevel = 0,
                requiredHonorLevel = 0, requiredDungeonScore = 0, requiredPvpRating = 0, age = 0, numMembers = #list(r.members), isDelisted = false, autoAccept = false,
                isWarMode = false, crossFactionListing = false, hasSelf = false }) end
        end
    end)
    -- LFGListInfoDocumentation and Blizzard_GroupFinder/Classic/LFGList.lua.
    local function installGroupFinder()
        local function lfg() return S.lfg or {} end
        local function result(id)
            for _, r in ipairs(list(lfg().results)) do if r.searchResultID == id and (not lfg().cleared or r.application) then return r end end
        end
        local function matches(r)
            if lfg().cleared then return false end
            if not lfg().searchCategory then return true end
            for _, id in ipairs(list(r.activityIDs)) do
                local a = list(lfg().activities)[id]
                if a and a.categoryID == lfg().searchCategory then return true end
            end
            return false
        end
        -- LFGInfoDocumentation returns a failure reason alongside eligibility.
        for _, kind in ipairs({ "LFD", "PremadeGroup" }) do
            d["C_LFGInfo.CanPlayerUse" .. kind] = function()
                local row = (lfg().eligibility or {})[kind]
                return row ~= nil and row.canUse == true, row and row.failureReason or ""
            end
        end
        d["C_LFGList.GetLanguageSearchFilter"] = function() return copy(lfg().languages or {}) end
        d["C_LFGList.GetDefaultLanguageSearchFilter"] = function() return copy(lfg().defaultLanguages or {}) end
        d["C_LFGList.HasActiveEntryInfo"] = function() return type(lfg().activeEntry) == "table" end
        d["C_LFGList.GetActiveEntryInfo"] = function() return copy(lfg().activeEntry) end
        d["C_LFGList.GetSearchResultMemberCounts"] = function(id)
            local r = result(id)
            if not r then return end
            local counts = { TANK = 0, HEALER = 0, DAMAGER = 0, NOROLE = 0 }
            for _, member in ipairs(r.members or {}) do
                local role = member.assignedRole or member.role
                if not counts[role] then role = "NOROLE" end
                counts[role] = counts[role] + 1
            end
            return counts
        end
        local function edit()
            S.lfg = S.lfg or {}
            return S.lfg
        end
        local api = {}
        function api.Search(category, filter, preferred, languages, crossFaction, advanced, activities)
            local l = edit()
            l.searchCategory, l.cleared = category, nil
            l.searchLanguages, l.searchAdvanced, l.searchActivities = copy(languages), copy(advanced), copy(activities)
            l.searchCrossFaction = crossFaction
            fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        end
        d["C_LFGList.GetSearchResults"] = function()
            local ids = {}
            for _, r in ipairs(list(lfg().results)) do if matches(r) then ids[#ids + 1] = r.searchResultID end end
            return #ids, ids
        end
        local function ordered(records, category, group)
            local ids = {}
            for id, a in pairs(list(records)) do
                if (not category or a.categoryID == category) and (group == nil or (a.groupFinderActivityGroupID or 0) == group) then ids[#ids + 1] = id end
            end
            table.sort(ids, function(a, b)
                local x, y = records[a].orderIndex or 0, records[b].orderIndex or 0
                return x < y or (x == y and a < b)
            end)
            return ids
        end
        d["C_LFGList.GetAvailableCategories"] = function() return ordered(lfg().categories) end
        d["C_LFGList.GetLfgCategoryInfo"] = function(id) return copy(list(lfg().categories)[id]) end
        d["C_LFGList.GetAvailableActivities"] = function(category, group) return ordered(lfg().activities, category, group) end
        d["C_LFGList.GetActivityGroupInfo"] = function(id)
            local g = list(lfg().groups)[id]
            if g then return g.name, g.orderIndex end
        end
        local function roleFlags(r)
            return r.tank == true, r.healer == true, r.damage == true
        end
        d["C_LFGList.GetAvailableRoles"] = function() return roleFlags(lfg().roles or {}) end
        -- UnitRoleDocumentation allows no result. Class suggestions are independent of queue choices.
        d.UnitGetAvailableRoles = function(unit)
            local rec = unitRec(unit)
            local roles = rec and list(lfg().classRoles)[rec.class]
            if roles then return roleFlags(roles) end
        end
        d.AreClassRolesSoftSuggestions = function() return lfg().softRoles == true end
        d.CanShowSetRoleButton = function() return lfg().showSetRole == true end
        -- Vanilla-style listing reads all three flags at startup in both clients.
        -- A false fixture exercises the documented no-result path.
        local function roleChoice(key,apiName)
            local row=lfg()[key]
            if row==false then return end
            if row then return copy(row) end
            if st.onDefault then st.onDefault(apiName) end
            return {tank=false,healer=false,dps=false}
        end
        d["C_LFGListRoles.GetSavedRoles"]=function()
            return roleChoice("savedRoles","C_LFGListRoles.GetSavedRoles")
        end
        d["C_LFGListRoles.GetRoles"]=function()
            return roleChoice("selectedRoles","C_LFGListRoles.GetRoles")
        end
        d["C_LFGListRoles.SetRoles"]=function(roles,limit)
            if type(roles)~="table" or limit~=nil and type(limit)~="boolean" then return false end
            local selected={}
            local allowed=lfg().roles
            if limit and type(allowed)~="table" then
                if st.onDefault then st.onDefault("C_LFGListRoles.SetRoles") end
                return false
            end
            for _,key in ipairs({"tank","healer","dps"}) do
                if type(roles[key])~="boolean" then return false end
                selected[key]=roles[key] and (not limit or allowed[key=="dps" and "damage" or key]==true)
            end
            if not (selected.tank or selected.healer or selected.dps) then return false end
            local state=edit()
            local old=state.selectedRoles
            state.selectedRoles,state.savedRoles=selected,copy(selected)
            if not old or old.tank~=selected.tank or old.healer~=selected.healer or old.dps~=selected.dps then
                fire("LFG_LIST_ROLE_UPDATE")
            end
            return true
        end
        function api.GetApplicationInfo(id)
            local r = result(id)
            if r then
                local a = r.application or {}
                return id, a.status or "none", a.pendingStatus, a.duration, a.role
            end
        end
        d["C_LFGList.GetSearchResultFriends"] = function(id)
            local f = (result(id) or {}).friends or {}
            return copy(f.bnet or {}), copy(f.characters or {}), copy(f.guild or {})
        end
        d["C_LFGList.GetSearchResultPlayerInfo"] = function(id, i) return copy(list((result(id) or {}).members)[i]) end
        d["C_LFGList.GetSearchResultLeaderInfo"] = function(id)
            for _, m in ipairs(list((result(id) or {}).members)) do if m.isLeader then return copy(m) end end
        end

        -- GroupFinder/Mainline and Classic LFGList.lua keep filters apart from indexed result details.
        local function activity(id) return list(lfg().activities)[id] end
        local function mapped(field, value)
            if value then
                for _, id in ipairs(ordered(lfg().activities)) do if activity(id)[field] == value then return id end end
            end
        end
        function api.GetActivityIDForQuestID(id) return mapped("questID", id) end
        function api.CanCreateQuestGroup(id) return (activity(mapped("questID", id)) or {}).questID ~= nil end
        function api.CanCreateScenarioGroup(id) return mapped("scenarioID", id) ~= nil end
        function api.GetAvailableActivityGroups(category) return ordered(lfg().groups, category) end
        function api.GetActivityFullName(id, quest, war)
            local a = activity(id)
            if a then return war and a.warModeName or (a.questNames or {})[quest] or a.fullName end
        end
        function api.GetActivityInfoExpensive(id) return (activity(id) or {}).currentArea == true end
        function api.HasActivityList() return lfg().activities ~= nil end
        function api.RequestAvailableActivities()
            if lfg().pendingActivities then edit().activities, edit().pendingActivities = lfg().pendingActivities, nil end
            fire("LFG_LIST_AVAILABILITY_UPDATE")
        end
        function api.GetAvailableLanguageSearchFilter() return copy(lfg().availableLanguages or {}) end
        function api.SaveLanguageSearchFilter(t) edit().languages = copy(t) end
        function api.SaveAdvancedFilter(t) edit().advanced = copy(t) end
        function api.GetAdvancedFilter() return fill(lfg().advanced or {}, { activities = {}, minimumRating = 0 }) end
        function api.ClearSearchResults() edit().cleared = true end
        function api.ClearSearchTextFields() edit().searchTarget = nil end
        for name, field in pairs({ Activity = "activityID", QuestID = "questID", ScenarioID = "scenarioID" }) do
            api["SetSearchTo" .. name] = function(id) edit().searchTarget = { key = field, id = id } end
        end
        function api.HasSearchResultInfo(id) return result(id) ~= nil end
        function api.GetSearchResultMemberInfo(id, index)
            local m = list((result(id) or {}).members)[index]
            if m then return m.assignedRole, m.classFilename, m.className, m.specName, m.isLeader end
        end
        function api.GetSearchResultEncounterInfo(id) local r = result(id); if r then return copy(r.encounters or {}) end end
        function api.ReportGroupAsAdvertisement(id)
            local r = result(id)
            if r then r.reported = true; fire("LFG_LIST_SEARCH_RESULT_UPDATED", id) end
        end
        local function includes(ids, id)
            if not ids or #ids == 0 then return true end
            for _, value in ipairs(ids) do if value == id then return true end end
            return false
        end
        local function filtered(r)
            local l = lfg()
            local langs, target, f = l.searchLanguages or l.languages, l.searchTarget, l.searchAdvanced or l.advanced or {}
            if r.reported or r.isDelisted or not matches(r) then return false end
            if l.searchCrossFaction == false and r.crossFactionListing then return false end
            if r.language and type(langs) == "table" and next(langs) and not langs[r.language] then return false end
            if (r.leaderOverallDungeonScore or 0) < (f.minimumRating or 0) then return false end
            if f.generalPlaystyle1 or f.generalPlaystyle2 or f.generalPlaystyle3 or f.generalPlaystyle4 then
                if not f["generalPlaystyle" .. (r.generalPlaystyle or 0)] then return false end
            end
            local roles = d["C_LFGList.GetSearchResultMemberCounts"](r.searchResultID)
            if (f.hasTank and roles.TANK == 0) or (f.hasHealer and roles.HEALER == 0) then return false end
            for _, key in ipairs({ "needsTank", "needsHealer", "needsDamage", "needsMyClass" }) do
                if f[key] and not r[key] then return false end
            end
            local difficulty = f.difficultyNormal or f.difficultyHeroic or f.difficultyMythic or f.difficultyMythicPlus
            if not target and not difficulty and not l.searchActivities and not next(f.activities or {}) then return true end
            for _, id in ipairs(r.activityIDs or {}) do
                local a = activity(id) or {}
                if includes(l.searchActivities, id) and includes(f.activities, id)
                    and (not target or (target.key == "activityID" and id == target.id) or r[target.key] == target.id or a[target.key] == target.id)
                    and (not difficulty or f.difficultyNormal and a.isNormalActivity or f.difficultyHeroic and a.isHeroicActivity
                        or f.difficultyMythic and a.isMythicActivity or f.difficultyMythicPlus and a.isMythicPlusActivity) then return true end
            end
            return false
        end
        function api.GetFilteredSearchResults()
            local ids = {}
            for _, r in ipairs(lfg().results or {}) do if filtered(r) then ids[#ids + 1] = r.searchResultID end end
            return #ids, ids
        end

        -- Applications refer to search results. Applicants instead belong to the player's own listing.
        local function active(status) return status == "applied" or status == "invited" end
        local function applications()
            local ids, count = {}, 0
            for _, r in ipairs(lfg().results or {}) do
                local a = r.application
                if a and (a.status ~= "none" or a.pendingStatus) then
                    ids[#ids + 1] = r.searchResultID
                    if active(a.status) or active(a.pendingStatus) then count = count + 1 end
                end
            end
            return ids, count
        end
        function api.GetApplications() return (applications()) end
        function api.GetNumApplications() local ids, n = applications(); return #ids, n end
        function api.IsCurrentlyApplying()
            for _, id in ipairs(api.GetApplications()) do if result(id).application.pendingStatus == "applied" then return true end end
            return false
        end
        function api.GetRoleCheckInfo()
            local r = lfg().roleCheck
            if r then return r.isLFGList == true, r.activityID end
        end
        function api.ClearApplicationTextFields() edit().applicationComment = nil end
        local function transition(id, from, to, role)
            local r = result(id)
            if not r or (to == "applied" and (r.isDelisted or r.hasSelf or r.reported)) then return end
            local a = r.application or {}
            if (a.status or "none") ~= from or a.pendingStatus then return end
            if to == "applied" then a.role, a.comment = role, lfg().applicationComment end
            a.status, r.application = to, a
            fire("LFG_LIST_APPLICATION_STATUS_UPDATED", id, to, from, r.name or "")
        end
        function api.ApplyToGroup(id, tank, healer, damage)
            transition(id, "none", "applied", tank and "TANK" or healer and "HEALER" or damage and "DAMAGER" or "NONE")
        end
        function api.CancelApplication(id) transition(id, "applied", "cancelled") end
        function api.AcceptInvite(id) transition(id, "invited", "inviteaccepted") end
        function api.DeclineInvite(id) transition(id, "invited", "invitedeclined") end
        local function applicant(id) return list(lfg().applicants)[id] end
        local function member(id, i) return list((applicant(id) or {}).members)[i] end
        function api.GetApplicants() return ordered(lfg().applicants) end
        function api.GetApplicantInfo(id)
            local a = applicant(id)
            if a then return { applicantID = id, applicationStatus = a.applicationStatus or "applied",
                pendingApplicationStatus = a.pendingApplicationStatus, numMembers = #(a.members or {}), isNew = a.isNew == true,
                comment = a.comment or "", displayOrderID = a.displayOrderID or id } end
        end
        function api.GetApplicantMemberInfo(id, i)
            local m = member(id, i)
            if not m then return end
            return m.name, m.class, m.localizedClass, m.level, m.itemLevel, m.honorLevel, m.tank, m.healer, m.damage,
                m.assignedRole, m.relationship, m.dungeonScore, m.pvpItemLevel, m.factionGroup, m.raceID, m.specID, m.isLeaver
        end
        function api.GetApplicantMemberStats(id, i) local m = member(id, i); if m then return copy(m.stats or {}) end end
        function api.GetApplicantBestDungeonScore(id, i) return copy((member(id, i) or {}).bestDungeonScore) end
        function api.GetApplicantDungeonScoreForListing(id, i, key) return copy(((member(id, i) or {}).dungeonScores or {})[key]) end
        function api.GetApplicantPvpRatingInfoForListing(id, i, key) return copy(((member(id, i) or {}).pvpRatings or {})[key]) end
        local function applicantCounts()
            local total, current, invited, pending = 0, 0, 0, 0
            for id in pairs(lfg().applicants or {}) do
                local a = api.GetApplicantInfo(id)
                total = total + 1
                if active(a.applicationStatus) then current = current + 1 end
                if a.applicationStatus == "invited" then invited = invited + a.numMembers
                elseif a.pendingApplicationStatus == "invited" then pending = pending + a.numMembers end
            end
            return total, current, invited, pending
        end
        function api.GetNumApplicants() local n, a = applicantCounts(); return n, a end
        function api.GetNumInvitedApplicantMembers() return (select(3, applicantCounts())) end
        function api.GetNumPendingApplicantMembers() return select(4, applicantCounts()) end
        function api.SetApplicantMemberRole(id, i, role)
            local m = member(id, i)
            local key = ({ TANK = "tank", HEALER = "healer", DAMAGER = "damage" })[role]
            if m and key and m[key] then m.assignedRole = role; fire("LFG_LIST_APPLICANT_UPDATED", id) end
        end
        function api.RefreshApplicants() fire("LFG_LIST_APPLICANT_LIST_UPDATED", false, false) end
        for name, status in pairs({ InviteApplicant = "invited", DeclineApplicant = "declined" }) do
            api[name] = function(id)
                local a = applicant(id)
                if not a or (a.applicationStatus or "applied") ~= "applied" or a.pendingApplicationStatus then return end
                a.applicationStatus = status
                fire("LFG_LIST_APPLICANT_UPDATED", id)
            end
        end
        function api.RemoveApplicant(id)
            if applicant(id) then lfg().applicants[id] = nil; api.RefreshApplicants() end
        end
        function api.GetGroupLeaverCountsByRole()
            local l = lfg().leavers or {}
            return l.TANK or 0, l.HEALER or 0, l.DAMAGER or 0
        end

        -- LFGListInfoDocumentation distinguishes listing create data from the active entry.
        function api.GetPremadeGroupFinderStyle()
            local l = lfg()
            if l.style then return l.style end
            -- Both builds expose premade groups. Infer Vanilla from UIParent and Camelot LFGUtil
            -- unless the fixture supplies the activity catalog used by the Mainline panels.
            local styles = _G.Enum.PremadeGroupFinderStyle
            return l.activities and styles.Mainline or styles.Vanilla
        end
        function api.IsPremadeGroupFinderEnabled() return api.GetPremadeGroupFinderStyle() ~= _G.Enum.PremadeGroupFinderStyle.Disabled end
        function api.IsPlayerAuthenticatedForLFG(category)
            local a = lfg().authenticated
            return a == true or type(a) == "table" and a[category] == true
        end
        function api.IsPlayerValidForEndgameFieldEdits() return lfg().endgameEdits == true end
        function api.ListingUsesEndgameEditRestrictions(id)
            local a = activity(id) or {}
            if a.endgameRestricted ~= nil then return a.endgameRestricted end
            return a.isMythicPlusActivity or a.isRatedPvpActivity or a.isCurrentRaidActivity or false
        end
        function api.GetOwnedKeystoneActivityAndGroupAndLevel(timewalking)
            local k = lfg().keystone
            if timewalking then k = lfg().timewalkingKeystone end
            if k then return k.activityID, k.groupID or (activity(k.activityID) or {}).groupFinderActivityGroupID, k.level end
            local mythic = rawget(_G, "C_MythicPlus")
            if not timewalking and mythic and mythic.GetOwnedKeystoneChallengeMapID then
                local map = mythic.GetOwnedKeystoneChallengeMapID()
                local id = map and map > 0 and mapped("challengeMapID", map)
                if id then return id, activity(id).groupFinderActivityGroupID, mythic.GetOwnedKeystoneLevel() end
            end
        end
        function api.GetKeystoneForActivity(id)
            local owned, _, level = api.GetOwnedKeystoneActivityAndGroupAndLevel(false)
            if id == owned then return level end
            local k = lfg().timewalkingKeystone
            if k and k.activityID == id then return k.level end
        end
        function api.ValidateRequiredDungeonScore(score)
            local cm = rawget(_G, "C_ChallengeMode")
            local max = lfg().dungeonScore or (cm and cm.GetOverallDungeonScore and cm.GetOverallDungeonScore()) or 0
            return type(score) == "number" and score >= 0 and score <= max
        end
        function api.ValidateRequiredPvpRatingForActivity(id, rating)
            return type(rating) == "number" and rating >= 0 and rating <= ((activity(id) or {}).pvpRating or 0)
        end
        local function globalLabel(kind, n) return rawget(_G, "GROUP_FINDER_" .. kind .. "_PLAYSTYLE" .. n) end
        function api.GetPlaystyleString(style, general, a)
            if general and general > 0 then return globalLabel("GENERAL", general) end
            if style and style > 0 then
                a = a or {}
                local kind = a.isPvpActivity and "PVP" or a.isCurrentRaidActivity and "PVE_RAID" or a.isMythicActivity and "PVE_MYTHICZERO" or "PVE"
                return globalLabel(kind, style)
            end
        end
        local function title(id, group, style, general)
            local a = activity(id) or {}
            return a.prebuiltTitle or a.fullName or (list(lfg().groups)[group] or {}).name
        end
        function api.ClearCreationTextFields() edit().creation = nil end
        function api.CopyActiveEntryInfoToCreationFields()
            local a = lfg().activeEntry
            if a then edit().creation = { name = a.name, comment = a.comment, voiceChat = a.voiceChat } end
        end
        function api.SetEntryTitle(...)
            local l = edit()
            l.creation = l.creation or {}
            l.creation.name = title(...)
        end
        function api.DoesEntryTitleMatchPrebuiltTitle(...)
            local name = title(...)
            return name ~= nil and (lfg().creation or {}).name == name
        end
        function api.CanActiveEntryUseAutoAccept()
            local a = lfg().activeEntry
            return a ~= nil and (activity((a.activityIDs or {})[1]) or {}).allowAutoAccept == true
        end
        local function listing(data, updating)
            local l = edit()
            local ids = data.activityIDs or {}
            local id = ids[1]
            if updating ~= (l.activeEntry ~= nil) or not id then return false end
            for _, value in ipairs(ids) do if not activity(value) then return false end end
            if not api.ValidateRequiredDungeonScore(data.requiredDungeonScore or 0)
                or not api.ValidateRequiredPvpRatingForActivity(id, data.requiredPvpRating or 0) then return false end
            local fields = l.creation or l.activeEntry or {}
            local a = copy(data)
            a.autoAccept, a.privateGroup = a.isAutoAccept == true, a.isPrivateGroup == true
            a.isAutoAccept, a.isPrivateGroup = nil, nil
            a.name, a.comment, a.voiceChat = fields.name or title(id) or "", fields.comment or "", fields.voiceChat or ""
            l.activeEntry = a
            fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", not updating)
            return true
        end
        function api.CreateListing(data) return listing(data, false) end
        function api.UpdateListing(data) return listing(data, true) end
        function api.RemoveListing()
            local l = lfg()
            if not l.activeEntry then return end
            l.activeEntry, l.applicants = nil, nil
            fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
        end
        function api.CreateScenarioListing(id, level, auto, private, scenario)
            if not scenario or (activity(id) or {}).scenarioID ~= scenario then return false end
            return api.CreateListing({ activityIDs = { id }, requiredItemLevel = level, isAutoAccept = auto, isPrivateGroup = private, scenarioID = scenario })
        end
        function api.IsCensoredActiveEntryUnresolved()
            local a = lfg().activeEntry
            return a ~= nil and a.censored == true and not a.confirmed
        end
        function api.DoesCensoredTextMatch(name, comment)
            local a = lfg().activeEntry
            return a ~= nil and a.censored == true and a.name == name and a.comment == comment
        end
        function api.ConfirmCensoredActiveEntry()
            if api.IsCensoredActiveEntryUnresolved() then
                lfg().activeEntry.confirmed = true
                fire("LFG_LIST_CENSORED_ACTIVE_ENTRY_UPDATE", false)
            end
        end
        function api.RevealCensoredActiveEntry()
            local a = lfg().activeEntry
            if a and a.censored then a.censored = false; fire("LFG_LIST_REVEALED_CENSORED_ACTIVE_ENTRY") end
        end
        function api.RevealCensoredSearchResult(id)
            local r = result(id)
            if r and r.censored then r.censored = false; fire("LFG_LIST_SEARCH_RESULT_UPDATED", id) end
        end
        for name, fn in pairs(api) do d["C_LFGList." .. name] = fn end
    end
    installGroupFinder()

    -- Secrets (wiki: Secret values; Blizzard_APIDocumentationGenerated SecretPredicate documentation). The classic clients have no
    -- secret restrictions, so every predicate answers false there. On the other client a restriction is active when the secrets area
    -- says so: { all = true } or a flag per predicate name ({ auras = true, cooldowns = true, identity = true, ... }). The fake client
    -- hands an addon no secret value (issecretvalue stays false), which is what an unrestricted client does.
    -- RolesetSystem and Blizzard_UIModeManager pass blocklist first. Empty arrays clear each filter.
    if st.frames and prior("C_Roleset.ApplyRolesetFilters") then
        local blocked, allowed = {}, {}
        def("C_Roleset.GetActiveBlockedRolesets", function() return copy(blocked) end)
        def("C_Roleset.GetActiveAllowedRolesets", function() return copy(allowed) end)
        def("C_Roleset.ApplyRolesetFilters", function(_, block, allow)
            if InCombatLockdown() and not issecure() then error("Cannot apply roleset filters in combat", 2) end
            blocked, allowed = copy(block), copy(allow)
            st.frames.rolesetFilter = nil
            if #blocked == 0 and #allowed == 0 then return end
            st.frames.rolesetFilter = function(f)
                local matched = #allowed == 0
                for _, tag in ipairs(env.state9.X.GetRolesetNames(f)) do
                    for _, name in ipairs(blocked) do if name == tag then return true end end
                    for _, name in ipairs(allowed) do if name == tag then matched = true end end
                end
                return not matched
            end
        end)
    end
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
    local function byId(key) return function(_, a, b) local id = b ~= nil and b or a; return copy(list(traits()[key])[id]) end end
    def("C_Traits.GetConfigInfo", function(_, id) return copy(list(traits().configs)[id]) end)
    -- SharedTraitsDocumentation.lua: tree currencies and subtrees belong
    -- to a config. A staged build overlays the active config until commit.
    do
        local function config(id, committed)
            local tr = traits()
            if not committed and tr.drafts and tr.drafts[id] then return tr.drafts[id] end
            if not committed and id == tr.activeConfigID and tr.pending then return list(tr.configs)[tr.pending] end
            return list(tr.configs)[id]
        end
        d["C_Traits.GetNodeInfo"] = function(id, node)
            local c = config(id)
            return copy(list(c and c.nodes or traits().nodes)[node or id])
        end
        d["C_Traits.GetConfigIDBySystemID"] = function(system)
            if system then for id, c in pairs(list(traits().configs)) do if c.systemID == system then return id end end end
        end
        d["C_Traits.GetConfigsByType"] = function(kind)
            local ids = {}
            for id, c in pairs(list(traits().configs)) do if c.type == kind then ids[#ids + 1] = id end end
            table.sort(ids)
            return ids
        end
        d["C_Traits.GetLoadoutSerializationVersion"] = function() return traits().serializationVersion or 2 end
        d["C_Traits.GetTreeHash"] = function(id)
            local tree = list(traits().trees)[id]
            return copy(tree and tree.hash)
        end
        d["C_Traits.GetTreeCurrencyInfo"] = function(id, tree, committed)
            local c = config(id, committed)
            return copy(list(c and c.currencies)[tree] or {})
        end
        d["C_Traits.GetSubTreeInfo"] = function(id, subtree)
            local c = config(id)
            return copy(list(c and c.subTrees)[subtree])
        end
        d["C_SpecializationInfo.GetCombatConfigIDForSpecGroup"] = function(group) return list(traits().combatConfigs)[group] end
        d["C_SpecializationInfo.GetPvpTalentInfo"] = function(id) return copy(list(traits().pvpTalentInfo)[id]) end
        d.GetPvpTalentLink = function(id) local t = list(traits().pvpTalentInfo)[id]; return t and t.link end
        d["C_ClassTalents.GetActiveHeroTalentSpec"] = function()
            local c = config(traits().activeConfigID, true)
            return c and c.heroSpecID
        end
        d["C_ClassTalents.GetHasStarterBuild"] = function() return traits().starterBuild == true end
        d["C_ClassTalents.GetStarterBuildActive"] = function() return traits().starterBuild == true and traits().starterActive == true end
        d["C_ClassTalents.UpdateLastSelectedSavedConfigID"] = function(spec, id)
            local tr = traits()
            if id and (not config(id) or config(id).specID and config(id).specID ~= spec) then return end
            tr.lastSelected = tr.lastSelected or {}
            tr.lastSelected[spec] = id
        end
        local notifyChanges
        -- Blizzard_ClassTalentsFrame.lua keeps last selection separate from
        -- committing. The simulator completes auto-apply synchronously.
        d["C_Traits.ConfigHasStagedChanges"] = function(id) return list(traits().drafts)[id] ~= nil or (traits().activeConfigID == id and traits().pending ~= nil) end
        d["C_Traits.RollbackConfig"] = function(id)
            if not d["C_Traits.ConfigHasStagedChanges"](id) then return false end
            local previous = config(id)
            if traits().drafts then traits().drafts[id] = nil end
            if traits().activeConfigID == id then traits().pending = nil end
            notifyChanges(id, previous)
            return true
        end
        d["C_Traits.CommitConfig"] = function(id)
            if not d["C_Traits.ConfigHasStagedChanges"](id) then return false end
            if not d["C_Traits.IsReadyForCommit"]() or not d["C_Traits.CanEditConfig"](id) then return false end
            local tr, active, saved = traits(), config(id, true), config(id)
            for _, k in ipairs({ "nodes", "currencies", "subTrees", "heroSpecID" }) do active[k] = copy(saved[k]) end
            if tr.drafts then tr.drafts[id] = nil end
            if tr.activeConfigID == id then active.loadedID, tr.pending, tr.starterActive = tr.pending, nil, false end
            fire("TRAIT_CONFIG_UPDATED", id)
            return true
        end
        d["C_ClassTalents.LoadConfig"] = function(id, autoApply)
            local tr, result = traits(), _G.Enum.LoadConfigResult
            local active, saved = config(tr.activeConfigID, true), config(id, true)
            if not active or not saved or active.specID ~= saved.specID or not d["C_Traits.CanEditConfig"](tr.activeConfigID) then return result.Error end
            local previous = config(tr.activeConfigID)
            if tr.drafts then tr.drafts[tr.activeConfigID] = nil end
            if id == tr.activeConfigID or id == active.loadedID then
                tr.pending = nil
                notifyChanges(tr.activeConfigID, previous)
                return result.NoChangesNecessary
            end
            tr.pending = id
            notifyChanges(tr.activeConfigID, previous)
            if not autoApply then return result.Ready end
            d["C_Traits.CommitConfig"](tr.activeConfigID)
            return result.LoadInProgress, nil, copy(saved.newLearnedNodeIDs or {})
        end
        -- SharedTraitsDocumentation and Blizzard_HeroTalentsSelectionDialog use
        -- three distinct sets of node IDs and signed costs per trait currency.
        local function installTraits()
            local t, c = {}, {}
            local function nodes(cfg) return list(cfg and (cfg.nodes or traits().nodes)) end
            local function rank(n) return n and (n.ranksPurchased or n.activeRank) or 0 end
            local function entry(n) return n and n.activeEntry and n.activeEntry.entryID end
            local function contains(ids, id)
                for _, value in ipairs(ids or {}) do if value == id then return true end end
                return false
            end
            local function treeOf(cfg, node)
                for _, tree in ipairs(cfg.treeIDs or {}) do
                    local data = list(traits().trees)[tree]
                    if data and contains(data.nodes, node) then return tree end
                end
                return cfg.treeID or list(cfg.treeIDs)[1]
            end
            local function maximum(n) return n.maxRanks or n.totalMaxRanks or 1 end
            -- ProfessionSpecUI and ProfessionsSpecializations use trait node
            -- ranks and balances, including staged changes until rollback.
            do
                local function prof() return traits().profSpecs or {} end
                local function line(id) return list(prof().lines)[id] or {} end
                local function tab(id) return list(prof().tabs)[id] end
                local function path(id) return list(prof().paths)[id] or {} end
                local function perk(id) return list(prof().perks)[id] or {} end
                local function api(name, fn) d["C_ProfSpecs." .. name] = fn end
                local function points(id)
                    local l = line(id)
                    local cfg = config(l.configID)
                    for _, tree in ipairs(l.tabIDs or {}) do
                        for _, row in ipairs(list(cfg and cfg.currencies)[tree] or {}) do
                            if row.traitCurrencyID == l.currencyID then return row.quantity or 0 end
                        end
                    end
                    return l.numAvailable or 0
                end
                local function reminder(id)
                    local l = line(id)
                    if l.reminder ~= nil then return l.reminder == true end
                    return l.enabled ~= false and points(id) > 0
                end
                api("GetDefaultSpecSkillLine", function() return prof().defaultSkillLine end)
                api("GetNewSpecReminderProfName", function() return prof().reminderName end)
                api("GetConfigIDForSkillLine", function(id) return line(id).configID or 0 end)
                api("GetSpecTabIDsForSkillLine", function(id) return copy(line(id).tabIDs or {}) end)
                api("SkillLineHasSpecialization", function(id) return #(line(id).tabIDs or {}) > 0 end)
                api("GetCurrencyInfoForSkillLine", function(id)
                    return { currencyName = line(id).currencyName or "", numAvailable = points(id) }
                end)
                api("ShouldShowPointsReminderForSkillLine", reminder)
                api("ShouldShowPointsReminder", function()
                    for id in pairs(prof().lines or {}) do if reminder(id) then return true end end
                    return false
                end)
                api("ShouldShowSpecTab", function()
                    local l = line(prof().defaultSkillLine)
                    return l.hidden ~= true and #(l.tabIDs or {}) > 0
                end)
                api("GetSpecTabInfo", function()
                    local l = line(prof().defaultSkillLine)
                    return { enabled = l.enabled ~= false, errorReason = l.errorReason or "" }
                end)
                api("GetTabInfo", function(id) return copy(tab(id)) end)
                local function root(id) return (tab(id) or {}).rootNodeID end
                api("GetRootPathForTab", root)
                api("GetChildrenForPath", function(id) return copy(path(id).children or {}) end)
                api("GetPerksForPath", function(id) return copy(path(id).perks or {}) end)
                api("GetDescriptionForPath", function(id) return path(id).description or "" end)
                api("GetDescriptionForPerk", function(id) return perk(id).description or "" end)
                api("GetEntryIDForPerk", function(id) return perk(id).entryID or 0 end)
                api("GetUnlockRankForPerk", function(id) return perk(id).unlockRank end)
                api("GetSourceTextForPath", function(id, cfg)
                    return list(path(id).sources)[cfg] or path(id).sourceText or ""
                end)
                api("GetSpendEntryForPath", function(id) return path(id).spendEntry or 0 end)
                api("GetSpendCurrencyForPath", function(id) return path(id).currencyID end)
                api("GetUnlockEntryForPath", function(id) return path(id).unlockEntry or 0 end)
                api("CanRefundPath", function(id, cfg) return path(id).canRefund ~= false and t.CanRefundRank(cfg, id) end)
                local function canUnlock(id, cfg)
                    local key = root(id)
                    local n = nodes(config(cfg))[key]
                    return n ~= nil and rank(n) == 0 and t.CanPurchaseRank(cfg, key, path(key).unlockEntry)
                end
                api("CanUnlockTab", canUnlock)
                api("GetStateForTab", function(id, cfg)
                    local states = _G.Enum.ProfessionsSpecTabState
                    if rank(nodes(config(cfg))[root(id)]) > 0 then return states.Unlocked end
                    return canUnlock(id, cfg) and states.Unlockable or states.Locked
                end)
                api("GetStateForPath", function(id, cfg)
                    local n, states = nodes(config(cfg))[id], _G.Enum.ProfessionsSpecPathState
                    if rank(n) == 0 then return states.Locked end
                    return rank(n) >= maximum(n) and states.Completed or states.Progressing
                end)
                api("GetStateForPerk", function(id, cfg)
                    local p, states = perk(id), _G.Enum.ProfessionsSpecPerkState
                    if not p.unlockRank or not p.pathID or rank(nodes(config(cfg))[p.pathID]) < p.unlockRank then
                        return states.Unearned
                    end
                    if rank(nodes(config(cfg, true))[p.pathID]) < p.unlockRank then return states.Pending end
                    return states.Earned
                end)
            end

            t.GetConfigIDByTreeID = function(tree)
                local tr, found = traits()
                for id, cfg in pairs(list(tr.configs)) do
                    if cfg.treeID == tree or contains(cfg.treeIDs, tree) then
                        if id == tr.activeConfigID then return id end
                        if id > 0 and (not found or id < found) then found = id end
                    end
                end
                return found
            end
            t.GetSystemIDByTreeID = function(tree) local cfg = config(t.GetConfigIDByTreeID(tree)); return cfg and cfg.systemID end
            t.GetConfigVariationID = function(system) local cfg = config(d["C_Traits.GetConfigIDBySystemID"](system)); return cfg and cfg.variationID end
            t.GetTraitSystemFlags = function(id) local cfg = config(id); return cfg and cfg.flags or 0 end
            t.GetTraitSystemWidgetSetID = function(id) local cfg = config(id); return cfg and cfg.widgetSetID end
            -- SharedTalentUtil derives tooltip text from a fresh condition record.
            t.GetConditionInfo = function(id, cond, ignoreColor, treeName)
                local cfg = config(id)
                local v = cfg and copy(list(cfg.conditions or traits().conditions)[cond])
                local fmt = v and v.tooltipFormat
                if not fmt then return v end
                local text
                if v.isAlwaysMet then text = fmt
                elseif v.questID then text = fmt:format(_G.C_QuestLog.GetTitleForQuestID(v.questID) or "")
                elseif v.achievementID then
                    local _, name = _G.GetAchievementInfo(v.achievementID)
                    text = fmt:format(name)
                elseif v.specSetID then text = fmt:format(_G.PlayerUtil.GetSpecName() or "", _G.PlayerUtil.GetClassName() or "")
                elseif v.playerLevel then text = fmt:format(v.playerLevel)
                elseif v.spentAmountRequired then text = fmt:format(v.spentAmountRequired, client ~= "era" and treeName or "") end
                if text and not ignoreColor and (not v.isMet or v.type == _G.Enum.TraitConditionType.DisplayError) then
                    text = _G.RED_FONT_COLOR:WrapTextInColorCode(_G.C_StringUtil.StripHyperlinks(text))
                end
                v.tooltipText = text
                return v
            end
            t.GetNodeCost = function(id, node) local n = nodes(config(id))[node]; return copy(n and n.costs or {}) end
            t.GetIncreasedTraitData = function(node, id)
                local n = nodes(config(traits().activeConfigID))[node] or list(traits().nodes)[node]
                return n and list(n.increasedBy)[id]
            end
            t.GetTraitDescription = function(id, r)
                local e = list(traits().entries)[id]
                local defn = e and list(traits().definitions)[e.definitionID]
                return e and (list(e.descriptions)[r] or e.description) or defn and defn.overrideDescription or ""
            end
            local function currency(id) return list(traits().traitCurrencies)[id] or {} end
            t.GetTraitCurrencyInfo = function(id)
                local v = currency(id)
                return v.flags or 0, v.type or 0, v.currencyTypesID, v.icon
            end
            t.GetMaxAvailableTraitCurrency = function(id, limit)
                local v = currency(id)
                return limit and v.sourcedMax or v.max or 0
            end
            t.GetTraitCurrencyForAchievement = function(id, achievement) return list(currency(id).achievements)[achievement] or 0 end
            t.HasValidInspectData = function() local i = traits().inspect; return i ~= nil and i.importString ~= nil end
            t.GenerateInspectImportString = function(target)
                local i = traits().inspect
                if i and i.target == target then return i.importString end
            end
            t.CanEditConfig = function(id)
                local cfg = config(id)
                if not cfg or id == -3 then return false, "Invalid config" end
                if cfg.editError or cfg.editable == false then return false, cfg.editError or "Locked" end
                if _G.InCombatLockdown() then return false, "In combat" end
                return true, ""
            end
            t.IsReadyForCommit = function() return traits().readyForCommit ~= false and not _G.InCombatLockdown() end
            t.CloseTraitSystemInteraction = function() traits().interaction = nil end
            t.TalentTestUnlearnSpells = function()
                for _, e in pairs(list(traits().entries)) do
                    local defn = list(traits().definitions)[e.definitionID]
                    if defn and defn.spellID then S.known[defn.spellID] = nil end
                end
            end
            local function changes(id, cfg)
                local old, new = nodes(config(id, true)), nodes(cfg)
                local plus, minus, swaps = {}, {}, {}
                for k, n in pairs(new) do
                    if rank(n) > rank(old[k]) then plus[#plus + 1] = k end
                    if entry(old[k]) and entry(n) and entry(old[k]) ~= entry(n) then swaps[#swaps + 1] = k end
                end
                for k, n in pairs(old) do if rank(n) > rank(new[k]) then minus[#minus + 1] = k end end
                if #plus + #minus + #swaps > 0 then
                    table.sort(plus); table.sort(minus); table.sort(swaps)
                    return plus, minus, swaps
                end
            end
            t.GetStagedChanges = function(id) return changes(id, config(id)) end
            t.GetStagedChangesCost = function(id)
                local plus, minus = t.GetStagedChanges(id)
                local totals, out = {}, {}
                local old, new = nodes(config(id, true)), nodes(config(id))
                for _, ids in ipairs({ plus, minus }) do
                    for _, k in ipairs(ids) do
                        for _, cost in ipairs((new[k] or old[k]).costs or {}) do
                            totals[cost.ID] = (totals[cost.ID] or 0) + cost.amount * (rank(new[k]) - rank(old[k]))
                        end
                    end
                end
                for k, v in pairs(totals) do if v ~= 0 then out[#out + 1] = { ID = k, amount = v } end end
                table.sort(out, function(a, b) return a.ID < b.ID end)
                return out
            end
            local function draft(id)
                local cfg = copy(config(id))
                if cfg then cfg.nodes = cfg.nodes or copy(list(traits().nodes)) end
                return cfg
            end
            -- SharedTraitsDocumentation: synchronous node and currency notifications.
            -- Publish only after a successful state transition. Probes and failed drafts stay silent.
            notifyChanges = function(id, previous)
                local current = config(id)
                if not st.fireEvent or previous == current then return end
                local function changedKeys(a, b, differs)
                    local keys = {}
                    for k, value in pairs(a) do if differs(value, b[k]) then keys[#keys + 1] = k end end
                    for k, value in pairs(b) do if not a[k] and differs(nil, value) then keys[#keys + 1] = k end end
                    table.sort(keys)
                    return keys
                end
                local changed = changedKeys(nodes(previous), nodes(current), function(a, b)
                    return rank(a) ~= rank(b) or entry(a) ~= entry(b)
                end)
                local currencies = changedKeys(list(previous and previous.currencies), list(current and current.currencies), function(a, b)
                    a, b = list(a), list(b)
                    if #a ~= #b then return true end
                    for i, v in ipairs(a) do
                        if v.traitCurrencyID ~= b[i].traitCurrencyID or v.quantity ~= b[i].quantity then return true end
                    end
                    return false
                end)
                for _, key in ipairs(changed) do fire("TRAIT_NODE_CHANGED", key) end
                for _, tree in ipairs(currencies) do fire("TRAIT_TREE_CURRENCY_INFO_UPDATED", tree) end
            end
            local function stage(id, cfg)
                local tr, previous = traits(), config(id)
                tr.drafts = tr.drafts or {}
                tr.drafts[id] = changes(id, cfg) and cfg or nil
                if id == tr.activeConfigID and not tr.drafts[id] then tr.pending = nil end
                notifyChanges(id, previous)
                return true
            end
            t.StageConfig = function(id)
                if not t.CanEditConfig(id) then return false end
                local cfg = config(id)
                if cfg.stagedNodes then local v = draft(id); v.nodes = copy(cfg.stagedNodes); return stage(id, v) end
                return d["C_Traits.ConfigHasStagedChanges"](id)
            end
            -- Mutate a private candidate. A failed prerequisite or unaffordable
            -- rank discards all earlier purchases in the same operation.
            local function change(cfg, key, count, selected, ignoreCost)
                local n = cfg.nodes[key]
                if not n or count < 0 or count > maximum(n) then return false end
                local delta = count - rank(n)
                if delta == 0 and (not selected or selected == entry(n)) then return false end
                if delta < 0 and n.canRefundRank == false then return false end
                if delta >= 0 then
                    if n.isAvailable == false or n.meetsEdgeRequirements == false or (delta > 0 and n.canPurchaseRank == false) then return false end
                    for _, parent in ipairs(n.requires or {}) do
                        local p = cfg.nodes[parent]
                        if not p or rank(p) < maximum(p) then return false end
                    end
                    for _, cond in ipairs(n.conditionIDs or {}) do
                        local v = list(cfg.conditions or traits().conditions)[cond]
                        if v and v.isMet == false and not v.isAlwaysMet then return false end
                    end
                end
                selected = selected or entry(n) or list(n.entryIDs)[1]
                if selected and n.entryIDs and not contains(n.entryIDs, selected) then return false end
                if selected and count > 0 and list(list(traits().entries)[selected]).isAvailable == false then return false end
                if not ignoreCost and delta ~= 0 then
                    local balances = list(cfg.currencies)[treeOf(cfg, key)]
                    for _, cost in ipairs(n.costs or {}) do
                        local row
                        for _, v in ipairs(balances or {}) do if v.traitCurrencyID == cost.ID then row = v end end
                        local amount = delta * cost.amount
                        if not row or row.quantity < amount then return false end
                        row.quantity, row.spent = row.quantity - amount, math.max(0, (row.spent or 0) + amount)
                        if row.spentInTree then row.spentInTree = math.max(0, row.spentInTree + amount) end
                    end
                end
                local granted = (n.activeRank or rank(n)) - rank(n)
                n.ranksPurchased, n.activeRank, n.currentRank = count, count + granted, count + granted
                n.activeEntry = selected and n.activeRank > 0 and { entryID = selected, rank = n.activeRank } or nil
                return true
            end
            local function modify(id, key, delta, selected, check, ignoreCost)
                if not t.CanEditConfig(id) then return false end
                local cfg = draft(id)
                local n = cfg.nodes[key]
                if not n then return false end
                local count = delta == "all" and maximum(n) or delta == "none" and 0 or delta == "select" and math.max(1, rank(n)) or rank(n) + delta
                if count < rank(n) then
                    for _, child in pairs(cfg.nodes) do
                        if rank(child) > 0 and contains(child.requires, key) then return false end
                    end
                end
                if not change(cfg, key, count, selected, ignoreCost) then return false end
                return check or stage(id, cfg)
            end
            t.CanPurchaseRank = function(id, key, selected) return modify(id, key, 1, selected, true) end
            t.CanRefundRank = function(id, key) return modify(id, key, -1, nil, true) end
            t.PurchaseRank = function(id, key) return modify(id, key, 1) end
            t.RefundRank = function(id, key) return modify(id, key, -1) end
            t.PurchaseAllRanks = function(id, key, ignore) return modify(id, key, "all", nil, false, ignore) end
            t.TryPurchaseAllRanks = function(id, key) return modify(id, key, "all") end
            t.RefundAllRanks = function(id, key) return modify(id, key, "none") end
            t.SetSelection = function(id, key, selected) return modify(id, key, "select", selected) end
            t.TryPurchaseToNode = function(id, key)
                if not t.CanEditConfig(id) then return false end
                local cfg, visited = draft(id), {}
                local function buy(k)
                    local n = cfg.nodes[k]
                    if not n or visited[k] then return false end
                    if rank(n) == maximum(n) then return true end
                    visited[k] = true
                    for _, parent in ipairs(n.requires or {}) do if not buy(parent) then return false end end
                    visited[k] = nil
                    return change(cfg, k, maximum(n))
                end
                return buy(key) and stage(id, cfg)
            end
            t.TryRefundToNode = function(id, key, selected)
                if not t.CanEditConfig(id) then return false end
                local cfg, history, seen = draft(id), {}, {}
                local function refund(k)
                    if seen[k] then return false end
                    seen[k] = true
                    for child, n in pairs(cfg.nodes) do
                        if rank(n) > 0 and contains(n.requires, k) and not refund(child) then return false end
                    end
                    history[#history + 1] = { k, rank(cfg.nodes[k]), entry(cfg.nodes[k]) }
                    return change(cfg, k, 0)
                end
                if not cfg.nodes[key] or selected and selected ~= entry(cfg.nodes[key]) or not refund(key) then return false end
                traits().cascade = traits().cascade or {}
                traits().cascade[id] = history
                return stage(id, cfg)
            end
            t.ClearCascadeRepurchaseHistory = function(id) list(traits().cascade)[id] = nil end
            t.CascadeRepurchaseRanks = function(id, key, selected)
                local history = list(traits().cascade)[id]
                if not history or history[#history][1] ~= key or not t.CanEditConfig(id) then return false end
                local cfg = draft(id)
                for i = #history, 1, -1 do
                    local h = history[i]
                    if not change(cfg, h[1], h[2], h[1] == key and selected or h[3]) then return false end
                end
                t.ClearCascadeRepurchaseHistory(id)
                return stage(id, cfg)
            end
            t.ResetTreeByCurrency = function(id, tree, currencyID)
                if not t.CanEditConfig(id) then return false end
                local cfg, changed = draft(id), false
                if not contains(cfg.treeIDs, tree) and cfg.treeID ~= tree then return false end
                for key, n in pairs(cfg.nodes) do
                    local matches = not currencyID
                    for _, cost in ipairs(n.costs or {}) do if cost.ID == currencyID then matches = true end end
                    if matches and treeOf(cfg, key) == tree and rank(n) > 0 then
                        if not change(cfg, key, 0) then return false end
                        changed = true
                    end
                end
                return changed and stage(id, cfg)
            end
            t.ResetTree = function(id, tree) return t.ResetTreeByCurrency(id, tree) end
            local function active() return config(traits().activeConfigID, true) end
            local function savedIDs() return list(traits().bySpec)[active() and active().specID] or {} end
            local function saved(id)
                local cfg = config(id, true)
                if cfg and id ~= traits().activeConfigID and id > 0 and active() and cfg.specID == active().specID then return cfg end
            end
            c.CanEditTalents = function() return t.CanEditConfig(traits().activeConfigID) end
            c.CanChangeTalents = function()
                local ok, reason = c.CanEditTalents()
                return ok and t.IsReadyForCommit() and d["C_Traits.ConfigHasStagedChanges"](traits().activeConfigID), ok, not ok and reason or nil
            end
            c.CanCreateNewConfig = function()
                return c.CanEditTalents() and active().specID ~= nil and (not traits().maxConfigs or #savedIDs() < traits().maxConfigs)
            end
            c.IsConfigPopulated = function(id)
                local cfg = config(id)
                return cfg ~= nil and cfg.populated ~= false and next(nodes(cfg)) ~= nil
            end
            local function create(cfg, name)
                if not c.CanCreateNewConfig() or not cfg or type(name) ~= "string" or not name:find("%S") then return false end
                local tr, id = traits(), 1
                for k in pairs(tr.configs) do if k >= id then id = k + 1 end end
                cfg.ID, cfg.name, cfg.loadedID = id, name, nil
                tr.configs[id] = cfg
                tr.bySpec = tr.bySpec or {}
                local ids = savedIDs()
                ids[#ids + 1] = id
                tr.bySpec[cfg.specID] = ids
                fire("TRAIT_CONFIG_CREATED", copy(cfg))
                return true
            end
            c.RequestNewConfig = function(name) return create(draft(traits().activeConfigID), name) end
            c.DeleteConfig = function(id)
                local tr, cfg = traits(), saved(id)
                if not cfg or not c.CanEditTalents() then return false end
                local ids = savedIDs()
                for i, v in ipairs(ids) do if v == id then table.remove(ids, i); break end end
                if list(tr.lastSelected)[cfg.specID] == id then tr.lastSelected[cfg.specID] = nil end
                if tr.pending == id then d["C_Traits.RollbackConfig"](tr.activeConfigID) end
                if active().loadedID == id then active().loadedID = nil end
                tr.configs[id] = nil
                list(tr.drafts)[id] = nil
                fire("TRAIT_CONFIG_DELETED", id)
                return true
            end
            c.RenameConfig = function(id, name)
                local cfg = saved(id)
                if not cfg or not c.CanEditTalents() or type(name) ~= "string" or not name:find("%S") then return false end
                cfg.name = name
                fire("TRAIT_CONFIG_UPDATED", id)
                return true
            end
            c.SetUsesSharedActionBars = function(id, value)
                local cfg = config(id, true)
                if cfg then cfg.usesSharedActionBars = value end
            end
            c.SaveConfig = function(id)
                local cfg = saved(id)
                if not cfg or not c.CanEditTalents() then return false end
                for _, k in ipairs({ "nodes", "currencies", "subTrees", "heroSpecID" }) do cfg[k] = copy(active()[k]) end
                active().loadedID = id
                fire("TRAIT_CONFIG_UPDATED", id)
                return true
            end
            c.CommitConfig = function(id)
                if not c.CanChangeTalents() or id and not saved(id) then return false end
                if not d["C_Traits.CommitConfig"](traits().activeConfigID) then return false end
                return not id or c.SaveConfig(id)
            end
            -- Blizzard_ClassTalentImportExport supplies decoded entries. Keep the
            -- preview (-3, TraitConsts.VIEW_TRAIT_CONFIG_ID) separate from saves.
            local function import(cfg, entries, text)
                if not cfg or type(entries) ~= "table" then return end
                for key, n in pairs(cfg.nodes) do
                    if rank(n) > 0 and not change(cfg, key, 0) then return end
                    n.ranksPurchased, n.activeRank, n.currentRank, n.activeEntry = 0, 0, 0, nil
                end
                local seen = {}
                for _, e in ipairs(entries) do
                    local n = cfg.nodes[e.nodeID]
                    local r, granted = e.ranksPurchased or 0, e.ranksGranted or 0
                    if not n or seen[e.nodeID] or r < 0 or granted < 0 or r > maximum(n) then return end
                    local selected = e.selectionEntryID
                    if not selected or selected == 0 then selected = list(n.entryIDs)[1] end
                    if n.entryIDs and selected and not contains(n.entryIDs, selected) then return end
                    if r > 0 then
                        local requires = n.requires
                        n.requires = nil -- Import entries can arrive before their prerequisites.
                        if not change(cfg, e.nodeID, r, selected) then return end
                        n.requires = requires
                    end
                    n.ranksPurchased, n.activeRank, n.currentRank = r, r + granted, r + granted
                    if selected and n.activeRank > 0 then n.activeEntry = { entryID = selected, rank = n.activeRank } end
                    seen[e.nodeID] = true
                end
                for _, n in pairs(cfg.nodes) do
                    if rank(n) > 0 then
                        for _, key in ipairs(n.requires or {}) do
                            local parent = cfg.nodes[key]
                            if not parent or rank(parent) < maximum(parent) then return end
                        end
                    end
                end
                cfg.importString = text
                return cfg
            end
            c.InitializeViewLoadout = function(spec, level)
                local tr = traits()
                if not tr.configs then return end
                local cfg = draft(tr.activeConfigID)
                if not cfg or cfg.specID ~= spec then
                    cfg = nil
                    for id, candidate in pairs(tr.configs) do if id > 0 and candidate.specID == spec then cfg = draft(id); break end end
                end
                tr.configs[-3] = cfg
                if cfg then cfg.ID, cfg.level = -3, level end
            end
            c.ViewLoadout = function(entries, text)
                local cfg = import(draft(-3), entries, text)
                if not cfg then return false end
                traits().configs[-3] = cfg
                return true
            end
            c.ImportLoadout = function(id, entries, name, text)
                local cfg = import(draft(id), entries, text)
                if not cfg or not active() or cfg.specID ~= active().specID or not create(cfg, name) then return false, "Invalid loadout" end
                return true, ""
            end
            c.SwitchToLoadoutByIndex = function(index)
                local id = savedIDs()[index]
                if saved(id) and c.CanEditTalents() then
                    d["C_ClassTalents.LoadConfig"](id, true)
                    d["C_ClassTalents.UpdateLastSelectedSavedConfigID"](active().specID, id)
                end
            end
            c.SwitchToLoadoutByName = function(name)
                for i, id in ipairs(savedIDs()) do if saved(id) and saved(id).name == name then return c.SwitchToLoadoutByIndex(i) end end
            end
            c.SwitchToSpecializationByIndex = function(index)
                local tr = traits()
                local tab = list(S.talents and S.talents.tabs)[index]
                local id = list(tr.combatConfigs)[index]
                if not tab or not config(id) or not c.CanEditTalents() then return end
                tr.activeConfigID, tr.pending, tr.starterActive, S.talents.selectedSpec = id, nil, false, index
                fire("PLAYER_SPECIALIZATION_CHANGED", "player")
            end
            c.SwitchToSpecializationByName = function(name)
                for i, tab in ipairs(list(S.talents and S.talents.tabs)) do if tab.name == name then return c.SwitchToSpecializationByIndex(i) end end
            end
            c.SetStarterBuildActive = function(value)
                local tr, result = traits(), _G.Enum.LoadConfigResult
                if not tr.starterBuild or not c.CanEditTalents() then return result.Error end
                if d["C_ClassTalents.GetStarterBuildActive"]() == value then return result.NoChangesNecessary end
                tr.starterActive = value
                return result.LoadInProgress
            end
            c.GetNextStarterBuildPurchase = function()
                for _, e in ipairs(traits().starterPurchases or {}) do
                    local n = nodes(config(traits().activeConfigID))[e.nodeID]
                    if rank(n) < (e.rank or 1) then return e.nodeID, e.entryID end
                end
            end
            c.GetHeroTalentSpecsForClassSpec = function(id, spec)
                local cfg = config(id or traits().activeConfigID)
                local hero = list(traits().heroSpecs)[spec or cfg and cfg.specID]
                if hero then return copy(hero.subTreeIDs), hero.requiredPlayerLevel end
            end
            local function points(pool)
                local cfg, count = config(traits().activeConfigID), 0
                for _, rows in pairs(list(cfg and cfg.currencies)) do
                    for _, row in ipairs(rows) do
                        if currency(row.traitCurrencyID).pool == pool then count = count + row.quantity end
                    end
                end
                return count
            end
            c.HasUnspentTalentPoints = function()
                local class, spec = points("class"), points("spec")
                return class > 0 or spec > 0, class, spec
            end
            c.HasUnspentHeroTalentPoints = function() local hero = points("hero"); return hero > 0, hero end
            for name, fn in pairs(c) do d["C_ClassTalents." .. name] = fn end
            for name, fn in pairs(t) do d["C_Traits." .. name] = fn end
        end
        installTraits()
    end
    def("C_Traits.GetEntryInfo", byId("entries"))
    def("C_Traits.GetDefinitionInfo", function(_, id) return copy(list(traits().definitions)[id]) end)
    def("C_Traits.GetTreeNodes", function(_, id) local t = list(traits().trees)[id]; return copy(t and t.nodes or {}) end)
    def("C_Traits.GetTreeInfo", function(_, _, id) local t = list(traits().trees)[id]; return copy(t and t.info) end)
    def("C_Traits.GetGroupDisplayInfoByTreeID", function(_, id) local t = list(traits().trees)[id]; return t and t.display end)
    def("C_Traits.GetGroupCurrencyInfo", function(_, id) return list(traits().currencies)[id] or {} end)
    def("C_ClassTalents.GetActiveConfigID", function() return traits().activeConfigID end)
    def("C_ClassTalents.GetConfigIDsBySpecID", function(_, spec) return list(traits().bySpec)[spec] or {} end)
    def("C_ClassTalents.GetLastSelectedSavedConfigID", function(_, spec) return list(traits().lastSelected)[spec] end)
    -- SpecializationInfoDocumentation and Blizzard_PlayerSpells. Readiness, UI access and
    -- points earned are separate. Both clients reported ready in the idle CTProbe inventory.
    do
        local function spec(name, fn) d["C_SpecializationInfo." .. name] = fn end
        local function ready() return not S.talents or S.talents.initialized ~= false end
        spec("IsInitialized", ready)
        spec("CanPlayerUseTalentSpecUI", function()
            local t = S.talents or {}
            local allowed = t.canUseSpecUI
            if allowed == nil then allowed = d["C_SpecializationInfo.IsSpecSelectionEnabled"](CLASS_ID[playerRec().class]) end
            return ready() and allowed, t.specFailureReason or ""
        end)
        spec("HasPlayerEarnedATalentPoint", function()
            if S.talents and S.talents.hasEarnedPoint ~= nil then return S.talents.hasEarnedPoint end
            if d.GetUnspentTalentPoints() > 0 then return true end
            for _, t in ipairs(trees() or {}) do if spent(t) > 0 then return true end end
            return false
        end)
        spec("GetAllClassIDs", function()
            local ids = {}
            for i, c in ipairs(classes()) do ids[i] = c.id end
            return ids
        end)
        spec("GetClassIDFromSpecID", function(id)
            for _, t in ipairs(trees() or {}) do
                if t.id == id then return t.classID or CLASS_ID[playerRec().class] end
            end
            return list(traits().specClasses)[id]
        end)
        spec("GetSpellsDisplay", function(id)
            for _, t in ipairs(trees() or {}) do if t.id == id then return copy(t.displaySpells or {}) end end
            return {}
        end)
        spec("GetSpecIDs", function(set) return copy(list(traits().specSets)[set] or {}) end)
        spec("MatchesCurrentSpecSet", function(set)
            local t = tab(_G.C_SpecializationInfo.GetSpecialization())
            local id = t and t.id or S.player.specID
            for _, candidate in ipairs(list(traits().specSets)[set] or {}) do if candidate == id then return true end end
            return false
        end)
        -- Blizzard_StableUI supplies a pet number. Only a matching, supplied pet can change.
        spec("SetPetSpecialization", function(index, number)
            local pet = S.pet
            if not pet or number and pet.petNumber ~= number or pet.selectedSpec == index then return end
            local choice = list(pet.specializations)[index]
            if not choice or choice.isUnlocked == false then return end
            pet.selectedSpec, pet.specID = index, choice.id
            fire("PET_SPECIALIZATION_CHANGED")
        end)
        spec("CanPlayerUsePVPTalentUI", function()
            local p = S.pvp or {}
            local allowed = p.canUseTalentUI
            if allowed == nil then allowed = d["C_PvP.ArePvpTalentsUnlocked"]() end
            return ready() and allowed, p.talentFailureReason or ""
        end)
        spec("GetAllSelectedPvpTalentIDs", function() return copy(list(traits().pvpTalents)) end)
        spec("GetInspectSelectedPvpTalent", function(unit, index)
            local u, token = unitRec(unit)
            if token == "player" then return list(traits().pvpTalents)[index] end
            return list(u and u.pvpTalents)[index]
        end)
        if client == "forever" then
            spec("GetPvpTalentSlotInfo", function(index)
                local tr = traits()
                local slot = copy(list(tr.pvpTalentSlots)[index])
                if not slot then return nil end
                if slot.enabled == nil and slot.level then slot.enabled = (S.player.level or level) >= slot.level end
                slot.selectedTalentID = list(tr.pvpTalents)[index] or slot.selectedTalentID
                return slot
            end)
            d.GetPvpTalentInfoByID = function(id)
                local row = list(traits().pvpTalentInfo)[id]
                if row then return id, row.name, row.icon end
            end
        end
        spec("GetPvpTalentSlotUnlockLevel", function(index)
            local slot = list(traits().pvpTalentSlots)[index]
            return slot and slot.level
        end)
        spec("GetPvpTalentUnlockLevel", function(id)
            local row = list(traits().pvpTalentInfo)[id]
            return row and row.requiredLevel
        end)
        -- Blizzard_PvPTalentListTemplates clears the new talent marker on hover.
        spec("SetPvpTalentLocked", function(id, value)
            if type(id) ~= "number" then return end
            S.traits = S.traits or {}
            local tr = S.traits
            tr.pvpTalentLocks = tr.pvpTalentLocks or {}
            tr.pvpTalentLocks[id] = value == true
        end)
        spec("IsPvpTalentLocked", function(id) return list(traits().pvpTalentLocks)[id] == true end)
        spec("GetPvpTalentAlertStatus", function()
            local tr, empty, fresh = traits(), false, false
            for i, slot in pairs(list(tr.pvpTalentSlots)) do
                local enabled = slot.enabled
                if enabled == nil then enabled = slot.level and slot.level <= (S.player.level or level) end
                if enabled and not list(tr.pvpTalents)[i] then empty = true end
            end
            for id, row in pairs(list(tr.pvpTalentInfo)) do
                if row.unlocked and list(tr.pvpTalentLocks)[id] then fresh = true end
            end
            return empty, fresh
        end)
    end
    def("C_SpecializationInfo.GetTalentInfo", function(_, q)
        if type(q) == "table" and q.specializationIndex and q.talentIndex then -- the Era form (the query of the deprecated GetTalentInfo shim)
            local tabs = S.talents and S.talents.tabs
            local t = tabs and tabs[q.specializationIndex]
            local x = t and t.talents and t.talents[q.talentIndex]
            if not x then return nil end
            return { name = x.name or ("Talent " .. tostring(x.id or "")), icon = x.icon or 134400, tier = x.tier or 1, column = x.column or 1, rank = x.rank or 0,
                maxRank = x.maxRank or 1, meetsPrereq = eligible(t, x), previewRank = (x.rank or 0) + (x.preview or 0), meetsPreviewPrereq = eligible(t, x, true), isExceptional = false, hasGoldBorder = false, talentID = x.id }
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
                local name, value, maximum, scale, paused, label = mirrorInfo(m)
                return name, value, maximum, scale, paused, label, 0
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
    -- DeprecatedSpellScript/Deprecated_SpellScript.lua forwards the info tuple.
    d["C_Spell.GetSpellLossOfControlCooldown"] = function(x)
        local info = d["C_Spell.GetSpellLossOfControlCooldownInfo"](x)
        if info then return info.startTime, info.duration end
    end
    d["C_Spell.GetSpellLossOfControlCooldownDuration"] = function(x)
        return newDuration(d["C_Spell.GetSpellLossOfControlCooldown"](x))
    end
    -- SpellDocumentation and SpellBookDocumentation. Slots reference the same mutable
    -- spells used by casting and cooldowns. SpellBookSpellBank.Player = 0, Pet = 1.
    do
        local function installSpellBanks()
            local spell, bank = {}, {}
            for name, field in pairs({
                IsClassTalentSpell = "classTalent", IsExternalDefensive = "externalDefensive", IsPriorityAura = "priorityAura",
                IsPvPTalentSpell = "pvpTalent", IsRangedAutoAttackSpell = "rangedAutoAttack", IsSelfBuff = "selfBuff",
                IsSpellCrowdControl = "crowdControl", IsSpellDisabled = "disabled",
            }) do
                spell[name] = function(x) local s = bookSpell(x); return s ~= nil and s[field] == true end
            end
            spell.GetSpellLevelLearned = function(x) local s = bookSpell(x); return s and s.levelLearned end
            spell.GetSpellSkillLineAbilityRank = function(x) local s = bookSpell(x); return s and s.abilityRank end
            spell.GetSpellTradeSkillLink = d.GetSpellTradeSkillLink
            spell.GetSpellQueueWindow = function() return tonumber(_G.GetCVar("SpellQueueWindow")) or 400 end
            spell.GetSpellDescriptionForItemLocation = function(x, loc)
                local s = bookSpell(x)
                if s and not pastData(s.id) then
                    return s.itemDescriptions and s.itemDescriptions[_G.C_Item.GetItemID(loc)] or s.description or _G.C_Spell.GetSpellDescription(s.id)
                end
            end
            spell.GetAuraStatChanges = function(x)
                local s = bookSpell(x)
                if s and not pastData(s.id) then return s.healthChange or 0, copy(s.powerTypeChanges or {}) end
            end
            spell.GetDeadlyDebuffInfo = function(x) local s = bookSpell(x); return s and copy(s.deadlyDebuffInfo) end
            spell.GetItemModifiedAppearancesApplied = function(x) local s = bookSpell(x); return s and copy(s.modifiedAppearances or {}) end
            spell.GetVisibilityInfo = function(x, context)
                local s = bookSpell(x)
                local v = s and s.visibility and s.visibility[context]
                return v ~= nil, v ~= nil and v.alwaysShowMine == true, v ~= nil and v.showForMySpec == true
            end
            local function maw(id) local s = bookSpell(id); return s and s.mawPower end
            spell.GetMawPowerLinkBySpellID = function(id) local m = maw(id); return m and m.link end
            spell.GetMawPowerRarityInfoBySpellID = function(id)
                local m = maw(id)
                if m then return m.rarityID, m.rarityBorderAtlas end
            end
            spell.GetMawPowerBorderAtlasBySpellID = function(id) return select(2, spell.GetMawPowerRarityInfoBySpellID(id)) end
            spell.GetItemCooldown = function(id)
                local start, duration, enabled, rate = cdOf("items", id)
                if duration > 0 then return { startTime = start, duration = duration, isEnabled = enabled == 1, modRate = rate } end
            end
            spell.GetLastCategoryCooldownSource = function(category)
                local latest, spellID, itemID
                for _, kind in ipairs({ "spells", "items" }) do
                    for id, c in pairs(S.cooldowns[kind] or {}) do
                        if c.categoryID == category then
                            local start = cdOf(kind, id)
                            if not latest or start > latest then
                                latest = start
                                spellID = c.spellID or (kind == "spells" and id or nil)
                                itemID = c.itemID or (kind == "items" and id or nil)
                            end
                        end
                    end
                end
                if latest then return spellID, itemID end
            end
            spell.IsActiveSpell = d.IsCurrentSpell
            spell.CancelSpellByID = function(id)
                local repeatSpell = S.active[id] and bookSpell(id)
                S.active[id] = nil
                if repeatSpell and repeatSpell.autoRepeat then fire("STOP_AUTOREPEAT_SPELL") end
                if S.pendingSpell and S.pendingSpell.id == id then d.SpellStopTargeting() end
                local c = castingNow("player")
                if c and c.queuedSpellID == id then d.SpellCancelQueuedSpell() end
                if c and c.spellID == id then d.SpellStopCasting() end
            end
            spell.CancelAutoRepeatSpell = function()
                for _, s in ipairs((book())) do
                    if s.autoRepeat and S.active[s.id] then S.active[s.id] = nil; fire("STOP_AUTOREPEAT_SPELL"); return true end
                end
                return false
            end
            spell.GetTargetSpellID = function() return S.pendingSpell and S.pendingSpell.id or 0 end
            for name, field in pairs({ TargetSpellChecksItemCondition = "checksItemCondition", TargetSpellIsEnchanting = "tradeEnchant",
                TargetSpellJumpsUpgradeTrack = "jumpsUpgradeTrack", TargetSpellReplacesBonusTree = "replacesBonusTree" }) do
                spell[name] = function() return S.pendingSpell ~= nil and S.pendingSpell[field] == true end
            end
            spell.PlaceTargetingSpellAtCursor = function()
                local s = S.pendingSpell
                if s and s.groundTarget then d.CastSpellByID(s.id, "cursor") end
            end
            local function entry(i, kind)
                if not kind or kind == 0 then return (book())[i] end
                if kind == 1 and S.pet and S.pet.actions then return S.pet.actions[i] end
            end
            spell.SetSpellAutoCastEnabled = function(x, enabled) autocast(bookSpell(x), enabled) end
            spell.ToggleSpellAutoCast = function(x) autocast(bookSpell(x)) end
            bank.GetSpellBookItemAutoCast = function(i, kind)
                local s = entry(i, kind)
                if s then return s.autoCastAllowed == true, s.autoCastEnabled == true end
            end
            bank.SetSpellBookItemAutoCastEnabled = function(i, kind, enabled) autocast(entry(i, kind), enabled) end
            bank.ToggleSpellBookItemAutoCast = function(i, kind) autocast(entry(i, kind)) end
            bank.GetSkillLineIndexByID = function(id)
                for i, tab in ipairs(S.spellbook.tabs) do if tab.skillLineID == id then return i end end
            end
            bank.GetClassSkillLineInfo = function()
                for i, tab in ipairs(S.spellbook.tabs) do if tab.isClass then return d["C_SpellBook.GetSpellBookSkillLineInfo"](i) end end
            end
            bank.GetCurrentLevelSpells = function(level)
                local ids = {}
                for _, tab in ipairs(S.spellbook.tabs) do
                    for _, s in ipairs(tab.spells) do
                        if not tab.offSpecID and not s.offSpec and s.levelLearned == level then ids[#ids + 1] = s.id end
                    end
                end
                return ids
            end
            bank.FindFlyoutSlotBySpellID = function(id)
                for i, s in ipairs((book())) do
                    for _, member in ipairs(s.flyout or {}) do if member == id then return i end end
                    if s.flyoutID and S.flyouts and S.flyouts[s.flyoutID] and _G.FlyoutHasSpell(s.flyoutID, id) then return i end
                end
            end
            bank.ContainsAnyDisenchantSpell = function()
                for _, s in ipairs((book())) do if s.disenchant then return true end end
                return false
            end
            bank.GetSpellBookItemSkillLineIndex = function(i, kind)
                if not kind or kind == 0 then local info = d["C_SpellBook.GetSpellBookItemInfo"](i); return info and info.skillLineIndex end
            end
            bank.IsSpellBookItemOffSpec = function(i, kind)
                local line = bank.GetSpellBookItemSkillLineIndex(i, kind)
                return line ~= nil and (entry(i, kind).offSpec == true or S.spellbook.tabs[line].offSpecID ~= nil)
            end
            for name, field in pairs({ IsClassTalentSpellBookItem = "classTalent", IsPvPTalentSpellBookItem = "pvpTalent",
                IsRangedAutoAttackSpellBookItem = "rangedAutoAttack", IsSpellBookItemLooseFlyoutMember = "looseFlyoutMember",
                IsSpellBookItemHarmful = "harmful", IsSpellBookItemHelpful = "helpful" }) do
                bank[name] = function(i, kind)
                    local s = entry(i, kind)
                    if not s then return false end
                    if s[field] == nil and (field == "harmful" or field == "helpful") then
                        local f = field == "harmful" and _G.C_Spell.IsSpellHarmful or _G.C_Spell.IsSpellHelpful
                        return f(s.id or s.spellID)
                    end
                    return s[field] == true
                end
            end
            bank.SpellBookItemHasRange = function(i, kind)
                local s = entry(i, kind)
                return s ~= nil and (s.hasRange == true or (s.maxRange or 0) > 0)
            end
            bank.GetSpellBookItemCooldownDuration = function(i, kind, ignoreGCD)
                local s = entry(i, kind)
                if not s then return end
                local id = s.id or s.spellID
                local c = S.cooldowns.spells and S.cooldowns.spells[id]
                if ignoreGCD and c and c.isGCD then return newDuration(0, 0) end
                local start, duration, _, rate = cdOf("spells", id)
                return newDuration(start, duration, rate)
            end
            for _, suffix in ipairs({ "ChargeDuration", "Charges", "Cooldown", "LossOfControlCooldown",
                "LossOfControlCooldownDuration", "LossOfControlCooldownInfo", "PowerCost" }) do
                bank["GetSpellBookItem" .. suffix] = function(i, kind, ...)
                    local s = entry(i, kind)
                    if s then return d["C_Spell.GetSpell" .. suffix](s.id or s.spellID, ...) end
                end
            end
            bank.GetSpellBookItemCastCount = function(i, kind)
                local s = entry(i, kind)
                if s then return s.useCount or _G.C_Spell.GetSpellCastCount(s.id or s.spellID) end
            end
            bank.GetSpellBookItemDescription = function(i, kind)
                local s = entry(i, kind)
                if s then return s.description or _G.C_Spell.GetSpellDescription(s.id or s.spellID) end
            end
            bank.GetSpellBookItemLevelLearned = function(i, kind) local s = entry(i, kind); return s and s.levelLearned end
            bank.GetSpellBookItemTradeSkillLink = function(i, kind) local s = entry(i, kind); return s and s.tradeSkillLink end
            bank.GetSpellBookItemLink = function(i, kind)
                local s = entry(i, kind)
                if s then return (d.GetSpellLink(s.id or s.spellID)) end
            end
            bank.IsSpellBookItemInRange = function(i, kind, unit)
                local s = entry(i, kind)
                if s then return d["C_Spell.IsSpellInRange"](s.id or s.spellID, unit) end
            end
            bank.IsSpellBookItemUsable = function(i, kind)
                local s = entry(i, kind)
                if s then return d.IsUsableSpell(s.id or s.spellID) end
                return false, false
            end
            bank.CastSpellBookItem = function(i, kind, selfCast)
                local s = entry(i, kind)
                if s then d.CastSpellByID(s.id or s.spellID, selfCast and "player" or nil) end
            end
            bank.AbortSpellIntro = function(id) local s = bookSpell(id); if s then s.intro = nil end end
            bank.SetBarSlotFromIntro = function(id, slot)
                local s = bookSpell(id)
                if s and s.intro and not S.actionbars[slot] then
                    s.intro = nil
                    S.actionbars[slot] = { type = "spell", id = id }
                    fire("ACTIONBAR_SLOT_CHANGED", slot)
                end
            end
            if client == "era" then
                -- SpellBookAPITransitionGuide: a book type switches the first
                -- argument from spell identifier to one-based bank slot.
                local function query(fn, field)
                    return function(x, kind)
                        if not kind then return fn(x) end
                        local row = entry(x, kind == "pet" and 1 or 0)
                        if not row then return end
                        if field then return row[field] == true end
                        return fn(row.id or row.spellID)
                    end
                end
                d.GetSpellLevelLearned = function(x, kind)
                    if kind then return bank.GetSpellBookItemLevelLearned(x, kind == "pet" and 1 or 0) end
                    return spell.GetSpellLevelLearned(x)
                end
                d.GetSpellAvailableLevel = d.GetSpellLevelLearned
                d.GetSpellRank = spell.GetSpellSkillLineAbilityRank
                d.GetCurrentLevelSpells = function(level) return unpack(bank.GetCurrentLevelSpells(level)) end
                d.DoesSpellExist = function(x)
                    local id = spellFrom(x)
                    return id ~= nil and (knows(id) or _G.C_Spell.DoesSpellExist(id))
                end
                d.IsAttackSpell = query(d["C_Spell.IsAutoAttackSpell"], "autoAttack")
                d.IsTalentSpell = query(spell.IsClassTalentSpell, "classTalent")
                d.IsConsumableSpell = query(d["C_Spell.IsConsumableSpell"], "consumable")
                d.GetSpellLossOfControlCooldown = query(function(x)
                    return d["C_Spell.GetSpellLossOfControlCooldown"](spellFrom(x) or x)
                end)
            end
            for name, fn in pairs(spell) do d["C_Spell." .. name] = fn end
            for name, fn in pairs(bank) do d["C_SpellBook." .. name] = fn end
        end
        installSpellBanks()
    end
    onUnit("UnitRealmRelationship", function(r) return r.realmRelation or 1 end)
    onUnit("UnitPhaseReason", function(r) return r.phaseReason end)
    -- Both UI trees restore pending confirmations on world entry. Keep an
    -- independent snapshot so a caller cannot acknowledge a different spell.
    do
        local function pending(id, reply)
            local rows = S.player.spellConfirmations or {}
            local out, current = {}, now()
            for _, row in ipairs(rows) do
                local remaining = row.duration and row.duration - (current - row.started)
                if not row.reply and (not remaining or remaining > 0) then
                    if reply then
                        if row.spellID == id then row.reply = reply; return end
                    else
                        local prompt = copy(row)
                        prompt.started, prompt.duration = nil, remaining
                        out[#out+1] = prompt
                    end
                end
            end
            return out
        end
        d.GetSpellConfirmationPromptsInfo = function() return pending() end
        d.AcceptSpellConfirmationPrompt = function(id) pending(id, "accepted") end
        d.DeclineSpellConfirmationPrompt = function(id) pending(id, "declined") end
    end
    -- GameDialogDefs consumes the prompt. CompactUnitFrame also displays the reply.
    do
        local status = _G.Enum.SummonStatus
        local function active()
            local row = S.player.summon
            if row and row.expires > now() then return row end
        end
        local function prompt()
            local row = active()
            if row and not row.reply then return row end
        end
        local function reply(value)
            local row = prompt()
            if not row then return end
            row.reply = value
            fire("INCOMING_SUMMON_CHANGED", "player")
        end
        d.PlayerCanTeleport = function()
            local row = prompt()
            if row then return row.canTeleport ~= false end
        end
        d["C_SummonInfo.GetSummonConfirmTimeLeft"] = function()
            local row = prompt()
            return row and row.expires - now() or 0
        end
        d["C_SummonInfo.GetSummonReason"] = function() return (prompt() or {}).reason or 0 end
        d["C_SummonInfo.GetSummonConfirmAreaName"] = function() return (prompt() or {}).areaName or "" end
        d["C_SummonInfo.GetSummonConfirmSummoner"] = function() return (prompt() or {}).summoner end
        d["C_SummonInfo.IsSummonSkippingStartExperience"] = function() return (prompt() or {}).skippingStartExperience == true end
        d["C_SummonInfo.ConfirmSummon"] = function() reply(status.Accepted) end
        d["C_SummonInfo.CancelSummon"] = function() reply(status.Declined) end
        onUnit("C_IncomingSummon.IncomingSummonStatus", function(r)
            if r.guid == guid and S.player.summon then
                local row = active()
                return row and (row.reply or status.Pending) or status.None
            end
            return r.summonStatus or 0
        end, 0)
    end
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
    d["C_CreatureInfo.GetFactionInfo"] = function(id)
        if not id or id ~= select(3, _G.UnitRace("player")) then return nil end
        if S.player.race and not S.player.faction then return nil end
        local tag, name = _G.UnitFactionGroup("player")
        if tag and name then return { groupTag = tag, name = name } end
    end
    def("C_CreatureInfo.GetRaceInfo", function(_, id)
        local name, file, rid = nil, nil, nil
        if type(rawget(_G, "UnitRace")) == "function" then name, file, rid = _G.UnitRace("player") end
        if id ~= nil and rid == id then return { raceName = name, clientFileString = file, raceID = rid } end
        return nil
    end)
    -- TooltipInfoDocumentation. Each query returns fresh lines and colors
    -- without showing a tooltip or firing frame hooks.
    do
        local function data(kind, lines, id, link)
            if not lines then return end
            local out = { type = _G.Enum.TooltipDataType[kind], id = id, hyperlink = link, lines = {} }
            local types = _G.Enum.TooltipDataLineType
            for i, l in ipairs(lines) do
                out.lines[i] = { type = l.type or (i == 1 and kind == "Item" and types.ItemName or types.None),
                    leftText = l.left, rightText = l.right, leftColor = l.color and _G.CreateColor(unpack(l.color)),
                    rightColor = l.rightColor and _G.CreateColor(unpack(l.rightColor)) }
            end
            return out
        end
        local function gear(it)
            if it then return data("Item", itemTip(it), it.id, it.link) end
        end
        -- TooltipDataHandler maps getters to the same data sources as GameTooltip.
        local function installLookups()
            local function get(name, fn) d["C_TooltipInfo.Get" .. name] = fn end
            local function state() return st.capi.get() end
            local function extra() return state().tooltipData end
            local function result(kind, lines, id)
                local item = lines and lines.item
                if item then return data(kind == "Toy" and kind or "Item", lines, item.id, item.link) end
                return data(kind, lines, id)
            end
            local function record(kind, row, id)
                if kind == "Item" then return result(kind, tipSource.item(row), id) end
                return data(kind, tipSource.title(row), id)
            end
            for kind, names in pairs({
                Item = "BagItemChild BuybackItem ExistingSocketGem GuildBankItem HeirloomByItemID InboxItem LFGDungeonReward LFGDungeonShortageReward LootItem LootRollItem MerchantCostItem MerchantItem QuestItem QuestLogItem QuestLogSpecialItem SendMailItem SocketGem SocketedItem TradePlayerItem TradeTargetItem UpgradeItem",
                Currency = "BackpackToken CurrencyByID CurrencyToken LootCurrency QuestCurrency QuestLogCurrency",
                Spell = "Action Possession Shapeshift SpellBookItem", PetAction = "PetAction", EquipmentSet = "EquipmentSet",
                Achievement = "AchievementByID", InstanceLock = "InstanceLockEncountersComplete", Outfit = "Outfit", Totem = "Totem", Toy = "ToyByItemID",
            }) do
                for name in names:gmatch("%S+") do
                    get(name, function(first, ...)
                        local lines = tipSource["Set" .. name](first, ...)
                        local id
                        if name == "Action" then id = (action(first) or {}).id
                        elseif name == "SpellBookItem" then id = ((book())[first] or {}).id
                        elseif name == "AchievementByID" or name == "EquipmentSet" or name == "Outfit" or name == "CurrencyByID" then id = first end
                        return result(kind, lines, id)
                    end)
                end
            end
            for name, filter in pairs({ UnitAura = "", UnitBuff = " HELPFUL", UnitDebuff = " HARMFUL" }) do
                get(name, function(u, index, f)
                    local a = pick(u, index, (f or "") .. filter, "helpful")
                    return data("UnitAura", tipSource.aura(a), a and a.spellId)
                end)
            end
            local function locate(guid)
                local loc = _G.C_Item.GetItemLocation(guid)
                if not loc then return end
                if loc.equipmentSlotIndex then return S.equipment[loc.equipmentSlotIndex], loc.equipmentSlotIndex end
                return slotItem(loc.bagID, loc.slotIndex)
            end
            get("ItemByGUID", function(guid) local t = gear(locate(guid)); if t then t.guid = guid; return t end end)
            get("BagItem", function(bag, slot) return gear(slotItem(bag, slot)) end)
            get("OwnedItemByID", function(id) return gear(knownItem(id, true)) end)
            get("ItemByID", function(id, quality)
                local it = knownItem(id)
                if it and quality then it = copy(it); it.quality = quality end
                return gear(it)
            end)
            get("ItemByItemModifiedAppearanceID", function(id)
                local r = (state().transmog.sources or {})[id]
                if r then return record("Item", r) end
            end)
            get("ItemKey", function(id, level, suffix, required)
                for _, row in ipairs(state().auctions.rows or {}) do
                    local k = row.itemKey or row
                    if k.itemID == id and (not level or k.itemLevel == level) and (not suffix or (k.itemSuffix or 0) == suffix)
                        and (not required or (k.requiredLevel or 0) == required) then
                        local it = copy(row)
                        it.id, it.link = id, row.itemLink or row.link
                        return record("Item", it)
                    end
                end
                return gear(knownItem(id))
            end)
            local function spell(id)
                for _, r in ipairs(book()) do if r.id == id then return record("Spell", r, id) end end
                local r = spells[id]
                if not r and _G.C_Spell.GetSpellName then r = { name = _G.C_Spell.GetSpellName(id) } end
                return record("Spell", r, id)
            end
            get("SpellByID", spell)
            local function talent(row)
                if type(row) == "number" then return spell(row) end
                if row then return row.spellID and spell(row.spellID) or record("Spell", row, row.id or row.spellID) end
            end
            get("Talent", function(id) return talent((traits().talents or {})[id]) end)
            get("PvpTalent", function(id) return talent((extra().pvpTalents or {})[id]) end)
            get("TraitEntry", function(id)
                local r = (traits().entries or {})[id]
                if r then return talent((traits().definitions or {})[r.definitionID] or r) end
            end)
            get("MountBySpellID", function(id)
                for _, m in ipairs(state().mounts) do if m.spellID == id then return record("Mount", m, m.mountID) end end
            end)
            get("CompanionPet", function(guid)
                for _, p in ipairs((state().petJournal or {}).pets or {}) do
                    if p.petID == guid then return record("CompanionPet", p, p.speciesID) end
                end
            end)
            local function recipe(id)
                for _, r in ipairs((S.tradeskill or {}).recipes or {}) do if r.recipeID == id then return r end end
            end
            get("RecipeRankInfo", function(id, rank)
                local r = recipe(id)
                if r then return record("RecipeRankInfo", (r.ranks or {})[rank] or r, id) end
            end)
            get("RecipeReagentItem", function(id, slot)
                local r = recipe(id)
                local g = r and (r.reagents or {})[slot]
                if g then return record("Item", type(g) == "table" and g[1] or g) end
            end)
            local function output(id, quality, order)
                local r = recipe(id)
                if r then
                    local out = (r.orderOutputs or {})[order] or (r.qualityOutputs or {})[quality] or r.output
                    if out and out.hyperlink then out = copy(out); out.link = out.hyperlink end
                    return record("Item", out or (r.qualityItems or {})[quality] or r.factionItemID or r.item)
                end
            end
            get("RecipeResultItem", function(id, _, guid, level, quality) return output(id, quality) end)
            get("RecipeResultItemForOrder", function(id, _, order, level, quality) return output(id, quality, order) end)
            get("SlottedKeystone", function()
                local row = state().challenge.slotted
                if row then return record("Item", row.item or row) end
            end)
            get("AzeriteEssence", function(id)
                for _, row in ipairs((state().azerite or {}).essences or {}) do
                    if row.ID == id then return record("AzeriteEssence", row, id) end
                end
            end)
            get("AzeriteEssenceSlot", function(slot)
                local id = ((state().azerite or {}).slotted or {})[slot]
                if id then return d["C_TooltipInfo.GetAzeriteEssence"](id) end
            end)
            get("AzeritePower", function(_, level, id) return talent(((state().azerite or {}).powers or {})[id]) end)
            get("ArtifactItem", function() return record("Item", (extra().artifact or {}).item) end)
            get("ArtifactPowerByID", function(id) return talent(((extra().artifact or {}).powers or {})[id]) end)
            get("SocketedRelic", function(slot) return record("Item", ((extra().artifact or {}).relics or {})[slot]) end)
            for name, key in pairs({ Conduit = "conduits", EnhancedConduit = "enhancedConduits" }) do
                get(name, function(id, rank)
                    return record("EnhancedConduit", ((extra()[key] or {})[id] or {})[rank], id)
                end)
            end
            get("PvpBrawl", function(special) return record("PvPBrawl", extra()[special and "specialBrawl" or "brawl"]) end)
            get("WeeklyReward", function(id) return record("Item", (extra().weekly or {})[id]) end)
            get("RuneforgeResultItem", function(guid, level, power)
                return record("Item", ((extra().runeforge or {})[guid] or {})[power])
            end)
            get("ItemInteractionItem", function() return record("Item", (S.interaction or {}).item) end)
            get("MinimapMouseover", function() return record("MinimapMouseover", extra().minimap) end)
            get("WorldCursor", function()
                local row = extra().worldCursor
                if row then return record(row.kind or "Object", row, row.id) end
            end)
            get("WorldLootObject", function(token) return record("Object", (extra().worldLoot or {})[token]) end)

            -- TooltipComparisonManager takes GUIDs or links and combines paired slots.
            local function resolve(ref)
                if not ref then return end
                if ref.guid then return locate(ref.guid) end
                if ref.hyperlink then
                    for slot, it in pairs(S.equipment) do if it.link == ref.hyperlink then return it, slot end end
                    for _, b in pairs(S.bags) do
                        for _, it in pairs(b.slots or {}) do if it.link == ref.hyperlink then return it end end
                    end
                    return knownItem(tonumber(ref.hyperlink:match("item:(%d+)")))
                end
            end
            local function equipped(slot)
                return { guid = _G.C_Item.GetItemGUID(_G.ItemLocation:CreateFromEquipmentSlot(slot)), hyperlink = S.equipment[slot].link }
            end
            d["C_TooltipComparison.GetItemComparisonInfo"] = function(ref)
                local it, slot = resolve(ref)
                if not it then return end
                local slots = tipSource.compare({ id = it.id, link = it.link, equipLoc = it.equipLoc, slot = slot })
                if not slots or not slots[1] then return end
                local result = { method = _G.Enum.TooltipComparisonMethod.Single, item = equipped(slots[1]), additionalItems = {} }
                if slots[2] then
                    result.additionalItems[1] = equipped(slots[2])
                    if it.equipLoc == "INVTYPE_2HWEAPON" then result.method = _G.Enum.TooltipComparisonMethod.WithBothHands end
                end
                return result
            end
            d["C_TooltipComparison.CompareItem"] = function(item, tooltip, anchor)
                fire("TOOLTIP_SHOW_ITEM_COMPARISON", copy(item), tooltip, anchor)
            end
            d["C_TooltipComparison.GetItemComparisonDelta"] = function(item, equippedItem, paired, add)
                local stats, names, lines = {}, {}, {}
                local function merge(ref, sign)
                    local it = resolve(ref)
                    for key, value in pairs(it and it.stats or {}) do
                        if type(value) == "number" then
                            if not stats[key] then names[#names + 1] = key end
                            stats[key] = (stats[key] or 0) + sign * value
                        end
                    end
                end
                merge(item, 1); merge(equippedItem, -1); merge(paired, add and 1 or -1)
                table.sort(names)
                for _, key in ipairs(names) do
                    if stats[key] ~= 0 then lines[#lines + 1] = ("%+g %s"):format(stats[key], key) end
                end
                return lines
            end
        end
        installLookups()
        d["C_TooltipInfo.GetInventoryItem"] = function(unit, slot) return gear(worn(unit, slot)) end
        d["C_TooltipInfo.GetInventoryItemByID"] = function(id) return gear(knownItem(id)) end
        for _, method in ipairs({ "UnitAuraByAuraInstanceID", "UnitBuffByAuraInstanceID", "UnitDebuffByAuraInstanceID" }) do
            d["C_TooltipInfo.Get" .. method] = function(unit, id, filter)
                local lines, a = tipSource["Set" .. method](unit, id, filter)
                return data("UnitAura", lines, a and a.spellId)
            end
        end
        d["C_TooltipInfo.GetTrainerService"] = function(index) return data("Spell", tipSource.SetTrainerService(index)) end
        d["C_TooltipInfo.GetQuestPartyProgress"] = function(id, omitTitle, ignorePlayer)
            local q = tipSource.quest(id)
            if not q then return end
            local lines = {}
            if not omitTitle then lines[1] = { left = q.title } end
            for _, row in ipairs(q.partyProgress or {}) do
                if not ignorePlayer or row.unit ~= "player" then lines[#lines + 1] = row end
            end
            if #lines > 0 then return data("QuestPartyProgress", lines, id) end
        end
    end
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
    local build = {}
    function build.player(v)
        need(type(v) == "table", "player is a table such as { health = 50, maxHealth = 100, level = 20 }")
        validateMobThreat(v.threatByMob)
        for _, key in ipairs({ "nativeRealmID", "alternativeDefaultLanguageID" }) do
            need(v[key] == nil or isID(v[key]), "player." .. key .. " needs a positive integer")
        end
        need(v.selectedRealmName == nil or type(v.selectedRealmName) == "string", "player.selectedRealmName needs a string")
        for _, key in ipairs({ "minimumExpansion", "seasonDisplayExpansion" }) do
            local value = v[key]
            need(value == nil or value == 0 or isID(value), "player." .. key .. " needs a nonnegative integer")
        end
        if v.expansionLevelCaps ~= nil then
            need(type(v.expansionLevelCaps) == "table", "player.expansionLevelCaps needs a table")
            for id, cap in pairs(v.expansionLevelCaps) do
                need((id == 0 or isID(id)) and isID(cap), "player.expansionLevelCaps needs expansion IDs and positive level caps")
            end
        end
        if v.levelFeatures ~= nil then
            need(type(v.levelFeatures) == "table", "player.levelFeatures needs a table")
            for n, spells in pairs(v.levelFeatures) do
                need(isID(n), "player.levelFeatures needs positive level keys")
                validateIDs("player.levelFeatures", spells)
            end
        end
        for _, key in ipairs({"fullControl", "newlyBoosted", "outOfBounds", "threatWarnings", "allowLowLevelRaid"}) do
            need(v[key] == nil or type(v[key]) == "boolean", "player."..key.." needs a boolean")
        end
        need(v.playTime == nil or v.playTime == "partial" or v.playTime == "none", "player.playTime needs partial or none")
        local minutes = v.billingRestMinutes
        need(minutes == nil or type(minutes) == "number" and minutes >= 0 and minutes < math.huge,
            "player.billingRestMinutes needs a nonnegative duration")
        if v.seats ~= nil then recordList(v.seats, "player.seats") end
        if v.vehicleIndicator ~= nil then
            local layout = v.vehicleIndicator
            need(type(layout) == "table" and isID(layout.id) and isID(layout.texture) and v.seats,
                "player.vehicleIndicator needs id, texture, positions and player.seats")
            recordList(layout.positions, "player.vehicleIndicator.positions")
            for _, pos in ipairs(layout.positions) do
                need(isID(pos.seat) and v.seats[pos.seat]
                    and type(pos.x) == "number" and pos.x >= 0 and pos.x <= 1
                    and type(pos.y) == "number" and pos.y >= 0 and pos.y <= 1,
                    "vehicleIndicator positions need a seat and coordinates from 0 to 1")
            end
        end
        if v.vehicleEntry ~= nil then
            local entry = v.vehicleEntry
            need(v.vehicle == true and type(entry) == "table", "player.vehicleEntry needs a table and player.vehicle = true")
            need(type(v.controllingVehicle) == "boolean" or v.controllingVehicle == nil and v.seats ~= nil,
                "player.vehicleEntry needs player.controllingVehicle or player.seats")
            for _, key in ipairs({ "showVehicleFrame", "mayChooseExit", "hasPitch" }) do
                need(type(entry[key]) == "boolean", "player.vehicleEntry." .. key .. " needs a boolean")
            end
            need(type(entry.vehicleGUID) == "string" and entry.vehicleGUID ~= "", "player.vehicleEntry.vehicleGUID needs a nonempty string")
            if v.vehicleIndicator then
                need(entry.vehicleUIIndicatorID == nil, "player.vehicleEntry.vehicleUIIndicatorID comes from player.vehicleIndicator.id")
            else
                need(entry.vehicleUIIndicatorID == 0 or isID(entry.vehicleUIIndicatorID),
                    "player.vehicleEntry.vehicleUIIndicatorID needs a nonnegative integer")
            end
        end
        validatePowerByType(v.powerByType)
        if v.totems then
            need(type(v.totems) == "table", "player.totems needs a slot table")
            for slot, t in pairs(v.totems) do
                need(isID(slot) and type(t) == "table", "player.totems needs positive slot IDs and records")
                need(t.cannotDismiss == nil or type(t.cannotDismiss) == "boolean", "totem.cannotDismiss needs a boolean")
                for _, key in ipairs({"start", "duration"}) do
                    local n = t[key]
                    need(n == nil or type(n) == "number" and math.abs(n) < math.huge, "totem." .. key .. " needs a finite number")
                end
            end
        end
        if v.eventCPU ~= nil then
            local sample = v.eventCPU
            need(type(sample) == "table", "player.eventCPU needs a sample table")
            need(type(sample.ms) == "number" and sample.ms >= 0 and sample.ms < math.huge,
                "player.eventCPU.ms needs a finite nonnegative number")
            need(sample.calls == 0 or isID(sample.calls), "player.eventCPU.calls needs a nonnegative integer")
        end
        local e = rawget(_G, "Enum")
        if type(v.profiler) == "table" and v.profiler.message ~= nil then
            local msg = v.profiler.message
            local function member(values, value)
                for _, id in pairs(values) do if id == value then return true end end
            end
            local kinds = e.AddOnPerformanceMessageType
            need(type(msg) == "table" and member(kinds, msg.type) and member(e.AddOnProfilerMetric, msg.metric),
                "player.profiler.message needs a valid type and metric")
            need((msg.addOnName == nil and msg.type == kinds.OverallAddOnErrorDialog)
                or (type(msg.addOnName) == "string" and msg.addOnName ~= ""), "player.profiler.message needs an addOnName")
            for _, key in ipairs({"metricValue","thresholdValue"}) do
                local n = msg[key]
                need(type(n) == "number" and n >= 0 and n < math.huge, "player.profiler.message needs a nonnegative "..key)
            end
        end
        if v.net ~= nil then
            need(type(v.net) == "table", "player.net needs a table")
            local fraction = v.net.downloaded
            need(fraction == nil or type(fraction) == "number" and fraction >= 0 and fraction <= 1, "player.net.downloaded is a fraction from 0 to 1")
        end
        if v.actionBar ~= nil then
            need(type(v.actionBar) == "table", "player.actionBar needs a table")
            need(v.actionBar.toggles == nil or type(v.actionBar.toggles) == "table", "player.actionBar.toggles needs a table")
            for _, key in ipairs({ "page", "bonusIndex", "bonusOffset", "extraIndex", "overrideIndex", "vehicleIndex", "multiCastIndex", "tempShapeshiftIndex" }) do
                local n = v.actionBar[key]
                need(n == nil or type(n) == "number" and n % 1 == 0 and n >= (key == "bonusOffset" and 0 or 1)
                    and (key ~= "page" or n <= _G.NUM_ACTIONBAR_PAGES), "invalid player.actionBar." .. key)
            end
        end
        if type(v.season) == "string" and type(e) == "table" and type(e.SeasonID) == "table" then
            need(e.SeasonID[v.season] ~= nil, "player.season " .. v.season .. " is not in Enum.SeasonID")
        end
        local out = copy(v)
        for _, key in ipairs({"releaseTime", "noReleaseDuration", "areaSpiritHealTime"}) do
            local seconds = out[key]
            need(seconds == nil or type(seconds) == "number" and seconds >= 0 and seconds < math.huge,
                "player."..key.." needs nonnegative seconds")
        end
        for _, key in ipairs({"noReleaseUntilCancelled", "cannotBeResurrected"}) do
            need(out[key] == nil or type(out[key]) == "boolean", "player."..key.." needs a boolean")
        end
        need(out.resSicknessDuration == nil or type(out.resSicknessDuration) == "string",
            "player.resSicknessDuration needs display text")
        out.areaHealAt = out.ghost and out.areaSpiritHealTime and now() + out.areaSpiritHealTime or nil
        out.areaHealPending = nil
        out.releaseAt = out.releaseTime and now() + out.releaseTime
        out.noReleaseUntil = out.noReleaseDuration and now() + out.noReleaseDuration
        if out.spellConfirmations ~= nil then
            local rows, seen, count = out.spellConfirmations, {}, 0
            local key = "player.spellConfirmations"
            need(type(rows) == "table", key.." needs a list")
            for i, row in pairs(rows) do
                count = count + 1
                need(type(i) == "number" and i >= 1 and i % 1 == 0 and type(row) == "table", key.." needs a list of records")
                need(type(row.spellID) == "number" and row.spellID > 0 and row.spellID % 1 == 0 and not seen[row.spellID],
                    key.." needs distinct positive spellIDs")
                need(type(row.confirmType) == "number" and row.confirmType >= 0 and row.confirmType % 1 == 0
                    and type(row.text) == "string", key.." needs confirmType and text")
                need(row.duration == nil or type(row.duration) == "number" and row.duration >= 0 and row.duration < math.huge,
                    key.." duration must be nonnegative seconds")
                seen[row.spellID], row.started, row.reply = true, now(), nil
            end
            for i = 1, count do need(rows[i] ~= nil, key.." needs a dense list") end
        end
        if out.resurrectOffer ~= nil then
            local row = out.resurrectOffer
            need(type(row) == "table" and type(row.name) == "string" and row.name:find("%S"),
                "player.resurrectOffer needs a name")
            for _, key in ipairs({"timer","sickness"}) do
                need(row[key] == nil or type(row[key]) == "boolean", "player.resurrectOffer."..key.." needs a boolean")
            end
        end
        if out.summon then
            local row = out.summon
            need(type(row) == "table" and type(row.timeLeft) == "number" and row.timeLeft >= 0, "player.summon needs timeLeft in seconds")
            need(row.canTeleport == nil or type(row.canTeleport) == "boolean", "player.summon.canTeleport needs a boolean")
            row.expires, row.reply = now() + row.timeLeft, nil
        end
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
            local b = { size = spec.size or (out[bag] and out[bag].size) or (bag == -1 and bankSlots() or 16), slots = {}, bagType = spec.bagType, name = spec.name, item = itemOf(spec.item) }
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
            local timerIDs = {}
            for i, spec in ipairs(list) do
                need(type(spec) == "table" and spec.name, "an aura needs a name")
                local a = copy(spec)
                id = id + 1
                a.instanceID = a.instanceID or id
                if a.powerBarID ~= nil then
                    need(isID(a.powerBarID) and isID(a.instanceID)
                        and type(a.duration)=="number" and a.duration>0 and a.duration<math.huge
                        and type(a.expires)=="number" and a.expires>0 and a.expires<math.huge,
                        "powerBarID requires positive bar and instance IDs, duration and expires")
                    need(not timerIDs[a.instanceID], "duplicate power bar timer instanceID")
                    timerIDs[a.instanceID] = true
                end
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
            questRewards(out[i])
            if type(q.specialItem) == "table" and q.specialItem.cooldown ~= nil then
                itemOf(q.specialItem)
                local duration = q.specialItem.cooldown
                need(type(duration) == "number" and duration > 0 and duration < math.huge,
                    "quest.specialItem.cooldown needs positive seconds")
            end
            if q.timeLeft ~= nil then
                need(type(q.timeLeft) == "number" and q.timeLeft >= 0, "quest.timeLeft is seconds remaining")
                need(q.totalTime == nil or type(q.totalTime) == "number" and q.totalTime >= q.timeLeft, "quest.totalTime must cover timeLeft")
                out[i].expiresAt = now() + q.timeLeft
            end
        end
        for _, key in ipairs({ "completed", "accountCompleted", "disabled" }) do
            if v[key] then
                out[key] = {}
                for k, id in pairs(v[key]) do
                    if type(id) == "number" then out[key][id] = true elseif id == true then out[key][k] = true end
                end
            end
        end
        if v.maxNumQuests ~= nil then
            need(type(v.maxNumQuests) == "number" and v.maxNumQuests >= 0 and v.maxNumQuests % 1 == 0, "quests.maxNumQuests must be a nonnegative integer")
            out.maxNumQuests = v.maxNumQuests
        end
        if v.questLines ~= nil then
            need(type(v.questLines) == "table","quests.questLines must be a list")
            local count = 0
            for i,row in pairs(v.questLines) do
                need(isID(i) and type(row) == "table" and isID(row.mapID) and type(row.info) == "table"
                    and isID(row.info.questID) and isID(row.info.questLineID),"quests.questLines needs mapID, info.questID and info.questLineID")
                local kind = row.classification
                need(kind == nil or type(kind) == "number" and kind >= 0 and kind <= 10 and kind % 1 == 0,
                    "quests.questLines.classification must be a QuestClassification value")
                for _,key in ipairs({"available","forceVisible","ignoreAccountCompleted"}) do
                    need(row[key] == nil or type(row[key]) == "boolean","quests.questLines."..key.." must be boolean")
                end
                count = count+1
            end
            for i=1,count do need(v.questLines[i] ~= nil,"quests.questLines needs a dense list") end
            out.questLines = copy(v.questLines)
        end
        validateIDs("quests.availableCampaigns",v.availableCampaigns)
        out.availableCampaigns = copy(v.availableCampaigns)
        for _,key in ipairs({"campaigns","chapters"}) do
            local rows = v[key]
            if rows ~= nil then
                need(type(rows) == "table","quests."..key.." needs a table keyed by ID")
                for id,r in pairs(rows) do
                    need(isID(id) and type(r) == "table","quests."..key.." needs a row per ID")
                    need(r.info == nil or type(r.info) == "table","quests."..key.." info must be a table")
                    if key == "campaigns" then
                        validateIDs("quests.campaigns.chapterIDs",r.chapterIDs)
                        need(r.state == nil or (type(r.state) == "number" and r.state >= 0 and r.state <= 3
                            and r.state % 1 == 0),"quests.campaigns state must be a CampaignState")
                        need(r.currentChapterID == nil or isID(r.currentChapterID),"quests.campaigns currentChapterID must be an ID")
                        need(r.failureReason == nil or type(r.failureReason) == "table","quests.campaigns failureReason must be a table")
                    else
                        validateIDs("quests.chapters.questIDs",r.questIDs)
                        need(r.complete == nil or type(r.complete) == "boolean","quests.chapters complete must be boolean")
                    end
                end
                out[key] = copy(rows)
            end
        end
        for _, key in ipairs({ "bountySets", "zoneStories", "campaignHeaders" }) do
            if v[key] ~= nil then
                need(type(v[key]) == "table", "quests." .. key .. " must be a table")
                out[key] = copy(v[key])
            end
        end
        out.dailyCompleted = v.dailyCompleted
        out.selected = v.selected
        return out
    end
    function build.flyouts(v)
        need(type(v) == "table", "flyouts is keyed by flyout ID")
        for id, row in pairs(v) do
            need(type(id) == "number" and type(row) == "table" and type(row.slots or {}) == "table", "flyouts needs numeric IDs and slot lists")
            for _, slot in ipairs(row.slots or {}) do
                need(type(slot) == "number" or (type(slot) == "table" and type(slot.spellID) == "number"), "each flyout slot needs a spell ID")
            end
        end
        return copy(v)
    end
    function build.spellbook(v)
        need(type(v) == "table" and type(v.tabs) == "table", "spellbook is { tabs = { { name =, spells = { id, ... } } } }")
        need(v.overrides == nil or type(v.overrides) == "table", "spellbook.overrides maps spell IDs to replacement IDs")
        local out = { tabs = {}, overrides = {} }
        local seen = {}
        for id, replacement in pairs(v.overrides or {}) do
            need(type(id) == "number" and type(replacement) == "number" and not seen[replacement], "each replacement spell ID needs one base spell ID")
            out.overrides[id], seen[replacement] = replacement, true
        end
        for i, t in ipairs(v.tabs) do
            out.tabs[i] = copy(t); out.tabs[i].spells = {}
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
    function build.invitation(v)
        need(type(v) == "table", "invitation needs an inviter")
        local r = unitOf(v, "inviter", true)
        if not v.guid then generatedGroupGUID[r] = true end
        r.leader = true
        return r
    end
    function build.lockouts(v)
        need(type(v) == "table", "lockouts is { instances, bosses }")
        for _, key in ipairs({ "extendEnabled", "extendSupported" }) do
            need(v[key] == nil or type(v[key]) == "boolean", "lockouts." .. key .. " must be boolean")
        end
        need(v.redirects == nil or type(v.redirects) == "table", "lockouts.redirects must be a table")
        for map, rows in pairs(v.redirects or {}) do
            need(type(map) == "number" and type(rows) == "table", "lockouts.redirects needs a difficulty table per map ID")
            for from, to in pairs(rows) do
                need(type(from) == "number" and type(to) == "number", "lockouts.redirects needs numeric difficulty IDs")
            end
        end
        local out = copy(v)
        local function deadline(seconds, key)
            need(type(seconds) == "number" and seconds >= 0 and seconds < math.huge, "lockouts." .. key .. " needs seconds")
            return now() + seconds
        end
        out.bootAt = v.boot ~= nil and deadline(v.boot, "boot") or nil
        local p = out.pending
        if p ~= nil then
            need(type(p) == "table", "lockouts.pending must be a table")
            p.expiresAt, p.response = deadline(p.duration, "pending.duration"), nil
            need(p.extending == nil or type(p.extending) == "boolean", "lockouts.pending.extending must be boolean")
            if p.encounters == nil then p.encounters = {} end
            need(type(p.encounters) == "table", "lockouts.pending.encounters must be a list")
            local count = 0
            for i, e in pairs(p.encounters) do
                count = count + 1
                need(type(i) == "number" and i >= 1 and i % 1 == 0 and type(e) == "table" and type(e.name) == "string",
                    "lockouts.pending.encounters needs named rows")
                need(e.texture == nil or type(e.texture) == "string", "lockouts encounter texture must be a string")
                for _, key in ipairs({"killed", "ineligible"}) do
                    need(e[key] == nil or type(e[key]) == "boolean", "lockouts encounter " .. key .. " must be boolean")
                end
            end
            for i = 1, count do need(p.encounters[i], "lockouts.pending.encounters must be a list") end
        end
        for _, key in ipairs({ "instances", "bosses" }) do
            for _, r in ipairs(out[key] or {}) do
                need(type(r.reset) == "number" and r.reset >= 0, "lockout reset is seconds remaining")
                need(r.resettable == nil or type(r.resettable) == "boolean", "lockout resettable must be boolean")
                r.resetAt = now() + r.reset
            end
        end
        return out
    end
    function build.group(v)
        need(type(v) == "table" and type(v.members) == "table", "group is { type = \"party\"|\"raid\", members = { { name =, class =, role = } } }")
        local g = { type = v.type or "party", members = {}, player = copy(v.player or {}), everyoneAssist = v.everyoneAssist,
            category = v.category or ((v.lfg or v.walkIn) and 2 or 1), lfg = v.lfg, walkIn = v.walkIn, restrictPings = v.restrictPings,
            worldPVP = v.worldPVP, partyGUID = v.partyGUID }
        need(g.partyGUID == nil or type(g.partyGUID) == "string" and g.partyGUID ~= "", "group.partyGUID needs a nonempty GUID")
        need(g.worldPVP == nil or type(g.worldPVP) == "boolean", "group.worldPVP must be a boolean")
        need(v.raidMarkerSystemEnabled == nil or type(v.raidMarkerSystemEnabled) == "boolean", "group.raidMarkerSystemEnabled must be a boolean")
        for _, key in ipairs({ "lootMethod", "lootMethods", "lootMethodStyle", "lootMaster", "canInvite", "canCrossFaction", "crossFaction",
            "confirmations", "abandonVote", "keystoneOwner", "challengeRestrictions", "raidListEnabled", "raidListSupported", "raidMarkerSystemEnabled" }) do
            g[key] = copy(v[key])
        end
        if g.abandonVote then
            need(type(g.abandonVote) == "table", "group.abandonVote must be a table")
            for _, key in ipairs({ "duration", "votesRequired", "ownerWeight", "cooldown", "shutdown" }) do
                local value = g.abandonVote[key]
                need(value == nil or type(value) == "number" and value >= 0, "group.abandonVote." .. key .. " must be nonnegative")
            end
        end
        g.raidMarkers, g.readyInitiator, g.readyDuration = copy(v.raidMarkers), v.readyInitiator, v.readyDuration
        need(not g.readyDuration or (type(g.readyDuration) == "number" and g.readyDuration > 0), "readyDuration must be positive seconds")
        need(g.category == 1 or g.category == 2, "group.category is LE_PARTY_CATEGORY_HOME or LE_PARTY_CATEGORY_INSTANCE")
        need(g.type == "party" or g.type == "raid", "group type is \"party\" or \"raid\"")
        for i, m in ipairs(v.members) do
            g.members[i] = unitOf(m, "group member " .. i, true)
            if not m.guid then generatedGroupGUID[g.members[i]] = true end
            if m.lfgLocks ~= nil then
                recordList(m.lfgLocks, "lfgLocks")
                for _, lock in ipairs(m.lfgLocks) do
                    need(isID(lock.lfgID) and type(lock.reason) == "number",
                        "lfgLocks needs numeric lfgID and reason")
                end
            end
        end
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
        local event = externalEvent(v)
        if event ~= nil then
            need(type(event) == "table", "location.minimap.externalEvent is a table")
            for key, value in pairs(event) do
                need((key == "canShow" or key == "hasURL" or key == "isNew" or key == "launchResult")
                    and type(value) == "boolean", "location.minimap.externalEvent takes canShow, hasURL, isNew and launchResult booleans")
            end
        end
        if v.hearthDestination ~= nil then
            local dest = v.hearthDestination
            need(type(dest) == "table" and dest.hearthDestination == nil and (dest.zone or dest.mapID),
                "location.hearthDestination needs a destination zone or mapID")
            build.location(dest)
        end
        local out = copy(v)
        for _, field in ipairs({ "creatureFamilies", "creatureTypes" }) do
            need(v[field] == nil or type(v[field]) == "table", "location." .. field .. " needs an ID map")
            for id, row in pairs(v[field] or {}) do
                need(type(id) == "number" and type(row) == "table" and type(row.name) == "string", field .. " needs numeric IDs and named rows")
            end
        end
        local fogByID={}
        for _, map in pairs(out.maps or {}) do
            local fog=map.fogOfWar
            if client=="forever" and fog~=nil then
                need(type(fog)=="table" and isID(fog.fogOfWarID) and type(fog.backgroundAtlas)=="string"
                    and type(fog.maskAtlas)=="string" and type(fog.maskScalar)=="number"
                    and math.abs(fog.maskScalar)<math.huge,"location fogOfWar needs ID, atlases and finite maskScalar")
                local old=fogByID[fog.fogOfWarID]
                need(not old or (old.maskAtlas==fog.maskAtlas and old.backgroundAtlas==fog.backgroundAtlas
                    and old.maskScalar==fog.maskScalar),"conflicting location fogOfWar records")
                fogByID[fog.fogOfWarID]=fog
            end
            for _,r in ipairs(map.pois or {}) do
                if client=="forever" then
                    for _,key in ipairs({"isEvent","isDragonridingRace"}) do
                        need(r[key]==nil or (type(r[key])=="boolean" and isID(r.areaPoiID)),
                            "location POI "..key.." needs a boolean and areaPoiID")
                    end
                end
                for _,key in ipairs({"isTimed","hideTimerInTooltip"}) do
                    need(r[key]==nil or type(r[key])=="boolean","location POI "..key.." needs a boolean")
                end
                if r.timerSeconds~=nil then
                    need(isID(r.areaPoiID) and type(r.timerSeconds)=="number" and r.timerSeconds>=0
                        and r.timerSeconds<math.huge and r.isTimed~=false,"location POI timerSeconds needs a timed ID and nonnegative seconds")
                    r.timerEnd=now()+r.timerSeconds
                end
                if r.hub ~= nil then
                    need(isID(r.areaPoiID) and type(r.hub) == "table","location hub needs an areaPoiID and a table")
                    validateIDs("location.hub.quests",r.hub.quests)
                    validateIDs("location.hub.pois",r.hub.pois)
                end
            end
            need(map.taxiTexture == nil or isID(map.taxiTexture), "location taxiTexture needs a file ID")
            for _, r in ipairs(map.taxiNodes or {}) do
                need(r.cost == nil or copper(r.cost), "taxi node cost must be copper")
                need(r.legSeconds == nil or type(r.legSeconds) == "number" and r.legSeconds > 0, "legSeconds must be positive")
            end
        end
        if out.corpse and out.corpse.recoveryDelay then out.corpse.recoverAt = now() + out.corpse.recoveryDelay end
        return out
    end
    function build.input(v)
        need(type(v) == "table", "input is { buttons = { \"LeftButton\" }, pointer = { x, y } } (pointer in pixels from the lower left)")
        need(v.device == nil or v.device == "mouse" or v.device == "gamepad" or v.device == "keyboard",
            "input.device must be mouse, gamepad, or keyboard")
        need(v.gamepad == nil or type(v.gamepad) == "table", "input.gamepad is { activeDeviceID, enabled, bindings, devices }")
        if v.gamepad and v.gamepad.devices ~= nil then
            need(type(v.gamepad.devices) == "table", "input.gamepad.devices needs a device map")
            for id, row in pairs(v.gamepad.devices) do
                need(type(id) == "number" and type(row) == "table", "input.gamepad.devices needs numeric IDs and records")
            end
        end
        if client=="forever" and v.gamepad then
            for _,key in ipairs({"firstPetStorageSlot","firstActiveStanceSlot"}) do
                need(v.gamepad[key]==nil or isID(v.gamepad[key]),"input.gamepad."..key.." needs a positive slot index")
            end
        end
        local out = { buttons = {}, clickedButton = v.clickedButton, zoom = v.zoom, initialZoom = v.zoom, mouselooking = v.mouselooking, gamepad = copy(v.gamepad) }
        out.device = v.device
        if v.fieldSizes then
            need(type(v.fieldSizes) == "table", "input.fieldSizes maps font string names to byte limits")
            for name, size in pairs(v.fieldSizes) do
                need(type(name) == "string" and type(size) == "number" and size >= 0 and size % 1 == 0, "invalid font string field size")
            end
            out.fieldSizes = copy(v.fieldSizes)
        end
        out.composing, out.draggingThumb = v.composing, v.draggingThumb
        if v.keys ~= nil then
            need(type(v.keys) == "table", "input.keys needs a list of held keys")
            out.keys = {}
            for _, key in ipairs(v.keys) do
                need(type(key) == "string" and key ~= "", "input.keys needs key names")
                out.keys[key:upper()] = true
            end
        end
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
        local out, reserved = {}, {}
        for _, u in ipairs(v) do if u.guid then reserved[u.guid] = true end end
        for i, u in ipairs(v) do
            -- A generated GUID must not alias a supplied unit in another slot.
            repeat out[i] = unitOf(u, "nameplate " .. i) until u.guid or not reserved[out[i].guid]
        end
        return out
    end
    function build.cinematic(v)
        need(type(v) == "table", "cinematic needs a record")
        if v.movies ~= nil then
            need(type(v.movies) == "table", "cinematic.movies needs a movie ID map")
            for id, row in pairs(v.movies) do
                need(isID(id) and type(row) == "table", "cinematic.movies needs movie records keyed by ID")
                local done, total = row.downloaded, row.total
                need((done == nil or done == 0 or isID(done)) and (total == nil or total == 0 or isID(total))
                    and (done or 0) <= (total or 0), "movie downloaded bytes must be between zero and total")
                need(row.summary == nil or type(row.summary) == "string", "movie summary needs a string")
                for _, field in ipairs({ "inProgress", "isLocal", "playable", "readable" }) do
                    need(row[field] == nil or type(row[field]) == "boolean", "movie " .. field .. " needs a boolean")
                end
            end
        end
        return copy(v)
    end
    function build.interaction(v)
        need(type(v) == "table" and type(v.type) == "number", "interaction.type is an Enum.PlayerInteractionType")
        if v.choice then need(type(v.choice) == "table" and type(v.choice.options) == "table", "interaction.choice needs options") end
        local count = v.numRerolls
        need(count == nil or (type(count) == "number" and count >= 0 and count % 1 == 0),
            "interaction.numRerolls needs a nonnegative integer")
        need(v.waitingForResponse == nil or type(v.waitingForResponse) == "boolean", "interaction.waitingForResponse needs a boolean")
        local expiresAt = v.expiresAt
        need(expiresAt == nil or (type(expiresAt) == "number" and expiresAt >= 0 and expiresAt < math.huge),
            "interaction.expiresAt needs a finite virtual time")
        local cost = v.guildCharterCost
        need(cost == nil or (type(cost) == "number" and cost >= 0 and cost % 1 == 0), "interaction.guildCharterCost needs integer copper")
        local tabardCost = v.tabardCost
        need(tabardCost == nil or (type(tabardCost) == "number" and tabardCost >= 0 and tabardCost % 1 == 0),
            "interaction.tabardCost needs integer copper")
        need(v.tabardCanSave == nil or type(v.tabardCanSave) == "boolean", "interaction.tabardCanSave needs a boolean")
        need(v.tabardSavePending == nil or type(v.tabardSavePending) == "boolean", "interaction.tabardSavePending needs a boolean")
        return copy(v)
    end
    build.talkingHead = tableArea("talkingHead is a conversation line")
    function build.sounds(v)
        need(type(v) == "table" and type(v.entryCounts or {}) == "table", "sounds needs sound kit entry counts")
        for id, count in pairs(v.entryCounts or {}) do
            need(isID(id) and (count == 0 or isID(count)), "sounds.entryCounts needs kit IDs and nonnegative integer counts")
        end
        return copy(v)
    end
    function build.splashScreen(v)
        need(type(v) == "table" and type(v.canView) == "boolean", "splashScreen.canView needs a boolean")
        return copy(v)
    end
    function build.gossip(v)
        need(type(v) == "table", "gossip is { options = { { name, icon } }, availableQuests = { { title, questID } }, activeQuests = {}, friendship = {} }")
        local prompt = v.confirmation
        if prompt ~= nil then
            need(type(prompt) == "table" and type(prompt.id) == "number" and math.abs(prompt.id) < math.huge
                and type(prompt.text) == "string" and type(prompt.cost) == "number"
                and prompt.cost >= 0 and prompt.cost < math.huge and prompt.cost % 1 == 0,
                "gossip.confirmation needs an ID, text and nonnegative copper cost")
        end
        return copy(v)
    end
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
        need(v.bnLogin == nil or type(v.bnLogin) == "boolean", "social.bnLogin must be boolean")
        local out = copy(v)
        if client == "forever" then
            for _, key in ipairs({
                "socialUIEnabled", "quickJoinSupported", "quickJoinEnabled", "displayRaidRoles", "displayStoryModeTooltip",
            }) do
                need(out[key] == nil or type(out[key]) == "boolean", "social." .. key .. " must be boolean")
            end
        end
        if out.finder ~= nil then
            local f = out.finder
            need(type(f) == "table", "social.finder must be a table")
            need(f.pageSize == nil or type(f.pageSize) == "number" and f.pageSize > 0 and f.pageSize % 1 == 0, "social.finder.pageSize must be a positive integer")
            if f.postings ~= nil then
                need(type(f.postings) == "table", "social.finder.postings must be a list")
                for _, r in ipairs(f.postings) do
                    need(type(r) == "table" and r.clubId ~= nil and type(r.clubFinderGUID) == "string", "finder postings need clubId and clubFinderGUID")
                end
            end
        end
        if out.invites ~= nil then need(type(out.invites) == "table", "social.invites is a list of friend requests") end
        if out.self ~= nil then need(type(out.self) == "table", "social.self is a Battle.net account") end
        if out.who ~= nil then
            need(type(out.who) == "table", "social.who is a list of WhoInfo records")
            for _, w in ipairs(out.who) do need(type(w) == "table", "social.who entries are WhoInfo records") end
        end
        if out.totalWho ~= nil then
            need(type(out.totalWho) == "number" and out.totalWho % 1 == 0 and out.totalWho >= #list(out.who), "social.totalWho must include all who results")
        end
        if out.bnet ~= nil then need(type(out.bnet) == "table", "social.bnet is a list of accounts"); out.bnet = bnetAccounts(out.bnet) end
        if out.friendsOfFriends ~= nil then
            need(type(out.friendsOfFriends) == "table", "social.friendsOfFriends maps Battle.net account IDs to lists")
            for id, rows in pairs(out.friendsOfFriends) do
                need(isID(id), "social.friendsOfFriends needs a Battle.net account ID")
                recordList(rows, "social.friendsOfFriends")
                for _, row in ipairs(rows) do
                    need(isID(row.friendID) and type(row.accountName) == "string" and type(row.isMutual) == "boolean",
                        "social.friendsOfFriends rows need friendID, accountName and isMutual")
                end
            end
        end
        return out
    end
    function build.lfg(v)
        need(type(v) == "table", "lfg is { activities, results, dungeons, random, raids, queue, proposal, completion }")
        local out = copy(v)
        for _, field in ipairs({ "softRoles", "showSetRole", "canTeleport", "serverControlledBackfill" }) do
            need(out[field] == nil or type(out[field]) == "boolean", "lfg." .. field .. " needs a boolean")
        end
        if out.classRoles ~= nil then
            need(type(out.classRoles) == "table", "lfg.classRoles needs a class map")
            for class, roles in pairs(out.classRoles) do
                need(CLASS_ID[class] and type(roles) == "table", "lfg.classRoles needs class tokens and role records")
                for role, flag in pairs(roles) do
                    need((role == "tank" or role == "healer" or role == "damage") and type(flag) == "boolean",
                        "lfg.classRoles needs boolean tank, healer or damage flags")
                end
            end
        end
        for _, field in ipairs({ "random", "raids" }) do
            for _, id in ipairs(list(out[field])) do need(type(list(out.dungeons)[id]) == "table", "lfg." .. field .. " needs a known dungeon") end
        end
        for _, field in ipairs({ "queue", "proposal", "completion" }) do
            local r = out[field]
            if r then need(type(r) == "table" and type(list(out.dungeons)[r.id]) == "table", "lfg." .. field .. " needs a known dungeon") end
        end
        for _, row in pairs(list(out.dungeons)) do
            if type(row) == "table" and row.roleLocks ~= nil then
                need(type(row.roleLocks) == "table", "roleLocks needs a role map")
                for role, reasons in pairs(row.roleLocks) do
                    need(role == 1 or role == 2 or role == 3, "roleLocks needs roles 1 to 3")
                    recordList(reasons, "roleLocks")
                    for _, reason in ipairs(reasons) do
                        need(type(reason.reason_id) == "number"
                            and (reason.sub_reason == nil or type(reason.sub_reason) == "number")
                            and (reason.reason_string == nil or type(reason.reason_string) == "string"), "invalid roleLocks reason")
                    end
                end
            end
        end
        local function references(ids, field, headers)
            if ids == nil then return end
            need(type(ids) == "table", field .. " needs a list")
            for _, id in ipairs(ids) do
                need(type(id) == "number" and (headers and id < 0 or type(list(out.dungeons)[id]) == "table"),
                    field .. " needs a known dungeon")
            end
        end
        if out.roleCheck then
            need(type(out.roleCheck) == "table", "lfg.roleCheck needs a record")
            references(out.roleCheck.slots, "lfg.roleCheck.slots")
        end
        if out.partyID then references({out.partyID}, "lfg.partyID") end
        if out.readyCheck ~= nil then
            local check = out.readyCheck
            need(type(check) == "table" and (check.battlegroundName == nil or type(check.battlegroundName) == "string")
                and (check.isRequeue == nil or type(check.isRequeue) == "boolean"), "lfg.readyCheck needs a ready check record")
        end
        if out.queue and out.queue.suspendedPlayers ~= nil then
            need(type(out.queue.suspendedPlayers) == "table", "queue.suspendedPlayers needs names")
            for _, name in ipairs(out.queue.suspendedPlayers) do need(type(name) == "string", "queue.suspendedPlayers needs names") end
        end
        for _, key in ipairs({ "queueRoles", "pvpRoles" }) do
            if out[key] ~= nil then
                need(type(out[key]) == "table", "lfg." .. key .. " needs a record")
                for _, flag in pairs(out[key]) do need(type(flag) == "boolean", "lfg." .. key .. " needs boolean flags") end
            end
        end
        local function validExpiration(n) return n == nil or type(n) == "number" and n >= 0 and n < math.huge end
        for _, key in ipairs({ "deserterExpiration", "randomCooldownExpiration" }) do
            need(validExpiration(out[key]), "lfg." .. key .. " needs an expiration time")
        end
        if out.bootProposal ~= nil then
            local vote = out.bootProposal
            need(type(vote) == "table" and type(vote.targetName) == "string"
                and (vote.reason == nil or type(vote.reason) == "string")
                and (vote.myVote == nil or type(vote.myVote) == "boolean")
                and validExpiration(vote.expiration),
                "lfg.bootProposal needs a vote record")
            local total = vote.totalVotes == nil and 0 or vote.totalVotes
            local yes = vote.bootVotes == nil and 0 or vote.bootVotes
            need(type(total) == "number" and type(yes) == "number" and total % 1 == 0 and yes % 1 == 0
                and yes >= 0 and total >= yes,
                "lfg.bootProposal needs valid vote counts")
        end
        if client == "forever" then
            if out.proposalResult ~= nil then
                need(not out.proposal and (out.proposalResult == "failed" or out.proposalResult == "succeeded"),
                    "lfg.proposalResult needs failed or succeeded without a current proposal")
            end
            references(out.choiceOrder, "lfg.choiceOrder", true)
            if out.bestChoice ~= nil then references({out.bestChoice}, "lfg.bestChoice") end
            for _, row in pairs(list(out.dungeons)) do
                if type(row) == "table" then
                    references(row.pool, "dungeon pool")
                    for _, e in ipairs(list(row.encounters)) do need(type(e) == "table", "dungeon encounters need records") end
                end
            end
        end
        if out.queue and not out.queue.queuedTime then out.queue.queuedTime = now() end
        return out
    end
    build.traits = tableArea("traits is { activeConfigID, configs, nodes, entries, definitions, trees, bySpec, lastSelected, currencies, pvpTalents, talents }")
    function build.secrets(v)
        need(type(v) == "table", "secrets is { all = true } or a flag per predicate: auras, cooldowns, identity (or unitIdentity), health, power, casts, stats, threat, totems")
        local out = copy(v)
        if out.unitIdentity ~= nil then if out.identity == nil then out.identity = out.unitIdentity end; out.unitIdentity = nil end
        return out
    end
    build.raidProfiles = tableArea("raidProfiles is a list of named profiles")
    build.achievements = tableArea("achievements is keyed by achievement ID")
    build.titles = tableArea("titles is keyed by title ID")
    build.titleIcons = tableArea("titleIcons is keyed by program and version")
    build.chatBubbles = tableArea("chatBubbles is a list of frames")
    function build.journal(v)
        need(type(v) == "table" and type(v.tiers) == "table", "journal needs a list of tiers")
        return copy(v)
    end
    function build.encounters(v, reset)
        need(type(v) == "table", "encounters is { events = { { id, spellID, spellName, duration, elapsed, state } }, viewType }")
        local out = copy(v)
        -- TargetFrame uses five numbered boss tokens on both supported clients.
        if out.bosses ~= nil then
            need(type(out.bosses) == "table", "encounters.bosses needs numbered unit slots")
            local seen = {}
            for slot, boss in pairs(out.bosses) do
                need(isID(slot) and slot <= 5, "encounters.bosses slots must be 1 to 5")
                need(type(boss) == "table" and type(boss.guid) == "string" and boss.guid:find("%S")
                    and not seen[boss.guid], "each encounter boss needs a distinct GUID")
                seen[boss.guid] = true
                local row = unitOf(boss, "boss" .. slot)
                row.boss = true
                out.bosses[slot] = row
            end
        end
        local life = out.lifecycle
        if life ~= nil then
            local before = not reset and S.encounters and S.encounters.lifecycle
            need(type(life) == "table" and type(life.encounterName) == "string" and life.encounterName:find("%S"),
                "encounters.lifecycle needs a named encounter")
            for _, key in ipairs({ "encounterID", "difficultyID", "groupSize" }) do
                local n = life[key]
                need(type(n) == "number" and n >= 0 and n < math.huge and n % 1 == 0,
                    "encounters.lifecycle needs a nonnegative integer " .. key)
                need(not before or before.success ~= nil or before[key] == n,
                    "encounters.lifecycle must match the active " .. key)
            end
            need(not before or before.success ~= nil or before.encounterName == life.encounterName,
                "encounters.lifecycle must match the active encounterName")
            if life.success ~= nil then
                need(life.success == 0 or life.success == 1, "encounters.lifecycle.success must be 0 or 1")
                need(before and before.success == nil, "encounters.lifecycle can only end an active encounter")
                need(type(life.encounterUnitStatus) == "table", "encounters.lifecycle needs an encounterUnitStatus list")
                local count = 0
                for i, status in pairs(life.encounterUnitStatus) do
                    need(type(i) == "number" and i % 1 == 0 and i >= 1 and i <= #life.encounterUnitStatus
                        and type(status) == "table" and type(status.creatureID) == "number"
                        and status.creatureID > 0 and status.creatureID < math.huge and status.creatureID % 1 == 0
                        and type(status.creatureName) == "string" and type(status.remainingHealthPercent) == "number"
                        and status.remainingHealthPercent >= 0 and status.remainingHealthPercent <= 100,
                        "encounterUnitStatus entries need a creatureID, creatureName and remainingHealthPercent")
                    count = count + 1
                end
                need(count == #life.encounterUnitStatus, "encounterUnitStatus must be a dense list")
            end
        end
        need(out.tracks == nil or type(out.tracks) == "table", "encounters.tracks must be a list")
        local catalog = {}
        for _, e in ipairs(out.eventInfo or {}) do
            need(type(e.encounterEventID) == "number" and not catalog[e.encounterEventID], "encounters.eventInfo needs unique encounterEventIDs")
            catalog[e.encounterEventID] = true
        end
        local m, ids = out.damageMeter or {}, {}
        for _, session in ipairs(m.sessions or {}) do
            local id = session.sessionID
            need(type(id) == "number" and not ids[id], "damage meter sessions need unique sessionIDs")
            ids[id] = true
            need(session.durationSeconds == nil or (type(session.durationSeconds) == "number" and session.durationSeconds >= 0), "invalid damage meter duration")
            if m.running and id == m.currentID then session.started = now() - (session.durationSeconds or 0) end
            session.metrics = session.metrics or {}
            for metric, sources in pairs(session.metrics) do
                need(type(metric) == "number" and type(sources) == "table", "metrics map DamageMeterType to sources")
                for _, src in ipairs(sources) do
                    need(src.sourceGUID or src.sourceCreatureID, "damage meter sources need a GUID or creature ID")
                    local sum = 0
                    for _, spell in ipairs(src.combatSpells or {}) do
                        need(type(spell.spellID) == "number" and type(spell.totalAmount) == "number", "combat spells need spellID and totalAmount")
                        sum = sum + spell.totalAmount
                    end
                    if src.totalAmount == nil then src.totalAmount = sum end
                    need(type(src.totalAmount) == "number", "damage meter totalAmount must be numeric")
                end
            end
        end
        need((not m.currentID or ids[m.currentID]) and (not m.expiredID or ids[m.expiredID]), "damage meter IDs must reference sessions")
        local seen = {}
        for _, t in ipairs(out.tracks or {}) do
            need(type(t) == "table" and type(t.id) == "number" and not seen[t.id] and type(t.type) == "number"
                and type(t.maximumDuration) == "number" and t.maximumDuration >= (t.minimumDuration or 0),
                "encounter tracks need unique IDs, types and valid duration ranges")
            seen[t.id] = true
        end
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
    function build.tradeskill(v)
        need(type(v) == "table", "tradeskill is { name =, rank =, max =, recipes = { { name =, reagents = { { id, count } } } } }")
        local t = copy(v)
        for _, r in ipairs(t.recipes or {}) do
            need(type(r) == "table", "tradeskill recipes must be tables")
            if r.header then t.hasHeaders = true end
            if r.cooldown then
                need(type(r.cooldown) == "number" and r.cooldown >= 0, "tradeskill cooldown must be nonnegative seconds")
                r.readyAt = now() + r.cooldown
            end
        end
        return t
    end
    function build.mail(v)
        need(type(v) == "table", "mail is a list of { sender =, subject =, money =, items = { item } }")
        local out = copy(v)
        need(out.checkInterval == nil or type(out.checkInterval) == "number" and out.checkInterval >= 0 and out.checkInterval < math.huge,
            "mail checkInterval must be nonnegative seconds")
        local function flags(t, keys)
            for _, k in ipairs(keys) do need(t[k] == nil or type(t[k]) == "boolean", "mail " .. k .. " must be boolean") end
        end
        flags(out, {"open", "codEnabled"})
        out.open = out.open ~= false
        out.pendingCommands, out.checking, out.nextCheck, out.openingAll, out.sendShowing = nil, nil, nil, nil, nil
        local function validate(m)
            need(type(m) == "table", "mail entries must be tables")
            flags(m, {"canDelete", "canComplain", "isGM", "canReply", "wasReturned", "textCreated"})
            need(m.craftingOrder == nil or type(m.craftingOrder) == "table", "mail craftingOrder must be a table")
            for _, key in ipairs({ "money", "cod", "price" }) do
                local n = m[key]
                need(n == nil or type(n) == "number" and n >= 0 and n % 1 == 0, "mail " .. key .. " must be nonnegative copper")
            end
            for slot, item in pairs(m.items or {}) do
                need(type(slot) == "number" and slot > 0 and slot % 1 == 0, "mail attachment indices start at 1")
                itemOf(item)
            end
        end
        for _, m in ipairs(out) do validate(m) end
        if out.draft then validate(out.draft); out.draft.pending, out.draft.bagAttachments, out.draft.lockedItem = nil, nil, nil end
        return out
    end
    function build.guild(v)
        need(type(v) == "table" and v.name, "guild is { name =, rank =, rankIndex =, ranks = {}, members = {}, bank = { tabs = {}, money = n } }")
        if v.creationDate ~= nil then
            local date = v.creationDate
            need(type(date) == "table" and isID(date[1]) and date[1] <= 12 and isID(date[2]) and date[2] <= 31
                and isID(date[3]) and (v.accountCount == 0 or isID(v.accountCount)),
                "guild.creationDate needs month, day and year and guild.accountCount needs a nonnegative integer")
        end
        if v.party then
            local p = v.party
            need(type(p) == "table" and type(p.present) == "number" and p.present >= 0 and type(p.required) == "number" and p.required > 0
                and type(p.xpMultiplier) == "number", "guild.party needs present, required and xpMultiplier")
        end
        return copy(v)
    end
    function build.guildInvitation(v)
        need(type(v) == "table" and type(v.inviter) == "string" and v.inviter ~= "", "guildInvitation needs an inviter name")
        need(type(v.guild) == "table" and type(v.guild.name) == "string" and v.guild.name ~= "", "guildInvitation.guild needs a guild name")
        need(v.oldGuildName == nil or type(v.oldGuildName) == "string", "guildInvitation.oldGuildName needs a string")
        need(v.isNewGuild == nil or type(v.isNewGuild) == "boolean", "guildInvitation.isNewGuild needs a boolean")
        need(v.tabardInfo == nil or type(v.tabardInfo) == "table", "guildInvitation.tabardInfo needs a table")
        local out = copy(v)
        out.guild = build.guild(v.guild)
        return out
    end
    function build.currencies(v) need(type(v) == "table", "currencies is { list = { { id =, name =, count =, max =, header = true } } }"); return copy(v) end
    function build.cooldowns(v)
        need(type(v) == "table", "cooldowns is { spells = { [id] = { start =, duration =, remaining = } }, items =, actions =, inventory = }")
        local out = copy(v)
        -- Anchor remaining time once. Recomputing the start on each query keeps a pet slot locked forever.
        for _, cd in pairs(out.petactions or {}) do
            if cd.remaining and not cd.start then cd.start = now() - ((cd.duration or 0) - cd.remaining) end
        end
        return out
    end
    function build.cursor(v) need(type(v) == "table" and v.type, "cursor is { type = \"item\", id = n }"); local c = copy(v); if c.type == "item" then c.id = itemOf(c.id).id end; return c end
    function build.instance(v)
        need(type(v) == "table", "instance is { name =, type = \"party\", difficultyID =, maxPlayers =, instanceID = }")
        need(v.loading == nil or type(v.loading) == "boolean", "instance.loading needs a boolean")
        local timer = v.startTimer
        if timer ~= nil then
            need(v.type == "pvp" and type(timer) == "table" and isID(timer.total)
                and isID(timer.remaining) and timer.remaining <= timer.total,
                "instance.startTimer needs positive remaining and total seconds in a battleground")
        end
        local untilTime = v.difficultyCooldownUntil
        need(untilTime == nil or type(untilTime) == "number" and untilTime >= 0 and untilTime < math.huge,
            "instance.difficultyCooldownUntil needs a nonnegative time")
        return copy(v)
    end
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
        local out = { fishing = v.fishing }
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
            c.spellID = c.spellID or 0
            need(c.queuedSpellID == nil or unit:lower() == "player" and isID(c.queuedSpellID),
                "casting: queuedSpellID needs a positive player spell ID")
            local old = S.casting and S.casting[unit:lower()]
            if c.elapsed == nil and continuingCast(c, old, now()) then c.startTime = c.startTime or old.startTime end
            c.startTime = c.startTime or (now() - (c.elapsed or 0))
            c.texture = c.texture or (spells[c.spellID] and spells[c.spellID].icon) or QM
            if not c.channel and not c.castID then need(tonumber(c.spellID), "casting needs a numeric spellID") end
            out[unit:lower()] = c
        end
        return out
    end
    function build.questgiver(v)
        need(type(v) == "table", "questgiver is { available = { { id =, title = } }, active = { { id =, title =, completable = true } } }")
        local out = copy(v)
        out.available, out.active = out.available or {}, out.active or {}
        for _, list in ipairs({ out.available, out.active }) do
            for i, q in ipairs(list) do
                need(type(q) == "table" and q.title, "questgiver quest " .. i .. " needs a title")
                questRewards(q)
            end
        end
        if type(out.current) == "table" then questRewards(out.current) end
        return out
    end
    build.craft = build.tradeskill
    build.trainer = tableArea("trainer is { greeting, trainerType, services = { { name, category, cost } } }")
    function build.lootRolls(v)
        need(type(v) == "table", "lootRolls is a list of { item = id, timeLeft = ms, canNeed = true, bop = true }")
        local out = copy(v)
        for i, r in ipairs(out) do need(type(r) == "table" and r.item, "loot roll " .. i .. " needs an item") end
        return out
    end
    function build.pvp(v)
        need(type(v) == "table", "pvp is { queues = { { status =, mapName = } }, scores = {}, arena = { { specID = } } }")
        local out = copy(v)
        for _, key in ipairs({ "inspect", "honor" }) do
            local row = out[key]
            if row ~= nil then
                need(type(row) == "table", "pvp." .. key .. " needs an honor record")
                for _, period in ipairs({ "session", "yesterday", "thisWeek", "lastWeek", "lifetime" }) do
                    need(row[period] == nil or type(row[period]) == "table", "pvp." .. key .. "." .. period .. " needs a record")
                end
                local n = row.progress
                need(n == nil or type(n) == "number" and n >= 0 and n <= 1, "pvp." .. key .. ".progress must be between 0 and 1")
            end
        end
        for _, opponent in ipairs(out.arena or {}) do
            need(type(opponent) == "table" and (opponent.visible == nil or type(opponent.visible) == "boolean"),
                "pvp.arena needs records with optional boolean visible")
        end
        need(out.season == nil or out.season == 0 or isID(out.season), "pvp.season must be a nonnegative integer")
        need(out.seasonSecondsLeft == nil or type(out.seasonSecondsLeft) == "number"
            and out.seasonSecondsLeft >= 0 and out.seasonSecondsLeft < math.huge, "pvp.seasonSecondsLeft must be nonnegative seconds")
        if out.battlemasterIndex ~= nil then
            need(isID(out.battlemasterIndex) and type((out.battlegrounds or {})[out.battlemasterIndex]) == "table",
                "pvp.battlemasterIndex needs a battleground row")
        end
        for _, row in ipairs(out.battlegrounds or {}) do
            validateIDs("battleground.instances", row.instances)
            need(row.groupsAllowed == nil or type(row.groupsAllowed) == "boolean", "groupsAllowed needs a boolean")
        end
        need(out.queueLimit == nil or type(out.queueLimit) == "number" and out.queueLimit >= 0 and out.queueLimit % 1 == 0,
            "pvp.queueLimit must be a nonnegative integer")
        for i, q in pairs(out.queues or {}) do
            need(type(i) == "number" and i > 0 and i % 1 == 0 and type(q) == "table" and (not out.queueLimit or i <= out.queueLimit),
                "pvp.queues needs a valid battlefield slot")
        end
        out.snapshotTime = now()
        local m = out.match
        if m then
            need(type(m) == "table" and type(m.state) == "number" and m.state % 1 == 0 and m.state >= 0 and m.state <= 5,
                "pvp.match needs an Enum.PvPMatchState")
            need(m.kind == "arena" or m.kind == "battleground" or m.kind == "soloShuffle" or m.kind == "soloRBG", "invalid pvp.match kind")
            need(m.duration == nil or type(m.duration) == "number" and m.duration >= 0, "invalid pvp.match duration")
            need(m.state ~= _G.Enum.PvPMatchState.Complete or type(m.winner) == "number" and m.duration ~= nil,
                "a complete pvp.match needs a winner and duration")
            need(m.brawl == nil or type(m.brawl) == "table" and not m.rated, "a brawl needs an unrated match and a brawl info table")
        end
        return out
    end
    function build.bindings(v) need(type(v) == "table", "bindings is { list = { { command =, category =, key1 = } }, modifiedClick = { AUTOLOOTTOGGLE = \"SHIFT\" } }"); return copy(v) end
    function build.channels(v)
        need(type(v) == "table", "channels is a list of { name = }")
        if v.display ~= nil then
            need(type(v.display) == "table", "channels.display must be a list")
            for _, row in ipairs(v.display) do
                need(type(row) == "string" or type(row) == "table" and type(row.name) == "string",
                    "channels.display entries must be channel names or named display rows")
            end
        end
        if v.invites ~= nil then
            need(type(v.invites) == "table", "channels.invites must be a list")
            local seen = {}
            for _, invite in ipairs(v.invites) do
                need(type(invite) == "table" and type(invite.channel) == "string" and invite.channel:find("%S")
                    and type(invite.inviter) == "string" and invite.inviter:find("%S"),
                    "channels.invites entries need a channel name and inviter")
                local key = lower(invite.channel)
                need(not seen[key], "channels.invites has a duplicate channel name")
                seen[key] = true
            end
        end
        return copy(v)
    end
    function build.mirror(v) need(type(v) == "table", "mirror is a list of { timer = \"BREATH\", value =, maxvalue =, scale =, paused =, label = }"); return copy(v) end
    function build.macros(v)
        need(type(v) == "table", "macros is a list of { name =, icon =, body =, character = true }")
        for i, m in ipairs(v) do need(type(m) == "table" and m.name, "macro " .. i .. " needs a name") end
        return copy(v)
    end
    function build.trade(v)
        need(type(v) == "table" and copper(v.playerMoney or 0) and copper(v.targetMoney or 0), "trade holds playerMoney and targetMoney in copper")
        local trade = copy(v)
        if trade.request then need(type(trade.request) == "string", "trade.request is the name of the sender") end
        for slot, item in pairs(trade.playerItems or {}) do
            if type(item) == "number" then trade.playerItems[slot] = itemOf(item) end
        end
        return trade
    end
    function build.merchant(v) need(type(v) == "table", "merchant is { canRepair = true, items = { ... } }"); return copy(v) end
    for key in pairs(UNIT_AREAS) do build[key] = buildUnit end
    function build.pet(v)
        local pet = buildUnit(v)
        need(pet.expiresAt == nil or (type(pet.expiresAt) == "number" and pet.expiresAt >= 0 and pet.expiresAt < math.huge),
            "pet.expiresAt needs a nonnegative GetTime timestamp")
        for _, a in pairs(pet.actions or {}) do
            need(type(a) == "table", "pet.actions needs action records")
            need(a.castTime == nil or (type(a.castTime) == "number" and a.castTime >= 0 and a.castTime < math.huge),
                "pet action castTime needs nonnegative milliseconds")
        end
        return pet
    end

    -- the events each area fires (a candidate the client lacks is dropped by the caller)
    local fires = {}
    function fires.trade(v, old)
        if v.request then ev("TRADE_REQUEST", v.request); return end
        if not S.trade then return end
        if v.offerChanged ~= old.offerChanged then ev("TRADE_UPDATE_WARNINGS") end
        local changed = (v.targetMoney or 0) ~= (old.targetMoney or 0)
        if changed then ev("TRADE_MONEY_CHANGED") end
        for slot = 1, _G.TRADE_ENCHANT_SLOT do
            if not deepEq((v.targetItems or {})[slot], (old.targetItems or {})[slot]) then
                ev("TRADE_TARGET_ITEM_CHANGED", slot)
                changed = true
            end
        end
        if changed or not deepEq(v.playerItems or {}, old.playerItems or {}) then ev("TRADE_UPDATE") end
    end
    function fires.money() ev("PLAYER_MONEY") end
    function fires.input(v, old)
        local devices, previous = (v.gamepad or {}).devices or {}, (old.gamepad or {}).devices or {}
        for id in pairs(previous) do if not devices[id] then ev("GAME_PAD_DISCONNECTED") end end
        for id in pairs(devices) do if not previous[id] then ev("GAME_PAD_CONNECTED") end end
        local active = v.device == "gamepad"
        if active ~= (old.device == "gamepad") then ev("GAME_PAD_ACTIVE_CHANGED", active) end
    end
    function fires.power(v, old)
        local current, previous = playerRec(v), playerRec(old)
        local kind, token = powerOf(current)
        local oldKind = powerOf(previous)
        if kind ~= oldKind then ev("UNIT_DISPLAYPOWER", "player") end
        if current.maxPower ~= previous.maxPower then ev("UNIT_MAXPOWER", "player", token) end
        if current.power ~= previous.power then ev("UNIT_POWER_FREQUENT", "player", token) end
        local before, after = previous.powerByType or {}, current.powerByType or {}
        local ids = {}
        for id in pairs(POWER_TOKEN) do
            if id ~= kind and id ~= oldKind and (before[id] or after[id]) then ids[#ids + 1] = id end
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local prior, updated = resource(previous, id), resource(current, id)
            if (updated and updated.maxPower or 0) ~= (prior and prior.maxPower or 0) then
                ev("UNIT_MAXPOWER", "player", POWER_TOKEN[id])
            end
            if (updated and updated.power or 0) ~= (prior and prior.power or 0) then
                ev("UNIT_POWER_FREQUENT", "player", POWER_TOKEN[id])
            end
        end
    end
    function fires.formList(forms, old)
        local count = d.GetNumShapeshiftForms()
        local previous = type(old) == "number" and old or type(old) == "table" and #old or 0
        if count ~= previous then ev("UPDATE_SHAPESHIFT_FORMS"); return end
        if type(forms) ~= "table" or type(old) ~= "table" then return end
        local usabilityChanged
        for i, form in ipairs(forms) do
            local was = old[i]
            if type(form) == "table" and type(was) == "table"
                and (form.spellID ~= was.spellID or form.formID ~= was.formID
                    or (form.spellID == nil and form.formID == nil and form.name ~= was.name)) then
                ev("UPDATE_SHAPESHIFT_FORMS")
                return
            end
            if type(form) == "table" and type(was) == "table" and (form.castable == false) ~= (was.castable == false) then
                usabilityChanged = true
            end
        end
        if usabilityChanged then ev("UPDATE_SHAPESHIFT_USABLE") end
    end
    function fires.distance(unit, v, old)
        if type(v.distance) == "number" and type(old.distance) == "number" and (v.distance < 250) ~= (old.distance < 250) then
            ev("UNIT_DISTANCE_CHECK_UPDATE", unit, v.distance < 250)
        end
    end
    function fires.unitChanges(unit, v, old)
        fires.distance(unit, v, old)
        if v.phaseReason ~= old.phaseReason then ev("UNIT_PHASE", unit) end
        if (v.targetable == false) ~= (old.targetable == false) then ev("UNIT_TARGETABLE_CHANGED", unit) end
        if (not v.incomingRes) ~= (not old.incomingRes) then ev("INCOMING_RESURRECT_CHANGED", unit) end
        if (v.displayID or v.nativeDisplayID) ~= (old.displayID or old.nativeDisplayID) then
            ev("UNIT_MODEL_CHANGED", unit)
            ev("UNIT_PORTRAIT_UPDATE", unit)
        end
        local before, after = old.powerBarID or 0, v.powerBarID or 0
        if before ~= after then
            if before ~= 0 then ev("UNIT_POWER_BAR_HIDE", unit) end
            if after ~= 0 then ev("UNIT_POWER_BAR_SHOW", unit) end
        end
    end
    function fires.player(v, old)
        fires.unitChanges("player", v, old)
        if (v.maxLevel or 60) ~= (old.maxLevel or 60) then ev("PLAYER_MAX_LEVEL_UPDATE", "player") end
        if client == "era" then
            if (v.pvpRank or 0) ~= (old.pvpRank or 0) then ev("PLAYER_PVP_RANK_CHANGED", "player") end
            if (v.dead and 0 or v.health or 100) ~= (old.dead and 0 or old.health or 100) then ev("UNIT_HEALTH_FREQUENT", "player") end
        else
            if not deepEq(v.chargedPowerPoints or {}, old.chargedPowerPoints or {}) then ev("UNIT_POWER_POINT_CHARGE", "player") end
            if (v.pvp == true) ~= (old.pvp == true) then ev("PLAYER_PVP_FLAG_CHANGED", v.pvp == true) end
        end
        if (not v.stealthed) ~= (not old.stealthed) then ev("UPDATE_STEALTH") end
        if not st.combat and (not v.combat) ~= (not old.combat) then ev("PLAYER_IN_COMBAT_CHANGED", v.combat == true) end
        if (not v.xpDisabled) ~= (not old.xpDisabled) then ev(v.xpDisabled and "DISABLE_XP_GAIN" or "ENABLE_XP_GAIN") end
        if (not v.afk) ~= (not old.afk) or (not v.dnd) ~= (not old.dnd) then ev("PLAYER_FLAGS_CHANGED", "player") end
        if not deepEq(v.weaponEnchants or {}, old.weaponEnchants or {}) then ev("WEAPON_ENCHANT_CHANGED") end
        if (not v.moving) ~= (not old.moving) then ev(v.moving and "PLAYER_STARTED_MOVING" or "PLAYER_STOPPED_MOVING") end
        local bar, prior = v.actionBar or {}, old.actionBar or {}
        if (bar.bonusOffset or 0) ~= (prior.bonusOffset or 0) then ev("UPDATE_BONUS_ACTIONBAR") end
        if (bar.override == true) ~= (prior.override == true) then ev("UPDATE_OVERRIDE_ACTIONBAR") end
        if (bar.extra == true) ~= (prior.extra == true) then ev("UPDATE_EXTRA_ACTIONBAR") end
        if (v.vehicle == true) ~= (old.vehicle == true) then
            ev("UPDATE_VEHICLE_ACTIONBAR")
            ev("VEHICLE_UPDATE")
        end
        fires.formList(v.forms, old.forms)
        if v.alternativeDefaultLanguageID ~= old.alternativeDefaultLanguageID then
            ev("ALTERNATIVE_DEFAULT_LANGUAGE_CHANGED")
        end
        st.updateTotems(v, old)
        if v.areaHealAt and not old.areaHealAt then ev("AREA_SPIRIT_HEALER_IN_RANGE")
        elseif old.areaHealAt and not v.areaHealAt then ev("AREA_SPIRIT_HEALER_OUT_OF_RANGE") end
        if v.vehicle and v.seats and v.controllingVehicle == nil then
            v.controllingVehicle = d.UnitInVehicleControlSeat("player")
        end
        if v.vehicle and not old.vehicle and v.vehicleEntry then
            local entry = v.vehicleEntry
            local indicatorID = v.vehicleIndicator and v.vehicleIndicator.id or entry.vehicleUIIndicatorID
            for _, event in ipairs({ "UNIT_ENTERING_VEHICLE", "UNIT_ENTERED_VEHICLE" }) do
                ev(event, "player", entry.showVehicleFrame, v.controllingVehicle,
                    indicatorID, entry.vehicleGUID, entry.mayChooseExit, entry.hasPitch)
            end
        elseif old.vehicle and not v.vehicle then
            ev("UNIT_EXITING_VEHICLE", "player")
            ev("UNIT_EXITED_VEHICLE", "player")
        end
        if old.vehicleIndicator then ev("PLAYER_LOSES_VEHICLE_DATA", "player") end
        if v.vehicleIndicator then ev("PLAYER_GAINS_VEHICLE_DATA", "player", v.vehicleIndicator.id) end
        local _, powerToken = d.UnitPowerType("player")
        ev("UNIT_HEALTH", "player"); ev("UNIT_MAXHEALTH", "player")
        if (v.absorb or 0) ~= (old.absorb or 0) then ev("UNIT_ABSORB_AMOUNT_CHANGED", "player") end
        if (v.healAbsorb or 0) ~= (old.healAbsorb or 0) then ev("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "player") end
        if (v.incomingHeal or 0) ~= (old.incomingHeal or 0) then ev("UNIT_HEAL_PREDICTION", "player") end
        if v.dead and not old.dead then
            if st.recordCombatLog and _G.CombatLogGetCurrentEventInfo and not _G.C_CombatLog.IsCombatLogRestricted() then
                local flags = _G.Enum.CombatLogObject
                local mine = flags.AffiliationMine + flags.ReactionFriendly + flags.ControlPlayer + flags.TypePlayer
                st.combatLog = { now(), "UNIT_DIED", false, nil, nil, flags.None, 0, guid, d.UnitName("player"), mine, 0, n = 11 }
                st.recordCombatLog(st.combatLog, ev)
                ev("COMBAT_LOG_EVENT_UNFILTERED")
            end
            ev("UNIT_DIED", guid)
            ev("PLAYER_DEAD")
        end
        if old.ghost and not v.ghost and not v.dead then ev("PLAYER_UNGHOST") end
        ev("UNIT_POWER_UPDATE", "player", powerToken); ev("UNIT_LEVEL", "player")
        fires.power(v, old)
        if v.summon or old.summon then ev("INCOMING_SUMMON_CHANGED", "player") end
        if v.summon and v.summon.timeLeft > 0 then ev("CONFIRM_SUMMON", v.summon.reason or 0, v.summon.skippingStartExperience == true) end
        if v.selfResurrectOptions or old.selfResurrectOptions then ev("SELF_RES_SPELL_CHANGED") end
    end
    function fires.equipment(v, old)
        if averageItemLevel(v) ~= averageItemLevel(old) then ev("PLAYER_AVG_ITEM_LEVEL_UPDATE") end
        for _, slot in ipairs(alertSlots) do
            if alertStatus(v[slot]) ~= alertStatus(old[slot]) then ev("UPDATE_INVENTORY_ALERTS"); break end
        end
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
        local resized
        for _, bag in ipairs(order) do
            if bag == _G.BANK_CONTAINER then
                local now, before = (v[bag] or {}).slots or {}, (old[bag] or {}).slots or {}
                for slot = 1, bankSlots() do
                    if not deepEq(now[slot], before[slot]) then ev("PLAYERBANKSLOTS_CHANGED", slot) end
                end
            elseif not v[bag] or not old[bag] or v[bag].size ~= old[bag].size then resized = true end
            ev("BAG_UPDATE", bag)
        end
        if resized then ev("BAG_CONTAINER_UPDATE") end
        ev("BAG_UPDATE_DELAYED")
    end
    function fires.auras(v, old)
        local seen, order = {}, {}
        for unit in pairs(v) do seen[unit] = true end
        for unit in pairs(old) do seen[unit] = true end
        for unit in pairs(seen) do order[#order + 1] = unit end
        table.sort(order)
        for _, unit in ipairs(order) do
            ev("UNIT_AURA", unit, { isFullUpdate = true })
            local rows, deadlines = v[unit] or {}, {}
            for _, a in ipairs(rows) do
                if a.powerBarID then deadlines[a.expires] = true end
            end
            -- Remove simultaneous expirations before notifying the stock timer manager.
            for deadline in pairs(deadlines) do
                _G.C_Timer.After(math.max(0, deadline - now()), function()
                    if S.auras[unit] ~= rows then return end
                    local count = #rows
                    for i = count, 1, -1 do
                        local a = rows[i]
                        if a.powerBarID and a.expires == deadline then table.remove(rows, i) end
                    end
                    if #rows ~= count then
                        fire("UNIT_AURA", unit, { isFullUpdate = true })
                        fire("UNIT_POWER_BAR_TIMER_UPDATE", unit)
                    end
                end)
            end
            local notify = next(deadlines) ~= nil
            for _, a in ipairs(old[unit] or {}) do if a.powerBarID then notify = true; break end end
            if notify then ev("UNIT_POWER_BAR_TIMER_UPDATE", unit) end
        end
    end
    function fires.nameplates(v, old)
        -- Plate frames belong to token slots. A GUID moving to another
        -- slot must invalidate both bindings even if it remains visible.
        for i, u in ipairs(old) do
            if not v[i] or v[i].guid ~= u.guid then
                ev("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i)
                local frame = plateFrames[i]
                if frame then
                    if st.detachNamePlate then st.detachNamePlate(frame) else frame.UnitFrame.unit = nil end
                    frame.namePlateUnitToken = nil
                    if not v[i] then frame:Hide() end
                end
            end
        end
        for i, u in ipairs(v) do
            if not old[i] or old[i].guid ~= u.guid then
                local created = not plateFrames[i]
                local made = plateFrame(i)
                if made then
                    if st.attachNamePlate then st.attachNamePlate(made, "nameplate" .. i, created) end
                    if created then ev("NAME_PLATE_CREATED", made) end
                    made:SetShown(S.worldUIVisible ~= false)
                end
                ev("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
            end
        end
    end
    function fires.bosses(bosses, prior)
        for slot = 1, 5 do
            if (bosses[slot] and bosses[slot].guid) ~= (prior[slot] and prior[slot].guid) then
                ev("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
                break
            end
        end
    end
    function fires.encounters(v, old)
        local life, previous = v.lifecycle, old.lifecycle
        local inProgress = life ~= nil and life.success == nil
        local wasInProgress = previous ~= nil and previous.success == nil
        if st.capi and (life or wasInProgress) then
            local state = st.capi.get()
            state.flags.encounterInProgress = inProgress
            if inProgress and not wasInProgress and state.countdownEnd then
                -- Timer.lua identifies encounter cancellation by the absent initiator.
                if state.countdownEnd > now() then ev("CANCEL_PLAYER_COUNTDOWN", nil, true) end
                state.countdown, state.countdownEnd = nil, nil
            end
        end
        if inProgress and not wasInProgress then
            ev("ENCOUNTER_START", life.encounterID, life.encounterName, life.difficultyID, life.groupSize)
        elseif life and wasInProgress and not inProgress then
            if life.success == 1 then ev("BOSS_KILL", life.encounterID, life.encounterName) end
            ev("ENCOUNTER_END", life.encounterID, life.encounterName, life.difficultyID, life.groupSize,
                life.success, copy(life.encounterUnitStatus))
        end
        local m, before = v.damageMeter or {}, old.damageMeter or {}
        if m.currentID ~= before.currentID then ev("DAMAGE_METER_CURRENT_SESSION_UPDATED") end
        for _, session in ipairs(m.sessions or {}) do
            local metrics = {}
            for metric in pairs(session.metrics) do metrics[#metrics + 1] = metric end
            table.sort(metrics)
            for _, metric in ipairs(metrics) do ev("DAMAGE_METER_COMBAT_SESSION_UPDATED", metric, session.sessionID) end
        end
        local was, is = {}, {}
        for _, e in ipairs(old.events or {}) do was[e.id] = true end
        for _, e in ipairs(v.events or {}) do is[e.id] = true end
        for id in pairs(was) do if not is[id] then ev("ENCOUNTER_TIMELINE_EVENT_REMOVED", id) end end
        for _, e in ipairs(v.events or {}) do if not was[e.id] then ev("ENCOUNTER_TIMELINE_EVENT_ADDED", { id = e.id, spellID = e.spellID, spellName = e.spellName, duration = e.duration }) end end
    end
    function fires.screen() ev("DISPLAY_SIZE_CHANGED"); ev("UI_SCALE_CHANGED") end
    function fires.markers() ev("RAID_TARGET_UPDATE") end
    function fires.location(v, old)
        local function changed(key)
            for id, map in pairs(v.maps or {}) do
                local before = (old.maps or {})[id] or {}
                if not deepEq(map[key] or {}, before[key] or {}) then return true end
            end
            for id, map in pairs(old.maps or {}) do
                if not (v.maps or {})[id] and next(map[key] or {}) then return true end
            end
        end
        if changed("explored") then ev("MAP_EXPLORATION_UPDATED") end
        if changed("pois") then ev("AREA_POIS_UPDATED") end
        if client == "forever" and old.mapID and v.mapID and old.mapID ~= v.mapID then
            ev("PLAYER_MAP_CHANGED", old.mapID, v.mapID)
        end
        if v.taxiMapID ~= old.taxiMapID then
            if v.taxiMapID then ev("TAXIMAP_OPENED", _G.Enum.UIMapSystem.Taxi) else ev("TAXIMAP_CLOSED") end
        end
        if v.mapID ~= old.mapID or v.zone ~= old.zone then ev("ZONE_CHANGED_NEW_AREA") end
        if v.subzone ~= old.subzone then ev("ZONE_CHANGED") end
        if type(v.indoors) == "boolean" and type(old.indoors) == "boolean" and v.indoors ~= old.indoors then
            ev("ZONE_CHANGED_INDOORS")
        end
        if client == "forever" then
            local a, b = externalEvent(v) or {}, externalEvent(old) or {}
            for _, key in ipairs({ "canShow", "hasURL", "isNew" }) do
                if (a[key] == true) ~= (b[key] == true) then
                    ev("EXTERNAL_EVENT_URL_CHANGED")
                    break
                end
            end
        end
    end
    function fires.achievements(v, old)
        if v.available ~= true or old.available ~= true then return end
        local ids, tracked, refreshed = {}, {}
        if client == "forever" then
            local catalog = st.capi.get().contentTracking
            tracked = (catalog.tracked or {})[_G.Enum.ContentTrackingType.Achievement] or {}
        else
            for _, id in ipairs(v.tracked or {}) do tracked[id] = true end
        end
        for id, row in pairs(v) do
            if type(id) == "number" and type(row) == "table" and type(old[id]) == "table"
                and not row.isGuild and not old[id].isGuild then ids[#ids + 1] = id end
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local row, before, previous = v[id], old[id], {}
            for i, c in ipairs(before.criteria or {}) do previous[c.criteriaID or i] = c end
            for i, c in ipairs(row.criteria or {}) do
                local key = c.criteriaID or i
                local prior = previous[key]
                if prior and ((prior.quantity or 0) ~= (c.quantity or 0) or (prior.completed == true) ~= (c.completed == true)) then
                    if not refreshed then ev("CRITERIA_UPDATE"); refreshed = true end
                    if tracked[id] then ev("TRACKED_ACHIEVEMENT_UPDATE", id, key) end
                    if c.completed and not prior.completed and c.criteriaString then
                        if client == "forever" then ev("CRITERIA_EARNED", id, c.criteriaString, before.completed == true)
                        else ev("CRITERIA_EARNED", id, c.criteriaString) end
                    end
                end
            end
            if row.completed and (not before.completed or row.wasEarnedByMe and not before.wasEarnedByMe) then
                ev("ACHIEVEMENT_EARNED", id, before.completed == true)
            end
        end
    end
    function fires.quests(v, old)
        local previous = {}
        for _, q in ipairs(old) do if q.id and not q.header then previous[q.id] = q end end
        for _, q in ipairs(v) do
            local before = previous[q.id]
            if before and not q.header then
                local was, ready = complete(before), complete(q)
                if was ~= ready or not deepEq(before.objectives or {}, q.objectives or {}) then ev("QUEST_WATCH_UPDATE", q.id) end
                if q.isAutoComplete and not was and ready and not q.failed then ev("QUEST_AUTOCOMPLETE", q.id) end
            end
        end
        ev("QUEST_LOG_UPDATE")
        ev("UNIT_QUEST_LOG_CHANGED", "player")
    end
    function fires.flyouts(v, old)
        local ids = {}
        for id in pairs(v) do if old[id] then ids[#ids + 1] = id end end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local known = {}
            for _, slot in ipairs(old[id].slots or {}) do
                if type(slot) == "table" and type(slot.isKnown) == "boolean" then known[slot.spellID] = slot.isKnown end
            end
            for _, slot in ipairs(v[id].slots or {}) do
                if type(slot) == "table" and type(slot.isKnown) == "boolean"
                    and known[slot.spellID] ~= nil and known[slot.spellID] ~= slot.isKnown then
                    ev("SPELL_FLYOUT_UPDATE", id, slot.spellID, slot.isKnown)
                    known[slot.spellID] = nil
                end
            end
        end
    end
    function fires.spellbook(v, old)
        local previous, seen, usabilityChanged = {}, {}, false
        for _, tab in ipairs(old.tabs or {}) do
            for _, spell in ipairs(tab.spells) do previous[spell.id] = previous[spell.id] or spell end
        end
        ev("SPELLS_CHANGED")
        for line, tab in ipairs(v.tabs or {}) do
            for _, spell in ipairs(tab.spells) do
                local id = spell.id
                if not seen[id] then
                    seen[id] = true
                    if previous[id] then
                        local prior = previous[id]
                        if prior.icon ~= spell.icon then ev("SPELL_UPDATE_ICON", _G.FindBaseSpellByID(id) or id) end
                        if prior.rank ~= spell.rank or prior.description ~= spell.description then ev("SPELL_TEXT_UPDATE", id) end
                        if client == "forever" and prior.useCount ~= spell.useCount then
                            ev("SPELL_UPDATE_USES", id, _G.FindBaseSpellByID(id))
                        end
                        local usable, noMana = st.spellUsability(spell)
                        local wasUsable, wasNoMana = st.spellUsability(previous[id])
                        usabilityChanged = usabilityChanged or usable ~= wasUsable or noMana ~= wasNoMana
                    elseif not S.known[id] then
                        ev("LEARNED_SPELL_IN_SKILL_LINE", id, line, spell.isGuildPerkSpell == true)
                    end
                end
            end
        end
        if usabilityChanged then ev("SPELL_UPDATE_USABLE") end
    end
    function fires.active(v, old)
        local before, after
        for _, spell in ipairs((book())) do
            if spell.autoRepeat then
                if old[spell.id] then before = spell.id end
                if v[spell.id] then after = spell.id end
            end
        end
        if before ~= after then
            if before then ev("STOP_AUTOREPEAT_SPELL") end
            if after then ev("START_AUTOREPEAT_SPELL") end
        end
    end
    function fires.known() ev("SPELLS_CHANGED") end
    function fires.talents() ev("PLAYER_TALENT_UPDATE"); ev("CHARACTER_POINTS_CHANGED", 0) end
    function fires.actionbars(v, old)
        local seen, order = {}, {}
        for slot in pairs(v) do seen[slot] = true end
        for slot in pairs(old) do seen[slot] = true end
        for slot in pairs(seen) do order[#order + 1] = slot end
        table.sort(order)
        local changes = {}
        local checks = st.capi and st.capi.get().rangeChecks or {}
        for _, slot in ipairs(order) do
            ev("ACTIONBAR_SLOT_CHANGED", slot)
            local a, b = v[slot], old[slot]
            if checks[slot] and (a or {}).inRange ~= (b or {}).inRange then
                ev("ACTION_RANGE_CHECK_UPDATE", slot, a ~= nil and a.inRange == true, a ~= nil and a.inRange ~= nil)
            end
            if a and b and a.type == b.type and a.id == b.id and
                ((a.usable == false) ~= (b.usable == false) or (not a.noMana) ~= (not b.noMana)) then
                local usable, noMana = d.IsUsableAction(slot)
                changes[#changes + 1] = { slot = slot, usable = usable, noMana = noMana }
            end
        end
        if #changes > 0 then
            ev("ACTION_USABLE_CHANGED", changes)
            ev("ACTIONBAR_UPDATE_USABLE")
        end
    end
    function fires.group(g, old)
        if old.partyGUID and not g.members then ev("GROUP_LEFT", old.category, old.partyGUID) end
        if g.partyGUID and not old.members then ev("GROUP_FORMED", g.category, g.partyGUID) end
        ev("GROUP_ROSTER_UPDATE"); ev("PARTY_MEMBERS_CHANGED"); ev("RAID_ROSTER_UPDATE")
        if g.readyInitiator then startReady(g.readyInitiator, ev) end
        if not g.members or not old.members or g.category ~= old.category then return end
        local function identity(rec)
            -- An omitted GUID gets a new synthetic value on every fixture update.
            if generatedGroupGUID[rec] then return tostring(rec.name) .. "-" .. tostring(rec.realm or "") end
            return rec.guid
        end
        local function enabled(rec) return rec.connected ~= false and not (rec.dead or rec.ghost) end
        local previous, oldLeader, leader = {}
        for _, entry in ipairs(groupRoster(old)) do
            local id = identity(entry.rec)
            if entry.leader and not oldLeader then oldLeader = id end
            if not entry.isPlayer then previous[id] = entry.rec end
        end
        for _, entry in ipairs(groupRoster()) do
            local id = identity(entry.rec)
            if entry.leader and not leader then leader = id end
            local prior, rec = previous[id], entry.rec
            if not entry.isPlayer and prior then
                local unit = g.type == "raid" and "raid" .. entry.index or "party" .. entry.party
                if enabled(prior) ~= enabled(rec) then ev(enabled(rec) and "PARTY_MEMBER_ENABLE" or "PARTY_MEMBER_DISABLE", unit) end
                fires.distance(unit, rec, prior)
                if (not prior.outOfRange) ~= (not rec.outOfRange) then ev("UNIT_IN_RANGE_UPDATE", unit, not rec.outOfRange) end
                if (prior.otherParty == true) ~= (rec.otherParty == true) then ev("UNIT_OTHER_PARTY_CHANGED", unit) end
            end
        end
        if oldLeader ~= leader then ev("PARTY_LEADER_CHANGED") end
    end
    function fires.invitation(v, old)
        if v.name then
            if client == "era" then
                ev("PARTY_INVITE_REQUEST", v.name, v.isTank == true, v.isHealer == true, v.isDamage == true, v.isNativeRealm ~= false, v.allowMultipleRoles == true, v.guid)
            else
                ev("PARTY_INVITE_REQUEST", v.name, v.isTank == true, v.isHealer == true, v.isDamage == true, v.isNativeRealm ~= false, v.isCrossShard == true,
                    v.allowMultipleRoles == true, v.guid, v.questSessionActive == true)
            end
        elseif old.name then ev("PARTY_INVITE_CANCEL") end
    end
    for key, name in pairs(UNIT_AREAS) do
        fires[key] = function(v, old)
            if key == "softinteract" then
                if v.guid ~= old.guid then
                    local hidden = isSecRestricted(client, S, "identity")
                    ev(name, hidden and old.guid and makeSecret(old.guid) or old.guid, hidden and v.guid and makeSecret(v.guid) or v.guid)
                end
            elseif key == "softenemy" or key == "softfriend" then
                if v.guid ~= old.guid then ev(name) end
            elseif key == "pet" then ev(name, "player") elseif key == "targettarget" then ev(name, "target") else ev(name) end
            if not v.guid or v.guid ~= old.guid then return end
            fires.unitChanges(key, v, old)
            if key == "pet" then
                for slot, action in pairs(v.actions or {}) do
                    local prior = (old.actions or {})[slot]
                    if prior and (prior.usable ~= false and old.actionsUsable ~= false and not old.dead) ~= d.GetPetActionSlotUsable(slot) then
                        ev("PET_BAR_UPDATE_USABLE")
                        break
                    end
                end
                local xp = v.xp ~= old.xp or v.xpMax ~= old.xpMax
                local mood = v.happiness ~= old.happiness
                if v.totalPoints ~= old.totalPoints or v.usedPoints ~= old.usedPoints then ev("UNIT_PET_TRAINING_POINTS", "pet") end
                if xp then ev("UNIT_PET_EXPERIENCE", "player") end
                if mood then ev("UNIT_HAPPINESS", "pet") end
                if xp or mood then ev("PET_UI_UPDATE") end
            end
            if (v.connected == false) ~= (old.connected == false) then ev("UNIT_CONNECTION", key, v.connected ~= false) end
            if (not v.pvp) ~= (not old.pvp) then ev("UNIT_FLAGS", key) end
            if v.faction ~= old.faction then ev("UNIT_FACTION", key) end
            if (v.classification or "normal") ~= (old.classification or "normal") then ev("UNIT_CLASSIFICATION_CHANGED", key) end
        end
    end
    function fires.reputation() ev("UPDATE_FACTION") end
    function fires.skills() ev("SKILL_LINES_CHANGED") end
    function fires.professions() ev("SKILL_LINES_CHANGED") end
    function fires.tradeskill(v, old)
        if v.open == true and old.open ~= true then ev("TRADE_SKILL_SHOW") end
        if old.open == true and v.open ~= true then ev("TRADE_SKILL_CLOSE") end
        if v.open and old.open and v.name ~= old.name then ev("TRADE_SKILL_NAME_UPDATE") end
        if not v.linked and not old.linked and v.learned ~= false then
            local unknown = {}
            for _, row in ipairs(old.recipes or {}) do
                if isID(row.recipeID) and recipeField(row, "learned") == false then unknown[row.recipeID] = true end
            end
            for _, row in ipairs(v.recipes or {}) do
                if unknown[row.recipeID] and recipeField(row, "learned") == true then
                    ev("NEW_RECIPE_LEARNED", row.recipeID)
                    unknown[row.recipeID] = nil
                end
            end
        end
        ev("TRADE_SKILL_UPDATE")
    end
    function fires.trainer(v, old)
        if (v.open == true) ~= (old.open == true) then ev(v.open == true and "TRAINER_SHOW" or "TRAINER_CLOSED") end
    end
    function fires.craft(v, old)
        if (v.open == true) ~= (old.open == true) then ev(v.open == true and "CRAFT_SHOW" or "CRAFT_CLOSE") end
    end
    function fires.mail(v, old)
        if v.open and not old.open then ev("MAIL_SHOW")
        elseif old.open and not v.open then ev("MAIL_CLOSED") end
        ev("UPDATE_PENDING_MAIL")
        ev("MAIL_INBOX_UPDATE")
    end
    function fires.guild() ev("PLAYER_GUILD_UPDATE", "player"); ev("GUILD_ROSTER_UPDATE", false) end
    function fires.guildInvitation(v, old)
        if v.inviter then
            if S.guild or S.player.autoDeclineGuild then
                S.guildInvitation = nil
                if old.inviter then ev("GUILD_INVITE_CANCEL") end
                return
            end
            ev("GUILD_INVITE_REQUEST", v.inviter, v.guild.name, v.guild.achievementPoints or 0, v.oldGuildName or "",
                v.isNewGuild, v.tabardInfo)
        elseif old.inviter then
            ev("GUILD_INVITE_CANCEL")
        end
    end
    function fires.currencies() ev("CURRENCY_DISPLAY_UPDATE") end
    function fires.cursor(v, old) cursorChanged(ev, v, old) end
    function fires.instance(v, old)
        if v.loading then
            if not old.loading then
                ev("LOADING_SCREEN_ENABLED")
                ev("PLAYER_LEAVING_WORLD")
            end
            return
        end
        local entered = v.type == "pvp" and (old.loading or old.type ~= "pvp" or v.instanceID ~= old.instanceID)
        if old.startTimer and (entered or not v.startTimer) then
            ev("STOP_TIMER_OF_TYPE", _G.Enum.StartTimerType.PvPBeginTimer)
        end
        if entered then ev("PLAYER_ENTERING_BATTLEGROUND") end
        if v.startTimer and (entered or not deepEq(v.startTimer, old.startTimer)) then
            ev("START_TIMER", _G.Enum.StartTimerType.PvPBeginTimer, v.startTimer.remaining, v.startTimer.total)
        end
        if not old.loading and v.instanceID and v.instanceID == old.instanceID
            and old.groupSize and v.groupSize and v.groupSize ~= old.groupSize then ev("INSTANCE_GROUP_SIZE_CHANGED") end
        if old.loading then ev("PLAYER_ENTERING_WORLD", false, false) end
        ev("ZONE_CHANGED_NEW_AREA")
        if old.loading then ev("LOADING_SCREEN_DISABLED") end
    end
    function fires.rest(_, old, present)
        ev("UPDATE_EXHAUSTION")
        if (not present or not not old.resting) ~= d.IsResting() then ev("PLAYER_UPDATE_RESTING") end
    end
    function fires.merchant(_, _, present)
        if S.merchant then ev(present and "MERCHANT_UPDATE" or "MERCHANT_SHOW")
        elseif present then ev("MERCHANT_CLOSED") end
    end
    function fires.loot()
        local autoLoot = S.useAutoLootToggle == true
        S.useAutoLootToggle = nil
        ev("LOOT_READY", autoLoot)
        if client == "era" then ev("LOOT_OPENED", false) else ev("LOOT_OPENED", autoLoot, false) end -- isFromItem on Forever
    end
    function fires.casting(v, old)
        local seen, order = {}, {}
        for unit in pairs(v) do seen[unit] = true end
        for unit in pairs(old) do seen[unit] = true end
        for unit in pairs(seen) do order[#order + 1] = unit end
        table.sort(order)
        for _, unit in ipairs(order) do
            local c, was = v[unit], old[unit]
            if c then
                local function notify(name)
                    if c.castBarID ~= nil then ev(name, unit, c.castID, c.spellID, c.castBarID)
                    else ev(name, unit, c.castID, c.spellID) end
                end
                if continuingCast(c, was, now()) then
                    if c.startTime ~= was.startTime or c.duration ~= was.duration or (c.delay or 0) ~= (was.delay or 0) then
                        notify(empowered(c) and "UNIT_SPELLCAST_EMPOWER_UPDATE" or c.channel and "UNIT_SPELLCAST_CHANNEL_UPDATE" or "UNIT_SPELLCAST_DELAYED")
                    end
                    if (not c.notInterruptible) ~= (not was.notInterruptible) then
                        ev(c.notInterruptible and "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" or "UNIT_SPELLCAST_INTERRUPTIBLE", unit)
                    end
                else
                    -- Only supplied identities can link two fixture rows. Repeated anonymous casts still start anew.
                    if (not c.channel or empowered(c)) and not c.castID then c.castID = ("Cast-3-0-0-0-%d-0000000000"):format(c.spellID) end
                    notify(empowered(c) and "UNIT_SPELLCAST_EMPOWER_START" or c.channel and "UNIT_SPELLCAST_CHANNEL_START" or "UNIT_SPELLCAST_START")
                end
            elseif was then
                if was.channel then channelStop(ev, unit, was)
                else ev("UNIT_SPELLCAST_STOP", unit, was.castID, was.spellID) end
            end
        end
    end
    function fires.questgiver() ev("QUEST_GREETING") end
    function fires.lootRolls(v) for i, r in ipairs(v) do ev("START_LOOT_ROLL", i, r.timeLeft or 0) end end
    function fires.pvp(v, old)
        if (v.timerMS or 0) ~= (old.timerMS or 0) then ev("PVP_TIMER_UPDATE", "player") end
        local lifetime = (v.honor or {}).lifetime
        local prior = (old.honor or {}).lifetime or {}
        if lifetime and (lifetime.honorableKills ~= prior.honorableKills or lifetime.dishonorableKills ~= prior.dishonorableKills) then
            ev("PLAYER_PVP_KILLS_CHANGED", "player")
        end
        local arena, previous = v.arena or {}, old.arena or {}
        for i = 1, math.max(#arena, #previous) do
            local visible, was = (arena[i] or {}).visible, (previous[i] or {}).visible
            if visible ~= was then
                ev("ARENA_OPPONENT_UPDATE", "arena" .. i, visible and "seen" or visible == false and "unseen" or "cleared")
            end
        end
        for i, opponent in ipairs(arena) do
            local before = (old.arena or {})[i] or {}
            if opponent.specID and (opponent.specID ~= before.specID or (opponent.gender or 2) ~= (before.gender or 2)) then
                ev("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
                break
            end
        end
        ev("UPDATE_BATTLEFIELD_STATUS", 1)
        ev("UPDATE_BATTLEFIELD_SCORE")
        if not (st.surface.namespaces.C_PvP and st.surface.namespaces.C_PvP.GetActiveMatchState) then return end
        local states = _G.Enum.PvPMatchState
        local before, after = old.match and old.match.state or states.Inactive, v.match and v.match.state or states.Inactive
        if before == after then return end
        ev("PVP_MATCH_STATE_CHANGED")
        if after == states.Inactive then ev("PVP_MATCH_INACTIVE")
        elseif after == states.Complete then ev("PVP_MATCH_COMPLETE", v.match.winner, v.match.duration)
        elseif before == states.Inactive or before == states.Complete then ev("PVP_MATCH_ACTIVE") end
    end
    function fires.bindings() ev("UPDATE_BINDINGS") end
    function fires.channels(v)
        ev("CHANNEL_UI_UPDATE")
        for _, invite in ipairs(v.invites or {}) do ev("CHANNEL_INVITE_REQUEST", invite.channel, invite.inviter) end
    end
    function fires.cooldowns(v, old)
        ev("SPELL_UPDATE_COOLDOWN"); ev("BAG_UPDATE_COOLDOWN"); ev("ACTIONBAR_UPDATE_COOLDOWN")
        if not deepEq(v.petactions or {}, old.petactions or {}) then ev("PET_BAR_UPDATE_COOLDOWN") end
        for _, form in ipairs(forms()) do
            local id = type(form) == "table" and form.spellID
            if id and not deepEq((v.spells or {})[id], (old.spells or {})[id]) then
                ev("UPDATE_SHAPESHIFT_COOLDOWN")
                break
            end
        end
        local function charges(state)
            local out = {}
            for id, row in pairs(state.spells or {}) do
                if type(row) == "table" then out[id] = row.charges end
            end
            return out
        end
        if not deepEq(v.charges or {}, old.charges or {}) or not deepEq(charges(v), charges(old)) then
            ev("SPELL_UPDATE_CHARGES")
        end
    end
    function fires.mirror(v, old)
        local before, after = {}, {}
        for _, row in ipairs(old) do if row.timer then before[row.timer] = row end end
        for _, row in ipairs(v) do if row.timer then after[row.timer] = row end end
        for _, row in ipairs(old) do
            if row.timer and not after[row.timer] then ev("MIRROR_TIMER_STOP", row.timer) end
        end
        for _, row in ipairs(v) do
            local prior = before[row.timer]
            if row.timer and not prior then
                ev("MIRROR_TIMER_START", mirrorInfo(row))
            elseif prior and (row.paused or 0) ~= (prior.paused or 0) then
                ev("MIRROR_TIMER_PAUSE", row.timer, row.paused or 0)
            end
        end
    end
    function fires.stats(v, old)
        local function changed(key)
            return not deepEq(v[key], old[key])
        end
        -- UnitDocumentation and PaperDollInfoDocumentation give the event
        -- payloads. Compare snapshots because each set copies table values.
        if changed("attributes") then ev("UNIT_STATS", "player") end
        if changed("attackSpeed") then ev("UNIT_ATTACK_SPEED", "player") end
        if changed("attackBothHands") or changed("rangedAttack") then ev("UNIT_ATTACK", "player") end
        if changed("attackPower") or changed("weaponAttackPower") or changed("effectiveAttackPower") then ev("UNIT_ATTACK_POWER", "player") end
        if changed("damage") then ev("UNIT_DAMAGE", "player") end
        if changed("rangedDamage") then ev("UNIT_RANGEDDAMAGE", "player") end
        if changed("rangedAttackPower") then ev("UNIT_RANGED_ATTACK_POWER", "player") end
        if changed("armorList") or changed("resistance") then ev("UNIT_RESISTANCES", "player") end
        if changed("defense") or changed("defenseSkill") then ev("UNIT_DEFENSE", "player") end
        if changed("spellHaste") then ev("UNIT_SPELL_HASTE", "player") end
        if changed("rating") or changed("ratingBonus") then ev("COMBAT_RATING_UPDATE") end
        if changed("mastery") or changed("masteryEffect") then ev("MASTERY_UPDATE") end
        if changed("spellDamage") then ev("PLAYER_DAMAGE_DONE_MODS", "player") end
        if changed("spellDamage") or changed("spellHealing") then ev("SPELL_POWER_CHANGED") end
        if changed("speed") then ev("SPEED_UPDATE") end
        if changed("lifesteal") then ev("LIFESTEAL_UPDATE") end
        if changed("avoidance") then ev("AVOIDANCE_UPDATE") end
        if changed("sturdiness") then ev("STURDINESS_UPDATE") end
        local event = v.combatText
        if event and event.unit == S.combatTextUnit then ev("COMBAT_TEXT_UPDATE", event.kind) end
    end
    function fires.threatSnapshot()
        local rows, seen = {}, {}
        local function add(rec)
            if not rec or not rec.guid or seen[rec.guid] then return end
            seen[rec.guid] = true
            rows[rec.guid] = rec.threatByMob
        end
        for _, unit in ipairs({ "player", "target", "focus", "mouseover", "pet", "softenemy", "softfriend", "softinteract" }) do add(unitRec(unit)) end
        for _, entry in ipairs(groupRoster()) do add(entry.rec) end
        for _, plate in ipairs(S.nameplates or {}) do add(plate) end
        add(S.targettarget)
        for _, boss in pairs(S.encounters and S.encounters.bosses or {}) do add(boss) end
        return rows
    end
    function fires.threat(before)
        local changedMobs, changedActors = {}, {}
        local after = fires.threatSnapshot()
        if not next(before) and not next(after) then return end
        local fields = { "status", "leadStatus", "tanking", "leading", "scaledPct", "rawPct", "value", "percentageOfLead" }
        local function rowChanged(old, new)
            if old == new then return false end
            if not old or not new then return true end
            for _, key in ipairs(fields) do if old[key] ~= new[key] then return true end end
            return false
        end
        local function compare(actor, mob, old, new)
            if rowChanged(old, new) then
                changedMobs[mob] = true
                if (old and old.status) ~= (new and new.status) then changedActors[actor] = true end
            end
        end
        for actor, rows in pairs(before) do
            for mob, old in pairs(rows) do compare(actor, mob, old, after[actor] and after[actor][mob]) end
        end
        for actor, rows in pairs(after) do
            for mob, new in pairs(rows) do
                if not (before[actor] and before[actor][mob]) then compare(actor, mob, nil, new) end
            end
        end
        local function emit(event, changed)
            local tokens = {}
            for id in pairs(changed) do
                local token = d.UnitTokenFromGUID(id)
                if token then tokens[#tokens + 1] = token end
            end
            table.sort(tokens)
            for _, token in ipairs(tokens) do ev(event, token) end
        end
        emit("UNIT_THREAT_LIST_UPDATE", changedMobs)
        emit("UNIT_THREAT_SITUATION_UPDATE", changedActors)
    end
    function fires.social(v, old)
        local invites = {}
        for _, row in ipairs(v.finder and v.finder.postings or {}) do
            local guid = row.clubFinderGUID
            local current, previous = list(v.applications)[guid], list(old.applications)[guid]
            if current and clubInvited(current.status) and not (previous and clubInvited(previous.status)) then
                invites[#invites + 1] = guid
            end
        end
        if #invites > 0 then ev("CLUB_FINDER_APPLICANT_INVITE_RECIEVED", invites) end
        if client == "forever" and (v.socialUIEnabled == true) ~= (old.socialUIEnabled == true) then
            ev("SOCIAL_UI_SYSTEM_STATUS_UPDATED")
        end
        if client == "forever" and quickJoinEnabled(v) ~= quickJoinEnabled(old) then
            ev("SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED")
        end
        if not deepEq(v.friends, old.friends) then ev("FRIENDLIST_UPDATE") end
        if not deepEq(v.bnet, old.bnet) then ev("BN_FRIEND_LIST_SIZE_CHANGED") end
        if v.connected ~= true then return end
        -- BNet.lua resolves toast IDs by account. Initial snapshots are not sign-ins.
        if old.connected == true then
            local previous = {}
            for _, row in ipairs(old.bnet or {}) do
                if isID(row.bnetAccountID) then previous[row.bnetAccountID] = bnOnline(row) end
            end
            for _, row in ipairs(v.bnet or {}) do
                local id = row.bnetAccountID
                if previous[id] ~= nil and previous[id] ~= bnOnline(row) then
                    ev(previous[id] and "BN_FRIEND_ACCOUNT_OFFLINE" or "BN_FRIEND_ACCOUNT_ONLINE", id, false)
                end
            end
        end
        if v.invites and (old.connected ~= true or not old.invites) then
            ev("BN_FRIEND_INVITE_LIST_INITIALIZED", #v.invites)
        elseif v.invites then
            local pending = {}
            for _, row in ipairs(old.invites) do
                if type(row) == "table" and isID(row.inviteID) then pending[row.inviteID] = true end
            end
            for _, row in ipairs(v.invites) do
                if type(row) == "table" and isID(row.inviteID) and not pending[row.inviteID] and isID(row.bnetAccountID) then
                    ev("BN_FRIEND_INVITE_ADDED", row.bnetAccountID)
                end
            end
        end
    end
    function fires.lfg(v, old)
        local finder = client == "forever" and _G.C_LFGInfo.IsLFDEnabled()
        if v.deserterExpiration ~= old.deserterExpiration or v.randomCooldownExpiration ~= old.randomCooldownExpiration then
            ev("LFG_COOLDOWNS_UPDATED")
        end
        if not deepEq(v.bootProposal, old.bootProposal) then ev("LFG_BOOT_PROPOSAL_UPDATE") end
        if v.roleCheck and old.roleCheck then ev("LFG_ROLE_CHECK_UPDATE")
        elseif v.roleCheck then ev("LFG_ROLE_CHECK_SHOW", v.roleCheck.isRequeue == true)
        elseif old.roleCheck then ev("LFG_ROLE_CHECK_HIDE") end
        if v.queue then ev("LFG_QUEUE_STATUS_UPDATE") end
        if v.proposal then ev(old.proposal and "LFG_PROPOSAL_UPDATE" or "LFG_PROPOSAL_SHOW")
        elseif old.proposal then
            if finder and v.proposalResult == "failed" then ev("LFG_PROPOSAL_FAILED")
            elseif finder and v.proposalResult == "succeeded" then ev("LFG_PROPOSAL_SUCCEEDED")
            else ev("LFG_PROPOSAL_DONE") end
        end
        if finder and not deepEq(v.random or {}, old.random or {}) then ev("LFG_UPDATE_RANDOM_INFO") end
        if v.readyCheck and old.readyCheck then ev("LFG_READY_CHECK_UPDATE")
        elseif v.readyCheck then ev("LFG_READY_CHECK_SHOW", v.readyCheck.isRequeue == true)
        elseif old.readyCheck then ev("LFG_READY_CHECK_HIDE") end
        if v.completion and not old.completion then ev("LFG_COMPLETION_REWARD") end
    end
    function fires.interaction(v, old)
        if old.type and not old.closed and (old.type ~= v.type or v.closed) then
            if old.choice then ev("PLAYER_CHOICE_CLOSE") end
            interactionEvent(ev, old.type, false, d)
        end
        if v.type and not v.closed then
            if old.closed or old.type ~= v.type then
                interactionEvent(ev, v.type, true, d)
            end
            if v.choice then ev("PLAYER_CHOICE_UPDATE") end
            if tabardInteraction(v) then
                if v.tabardSavePending and (not tabardInteraction(old) or old.type ~= v.type or not old.tabardSavePending) then
                    ev("TABARD_SAVE_PENDING")
                elseif tabardCanSave(v) ~= tabardCanSave(old) then
                    ev("TABARD_CANSAVE_CHANGED")
                end
            end
        end
    end
    function fires.talkingHead(v, old)
        if S.conversationsDeferred then return end
        if next(v) then
            if not v.ignored then ev("TALKINGHEAD_REQUESTED") end
        elseif next(old) then
            ev("TALKINGHEAD_CLOSE")
        end
    end
    function fires.gossip(v, old)
        if not next(v) then
            ev("GOSSIP_CLOSED", false)
            return
        end
        ev("GOSSIP_SHOW")
        local prompt, prior = v.confirmation, old.confirmation
        if prompt and (not prior or prompt.id ~= prior.id or prompt.text ~= prior.text or prompt.cost ~= prior.cost) then
            ev("GOSSIP_CONFIRM", prompt.id, prompt.text, prompt.cost)
        elseif not prompt and prior then
            ev("GOSSIP_CONFIRM_CANCEL")
        end
    end
    function fires.macros() ev("UPDATE_MACROS") end

    local api = { dropMerchant = dropMerchant, cursorSource = cursorSource, removeQuest = removeQuest, questRow = questRow }
    -- Simulate an inbound server line. Sending chat never calls this path.
    do
        local fields = { distribution = true, text = true, name = true, guid = true, lineID = true,
            playerName2 = true, bnSenderID = true,
            language = true, languageID = true, channel = true }
        function api.incomingChat(row)
            need(type(row) == "table", "incomingChat needs a message table")
            for key in pairs(row) do need(fields[key], "unknown incomingChat field " .. tostring(key)) end
            local kind = row.distribution
            need(chatKinds[kind], "incomingChat needs a supported distribution")
            local account = chatKinds[kind] == "account"
            if account then need(isID(row.bnSenderID), "incomingChat needs a positive bnSenderID")
            else need(row.bnSenderID == nil, "bnSenderID needs an account message") end
            for _, key in ipairs({ "name", "guid", "text", "playerName2" }) do
                local optional = key == "playerName2" or (key ~= "text" and chatKinds[kind] == "notice") or (account and key == "guid")
                local value = row[key]
                local empty = key == "text" and (kind == "CHANNEL_JOIN" or kind == "CHANNEL_LEAVE")
                need((optional and value == nil) or (type(value) == "string" and (empty or value ~= "") and not value:find("%z")),
                    "invalid incomingChat." .. key)
            end
            need(isID(row.lineID), "incomingChat needs a positive lineID")
            need(row.language == nil or type(row.language) == "string", "incomingChat.language needs a string")
            need(row.languageID == nil or row.languageID == 0 or isID(row.languageID), "invalid incomingChat.languageID")
            local chat = st.capi.get().chat
            need(not (chat.lines and chat.lines[row.lineID]), "incomingChat.lineID already exists")
            local channel, index
            if chatKinds[kind] == "channel" or kind == "CHANNEL_NOTICE" then
                need(type(row.channel) == "string" and row.channel ~= "", "incomingChat needs a channel name")
                index = d.GetChannelName(row.channel)
                channel = S.channels and S.channels[index]
                if not channel or channel.disabled then return {} end
                if kind == "COMMUNITIES_CHANNEL" and not (channel.clubId and channel.streamId) then return {} end
            elseif kind == "GROUP" or kind == "RAID_WARNING" then
                local sender
                for _, member in ipairs(groupRoster()) do
                    if member.rec.guid == row.guid then sender = member; break end
                end
                if not sender then return {} end
                if kind == "RAID_WARNING" then
                    if not inRaid() or not (sender.leader or sender.assist or S.group.everyoneAssist) then return {} end
                else
                    kind = S.group.category == 2 and "INSTANCE_CHAT" or inRaid() and "RAID" or "PARTY"
                    if sender.leader then kind = kind .. "_LEADER" end
                end
            elseif (kind == "GUILD" or kind == "GUILD_ACHIEVEMENT" or kind == "OFFICER") and not d.IsInGuild() then
                return {}
            end
            local message = { "CHAT_MSG_" .. kind, chatPayload(client, row.text, channel, index, row) }
            message.n = #message
            chat.lines = chat.lines or {}
            chat.lines[row.lineID] = copy(row)
            return { message }
        end
    end
    api.AREAS = AREAS
    -- Replaces each area the spec names, clears an area given as false, and returns the events to fire. A bad area raises first, and
    -- changes nothing.
    -- Areas that are another name for an area (one store per concept): bnet is the Battle.net half of social ({ friends = list }),
    -- mirrors is mirror. challenge and equipmentSets live in st.capi (tests/fake_capi_state.lua), beside the keystone and the set calls,
    -- and ctx.character passes them on.
    local FORWARD = { "challenge", "equipmentSets" }
    function api.set(spec)
        need(type(spec) == "table", "ctx.character takes a table such as { money = 5000, target = { name = \"Defias\" } }")
        -- A transition, never persistent state. Removing a cast alone cannot tell us its outcome.
        if spec.castResult ~= nil then
            local result = spec.castResult
            need(next(spec) == "castResult" and next(spec, "castResult") == nil, "castResult needs a separate ctx.character call")
            need(type(result) == "table" and type(result.unit) == "string", "castResult needs a unit")
            local unit, outcome = result.unit:lower(), result.outcome
            need(outcome == "succeeded" or outcome == "failed" or outcome == "failed_quiet" or outcome == "interrupted",
                "castResult needs succeeded, failed, failed_quiet or interrupted")
            local cast = S.casting and S.casting[unit]
            need(cast and not cast.channel, "castResult needs a non-channel cast in casting for " .. unit)
            need(result.castID == nil or result.castID == cast.castID, "castResult castID does not match")
            need(type(cast.castID) == "string" and cast.castID ~= "" and type(cast.spellID) == "number" and cast.spellID > 0,
                "castResult needs a cast GUID and a positive spellID")
            need(cast.castBarID == nil or type(cast.castBarID) == "number", "castResult needs a numeric castBarID")
            local event = { "UNIT_SPELLCAST_" .. outcome:upper(), unit, cast.castID, cast.spellID, cast.castBarID, n = 5 }
            if outcome == "interrupted" then
                need(type(result.interruptedBy) == "string" and result.interruptedBy ~= "", "castResult needs interruptedBy GUID")
                event[5], event[6], event.n = result.interruptedBy, cast.castBarID, 6
            end
            S.casting[unit] = nil
            return { event, { "UNIT_SPELLCAST_STOP", unit, cast.castID, cast.spellID, cast.castBarID, n = 5 } }
        end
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
                local ok, v = pcall(function() if spec[a] == false then return idle()[a] end; return build[a](spec[a], spec.reset) end)
                if not ok then error(("ctx.character: %s: %s"):format(a, tostring(v)), 0) end
                nextS[a] = { v = v }
            end
        end
        -- Rebuilding a storage area replaces every instance, even when IDs match.
        -- A stale pickup must not move or delete the replacement.
        local from = S.cursor and S.cursor.type == "item" and S.cursor.from
        if from and not nextS.cursor and not spec.reset then
            local area = from.bag and "bags" or from.equip and (from.equip > 19 and "bags" or "equipment")
            if nextS[area] then nextS.cursor = {} end
        end
        pending = {}
        local oldBosses = S.encounters and S.encounters.bosses
        local oldThreat
        if spec.reset or nextS.player or nextS.group or nextS.encounters or nextS.nameplates or nextS.target or nextS.focus
            or nextS.softenemy or nextS.softfriend or nextS.softinteract or nextS.mouseover or nextS.pet or nextS.targettarget then
            oldThreat = fires.threatSnapshot()
        end
        if spec.reset then
            fires.nameplates({}, S.nameplates or {})
            local life = S.encounters and S.encounters.lifecycle
            if st.capi and life and life.success == nil then st.capi.get().flags.encounterInProgress = false end
            S.conversationsDeferred = nil
            S.lastPointerX, S.lastPointerY = nil, nil
            local fresh = idle()
            S.lastTarget, S.lastEnemy, S.inviteRequest, S.following = nil, nil, nil, nil
            S.lastFriend, S.selfHighlight, S.targetPriorityHighlight = nil, nil, nil
            S.useAutoLootToggle = nil
            S.spellRanges, S.swingRanges, S.pendingSpell, S.reticleID = nil, nil, nil, nil
            for _, a in ipairs(AREAS) do S[a] = fresh[a] end -- the unit areas, which the idle state leaves out, go too
        end
        if nextS.pet and S.casting and not nextS.casting then S.casting.pet = nil end
        for _, a in ipairs(AREAS) do
            if nextS[a] then
                olds[a] = S[a]
                S[a] = nextS[a].v
                if fires[a] then
                    local before = pending; pending = {}
                    fires[a](S[a] or {}, olds[a] or {}, olds[a] ~= nil)
                    for _, e in ipairs(pending) do before[#before + 1] = e end
                    pending = before
                end
            end
        end
        if st.clearMapCaches then st.clearMapCaches(spec.reset,nextS) end
        if st.pollPerformance and (spec.reset or nextS.player) then
            local p = S.player.profiler
            st.pollPerformance(p and p.enabled ~= false and p.message)
        end
        if nextS.target then spellRanges(ev) end
        -- A single update can replace both the threat records and the mob's unit token.
        if spec.reset or nextS.encounters then
            fires.bosses(S.encounters and S.encounters.bosses or {}, oldBosses or {})
        end
        if oldThreat then fires.threat(oldThreat) end
        local out = pending
        pending = nil
        if forward then
            local ok, evs = pcall(st.capi.set, forward)
            if not ok then error("ctx.character: " .. tostring(evs), 0) end
            for _, e in ipairs(evs) do out[#out + 1] = e end
        end
        return out
    end
    function api.get()
        st.syncCamera()
        return copy(S)
    end
    function api.forReload()
        local seen, ids = {}, setmetatable({}, { __mode = "k" })
        local snapshot = copy(S, seen)
        for item, guid in pairs(st.itemGUIDs) do
            if seen[item] then ids[seen[item]] = guid end
        end
        return snapshot, ids
    end
    function api.reset()
        st.exitRequest = nil
        st.gamepadTargeting, st.gamepadFilter = nil, nil
        if st.pollPerformance then st.pollPerformance(false) end
        for _,frame in pairs(plateFrames) do
            if st.detachNamePlate and rawget(frame,"UnitFrame") then st.detachNamePlate(frame) end
            frame.namePlateUnitToken=nil
            frame:Hide()
        end
        S = idle()
        if st.clearMapCaches then st.clearMapCaches(true) end
    end
    -- A group of one unit state shared with the harness (the test reads it back): the table itself.
    api.state = function() return S end
    api.worn = worn
    api.tooltip = tipSource
    api.itemOf = itemOf
    st.character = api
    return d
end
