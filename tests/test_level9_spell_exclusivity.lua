local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("level 9 spell class and specialization reads follow the selected spell book", function(ctx)
    ctx.character({ spellbook = { tabs = { { spells = {
        { id = 101, name = "Special", exclusiveSpecialization = "Frost", exclusiveClass = "Mage" },
        { id = 102, name = "Class", exclusiveClass = "Mage" },
        { id = 103, name = "Shared" },
    } } } }, pet = { name = "Pet", actions = { { name = "Pet Bite", exclusiveClass = "Hunter" } } } })
    assert(W.J(IsSpellClassOrSpec("Special")) == "Frost|Mage")
    assert(W.J(IsSpellClassOrSpec(2, "spell")) == "nil|Mage")
    assert(W.J(IsSpellClassOrSpec(3, "spell")) == "nil|nil")
    assert(W.J(IsSpellClassOrSpec(1, "pet")) == "nil|Hunter")
    assert(IsSpellClassOrSpec(1) == nil)
    assert(IsSpellClassOrSpec(101, "spell") == nil)
    assert(IsSpellClassOrSpec("Pet Bite") == nil)
end, "returned []")

test("level 9 spell exclusivity rejects a nonstring class", function()
    W.charError({ spellbook = { tabs = { { spells = { { id = 101, exclusiveClass = true } } } } } },
        "spell.exclusiveClass")
end)

W.finish()
