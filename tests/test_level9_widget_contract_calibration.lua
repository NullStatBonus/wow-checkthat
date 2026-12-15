local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample, readers = W.calibration(), W.probeReaders("UI")

-- Replay CTProbe's own zero-argument calls. Its compact encoding distinguishes
-- no results from a single nil. Error text varies with the client and caller.
local function raised(value)
    return type(value) == "table" and type(value.err) == "string" and value.err ~= ""
end
local function outcome(value)
    if raised(value) then return { raised = true } end
    return value
end

-- #899: these transitions still differ. Never count them as verified.
local pending = {
    FontString = { SetText = true }, EditBox = { SetCursorPosition = true },
}

-- Native dimensions and alpha use single precision. Keep tuple shape and nil markers exact.
local function compare(actual, expected, path)
    actual, expected = outcome(actual), outcome(expected)
    if type(expected) == "number" and type(actual) == "number" then
        T.ok(math.abs(actual - expected) <= math.abs(expected) * 2^-23, path)
    elseif type(expected) == "table" and type(actual) == "table" then
        for k, v in pairs(expected) do compare(actual[k], v, path .. "." .. k) end
        for k in pairs(actual) do T.ok(expected[k] ~= nil, path .. "." .. k) end
    else
        T.same(actual, expected, path)
    end
end

local focused = {}
for name in ("GetLeft GetRight GetTop GetBottom GetName GetParentKey GetBoundsRect GetPointByName " ..
        "GetScript HasScript IsObjectType GetAttribute IsEventRegistered GetInheritableForbiddenAspects " ..
        "CanChangeProtectedState IsProtected"):gmatch("%S+") do
    focused[name] = true
end

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " W23 widget getters and recorded setter transitions", function()
        W.final(function(ctx, st)
            local expected, observed = sample(st, "W23").types
            readers()("W23", function(result) observed = result.types end)
            ctx.advance(1)
            local checks, verified, recorded = 0, 0, 0
            for kind, row in pairs(expected) do
                local actual = observed[kind].getters
                for name, reading in pairs(row.setters or {}) do
                    recorded = recorded + 1
                    local path = kind .. "." .. name
                    local got = assert(observed[kind].setters[name], path)
                    T.ok(reading.before ~= nil and reading.after ~= nil, path)
                    T.ok(reading.err == false or type(reading.err) == "string" and reading.err ~= "", path)
                    if not (pending[kind] and pending[kind][name]) then
                        compare(got.before, reading.before, path .. ".before")
                        if reading.err then
                            T.ok(type(got.err) == "string" and got.err ~= "", path .. ".err")
                        else
                            T.eq(got.err, false, path .. ".err")
                        end
                        compare(got.after, reading.after, path .. ".after")
                        verified = verified + 1
                    end
                end
                for name, value in pairs(row.getters) do
                    if focused[name] or name == "GetWindow" or type(value) == "boolean"
                            or type(actual[name]) == "boolean" or raised(value) or raised(actual[name]) then
                        T.same(outcome(actual[name]), outcome(value), kind .. "." .. name)
                        checks = checks + 1
                    end
                end
            end
            -- Focused captures deliberately contain getters only.
            if recorded > 0 or expected.Frame.methodCount then
                T.eq(recorded, 266)
                T.eq(verified, 264)
                T.eq(checks, client[1] == "era" and 843 or 940)
            else
                T.eq(checks, client[1] == "era" and 201 or 215)
            end
        end, client[2])
    end)
end

W.finish()
