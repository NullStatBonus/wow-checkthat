local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("System")
local ns = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)

local pickers = { "GetMacroIcons", "GetMacroItemIcons", "GetLooseMacroIcons", "GetLooseMacroItemIcons" }
local function decodeChunks(row)
    if not row or type(row.chunks) ~= "table" then return end
    local count = 0
    for i, chunk in ipairs(row.chunks) do
        if type(chunk) == "string" then
            chunk = assert(ns.Json.Decode(chunk))
            row.chunks[i] = chunk
        end
        count = count + #chunk
    end
    if count == row.returned and count == row.filled then return count end
end

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: replay " .. name .. " CTProbe C2 full macro icon picker", function()
        W.final(function(_, st)
            local expected, largest = nil, 0
            -- C2 includes summary-only captures and character-specific item counts.
            sample(st, "C2", function(reading)
                local spells = decodeChunks(reading[pickers[1]])
                local items = decodeChunks(reading[pickers[2]])
                local looseSpells = decodeChunks(reading[pickers[3]])
                local looseItems = decodeChunks(reading[pickers[4]])
                if spells and items and spells > 0 and items > 0 and looseSpells and looseItems
                    and spells + items > largest then
                    expected, largest = reading, spells + items
                end
            end)
            T.ok(expected, name .. " has no full C2 picker capture")
            local actual = readers()("C2")
            T.same(actual.numIcons, expected.numIcons, name .. " GetNumMacroIcons")
            for _, picker in ipairs(pickers) do
                T.same(actual[picker], expected[picker], name .. " " .. picker)
            end
        end, toc)
    end)
end
W.finish()
