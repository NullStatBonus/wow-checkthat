-- What a level 9 run starts with and what it leaves behind.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test(client .. " starts clean, and a replaced game table still fails assertClean (#866)", function()
        W.withState(9, function(ctx)
            ctx.assertClean()
            _G.ITEM_QUALITY_COLORS = {}
            T.raises(ctx.assertClean, "tainted global ITEM_QUALITY_COLORS")
        end, client)
    end)

    test(client .. " keeps an addon's replacement tainted when the client refreshes its colors", function()
        W.withState(9, function(ctx)
            _G.WORLD_QUEST_QUALITY_COLORS = {}
            ctx.fire("VARIABLES_LOADED")
            T.raises(ctx.assertClean, "tainted global WORLD_QUEST_QUALITY_COLORS")
        end, client)
    end)

    test(client .. " taints a table that a listener of the login color refresh replaces", function()
        W.withState(9, function(ctx)
            EventRegistry:RegisterCallback("OnColorDataUpdated", function() _G.ITEM_QUALITY_COLORS = {} end, {})
            ctx.fire("VARIABLES_LOADED")
            if client == W.ERA then EventRegistry:TriggerEvent("OnColorDataUpdated") end -- Era has no refresh at login
            T.raises(ctx.assertClean, "tainted global ITEM_QUALITY_COLORS")
        end, client)
    end)

    if client == W.FOREVER then
        test(client .. " taints a table that a hook on the login color refresh replaces", function()
            W.withState(9, function(ctx)
                hooksecurefunc(ColorManager, "UpdateColorsForFollowerQuality", function() _G.FOLLOWER_QUALITY_COLORS = {} end)
                ctx.fire("VARIABLES_LOADED")
                T.raises(ctx.assertClean, "tainted global FOLLOWER_QUALITY_COLORS")
            end, client)
        end)
    end

    test(client .. " releases a finished run's client from memory", function()
        H.stub(package.loaded, "checkthat.harvestCache", {})
        H.stub(package.loaded, "checkthat.lazyHas", setmetatable({}, { __mode = "k" }))
        local seen = setmetatable({}, { __mode = "k" })
        local function run()
            local r = W.Runner.run({ toc = client, level = 9, steps = { { hook = "keep" } } },
                { hooks = { keep = function()
                    seen[CreateFrame("Frame")] = true
                    C_Item.GetItemInfo(6948) -- builds a recording that outlives the run
                end } })
            T.eq(r.ok, true, r.steps[1] and r.steps[1].detail)
        end
        run(); run(); run()
        collectgarbage("collect"); collectgarbage("collect")
        local kept = 0
        for _ in pairs(seen) do kept = kept + 1 end
        T.eq(kept, 0, "frames of finished runs still in memory")
    end)
end

W.finish()
