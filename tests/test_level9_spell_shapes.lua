local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ { W.ERA, 2 }, { W.FOREVER, 3 } }) do
    local toc, textureCount = unpack(client)
    local track = textureCount == 2 and "Era" or "Forever"
    test(track .. " spell textures preserve harvested icons and exact return counts", function()
        W.withRealData()
        local dir = W.tmpTree({ [track:lower() .. "-spells.json"] = '{"spells":{"133":{"icon":424242}}}' })
        T.finally(function() os.execute("rm -rf " .. dir) end)
        W.ok(9, function()
            local function check(count, icon, ...)
                T.eq(select("#", ...), count)
                local current, original, conditional = ...
                T.eq(current, icon)
                T.eq(original, icon)
                T.eq(conditional, nil)
            end
            check(textureCount, 424242, C_Spell.GetSpellTexture(133))
            check(textureCount, 136235, C_Spell.GetSpellTexture(1))
            check(0, nil, C_Spell.GetSpellTexture(987654321))
            if textureCount == 2 then
                check(2, 424242, GetSpellTexture(133))
                check(2, 136235, GetSpellTexture(1))
                check(2, nil, GetSpellTexture(0))
            else
                T.eq(GetSpellTexture, nil)
            end
        end, toc, { recordings = dir })
    end)

    test(track .. " pet spell reads keep zero idle returns and share the character fixture", function()
        W.withRealData()
        W.ok(9, function(ctx)
            local function check(count, ...)
                T.eq(select("#", ...), count and 2 or 0)
                local n, name = ...
                T.eq(n, count)
                T.eq(name, count and "PET" or nil)
            end
            check(nil, C_SpellBook.HasPetSpells())
            ctx.character({ pet = { name = "Wolf", spells = 4 } })
            check(4, C_SpellBook.HasPetSpells())
            if textureCount == 2 then check(4, HasPetSpells()) else T.eq(HasPetSpells, nil) end
            ctx.state({ petSpells = 5 })
            check(5, C_SpellBook.HasPetSpells())
            ctx.state({ petSpells = 0 })
            check(nil, C_SpellBook.HasPetSpells())
            ctx.character({ pet = false })
            check(nil, C_SpellBook.HasPetSpells())
            if textureCount == 2 then check(nil, HasPetSpells()) end
        end, toc)
    end)
end

W.finish()
