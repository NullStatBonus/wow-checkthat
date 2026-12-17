local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

local function yards(actual, expected, label)
    T.ok(type(actual) == "number" and math.abs(actual - expected) <= 0.001,
        label .. " expected " .. expected .. ", got " .. tostring(actual))
end

local function corner(actual, expected, label)
    T.eq(actual.continent, expected.continent, label)
    T.eq(actual.returns, expected.returns, label)
    yards(actual.pos[1], expected.pos[1], label .. " x")
    yards(actual.pos[2], expected.pos[2], label .. " y")
end

test("Forever map flags distinguish Dun Morogh from Ironforge", function()
    W.withRealData()
    W.final(function()
        T.eq(C_Map.GetMapInfo(1426).flags, 2)
        T.eq(C_Map.GetMapInfo(1455).flags, 0)
    end, W.FOREVER)
end)

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " M13 player GUID length and current map", function()
        W.withRealData() -- Resolve the sampled map from the independently harvested map tree.
        W.final(function(ctx, st)
            local expected = sample(st, "M13")
            ctx.character({ location = { mapID = expected.bestMap } })
            local actual = readers()("M13")
            T.eq(actual.guidLength, expected.guidLength)
            T.eq(actual.bestMap, expected.bestMap)
            T.same(actual.bestMapNoUnit, expected.bestMapNoUnit)
            T.same(actual.bestMapNilUnit, expected.bestMapNilUnit)
            T.same(actual.bestMapInfo, expected.bestMapInfo)
        end, toc)
    end)

    local function checkCities(ids)
        W.final(function(_, st)
            local expected = sample(st, "M13")
            local actual = readers()("M13")
            for _, id in ipairs(ids) do
                local got, measured = actual.cities[id], expected.cities[id]
                T.ok(got and measured, id)
                T.eq(got.mapType, measured.mapType, id)
                T.eq(got.parent, measured.parent, id)
                corner(got.topLeft, measured.topLeft, id .. " top left")
                corner(got.bottomRight, measured.bottomRight, id .. " bottom right")
                if measured.size.missing then
                    T.same(got.size, measured.size, id)
                else
                    T.eq(got.size.n, measured.size.n, id)
                    yards(got.size.v[1], measured.size.v[1], id .. " width")
                    yards(got.size.v[2], measured.size.v[2], id .. " height")
                end
            end
        end, toc)
    end

    test(name .. " M13 built-in city map corners and world sizes", function()
        checkCities({ "1453", "1454", "1455", "1456" })
    end)

    test(name .. " M13 harvested Darnassus and Undercity corners and world sizes", function()
        W.withRealData()
        checkCities({ "1457", "1458" })
    end)
end

test("M13 level 8 keeps the former missing-unit arity and Era map flags", function()
    for _, client in ipairs(W.BOTH) do
        W.withState(8, function()
            T.eq(select("#", C_Map.GetBestMapForUnit("target")), 0)
            T.eq(select("#", C_Map.GetBestMapForUnit("notaunit")), 0)
            T.eq(C_Map.GetMapInfo(1455).flags, 0)
        end, client[2])
    end
end)
W.finish()
