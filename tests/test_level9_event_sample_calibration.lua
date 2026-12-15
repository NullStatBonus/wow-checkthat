local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: replay " .. name .. " CTProbe P9 event sample", function()
        W.final(function(ctx, st)
            local expected = sample(st, "P9")
            local actual
            readers()("P9", function(result) actual = result end)
            local frame = st.frames[#st.frames]
            -- Supply the sample's power updates as input. Their occurrence rate was session-specific.
            if name == "era" then
                ctx.fire("UNIT_POWER_UPDATE", "player", "MANA")
                ctx.fire("UNIT_POWER_UPDATE", "player", "MANA")
            end
            ctx.advance(expected.seconds - 1)
            T.eq(actual, nil, "sample still open")
            ctx.advance(1)
            T.ok(actual, "sample completes after its observation window")
            T.eq(actual.seconds, expected.seconds)
            T.ok(type(actual.handlerMs) == "number" and actual.handlerMs >= 0, "handler time shape")
            local comparable, captured = {}, {}
            for event, row in pairs(expected.events) do
                captured[event] = { registered = row.registered, count = row.count }
            end
            for event, row in pairs(actual.events) do
                comparable[event] = { registered = row.registered, count = row.count }
                T.ok(type(row.registerMs) == "number" and row.registerMs >= 0, event .. " registration time shape")
                if row.registered then
                    T.eq(frame:IsEventRegistered(event), false, event .. " registration removed")
                end
            end
            T.same(comparable, captured, name .. " P9 registrations and counts")
            T.ok(actual.events.NOT_AN_EVENT.err:find("NOT_AN_EVENT", 1, true), "error names unknown event")
        end, toc)
    end)
end

W.finish()
