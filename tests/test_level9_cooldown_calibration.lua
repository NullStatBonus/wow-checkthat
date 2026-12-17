local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local function check(row, fn, id)
    if row.missing then T.eq(fn, nil); return end
    local function compare(...)
        T.eq(select("#", ...), row.n)
        T.same({ ... }, row.v)
    end
    compare(fn(id))
end

for _, client in ipairs(W.BOTH) do
    test("level 9 S1 " .. client[1] .. ": cooldown availability, arity and enabled flags", function()
        W.final(function(ctx, st)
            ctx.character({ bags = { [0] = { size = 1, slots = { 6948 } } } })
            sample(st, "S1", function(row)
                T.ok(not HasAction(120))
                check(row.actionOld, GetActionCooldown, 120)
                check(row.actionNew, C_ActionBar.GetActionCooldown, 120)
                check(row.spellOld, GetSpellCooldown, 999999999)
                check(row.spellNew, C_Spell.GetSpellCooldown, 999999999)
                check(row.itemOld, GetItemCooldown, 999999999)
                check(row.itemNew, C_Container.GetItemCooldown, 999999999)
                check(row.item6948, C_Container.GetItemCooldown, 6948)
            end)
        end, client[2])
    end)
end
W.finish()
