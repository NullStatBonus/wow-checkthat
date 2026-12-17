local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items")

local function replayCollections(ctx, observed)
    -- I12 keeps counts only. Its fresh character shares the account collection.
    local mounts, toys, owned = {}, {}, {}
    for index = 1, observed.mounts.total.v[1] do
        mounts[index] = { mountID = index, displayed = index <= observed.mounts.displayed.v[1] }
    end
    for index = 1, observed.toys.total.v[1] do
        toys[index] = { name = "Toy " .. index }
        if index <= observed.toys.learned.v[1] then owned[index] = true end
    end
    ctx.state({ mounts = mounts, toyBox = toys })
    ctx.character({ player = { toys = owned } })
end

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " CTProbe I12 idle interactions and account collection counts", function()
        W.final(function(ctx, st)
            local read = readers()
            sample(st, "I12", function(expected)
                replayCollections(ctx, expected)
                local actual = read("I12")
                -- JSON object keys represent the sparse Lua tuple indices as strings.
                local steps = expected.scenario.steps
                local values = {}
                for key, value in pairs(steps.v) do values[tonumber(key)] = value end
                expected.scenario.steps = { n = steps.n, v = values }
                T.same(actual, expected)
            end)
        end, client[2])
    end)
end

W.finish()
