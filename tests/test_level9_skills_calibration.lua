local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " U12 fresh skill rows and empty currencies", function()
        W.final(function(ctx, st)
            local read = readers()
            local idle = read("U12")
            T.same(idle.skillLines.v, { 0 })
            T.same(idle.channels, { n = 1, v = { 0 }, via = "GetNumDisplayChannels" })
            T.same(idle.channelList, { n = 0 })

            sample(st, "U12", function(expected)
                local skills, expectedRows = {}, {}
                for index, row in ipairs(expected.lines) do
                    local label = "Skill fixture " .. index
                    skills[index] = { name = label, header = row.header == 1 or row.header == true }
                    -- The U12 reader omits the Forever structure's name field.
                    expectedRows[index] = { header = row.header, name = name == "era" and label or nil }
                end
                T.eq(#skills, expected.skillLines.v[1])
                -- U12 keeps only the number of returned channel entries and display rows.
                local channels = { display = {} }
                local joined = expected.channelList.n / 3
                for i = 1, joined do channels[i] = { name = "Test" .. i } end
                for i = joined + 1, expected.channels.v[1] do
                    channels.display[#channels.display + 1] = { name = "Section" .. i, header = true }
                end
                ctx.character({ skills = skills, channels = channels })
                local actual = read("U12")
                T.same(actual.skillLines, expected.skillLines)
                T.same(actual.lines, expectedRows)
                T.same(actual.currencies, expected.currencies)
                T.same(actual.channels, expected.channels)
                T.same(actual.channelList, expected.channelList)
            end)
        end, toc)
    end)
end

W.finish()
