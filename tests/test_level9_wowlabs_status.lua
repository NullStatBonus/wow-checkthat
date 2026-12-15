local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever WoWLabs queue views read explicit party status", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_WoWLabsMatchmaking
        local playlist = Enum.PartyPlaylistEntry
        local idle = api.GetPartySize() == nil and api.GetInQueueTimeStart() == nil
        ctx.state({ wowLabsParty = { partySize = 2, playlistEntryID = playlist.DuoGameMode,
            queueStartTimeMS = 42500, isPlayerReady = false, autoQueue = true,
            autoQueuePlaylistEntryID = playlist.TrioGameMode } })
        local invalid = pcall(ctx.state, { wowLabsParty = { partySize = -1 } })
        local automatic, autoPlaylist = api.GetAutoQueueOnLogout()
        return W.J(idle, invalid, api.GetPartySize(), api.GetPartyPlaylistEntry(), api.GetInQueueTimeStart(),
            api.IsPlayerReady(), automatic, autoPlaylist, api.CanEnterMatchmaking() == nil,
            C_LobbyMatchmakerInfo.GetQueueFromMainlineEnabled())
    end, W.FOREVER), "returned [true|false|2|1|42500|false|true|2|true|false]")
end)

test("Forever WoWLabs current party returns a detached roster", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_WoWLabsMatchmaking
        local members = { { playerName = "Scout#1", partyMemberGUID = "Player-1-100", isLocalPlayer = true,
            isPartyLeader = true, isReady = false, raceFilename = "Human", gender = 0 } }
        ctx.state({ wowLabsParty = { members = members } })
        members[1].playerName = "Wrong"
        local first = api.GetCurrentParty()
        local row = first and first[1] or {}
        local name = row.playerName
        row.playerName = "Changed"
        local second = api.GetCurrentParty()
        return W.J(api.GetPartySize(), name, row.partyMemberGUID, row.isLocalPlayer, row.isPartyLeader,
            row.isReady, row.raceFilename, row.gender, second and second[1].playerName)
    end, W.FOREVER), "returned [1|Scout#1|Player-1-100|true|true|false|Human|0|Scout#1]")
end)

finish()
