local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era reads queue membership without exposing playlist controls", function()
    W.ok(9, function(ctx)
        local api = C_LobbyMatchmakerInfo
        T.eq(api.IsInQueue(), false)
        local snapshot = { isQueueActive = true }
        ctx.state({ lobbyQueue = snapshot })
        snapshot.isQueueActive = false
        T.eq(api.IsInQueue(), true)
        T.eq(pcall(ctx.state, { lobbyQueue = { isQueueActive = "yes" } }), false)
        T.eq(api.IsInQueue(), true)
        T.eq(api.GetCurrQueuePlaylistEntry, nil)
        T.eq(api.EnterQueue, nil)
        ctx.state({ lobbyQueue = false })
        T.eq(api.IsInQueue(), false)
    end, W.ERA)
end)

test("Forever lobby queue reads only the supplied queue snapshot", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_LobbyMatchmakerInfo
        local function values()
            return W.J(api.IsInQueue(), api.GetCurrQueuePlaylistEntry(), api.GetCurrQueueState(),
                api.GetQueueStartTime(), api.GetQueueFromMainlineEnabled())
        end
        local idle = values()
        local fixture = { isQueueActive = true, playlistEntryID = Enum.PartyPlaylistEntry.DuoGameMode,
            queueState = Enum.PlunderstormQueueState.Proposed, queueStartTime = 12.5 }
        ctx.state({ lobbyQueue = fixture })
        fixture.playlistEntryID = 99
        local invalid = pcall(ctx.state, { lobbyQueue = fixture })
        local active = values()
        ctx.state({ lobbyQueue = false })
        return table.concat({ idle, active, tostring(invalid), values() }, ",")
    end, W.FOREVER), "returned [false|nil|nil|0|false,true|1|2|12.5|false,false,false|nil|nil|0|false]")
end)

finish()
