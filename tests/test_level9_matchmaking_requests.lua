local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever lobby recorded requests leave the queue snapshot intact", function()
    T.eq(W.withState(9, function(ctx, st)
        local state, api = st.capi.get(), C_LobbyMatchmakerInfo
        api.AbandonQueue()
        local idle = state.lobbyQueueRequest == nil
        local proposed = Enum.PlunderstormQueueState.Proposed
        ctx.state({ lobbyQueue = { isQueueActive = true, queueState = proposed,
            playlistEntryID = Enum.PartyPlaylistEntry.SoloGameMode, queueStartTime = 12 } })
        api.RespondToQueuePop(false)
        local response = state.lobbyQueueRequest or {}
        api.AbandonQueue()
        local leave = state.lobbyQueueRequest or {}
        return W.J(idle, response.kind, response.accept, leave.kind, api.IsInQueue(),
            api.GetCurrQueueState() == proposed, api.GetQueueFromMainlineEnabled())
    end, W.FOREVER), "returned [true|respond|false|abandon|true|true|false]")
end)

test("Forever lobby entry needs an enabled idle queue and a playlist", function()
    W.ok(9, function(ctx)
        local api, lists = C_LobbyMatchmakerInfo, Enum.PartyPlaylistEntry
        local snapshot = { isQueueActive = false, playlistEntryID = lists.SoloGameMode,
            queueState = Enum.PlunderstormQueueState.None, queueStartTime = 0 }
        ctx.state({ lobbyQueue = snapshot })
        api.EnterQueue(lists.DuoGameMode)
        T.eq(ctx.state().lobbyQueueRequest, nil)
        snapshot.queueFromMainlineEnabled = true
        ctx.state({ lobbyQueue = snapshot })
        api.EnterQueue(-1)
        T.eq(ctx.state().lobbyQueueRequest, nil)
        api.EnterQueue(lists.DuoGameMode)
        T.same(ctx.state().lobbyQueueRequest, { kind = "enter", playlistEntryID = lists.DuoGameMode })
        T.eq(api.IsInQueue(), false)
        T.eq(api.GetCurrQueuePlaylistEntry(), lists.SoloGameMode)
        snapshot.isQueueActive, snapshot.queueState = true, Enum.PlunderstormQueueState.Proposed
        ctx.state({ lobbyQueue = snapshot })
        api.EnterQueue(lists.SoloGameMode)
        T.eq(ctx.state().lobbyQueueRequest.playlistEntryID, lists.DuoGameMode)
    end, W.FOREVER)
end)

test("Forever WoWLabs records party requests without handling invitations", function()
    T.eq(W.withState(9, function(ctx, st)
        local state, api = st.capi.get(), C_WoWLabsMatchmaking
        api.LeaveParty()
        local idle = state.wowLabsPartyRequest == nil
        local guid = "Player-1-101"
        ctx.state({ wowLabsParty = { invites = { { playerName = "Scout", inviterGUID = guid } },
            playerGUID = "Player-1-100", isPartyLeader = true, isPartyFull = false, isAlone = false } })
        local accepted = api.AcceptPartyInvite(guid)
        local accept = state.wowLabsPartyRequest or {}
        api.DeclinePartyInvite(guid)
        local decline = state.wowLabsPartyRequest or {}
        api.SendPartyInvite(16)
        local send = state.wowLabsPartyRequest or {}
        api.RemovePlayerFromParty(guid)
        local remove = state.wowLabsPartyRequest or {}
        api.LeaveParty()
        local leave = state.wowLabsPartyRequest or {}
        return W.J(idle, accepted == nil, accept.kind, accept.guid, decline.kind, decline.guid,
            send.kind, send.bnetIDAccount, remove.kind, remove.guid, leave.kind,
            api.GetNumPartyInvites(), api.IsPartyLeader())
    end, W.FOREVER), "returned [true|true|accept|Player-1-101|decline|Player-1-101|invite|16|remove|Player-1-101|leave|1|true]")
end)

finish()
