local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("Trait config snapshots publish partial node, condition, entry and subtree updates", function(ctx)
    local function fixture(enabled)
        return { traits = { configs = { [12] = {
            nodes = { [44] = { ID = 44, isAvailable = enabled } },
            subTrees = { [45] = { isActive = enabled } },
            conditions = { [46] = { isMet = enabled } },
        } }, entries = { [47] = { definitionID = enabled and 50 or 51 } } } }
    end
    ctx.character(fixture(true))
    local frame, seen = CreateFrame("Frame"), {}
    for _, event in ipairs({ "TRAIT_NODE_CHANGED_PARTIAL", "TRAIT_SUB_TREE_CHANGED",
        "TRAIT_COND_INFO_CHANGED", "TRAIT_NODE_ENTRY_UPDATED" }) do frame:RegisterEvent(event) end
    frame:SetScript("OnEvent", function(_, event, ...)
        assert(not seen[event])
        seen[event] = { n = select("#", ...), ... }
    end)
    ctx.character(fixture(false))
    ctx.character(fixture(false))
    local partial = assert(seen.TRAIT_NODE_CHANGED_PARTIAL)
    assert(partial.n == 2 and partial[1] == 44 and partial[2].isAvailable == false and next(partial[2], "isAvailable") == nil)
    assert(seen.TRAIT_SUB_TREE_CHANGED.n == 1 and seen.TRAIT_SUB_TREE_CHANGED[1] == 45)
    assert(seen.TRAIT_COND_INFO_CHANGED.n == 1 and seen.TRAIT_COND_INFO_CHANGED[1] == 46)
    assert(seen.TRAIT_NODE_ENTRY_UPDATED.n == 1 and seen.TRAIT_NODE_ENTRY_UPDATED[1] == 47)
    assert(C_Traits.GetNodeInfo(12, 44).isAvailable == false and C_Traits.GetSubTreeInfo(12, 45).isActive == false)
    frame:UnregisterAllEvents()
end, "returned []", nil, true)

W.both("Talent wipe prompt fires on each new pending wipe", function(ctx)
    local frame, count = CreateFrame("Frame"), 0
    frame:RegisterEvent("CONFIRM_TALENT_WIPE")
    frame:SetScript("OnEvent", function(_, _, ...)
        local cost, respecType = ...
        assert(select("#", ...) == 2 and cost == 100 and respecType == 0)
        count = count + 1
    end)
    local pending = { wipePending = true, wipeCost = 100, wipeRespecType = 0, masterInRange = true,
        unspent = 1, tabs = { { name = "Arms", talents = { { rank = 2, maxRank = 3 } } } } }
    ctx.character({ money = 200, talents = pending })
    ctx.character({ talents = pending })
    assert(count == 1 and GetMoney() == 200)
    ConfirmTalentWipe()
    assert(GetMoney() == 100)
    ctx.character({ talents = pending })
    assert(count == 2)
    frame:UnregisterAllEvents()
end, "returned []", nil, true)

W.finish()
