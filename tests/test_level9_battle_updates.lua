local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("battlemaster selection opens and closes the list", function(ctx)
    local events = W.watch("BATTLEFIELDS_SHOW", "BATTLEFIELDS_CLOSED")
    local pvp = { battlemasterIndex = 1, battlegrounds = {
        { id = 12, name = "Gulch", instances = { 21 } },
        { id = 13, name = "Ring", isArena = true },
    } }
    ctx.character({ pvp = pvp })
    if GetBattlefieldInstanceInfo then T.eq(GetBattlefieldInstanceInfo(1), 21) end
    ctx.character({ pvp = pvp })
    pvp.battlemasterIndex = 2
    ctx.character({ pvp = pvp })
    if IsBattlefieldArena then T.eq(IsBattlefieldArena(), true) end
    ClearBattlemaster()
    if IsBattlefieldArena then T.eq(IsBattlefieldArena(), false) end
    ctx.character({ pvp = pvp })
    ctx.character({ pvp = false })
    return table.concat(events, ",")
end, "returned [BATTLEFIELDS_SHOW|false|12,BATTLEFIELDS_SHOW|true|13,BATTLEFIELDS_SHOW|true|13,BATTLEFIELDS_CLOSED]")

W.both("only an outstanding war game challenge can time out", function(ctx)
    local seen = W.watch("BATTLEFIELD_QUEUE_TIMEOUT")
    local challenge = { challenger = "Rival", mapName = "Gulch", timeout = 3, tournamentRules = false }
    ctx.character({ pvp = { warGameInvite = challenge } })
    ctx.advance(2)
    ctx.character({ pvp = { warGameInvite = challenge } })
    T.eq(#seen, 0)
    ctx.advance(1)
    T.eq(#seen, 1)
    local snapshot = ctx.character().pvp
    ctx.character({ pvp = snapshot })
    WarGameRespond(true)
    T.eq(ctx.character().pvp.warGameResponse, nil)
    ctx.character({ pvp = { warGameInvite = challenge } })
    WarGameRespond(false)
    ctx.advance(3)
    T.eq(#seen, 1)
    ctx.character({ pvp = { warGameInvite = challenge } })
    ctx.advance(2)
    challenge.challenger = "Other"
    ctx.character({ pvp = { warGameInvite = challenge } })
    ctx.advance(1)
    T.eq(#seen, 1)
    ctx.advance(2)
    return table.concat(seen, ",")
end, "returned [BATTLEFIELD_QUEUE_TIMEOUT,BATTLEFIELD_QUEUE_TIMEOUT]")

W.both("battlefield vehicle callbacks track changes to map data", function(ctx)
    local seen = W.watch("PVP_VEHICLE_INFO_UPDATED")
    local vehicles = { [41] = { { x = .25, y = .5, isAlive = true, name = "Cart" } } }
    ctx.character({ pvp = { vehicles = vehicles } })
    T.eq(C_PvP.GetBattlefieldVehicleInfo(1, 41).x, .25)
    ctx.character({ pvp = { vehicles = vehicles } })
    vehicles[41][1].x = .75
    ctx.character({ pvp = { vehicles = vehicles } })
    T.eq(C_PvP.GetBattlefieldVehicles(41)[1].x, .75)
    ctx.character({ pvp = false })
    return table.concat(seen, ",")
end, "returned [PVP_VEHICLE_INFO_UPDATED,PVP_VEHICLE_INFO_UPDATED,PVP_VEHICLE_INFO_UPDATED]")

W.both("cemetery responses distinguish gossip and other requests", function(ctx)
    local seen = W.watch("REQUEST_CEMETERY_LIST_RESPONSE", "CEMETERY_PREFERENCE_UPDATED")
    local location = { mapID = 1411, maps = { [1411] = { graveyards = {
        { graveyardID = 40, name = "North", position = { x = .1, y = .2 }, isGraveyardSelectable = true },
    } } } }
    ctx.character({ location = location })
    location.cemeteryListFromGossip = true
    ctx.character({ location = location })
    T.eq(C_DeathInfo.GetGraveyardsForMap(1411)[1].graveyardID, 40)
    SetCemeteryPreference(40)
    location.cemeteryListFromGossip = false
    ctx.character({ location = location })
    location.cemeteryListFromGossip = nil
    ctx.character({ location = location })
    T.raises(function()
        ctx.character({ location = { cemeteryListFromGossip = "false" } })
    end, "location.cemeteryListFromGossip")
    return table.concat(seen, ",")
end, "returned [REQUEST_CEMETERY_LIST_RESPONSE|true,CEMETERY_PREFERENCE_UPDATED,REQUEST_CEMETERY_LIST_RESPONSE|false]")

W.finish()
