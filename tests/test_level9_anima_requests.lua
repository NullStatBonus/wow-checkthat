local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever Anima Diversion traces selection attempts for fixture nodes", function()
    W.ok(9, function(ctx)
        local a = C_AnimaDiversion
        local available = Enum.AnimaDiversionNodeState.Available
        local function fixture(traceSelection)
            ctx.character({ traits = { covenantSanctum = { animaDiversion = {
                traceSelection = traceSelection, reinforceProgress = 7,
                nodes = { { talentID = 6, normalizedPosition = { x = .3, y = .6 }, state = available } },
            } } } })
        end
        fixture(false)
        a.SelectAnimaNode(6, true)
        T.eq(ctx.state().animaSelectionRequest, nil)
        fixture(true)
        a.SelectAnimaNode(6, true)
        T.same(ctx.state().animaSelectionRequest, { talentID = 6, temporary = true })
        a.SelectAnimaNode(6, false)
        a.SelectAnimaNode(7, true)
        a.SelectAnimaNode(6, 1)
        T.same(ctx.state().animaSelectionRequest, { talentID = 6, temporary = false })
        T.eq(a.GetReinforceProgress(), 7)
        T.eq(a.GetAnimaDiversionNodes()[1].state, available)
    end, W.FOREVER)
end)

W.finish()
