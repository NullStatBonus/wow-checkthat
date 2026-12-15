local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, watch, J = W.ok, W.watch, W.J

test("both clients notify when the explicit world chunk or far sight focus changes", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            local events = watch("NEW_WMO_CHUNK", "PLAYER_FARSIGHT_FOCUS_CHANGED")
            ctx.character({ location = { wmoChunk = "Entrance", farsightFocus = "ViewA" } })
            ctx.character({ location = { wmoChunk = "Entrance", farsightFocus = "ViewA", x = 0.2 } })
            local valid = pcall(ctx.character, { location = { wmoChunk = true } })
            ctx.character({ location = { wmoChunk = "Hall", farsightFocus = "ViewA" } })
            ctx.character({ location = { wmoChunk = "Hall", farsightFocus = "ViewB" } })
            ctx.character({ location = false })
            ctx.character({ location = false })
            return J(table.concat(events, ","), valid)
        end, client), "returned [NEW_WMO_CHUNK,PLAYER_FARSIGHT_FOCUS_CHANGED,NEW_WMO_CHUNK,PLAYER_FARSIGHT_FOCUS_CHANGED,NEW_WMO_CHUNK,PLAYER_FARSIGHT_FOCUS_CHANGED|false]")
    end
end)

test("Forever queries explicit closest creature coordinates and distance", function()
    T.eq(ok(9, function(ctx)
        local state = { location = { closestUnits = { [42] = { x = 0.34, y = 0.56, distance = 12 } } } }
        ctx.character(state)
        state.location.closestUnits[42].x = 0
        local found = J(ClosestUnitPosition(42))
        local valid = pcall(ctx.character, { location = { closestUnits = { [42] = { x = 1, y = 2, distance = -1 } } } })
        local kept = J(ClosestUnitPosition(42))
        local unknown = select("#", ClosestUnitPosition(43))
        ctx.character({ location = false })
        return J(found, kept, valid, unknown, select("#", ClosestUnitPosition(42)))
    end, W.FOREVER), "returned [0.34|0.56|12|0.34|0.56|12|false|0|0]")
end)

test("Forever returns independent nearby highlight and heritage flags", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { alliedRace = true, heritageArmorUnlocked = false },
            target = { name = "Visitor", alliedRace = true, heritageArmorUnlocked = true, mouseoverHighlight = true },
            mouseover = { name = "Passerby" } })
        local valid = pcall(ctx.character, { target = { name = "Visitor", mouseoverHighlight = 1 } })
        return J(J(UnitAlliedRaceInfo("player")), J(UnitAlliedRaceInfo("target")), J(UnitAlliedRaceInfo("none")),
            UnitHasMouseoverHighlight("target"), UnitHasMouseoverHighlight("mouseover"), UnitHasMouseoverHighlight("none"), valid)
    end, W.FOREVER), "returned [true|false|true|true|false|false|true|false|false|false]")
    T.eq(ok(9, function() return J(type(UnitAlliedRaceInfo), type(UnitHasMouseoverHighlight)) end, W.ERA),
        "returned [nil|nil]")
end)

test("both clients read explicitly seeded companion catalogs by type and index", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            local baseline = GetNumCompanions("MOUNT")
            local player = { companions = { MOUNT = {
                { creatureID = 42, name = "Palomino", spellID = 43, icon = "horse", active = false },
                { creatureID = 44, name = "Pinto", spellID = 45, icon = "pinto", active = true },
            } } }
            ctx.character({ player = player })
            local counts = J(GetNumCompanions("MOUNT"), GetNumCompanions("CRITTER"))
            local first, second = J(GetCompanionInfo("MOUNT", 1)), J(GetCompanionInfo("MOUNT", 2))
            local absent = GetCompanionInfo("MOUNT", 3) == nil
            player.companions.MOUNT[2].active = "yes"
            local valid = pcall(ctx.character, { player = player })
            local kept = J(GetCompanionInfo("MOUNT", 2)) == second
            ctx.character({ player = false })
            return J(counts, first, second, absent, valid, kept, GetNumCompanions("MOUNT") == baseline)
        end, client), "returned [2|0|42|Palomino|43|horse|false|44|Pinto|45|pinto|true|true|false|true|true]")
    end
end)

W.finish()
