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
            local saved = geterrorhandler()
            local expected = sample(st, "M7")
            local helpers = replay("M7", "refresh")
            T.eq(geterrorhandler(), saved)
            if expected.securecallNil then
                -- Compare the original reader with every historical field, including invalid targets.
                seterrorhandler(function() end)
                local full = replay("M7")
                seterrorhandler(saved)
                for key, row in pairs(full) do
                    if key == "securecallNil" or key == "securecallNumber" or key == "securecallMissingName" then
                        T.eq(helpers[key], nil)
                    else
                        T.same(helpers[key], row, key)
                    end
                end
                helpers = full
            end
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
test("level 9: M7 forwards unrelated handler errors and restores the handler", function()
    W.final(function()
        local replay = readers()
        local saved, native = geterrorhandler(), securecall
        local seen = {}
        local function handler(err)
            seen[#seen + 1] = err
            error(err, 0)
        end
        local setHandler = seterrorhandler
        T.finally(function() setHandler(saved) end)
        setHandler(handler)
        H.stub(_G, "securecall", function(target, ...)
            if type(target) == "function" and select("#", ...) == 0 then
                geterrorhandler()("unrelated fault")
            end
            return native(target, ...)
        end)
        local result = replay("M7", "refresh").secureCallFunctionError
        T.same(seen, { "unrelated fault" })
        T.same(result, { ok = false, err = "unrelated fault" })
        T.eq(geterrorhandler(), handler)
    end, W.ERA)
end)
test("level 9: focused M7 respects a handler installed during the call", function()
    W.final(function()
        local saved, setHandler, native = geterrorhandler(), seterrorhandler, securecall
        T.finally(function() setHandler(saved) end)
        local function replacement() end
        H.stub(_G, "securecall", function(target, ...)
            if type(target) == "function" and select("#", ...) == 0 then
                setHandler(replacement)
                return
            end
            return native(target, ...)
        end)
        readers()("M7", "refresh")
        T.eq(geterrorhandler(), replacement)
    end, W.ERA)
end)
W.finish()
