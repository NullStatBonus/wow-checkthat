local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era arena inspection reads rated stats after honor data arrives", function()
    W.ok(9, function(ctx)
        ctx.character({
            target = { name = "Scout", player = true, guid = "Player-1-4" },
            pvp = { inspect = { arenaRatings = {
                [1] = { rating = 1510, seasonPlayed = 15, seasonWon = 8, weeklyPlayed = 4, weeklyWon = 2 },
                [3] = { rating = 0, seasonPlayed = 0, seasonWon = 0, weeklyPlayed = 0, weeklyWon = 0 },
            } } },
        })
        assert(GetInspectArenaData(1) == nil)
        NotifyInspect("target")
        RequestInspectHonorData()
        assert(GetInspectArenaData(1) == nil)
        ctx.advance(0)
        local rating, seasonPlayed, seasonWon, weeklyPlayed, weeklyWon = GetInspectArenaData(1)
        assert(rating == 1510 and seasonPlayed == 15 and seasonWon == 8 and weeklyPlayed == 4 and weeklyWon == 2)
        assert(GetInspectArenaData(2) == nil and GetInspectArenaData(3) == 0 and GetInspectArenaData("1") == nil)
        T.raises(function()
            ctx.character({ pvp = { inspect = { arenaRatings = { { rating = -1 } } } } })
        end, "pvp.inspect.arenaRatings.rating")
        assert(GetInspectArenaData(1) == 1510)
        ClearInspectPlayer()
        assert(GetInspectArenaData(1) == nil)
    end, W.ERA)
end)

test("Forever arena ratings follow the inspected unit", function()
    W.ok(9, function(ctx)
        ctx.character({ target = { name = "Scout", player = true, guid = "Player-1-4", arenaRatings = {
            [2] = { rating = 1600, seasonPlayed = 16, seasonWon = 9, weeklyPlayed = 3, weeklyWon = 1 },
        } } })
        assert(GetInspectArenaData(2) == nil)
        NotifyInspect("target")
        ctx.advance(0)
        T.same({ GetInspectArenaData(2) }, { 1600, 16, 9, 3, 1 })
        assert(GetInspectArenaData(1) == nil)
        ctx.character({ target = { name = "Other", player = true, guid = "Player-1-5", arenaRatings = {
            [2] = { rating = 1200, seasonPlayed = 4, seasonWon = 2, weeklyPlayed = 0, weeklyWon = 0 },
        } } })
        assert(GetInspectArenaData(2) == nil)
        NotifyInspect("target")
        ctx.advance(0)
        assert(GetInspectArenaData(2) == 1200)
        ClearInspectPlayer()
        assert(GetInspectArenaData(2) == nil)
    end, W.FOREVER)
end)

W.finish()
