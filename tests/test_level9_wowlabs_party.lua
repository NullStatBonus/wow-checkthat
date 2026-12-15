local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever WoWLabs party invites use the FriendsFrame zero-based index", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_WoWLabsMatchmaking
        local before = api.GetNumPartyInvites()
        local invites = { { playerName = "Scout", inviterGUID = "Player-1-101" },
            { playerName = "Guide", inviterGUID = "Player-1-102" } }
        ctx.state({ wowLabsParty = { invites = invites } })
        invites[1].playerName = "Changed"
        local first, guid = api.GetPartyInviteByIndex(0)
        local second = api.GetPartyInviteByIndex(1)
        local count = api.GetNumPartyInvites()
        local outside = api.GetPartyInviteByIndex(2)
        local invalid = pcall(ctx.state, { wowLabsParty = { invites = { { playerName = "Missing GUID" } } } })
        local unchanged = api.GetPartyInviteByIndex(0)
        ctx.state({ wowLabsParty = false })
        return W.J(before, count, first, guid, second, outside, invalid, unchanged, api.GetNumPartyInvites() == nil)
    end, W.FOREVER), "returned [nil|2|Scout|Player-1-101|Guide|nil|false|Scout|true]")
end)

test("Forever WoWLabs party predicates use an explicit local party", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_WoWLabsMatchmaking
        ctx.state({ wowLabsParty = { playerGUID = "Player-1-100", isPartyFull = true,
            isPartyLeader = true, isAlone = false } })
        return W.J(api.IsPlayer("Player-1-100"), api.IsPlayer("Player-1-101"),
            api.IsPartyFull(), api.IsPartyLeader(), api.IsAloneInWoWLabsParty(), api.GetNumPartyInvites())
    end, W.FOREVER), "returned [true|false|true|true|false|0]")
end)

finish()
