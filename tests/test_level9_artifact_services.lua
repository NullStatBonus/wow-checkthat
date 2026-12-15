local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever archaeology reserves keystones for the selected current project", function()
    T.eq(W.ok(9, function(ctx)
        local rune = 52843
        ctx.character({ bags = { [0] = { slots = { { id = rune, count = 2 } } } } })
        ctx.state({ archaeology = { races = { { id = 12, itemID = rune, currencyAmount = 4,
            current = { name = "Current", cost = 27, sockets = 3, fragmentsPerKeystone = 12 },
            artifacts = { { name = "Complete", cost = 8, sockets = 1, fragmentsPerKeystone = 12 } },
        } } } })
        SetSelectedArtifact(1)
        local eligible = W.J(CanItemBeSocketedToArtifact(rune), CanItemBeSocketedToArtifact(2589))
        local added = W.J(SocketItemToArtifact(), SocketItemToArtifact(), SocketItemToArtifact())
        local full = W.J(W.J(GetArtifactProgress()), ItemAddedToArtifact(1), ItemAddedToArtifact(2), CanSolveArtifact())
        local removal = W.J(RemoveItemFromArtifact(), ItemAddedToArtifact(1), ItemAddedToArtifact(2), W.J(GetArtifactProgress()))
        local bagCount = C_Item.GetItemCount(rune)
        SetSelectedArtifact(1, 1)
        return W.J(eligible, added, full, removal, bagCount,
            CanItemBeSocketedToArtifact(rune), SocketItemToArtifact(), RemoveItemFromArtifact())
    end, W.FOREVER), "returned [true|false|true|true|false|4|24|27|true|true|true|true|true|false|4|12|27|2|false|false|false]")
end)

test("Forever archaeology keystone changes require socket space and a configured project", function()
    T.eq(W.ok(9, function(ctx)
        local rune = 52843
        ctx.character({ bags = { [0] = { slots = { { id = rune, count = 2 } } } } })
        local current = { name = "Current", cost = 30, sockets = 1, socketed = { true }, bonus = 12 }
        local archaeology = { races = { { id = 12, itemID = rune, currencyAmount = 5, current = current } } }
        ctx.state({ archaeology = archaeology })
        SetSelectedArtifact(1)
        local unconfigured = RemoveItemFromArtifact()
        current.fragmentsPerKeystone = 12
        ctx.state({ archaeology = archaeology })
        local full = SocketItemToArtifact()
        local removed = RemoveItemFromArtifact()
        local empty = RemoveItemFromArtifact()
        return W.J(unconfigured, full, removed, empty, W.J(GetArtifactProgress()), ItemAddedToArtifact(1))
    end, W.FOREVER), "returned [false|false|true|false|5|0|30|false]")
end)

test("Forever rejects invalid keystone slots before changing the selected project", function()
    W.ok(9, function(ctx)
        local project = { name = "Current", sockets = 4, fragmentsPerKeystone = 12 }
        local patch = { archaeology = { races = { { id = 12, itemID = 52843, current = project } } } }
        ctx.state(patch)
        SetSelectedArtifact(1)
        for _, count in ipairs({ -1, 1.5, 5 }) do
            project.sockets = count
            assert(not pcall(ctx.state, patch), "invalid socket capacity accepted")
        end
        project.sockets = 4
        for _, slots in ipairs({ { [5] = true }, { [0] = true }, { [1] = 1 } }) do
            project.socketed = slots
            assert(not pcall(ctx.state, patch), "invalid keystone accepted")
        end
        assert(not ItemAddedToArtifact(1))
    end, W.FOREVER)
end)

W.finish()
