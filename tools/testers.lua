-- The characters whose game readings the repository stores (tools/clients/measured-values.json), rebuilt from those readings, so
-- tools/compare_readings.lua can ask our models the same questions (#1132). class: the player's class file name.
-- character and state: the areas of ctx.character and ctx.state. copied: functions that only give back what stands here. The comparison
-- gives them no credit. Every other function is kept back: its readings test the model and never feed this file.
local function repeated(n, value) local t = {}; for i = 1, n do t[i] = value end return t end
return {
    era = {
        character = {
            player = { level = 10, class = "HUNTER", race = "Dwarf", sex = 2, health = 239, maxHealth = 239, power = 286, maxPower = 286, powerType = 0, xp = 3371, xpMax = 7600,
                trackingTexture = 132328 },
            rest = { resting = true, exhaustion = 11400 },
            location = { zone = "City of Ironforge", subzone = "Ironforge", mapID = 1455, facing = 3.4820771217346, indoors = false },
            screen = { width = 5120, height = 1440, uiScale = 0.9 },
            stats = { attributes = { 26 }, defense = 45, rangedAttack = { 52, 0 }, attackBothHands = { 44, 0, 1, 0, 52, 0 }, armorList = { 169, 169, 169, 0, 0 }, attackPower = { 56, 0, 0 }, attackSpeed = { 2.6000001430511 }, damage = { 16.400001525879, 21.400001525879, 4.5, 4.5, 0, 0, 1 },
                rangedDamage = { 2.364000082016, 17.74285697937, 25.34285736084, 0, 0, 1 }, manaRegen = { 6.2509999275208, 0.0010000000474975 }, regenBase = 6.2509999275208, regenCombat = 0.0010000000474975,
                rangedAttackPower = { 60, 0, 0 }, crit = 4.1730003356934,
                dodge = 16.622999191284, parry = 4.8000001907349, rangedCrit = 4.4930000305176, spellCrit = { [1] = 4.9440002441406 } },
            equipment = { [4] = { id = 148 }, [5] = { id = 2108, durability = 27, maxDurability = 45 }, [7] = { id = 61, durability = 25, maxDurability = 35 },
                [8] = { id = 129 }, [9] = { id = 1370, durability = 11, maxDurability = 16 }, [10] = { id = 3152, durability = 18, maxDurability = 18 },
                [15] = { id = 2905 }, [16] = { id = 1011, durability = 34, maxDurability = 35 }, [18] = { id = 8182, durability = 26, maxDurability = 30 } },
            bags = { [0] = { size = 20, slots = { 6948, { id = 2886, count = 1 }, { id = 2589, count = 12 }, 159, 159, 159, 159, 159, 159, 159, 159 } }, [1] = { size = 6 }, [2] = { size = 6 },
                [4] = { size = 6, bagType = 2, slots = { [2] = 2512 } } },
            auras = { player = { { name = "Aspect of the Monkey", spellId = 13163, icon = 132159, source = "player", canApply = true, castByPlayer = true } } },
            pet = { name = "Pet", level = 7, class = "WARRIOR", health = 148, maxHealth = 148, power = 100, maxPower = 100, powerType = 2, creatureType = "Beast", family = "Bear", familyID = 4, sex = 1,
                player = false, runSpeed = 8, xp = 100, xpMax = 1125, controlled = true, actions = { { name = "PET_ACTION_ATTACK", texture = "PET_ATTACK_TEXTURE", isToken = true },
                { name = "PET_ACTION_FOLLOW", texture = "PET_FOLLOW_TEXTURE", isToken = true, active = true } }, spells = 2, experience = true,
                stats = { attributes = { 28 }, defense = 35, attackBothHands = { 35, 0, 35, 0, 35, 0 }, armorList = { 232, 256, 256, 24, 0 }, attackPower = { 36, 0, 0 }, attackSpeed = { 2 }, damage = { 11.160360336304, 13.815540313721, 5.5801801681519, 6.9077701568604, 0, 0, 1 },
                    rangedAttackPower = { 28, 0, 0 }, rangedDamage = { 0, 14.383999824524, 19.301000595093, 0, 0, 1 } } },
            spellbook = { tabs = { { name = "General", texture = 132219, spells = { 6603 } }, { name = "Beast Mastery", texture = 132164, spells = { 13163 } }, { name = "Marksmanship", texture = 132222, spells = {} },
                { name = "Survival", texture = 132215, spells = {} } } },
            actionbars = { [1] = { type = "spell", id = 14260 }, [2] = { type = "spell", id = 982 }, [133] = { type = "item", id = 159 } },
            macros = { { name = "Macro", icon = 134400, body = "" } },
            quests = { selected = 2, { header = true, title = "Dun Morogh" }, { id = 413, title = "Shimmer Stout", level = 10, complete = true }, { id = 7, title = "Two", level = 10, watched = true },
                { id = 8, title = "Three", level = 10, watched = true } },
            skills = { { header = true, name = "Class Skills" }, { name = "Beast Mastery", rank = 50, max = 50 } },
            reputation = { factions = { { header = true, canToggleAtWar = true, name = "Alliance", id = 469, standingID = 5, min = 3000, max = 9000, value = 3300 },
                { name = "Darnassus", description = "Text", id = 69, standingID = 5, min = 3000, max = 9000, value = 3100 } } },
            talents = { unspent = 0, tabs = { { id = 361, name = "Beast Mastery", icon = 132164, background = "HunterBeastMastery", talents = {
                { name = "Improved Aspect of the Monkey", talentID = 1381, icon = 132159, tier = 2, column = 2, rank = 0, maxRank = 5 },
                { name = "Improved Aspect of the Hawk", talentID = 1382, icon = 136076, tier = 1, column = 2, rank = 0, maxRank = 5 } } },
                { id = 363, name = "Marksmanship", icon = 132222, background = "HunterMarksmanship", talents = { { name = "One", tier = 1, column = 1, rank = 1, maxRank = 5 } } },
                { id = 362, name = "Survival", icon = 132215, background = "HunterSurvival", talents = {} } } },
            bindings = { list = { { command = "MOVEANDSTEER", category = "BINDING_HEADER_MOVEMENT", key1 = "BUTTON3" }, { command = "MOVEFORWARD", category = "BINDING_HEADER_MOVEMENT", key1 = "W", key2 = "UP" },
                { command = "ACTIONBUTTON1", category = "BINDING_HEADER_ACTIONBAR", key1 = "1" }, { command = "ACTIONBUTTON2", category = "BINDING_HEADER_ACTIONBAR", key1 = "2" },
                { command = "ACTIONBUTTON10", category = "BINDING_HEADER_ACTIONBAR", key1 = "0" } } },
        },
        copied = "GetActionInfo C_ActionBar.GetActionTexture GetBindingAction GetInventoryItemQuality GetPetActionInfo GetTalentTabInfo GetScreenHeight GetScreenWidth GetUnitSpeed "
            .. "UnitClassBase UnitSex UnitCreatureType UnitEffectiveLevel UnitPowerType GetSpellBookItemInfo GetSpellBookItemName GetNumQuestLogEntries GetNumQuestWatches "
            .. "GetQuestLogSelection HasPetSpells C_SpellBook.HasPetSpells C_Container.GetContainerNumSlots GetNumSpellTabs C_SpecializationInfo.GetSpecializationInfo "
            .. "UnitDefense UnitRangedAttack UnitAttackBothHands UnitLevel UnitHealth UnitHealthMax UnitPower UnitPowerMax UnitXP UnitXPMax GetXPExhaustion IsResting GetSubZoneText GetMinimapZoneText GetPlayerFacing "
            .. "GetPhysicalScreenSize GetTrackingTexture GetCritChance GetDodgeChance GetParryChance GetRangedCritChance GetSpellCritChance UnitArmor UnitAttackPower "
            .. "UnitRangedAttackPower UnitStat UnitAttackSpeed UnitDamage UnitRangedDamage GetManaRegen GetPowerRegen GetPetExperience GetFactionInfo GetFactionInfoByID GetQuestLogTitle GetSkillLineInfo GetTalentInfo GetInventoryItemDurability GetInventoryItemID C_Container.GetContainerItemID C_Map.GetBestMapForUnit GetNumMacros",
    },
    forever = {
        character = {
            player = { level = 10, class = "ROGUE", race = "Dwarf", sex = 2, powerType = 3, powerMax = 100, xpMax = 7600 },
            rest = { resting = true },
            actionbars = { [1] = { type = "spell", id = 6603 }, [2] = { type = "spell", id = 1757 } },
            spellbook = { tabs = { { name = "General", texture = 136830, spells = { 6603 } } } },
            location = { zone = "City of Ironforge", subzone = "Ironforge", mapID = 1455 },
            equipment = { [4] = { id = 49 }, [5] = { id = 2817, durability = 60, maxDurability = 60 }, [6] = { id = 1369, durability = 16, maxDurability = 16 }, [7] = { id = 61, durability = 35, maxDurability = 35 },
                [8] = { id = 47, durability = 16, maxDurability = 16 }, [9] = { id = 3365, durability = 14, maxDurability = 14 }, [10] = { id = 6171, durability = 16, maxDurability = 16 }, [11] = { id = 286737 },
                [15] = { id = 2905 }, [16] = { id = 2140, durability = 30, maxDurability = 30 }, [18] = { id = 3111, durability = 200, maxDurability = 200 } },
            bags = { [0] = { size = 20, slots = repeated(17, 2888) }, [1] = { size = 12 }, [2] = { size = 12 }, [4] = { size = 12 } },
        },
        copied = "UnitLevel UnitPowerMax UnitXPMax IsResting GetSubZoneText GetMinimapZoneText GetInventoryItemDurability GetInventoryItemID C_Container.GetContainerItemID "
            .. "C_Map.GetBestMapForUnit UnitClassBase UnitEffectiveLevel UnitPowerType C_Container.GetContainerNumSlots",
    },
}
