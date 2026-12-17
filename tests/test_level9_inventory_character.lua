local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local inventory = W.inventory("forever")

-- Synthetic rows exercise the recorded totals. The inventory does not identify individual entries.
local function observed(name, ...)
    local expected = assert(inventory.value[name], name)
    T.eq(select("#", ...), #expected, name)
    T.same({ ... }, expected, name)
end

test("Forever inventory counts visible quest rows, watched quests and the trivial level boundary", function()
    W.ok(9, function(ctx)
        local q = C_QuestLog
        local rows = {}
        for i = 1, 6 do
            if i % 2 == 1 then rows[#rows + 1] = { header = true, title = "Area " .. i } end
            rows[#rows + 1] = { id = i, title = "Quest " .. i, level = i + 4, watched = true }
        end
        ctx.character({ player = { level = 10, questTrivialRange = 5 }, quests = rows })
        observed("C_QuestLog.GetNumQuestLogEntries", q.GetNumQuestLogEntries())
        observed("C_QuestLog.GetNumQuestWatches", q.GetNumQuestWatches())
        observed("C_QuestLog.GetTrivialRange", q.GetTrivialRange())
        assert(q.IsQuestTrivial(1) and not q.IsQuestTrivial(2))
        assert(q.GetQuestIDForQuestWatchIndex(6) == 6)
        rows[1].collapsed, rows[9].watched = true, false
        ctx.character({ quests = rows })
        T.same({ q.GetNumQuestLogEntries() }, { 7, 6 })
        assert(q.GetNumQuestWatches() == 5 and not q.GetQuestIDForQuestWatchIndex(6))
    end, W.FOREVER)
end)

test("Forever inventory counts visible factions and spellbook lines and detects spent points", function()
    W.ok(9, function(ctx)
        local factions = { { header = true, name = "Allies" } }
        local tabs = {}
        for i = 1, 4 do
            factions[i + 1] = { id = i, name = "Faction " .. i }
            tabs[i] = { name = "Line " .. i, spells = { 100 + i } }
        end
        local earned = C_SpecializationInfo.HasPlayerEarnedATalentPoint
        ctx.character({ reputation = { factions = factions }, spellbook = { tabs = tabs },
            talents = { tabs = { { talents = { { id = 101, rank = 1 } } } } } })
        observed("C_Reputation.GetNumFactions", C_Reputation.GetNumFactions())
        observed("C_SpellBook.GetNumSpellBookSkillLines", C_SpellBook.GetNumSpellBookSkillLines())
        observed("C_SpecializationInfo.HasPlayerEarnedATalentPoint", earned())
        assert(C_Reputation.GetFactionDataByIndex(5).factionID == 4)
        assert(C_SpellBook.GetSpellBookSkillLineInfo(4).itemIndexOffset == 3)
        factions[1].collapsed, tabs[4] = true, nil
        ctx.character({ reputation = { factions = factions }, spellbook = { tabs = tabs }, talents = { tabs = {} } })
        assert(C_Reputation.GetNumFactions() == 1 and not C_Reputation.GetFactionDataByIndex(5))
        assert(C_SpellBook.GetNumSpellBookSkillLines() == 3 and not C_SpellBook.GetSpellBookSkillLineInfo(4))
        assert(earned() == false)
    end, W.FOREVER)
end)

test("Forever inventory minimap tracks account quests separately from an available pet filter", function()
    W.ok(9, function(ctx)
        local m = C_Minimap
        local id = Enum.MinimapTrackingFilter.AccountCompletedQuests
        local rows = {}
        for i = 1, 25 do rows[i] = { name = "Filter " .. i, filterID = 100 + i } end
        rows[26] = { name = "Pets", spellID = 122026, active = false }
        rows[27] = { name = "Completed", filterID = id, active = true }
        ctx.state({ tracking = rows })
        observed("C_Minimap.GetNumTrackingTypes", m.GetNumTrackingTypes())
        observed("C_Minimap.CanTrackBattlePets", m.CanTrackBattlePets())
        observed("C_Minimap.IsTrackingAccountCompletedQuests", m.IsTrackingAccountCompletedQuests())
        assert(not m.IsTrackingBattlePets() and m.GetTrackingFilter(27).filterID == id)
        m.SetTracking(27, false)
        assert(m.IsFilteredOut(id) and not m.IsTrackingAccountCompletedQuests())
        rows[26], rows[27] = nil, nil
        ctx.state({ tracking = rows })
        assert(m.GetNumTrackingTypes() == 25 and not m.CanTrackBattlePets())
    end, W.FOREVER)
end)

W.finish()
