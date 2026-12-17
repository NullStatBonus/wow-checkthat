local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({{"era",11509,W.ERA},{"forever",16001,W.FOREVER}}) do
    test(client[1].." delivers bindings at login and render once after the first update per load", function()
        local function exercise(ctx)
            local function check()
                local function count(name)
                    local n = 0
                    for _, row in ipairs(ctx.ns.received) do
                        if row.name == name then
                            assert(row.count == 0, name.." payload")
                            n = n + 1
                        end
                    end
                    return n
                end
                assert(count("BINDINGS_LOADED") == 1, "bindings at login")
                local first = CreateFrame("Frame")
                first:SetScript("OnUpdate", function(self)
                    assert(count("FIRST_FRAME_RENDERED") == 0, "early render")
                    self:SetScript("OnUpdate", nil)
                end)
                ctx.advance(0)
                assert(count("FIRST_FRAME_RENDERED") == 0, "timer drain")
                ctx.advance(.01)
                assert(count("FIRST_FRAME_RENDERED") == 1, "first render")
                ctx.advance(.1)
                assert(count("FIRST_FRAME_RENDERED") == 1, "duplicate render")
            end
            check()
            ctx.reload()
            check()
        end
        local r = W.Runner.run({toc="tests/fixtures/EventProbe/EventProbe.toc", level=9, steps={{hook="exercise"}}},
            {interface=client[2], hooks={exercise=exercise}})
        T.ok(r.ok, r.steps[#r.steps].detail)
    end)

    test(client[1].." event signatures preserve nil slots and hide secret GUID types", function()
        local function exercise(ctx)
            ctx.character({ secrets = { identity = true }, softinteract = { name="Scout", guid="Creature-1" } })
            for _, row in ipairs(ctx.ns.received) do
                if row.name == "PLAYER_SOFT_INTERACT_CHANGED" then
                    T.eq(row.types, client[1] == "forever" and "nil,secret" or "nil,string")
                    return
                end
            end
            error("missing soft interaction")
        end
        local r = W.Runner.run({toc="tests/fixtures/EventProbe/EventProbe.toc", level=9, steps={{hook="exercise"}}},
            {interface=client[2], hooks={exercise=exercise}})
        T.ok(r.ok, r.steps[#r.steps].detail)
    end)

    test(client[1].." manual render delivery consumes the pending notification", function()
        T.eq(W.ok(9, function(ctx)
            local got = W.watch("FIRST_FRAME_RENDERED")
            ctx.fire("FIRST_FRAME_RENDERED")
            ctx.advance(.1)
            return #got
        end, client[3]), "returned [1]")
    end)

    test(client[1].." first render propagates addon errors once", function()
        T.eq(W.ok(9, function(ctx)
            local f = CreateFrame("Frame")
            f:RegisterEvent("FIRST_FRAME_RENDERED")
            f:SetScript("OnEvent", function() error("render failure") end)
            local ok, err = pcall(ctx.advance, .01)
            ctx.advance(.01)
            return not ok and err:find("render failure",1,true) ~= nil
        end, client[3]), "returned [true]")
    end)
end
W.finish()
