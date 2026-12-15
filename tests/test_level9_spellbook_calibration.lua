local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " S2 measured spellbook layout and first slot", function()
        W.final(function(ctx, st)
            sample(st, "S2", function(expected)
                local era = name == "era"
                local first = era and expected.item1Old.v[2] or expected.item1.v[1].spellID
                local icon = not era and expected.item1.v[1].iconID or nil
                local tabs = {}
                for i, observation in ipairs(expected.tabs) do
                    local row = observation.v
                    local tab = { name = era and row[1] or (i == 1 and "General" or nil), spells = {} }
                    local count = era and row[4] or row[1].numSpellBookItems
                    if i ~= 1 then tab.texture = era and row[2] or row[1].iconID end
                    for slot = 1, count do
                        -- Only the first spell was captured. Filler IDs preserve the measured indices.
                        tab.spells[slot] = { id = 900000 + i * 100 + slot }
                    end
                    tabs[i] = tab
                end
                tabs[1].spells[1] = { id = first, name = "Attack", icon = icon }
                ctx.character({
                    player = { class = ({ [1] = "WARRIOR", [3] = "HUNTER", [5] = "PRIEST", [8] = "MAGE" })[expected.classID] },
                    spellbook = { tabs = tabs },
                })

                local actual = readers()("S2")
                if not era then
                    local spellName, subName = C_SpellBook.GetSpellBookItemName(1, Enum.SpellBookSpellBank.Player)
                    T.eq(spellName, "Attack")
                    T.eq(subName, "")
                    -- These names and internal indices were absent from the saved reading.
                    actual.item1.v[1].name = nil
                    actual.item1.v[1].skillLineIndex = nil
                    for _, tab in ipairs(actual.tabs) do tab.v[1].name = nil end
                    T.eq(actual.name1.err and actual.name1.err:find("not a numerical value", 1, true) ~= nil, true)
                    T.eq(expected.name1.err:find("not a numerical value", 1, true) ~= nil, true)
                    actual.name1.err = expected.name1.err
                end
                T.same(actual, expected)
            end)
        end, toc)
    end)
end

W.finish()
