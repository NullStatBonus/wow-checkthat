local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " M5 Lua syntax, globals, bit operations and numeric conversions", function()
        -- Simulate a LuaJIT host built with Lua 5.2 compatibility.
        H.stub(table, "pack", table.pack or function(...) return { ... } end)
        H.stub(table, "unpack", unpack)
        W.final(function(ctx, st)
            local actual
            -- Execute the probe's fixed snippets with addon globals, never captured source.
            C_Timer.After(0, function() actual = readers()("M5") end)
            ctx.advance(0)
            sample(st, "M5", function(expected)
                T.eq(actual.version, expected.version)
                T.same(actual.types, expected.types)
                T.same(actual.bit, expected.bit)
                T.same(actual.hugeInt, expected.hugeInt)
                for key, row in pairs(expected.snippets) do
                    local got = assert(actual.snippets[key], key)
                    if row.compile then
                        T.ok(type(got.compile) == "string" and not got.run, key .. " must fail compilation")
                    elseif key == "powNeg" then
                        local n = got.run.v[1]
                        T.ok(n ~= n and row.run.v[1].err == "number", key)
                    elseif key == "tostringNan" then
                        T.ok(got.run.v[1]:lower():find("nan") and row.run.v[1]:lower():find("nan"), key)
                    elseif key == "lenHole" then
                        -- The length of a sparse array has multiple valid boundaries.
                        T.ok(got.run.v[1] == 1 or got.run.v[1] == row.run.v[1], key)
                    else
                        T.same(got, row, key)
                    end
                end
            end)
        end, toc)
    end)
end
W.finish()
