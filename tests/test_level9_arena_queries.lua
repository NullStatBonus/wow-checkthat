local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local J = W.J

W.both("battlefield map icon scale follows an explicit fixture", function(ctx)
    ctx.character({ pvp = { mapIconScale = 1.25 } })
    T.raises(function() ctx.character({ pvp = { mapIconScale = math.huge } }) end, "pvp.mapIconScale")
    return GetBattlefieldMapIconScale()
end, "returned [1.25]")

W.both("arena cooldown events report changed timers and restrict unit events to spectators", function(ctx)
    local pvp = {
        arena = { { crowdControl = { spellID = 1, startTime = 1000, duration = 2000 } } },
    }
    local global = W.watch("ARENA_COOLDOWNS_UPDATE")
    local unit = W.watch("UNIT_ARENA_COOLDOWNS_UPDATE")
    ctx.character({ pvp = pvp })
    T.eq(#global, 1)
    T.eq(#unit, 0)
    pvp.spectator = true
    pvp.arena[1].crowdControl.spellID = 2
    ctx.character({ pvp = pvp })
    T.eq(#global, 1)
    pvp.arena[1].crowdControl.startTime = 3000
    pvp.arena[2] = { crowdControl = { spellID = 3, startTime = 1000, duration = 2000 } }
    ctx.character({ pvp = pvp })
    ctx.character({ pvp = pvp })
    pvp.arena[2] = nil
    ctx.character({ pvp = pvp })
    T.raises(function() ctx.character({ pvp = { spectator = 1 } }) end, "pvp.spectator")
    return J(#global, global[1], #unit, unit[1], unit[2], unit[3])
end, "returned [3|ARENA_COOLDOWNS_UPDATE|3|UNIT_ARENA_COOLDOWNS_UPDATE|arena1|UNIT_ARENA_COOLDOWNS_UPDATE|arena2|UNIT_ARENA_COOLDOWNS_UPDATE|arena2]")

test("Forever PvP ready popup reports show refresh and both hide payloads", function()
    T.eq(W.ok(9, function(ctx)
        local events = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("PVP_ROLE_POPUP_SHOW")
        frame:RegisterEvent("PVP_ROLE_POPUP_HIDE")
        frame:SetScript("OnEvent", function(_, event, info)
            events[#events + 1] = J(event, info and info.numPlayersAccepted, info and info.roles[1].role)
            if info then info.roles[1].role = "modified" end
        end)
        local ready = {
            shown = true,
            info = {
                roles = { { role = "HEALER", totalRole = 1, totalAccepted = 0, totalDeclined = 0 } },
                numPlayersAccepted = 0, numPlayersDeclined = 0, totalNumPlayers = 1,
            },
        }
        T.raises(function() ctx.character({ pvp = { readyCheck = { shown = true } } }) end, "pvp.readyCheck")
        ready.info.roles[3] = ready.info.roles[1]
        T.raises(function() ctx.character({ pvp = { readyCheck = ready } }) end, "pvp.readyCheck")
        ready.info.roles[3] = nil
        ctx.character({ pvp = { readyCheck = ready } })
        ctx.character({ pvp = { readyCheck = ready } })
        ready.info.numPlayersAccepted = 1
        ready.info.roles[1].totalAccepted = 1
        ctx.character({ pvp = { readyCheck = ready } })
        ready.shown = false
        ctx.character({ pvp = { readyCheck = ready } })
        ready.shown = true
        ctx.character({ pvp = { readyCheck = ready } })
        ctx.character({ pvp = false })
        return table.concat(events, ",")
    end, W.FOREVER), "returned [PVP_ROLE_POPUP_SHOW|0|HEALER,PVP_ROLE_POPUP_SHOW|1|HEALER,PVP_ROLE_POPUP_HIDE|1|HEALER,PVP_ROLE_POPUP_SHOW|1|HEALER,PVP_ROLE_POPUP_HIDE|nil|nil]")
end)

W.finish()
