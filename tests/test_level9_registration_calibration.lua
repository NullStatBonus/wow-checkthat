local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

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
end

W.finish()
