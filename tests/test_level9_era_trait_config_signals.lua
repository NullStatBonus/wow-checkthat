local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era publishes explicit generic trait config additions and removals", function()
    W.ok(9, function(ctx)
        local kind = Enum.TraitConfigType
        local function config(id, configType)
            return { ID = id, type = configType, name = "Fixture", treeIDs = { 7 }, usesSharedActionBars = false }
        end
        ctx.character({ traits = { configs = { [4] = config(4, kind.Generic) } } })
        local seen = W.watch("TRAIT_CONFIG_DELETED", "TRAIT_CONFIG_LIST_UPDATED")
        local created = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("TRAIT_CONFIG_CREATED")
        frame:SetScript("OnEvent", function(_, _, info)
            created[#created + 1] = info.ID
            info.treeIDs[1] = 99
        end)
        local fixture = { configs = { [5] = config(5, kind.Generic), [6] = config(6, kind.Combat) } }
        ctx.character({ traits = fixture })
        ctx.character({ traits = fixture })
        T.same(created, { 5 })
        T.same(seen, { "TRAIT_CONFIG_DELETED|4", "TRAIT_CONFIG_LIST_UPDATED" })
        T.same(C_Traits.GetConfigsByType(kind.Generic), { 5 })
        T.eq(C_Traits.GetConfigInfo(5).treeIDs[1], 7)
        fixture.configs[7] = config(8, kind.Generic)
        fixture.configs[9] = config(9, kind.Generic)
        fixture.configs[9].treeIDs = { [2] = 7 }
        ctx.character({ traits = fixture })
        ctx.character({ traits = { configs = { [5] = fixture.configs[5] } } })
        T.same(created, { 5 })
        T.same(seen, { "TRAIT_CONFIG_DELETED|4", "TRAIT_CONFIG_LIST_UPDATED" })
        T.eq(C_ClassTalents, nil)
    end, W.ERA)
end)

test("Era active player specialization follows an explicit unlocked selection change", function()
    W.ok(9, function(ctx)
        local seen = W.watch("ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "PLAYER_SPECIALIZATION_CHANGED")
        local fixture = { activeGroup = 1, selectedSpec = 1, tabs = { { id = 71 }, { id = 72 }, { id = 73, isUnlocked = false } } }
        ctx.character({ talents = fixture })
        fixture.selectedSpec = 2
        ctx.character({ talents = fixture })
        ctx.character({ talents = fixture })
        fixture.selectedSpec = 3
        ctx.character({ talents = fixture })
        T.same(seen, { "PLAYER_SPECIALIZATION_CHANGED|player", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" })
    end, W.ERA)
end)

finish()
