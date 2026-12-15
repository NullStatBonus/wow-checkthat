local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample, readers = W.calibration(), W.probeReaders("UI")

-- Replay CTProbe's own zero-argument calls. Its compact encoding distinguishes
-- no results from a single nil. Error text varies with the client and caller.
local function outcome(value)
    if type(value) == "table" and value.err then return "error" end
    return value
end

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " W23 fresh widget geometry, identity, protection and required arguments", function()
        W.final(function(ctx, st)
            local expected, observed = sample(st, "W23").types
            readers()("W23", function(result) observed = result.types end)
            ctx.advance(1)
            local checks = 0
            for kind, row in pairs(expected) do
                local actual = observed[kind].getters
                for name in ("GetLeft GetRight GetTop GetBottom GetName GetParentKey GetBoundsRect GetPointByName " ..
                        "GetScript HasScript IsObjectType GetAttribute IsEventRegistered GetInheritableForbiddenAspects " ..
                        "CanChangeProtectedState IsProtected"):gmatch("%S+") do
                    if row.getters[name] ~= nil then
                        T.same(outcome(actual[name]), outcome(row.getters[name]), kind .. "." .. name)
                        checks = checks + 1
                    end
                end
            end
            T.eq(checks, client[1] == "era" and 201 or 215)
        end, client[2])
    end)
end

W.finish()
