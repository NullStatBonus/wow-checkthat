local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

local function byName(rows)
    local out = {}
    for _, row in ipairs(rows) do
        local key = row.command
        T.ok(not out[key], key)
        out[key] = { row.commandType, row.category, row.help or "" }
    end
    return out
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " C1 console command metadata", function()
        W.final(function(_, st)
            local actual = readers()("C1")
            local full = false
            sample(st, "C1", function(row)
                T.eq(actual.n, row.n)
                T.same(actual.categories, row.categories)
                T.same(actual.types, row.types)
                if row.rows then
                    full = true
                    T.same(byName(actual.rows), byName(row.rows))
                end
            end)
            T.ok(full)
        end, toc)
    end)
    test(name .. " C3 CVar flags and defaults", function()
        W.final(function(ctx, st)
            local expected = sample(st, "C3")
            local actual
            readers()("C3", function(result) actual = result end)
            for _ = 1, math.ceil(expected.n / 100) do
                if actual then break end
                ctx.advance(0)
            end
            T.ok(actual)
            T.same(actual, expected)
        end, toc)
    end)
    test(name .. " C4 empty flags and non-bitfield results", function()
        W.final(function(_, st)
            local row = sample(st, "C4")
            -- Only the length and six queried bits were recorded.
            SetCVar("closedInfoFrames", row.valueLength > 0 and string.char(2) .. string.rep("@", row.valueLength - 1) or "")
            T.same(readers()("C4"), row)
        end, toc)
    end)
end
W.finish()
