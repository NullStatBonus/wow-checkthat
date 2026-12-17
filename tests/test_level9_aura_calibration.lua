local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " U10 first helpful aura snapshot and legacy tuple", function()
        W.final(function(ctx, st)
            local read = readers()
            sample(st, "U10", function(row)
                local expected = row.buff
                local aura = expected.auraData.v[1]
                local syntheticName = "Calibration buff"
                ctx.character({ auras = { player = { {
                    name = syntheticName, spellId = aura.spellId, icon = aura.icon, count = aura.applications,
                    dispelName = aura.dispelName, duration = aura.duration, expires = aura.expirationTime,
                    points = aura.points, instanceID = expected.auraInstanceID, canApply = aura.canApplyAura,
                    source = aura.isFromPlayerOrPlayerPet and "player" or nil,
                } } } })
                -- Snapshot replacement emits a full update. Calibrate the API reads independently of live event deltas.
                local variant, actual = read("U10", "UNIT_AURA", "player")
                T.eq(variant, "buff")
                T.eq(actual.auraData.v[1].name, syntheticName)
                actual.auraData.v[1].name = nil -- The saved snapshot omits the aura name.
                T.same(actual.auraData, expected.auraData)
                T.eq(actual.auraInstanceID, expected.auraInstanceID)

                if expected.unitAura.v then
                    local fields = {}
                    for i, value in pairs(actual.unitAura.v) do fields[tostring(i)] = value end
                    T.eq(fields["1"], syntheticName)
                    fields["1"] = expected.unitAura.v["1"]
                    actual.unitAura.v = fields
                end
                T.same(actual.unitAura, expected.unitAura)
            end)
        end, toc)
    end)
end
W.finish()
