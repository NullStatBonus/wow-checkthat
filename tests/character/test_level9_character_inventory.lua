local shared = type((...)) == "table" and (...)
local suite = shared or dofile("tests/character/parts.lua").suite()
local W, test, T, H = suite.W, suite.test, suite.T, suite.H
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local J, watch, charError, withState = W.J, W.watch, W.charError, W.withState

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

for _, toc in ipairs({ERA, FOREVER}) do
    test("character event payloads: " .. toc .. " combat hits and party kills", function()
        T.eq(ok(9, function(ctx)
            local hits, kills = 0, 0
            local f = CreateFrame("Frame")
            f:RegisterUnitEvent("UNIT_COMBAT", "player")
            f:RegisterEvent("PARTY_KILL")
            local attacker, target = UnitGUID("player"), "Creature-0-0-0-0-2-0000000002"
            ctx.character({target = {name = "Guard", guid = target}})
            f:SetScript("OnEvent", function(_, event, ...)
                if event == "UNIT_COMBAT" then
                    local unit, action, flags, amount, school = ...
                    assert(select("#", ...) == 5 and unit == "player" and action == "WOUND")
                    assert(flags == "CRITICAL" and school == 4)
                    if hits == 1 and toc == FOREVER then
                        assert(issecretvalue(amount))
                    else
                        assert(amount == 42)
                    end
                    hits = hits + 1
                else
                    local killer, victim = ...
                    assert(select("#", ...) == 2)
                    if kills == 1 and toc == FOREVER then
                        assert(issecretvalue(killer) and issecretvalue(victim))
                    else
                        assert(killer == attacker and victim == target)
                    end
                    kills = kills + 1
                end
            end)
            local hit = {target = "player", amount = 42, schoolMask = 4, flagText = "CRITICAL"}
            local kill = {attacker = "player", target = "target", amount = 10, schoolMask = 1, partyKill = true}
            ctx.character({player = {health = 58}})
            assert(hits == 0 and kills == 0)
            local ok, err = pcall(ctx.state, {combatHit = {target = "target", amount = 10, schoolMask = 1, partyKill = true}})
            assert(not ok and err:find("partyKill requires an attacker unit", 1, true))
            ctx.state({combatHit = {target = "target", amount = 10, schoolMask = 1}})
            assert(hits == 0 and kills == 0)
            ctx.state({combatHit = hit})
            ctx.state({combatHit = kill})
            ctx.character({secrets = {health = true, identity = true}})
            ctx.state({combatHit = hit})
            ctx.state({combatHit = kill})
            return J(hits, kills)
        end, toc), "returned [2|2]")
    end)

    test("character event payloads: " .. toc .. " player power changes", function()
        T.eq(ok(9, function(ctx)
            ctx.character({player = {class = "DRUID", power = 20, maxPower = 100}})
            local got = watch("UNIT_DISPLAYPOWER", "UNIT_MAXPOWER", "UNIT_POWER_FREQUENT")
            ctx.character({player = {class = "DRUID", power = 20, maxPower = 100, level = 10}})
            assert(#got == 0)
            ctx.character({player = {class = "DRUID", power = 20, maxPower = 120}})
            assert(J(UnitPower("player"), UnitPowerMax("player")) == "20|120")
            ctx.character({player = {class = "DRUID", power = 18, maxPower = 120}})
            ctx.character({player = {class = "DRUID", powerType = 3, power = 18, maxPower = 120}})
            ctx.character({player = {class = "DRUID", powerType = 3, power = 18, maxPower = 120,
                powerByType = {[0] = {power = 2, maxPower = 5}}}})
            ctx.character({player = {class = "DRUID", powerType = 3, power = 18, maxPower = 120,
                powerByType = {[0] = {power = 2, maxPower = 5}}}})
            ctx.character({player = {class = "DRUID", powerType = 3, power = 18, maxPower = 120}})
            return table.concat(got, ",")
        end, toc), "returned [UNIT_MAXPOWER|player|MANA,UNIT_POWER_FREQUENT|player|MANA,UNIT_DISPLAYPOWER|player,"
            .. "UNIT_MAXPOWER|player|MANA,UNIT_POWER_FREQUENT|player|MANA,"
            .. "UNIT_MAXPOWER|player|MANA,UNIT_POWER_FREQUENT|player|MANA]")
    end)

    test("character event payloads: " .. toc .. " unit changes require stable identity", function()
        T.eq(ok(9, function(ctx)
            local got = watch("UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_FACTION", "UNIT_CLASSIFICATION_CHANGED", "UNIT_DIED")
            local target = { name = "Target", guid = "Player-1-2", player = true, faction = "Alliance" }
            local mob = { name = "Guard", guid = "Creature-0-0-0-0-1-0000000001", faction = "Alliance" }
            ctx.character({ target = target, focus = mob })
            target.connected, target.pvp = false, true
            mob.classification, mob.faction = "elite", "Horde"
            ctx.character({ target = target, focus = mob })
            ctx.character({ target = target, focus = mob })
            target.guid, target.connected, target.pvp = "Player-1-3", true, false
            ctx.character({ target = target, focus = false })
            target.connected = false
            ctx.character({ target = target })
            target.connected = nil
            ctx.character({ target = target })
            ctx.character({ player = { dead = true } })
            ctx.character({ player = { dead = true } })
            assert(got[7] == "UNIT_DIED|" .. UnitGUID("player"))
            got[7] = nil
            return table.concat(got, ",")
        end, toc), "returned [UNIT_CONNECTION|target|false,UNIT_FLAGS|target,UNIT_FACTION|focus,"
            .. "UNIT_CLASSIFICATION_CHANGED|focus,UNIT_CONNECTION|target|false,UNIT_CONNECTION|target|true]")
    end)

    test("character event payloads: " .. toc .. " mob threat transitions", function()
        T.eq(ok(9, function(ctx)
            local boar = "Creature-0-0-0-0-1-0000000001"
            local wolf = "Creature-0-0-0-0-2-0000000002"
            local list, situation = "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE"
            local all = watch(list, situation)
            local got = {}
            local frame = CreateFrame("Frame")
            frame:RegisterUnitEvent(list, "target", "nameplate1")
            frame:RegisterUnitEvent(situation, "player", "party1")
            frame:SetScript("OnEvent", function(_, event, unit, ...)
                assert(select("#", ...) == 0)
                local status
                if event == list then status = UnitThreatSituation("player", unit)
                else status = UnitThreatSituation(unit) end
                got[#got + 1] = J(event == list and "list" or "situation", unit, status)
            end)
            local function threat(status, value)
                ctx.character({ player = { threatByMob = { [boar] = { status = status, value = value },
                    [wolf] = { status = 1 } } } })
            end
            ctx.character({ target = { name = "Boar", guid = boar }, focus = { name = "Boar", guid = boar },
                nameplates = { { name = "Wolf", guid = wolf } },
                player = { threatByMob = { [boar] = { status = 3, value = 40 }, [wolf] = { status = 1 } } } })
            threat(3, 40)
            threat(3, 50)
            threat(2, 50)
            local member = { name = "Friend", guid = "Player-0000-0000BEEF", threatByMob = { [boar] = { status = 1 } } }
            ctx.character({ group = { members = { member } } })
            ctx.character({ group = { members = { member } } })
            ctx.character({ player = false })
            assert(#all == #got, "each changed GUID uses one event token")
            return table.concat(got, ",")
        end, toc), "returned [list|nameplate1|1,list|target|3,situation|player|3,list|target|3,"
            .. "list|target|2,situation|player|2,list|target|2,situation|party1|1,"
            .. "list|nameplate1|nil,list|target|nil,situation|player|nil]")
    end)

    test("character event payloads: " .. toc .. " player power token", function()
        T.eq(ok(9, function(ctx)
            local got = watch("UNIT_POWER_UPDATE")
            ctx.character({player = {class = "WARRIOR", power = 12}})
            ctx.character({player = {class = "ROGUE", power = 20}})
            ctx.character({player = {class = "DRUID", powerType = 3}})
            ctx.character({player = {}})
            local _, token = UnitPowerType("player")
            assert(got[4] == "UNIT_POWER_UPDATE|player|" .. token)
            got[4] = nil
            return table.concat(got, ",")
        end, toc), "returned [UNIT_POWER_UPDATE|player|RAGE,UNIT_POWER_UPDATE|player|ENERGY,UNIT_POWER_UPDATE|player|ENERGY]")
    end)

    test("character event payloads: " .. toc .. " aura refresh and expiry", function()
        T.eq(ok(9, function(ctx)
            local frame, got = CreateFrame("Frame"), {}
            frame:RegisterEvent("UNIT_AURA")
            frame:SetScript("OnEvent", function(_, _, unit, update)
                got[#got + 1] = J(unit, type(update), update and update.isFullUpdate, UnitNumPowerBarTimers(unit))
            end)
            ctx.character({auras = {player = {{name = "Timer", duration = 1, expires = GetTime() + 1, powerBarID = 81}}}})
            ctx.advance(1)
            return table.concat(got, ",")
        end, toc), "returned [player|table|true|1,player|table|true|0]")
    end)

    test("character event payloads: " .. toc .. " guild roster and gossip close flags", function()
        T.eq(ok(9, function(ctx)
            local got = watch("GUILD_ROSTER_UPDATE", "GOSSIP_SHOW", "GOSSIP_CLOSED")
            ctx.character({guild = {name = "Guild"}, gossip = {text = "Hello"}})
            ctx.character({gossip = false})
            return table.concat(got, ",")
        end, toc), "returned [GUILD_ROSTER_UPDATE|false,GOSSIP_SHOW,GOSSIP_CLOSED|false]")
    end)

    test("power timers: "..toc.." active aura order, expiry and stale deadlines",function()
        T.eq(ok(9,function(ctx)
            local f,events=CreateFrame("Frame"),{}
            f:RegisterUnitEvent("UNIT_POWER_BAR_TIMER_UPDATE","player")
            f:SetScript("OnEvent",function(_,_,unit)
                events[#events+1]=UnitNumPowerBarTimers(unit)
            end)
            local function timer(id,seconds)
                return {name="Power",instanceID=id,duration=seconds,expires=GetTime()+seconds,powerBarID=80+id}
            end
            ctx.character({auras={player={{name="Other"},timer(2,2),timer(3,4)}}})
            local first=J(UnitPowerBarTimerInfo("player",1))
            local missing=J(UnitNumPowerBarTimers("target"),select("#",UnitPowerBarTimerInfo("player",3)))
            ctx.advance(2)
            local nextTimer=J(UnitPowerBarTimerInfo("player",1))
            ctx.character({auras={player={timer(3,5)}}})
            ctx.advance(2)
            local count=UnitNumPowerBarTimers("player")
            ctx.character({auras=false})
            ctx.advance(4)
            return J(first,missing,nextTimer,count,table.concat(events,","))
        end,toc),"returned [2|3|82|2|0|0|4|5|83|3|1|2,1,1,0]")
    end)
    test("power timers: "..toc.." simultaneous deadlines remove both auras before notification",function()
        T.eq(ok(9,function(ctx)
            local f,seen=CreateFrame("Frame"),{}
            f:RegisterUnitEvent("UNIT_POWER_BAR_TIMER_UPDATE","player")
            f:SetScript("OnEvent",function()
                seen[#seen+1]=J(UnitNumPowerBarTimers("player"),C_UnitAuras.GetAuraDataByIndex("player",2)~=nil)
            end)
            ctx.character({auras={player={{name="Other"},
                {name="A",duration=1,expires=2,powerBarID=81},
                {name="B",duration=1,expires=2,powerBarID=82}}}})
            ctx.advance(1)
            return table.concat(seen,",")
        end,toc),"returned [2|true,0|false]")
    end)

    test("aura inventory: " .. toc .. " blocking signals private displays and leaves ordinary buffs intact", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ spellbook = {tabs = {{spells = {{id = 100, bigDefensive = true}}}}},
                auras = { player = {{name = "Guard", instanceID = 12, spellId = 100, expires = 20, duration = 10},
                    {name = "Stance", instanceID = 42}} } })
            local a = C_UnitAuras
            local seen = {}
            local f = CreateFrame("Frame")
            f:RegisterUnitEvent("UNIT_AURA_BLOCKED", "player")
            f:RegisterUnitEvent("UNIT_AURA_BLOCK_LIST_CLEARED", "player")
            f:SetScript("OnEvent", function(_, event, unit, id)
                seen[#seen + 1] = event == "UNIT_AURA_BLOCKED" and J(unit, issecretvalue and issecretvalue(id) or id) or unit
            end)
            a.AddBlockedAura("player", 12)
            local guard = a.GetAuraDataByAuraInstanceID("player", 12)
            a.ClearBlockedAuras("player")
            local dispel
            if a.TriggerPrivateAuraShowDispelType then
                a.TriggerPrivateAuraShowDispelType(true)
                dispel = ctx.character().privateAuras.showDispelType
            end
            return J(a.AuraIsBigDefensive(guard.spellId), a.AuraIsBigDefensive(0), a.DoesAuraHaveExpirationTime("player", 12),
                a.DoesAuraHaveExpirationTime("player", 42), table.concat(seen, ","), dispel)
        end, toc), toc == ERA and "returned [true|false|true|false|player|12,player|true]"
            or "returned [true|false|true|false|player|true,player|nil]")
    end)
end

test("power timers: Forever cancellation removes the timer without a second expiry",function()
    T.eq(ok(9,function(ctx)
        local f,updates=CreateFrame("Frame"),0
        f:RegisterUnitEvent("UNIT_POWER_BAR_TIMER_UPDATE","player")
        f:SetScript("OnEvent",function() updates=updates+1 end)
        ctx.character({auras={player={{name="Shield",powerBarID=72,instanceID=8,duration=2,expires=3}}}})
        C_UnitAuras.CancelAuraByInstanceID("player",8)
        local remaining=UnitNumPowerBarTimers("player")
        ctx.advance(3)
        return J(remaining,updates)
    end,FOREVER),"returned [0|2]")
end)

test("aura inventory: Forever only removes the selected cancelable buff", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ target = {name = "Other"}, auras = {player = {
            {name = "Fixed", instanceID = 5, cancelable = false}, {name = "Guard", instanceID = 6},
            {name = "Curse", instanceID = 7, harmful = true}}, target = {{name = "Foreign", instanceID = 6}}} })
        local a, seen = C_UnitAuras, {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("UNIT_AURA")
        f:SetScript("OnEvent", function(_, _, u, update)
            seen[#seen + 1] = J(u, update.removedAuraInstanceIDs[1], a.GetAuraDataByAuraInstanceID(u, 6) == nil)
        end)
        local before = a.GetBuffDataByIndex("player", 1, "CANCELABLE").name
        a.CancelAuraByInstanceID("target", 6)
        for _, id in ipairs({5, 7, 6, 6}) do a.CancelAuraByInstanceID("player", id) end
        return J(before, table.concat(seen, ","), a.GetBuffDataByIndex("player", 1, "NOT_CANCELABLE").name,
            a.GetDebuffDataByIndex("player", 1).name, a.GetBuffDataByIndex("target", 1).name)
    end, FOREVER), "returned [Guard|player|6|true|Fixed|Curse|Foreign]")
end)

test("aura inventory: Forever caster, carry duration and restricted values", function()
    T.eq(ok(9, function(ctx)
        ctx.character({target = {name = "Helper", guid = "Unit-1"}, auras = {player = {
            {name = "Guard", source = "target", instanceID = 8, duration = 12, baseDuration = 10, refreshDuration = 13},
            {name = "Short", instanceID = 9, duration = 9, carryOverDuration = 1}}}})
        local a = C_UnitAuras
        local values = J(a.GetAuraCasterGUID("player", 8), a.GetRefreshCarryOverDuration("player", 8),
            a.GetRefreshCarryOverDuration("player", 9), a.GetAuraCasterGUID("player", 9))
        ctx.character({secrets = {auras = true}})
        return J(values, issecretvalue(a.DoesAuraHaveExpirationTime("player", 8)), issecretvalue(a.GetAuraCasterGUID("player", 8)),
            issecretvalue(a.GetRefreshCarryOverDuration("player", 8)), issecretvalue(a.GetAuraBaseDuration("player", 8)),
            issecretvalue(a.GetRefreshExtendedDuration("player", 8)))
    end, FOREVER), "returned [Unit-1|3|1|nil|true|true|true|true|true]")
end)

test("aura inventory: Forever group visibility and alerts include linked ranks and isolate copied rows", function()
    T.eq(ok(9, function(ctx)
        ctx.character({spellbook = {tabs = {{spells = {{id = 78, linkedSpellIDs = {79, 80}}}}}}})
        local a = C_UnitAuras
        local filters = CreateFromMixins(GroupBuffMixin)
        filters:OnLoad()
        local input = {{spellID = 78, visualValue = 2}}
        a.SetGroupBuffVisualAlerts(input)
        a.SetHiddenGroupBuffs({78, 79})
        input[1].visualValue = 0
        local rows = a.GetGroupBuffVisualAlerts()
        rows[1].visualValue = 0
        local before = J(table.concat(a.GetHiddenGroupBuffs(), ","), #rows, a.GetGroupBuffVisualAlerts()[1].visualValue,
            filters:IsGroupBuffHidden(79), filters:GetGroupBuffVisualAlert(80))
        filters:UnregisterHiddenGroupBuffsChangedEvent()
        a.SetHiddenGroupBuffs({})
        a.SetGroupBuffVisualAlerts({})
        return J(before, filters:IsGroupBuffHidden(79), #a.GetHiddenGroupBuffs(), filters:GetGroupBuffVisualAlert(80))
    end, FOREVER), "returned [78,79,80|3|2|true|2|true|0|nil]")
end)

test("level 9 character: auras answer UnitAura, UnitBuff, UnitDebuff and the C_UnitAuras forms with their filters", function()
    T.eq(ok(9, function(ctx)
        local frame, got = CreateFrame("Frame"), {}
        frame:RegisterEvent("UNIT_AURA")
        frame:SetScript("OnEvent", function(_, event, unit, update)
            got[#got + 1] = J(event, unit, update and update.isFullUpdate)
        end)
        ctx.character({ target = { name = "Defias Thug", level = 12, hostile = true }, auras = { player = { { name = "Power Word: Fortitude", spellId = 1243, count = 1,
            duration = 1800, expires = 1900, source = "player" }, { name = "Weakened Soul", spellId = 6788, harmful = true, dispelName = "Magic", duration = 15, expires = 20 },
            { name = "Arcane Intellect", spellId = 1459, source = "party1" } }, target = { { name = "Rend", harmful = true, spellId = 772, source = "player" } } } })
        local n1, icon, count = UnitAura("player", 1)
        local data = C_UnitAuras.GetAuraDataByIndex("player", 2, "HELPFUL")
        local byName = C_UnitAuras.GetAuraDataBySpellName("player", "Weakened Soul", "HARMFUL")
        return J(n1, count, (UnitDebuff("player", 1)), (UnitBuff("player", 2)), data.name, data.isHelpful, byName.dispelName, byName.isHarmful, UnitAura("player", 4),
            (UnitDebuff("target", 1)), UnitBuff("target", 1), #C_UnitAuras.GetUnitAuras("player", "HELPFUL|PLAYER"), C_UnitAuras.GetPlayerAuraBySpellID(1459).auraInstanceID,
            table.concat(got, ","))
    end, ERA), "returned [Power Word: Fortitude|1|Weakened Soul|Arcane Intellect|Arcane Intellect|true|Magic|true|nil|Rend|nil|1|3|UNIT_AURA|player|true,UNIT_AURA|target|true]")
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
    end, ERA), "returned [2|Arms|2|1|General|132219|0|2|false|0|false|nil|Charge|Rank 1|100|SPELL|772|true|true|false|1|1|Arms||134400|2|nil|0|true|Deflection|134400|1|2|2|5|true|2|true|false|false|nil|3|SPELLS_CHANGED,SPELLS_CHANGED]")
end)

for _, client in ipairs({ ERA, FOREVER }) do
    test("level 9 spell delivery: spellbook learns IDs and reports usability changes " .. client, function()
        T.eq(ok(9, function(ctx)
            local function book(first, second)
                ctx.character({ spellbook = { tabs = { { spells = first }, { spells = second } } } })
            end
            book({ 78 })
            local got = watch("LEARNED_SPELL_IN_SKILL_LINE", "SPELL_UPDATE_USABLE")
            book({}, { 78, { id = 100, isGuildPerkSpell = true }, 772 })
            book({ 78, { id = 100, passive = true } }, { { id = 772, noMana = true } })
            book({ 78, { id = 100, disabled = true } }, { { id = 772, noMana = true } })
            book({ 78, { id = 100, disabled = true } }, { { id = 772, disabled = true } })
            ctx.character({ known = { 2457 } })
            book({ 2457 })
            ctx.character({ spellbook = false })
            return table.concat(got, ",")
        end, client), "returned [LEARNED_SPELL_IN_SKILL_LINE|100|2|true,LEARNED_SPELL_IN_SKILL_LINE|772|2|false,SPELL_UPDATE_USABLE,SPELL_UPDATE_USABLE]")
    end)

    test("level 9 spell delivery: the shapeshift list changes independently of availability " .. client, function()
        T.eq(ok(9, function(ctx)
            local got = watch("UPDATE_SHAPESHIFT_FORMS")
            local function forms(value)
                ctx.character({ player = { name = "Test", forms = value } })
            end
            forms({ { spellID = 2457 } })
            forms({ { spellID = 2457, castable = false, active = true } })
            forms({ { spellID = 71 } })
            forms(2)
            forms(2)
            forms(false)
            forms(nil)
            return table.concat(got, ",")
        end, client), "returned [UPDATE_SHAPESHIFT_FORMS,UPDATE_SHAPESHIFT_FORMS,UPDATE_SHAPESHIFT_FORMS,UPDATE_SHAPESHIFT_FORMS]")
    end)
end

test("level 9 character: action bar slots answer type, id, texture and count", function()
    T.eq(ok(9, function(ctx)
        local got = watch("ACTIONBAR_SLOT_CHANGED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 4 } } } }, actionbars = { [1] = { type = "spell", id = 78 }, [2] = { type = "item", id = 118 }, [3] = { type = "macro", id = 1, text = "Sap" } } })
        return J(J(GetActionInfo(1)), J(GetActionInfo(2)), GetActionInfo(9), HasAction(1), HasAction(9), GetActionTexture(1), GetActionCount(2), GetActionText(3), table.concat(got, ","))
    end, ERA), "returned [spell|78|spell|item|118|nil|true|false|132282|4|Sap|ACTIONBAR_SLOT_CHANGED|1,ACTIONBAR_SLOT_CHANGED|2,ACTIONBAR_SLOT_CHANGED|3]")
end)

test("group fixture: a ready check needs authority, ignores duplicates and expires on the clock", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("READY_CHECK", "READY_CHECK_FINISHED")
            DoReadyCheck()
            ctx.character({ group = { members = { { name = "Leader", leader = true } } } })
            C_PartyInfo.DoReadyCheck()
            ctx.character({ group = { type = "raid", player = { assist = true }, readyDuration = 6, members = { { name = "Leader", leader = true } } } })
            DoReadyCheck()
            C_PartyInfo.DoReadyCheck()
            ctx.advance(2)
            local a = J(GetReadyCheckTimeLeft(), GetReadyCheckStatus("player"), GetReadyCheckStatus("raid1"), #got)
            ctx.advance(4)
            return J(a, GetReadyCheckTimeLeft(), GetReadyCheckStatus("raid1"), got[1], got[2])
        end, client), "returned [4|ready|waiting|1|0|notready|READY_CHECK|Tester|6|READY_CHECK_FINISHED|false]")
    end
end)

test("group fixture: incoming checks accept one answer and cancel the old timeout", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("READY_CHECK_CONFIRM", "READY_CHECK_FINISHED")
            ctx.character({ group = { members = { { name = "Lead", leader = true } }, readyInitiator = "Lead", readyDuration = 3 } })
            C_PartyInfo.ConfirmReadyCheck(false)
            C_PartyInfo.ConfirmReadyCheck(true)
            ctx.advance(4)
            return J(GetReadyCheckStatus("player"), GetReadyCheckStatus("party1"), table.concat(got, ","))
        end, client), "returned [notready|ready|READY_CHECK_CONFIRM|player|false,READY_CHECK_FINISHED|false]")
    end
end)

test("group fixture: declining or accepting consumes the invitation once", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local events = watch("PARTY_INVITE_REQUEST", "GROUP_ROSTER_UPDATE")
            ctx.character({ invitation = { name = "A", guid = "Player-1-1" } })
            DeclineGroup()
            AcceptGroup()
            local a = IsInGroup()
            ctx.character({ invitation = { name = "B", guid = "Player-1-2" } })
            AcceptGroup()
            AcceptGroup()
            return J(a, GetNumGroupMembers(), UnitName("party1"), UnitIsGroupLeader("party1"), UnitGUID("party1"), #events, events[3])
        end, client), "returned [false|2|B|true|Player-1-2|3|GROUP_ROSTER_UPDATE]")
    end
    T.eq(ok(9, function(ctx)
        C_PartyInfo.RequestInviteFromUnit("Group", true, false, true)
        local r = ctx.character().inviteRequest
        ctx.character({ group = { type = "raid", members = { { name = "A" } }, raidMarkers = { [1] = true, [2] = true } } })
        ClearRaidMarker(2)
        local a = J(r.name, r.tank, r.healer, r.dps, IsRaidMarkerActive(1), IsRaidMarkerActive(2))
        ClearRaidMarker()
        return J(a, IsRaidMarkerActive(1))
    end, FOREVER), "returned [Group|true|false|true|true|false|false]")
end)

test("group fixture: world marker actions refresh only changed active markers", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local events = {}
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("RAID_TARGET_UPDATE")
            listener:SetScript("OnEvent", function()
                events[#events + 1] = J(IsRaidMarkerActive(1), IsRaidMarkerActive(2), IsRaidMarkerActive(8))
            end)
            PlaceRaidMarker(1)
            ctx.character({ group = { type = "raid", members = { { name = "Leader", leader = true } } } })
            PlaceRaidMarker(1)
            local blocked = IsRaidMarkerActive(1)
            ctx.character({ group = { type = "raid", player = { assist = true }, members = { { name = "Leader", leader = true } } } })
            PlaceRaidMarker(0)
            PlaceRaidMarker(9)
            PlaceRaidMarker(2.5)
            PlaceRaidMarker(1, "player")
            PlaceRaidMarker(8)
            PlaceRaidMarker(8)
            ClearRaidMarker(2)
            ClearRaidMarker(1)
            ClearRaidMarker()
            ClearRaidMarker()
            return J(blocked, IsRaidMarkerActive(0), IsRaidMarkerActive(9), IsRaidMarkerActive(2.5), table.concat(events, ","))
        end, client), "returned [false|false|false|false|true|false|false,true|false|true,false|false|true,false|false|false]"
        )
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("availability inventory: " .. toc .. " permissions are independent of stored gear and guild membership", function()
        T.eq(ok(9, function(ctx)
            local e, g = C_EquipmentSet, C_GuildBank
            local idle = J(e.CanUseEquipmentSets(), g.IsGuildBankEnabled(), IsInGuild())
            ctx.character({ guild = { name = "Guild", bank = { money = 4, canRepair = true, tabs = {
                { name = "Goods", slots = { 2589 } }
            } } } })
            ctx.state({ flags = { canUseEquipmentSets = false, guildBankEnabled = false },
                equipmentSets = { { id = 5, name = "Raid" } } })
            e.PickupEquipmentSet(5)
            local hidden = J(g.IsGuildBankEnabled(), GetNumGuildBankTabs(), GetGuildBankMoney(), CanGuildBankRepair(),
                e.GetNumEquipmentSets(), e.CanUseEquipmentSets(), e.UseEquipmentSet(5), GetCursorInfo() == nil)
            local events = watch("GUILDBANKBAGSLOTS_CHANGED")
            QueryGuildBankTab(1)
            ctx.advance(0)
            local blocked = #events
            ctx.state({ flags = { canUseEquipmentSets = true, guildBankEnabled = true } })
            QueryGuildBankTab(1)
            ctx.advance(0)
            return J(idle, hidden, blocked, g.IsGuildBankEnabled(), GetNumGuildBankTabs(), GetGuildBankMoney(), CanGuildBankRepair(),
                e.CanUseEquipmentSets(), e.UseEquipmentSet(5), #events)
        end, toc), "returned [true|" .. tostring(toc == FOREVER) .. "|false|false|0|0|false|1|false|false|true|0|true|1|4|true|true|true|1]")
    end)

    test("availability inventory: " .. toc .. " shared lock difficulties and encounter expiry use saved rows", function()
        T.eq(ok(9, function(ctx)
            local r = C_RaidLocks
            ctx.character({ lockouts = { redirects = { [50] = { [3] = 4 } }, instances = {
                { name = "Other", mapID = 56, difficultyID = 4, reset = 10, encounters = { { id = 12, killed = true } } },
                { name = "Tower", mapID = 50, difficultyID = 3, reset = 2, encounters = { { id = 11, killed = true }, { id = 12 } } }
            } } })
            local a = J(r.GetRedirectedDifficultyID(50, 3), r.GetRedirectedDifficultyID(56, 3),
                r.IsEncounterComplete(50, 11), r.IsEncounterComplete(50, 11, 4), r.IsEncounterComplete(50, 11, 6),
                r.IsEncounterComplete(50, 12, 4), r.IsEncounterComplete(56, 12, 4))
            SetSavedInstanceExtend(2, true)
            ctx.advance(3)
            return J(a, r.IsRaidLockExtendFeatureEnabled(), GetNumSavedInstances(), r.IsEncounterComplete(50, 11))
        end, toc), "returned [4|3|true|true|false|false|true|false|1|false]")
    end)

    test("availability inventory: " .. toc .. " extension respects disabled saves and keeps completed encounters", function()
        T.eq(ok(9, function(ctx)
            local r = C_RaidLocks
            ctx.character({ lockouts = { extendEnabled = true, instances = {
                { mapID = 10, reset = 1, extendDisabled = true },
                { mapID = 20, reset = 1, encounters = { {id = 7, killed = true} } }
            } } })
            SetSavedInstanceExtend(1, true)
            SetSavedInstanceExtend(2, true)
            ctx.advance(2)
            local a = J(r.IsRaidLockExtendFeatureEnabled(), r.IsRaidLockExtendFeatureSupported and r.IsRaidLockExtendFeatureSupported(),
                GetNumSavedInstances(), (select(6, GetSavedInstanceInfo(1))), r.IsEncounterComplete(20, 7))
            SetSavedInstanceExtend(1, false)
            local left = GetNumSavedInstances()
            ctx.character({ lockouts = { extendEnabled = true, extendSupported = false } })
            return J(a, r.IsRaidLockExtendFeatureEnabled(), left)
        end, toc), "returned [true|" .. (toc == ERA and "nil" or "true") .. "|1|true|true|false|0]")
    end)
end

test("group fixture: saved instances and bosses report progress, reset time and refresh", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ lockouts = { instances = { { name = "Tower", instanceID = 8, reset = 10, difficultyID = 4, locked = true,
                isRaid = true, maxPlayers = 10, difficultyName = "Normal", mapID = 20, link = "raid", encounters = {
                    { name = "One", id = 22, killed = true }, { name = "Two", id = 23 } } } },
                bosses = { { name = "Wolf", id = 9, reset = 5 } } } })
            local got = watch("UPDATE_INSTANCE_INFO")
            RequestRaidInfo()
            ctx.advance(2)
            local a = J(GetNumSavedInstances(), J(GetSavedInstanceInfo(1)), J(GetSavedInstanceEncounterInfo(1, 2)), GetSavedInstanceChatLink(1),
                GetNumSavedWorldBosses(), J(GetSavedWorldBossInfo(1)), got[1])
            ctx.advance(4)
            local b = J(GetNumSavedWorldBosses(), GetNumSavedInstances())
            ctx.advance(5)
            return J(a, b, GetNumSavedInstances(), GetSavedInstanceInfo(1) == nil)
        end, client), "returned [1|Tower|8|8|4|true|false|0|true|10|Normal|2|1|false|20|Two|23|false|raid|1|Wolf|9|3|UPDATE_INSTANCE_INFO|0|1|0|true]")
    end
end)

for _,toc in ipairs({ERA,FOREVER}) do
    test("raid difficulty: "..toc.." idle and exact client data precede size fallback",function()
        withRealData()
        T.eq(ok(9,function()
            local _,kind,heroic,_,_,_,toggle,_,_,size=GetDifficultyInfo(6)
            return J(select("#",GetLegacyRaidDifficultyID()),GetLegacyRaidDifficultyID() or "empty",
                select(10,GetDifficultyInfo(1))==5,kind,heroic,toggle,size,GetDifficultyInfo(9999)==nil)
        end,toc),toc==ERA and "returned [1|empty|true|raid|true|4|25|true]" or "returned [1|0|true|raid|true|4|25|true]")
    end)
    test("raid difficulty: "..toc.." legacy selections stay separate and follow leader permissions",function()
        T.eq(ok(9,function(ctx)
            local events=watch("PLAYER_DIFFICULTY_CHANGED")
            SetRaidDifficultyID(15)
            SetLegacyRaidDifficultyID(6)
            SetLegacyRaidDifficultyID(6)
            SetLegacyRaidDifficultyID(14)
            local initial=J(GetRaidDifficultyID(),GetLegacyRaidDifficultyID(),#events,
                IsLegacyDifficulty(3),IsLegacyDifficulty(6),IsLegacyDifficulty(15))
            ctx.character({group={members={{name="Lead",leader=true}}}})
            SetLegacyRaidDifficultyID(3,true)
            return J(initial,GetLegacyRaidDifficultyID(),#events,CanChangePlayerDifficulty())
        end,toc),"returned [15|6|2|true|true|false|6|2|false|true]")
    end)
    test("raid difficulty: "..toc.." dynamic map limits and cooldown gate slot changes",function()
        T.eq(ok(9,function(ctx)
            ctx.character({instance={instanceID=80,type="raid",difficultyID=5,isDynamic=true,
                difficulties={5,6},difficultyCooldownUntil=GetTime()+2}})
            local events=watch("PLAYER_DIFFICULTY_CHANGED")
            SetLegacyRaidDifficultyID(6,true)
            local before=J(CanMapChangeDifficulty(),CanMapChangeDifficulty(80),CanMapChangeDifficulty(81),
                GetLegacyRaidDifficultyID(),#events,CanChangePlayerDifficulty())
            ctx.advance(2)
            SetLegacyRaidDifficultyID(4)
            SetLegacyRaidDifficultyID(6)
            local after=J(GetLegacyRaidDifficultyID(),select(3,GetInstanceInfo())==6,#events,CanChangePlayerDifficulty())
            ctx.character({instance={type="raid",difficultyID=3}})
            SetLegacyRaidDifficultyID(4)
            return J(before,after,GetLegacyRaidDifficultyID(),CanMapChangeDifficulty(),#events)
        end,toc),"returned [true|true|false|5|0|false|false|6|true|1|true|true|3|false|1]")
    end)
end

test("raid difficulty: invalid cooldown deadlines fail before state replacement",function()
    charError({instance={difficultyCooldownUntil=-1}},"instance.difficultyCooldownUntil")
end)

test("group fixture: difficulty selection respects nonleaders and active instances", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYER_DIFFICULTY_CHANGED")
            SetDungeonDifficultyID(2)
            SetDungeonDifficultyID(2)
            SetRaidDifficultyID(4)
            ctx.character({ group = { members = { { name = "Lead", leader = true } } } })
            SetDungeonDifficultyID(1)
            local a = J(GetDungeonDifficultyID(), GetRaidDifficultyID(), #got)
            ctx.character({ instance = { type = "raid", difficultyID = 5, instanceID = 80, journalID = 25, difficulties = { 4, 5 } } })
            EJ_SelectInstance(25)
            EJ_SetDifficulty(4)
            return J(a, GetRaidDifficultyID(), EJ_GetDifficulty(), EJ_GetInstanceForMap(80), EJ_IsValidInstanceDifficulty(5), EJ_IsValidInstanceDifficulty(7))
        end, client), "returned [2|4|2|5|4|25|true|false]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("party controls: " .. toc .. " offline members respect category and roster replacement", function()
        T.eq(ok(9, function(ctx)
            local solo = GroupHasOfflineMember()
            ctx.character({ group = { category = LE_PARTY_CATEGORY_INSTANCE,
                members = { { name = "June" }, { name = "Troy", connected = false } } } })
            local party = J(GroupHasOfflineMember(), GroupHasOfflineMember(LE_PARTY_CATEGORY_HOME),
                GroupHasOfflineMember(LE_PARTY_CATEGORY_INSTANCE), UnitIsConnected("party2"))
            ctx.character({ group = { type = "raid", members = { { name = "June" } } } })
            return J(solo, party, GroupHasOfflineMember())
        end, toc), "returned [false|true|false|true|false|false]")
    end)
    test("party controls: " .. toc .. " master loot follows raid ownership and method changes", function()
        T.eq(ok(9, function(ctx)
            local a, m = C_PartyInfo, Enum.LootMethod
            local function flags()
                local _, _, raid = a.GetLootMethod()
                return J(IsMasterLooter(), raid, (select(11, GetRaidRosterInfo(1))), (select(11, GetRaidRosterInfo(2))))
            end
            local solo = IsMasterLooter()
            ctx.character({ group = { type = "raid", members = { { name = "June", masterLooter = true } } } })
            local legacy = (select(11, GetRaidRosterInfo(2)))
            a.SetLootMethod(m.Masterlooter, "player")
            local mine = flags()
            a.SetLootMethod(m.Masterlooter, "June")
            local other = flags()
            a.SetLootMethod(m.Group)
            local cleared = flags()
            a.SetLootMethod(m.Masterlooter, "player")
            a.PromoteToLeader("June")
            return J(solo, legacy, mine, other, cleared, flags())
        end, toc), "returned [false|true|true|1|true|false|false|2|false|true|false|nil|false|false|true|2|false|true]")
    end)
    test("party controls: " .. toc .. " group loot honors available methods and transfer of authority", function()
        T.eq(ok(9, function(ctx)
            local a, m = C_PartyInfo, Enum.LootMethod
            ctx.character({ group = { lootMethod = "Personal", lootMethods = { m.Group, m.Masterlooter, m.Personal },
                members = { { name = "June", level = 3 }, { name = "Troy", level = 7 } } } })
            local methods = a.GetAvailableLootMethods()
            methods[1] = 0
            local before = J(a.GetLootMethod(), a.GetMinLevel(), a.IsLootMethodAvailable(m.Group), a.IsLootMethodAvailable(m.Roundrobin))
            a.SetLootMethod(m.Masterlooter, "Unknown")
            local invalid = a.GetLootMethod()
            a.SetLootMethod(m.Masterlooter, "June")
            a.PromoteToLeader("Troy")
            a.SetLootMethod(m.Group)
            return J(before, invalid, UnitIsGroupLeader("player"), UnitIsGroupLeader("party2"), a.GetLootMethod())
        end, toc), "returned [5|3|true|false|5|false|true|2|1|nil]")
    end)
    test("party controls: " .. toc .. " raid assignments and role counts follow group records", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ group = { type = "raid", player = { role = "HEALER" }, crossFaction = true,
                members = { { name = "Lee", role = "TANK" }, { name = "Sam" } } } })
            local a, counts = C_PartyInfo, GetGroupMemberCounts()
            SetPartyAssignment("MAINTANK", "Lee", true)
            SetPartyAssignment("MAINASSIST", "raid3")
            local was = J(GetPartyAssignment("MAINTANK", "raid2"), GetPartyAssignment("MAINASSIST", "raid3"),
                a.IsCrossFactionParty(1), a.IsCrossFactionParty(2), counts.HEALER, counts.TANK, counts.NOROLE)
            ClearPartyAssignment("MAINASSIST", "Sam", true)
            a.ConfirmLeaveParty(2)
            local after = J(GetPartyAssignment("MAINASSIST", "raid3"), IsInRaid())
            a.ConfirmLeaveParty(1)
            return J(was, after, IsInGroup())
        end, toc), "returned [true|true|true|false|1|1|1|false|true|false]")
    end)
    test("party controls: " .. toc .. " home membership, channel types and referral aliases", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ group = { members = { { name = "Someone" } }, confirmations = {
                { id = 9, name = "A", guid = "G", referredByGuid = "B", referredByName = "Guest", relationType = 2 } } } })
            local c = Enum.ChatChannelType
            local referral = C_PartyInfo.GetInviteReferralInfo or GetInviteReferralInfo
            local id, name = referral("G")
            local result = GetHomePartyInfo({ "stale", "stale" })
            return J(UnitInAnyGroup("party1"), id, name, #result, result[1],
                GetChannelTypeFromPartyCategory(1) == c.PrivateParty, GetPartyCategoryFromChannelType(c.PublicParty))
        end, toc), "returned [true|B|Guest|1|Someone|true|2]")
    end)
    test("party controls: " .. toc .. " pending confirmations retain identity until answered", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ group = { members = { { name = "Pat" } }, confirmations = {
                { id = 22, name = "Guest", guid = "G", confirmationType = 1, invalidQueues = { { queueID = 3 } } },
                { id = 25, name = "Wait", guid = "W" } } } })
            local id = GetNextPendingInviteConfirmation()
            local _, name, guid = GetInviteConfirmationInfo(id)
            local a = C_PartyInfo.GetInviteConfirmationInvalidQueues(guid)
            a[1].queueID = 19
            local before = J(id, name, guid, C_PartyInfo.GetInviteConfirmationInvalidQueues(guid)[1].queueID)
            RespondToInviteConfirmation(id, false)
            RespondToInviteConfirmation(id, true)
            return J(before, GetNextPendingInviteConfirmation(), GetInviteConfirmationInfo(id) == nil, GetNumGroupMembers())
        end, toc), "returned [22|Guest|G|3|25|true|2]")
    end)
end

test("party controls: Forever instance vote records no once and expires with a cooldown", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.character({ group = { members = { { name = "A" }, { name = "B" } },
            abandonVote = { duration = 4, cooldown = 10, votesRequired = 2, ownerWeight = 2 } } })
        local first = p.CanStartInstanceAbandonVote()
        p.StartInstanceAbandonVote()
        p.SetInstanceAbandonVoteResponse(false)
        p.SetInstanceAbandonVoteResponse(true)
        ctx.advance(1)
        local voted = J(p.CanStartInstanceAbandonVote(), p.GetInstanceAbandonVoteResponse(), p.GetNumInstanceAbandonGroupVoteResponses(),
            J(p.GetInstanceAbandonVoteTime()), p.GetInstanceAbandonVoteRequirements())
        ctx.advance(3)
        local expired = J(p.GetInstanceAbandonVoteResponse() == nil, p.GetInstanceAbandonVoteCooldownTime())
        ctx.advance(10)
        return J(first, voted, expired, p.CanStartInstanceAbandonVote())
    end, FOREVER), "returned [true|false|false|1|4|3|2|2|true|10|10|true]")
end)

test("party controls: Forever weighted vote, stale timeout and challenge ownership", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.state({ challengeMode = true })
        ctx.character({ group = { members = { { name = "A" } }, keystoneOwner = true,
            abandonVote = { duration = 5, votesRequired = 2, ownerWeight = 2, shutdown = 3 } } })
        p.StartInstanceAbandonVote()
        p.SetInstanceAbandonVoteResponse(true)
        local a = J(p.IsChallengeModeActive(), p.IsChallengeModeKeystoneOwner(), p.ChallengeModeRestrictionsActive(), p.GetInstanceAbandonShutdownTime())
        ctx.character({ group = { members = { { name = "B" } }, abandonVote = { duration = 12, votesRequired = 2 } } })
        p.StartInstanceAbandonVote()
        ctx.advance(6)
        return J(a, p.IsChallengeModeKeystoneOwner(), p.GetInstanceAbandonVoteTime())
    end, FOREVER), "returned [true|true|true|3|3|false|12|6]")
end)

test("party controls: Forever confirmation routes and item levels preserve groups", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.character({ group = { player = { itemLevel = 20 }, members = { { name = "A", itemLevel = 15 } } } })
        p.ConfirmInviteUnit("B")
        p.ConfirmRequestInviteFromUnit("C", true, false, false)
        local a = J(p.CanInvite(), ctx.state().invites[1], p.GetMinItemLevel())
        p.ConfirmConvertToRaid()
        p.PromoteToLeader("A")
        return J(a, IsInRaid(), p.CanInvite(), UnitIsGroupLeader("raid1"))
    end, FOREVER), "returned [true|B|15|A|true|false|true]")
end)

test("party state: GUID queries use the active category, aliases and roster capacity", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local p, id = C_PartyInfo, "Player-1-00000001"
            local idle = J(p.IsPartyFull(), p.IsGUIDInGroup(UnitGUID("player")), C_PlayerInfo.GUIDIsPlayer(id), C_PlayerInfo.GUIDIsPlayer("Creature-0-1"))
            ctx.character({ group = { lfg = true, members = { { name = "A", class = "MAGE", guid = id, otherParty = true },
                { name = "B" }, { name = "C" }, { name = "D" } } }, target = { guid = id, name = "A" } })
            local g = J(IsPartyLFG(), p.IsPartyWalkIn(), p.IsPartyFull(), p.IsPartyFull(LE_PARTY_CATEGORY_HOME),
                IsGUIDInGroup(id), p.IsGUIDInGroup(id, LE_PARTY_CATEGORY_INSTANCE), p.IsGUIDInGroup("Player-2-2"),
                UnitInParty("target"), UnitInOtherParty("party1"), UnitLeadsAnyGroup("player"), J(UnitClassFromGUID(id)))
            ctx.character({ group = false, target = false })
            return J(idle, g, p.IsGUIDInGroup(id), UnitClassFromGUID(id) == nil)
        end, client), "returned [false|false|true|false|true|false|true|false|true|true|false|true|true|true|Mage|MAGE|8|false|true]")
    end
end)

test("party state: raid permissions, subgroup moves and removal update the roster", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ group = { type = "raid", members = { { name = "A" }, { name = "B", subgroup = 2 } } } })
        local got = watch("GROUP_ROSTER_UPDATE")
        local a = J(UnitInSubgroup("raid2"), UnitInSubgroup("raid3"), UnitIsRaidOfficer("raid2"))
        PromoteToAssistant("A")
        SwapRaidSubgroup(2, 3)
        local b = J(UnitIsRaidOfficer("raid2"), UnitInSubgroup("raid3"), select(3, GetRaidRosterInfo(2)) == 2)
        DemoteAssistant("A")
        SetRaidSubgroup(2, 1)
        local c = J(UnitIsRaidOfficer("raid2"), GetNumSubgroupMembers())
        SetEveryoneIsAssistant(true)
        local d = J(IsEveryoneAssistant(), UnitIsGroupAssistant("raid3"))
        C_PartyInfo.UninviteUnit("A")
        return J(a, b, c, d, UnitName("raid2"), GetNumGroupMembers(), #got)
    end, ERA), "returned [true|false|false|true|true|true|false|2|true|true|B|2|6]")
end)

test("party state: conversion, pings and leaving require the correct party and authority", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.character({ group = { members = { { name = "A", leader = true } } } })
        p.ConvertToRaid()
        p.UninviteUnit("A")
        p.SetRestrictPings(Enum.RestrictPingsTo.Lead)
        local a = J(IsInRaid(), GetNumGroupMembers(), p.GetRestrictPings(), p.AllowedToDoPartyConversion(true))
        ctx.character({ group = { members = { { name = "B", role = "HEALER" } } }, pet = { name = "Pet" } })
        local b = J(p.AllowedToDoPartyConversion(true), UnitGroupRolesAssignedEnum("party1") == Enum.LFGRole.Healer,
            UnitIsPlayerControlledOrGroupMember("party1"), UnitIsPlayerControlledOrGroupMember("target"), UnitOwnerGUID("pet") == UnitGUID("player"))
        p.ConvertToRaid()
        p.SetRestrictPings(Enum.RestrictPingsTo.Lead)
        local c = J(IsInRaid(), UnitName("raid2"), p.GetRestrictPings(), p.AllowedToDoPartyConversion(false))
        p.ConvertToParty()
        p.LeaveParty(LE_PARTY_CATEGORY_INSTANCE)
        local d = J(IsInRaid(), (UnitName("party1")))
        p.LeaveParty()
        return J(a, b, c, d, IsInGroup())
    end, FOREVER), "returned [false|2|0|false|true|true|true|false|true|true|B|1|true|false|B|false]")
end)

test("party state: instance groups limit conversion, raid size limits conversion back", function()
    T.eq(ok(9, function(ctx)
        local p = C_PartyInfo
        ctx.character({ group = { walkIn = true, members = { { name = "A" } } }, instance = { type = "scenario" } })
        local a = J(IsInScenarioGroup(), p.IsPartyWalkIn(), p.AllowedToDoPartyConversion(true))
        local members = {}
        for i = 1, 39 do members[i] = { name = "P" .. i } end
        ctx.character({ group = { type = "raid", members = members }, instance = false })
        p.ConvertToParty()
        return J(a, p.IsPartyFull(), IsInRaid(), IsInScenarioGroup(), p.AllowedToDoPartyConversion(false))
    end, FOREVER), "returned [true|true|false|true|true|false|false]")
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

test("party events: availability edges follow the same member through roster changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local a, b = { name = "A" }, { name = "B", guid = "Player-1-2" }
            ctx.character({ group = { members = { a, b } } })
            local got = watch("PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE")
            a.connected, b.connected = false, false
            ctx.character({ group = { members = { b, a } } })
            ctx.character({ group = { members = { b, a } } })
            b.connected = true
            ctx.character({ group = { type = "raid", members = { b, a } } })
            b.dead = true
            ctx.character({ group = { type = "raid", members = { b, a } } })
            b.dead, b.ghost = nil, true
            ctx.character({ group = { type = "raid", members = { b, a } } })
            b.ghost = nil
            ctx.character({ group = { type = "raid", members = { b, a } } })
            ctx.character({ group = { members = { { name = "A", guid = "Player-1-3" } } } })
            ctx.character({ group = false })
            return table.concat(got, ",")
        end, client), "returned [PARTY_MEMBER_DISABLE|party1,PARTY_MEMBER_DISABLE|party2,PARTY_MEMBER_ENABLE|raid2,PARTY_MEMBER_DISABLE|raid2,PARTY_MEMBER_ENABLE|raid2]")
    end
end)

test("party events: leader follows identity through fixture and promotion", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local a, b = { name = "A" }, { name = "B" }
            ctx.character({ group = { members = { a, b } } })
            local got = watch("PARTY_LEADER_CHANGED")
            a.leader = true
            ctx.character({ group = { members = { a, b } } })
            assert(UnitIsGroupLeader("party1") and #got == 1, "fixture promotion")
            ctx.character({ group = { members = { b, a } } })
            assert(UnitIsGroupLeader("party2") and #got == 1, "same leader after reorder")
            ctx.character({ group = { members = { b } } })
            assert(UnitIsGroupLeader("player") and #got == 2, "leader left the roster")
            C_PartyInfo.PromoteToLeader("B")
            C_PartyInfo.PromoteToLeader("B")
            return table.concat(got, ",")
        end, client), "returned [PARTY_LEADER_CHANGED,PARTY_LEADER_CHANGED,PARTY_LEADER_CHANGED]")
    end
end)

test("raid roster index: tokens round trip through the roster and role assignment sorting", function()
    for _,toc in ipairs({ERA,FOREVER}) do
        T.eq(ok(9,function(ctx)
            ctx.character({group={type="raid",members={{name="Zen",role="DAMAGER"},{name="Ada",role="HEALER"}}}})
            for i=1,3 do
                local token="raid"..i
                assert(UnitInRaid(token)==i and GetRaidRosterInfo(UnitInRaid(token))==UnitName(token),"raid index")
            end
            assert(UnitInRaid("player")==1 and UnitInRaid("raid4")==nil)
            assert(CRFSort_Role("raid3","raid2"))
            SetPartyAssignment("MAINTANK","Zen",true)
            assert(select(10,GetRaidRosterInfo(2))=="MAINTANK","assigned role")
            assert(CRFSort_Role("raid2","raid3"))
            ClearPartyAssignment("MAINTANK","Zen",true)
            return CRFSort_Role("raid3","raid2")
        end,toc),"returned [true]")
    end
end)

test("level 9 character: a raid answers GetRaidRosterInfo, raid tokens and ranks", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ group = { type = "raid", player = { subgroup = 2 }, members = { { name = "Lead", class = "WARRIOR", leader = true, subgroup = 1 },
            { name = "Asst", class = "PALADIN", assist = true, subgroup = 1, dead = true }, { name = "Zed", class = "ROGUE", subgroup = 2, connected = false } } } })
        return J(IsInRaid(), GetNumGroupMembers(), GetNumSubgroupMembers(), J(GetRaidRosterInfo(1)), J(GetRaidRosterInfo(2)), J(GetRaidRosterInfo(4)), GetRaidRosterInfo(5),
            UnitName("raid1"), UnitInRaid("player"), UnitInRaid("raid3"), UnitIsGroupLeader("raid1"), UnitIsGroupAssistant("raid2"), UnitIsUnit("raid4", "player"), UnitIsDeadOrGhost("raid2"),
            UnitIsConnected("raid3"), UnitName("party1"))
    end, ERA), "returned [true|4|1|Lead|2|1|60|Warrior|WARRIOR|Stormwind City|true|false|nil|false|nil|Tester|0|2|60|Warrior|WARRIOR|Stormwind City|true|false|nil|false|nil|Zed|0|2|60|Rogue|ROGUE|Stormwind City|false|false|nil|false|nil|nil|Lead|2|3|true|false|false|false|true|nil]")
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
    end, ERA), "returned [12345|false|2|Normal|1|true|party|Deadmines|party|1|Normal|5|0|false|36|5|nil|false|7.5|5|3|40|200|10|33|false|UNIT_HEALTH|player,PLAYER_MONEY]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("reputation inventory: " .. toc .. " paragon preloads its quest only once", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ reputation = { factions = { { id = 71, accountWide = true, paragon = { rewardQuestID = 93 } } } },
                quests = { { id = 93, title = "Gift", rewardData = false } } })
            local r = C_Reputation
            local got = toc == FOREVER and watch("QUEST_DATA_LOAD_RESULT") or {}
            r.RequestFactionParagonPreloadRewardData(0)
            r.RequestFactionParagonPreloadRewardData(71)
            r.RequestFactionParagonPreloadRewardData(71)
            local pending = HaveQuestRewardData(93)
            ctx.advance(0)
            return J(r.IsAccountWideReputation(71), r.IsAccountWideReputation(72), pending, HaveQuestRewardData(93), #got, got[1])
        end, toc), toc == ERA and "returned [true|false|false|true|0|nil]" or "returned [true|false|false|true|1|QUEST_DATA_LOAD_RESULT|93|true]")
    end)
end

test("reputation inventory: Forever row filters keep selection and watching by identity", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { guildRepExpirationTime = 555, factions = {
            {id = 51, legacy = true}, {id = 52, accountWide = true, canSetInactive = true, canToggleAtWar = true}, {id = 53} } } })
        local r = C_Reputation
        r.SetSelectedFaction(2)
        r.SetWatchedFactionByID(52)
        local events = watch("UPDATE_FACTION")
        local first = J(r.AreLegacyReputationsShown(), r.GetNumFactions(), r.IsFactionActive(2))
        r.SetLegacyReputationsShown(false)
        r.SetLegacyReputationsShown(false)
        r.ToggleFactionAtWar(2)
        r.ToggleFactionAtWar(1)
        r.SetFactionActive(1, false)
        local inactive = J(r.GetSelectedFaction(), r.IsFactionActive(2), r.GetWatchedFactionData().atWarWith, r.GetFactionDataByID(53).atWarWith)
        r.SetReputationSortType(Enum.ReputationSortType.Account)
        local account = J(r.GetReputationSortType(), r.GetNumFactions(), r.GetSelectedFaction())
        r.SetReputationSortType(Enum.ReputationSortType.Character)
        return J(first, inactive, account, r.GetNumFactions(), r.GetSelectedFaction(), r.GetWatchedFactionData().factionID,
            r.GetGuildRepExpirationTime(), #events)
    end, FOREVER), "returned [true|3|true|2|false|true|false|1|1|1|1|0|52|555|5]")
end)

test("reputation inventory: Forever renown tracks return copies and filter by expansion", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { renownNPCFactionID = 20, factions = {
            { id = 10, major = { expansionID = 8, hiddenFromExpansionPage = true } },
            { id = 20, major = { expansionID = 9, renownLevel = 2, maxLevel = 3, weekNumber = 5,
                currentWeekProgressiveMaxLevel = 2, previousWeekProgressiveMaxLevel = 1,
                renownLevelThreshold = 100, renownReputationEarned = 18, displayAsJourney = true, useJourneyRewardTrack = true,
                levels = { {}, { isMilestone = true }, { isCapstone = true } }, totalReputation = {0, 100, 350},
                rewards = { [2] = { {renownRewardID = 222} } } } }, {id = 30} } } })
        local m = C_MajorFactions
        local a = J(table.concat(m.GetMajorFactionIDs(), ","), m.GetMajorFactionIDs(9)[1], m.GetRenownNPCFactionID(),
            m.IsMajorFactionHiddenFromExpansionPage(10), m.ShouldDisplayMajorFactionAsJourney(20), m.ShouldUseJourneyRewardTrack(20))
        local levels = m.GetRenownLevels(20)
        local b = J(#levels, levels[2].factionID, levels[2].level, levels[2].locked, levels[2].isMilestone, levels[3].locked)
        levels[2].level = 999
        m.GetRenownRewardsForLevel(20, 2)[1].renownRewardID = 0
        local c = J(m.GetRenownLevels(20)[2].level, m.GetRenownRewardsForLevel(20, 2)[1].renownRewardID,
            m.GetTotalReputationForRenownLevel(20, 3), m.GetMajorFactionRenownInfo(20).renownReputationEarned,
            m.GetMajorFactionProgressionInfo(20).weekNumber, m.IsWeeklyRenownCapped(20), m.HasMaximumRenown(20))
        return J(a, b, c, #m.GetRenownLevels(30), m.GetMajorFactionProgressionInfo(30) == nil)
    end, FOREVER), "returned [10,20|20|20|true|true|true|3|20|2|false|true|true|2|222|350|18|5|true|false|0|true]")
end)

test("reputation inventory: Forever publishes major faction unlocks and renown changes by ID", function()
    T.eq(ok(9, function(ctx)
        local function update(first, second)
            ctx.character({ reputation = { factions = { first, second } } })
        end
        local function faction(id, unlocked, level, earned)
            return { id = id, major = { isUnlocked = unlocked, renownLevel = level, renownReputationEarned = earned } }
        end
        local events = watch("MAJOR_FACTION_UNLOCKED", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
        local locked, unlocked = faction(11, false, 0), faction(22, true, 3)
        update(locked, unlocked)
        update(unlocked, locked)
        update(faction(22, true, 3, 50), locked)
        local before = #events
        update(faction(11, true, 1), unlocked)
        update(faction(11, true, 1), faction(22, true, 4))
        update(faction(11, true, 1), faction(22, true, 4))
        return J(before, #events, events[1], events[2])
    end, FOREVER), "returned [0|2|MAJOR_FACTION_UNLOCKED|11|MAJOR_FACTION_RENOWN_LEVEL_CHANGED|22|4|3]")
end)

test("reputation inventory: Era legacy actions update visible rows and faction state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { factions = {
            { name = "First", header = true }, { name = "A", id = 72, canToggleAtWar = true },
            { name = "Second", header = true }, { name = "B", id = 73 },
        } } })
        SetSelectedFaction(2)
        SetWatchedFactionIndex(2)
        local events = watch("UPDATE_FACTION")
        CollapseAllFactionHeaders()
        CollapseAllFactionHeaders()
        local collapsed = J(GetNumFactions(), GetSelectedFaction(), C_Reputation.GetWatchedFactionData().factionID)
        ExpandAllFactionHeaders()
        ExpandAllFactionHeaders()
        FactionToggleAtWar(4)
        FactionToggleAtWar(2)
        local war = J((select(7, GetFactionInfo(2))), (select(7, GetFactionInfo(4))))
        SetFactionInactive(1)
        SetFactionInactive(2)
        SetFactionInactive(4)
        local inactive = J(GetSelectedFaction(), IsFactionInactive(4), (GetFactionInfo(4)))
        SetFactionActive(99)
        SetFactionActive(4)
        SetFactionActive(2)
        return J(collapsed, war, inactive, GetSelectedFaction(), IsFactionInactive(2), #events, events[1])
    end, ERA), "returned [2|0|72|true|false|4|true|A|2|false|5|UPDATE_FACTION]")
end)

test("progression batch: selection, watch and ID survive visible row changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ reputation = { factions = { { name = "First", header = true }, { id = 72, name = "A" },
                { name = "Second", header = true }, { id = 73, name = "B" } } } })
            local r = C_Reputation
            local selectRow = r.SetSelectedFaction or SetSelectedFaction
            local selected = r.GetSelectedFaction or GetSelectedFaction
            local watchRow = r.SetWatchedFactionByIndex or SetWatchedFactionIndex
            local collapse = r.CollapseFactionHeader or CollapseFactionHeader
            local expand = r.ExpandFactionHeader or ExpandFactionHeader
            local count = r.GetNumFactions or GetNumFactions
            selectRow(4); watchRow(4); collapse(1)
            local a = J(count(), selected(), r.GetWatchedFactionData().factionID)
            collapse(2)
            local b = J(count(), selected(), r.GetWatchedFactionData().name)
            expand(1)
            if r.ExpandAllFactionHeaders then r.ExpandAllFactionHeaders() else expand(3) end
            if r.SetWatchedFactionByID then r.SetWatchedFactionByID(72) else watchRow(2) end
            local c = J(count(), selected(), r.GetWatchedFactionData().name)
            watchRow(0)
            return J(a, b, c, r.GetWatchedFactionData() == nil)
        end, client), "returned [3|3|73|2|0|B|4|4|A|true]")
    end
end)

test("progression batch: paragon eligibility, friendship rank and renown are independent", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local r = C_Reputation
            ctx.character({ reputation = { factions = { { id = 72, name = "A", paragon = { currentValue = 110, threshold = 100,
                rewardQuestID = 7, hasRewardPending = true, tooLowLevelForParagon = true, paragonStorageLevel = 2 },
                friendship = { currentLevel = 3, maxLevel = 6 } } } } })
            return J(r.IsFactionParagon(72), r.IsFactionParagonForCurrentPlayer(72), J(r.GetFactionParagonInfo(72)),
                r.IsMajorFaction(72), C_GossipInfo.GetFriendshipReputationRanks(72).currentLevel, r.IsFactionParagon(999))
        end, client), "returned [true|false|110|100|7|true|true|2|false|3|false]")
    end
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { factions = { { id = 72, name = "A", major = { renownLevel = 8, maxLevel = 8 } } } } })
        local m = C_MajorFactions
        m.GetMajorFactionData(72).renownLevel = 1
        return J(C_Reputation.IsMajorFaction(72), m.GetMajorFactionData(72).name, m.HasMaximumRenown(72), m.GetCurrentRenownLevel(72))
    end, FOREVER), "returned [true|A|true|8]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("currency ledger: " .. toc .. " container thresholds and cursor links", function()
        T.eq(ok(9, function(ctx)
            local c = C_CurrencyInfo
            ctx.character({ currencies = { list = { { name = "Coins", id = 99, count = 15, icon = 3, watched = true,
                containers = { [5] = { name = "Bag" }, [10] = { name = "Chest", icon = 8, displayAmount = 1 } } } } } })
            local r = c.GetCurrencyContainerInfo(99, 12)
            r.name = "copy"
            local link = (c.GetCurrencyLink or GetCurrencyLink)(99, 12)
            local a = J(c.IsCurrencyContainer(99, 4), c.IsCurrencyContainer(99, 5), c.GetCurrencyContainerInfo(99, 6).name,
                c.GetCurrencyContainerInfo(99, 12).name, r.icon, r.displayAmount, r.actualAmount, c.GetCurrencyInfoFromLink(link).quantity)
            local pickup = c.PickupCurrency or PickupCurrency
            pickup(99)
            return J(a, GetCursorInfo())
        end, toc), "returned [false|true|Bag|Chest|8|1|12|15|currency|99]")
    end)
end

test("currency ledger: Forever filtered indices, account flags, category and weekly caps", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ currencies = { categories = { [4] = { categoryName = "Old", currencyTypes = { 5, 6 } } }, list = {
            { id = 5, name = "First", discovered = false, isAccountWide = true },
            { id = 6, name = "Second", discovered = false, isAccountTransferable = true },
            { id = 7, name = "Third", description = "Honor", count = 4, max = 10, totalEarned = 10, useTotalEarnedForMaxQty = true,
                quantityEarnedThisWeek = 3, maxWeeklyQuantity = 3, factionID = 8, warModeApplies = true } } } })
        local c = C_CurrencyInfo
        c.SetCurrencyFilter(1)
        c.SetCurrencyUnused(1, true)
        local a = J(c.GetCurrencyListSize(), c.GetCurrencyInfo(7).isTypeUnused, c.PlayerHasMaxWeeklyQuantity(7),
            c.PlayerHasMaxQuantity(7), c.GetCurrencyDescription(7), c.GetFactionGrantedByCurrency(7), c.DoesWarModeBonusApply(7))
        c.SetCurrencyFilter(2)
        local b = J(c.DoesCurrentFilterRequireAccountCurrencyData(), c.GetCurrencyFilter(), c.GetCurrencyListSize(),
            c.GetCurrencyListInfo(1).currencyID, c.GetCurrencyIDFromLink(c.GetCurrencyLink(5)), c.IsAccountWideCurrency(5))
        c.SetCurrencyFilter(0)
        return J(a, b, c.GetCurrencyListSize(), c.GetPlayerCurrencyCategoryInfo(4, false).currencyTypes[1])
    end, FOREVER), "returned [1|true|true|true|Honor|8|true|false|true|2|2|6|5|true|3|6]")
end)

test("currency ledger: Forever transfer costs, caps, history and failed requests preserve balances", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ currencies = { list = { { id = 7, name = "Coins", count = 5, max = 10,
            isAccountTransferable = true, transferPercentage = 80 } },
            account = { { currencyID = 7, characterGUID = "Alt", characterName = "Other", quantity = 7 } } } })
        local c = C_CurrencyInfo
        local got = watch("CURRENCY_TRANSFER_SUCCESS", "CURRENCY_TRANSFER_FAILED")
        local a = J(c.IsAccountCharacterCurrencyDataReady(), c.GetMaxTransferableAmountFromQuantity(7, 7),
            c.GetCostToTransferCurrency(7, 5), c.IsAccountTransferableCurrency(7))
        c.RequestCurrencyDataForAccountCharacters()
        local source = c.FetchCurrencyDataFromAccountCharacters(7)[1]
        source.quantity = 100
        local b = J(c.IsAccountCharacterCurrencyDataReady(), c.CanTransferCurrency(7))
        c.RequestCurrencyFromAccountCharacter("Alt", 7, 6)
        c.RequestCurrencyFromAccountCharacter("Alt", 7, 5)
        c.RequestCurrencyFromAccountCharacter("Alt", 7, 1)
        local history = c.FetchCurrencyTransferTransactions()
        return J(a, b, c.GetCurrencyInfo(7).quantity, c.FetchCurrencyDataFromAccountCharacters(7)[1].quantity, #history,
            history[1].totalQuantityConsumed, c.IsCurrencyTransferInProgress(), #got, c.CanTransferCurrency(7))
    end, FOREVER), "returned [false|5|7|true|true|true|10|0|1|7|false|3|false|4]")
end)

test("progression batch: hidden currency links and backpack watches use stable IDs", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_CurrencyInfo
            ctx.character({ currencies = { list = { { name = "Group", header = true, expanded = true },
                { name = "Tokens", id = 9, icon = 22, count = 42, watched = true }, { name = "Other", header = true } } } })
            local link = c.GetCurrencyListLink(2)
            local info = c.GetBasicCurrencyInfo(9, 7)
            local expand = c.ExpandCurrencyList or ExpandCurrencyList
            local size = c.GetCurrencyListSize or GetCurrencyListSize
            if c.ExpandCurrencyList then expand(1, false) else expand(1, 0) end
            local backpack = c.GetBackpackCurrencyInfo and c.GetBackpackCurrencyInfo(1).currencyTypesID or select(4, GetBackpackCurrencyInfo(1))
            local a = J(size(), backpack, c.GetCurrencyInfoFromLink(link).quantity, info.icon, info.actualAmount,
                c.GetCurrencyInfoFromLink("item:9") == nil)
            if c.ExpandCurrencyList then expand(1, true) else expand(1, 1) end
            local off
            if c.SetCurrencyBackpackByID then
                c.SetCurrencyBackpackByID(9, false)
                off = c.GetBackpackCurrencyInfo(1) == nil
            else
                SetCurrencyBackpack(2, 0)
                off = GetBackpackCurrencyInfo(1) == nil
            end
            return J(a, size(), link == c.GetCurrencyListLink(2), off)
        end, client), "returned [2|9|42|22|7|true|3|true|true]")
    end
end)

test("UI records: edit mode replays exact layout pairs without aliasing or stale exports", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e = C_EditMode
            local layout = { layoutName = "Party", layoutType = Enum.EditModeLayoutType.Account,
                systems = { { system = 1, anchorInfo = { offsetX = 2 }, settings = { { setting = 3, value = 5 } } } } }
            ctx.state({ editMode = { layoutStrings = { ["sample one"] = layout } } })
            local imported = assert(e.ConvertStringToLayoutInfo("sample one"))
            local exported = e.ConvertLayoutInfoToString(imported)
            imported.systems[1].settings[1].value = 7
            assert(e.ConvertLayoutInfoToString(imported) ~= exported)
            local fresh = e.ConvertStringToLayoutInfo(exported)
            e.OnEditModeExit()
            e.OnEditModeExit()
            local exits = ctx.state().editMode.exits
            ctx.state({ editMode = false })
            return J(exported, fresh.systems[1].settings[1].value, exits,
                select("#", e.ConvertStringToLayoutInfo("sample one")))
        end, toc), "returned [sample one|5|2|0]")
    end
end)

test("UI records: layout name validation counts letters and supports client rejections", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ editMode = { rejectedNames = { Reserved = true } } })
            local valid = C_EditMode.IsValidLayoutName
            return J(valid("  "), valid("Party"), valid("Reserved"), valid(("é"):rep(30)), valid(("é"):rep(31)))
        end, toc), "returned [false|true|false|true|false]")
    end
end)

test("UI records: layout deletion notification follows save without removing another layout", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local e = C_EditMode
            ctx.state({ editMode = { accountSettings = { { setting = 5, value = 1 } }, defaultLayout = 2 } })
            local old = e.GetAccountSettings()
            e.SetAccountSetting(5, 0)
            e.SetAccountSetting(6, 3)
            e.SaveLayouts({ activeLayout = 2, layouts = { { layoutName = "One" }, { layoutName = "Three" } } })
            e.OnLayoutDeleted(2)
            local current = e.GetAccountSettings()
            return J(old[1].value, current[1].value, current[2].value, e.GetLayouts().layouts[2].layoutName,
                ctx.state().editMode.deleted, e.GetEditModeDefaultLayout and e.GetEditModeDefaultLayout() or 2)
        end, toc), "returned [1|0|3|Three|2|2]")
    end
end)

test("UI records: cooldown categories share overrides and restore exact idle returns", function()
    withRealData()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_CooldownViewer
            ctx.state({ cooldownViewer = { [1] = { category = 0, isKnown = true, linkedSpellIDs = { 42 } },
                [3] = { category = 0, isKnown = false }, [2] = { category = 1, isKnown = true } } })
            c.SetLayoutData("ABC")
            c.GetCooldownViewerCooldownInfo(1).linkedSpellIDs[1] = 0
            local v = J(c.GetLayoutData(), table.concat(c.GetCooldownViewerCategorySet(0), ","),
                table.concat(c.GetCooldownViewerCategorySet(0, true), ","), c.GetCooldownViewerCooldownInfo(1).linkedSpellIDs[1])
            ctx.state({ cooldownViewer = false })
            return J(v, select("#", c.GetCooldownViewerCooldownInfo(1)))
        end, toc), "returned [ABC|1|1,3|42|0]")
    end
end)

test("UI records: toasts are inspected without consuming them", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ toasts = { { title = "One" }, { title = "Two" } } })
            local t = C_EventToastManager
            t.GetNextToastToDisplay().title = "changed"
            local a = t.GetNextToastToDisplay().title
            t.RemoveCurrentToast()
            local b = t.GetNextToastToDisplay().title
            t.RemoveCurrentToast()
            t.RemoveCurrentToast()
            return J(a, b, select("#", t.GetNextToastToDisplay()))
        end, toc), "returned [One|Two|0]")
    end
end)

for _, client in ipairs({ "era", "forever" }) do
    test("vehicle seat cycling: " .. client, function()
        ok(9, function(ctx)
            local changes = {}
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("VEHICLE_PASSENGERS_CHANGED")
            listener:SetScript("OnEvent", function()
                for _, index in ipairs({ 1, 4, 5 }) do
                    if select(2, UnitVehicleSeatInfo("player", index)) == "Driver" then
                        changes[#changes + 1] = { index, IsUsingVehicleControls() }
                    end
                end
            end)
            local seats = {
                { controlType = "Root", canSwitchSeats = true, occupantName = "Driver" },
                { controlType = "None", canSwitchSeats = true, occupantName = "Guest" },
                { controlType = "None", canSwitchSeats = false },
                { controlType = "Child", canSwitchSeats = true },
                { controlType = "None", canSwitchSeats = true },
            }
            VehicleNextSeat()
            VehiclePrevSeat()
            ctx.character({ player = { name = "Driver", vehicle = true, seats = seats } })
            VehicleNextSeat()
            T.eq(select(2, UnitVehicleSeatInfo("player", 4)), "Driver")
            T.eq(select(2, UnitVehicleSeatInfo("player", 2)), "Guest")
            VehicleNextSeat()
            VehiclePrevSeat()
            VehiclePrevSeat()
            VehiclePrevSeat()
            VehicleNextSeat()
            T.same(changes, {
                { 4, false }, { 5, false }, { 4, false }, { 1, true }, { 5, false }, { 1, true },
            })
            if client == "forever" then
                T.eq(CanSwitchVehicleSeats(), true)
            else
                T.eq(CanSwitchVehicleSeats, nil)
            end
            seats[4].canSwitchSeats, seats[5].canSwitchSeats = false, false
            ctx.character({ player = { name = "Driver", vehicle = true, seats = seats } })
            VehicleNextSeat()
            VehiclePrevSeat()
            T.eq(#changes, 6)
            seats[1].canSwitchSeats, seats[4].canSwitchSeats = false, true
            ctx.character({ player = { name = "Driver", vehicle = true, seats = seats } })
            VehicleNextSeat()
            T.eq(#changes, 6)
            if client == "forever" then T.eq(CanSwitchVehicleSeats(), false) end
            VehicleExit()
            T.eq(IsUsingVehicleControls(), false)
        end, client == "era" and ERA or FOREVER)
    end)

    test("unit UI state: " .. client .. " roster, vehicle, pet, target and plate changes", function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
            gameData = true, level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
        local set = st.character.set
        set({ group = { members = { { name = "Inactive", pvpInactive = true }, { name = "Active", afk = true } } } })
        T.eq(PlayerIsPVPInactive("party1"), true)
        T.eq(PlayerIsPVPInactive("party2"), false)
        set({ group = false })
        T.eq(PlayerIsPVPInactive("party1"), false)

        set({ pet = { name = "Wolf", usesPetFrame = true } })
        T.eq(PetUsesPetFrame(), true)
        set({ pet = { name = "Guardian", usesPetFrame = false } })
        T.eq(PetUsesPetFrame(), false)
        set({ pet = false })
        T.eq(PetUsesPetFrame(), false)

        set({ player = { vehicle = true, vehicleHidesPet = true }, target = { name = "Rider", vehicle = true } })
        T.eq(UnitInVehicleHidesPetFrame("player"), true)
        T.eq(UnitInVehicleHidesPetFrame("target"), false)
        set({ player = { vehicle = false, vehicleHidesPet = true } })
        T.eq(UnitInVehicleHidesPetFrame("player"), false)

        set({ target = { name = "Unconscious", health = 0, unconscious = true } })
        T.eq(UnitIsUnconscious("target"), true)
        set({ target = { name = "Dead", dead = true } })
        T.eq(UnitIsUnconscious("target"), false)
        set({ target = false })
        T.eq(UnitIsUnconscious("target"), false)

        set({ group = { type = "raid", members = { { name = "Visible", vehicle = true, targetsVehicleInRaidUI = true },
            { name = "Hidden", vehicle = true } } } })
        T.eq(UnitTargetsVehicleInRaidUI("raid2"), true)
        T.eq(UnitTargetsVehicleInRaidUI("raid3"), false)
        set({ group = false })
        T.eq(UnitTargetsVehicleInRaidUI("raid2"), false)

        set({ target = { name = "Chest", worldLootObject = true } })
        T.eq(WorldLootObjectExists("target"), true)
        set({ target = { name = "Corpse", dead = true, corpse = true } })
        T.eq(WorldLootObjectExists("target"), false)
        set({ target = false })
        T.eq(WorldLootObjectExists("target"), false)

        set({ player = { dead = true, controlling = true }, target = { name = "Possessed" } })
        T.eq(UnitIsControlling("player"), true)
        T.eq(UnitIsControlling("target"), false)
        set({ player = { dead = true, controlling = false } })
        T.eq(UnitIsControlling("player"), false)

        local behind = C_NamePlateManager.IsNamePlateUnitBehindCamera
        set({ nameplates = { { name = "Behind", behindCamera = true }, { name = "Ahead" } },
            target = { name = "Not a plate", behindCamera = true } })
        T.eq(behind("nameplate1"), true)
        T.eq(behind("nameplate2"), false)
        T.eq(behind("target"), false)
        set({ nameplates = { { name = "Replacement" } } })
        T.eq(behind("nameplate1"), false)
    end)
end

test("UI records: nameplate reuse and map markers stay scoped to the current location", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ nameplates = { { name = "Cat" } }, location = { vignettes = {
            { vignetteGUID = "A", name = "Nest", mapID = 1, x = .5, y = .4, facing = 2 } } } })
        local v = C_VignetteInfo
        v.GetVignetteInfo("A").name = "changed"
        local pos, facing = v.GetVignettePosition("A", 1)
        C_NamePlateManager.SetNamePlateSimplified("nameplate1", true)
        local p = C_NamePlate.GetNamePlateForUnit("nameplate1")
        local first = J(v.GetVignetteInfo(v.GetVignettes()[1]).name, pos.x, facing, p.isSimplified)
        ctx.character({ nameplates = { { name = "Dog" } }, location = {} })
        return J(first, C_NamePlate.GetNamePlateForUnit("nameplate1").isSimplified, #v.GetVignettes(), v.GetVignetteInfo("A"))
    end, FOREVER), "returned [Nest|0.5|2|true|false|0|nil]")
end)

test("UI records: navigation target state, frame, inset and waypoint are independent", function()
    T.eq(W.final(function(ctx, st)
        ctx.character({ location = { navigation = { state = 1, clamped = true, valid = true, nearest = "party1", frameName = "UIParent" } } })
        local n = C_Navigation
        C_Minimap.SetMinimapInsetInfo(1, 2, .4)
        local s = st.character.state()
        local first = J(n.GetTargetState(), n.GetFrame() == UIParent, n.GetNearestPartyMemberToken(), n.HasValidScreenPosition(),
            n.WasClampedToScreen(), s.minimapInset.scalar)
        C_Minimap.ClearMinimapInsetInfo()
        ctx.character({ location = false })
        return J(first, s.minimapInset, n.GetTargetState(), n.GetFrame())
    end, FOREVER), "returned [1|true|party1|true|true|0.4|nil|0|nil]")
end)

test("UI records: smart navigation inheritance, direction overrides and cursor anchor", function()
    T.eq(ok(9, function()
        local a = CreateFrame("Frame", nil, UIParent)
        local b = CreateFrame("Button", nil, a)
        b:SetSize(30, 20)
        SmartNavigation_MarkFrameIgnored(a, true)
        local old = SmartNavigation_IsFrameIgnored(b)
        SmartNavigation_ClearIgnoreStatus(a)
        SmartNavigation_MarkFrameIgnored(a)
        local dir = { dirKey = "UP" }
        SmartNavigation_AddJumpNavigationOverride(b, dir, a)
        local jump = SmartNavigation_GetNavigationOverrideFrame(b, dir)
        SmartNavigation_AddIgnoreInputNavigationOverride(b, dir)
        SmartNavigation_SetCustomCursorAnchorPointForFrame(b, CreateAnchor("TOP", a, "BOTTOM", 5, 6))
        local point = SmartNavigation_GetCustomCursorAnchorPointForFrame(b):Get()
        return J(old, SmartNavigation_IsFrameIgnored(b), SmartNavigation_CanFocusFrame(b), jump == a,
            SmartNavigation_GetNavigationOverrideFrame(b, dir), point)
    end, FOREVER), "returned [false|true|true|true|true|TOP]")
end)

test("client environment: GUID, family and type queries share live units and detached records", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Fang", guid = "Creature-0-1-2-3-99-AB", familyID = 7, family = "Wolf",
                creatureTypeID = 2, creatureType = "Beast" }, location = { creatureFamilies = { [3] = { name = "Cat", iconFile = 5 } } } })
            local c = C_CreatureInfo
            local cat = c.GetCreatureFamilyInfo(3)
            cat.name = "Changed"
            local ids = table.concat(c.GetCreatureFamilyIDs(), ",")
            local first = J(c.GetCreatureID(UnitGUID("target")), c.GetCreatureID(UnitGUID("player")), ids,
                c.GetCreatureFamilyInfo(3).name, c.GetCreatureFamilyInfo(7).name, c.GetCreatureTypeInfo(c.GetCreatureTypeIDs()[1]).name)
            ctx.character({ target = false })
            return J(first, c.GetCreatureFamilyInfo(7), c.GetCreatureID("Creature-0-1-2-3-42-AB"), c.GetCreatureID("Item-0-1-2-3-42-AB"))
        end, toc), "returned [99|nil|3,7|Cat|Wolf|Beast|nil|42|nil]")
    end
end)

test("client environment: connection and input follow unit, GUID and active location", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Ally", guid = "Player-1-A", player = true, connected = false },
                input = { keys = { "K", "F2" } }, location = { indoors = true } })
            local connected = C_PlayerInfo.IsConnected
            local before = J(connected({ unit = "player" }), connected({ guid = "Player-1-A" }), IsKeyDown("K"), IsKeyDown("B"), IsIndoors(), IsOutdoors())
            ctx.character({ target = { name = "Ally", guid = "Player-1-A", player = true }, input = false, location = { indoors = false } })
            return J(before, connected({ guid = "Player-1-A" }), IsKeyDown("K"), IsOutdoors())
        end, toc), "returned [true|false|true|false|true|false|true|false|true]")
    end
end)

test("client environment: home and world protocols are independent of IP versions", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local count = select("#", GetProtocolTypes())
            ctx.character({player = {net = {protocolHome = 2, protocolWorld = 1, ipHome = 1, ipWorld = 2}}})
            local pair = J(GetProtocolTypes())
            ctx.character({player = {net = {protocolWorld = 2}}})
            return J(count, pair, GetProtocolTypes())
        end, toc), "returned [0|2|1|nil|2]")
    end
    charError({ player = { net = { protocolHome = 3 } } }, "protocolHome")
    charError({ player = { net = { protocolWorld = true } } }, "protocolWorld")
end)

test("client environment: streaming fraction, connection types and build flags", function()
    charError({ player = { net = { downloaded = 75 } } }, "fraction from 0 to 1")
    charError({ input = { keys = { 1 } } }, "key names")
    charError({ location = { creatureTypes = { Bad = {} } } }, "numeric IDs")
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { debugBuild = true, publicTest = true,
                net = { ipHome = 1, ipWorld = 2, availableBandwidth = 13, downloaded = .75, streaming = 3, background = 2 } } })
            return J(J(GetNetIpTypes()), GetDownloadedPercentage(), GetAvailableBandwidth(), GetFileStreamingStatus(),
                GetBackgroundLoadingStatus(), IsDebugBuild(), IsPublicTestClient())
        end, toc), "returned [1|2|0.75|13|3|2|true|true]")
    end
end)

test("client environment: expansion limits and release records remain independent", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { expansion = 1, serverExpansion = 2, displayExpansion = 3, maximumExpansion = 4,
                expansions = { [1] = { logo = 8, features = { { text = "One" } } } } } })
            GetExpansionDisplayInfo(1).features[1].text = "Changed"
            assert(ClassicExpansionAtMost(1) and not ClassicExpansionAtMost(0))
            return J(GetExpansionLevel(), GetServerExpansionLevel(), GetClientDisplayExpansionLevel(), GetMaximumExpansionLevel(),
                GetExpansionDisplayInfo(1).features[1].text, GetExpansionDisplayInfo(2))
        end, toc), "returned [1|2|3|4|One|nil]")
    end
end)

test("client environment: expansion caps and level features follow progression state", function()
    charError({ player = { expansionLevelCaps = { [0] = -1 } } }, "expansionLevelCaps")
    charError({ player = { levelFeatures = { [10] = { "spell" } } } }, "levelFeatures")
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            assert(GetMaxLevelForLatestExpansion() == 60 and GetMinimumExpansionLevel() == 0)
            assert(GetExpansionForLevel(60) == 0 and select("#", GetExpansionForLevel(61)) == 0)
            ctx.character({ player = { expansion = 1, maximumExpansion = 2, minimumExpansion = 0,
                expansionLevelCaps = { [1] = 70, [2] = 80 }, levelFeatures = { [10] = { 105, 106 } } } })
            assert(select("#", GetCurrentLevelFeatures(11)) == 0)
            return J(GetMaxLevelForPlayerExpansion(), GetMaxLevelForLatestExpansion(), GetExpansionForLevel(60),
                GetExpansionForLevel(61), GetExpansionForLevel(70), GetExpansionForLevel(71), J(GetCurrentLevelFeatures(10)))
        end, toc), "returned [70|80|0|1|1|2|105|106]")
    end
    T.eq(ok(9, function(ctx)
        assert(C_SeasonInfo.GetCurrentDisplaySeasonExpansion() == nil)
        ctx.character({ player = { expansion = 2, minimumExpansion = 1, seasonDisplayExpansion = 0 } })
        return J(GetMinimumExpansionLevel(), C_SeasonInfo.GetCurrentDisplaySeasonExpansion())
    end, FOREVER), "returned [1|0]")
end)

test("client environment: coin text, glide and character display options", function()
    T.eq(ok(9, function()
        return J(GetCoinText(10003), C_CurrencyInfo.GetCoinText(205, " / "), GetCoinText(0))
    end, ERA), "returned [1 Gold, 3 Copper|2 Silver / 5 Copper|0 Copper]")
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { gliding = true, forwardSpeed = 12 }, player = { displaySurname = true } })
        return J(C_PlayerInfo.ShouldDisplaySurname(), C_PlayerInfo.GetGlidingInfo())
    end, FOREVER), "returned [true|true|true|12]")
end)

test("skill rows: collapsed headers remap selection and protect hidden skill data", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ skills = { { name = "Trades", header = true }, { name = "Mining", id = 186, rank = 77, max = 150 },
                { name = "Other", header = true }, { name = "Cooking", id = 185 } } })
            local api = C_SkillInfo or _G
            api.SetSelectedSkill(4)
            api.CollapseSkillHeader(1)
            local row = api.GetSkillLineInfo(2)
            local hidden = J(api.GetNumSkillLines(), api.GetSelectedSkill(), type(row) == "table" and row.name or row)
            if C_SkillInfo then
                local info = api.GetSkillLineInfoByID(186)
                info.rank = 0
                assert(api.GetSkillLineInfoByID(186).rank == 77 and info.maxRank == 150 and api.GetSkillLineInfo(1).isCollapsed)
            end
            api.ExpandSkillHeader(1)
            row = api.GetSkillLineInfo(2)
            return J(hidden, api.GetNumSkillLines(), api.GetSelectedSkill(), type(row) == "table" and row.name or row)
        end, client), "returned [3|3|Other|4|4|Mining]")
    end
end)

test("skill rows: abandon uses the client identifier and updates before notifying", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ skills = { { name = "Dialects", header = true, expanded = false },
                { name = "Dwarven", id = 111 }, { name = "Trades", header = true },
                { name = "Mining", id = 186, abandonable = true }, { name = "Cooking", id = 185 } },
                professions = { prof1 = { name = "Mining", skillLine = 186 }, cooking = { name = "Cooking", skillLine = 185 } } })
            local api = C_SkillInfo or _G
            local events = {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("SKILL_LINES_CHANGED")
            frame:SetScript("OnEvent", function(_, _, ...)
                local primary = GetProfessions()
                events[#events + 1] = J(select("#", ...), api.GetNumSkillLines(), api.GetSelectedSkill(), primary)
            end)
            api.SetSelectedSkill(4)
            api.AbandonSkill(C_SkillInfo and 3 or 186)
            api.AbandonSkill(C_SkillInfo and 185 or 4)
            assert(#events == 0)
            api.AbandonSkill(C_SkillInfo and 186 or 3)
            api.AbandonSkill(C_SkillInfo and 186 or 3)
            local row = api.GetSkillLineInfo(3)
            return J(#events, events[1], type(row) == "table" and row.name or row, GetProfessionInfo(1))
        end, client), "returned [1|0|3|3|nil|Cooking]")
    end
end)

test("skill rows: Forever abandons a profession from its book slot without a skill row", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ professions = { prof1 = { name = "Mining", skillLine = 186 } } })
        C_SkillInfo.AbandonSkill(186)
        return J(GetProfessions())
    end, FOREVER), "returned [nil|nil|nil|nil|nil|nil|nil]") -- seven positions (measured)
end)

test("level 9 character: reputation, skills and professions answer from the state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { factions = { { name = "Alliance", header = true }, { name = "Stormwind", id = 72, standingID = 6, min = 9000, max = 21000, value = 12000 } }, watched = 2 },
            skills = { { name = "Professions", header = true }, { name = "Mining", rank = 150, max = 225 } },
            professions = { prof1 = { name = "Mining", rank = 150, max = 225, skillLine = 186 }, cooking = { name = "Cooking", rank = 30, max = 75 } },
            tradeskill = { name = "Cooking", recipes = { { name = "Spiced Wolf Meat", reagents = { { id = 12208, count = 2 } } } } } })
        return J(GetNumFactions(), J(GetFactionInfo(2)), GetNumSkillLines(), J(GetSkillLineInfo(2)), J(GetProfessions()), J(GetProfessionInfo(1)),
            GetNumTradeSkills(), GetTradeSkillNumReagents(1), J(GetTradeSkillReagentInfo(1, 1)), J(GetTradeSkillLine()))
    end, ERA), "returned [2|Stormwind||6|9000|21000|12000|false|false|false|false|false|true|false|72|false|false|2|Mining|nil|nil|150|0|0|225|nil|nil|nil|0|0||1|nil|nil|nil|5|Mining|134400|150|225|0|0|186|0|0|0|1|1|Tender Wolf Meat|133970|2|0|Cooking|0|0]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("mail inventory: " .. toc .. " failed item ID, retry and closing with queued work", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ mail = { { items = {2589, 2592} } }, bags = { [0] = {size = 1, slots = {123}} } })
            local events = watch("MAIL_FAILED", "MAIL_SUCCESS")
            TakeInboxMoney(1)
            local noop = C_Mail.IsCommandPending()
            TakeInboxItem(1, 1)
            ctx.settle()
            local failed = J(events[1], C_Mail.IsCommandPending(), HasInboxItem(1, 1))
            ctx.character({ bags = { [0] = {size = 2} } })
            TakeInboxItem(1, 1)
            ctx.settle()
            TakeInboxItem(1, 2)
            CloseMail()
            ctx.settle()
            return J(noop, failed, events[2], #events, HasInboxItem(1, 2), C_Mail.IsCommandPending())
        end, toc, {delayedServer = true}), "returned [false|MAIL_FAILED|2589|false|true|MAIL_SUCCESS|2589|2|true|false]")
    end)

    test("mail inventory: " .. toc .. " pending claims, replacements and delayed drafts", function()
        T.eq(ok(9, function(ctx)
            local m = C_Mail
            ctx.character({ mail = { { money = 70 } } })
            TakeInboxMoney(1)
            local first = J(m.IsCommandPending(), m.HasInboxMoney(1), m.HasInboxMoney(2))
            ctx.character({ mail = { { money = 10 }, draft = {price = 3} } })
            local replaced = m.IsCommandPending()
            TakeInboxMoney(1)
            ctx.settle()
            SendMail("Friend", "test", "")
            local draft = J(m.HasInboxMoney(1), GetMoney(), m.IsCommandPending())
            ctx.settle()
            return J(first, replaced, draft, GetMoney(), m.IsCommandPending())
        end, toc, {delayedServer = true}), "returned [true|true|false|false|false|10|true|7|false]")
    end)
    test("mail inventory: " .. toc .. " bulk retrieval skips COD, handles sparse slots and checks capacity", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 20, mail = { { cod = 5, items = {2589} },
                { money = 10, items = { [2] = 2589, [5] = 2592 } } }, bags = { [0] = {size = 1} } })
            AutoLootMailItem(1)
            AutoLootMailItem(2)
            local first = J(HasInboxItem(1, 1), HasInboxItem(2, 2), HasInboxItem(2, 5), GetMoney())
            ctx.character({ bags = { [0] = {size = 2} } })
            AutoLootMailItem(2)
            AutoLootMailItem(2)
            return J(first, C_Mail.HasInboxMoney(2), GetMoney(), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592))
        end, toc), "returned [true|true|true|20|false|30|1|1]")
    end)
    test("mail inventory: " .. toc .. " permanent letter copies preserve text and require bag space", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 1, slots = { 6948 } } }, mail = {
                { sender = "Trader", text = "Keep this", takeable = true, textCreated = false },
                { sender = "Guard", text = "Leave this", takeable = false, textCreated = false },
            } })
            local events = watch("MAIL_FAILED", "MAIL_SUCCESS", "MAIL_INBOX_UPDATE")
            TakeInboxTextItem(1)
            local pending = C_Mail.IsCommandPending()
            ctx.settle()
            local full = J((select(11, GetInboxHeaderInfo(1))), C_Item.GetItemCount(8383))
            ctx.character({ bags = { [0] = { size = 2 } } })
            TakeInboxTextItem(1)
            TakeInboxTextItem(1)
            TakeInboxTextItem(2)
            TakeInboxTextItem(3)
            ctx.settle()
            local item = C_Container.GetContainerItemInfo(0, 1)
            C_Container.UseContainerItem(0, 1)
            return J(pending, full, item.itemID, item.isReadable, C_Item.GetItemCount(8383),
                (select(11, GetInboxHeaderInfo(1))), (GetInboxText(1)), (select(11, GetInboxHeaderInfo(2))),
                ItemTextGetCreator(), ItemTextGetText(), table.concat(events, ","))
        end, toc, {delayedServer = true}), "returned [true|false|0|8383|true|1|true|Keep this|false|Trader|Keep this|MAIL_FAILED|8383,MAIL_INBOX_UPDATE,MAIL_SUCCESS|8383]")
    end)
    test("mail inventory: " .. toc .. " delete and return keep row identity across shifts", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ mail = { { sender = "Receipt", canDelete = true },
                { sender = "Return", canDelete = false, canComplain = true }, { sender = "Keep", money = 33 } } })
            local a = J(InboxItemCanDelete(1), InboxItemCanDelete(2), CanComplainInboxItem(2))
            DeleteInboxItem(2)
            DeleteInboxItem(1)
            ReturnInboxItem(2)
            ctx.settle()
            local b = J(GetInboxNumItems(), (select(3, GetInboxHeaderInfo(1))), C_Mail.IsCommandPending())
            ReturnInboxItem(1)
            ctx.settle()
            return J(a, b, GetInboxNumItems(), (select(3, GetInboxHeaderInfo(1))), C_Mail.HasInboxMoney(1))
        end, toc, {delayedServer = true}), "returned [true|false|true|2|Return|false|1|Keep|true]")
    end)
end

test("mail inventory: Forever refresh timer, order copy and cancellation", function()
    T.eq(ok(9, function(ctx)
        local m = C_Mail
        local idle = J(m.CanCheckInbox())
        ctx.character({ mail = { checkInterval = 5, codEnabled = true,
            { craftingOrder = { crafterName = "Smith" } } } })
        local order = m.GetCraftingOrderMailInfo(1)
        order.crafterName = "changed"
        local a = J(m.GetCraftingOrderMailInfo(1).crafterName, m.IsCODEnabled(), m.CanCheckInbox())
        local events = watch("MAIL_INBOX_UPDATE", "MAIL_OPEN_ALL_CANCELED", "MAIL_CLOSED")
        CheckInbox()
        CheckInbox()
        ctx.advance(2)
        local b = J(m.CanCheckInbox())
        ctx.advance(3)
        local c = m.CanCheckInbox()
        m.SetOpeningAll(true)
        CloseMail()
        CloseMail()
        return J(idle, a, b, c, table.concat(events, ","), m.CanCheckInbox())
    end, FOREVER), "returned [false|0|Smith|true|true|0|false|3|true|MAIL_INBOX_UPDATE,MAIL_OPEN_ALL_CANCELED,MAIL_CLOSED|false|0]")
end)

test("mail inventory: invalid fixture metadata", function()
    charError({mail={checkInterval=-1}}, "checkInterval")
    charError({mail={{craftingOrder=true}}}, "craftingOrder")
    charError({mail={{canDelete="yes"}}}, "canDelete")
end)

test("transfer batch: same-character reload keeps claims settled", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 10, mail = { { money = 40, items = { 2589 } } }, loot = { 2592 } })
            TakeInboxMoney(1); TakeInboxItem(1, 1); LootSlot(1)
            ctx.reload()
            TakeInboxMoney(1); TakeInboxItem(1, 1); LootSlot(1)
            local same = J(GetMoney(), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592), HasInboxItem(1, 1), LootSlotHasItem(1))
            ctx.reload({ character = { name = "Other", realm = "Realm" } })
            return J(same, GetMoney(), C_Item.GetItemCount(2589), HasInboxItem(1, 1), LootSlotHasItem(1))
        end, client), "returned [50|1|1|false|false|10|0|true|true]")
    end
end)

test("transfer batch: mail text, invoice and sparse attachments keep their slots and charge COD once", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 90, mail = { { subject = "Sale", text = "Receipt", cod = 20,
                invoice = { invoiceType = "seller", itemName = "Cloth", bid = 70, count = 4 },
                items = { [1] = 2589, [3] = 2592 } } } })
            local text, _, _, _, invoice = GetInboxText(1)
            local kind, name, _, bid = GetInboxInvoiceInfo(1)
            local before = J(text, invoice, kind, name, bid, HasNewMail(), (select(8, GetInboxHeaderInfo(1))))
            TakeInboxItem(1, 1); TakeInboxItem(1, 1)
            local partial = J(GetMoney(), HasInboxItem(1, 1), HasInboxItem(1, 3), (select(8, GetInboxHeaderInfo(1))))
            TakeInboxItem(1, 3)
            return J(before, partial, GetMoney(), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592), (select(8, GetInboxHeaderInfo(1))))
        end, client), "returned [Receipt|true|seller|Cloth|70|false|2|70|false|true|1|70|1|1|0]")
    end
end)

test("transfer batch: failed placement preserves partial stacks, inbox COD and loot for retry", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local stack = { id = 2589, count = 2, maxStack = 5 }
            ctx.character({ bags = { [0] = { size = 1, slots = { { id = 2589, count = 4, maxStack = 5 } } } },
                money = 80, mail = { { cod = 50, items = { stack } } }, loot = { stack } })
            LootSlot(1); TakeInboxItem(1, 1)
            local before = J(LootSlotHasItem(1), HasInboxItem(1, 1), GetMoney(), C_Item.GetItemCount(2589))
            ctx.character({ bags = { [0] = { size = 1 } }, money = 10 })
            TakeInboxItem(1, 1)
            local refused = HasInboxItem(1, 1)
            ctx.character({ money = 80 })
            LootSlot(1); LootSlot(1); TakeInboxItem(1, 1)
            return J(before, refused, LootSlotHasItem(1), HasInboxItem(1, 1), GetMoney(), C_Item.GetItemCount(2589))
        end, client), "returned [true|true|80|4|true|false|false|30|4]")
    end
end)

test("transfer batch: delayed claims cannot take replacement mail or duplicate money", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 10, mail = { { money = 60, items = { 2589 } } } })
            TakeInboxMoney(1); TakeInboxItem(1, 1)
            ctx.character({ mail = { { money = 50, items = { 2592 } } } })
            ctx.settle()
            local a = J(GetMoney(), HasInboxItem(1, 1), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592))
            TakeInboxMoney(1); TakeInboxMoney(1)
            local pending = GetMoney()
            ctx.settle()
            return J(a, pending, GetMoney(), (select(5, GetInboxHeaderInfo(1))))
        end, client, { delayedServer = true }), "returned [10|true|0|0|10|60|0]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("storage events: " .. toc .. " draft COD changes and clears", function()
        T.eq(ok(9, function(ctx)
            local cod = watch("SEND_MAIL_COD_CHANGED")
            local money = watch("SEND_MAIL_MONEY_CHANGED")
            ctx.character({ money = 50, mail = { draft = { price = 5, items = { 2589 } } } })
            SetSendMailMoney(10)
            SetSendMailCOD(20)
            assert(GetSendMailCOD() == 20 and GetSendMailMoney() == 0 and #money == 2)
            SetSendMailCOD(20)
            SetSendMailCOD(-1)
            assert(#cod == 1 and cod[1] == "SEND_MAIL_COD_CHANGED")
            SetSendMailMoney(30)
            assert(GetSendMailCOD() == 0 and #cod == 2 and #money == 3)
            SetSendMailCOD(40)
            ClearSendMail()
            ClearSendMail()
            assert(GetSendMailCOD() == 0 and #cod == 4 and #money == 4)
            ctx.character({ mail = { draft = { price = 5, items = { 2589 } } } })
            SetSendMailCOD(60)
            SendMail("Recipient", "Hello", "")
            assert(GetSendMailCOD() == 60 and #cod == 5)
            ctx.settle()
            return J(GetSendMailCOD(), #cod, GetMoney())
        end, toc, { delayedServer = true }), "returned [0|6|45]")
    end)
    test("storage events: " .. toc .. " draft money clears only on successful settlement", function()
        T.eq(ok(9, function(ctx)
            local got = watch("SEND_MAIL_MONEY_CHANGED")
            ctx.character({ money = 50, mail = { draft = { price = 5 } } })
            SetSendMailMoney(50)
            SendMail("Recipient", "Hello", "")
            ctx.settle()
            assert(GetSendMailMoney() == 50 and #got == 1)
            SetSendMailMoney(40)
            SendMail("Recipient", "Hello", "")
            SetSendMailMoney(20)
            assert(GetSendMailMoney() == 40 and #got == 2)
            ctx.settle()
            return J(GetSendMailMoney(), #got, GetMoney())
        end, toc, { delayedServer = true }), "returned [0|3|5]")
    end)
    test("storage events: " .. toc .. " personal bank slot transfers and unchanged snapshots", function()
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYERBANKSLOTS_CHANGED")
            local rows = { [-1] = { slots = { [2] = 2589 } } }
            ctx.character({ bags = rows })
            ctx.character({ bags = rows })
            local b = C_Container
            b.PickupContainerItem(-1, 2)
            b.PickupContainerItem(-1, 2)
            b.PickupContainerItem(-1, 2)
            b.PickupContainerItem(0, 1)
            b.PickupContainerItem(0, 1)
            b.PickupContainerItem(-1, 3)
            ctx.advance(0)
            return J(b.GetContainerItemID(-1, 3), table.concat(got, ","))
        end, toc), "returned [2589|PLAYERBANKSLOTS_CHANGED|2,PLAYERBANKSLOTS_CHANGED|2,PLAYERBANKSLOTS_CHANGED|3]")
    end)
    test("storage events: " .. toc .. " guild bank callbacks follow availability", function()
        T.eq(ok(9, function(ctx)
            local got = watch("GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED")
            local bank = { interaction = { type = Enum.PlayerInteractionType.GuildBanker } }
            ctx.character(bank)
            ctx.character(bank)
            CloseGuildBankFrame()
            CloseGuildBankFrame()
            C_PlayerInteractionManager.ReopenInteraction()
            ctx.character({ interaction = false })
            return table.concat(got, ",")
        end, toc), toc == ERA and "returned []" or "returned [GUILDBANKFRAME_OPENED,GUILDBANKFRAME_CLOSED,GUILDBANKFRAME_OPENED,GUILDBANKFRAME_CLOSED]")
    end)
    test("storage events: " .. toc .. " mail amount changes and clears", function()
        T.eq(ok(9, function(ctx)
            local got = watch("MAIL_SHOW", "SEND_MAIL_MONEY_CHANGED", "MAIL_CLOSED")
            ctx.character({ mail = { open = false } })
            ctx.character({ mail = { open = true } })
            ctx.character({ mail = { open = true } })
            SetSendMailMoney(20)
            SetSendMailMoney(20)
            SetSendMailMoney(-1)
            assert(GetSendMailMoney() == 20)
            ClearSendMail()
            ClearSendMail()
            CloseMail()
            CloseMail()
            return table.concat(got, ",")
        end, toc), "returned [MAIL_SHOW,SEND_MAIL_MONEY_CHANGED,SEND_MAIL_MONEY_CHANGED,MAIL_CLOSED]")
    end)
    test("storage events: " .. toc .. " distinguish recipient changes and repeated trade offers", function()
        T.eq(ok(9, function(ctx)
            local got = watch("TRADE_UPDATE", "TRADE_TARGET_ITEM_CHANGED", "TRADE_MONEY_CHANGED")
            ctx.character({ trade = { request = "Visitor" } })
            BeginTrade()
            local trade = { targetMoney = 7, targetItems = { [3] = { id = 11, name = "Ring" } } }
            ctx.character({ trade = trade })
            assert(GetTargetTradeMoney() == 7 and GetTradeTargetItemInfo(3) == "Ring")
            ctx.character({ trade = trade })
            ctx.character({ trade = {} })
            return table.concat(got, ",")
        end, toc), "returned [TRADE_MONEY_CHANGED,TRADE_TARGET_ITEM_CHANGED|3,TRADE_UPDATE,TRADE_MONEY_CHANGED,TRADE_TARGET_ITEM_CHANGED|3,TRADE_UPDATE]")
    end)
    test("storage events: " .. toc .. " structural changes and broken gear", function()
        T.eq(ok(9, function(ctx)
            local got = watch("BAG_CONTAINER_UPDATE", "UPDATE_INVENTORY_ALERTS")
            local gear = { [1] = { id = 12640, durability = 0, maxDurability = 20 } }
            ctx.character({ equipment = gear, money = 200, merchant = { canRepair = true } })
            ctx.character({ equipment = gear })
            ctx.character({ bags = { [1] = { size = 8 } } })
            ctx.character({ bags = { [1] = { size = 8, slots = { 2589 } } } })
            RepairAllItems()
            RepairAllItems()
            return J(GetInventoryAlertStatus(1), table.concat(got, ","))
        end, toc), "returned [0|UPDATE_INVENTORY_ALERTS,BAG_CONTAINER_UPDATE,UPDATE_INVENTORY_ALERTS]")
    end)
end
test("storage events: Forever maps only explicit character bank flag slots", function()
    ok(9, function(ctx)
        local index, api = Enum.BagIndex, C_Container
        local tab, flag = index.CharacterBankTab_2, Enum.BagSlotFlags.DisableAutoSort
        ctx.character({ bags = { [tab] = { bankFlagSlot = 4 } } })
        local seen = watch("BANK_BAG_SLOT_FLAGS_UPDATED", "BAG_SLOT_FLAGS_UPDATED", "BANK_TAB_SETTINGS_UPDATED")
        local callback = CreateFrame("Frame")
        local states = {}
        callback:RegisterEvent("BANK_BAG_SLOT_FLAGS_UPDATED")
        callback:SetScript("OnEvent", function(_, _, slot, ...)
            T.eq(select("#", ...), 0)
            T.eq(slot, 4)
            states[#states + 1] = api.GetBagSlotFlag(tab, flag)
        end)
        api.SetBagSlotFlag(tab, flag, true)
        api.SetBagSlotFlag(tab, flag, true)
        api.SetBagSlotFlag(tab, flag, false)
        T.same(states, { true, false })
        T.same(seen, { "BANK_BAG_SLOT_FLAGS_UPDATED|4", "BANK_BAG_SLOT_FLAGS_UPDATED|4" })
        for _, bad in ipairs({ 0, 1.5, "7", false }) do
            T.raises(function() ctx.character({ bags = { [tab] = { bankFlagSlot = bad } } }) end, "bankFlagSlot")
        end
        for _, bag in ipairs({ index.Bag_1, index.ReagentBag, index.AccountBankTab_1 }) do
            T.raises(function() ctx.character({ bags = { [bag] = { bankFlagSlot = 1 } } }) end, "bankFlagSlot")
        end
        api.SetBagSlotFlag(tab, flag, true)
        T.eq(#states, 3)
        ctx.character({ bags = { [tab] = {} } })
        api.SetBagSlotFlag(tab, flag, false)
        T.eq(seen[4], "BAG_SLOT_FLAGS_UPDATED|" .. tab)
    end, FOREVER)
end)

test("storage events: bank bags use relative slots on Era", function()
    T.eq(ok(9, function()
        local got = watch("BANK_BAG_SLOT_FLAGS_UPDATED", "BAG_SLOT_FLAGS_UPDATED")
        C_Container.SetBagSlotFlag(1, 2, true)
        C_Container.SetBagSlotFlag(5, 2, true)
        C_Container.SetBagSlotFlag(5, 2, true)
        return table.concat(got, ",")
    end, ERA), "returned [BAG_SLOT_FLAGS_UPDATED|1,BANK_BAG_SLOT_FLAGS_UPDATED|1]")
end)

test("transfer batch: a draft is local and repeated sends cannot spend its money twice", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ money = 100, mail = { draft = { items = { [2] = 2589 }, price = 30 } } })
            SetSendMailMoney(80)
            SendMail("Recipient", "Subject", "Body")
            ctx.settle()
            local a = J(HasSendMailItem(2), GetMoney(), GetSendMailMoney(), (select(2, GetSendMailItem(2))))
            SetSendMailMoney(20)
            SendMail("Recipient", "Subject", "Body")
            SendMail("Recipient", "Subject", "Body")
            ctx.settle()
            local sent = ctx.character().mail.sent
            return J(a, HasSendMailItem(2), GetMoney(), #sent, sent[1].recipient, sent[1].items[2])
        end, client, { delayedServer = true }), "returned [true|100|80|2589|false|50|1|Recipient|2589]")
    end
end)

test("transfer batch: send attachments move between bags and the draft", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 2, slots = { 2589, 2592 } } },
                mail = { draft = { price = 30 } } })
            local updates = 0
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("MAIL_SEND_INFO_UPDATE")
            listener:SetScript("OnEvent", function() updates = updates + 1 end)
            C_Container.PickupContainerItem(0, 1)
            ClickSendMailItemButton(3)
            local hidden = J(CursorHasItem(), HasSendMailItem(3))
            SetSendMailShowing(true)
            ClickSendMailItemButton(3)
            local indexed = J(CursorHasItem(), (select(2, GetSendMailItem(3))), C_Item.GetItemCount(2589))
            C_Container.PickupContainerItem(0, 2)
            ClickSendMailItemButton()
            local dropped = J((select(2, GetSendMailItem(1))), C_Item.GetItemCount(2592))
            ClickSendMailItemButton(3, true)
            local returned = J(HasSendMailItem(3), C_Item.GetItemCount(2589))
            SetSendMailShowing(false)
            ClearSendMail()
            return J(hidden, indexed, dropped, returned, HasSendMailItem(1), C_Item.GetItemCount(2592), updates)
        end, client), "returned [true|false|false|2589|0|2592|0|false|1|false|1|4]")
    end
end)

test("mail send confirmation accepts only the pending refundable item", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = {
                { id = 2589, purchase = { refundSeconds = 100, money = 45 } },
            } } }, mail = { draft = { price = 30 } } })
            local got = watch("MAIL_LOCK_SEND_ITEMS", "MAIL_UNLOCK_SEND_ITEMS", "MAIL_SEND_INFO_UPDATE")
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            SetSendMailShowing(true)
            C_Container.PickupContainerItem(0, 1)
            ClickSendMailItemButton(2)
            SendMail("Recipient", "Subject", "Body")
            RespondMailLockSendItem(3, true)
            local waiting = J(HasSendMailItem(2), C_Item.CanBeRefunded(loc), #got,
                got[1] == J("MAIL_LOCK_SEND_ITEMS", 2, C_Item.GetItemLink(loc)))
            RespondMailLockSendItem(2, false)
            local canceled = J(HasSendMailItem(2), C_Item.CanBeRefunded(loc), got[2])
            ClearCursor()
            C_Container.PickupContainerItem(0, 1)
            ClickSendMailItemButton(2)
            RespondMailLockSendItem(2, true)
            RespondMailLockSendItem(2, true)
            local attached = HasSendMailItem(2)
            ClickSendMailItemButton(2, true)
            local removed = J(HasSendMailItem(2), C_Item.GetItemCount(2589), C_Item.CanBeRefunded(loc), #got)
            ctx.character({ bags = { [0] = { slots = {
                { id = 2589, purchase = { refundSeconds = 100, money = 45 } },
            } } } })
            C_Container.PickupContainerItem(0, 1)
            ClickSendMailItemButton(2)
            ClearCursor()
            RespondMailLockSendItem(2, true)
            return J(waiting, canceled, attached, removed, HasSendMailItem(2), C_Item.CanBeRefunded(loc), got[#got])
        end, client), "returned [false|true|1|true|false|true|MAIL_UNLOCK_SEND_ITEMS|true|false|1|false|6|false|true|MAIL_UNLOCK_SEND_ITEMS]")
    end
end)

test("Forever hover tracks item locations independently of the held cursor", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { 2589 } } }, equipment = { [5] = 25 } })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        SetCursorHoveredItem(loc)
        loc:Clear()
        local before = ctx.character().cursorHoveredItem.bagID
        C_Container.PickupContainerItem(0, 1)
        SetCursorHoveredItem(ItemLocation:CreateFromEquipmentSlot(5))
        local equipped = ctx.character().cursorHoveredItem.equipmentSlotIndex
        ClearCursorHoveredItem()
        return J(before, equipped, ctx.character().cursorHoveredItem, CursorHasItem())
    end, FOREVER), "returned [0|5|nil|true]")
end)

test("Forever trade target hover toggles independently of the held cursor", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { 2589 } } } })
        C_Container.PickupContainerItem(0, 1)
        SetCursorHoveredItemTradeItem(true)
        local entered = ctx.character().cursorHoveredTradeItem
        SetCursorHoveredItemTradeItem(false)
        return J(entered, ctx.character().cursorHoveredTradeItem, CursorHasItem())
    end, FOREVER), "returned [true|false|true]")
end)

test("transfer batch: clearing a draft keeps every attachment when bags are full", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 2, slots = { 2589, 2592 } } }, mail = {} })
            SetSendMailShowing(true)
            for slot = 1, 2 do
                C_Container.PickupContainerItem(0, slot)
                ClickSendMailItemButton()
            end
            ctx.character({ bags = { [0] = { size = 2, slots = { 6948 } } } })
            ClearSendMail()
            local partial = J(HasSendMailItem(1), HasSendMailItem(2), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592))
            ctx.character({ bags = { [0] = { size = 2, slots = {} } } })
            ClearSendMail()
            return J(partial, HasSendMailItem(1), HasSendMailItem(2), C_Item.GetItemCount(2589), C_Item.GetItemCount(2592))
        end, client), "returned [true|true|0|0|false|false|1|1]")
    end
end)

test("transfer batch: loot sources and active roll IDs survive sparse choices", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ loot = { fishing = true, { id = 2589, sources = { "Creature-1", 1 },
                candidates = { { name = "One", class = "MAGE", className = "Mage" } } } },
                lootRolls = { { item = 2589 }, { item = 2592 } } })
            SetLootThreshold(3)
            local a = J(IsFishingLoot(), GetLootThreshold(), J(GetLootSourceInfo(1)), J(GetMasterLootCandidate(1, 1)))
            RollOnLoot(1, 0)
            local ids = GetActiveLootRollIDs()
            GiveMasterLoot(1, 9)
            local before = LootSlotHasItem(1)
            GiveMasterLoot(1, 1)
            return J(a, #ids, ids[1], before, LootSlotHasItem(1), C_Item.GetItemCount(2589))
        end, client), "returned [true|3|Creature-1|1|One|MAGE|Mage|1|2|true|false|0]")
    end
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
    end, ERA), "returned [true|1|1|nil|nil|Auctioneer|Auction won|500|0|30|1|false|false|true|true|false|Linen Cloth|2589|132889|1|1|true|true|The Few|Officer|2|2|1|1|Ann|Member|1|60|Mage||||true|0|MAGE|0|0|false|false|0|nil|3|1|132889|20|false|false|1|9000|2|Honor Points|false|false|false|false|40|134400|4000|90|10|1|1|100|30|1|0|0|1|1|10|item|2589||cffffffff|Hitem:2589::::::::60::::::::::|h[Linen Cloth]|h|r|UPDATE_PENDING_MAIL,PLAYER_GUILD_UPDATE|player,SPELL_UPDATE_COOLDOWN,CURSOR_CHANGED|false|1|0|0]")
end)

test("level 9 auction notifications use the client's six messages and return empty text for other kinds", function()
    local function messages()
        local kind, text = Enum.AuctionHouseNotification, ChatFrameUtil.GetAuctionHouseNotificationText
        return J(text(kind.BidPlaced), text(kind.AuctionRemoved, "ignored"), text(kind.AuctionWon, "Ore"),
            text(kind.AuctionOutbid, "Cloth"), text(kind.AuctionSold, "50%"), text(kind.AuctionExpired, "Dust"),
            text(-1) == "", text(nil) == "", (pcall(text, kind.AuctionSold)))
    end
    local won = "|You won an auction for Ore|You have been outbid on Cloth.|"
    local expired = "|Your auction of Dust has expired.|true|true|false]"
    T.eq(ok(9, messages, ERA), "returned [Bid accepted.|Auction cancelled." .. won .. "Your auction of 50% sold." .. expired)
    T.eq(ok(9, messages, FOREVER), "returned [Bid accepted.|Auction canceled." .. won .. "A buyer has been found for your auction of 50%." .. expired)
    T.eq(ok(8, function() return ChatFrameUtil.GetAuctionHouseNotificationText(0) end, ERA), "returned []")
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

for _, toc in ipairs({ ERA, FOREVER }) do
    test("specialization inventory: " .. toc .. " readiness and spec access have separate state", function()
        T.eq(ok(9, function(ctx)
            local c = C_SpecializationInfo
            local ready = c.IsInitialized()
            ctx.character({ talents = { initialized = false, canUseSpecUI = false, specFailureReason = "Wait" } })
            local blocked = J(c.IsInitialized(), c.CanPlayerUseTalentSpecUI())
            ctx.character({ talents = { canUseSpecUI = true, canUseUI = false } })
            return J(ready, blocked, c.IsInitialized(), (c.CanPlayerUseTalentUI()), c.CanPlayerUseTalentSpecUI())
        end, toc), "returned [true|false|false|Wait|true|false|true|]")
    end)
end

test("specialization inventory: Forever class, set membership and display spells follow the selected tree", function()
    T.eq(ok(9, function(ctx)
        local c = C_SpecializationInfo
        local earned = c.HasPlayerEarnedATalentPoint()
        ctx.character({ player = { class = "WARRIOR" }, talents = { tabs = {
            { id = 71, talents = { { rank = 1 } } }, { id = 72, displaySpells = { 43, 42 } },
        } }, traits = { specSets = { [9] = { 72, 73 } } } })
        local ids, spells = c.GetSpecIDs(9), c.GetSpellsDisplay(72)
        ids[1], spells[1] = 0, 0
        local before = c.MatchesCurrentSpecSet(9)
        c.SetSpecialization(2)
        return J(earned, c.HasPlayerEarnedATalentPoint(), table.concat(c.GetAllClassIDs(), ","),
            c.GetClassIDFromSpecID(71), c.GetClassIDFromSpecID(500), before, c.MatchesCurrentSpecSet(9),
            c.MatchesCurrentSpecSet(3), table.concat(c.GetSpecIDs(9), ","), table.concat(c.GetSpellsDisplay(72), ","))
    end, FOREVER), "returned [false|true|1,2,3,4,5,7,8,9,11|1|nil|false|true|false|72,73|43,42]")
end)

test("specialization inventory: Forever observed PvP selections stay independent of unlock alerts", function()
    T.eq(ok(9, function(ctx)
        local c = C_SpecializationInfo
        ctx.character({ player = { level = 30 }, target = { name = "Other", pvpTalents = { 55 } },
            pvp = { talentLevel = 20 }, traits = { pvpTalents = { 80 }, pvpTalentSlots = { { level = 20 }, { level = 30 } },
                pvpTalentInfo = { [80] = { unlocked = true, requiredLevel = 22 } } } })
        local ids = c.GetAllSelectedPvpTalentIDs()
        ids[1] = 0
        c.SetPvpTalentLocked(80, true)
        local a = J(c.IsPvpTalentLocked(80), c.GetPvpTalentAlertStatus())
        c.SetPvpTalentLocked(80, false)
        local b = J(c.GetPvpTalentAlertStatus())
        return J(a, b, c.GetInspectSelectedPvpTalent("target", 1), c.GetInspectSelectedPvpTalent("player", 1),
            c.GetInspectSelectedPvpTalent("focus", 1), c.GetPvpTalentSlotUnlockLevel(2), c.GetPvpTalentUnlockLevel(80),
            c.GetPvpTalentUnlockLevel(999), c.CanPlayerUsePVPTalentUI())
    end, FOREVER), "returned [true|true|true|true|false|55|80|nil|30|22|nil|true|]")
end)

test("specialization inventory: Forever pet specialization is isolated and fires once", function()
    T.eq(ok(9, function(ctx)
        local c = C_SpecializationInfo
        ctx.character({ talents = { selectedSpec = 1, tabs = { { id = 71 } } },
            pet = { name = "Fox", petNumber = 7, specializations = { { id = 11 }, { id = 12 } }, selectedSpec = 1 } })
        local events = watch("PET_SPECIALIZATION_CHANGED")
        c.SetPetSpecialization(2, 8)
        local before = c.GetSpecialization(false, true)
        c.SetPetSpecialization(2, 7)
        c.SetPetSpecialization(2)
        c.SetPetSpecialization(99)
        return J(before, c.GetSpecialization(false, true), c.GetSpecialization(), GetInspectSpecialization("pet"), #events, events[1])
    end, FOREVER), "returned [1|2|1|12|1|PET_SPECIALIZATION_CHANGED]")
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
    end, FOREVER), "returned [nil|0|nil|nil|nil|nil|nil|0|nil|0|true#1|2|2|Fury|222|1|1|2|2|ACTIVE_TALENT_GROUP_CHANGED|1|1]") -- gap S6: Forever 1.60.1 has one specialization for each class that exists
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

test("raid fixture: damage sessions aggregate sources and spells by ID, type and metric", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api, t, k = C_DamageMeter, Enum.DamageMeterType, Enum.DamageMeterSessionType
            local guid = UnitGUID("player")
            ctx.character({ encounters = { damageMeter = { currentID = 2, sessions = {
                { sessionID = 1, name = "First", durationSeconds = 10, metrics = { [t.DamageDone] = {
                    { sourceGUID = guid, name = "Tester", combatSpells = { { spellID = 5, totalAmount = 50 } } } } } },
                { sessionID = 2, name = "Second", durationSeconds = 5, metrics = { [t.DamageDone] = {
                    { sourceCreatureID = 99, name = "Ally", combatSpells = { { spellID = 7, totalAmount = 20 } } },
                    { sourceGUID = guid, name = "Tester", combatSpells = { { spellID = 5, totalAmount = 25 }, { spellID = 6, totalAmount = 5 } } } },
                    [t.HealingDone] = { { sourceGUID = guid, name = "Tester", totalAmount = 11 } } } },
            } } } })
            local ids = api.GetAvailableCombatSessions()
            local current = api.GetCombatSessionFromType(k.Current, t.Dps)
            local overall = api.GetCombatSessionFromType(k.Overall, t.DamageDone)
            local spells = api.GetCombatSessionSourceFromType(k.Overall, t.DamageDone, guid)
            local creature = api.GetCombatSessionSourceFromID(2, t.DamageDone, nil, 99)
            local a = J(#ids, ids[1].name, ids[2].durationSeconds, current.totalAmount, current.maxAmount, current.combatSources[1].amountPerSecond,
                current.combatSources[1].isLocalPlayer, overall.durationSeconds, overall.totalAmount, overall.maxAmount, #overall.combatSources,
                spells.totalAmount, spells.maxAmount, #spells.combatSpells, spells.combatSpells[1].spellID, creature.totalAmount)
            current.combatSources[1].totalAmount = 888
            return J(a, api.GetCombatSessionFromID(2, t.DamageDone).combatSources[1].totalAmount, api.GetCombatSessionFromType(k.Current, t.Hps).totalAmount,
                api.GetCombatSessionSourceFromID(1, t.DamageDone, nil, 99).totalAmount, #api.GetCombatSessionFromID(99, t.DamageDone).combatSources)
        end, client), "returned [2|First|5|50|30|6|true|15|100|80|2|80|75|2|5|20|30|11|0|0]")
    end
end)

test("raid fixture: active time advances and resetting clears sessions without disabling the meter", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api, t, k = C_DamageMeter, Enum.DamageMeterType, Enum.DamageMeterSessionType
            ctx.character({ encounters = { damageMeter = { available = false, failureReason = "Restricted" } } })
            local disabled = J(api.IsDamageMeterAvailable())
            local got = watch("DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_RESET")
            ctx.character({ encounters = { damageMeter = { currentID = 7, running = true, sessions = {
                { sessionID = 7, durationSeconds = 8, metrics = { [t.DamageDone] = { { sourceCreatureID = 4, totalAmount = 60 } } } },
            } } } })
            ctx.advance(2)
            local a = J(api.GetSessionDurationSeconds(k.Current), api.GetCombatSessionFromType(k.Current, t.DamageDone).combatSources[1].amountPerSecond)
            api.ResetAllCombatSessions()
            return J(disabled, a, api.IsDamageMeterAvailable(), #api.GetAvailableCombatSessions(), api.GetSessionDurationSeconds(k.Current) == nil,
                api.GetCombatSessionFromType(k.Overall, t.DamageDone).totalAmount, table.concat(got, ","))
        end, client), "returned [false|Restricted|10|6|true|0|true|0|DAMAGE_METER_CURRENT_SESSION_UPDATED,DAMAGE_METER_COMBAT_SESSION_UPDATED|0|7,DAMAGE_METER_RESET]")
    end
end)

test("raid fixture: encounter catalog, per-trigger overrides, sound handles and clearing", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EncounterEvents
            ctx.character({ encounters = { eventInfo = { { encounterEventID = 44, spellID = 80, enabled = false },
                { encounterEventID = 45, spellID = 81 } }, events = { { id = 2, duration = 8 } } } })
            local ids, info = api.GetEventList(), api.GetEventInfo(44)
            info.spellID = 1
            local a = J(#ids, ids[2], api.HasEventInfo(44), api.HasEventInfo(2), api.GetEventInfo(44).spellID, info.enabled, api.GetEventInfo(99) == nil)
            local text, bar = Enum.EncounterEventColorTrigger.TextWarning, Enum.EncounterEventColorTrigger.TimelineEvent
            api.SetEventColor(44, text, CreateColor(.5, 0, 1))
            api.SetEventColor(44, bar, CreateColor(.25, 0, 1))
            local sound = Enum.EncounterEventSoundTrigger.OnTextWarningShown
            api.SetEventSound(44, sound, { file = 77, channel = 0, volume = .4 })
            local copy = api.GetEventSound(44, sound)
            copy.file = 0
            local b = J(api.GetEventColor(44, text).r, api.GetEventColor(44, bar).r, api.GetEventSound(44, sound).file,
                api.GetEventSound(45, sound) == nil, api.PlayEventSound(44, sound) > 0)
            api.SetEventSound(44, sound, nil)
            api.SetEventColor(44, text, nil)
            return J(a, b, api.GetEventColor(44, text) == nil, api.GetEventColor(44, bar).r, api.GetEventSound(44, sound) == nil)
        end, client), "returned [2|45|true|false|80|false|true|0.5|0.25|77|true|true|true|0.25|true]")
    end
end)

test("encounter timeline: an existing duration follows pause, resume and expiry on both clients", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EncounterTimeline
            local changes = watch("ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED")
            local start = api.GetCurrentTime()
            local id = api.AddScriptEvent({ spellID = 1, iconFileID = 2, duration = 6 })
            local timer = api.GetEventTimer(id)
            ctx.advance(2)
            api.PauseScriptEvent(id)
            api.PauseScriptEvent(id)
            ctx.advance(8)
            local pause = J(timer:GetElapsedDuration(), timer:GetRemainingDuration(), timer:HasExpired(),
                api.HasPausedEvents(), api.GetEventTimeRemaining(id), api.GetEventCountBySource(1))
            api.ResumeScriptEvent(id)
            api.ResumeScriptEvent(id)
            ctx.advance(1)
            local resume = J(timer:GetElapsedDuration(), api.GetEventTimeElapsed(id), api.GetCurrentTime() - start, #changes)
            ctx.advance(4)
            api.PauseScriptEvent(id)
            return J(pause, resume, timer:HasExpired(), timer:GetRemainingDuration(), api.HasPausedEvents(), #api.GetSortedEventList())
        end, client), "returned [2|4|false|true|4|1|3|3|11|2|true|0|false|0]")
    end
end)

test("encounter timeline: filters, visible tracks, sort direction and copies follow remaining time", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EncounterTimeline
            ctx.character({ encounters = { highlightTime = 3, tracks = {
                { id = 1, type = 1, maximumDuration = 5, sortDirection = 0 },
                { id = 2, type = 0, maximumDuration = 30 },
            }, events = {
                { id = 9, duration = 8 }, { id = 2, duration = 4, blocked = true, color = { r = 0.5, g = 0, b = 1 } },
                { id = 7, duration = 20, elapsed = 18 }, { id = 5, duration = 1, elapsed = 1 },
            } } })
            local list = api.GetTrackList()
            list[1].maximumDuration = 99
            api.PauseScriptEvent(7)
            local a = J(api.HasVisibleEvents(), api.GetEventCountBySource(0), api.GetTrackMaxEventDuration(1),
                api.GetTrackType(2), api.GetTrackInfo(1).id, api.GetEventHighlightTime(), api.GetEventColor(2).r,
                api.IsEventBlocked(2), api.GetEventState(7), J(api.GetEventTrack(7)))
            local b = J(table.concat(api.GetSortedEventList(1), ","), table.concat(api.GetSortedEventList(nil, 3), ","),
                table.concat(api.GetSortedEventList(nil, nil, false, false), ","))
            ctx.advance(4)
            return J(a, b, J(api.GetEventTrack(9)), table.concat(api.GetSortedEventList(), ","), api.GetEventTimer(99) == nil)
        end, client), "returned [true|4|5|0|1|3|0.5|true|0|1|2|7|7|5,7,2,9|1|1|9|true]")
    end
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

for _,toc in ipairs({ERA,FOREVER}) do
    test("modified click catalog: "..toc.." uses client order across rebinds",function()
        T.eq(ok(9,function(ctx)
            local n=GetNumModifiedClickActions()
            local second=GetModifiedClickAction(2)
            local before=GetModifiedClick(second)
            SetModifiedClick(second,"META")
            SetModifiedClick("CUSTOM","CTRL")
            return J(n,second,before,GetModifiedClick(GetModifiedClickAction(2)),GetNumModifiedClickActions(),
                GetModifiedClickAction(n),GetModifiedClickAction(0)==nil,GetModifiedClickAction(n+1)==nil)
        end,toc),toc==ERA and "returned [17|FOCUSCAST|NONE|META|17|SHOWMULTICASTFLYOUT|true|true]"
            or "returned [20|EXPANDTOOLTIP|SHIFT|META|20|SHOWMULTICASTFLYOUT|true|true]")
    end)
    test("modified click catalog: "..toc.." side-specific Meta follows replacement input",function()
        T.eq(ok(9,function(ctx)
            SetModifiedClick("CHATLINK","META-BUTTON1")
            local function sample(keys)
                ctx.character({input={keys=keys}})
                return J(IsLeftMetaKeyDown(),IsRightMetaKeyDown(),IsMetaKeyDown(),IsKeyDown("META"),IsModifiedClick("CHATLINK"))
            end
            return J(sample({"lmeta"}),sample({"RMETA"}),sample({}))
        end,toc),"returned [true|false|true|true|true|false|true|true|true|true|false|false|false|false|false]")
    end)
end

test("specialization queries: index and ID share role enums across tab changes", function()
    withRealData()
    local function f(ctx)
        local roles = Enum.LFGRole
        ctx.character({ talents = { tabs = {
            { id = 1491, name = "Shield", role = "TANK", talents = {} },
            { id = 71, name = "Light", role = "HEALER", talents = {} },
            { id = 90, name = "Fire", role = "DAMAGER", talents = {} },
        } } })
        local first = J(GetSpecializationNameForSpecID(1491, 2), GetSpecializationRoleByID(1491),
            GetSpecializationRoleEnum(1) == roles.Tank, GetSpecializationRoleEnumByID(71) == roles.Healer,
            GetSpecializationRoleEnum(3) == roles.Damage, GetSpecializationRoleEnumByID(1) == nil,
            GetSpecializationRoleEnum(71) == nil, GetSpecializationNameForSpecID(99999) == nil)
        ctx.character({ talents = { tabs = { { id = 71, name = "Changed", role = "TANK", talents = {} } } } })
        return J(first, GetSpecializationNameForSpecID(71), GetSpecializationRoleEnumByID(71) == roles.Tank,
            GetSpecializationRoleByID(90) == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [Shield|TANK|true|true|true|true|true|true|Changed|true|true]")
    end
end)

test("specialization queries: captured rows exclude redacted names, stale builds and unmatched IDs", function()
    withRealData()
    T.eq(ok(9, function()
        return J(GetSpecializationNameForSpecID(164), GetSpecializationNameForSpecID(361),
            GetSpecializationNameForSpecID(161) == nil, GetSpecializationRoleByID(161),
            GetSpecializationRoleEnumByID(161) == nil, GetSpecializationNameForSpecID(1491) == nil)
    end, ERA), "returned [Fury|Beast Mastery|true|NONE|true|true]")
    T.eq(ok(9, function()
        return J(GetSpecializationNameForSpecID(1491), GetSpecializationRoleByID(1491),
            GetSpecializationRoleEnumByID(1491) == nil,
            GetSpecializationNameForSpecID(1482) == nil, GetSpecializationNameForSpecID(164) == nil)
    end, FOREVER), "returned [nil|nil|true|true|true]") -- 1491 was captured on 71427, before the 71542 pin
end)

test("specialization queries: the reverse index accepts current literal rows only", function()
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true,
        gameData = true, level8 = true, level9 = true })
    local build = st.surface.build
    FAKE_MEASURED(st, { GetSpecializationInfoForClassID = {
        ["1,1"] = { build = build, n = 9, v = { ["1"] = 90001, ["2"] = "Example", ["5"] = "DAMAGER" } },
        ["2,1"] = { build = build, n = 9, v = { ["1"] = 90002, ["2"] = { redacted = true, len = 7 }, ["5"] = "NONE" } },
        ["3,1"] = { build = "1.60.1.71427", n = 9, v = { ["1"] = 90003, ["2"] = "Old", ["5"] = "DAMAGER" } },
    } })
    T.eq(GetSpecializationNameForSpecID(90001), "Example")
    T.eq(GetSpecializationRoleByID(90001), "DAMAGER")
    T.eq(GetSpecializationRoleEnumByID(90001), Enum.LFGRole.Damage)
    T.eq(GetSpecializationNameForSpecID(90002), nil)
    T.eq(GetSpecializationRoleByID(90002), "NONE")
    T.eq(GetSpecializationRoleEnumByID(90002), nil)
    T.eq(GetSpecializationNameForSpecID(90003), nil)
    T.eq(GetSpecializationRoleByID(90003), nil)
    T.eq(GetSpecializationRoleEnumByID(90003), nil)
    T.eq(GetSpecializationNameForSpecID(164), nil)
end)

test("talent state: specializations, groups, tiers and loot selection share explicit state", function()
    local function f(ctx)
        ctx.character({ player = { level = 20 }, talents = { groups = 2, unspent = 3, tiers = { { level = 15, column = 2 }, { level = 30 } },
            tabs = { { id = 71, name = "Arms", talents = { { rank = 2 } } },
                { id = 72, name = "Fury", role = "DAMAGER", masterySpells = { 33, 44 }, talents = {} } } } })
        local c = C_SpecializationInfo
        local spells = c.GetSpecializationMasterySpells(2)
        spells[1] = 0
        local _, name, _, _, role = GetSpecializationInfoForSpecID(72)
        c.SetActiveSpecGroup(2); c.SetActiveSpecGroup(3)
        local set = c.SetSpecialization or SetSpecialization
        set(2); set(9)
        SetLootSpecialization(71)
        local first = J(c.GetActiveSpecGroup(), c.GetSpecialization(), name, role, table.concat(c.GetSpecializationMasterySpells(2), ","),
            GetSpecializationInfoForSpecID(999) == nil, GetLootSpecialization(), GetNumUnspentTalents(), J(GetTalentTierInfo(1)), GetTalentTierInfo(2))
        SetLootSpecialization(0)
        return J(first, GetLootSpecialization())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [2|2|Fury|DAMAGER|33,44|true|71|3|true|2|15|false|nil|30|0]")
    end
end)

test("talent state: loot specialization capability is separate from the selected loot spec", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local idle = HasLootSpecializations()
            ctx.character({ talents = { hasLootSpecializations = true, tabs = { { id = 71, name = "Arms" } } } })
            local enabled = HasLootSpecializations()
            SetLootSpecialization(71)
            local chosen = GetLootSpecialization()
            ctx.character({ talents = { hasLootSpecializations = false } })
            return J(idle, enabled, chosen, HasLootSpecializations())
        end, client), "returned [false|true|71|false]")
    end
end)

test("talent state: preview enforces prerequisites and point budget before reset or learn", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ talents = { unspent = 2, tabs = { { name = "Arms", talents = {
            { tier = 1, column = 2, rank = 1, maxRank = 2 },
            { tier = 2, column = 1, maxRank = 3, prereqs = { { tier = 1, column = 2 } } } } } } } })
        AddPreviewTalentPoints(1, 2, 1)
        local before = J(GetGroupPreviewTalentPointsSpent(false, 1), GetTalentPrereqs(1, 2))
        AddPreviewTalentPoints(1, 1, 1); AddPreviewTalentPoints(1, 2, 1); AddPreviewTalentPoints(1, 2, 1)
        local preview = J(GetPreviewTalentPointsSpent(1), select(5, GetTalentInfo(1, 2)), select(8, GetTalentInfo(1, 2)), GetUnspentTalentPoints())
        ResetGroupPreviewTalentPoints(false, 1)
        local reset = GetPreviewTalentPointsSpent(1)
        AddPreviewTalentPoints(1, 1, 1); AddPreviewTalentPoints(1, 2, 1); LearnPreviewTalents(false)
        return J(before, preview, reset, GetPreviewTalentPointsSpent(1), select(5, GetTalentInfo(1, 2)), GetUnspentTalentPoints(), GetTalentPrereqs(1, 2))
    end, ERA), "returned [0|1|2|false|2|0|1|2|0|0|1|0|1|2|true]")
end)

test("talent state: trait lookups keep config and tree IDs distinct and isolate returned data", function()
    local function f(ctx)
        ctx.character({ traits = { configs = { [4] = { type = 3, systemID = 9, treeIDs = { 7 },
            subTrees = { [19] = { ID = 19, isActive = true } }, currencies = { [7] = { { quantity = 8 } } } },
            [2] = { type = 3, systemID = 8, treeIDs = { 6 } } }, trees = { [7] = { hash = { 51, 22 } } } } })
        local c = C_Traits
        c.GetTreeHash(7)[1] = 0
        c.GetTreeCurrencyInfo(4, 7, true)[1].quantity = 0
        return J(c.GetConfigIDBySystemID(9), c.GetConfigIDBySystemID(1) == nil, table.concat(c.GetConfigsByType(3), ","),
            #c.GetConfigsByType(1), c.GetTreeHash(7)[1], c.GetTreeCurrencyInfo(4, 7, true)[1].quantity,
            #c.GetTreeCurrencyInfo(2, 7, false), c.GetSubTreeInfo(4, 19).isActive, c.GetSubTreeInfo(2, 19) == nil, c.GetLoadoutSerializationVersion())
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [4|true|2,4|0|51|8|0|true|true|2]") end
end)

test("talent state: saved builds stage separately from the active combat config and support rollback", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ traits = { activeConfigID = 1, starterBuild = true, combatConfigs = { 1 }, configs = {
            [1] = { specID = 71, nodes = { [3] = { activeRank = 1 } }, currencies = { [9] = { { quantity = 3 } } } },
            [2] = { specID = 71, heroSpecID = 44, nodes = { [3] = { activeRank = 2 } }, currencies = { [9] = { { quantity = 2 } } } },
            [3] = { specID = 72 } } } })
        local t, c = C_Traits, C_ClassTalents
        local ready = c.LoadConfig(2, false)
        local first = J(ready, t.ConfigHasStagedChanges(1), t.GetNodeInfo(1, 3).activeRank, t.GetTreeCurrencyInfo(1, 9, false)[1].quantity,
            t.GetTreeCurrencyInfo(1, 9, true)[1].quantity, t.RollbackConfig(1), t.GetNodeInfo(1, 3).activeRank, c.LoadConfig(3, false))
        c.LoadConfig(2, false)
        t.CommitConfig(1)
        c.UpdateLastSelectedSavedConfigID(71, 2)
        local selected = c.GetLastSelectedSavedConfigID(71)
        c.UpdateLastSelectedSavedConfigID(71, nil)
        return J(first, t.GetNodeInfo(1, 3).activeRank, c.GetActiveConfigID(), c.GetActiveHeroTalentSpec(), c.GetHasStarterBuild(),
            c.GetStarterBuildActive(), selected, c.GetLastSelectedSavedConfigID(71) == nil, C_SpecializationInfo.GetCombatConfigIDForSpecGroup(1),
            (c.LoadConfig(2, false)))
    end, FOREVER), "returned [3|true|2|2|3|true|1|0|2|1|44|true|false|2|true|1|1]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("trait edits: " .. toc .. " bounded ranks, currencies and selection changes stage separately", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ traits = { configs = { [1] = { treeIDs = { 7 }, nodes = {
                [11] = { entryIDs = { 101 }, maxRanks = 3, costs = { { ID = 5, amount = 1 } } },
                [12] = { entryIDs = { 102, 103 }, activeEntry = { entryID = 102, rank = 1 }, ranksPurchased = 1 } },
                currencies = { [7] = { { traitCurrencyID = 5, quantity = 2, spent = 0 } } } } }, trees = { [7] = { nodes = { 11, 12 } } } } })
            local t = C_Traits
            local a = J(t.CanPurchaseRank(1, 11, 101), t.PurchaseRank(1, 11), t.PurchaseRank(1, 11), t.PurchaseRank(1, 11),
                t.SetSelection(1, 12, 199), t.SetSelection(1, 12, 103))
            local plus, minus, swaps = t.GetStagedChanges(1)
            local b = J(plus[1], #minus, swaps[1], t.GetStagedChangesCost(1)[1].amount, t.GetTreeCurrencyInfo(1, 7, true)[1].quantity,
                t.GetTreeCurrencyInfo(1, 7, false)[1].quantity, t.CommitConfig(1), t.GetNodeInfo(1, 12).activeEntry.entryID)
            return J(a, b, t.CanRefundRank(1, 11), t.RefundRank(1, 11), t.GetStagedChangesCost(1)[1].amount,
                t.RollbackConfig(1), t.GetNodeInfo(1, 11).ranksPurchased, t.GetStagedChanges(1) == nil)
        end, toc), "returned [true|true|true|false|false|true|11|0|12|2|2|0|true|103|true|true|-1|true|2|true]")
    end)
    test("trait edits: " .. toc .. " tree metadata, requirements and selective resets", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ traits = { configs = { [3] = { systemID = 8, variationID = 4, flags = 11, widgetSetID = 71,
                treeIDs = { 7 }, nodes = { [11] = { maxRanks = 2, entryIDs = { 20 } }, [12] = { requires = { 11 }, costs = { { ID = 4, amount = 1 } } } },
                currencies = { [7] = { { traitCurrencyID = 4, quantity = 2 } } } } }, trees = { [7] = { nodes = { 11, 12 } } },
                entries = { [20] = { descriptions = { "First", "Second" } } }, conditions = { [17] = { isMet = true } },
                traitCurrencies = { [4] = { flags = 1, type = 2, currencyTypesID = 3, icon = 4 } } } })
            local t = C_Traits
            local a = J(t.GetConfigIDByTreeID(7), t.GetSystemIDByTreeID(7), t.GetConfigVariationID(8), t.GetTraitSystemFlags(3),
                t.GetTraitSystemWidgetSetID(3), t.GetConditionInfo(3, 17).isMet, t.GetTraitDescription(20, 2), t.GetTraitCurrencyInfo(4))
            return J(a, t.PurchaseRank(3, 12), t.TryPurchaseToNode(3, 12), t.GetNodeInfo(3, 11).ranksPurchased, t.GetNodeCost(3, 12)[1].ID,
                t.ResetTreeByCurrency(3, 7, 4), t.GetNodeInfo(3, 12).ranksPurchased, t.GetNodeInfo(3, 11).ranksPurchased,
                t.ResetTree(3, 7), t.ConfigHasStagedChanges(3))
        end, toc), "returned [3|8|4|11|71|true|Second|1|2|3|4|false|true|2|4|true|0|2|true|false]")
    end)
end

test("trait edits: Forever saved loadouts stay independent from active and preview builds", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ traits = { activeConfigID = 1, configs = { [1] = { specID = 71, nodes = { [4] = { entryIDs = { 11 }, maxRanks = 2 } } } } } })
        local c, t = C_ClassTalents, C_Traits
        local a = J(c.CanCreateNewConfig(), c.RequestNewConfig("One"), c.CanChangeTalents())
        local id = c.GetConfigIDsBySpecID(71)[1]
        c.SetUsesSharedActionBars(id, true)
        local b = J(c.IsConfigPopulated(id), c.RenameConfig(id, "Two"), t.GetConfigInfo(id).usesSharedActionBars,
            t.PurchaseAllRanks(1, 4, false), (c.CanChangeTalents()), c.CommitConfig(id), t.GetNodeInfo(id, 4).ranksPurchased)
        local entries = { { nodeID = 4, selectionEntryID = 11, ranksPurchased = 1, ranksGranted = 0 } }
        c.InitializeViewLoadout(71, 40)
        local v = J(c.ViewLoadout(entries, "preview"), t.GetNodeInfo(-3, 4).activeRank, t.GetNodeInfo(1, 4).activeRank,
            (c.ImportLoadout(1, entries, "Third", "import")))
        c.SwitchToLoadoutByName("Third")
        c.UpdateLastSelectedSavedConfigID(71, id)
        return J(a, b, v, t.GetNodeInfo(1, 4).activeRank, c.DeleteConfig(1), c.DeleteConfig(id), c.GetLastSelectedSavedConfigID(71) == nil,
            #c.GetConfigIDsBySpecID(71))
    end, FOREVER), "returned [true|true|false|true|nil|true|true|true|true|true|true|2|true|1|2|true|1|false|true|true|1]")
end)

test("trait edits: Forever hero and starter data follow specialization, currency and inspect state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ talents = { tabs = { { id = 71, name = "A" }, { id = 72, name = "B" } } }, traits = { activeConfigID = 1,
            configs = { [1] = { specID = 71, currencies = { [3] = { { traitCurrencyID = 4, quantity = 2 }, { traitCurrencyID = 5, quantity = 1 } } } },
                [2] = { specID = 72 } }, combatConfigs = { 1, 2 }, starterBuild = true, starterPurchases = { { nodeID = 9, entryID = 10 } },
            heroSpecs = { [71] = { subTreeIDs = { 17, 18 }, requiredPlayerLevel = 40 } }, inspect = { target = "target", importString = "preview" },
            traitCurrencies = { [4] = { pool = "class", max = 12, sourcedMax = 10, achievements = { [15] = 3 } }, [5] = { pool = "hero" } } } })
        local c, t = C_ClassTalents, C_Traits
        local ids, level = c.GetHeroTalentSpecsForClassSpec()
        local a = J(ids[2], level, J(c.HasUnspentTalentPoints()), J(c.HasUnspentHeroTalentPoints()), t.GetMaxAvailableTraitCurrency(4, true),
            t.GetTraitCurrencyForAchievement(4, 15), t.HasValidInspectData(), t.GenerateInspectImportString("target"), c.GetNextStarterBuildPurchase())
        c.SetStarterBuildActive(true)
        local active = c.GetStarterBuildActive()
        c.SwitchToSpecializationByName("B")
        local second = c.GetActiveConfigID()
        c.SwitchToSpecializationByIndex(1)
        return J(a, active, second, c.GetActiveConfigID())
    end, FOREVER), "returned [18|40|true|2|0|true|1|10|3|true|preview|9|10|true|2|1]")
end)

for _, toc in ipairs({ERA, FOREVER}) do
    test("pet inventory: " .. toc .. " assist changes the selected mode without switching the attack slot", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ pet = { name = "Paws", actions = {
                {name="PET_MODE_ASSIST"}, {name="PET_MODE_PASSIVE", active=true}, {name="PET_ACTION_ATTACK", active=true}
            } } })
            local function active(i) return (select(4, GetPetActionInfo(i))) end
            local got = watch("PET_BAR_UPDATE")
            C_PetInfo.PetAssistMode()
            C_PetInfo.PetAssistMode()
            local before = J(active(1), active(2), active(3))
            PetPassiveMode()
            ctx.advance(0)
            return J(before, active(1), active(2), active(3), #got)
        end, toc), "returned [true|false|true|false|true|true|2]")
    end)
end

test("pet inventory: Era assist is available for usable pets with an assist action", function()
    T.eq(ok(9, function(ctx)
        local idle = IsPetAssistAvailable()
        ctx.character({ pet = { name="Paws", actions = { {name="PET_MODE_PASSIVE"} } } })
        local passive = IsPetAssistAvailable()
        ctx.character({ pet = { name="Paws", actions = { {name="PET_MODE_ASSIST"} } } })
        local assist = IsPetAssistAvailable()
        ctx.character({ pet = { name="Paws", dead=true, actions = { {name="PET_MODE_ASSIST"} } } })
        return J(idle, passive, assist, IsPetAssistAvailable())
    end, ERA), "returned [false|false|true|false]")
end)

test("pet inventory: legacy pet lifetime and mode commands follow active state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ pet = { name="Old", canRename=true, canAbandon=true, actions = {
            {name="PET_MODE_AGGRESSIVE"}, {name="PET_MODE_DEFENSIVE"}, {name="PET_MODE_ASSIST"}, {name="PET_ACTION_WAIT"}
        } } })
        local function active(i) return (select(4, GetPetActionInfo(i))) end
        local before = J(PetCanBeDismissed(), PetCanBeRenamed(), PetCanBeAbandoned())
        PetRename("New")
        PetAggressiveMode()
        local one = active(1)
        PetDefensiveMode()
        local two = active(2)
        PetAssistMode()
        PetWait()
        local middle = J(UnitName("pet"), PetCanBeRenamed(), one, two, active(3), active(4))
        PetAbandon()
        return J(before, middle, UnitExists("pet"), PetCanBeDismissed())
    end, ERA), "returned [true|true|true|New|false|true|true|true|true|false|false]")
end)

test("pet inventory: Forever defensive-assist selects its own mode through either entry point", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ pet = { name="Paws", actions = {
            {name="PET_DEFENSIVE", isToken=true, active=true}, {name="PET_DEFENSIVEASSIST", isToken=true},
            {name="PET_ACTION_ATTACK", active=true}
        } } })
        local function active(i) return (select(4, GetPetActionInfo(i))) end
        local got = watch("PET_BAR_UPDATE")
        PetDefensiveAssistMode()
        CastPetAction(2)
        local first = J(active(1), active(2), active(3))
        PetDefensiveMode()
        CastPetAction(2)
        ctx.advance(0)
        return J(first, active(1), active(2), active(3), #got)
    end, FOREVER), "returned [false|true|true|false|true|true|3]")
end)

test("pet inventory: Era unlearn confirmation charges once and preserves pet commands", function()
    T.eq(ok(9, function(ctx)
        local pet = { name="Paws", unlearnPending=true, unlearnCost=20, spells=1, totalPoints=8, usedPoints=3,
            actions={{name="PET_ACTION_ATTACK", isToken=true}, {name="Bite", spellID=17253}} }
        ctx.character({ pet=pet, money=19, talents={masterInRange=true} })
        ConfirmPetUnlearn()
        local blockedByCost = J(GetMoney(), PetHasSpellbook())
        ctx.character({ money=30, talents={masterInRange=false} })
        ConfirmPetUnlearn()
        local blockedByRange = J(GetMoney(), PetHasSpellbook())
        ctx.character({ talents={masterInRange=true} })
        local money, points = watch("PLAYER_MONEY"), watch("UNIT_PET_TRAINING_POINTS")
        ConfirmPetUnlearn()
        ConfirmPetUnlearn()
        return J(blockedByCost, blockedByRange, GetMoney(), PetHasSpellbook(), GetPetActionInfo(2) == nil,
            (GetPetActionInfo(1)), UnitName("pet"), #money, #points, points[1], J(GetPetTrainingPoints()))
    end, ERA), "returned [19|true|30|true|10|false|true|PET_ACTION_ATTACK|Paws|1|1|UNIT_PET_TRAINING_POINTS|pet|8|0]")
end)

test("pet inventory: move targeting, diet, action ids and map pins use separate state", function()
    T.eq(ok(9, function(ctx)
        local p = C_PetInfo
        local idle = J(p.IsPetOrderMoveToPending(), p.CanPetEatItem(9), p.GetPetUIModelSceneID())
        ctx.character({ pet = { name = "Rex", uiModelSceneID = 32, edibleItems = {[9]=true},
            actions = { [4] = { actionID=111, spellID=55, passive=true } } },
            location = {maps = {[4]={petTamers={{name="Tamer",areaPoiID=89,position={x=.1,y=.5}}}}}} })
        local got = watch("PET_ORDER_MOVE_TO_PENDING_CHANGED")
        PetMoveTo()
        PetMoveTo()
        local pending = p.IsPetOrderMoveToPending()
        PetFollow()
        ctx.advance(0)
        local pin = p.GetPetTamersForMap(4)[1]
        pin.position.x = 99
        return J(idle, pending, p.IsPetOrderMoveToPending(), table.concat(got, ";"), p.CanPetEatItem(9), p.CanPetEatItem(8),
            p.GetPetUIModelSceneID(), p.GetSpellForPetAction(111), p.GetSpellForPetAction(4), p.IsPetActionPassive(111),
            p.IsPetActionPassive(4), #p.GetPetTamersForMap(5), p.GetPetTamersForMap(4)[1].position:GetXY())
    end, FOREVER), "returned [false|false|0|true|false|PET_ORDER_MOVE_TO_PENDING_CHANGED|true;PET_ORDER_MOVE_TO_PENDING_CHANGED|false|true|false|32|55|nil|true|false|0|0.1|0.5]")
end)

test("pet inventory: numbered commands update only the selected pet, including a stable mirror", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ pet = { name="Active", petNumber=10, canRename=true, canAbandon=true } })
        ctx.state({ stable = { [1]={name="Active", petNumber=10}, [3]={name="Other", petNumber=20} } })
        local p, s = C_PetInfo, C_StableInfo
        p.PetAbandon(21)
        p.PetRename("Renamed", 20)
        local other = J(UnitName("pet"), s.GetStablePetInfo(3).name)
        p.PetRename("First")
        p.PetRename("Second")
        p.PetAbandon(20)
        local active = J(UnitName("pet"), s.GetStablePetInfo(1).name, s.GetStablePetInfo(3) == nil)
        p.PetAbandon()
        return J(other, active, UnitExists("pet"), s.GetStablePetInfo(1) == nil)
    end, FOREVER), "returned [Active|Renamed|First|First|true|false|true]")
end)

test("level 9 character: companion unit queries and a temporary pet timer use character state", function()
    local function f(ctx)
        local idle = J(UnitBattlePetSpeciesID("target") == nil, UnitIsOtherPlayersBattlePet("target"),
            UnitCanPetBattle("player", "target"), GetPetTimeRemaining() == nil)
        ctx.character({
            player = { canPetBattle = true },
            target = { name = "Companion", battlePetSpeciesID = 42, otherPlayersBattlePet = true },
            focus = { name = "Challenger", canPetBattle = true },
            pet = { name = "Temporary", expiresAt = GetTime() + 3 },
        })
        local active = J(UnitBattlePetSpeciesID("target"), UnitIsOtherPlayersBattlePet("target"),
            UnitCanPetBattle("player", "focus"), UnitCanPetBattle("player", "target"),
            UnitCanPetBattle("player", "player"), GetPetTimeRemaining())
        ctx.advance(1)
        local remaining = GetPetTimeRemaining()
        ctx.advance(3)
        local expired = GetPetTimeRemaining()
        PetDismiss()
        return J(idle, active, remaining, expired, GetPetTimeRemaining() == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|false|false|true|42|true|true|false|false|3000|2000|0|true]")
    end
end)

test("pet state: active unit and stable slots follow each client's food and info shapes", function()
    local function f(ctx)
        ctx.character({ pet = { name = "Paws", level = 42, icon = 99, spells = 2, familyName = "Cat", loyaltyName = "Best Friend",
            happiness = 3, damagePercentage = 125, loyaltyRate = 2, totalPoints = 50, usedPoints = 12, foodTypes = { "Meat", "Fish" } },
            target = { name = "Wild", battlePetType = 7 } })
        ctx.state({ stable = { [2] = { name = "Howl", level = 18, familyName = "Wolf", icon = 17, loyaltyName = "Faithful",
            foodTypes = { "Meat" }, callSpellID = 111 } } })
        local food, stored, active
        if C_StableInfo.GetStablePetInfo then
            local p = C_StableInfo.GetStablePetInfo(2)
            local items = C_PetInfo.GetPetFoodTypes()
            items[1], p.name = "bad", "bad"
            food = J(table.concat(C_PetInfo.GetPetFoodTypes(), ","), table.concat(C_StableInfo.GetStablePetFoodTypes(2), ","))
            stored = J(p.slotID, p.icon, C_StableInfo.GetStablePetInfo(2).name, p.level, p.familyName, p.loyaltyName)
            active = C_StableInfo.GetStablePetInfo(1).name
        else
            food = J(table.concat({ GetPetFoodTypes() }, ","), GetStablePetFoodTypes(2))
            stored = J(2, GetStablePetInfo(2))
            active = select(2, GetStablePetInfo(1))
        end
        local before = J(IsPetActive(), PetHasSpellbook(), GetPetIcon(), UnitBattlePetType("target"), active, food, stored,
            J((C_PetInfo.GetPetHappiness or GetPetHappiness)()), (C_PetInfo.GetPetLoyalty or GetPetLoyalty)(),
            J((C_PetInfo.GetPetTrainingPoints or GetPetTrainingPoints)()), GetCallPetSpellInfo(111))
        PetDismiss()
        return J(before, IsPetActive(), PetHasSpellbook(), UnitExists("pet"), (C_StableInfo.GetStablePetInfo or GetStablePetInfo)(99) == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true|99|7|Paws|Meat,Fish|Meat|2|17|Howl|18|Wolf|Faithful|3|125|2|Best Friend|50|12|2|Howl|false|false|false|true]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local client = toc == ERA and "Era" or "Forever"
    test("journal collection: " .. client .. " filtered indices, unfiltered counts and pet identity", function()
        T.eq(ok(9, function(ctx)
            local j = C_PetJournal
            ctx.state({ petJournal = { pets = {
                { petID = "A", name = "Wolf", level = 2, speciesID = 7, creatureID = 40, itemID = 444, displayID = 19, maxXp = 55, link = "wolf" },
                { petID = "B", name = "Wolf", level = 9, speciesID = 7, creatureID = 40 },
                { name = "Fox", speciesID = 8, creatureID = 42, canBattle = false, link = "fox" },
            } } })
            j.SetPetSortParameter(LE_SORT_BY_LEVEL)
            local first = j.GetPetInfoByIndex(1)
            j.SetCustomName("A", "Scout")
            j.SetSearchFilter("scout")
            local _, guid = j.FindPetIDByName("Scout")
            local pet = j.GetPetInfoTableByPetID("A")
            pet.customName = "copy"
            local a = J(first, j.GetPetSortParameter(), guid, j.GetPetInfoByIndex(1), j.IsUsingDefaultFilters(),
                pet.petLevel, pet.maxXP, j.GetPetInfoTableByPetID("A").customName, #j.GetOwnedPetIDs(), j.GetNumCollectedInfo(7))
            j.SetDefaultFilters()
            local b = J(j.IsUsingDefaultFilters(), j.GetNumPetSources(), j.GetNumPetTypes(), j.GetNumPetsInJournal(40))
            j.SetSearchFilter("Fox")
            local species = j.GetPetInfoTableBySpeciesID and j.GetPetInfoTableBySpeciesID(8)
            return J(a, b, j.GetBattlePetLink("A"), j.GetNonBattlePetLinkByIndex(1), species and species.name, select(13, j.GetPetInfoByItemID(444)))
        end, toc), "returned [B|2|A|A|false|2|55|Scout|2|2|3|true|12|10|3|2|wolf|fox|" .. (toc == ERA and "nil" or "Fox") .. "|7]")
    end)
    test("journal collection: " .. client .. " slot swaps carry ability choices and respect locks", function()
        T.eq(ok(9, function(ctx)
            local j = C_PetJournal
            ctx.state({ petJournal = { pets = {
                { petID = "A", level = 7, speciesID = 7, abilities = {
                    { abilityID = 11, level = 1, icon = 888, name = "Rush", petType = 2 },
                    { abilityID = 12, level = 2 }, { abilityID = 13, level = 3 }, { abilityID = 14, level = 6 }, { abilityID = 15, level = 8 } } },
                { petID = "B", level = 3, speciesID = 8 }, { petID = "C", speciesID = 9, canBattle = false }
            }, team = { "A", "B" }, lockedSlots = { [3] = true } } })
            local ids, levels = {}, {}
            j.GetPetAbilityList(7, ids, levels)
            local list = j.GetPetAbilityListTable(7)
            list[1].level = 100
            local before = J(ids[4], levels[4], j.GetPetAbilityListTable(7)[1].level, j.GetPetAbilityInfo(11))
            j.SetAbility(1, 1, 14); j.SetAbility(1, 2, 15); j.SetAbility(1, 3, 11)
            j.SetPetLoadOutInfo(2, "A")
            j.SetPetLoadOutInfo(3, "A"); j.SetPetLoadOutInfo(1, "C")
            return J(before, j.GetPetLoadOutInfo(1), j.PetIsSlotted("B"), j.GetPetTeamAverageLevel(), select(5, j.GetPetLoadOutInfo(3)), j.GetPetLoadOutInfo(2))
        end, toc), "returned [14|6|1|Rush|888|2|B|true|5|true|A|14|0|0|false]")
    end)
    test("journal collection: "..client.." selecting the summoned GUID dismisses it",function()
        T.eq(ok(9,function(ctx)
            local j=C_PetJournal
            ctx.state({petJournal={pets={{petID="A",speciesID=7}}}})
            j.SummonPetByGUID("A")
            j.SummonPetByGUID("absent")
            local active=j.GetSummonedPetGUID()
            j.SummonPetByGUID("A")
            return active,j.GetSummonedPetGUID()==nil
        end,toc),"returned [A, true]")
    end)
    test("journal collection: " .. client .. " summoning, cursor, fanfares and removal guards", function()
        T.eq(ok(9, function(ctx)
            local j = C_PetJournal
            ctx.state({ petJournal = { pets = {
                { petID = "A", speciesID = 7, health = 0, maxHealth = 40, tradable = true, needsFanfare = true },
                { petID = "B", speciesID = 8, health = 30, maxHealth = 30, tradable = true, needsFanfare = true,
                    cooldown = { start = 2, duration = 5, enable = 1 } },
                { petID = "C", speciesID = 9, canRelease = true, tradable = true },
            }, team = { "C" }, randomFavoriteGUID = "Random" } })
            j.SetFavorite("B", 1)
            j.ClearFanfare("A")
            j.SummonRandomPet(true)
            j.DismissSummonedPet("A")
            local a = J(j.HasFavoritePets(), j.GetSummonedPetGUID(), j.GetNumPetsNeedingFanfare(), j.PetIsHurt("A"),
                select(2, j.GetPetSummonInfo("A")), j.GetPetCooldownByGUID("B"))
            j.ClearRecentFanfares()
            j.SetFavorite("B", 0)
            j.PickupPet("B")
            local b = J(j.HasFavoritePets(), j.PetNeedsFanfare("B"), GetCursorInfo())
            ClearCursor()
            j.PickupSummonRandomPet()
            j.ReleasePetByID("C"); j.CagePetByID("A"); j.CagePetByID("B")
            local c = J(j.GetSummonedPetGUID(), #j.GetOwnedPetIDs(), j.GetPetInfoByPetID("C"), ctx.state().petJournal.caged[1].petID, GetCursorInfo())
            ctx.state({ petJournal = { readOnly = true, pets = { { petID = "C", speciesID = 9, canRelease = true } } } })
            j.ReleasePetByID("C"); j.SetFavorite("C", 1)
            return J(a, b, c, j.IsJournalReadOnly(), j.PetIsFavorite("C"), #j.GetOwnedPetIDs())
        end, toc), "returned [true|B|1|true|1|2|5|1|false|false|battlepet|B|nil|2|9|B|battlepet|Random|true|false|1]")
    end)
    test("journal collection: " .. client .. " species displays and ability lookups survive filtering", function()
        T.eq(ok(9, function(ctx)
            local j = C_PetJournal
            ctx.state({ petJournal = { pets = { { petID = "A", speciesID = 7, isWild = true, displays = {
                { displayID = 77, probability = .3 }, { displayID = 78, probability = .7 } }, cardModelSceneID = 12, loadoutModelSceneID = 13 } } } })
            j.SetAllPetTypesChecked(false)
            j.SetHoveredBattlePet("A")
            j.SpellTargetBattlePet("A")
            local before = J(j.GetNumPets(), j.PetUsesRandomDisplay(7), j.GetNumDisplays(7), j.GetDisplayIDByIndex(7, 2),
                j.GetDisplayProbabilityByIndex(7, 2), j.GetDisplayIDByIndex(7, 3) == nil, ctx.state().petJournal.hovered)
            j.ClearHoveredBattlePet()
            return J(before, ctx.state().petJournal.hovered, ctx.state().petJournal.spellTarget, j.GetPetModelSceneInfoBySpeciesID(7))
        end, toc), "returned [0|true|2|78|0.7|true|A|nil|A|12|13]")
    end)
end

test("pet state: journal filters update indexed views but leave pet and species lookup intact", function()
    local function f(ctx)
        local j = C_PetJournal
        ctx.state({ petJournal = { pets = {
            { petID = "A", speciesID = 7, name = "Tiger", icon = 55, petType = 8, source = 1, customName = "Spot", level = 5, canBattle = true },
            { speciesID = 8, name = "Wolf", icon = 88, petType = 8, source = 2, canBattle = true },
            { petID = "B", speciesID = 9, name = "Cat", source = 2, petType = 7, level = 9, canBattle = false }
        }, team = { "A", "B" } } })
        local all = J(j.GetNumPets())
        j.SetFilterChecked(LE_PET_JOURNAL_FILTER_COLLECTED, false)
        local id, species, owned, _, _, _, _, name = j.GetPetInfoByIndex(1)
        local hidden = J(id, species, owned, name, j.GetPetInfoByIndex(2) == nil, j.GetPetInfoByPetID("A"), j.GetPetInfoBySpeciesID(7), j.GetPetTeamAverageLevel())
        j.SetDefaultFilters(); j.SetSearchFilter("sPo")
        local search = J(j.GetPetInfoByIndex(1), j.GetNumPets())
        j.ClearSearchFilter(); j.SetAllPetSourcesChecked(false); j.SetPetSourceChecked(2, true)
        local sources = J(j.GetNumPets())
        j.SetAllPetTypesChecked(false); j.SetPetTypeFilter(7, true)
        return J(all, hidden, search, sources, j.GetPetInfoByIndex(1), j.GetPetInfoBySpeciesID(91) == nil, j.GetNumPets())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [3|2|nil|8|false|Wolf|true|7|Tiger|7|A|1|1|2|1|B|true|1|1]")
    end
end)

test("pet turns: journal and battle share ability data and the old boolean battle flag blocks release", function()
    local function f(ctx)
        local j = C_PetJournal
        ctx.state({ petBattle = true, petBattleData = { abilities = { [7] = { name = "Roll", icon = 15, petType = 4 } } },
            petJournal = { pets = { { petID = "A", speciesID = 1, canRelease = true, petType = 2,
                abilities = { { abilityID = 9, name = "Wave" } } } } } })
        j.ReleasePetByID("A")
        local before = J(#j.GetOwnedPetIDs(), J(j.GetPetAbilityInfo(7)), select(7, C_PetBattles.GetAbilityInfoByID(9)) or "missing")
        ctx.state({ petBattle = false })
        j.ReleasePetByID("A")
        return J(before, #j.GetOwnedPetIDs())
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [1|Roll|15|4|2|0]")
    end
end)

test("pet turns: ability definitions survive closing and per-slot cooldowns do not", function()
    local function f(ctx)
        local b = C_PetBattles
        ctx.state({ petBattleData = { abilities = { [88] = { name = "Bite", icon = 12, maxCooldown = 2, description = "Hit",
            numTurns = 1, petType = 3, noStrongWeakHints = false, procTurns = { [5] = 1 }, modifications = { [6] = -2 },
            effects = { { { damage = 7 } } } } }, states = { BURN = 6 }, effectNames = { "damage", "variance" }, modifiers = { [3] = { [4] = 1.5 } } },
            petBattle = { [1] = { active = 1, { xp = 5, maxXP = 50, abilities = { { id = 88, cooldown = 2 }, 88 } } },
                [0] = { [0] = { states = { [6] = 0 } } } } })
        ctx.state({ petJournal = { pets = { { speciesID = 3, abilities = { { abilityID = 71, name = "Rush" } } } } } })
        local env = { retain = true }
        b.GetAllStates(env)
        local first = J(J(b.GetAbilityInfo(1, 1, 2)), J(b.GetAbilityState(1, 1, 1)), J(b.GetAbilityState(1, 1, 2)),
            J(b.GetXP(1, 1)), env.BURN, env.retain, b.GetStateValue(0, 0, 6), J(b.GetAllEffectNames()),
            b.GetAttackModifier(3, 4), b.GetAbilityEffectInfo(88, 1, 1, "damage"), b.GetAbilityProcTurnIndex(88, 5), b.GetAbilityStateModification(88, 6))
        ctx.state({ petBattle = false })
        return J(first, b.GetAttackModifier(4, 3), select(2, b.GetAbilityInfoByID(71)), b.GetAbilityInfo(1, 1, 1) == nil, b.GetAbilityInfoByID(88), b.GetAbilityInfoByID(99) == nil)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [88|Bite|12|2|Hit|1|3|false|false|2|0|true|0|0|5|50|6|true|0|damage|variance|1.5|7|1|-2|1|Rush|true|88|true]")
    end
end)

test("pet turns: action choice does not resolve a round or change the active pet", function()
    local function f(ctx)
        local b = C_PetBattles
        local team = { active = 1, { health = 10, abilities = { { id = 4, lockdown = 1 }, 5 } }, { health = 0 }, { health = 1 } }
        ctx.state({ petBattle = { [1] = team, [2] = { npc = true }, wild = true, state = 2, turnTime = 15, remaining = 9, skip = true } })
        b.UseAbility(1)
        local before = J(b.GetSelectedAction() == nil, b.CanPetSwapIn(1), b.CanPetSwapIn(2), b.CanPetSwapIn(3),
            b.IsPlayerNPC(2), b.IsWildBattle(), b.GetBattleState(), J(b.GetTurnTimeInfo()))
        b.UseAbility(2)
        local attack = J(b.GetSelectedAction())
        ctx.state({ petBattle = { [1] = team } })
        b.ChangePet(3)
        local swap = J(b.GetActivePet(1), b.GetSelectedAction())
        ctx.state({ petBattle = { trapAvailable = true, trapAbility = 90, wild = true } })
        b.UseTrap()
        local trap = J(b.GetPlayerTrapAbility(), (b.GetSelectedAction()))
        ctx.state({ petBattle = { skip = true } })
        b.SkipTurn()
        local skip = b.GetSelectedAction()
        b.ForfeitGame()
        return J(before, attack, swap, trap, skip, b.IsInBattle(), b.GetSelectedAction() == nil)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [true|false|false|true|true|true|2|9|15|1|2|1|2|3|90|3|4|false|true]")
    end
end)

test("pet turns: duel requests and report targets stay local and never open a battle", function()
    local function f(ctx)
        local b = C_PetBattles
        local frame, requested = CreateFrame("Frame")
        frame:RegisterEvent("PET_BATTLE_PVP_DUEL_REQUESTED")
        frame:SetScript("OnEvent", function(_, _, name) requested = name end)
        b.StartPVPDuel("target", false)
        local sent = ctx.state().petBattleDuel
        b.AcceptPVPDuel()
        local first = J(sent.unit, sent.exactMatch, sent.accepted == true)
        b.CancelPVPDuel()
        local cleared = ctx.state().petBattleDuel == nil
        ctx.state({ petBattleDuel = { fullName = "Opponent" } })
        b.AcceptPVPDuel()
        local incoming = J(requested, ctx.state().petBattleDuel.accepted, b.IsInBattle())
        ctx.state({ petBattle = { [2] = { { customName = "Spot", speciesID = 3 } } } })
        b.SetPendingReportBattlePetTarget(1)
        local target = ctx.state().pendingPetReport
        b.SetPendingReportTargetFromUnit("target")
        return J(first, cleared, incoming, target.petIndex, target.speciesID, ctx.state().pendingPetReport.unit)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [target|false|false|true|Opponent|true|false|1|3|target]")
    end
end)

test("pet turns: matchmaking waits for a proposal and never fabricates an opponent", function()
    local function f(ctx)
        local b = C_PetBattles
        b.StartPVPMatchmaking()
        local queued = J(b.GetPVPMatchmakingInfo(), b.CanAcceptQueuedPVPMatch())
        b.StopPVPMatchmaking()
        local stopped = b.GetPVPMatchmakingInfo() == nil
        ctx.state({ petBattleQueue = { status = "proposal", estimatedTime = 25, queuedTime = 9 } })
        local proposal = J(b.CanAcceptQueuedPVPMatch(), b.GetPVPMatchmakingInfo())
        b.AcceptQueuedPVPMatch()
        return J(queued, stopped, proposal, b.CanAcceptQueuedPVPMatch(), b.IsInBattle())
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, toc), "returned [queued|false|true|true|proposal|25|9|false|false]")
    end
end)

test("pet state: battle teams, pad auras and closing keep owners separate", function()
    local function f(ctx)
        local b = C_PetBattles
        ctx.state({ petBattle = { [1] = { { name = "Cat", customName = "Spot", icon = 25, displayID = 91, level = 3, quality = 2,
            health = 41, maxHealth = 50, power = 9, speed = 7, petType = 8, auras = { { auraID = 21, instanceID = 8, turnsRemaining = 2,
            isBuff = false, casterOwner = 2, casterIndex = 1 } } } }, [2] = { { health = 0 }, { health = 14 } },
            [0] = { [0] = { auras = { { auraID = 85 } } } } } })
        local first = J(b.IsInBattle(), b.GetNumPets(1), b.GetNumPets(2), J(b.GetName(1, 1)), b.GetIcon(1, 1), b.GetDisplayID(1, 1),
            b.GetLevel(1, 1), b.GetBreedQuality(1, 1), b.GetHealth(1, 1), b.GetMaxHealth(1, 1), b.GetPower(1, 1), b.GetSpeed(1, 1),
            b.GetPetType(1, 1), b.GetHealth(2, 1), b.GetHealth(1, 2) == nil, b.GetNumAuras(1, 1), b.GetAuraInfo(0, 0, 1), b.GetAuraInfo(1, 1, 1))
        ctx.state({ petBattle = false })
        return J(first, b.IsInBattle(), b.GetNumPets(1), b.GetNumAuras(1, 1), b.GetAuraInfo(1, 1, 1) == nil)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|1|2|Spot|Cat|25|91|3|2|41|50|9|7|8|0|true|1|85|21|8|2|false|2|1|false|0|0|true]")
    end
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
    end, FOREVER), "returned [0|0|0|false|false|false|false#1|2|Train|1|true|false|true|true|true|7|3|4]")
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
    end, ERA), "returned [false||12||<a>|a|1m 33s|1h 1m|1h|0s|1|Holy|Unknown|Arcane|5T|1T 2T 3T|0T]")
end)

test("bar-capi: spell links and identifiers come from the harvested spells", function()
    T.eq(ok(9, function()
        return J(C_Spell.GetSpellLink(1), C_Spell.GetSpellLink("Charge"), C_Spell.GetSpellIDForSpellIdentifier("Blizzard"), C_Spell.GetSpellIDForSpellIdentifier(10),
            C_Spell.GetSpellIDForSpellIdentifier("|cff71d5ff|Hspell:100:0|h[Charge]|h|r"), C_Spell.GetSpellIDForSpellIdentifier("No Such Spell"),
            C_Spell.IsSpellDataCached(100), C_Spell.IsSpellDataCached(99999999), (C_Spell.GetSpellLink(99999999)))
    end, ERA), "returned [Word of Recall (OLD)|Charge|10|10|100|nil|true|false|nil]")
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
    end, FOREVER), "returned [FRIENDLIST_UPDATE,NEW_MOUNT_ADDED|1]")
end)

test("bag state: slot flags are independent and search updates both bag views without deleting items", function()
    local function f(ctx)
        local c = C_Container
        local got = watch("BAG_SLOT_FLAGS_UPDATED", "INVENTORY_SEARCH_UPDATE")
        ctx.character({ bags = { [0] = { size = 2, slots = { { id = 118, name = "Red Potion" } } },
            [1] = { name = "Pack", size = 4, slots = { { id = 2589, name = "Cloth" } } }, [-1] = { size = 20 } } })
        c.SetBagSlotFlag(1, 2, true)
        c.SetBagSlotFlag(1, 4, true)
        c.SetBagSlotFlag(1, 2, false)
        c.SetInsertItemsLeftToRight(true)
        c.SetItemSearch("POT")
        local flags = J(c.GetBagSlotFlag(1, 2), c.GetBagSlotFlag(1, 4), c.GetBagSlotFlag(2, 4), c.GetInsertItemsLeftToRight())
        local before = J(c.GetContainerItemInfo(0, 1).isFiltered, c.GetContainerItemInfo(1, 1).isFiltered, #got)
        c.SetItemSearch("")
        return J(flags, before, c.GetContainerItemInfo(1, 1).isFiltered, c.CalculateTotalNumberOfFreeBagSlots(), c.GetBagName(1), #got)
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [false|true|false|true|false|true|4|false|4|Pack|5]")
    end
end)

test("bag state: Forever bag settings persist independently", function()
    T.eq(ok(9, function()
        local c = C_Container
        c.SetBackpackAutosortDisabled(true)
        c.SetBankAutosortDisabled(true)
        c.SetBackpackSellJunkDisabled(true)
        c.SetSortBagsRightToLeft(true)
        c.SetBankAutosortDisabled(false)
        return J(c.GetBackpackAutosortDisabled(), c.GetBankAutosortDisabled(), c.GetBackpackSellJunkDisabled(), c.GetSortBagsRightToLeft())
    end, FOREVER), "returned [true|false|true|true]")
end)

test("bag state: split stacks conserve items on placement, cancellation and deletion", function()
    local function f(ctx)
        local c = C_Container
        ctx.character({ bags = { [0] = { size = 4, slots = { { id = 2589, count = 10, quality = 3, bound = true } } } } })
        c.SplitContainerItem(0, 1, 0)
        c.SplitContainerItem(0, 1, 11)
        local rejected = not CursorHasItem()
        c.SplitContainerItem(0, 1, 2)
        local held = CursorHasItem()
        ClearCursor()
        local a = c.GetContainerItemInfo(0, 1).stackCount
        c.SplitContainerItem(0, 1, 3)
        c.PickupContainerItem(0, 2)
        local b = c.GetContainerItemInfo(0, 2)
        c.SplitContainerItem(0, 1, 2)
        PutItemInBackpack()
        c.SplitContainerItem(0, 1, 1)
        DeleteCursorItem()
        return J(rejected, held, a, b.stackCount, b.quality, b.isBound, c.GetContainerItemInfo(0, 3).stackCount,
            c.GetContainerItemInfo(0, 1).stackCount, C_Item.GetItemCount(2589), CursorHasItem())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, f, client), "returned [true|true|10|3|3|true|2|4|9|false]")
    end
end)

test("cursor location: bag and gear pickups identify the held instance without consuming it", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 3, slots = { { id = 2589, count = 4 }, { id = 2589 } } } },
                equipment = { [5] = { id = 10001 } } })
            local get = C_Cursor.GetCursorItem
            assert(select("#", get()) == 0, "empty cursor")
            local original = ItemLocation:CreateFromBagAndSlot(0, 1)
            local guid = C_Item.GetItemGUID(original)
            C_Container.PickupContainerItem(0, 1)
            local loc = get()
            assert(loc and loc:IsEqualTo(original) and C_Item.IsLocked(loc), "bag source")
            loc:SetBagAndSlot(0, 2)
            assert(C_Item.GetItemGUID(get()) == guid, "mutating a result changed the cursor")
            C_Container.PickupContainerItem(0, 3)
            assert(select("#", get()) == 0 and C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(0, 3)) == guid)
            C_Container.SplitContainerItem(0, 3, 2)
            assert(C_Item.GetItemGUID(get()) == guid and C_Item.GetStackCount(get()) == 4, "split source")
            ClearCursor()
            assert(select("#", get()) == 0)
            PickupInventoryItem(5)
            ctx.character({ bags = {} })
            local gear = get()
            assert(gear and gear:GetEquipmentSlot() == 5 and C_Item.GetItemID(gear) == 10001, "gear source")
            ctx.character({ equipment = { [5] = { id = 10001 } } })
            assert(not CursorHasItem(), "stale gear pickup")
            return select("#", get())
        end, client), "returned [0]")
    end
end)

test("cursor location: no invented slot for an ID, a spell or a stale source", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local function seed() ctx.character({ bags = { [0] = { slots = { { id = 2589 } } } } }) end
            seed()
            local get = C_Cursor.GetCursorItem
            C_Item.PickupItem(2589)
            assert(CursorHasItem() and select("#", get()) == 0)
            ClearCursor()
            ctx.character({ cursor = { type = "spell", id = 123 } })
            assert(GetCursorInfo() == "spell" and select("#", get()) == 0)
            ClearCursor()
            C_Container.PickupContainerItem(0, 1)
            local guid = C_Item.GetItemGUID(get())
            seed()
            local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
            local fresh = C_Item.GetItemGUID(loc)
            assert(guid and guid ~= fresh and not CursorHasItem() and select("#", get()) == 0)
            DeleteCursorItem()
            ctx.advance(0)
            assert(C_Item.GetItemGUID(loc) == fresh, "stale cursor deleted replacement")
            return select("#", get())
        end, client), "returned [0]")
    end
end)

test("item identity: GUIDs follow moves and splits and expire on deletion or replacement", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c, b = C_Item, C_Container
            ctx.character({ bags = { [0] = { slots = { { id = 2589, count = 4 } } }, [1] = { slots = {} } } })
            local a, dest = ItemLocation:CreateFromBagAndSlot(0, 1), ItemLocation:CreateFromBagAndSlot(1, 2)
            local before = ctx.character().bags[0].slots[1]
            local guid = c.GetItemGUID(a)
            for k in pairs(ctx.character().bags[0].slots[1]) do assert(before[k] ~= nil, "private key leaked") end
            b.PickupContainerItem(0, 1)
            b.PickupContainerItem(1, 2)
            assert(c.GetItemGUID(a) == nil and c.GetItemGUID(dest) == guid)
            c.LockItemByGUID(guid)
            assert(c.IsLocked(dest))
            c.UnlockItemByGUID(guid)
            b.SplitContainerItem(1, 2, 1)
            b.PickupContainerItem(0, 1)
            local part = c.GetItemGUID(a)
            assert(part and guid ~= part and c.GetItemGUID(dest) == guid and c.GetStackCount(dest) == 3)
            b.PickupContainerItem(0, 1)
            DeleteCursorItem()
            ctx.advance(0)
            assert(not c.GetItemGUID(a))
            b.PickupContainerItem(1, 2)
            PutItemInBackpack()
            assert(c.GetItemGUID(a) == guid)
            if c.GetItemLocation then
                assert(c.GetItemLocation(guid):IsEqualTo(a) and not c.GetItemLocation(part))
                assert(c.GetItemLinkByGUID(guid) == c.GetItemLink(a) and c.GetItemIDByGUID(guid) == 2589)
            end
            ctx.character({ bags = { [0] = { slots = { { id = 2589, count = 3 } } } } })
            c.LockItemByGUID(guid)
            local fresh = c.GetItemGUID(a)
            if c.GetItemLocation then assert(not c.GetItemLocation(guid) and not c.GetItemIDByGUID(guid)) end
            return J(fresh ~= guid, fresh ~= part, c.IsLocked(a))
        end, client), "returned [true|true|false]")
    end
end)

test("item identity: a gear swap keeps both GUIDs through reload and separates a character switch", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { { id = 991001, equipLoc = "INVTYPE_CHEST" } } } },
                equipment = { [5] = { id = 991002, equipLoc = "INVTYPE_CHEST" } } })
            local bag = ItemLocation:CreateFromBagAndSlot(0, 1)
            local worn = ItemLocation:CreateFromEquipmentSlot(5)
            local first, second = C_Item.GetItemGUID(bag), C_Item.GetItemGUID(worn)
            C_Item.EquipItemByName(991001, 5)
            assert(C_Item.GetItemGUID(worn) == first and C_Item.GetItemGUID(bag) == second)
            ctx.reload()
            assert(C_Item.GetItemGUID(bag) == second and C_Item.GetItemGUID(worn) == first)
            assert(C_Item.GetItemID(bag) == 991002 and C_Item.GetItemID(worn) == 991001)
            if C_Item.GetItemLocation then
                assert(C_Item.GetItemLocation(first):IsEqualTo(worn) and C_Item.GetItemLocation(second):IsEqualTo(bag))
                assert(Item:CreateFromItemGUID(first):GetItemID() == 991001)
            end
            ctx.reload({ character = { name = "Other", realm = "Realm" } })
            local here = C_Item.GetItemGUID(bag)
            C_Item.LockItemByGUID(first)
            return J(here ~= first and here ~= second, C_Item.IsLocked(bag))
        end, client), "returned [true|false]")
    end
end)

test("item identity: bank container and worn slots do not share an identity", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [-1] = { slots = { 2589 } } }, equipment = { [1] = 2589 } })
            local bank, worn = ItemLocation:CreateFromBagAndSlot(-1, 1), ItemLocation:CreateFromEquipmentSlot(1)
            local a, b = C_Item.GetItemGUID(bank), C_Item.GetItemGUID(worn)
            assert(a and b and a ~= b)
            C_Item.LockItemByGUID(a)
            return J(C_Item.IsLocked(bank), C_Item.IsLocked(worn))
        end, client), "returned [true|false]")
    end
end)

test("item identity: an equipped empty bag retains its GUID when placed in the backpack", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [1] = { size = 6, item = { id = 4496, name = "Bag" }, slots = {} } } })
            local slot, first = ItemLocation:CreateFromEquipmentSlot(20), ItemLocation:CreateFromBagAndSlot(0, 1)
            local guid = C_Item.GetItemGUID(slot)
            assert(guid and C_Item.GetItemID(slot) == 4496)
            C_Item.LockItemByGUID(guid)
            assert(C_Item.IsLocked(slot))
            C_Item.UnlockItemByGUID(guid)
            PickupInventoryItem(20)
            PutItemInBackpack()
            return J(C_Item.GetItemGUID(first) == guid, C_Item.GetItemID(first), C_Item.GetItemGUID(slot))
        end, client), "returned [true|4496|nil]")
    end
end)

test("bag state: item locks work by slot and GUID, empty slots cannot be locked", function()
    local function f(ctx)
        ctx.character({ bags = { [0] = { slots = { 2589 } } } })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        local guid = C_Item.GetItemGUID(loc)
        C_Item.LockItem(loc)
        C_Container.PickupContainerItem(0, 1)
        local a = J(C_Item.IsLocked(loc), C_Container.GetContainerItemInfo(0, 1).isLocked, CursorHasItem())
        C_Item.UnlockItemByGUID(guid)
        local b = C_Item.IsLocked(loc)
        C_Item.LockItemByGUID(guid)
        local c = C_Item.IsLocked(loc)
        C_Item.UnlockItem(loc)
        local d = C_Item.IsLocked(loc)
        local e = C_Item.GetItemLocation and C_Item.GetItemLocation(guid):IsEqualTo(loc)
        ctx.character({ bags = {} })
        C_Item.LockItemByGUID(guid)
        return J(a, b, c, d, C_Item.IsLocked(loc), e, C_Item.IsItemGUIDInInventory and C_Item.IsItemGUIDInInventory(guid))
    end
    T.eq(ok(9, f, ERA), "returned [true|true|false|false|true|false|false|nil|nil]")
    T.eq(ok(9, f, FOREVER), "returned [true|true|false|false|true|false|false|true|false]")
end)

test("bag state: gem IDs skip empty sockets and never read the suffix", function()
    local function f()
        local item = "item:123:51:456::789:0:999:1"
        return J(C_Item.GetItemGemID(item, 1), C_Item.GetItemGemID(item, 2), C_Item.GetItemGemID(item, 3), (C_Item.GetItemGemID(item, 5)))
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, f, client), "returned [456|nil|789|nil]") end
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

test("bag transfers preserve stacks and deliver both updates after the move", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 2, slots = { { id = 2589, count = 7, link = "item:2589:x", bound = true } } },
                [1] = { size = 2, slots = { 118 } } } })
            C_Container.PickupContainerItem(0, 1)
            ctx.advance(0)
            local seen, listener = {}, CreateFrame("Frame")
            listener:RegisterEvent("BAG_UPDATE")
            listener:SetScript("OnEvent", function(_, _, bag)
                local info = C_Container.GetContainerItemInfo(1, 2)
                seen[#seen + 1] = J(bag, C_Container.GetContainerItemID(0, 1), info and info.stackCount, CursorHasItem())
            end)
            local delayed = watch("BAG_UPDATE_DELAYED")
            PutItemInBag(20)
            ctx.advance(0)
            local item = ctx.character().bags[1].slots[2]
            local moved = J(item.link, item.bound, #delayed)
            listener:UnregisterAllEvents()
            C_Container.PickupContainerItem(1, 2)
            PutItemInBackpack()
            local bags = ctx.character().bags
            return table.concat(seen, ",") .. "#" .. moved .. "#" .. J(bags[1].slots[2], bags[0].slots[1].count)
        end, client), "returned [0|nil|7|false,1|nil|7|false#item:2589:x|true|1#nil|7]")
    end
end)

test("bag transfers reject stale sources or full destinations and update the same bag once", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { size = 2, slots = { 2589 } }, [1] = { size = 1, slots = { 118 } } } })
            C_Container.PickupContainerItem(0, 1)
            ctx.advance(0)
            local got = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED")
            PutItemInBag(20)
            local full = CursorHasItem()
            PutItemInBackpack()
            ctx.advance(0)
            local moved = ctx.character().bags[0].slots[1] == nil
            ctx.character({ cursor = { type = "item", id = 2592, from = { bag = 1, slot = 1 } } })
            PutItemInBackpack()
            ctx.advance(0)
            return J(full, moved, CursorHasItem(), C_Container.GetContainerItemID(1, 1)) .. "#" .. table.concat(got, ",")
        end, client), "returned [true|true|true|118#BAG_UPDATE|0,BAG_UPDATE_DELAYED]")
    end
end)

test("bag transfers never move a replacement item or invent a destination", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [1] = { slots = { 118 } } },
                cursor = { type = "item", id = 2589, from = { bag = 1, slot = 1 } } })
            C_Container.PickupContainerItem(0, 1)
            DeleteCursorItem()
            local stale = J(CursorHasItem(), C_Container.GetContainerItemID(1, 1))
            ctx.character({ cursor = { type = "item", id = 2592, count = 4, link = "item:2592:x" } })
            PutItemInBag("bad")
            local held = CursorHasItem()
            PutItemInBackpack()
            local item = ctx.character().bags[0].slots[1]
            return stale .. "#" .. J(held, item.count, item.link)
        end, client), "returned [true|118#true|4|item:2592:x]")
    end
end)

test("bag transfers invalidate a delayed deletion when the cursor changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ bags = { [0] = { slots = { 118, 2589 } } } })
            C_Container.PickupContainerItem(0, 1)
            DeleteCursorItem()
            ClearCursor()
            C_Container.PickupContainerItem(0, 2)
            ctx.settle()
            return J(C_Container.GetContainerItemID(0, 1), CursorHasItem(), ctx.character().cursor and ctx.character().cursor.id)
        end, client, { delayedServer = true }), "returned [118|true|2589]")
    end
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
        local r = J(C_Item.IsCurrentItem(12640), C_Item.IsCurrentItem(12784), (C_Item.GetItemGem(link, 1)), (C_Item.GetItemGem(link, 2)))
        C_Item.PickupItem(12784) -- the cursor already holds an item: the old cursor type is 1
        ctx.advance(0)
        return r .. "#" .. table.concat(got, ",")
    end), "returned [true|false|Lionheart Helm|nil#CURSOR_CHANGED|false|1|0|0,CURSOR_CHANGED|false|1|1|0]")
end)

test("level 9 action slot queries follow bag changes, equipment, macro text and usable flags", function()
    local function run(ctx)
        local bar = C_ActionBar
        local before = J(select("#", bar.GetActionText(4)), bar.GetActionUseCount(4), bar.IsItemAction(4), bar.IsUsableAction(4))
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 4 } } } }, equipment = { [16] = 5001 },
            actionbars = { [1] = { type = "spell", id = 133, count = 2, usable = false, noMana = true },
                [2] = { type = "item", id = 118 }, [3] = { type = "item", id = 5001 }, [4] = { type = "macro", id = 1, text = "Jump" } } })
        local mid = J(bar.GetActionText(4), bar.GetActionUseCount(1), bar.GetActionUseCount(2), bar.IsItemAction(2),
            bar.IsEquippedAction(2), bar.IsEquippedAction(3), bar.IsUsableAction(1))
        ctx.character({ bags = false, equipment = false })
        return J(before, mid, bar.GetActionUseCount(2), bar.IsEquippedAction(3))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [0|0|false|false|false|Jump|2|4|true|false|true|false|true|0|false]")
    end
end)

test("level 9 action slot queries find spell and assisted buttons after bar replacement", function()
    local function run(ctx)
        local bar = C_ActionBar
        ctx.character({ actionbars = { [8] = { type = "spell", id = 133, assisted = true }, [2] = { type = "spell", id = 133 },
            [3] = { type = "item", id = 133 }, [6] = { type = "spell", id = 116, assisted = true } } })
        local result = J(bar.GetSpell(2), table.concat(bar.FindSpellActionButtons(133) or {}, ","),
            bar.HasAssistedCombatActionButtons(), table.concat(bar.FindAssistedCombatActionButtons() or {}, ","))
        ctx.character({ actionbars = { [2] = { type = "spell", id = 116 } } })
        return J(result, bar.GetSpell(2), bar.HasAssistedCombatActionButtons(),
            select("#", bar.FindSpellActionButtons(133)), select("#", bar.FindAssistedCombatActionButtons()))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [133|2,8|true|6,8|116|false|0|0]")
    end
end)

test("level 9 action slot queries resolve an item's recorded spell rather than its item ID", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ actionbars = { [3] = { type = "item", id = 5001 } } })
        return C_ActionBar.GetSpell(3)
    end, ERA, W.REC), "returned [1001]")
end)

test("bar-capi state: the action bar functions answer from the slots of the character", function()
    T.eq(ok(9, function(ctx)
        local empty = C_ActionBar.GetActionCooldown(1) -- gap S1: an empty slot answers a table, not enabled and not active (measured)
        local idle = J(C_ActionBar.HasAction(1), C_ActionBar.GetActionTexture(1), empty.isEnabled, C_ActionBar.GetActionCharges(1).maxCharges, (C_ActionBar.IsActionInRange(1)))
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 12 } } } }, actionbars = { [1] = { type = "spell", id = 78, charges = 2, maxCharges = 3, inRange = false, assisted = true },
            [2] = { type = "item", id = 118 }, [3] = { type = "macro", id = 1, lossOfControl = { startTime = 5, duration = 3, displayText = "Stun", displayType = 2 } } } })
        local range1 = C_ActionBar.IsActionInRange(1)
        C_ActionBar.EnableActionRangeCheck(1, true)
        local ch = C_ActionBar.GetActionCharges(1)
        local cd = C_ActionBar.GetActionCooldown(2)
        local loc = C_ActionBar.GetActionLossOfControlCooldownInfo(3)
        local out = J(C_ActionBar.HasAction(1), C_ActionBar.HasAction(9), range1, C_ActionBar.IsActionInRange(1), ch.currentCharges, ch.maxCharges, cd.duration, cd.isEnabled,
            C_ActionBar.IsAssistedCombatAction(1), C_ActionBar.IsAssistedCombatAction(2), C_ActionBar.GetActionDisplayCount(2, 9, "*"), C_ActionBar.GetActionDisplayCount(2, 99, "*"),
            C_ActionBar.GetActionDisplayCount(1, 9, "*"), loc.displayText, loc.duration, C_ActionBar.GetActionLossOfControlCooldownInfo(9).isActive)
        C_ActionBar.EnableActionRangeCheck(1, false)
        return idle .. "#" .. out .. "#" .. tostring((C_ActionBar.IsActionInRange(1)))
    end), "returned [false|nil|false|0|nil#true|false|nil|false|2|3|0|true|true|false|*|12||Stun|3|false#nil]")
end)

test("quest payout survives reload before login callbacks and cannot be collected twice", function()
    for _, interface in ipairs({ 11509, 16001 }) do
        local r = Runner.run({ toc = "tests/fixtures/EventProbe/EventProbe.toc", level = 9, steps = { { hook = "t" } } },
            { interface = interface, hooks = { t = function(ctx)
                ctx.character({ player = { level = 10, xp = 20 }, money = 7, quests = { { id = 51, title = "Once" } },
                    questgiver = { active = { { id = 51, title = "Once", rewards = { 118 }, rewardMoney = 10, rewardXP = 40 } } } })
                SelectActiveQuest(1)
                GetQuestReward()
                ctx.reload()
                local login = table.concat(ctx.ns.login, "|")
                SelectActiveQuest(1)
                GetQuestReward()
                local after = J(GetMoney(), UnitXP("player"), C_Item.GetItemCount(118), ctx.character().quests.completed and ctx.character().quests.completed[51])
                ctx.reload({ character = { name = "Other", realm = "Realm" } })
                return login .. "#" .. after .. "#" .. table.concat(ctx.ns.login, "|")
            end } })
        T.eq(r.steps[1].detail, "returned [17|60|1|0#17|60|1|true#7|20|0|1]")
    end
end)

test("quest payout skips locked stacks and caps XP without crediting an offered quest", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 59, xp = 90, xpMax = 100, maxLevel = 60 },
                bags = { [0] = { size = 3, slots = { { id = 2589, count = 1, locked = true } } } },
                questgiver = { available = { { id = 81, title = "Offer", rewardMoney = 300 } },
                    active = { { id = 82, title = "Split", rewards = { { id = 2589, maxStack = 2, count = 3 } }, rewardXP = 20 },
                        { id = 83, title = "Cap", rewardXP = 100 } } } })
            SelectAvailableQuest(1)
            GetQuestReward()
            local events = watch("PLAYER_XP_UPDATE")
            SelectActiveQuest(1)
            GetQuestReward()
            SelectActiveQuest(1)
            GetQuestReward()
            local slots = ctx.character().bags[0].slots
            return J(GetMoney(), UnitLevel("player"), UnitXP("player"), #events, slots[1].count, slots[2].count, slots[3].count)
        end, client), "returned [0|60|0|1|1|2|1]")
    end
end)

test("quest payout commits fixed rewards, chosen item and XP before listeners run", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 10, xp = 100 }, money = 15,
                bags = { [0] = { size = 1, slots = { { id = 2589, count = 19 } } }, [1] = { size = 2 } },
                quests = { { id = 21, title = "Pick", rewardXP = 70, rewardMoney = 40,
                    rewards = { { id = 2589, count = 3, maxStack = 20 } }, choices = { 118, { id = 159, count = 2 } } } },
                questgiver = { active = { { id = 21, title = "Pick" } } } })
            local events = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_XP_UPDATE", "QUEST_TURNED_IN")
            local seen, f = {}, CreateFrame("Frame")
            f:RegisterEvent("PLAYER_MONEY")
            f:SetScript("OnEvent", function()
                seen[#seen + 1] = J(GetMoney(), UnitXP("player"), C_Item.GetItemCount(2589), C_Item.GetItemCount(118),
                    C_Item.GetItemCount(159), GetNumActiveQuests(), #ctx.character().quests)
            end)
            SelectActiveQuest(1)
            GetQuestReward(2)
            GetQuestReward(2)
            ctx.advance(0)
            return table.concat(seen, ",") .. "#" .. J(C_Container.GetContainerItemInfo(0, 1).stackCount,
                C_Container.GetContainerItemInfo(1, 1) and C_Container.GetContainerItemInfo(1, 1).stackCount) .. "#" .. table.concat(events, ",")
        end, client), "returned [55|170|22|0|2|0|0#20|2#BAG_UPDATE|0,BAG_UPDATE|1,BAG_UPDATE_DELAYED,PLAYER_XP_UPDATE|player,QUEST_TURNED_IN|21|70|40]")
    end
end)

test("quest payout rolls back partial stacks on full bags and permits a retry", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 10, xp = 50 }, money = 10,
                bags = { [0] = { size = 1, slots = { { id = 2589, count = 19 } } }, [-1] = { size = 5 } },
                quests = { { id = 31, title = "Full" } },
                questgiver = { active = { { id = 31, title = "Full", rewardXP = 50, rewardMoney = 20,
                    rewards = { { id = 2589, maxStack = 20 }, 118 } } } } })
            local got = watch("UI_ERROR_MESSAGE", "QUEST_TURNED_IN", "PLAYER_MONEY", "PLAYER_XP_UPDATE", "BAG_UPDATE")
            SelectActiveQuest(1)
            GetQuestReward()
            ctx.advance(0)
            local before = J(#got, got[1] and got[1]:match("^UI_ERROR_MESSAGE") ~= nil, C_Item.GetItemCount(2589),
                GetQuestID(), #ctx.character().quests, UnitXP("player"), GetMoney(), ctx.character().quests.completed == nil)
            ctx.character({ bags = { [0] = { size = 2, slots = { { id = 2589, count = 19 } } } } })
            GetQuestReward()
            return before .. "#" .. J(C_Item.GetItemCount(2589), C_Item.GetItemCount(118), UnitXP("player"), GetMoney())
        end, client), "returned [1|true|19|31|1|50|10|true#20|1|100|30]")
    end
end)

test("quest payout settles once and carries XP into the next level", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 9, xp = 95, xpMax = 100 }, money = 5, equipment = { [1] = 12640 },
                questgiver = { active = { { id = 41, title = "Level", rewardXP = 25, rewardMoney = 8 } } } })
            local levels = watch("PLAYER_LEVEL_UP")
            SelectActiveQuest(1)
            GetQuestReward()
            GetQuestReward()
            local before = J(GetMoney(), UnitLevel("player"), UnitXP("player"))
            ctx.settle()
            assert(GetInventoryItemLink("player", 1):find("::::::::10:", 1, true))
            return before .. "#" .. J(GetMoney(), UnitLevel("player"), UnitXP("player"), UnitXPMax("player"), #levels, levels[1])
        end, client, { delayedServer = true }), "returned [5|9|95#13|10|20|7600|1|PLAYER_LEVEL_UP|10|0|0|0|0|0|0|0|0|0]")
    end
end)

test("quest queries separate the selected log entry from an open quest offer and clear it on decline", function()
    local function run(ctx)
        ctx.character({ quests = { selected = 1, { id = 90, title = "Failed", failed = true } },
            questgiver = { available = { { id = 12, title = "Offer", description = "Find cloth", rewardText = "Thank you",
                rewardXP = 30, rewardMoney = 15, rewards = { 118 }, required = { { id = 2589, hidden = true }, 159 },
                requiredMoney = 7, daily = true, autoAccept = true, requiredCurrencies = { 9 } } } } })
        if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(90) end
        local got = watch("QUEST_FINISHED")
        SelectAvailableQuest(1)
        local offered = J(GetTitleText(), GetQuestText(), GetRewardText(), GetRewardXP(), GetRewardMoney(), GetNumQuestItems(), GetNumQuestRewards(),
            GetQuestMoneyToGet(), GetNumQuestCurrencies(), IsQuestItemHidden(1), IsQuestItemHidden(2), QuestIsDaily(),
            IsCurrentQuestFailed(), HaveQuestData(12), HaveQuestRewardData(12), C_QuestLog.ShouldShowQuestRewards(12))
        DeclineQuest()
        CloseQuest()
        AcceptQuest()
        ctx.advance(0)
        return J(offered, GetQuestID(), GetNumAvailableQuests(), #ctx.character().quests, GetNumQuestRewards(),
            GetQuestMoneyToGet(), GetMoney(), HaveQuestData(999), table.concat(got, ","))
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [Offer|Find cloth|Thank you|30|15|2|1|7|1|true|false|true|true|true|true|true|0|1|1|0|0|0|false|QUEST_FINISHED]")
    end
end)

test("questgiver objectives, honor and titles follow the open dialog", function()
    local function run(ctx)
        ctx.character({ quests = { selected = 1, { id = 90, title = "Other", objectiveText = "Other", rewardHonor = 9, rewardTitle = "Other" },
            { id = 12, title = "Work", objectiveText = "Bring cloth", rewardHonor = 4, rewardTitle = "Scout" } },
            questgiver = { available = { { id = 13, title = "Offer", objectiveText = "Gather", rewardHonor = 2, rewardTitle = "Hero" } },
                active = { { id = 12, title = "Work" }, { id = 90, title = "Other", objectiveText = "Return", rewardHonor = 0, rewardTitle = "Guard" } } } })
        local function dialog() return J(GetObjectiveText(), GetRewardHonor(), GetRewardTitle()) end
        SelectAvailableQuest(1)
        local offer = dialog()
        DeclineQuest()
        local closed = dialog()
        SelectActiveQuest(1)
        local logged = dialog()
        SelectActiveQuest(2)
        return J(offer, closed, logged, dialog())
    end
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, run, client), "returned [Gather|2|Hero||0|Bring cloth|4|Scout|Return|0|Guard]")
    end
end)

test("quest queries resolve the log by ID across headers, objectives and withheld rewards", function()
    T.eq(ok(9, function(ctx)
        local log = C_QuestLog
        ctx.character({ quests = { selected = 2, { title = "First", header = true }, { title = "Work", id = 72, requiredMoney = 9 },
            { title = "Second", header = true }, { id = 45, title = "Hidden", level = 14, requiredMoney = 21, showRewards = false,
                rewardXP = 70, sequenced = true, elite = true, objectives = { { text = "Gather", type = "item", have = 1, need = 3 } } } } })
        local initial = log.GetRequiredMoney()
        log.SetSelectedQuest(45)
        local objective = J(GetQuestObjectiveInfo(45, 1, false))
        return J(initial, log.GetRequiredMoney(), log.GetRequiredMoney(72), log.GetRequiredMoney(404), log.GetHeaderIndexForQuest(45),
            log.GetHeaderIndexForQuest(72), log.GetHeaderIndexForQuest(404), log.GetQuestDifficultyLevel(45), log.IsEliteQuest(45),
            IsQuestSequenced(45), objective, GetQuestObjectiveInfo(45, 2) == nil, HaveQuestRewardData(45),
            log.ShouldShowQuestRewards(45), log.ShouldShowQuestRewards(404))
    end, FOREVER), "returned [9|21|9|0|3|1|nil|14|true|true|Gather|item|false|1|3|true|true|false|false]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    local label = "quest reward gaps: " .. (toc == ERA and "era " or "forever ")
    test(label .. "spell metadata uses quest and spell IDs and survives offer, log and turn-in", function()
        T.eq(ok(9, function(ctx)
            local q = C_QuestInfoSystem
            ctx.character({ quests = { selected = 1, { id = 21, title = "Other", rewardSpells = {}, choiceCurrencies = { { currencyID = 2 } } } },
                questgiver = { available = { { id = 44, title = "Find", rewardSpells = { 133, 116 },
                    rewardSpellInfo = { [133] = { name = "Spark", texture = 45, type = Enum.QuestCompleteSpellType.Spell,
                        isSpellLearned = true, hideSpellLearnText = true } }, rewardCurrencies = { { currencyID = 4 } },
                    hasShortExpirationWarning = true, shouldToastCompletion = true } }, active = { { id = 44, title = "Find" } } } })
            local before = J(q.HasQuestRewardSpells(), q.HasQuestRewardCurrencies(), q.HasQuestRewardSpells(44),
                q.HasQuestRewardCurrencies(44), q.GetQuestRewardSpellInfo(21, 133) == nil)
            SelectAvailableQuest(1)
            local info = q.GetQuestRewardSpellInfo(nil, 133)
            local offer = J(info.name, info.texture, info.type, info.isSpellLearned, info.hideSpellLearnText, info.isTradeskill,
                q.GetQuestRewardSpellInfo(44, 1) == nil, q.GetQuestRewardSpellInfo(44, 116) == nil)
            info.name, info.spellID = "changed", 133
            q.GetQuestRewardSpells(44)[1] = 77
            AcceptQuest()
            SelectActiveQuest(1)
            local active = q.GetQuestRewardSpellInfo(nil, 133)
            return J(before, offer, active.name, active.spellID == nil, q.GetQuestRewardSpells()[1], q.HasQuestRewardCurrencies(),
                q.GetQuestHasShortExpirationWarning(), q.GetQuestShouldToastCompletion(), q.GetQuestShouldToastCompletion(21))
        end, toc), "returned [false|false|true|true|true|Spark|45|5|true|true|false|true|true|Spark|true|133|true|true|true|false]")
    end)
    test(label .. "warning and toast flags are independent of timers and unknown quests", function()
        T.eq(ok(9, function(ctx)
            local q = C_QuestInfoSystem
            ctx.character({ quests = { selected = 1, { id = 55, title = "Offer", hasShortExpirationWarning = true },
                { id = 56, title = "Timer", timeLeft = 3, shouldToastCompletion = true } } })
            return J(q.GetQuestHasShortExpirationWarning(), q.GetQuestShouldToastCompletion(),
                q.GetQuestHasShortExpirationWarning(56), q.GetQuestShouldToastCompletion(56),
                q.HasQuestRewardCurrencies(999), q.HasQuestRewardSpells(999), q.GetQuestHasShortExpirationWarning(999),
                q.GetQuestShouldToastCompletion(999), q.GetQuestRewardSpellInfo(999, 133) == nil)
        end, toc), "returned [true|false|false|true|false|false|false|false|true]")
    end)
end

test("quest reward gaps: forever favor only clamps when requested, including a full cycle", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { selected = 1, { id = 1, title = "First", rewardFavor = 75, rewardFavorRemaining = 20 },
            { id = 2, title = "Second", rewardFavor = 5, rewardFavorRemaining = 0 },
            { id = 3, title = "Third", rewardFavor = 5 } } })
        local favor = C_QuestInfoSystem.GetQuestLogRewardFavor
        return J(favor(), favor(1, false), favor(1, true), favor(2, true), favor(3, true), favor(404, true))
    end, FOREVER), "returned [75|75|20|0|5|0]")
end)

test("quest reward gaps: malformed reward records are rejected at fixture intake", function()
    charError({quests={{title="Bad",rewardSpells={1},rewardSpellInfo={[1]={texture=1,name="Fire",type=5,isBoostSpell=1}}}}}, "isBoostSpell")
    charError({quests={{title="Bad",rewardSpells={2},rewardSpellInfo={[1]={texture=1,name="Fire",type=5}}}}}, "rewardSpells")
    charError({questgiver={available={{title="Bad",shouldToastCompletion=1}}}}, "shouldToastCompletion")
    charError({quests={{title="Bad",rewardFavorRemaining=-1}}}, "rewardFavorRemaining")
end)

test("quest queries keep active quest details after acceptance and close without paying", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ questgiver = { available = { { id = 44, title = "Find", rewardXP = 9, requiredMoney = 18,
            rewardText = "Done", autoAccept = true, weekly = true, rewardSpells = { 133, 116 }, required = { 2589 } } },
            active = { { id = 44, title = "Find", trivial = true } } } })
        SelectAvailableQuest(1)
        local before = J(QuestIsWeekly(), QuestGetAutoAccept())
        AcceptQuest()
        SelectActiveQuest(1)
        local spells = C_QuestInfoSystem.GetQuestRewardSpells(44)
        local data = J(GetRewardXP(), GetQuestMoneyToGet(), GetNumQuestItems(), GetRewardText(), IsActiveQuestTrivial(1),
            IsActiveQuestTrivial(2), table.concat(spells or {}, ","))
        CloseQuest()
        GetQuestReward()
        return J(before, data, GetQuestID(), C_QuestLog.IsOnQuest(44), GetNumActiveQuests())
    end, FOREVER), "returned [true|true|9|18|1|Done|true|false|133,116|0|true|1]")
end)

test("calendar fixture: relative months and day event indices survive year boundaries", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local c = C_Calendar
            local events = watch("CALENDAR_UPDATE_EVENT_LIST")
            ctx.state({ calendar = { days = { ["2025-12-31"] = {
                { event = { title = "Reset" }, raid = { name = "Temple" } },
                { event = { title = "Feast", eventID = 7 }, holiday = { name = "Festival", startTime = { year = 2025 } } },
            } } } })
            c.OpenCalendar(); c.OpenCalendar()
            local before = #events
            ctx.advance(0)
            c.SetAbsMonth(11, 2025); c.SetMonth(2)
            local jan = c.GetMonthInfo()
            local a = J(before, #events, jan.year, jan.month, c.GetNumDayEvents(-1, 31), c.GetNumDayEvents(0, 31))
            c.SetMonth(-1)
            c.GetDayEvent(0, 31, 2).title = "edited"
            c.GetHolidayInfo(0, 31, 2).startTime.year = 0
            local b = J(c.GetDayEvent(0, 31, 2).title, c.GetHolidayInfo(0, 31, 2).startTime.year,
                c.GetHolidayInfo(0, 31, 1) == nil, c.GetRaidInfo(0, 31, 1).name)
            ctx.state({ calendar = false })
            return J(a, b, c.GetNumDayEvents(0, 31))
        end, toc), "returned [0|1|2026|1|2|0|Feast|2025|true|Temple|0]")
    end
end)

test("calendar fixture: UTC arithmetic handles leap centuries, negative minutes and comparison direction", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local d = C_DateAndTime
            local epoch = d.GetCalendarTimeFromEpoch(0)
            local start = { year = 2000, month = 3, monthDay = 1, hour = 0, minute = 0 }
            local earlier = d.AdjustTimeByMinutes(start, -1)
            local nextDay = d.AdjustTimeByDays(earlier, 1)
            local century = d.AdjustTimeByDays({ year = 2100, month = 3, monthDay = 1, hour = 0, minute = 0 }, -1)
            local month = d.AdjustTimeByMonths and d.AdjustTimeByMonths({ year = 2024, month = 1, monthDay = 31 }, 1)
            return J(epoch.year, epoch.weekday, earlier.monthDay, earlier.hour, earlier.minute, nextDay.month, century.monthDay,
                d.CompareCalendarTime(start, earlier), d.CompareCalendarTime(earlier, start), d.CompareCalendarTime(start, start),
                start.monthDay, month and month.monthDay)
        end, toc), toc == ERA and "returned [1970|5|29|23|59|3|28|-1|1|0|1|nil]" or "returned [1970|5|29|23|59|3|28|-1|1|0|1|29]")
    end
end)

test("calendar fixture: reset and elapsed timers follow the clock and snapshot replacement", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local d = C_DateAndTime
            local start = GetServerTime()
            ctx.state({ flags = { weeklyResetDay = 3, weeklyResetHour = 0 }, worldTimers = {
                [4] = { name = "Race", elapsed = 8, type = 2 }, [9] = { name = "Round", elapsed = 15, paused = true } } })
            local ids, left = J(GetWorldElapsedTimers()), d.GetSecondsUntilWeeklyReset()
            ctx.advance(2)
            local a = J(ids, left, d.GetSecondsUntilWeeklyReset(), select(2, GetWorldElapsedTime(9)) == 15, GetWorldElapsedTime(4))
            ctx.state({ worldTimers = false })
            return J(a, select("#", GetWorldElapsedTimers()), GetWorldElapsedTime(4) == nil,
                not d.GetWeeklyResetStartTime or d.GetWeeklyResetStartTime() == start)
        end, toc), "returned [4|9|604800|604798|true|Race|10|2|0|true|true]")
    end
end)

test("calendar fixture: weekly start rolls over exactly at the configured boundary", function()
    T.eq(ok(9, function(ctx)
        local d = C_DateAndTime
        local start = GetServerTime()
        ctx.state({ flags = { weeklyResetDay = 3, weeklyResetHour = 1 / 3600 } })
        local before = J(d.GetWeeklyResetStartTime() - start, d.GetSecondsUntilWeeklyReset())
        ctx.advance(1)
        return J(before, d.GetWeeklyResetStartTime() - start, d.GetSecondsUntilWeeklyReset())
    end, FOREVER), "returned [-604799|1|1|604800]")
end)

test("player records: raid profile options and saved positions round trip independently", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ raidProfiles = { max = 2, { name = "A", options = { groups = true } } } })
            CreateNewRaidProfile("B")
            CreateNewRaidProfile("B")
            CreateNewRaidProfile("C")
            SetRaidProfileOption("B", "groups", false)
            SetRaidProfileSavedPosition("A", true, "TOP", 1, "BOTTOM", 2)
            SetRaidProfileSavedPosition("B", false, "TOP", 0, "BOTTOM", -4, "LEFT", 6)
            local t = GetRaidProfileFlattenedOptions("B")
            t.groups = true
            local before = J(GetMaxNumCUFProfiles(), GetNumRaidProfiles(), RaidProfileExists("C"), GetRaidProfileOption("B", "groups"),
                GetRaidProfileOption("A", "groups"), J(GetRaidProfileSavedPosition("A")), GetRaidProfileSavedPosition("B"))
            DeleteRaidProfile("A")
            return J(before, GetRaidProfileName(1), RaidProfileExists("A"), HasLoadedCUFProfiles())
        end, toc), "returned [2|2|false|false|true|true|TOP|1|BOTTOM|2|false|TOP|0|BOTTOM|-4|LEFT|6|B|false|true]")
    end
end)

test("player records: titles use sparse indices and reject unearned names", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ titles = { [3] = { name = "Scout", known = true }, [7] = { name = "Knight" } } })
            SetCurrentTitle(3)
            SetCurrentTitle(7)
            local before = J(GetNumTitles(), GetCurrentTitle(), IsTitleKnown(7), GetTitleName(3))
            SetCurrentTitle(-1)
            return J(before, GetCurrentTitle())
        end, toc), "returned [7|3|false|Scout|true|-1]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("achievement inventory: " .. toc .. " UI availability follows achievement data readiness", function()
        T.eq(ok(9, function(ctx)
            local absent = CanShowAchievementUI()
            ctx.character({ achievements = { available = true } })
            local ready = CanShowAchievementUI()
            ctx.character({ achievements = { available = false, [1] = { completed = true } } })
            return J(absent, ready, CanShowAchievementUI(), HasCompletedAnyAchievement())
        end, toc), "returned [false|true|false|true]")
    end)
    test("achievement inventory: " .. toc .. " guild capability, catalog and earned points are separate", function()
        T.eq(ok(9, function(ctx)
            local a = C_AchievementInfo
            local idle = J(a.AreGuildAchievementsEnabled(), a.IsValidAchievement(1), HasCompletedAnyAchievement())
            ctx.character({ achievements = {
                [1] = { name = "Rank", points = 5, completed = true, rewardItemID = 2589, supercedingAchievements = {3, 2} },
                [2] = { name = "Higher", points = 20 }, [3] = { name = "Highest", points = 30 },
                [4] = { name = "Guild", isGuild = true, points = 10, completed = true } } })
            local chain = a.GetSupercedingAchievements(1)
            chain[1] = 99
            local active = J(a.IsValidAchievement(1), a.IsValidAchievement(99), a.IsGuildAchievement(4), a.IsGuildAchievement(99),
                a.AreGuildAchievementsEnabled(), table.concat(a.GetSupercedingAchievements(1), ","), #a.GetSupercedingAchievements(99),
                a.GetRewardItemID(1), a.GetRewardItemID(2) == nil, HasCompletedAnyAchievement(),
                GetTotalAchievementPoints(), GetTotalAchievementPoints(true))
            ctx.character({ achievements = { guildEnabled = true, [2] = { completed = true, points = 0 } } })
            return J(idle, active, a.AreGuildAchievementsEnabled(), a.IsValidAchievement(1), GetTotalAchievementPoints(), HasCompletedAnyAchievement())
        end, toc), "returned [false|false|false|true|false|true|false|false|3,2|0|2589|true|true|5|10|true|false|0|true]")
    end)
    test("achievement inventory: " .. toc .. " comparison points, dates and portrait follow selected unit", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Friend", player = true, guid = "Player-1-123" }, achievements = {
                [1] = { points = 5 }, [2] = { points = 10, completed = true },
                comparisons = { target = { [1] = {completed = true, month = 12, day = 7, year = 26} } } } })
            local t = UIParent:CreateTexture()
            t:SetTexCoord(.2, .8, .3, .7)
            local got = watch("INSPECT_ACHIEVEMENT_READY")
            local selected = SetAchievementComparisonUnit("target")
            ctx.advance(0)
            C_AchievementInfo.SetPortraitTexture(t)
            local read = J(selected, GetComparisonAchievementPoints(), J(GetAchievementComparisonInfo(1)),
                GetAchievementComparisonInfo(2), t:GetTexCoord() == 0)
            ClearAchievementComparisonUnit()
            t:SetTexCoord(.2, .8, .3, .7)
            C_AchievementInfo.SetPortraitTexture(t)
            SetAchievementComparisonUnit("target")
            ClearAchievementComparisonUnit()
            ctx.advance(0)
            return J(read, #got, got[1], GetComparisonAchievementPoints(), GetAchievementComparisonInfo(1) == nil,
                t:GetTexCoord() == .2, SetAchievementComparisonUnit("focus"))
        end, toc), "returned [true|5|true|12|7|26|false|true|1|INSPECT_ACHIEVEMENT_READY|Player-1-123|0|true|true|false]")
    end)
end

test("player records: category counts, criteria and search use the same IDs", function()
    withRealData()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ achievements = { categories = { { id = 11, name = "A" }, { id = 12, name = "B", parentID = 11 } },
                [1] = { name = "First", categoryID = 11, completed = true, link = "first", criteria = { { criteriaString = "Win" } } },
                [3] = { name = "Second", categoryID = 11 }, [4] = { name = "Third", categoryID = 12 } } })
            local cat = GetCategoryList()
            local a = J(#cat, cat[2], GetAchievementCategory(3), J(GetCategoryInfo(12)), GetCategoryNumAchievements(11))
            SetAchievementSearchString("eco")
            local b = J(GetNumFilteredAchievements(), GetFilteredAchievementID(1), GetAchievementInfo(11, 2), GetAchievementLink(1),
                GetAchievementNumCriteria(1), GetAchievementCriteriaInfo(1, 1) == "Win")
            ClearAchievementSearchString()
            return J(a, b, GetNumFilteredAchievements())
        end, toc), "returned [2|12|11|B|11|0|2|1|1|1|3|3|first|1|true|0]")
    end
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("pet rename signal: "..toc.." only successful active rename notifies", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ pet = { name = "Old", canRename = true } })
            local got = watch("LOCALPLAYER_PET_RENAMED")
            local rename = C_PetInfo.PetRename or PetRename
            rename("")
            local invalid = #got
            rename("Scout")
            local immediate = #got
            rename("Again")
            ctx.advance(0)
            return J(invalid, immediate, UnitName("pet"), table.concat(got, ","))
        end, toc), "returned [0|1|Scout|LOCALPLAYER_PET_RENAMED]")
    end)
    test("soft targets: "..toc.." identity changes and restricted interaction", function()
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYER_SOFT_ENEMY_CHANGED", "PLAYER_SOFT_FRIEND_CHANGED", "PLAYER_SOFT_INTERACT_CHANGED")
            local enemy = { name = "Guard", guid = "Creature-1" }
            ctx.character({ target = enemy, softenemy = enemy, softfriend = { name = "Friend", guid = "Player-2" }, softinteract = enemy })
            enemy.health = 8
            ctx.character({ softenemy = enemy, softinteract = enemy })
            ctx.character({ softinteract = false })
            local f, hidden = CreateFrame("Frame")
            f:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")
            f:SetScript("OnEvent", function(_, _, prior, current)
                hidden = prior == nil and type(issecretvalue) == "function" and issecretvalue(current)
            end)
            local events = table.concat(got, ",")
            ctx.character({ secrets = { identity = true }, softinteract = enemy })
            return J(events, UnitIsUnit("target","softenemy"), UnitTokenFromGUID("Player-2"), hidden)
        end, toc), "returned [PLAYER_SOFT_ENEMY_CHANGED,PLAYER_SOFT_FRIEND_CHANGED,PLAYER_SOFT_INTERACT_CHANGED|nil|Creature-1,PLAYER_SOFT_INTERACT_CHANGED|Creature-1|nil|true|softfriend|"..tostring(toc == FOREVER).."]")
    end)
    test("unit feedback: "..toc.." combo target and health adjustment", function()
        T.eq(ok(9, function(ctx)
            local got = watch("COMBO_TARGET_CHANGED", "UNIT_MAX_HEALTH_MODIFIERS_CHANGED")
            local function set(guid, points, loss)
                ctx.character({ player = { comboTargetGUID = guid, comboPoints = points, percentMaxHealthAdjusted = loss },
                    target = { name = "Guard", guid = "Creature-1" }, mouseover = { name = "Scout", guid = "Creature-2" } })
                return GetComboPoints("player", "target")
            end
            local a = set("Creature-1", 2, 0.25)
            local b = set("Creature-1", 3, 0.25)
            local c = set("Creature-2", 1, 0.25)
            local d = GetComboPoints("player", "mouseover")
            set(nil, 0)
            return J(a,b,c,d,table.concat(got, ","))
        end, toc), "returned [2|3|0|1|UNIT_MAX_HEALTH_MODIFIERS_CHANGED|player|0.25,COMBO_TARGET_CHANGED,COMBO_TARGET_CHANGED,UNIT_MAX_HEALTH_MODIFIERS_CHANGED|player|0,COMBO_TARGET_CHANGED]")
    end)
    test("unit feedback: "..toc.." filtered health adjustment", function()
        T.eq(ok(9, function(ctx)
            local f, got = CreateFrame("Frame"), {}
            f:RegisterUnitEvent("UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "target")
            f:SetScript("OnEvent", function(_, _, unit, loss)
                got[#got+1] = J(unit, issecretvalue and issecretvalue(loss) or false)
            end)
            local enemy = { name = "Guard", guid = "Creature-1" }
            ctx.character({ target = enemy })
            enemy.percentMaxHealthAdjusted = 0.5
            ctx.character({ target = enemy, player = { percentMaxHealthAdjusted = 0.2 }, secrets = { health = true } })
            return table.concat(got, ",")
        end, toc), "returned [target|"..tostring(toc == FOREVER).."]")
    end)
    test("soft targets: "..toc.." distance boundary and player cap changes", function()
        T.eq(ok(9, function(ctx)
            local got = watch("UNIT_DISTANCE_CHECK_UPDATE", "PLAYER_MAX_LEVEL_UPDATE")
            for _, yd in ipairs({249, 250, 251, 249}) do
                ctx.character({ player = { maxLevel = 50 }, target = { name = "Guard", guid = "Creature-1", distance = yd },
                    group = { members = { { name = "Friend", distance = yd } } } })
            end
            return table.concat(got, ",")
        end, toc), "returned [PLAYER_MAX_LEVEL_UPDATE|player,UNIT_DISTANCE_CHECK_UPDATE|party1|false,UNIT_DISTANCE_CHECK_UPDATE|target|false,UNIT_DISTANCE_CHECK_UPDATE|party1|true,UNIT_DISTANCE_CHECK_UPDATE|target|true]")
    end)
    test("match signals: "..toc.." entering and leaving a timed battleground", function()
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYER_ENTERING_BATTLEGROUND", "START_TIMER", "STOP_TIMER_OF_TYPE")
            local bg = { type = "pvp", instanceID = 489, startTimer = { remaining = 20, total = 60 } }
            ctx.character({ instance = bg })
            ctx.character({ instance = bg })
            bg.startTimer = nil
            ctx.character({ instance = bg })
            ctx.character({ instance = false })
            local valid = pcall(ctx.character, { instance = { type = "pvp", startTimer = { remaining = 50, total = 5 } } })
            local kind = Enum.StartTimerType.PvPBeginTimer
            return J(valid, got[1], got[2] == J("START_TIMER",kind,20,60), got[3] == J("STOP_TIMER_OF_TYPE",kind), #got)
        end, toc), "returned [false|PLAYER_ENTERING_BATTLEGROUND|true|true|3]")
    end)
    test("match signals: "..toc.." encounter cancels only an active player countdown", function()
        T.eq(ok(9, function(ctx)
            local got = watch("CANCEL_PLAYER_COUNTDOWN")
            ctx.character({ group = { members = { { name = "Ally" } } } })
            local pull = { encounters = { lifecycle = { encounterID = 1, encounterName = "Boss", difficultyID = 1, groupSize = 2 } } }
            C_PartyInfo.DoCountdown(1)
            ctx.advance(2)
            ctx.character(pull)
            local expired = #got
            ctx.character({ encounters = false })
            C_PartyInfo.DoCountdown(5)
            ctx.character(pull)
            ctx.character(pull)
            return J(expired, #got, got[1])
        end, toc), "returned [0|1|CANCEL_PLAYER_COUNTDOWN|nil|true]")
    end)
    test("match signals: "..toc.." arena visibility is independent of prep specs", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ARENA_OPPONENT_UPDATE")
            local opponent = { specID = 71 }
            local patch = { pvp = { arena = { opponent } } }
            ctx.character(patch)
            opponent.visible = true
            ctx.character(patch)
            ctx.character(patch)
            opponent.visible = false
            ctx.character(patch)
            ctx.character({ pvp = false })
            return table.concat(got, ",")
        end, toc), "returned [ARENA_OPPONENT_UPDATE|arena1|seen,ARENA_OPPONENT_UPDATE|arena1|unseen,ARENA_OPPONENT_UPDATE|arena1|cleared]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("gear progress: "..toc.." compare effective level and instance size", function()
        T.eq(ok(9, function(ctx)
            local got = watch("PLAYER_AVG_ITEM_LEVEL_UPDATE", "INSTANCE_GROUP_SIZE_CHANGED")
            local patch = { equipment = { [1] = { id = 12640, itemLevel = 48 } },
                instance = { instanceID = 5, groupSize = 3 } }
            ctx.character(patch)
            patch.equipment[4] = { id = 38, itemLevel = 20 }
            ctx.character(patch)
            patch.instance.groupSize = 4
            ctx.character(patch)
            local size = select(9, GetInstanceInfo())
            local avg = GetAverageItemLevel()
            PickupInventoryItem(1)
            PutItemInBackpack()
            return J(avg, size, (GetAverageItemLevel()), table.concat(got, ","))
        end, toc), "returned [3|4|0|PLAYER_AVG_ITEM_LEVEL_UPDATE,INSTANCE_GROUP_SIZE_CHANGED,PLAYER_AVG_ITEM_LEVEL_UPDATE]")
    end)
    test("gear progress: "..toc.." flyout changes use spell IDs across slot moves", function()
        T.eq(ok(9, function(ctx)
            local got = watch("SPELL_FLYOUT_UPDATE")
            local slot = { spellID = 78, isKnown = false }
            local patch = { flyouts = { [12] = { slots = { slot, 99 } } } }
            ctx.character(patch)
            patch.flyouts[12].slots = { 99, slot }
            ctx.character(patch)
            slot.isKnown = true
            ctx.character(patch)
            ctx.character(patch)
            slot.isKnown = false
            ctx.character(patch)
            return table.concat(got, ",")
        end, toc), "returned [SPELL_FLYOUT_UPDATE|12|78|true,SPELL_FLYOUT_UPDATE|12|78|false]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("recipe events: "..toc.." only a learned personal recipe triggers an alert", function()
        T.eq(ok(9, function(ctx)
            local got = watch("NEW_RECIPE_LEARNED", "TRADE_SKILL_NAME_UPDATE")
            local r = { recipeID = 23, learned = false }
            local other = { recipeID = 20, info = { learned = false } }
            local t = { open = true, name = "A", recipes = { r, other } }
            ctx.character({ tradeskill = t })
            t.recipes, t.name = { other, r }, "B"
            r.learned = true
            ctx.character({ tradeskill = t })
            ctx.character({ tradeskill = t })
            t.linked, other.info.learned = true, true
            ctx.character({ tradeskill = t })
            return table.concat(got, ",")
        end, toc), "returned [TRADE_SKILL_NAME_UPDATE,NEW_RECIPE_LEARNED|23]")
    end)
end

for _, toc in ipairs({ ERA, FOREVER }) do
    test("achievement events: "..toc.." tracked criterion progress and completion", function()
        T.eq(ok(9, function(ctx)
            local got = watch("CRITERIA_UPDATE", "TRACKED_ACHIEVEMENT_UPDATE", "CRITERIA_EARNED", "ACHIEVEMENT_EARNED")
            local c = { criteriaID = 45, criteriaString = "Find", quantity = 1 }
            local row = { criteria = { c } }
            local a = { available = true, [7] = row }
            ctx.character({ achievements = a })
            if AddTrackedAchievement then
                AddTrackedAchievement(7)
                a.tracked = { 7 }
            else
                C_ContentTracking.StartTracking(Enum.ContentTrackingType.Achievement, 7)
            end
            c.quantity, c.completed = 2, true
            ctx.character({ achievements = a })
            ctx.character({ achievements = a })
            row.completed = true
            ctx.character({ achievements = a })
            ctx.character({ achievements = a })
            return table.concat(got, ",")
        end, toc), "returned [CRITERIA_UPDATE,TRACKED_ACHIEVEMENT_UPDATE|7|45,CRITERIA_EARNED|7|Find"
            .. (toc == FOREVER and "|false" or "") .. ",ACHIEVEMENT_EARNED|7|false]")
    end)
    test("achievement events: "..toc.." distinguish existing account credit from first completion", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ACHIEVEMENT_EARNED", "TRACKED_ACHIEVEMENT_UPDATE", "CRITERIA_UPDATE")
            local a = { available = true, [7] = { completed = true }, [2] = { completed = false },
                [3] = { isGuild = true }, [4] = { criteria = { { quantity = 0 } } } }
            ctx.character({ achievements = a })
            a[7].wasEarnedByMe, a[2].completed, a[3].completed = true, true, true
            a[4].criteria[1].quantity = 1
            ctx.character({ achievements = a })
            a.available, a[4].completed = false, true
            ctx.character({ achievements = a })
            return table.concat(got, ",")
        end, toc), "returned [ACHIEVEMENT_EARNED|2|false,CRITERIA_UPDATE,ACHIEVEMENT_EARNED|7|true]")
    end)
end

test("player records: Era tracks distinct achievement IDs in insertion order", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ achievements = { [5] = { name = "A" }, [3] = { name = "B" } } })
        AddTrackedAchievement(5); AddTrackedAchievement(3); AddTrackedAchievement(5); AddTrackedAchievement(99)
        local a = J(GetNumTrackedAchievements(), GetTrackedAchievements())
        RemoveTrackedAchievement(5)
        return J(a, IsTrackedAchievement(5), IsTrackedAchievement(3), GetTrackedAchievements())
    end, ERA), "returned [2|5|3|false|true|3]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("notch inventory: " .. toc .. " display presence, view overlap and shift preference are independent", function()
        T.eq(ok(9, function(ctx)
            local u = C_UI
            local before = J(u.DoesAnyDisplayHaveNotch(), u.ShouldUIParentAvoidNotch(), u.GetTopRightNotchSafeRegion())
            ctx.state({ video = { notchPresent = true } })
            local away = J(u.DoesAnyDisplayHaveNotch(), u.GetTopLeftNotchSafeRegion())
            local height = select(2, GetPhysicalScreenSize())
            UIParent:SetSize(1024, 768)
            ctx.state({ video = { notchPresent = true, notchLeft = {0, 600, 0, height/16}, notchRight = {680, 1280, 0, height/16} } })
            local got = watch("NOTCHED_DISPLAY_MODE_CHANGED")
            UpdateUIParentPosition()
            local function offset() return select(5, UIParent:GetPointByName("TOPLEFT")) + 0 end
            local pos = offset()
            SetCVar("NotchedDisplayMode", 0)
            SetCVar("NotchedDisplayMode", 0)
            local overlap = J(u.ShouldUIParentAvoidNotch(), offset(), #got)
            C_CVar.SetCVar("NotchedDisplayMode", 1)
            local roots = not u.GetUIParent or u.GetUIParent() == UIParent and u.GetWorldFrame() == WorldFrame
            return J(before, away, pos, overlap, offset(), #got, roots, select(2, u.GetTopRightNotchSafeRegion()) == 1280)
        end, toc), "returned [false|true|0|0|0|0|true|0|0|0|0|-48|false|0|1|-48|2|true|true]")
    end)
    test("notch inventory: " .. toc .. " bars sort above the world and share the UI offset", function()
        T.eq(ok(9, function()
            local function add(height, priority, above)
                local f = CreateFrame("Frame")
                f:SetHeight(height)
                f.GetDebugBarDisplayProperties = function(self) return self:IsShown(), above end
                DebugBarManager:AddBar(f, priority)
                return f
            end
            local low, high, top = add(10, 1, false), add(7, 2, false), add(5, 0, true)
            local function offset(f) return select(5, f:GetPointByName("TOPLEFT")) + 0 end
            local before = J(DebugBarManager:GetTotalHeight(), offset(top), offset(high), offset(low), offset(UIParent))
            high:Hide()
            DebugBarManager:UpdateAnchors()
            return J(before, offset(low), DebugBarManager:GetTotalHeight(), offset(UIParent))
        end, toc), "returned [22|0|-5|-12|-22|-5|15|-15]")
    end)

    test("graphics census: " .. toc .. " display options separate monitor, DPI and UI scale", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ screen = { width = 2048, height = 1024, uiScale = 0.9 } })
            local before = J(GetDefaultScale(), GetScreenDPIScale(), GetMonitorCount(), IsOutlineModeSupported())
            ctx.state({ video = { dpiScale = 2, outline = true, monitors = {
                { name = "Left", default = { x = 1920, y = 1080 } },
                { name = "Right", primary = true, default = { x = 2560, y = 1440 } },
            } } })
            local options = {}
            for index = 2, GetMonitorCount() do
                local name, primary = GetMonitorName(index)
                local size = C_VideoOptions.GetDefaultGameWindowSize(index - 1)
                options[#options+1] = J(name, primary, size.x)
            end
            local shown = J(GetScreenDPIScale(), GetDefaultScale(), IsOutlineModeSupported(), GetMonitorName(4) == nil,
                C_VideoOptions.GetDefaultGameWindowSize(0).x)
            ctx.state({ video = { monitors = { [2] = { default = { x = 1024, y = 768 } } } } })
            return J(before, table.concat(options, ","), shown, GetMonitorCount(), GetScreenDPIScale(),
                GetMonitorName(3) == nil, IsOutlineModeSupported())
        end, toc), "returned [0.75|1|2|false|Left|false|1920,Right|true|2560|2|0.75|true|true|2560|3|1|true|false]")
    end)
    test("graphics census: " .. toc .. " explicit default mode survives primary monitor mapping", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ video = { dpiScale = -1, monitors = {
                [0] = { default = { x = 1280, y = 720 } },
                [1] = { default = { x = 1920, y = 1080 }, primary = true },
            } } })
            local v = C_VideoOptions
            return J(GetScreenDPIScale(), GetMonitorCount(), v.GetDefaultGameWindowSize(0).x,
                v.GetDefaultGameWindowSize(1).x, GetMonitorName(2))
        end, toc), "returned [1|2|1280|1920|nil|true]")
    end)
    test("graphics census: " .. toc .. " monitor and mode selection return isolated sizes", function()
        T.eq(ok(9, function(ctx)
            local v = C_VideoOptions
            ctx.state({ video = { current = { x = 900, y = 600 }, adapters = { { name = "GPU" } }, spellVisualDensity = true,
                monitors = { [2] = { default = { x = 1600, y = 900 }, fullscreen = { { x = 1280, y = 720 } },
                    windowed = { { x = 800, y = 600 } } } } } })
            v.GetGxAdapterInfo()[1].name = "changed"
            v.GetGameWindowSizes(2, true)[1].x = 3
            local got = watch("DISPLAY_SIZE_CHANGED")
            v.SetGameWindowSize(0, 2)
            local before = v.GetCurrentGameWindowSize()
            SetCVar("gxMonitor", 2)
            SetCVar("gxMaximize", 1)
            v.SetGameWindowSize(1280, 720)
            v.SetGameWindowSize(1280, 720)
            local explicit = v.GetCurrentGameWindowSize()
            v.SetGameWindowSize(0, 0)
            v.SetGameWindowSize(0, 0)
            ctx.advance(0)
            return J(before.x, explicit.y, v.GetCurrentGameWindowSize().y, v.GetDefaultGameWindowSize(2).x, v.GetGameWindowSizes(2, true)[1].x,
                v.GetGameWindowSizes(2, false)[1].x, v.GetGxAdapterInfo()[1].name, v.IsSpellVisualDensitySystemSupported(), #got)
        end, toc), "returned [900|720|900|1600|1280|800|GPU|true|2]")
    end)
    test("graphics settings model: " .. toc .. " display selection and rendering use independent state", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ video = { current = { x = 900, y = 600 }, renderScaleMin = 0.25, renderScaleMax = 1.5,
                monitors = { [2] = {
                    default = { x = 1600, y = 1000 },
                    fullscreen = { { x = 1400, y = 900 } },
                    windowed = { { x = 800, y = 500 } },
                } } } })
            SetCVar("gxMonitor", 2)
            SetCVar("gxMaximize", 1)
            SetCVar("RenderScale", 0.5)
            local events = watch("DISPLAY_SIZE_CHANGED")
            SetSelectedScreenResolutionIndex(2)
            local before = J(C_VideoOptions.GetCurrentGameWindowSize().x, GetMonitorAspectRatio(),
                GetMinRenderScale(), GetMaxRenderScale(), GetCurrentScaledResolution())
            SetSelectedScreenResolutionIndex(1)
            SetSelectedScreenResolutionIndex(1)
            local fullscreen = J(C_VideoOptions.GetCurrentGameWindowSize().x, GetCurrentScaledResolution())
            ToggleWindowed()
            SetSelectedScreenResolutionIndex(1)
            ctx.advance(0)
            return J(before, fullscreen, GetCVarBool("gxMaximize"), #events, GetCurrentScaledResolution())
        end, toc), "returned [900|1.6|0.25|1.5|450|300|1400|700|450|false|2|400|250]")
    end)
    test("graphics settings model: " .. toc .. " capabilities and presets follow hardware profiles", function()
        T.eq(ok(9, function(ctx)
            ctx.state({ video = {
                graphicsAPIs = { "MTL", "auto" }, currentGraphicsAPI = "MTL", highResTextures = true,
                fxaa = true, cmaa2 = true, msaa = true, capabilities = { example = true },
                recommendedGraphicsQuality = 7,
                graphicsPresets = {
                    graphicsShadowQuality = { [7] = 4 },
                    raidGraphicsShadowQuality = { [5] = 2 },
                },
                graphicsErrors = { VrsMode = { [2] = 11 } },
                graphicsSettingErrors = { raidGraphicsShadowQuality = { [5] = 3 } },
            } })
            SetCVar("gxapi", "auto")
            SetCVar("graphicsQuality", 1)
            local api = J(GetCurrentGraphicsAPI(), GetGraphicsAPIs())
            local aa = J(MultiSampleAntiAliasingSupported(), AntiAliasingSupported())
            local caps = J(GetVideoCaps("example"), GetVideoCaps("missing"))
            local start = GetCurrentGraphicsSetting()
            SetCurrentGraphicsSetting(10)
            local rejected = GetCurrentGraphicsSetting()
            SetCurrentGraphicsSetting(5, true)
            local raid = GetCurrentGraphicsSetting(true)
            AutoChooseCurrentGraphicsSetting()
            local highRes = toc == ERA and AreHighResTexturesAvailable or C_VideoOptions.AreHighResTexturesAvailable
            return J(api, aa, caps, highRes(), start, rejected, raid, GetCurrentGraphicsSetting(),
                GetGraphicsCVarValueForQualityLevel("graphicsShadowQuality", 7, false),
                GetGraphicsCVarValueForQualityLevel("raidGraphicsShadowQuality", 5, true),
                IsGraphicsCVarValueSupported("VrsMode", 2),
                IsGraphicsSettingValueSupported("raidGraphicsShadowQuality", 5, true),
                IsGraphicsCVarValueSupported("VrsMode", 0))
        end, toc), "returned [MTL|MTL|auto|true|true|false|true|true|false|true|1|1|5|7|4|2|11|3|nil]")
    end)
    test("graphics census: " .. toc .. " atlas identity is independent of texture file ID", function()
        T.eq(ok(9, function(ctx)
            local t = C_Texture
            ctx.state({ textures = { atlases = { ["Fixture-Graphics"] = { atlasID = 42, elementID = 91, file = 145, width = 11, height = 13 } },
                files = { [145] = "Fixture.blp" } } })
            local count = 0
            for _, name in ipairs(t.GetAtlasElements()) do if name == "Fixture-Graphics" then count = count + 1 end end
            t.GetAtlasInfo("Fixture-Graphics").width = 1
            return J(count, t.GetAtlasInfo("fixture-graphics").width, t.GetAtlasExists("Fixture-Graphics"), t.GetAtlasExists("Missing-Graphic"),
                t.GetAtlasID("Fixture-Graphics"), t.GetAtlasElementID("fixture-graphics"), t.GetFilenameFromFileDataID(145))
        end, toc), "returned [1|11|true|false|42|91|Fixture.blp]")
    end)
    test("graphics census: " .. toc .. " title icons and URL results use fixture assets only", function()
        T.eq(ok(9, function(ctx)
            local t, tex = C_Texture, CreateFrame("Frame"):CreateTexture()
            ctx.character({ titleIcons = { WOW = { [2] = { alt = 123 } } } })
            t.SetTitleIconTexture(tex, "WOW", 2, "alt")
            local icon = tex:GetTexture()
            t.ClearTitleIconTexture(tex)
            local cleared = tex:GetTexture() == nil
            ctx.state({ textures = { urls = { fixture = 345 } } })
            local events = {}
            local f = CreateFrame("Frame")
            f:RegisterEvent("URL_TEXTURE_REQUEST_RESULT")
            f:SetScript("OnEvent", function(_, _, target, code) if target == tex then events[#events + 1] = code end end)
            t.SetURLTexture(tex, "fixture")
            t.SetURLTexture(tex, "unknown")
            ctx.advance(0)
            return J(icon, cleared, tex:GetTexture(), events[1] == Enum.UrlTextureResult.Found, events[2] == Enum.UrlTextureResult.NotAllowed)
        end, toc), "returned [123|true|345|true|true]")
    end)
    test("graphics census: " .. toc .. " preview and local authorization require explicit outcomes", function()
        T.eq(ok(9, function(ctx)
            local p, tex = C_PhotoSharing, CreateFrame("Frame"):CreateTexture()
            local disabled = J(p.IsEnabled(), p.IsAuthorized())
            ctx.state({ photoSharing = { enabled = true, authURL = "fixture", authorizedOnComplete = true, preview = 234,
                cropRatio = 1.5, uploadStatus = Enum.PhotoSharingUploadStatus.Success } })
            local events = watch("PHOTO_SHARING_SCREENSHOT_READY", "PHOTO_SHARING_PHOTO_UPLOAD_STATUS")
            p.CompleteAuthorizationFlow("ignored")
            local early = p.IsAuthorized()
            p.TakePhoto()
            p.SetScreenshotPreviewTexture(tex)
            p.BeginAuthorizationFlow()
            p.CompleteAuthorizationFlow("callback")
            local configured = p.GetStatus() == Enum.PhotoSharingStatus.Configured
            p.UploadPhotoToService()
            p.ClearAuthorization()
            ctx.advance(0)
            return J(disabled, early, tex:GetTexture(), p.GetCropRatio(), p.GetPhotoSharingAuthURL(), configured, p.IsAuthorized(), unpack(events))
        end, toc), "returned [false|false|false|234|1.5|fixture|true|false|PHOTO_SHARING_SCREENSHOT_READY|PHOTO_SHARING_PHOTO_UPLOAD_STATUS|2]")
    end)
end

test("graphics census: recording has priority over colliding atlas metadata", function()
    T.eq(ok(9, function(ctx)
        local before = C_Texture.GetAtlasInfo("Fixture-Icon").width
        ctx.state({ textures = { atlases = { ["fixture-icon"] = { width = 12, height = 6 } } } })
        local count = 0
        for _, name in ipairs(C_Texture.GetAtlasElements()) do if name:lower() == "fixture-icon" then count = count + 1 end end
        return J(before, C_Texture.GetAtlasInfo("fixture-icon").width, C_Texture.GetAtlasExists("FIXTURE-ICON"), count)
    end, ERA, W.REC), "returned [24|24|true|1]")
end)

test("graphics census: Forever capability flags are independent", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ video = { highResTextures = true, linear = true, pbrWater = true } })
        local v = C_VideoOptions
        return J(v.AreHighResTexturesAvailable(), v.IsLinearEnabledOnStart(), v.IsOutlineModeSupported(), v.IsPBRWaterSupported(),
            v.IsSecondaryLightingSupported())
    end, FOREVER), "returned [true|true|false|true|false]")
end)

test("player records: program icons call back after the request and distinguish missing versions", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ titleIcons = { WOW = { [1] = 321, [2] = { alt = 123 } } } })
            local calls = {}
            local function done(success, id) calls[#calls + 1] = J(success, id) end
            C_Texture.GetTitleIconTexture("WOW", 1, done)
            C_Texture.GetTitleIconTexture("WOW", 2, done, "alt")
            C_Texture.GetTitleIconTexture("WOW", 3, done)
            local before = #calls
            ctx.advance(0)
            return J(before, C_Texture.IsTitleIconTextureReady("WOW", 1), C_Texture.IsTitleIconTextureReady("WOW", 3), unpack(calls))
        end, toc), "returned [0|true|false|true|321|true|123|false|0]")
    end
end)

test("quest views: Era actions keep the selected and pending quest across header changes", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { header = true, title = "A" }, { title = "First", id = 1, watched = true },
            { header = true, title = "B" }, { title = "Last", id = 2, abandonText = "Supplies", party = { party1 = true } }, selected = 4 } })
        SetAbandonQuest()
        CollapseQuestHeader(1)
        local n, total = GetNumQuestLogEntries()
        local a = J(n, total, GetQuestLogSelection(), GetQuestLogSelectedID(), GetQuestLogIndexByID(1),
            GetQuestLogTitle(3), GetAbandonQuestItems(), IsUnitOnQuest(3, "party1"))
        ExpandQuestHeader(0)
        SelectQuestLogEntry(2)
        AbandonQuest()
        return J(a, GetQuestLogSelectedID(), GetQuestLogIndexByID(2), GetQuestIndexForWatch(1))
    end, ERA), "returned [3|2|3|2|0|Last|Supplies|true|1|0|2]")
end)

test("quest views: Forever hidden quests stay active and watched without leaking adjacent rows", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { header = true, title = "A" }, { title = "First", id = 1, watched = true },
            { header = true, title = "B" }, { title = "Last", id = 2 } } })
        local q = C_QuestLog
        CollapseQuestHeader(0)
        local a = J(q.GetNumQuestLogEntries(), q.GetInfo(2).isCollapsed, q.IsOnQuest(1), q.GetLogIndexForQuestID(1),
            q.GetQuestIDForQuestWatchIndex(1), q.GetHeaderIndexForQuest(2))
        ExpandQuestHeader(2)
        return J(a, q.GetInfo(3).questID, q.GetInfo(4), q.GetLogIndexForQuestID(2))
    end, FOREVER), "returned [2|true|true|nil|1|2|2|nil|3]")
end)

test("quest views: popups deduplicate by ID and reset time follows the shared clock", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.state({ flags = { dailyResetHour = 8 } })
            ctx.character({ quests = { dailyCompleted = 4 } })
            local added = AddAutoQuestPopUp(5, "OFFER")
            AddAutoQuestPopUp(5, "OFFER")
            AddAutoQuestPopUp(6, "COMPLETE")
            local n = GetNumAutoQuestPopUps()
            RemoveAutoQuestPopUp(5)
            return J(added, n, GetNumAutoQuestPopUps(), GetDailyQuestsCompleted(),
                GetQuestResetTime() == C_DateAndTime.GetSecondsUntilDailyReset(), GetAutoQuestPopUp(1))
        end, toc), "returned [true|2|1|4|true|6|COMPLETE]")
    end
end)

test("quest views: reward records are copied and account history stays separate", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 7, title = "Seven", calling = true, relatedUnits = { target = true },
            rewardCurrencies = { { currencyID = 4 } }, choiceCurrencies = { { currencyID = 5 } },
            reputationRewards = { { factionID = 12 } } }, accountCompleted = { 8 }, disabled = { 9 } } })
        local q = C_QuestLog
        C_QuestInfoSystem.GetQuestRewardCurrencies(7)[1].currencyID = 0
        return J(q.GetQuestRewardCurrencyInfo(7, 1, false).currencyID, q.GetQuestRewardCurrencyInfo(7, 1, true).currencyID,
            q.GetQuestLogMajorFactionReputationRewards(7)[1].factionID, q.IsQuestCalling(7), q.UnitIsRelatedToActiveQuest("target"),
            q.IsQuestDisabledForSession(9), q.IsQuestFlaggedCompletedOnAccount(8), q.IsQuestFlaggedCompleted(8))
    end, FOREVER), "returned [4|5|12|true|true|true|true|false]")
end)

test("quest views: daily turn-in increments once and tag fields preserve false", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { title = "Daily", id = 4, tag = { tagID = 1, tagName = "Group", isElite = false } } },
            questgiver = { active = { { title = "Daily", id = 4, daily = true } } } })
        local tag = J(GetQuestTagInfo(4))
        SelectActiveQuest(1)
        GetQuestReward()
        GetQuestReward()
        return J(tag, GetDailyQuestsCompleted())
    end, ERA), "returned [1|Group|nil|nil|false|nil|nil|1]")
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { title = "Choice", id = 2, choices = { 118, { lootType = 1 } } } } })
        C_QuestLog.SetSelectedQuest(2)
        return J(GetQuestLogChoiceInfoLootType(1), GetQuestLogChoiceInfoLootType(2))
    end, FOREVER), "returned [0|1]")
end)

test("quest queries abandon the confirmed quest even after the selection changes", function()
    T.eq(ok(9, function(ctx)
        local log = C_QuestLog
        ctx.character({ quests = { { id = 1, title = "One", abandonItems = { 118, 159 } }, { id = 2, title = "Two", canAbandon = false } } })
        log.SetSelectedQuest(1)
        log.SetAbandonQuest()
        log.SetSelectedQuest(2)
        local before = J(log.GetAbandonQuest(), table.concat(log.GetAbandonQuestItems() or {}, ","), log.CanAbandonQuest(1),
            log.CanAbandonQuest(2), log.CanAbandonQuest(99))
        log.AbandonQuest()
        log.AbandonQuest()
        return J(before, log.IsOnQuest(1), log.IsOnQuest(2), log.GetSelectedQuest(), (log.GetAbandonQuest()))
    end, FOREVER), "returned [1|118,159|true|false|false|false|true|2|0]")
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { selected = 1, { id = 11, title = "Requested" }, { id = 12, title = "Other" } } })
        SetAbandonQuest()
        SelectQuestLogEntry(2)
        local name = GetAbandonQuestName()
        AbandonQuest()
        return J(name, GetAbandonQuestName() == nil, GetQuestLogSelectedID())
    end, ERA), "returned [Requested|true|12]")
end)

test("quest log text uses log indices and reward helpers prefer the first top quality item", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = { selected = 2, { title = "Area", header = true },
                { id = 20, title = "Work", description = "Find", objectiveText = "Wool", completionText = "Done",
                    requiredMoney = 15, pushable = true, rewards = { { id = 118, quality = 2 } },
                    choices = { { id = 159, quality = 2 }, { id = 2589, quality = 3 } } },
                { id = 30, title = "Tie", rewards = { { id = 118, quality = 2 } }, choices = { { id = 159, quality = 2 } } }
            } })
            local text = J(GetQuestLogQuestText()) .. "#" .. J(GetQuestLogCompletionText(2), GetQuestLogCompletionText(1) == nil)
            if GetQuestLogPushable then return text, GetQuestLogPushable() and GetQuestLogRequiredMoney() == 15 end
            local i, kind = QuestUtils_GetBestQualityItemRewardIndex(20)
            local _, _, _, _, _, id = QuestUtils_GetQuestLogRewardInfo(i, 20, kind)
            local tie, t = QuestUtils_GetBestQualityItemRewardIndex(30)
            return text, i == 2 and kind == "choice" and id == 2589 and tie == 1 and t == "reward"
        end, client), "returned [Find|Wool#Done|true, true]")
    end
end)

test("quest log rewards reject invalid choices before money or completion changes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = { { id = 21, title = "Pick" } },
                questgiver = { active = { { id = 21, title = "Pick", choices = { 118, 159 }, rewardMoney = 50 } } } })
            SelectActiveQuest(1)
            GetQuestReward(3)
            local before = J(GetMoney(), #ctx.character().quests)
            GetQuestReward(1)
            return before .. "#" .. J(GetMoney(), #ctx.character().quests)
        end, client), "returned [0|1#50|0]")
    end
end)

test("quest log rewards use quest IDs, preserve selection and expose item details", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = {
                { title = "Zone", header = true },
                { id = 90, title = "First", rewardMoney = 3, choices = { 118, 159 } },
                { id = 2, title = "Second", rewardMoney = 40, rewardXP = 75,
                    rewards = { { id = 2589, name = "Cloth", count = 4, texture = 9, quality = 2, usable = false, link = "cloth", itemLevel = 8 } },
                    choices = { { id = 2592, name = "Wool", texture = 12, quality = 1 } } }
            } })
            if SelectQuestLogEntry then SelectQuestLogEntry(2) else C_QuestLog.SetSelectedQuest(90) end
            local counts = J(GetNumQuestLogChoices(), GetNumQuestLogRewards(), GetNumQuestLogChoices(2), GetNumQuestLogRewards(2))
            local detail = J(GetQuestLogRewardInfo(1, 2)) .. "#" .. J(GetQuestLogChoiceInfo(1, 2))
            local values = J(GetQuestLogRewardMoney(2), GetQuestLogRewardXP(2), GetQuestLogItemLink("reward", 1, 2),
                GetQuestLogRewardMoney(), GetNumQuestLogChoices(404), GetQuestLogRewardInfo(2, 2) == nil)
            return counts .. "#" .. detail .. "#" .. values
        end, client), "returned [2|0|1|1#Cloth|9|4|2|false|2589|8#Wool|12|1|1|true|2592#40|75|cloth|3|0|true]")
    end
end)

test("quest log watches skip headers and report a single change for each transition", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = { { title = "Area", header = true, watched = true },
                { title = "Collect", id = 91, objectives = { { text = "Cloth" }, { text = "Wool" } } } } })
            local events = watch("QUEST_WATCH_LIST_CHANGED")
            local state
            if AddQuestWatch then
                SelectQuestLogEntry(2)
                AddQuestWatch(1)
                AddQuestWatch(2)
                AddQuestWatch(2)
                state = J(GetNumQuestWatches(), GetQuestIndexForWatch(1), GetQuestLogSelectedID(), IsQuestWatched(1))
                RemoveQuestWatch(2)
                RemoveQuestWatch(2)
            else
                local log = C_QuestLog
                log.AddQuestWatch(91)
                log.AddQuestWatch(91)
                state = J(log.GetNumQuestWatches(), log.GetNumQuestObjectives(91), log.GetQuestIDForQuestWatchIndex(1),
                    log.GetQuestIDForLogIndex(1) ~= nil or log.GetQuestIDForLogIndex(2) ~= 91)
                log.RemoveQuestWatch(91)
                log.RemoveQuestWatch(91)
            end
            ctx.advance(0)
            return state .. "#" .. table.concat(events, ",")
        end, client), "returned [1|2|91" .. (client == ERA and "" or "|false") .. "#QUEST_WATCH_LIST_CHANGED|91|true,QUEST_WATCH_LIST_CHANGED|91|false]")
    end
end)

test("quest log rewards follow the selected entry when an earlier quest leaves", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ quests = { selected = 2, { id = 11, title = "First" }, { id = 22, title = "Second", rewardMoney = 70 } },
                questgiver = { active = { { id = 11, title = "First", completable = true } } } })
            SelectActiveQuest(1)
            GetQuestReward()
            return J(ctx.character().quests.selected, GetQuestLogRewardMoney())
        end, client), "returned [1|70]")
    end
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
    end, FOREVER), "returned [nil|nil|true|false|true|false|Go east|0|nil#true|true|false|true#2|1|11|0|nil|nil|true|QUEST_WATCH_LIST_CHANGED|12|true,QUEST_WATCH_LIST_CHANGED|12|false,QUEST_REMOVED|11|false]")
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

test("equipment set batch: ignored slots survive edits and spec assignment moves between sets", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EquipmentSet
            ctx.character({ equipment = { [1] = 12640, [2] = 1001 } })
            api.IgnoreSlotForSave(2)
            api.CreateEquipmentSet("One", 42)
            local id = api.GetEquipmentSetID("One")
            api.ClearIgnoredSlotsForSave()
            local ignored = api.GetIgnoredSlots(id)
            ignored[2] = false
            local first = J(api.IsSlotIgnoredForSave(2), api.GetIgnoredSlots(id)[2], api.GetItemIDs(id)[2],
                api.GetItemLocations(id)[2], (select(9, api.GetEquipmentSetInfo(id))))
            api.ModifyEquipmentSet(id, "Plan", 77)
            api.CreateEquipmentSet("Two")
            local other = api.GetEquipmentSetID("Two")
            api.AssignSpecToEquipmentSet(id, 1)
            api.AssignSpecToEquipmentSet(other, 1)
            local moved = J(api.GetEquipmentSetAssignedSpec(id), api.GetEquipmentSetForSpec(1), api.GetEquipmentSetAssignedSpec(other))
            api.UnassignEquipmentSetSpec(other)
            api.IgnoreSlotForSave(1)
            api.UnignoreSlotForSave(1)
            api.SaveEquipmentSet(id)
            return J(first, api.GetNumEquipmentSets(), api.GetEquipmentSetID("Plan"), api.GetEquipmentSetID("One"),
                (select(2, api.GetEquipmentSetInfo(id))), api.GetItemIDs(id)[2], moved, (api.GetEquipmentSetForSpec(1)))
        end, client), "returned [false|true|nil|1|1|2|0|nil|77|1001|nil|1|1|nil]")
    end
end)

test("equipment set batch: locations consume duplicate items once and track locks across moves", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api = C_EquipmentSet
            ctx.character({ equipment = { [11] = 1234, [12] = 1234 } })
            api.CreateEquipmentSet("Rings")
            local id = api.GetEquipmentSetID("Rings")
            ctx.character({ equipment = false, bags = { [1] = { slots = { [3] = 1234 } } } })
            local loc = api.GetItemLocations(id)
            local one = J(loc[11] == 0x300103, loc[12], J(select(5, api.GetEquipmentSetInfo(id))), api.EquipmentSetContainsLockedItems(id))
            C_Item.LockItem(ItemLocation:CreateFromBagAndSlot(1, 3))
            local locked = api.EquipmentSetContainsLockedItems(id)
            ctx.character({ equipment = { [12] = 1234 }, bags = { [0] = { slots = { [2] = 1234 } } } })
            loc = api.GetItemLocations(id)
            return J(one, locked, loc[11] == 0x300002, loc[12] == 0x10000c, api.EquipmentSetContainsLockedItems(id),
                J(select(5, api.GetEquipmentSetInfo(id))), api.GetItemLocations(999) == nil)
        end, client), "returned [true|-1|2|0|1|1|0|false|true|true|true|false|2|1|1|0|0|true]")
    end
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

test("state callbacks preserve current and previous talent groups and the flag unit", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_FLAGS_CHANGED")
            ctx.state({ specGroup = 2, numSpecGroups = 2, warMode = true })
            ctx.state({ specGroup = false })
            return table.concat(got, ",")
        end, toc), "returned [ACTIVE_TALENT_GROUP_CHANGED|2|1,PLAYER_FLAGS_CHANGED|player,ACTIVE_TALENT_GROUP_CHANGED|1|2]")
    end
end)

test("collection callbacks report new mount IDs and abandoned quest IDs", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local got = watch("NEW_MOUNT_ADDED", "QUEST_REMOVED")
            ctx.state({ mounts = { { mountID = 4 }, { mountID = 5, isCollected = false } } })
            ctx.state({ mounts = { { mountID = 4 }, { mountID = 5 }, { mountID = 6 } } })
            ctx.state({ mounts = false })
            ctx.character({ quests = { { id = 8, title = "Quest" } } })
            if C_QuestLog and C_QuestLog.AbandonQuest then
                C_QuestLog.SetSelectedQuest(8)
                C_QuestLog.SetAbandonQuest()
                C_QuestLog.AbandonQuest()
            else
                SelectQuestLogEntry(1)
                SetAbandonQuest()
                AbandonQuest()
            end
            ctx.advance(0)
            return table.concat(got, ",")
        end, toc), "returned [NEW_MOUNT_ADDED|4,NEW_MOUNT_ADDED|5,NEW_MOUNT_ADDED|6,QUEST_REMOVED|8" ..
            (toc == FOREVER and "|false" or "") .. "]")
    end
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

for _, toc in ipairs({ ERA, FOREVER }) do
    test("azerite census: " .. toc .. " heart location and inactive state", function()
        T.eq(ok(9, function(ctx)
            local a, p = C_AzeriteItem, C_AzeriteEmpoweredItem
            local neck, bag = { equipmentSlotIndex = 2 }, { bagID = 0, slotIndex = 2 }
            local idle = J(a.HasActiveAzeriteItem(), p.IsHeartOfAzerothEquipped())
            ctx.state({ azerite = { location = neck, itemID = 5 } })
            local here = J(a.HasActiveAzeriteItem(), a.IsAzeriteItem(neck), a.IsAzeriteItem(bag), p.IsHeartOfAzerothEquipped())
            ctx.state({ azerite = false })
            return J(idle, here, a.HasActiveAzeriteItem(), a.IsAzeriteItem(neck))
        end, toc), "returned [false|false|true|true|false|true|false|false]")
    end)

    test("azerite census: " .. toc .. " power tiers, spec restrictions and item copies", function()
        T.eq(ok(9, function(ctx)
            local p = C_AzeriteEmpoweredItem
            local loc, other = { equipmentSlotIndex = 1 }, { bagID = 0, slotIndex = 1 }
            ctx.character({ equipment = { [1] = 92 }, bags = { [0] = { slots = { 92 } } } })
            ctx.state({ azerite = { location = { equipmentSlotIndex = 2 }, level = 4, respecCost = 150, canRespec = true,
                empoweredItems = { [92] = { tiers = { { unlockLevel = 3, azeritePowerIDs = { 11, 12 } },
                    { unlockLevel = 6, azeritePowerIDs = { 13 } } } } },
                powers = { [11] = { spellID = 88, specs = { { classID = 1, specID = 2 } },
                    text = { [0] = { name = "Base" }, [1] = { name = "Upgrade" } } } } } })
            local events = watch("AZERITE_EMPOWERED_ITEM_SELECTION_UPDATED")
            local tiers = p.GetAllTierInfoByItemID("item:92")
            tiers[1].azeritePowerIDs[1] = 0
            local info = J(p.GetAllTierInfo(loc)[1].azeritePowerIDs[1], p.GetPowerInfo(11).spellID,
                p.GetPowerText(loc, 11, 1).name, p.GetSpecsForPower(11)[1].specID, p.IsPowerAvailableForSpec(11, 2),
                p.IsPowerAvailableForSpec(11, 3), p.IsAzeritePreviewSourceDisplayable(92), p.IsAzeriteEmpoweredItem(other))
            p.SetHasBeenViewed(loc)
            local selected = J(p.HasBeenViewed(loc), p.HasBeenViewed(other), p.CanSelectPower(loc, 13), p.SelectPower(loc, 11),
                p.IsPowerSelected(other, 11), p.SelectPower(loc, 12), p.HasAnyUnselectedPowers(loc), p.GetAzeriteEmpoweredItemRespecCost())
            p.ConfirmAzeriteEmpoweredItemRespec(loc)
            ctx.advance(0)
            return J(info, selected, p.IsPowerSelected(loc, 11), p.HasAnyUnselectedPowers(loc), #events)
        end, toc), "returned [11|88|Upgrade|2|true|false|true|true|true|false|false|true|false|false|false|150|false|true|2]")
    end)

    test("azerite census: " .. toc .. " milestones and pending activation are separate", function()
        T.eq(ok(9, function(ctx)
            local e = C_AzeriteEssence
            ctx.state({ azerite = { atForge = true, level = 3, essences = {
                { ID = 7, unlocked = true, valid = true }, { ID = 8, unlocked = true, valid = false }, { ID = 9, unlocked = false } },
                milestones = { { ID = 40, slot = 0, requiredLevel = 3, canUnlock = true }, { ID = 42, requiredLevel = 4, canUnlock = true } },
                milestoneSpells = { [42] = 90 }, essenceLinks = { [7] = { [2] = "Rank2" } } } })
            local events = watch("AZERITE_ESSENCE_ACTIVATED", "AZERITE_ESSENCE_MILESTONE_UNLOCKED", "AZERITE_ESSENCE_FORGE_CLOSE")
            e.SetPendingActivationEssence(7)
            local before = J(e.GetPendingActivationEssence(), e.HasPendingActivationEssence(), e.HasNeverActivatedAnyEssences(),
                e.CanActivateEssence(7, 40), e.GetNumUnlockedEssences(), e.GetNumUsableEssences(), e.GetEssenceHyperlink(7, 2))
            e.UnlockMilestone(42)
            e.UnlockMilestone(40)
            local a = J(e.GetMilestoneInfo(42).unlocked == true, e.GetMilestoneSpell(42), e.CanActivateEssence(8, 40), e.CanActivateEssence(7, 40))
            e.ActivateEssence(7, 40)
            local b = J(e.HasNeverActivatedAnyEssences(), e.CanDeactivateEssence(40), e.GetMilestoneEssence(40), e.HasPendingActivationEssence())
            e.CloseForge()
            ctx.advance(0)
            return J(before, a, b, e.IsAtForge(), #events, events[2])
        end, toc), "returned [7|true|true|false|2|1|Rank2|false|90|false|true|false|true|7|false|false|3|AZERITE_ESSENCE_ACTIVATED|0|7]")
    end)

    test("azerite census: " .. toc .. " unavailable changes preserve slots", function()
        T.eq(ok(9, function(ctx)
            local e = C_AzeriteEssence
            ctx.state({ azerite = { canActivate = false, essences = { { ID = 5, valid = true, unlocked = true } },
                milestones = { { ID = 2, slot = 1, unlocked = true } }, slotted = { [2] = 7 } } })
            e.SetPendingActivationEssence(5)
            e.ClearPendingActivationEssence()
            e.ActivateEssence(5, 2)
            return J(e.HasPendingActivationEssence(), e.HasNeverActivatedAnyEssences(), e.GetMilestoneEssence(2),
                e.GetMilestoneInfo(9) == nil, e.GetNumUsableEssences())
        end, toc), "returned [false|false|7|true|1]")
    end)
end

test("bar-capi state: loss of control, loot history, engraving, keystone, azerite and the scenario read their lists", function()
    T.eq(ok(9, function(ctx)
        local idle = J(C_LossOfControl.GetActiveLossOfControlDataCount(), C_LossOfControl.GetActiveLossOfControlData(1), C_LootHistory.GetNumItems(), C_LootHistory.GetItem(1),
            C_Engraving.GetRuneForEquipmentSlot(5), C_MythicPlus.GetOwnedKeystoneLevel(), C_MythicPlus.GetOwnedKeystoneChallengeMapID(), C_AzeriteItem.FindActiveAzeriteItem(),
            C_AzeriteItem.IsAzeriteItemAtMaxLevel(), C_Scenario.GetStepInfo(), (C_ScenarioInfo.GetCriteriaInfo(1)))
        ctx.state({ lossOfControl = { { locType = "STUN", displayText = "Stunned", duration = 4 } },
            lootHistory = { { rollID = 5, itemLink = "[Sword]", players = { { name = "Ann", class = "MAGE", rollType = 1, roll = 90, isWinner = true }, { name = "Me", isMe = true } }, winnerIdx = 1, isDone = true } },
            engravings = { enabled = true, [5] = { name = "Rune", equipmentSlot = 5 } }, keystone = { mapID = 375, level = 12 },
            azerite = { level = 50, xp = 10, totalLevelXP = 100 },
            scenario = { name = "Brawl", currentStage = 2, numStages = 3, criteria = { { description = "Kill", completed = false, quantity = 1, totalQuantity = 5 } } } })
        local loc, loot = C_LossOfControl.GetActiveLossOfControlData(1), J(C_LootHistory.GetItem(1))
        return idle .. "#" .. J(C_LossOfControl.GetActiveLossOfControlDataCount(), loc.locType, C_LootHistory.GetNumItems(), loot, J(C_LootHistory.GetPlayerInfo(1, 1)), J(C_LootHistory.GetPlayerInfo(1, 2)),
            C_Engraving.IsEngravingEnabled(), C_Engraving.GetRuneForEquipmentSlot(5).name, C_MythicPlus.GetOwnedKeystoneLevel(), C_MythicPlus.GetOwnedKeystoneChallengeMapID(),
            type(C_AzeriteItem.FindActiveAzeriteItem()), C_AzeriteItem.IsAzeriteItemAtMaxLevel(), J(C_AzeriteItem.GetAzeriteItemXPInfo()), C_AzeriteItem.GetPowerLevel(), C_AzeriteItem.IsAzeriteItemEnabled(),
            J(C_Scenario.GetStepInfo()), C_ScenarioInfo.GetCriteriaInfo(1).totalQuantity, (C_ScenarioInfo.GetCriteriaInfo(2)))
    end, ERA), "returned [0|nil|0|nil|nil|nil|nil|nil|false|nil|nil#1|STUN|1|5|[Sword]|2|true|1|false|Ann|MAGE|1|90|true|false|Me|nil|nil|nil|false|true|true|Rune|12|375|table|true|10|100|50|true|Brawl|2|3|0|false|false|false|0|0|5|nil]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("challenge seasons: " .. toc .. " week, season, rewards and score stay distinct", function()
        T.eq(ok(9, function(ctx)
            local p = C_MythicPlus
            ctx.state({ challenge = { season = 9, displaySeason = 3, milestoneSeason = 10, rewardSeason = 8,
                seasonScores = { [8] = 920, [9] = 400 }, history = {
                    { season = 9, thisWeek = true, completed = true, level = 6, mapChallengeModeID = 4, durationSec = 300 },
                    { season = 9, thisWeek = true, completed = true, level = 6, mapChallengeModeID = 4, durationSec = 250, affixIDs = { 9 } },
                    { season = 9, thisWeek = true, completed = false, level = 12, mapChallengeModeID = 4 },
                    { season = 8, thisWeek = true, completed = true, level = 10, mapChallengeModeID = 4 },
                    { season = 9, lastWeek = true, completed = true, level = 7, mapChallengeModeID = 5 },
                }, rewards = { [6] = { weekly = 100, endOfRun = 90, sequence = 2 }, [8] = { weekly = 110 } } } })
            local a = J(p.GetCurrentSeason(), p.GetCurrentUIDisplaySeason(), J(p.GetCurrentSeasonValues()),
                J(p.GetSeasonBestMythicRatingFromThisExpansion()), p.GetLastWeeklyBestInformation())
            local duration, level, _, affixes = p.GetWeeklyBestForMap(4)
            affixes[1] = 0
            local b = J(duration, level, (select(4, p.GetWeeklyBestForMap(4)))[1], p.GetEndOfRunGearSequenceLevel(6),
                p.GetRewardLevelForDifficultyLevel(6))
            p.RequestRewards()
            local c = J(p.GetRewardLevelFromKeystoneLevel(6), p.GetWeeklyChestRewardLevel())
            ctx.state({ challenge = false })
            return J(a, b, c, p.GetCurrentUIDisplaySeason(), p.GetLastWeeklyBestInformation() == nil)
        end, toc), "returned [9|3|3|10|8|920|8|5|7|250|6|9|2|100|90|100|6|100|110|8|nil|true]")
    end)
end

test("weekly rewards: read only preview never grants a claim", function()
    T.eq(ok(9, function(ctx)
        local w = C_WeeklyRewards
        ctx.state({ challenge = { weekly = { available = true, generated = true, activities = {
            { id = 7, claimID = 80, rewards = { { id = 12 } } } } } } })
        w.OnUIInteract()
        w.ClaimReward(80)
        return J(w.HasInteraction(), w.CanClaimRewards(), w.HasAvailableRewards(), w.HasGeneratedRewards(),
            w.GetActivities()[1].claimID)
    end, FOREVER), "returned [false|false|true|true|80]")
end)

test("weekly rewards: claim ID consumes the entire choice once", function()
    T.eq(ok(9, function(ctx)
        local w = C_WeeklyRewards
        ctx.state({ challenge = { weekly = { interaction = true, available = true, current = false,
            activities = { { id = 7, claimID = 80, rewards = { { id = 12 } } },
                { id = 8, claimID = 81, rewards = { { id = 13 } } } } } } })
        w.OnUIInteract()
        ctx.advance(0)
        local events = watch("WEEKLY_REWARDS_UPDATE")
        w.ClaimReward(7)
        local before = J(w.CanClaimRewards(), w.AreRewardsForCurrentRewardPeriod(), w.HasGeneratedRewards())
        w.ClaimReward(80)
        w.ClaimReward(81)
        ctx.advance(0)
        w.CloseInteraction()
        return J(before, #events, w.HasInteraction(), w.HasAvailableRewards(), w.CanClaimRewards(),
            w.GetActivities()[2].claimID, #w.GetActivities()[1].rewards)
    end, FOREVER), "returned [true|false|true|1|false|false|false|nil|0]")
end)

test("weekly rewards: independent tier, encounter, example and progress records", function()
    T.eq(ok(9, function(ctx)
        local w = C_WeeklyRewards
        ctx.state({ challenge = { weekly = { activities = { { type = 2, id = 3 }, { type = 1, id = 7 } },
            examples = { [7] = { "Example", "Upgrade" } }, items = { [45] = "Reward" },
            encounters = { [1] = { [2] = { { encounterID = 50 } } } }, difficulty = { [11] = 8 },
            progress = { [1] = { { numPoints = 3 }, { numPoints = 1 } } },
            combined = { [1] = { { numPoints = 4 } } }, conquest = { progress = 15 } } } })
        local row = w.GetActivities(1)[1]
        row.id = 9
        return J(w.GetActivities(1)[1].id, #w.GetActivities(), w.GetActivityEncounterInfo(1, 2)[1].encounterID,
            select("#", w.GetActivityEncounterInfo(2, 1)), w.GetDifficultyIDForActivityTier(11),
            w.GetItemHyperlink(45), J(w.GetExampleRewardItemHyperlinks(7)), w.GetSortedProgressForActivity(1, true)[1].numPoints,
            #w.GetSortedProgressForActivity(1, false), w.GetConquestWeeklyProgress().progress)
    end, FOREVER), "returned [7|2|50|0|8|Reward|Example|Upgrade|4|2|15]")
end)

test("weekly rewards: season caps, missing data and completed current runs", function()
    T.eq(ok(9, function(ctx)
        local w = C_WeeklyRewards
        ctx.state({ challenge = { season = 9, rewards = { [5] = { weekly = 50 }, [6] = { weekly = 50 }, [7] = { weekly = 55 } },
            history = { { completed = true, thisWeek = true, season = 9, level = 5 },
            { completed = true, thisWeek = true, season = 8 }, { completed = false, thisWeek = true }, { completed = true, lastWeek = true } },
            weekly = { heroic = 3, mythic = 2, increases = { [11] = { [2] = { tier = 13, level = 3, itemLevel = 50 } } },
                retired = true, retirementMessage = "final" } } })
        return J(J(w.GetNumCompletedDungeonRuns()), J(w.GetNextActivitiesIncrease(11, 2)),
            J(C_MythicPlus.GetWeeklyChestRewardLevel()), J(w.GetNextMythicPlusIncrease(5)),
            J(w.GetNextMythicPlusIncrease(7)), J(w.GetNextMythicPlusIncrease(99)),
            w.IsWeeklyChestRetired(), w.ShouldShowRetirementMessage(), w.ShouldShowFinalRetirementMessage())
    end, FOREVER), "returned [3|2|1|true|13|3|50|5|50|55|7|true|7|55|true|nil|nil|false|nil|nil|true|false|true]")
end)

test("soulbind census: covenant ownership, locks and activation", function()
    T.eq(ok(9, function(ctx)
        local s = C_Soulbinds
        ctx.state({ progression = { covenantID = 3, covenants = { { ID = 3 } }, soulbinds = {
            [4] = { covenantID = 2, unlocked = true }, [5] = { covenantID = 3, unlocked = false, playerConditionReason = "Locked" },
            [6] = { covenantID = 3, unlocked = true } }, soulbindSpecs = { [6] = { 12 } } } })
        local events = watch("SOULBIND_ACTIVATED")
        local can, reason = s.CanActivateSoulbind(5)
        s.ActivateSoulbind(4)
        local before = s.GetActiveSoulbindID()
        s.ActivateSoulbind(6)
        ctx.advance(0)
        return J(can, reason, before, s.GetActiveSoulbindID(), s.GetSpecsAssignedToSoulbind(6)[1], #events, events[1])
    end, FOREVER), "returned [false|Locked|0|6|12|1|SOULBIND_ACTIVATED|6]")
end)

test("soulbind census: collection filters, ranks, links and item cursor", function()
    T.eq(ok(9, function(ctx)
        local s = C_Soulbinds
        ctx.character({ cursor = { type = "item", id = 77 } })
        ctx.state({ progression = { conduits = { [3] = { conduitID = 3, conduitType = 0, conduitRank = 2, conduitItemID = 77 },
            [4] = { conduitID = 4, conduitType = 2 } }, conduitVirtualIDs = { [12] = 3 },
            conduitLinks = { [3] = { [2] = "conduit:3:2" } }, conduitQualities = { [3] = { [2] = 4 } } } })
        local rows = s.GetConduitCollection(0)
        rows[1].conduitRank = 99
        local a = J(s.GetConduitCollectionCount(), #rows, s.GetConduitRank(3), s.GetConduitHyperlink(3, 2),
            s.GetConduitQuality(3, 2), s.IsItemConduitByItemInfo("item:77:0"), s.IsItemConduitByItemInfo(1),
            s.GetConduitCollectionDataAtCursor().conduitID, s.GetConduitCollectionDataByVirtualID(12).conduitID)
        ClearCursor()
        return J(a, s.GetConduitCollectionDataAtCursor() == nil)
    end, FOREVER), "returned [2|1|2|conduit:3:2|4|true|false|3|3|true]")
end)

test("soulbind census: move a conduit, distinguish display from installed, commit one tree", function()
    T.eq(ok(9, function(ctx)
        local s, tx = C_Soulbinds, Enum.SoulbindConduitTransactionType
        ctx.state({ progression = { soulbindForge = true, conduits = { [2] = { conduitType = 0, conduitRank = 4 } },
            soulbinds = { [7] = { tree = { editable = true, nodes = {
                { ID = 11, conduitType = 0, state = 3, conduitID = 2 }, { ID = 12, conduitType = 0, state = 1 } } } },
                [8] = { tree = { editable = true, nodes = { { ID = 13, conduitType = 0, state = 3 } } } } } } })
        s.ModifyNode(12, 2, tx.Install)
        local duplicate = s.HasAnyPendingConduits()
        s.ModifyNode(11, 2, tx.Uninstall)
        s.ModifyNode(12, 2, tx.Install)
        s.ModifyNode(13, 2, tx.Install)
        local a = J(duplicate, s.FindNodeIDActuallyInstalled(7, 2), s.FindNodeIDAppearingInstalled(7, 2),
            s.FindNodeIDPendingUninstall(7, 2), s.FindNodeIDPendingInstall(7, 2), s.IsUnselectedConduitPendingInSoulbind(7),
            s.GetConduitDisplayed(11), s.GetInstalledConduitID(11), s.GetConduitIDPendingInstall(12))
        local events = watch("SOULBIND_CONDUIT_INSTALLED")
        s.CommitPendingConduitsInSoulbind(7)
        ctx.advance(0)
        return J(a, s.IsConduitInstalled(11), s.IsConduitInstalledInSoulbind(7, 2), s.GetNode(12).conduitRank,
            s.HasPendingConduitsInSoulbind(7), s.HasPendingConduitsInSoulbind(8), #events)
    end, FOREVER), "returned [false|11|12|11|12|true|0|2|2|false|true|4|false|true|1]")
end)

test("soulbind census: branch choice, undo, invalid sockets and closing forge", function()
    T.eq(ok(9, function(ctx)
        local s = C_Soulbinds
        ctx.state({ progression = { soulbindForge = true, conduits = { [2] = { conduitType = 0 }, [3] = { conduitType = 2 } },
            soulbinds = { [7] = { treeID = 55, tree = { editable = true, nodes = {
                { ID = 11, row = 2, state = 3 }, { ID = 12, row = 2, conduitType = 0, state = 2 } } } } } } })
        s.SelectNode(12)
        local tree = s.GetTree(55)
        tree.nodes[1].state = 99
        s.ModifyNode(12, 3, 0)
        local a = J(s.GetNode(11).state, s.GetNode(12).state, s.CanSwitchActiveSoulbindTreeBranch(), s.HasAnyPendingConduits())
        s.ModifyNode(12, 2, 0)
        local pending = s.IsNodePendingModify(12)
        s.UnmodifyNode(12)
        local undone = s.HasAnyPendingConduits()
        s.ModifyNode(12, 2, 0)
        s.CloseUI()
        s.CommitPendingConduitsInSoulbind(7)
        return J(a, pending, undone, s.CanModifySoulbind(), s.HasAnyPendingConduits(), s.HasAnyInstalledConduitInSoulbind(7),
            (s.CanResetConduitsInSoulbind(7)))
    end, FOREVER), "returned [1|3|true|false|true|false|false|false|false|false]")
end)

test("challenge seasons: Era zero-based rewards and map-specific leaderboards", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChallengeMode
        ctx.state({ challenge = { enabled = true, maps = { [12] = { guildBest = { durationMs = 45 }, realmBest = { durationMs = 30 },
            seasonTimes = { medal = 1, bestTime = 32 }, medalRewards = { { { itemID = 19, name = "Medal", iconID = 5, quantity = 3, isCurrency = true } } },
            leaderboards = { [8] = { [1] = { { rank = 2 } } } } } } } })
        local got = watch("CHALLENGE_MODE_LEADERBOARD_RESULT")
        c.RequestChallengeModeLeaderboard(12, 8, 1)
        ctx.advance(0)
        local row = c.GetChallengeGuildBestTimeInfo(12)
        row.durationMs = 0
        return J(c.IsChallengeModeEnabled(), J(c.GetChallengeBestTime(12)), c.GetChallengeRealmBestTimeInfo(12).durationMs,
            C_MythicPlus.GetSeasonTimesForMap(12).medal, #got, c.GetNumMedals(12), c.GetNumChallengeMapRewards(12, 1),
            c.GetChallengeMapRewardInfo(12, 1, 0))
    end, ERA), "returned [true|45|30|30|1|1|1|1|19|Medal|5|3|true]")
end)

test("challenge seasons: Forever warning clock resets with the active challenge", function()
    T.eq(ok(9, function(ctx)
        local c = C_ChallengeMode
        ctx.state({ challenge = { active = { mapID = 17, startTime = 10, leaverWarningSeconds = 3 } } })
        ctx.advance(1)
        local a = J(c.GetStartTime(), c.GetLeaverPenaltyWarningTimeLeft())
        ctx.advance(3)
        ctx.state({ challenge = false })
        return J(a, c.GetStartTime(), c.GetLeaverPenaltyWarningTimeLeft())
    end, FOREVER), "returned [10|2|0|0]")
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

test("race faction: player race uses current faction and returns a fresh record", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local _, _, first = UnitRace("player")
            local original = C_CreatureInfo.GetFactionInfo(first)
            ctx.character({player={race="Orc", raceID=2, faction="Horde"}})
            local info = C_CreatureInfo.GetFactionInfo(2)
            info.name = "changed"
            return J(original.groupTag, info.groupTag, C_CreatureInfo.GetFactionInfo(2).name,
                C_CreatureInfo.GetFactionInfo(99999))
        end, client), "returned [Alliance|Horde|Horde|nil]")
    end
end)

test("travel fixture: benchmark preference survives closing the flight map and textures use its map ID", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local texture = CreateFrame("Frame"):CreateTexture()
            local initial = GetTaxiBenchmarkMode()
            SetTaxiBenchmarkMode(true, true)
            ctx.character({ location = {mapID=1411, taxiMapID=1414, maps={
                [1411]={taxiTexture=21}, [1414]={taxiTexture=42},
            }}})
            SetTaxiMap(texture)
            local selected = texture:GetTexture()
            CloseTaxiMap()
            texture:SetTexture(7)
            SetTaxiMap(texture)
            local enabled = GetTaxiBenchmarkMode()
            SetTaxiBenchmarkMode()
            local valid = pcall(ctx.character, {location={maps={[1414]={taxiTexture=-1}}}})
            return J(initial, selected, texture:GetTexture(), enabled, GetTaxiBenchmarkMode(), valid)
        end, client), "returned [false|42|7|true|false|false]")
    end
end)

test("Battle.net friends of friends respond from the requested account fixture", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            assert(not pcall(ctx.character, {social={friendsOfFriends={
                [10]={{friendID=-1, accountName="Invalid", isMutual=false}},
            }}}))
            local events = watch("BN_REQUEST_FOF_SUCCEEDED")
            ctx.character({ social = { friendsOfFriends = {
                [10] = { { friendID = 31, accountName = "Ada", isMutual = true },
                    { friendID = 32, accountName = "Bea", isMutual = false } },
                [20] = {},
            } } })
            BNRequestFOFInfo(99)
            ctx.advance(0)
            local unknown = J(#events, (BNGetFOFInfo(true, true, 1)))
            BNRequestFOFInfo(10)
            local pending = J(#events, (BNGetFOFInfo(true, true, 1)))
            ctx.advance(0)
            local loaded = J(events[1], J(BNGetNumFOF(10)), J(BNGetNumFOF(20)),
                J(BNGetFOFInfo(true, true, 2)), J(BNGetFOFInfo(true, nil, 1)),
                J(BNGetFOFInfo(nil, true, 1)), (BNGetFOFInfo(true, nil, 2)), (BNGetFOFInfo(nil, nil, 1)))
            BNRequestFOFInfo(20)
            ctx.advance(0)
            return J(unknown, pending, loaded, #events, (BNGetFOFInfo(true, true, 1)))
        end, client), "returned [0|nil|0|nil|BN_REQUEST_FOF_SUCCEEDED|1|1|0|0|32|Bea|false|31|Ada|true|32|Bea|false|nil|nil|2|nil]")
    end
end)

test("travel fixture: rest, vendor and flight events see the new state once", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local seen = {}
            local frame = CreateFrame("Frame")
            local reads = { PLAYER_UPDATE_RESTING = IsResting, MERCHANT_SHOW = GetMerchantNumItems,
                MERCHANT_CLOSED = GetMerchantNumItems, MERCHANT_UPDATE = GetMerchantNumItems,
                PLAYER_CONTROL_LOST = UnitOnTaxi, PLAYER_CONTROL_GAINED = UnitOnTaxi }
            for name in pairs(reads) do frame:RegisterEvent(name) end
            frame:SetScript("OnEvent", function(_, name, ...)
                assert(select("#", ...) == 0)
                seen[#seen + 1] = name .. "=" .. tostring(reads[name]("player"))
            end)
            ctx.character({ rest = { resting = true } })
            ctx.character({ rest = { resting = false } })
            ctx.character({ rest = { resting = false, exhaustion = 35 } })
            ctx.character({ rest = false })
            ctx.character({ merchant = { items = { { id = 118 } } } })
            ctx.character({ merchant = { items = { { id = 118 }, { id = 159 } } } })
            ctx.character({ merchant = false })
            ctx.character({ merchant = false })
            ctx.character({ location = { mapID = 1411, taxiMapID = 1411, maps = { [1411] = { taxiNodes = {
                { nodeID = 5, state = 0 }, { nodeID = 6, state = 1, cost = 0, legSeconds = 2 } } } } } })
            TakeTaxiNode(1)
            TakeTaxiNode(2)
            TakeTaxiNode(2)
            ctx.advance(2)
            return table.concat(seen, ",")
        end, client), "returned [PLAYER_UPDATE_RESTING=false,PLAYER_UPDATE_RESTING=true,MERCHANT_SHOW=1,MERCHANT_UPDATE=2,MERCHANT_CLOSED=0,PLAYER_CONTROL_LOST=true,PLAYER_CONTROL_GAINED=false]")
    end
end)

test("travel fixture: flight master slots, route legs and early landing use the same nodes", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local state = Enum.FlightPathState
            local events = watch("TAXIMAP_OPENED", "TAXIMAP_CLOSED")
            ctx.character({ money = 19, location = { mapID = 1411, taxiMapID = 1414, flyable = true, maps = { [1414] = { taxiNodes = {
                { nodeID = 10, slotIndex = 1, name = "A", position = { x = .1, y = .2 }, state = state.Current },
                { nodeID = 20, slotIndex = 2, name = "B", position = { x = .4, y = .5 }, state = state.Reachable, cost = 10 },
                { nodeID = 30, slotIndex = 3, name = "C", position = { x = .7, y = .8 }, state = state.Reachable,
                    route = { 1, 2, 3 }, cost = 20, legSeconds = 3 },
                { nodeID = 40, slotIndex = 4, name = "D", state = state.Unreachable } } } } } })
            local a = J(GetTaxiMapID(), NumTaxiNodes(), TaxiNodeName(2), TaxiNodeGetType(1), TaxiNodeGetType(3), TaxiNodeGetType(4),
                J(TaxiNodePosition(2)), GetNumRoutes(3), TaxiGetNodeSlot(3, 2, true), TaxiGetNodeSlot(3, 2, false),
                TaxiGetDestX(3, 1), TaxiGetDestY(3, 2), TaxiNodeCost(3), TaxiIsDirectFlight(2), IsFlyableArea())
            TakeTaxiNode(4)
            TakeTaxiNode(3)
            local b = J(GetMoney(), UnitOnTaxi("player"), #events)
            ctx.character({ money = 30 })
            TakeTaxiNode(3)
            TakeTaxiNode(3)
            local c = J(GetMoney(), UnitOnTaxi("player"), NumTaxiNodes(), #C_TaxiMap.GetTaxiNodesForMap(1414))
            TaxiRequestEarlyLanding()
            ctx.advance(3)
            return J(a, b, c, UnitOnTaxi("player"), ctx.character().location.taxiNodeID, table.concat(events, ","))
        end, client), "returned [1414|4|B|CURRENT|REACHABLE|UNREACHABLE|0.4|0.5|2|2|3|0.4|0.8|20|true|true|19|false|1|10|true|0|4|false|20|TAXIMAP_OPENED|1,TAXIMAP_CLOSED]")
    end
end)

test("travel fixture: normal arrival, closing the taxi window and replacing a flight", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local spec = { mapID = 1411, taxiMapID = 1411, maps = { [1411] = { taxiNodes = {
                { nodeID = 5, state = 0 }, { nodeID = 6, state = 1, cost = 0, legSeconds = 2, position = { x = .6, y = .8 } } } } } }
            ctx.character({ location = spec })
            CloseTaxiMap()
            TakeTaxiNode(2)
            local a = J(UnitOnTaxi("player"), NumTaxiNodes(), GetNumRoutes(9))
            ctx.character({ location = spec })
            TakeTaxiNode(2)
            ctx.advance(2)
            local b = J(ctx.character().location.taxiNodeID, UnitOnTaxi("player"), C_Map.GetPlayerMapPosition(1411, "player").x)
            ctx.character({ location = spec })
            TakeTaxiNode(2)
            ctx.character({ location = { mapID = 1412 } })
            ctx.advance(3)
            return J(a, b, C_Map.GetBestMapForUnit("player"), ctx.character().location.taxiNodeID, IsFlyableArea())
        end, client), "returned [false|0|0|6|false|0.6|1412|nil|false]")
    end
end)

test("travel fixture: explored rectangles, minimap texture and regional map data", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ location = { mapID = 1411, poiTextureCoords = { [9] = { .1, .2, .3, .4 } }, maps = {
                [1411] = { explored = { { left = 0, right = .5, top = .2, bottom = .6, areaID = 4 },
                    { left = .25, right = .75, top = .3, bottom = .9, areaID = 5 } } } } } })
            local read = C_MapExplorationInfo.GetExploredAreaIDsAtPosition
            local here = { x = .3, y = .5 }
            return J(table.concat(read(1411, here), ","), read(1412, here) == nil, read(1411, { x = .8, y = .5 }) == nil,
                J(C_Minimap.GetPOITextureCoords(9)), C_Minimap.GetPOITextureCoords(99) == nil)
        end, client), "returned [4,5|true|true|0.1|0.2|0.3|0.4|true]")
    end
end)

test("travel fixture: waypoint links round trip and the map reads local data", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { mapID = 1411, maps = { [1411] = { digSites = { { researchSiteID = 9, position = { x = .1, y = .2 } } },
            zoneAbilities = { { spellID = 42 } } } } } })
        C_Map.SetUserWaypoint({ uiMapID = 1411, position = { x = .125, y = .75 } })
        local link = C_Map.GetUserWaypointHyperlink()
        C_Map.ClearUserWaypoint()
        local p = C_Map.GetUserWaypointFromHyperlink(link)
        local site = C_ResearchInfo.GetDigSitesForMap(1411)[1]
        C_Map.OpenWorldMap(1411)
        local a = J(WorldMapFrame:IsShown(), WorldMapFrame:GetMapID(), p.uiMapID, J(p.position:GetXY()), site.researchSiteID, J(site.position:GetXY()))
        ToggleWorldMap()
        return J(a, WorldMapFrame:IsShown(), C_ZoneAbility.GetActiveAbilities()[1].spellID, C_Map.GetUserWaypointFromHyperlink("worldmap:bad") == nil,
            C_Map.GetUserWaypointHyperlink() == nil)
    end, FOREVER), "returned [true|1411|1411|0.125|0.75|9|0.1|0.2|false|42|true|true]")
end)

test("dialog fixture: gossip uses orderIndex and interactions honor the requested type", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local g, api, kinds = C_GossipInfo, C_PlayerInteractionManager, Enum.PlayerInteractionType
            local events = watch("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
            ctx.character({ gossip = { text = "Hello", options = { { gossipOptionID = 7, orderIndex = 4 }, { gossipOptionID = 8 } } },
                questgiver = { greeting = "Listen" }, interaction = { type = kinds.Binder, replacing = true } })
            g.SelectOptionByIndex(4, "Inn", true)
            g.SelectOptionByIndex(7)
            local picked = ctx.character().gossip.selected
            api.ClearInteraction(kinds.Gossip)
            local a = J(g.GetText(), GetGreetingText(), picked.id, picked.text, picked.confirmed, api.IsReplacingUnit(), api.IsInteractingWithNpcOfType(kinds.Binder))
            api.ConfirmationInteraction(kinds.Binder)
            g.SelectOptionByIndex(1)
            local b = J(ctx.character().interaction.confirmed, ctx.character().gossip.selected.id)
            GossipFrame.gossipOptions = g.GetOptions()
            GossipFrame:Show()
            SelectGossipOption(1)
            assert(ctx.character().gossip.selected.id == 7)
            GossipFrame:Hide()
            api.ClearInteraction()
            api.ClearInteraction()
            return J(a, b, api.IsReplacingUnit(), #events)
        end, client), "returned [Hello|Listen|7|Inn|true|true|true|true|8|false|2]")
    end
end)

test("dialog fixture: interact and reopen use the seeded NPC on both clients", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local api, kind = C_PlayerInteractionManager, Enum.PlayerInteractionType.Binder
            local show, hide = "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE"
            local events = watch(show, hide)
            api.ReopenInteraction()
            assert(api.InteractUnit("target") == false)
            ctx.character({
                target = { name = "Innkeeper", interactable = true },
                mouseover = { name = "Bystander", interactable = false },
                interaction = { type = kind, unit = "target", closed = true },
            })
            assert(api.InteractUnit("mouseover", false, false) == false)
            assert(api.InteractUnit("missing", true) == false)
            assert(#events == 0)
            assert(api.InteractUnit("anyinteract") == true)
            assert(api.IsValidNPCInteraction(kind))
            assert(api.InteractUnit("target") == true)
            api.ClearInteraction(kind)
            assert(not api.IsValidNPCInteraction(kind))
            api.ReopenInteraction()
            assert(api.IsValidNPCInteraction(kind))
            api.ClearInteraction(kind)
            ctx.character({ target = false })
            api.ReopenInteraction()
            assert(not api.IsValidNPCInteraction(kind))
            assert(#events == 4)
            assert(events[1] == J(show, kind) and events[2] == J(hide, kind))
            assert(events[3] == events[1] and events[4] == events[2])
            ctx.character({ target = { name = "Other NPC", interactable = true }, interaction = false })
            assert(api.InteractUnit("target") == true and #events == 4)
        end, client), "returned []")
    end
end)

test("dialog fixture: a player choice accepts enabled response IDs and respects keep-open", function()
    T.eq(ok(9, function(ctx)
        local api = C_PlayerChoice
        local events = watch("PLAYER_CHOICE_UPDATE", "PLAYER_CHOICE_CLOSE")
        local choice = { choiceID = 1, questionText = "Choose", keepOpenAfterChoice = true, options = {
            { id = 9, buttons = { { id = 21, disabled = true }, { id = 22 } } } } }
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.PlayerChoice, choice = choice } })
        local info = api.GetCurrentPlayerChoiceInfo()
        info.options[1].buttons[1].disabled = false
        api.SendPlayerChoiceResponse(9)
        api.SendPlayerChoiceResponse(21)
        local a = J(api.GetCurrentPlayerChoiceInfo().questionText, ctx.character().interaction.responseID)
        api.SendPlayerChoiceResponse(22)
        local b = J(ctx.character().interaction.responseID, api.GetCurrentPlayerChoiceInfo().choiceID)
        api.OnUIClosed()
        api.OnUIClosed()
        choice.keepOpenAfterChoice = false
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.PlayerChoice, choice = choice } })
        api.SendPlayerChoiceResponse(22)
        return J(a, b, api.GetCurrentPlayerChoiceInfo() == nil, table.concat(events, ","))
    end, FOREVER), "returned [Choose|nil|22|1|true|PLAYER_CHOICE_UPDATE,PLAYER_CHOICE_CLOSE,PLAYER_CHOICE_UPDATE,PLAYER_CHOICE_CLOSE]")
end)

test("dialog fixture: player choice pending response survives hiding the UI", function()
    T.eq(ok(9, function(ctx)
        local api = C_PlayerChoice
        local events = watch("PLAYER_CHOICE_UPDATE", "PLAYER_CHOICE_CLOSE")
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.PlayerChoice, waitingForResponse = true,
            choice = { choiceID = 1, keepOpenAfterChoice = true, options = {
                { buttons = { { id = 21, disabled = true }, { id = 22 } } },
            } } } })
        api.OnUIClosed()
        api.SendPlayerChoiceResponse(21)
        assert(api.IsWaitingForPlayerChoiceResponse() and api.GetCurrentPlayerChoiceInfo().choiceID == 1)
        api.SendPlayerChoiceResponse(22)
        assert(not api.IsWaitingForPlayerChoiceResponse() and api.GetCurrentPlayerChoiceInfo().choiceID == 1)
        api.OnUIClosed()
        return J(api.GetCurrentPlayerChoiceInfo(), api.IsWaitingForPlayerChoiceResponse(), table.concat(events, ","))
    end, FOREVER), "returned [nil|false|PLAYER_CHOICE_UPDATE,PLAYER_CHOICE_CLOSE]")
end)

test("dialog fixture: player choice timer uses the virtual clock", function()
    T.eq(ok(9, function(ctx)
        local api = C_PlayerChoice
        assert(api.GetRemainingTime() == nil)
        ctx.character({ interaction = { type = Enum.PlayerInteractionType.PlayerChoice, expiresAt = GetTime() + 6,
            choice = { choiceID = 1, options = {} } } })
        assert(api.GetRemainingTime() == 6 and not api.IsWaitingForPlayerChoiceResponse())
        api.OnUIClosed()
        ctx.advance(2.5)
        assert(api.GetRemainingTime() == 3.5 and api.GetCurrentPlayerChoiceInfo().choiceID == 1)
        ctx.advance(3.5)
        assert(api.GetRemainingTime() == nil)
        api.OnUIClosed()
        return J(api.GetCurrentPlayerChoiceInfo(), api.GetRemainingTime())
    end, FOREVER), "returned [nil|nil]")
end)

test("dialog fixture: player choice only requests rerolls with an active allowance", function()
    T.eq(ok(9, function(ctx)
        local api = C_PlayerChoice
        assert(api.GetNumRerolls() == 0)
        local interaction = { type = Enum.PlayerInteractionType.PlayerChoice,
            choice = { choiceID = 1, uiTextureKit = "jailerstower", options = {} } }
        ctx.character({ interaction = interaction })
        api.RequestRerollPlayerChoice()
        assert(not ctx.character().interaction.rerollRequested)
        interaction.numRerolls = 2
        ctx.character({ interaction = interaction })
        assert(api.GetNumRerolls() == 2)
        api.RequestRerollPlayerChoice()
        assert(ctx.character().interaction.rerollRequested)
        assert(api.GetNumRerolls() == 2 and api.GetCurrentPlayerChoiceInfo().choiceID == 1)
        api.OnUIClosed()
        return api.GetNumRerolls()
    end, FOREVER), "returned [0]")
end)

test("dialog fixture: splash acknowledgement preserves menu eligibility", function()
    T.eq(ok(9, function(ctx)
        local api = C_SplashScreen
        assert(not api.CanViewSplashScreen())
        api.AcknowledgeSplash()
        ctx.character({ splashScreen = { canView = true } })
        assert(GameRulesUtil.ShouldShowSplashScreen())
        api.AcknowledgeSplash()
        assert(ctx.character().splashScreen.acknowledged)
        assert(GameRulesUtil.ShouldShowSplashScreen())
        ctx.character({ player = { newlyBoosted = true } })
        assert(not GameRulesUtil.ShouldShowSplashScreen())
        ctx.character({ splashScreen = false })
        return api.CanViewSplashScreen()
    end, FOREVER), "returned [false]")
end)

test("dialog fixture: quest headers, sharing, reward preload and client completion identifiers", function()
    local function run(ctx)
        local events = watch("QUEST_COMPLETE")
        ctx.character({ player = { questTrivialRange = 8 }, group = { members = { { name = "A" } } }, quests = {
            { title = "Hidden", header = true, collapsed = true }, { title = "Old", id = 51 },
            { title = "Town", header = true }, { title = "Return", id = 77, pushable = true, complete = true, rewardData = false } } })
        QuestLogPushQuest(3)
        QuestLogPushQuest(9)
        local a = J(GetQuestSortIndex(3), ctx.character().quests.pushedID, HaveQuestRewardData(77))
        C_TaskQuest.RequestPreloadRewardData(77)
        ctx.advance(0)
        local range = GetQuestGreenRange and GetQuestGreenRange() or C_QuestLog.GetTrivialRange()
        ShowQuestComplete(GetQuestGreenRange and 3 or 77)
        return J(a, HaveQuestRewardData(77), range, GetQuestID(), #events)
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, run, client), "returned [2|77|false|true|8|77|1]") end
end)

test("adventure guides: map offers and zone choices track the quest giver and disappear on acceptance", function()
    T.eq(ok(9, function(ctx)
        local a = C_AdventureMap
        ctx.character({ questgiver = { available = {
            { id = 6, title = "Town" },
            { id = 7, adventure = true, title = "Scout", description = "Visit", frequency = 2, isTrivial = true,
                normalizedX = .2, normalizedY = .5, insetIndex = 1, portraitInfo = { name = "Captain", portraitDisplayID = 41 } },
            { id = 9, title = "North", adventure = true, zoneChoice = true, textureKit = "ice", name = "North", zoneDescription = "Cold",
                normalizedX = .1, normalizedY = .6 },
        } } })
        assert(a.GetNumQuestOffers() == 1 and a.GetNumZoneChoices() == 1)
        assert(J(a.GetQuestOfferInfo(1)) == "7|true|2|false|Scout|Visit|0.2|0.5|1")
        assert(J(a.GetZoneChoiceInfo(1)) == "9|ice|North|Cold|0.1|0.6")
        assert(not a.GetQuestOfferInfo(2) and not a.GetZoneChoiceInfo(0) and not a.GetQuestPortraitInfo(6))
        a.GetQuestPortraitInfo(7).name = "Changed"
        assert(a.GetQuestPortraitInfo(7).name == "Captain")
        a.StartQuest(7)
        assert(a.GetNumQuestOffers() == 0 and not a.GetQuestPortraitInfo(7) and a.GetNumZoneChoices() == 1)
        a.StartQuest(9)
        return J(a.GetNumZoneChoices(), C_QuestLog.IsOnQuest(7), C_QuestLog.IsOnQuest(9), GetNumAvailableQuests())
    end, FOREVER), "returned [0|true|true|1]")
end)

test("adventure guides: map insets use one-based detail tiles and close only once", function()
    T.eq(ok(9, function(ctx)
        local a = C_AdventureMap
        local got = watch("ADVENTURE_MAP_OPEN", "ADVENTURE_MAP_CLOSE")
        ctx.state({ adventureMap = { mapID = 91, textureKit = "snow", followerTypeID = 3, insets = {
            { mapID = 17, title = "Fort", description = "Go", collapsedIcon = 234, areaTableID = 6,
                detailTiles = { 71, 84 }, normalizedX = .5, normalizedY = .7 },
        } } })
        assert(a.GetMapID() == 91 and a.GetAdventureMapTextureKit() == "snow" and a.GetNumMapInsets() == 1)
        assert(J(a.GetMapInsetInfo(1)) == "17|Fort|Go|234|6|2|0.5|0.7")
        assert(a.GetMapInsetDetailTileInfo(1, 2) == 84 and not a.GetMapInsetDetailTileInfo(2, 1))
        assert(not a.GetMapInsetInfo(0) and not a.GetMapInsetDetailTileInfo(1, 3))
        a.Close()
        a.Close()
        return J(a.GetMapID(), a.GetNumMapInsets(), table.concat(got, ","))
    end, FOREVER), "returned [nil|0|ADVENTURE_MAP_OPEN|3,ADVENTURE_MAP_CLOSE]")
end)

test("adventure guides: three journal slots refresh in place and use zero-based primary offsets", function()
    T.eq(ok(9, function(ctx)
        local a, out = C_AdventureJournal, {}
        ctx.state({ adventureJournal = { canBeShown = true, newAdventureNotice = true, pages = {
            { { title = "One" }, { title = "Two" }, { title = "Main", reward = { itemIcon = 77 },
                action = "AJ_QUEST_LOG_OPEN", questID = 7, uiMapID = 9 } },
            { { title = "Dungeon", action = "AJ_DUNGEON_ACTION", lfgDungeonID = 24 } },
        } } })
        local got = watch("AJ_REFRESH_DISPLAY", "AJ_QUEST_LOG_OPEN", "AJ_DUNGEON_ACTION")
        assert(a.CanBeShown() and a.GetPrimaryOffset() == 0 and a.GetNumAvailableSuggestions() == 2)
        a.UpdateSuggestions()
        a.GetSuggestions(out)
        assert(#out == 3 and out[3].title == "Main" and not out[3].reward and not out[3].action)
        out[3].title = "Changed"
        a.GetReward(3).itemIcon = 66
        a.GetSuggestions(out)
        assert(out[3].title == "Main" and a.GetReward(3).itemIcon == 77)
        a.ActivateEntry(3)
        a.SetPrimaryOffset(1)
        a.SetPrimaryOffset(2)
        a.GetSuggestions(out)
        assert(a.GetPrimaryOffset() == 1 and #out == 1 and out[1].title == "Dungeon" and not a.GetReward(3))
        a.ActivateEntry(3)
        a.ActivateEntry(1)
        ctx.state({ adventureJournal = false })
        a.GetSuggestions(out)
        return J(#out, a.CanBeShown(), table.concat(got, ","))
    end, FOREVER), "returned [0|false|AJ_REFRESH_DISPLAY|true,AJ_QUEST_LOG_OPEN|7|9,AJ_REFRESH_DISPLAY|false,AJ_DUNGEON_ACTION|24]")
end)

test("adventure guides: missing evidence lowers confidence and invalid slot actions cannot dispatch", function()
    T.eq(withState(9, function(ctx, st)
        local a, chosen = C_AdventureJournal, {}
        st.onChosen = function(name) chosen[name] = true end
        local got = watch("AJ_PVP_ACTION", "AJ_OPEN_COLLECTIONS_ACTION", "AJ_RAID_ACTION", "PLAYER_LOGIN")
        assert(not a.CanBeShown() and chosen["C_AdventureJournal.CanBeShown"])
        assert(C_AdventureMap.GetNumMapInsets() == 0 and chosen["C_AdventureMap.GetNumMapInsets"])
        ctx.state({ adventureJournal = { pages = {
            { { action = "AJ_PVP_ACTION", battleMasterListID = 79 }, { action = "AJ_OPEN_COLLECTIONS_ACTION" },
                { action = "AJ_RAID_ACTION" }, { action = "AJ_RAID_ACTION", lfgDungeonID = 99, reward = { itemIcon = 4 } } },
            { { action = "PLAYER_LOGIN" }, { action = "AJ_RAID_ACTION", lfgDungeonID = 14 } },
        } } })
        for i = 1, 4 do a.ActivateEntry(i) end
        assert(not a.GetReward(4) and chosen["C_AdventureJournal.ActivateEntry"])
        a.SetPrimaryOffset(1)
        a.ActivateEntry(1)
        a.ActivateEntry(2)
        return table.concat(got, ",")
    end, FOREVER), "returned [AJ_PVP_ACTION|79,AJ_OPEN_COLLECTIONS_ACTION,AJ_RAID_ACTION|14]")
end)

test("task tracker: active tasks keep log order and use area, map and expiry independently", function()
    local source = H.uiSourceDir("forever")
    T.eq(W.withState(9, function(ctx)
        ctx.character({location={mapID=1411},quests={
            {id=10,title="Ordinary"},
            {id=11,title="Far",isWorldQuest=true,mapID=1412,worldWatchType=1},
            {id=12,title="Near",isWorldQuest=true,mapID=1411,worldWatchType=1},
            {id=13,title="Here",isWorldQuest=true,mapID=1411,worldWatchType=1,inArea=true},
            {id=14,title="Bonus",isTask=true,mapID=1411,inArea=true,displayAsObjective=true,
                timeLeft=2,objectives={{text="Explore"}}},
        }})
        local ids = GetTasksTable()
        if source then
            local sorted = WorldQuestObjectiveTrackerMixin:GetSortedWorldQuests()
            assert(table.concat(sorted,",")=="13,12,11")
        end
        local initial = J(table.concat(ids,","),J(GetTaskInfo(14)),J(GetTaskInfo(11)),GetTaskInfo(10)==nil)
        ids[1] = 0
        C_QuestLog.SetMapForQuestPOIs(1412)
        ctx.advance(2)
        return J(initial,table.concat(GetTasksTable(),","),select(2,GetTaskInfo(11))==true,GetTaskInfo(14)==nil)
    end, FOREVER, nil, source), "returned [11,12,13,14|true|true|1|Bonus|true|false|false|0|Far|false|true|11,12,13|true|true]")
end)

test("task tracker: widget sets follow task and offered adventure IDs and dialog sources clear", function()
    T.eq(ok(9, function(ctx)
        local k, get = Enum.MapIconUIWidgetSetType, C_TaskQuest.GetQuestUIWidgetSetByType
        ctx.character({quests={{id=18,title="Locate",isTask=true,widgetSets={[k.Tooltip]=51,[k.BehindIcon]=52}}},
            questgiver={available={{id=19,title="Scout",adventure=true,widgetSets={[k.AdventureMapDetails]=53}},
                {id=20,title="Visit",autoAccept=true,fromAreaTrigger=true}}}})
        local a = J(get(18,k.Tooltip),get(18,k.BehindIcon),get(19,k.AdventureMapDetails),select("#",get(19,k.Tooltip)))
        SelectAvailableQuest(1)
        local first = J(QuestIsFromAdventureMap(),QuestIsFromAreaTrigger())
        CloseQuest()
        local closed = QuestIsFromAdventureMap()
        SelectAvailableQuest(2)
        local second = J(QuestIsFromAdventureMap(),QuestIsFromAreaTrigger(),QuestGetAutoAccept())
        local valid = pcall(ctx.character,{quests={{id=21,title="Bad",widgetSets={[3]=100}}}})
        return J(a,first,closed,second,valid)
    end, FOREVER), "returned [51|52|53|0|true|false|false|false|true|true|false]")
end)

test("dialog fixture: adventure map accepts a listed quest once and watches sort locally without changing log order", function()
    T.eq(ok(9, function(ctx)
        local api = C_AdventureMap
        ctx.character({ location = { mapID = 1411 }, quests = {
            { id = 70, title = "Far", watched = true, mapID = 1412, x = .5, y = .5 },
            { id = 71, title = "Near", watched = true, mapID = 1411, x = .2, y = .3 } },
            questgiver = { available = { { id = 99, title = "Explore", description = "Visit", objectiveText = "Scout", adventure = true } } } })
        local a = J(api.GetQuestInfo(99))
        api.StartQuest(999)
        api.StartQuest(99)
        api.StartQuest(99)
        C_QuestLog.SortQuestWatches()
        return J(a, C_QuestLog.GetNumQuestLogEntries(), C_QuestLog.IsOnQuest(99), C_QuestLog.GetQuestIDForQuestWatchIndex(1),
            C_QuestLog.GetQuestIDForLogIndex(1), GetQuestsOnMapCached(1411)[1].questID)
    end, FOREVER), "returned [Explore|Visit|Scout|3|true|71|70|71]")
end)

test("dialog fixture: deferred conversation is announced on release and cleared", function()
    T.eq(ok(9, function(ctx)
        local api = C_TalkingHead
        local got = watch("TALKINGHEAD_REQUESTED", "TALKINGHEAD_CLOSE")
        api.SetConversationsDeferred(true)
        ctx.character({ talkingHead = { displayInfo = 9, cameraID = 3, vo = 4, duration = 5, lineNumber = 1, numLines = 2,
            name = "Guard", text = "Halt", isNewTalkingHead = true, textureKit = "Stone" } })
        local a = #got
        api.SetConversationsDeferred(false)
        api.SetConversationsDeferred(false)
        local b = J(api.GetCurrentLineInfo())
        ctx.character({ talkingHead = false })
        return J(a, b, api.GetCurrentLineInfo() == nil, table.concat(got, ","))
    end, FOREVER), "returned [0|9|3|4|5|1|2|Guard|Halt|true|Stone|true|TALKINGHEAD_REQUESTED,TALKINGHEAD_CLOSE]")
end)

test("dialog fixture: talking head animation and dismissal share the current line", function()
    T.eq(ok(9, function(ctx)
        local api = C_TalkingHead
        local got = watch("TALKINGHEAD_REQUESTED")
        api.IgnoreCurrentTalkingHead()
        assert(api.GetCurrentLineAnimationInfo() == nil)
        api.SetConversationsDeferred(true)
        ctx.character({ talkingHead = { displayInfo = 9, text = "Halt", duration = 5, animKit = 0, animIntro = 0, animLoop = 60 } })
        assert(api.GetCurrentLineAnimationInfo() == nil)
        api.SetConversationsDeferred(false)
        local animation = J(api.GetCurrentLineAnimationInfo())
        api.IgnoreCurrentTalkingHead()
        api.IgnoreCurrentTalkingHead()
        assert(api.GetCurrentLineInfo() == nil and api.GetCurrentLineAnimationInfo() == nil)
        api.SetConversationsDeferred(true)
        api.SetConversationsDeferred(false)
        local requests = #got
        ctx.character({ talkingHead = { displayInfo = 12, text = "Go" } })
        return J(animation, requests, #got, api.GetCurrentLineInfo(), api.GetCurrentLineAnimationInfo() == nil)
    end, FOREVER), "returned [0|0|60|5|1|2|12|true]")
end)

for _, toc in ipairs({ ERA, FOREVER }) do
    test("map census: " .. toc .. " map art, levels and links are isolated by map", function()
        T.eq(ok(9, function(ctx)
            local m = C_Map
            ctx.character({ location = { fallbackMapID = 12, maps = { [9] = {
                backgroundAtlas = "Zone", helpTextPosition = 2, layerTextures = { { 123, 45 } }, hideIcons = false,
                levels = { playerMinLevel = 5, playerMaxLevel = 12 }, banners = { { name = "Banner" } },
                links = { { linkedUiMapID = 7, position = { x = 0.5, y = 0.75 } } } } } } })
            m.GetMapArtLayerTextures(9, 1)[1] = 99
            m.GetMapBannersForMap(9)[1].name = "edited"
            local link = m.GetMapLinksForMap(9)[1]
            m.RequestPreloadMap(9)
            return J(m.GetFallbackWorldMapID(), m.GetMapArtBackgroundAtlas(9), m.GetMapArtHelpTextPosition(9),
                m.GetMapArtLayerTextures(9, 1)[1], select("#", m.GetMapArtLayerTextures(9, 0)),
                m.GetMapBannersForMap(9)[1].name, link.linkedUiMapID, J(link.position:GetXY()), #m.GetMapLinksForMap(8),
                m.GetMapDisplayInfo(9), select("#", m.GetMapDisplayInfo(8)), J(m.GetMapLevels(9)),
                select("#", m.GetMapLevels(8)), ctx.character().location.preloaded[9])
        end, toc), "returned [12|Zone|2|123|0|Banner|7|0.5|0.75|0|false|0|5|12|0|0|0|true]")
    end)

    test("map census: " .. toc .. " hit regions preserve the complete texture tuple", function()
        T.eq(ok(9, function(ctx)
            local m = C_Map
            ctx.character({ location = { maps = { [8] = { highlights = { {
                left = 0.25, right = 0.5, top = 0, bottom = 1, fileDataID = 2, atlasID = "Zone",
                texturePercentageX = 3, texturePercentageY = 4, textureX = 5, textureY = 6, scrollChildX = 7, scrollChildY = 8,
            } } } } } })
            return J(select("#", m.GetMapHighlightInfoAtPosition(8, 0.51, 0.2)), m.GetMapHighlightInfoAtPosition(8, 0.25, 0.2))
        end, toc), "returned [0|2|Zone|3|4|5|6|7|8]")
    end)

    test("map census: " .. toc .. " tracking updates coalesce on clear and ignore invalid indices", function()
        T.eq(ok(9, function(ctx)
            local m = C_Minimap
            ctx.state({ tracking = { { name = "Herbs", active = true }, { name = "Ore", active = false } } })
            ctx.advance(0)
            local got = watch("MINIMAP_UPDATE_TRACKING")
            m.SetTracking(0, true)
            m.SetTracking(2, true)
            m.SetTracking(2, true)
            ctx.advance(0)
            local a = J(m.GetTrackingInfo(2).active, #got)
            m.ClearAllTracking()
            m.ClearAllTracking()
            ctx.advance(0)
            return J(a, m.GetTrackingInfo(1).active, m.GetTrackingInfo(2).active, #got)
        end, toc), "returned [true|1|false|false|2]")
    end)
end

test("map census: Era map bounty identifiers", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ location = { maps = { [8] = { bountySetID = 12 } } } })
        return J(C_Map.GetBountySetIDForMap(8), C_Map.GetBountySetIDForMap(7))
    end, ERA), "returned [12|0]")
end)

test("map census: Forever minimap and world map state are distinct", function()
    T.eq(ok(9, function(ctx)
        local m, mini = C_Map, C_Minimap
        ctx.character({ location = { mapID = 4, worldMapInteraction = true, minimap = {
            mapID = 9, questBlobs = { [7] = true }, worldEffectCount = 2, hybrid = true },
            maps = { [8] = { bountySetID = 7, city = true, navBar = false, zoneTextPosition = 3,
                pulse = { fileDataID = 8, atlasID = "Pulse", texturePercentageX = 1, texturePercentageY = 1,
                    textureX = 5, textureY = 5, scrollChildX = 0, scrollChildY = 0 } }, [5] = { bountySetID = 7 } } } })
        m.CloseWorldMapInteraction()
        mini.SetDrawGroundTextures(false)
        mini.SetIgnoreRotateMinimap(true)
        return J(mini.GetUiMapID(), mini.IsInsideQuestBlob(7), mini.IsInsideQuestBlob(9), mini.GetNumQuestPOIWorldEffects(),
            mini.GetDrawGroundTextures(), mini.IsRotateMinimapIgnored(), mini.ShouldUseHybridMinimap(),
            m.IsCityMap(8), m.IsMapValidForNavBarDropdown(8), m.GetMapArtZoneTextPosition(8),
            table.concat(m.GetBountySetMaps(7), ","), ctx.character().location.worldMapInteraction, m.GetMapHighlightPulseInfo(8))
    end, FOREVER), "returned [9|true|false|2|false|true|true|true|false|3|5,8|false|8|Pulse|1|1|5|5|0|0]")
end)

test("map census: Era cancelling the tracking buff clears the icon and tooltip source", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { trackingTexture = 99, trackingSpell = {name="Track Beasts"} } })
        local icon = GetTrackingTexture()
        local got = watch("MINIMAP_UPDATE_TRACKING")
        CancelTrackingBuff()
        CancelTrackingBuff()
        ctx.advance(0)
        return J(icon, (GetTrackingTexture()), ctx.character().player.trackingSpell, #got)
    end, ERA), "returned [99|nil|nil|1]")
end)

test("map census: Forever tracking filters retain defaults separately from active selections", function()
    T.eq(ok(9, function(ctx)
        local m, e = C_Minimap, Enum.MinimapTrackingFilter
        ctx.state({ tracking = { { filterID = e.TrivialQuests, default = true, active = false },
            { filterID = e.AccountCompletedQuests, active = true }, { spellID = 122026, active = true } } })
        local a = J(m.GetTrackingFilter(2).filterID == e.AccountCompletedQuests, m.GetTrackingInfo(2).filterID,
            m.GetDefaultTrackingValue(e.TrivialQuests), m.IsFilteredOut(e.TrivialQuests), m.IsTrackingAccountCompletedQuests(),
            m.CanTrackBattlePets(), m.IsTrackingBattlePets())
        m.SetTracking(1, true)
        m.SetTracking(3, false)
        return J(a, m.IsTrackingHiddenQuests(), m.IsFilteredOut(e.TrivialQuests), m.IsTrackingBattlePets(), m.CanTrackBattlePets())
    end, FOREVER), "returned [true|nil|true|true|true|true|true|true|false|false|true]")
end)

test("map fixture: world coordinates round trip across measured cities and reject the wrong continent", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local m = C_Map
            local inst, world = m.GetWorldPosFromMapPos(1453, { x = .25, y = .4 })
            local id, point = m.GetMapPosFromWorldPos(inst, world, 1453)
            local x, y = point:GetXY()
            return J(id, math.abs(x - .25) < .00001, math.abs(y - .4) < .00001, m.GetMapPosFromWorldPos(inst, world, 1454) == nil,
                m.GetMapPosFromWorldPos(inst, world, 1455) == nil, m.GetMapPosFromWorldPos(inst, world) ~= nil)
        end, client), "returned [1453|true|true|true|true|true]")
    end
end)

test("map fixture: POIs, taxi nodes, art and a corpse belong to the selected map", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ location = { mapID = 1411, corpse = { mapID = 1411, x = .3, y = .4 }, maps = {
                [1411] = { artID = 22, pois = { { areaPoiID = 41, name = "Gate", position = { x = .3, y = .4 } } },
                    taxiNodes = { { nodeID = 2, position = { x = .4, y = .6 } } } } } } })
            local a = C_AreaPoiInfo
            local id = a.GetAreaPOIForMap(1411)[1]
            local poi = a.GetAreaPOIInfo(1411, id)
            poi.name = "Changed"
            local node = C_TaxiMap.GetAllTaxiNodes(1411)[1]
            local corpse = C_DeathInfo.GetCorpseMapPosition(1411)
            return J(id, a.GetAreaPOIInfo(1411, id).name, a.GetAreaPOIInfo(1412, id) == nil, node.nodeID, J(node.position:GetXY()),
                J(corpse:GetXY()), C_DeathInfo.GetCorpseMapPosition(1415) == nil, C_Map.MapHasArt(1411), C_Map.GetMapArtID(1411), C_Map.MapHasArt(99999))
        end, client), "returned [41|Gate|true|2|0.4|0.6|0.3|0.4|true|true|22|false]")
    end
end)

test("client readings: Era tracked quest preserves 18 slots, nil holes and absent watch arity", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { title = "Area", header = true }, { id = 1, title = "First" }, { id = 2, title = "Second" },
            { id = 312, title = "Stash", watched = true, objectives = { { done = false } }, hasLocalPOI = true } } })
        local function capture(...) return J(select("#", ...), ...) end
        local a = capture(GetQuestWatchInfo(1))
        local b = select("#", GetQuestWatchInfo(999))
        RemoveQuestWatch(4)
        return J(a, b, select("#", GetQuestWatchInfo(1)))
    end, ERA), "returned [18|312|Stash|4|1|0|nil|false|false|nil|nil|0|false|false|false|true|false|false|false|0|0]")
end)

test("client readings: Forever empty faction pairs and selected quest records", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 11, title = "No reward" },
            { id = 12, title = "Reward", reputationRewards = { { factionID = 7, rewardAmount = 20 } } } } })
        C_QuestLog.SetSelectedQuest(11)
        local a = J(GetQuestLogRewardFactionInfo(1))
        C_QuestLog.SetSelectedQuest(12)
        return J(a, J(GetQuestLogRewardFactionInfo(999)), GetNumQuestLogRewardFactions(), GetQuestLogRewardFactionInfo(1))
    end, FOREVER), "returned [0|0|0|0|1|7|20]")
end)

test("client readings: world map rule returns one nil and combined controller ID is independent", function()
    withRealData()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            ctx.character({ input = { gamepad = { combinedDeviceID = 5 } } })
            local function capture(...) return J(select("#", ...), ...) end
            return J(capture(C_GameRules.GetGameRuleAsFrameStrata(100)), C_GamePad.GetCombinedDeviceID())
        end, toc), "returned [1|nil|5]")
    end
end)

test("quest census: total capacity, selected portrait and collapsed log rows stay distinct", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local q = C_QuestLog
            ctx.character({ quests = { maxNumQuests = 81, selected = 4,
                { title = "Closed", header = true, collapsed = true }, { title = "Hidden", id = 11 },
                { title = "Open", header = true }, { title = "Letter", id = 15, fromContentPush = true, suggestedGroup = 4,
                    questType = 9, portraitGiver = 110, portraitGiverText = "Hi", portraitGiverName = "A", portraitGiverMount = 4,
                    portraitGiverModelSceneID = 19, rewardTitle = "Scout", rewardHonor = 3,
                    itemDrops = { { text = "Seal", type = "item", done = true } } } } })
            local portrait = q.GetQuestLogPortraitGiver or GetQuestLogPortraitGiver
            return J(q.GetMaxNumQuests(), q.GetMaxNumQuestsCanAccept() < 81, q.IsQuestFromContentPush(15),
                q.IsQuestFromContentPush(11), GetQuestLogQuestType(3), J(portrait()), GetQuestLogRewardTitle(),
                GetQuestLogRewardHonor(15), GetQuestLogItemDrop(1, 3))
        end, toc), "returned [81|true|true|false|9|110|Hi|A|4|19|Scout|3|Seal|item|true]")
    end
end)

test("quest census: Era selected reward currency, group size and special item use visible indices", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { selected = 1, { id = 7, title = "Seal", suggestedGroup = 3, watched = true,
            isAutoComplete = true, specialItem = { id = 333, inRange = false },
            rewardCurrencies = { { name = "Badge", texture = 24, totalRewardAmount = 5, currencyID = 41 } } } } })
        return J(GetQuestLogGroupNum(), GetQuestLogIsAutoComplete(1), GetQuestWatchIndex(1),
            IsQuestLogSpecialItemInRange(1), GetNumQuestLogRewardCurrencies(7), GetQuestLogRewardCurrencyInfo(1, 7))
    end, ERA), "returned [3|true|1|0|1|Badge|24|5|41]")
end)

test("quest refresh: Forever POI updates invalidate the current cached quest list", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 7, title = "Portal", mapID = 1411, x = .4, y = .6, timeLeft = 1 } } })
        C_QuestLog.SetMapForQuestPOIs(1411)
        local initial = GetQuestsOnMapCached(1411)[1].questID
        ctx.advance(2)
        local cached = #GetQuestsOnMapCached(1411)
        local got = watch("QUEST_POI_UPDATE")
        QuestPOIUpdateIcons()
        return J(initial, cached, #GetQuestsOnMapCached(1411), got[1])
    end, FOREVER), "returned [7|1|0|QUEST_POI_UPDATE]")
end)

test("quest refresh: special item starts its configured cooldown through a visible quest row", function()
    local function run(ctx)
        ctx.character({ quests = {
            { header = true, collapsed = true, title = "Hidden" },
            { id = 7, title = "Hidden item", specialItem = { id = 333, cooldown = 10 } },
            { header = true, title = "Visible" },
            { id = 8, title = "Visible item", specialItem = { id = 334, cooldown = 5 } },
            { id = 9, title = "Out of range", specialItem = { id = 335, cooldown = 5, inRange = false } },
        } })
        local got = watch("BAG_UPDATE_COOLDOWN")
        UseQuestLogSpecialItem(1)
        UseQuestLogSpecialItem(4)
        UseQuestLogSpecialItem(3)
        local started = GetQuestLogSpecialItemCooldown(3)
        ctx.advance(1)
        UseQuestLogSpecialItem(3)
        local start, duration = GetQuestLogSpecialItemCooldown(3)
        ctx.advance(4)
        UseQuestLogSpecialItem(3)
        local cooldown = C_Item.GetItemCooldown or C_Container.GetItemCooldown
        return J(select(2, cooldown(333)), select(2, cooldown(335)), duration,
            started == start, GetQuestLogSpecialItemCooldown(3) - start, #got)
    end
    for _, client in ipairs({ ERA, FOREVER }) do T.eq(ok(9, run, client), "returned [0|0|5|true|5|2]") end
end)

test("progress events: reject malformed device lists, login flags and quest metadata", function()
    charError({ input = { gamepad = { devices = 3 } } }, "input.gamepad.devices")
    charError({ social = { bnLogin = 1 } }, "social.bnLogin")
    charError({ quests = { { title = "Test", poiBlobCount = -1 } } }, "quest.poiBlobCount")
    charError({ questgiver = { available = { { title = "Test", isStory = 1 } } } }, "quest.isStory")
end)

test("remaining quest queries: Era reads hard watches by visible log row", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = {
            { header = true, title = "Hidden", collapsed = true },
            { id = 70, title = "Hidden quest", watched = true },
            { header = true, title = "Visible" },
            { id = 71, title = "Soft watch", watched = true, hardWatched = false },
            { id = 72, title = "Existing watch", watched = true },
            { id = 73, title = "Unwatched" },
        } })
        local before = J(IsQuestHardWatched(1), IsQuestWatched(3), IsQuestHardWatched(3),
            IsQuestHardWatched(4), IsQuestHardWatched(5), IsQuestHardWatched(72))
        RemoveQuestWatch(4)
        AddQuestWatch(5)
        return J(before, IsQuestHardWatched(4), IsQuestHardWatched(5))
    end, ERA), "returned [false|true|false|true|false|false|false|true]")
end)

test("remaining quest queries: Forever quest metadata uses IDs across log and offers", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = {
            { header = true, title = "Hidden", collapsed = true },
            { id = 71, title = "Story", isStory = true, expansion = 0, poiBlobCount = 2 },
            { id = 72, title = "Side quest", hasLocalPOI = true },
        }, questgiver = { available = { { id = 73, title = "Lead-in", isBreadcrumb = true, expansion = 1 } } } })
        return J(IsStoryQuest(71), IsStoryQuest(73), IsBreadcrumbQuest(71), IsBreadcrumbQuest(73),
            IsStoryQuest(99), IsBreadcrumbQuest(99), GetQuestExpansion(71), GetQuestExpansion(73),
            GetQuestExpansion(99) == nil, QuestHasPOIInfo(71), QuestHasPOIInfo(72), QuestHasPOIInfo(73),
            GetQuestPOIBlobCount(71), GetQuestPOIBlobCount(72), GetQuestPOIBlobCount(99))
    end, FOREVER), "returned [true|false|false|true|false|false|0|1|true|true|true|false|2|0|0]")
end)

test("quest census: Forever promotion and eviction keep ordinary watches independent", function()
    T.eq(ok(9, function(ctx)
        local q, w = C_QuestLog, Enum.QuestWatchType
        ctx.character({ quests = { { id = 10, title = "Regular", watched = true }, { id = 11, title = "One", isWorldQuest = true },
            { id = 12, title = "Two", isWorldQuest = true }, { id = 13, title = "Three", isWorldQuest = true } } })
        local events = watch("QUEST_WATCH_LIST_CHANGED")
        local a = J(q.AddWorldQuestWatch(10, w.Manual), q.AddWorldQuestWatch(11, w.Automatic), q.GetQuestWatchType(11) == w.Automatic)
        q.AddWorldQuestWatch(12, w.Automatic)
        local b = J(q.GetQuestWatchType(11) == nil, q.GetNumWorldQuestWatches(), q.GetQuestIDForWorldQuestWatchIndex(1))
        q.AddWorldQuestWatch(12, w.Manual)
        q.AddWorldQuestWatch(13, w.Automatic)
        local c = J(q.GetNumQuestWatches(), q.GetNumWorldQuestWatches(), q.GetQuestWatchType(12) == w.Manual,
            q.RemoveWorldQuestWatch(12), q.RemoveWorldQuestWatch(12))
        ctx.advance(0)
        return J(a, b, c, q.GetQuestIDForWorldQuestWatchIndex(1), events[1], events[#events])
    end, FOREVER), "returned [false|true|true|true|1|12|1|2|true|true|false|13|QUEST_WATCH_LIST_CHANGED|11|true|QUEST_WATCH_LIST_CHANGED|12|false]")
end)

test("quest census: Forever objective timers, threats and distance share map and clock", function()
    T.eq(ok(9, function(ctx)
        local q = C_QuestLog
        ctx.character({ location = { mapID = 1411, x = .25, y = .5 }, quests = {
            { id = 7, title = "Portal", mapID = 1411, x = .5, y = .5, isThreat = true, timeLeft = 7, totalTime = 10, isTask = true },
            { id = 8, title = "Hunt", mapID = 1411, isThreat = true, isPrey = true, timeLeft = 7 } } })
        ctx.advance(3)
        local distance, same = q.GetDistanceSqToQuest(7)
        local w = C_Map.GetMapWorldSize(1411)
        local a = J(q.IsQuestTask(7), q.GetTitleForLogIndex(1), J(q.IsOnMap(7)), math.abs(distance - (w / 4)^2) < .01, same,
            q.GetActivePreyQuest(), q.HasActiveThreats(), #q.GetActiveThreatMaps(), q.ShouldDisplayTimeRemaining(7), q.GetTimeAllowed(7))
        q.SetMapForQuestPOIs(1412)
        ctx.advance(4)
        return J(a, q.IsOnMap(7), q.GetActivePreyQuest() == nil, q.HasActiveThreats(), q.ShouldDisplayTimeRemaining(7), q.GetTimeAllowed(7))
    end, FOREVER), "returned [true|Portal|true|true|true|true|8|true|1|true|10|6|false|true|false|false|10|10]")
end)

test("quest census: Forever bounty and zone records are isolated and preserve false bonuses", function()
    T.eq(ok(9, function(ctx)
        local q = C_QuestLog
        ctx.character({ quests = { bountySets = { [21] = { displayLocation = 2, lockQuestID = 30, bountySetID = 4, isActivitySet = true } },
            zoneStories = { [21] = { achievementID = 17, storyMapID = 18 } },
            { id = 31, title = "Call", isBounty = true, mapID = 21, factionID = 8, icon = 11, criteriaQuestIDs = { 32 } },
            { id = 32, title = "Scout", isWorldQuest = true, isInvasion = true, party = { party1 = true },
                canHaveWarModeBonus = true, hasWarModeBonus = false, reputationRewards = { { factionID = 8 } },
                theme = { background = "Banner" }, highlights = { mapID = 21, worldQuests = true, treasures = true } } } })
        local b = q.GetBountiesForMapID(21)
        b[1].icon = 44
        q.GetQuestDetailsTheme(32).background = "Changed"
        return J(q.GetBountiesForMapID(21)[1].icon, q.IsQuestCriteriaForBounty(32, 31), q.GetInfo(1).isBounty,
            q.IsQuestInvasion(32), q.IsUnitOnQuest("party1", 32), q.DoesQuestAwardReputationWithFaction(32, 8),
            q.QuestCanHaveWarModeBonus(32), q.QuestHasWarModeBonus(32), q.GetQuestDetailsTheme(32).background,
            J(q.GetZoneStoryInfo(21)), J(q.GetBountySetInfoForMapID(21)), q.GetQuestAdditionalHighlights(32))
    end, FOREVER), "returned [11|true|true|true|true|true|true|false|Banner|17|18|2|30|4|true|21|true|false|false|true]")
end)

test("map fixture: task timers tick down and map selection separates tasks from regular quests", function()
    for _, client in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            local t, q = C_TaskQuest, C_QuestLog
            ctx.character({ quests = { selected = 1, { id = 5, title = "Gate", mapID = 1411, x = .2, y = .3, timeLeft = 120, isWorldQuest = true,
                factionID = 40, objectives = { { text = "Go" } }, waypoint = { mapID = 1414, x = .4, y = .5 } },
                { id = 6, title = "Road", mapID = 1411, x = .4, y = .6 } } })
            q.SetMapForQuestPOIs(1411)
            local poi = t.GetQuestsOnMap(1411)[1]
            local timer = q.GetQuestTimers and q.GetQuestTimers()[1].questTimer or GetQuestTimers()
            local a = J(q.GetMapForQuestPOIs(), t.IsActive(5), t.IsActive(6), poi.questID, poi.numObjectives,
                q.GetQuestsOnMap(1411)[1].questID, #t.GetQuestsOnMap(1412), GetQuestUiMapID(5), GetQuestUiMapID(5, true),
                J(t.GetQuestInfoByQuestID(5)), t.GetQuestTimeLeftMinutes(5), timer)
            ctx.advance(60)
            q.SetMapForQuestPOIs(1412)
            return J(a, q.GetMapForQuestPOIs(), GetQuestLogTimeLeft(), t.GetQuestTimeLeftMinutes(5), t.GetQuestTimeLeftMinutes(6) == nil)
        end, client), "returned [1411|true|false|5|1|6|0|1414|1411|Gate|40|false|false|2|120|1412|60|1|true]")
    end
end)

test("map fixture: a quest and a user waypoint switch navigation targets and clear tracking", function()
    T.eq(ok(9, function(ctx)
        local m, s, q = C_Map, C_SuperTrack, C_QuestLog
        ctx.character({ location = { mapID = 1411, x = .25, y = .5 }, quests = { { id = 5, title = "Gate", isWorldQuest = true,
            waypoint = { mapID = 1411, x = .5, y = .5 }, waypointText = "East" } } })
        local got = watch("SUPER_TRACKING_CHANGED")
        s.SetSuperTrackedQuestID(5)
        s.SetSuperTrackedQuestID(5)
        local w = m.GetMapWorldSize(1411)
        assert(J(C_Navigation.GetNextWaypointForMap(1411)) == "0.5|0.5|East")
        assert(select("#", C_Navigation.GetNextWaypointForMap(1412)) == 0)
        local a = J(q.IsWorldQuest(5), J(q.GetNextWaypoint(5)), s.GetSuperTrackedQuestID(), s.GetHighestPrioritySuperTrackingType() == Enum.SuperTrackingType.Quest,
            s.IsSuperTrackingAnything(), math.abs(C_Navigation.GetDistance() - w / 4) < .01)
        m.SetUserWaypoint({ uiMapID = 1411, position = { x = .75, y = .5 } })
        s.SetSuperTrackedUserWaypoint(true)
        local b = J(m.HasUserWaypoint(), m.GetUserWaypointPositionForMap(1414) ~= nil, m.GetUserWaypointPositionForMap(1415) == nil,
            s.GetHighestPrioritySuperTrackingType() == Enum.SuperTrackingType.UserWaypoint, math.abs(C_Navigation.GetDistance() - w / 2) < .01)
        m.ClearUserWaypoint()
        return J(a, b, m.HasUserWaypoint(), s.IsSuperTrackingAnything(), s.GetSuperTrackedQuestID(), #got)
    end, FOREVER), "returned [true|1411|0.5|0.5|5|true|true|true|true|true|true|true|true|false|false|nil|3]")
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

if not shared then W.finish() end
