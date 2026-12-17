local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs(W.BOTH) do
    local name, toc = unpack(client)
    test(name .. " harvested spell names and links keep the same spell ID and recorded flags", function()
        W.withRealData()
        W.final(function()
            local link = assert(C_Spell.GetSpellLink(133))
            local id = C_Spell.GetSpellIDForSpellIdentifier("Fireball")
            T.eq(id, 133)
            local icon = C_Spell.GetSpellTexture(id)
            for _, key in ipairs({ "Fireball", "fireball", link }) do
                T.eq(C_Spell.GetSpellName(key), "Fireball")
                T.eq(C_Spell.GetSpellInfo(key).spellID, id)
                T.eq(C_Spell.DoesSpellExist(key), true)
                T.eq(C_Spell.GetSpellTexture(key), icon)
                T.eq(select("#", C_Spell.GetSpellTexture(key)), name == "era" and 2 or 3)
                T.eq(C_Spell.IsSpellHarmful(key), true)
                T.eq(W.J(C_Spell.IsSpellUsable(key)), W.J(C_Spell.IsSpellUsable(id)))
                T.same(C_Spell.GetSpellPowerCost(key), C_Spell.GetSpellPowerCost(id))
            end
            T.eq(C_Spell.GetSpellName("No such ability"), nil)
        end, toc)
    end)

    test(name .. " configured spell links preserve state and explicit empty power costs", function()
        W.withRealData()
        W.final(function(ctx)
            ctx.character({ spellbook = { tabs = { { spells = {
                { id = 133, name = "Example", icon = 444, noMana = true },
                { id = 987654, name = "Unique", icon = 445 },
            } } } }, player = { spellCosts = { [133] = {} } }, cooldowns = { spells = { [133] = { start = 4, duration = 8 } } } })
            local link = assert(C_Spell.GetSpellLink("Example"))
            for _, key in ipairs({ "Example", link, 133 }) do
                T.eq(C_Spell.GetSpellIDForSpellIdentifier(key), 133)
                T.eq(C_Spell.GetSpellName(key), "Example")
                T.eq(C_Spell.GetSpellTexture(key), 444)
                T.eq(C_Spell.GetSpellCooldown(key).duration, 8)
                T.eq(W.J(C_Spell.IsSpellUsable(key)), "false|true")
                T.same(C_Spell.GetSpellPowerCost(key), {})
            end
            T.eq(C_Spell.GetSpellInfo("Unique").spellID, 987654)
            T.eq(C_Spell.IsSpellDataCached("Unique"), true)
            ctx.character({ spellbook = { tabs = {} } })
            T.eq(C_Spell.GetSpellName("Unique"), nil)
            T.eq(C_Spell.GetSpellName(133), "Fireball")
        end, toc)
    end)
end
W.finish()
