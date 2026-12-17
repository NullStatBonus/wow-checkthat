local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever reads explicit matchmaking eligibility without changing game rules", function()
    T.eq(W.ok(9, function(ctx)
        local party, lobby = C_WoWLabsMatchmaking, C_LobbyMatchmakerInfo
        local mode, realms = C_GameRules.GetActiveGameMode(), C_GameRules.GetCurrentEventRealmQueues()
        local function values()
            return W.J(party.CanEnterMatchmaking(), lobby.GetQueueFromMainlineEnabled(), lobby.IsInQueue())
        end
        local idle = values()
        local queue = { isQueueActive = false, playlistEntryID = Enum.PartyPlaylistEntry.DuoGameMode,
            queueState = Enum.PlunderstormQueueState.None, queueStartTime = 0, queueFromMainlineEnabled = true }
        ctx.state({ wowLabsParty = { canEnterMatchmaking = false }, lobbyQueue = queue })
        local blocked = values()
        ctx.state({ wowLabsParty = { canEnterMatchmaking = true } })
        local invalidParty = pcall(ctx.state, { wowLabsParty = { canEnterMatchmaking = "true" } })
        queue.queueFromMainlineEnabled = 1
        local invalidLobby = pcall(ctx.state, { lobbyQueue = queue })
        local eligible = values()
        ctx.state({ wowLabsParty = false, lobbyQueue = false })
        return table.concat({ idle, blocked, eligible, values(),
            W.J(invalidParty, invalidLobby, mode == C_GameRules.GetActiveGameMode(),
                realms == C_GameRules.GetCurrentEventRealmQueues()) }, ",")
    end, W.FOREVER), "returned [nil|false|false,false|true|false,true|true|false,nil|false|false,false|false|true|true]")
end)

test("Era omits the Forever eligibility APIs", function()
    T.eq(W.ok(9, function()
        return W.J(C_WoWLabsMatchmaking and C_WoWLabsMatchmaking.CanEnterMatchmaking,
            C_LobbyMatchmakerInfo and C_LobbyMatchmakerInfo.GetQueueFromMainlineEnabled)
    end, W.ERA), "returned [nil|nil]")
end)

finish()
