local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc.." records restricted attempts without applying a client action", function()
        W.final(function(ctx, st)
            local defaults = {}
            st.onDefault = function(name)
                if name == "TargetToggle" or name == "OutageDetected" or name == "ClearOutage" then
                    defaults[#defaults+1] = name
                end
            end
            TargetToggle()
            T.eq(ctx.state().restrictedRequests, nil)
            ctx.character({ target = { name = "Guard", guid = "Creature-42" } })
            local events = W.watch("PLAYER_TARGET_CHANGED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN")
            ctx.state({ restrictedRequests = {} })
            T.eq(select("#", OutageDetected()), 0)
            ctx.combat(true)
            T.eq(select("#", TargetToggle()), 0)
            ctx.combat(false)
            T.eq(select("#", ClearOutage()), 0)
            T.same(ctx.state().restrictedRequests, {
                { api = "OutageDetected", combat = false },
                { api = "TargetToggle", combat = true },
                { api = "ClearOutage", combat = false },
            })
            T.eq(UnitGUID("target"), "Creature-42")
            T.same(events, {})
            T.raises(function() ctx.state({ restrictedRequests = { "bad" } }) end, "restrictedRequests")
            T.eq(#ctx.state().restrictedRequests, 3)
            ctx.state({ restrictedRequests = {} })
            TargetToggle("private")
            OutageDetected(nil)
            ClearOutage(false)
            T.same(ctx.state().restrictedRequests, {})
            ctx.state({ restrictedRequests = false })
            TargetToggle()
            T.eq(ctx.state().restrictedRequests, nil)
            T.same(defaults, {"TargetToggle", "TargetToggle", "OutageDetected", "ClearOutage", "TargetToggle"})
        end, toc)
    end)
end
for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc.." wind menu attempts require the client binding and an explicit trace", function()
        W.final(function(ctx, st)
            local missing = 0
            st.onEmpty = function(name)
                if name == "C_Debug.ToggleWindDebugMenu" then missing = missing + 1 end
            end
            C_Debug.ToggleWindDebugMenu()
            ctx.state({ restrictedRequests = {} })
            C_Debug.ToggleWindDebugMenu(nil)
            T.same(ctx.state().restrictedRequests, {})
            ctx.combat(true)
            T.eq(select("#", C_Debug.ToggleWindDebugMenu()), 0)
            ctx.combat(false)
            if toc == W.FOREVER then
                T.same(ctx.state().restrictedRequests, {{api="C_Debug.ToggleWindDebugMenu", combat=true}})
                T.eq(missing, 2)
            else
                T.same(ctx.state().restrictedRequests, {})
                T.eq(missing, 3)
            end
        end, toc)
    end)
end

W.finish()
