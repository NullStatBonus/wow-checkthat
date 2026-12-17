local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function search(label, check)
    test("Forever spellbook search " .. label, function()
        W.withState(9, function(ctx)
            ctx.character({
                spellbook = { tabs = {
                    { offSpecID = 2, spells = { 91001, 91002 } },
                    { spells = {
                        { id = 91001, name = "Active" },
                        { id = 91003, hidden = true },
                        { id = 91004, future = true, passive = false },
                        { id = 91005, flyoutID = 71 },
                        { id = 91006, flyout = { 91008 } },
                        { id = 91009, offSpec = true },
                    } },
                } },
                flyouts = { [71] = { slots = { { spellID = 91007 } } } },
            })
            local find = C_SpellBook.FindSpellBookSlotForSpell
            local function expect(slot, ...)
                if not slot then T.eq(select("#", find(...)), 0); return end
                T.eq(select("#", find(...)), 2)
                T.same({find(...)}, {slot, Enum.SpellBookSpellBank.Player})
            end
            check(expect)
        end, W.FOREVER, nil, H.uiSourceDir("forever"))
    end)
end

search("prefers active spells and resolves names and links", function(expect)
    expect(3, 91001)
    expect(3, 91001, false, true, true, true)
    expect(3, "active")
    expect(3, "|Hspell:91001:0|h[Active]|h")
    expect(nil, 91002)
    expect(nil, 91009)
    expect(2, 91002, false, true, false, true)
    expect(8, 91009, false, true, false, true)
end)

search("keeps hidden and future options independent", function(expect)
    expect(nil, 91003)
    expect(4, 91003, true)
    expect(nil, 91004, true)
    expect(5, 91004, false, false, true)
    T.eq(C_SpellBook.GetSpellBookItemInfo(5, Enum.SpellBookSpellBank.Player).itemType, Enum.SpellBookItemType.FutureSpell)
    T.eq(C_SpellBook.IsSpellKnown(91004), false)
    T.same({ C_Spell.IsSpellUsable(91004) }, { false, false })
end)

search("includes flyout members by default", function(expect)
    expect(nil, 91005, false, false)
    expect(6, 91007)
    expect(7, 91008)
    expect(nil, 91007, true, false, true, true)
    expect(nil, 91008, false, false)
    local info = C_SpellBook.GetSpellBookItemInfo(6, Enum.SpellBookSpellBank.Player)
    T.eq(info.itemType, Enum.SpellBookItemType.Flyout)
    T.eq(info.actionID, 71)
    T.eq(info.spellID, nil)
end)

test("Forever rejects malformed search flags before replacing the book", function()
    W.withState(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = { 91001 } } } } })
        for _, field in ipairs({ "hidden", "future" }) do
            T.raises(function()
                ctx.character({ spellbook = { tabs = { { spells = { { id = 91002, [field] = 1 } } } } } })
            end, field)
            T.eq(C_SpellBook.FindSpellBookSlotForSpell(91001), 1)
        end
    end, W.FOREVER, nil, H.uiSourceDir("forever"))
end)

test("Era retains its own spellbook lookup", function()
    W.withState(9, function()
        T.eq(C_SpellBook.FindSpellBookSlotForSpell, nil)
    end, W.ERA, nil, H.uiSourceDir("era"))
end)

W.finish()
