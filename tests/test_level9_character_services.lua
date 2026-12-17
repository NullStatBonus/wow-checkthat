local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function character(client)
    T.finally(H.snapshot())
    return H.stubClient({
        client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true, level8 = true, level9 = true,
    }).character
end

test("Forever corruption queries read independent stats and return fresh effect rows", function()
    local actor = character("forever")
    T.eq(GetCorruption(), 0)
    T.eq(GetCorruptionResistance(), 0)
    T.same(GetNegativeCorruptionEffectInfo(), {})
    local effects = {
        { name = "Second effect", description = "Second description", minCorruption = 40 },
        { name = "First effect", description = "First description", minCorruption = 10 },
    }
    actor.set({ stats = { corruption = 35, corruptionResistance = 12, corruptionEffects = effects } })
    T.eq(GetCorruption(), 35)
    T.eq(GetCorruptionResistance(), 12)
    T.same(GetNegativeCorruptionEffectInfo(), effects)
    GetNegativeCorruptionEffectInfo()[1].name = "Modified"
    T.same(GetNegativeCorruptionEffectInfo(), effects)
    actor.reset()
    T.eq(GetCorruption(), 0)
    T.eq(GetCorruptionResistance(), 0)
    T.same(GetNegativeCorruptionEffectInfo(), {})
end)

test("corruption fixtures reject invalid documented return types", function()
    local actor = character("forever")
    T.raises(function() actor.set({ stats = { corruption = "35" } }) end, "stats.corruption")
    T.raises(function() actor.set({ stats = { corruptionResistance = math.huge } }) end, "stats.corruptionResistance")
    T.raises(function()
        actor.set({ stats = { corruptionEffects = { { name = "Missing description", minCorruption = 10 } } } })
    end, "stats.corruptionEffects")
end)

test("Era does not gain Forever corruption queries", function()
    character("era")
    T.eq(GetCorruption, nil)
    T.eq(GetCorruptionResistance, nil)
    T.eq(GetNegativeCorruptionEffectInfo, nil)
end)

test("Forever resistance percent reads the exact caster level and resistance pair", function()
    local actor = character("forever")
    actor.set({ stats = { resistancePercent = {
        [55] = { [20] = 4.2, [40] = 8.4 },
        [60] = { [40] = 7.5 },
    } } })
    T.eq(ResistancePercent(20, 55), 4.2)
    T.eq(ResistancePercent(40, 55), 8.4)
    T.eq(ResistancePercent(40, 60), 7.5)
    T.eq(ResistancePercent(20, 60), 0)
    T.eq(ResistancePercent(40, 65), 0)
    T.raises(function() actor.set({ stats = { resistancePercent = { [60] = { [40] = "high" } } } }) end,
        "stats.resistancePercent")
    actor.reset()
    T.eq(ResistancePercent(40, 60), 0)
end)

W.finish()
