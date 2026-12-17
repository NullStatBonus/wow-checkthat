local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " pet spellbook slots are separate from player spells and pet actions", function()
        W.ok(9, function(ctx)
            local era = name == "era"
            local api = era and _G or C_SpellBook
            local playerBank = era and BOOKTYPE_SPELL or Enum.SpellBookSpellBank.Player
            local petBank = era and BOOKTYPE_PET or Enum.SpellBookSpellBank.Pet
            local function checkEmpty(slot)
                T.eq(select("#", api.GetSpellBookItemName(slot, petBank)), 0, "Name")
                T.eq(select("#", api.GetSpellBookItemTexture(slot, petBank)), 0, "Texture")
                T.eq(select("#", api.GetSpellBookItemInfo(slot, petBank)), 0, "Info")
            end

            ctx.character({ spellbook = { overrides = { [9001] = 16827 }, tabs = { { spells = { { id = 133, name = "Fireball", icon = 135812 } } } } } })
            checkEmpty(1)
            for _, query in ipairs({ api.GetSpellBookItemInfo, api.GetSpellBookItemName, api.GetSpellBookItemTexture }) do
                T.eq(select("#", query(2589, playerBank)), 0)
                if era then T.eq(select("#", query(1)), 0) end
            end
            local pet = { guid = "Pet-0-1-2-3-4", name = "Cat", spells = 1, actions = { { name = "Bite", spellID = 17253 } } }
            ctx.character({ pet = pet })
            checkEmpty(1)

            pet.spellbook = { { spellID = 16827, name = "Claw", rank = "Rank 2", texture = 132140, passive = true } }
            ctx.character({ pet = pet })
            for _, query in ipairs({ IsSpellKnown, IsSpellKnownOrOverridesKnown }) do
                T.eq(query(133, true), false)
                T.eq(query(16827, true), true)
                T.eq(query(16827, false), false)
                T.eq(query(17253, true), false)
            end
            T.eq(IsSpellKnown(9001, true), false)
            T.eq(IsSpellKnownOrOverridesKnown(9001, true), true)
            T.eq(IsSpellKnownOrOverridesKnown(9001), false)
            local bank = Enum.SpellBookSpellBank.Pet
            for _, query in ipairs({ C_SpellBook.IsSpellKnown, C_SpellBook.IsSpellInSpellBook, C_SpellBook.IsSpellKnownOrInSpellBook }) do
                T.eq(query(133, bank), false)
                T.eq(query(16827, bank), true)
                T.eq(query(16827), false)
            end
            T.eq(C_SpellBook.IsSpellInSpellBook(9001, bank, false), false)
            T.eq(C_SpellBook.IsSpellKnownOrInSpellBook(9001, bank), true)
            local spellName, rank, spellID = api.GetSpellBookItemName(1, petBank)
            T.eq(spellName, "Claw")
            T.eq(rank, "Rank 2")
            T.eq(spellID, era and 16827 or nil)
            T.eq(api.GetSpellBookItemTexture(1, petBank), 132140)
            local info, id = api.GetSpellBookItemInfo(1, petBank)
            if era then
                T.eq(info, "SPELL")
                T.eq(id, 16827)
            else
                T.same(info, { actionID = 16827, spellID = 16827, itemType = Enum.SpellBookItemType.Spell,
                    name = "Claw", subName = "Rank 2", iconID = 132140, isPassive = true, isOffSpec = false })
            end
            T.eq(api.GetSpellBookItemName(1, playerBank), "Fireball")
            T.eq(api.GetSpellBookItemTexture(1, playerBank), 135812)
            checkEmpty(2)

            pet.spellbook[1].texture = false
            T.raises(function() ctx.character({ pet = pet }) end, "pet.spellbook")
            T.eq(api.GetSpellBookItemTexture(1, petBank), 132140)

            ctx.character({ pet = false })
            checkEmpty(1)
        end, toc)
    end)
end

W.finish()
