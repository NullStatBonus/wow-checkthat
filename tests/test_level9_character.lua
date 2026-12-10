-- Offline level 9: the character state model (ctx.character), the item database, registries and the C_* functions that read the state.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local J, watch, charError, withState = W.J, W.watch, W.charError, W.withState

-- === feat/l9-charstate: the character state model (tests/fake_character.lua, ctx.character) ===
-- Each area: the idle answer, then the answer with a filled state, then the level 8 answer (ctx.character needs level 9).

test("level 9 character: the idle character is the same as before (no gear, empty bags, no group, no target)", function()
    T.eq(ok(9, function()
        return J(GetInventoryItemLink("player", 1), C_Container.GetContainerNumSlots(0), J(C_Container.GetContainerNumFreeSlots(0)), C_Container.GetContainerNumSlots(1),
            GetNumGroupMembers(), IsInGroup(), UnitExists("target"), UnitExists("player"), GetMoney(), J(GetNumQuestLogEntries()), GetNumSpellTabs(),
            UnitName("target"), IsInGuild(), GetNumFactions(), HasNewMail(), GetInboxNumItems(), GetCursorInfo(), GetNumSkillLines(), IsInInstance(),
            UnitName("player"), UnitHealth("player"), UnitHealth("target"), GetCursorPosition())
    end, ERA), "returned [nil|20|20|0|0|0|false|false|true|0|0|0|1|nil|false|0|false|0|nil|0|false|Tester|100|0|960|540]")
end)

test("level 9 character: every function the model answers is installed from character-state", function()
    local restore = H.snapshot()
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
        clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
    for _, name in ipairs({ "UnitExists", "UnitName", "UnitHealth", "GetInventoryItemLink", "C_Container.GetContainerItemInfo", "UnitAura", "GetQuestLogTitle",
        "GetSpellBookItemName", "GetActionInfo", "GetRaidRosterInfo", "GetFactionInfo", "GetSkillLineInfo", "GetInboxHeaderInfo", "GetGuildRosterInfo",
        "GetSpellCooldown", "GetCursorInfo", "GetInstanceInfo", "IsInGroup", "GetMoney" }) do
        T.eq(st.installedFrom[name], "character-state", name)
    end
    T.ok(st.character and st.character.set, "st.character")
    T.eq(st.installedFrom.GetCVar, "fake_defaults.lua (behavior)")
    restore()
end)

test("level 9 character: ctx.character needs level 9, and a bad area or item raises", function()
    local d8, s8 = at(8, function(ctx) ctx.character({ money = 1 }) end, ERA)
    T.eq(s8.ok, false)
    T.ok(tostring(s8.detail):find("needs offline level 9", 1, true), s8.detail)
    charError({ nonsense = 1 }, "unknown area nonsense")
    charError({ equipment = { [30] = 1 } }, "not an inventory slot")
    charError({ equipment = { [1] = "x" } }, "an item is an id")
    charError({ bags = { [0] = { slots = { [99] = 1 } } } }, "outside its 20 slots")
    charError({ group = { type = "guild", members = {} } }, "party")
    charError({ money = -1 }, "number of copper")
    charError({ auras = { player = { { spellId = 1 } } } }, "needs a name")
end)

test("level 9 character: equipment answers from the slots and fires its events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED")
        ctx.character({ equipment = { [1] = { id = 12640, quality = 4, durability = 30, maxDurability = 60, texture = 133070 }, [16] = 19019 } })
        local dur, max = GetInventoryItemDurability(1)
        return J(GetInventoryItemLink("player", 1), GetInventoryItemID("player", 1), GetInventoryItemTexture("player", 1), GetInventoryItemQuality("player", 1),
            dur, max, GetInventoryItemID("player", 16), GetInventoryItemLink("player", 2), GetInventoryItemID("target", 1), (GetInventorySlotInfo("HEADSLOT")),
            (GetRepairAllCost()), table.concat(got, ","))
    end, ERA), "returned [|cffa335ee|Hitem:12640::::::::60::::::::::|h[Lionheart Helm]|h|r|12640|133070|4|30|60|19019|nil|nil|1|300|PLAYER_EQUIPMENT_CHANGED|1|false,PLAYER_EQUIPMENT_CHANGED|16|false,UNIT_INVENTORY_CHANGED|player]")
end)

-- gap I3: measured on Era 1.15.9 and Forever 1.60.1: one value away from a repair vendor, two at one, the second true only when something needs repair.
test("level 9 character: GetRepairAllCost answers one value without a repair vendor, and two at one with true only for a cost", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = { [1] = { id = 12640, durability = 30, maxDurability = 60 } } })
        local a = select("#", GetRepairAllCost())
        ctx.character({ merchant = { canRepair = true } })
        local b, c = GetRepairAllCost()
        ctx.character({ equipment = { [1] = { id = 12640, durability = 60, maxDurability = 60 } } })
        local d, e = GetRepairAllCost()
        return J(a, select("#", GetRepairAllCost()), b, c, d, e)
    end, ERA), "returned [1|2|300|true|0|false]")
end)

-- gap I4: measured on Era 1.15.9 and Forever 1.60.1: an id that does not exist answers no value (not nil); a nil argument is an error.
test("level 9 character: GetItemInfo and GetItemInfoInstant answer no value for an id that does not exist and fail on nil", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local function count(f, ...) return select("#", f(...)) end
            local a = J(count(C_Item.GetItemInfo, 999999999), count(C_Item.GetItemInfo, 0), count(C_Item.GetItemInfo, -1), count(C_Item.GetItemInfo, "notanitem"),
                count(C_Item.GetItemInfoInstant, 999999999), count(C_Item.GetItemInfoInstant, "item:999999999"))
            local e1, e2 = select(2, pcall(C_Item.GetItemInfo, nil)), select(2, pcall(C_Item.GetItemInfoInstant, nil))
            return J(a, tostring(e1):find("Usage", 1, true) ~= nil, tostring(e2):find("Usage", 1, true) ~= nil)
        end, client), "returned [0|0|0|0|0|0|true|true]")
    end
end)

-- gap I20: the link of a real item on Era 1.15.9 and Forever 1.60.1 (empty fields; Forever has a colour name and 1482 after the level).
test("level 9 character: an item the test names gets the link format measured on each client", function()
    local function link() return function(ctx)
        ctx.character({ equipment = { [1] = { id = 12640, quality = 3, name = "Helm" } } })
        return GetInventoryItemLink("player", 1)
    end end
    T.eq(ok(9, link(), ERA), "returned [|cff0070dd|Hitem:12640::::::::60::::::::::|h[Helm]|h|r]")
    T.eq(ok(9, link(), FOREVER), "returned [|cnIQ3:|Hitem:12640::::::::60:1482:::::::::|h[Helm]|h|r]")
end)

-- gap I9: GetLootSlotInfo of an item answers nine values on Era and ten on Forever, the quality fifth; LOOT_OPENED has one argument on Era and two on Forever.
test("level 9 character: a loot slot answers the measured values and LOOT_OPENED the measured arguments", function()
    local function f(ctx)
        local got = watch("LOOT_OPENED")
        ctx.character({ loot = { { id = 2592, count = 3, quality = 2, name = "Cloth" } } })
        return J(select("#", GetLootSlotInfo(1)), select(4, GetLootSlotInfo(1)), select(5, GetLootSlotInfo(1)), table.concat(got, ","))
    end
    T.eq(ok(9, f, ERA), "returned [9|nil|2|LOOT_OPENED|false]")
    T.eq(ok(9, f, FOREVER), "returned [10|nil|2|LOOT_OPENED|false|false]")
end)

test("level 9 character: bags answer item info, free slots and counts, and fire BAG_UPDATE", function()
    T.eq(ok(9, function(ctx)
        local got = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 20 }, [3] = { id = 2592, count = 5, quality = 1, bound = true } } },
            [1] = { size = 6, slots = { [2] = { id = 2589, count = 7, locked = true } } } }, equipment = { [15] = 2589 } })
        local info, one = C_Container.GetContainerItemInfo(0, 3), C_Container.GetContainerItemInfo(1, 2)
        return J(C_Container.GetContainerNumSlots(0), C_Container.GetContainerNumSlots(1), J(C_Container.GetContainerNumFreeSlots(0)),
            J(C_Container.GetContainerNumFreeSlots(1)), one.iconFileID, one.stackCount, one.isLocked, one.quality, one.itemID, one.isBound, info.stackCount, info.itemID,
            info.isBound, C_Container.GetContainerItemID(0, 1), C_Container.GetContainerItemLink(0, 2), C_Item.GetItemCount(2589), C_Item.GetItemCount("Wool Cloth"),
            table.concat(got, ","))
    end, ERA), "returned [20|6|18|0|5|0|132889|7|true|1|2589|false|5|2592|true|2589|nil|28|5|BAG_UPDATE|0,BAG_UPDATE|1,BAG_UPDATE_DELAYED]")
end)

test("level 9 character: auras answer UnitAura, UnitBuff, UnitDebuff and the C_UnitAuras forms with their filters", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UNIT_AURA")
        ctx.character({ target = { name = "Defias Thug", level = 12, hostile = true }, auras = { player = { { name = "Power Word: Fortitude", spellId = 1243, count = 1,
            duration = 1800, expires = 1900, source = "player" }, { name = "Weakened Soul", spellId = 6788, harmful = true, dispelName = "Magic", duration = 15, expires = 20 },
            { name = "Arcane Intellect", spellId = 1459, source = "party1" } }, target = { { name = "Rend", harmful = true, spellId = 772, source = "player" } } } })
        local n1, icon, count = UnitAura("player", 1)
        local data = C_UnitAuras.GetAuraDataByIndex("player", 2, "HELPFUL")
        local byName = C_UnitAuras.GetAuraDataBySpellName("player", "Weakened Soul", "HARMFUL")
        return J(n1, count, (UnitDebuff("player", 1)), (UnitBuff("player", 2)), data.name, data.isHelpful, byName.dispelName, byName.isHarmful, UnitAura("player", 4),
            (UnitDebuff("target", 1)), UnitBuff("target", 1), #C_UnitAuras.GetUnitAuras("player", "HELPFUL|PLAYER"), C_UnitAuras.GetPlayerAuraBySpellID(1459).auraInstanceID,
            table.concat(got, ","))
    end, ERA), "returned [Power Word: Fortitude|1|Weakened Soul|Arcane Intellect|Arcane Intellect|true|Magic|true|nil|Rend|nil|1|3|UNIT_AURA|player,UNIT_AURA|target]")
end)

test("level 9 character: quests answer the quest log, objectives and watch list", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_LOG_UPDATE")
        ctx.character({ quests = { { title = "Elwynn Forest", header = true },
            { id = 7, title = "Kobold Camp Cleanup", level = 5, watched = true, objectives = { { text = "Kobold Vermin slain: 3/10", have = 3, need = 10 } } },
            { id = 33, title = "Wolves Across the Border", level = 3, objectives = { { text = "Wolves slain: 8/8", have = 8, need = 8, done = true } } },
            completed = { 62 } } })
        local title, lvl, _, header, _, complete, _, id = GetQuestLogTitle(3)
        return J(J(GetNumQuestLogEntries()), title, lvl, header, complete, id, GetQuestLogIndexByID(7), GetQuestLogIndexByID(99), GetNumQuestWatches(), GetQuestIndexForWatch(1),
            GetNumQuestLeaderBoards(2), J(GetQuestLogLeaderBoard(1, 2)), (GetQuestLogTitle(1)), IsQuestComplete(33), IsQuestComplete(7),
            C_QuestLog.IsQuestFlaggedCompleted(62), C_QuestLog.IsQuestFlaggedCompleted(7), C_QuestLog.IsOnQuest(7), #C_QuestLog.GetQuestObjectives(7), table.concat(got, ","))
    end, ERA), "returned [3|2|Wolves Across the Border|3|false|1|33|2|0|1|2|1|Kobold Vermin slain: 3/10|monster|false|Elwynn Forest|true|false|true|false|true|1|QUEST_LOG_UPDATE]")
end)

test("level 9 character: the spellbook, known spells and talents answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("SPELLS_CHANGED")
        ctx.character({ spellbook = { tabs = { { name = "General", spells = { 78, { id = 100, rank = "Rank 1" } } }, { name = "Arms", spells = { 772 } } } }, known = { 2457 },
            talents = { tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 2, maxRank = 5, tier = 1, column = 2 } } } }, unspent = 3 } })
        local name, _, offset, num = GetSpellTabInfo(2)
        local tab1 = J(GetSpellTabInfo(1))
        return J(GetNumSpellTabs(), name, offset, num, tab1, J(GetSpellBookItemName(2, "spell")), J(GetSpellBookItemInfo(3, "spell")), IsSpellKnown(772), IsSpellKnown(2457), IsSpellKnown(1),
            GetNumTalentTabs(), J(GetTalentTabInfo(1)), J(GetTalentInfo(1, 1)), GetUnspentTalentPoints(), table.concat(got, ","))
    end, ERA), "returned [2|Arms|2|1|General|132219|0|2|false|0|false|nil|Charge|Rank 1|SPELL|772|true|true|false|1|Arms|134400|2|Arms|0|Deflection|134400|1|2|2|5|false|true|2|true|3|SPELLS_CHANGED,SPELLS_CHANGED]")
end)

test("level 9 character: action bar slots answer type, id, texture and count", function()
    T.eq(ok(9, function(ctx)
        local got = watch("ACTIONBAR_SLOT_CHANGED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 4 } } } }, actionbars = { [1] = { type = "spell", id = 78 }, [2] = { type = "item", id = 118 }, [3] = { type = "macro", id = 1, text = "Sap" } } })
        return J(J(GetActionInfo(1)), J(GetActionInfo(2)), GetActionInfo(9), HasAction(1), HasAction(9), GetActionTexture(1), GetActionCount(2), GetActionText(3), table.concat(got, ","))
    end, ERA), "returned [spell|78||item|118||nil|true|false|132282|4|Sap|ACTIONBAR_SLOT_CHANGED|1,ACTIONBAR_SLOT_CHANGED|2,ACTIONBAR_SLOT_CHANGED|3]")
end)

test("level 9 character: a party answers the roster, roles and unit tokens, and fires GROUP_ROSTER_UPDATE", function()
    T.eq(ok(9, function(ctx)
        local got = watch("GROUP_ROSTER_UPDATE")
        ctx.character({ group = { type = "party", members = { { name = "Anna", class = "PRIEST", role = "HEALER", level = 58, health = 40, maxHealth = 80 }, { name = "Bob", class = "MAGE" } } } })
        return J(IsInGroup(), IsInRaid(), GetNumGroupMembers(), GetNumSubgroupMembers(), UnitName("party1"), select(2, UnitClass("party1")), UnitGroupRolesAssigned("party1"),
            UnitGroupRolesAssigned("player"), UnitHealth("party1"), UnitHealthMax("party1"), UnitInParty("party2"), UnitInParty("target"), UnitInRaid("party1"), UnitExists("party3"),
            UnitIsUnit("party1", "party1"), UnitIsUnit("party1", "party2"), UnitIsGroupLeader("player"), UnitLevel("party1"), (got[1]))
    end, ERA), "returned [true|false|3|2|Anna|PRIEST|HEALER|NONE|40|80|true|false|nil|false|true|false|true|58|GROUP_ROSTER_UPDATE]")
end)

test("level 9 character: a raid answers GetRaidRosterInfo, raid tokens and ranks", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ group = { type = "raid", player = { subgroup = 2 }, members = { { name = "Lead", class = "WARRIOR", leader = true, subgroup = 1 },
            { name = "Asst", class = "PALADIN", assist = true, subgroup = 1, dead = true }, { name = "Zed", class = "ROGUE", subgroup = 2, connected = false } } } })
        return J(IsInRaid(), GetNumGroupMembers(), GetNumSubgroupMembers(), J(GetRaidRosterInfo(1)), J(GetRaidRosterInfo(2)), J(GetRaidRosterInfo(4)), GetRaidRosterInfo(5),
            UnitName("raid1"), UnitInRaid("player"), UnitInRaid("raid3"), UnitIsGroupLeader("raid1"), UnitIsGroupAssistant("raid2"), UnitIsUnit("raid4", "player"), UnitIsDeadOrGhost("raid2"),
            UnitIsConnected("raid3"), UnitName("party1"))
    end, ERA), "returned [true|4|1|Lead|2|1|60|Warrior|WARRIOR|Stormwind City|true|false|nil|false|nil|Tester|0|2|60|Warrior|WARRIOR|Stormwind City|true|false|nil|false|nil|Zed|0|2|60|Rogue|ROGUE|Stormwind City|false|false|nil|false|nil|nil|Lead|1|2|true|false|false|false|true|nil]")
end)

test("level 9 character: target, focus, mouseover and pet answer UnitName, UnitHealth, reaction and friendliness, and fire their events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT", "UNIT_PET")
        ctx.character({ target = { name = "Defias Thug", level = 12, health = 30, maxHealth = 120, hostile = true, classification = "elite", creatureType = "Humanoid", combat = true },
            focus = { name = "Friend", class = "DRUID", level = 60 }, mouseover = { name = "Boar", npcID = 3098, level = 2, maxHealth = 50 }, pet = { name = "Rex", level = 40, health = 10 } })
        local r = J(UnitExists("target"), UnitName("target"), UnitLevel("target"), UnitHealth("target"), UnitHealthMax("target"), UnitIsPlayer("target"), UnitCanAttack("player", "target"),
            UnitIsFriend("player", "target"), UnitIsEnemy("player", "target"), UnitReaction("target", "player"), UnitClassification("target"), UnitCreatureType("target"),
            UnitAffectingCombat("target"), UnitIsUnit("target", "player"), UnitIsUnit("target", "target"), UnitName("focus"), select(2, UnitClass("focus")), UnitIsFriend("player", "focus"),
            UnitName("mouseover"), UnitGUID("mouseover"):match("^Creature%-0%-0%-0%-0%-3098"), UnitName("pet"), UnitHealth("pet"), UnitName("targettarget"), (UnitClass("target")), (UnitRace("target")),
            UnitTokenFromGUID(UnitGUID("target")))
        ctx.character({ target = false })
        return r .. "#" .. J(UnitExists("target"), UnitName("target"), UnitHealth("target"), table.concat(got, ","))
    end, ERA), "returned [true|Defias Thug|12|30|120|false|true|false|true|2|elite|Humanoid|true|false|true|Friend|DRUID|true|Boar|Creature-0-0-0-0-3098|Rex|10|nil|nil|nil|target#false|nil|0|PLAYER_TARGET_CHANGED,PLAYER_FOCUS_CHANGED,UPDATE_MOUSEOVER_UNIT,UNIT_PET|player,PLAYER_TARGET_CHANGED]")
end)

test("level 9 character: money, rest, instance, stats and the player's own health answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_MONEY", "UNIT_HEALTH")
        ctx.character({ money = 12345, rest = { resting = false, id = 2, name = "Normal", multiplier = 1 }, instance = { name = "Deadmines", type = "party", difficultyID = 1, maxPlayers = 5, instanceID = 36 },
            stats = { crit = 7.5, dodge = 5, meleeHaste = 3 }, player = { health = 40, maxHealth = 200, power = 10, level = 33 } })
        return J(GetMoney(), IsResting(), J(GetRestState()), J(IsInInstance()), J(GetInstanceInfo()), GetCritChance(), GetDodgeChance(), GetMeleeHaste(), UnitHealth("player"), UnitHealthMax("player"),
            UnitPower("player"), UnitLevel("player"), UnitIsDeadOrGhost("player"), table.concat(got, ","))
    end, ERA), "returned [12345|false|2|Normal|1|true|party|Deadmines|party|1|Normal|5|0|false|36|5|nil|7.5|5|3|40|200|10|33|false|UNIT_HEALTH|player,PLAYER_MONEY]")
end)

test("level 9 character: reputation, skills and professions answer from the state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { factions = { { name = "Alliance", header = true }, { name = "Stormwind", id = 72, standingID = 6, min = 9000, max = 21000, value = 12000 } }, watched = 2 },
            skills = { { name = "Professions", header = true }, { name = "Mining", rank = 150, max = 225 } },
            professions = { prof1 = { name = "Mining", rank = 150, max = 225, skillLine = 186 }, cooking = { name = "Cooking", rank = 30, max = 75 } },
            tradeskill = { name = "Cooking", recipes = { { name = "Spiced Wolf Meat", reagents = { { id = 12208, count = 2 } } } } } })
        return J(GetNumFactions(), J(GetFactionInfo(2)), GetNumSkillLines(), J(GetSkillLineInfo(2)), J(GetProfessions()), J(GetProfessionInfo(1)),
            GetNumTradeSkills(), GetTradeSkillNumReagents(1), J(GetTradeSkillReagentInfo(1, 1)), J(GetTradeSkillLine()))
    end, ERA), "returned [2|Stormwind||6|9000|21000|12000|false|false|false|false|false|true|false|72|false|false|2|Mining|nil|nil|150|0|0|225|nil|0|0|0|0||1|nil|nil|nil|5|Mining|134400|150|225|0|0|186|0|0|0|1|1|Tender Wolf Meat|133970|2|0|Cooking|0|0]")
end)

test("level 9 character: mail, guild, currencies, cooldowns and the cursor answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UPDATE_PENDING_MAIL", "PLAYER_GUILD_UPDATE", "SPELL_UPDATE_COOLDOWN", "CURSOR_CHANGED")
        ctx.character({ mail = { { sender = "Auctioneer", subject = "Auction won", money = 500, items = { 2589 } } },
            guild = { name = "The Few", rank = "Officer", rankIndex = 2, ranks = { "Master", "Co", "Officer" }, members = { { name = "Ann", class = "MAGE", online = true, level = 60 }, { name = "Bo", class = "ROGUE" } },
                bank = { tabs = { { name = "Tab1", slots = { [3] = { id = 2589, count = 20 } } } }, money = 9000 } },
            currencies = { list = { { name = "Honor", header = true }, { id = 1901, name = "Honor Points", count = 40, max = 4000 } } },
            cooldowns = { spells = { [133] = { start = 90, duration = 10 } }, items = { [6948] = { start = 100, duration = 30 } } }, cursor = { type = "item", id = 2589 } })
        return J(HasNewMail(), J(GetInboxNumItems()), J(GetInboxHeaderInfo(1)), J(GetInboxItem(1, 1)), IsInGuild(), J(GetGuildInfo("player")), J(GetNumGuildMembers()), J(GetGuildRosterInfo(1)),
            GuildControlGetNumRanks(), GetNumGuildBankTabs(), J(GetGuildBankItemInfo(1, 3)), GetGuildBankMoney(), GetCurrencyListSize(), J(GetCurrencyListInfo(2)),
            J(GetSpellCooldown(133)), J(C_Container.GetItemCooldown(6948)), J(GetSpellCooldown(1)), C_Spell.GetSpellCooldown(133).duration, J(GetCursorInfo()), table.concat(got, ","))
    end, ERA), "returned [true|1|1|nil|nil|Auctioneer|Auction won|500|0|30|1|false|false|true|true|false|Linen Cloth|2589|132889|1|1|true|true|The Few|Officer|2|2|1|1|Ann|Member|1|60|Mage||||true|0|MAGE|0|0|false|false|0|nil|3|1|132889|20|false|false|1|9000|2|Honor Points|false|false|false|false|40|134400|4000|90|10|1|1|100|30|1|0|0|1|1|10|item|2589||cffffffff|Hitem:2589::::::::60::::::::::|h[Linen Cloth]|h|r|UPDATE_PENDING_MAIL,PLAYER_GUILD_UPDATE|player,SPELL_UPDATE_COOLDOWN,CURSOR_CHANGED]")
end)

test("level 9 idle answers read from the clients (gap M15): no guild, no saved instances, an empty auction list on Era, and UnitArmor's count", function()
    local function f() return J(GetNumGuildMembers()), GetNumSavedInstances(), J(UnitArmor("player")), type(GetNumAuctionItems) == "function" and J(GetNumAuctionItems("list")) or "none" end
    T.eq(ok(9, f, ERA), "returned [0|0, 0, 0|0|0|0|0, 0|0]", "Era: two guild values, five armor values, two auction values")
    T.eq(ok(9, f, FOREVER), "returned [0|0, 0, 0|0|0|0, none]", "Forever: four armor values and no auction list")
end)

test("level 9 character: the state stays across ctx.reload, ctx.character() reads it and reset clears it, and the state option sets it up", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ money = 77, target = { name = "Thug" } })
        ctx.reload()
        local after = J(GetMoney(), UnitName("target"))
        local copyOf = ctx.character()
        ctx.character({ reset = true })
        return J(after, copyOf.money, GetMoney(), UnitExists("target"))
    end, ERA), "returned [77|Thug|nil|77|0|false]")
    T.eq(ok(9, function() return J(GetMoney(), UnitName("target"), IsInGroup()) end, ERA, { state = { money = 9, target = { name = "Boar" } } }), "returned [9|Boar|false]")
end)

test("level 9 character: Forever answers the same state through its own functions", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3 } } } }, auras = { player = { { name = "Fortitude", spellId = 21562 } } },
            quests = { { id = 1, title = "A", objectives = {} } }, spellbook = { tabs = { { name = "General", spells = { 78 } } } }, group = { type = "party", members = { { name = "Anna" } } } })
        local b = C_Container.GetContainerItemInfo(0, 1)
        return J(b.stackCount, C_UnitAuras.GetAuraDataByIndex("player", 1).name, C_QuestLog.GetNumQuestLogEntries(), C_QuestLog.GetInfo(1).questID,
            C_SpellBook.GetNumSpellBookSkillLines(), C_SpellBook.GetSpellBookItemInfo(1, 0).spellID, C_SpellBook.IsSpellKnown(78), IsInGroup(), UnitName("party1"))
    end, FOREVER), "returned [3|Fortitude|1|1|1|78|true|true|Anna|nil]")
end)

test("level 9 character: loot, a trainer, inspect, movement, the platform and LearnTalent answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_OPENED", "CHARACTER_POINTS_CHANGED")
        local idle = J(GetNumLootItems(), IsTradeskillTrainer(), IsFalling(), IsWindowsClient(), IsMacClient(), IsPlayerAtEffectiveMaxLevel())
        ctx.character({ loot = { 2589, { id = 2592, count = 3, quality = 2 }, { money = 150 } }, merchant = { tradeskillTrainer = true },
            player = { falling = true, platform = "mac", level = 60 }, talents = { tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 0, maxRank = 2 } } } }, unspent = 1 } })
        LearnTalent(1, 1); LearnTalent(1, 1)
        NotifyInspect("target")
        return idle .. "#" .. J(GetNumLootItems(), LootSlotHasItem(1), LootSlotHasItem(3), J(GetLootSlotInfo(2)), IsTradeskillTrainer(), IsFalling(), IsWindowsClient(), IsMacClient(),
            IsPlayerAtEffectiveMaxLevel(), select(5, GetTalentInfo(1, 1)), GetUnspentTalentPoints(), ctx.character().inspecting, table.concat(got, ","))
    end, ERA), "returned [0|false|false|true|false|true#3|true|false|132911|Wool Cloth|3|nil|2|false|false|nil|nil|true|true|false|true|true|1|0|target|CHARACTER_POINTS_CHANGED|0,LOOT_OPENED|false,CHARACTER_POINTS_CHANGED|-1]")
end)

test("level 8 character: level 8 keeps its idle answers (a unit that is not there still answers the player's name, the lists answer nothing)", function()
    T.eq(ok(8, function()
        return J(UnitName("target"), select("#", GetInventoryItemLink("player", 1)), GetNumGroupMembers(), select("#", C_Container.GetContainerNumSlots(0)), GetMoney(), UnitHealth("target"))
    end, ERA), "returned [Tester|0|0|0|nil|0]")
end)

-- === end of feat/l9-charstate ===

-- === feat/bar-capi: item database, event list, game rules, specialization, registries, strings ===

test("bar-capi: a recorded item answers as recorded, a call without the data asks for it (level 8 keeps nothing)", function()
    local function f(ctx)
        local got = watch("GET_ITEM_INFO_RECEIVED")
        local name, link, quality = C_Item.GetItemInfo(12640)
        local id, itemType, subType, loc, icon, classID, subClassID = C_Item.GetItemInfoInstant(12640)
        local before = select("#", C_Item.GetItemInfo(424242))
        ctx.advance(0)
        return J(name, quality, id, itemType, subType, loc, icon, classID, subClassID, before, C_Item.GetItemInfo(424242), table.concat(got, ","))
    end
    T.eq(ok(9, f), "returned [Lionheart Helm|4|12640|Armor|Plate|INVTYPE_HEAD|133138|4|4|0|Item 424242|GET_ITEM_INFO_RECEIVED|424242|true]")
    T.eq(ok(8, function() return J(C_Item.GetItemInfo(12640)) end), "returned []")
end)

test("bar-capi: items a recordings folder holds answer equippable, ranged, consumable and by name", function()
    local spec = { recordings = "tests/fixtures/Level9/rec" }
    T.eq(ok(9, function()
        return J(C_Item.IsEquippableItem(90001), C_Item.IsEquippableItem(90003), C_Item.ItemHasRange(90002), C_Item.ItemHasRange(90001),
            C_Item.IsConsumableItem(90003), C_Item.IsConsumableItem(90001), C_Item.DoesItemExistByID(90001), C_Item.DoesItemExistByID(5),
            C_Item.GetItemIDForItemInfo("Test Bow"), C_Item.GetItemIDForItemInfo("item:90003"), C_Item.GetItemIDForItemInfo("|cff|Hitem:90001::::|h[x]|h|r"),
            C_Item.GetDetailedItemLevelInfo(90001), (C_Item.GetItemInfo("Test Blade")), select(7, C_Item.GetItemInfoInstant(90001)))
    end, ERA, spec), "returned [true|false|false|false|true|false|true|false|90002|90003|90001|40|Test Blade|8]") -- gap I19: ItemHasRange is false for a bow too
end)

test("bar-capi: IsEquippedItem answers from the worn items of the character state", function()
    T.eq(ok(9, function(ctx)
        local before = C_Item.IsEquippedItem(12640)
        ctx.character({ equipment = { [1] = 12640 } })
        local after, other = C_Item.IsEquippedItem(12640), C_Item.IsEquippedItem(12784)
        ctx.character({ equipment = false })
        return J(before, after, other, C_Item.IsEquippedItem(12640))
    end), "returned [false|true|false|false]")
end)

test("bar-capi: IsEventValid reads the client's event list and the report names it", function()
    T.eq(ok(9, function() return J(C_EventUtils.IsEventValid("BAG_UPDATE"), C_EventUtils.IsEventValid("NOT_AN_EVENT"), C_EventUtils.IsEventValid(5)) end),
        "returned [true|false|false]")
    T.eq(withState(9, function(_, st) return st.installedFrom["C_EventUtils.IsEventValid"] end), "returned [events-list]")
end)

test("bar-capi: game rules keep what the test sets, by number or by name, and hardcore reads its rule", function()
    T.eq(withState(9, function(ctx, st)
        local rule = Enum.GameRule.NoDebuffLimit
        local before = J(C_GameRules.IsGameRuleActive(rule), C_GameRules.IsHardcoreActive(), C_GameRules.GetGameRuleAsFloat(rule))
        st.capi.set({ gameRules = { [rule] = true, [Enum.GameRule.HardcoreRuleset] = true, [Enum.GameRule.MicrobarScale] = 0.5 } })
        return before .. "#" .. J(C_GameRules.IsGameRuleActive(rule), C_GameRules.IsGameRuleActive("NoDebuffLimit"), C_GameRules.IsHardcoreActive(),
            C_GameRules.GetGameRuleAsFloat(Enum.GameRule.MicrobarScale), C_GameRules.IsGameRuleActive(Enum.GameRule.MacrosDisabled))
    end, FOREVER), "returned [false|false|0#true|true|true|0.5|false]")
end)

test("bar-capi: the specialization is the talent tree with the most points, the group comes from the state", function()
    T.eq(withState(9, function(ctx, st)
        local idle = J(C_SpecializationInfo.GetSpecialization(), C_SpecializationInfo.GetSpecializationInfo(1))
        ctx.character({ talents = { tabs = { { name = "Arms", icon = 111, talents = { { name = "a", rank = 3, maxRank = 5 } } },
            { name = "Fury", icon = 222, talents = { { name = "b", rank = 3, maxRank = 5 } } } } } })
        local tie = C_SpecializationInfo.GetSpecialization() -- equal points: the first tree
        ctx.character({ talents = { tabs = { { name = "Arms", icon = 111, talents = { { name = "a", rank = 1, maxRank = 5 } } },
            { name = "Fury", icon = 222, talents = { { name = "b", rank = 3, maxRank = 5 } } } } } })
        local spec = C_SpecializationInfo.GetSpecialization()
        local id, name, _, icon = C_SpecializationInfo.GetSpecializationInfo(spec)
        local group = J(C_SpecializationInfo.GetActiveSpecGroup(), GetNumSpecGroups())
        local events = st.capi.set({ specGroup = 2, numSpecGroups = 2 })
        return idle .. "#" .. J(tie, spec, id, name, icon, group, C_SpecializationInfo.GetActiveSpecGroup(), GetNumSpecGroups(), events[1][1],
            C_SpecializationInfo.GetNumSpecializationsForClassID(1), C_SpecializationInfo.GetNumSpecializationsForClassID(11))
    end, FOREVER), "returned [nil|nil#1|2|2|Fury|222|1|1|2|2|ACTIVE_TALENT_GROUP_CHANGED|1|1]") -- gap S6: Forever 1.60.1 has one specialization for each class that exists
end)

test("bar-capi: aura sounds and private aura anchors keep what is added and answer ids", function()
    T.eq(withState(9, function(ctx, st)
        local a = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 1, throttleSeconds = 2 })
        local b = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 2 })
        local bad = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 3, throttleSeconds = 6 })
        local p1 = C_UnitAuras.AddPrivateAuraAnchor({ unitToken = "player", auraIndex = 1, parent = CreateFrame("Frame") })
        local p2 = C_UnitAuras.AddPrivateAuraAnchor({ unitToken = "player" })
        C_UnitAuras.RemoveAuraSound(a); C_UnitAuras.RemovePrivateAuraAnchor(p1)
        local s = st.capi.get()
        return J(a, b, bad, p1, p2, s.auraSounds[a], s.auraSounds[b] and s.auraSounds[b].sound.soundKitID, s.anchors[p1])
    end, FOREVER), "returned [1|2|nil|1|nil|nil|2|nil]")
end)

test("bar-capi: encounter timeline script events keep their state on the game's clock", function()
    T.eq(withState(9, function(ctx)
        local T = C_EncounterTimeline
        local none = J(T.HasAnyEvents(), T.HasActiveEvents(), #T.GetEventList())
        local id = T.AddScriptEvent({ spellID = 1, iconFileID = 2, duration = 5 })
        local id2 = T.AddScriptEvent({ spellID = 3, iconFileID = 4, duration = 1, paused = true })
        local live = J(id, id2, T.HasActiveEvents(), T.GetEventState(id), T.GetEventState(id2), T.GetEventInfo(id).spellID, #T.GetEventList())
        ctx.advance(2)
        local mid = J(T.GetEventTimeElapsed(id), T.GetEventTimeRemaining(id))
        ctx.advance(4) -- past the 5 seconds of the event: it has finished by itself
        mid = mid .. "|" .. J(T.GetEventState(id), T.HasActiveEvents(), T.GetEventTimeRemaining(id))
        T.FinishScriptEvent(id2); T.CancelScriptEvent(id)
        local after = J(#T.GetEventList(), T.GetEventState(id), T.GetEventState(id2), T.HasActiveEvents())
        T.CancelAllScriptEvents()
        local out = J(T.AddEditModeEvents(), #T.GetEventList())
        T.CancelEditModeEvents()
        local ok2 = pcall(T.AddScriptEvent, { spellID = 1 })
        return J(none, live, mid, after, out, #T.GetEventList(), ok2)
    end, FOREVER), "returned [false|false|0|1|2|true|0|1|1|2|2|3|2|false|0|1|nil|2|false|0|0|0|false]") -- gap I17: AddEditModeEvents adds nothing while Edit Mode is closed
end)

test("bar-capi: gossip, friends and the flags answer from the state the test sets", function()
    T.eq(withState(9, function(ctx, st)
        local idle = J(C_GossipInfo.GetNumActiveQuests(), #C_GossipInfo.GetOptions(), C_FriendList.GetNumFriends(), C_FriendList.IsFriend("Player-1"), C_PvP.IsWarModeDesired(),
            C_PetBattles.IsInBattle(), C_ChallengeMode.IsChallengeModeActive())
        local ev = st.capi.set({ gossip = { options = { { gossipOptionID = 7, name = "Train" } }, activeQuests = { { questID = 1 } },
            availableQuests = { { questID = 2 }, { questID = 3 } } }, friends = { { guid = "Player-1", name = "Ann" } }, warMode = true, petBattle = true, challengeMode = true })
        C_GossipInfo.SelectOption(7, "x", true); C_GossipInfo.SelectAvailableQuest(3)
        local list = C_GossipInfo.GetOptions(); list[1].name = "changed"
        return idle .. "#" .. J(C_GossipInfo.GetNumActiveQuests(), C_GossipInfo.GetNumAvailableQuests(), C_GossipInfo.GetOptions()[1].name, C_FriendList.GetNumFriends(),
            C_FriendList.IsFriend("Player-1"), C_FriendList.IsFriend("Player-2"), C_PvP.IsWarModeDesired(), C_PetBattles.IsInBattle(), C_ChallengeMode.IsChallengeModeActive(),
            ctx.character().gossip.selected.id, ctx.character().gossip.selected.available, #ev)
    end, FOREVER), "returned [0|0|0|false|false|false|false#1|2|Train|1|true|false|true|true|true|7|3|5]")
end)

test("bar-capi: st.capi.set rejects an unknown area and changes nothing", function()
    T.eq(withState(9, function(ctx, st)
        local ok1, err = pcall(st.capi.set, { warMode = true, nope = 1 })
        return J(ok1, tostring(err):match("unknown area nope") ~= nil, C_PvP.IsWarModeDesired())
    end, FOREVER), "returned [false|true|false]")
end)

test("bar-capi: seasons, strings, coin text, school names and spell links compute from census data", function()
    T.eq(withState(9, function(ctx, st)
        local f = C_StringUtil.CreateSecondsFormatter()
        f:SetDesiredUnitCount(1)
        local f2 = C_StringUtil.CreateSecondsFormatter()
        return J(C_Seasons.HasActiveSeason(), C_StringUtil.TruncateWhenZero(0.9), C_StringUtil.TruncateWhenZero(12.9), C_StringUtil.WrapString("", "<", ">"),
            C_StringUtil.WrapString("a", "<", ">"), C_StringUtil.WrapString("a"), f2:Format(93), f2:Format(3700), f:Format(3700), f2:Format(0), f:GetDesiredUnitCount(),
            C_Spell.GetSchoolString(2), C_Spell.GetSchoolString(3), C_Spell.GetSchoolString(64),
            (C_CurrencyInfo.GetCoinTextureString(5):gsub("|T.-|t", "T")), (C_CurrencyInfo.GetCoinTextureString(10203):gsub("|T.-|t", "T")), (C_CurrencyInfo.GetCoinTextureString(0):gsub("|T.-|t", "T")))
    end, ERA), "returned [false||12||<a>|a|1m 33s|1h 1m|1h|0s|1|Holy|nil|Arcane|5T|1T 2T 3T|0T]")
end)

test("bar-capi: spell links and identifiers come from the harvested spells", function()
    T.eq(ok(9, function()
        return J(C_Spell.GetSpellLink(1), C_Spell.GetSpellLink("Charge"), C_Spell.GetSpellIDForSpellIdentifier("Blizzard"), C_Spell.GetSpellIDForSpellIdentifier(10),
            C_Spell.GetSpellIDForSpellIdentifier("|cff71d5ff|Hspell:100:0|h[Charge]|h|r"), C_Spell.GetSpellIDForSpellIdentifier("No Such Spell"),
            C_Spell.IsSpellDataCached(100), C_Spell.IsSpellDataCached(99999999), (C_Spell.GetSpellLink(99999999)))
    end, ERA), "returned [|cff71d5ff|Hspell:1:0|h[Word of Recall (OLD)]|h|r||cff71d5ff|Hspell:100:0|h[Charge]|h|r|10|10|100|nil|true|false|nil]")
end)

-- === end of feat/bar-capi ===

-- === feat/bar-capi (state): ctx.state and the C_* functions that keep a list, a flag or the character's slots ===
test("bar-capi state: ctx.state needs level 9, rejects a bad area, returns the state and survives ctx.reload", function()
    local d8, s8 = at(8, function(ctx) ctx.state({ warMode = true }) end, FOREVER)
    T.ok(not s8.ok and tostring(s8.detail):find("needs offline level 9"), tostring(s8.detail))
    T.eq(ok(9, function(ctx)
        local bad = select(2, pcall(ctx.state, { nope = 1 }))
        local badType = select(2, pcall(ctx.state, 5))
        ctx.state({ warMode = true, flags = { houseEditor = true } })
        ctx.reload()
        return J(tostring(bad):match("unknown area nope") ~= nil, tostring(badType):match("a table") ~= nil, C_PvP.IsWarModeDesired(), C_HouseEditor.IsHouseEditorActive(), ctx.state().warMode)
    end, FOREVER), "returned [true|true|true|true|true]")
end)

test("bar-capi state: ctx.state fires the events of an area at the addon's frames", function()
    T.eq(ok(9, function(ctx)
        local got = watch("MOUNT_JOURNAL_USABILITY_CHANGED", "NEW_MOUNT_ADDED", "FRIENDLIST_UPDATE")
        ctx.state({ mounts = { { mountID = 1, name = "Horse", spellID = 458 } }, friends = { { guid = "Player-1" } } })
        return table.concat(got, ",")
    end, FOREVER), "returned [FRIENDLIST_UPDATE,NEW_MOUNT_ADDED]")
end)

test("bar-capi state: picking up and using a bag item locks it, fills the cursor and records the use; the events come next frame", function()
    -- Measured (CTProbe v20, Era 1.15.9 and Forever 1.60.1, gap I10): CURSOR_CHANGED(false, 1, 0, 0), then ITEM_LOCK_CHANGED and ITEM_LOCKED of the slot.
    T.eq(ok(9, function(ctx)
        local got = watch("ITEM_LOCK_CHANGED", "ITEM_LOCKED", "CURSOR_CHANGED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3, bound = true } } } } })
        local loc = { GetBagAndSlot = function() return 0, 1 end, IsBagAndSlot = function() return true end }
        local empty = { GetBagAndSlot = function() return 0, 2 end, IsBagAndSlot = function() return true end }
        local before = J(C_Item.DoesItemExist(loc), C_Item.DoesItemExist(empty), C_Item.IsLocked(loc), C_Item.IsBound(loc), C_Item.IsCurrentItem(2589), #got)
        C_Container.PickupContainerItem(0, 2) -- an empty slot with an empty cursor changes nothing
        C_Container.PickupContainerItem(0, 1)
        local mid = J(C_Item.IsLocked(loc), C_Item.IsCurrentItem(2589), ctx.character().cursor.id, #got)
        ctx.advance(0)
        C_Container.UseContainerItem(0, 1)
        return before .. "#" .. mid .. "#" .. J(table.concat(got, ","), #ctx.state().used, ctx.state().used[1].id, C_Container.ContainerIDToInventoryID(1), C_Container.ContainerIDToInventoryID(4))
    end), "returned [true|false|false|true|false|0#true|true|2589|0#CURSOR_CHANGED|false|1|0|0,ITEM_LOCK_CHANGED|0|1,ITEM_LOCKED|0|1|1|2589|20|23]")
end)

-- gap I10, issue #462: the put-down order follows target slot on both Era and Forever (empty slot: cursor first; same slot: cursor last).
test("bar-capi state: putting a bag item down moves it, clears the lock and the cursor, and fires the measured target-slot order", function()
    local function run(client, target)
        return ok(9, function(ctx)
            local got = watch("ITEM_LOCK_CHANGED", "ITEM_LOCKED", "ITEM_UNLOCKED", "CURSOR_CHANGED")
            ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3 } } } } })
            local loc = { GetBagAndSlot = function() return 0, target end, IsBagAndSlot = function() return true end }
            C_Container.PickupContainerItem(0, 1)
            ctx.advance(0)
            for i = #got, 1, -1 do got[i] = nil end
            C_Container.PickupContainerItem(0, target)
            local mid = J(C_Item.IsLocked(loc), ctx.character().cursor, C_Item.DoesItemExist(loc), ctx.character().bags[0].slots[1] ~= nil)
            ctx.advance(0)
            return mid .. "#" .. table.concat(got, ",")
        end, client)
    end
    T.eq(run(FOREVER, 2), "returned [false|nil|true|false#CURSOR_CHANGED|true|0|1|0,ITEM_LOCK_CHANGED|0|2,ITEM_UNLOCKED|0|2]")
    T.eq(run(ERA, 2), "returned [false|nil|true|false#CURSOR_CHANGED|true|0|1|0,ITEM_LOCK_CHANGED|0|2,ITEM_UNLOCKED|0|2]")
    T.eq(run(ERA, 1), "returned [false|nil|true|true#ITEM_LOCK_CHANGED|0|1,ITEM_UNLOCKED|0|1,CURSOR_CHANGED|true|0|1|0]")
    T.eq(run(FOREVER, 1), "returned [false|nil|true|true#ITEM_LOCK_CHANGED|0|1,ITEM_UNLOCKED|0|1,CURSOR_CHANGED|true|0|1|0]")
end)

test("bar-capi state: a put-down keeps count and link of a cursor item from elsewhere, refuses a slot the bag lacks, and a full other slot keeps the old pick-up", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { size = 4, slots = { [1] = { id = 2589, count = 3 }, [2] = { id = 2592, count = 5 } } } },
            cursor = { type = "item", id = 2589, count = 7, link = "item:2589:x" } })
        C_Container.PickupContainerItem(0, 99) -- outside the 4 slots
        local a = J(ctx.character().bags[0].slots[99] ~= nil, ctx.character().cursor ~= nil)
        C_Container.PickupContainerItem(0, 3)
        local s = ctx.character().bags[0].slots[3]
        local b = J(s and s.count, s and s.link, ctx.character().cursor)
        C_Container.PickupContainerItem(0, 1)
        C_Container.PickupContainerItem(0, 2) -- a full other slot: swap is unmeasured, the pick-up replaces the cursor
        return a .. "#" .. b .. "#" .. J(ctx.character().cursor.id, C_Item.IsLocked({ GetBagAndSlot = function() return 0, 2 end, IsBagAndSlot = function() return true end }))
    end), "returned [false|true#7|item:2589:x|nil#2592|true]")
end)

test("bar-capi state: ClearCursor after a pick-up unlocks the source slot", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589 } } } } })
        local loc = { GetBagAndSlot = function() return 0, 1 end, IsBagAndSlot = function() return true end }
        C_Container.PickupContainerItem(0, 1)
        local a = C_Item.IsLocked(loc)
        ClearCursor()
        return J(a, C_Item.IsLocked(loc), ctx.character().cursor, C_Item.DoesItemExist(loc))
    end), "returned [true|false|nil|true]")
end)

test("level 9 character: a tooltip that is not a list of lines is refused with a message that says what it takes", function()
    T.eq(ok(9, function(ctx)
        local _, item = pcall(ctx.character, { equipment = { [16] = { id = 2589, tooltip = "Binds when picked up" } } })
        local _, aura = pcall(ctx.character, { auras = { player = { { name = "Fort", tooltip = 5 } } } })
        return item, aura
    end), "returned [ctx.character: equipment: an item's tooltip is a list of lines: text or { left =, right =, color = }, ctx.character: auras: an aura's tooltip is a list of lines: text or { left =, right =, color = }]")
end)

test("bar-capi state: C_Item.PickupItem fills the cursor, GetItemGem reads the link and the item data", function()
    T.eq(ok(9, function(ctx)
        local got = watch("CURSOR_CHANGED")
        C_Item.PickupItem(12640)
        local link = "|cffa335ee|Hitem:12784:0:12640:0:0:0:0:0:60|h[x]|h|r"
        local r = J(C_Item.IsCurrentItem(12640), C_Item.IsCurrentItem(12784), (C_Item.GetItemGem(link, 1)), C_Item.GetItemGem(link, 2))
        C_Item.PickupItem(12784) -- the cursor already holds an item: the old cursor type is 1
        ctx.advance(0)
        return r .. "#" .. table.concat(got, ",")
    end), "returned [true|false|Lionheart Helm|nil#CURSOR_CHANGED|false|1|0|0,CURSOR_CHANGED|false|1|1|0]")
end)

test("bar-capi state: the action bar functions answer from the slots of the character", function()
    T.eq(ok(9, function(ctx)
        local empty = C_ActionBar.GetActionCooldown(1) -- gap S1: an empty slot answers a table, not enabled and not active (measured)
        local idle = J(C_ActionBar.HasAction(1), C_ActionBar.GetActionTexture(1), empty.isEnabled, C_ActionBar.GetActionCharges(1), (C_ActionBar.IsActionInRange(1)))
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 12 } } } }, actionbars = { [1] = { type = "spell", id = 78, charges = 2, maxCharges = 3, inRange = false, assisted = true },
            [2] = { type = "item", id = 118 }, [3] = { type = "macro", id = 1, lossOfControl = { startTime = 5, duration = 3, displayText = "Stun", displayType = 2 } } } })
        local range1 = C_ActionBar.IsActionInRange(1)
        C_ActionBar.EnableActionRangeCheck(1, true)
        local ch = C_ActionBar.GetActionCharges(1)
        local cd = C_ActionBar.GetActionCooldown(2)
        local loc = C_ActionBar.GetActionLossOfControlCooldownInfo(3)
        local out = J(C_ActionBar.HasAction(1), C_ActionBar.HasAction(9), range1, C_ActionBar.IsActionInRange(1), ch.currentCharges, ch.maxCharges, cd.duration, cd.isEnabled,
            C_ActionBar.IsAssistedCombatAction(1), C_ActionBar.IsAssistedCombatAction(2), C_ActionBar.GetActionDisplayCount(2, 9, "*"), C_ActionBar.GetActionDisplayCount(2, 99, "*"),
            C_ActionBar.GetActionDisplayCount(1, 9, "*"), loc.displayText, loc.duration, C_ActionBar.GetActionLossOfControlCooldownInfo(9))
        C_ActionBar.EnableActionRangeCheck(1, false)
        return idle .. "#" .. out .. "#" .. tostring((C_ActionBar.IsActionInRange(1)))
    end), "returned [false|nil|false|nil|nil#true|false|nil|false|2|3|0|true|true|false|*|12||Stun|3#nil]")
end)

test("bar-capi state: the quest log answers watch, selection, failure and abandon from the quest model", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_WATCH_LIST_CHANGED", "QUEST_REMOVED")
        local function q(name, ...) local f = C_QuestLog[name]; if f then return f(...) end end -- GetQuestInfo is Era's, IsFailed Forever's
        ctx.character({ quests = { { id = 11, title = "Wolves", objectives = {}, failed = true, pushable = true, waypointText = "Go east" }, { id = 12, title = "Bears", objectives = {} } } })
        local a = J(q("GetQuestInfo", 11), q("GetQuestInfo", 99), q("IsFailed", 11), q("IsFailed", 12), C_QuestLog.IsPushableQuest(11), C_QuestLog.IsPushableQuest(12),
            C_QuestLog.GetNextWaypointText(11), C_QuestLog.GetSelectedQuest(), C_QuestLog.GetQuestWatchType(12))
        local w = J(C_QuestLog.AddQuestWatch(12), C_QuestLog.AddQuestWatch(12), C_QuestLog.AddQuestWatch(99), C_QuestLog.GetQuestWatchType(12) ~= nil)
        C_QuestLog.RemoveQuestWatch(12)
        C_QuestLog.SetSelectedQuest(11)
        local sel = C_QuestLog.GetSelectedQuest()
        local before = ctx.character().quests and #ctx.character().quests
        C_QuestLog.AbandonQuest()
        local left = #ctx.character().quests
        ctx.advance(0)
        return a .. "#" .. w .. "#" .. J(before, left, sel, C_QuestLog.GetSelectedQuest(), q("GetQuestInfo", 11), q("GetQuestInfo", 12), q("GetMaxNumQuestsCanAccept") == MAX_QUESTLOG_QUESTS, table.concat(got, ","))
    end, FOREVER), "returned [nil|nil|true|false|true|false|Go east|0#true|true|false|true#2|1|11|0|nil|nil|true|QUEST_WATCH_LIST_CHANGED|12|true,QUEST_WATCH_LIST_CHANGED|12|false,QUEST_REMOVED|11|false]")
end)

-- gap U4: measured on Era 1.15.9 (CTProbe v16, 239 of 239 health), a full bar reads 1: UnitHealthPercent is a ratio, so half a bar reads 0.5.
test("level 9 character: UnitHealthPercent and UnitPowerPercent are ratios (measured: a full bar reads 1)", function()
    T.eq(ok(9, function(ctx)
        local idle = J(UnitHealthPercent("player"), UnitPowerPercent("player"))
        ctx.character({ player = { health = 50, maxHealth = 100, power = 25, maxPower = 100 } })
        return idle .. "#" .. J(UnitHealthPercent("player"), UnitPowerPercent("player"))
    end, ERA), "returned [1|0#0.5|0.25]") -- the idle Warrior has no rage (measured, gap U4), so its power bar reads 0
end)

-- gap U5: UnitIsBattlePet answers one nil for a unit that is no battle pet (measured, Era 1.15.9 CTProbe v16), true when the state says so.
test("level 9 character: UnitIsBattlePet answers nil for the player and true for a marked unit", function()
    T.eq(ok(9, function(ctx)
        local idle = J(select("#", UnitIsBattlePet("player")), UnitIsBattlePet("player"))
        ctx.character({ player = { battlePet = true } })
        return idle .. "#" .. J(UnitIsBattlePet("player"))
    end, ERA), "returned [1|nil#true]")
end)

-- gap I8: the census gives MAX_QUESTLOG_QUESTS 20 on Era and 40 on Forever (Forever 1.60.1); with the global missing the fallback is the same number.
test("level 9: GetMaxNumQuestsCanAccept falls back to the census number when the global is missing (Era 20, Forever 40)", function()
    local f = function(ctx) local keep = MAX_QUESTLOG_QUESTS; MAX_QUESTLOG_QUESTS = nil; local n = C_QuestLog.GetMaxNumQuestsCanAccept(); MAX_QUESTLOG_QUESTS = keep; return n, keep end
    T.eq(ok(9, f, ERA), "returned [20, 20]")
    T.eq(ok(9, f, FOREVER), "returned [40, 40]")
end)

-- gap I2/I7 (#412): the bank container (-1) holds 24 slots on Era and 32 on Forever for the idle character too.
test("level 9 character: the bank container has the measured generic slots on Era (24) and Forever (32)", function()
    T.eq(ok(9, function()
        return J(BANK_CONTAINER, C_Container.GetContainerNumSlots(-1), C_Container.GetContainerNumFreeSlots(-1), C_Container.GetContainerNumSlots(0))
    end, ERA), "returned [-1|24|24|20]")
    T.eq(ok(9, function()
        return J(BANK_CONTAINER, C_Container.GetContainerNumSlots(-1), C_Container.GetContainerNumFreeSlots(-1), C_Container.GetContainerNumSlots(0))
    end, FOREVER), "returned [-1|32|32|20]")
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [-1] = { slots = { [24] = 6948 } } } })
        return J(C_Container.GetContainerNumSlots(-1), NUM_BANKGENERIC_SLOTS, C_Container.GetContainerNumSlots(0))
    end, ERA), "returned [24|24|20]")
    charError({ bags = { [-1] = { slots = { [25] = 6948 } } } }, "outside its 24 slots")
end)

test("bar-capi state: Era's C_QuestLog.GetQuestInfo answers the title of a quest id, the maximum comes from the census", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 11, title = "Wolves", objectives = {} } } })
        return J(C_QuestLog.GetQuestInfo(11), (C_QuestLog.GetQuestInfo(12)), C_QuestLog.GetMaxNumQuestsCanAccept() == MAX_QUESTLOG_QUESTS)
    end, ERA), "returned [Wolves|nil|true]")
end)

test("bar-capi state: equipment sets are a store that compares its items with the worn ones and the bags", function()
    T.eq(ok(9, function(ctx)
        local got = watch("EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED")
        ctx.character({ equipment = { [1] = 12640, [16] = 19019 } })
        C_EquipmentSet.CreateEquipmentSet("Tank", 132345)
        local id = C_EquipmentSet.GetEquipmentSetID("Tank")
        local full = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        ctx.character({ equipment = { [1] = 12640 }, bags = { [0] = { slots = { [1] = 19019 } } } })
        local part = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        ctx.character({ equipment = false, bags = false })
        local lost = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        C_EquipmentSet.CreateEquipmentSet("Spare")
        local emptyEquipped = select(4, C_EquipmentSet.GetEquipmentSetInfo(C_EquipmentSet.GetEquipmentSetID("Spare"))) -- a set of nothing is never equipped
        local ids = C_EquipmentSet.GetEquipmentSetIDs()
        local used = C_EquipmentSet.UseEquipmentSet(id)
        C_EquipmentSet.PickupEquipmentSet(id)
        local cursor = ctx.character().cursor.type
        C_EquipmentSet.DeleteEquipmentSet(id)
        ctx.advance(0)
        return J(full, part, lost) .. "#" .. J(emptyEquipped, #ids, ids[2], used, C_EquipmentSet.UseEquipmentSet(99), cursor, #C_EquipmentSet.GetEquipmentSetIDs(), C_EquipmentSet.GetEquipmentSetID("Tank"),
            C_EquipmentSet.GetItemIDs(ids[2])[1], (C_EquipmentSet.GetEquipmentSetInfo(99)), table.concat(got, ","))
    end, FOREVER), "returned [Tank|132345|0|true|2|2|0|0|0|Tank|132345|0|false|2|1|1|0|0|Tank|132345|0|false|2|0|0|2|0#false|2|1|true|false|equipmentset|1|nil|nil|nil|EQUIPMENT_SETS_CHANGED,EQUIPMENT_SETS_CHANGED,EQUIPMENT_SWAP_FINISHED|true|0,EQUIPMENT_SETS_CHANGED]")
end)

test("bar-capi state: a mount list the test fills answers the journal, and summoning marks one mount active", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ mounts = { { mountID = 7, name = "Brown Horse", spellID = 458, icon = 132261, isFavorite = true }, { mountID = 8, name = "Wolf", spellID = 459, isCollected = false } } })
        local n, ids = C_MountJournal.GetNumMounts(), C_MountJournal.GetMountIDs()
        local a = J(C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(8) -- not collected: nothing happens
        local none = select(4, C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(7)
        local on = select(4, C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(7)
        return J(n, #ids, ids[2], a, none, on, select(4, C_MountJournal.GetMountInfoByID(7)), (C_MountJournal.GetMountInfoByID(99)), (select(5, C_MountJournal.GetMountInfoByID(8))))
    end, FOREVER), "returned [2|2|8|Brown Horse|458|132261|false|true|0|true|false|nil|false|true|7|false|false|true|false|nil|false]")
end)

test("bar-capi state: loss of control, loot history, engraving, keystone, azerite and the scenario read their lists", function()
    T.eq(ok(9, function(ctx)
        local idle = J(C_LossOfControl.GetActiveLossOfControlDataCount(), C_LossOfControl.GetActiveLossOfControlData(1), C_LootHistory.GetNumItems(), C_LootHistory.GetItem(1),
            C_Engraving.GetRuneForEquipmentSlot(5), C_MythicPlus.GetOwnedKeystoneLevel(), C_MythicPlus.GetOwnedKeystoneChallengeMapID(), C_AzeriteItem.FindActiveAzeriteItem(),
            C_AzeriteItem.IsAzeriteItemAtMaxLevel(), C_Scenario.GetStepInfo(), C_ScenarioInfo.GetCriteriaInfo(1))
        ctx.state({ lossOfControl = { { locType = "STUN", displayText = "Stunned", duration = 4 } },
            lootHistory = { { rollID = 5, itemLink = "[Sword]", players = { { name = "Ann", class = "MAGE", rollType = 1, roll = 90, isWinner = true }, { name = "Me", isMe = true } }, winnerIdx = 1, isDone = true } },
            engravings = { enabled = true, [5] = { name = "Rune", equipmentSlot = 5 } }, keystone = { mapID = 375, level = 12 },
            azerite = { level = 50, xp = 10, totalLevelXP = 100 },
            scenario = { name = "Brawl", currentStage = 2, numStages = 3, criteria = { { description = "Kill", completed = false, quantity = 1, totalQuantity = 5 } } } })
        local loc, loot = C_LossOfControl.GetActiveLossOfControlData(1), J(C_LootHistory.GetItem(1))
        return idle .. "#" .. J(C_LossOfControl.GetActiveLossOfControlDataCount(), loc.locType, C_LootHistory.GetNumItems(), loot, J(C_LootHistory.GetPlayerInfo(1, 1)), J(C_LootHistory.GetPlayerInfo(1, 2)),
            C_Engraving.IsEngravingEnabled(), C_Engraving.GetRuneForEquipmentSlot(5).name, C_MythicPlus.GetOwnedKeystoneLevel(), C_MythicPlus.GetOwnedKeystoneChallengeMapID(),
            type(C_AzeriteItem.FindActiveAzeriteItem()), C_AzeriteItem.IsAzeriteItemAtMaxLevel(), J(C_AzeriteItem.GetAzeriteItemXPInfo()), C_AzeriteItem.GetPowerLevel(), C_AzeriteItem.IsAzeriteItemEnabled(),
            J(C_Scenario.GetStepInfo()), C_ScenarioInfo.GetCriteriaInfo(1).totalQuantity, C_ScenarioInfo.GetCriteriaInfo(2))
    end, ERA), "returned [0|nil|0|nil|nil|0|0|nil|false|nil|nil#1|STUN|1|5|[Sword]|2|true|1|false|Ann|MAGE|1|90|true|false|Me|nil|nil|nil|false|true|true|Rune|12|375|table|true|10|100|50|true|Brawl|2|3|0|false|false|false|0|0|5|nil]")
end)

test("bar-capi state: the keystone is slotted into the challenge mode frame, maps and affixes answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("CHALLENGE_MODE_KEYSTONE_SLOTTED")
        local idle = J(C_ChallengeMode.IsChallengeModeActive(), (C_ChallengeMode.GetActiveChallengeMapID()), C_ChallengeMode.HasSlottedKeystone(), C_ChallengeMode.GetOverallDungeonScore(), #C_ChallengeMode.GetMapTable(), (C_ChallengeMode.GetMapUIInfo(1)))
        ctx.state({ keystone = { mapID = 375, level = 12, affixes = { 9 } }, challenge = { maps = { [375] = { name = "Mists", timeLimit = 1800, texture = 5, backgroundTexture = 6 }, [376] = { name = "Wake" } },
            affixes = { [9] = { name = "Tyrannical", description = "More", fileDataID = 77 } }, score = 1234 } })
        C_ChallengeMode.SlotKeystone()
        ctx.advance(0)
        local mid = J(C_ChallengeMode.HasSlottedKeystone(), C_ChallengeMode.GetOverallDungeonScore(), #C_ChallengeMode.GetMapTable(), J(C_ChallengeMode.GetMapUIInfo(375)), J(C_ChallengeMode.GetAffixInfo(9)),
            (C_ChallengeMode.GetSlottedKeystoneInfo()), #select(2, C_ChallengeMode.GetSlottedKeystoneInfo()), select(3, C_ChallengeMode.GetSlottedKeystoneInfo()), table.concat(got, ","), C_ChallengeMode.IsChallengeModeActive())
        ctx.state({ challenge = { active = { mapID = 375, level = 12, affixes = { 9 }, wasEnergized = true } } })
        local level, affixes, energized = C_ChallengeMode.GetActiveKeystoneInfo()
        return idle .. "#" .. mid .. "#" .. J(C_ChallengeMode.IsChallengeModeActive(), C_ChallengeMode.GetActiveChallengeMapID(), level, affixes[1], energized, C_ChallengeMode.HasSlottedKeystone())
    end, FOREVER), "returned [false|nil|false|0|0|nil#true|1234|2|Mists|375|1800|5|6|0|Tyrannical|More|77|375|1|12|CHALLENGE_MODE_KEYSTONE_SLOTTED|375|false#true|375|12|9|true|false]")
end)

test("bar-capi state: Battle.net friends answer by index, id and guid, and a whisper needs a friend", function()
    T.eq(ok(9, function(ctx)
        local idle = J((C_BattleNet.GetFriendAccountInfo(1)), C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.SendWhisper(1, "hi"))
        ctx.state({ bnet = { friends = { { account = { bnetAccountID = 5, accountName = "Ann#1", battleTag = "Ann#1" },
            gameAccounts = { { gameAccountID = 50, characterName = "Annchar", playerGuid = "Player-1" }, { gameAccountID = 51, characterName = "Alt", playerGuid = "Player-2" } } } } },
            friends = { { guid = "Player-9", name = "Bob", connected = true }, { guid = "Player-8", name = "Cy" } } })
        local a = C_BattleNet.GetFriendAccountInfo(1)
        a.battleTag = "changed"
        return idle .. "#" .. J(C_BattleNet.GetFriendAccountInfo(1).battleTag, C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.GetFriendGameAccountInfo(1, 2).characterName, C_BattleNet.GetFriendGameAccountInfo(1, 3),
            C_BattleNet.GetAccountInfoByID(5).accountName, C_BattleNet.GetAccountInfoByID(6), C_BattleNet.GetGameAccountInfoByID(51).characterName, C_BattleNet.GetGameAccountInfoByGUID("Player-1").gameAccountID,
            C_BattleNet.GetGameAccountInfoByGUID("x"), C_BattleNet.SendWhisper(5, "hi"), C_BattleNet.SendWhisper(6, "hi"), ctx.state().whispers[1].text,
            C_FriendList.GetFriendInfoByIndex(1).name, C_FriendList.GetFriendInfoByIndex(1).connected, C_FriendList.GetFriendInfoByIndex(2).connected, (C_FriendList.GetFriendInfoByIndex(3)))
    end, FOREVER), "returned [nil|0|false#Ann#1|2|Alt|nil|Ann#1|nil|Alt|50|nil|true|false|hi|Bob|true|false|nil]")
end)

test("bar-capi state: map areas, groups and waypoints read the harvested map tree and the state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(C_Map.GetAreaInfo(14), C_Map.GetMapGroupID(1411), (C_Map.GetMapGroupMembersInfo(1)))
        ctx.state({ areas = { [14] = "Durotar" }, mapGroups = { [1411] = 5, [1412] = 5 } })
        local m = C_Map.GetMapGroupMembersInfo(5)
        local can = J(C_Map.CanSetUserWaypointOnMap(1411), C_Map.CanSetUserWaypointOnMap(1414), C_Map.CanSetUserWaypointOnMap(1), C_Map.CanSetUserWaypointOnMap(947))
        local set = J(C_Map.SetUserWaypoint({ uiMapID = 1411, position = { x = .5, y = .5 } }), C_Map.SetUserWaypoint({ uiMapID = 5 }), C_Map.GetUserWaypoint().uiMapID)
        C_Map.ClearUserWaypoint()
        local queued = #ctx.state().queue
        ctx.advance(0)
        return idle .. "#" .. J(C_Map.GetAreaInfo(14), C_Map.GetMapGroupID(1411), #m, m[1].mapID, m[1].name, m[2].mapID, can, set, C_Map.GetUserWaypoint(), queued, #ctx.state().queue)
    end, FOREVER), "returned [nil|nil|nil#Durotar|5|2|1411|Durotar|1412|true|true|false|true|true|false|1411|nil|2|0]") -- gap M3, measured: 947 (the world map, type 1) can hold a waypoint
end)

-- gap C4, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): closedInfoFrames answers false for every index while it is empty; a CVar that is no bit field and an unknown name answer nothing
test("bar-capi state: the bit field CVar closedInfoFrames answers false while it is empty", function()
    withRealData()
    local f = function()
        return J(C_CVar.GetCVarBitfield("closedInfoFrames", 0), C_CVar.GetCVarBitfield("closedInfoFrames", 1), C_CVar.GetCVarBitfield("closedInfoFrames", 33),
            tostring((C_CVar.GetCVarBitfield("ctprobeNoSuchCVar", 1))), select("#", C_CVar.GetCVarBitfield("ctprobeNoSuchCVar", 1)))
    end
    T.eq(ok(9, f, FOREVER), "returned [false|false|false|nil|0]")
    T.eq(ok(9, f, ERA), "returned [false|false|false|nil|0]")
end)

test("bar-capi state: CVar bit fields read and write the bits of a CVar, the daily reset counts down on the server clock", function()
    withRealData()
    T.eq(ok(9, function(ctx)
        SetCVar("closedInfoFrames", "5")
        local a = J(C_CVar.GetCVarBitfield("closedInfoFrames", 1), C_CVar.GetCVarBitfield("closedInfoFrames", 2), C_CVar.GetCVarBitfield("closedInfoFrames", 3), (C_CVar.GetCVarBitfield("noSuchCvar", 1)))
        local set = J(C_CVar.SetCVarBitfield("closedInfoFrames", 2, true), C_CVar.SetCVarBitfield("closedInfoFrames", 1, false), C_CVar.SetCVarBitfield("noSuchCvar", 1, true), GetCVar("closedInfoFrames"))
        local r = C_DateAndTime.GetSecondsUntilDailyReset()
        local real = GetServerTime
        GetServerTime = function() return 15 * 3600 end
        local atReset = C_DateAndTime.GetSecondsUntilDailyReset()
        GetServerTime = function() return 14 * 3600 + 86400 end
        local before = C_DateAndTime.GetSecondsUntilDailyReset()
        ctx.state({ flags = { dailyResetHour = 4 } })
        local custom = C_DateAndTime.GetSecondsUntilDailyReset()
        GetServerTime = real
        return J(a, set, r > 0 and r <= 86400, atReset, before, custom)
    end, ERA), "returned [true|false|true|nil|true|true|false|6|true|86399|3599|50400]") -- the reset moment is the measured Era one (one second before the hour)
end)

test("bar-capi state: calls that change the game record it, and flags answer from ctx.state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("START_PLAYER_COUNTDOWN", "GUILD_ROSTER_UPDATE", "EDIT_MODE_LAYOUTS_UPDATED")
        local idle = J(C_PartyInfo.DoCountdown(5), C_ChatInfo.InChatMessagingLockdown(), C_RestrictedActions.IsAddOnRestrictionActive(1), C_Secrets.ShouldUnitIdentityBeSecret("target"),
            C_Secrets.CanCompareUnitTokens("a", "b"), C_Secrets.ShouldCooldownsBeSecret(), J(C_CooldownViewer.IsCooldownViewerAvailable()), C_InstanceEncounter.IsEncounterInProgress(),
            C_StorePublic.IsEnabled(), C_SpellActivationOverlay.IsSpellOverlayed(5), C_IncomingSummon.HasIncomingSummon("player"), C_SpellBook.HasPetSpells(), C_PvP.GetZonePVPInfo(), C_Minimap.GetNumTrackingTypes())
        ctx.state({ flags = { chatLockdown = true, cooldownViewer = true, encounterInProgress = true, store = true }, restrictions = { [1] = true }, secrets = { unitIdentity = true, cooldowns = true },
            overlays = { 5 }, summons = { player = true }, petSpells = 3, zonePvP = { type = "contested", isFFA = false }, tracking = { { name = "Herbs", active = true } }, toyBox = { [100] = { name = "Ball" } } })
        ctx.character({ group = { type = "party", members = { { name = "Ann" } } } })
        local count = C_PartyInfo.DoCountdown(5)
        C_GuildInfo.GuildRoster(); C_UI.Reload(); C_SettingsUtil.OpenSettingsPanel(3, "x"); C_PartyInfo.InviteUnit("Bob"); C_EditMode.SetActiveLayout(2)
        ctx.advance(0)
        local s = ctx.state()
        return idle .. "#" .. J(count, C_ChatInfo.InChatMessagingLockdown(), C_RestrictedActions.IsAddOnRestrictionActive(1), C_RestrictedActions.IsAddOnRestrictionActive(2), C_Secrets.ShouldUnitIdentityBeSecret("target"),
            C_Secrets.CanCompareUnitTokens("a", "b"), C_Secrets.ShouldCooldownsBeSecret(), J(C_CooldownViewer.IsCooldownViewerAvailable()), C_InstanceEncounter.IsEncounterInProgress(), C_StorePublic.IsEnabled(),
            C_SpellActivationOverlay.IsSpellOverlayed(5), C_SpellActivationOverlay.IsSpellOverlayed(6), C_IncomingSummon.HasIncomingSummon("player"), J(C_SpellBook.HasPetSpells()), J(C_PvP.GetZonePVPInfo()),
            C_Minimap.GetNumTrackingTypes(), C_Minimap.GetTrackingInfo(1).name, J(C_ToyBox.GetToyInfo(100)), s.reloadRequested, s.settingsPanel.category, s.invites[1], C_EditMode.GetLayouts().activeLayout, table.concat(got, ","))
    end, FOREVER), "returned [false|false|false|false|true|false|false|nil|false|false|false|false|nil|nil|0#true|true|true|false|true|false|true|true||true|true|true|false|true|3|PET|contested|false|nil|1|Herbs|100|Ball|134400|false|false|1|true|3|Bob|2|START_PLAYER_COUNTDOWN|player|5|5,GUILD_ROSTER_UPDATE|false,EDIT_MODE_LAYOUTS_UPDATED]")
end)

test("bar-capi state: an aura is filtered out by its instance id against HELPFUL, HARMFUL and PLAYER", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ auras = { player = { { name = "Fort", spellId = 21562, isHelpful = true, source = "player" }, { name = "Curse", spellId = 1, harmful = true, isHarmful = true, source = "target" } } } })
        local f, id1, id2 = C_UnitAuras.IsAuraFilteredOutByInstanceID, C_UnitAuras.GetAuraDataByIndex("player", 1).auraInstanceID, C_UnitAuras.GetAuraDataByIndex("player", 1, "HARMFUL").auraInstanceID
        return J(f("player", id1, "HELPFUL"), f("player", id1, "HARMFUL"), f("player", id2, "HARMFUL"), f("player", id2, "HARMFUL|PLAYER"), f("player", id1, "HELPFUL|PLAYER"), f("player", 9999, "HELPFUL"))
    end, FOREVER), "returned [false|true|false|true|false|true]")
end)

test("gameplay loops: BuyMerchantItem, UseContainerItem sell, PickupContainerItem move, and DeleteCursorItem validate transactions and propagate errors", function()
    T.eq(ok(9, function(ctx)
        ctx.character({
            money = 500,
            merchant = { items = {
                { id = 159, name = "Refreshing Spring Water", price = 100, sellPrice = 25, numAvailable = 3 },
                { id = 6948, name = "Sold Out", price = 50, numAvailable = 0 },
                { id = 2070, name = "Locked", price = 50, isPurchasable = false },
                { id = 117, name = "No Value", price = 10, sellPrice = 0 },
            } },
        })
        local evs = watch("PLAYER_MONEY", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "CURSOR_CHANGED")
        local mName, _, mPrice = GetMerchantItemInfo(1)
        local arity = select("#", GetMerchantItemInfo(1))
        -- Negative: sold out and non-purchasable items do not deduct money
        BuyMerchantItem(2, 1); BuyMerchantItem(3, 1)
        local afterRejectedMoney = GetMoney()
        -- Positive: buy 2, decrements numAvailable from 3 to 1 and populates hyperlink
        BuyMerchantItem(1, 2)
        ctx.advance(0)
        local afterBuyMoney = GetMoney()
        local slot1 = C_Container.GetContainerItemInfo(0, 1)
        local _, _, _, _, remStock = GetMerchantItemInfo(1)
        C_Container.PickupContainerItem(0, 1)
        local onCursor = CursorHasItem()
        C_Container.PickupContainerItem(0, 2)
        local moved = C_Container.GetContainerItemInfo(0, 2)
        local oldSlot = C_Container.GetContainerItemInfo(0, 1)
        C_Container.UseContainerItem(0, 2)
        ctx.advance(0)
        local afterSellMoney = GetMoney()
        local afterSellSlot = C_Container.GetContainerItemInfo(0, 2)
        -- Negative: noValue item (sellPrice=0) is NOT deleted when UseContainerItem is called at vendor
        BuyMerchantItem(4, 1)
        C_Container.UseContainerItem(0, 1)
        ctx.advance(0)
        local noValKept = C_Container.GetContainerItemInfo(0, 1) ~= nil
        -- DeleteCursorItem removes picked-up bag item
        C_Container.PickupContainerItem(0, 1)
        DeleteCursorItem()
        local afterDeleteSlot = C_Container.GetContainerItemInfo(0, 1)
        -- Negative: throwing BAG_UPDATE handler is captured by assertClean
        local badFrame = CreateFrame("Frame")
        badFrame:RegisterEvent("BAG_UPDATE")
        badFrame:SetScript("OnEvent", function() error("bag-handler-boom", 0) end)
        BuyMerchantItem(1, 1)
        local errCaught = not pcall(ctx.assertClean)
        return J(mName, mPrice, arity, afterRejectedMoney, afterBuyMoney, slot1 and slot1.itemID, slot1 and slot1.hyperlink ~= nil, remStock, onCursor, moved and moved.itemID, oldSlot == nil, afterSellMoney, afterSellSlot == nil, noValKept, afterDeleteSlot == nil, errCaught, #evs > 0)
    end, ERA), "returned [Refreshing Spring Water|100|9|500|300|159|true|1|true|159|true|350|true|true|true|true|true]")
end)

test("Phase 1: delayedServer queues merchant/bag mutations until ctx.settle(), emits UI_ERROR_MESSAGE, persists across reload, and supports Forever C_MerchantFrame", function()
    local r = Runner.run({
        toc = ERA, level = 9, delayedServer = true,
        steps = { { hook = "t" } },
    }, { hooks = { t = function(ctx)
        local errs = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("UI_ERROR_MESSAGE")
        f:SetScript("OnEvent", function(_, _, _, msg) errs[#errs + 1] = msg end)
        ctx.character({
            money = 150,
            merchant = { items = { { id = 159, name = "Water", price = 100, sellPrice = 25 } } },
        })
        BuyMerchantItem(1, 1)
        -- Delayed server: money has NOT changed yet synchronously!
        local syncMoney = GetMoney()
        ctx.settle()
        local settledMoney = GetMoney()
        -- Insufficient money fires UI_ERROR_MESSAGE
        BuyMerchantItem(1, 1)
        ctx.settle()
        local errMsg = errs[1]
        -- Reload preserves mutated money and bags
        ctx.reload()
        local afterReloadMoney = GetMoney()
        local afterReloadSlot = C_Container.GetContainerItemInfo(0, 1)
        return J(syncMoney, settledMoney, errMsg, afterReloadMoney, afterReloadSlot and afterReloadSlot.itemID)
    end } })
    local s = r.steps[#r.steps]
    T.ok(s.ok, tostring(s.detail))
    T.eq(s.detail, "returned [150|50|You don't have enough money.|50|159]")
    -- Forever C_MerchantFrame.GetItemInfo returns table shape
    T.eq(ok(9, function(ctx)
        ctx.character({ merchant = { items = { { id = 159, name = "Water", price = 100, quantity = 5 } } } })
        local info = C_MerchantFrame.GetItemInfo(1)
        return J(info and info.name, info and info.price, info and info.stackCount)
    end, FOREVER), "returned [Water|100|5]")
end)

-- === end of feat/bar-capi (state) ===
W.finish()
