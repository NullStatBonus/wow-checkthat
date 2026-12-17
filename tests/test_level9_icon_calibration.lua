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
        W.final(function(ctx, st)
            local full = false
            sample(st, "C2", function(reading, build)
                -- Earlier summary-only sessions have no picker order to check.
                if not reading.GetMacroIcons.chunks and not reading.GetMacroItemIcons.chunks then return end
                local spells = decodeChunks(reading.GetMacroIcons)
                local items = decodeChunks(reading.GetMacroItemIcons)
                T.ok(spells and spells > 0 and items and items > 0, "C2 incomplete picker")
                T.eq(decodeChunks(reading.GetLooseMacroIcons), 0)
                T.eq(decodeChunks(reading.GetLooseMacroItemIcons), 0)
                local profile
                if build == "1.60.1.71346" and items == 25026 then profile = "71346-25026" end
                if build == "1.60.1.71427" then profile = "71427-25039" end
                ctx.character({ macros = { itemIconProfile = profile } })
                local actual = readers()("C2")
                T.same(actual.numIcons, reading.numIcons, name .. " GetNumMacroIcons")
                for _, picker in ipairs(pickers) do
                    T.same(actual[picker], reading[picker], name .. " " .. picker)
                end
                full = true
            end)
            T.ok(full, name .. " has no full C2 picker capture")
        end, toc)
    end)
end
test("Forever alternate item icon profiles preserve append order and leave the default intact", function()
    W.withState(9, function(ctx)
        ctx.character({ macros = { itemIconProfile = "71427-25039" } })
        local icons = { 99 }
        T.eq(GetMacroItemIcons(icons), icons)
        T.eq(#icons, 25040)
        T.eq(icons[1], 99)
        T.eq(icons[8108], 2203912)
        T.eq(icons[8109], 7957679)
        T.eq(icons[8110], 4644010)
        local provider = CreateAndInitFromMixin(IconDataProviderMixin, IconDataProviderExtraType.None, false)
        provider:SetIconTypes({ IconDataProviderIconType.Item })
        T.eq(provider:GetIconByIndex(8109), 7957679)
        provider:Release()
        ctx.character({ macros = { itemIconProfile = "71346-25026" } })
        T.eq(GetMacroItemIcons({})[4155], 5161751)
        ctx.character({ macros = {} })
        T.eq(GetMacroItemIcons({})[4155], 7949968)
        T.eq(#GetMacroItemIcons({}), 25038)
        T.raises(function() ctx.character({ macros = { itemIconProfile = "unknown" } }) end, "itemIconProfile")
    end, W.FOREVER, nil, H.uiSourceDir("forever"))
end)

test("Era rejects Forever item icon profiles", function()
    W.final(function(ctx)
        T.raises(function() ctx.character({ macros = { itemIconProfile = "71427-25039" } }) end, "itemIconProfile")
        T.eq(#GetMacroItemIcons({}), 4532)
    end, W.ERA)
end)
W.finish()
