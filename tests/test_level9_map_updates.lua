local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Adventure Map updates insets, quest data and POIs while open", function()
    W.ok(9, function(ctx)
        local events = W.watch("ADVENTURE_MAP_UPDATE_INSETS", "ADVENTURE_MAP_QUEST_UPDATE", "ADVENTURE_MAP_UPDATE_POIS")
        local map = { mapID = 91, followerTypeID = 3 }
        ctx.state({ adventureMap = map })
        map.insets = { { mapID = 17, title = "Fort" } }
        ctx.state({ adventureMap = map })
        ctx.state({ adventureMap = map })
        T.eq(C_AdventureMap.GetNumMapInsets(), 1)
        local offer = { id = 7, title = "Scout", adventure = true, normalizedX = .3, normalizedY = .5 }
        local function update(rows) ctx.character({ questgiver = { available = rows } }) end
        update({ offer })
        offer.description = "Scout the fort."
        update({ offer })
        update({ offer })
        local _, description = C_AdventureMap.GetQuestInfo(7)
        T.eq(description, "Scout the fort.")
        update({})
        C_AdventureMap.Close()
        update({ offer })
        T.same(events, { "ADVENTURE_MAP_UPDATE_INSETS", "ADVENTURE_MAP_UPDATE_POIS",
            "ADVENTURE_MAP_QUEST_UPDATE|7", "ADVENTURE_MAP_UPDATE_POIS" })
    end, W.FOREVER)
end)

test("Era Adventure Map closes once without exposing its APIs", function()
    W.ok(9, function(ctx)
        local events = W.watch("ADVENTURE_MAP_CLOSE")
        ctx.state({ adventureMap = false })
        ctx.state({ adventureMap = { followerTypeID = 2 } })
        ctx.state({ adventureMap = false })
        ctx.state({ adventureMap = false })
        T.same(events, { "ADVENTURE_MAP_CLOSE" })
        T.eq(C_AdventureMap, nil)
    end, W.ERA)
end)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc .. " journal publishes difficulty changes and resolved loot", function()
        W.ok(9, function(ctx)
            local events = W.watch("EJ_DIFFICULTY_UPDATE", "EJ_LOOT_DATA_RECIEVED")
            local loot = { itemID = 29 }
            local journal = { instanceID = 5, difficulty = 2,
                tiers = { { instances = { { id = 5, loot = { loot } } } } } }
            ctx.character({ journal = journal })
            EJ_SetDifficulty(3)
            EJ_SetDifficulty(3)
            T.eq(EJ_GetDifficulty(), 3)
            journal.difficulty = 3
            loot.name, loot.link = "Ring", "item:29"
            ctx.character({ journal = journal })
            ctx.character({ journal = journal })
            T.eq(C_EncounterJournal.GetLootInfo(29).name, "Ring")
            T.same(events, { "EJ_DIFFICULTY_UPDATE|3", "EJ_LOOT_DATA_RECIEVED|29" })
        end, toc)
    end)
end

test("Completing the last archaeology find announces the digsite after the find", function()
    W.ok(9, function(ctx)
        local events = W.watch("ARCHAEOLOGY_FIND_COMPLETE", "ARTIFACT_DIGSITE_COMPLETE")
        local find = { numFindsCompleted = 2, totalFinds = 3, researchBranchID = 12 }
        ctx.character({ location = { archaeologyFind = find } })
        find.numFindsCompleted = 3
        ctx.character({ location = { archaeologyFind = find } })
        ctx.character({ location = {} })
        T.same(events, { "ARCHAEOLOGY_FIND_COMPLETE|2|3|12", "ARCHAEOLOGY_FIND_COMPLETE|3|3|12",
            "ARTIFACT_DIGSITE_COMPLETE|12" })
    end, W.FOREVER)
end)

W.finish()
