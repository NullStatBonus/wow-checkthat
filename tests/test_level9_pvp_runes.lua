local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ERA, FOREVER, ok, watch, J = W.ERA, W.FOREVER, W.ok, W.watch, W.J

for _, toc in ipairs({ ERA, FOREVER }) do
    test("arena opponent count follows the roster size independently of prep data: " .. toc, function()
        T.eq(ok(9, function(ctx)
            local before = GetNumArenaOpponents()
            ctx.character({ pvp = { numArenaOpponents = 3, arena = { { specID = 71 } } } })
            T.raises(function() ctx.character({ pvp = { numArenaOpponents = -1 } }) end, "pvp.numArenaOpponents")
            T.raises(function() ctx.character({ pvp = { numArenaOpponents = 1.5 } }) end, "pvp.numArenaOpponents")
            local count, specs = GetNumArenaOpponents(), GetNumArenaOpponentSpecs()
            ctx.character({ pvp = false })
            return J(before, count, specs, GetNumArenaOpponents())
        end, toc), "returned [0|3|1|0]")
    end)
end

test("Forever character rank reports changes with the player unit", function()
    T.eq(ok(9, function(ctx)
        local events = watch("PLAYER_PVP_RANK_CHANGED")
        local patch = { player = { pvpName = "Sergeant Ada" } }
        ctx.character(patch)
        ctx.character(patch)
        return J(UnitPVPName("player"), #events, events[1])
    end, FOREVER), "returned [Sergeant Ada|1|PLAYER_PVP_RANK_CHANGED|player]")
end)

test("Era rune type updates carry the slot index in order", function()
    T.eq(ok(9, function(ctx)
        local patch = { player = { runes = { [2] = { type = 1 }, [4] = { type = 2 } } } }
        ctx.character(patch)
        local events = watch("RUNE_TYPE_UPDATE")
        patch.player.runes[2].type, patch.player.runes[4].type = 2, 1
        ctx.character(patch)
        patch.player.runes[2].ready = true
        ctx.character(patch)
        T.raises(function() ctx.character({ player = { runes = { [2] = 1 } } }) end, "player.runes")
        return J(GetRuneType(2), GetRuneType(4), #events, events[1], events[2])
    end, ERA), "returned [2|1|2|RUNE_TYPE_UPDATE|2|RUNE_TYPE_UPDATE|4]")
end)

test("Forever active player specialization changes have no payload", function()
    T.eq(ok(9, function(ctx)
        local patch = {
            talents = { selectedSpec = 1, tabs = { { id = 71 }, { id = 72 } } },
            traits = { activeConfigID = 1, configs = { { specID = 71 }, { specID = 72 } }, combatConfigs = { 1, 2 } },
        }
        ctx.character(patch)
        local events = watch("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
        C_ClassTalents.SwitchToSpecializationByIndex(2)
        C_ClassTalents.SwitchToSpecializationByIndex(2)
        local active = C_ClassTalents.GetActiveConfigID()
        ctx.character({ talents = patch.talents })
        return J(active, #events, events[1], events[2])
    end, FOREVER), "returned [2|2|ACTIVE_PLAYER_SPECIALIZATION_CHANGED|ACTIVE_PLAYER_SPECIALIZATION_CHANGED]")
end)

W.both("rune readiness reports only changed slots in order", function(ctx)
    local runes = { [2] = {ready=false}, [3] = {ready=true} }
    ctx.character({player={runes=runes}})
    local seen = W.watch("RUNE_POWER_UPDATE")
    runes[2].ready, runes[3].ready = true, false
    ctx.character({player={runes=runes}})
    ctx.character({player={runes=runes}})
    T.raises(function() ctx.character({player={runes={{ready=0}}}}) end, "player.runes")
    return table.concat(seen,",")
end, "returned [RUNE_POWER_UPDATE|2|true,RUNE_POWER_UPDATE|3|false]")

test("Forever rune type snapshots deliver slot changes without a type getter", function()
    W.ok(9, function(ctx)
        local events = W.watch("RUNE_TYPE_UPDATE")
        local runes = { [4] = { type = 1 } }
        ctx.character({ player = { runes = runes } })
        runes[4].type = 2
        ctx.character({ player = { runes = runes } })
        ctx.character({ player = { runes = runes } })
        ctx.character({ player = { runes = { [4] = {} } } })
        T.same(events, { "RUNE_TYPE_UPDATE|4" })
        T.eq(GetRuneType, nil)
    end, FOREVER)
end)

test("Forever restricted rune changes keep both payloads secret", function()
    W.ok(9, function(ctx)
        ctx.character({ secrets = { all = true }, player = { runes = { { type = 1, ready = true } } } })
        local frame, seen = CreateFrame("Frame"), {}
        frame:RegisterEvent("RUNE_TYPE_UPDATE")
        frame:RegisterEvent("RUNE_POWER_UPDATE")
        frame:SetScript("OnEvent", function(_, event, ...)
            seen[event] = select("#", ...)
            for i = 1, seen[event] do T.ok(issecretvalue((select(i, ...)))) end
        end)
        ctx.character({ player = { runes = { { type = 2, ready = false } } } })
        T.same(seen, { RUNE_TYPE_UPDATE = 1, RUNE_POWER_UPDATE = 2 })
    end, FOREVER)
end)

W.finish()
