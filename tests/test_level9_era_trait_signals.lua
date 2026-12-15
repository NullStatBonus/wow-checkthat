local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era trait snapshots publish changed tree and entry IDs", function()
    W.ok(9, function(ctx)
        local fixture = { trees = { [7] = { nodes = { 9 } }, [8] = { nodes = { 10 } } },
            entries = { [11] = { definitionID = 12 }, [14] = { definitionID = 15 } } }
        local events = W.watch("TRAIT_TREE_CHANGED", "TRAIT_NODE_ENTRY_UPDATED")
        ctx.character({ traits = fixture })
        fixture.trees[7].nodes[2] = 13
        fixture.entries[11].definitionID = 16
        ctx.character({ traits = fixture })
        ctx.character({ traits = fixture })
        fixture.trees[8] = nil
        fixture.entries[14] = nil
        ctx.character({ traits = fixture })
        T.same(events, { "TRAIT_TREE_CHANGED|7", "TRAIT_NODE_ENTRY_UPDATED|11",
            "TRAIT_TREE_CHANGED|8", "TRAIT_NODE_ENTRY_UPDATED|14" })
        T.eq(#C_Traits.GetTreeNodes(7), 2)
        T.eq(C_Traits.GetEntryInfo(0, 11).definitionID, 16)
    end, W.ERA)
end)

test("Era trait draft mutations and commit outcomes keep their documented IDs", function()
    W.ok(9, function(ctx)
        local fixture = { activeConfigID = 4, configs = { [4] = { ID = 4, treeIDs = { 7 },
            commitFails = true, nodes = { [9] = { entryIDs = { 11 }, maxRanks = 1,
                ranksPurchased = 0, costs = { { ID = 2, amount = 3 } } } },
            currencies = { [7] = { { traitCurrencyID = 2, quantity = 5 } } },
        } } }
        ctx.character({ traits = fixture })
        local events = W.watch("TRAIT_NODE_CHANGED", "TRAIT_TREE_CURRENCY_INFO_UPDATED",
            "CONFIG_COMMIT_FAILED", "TRAIT_CONFIG_UPDATED")
        T.eq(C_Traits.PurchaseRank(4, 9), true)
        T.eq(C_Traits.CommitConfig(4), false)
        fixture.configs[4].commitFails = false
        ctx.character({ traits = fixture })
        T.eq(C_Traits.PurchaseRank(4, 9), true)
        T.eq(C_Traits.CommitConfig(4), true)
        T.same(events, { "TRAIT_NODE_CHANGED|9", "TRAIT_TREE_CURRENCY_INFO_UPDATED|7",
            "CONFIG_COMMIT_FAILED|4", "TRAIT_NODE_CHANGED|9", "TRAIT_TREE_CURRENCY_INFO_UPDATED|7",
            "TRAIT_CONFIG_UPDATED|4" })
    end, W.ERA)
end)

finish()
