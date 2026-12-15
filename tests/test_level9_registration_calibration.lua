local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local earlyFile = assert(loadfile("tools/ctprobe/!CTEarly/!CTEarly.lua"))
local function startupHandler(name)
    local restore = H.snapshot()
    T.finally(restore)
    H.stubClient({ client = assert(H.clientSurface(name, ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, loggedIn = false })
    local ns = {}
    earlyFile("!CTEarly", ns)
    local reading = ns.run.fileScope.errorHandler
    restore()
    return reading
end

local function probeRegistration(result)
    local frame = CreateFrame("Frame")
    local function errorText(method, ...)
        local ok, err = pcall(method, frame, ...)
        if ok then return false end
        return err
    end
    local register = frame.RegisterEvent
    local unknown = "NOT_AN_EVENT"
    result.unknown = errorText(register, unknown)
    result.known = errorText(register, "PLAYER_LOGIN")
    result.lowerCase = errorText(register, "player_login")
    result.empty = errorText(register, "")
    result.nilName = errorText(register, nil)
    result.number = errorText(register, 5)
    local function queryResult(...)
        return { ok = select(1, ...), n = select("#", ...) - 1, v = { select(2, ...) } }
    end
    result.unknownRegistered = queryResult(pcall(frame.IsEventRegistered, frame, unknown))
    result.lowerRegistered = queryResult(pcall(frame.IsEventRegistered, frame, "player_login"))
    result.unregisterUnknown = errorText(frame.UnregisterEvent, unknown)
    result.unitEventUnknown = errorText(frame.RegisterUnitEvent, unknown, "player")
    frame:UnregisterAllEvents()
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: frame event registration matches the " .. name .. " H6 capture", function()
        local result, expected = {}, nil
        W.final(function(_, st)
            expected = sample(st, "H6")
            probeRegistration(result)
        end, toc)
        T.same(result, expected, name .. " H6 registration")
    end)
    test("level 9: error handler round trip matches " .. name .. " H10", function()
        local early = startupHandler(name)
        W.final(function(_, st)
            sample(st, "H10", function(expected)
                T.eq(expected.earlyLoaded, true, name .. " H10 early load")
                T.same(early, expected.early, name .. " H10 early handler")
                local loaded, original = pcall(geterrorhandler)
                local calls = 0
                local function mine(message) calls = calls + 1; return message end
                local function change(ok, ...)
                    if not ok then return { ok = false, err = ... } end
                    return { ok = true, n = select("#", ...), v = { ... } }
                end
                local result = { get = type(geterrorhandler), set = type(seterrorhandler),
                    now = { ok = loaded, handler = type(original) } }
                result.set1 = change(pcall(seterrorhandler, mine))
                result.sameAfterSet = geterrorhandler() == mine
                local ok, message = pcall(error, "ctprobe test")
                result.pcallError = { ok = ok, text = message, handlerCalled = calls }
                ok, message = xpcall(function() error("ctprobe test") end, geterrorhandler())
                result.xpcallError = { ok = ok, text = message, handlerCalled = calls }
                result.nonFunction = change(pcall(seterrorhandler, 5))
                result.afterNonFunction = type(geterrorhandler())
                result.restore = change(pcall(seterrorhandler, original))
                result.restored = geterrorhandler() == original
                -- The probe and the replay raise the same error at different source locations.
                for _, row in ipairs({ expected, result }) do
                    row.xpcallError.text = row.xpcallError.text:gsub("^.-:%d+: ", "")
                end
                for key, value in pairs(result) do T.same(value, expected[key], name .. " H10 " .. key) end
            end)
        end, toc)
    end)
end

W.finish()
