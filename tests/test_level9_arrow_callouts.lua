local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test("arrow acknowledgement records only supplied IDs on " .. toc, function()
        T.eq(W.final(function(ctx, st)
            local path = "C_ArrowCalloutManager.AcknowledgeCallout"
            local missing, chosen = 0, 0
            st.onEmpty = function(name) if name == path then missing = missing + 1 end end
            st.onChosen = function(name) if name == path then chosen = chosen + 1 end end
            local ack = C_ArrowCalloutManager.AcknowledgeCallout
            ack(42)
            local ids = { [42] = true, [19] = true }
            ctx.state({ arrowCallouts = ids })
            ids[20] = true
            ack(20)
            ack(42, nil)
            ack("42")
            local n = select("#", ack(42))
            ack(19)
            ack(42)
            for _, bad in ipairs({ true, { [1] = false }, { [-1] = true }, { requests = {} } }) do
                T.raises(function() ctx.state({ arrowCallouts = bad }) end, "arrowCallouts")
            end
            T.same(ctx.state().arrowCallouts.requests, { 42, 19, 42 })
            ctx.state({ arrowCallouts = false })
            ack(19)
            return W.J(n, missing, chosen, ctx.state().arrowCallouts == nil, C_GameRules.IsPlunderstorm())
        end, toc), "returned [0|5|3|true|false]")
    end)
end

W.finish()
