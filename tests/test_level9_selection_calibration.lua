local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " U6 target selection by scene", function()
        W.final(function(ctx, st)
            local read = readers()
            sample(st, "U6", function(scenes)
                for variant, row in pairs(scenes) do
                    local reaction = row.reaction.v[1]
                    -- The v19 reader labeled an attackable yellow target "hostile".
                    local expected = variant == "hostile" and reaction == 4 and "neutralAttackable" or variant
                    -- For friendly units UnitReaction reads the destination's reaction.
                    -- Older captures have no reverse reading. Keep the player default.
                    local reverse = 5
                    if row.targetReaction ~= nil then
                        reverse = row.targetReaction.v[1]
                        T.ok(variant == "friendly" and type(reverse) == "number" and reverse >= 1
                            and reverse <= 8 and reverse % 1 == 0, "invalid friendly target reaction")
                    end
                    ctx.character({ player = { reaction = reverse }, target = {
                        name = "Selection target",
                        reaction = reaction,
                        hostile = reaction <= 4,
                        dead = variant == "dead",
                        tapDenied = variant == "tapped",
                        player = row.isPlayer,
                        guid = variant == "player" and UnitGUID("player") or nil,
                    } })
                    local actual, selection = read("U6")
                    T.eq(actual, expected, variant)
                    if row.targetReaction == nil then selection.targetReaction = nil end
                    T.same(selection, row, variant)
                end
            end)
        end, toc)
    end)

    test(name .. " U7 player name and realm return shape", function()
        local character = name == "era" and { name = ("X"):rep(8) } or { name = ("X"):rep(6), realm = ("Y"):rep(11) }
        W.final(function(_, st)
            local actual = readers()("U7")
            local jsonShape = { n = actual.n, ["1"] = actual[1], ["2"] = actual[2] }
            local observed = sample(st, "U7")
            local expected = { n = observed.n, ["1"] = observed["1"], ["2"] = observed["2"] }
            -- Name lengths describe the profile. Compare the measured types and arity
            -- and check each returned length against the synthetic identity.
            for key, value in pairs({ ["1"] = character.name, ["2"] = character.realm }) do
                local field = expected[key]
                T.ok(field.type == "string" and type(field.len) == "number" and field.len > 0 and field.len % 1 == 0)
                expected[key] = { type = field.type, len = #value }
            end
            T.same(jsonShape, expected)
        end, toc, { character = character })
    end)
end

W.finish()
