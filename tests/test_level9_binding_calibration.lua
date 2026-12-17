local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")

local function returns(...)
    return { n = select("#", ...), v = { ... } }
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " C5 enumerates recorded binding profiles and resolves their keys", function()
        W.final(function(ctx, st)
            local read = readers()
            sample(st, "C5", function(row)
                local list = {}
                for i, b in ipairs(row.rows) do
                    list[i] = { command = b[1], category = b[2], key1 = b[3], key2 = b[4] }
                end
                ctx.character({ bindings = { list = list } })
                local actual
                read("C5", function(result) actual = result end)
                for _ = 1, math.ceil(#list / 100) do
                    if actual then break end
                    ctx.advance(0)
                end
                T.same(actual, row)
                for _, b in ipairs(row.rows) do
                    for i = 3, #b do
                        T.eq(GetBindingAction(b[i]), b[1], b[i])
                        T.eq(GetBindingFromClick(b[i]), b[1], b[i])
                        T.eq(C_KeyBindings.GetBindingByKey(b[i], 0), b[1], b[i])
                    end
                end
            end)
        end, toc)
    end)
    test("level 9 C6 " .. client[1] .. ": binding text and return count match the capture", function()
        W.final(function(_, st)
            local observed = sample(st, "C6")
            T.ok(next(observed), "C6 must contain binding text cases")
            local actual = {}
            for label in pairs(observed) do
                local key = label == "(empty)" and "" or label
                actual[label] = {
                    plain = returns(GetBindingText(key)),
                    prefix = returns(GetBindingText(key, "KEY_")),
                    abbreviated = returns(GetBindingText(key, "KEY_", true)),
                }
            end
            T.same(actual, observed)
        end, client[2])
    end)
end

W.finish()
