local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " S8 specialization and talent group reads", function()
        W.final(function(_, st)
            local actual = readers()("S8")
            if actual.numSpecGroups.err then
                actual.numSpecGroups.err = actual.numSpecGroups.err:gsub("^.-:%d+: ", "")
            end
            T.same(actual, sample(st, "S8"))
        end, toc)
    end)

    test(name .. " S11 learned and unknown spellbook slots", function()
        W.final(function(ctx, st)
            ctx.character({ spellbook = { tabs = { { spells = { 6603 } } } } })
            local actual = readers()("S11")
            sample(st, "S11", function(expected) T.same(actual, expected) end)
        end, toc)
    end)
end

W.finish()
