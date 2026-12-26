local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

for _, client in ipairs(W.BOTH) do
    local name = client[1]
    test("level 9: " .. name .. " CTProbe H12 addon file load", function()
        local toc = assert(H.pickToc("tools/ctprobe/CTProbe", "CTProbe", name))
        W.final(function(ctx, st)
            local actual = ctx.ns.gaps.readers.H12.fn()
            sample(st, "H12", function(expected)
                for _, key in ipairs({
                    "loggedIn", "createSecureDelegate", "canaccessvalue", "issecrettable", "issecretvalue", "meta",
                }) do
                    T.same(actual[key], expected[key], name .. " H12 " .. key)
                end
                T.eq(actual.gamePad.type, expected.gamePad.type)
                T.eq(actual.gamePad.isEnabled[1], expected.gamePad.isEnabled[1])
                T.eq(actual.secrets.type, expected.secrets.type)
                for api, result in pairs(expected.secrets.calls) do
                    T.ok(actual.secrets.calls[api], api)
                    -- Invalid-argument probes check API presence only (#635).
                    if result[1] then
                        T.same(actual.secrets.calls[api], result, api)
                    end
                end
            end)
            T.eq(C_Secrets.HasSecretRestrictions(), name == "forever", "idle after login") -- always true on Forever (measured)
        end, toc)
    end)
end

W.finish()
