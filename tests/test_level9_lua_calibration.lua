local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: replay " .. name .. " CTProbe Lua helpers", function()
        W.final(function(_, st)
            local replay = readers()
            T.same(replay("M6"), sample(st, "M6"), name .. " format")
            -- In a test the default handler rethrows. Use a returning handler as in the probe.
            local saved = geterrorhandler()
            seterrorhandler(function() end)
            local helpers = replay("M7")
            seterrorhandler(saved)
            local expected = sample(st, "M7")
            if name == "era" then
                -- The source file and local variable names differ in the Lua implementation.
                for _, key in ipairs({ "clampStrings", "roundString", "lerpNil" }) do
                    for _, rows in ipairs({ helpers, expected }) do
                        rows[key].err = rows[key].err:gsub("^.-:%d+: ", ""):gsub("local '[^']+'", "local")
                    end
                end
            end
            T.same(helpers, expected, name .. " helpers")
            local numbers, captured = replay("M8"), sample(st, "M8")
            for _, key in ipairs({ "abbreviate", "abbreviateLarge", "breakUp", "globals" }) do
                T.same(numbers[key], captured[key], name .. " " .. key)
            end
            -- The collector omits money and some name contexts.
            for context, rows in pairs(captured.ambiguate) do
                for key, row in pairs(rows) do
                    T.same(numbers.ambiguate[context][key], row, name .. " " .. context .. " " .. key)
                end
            end
        end, toc)
    end)
end
W.finish()
