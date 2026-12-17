local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " U8 cast completion clears the cast before the callback", function()
        W.final(function(ctx, st)
            local read = readers()
            local frame, seen = CreateFrame("Frame"), {}
            frame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
            frame:SetScript("OnEvent", function(_, event, ...)
                local kind, data = read("U8", event, ...)
                seen[#seen + 1] = { [kind] = data }
            end)
            local success
            sample(st, "U8", function(row)
                success = row.succeeded
                local id = row.succeeded.castGUID:gsub("0", "1")
                ctx.character({ casting = { player = { name = "Test", spellID = 133, castID = id } } })
                ctx.character({ castResult = { unit = "player", outcome = "succeeded" } })
                T.same(seen, { row })
                seen = {}
            end)
            ctx.character({ spellbook = { tabs = { { spells = { 133 } } } } })
            CastSpellByID(133)
            T.eq(#seen, 1)
            T.eq(seen[1].succeeded.eventArgs, success.eventArgs)
            T.same(seen[1].succeeded.casting, success.casting)
        end, toc)
    end)
end
W.finish()
