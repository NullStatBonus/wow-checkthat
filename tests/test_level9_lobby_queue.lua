local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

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
