local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " I13 gossip at GOSSIP_SHOW", function()
        W.final(function(ctx, st)
            local read = readers()
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("GOSSIP_SHOW")
            local actual
            frame:SetScript("OnEvent", function()
                T.eq(actual, nil, "one GOSSIP_SHOW per fixture")
                local variant, value = read("I13", "GOSSIP_SHOW")
                actual = { variant = variant, value = value }
            end)
            local seen = {}
            sample(st, "I13", function(session)
                for variant, observation in pairs(session) do
                    local gossip = { text = string.rep("x", observation.textLength), options = {}, availableQuests = {}, activeQuests = {} }
                    for i = 1, observation.options.count do
                        local row = observation.options.rows[i]
                        gossip.options[i] = { gossipOptionID = i, orderIndex = row and row.orderIndex, icon = row and row.icon, name = "Option " .. i }
                    end
                    for i = 1, observation.available.count do
                        gossip.availableQuests[i] = { questID = i, title = "Quest " .. i }
                    end
                    for i = 1, observation.active.count do
                        gossip.activeQuests[i] = { questID = observation.available.count + i, title = "Active " .. i }
                    end
                    actual = nil
                    ctx.character({ gossip = gossip })
                    ctx.advance(0)
                    T.ok(actual, "GOSSIP_SHOW")
                    T.eq(actual.variant, variant)
                    -- The stored rows omit option names. Substitute synthetic IDs on
                    -- both sides, and compare the measured fields without the name.
                    local expected = {}
                    for key, value in pairs(observation) do expected[key] = value end
                    expected.options = { count = observation.options.count, rows = {} }
                    for i, row in ipairs(observation.options.rows) do
                        local expectedRow = {}
                        for key, value in pairs(row) do expectedRow[key] = value end
                        expectedRow.gossipOptionID = i
                        expected.options.rows[i] = expectedRow
                        actual.value.options.rows[i].name = nil
                    end
                    T.same(actual.value, expected, name .. " I13 " .. variant)
                    seen[variant] = true
                end
            end)
            T.ok(seen.options)
            if name == "forever" then T.ok(seen.empty and seen.quests) end
        end, toc)
    end)
end
W.finish()
