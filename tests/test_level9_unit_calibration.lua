local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " U1 player attributes with buffs", function()
        W.final(function(ctx, st)
            local read = readers()
            sample(st, "U1", function(row)
                local attributes = {}
                for i, stat in ipairs(row.stats) do
                    local v = stat.v
                    attributes[i] = v[1] == v[2] and v[3] == 0 and v[4] == 0 and v[1] or v
                end
                ctx.character({ player = { level = row.level }, stats = { attributes = attributes } })
                T.same(read("U1"), row)
            end)
        end, toc)
    end)
    test(name .. " U2 player defense", function()
        W.final(function(ctx, st)
            local read = readers()
            sample(st, "U2", function(row)
                ctx.character({ player = { level = row.level } })
                T.same(read("U2"), row)
            end)
        end, toc)
    end)
    test(name .. " level two XP threshold is shared with quest payout", function()
        W.final(function(ctx)
            ctx.character({ player = { level = 2, xp = 890 },
                questgiver = { active = { { id = 41, title = "Level", rewardXP = 25 } } } })
            T.eq(UnitXPMax("player"), name == "forever" and 900 or 2000)
            SelectActiveQuest(1)
            GetQuestReward()
            T.eq(UnitLevel("player"), name == "forever" and 3 or 2)
            T.eq(UnitXP("player"), name == "forever" and 15 or 915)
            ctx.character({ player = { level = 2, xpMax = 1200 } })
            T.eq(UnitXPMax("player"), 1200)
        end, toc)
    end)
    test(name .. " U3 experience and rest", function()
        W.final(function(ctx, st)
            local row = sample(st, "U3")
            local xp, xpMax = row.xp.v[1], row.xpMax.v[1]
            T.ok(type(xp) == "number" and type(xpMax) == "number" and xp >= 0 and xp <= xpMax)
            local player = { level = row.level, xp = xp }
            ctx.character({ player = player, rest = { exhaustion = row.exhaustion.v[1] } })
            T.same(readers()("U3"), row)
        end, toc)
    end)
    test(name .. " U4 player health and power", function()
        W.final(function(ctx, st)
            local read = readers()
            sample(st, "U4", function(row)
                local restricted = name == "forever"
                local player = { level = row.level, maxHealth = row.healthMax.v[1], maxPower = row.powerMax.v[1],
                    powerType = row.powerType.v[1] }
                if not restricted then player.health, player.power = row.health.v[1], row.power.v[1] end
                ctx.character({ player = player, secrets = { health = restricted, power = restricted } })
                local got = read("U4")
                if restricted then
                    for _, key in ipairs({ "health", "power" }) do
                        T.ok(issecretvalue(got[key].v[1]))
                        got[key].v[1] = { secret = true }
                    end
                end
                T.same(got, row)
            end)
        end, toc)
    end)
    test(name .. " U11 idle difficulty and instance info", function()
        W.final(function(_, st)
            local actual = readers()("U11")
            local fields = {}
            for i, v in pairs(actual.instanceInfo.v) do fields[tostring(i)] = v end
            actual.instanceInfo.v = fields
            T.same(actual, sample(st, "U11"))
        end, toc)
    end)
    test(name .. " U13 level caps", function()
        W.final(function(_, st)
            local expected = sample(st, "U13")
            local caps = readers()("U13")
            if caps.levelTable[0] then caps.levelTable["0"], caps.levelTable[0] = caps.levelTable[0], nil end
            T.same(caps, expected)
        end, toc)
    end)
    test(name .. " U14 solo loot", function()
        W.final(function(_, st)
            local expected = sample(st, "U14")
            T.same(readers()("U14"), expected)
        end, toc)
    end)
    test(name .. " explicit and estimated attributes stay distinct", function()
        W.final(function(ctx, st)
            local chosen = {}
            st.onChosen = function(path) chosen[#chosen + 1] = path end
            ctx.character({ player = { level = 12 }, stats = { attributes = { { 25, 30, 6, -1 } } } })
            T.same({ UnitStat("player", 1) }, { 25, 30, 6, -1 })
            T.eq(UnitStat("player", 2), 31)
            T.eq(UnitXPMax("player"), 12000)
            ctx.character({ player = { level = 10 } })
            T.eq(UnitXPMax("player"), 7600)
            T.same(chosen, { "UnitStat", "UnitXPMax" })
            if name == "era" then
                ctx.character({ stats = { defense = 57 } })
                T.same({ UnitDefense("player") }, { 57, 0 })
            end
            ctx.character({ instance = { hasWorldTier = true } })
            T.eq(select(11, GetInstanceInfo()), true)
        end, toc)
    end)
end
test("invalid stat tuples and instance flags are rejected", function()
    for _, row in ipairs({ { 1, 2 }, { 1, 2, 0, "0" }, { 1, 2, 0, 0, 5 }, { 1, math.huge, 0, 0 } }) do
        W.charError({ stats = { attributes = { row } } }, "stats.attributes")
    end
    W.charError({ instance = { hasWorldTier = 1 } }, "instance.hasWorldTier")
end)
W.finish()
