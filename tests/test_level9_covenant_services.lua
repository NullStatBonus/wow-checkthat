local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever Ardenweald garden reads independent access and copied harvest counts", function()
    W.ok(9, function(ctx)
        local api = C_ArdenwealdGardening
        ctx.character({traits={ardenwealdGarden={accessible=false, data={active=1, ready=0, remainingSeconds=12}}}})
        assert(not api.IsGardenAccessible())
        local garden = api.GetGardenData()
        assert(garden.active == 1 and garden.ready == 0 and garden.remainingSeconds == 12)
        garden.active = 8
        assert(api.GetGardenData().active == 1)
        ctx.character({traits={ardenwealdGarden={accessible=true, data={active=2, ready=2, remainingSeconds=0}}}})
        assert(api.IsGardenAccessible() and api.GetGardenData().ready == 2)
        assert(not pcall(ctx.character, {traits={ardenwealdGarden={accessible="yes"}}}))
        assert(not pcall(ctx.character, {traits={ardenwealdGarden={data={active=-1, ready=0, remainingSeconds=3}}}}))
    end, W.FOREVER)
end)

test("Forever Runeforge open has a mode and close affects only the active forge", function()
    T.eq(W.ok(9, function(ctx)
        local api, kinds = C_LegendaryCrafting, Enum.PlayerInteractionType
        local events = W.watch("RUNEFORGE_LEGENDARY_CRAFTING_OPENED", "RUNEFORGE_LEGENDARY_CRAFTING_CLOSED")
        ctx.character({interaction={type=kinds.Gossip}})
        api.CloseRuneforgeInteraction()
        assert(C_PlayerInteractionManager.IsInteractingWithNpcOfType(kinds.Gossip))
        ctx.character({interaction={type=kinds.LegendaryCrafting, runeforgeIsUpgrade=false}})
        api.CloseRuneforgeInteraction()
        assert(not C_PlayerInteractionManager.IsInteractingWithNpcOfType(kinds.LegendaryCrafting))
        api.CloseRuneforgeInteraction()
        ctx.character({interaction={type=kinds.LegendaryCrafting, runeforgeIsUpgrade=true}})
        ctx.character({interaction=false})
        return table.concat(events, ",")
    end, W.FOREVER), "returned [RUNEFORGE_LEGENDARY_CRAFTING_OPENED|false,RUNEFORGE_LEGENDARY_CRAFTING_CLOSED,"
        .. "RUNEFORGE_LEGENDARY_CRAFTING_OPENED|true,RUNEFORGE_LEGENDARY_CRAFTING_CLOSED]")
end)

W.finish()
