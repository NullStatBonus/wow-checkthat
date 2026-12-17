local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era omits Forever spell services", function()
    T.eq(W.ok(9, function()
        return C_Trainer == nil, C_ClickBindings == nil, C_CooldownViewer.GetGroupBuffItems == nil
    end, W.ERA), "returned [true, true, true]")
end)

test("Forever trainer categorization preference survives trainer close", function()
    W.ok(9, function(ctx)
        assert(C_Trainer.GetCategorizeTrainerUI() == false)
        ctx.character({ trainer = { open = true, trainerType = Enum.TrainerType.Tradeskills } })
        C_Trainer.SetCategorizeTrainerUI(true)
        assert(C_Trainer.GetCategorizeTrainerUI() == true)
        CloseTrainer()
        assert(C_Trainer.GetCategorizeTrainerUI() == true)
        C_Trainer.SetCategorizeTrainerUI(false)
        assert(C_Trainer.GetCategorizeTrainerUI() == false)
    end, W.FOREVER)
end)

test("Forever click binding reads spell and pet action eligibility", function()
    W.ok(9, function(ctx)
        ctx.character({ spellbook = { tabs = { { spells = {
            { id = 7101, name = "Bindable", clickBindable = true },
            { id = 7102, name = "Not bindable", clickBindable = false },
        } } } }, pet = { name = "Companion", actions = {
            { name = "Pet ability", spellID = 7104, clickBindable = true },
            { name = "Pet command", spellID = 7105, clickBindable = false },
        } } })
        assert(C_ClickBindings.CanSpellBeClickBound(7101) == true)
        assert(C_ClickBindings.CanSpellBeClickBound(7102) == false)
        assert(C_ClickBindings.CanSpellBeClickBound(7103) == false)
        assert(C_ClickBindings.CanSpellBeClickBound(7104) == true)
        assert(C_ClickBindings.CanSpellBeClickBound(7105) == false)
        assert(C_ClickBindings.CanSpellBeClickBound(nil) == false)
    end, W.FOREVER)
end)

test("Forever cooldown viewer returns copies of group buff records", function()
    W.ok(9, function(ctx)
        assert(#C_CooldownViewer.GetGroupBuffItems() == 0)
        ctx.state({ cooldownGroupBuffItems = {
            { spellID = 7101, displaySpellID = 7102, name = "Buff", iconID = 134400,
                flags = Enum.GroupBuffItemFlags.HideByDefault, isKnown = false },
        } })
        local rows = C_CooldownViewer.GetGroupBuffItems()
        assert(#rows == 1 and rows[1].spellID == 7101 and rows[1].displaySpellID == 7102)
        assert(rows[1].flags == Enum.GroupBuffItemFlags.HideByDefault and rows[1].isKnown == false)
        rows[1].displaySpellID = 99
        assert(C_CooldownViewer.GetGroupBuffItems()[1].displaySpellID == 7102)
        ctx.state({ cooldownGroupBuffItems = false })
        assert(#C_CooldownViewer.GetGroupBuffItems() == 0)
    end, W.FOREVER)
end)

test("Forever active combat config change exposes the new ID", function()
    W.ok(9, function(ctx)
        ctx.character({ traits = { activeConfigID = 1, combatConfigs = { 1, 2 }, configs = {
            [1] = { specID = 71 }, [2] = { specID = 72 },
        } }, talents = { selectedSpec = 1, tabs = { { name = "First" }, { name = "Second" } } } })
        local frame, changes = CreateFrame("Frame"), 0
        frame:RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED")
        frame:SetScript("OnEvent", function(_, _, id)
            assert(id == 2 and C_ClassTalents.GetActiveConfigID() == id)
            changes = changes + 1
        end)
        C_ClassTalents.SwitchToSpecializationByIndex(2)
        assert(changes == 1)
        C_ClassTalents.SwitchToSpecializationByIndex(2)
        assert(changes == 1)
    end, W.FOREVER)
end)

W.finish()
