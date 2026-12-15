local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era proposal snapshots report an explicit outcome without enabling a queue", function()
    W.ok(9, function(ctx)
        T.eq(C_LFGInfo.IsLFDEnabled(), false)
        T.eq(C_LFGInfo.IsLFREnabled(), false)
        local seen = W.watch("LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_PROPOSAL_DONE",
            "LFG_UPDATE_RANDOM_INFO", "LFG_UPDATE")
        local offer = { dungeons = { [11] = {} }, proposal = { id = 11, category = 1 } }
        for _, outcome in ipairs({ "failed", "succeeded" }) do
            ctx.character({ lfg = offer })
            T.raises(function()
                ctx.character({ lfg = { proposalResult = "other" } })
            end, "lfg.proposalResult")
            T.eq(GetLFGProposal(), true)
            ctx.character({ lfg = { proposalResult = outcome } })
            T.eq(GetLFGProposal(), false)
            ctx.character({ lfg = { proposalResult = outcome } })
        end
        ctx.character({ lfg = offer })
        ctx.character({ lfg = false })
        T.same(seen, { "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_PROPOSAL_DONE" })
        T.eq(C_LFGInfo.IsLFDEnabled(), false)
    end, W.ERA)
end)

W.finish()
