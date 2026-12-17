local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("pending spell intros notify and place a spell in its assigned empty slot", function()
    for _, client in ipairs({ "era", "forever" }) do
        W.ok(9, function(ctx)
            local push, changed = {}, {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("SPELL_PUSHED_TO_ACTIONBAR")
            frame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
            frame:SetScript("OnEvent", function(_, event, ...)
                if event == "SPELL_PUSHED_TO_ACTIONBAR" then push[#push + 1] = { ... }
                else changed[#changed + 1] = (...) end
            end)
            ctx.character({
                actionbars = { [5] = { type = "spell", id = 101 } },
                spellbook = { tabs = { { spells = {
                    { id = 102, introSlot = 65 },
                    { id = 103, introSlot = 5 },
                    { id = 104, introSlot = 6 },
                } } } },
            })
            assert(#push == 3 and push[1][1] == 102 and push[1][2] == 65 and push[1][3] == 5)
            changed = {}
            local function complete(id, slot)
                if client == "era" then SetBarSlotFromIntro(slot)
                else C_SpellBook.SetBarSlotFromIntro(id, slot) end
            end
            complete(102, 4)
            complete(103, 5)
            assert(not GetActionInfo(4) and select(2, GetActionInfo(5)) == 101 and #changed == 0)
            complete(102, 65)
            complete(102, 65)
            assert(GetActionInfo(65) == "spell" and select(2, GetActionInfo(65)) == 102)
            assert(#changed == 1 and changed[1] == 65)
            if client == "forever" then
                C_SpellBook.AbortSpellIntro(104)
                complete(104, 6)
                assert(not GetActionInfo(6) and #changed == 1)
            end
        end, client == "forever" and W.FOREVER or W.ERA)
    end
end)

test("Forever accepts a configured bottom-left action bar request once", function()
    W.ok(9, function(ctx)
        local count = 0
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ACTIONBAR_SHOW_BOTTOMLEFT")
        frame:SetScript("OnEvent", function(_, _, ...)
            assert(select("#", ...) == 0)
            count = count + 1
        end)
        assert(not RequestBottomLeftActionBar() and count == 0)
        ctx.character({ player = { actionBar = { bottomLeftRequestAccepted = true } } })
        assert(RequestBottomLeftActionBar() and count == 1)
        assert(not RequestBottomLeftActionBar() and count == 1)
    end, W.FOREVER)
end)

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " action queries distinguish rejected, empty and occupied slots", function()
        W.ok(9, function(ctx)
            local bar = C_ActionBar
            for _, slot in ipairs({ 0, 1459, 6603 }) do
                assert(select("#", GetActionInfo(slot)) == 0)
                for _, name in ipairs({ "HasAction", "GetActionTexture", "GetActionCooldown", "GetActionDisplayCount",
                    "GetActionCharges", "GetActionLossOfControlCooldownInfo", "IsActionInRange",
                    "GetActionChargeDuration", "GetActionCooldownDuration", "GetActionLossOfControlCooldownDuration" }) do
                    assert(select("#", bar[name](slot)) == 0, name)
                end
                assert(bar.IsAssistedCombatAction(slot) == false)
            end
            assert(select("#", GetActionInfo(133)) == 0)
            assert(bar.HasAction(133) == false and bar.GetActionDisplayCount(133) == "")
            assert(bar.GetActionCooldown(133).isEnabled == false and bar.GetActionCharges(133).maxCharges == 0)
            assert(bar.GetActionLossOfControlCooldownInfo(133).isActive == false)
            for _, f in ipairs({ bar.GetActionTexture, bar.IsActionInRange, bar.GetActionChargeDuration,
                bar.GetActionCooldownDuration, bar.GetActionLossOfControlCooldownDuration }) do
                assert(select("#", f(133)) == 1 and f(133) == nil)
            end
            ctx.character({ actionbars = {
                [133] = { type = "item", id = 159, texture = 132794 },
                [1459] = { type = "spell", id = 133 },
            } })
            assert(select("#", GetActionInfo(133)) == 2 and select(2, GetActionInfo(133)) == 159)
            assert(bar.HasAction(1459) and select("#", GetActionInfo(1459)) == 3)
            assert(bar.HasAction(133) and bar.GetActionTexture(133) == 132794)
        end, client == "forever" and W.FOREVER or W.ERA)
    end)
end

W.finish()
