local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("talents report explicit learning failures and involuntary specialization changes", function(ctx)
    local seen = {}
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_LEARN_TALENT_FAILED")
    frame:RegisterEvent("PLAYER_LEARN_PVP_TALENT_FAILED")
    frame:RegisterEvent("SPEC_INVOLUNTARILY_CHANGED")
    frame:SetScript("OnEvent", function(_, event, ...)
        seen[#seen + 1] = event .. ":" .. select("#", ...) .. ":" .. tostring((...))
    end)
    local ok, err = pcall(ctx.character, { talents = { failedLearn = "unknown" } })
    assert(not ok and err:find("talents.failedLearn", 1, true))
    ctx.character({ talents = { failedLearn = "talent", involuntarySpecChange = "player" } })
    ctx.character({ talents = { failedLearn = "pvp", involuntarySpecChange = "pet" } })
    ctx.character({ talents = { unspent = 1 } })
    frame:UnregisterAllEvents()
    return table.concat(seen, ",")
end, "returned [PLAYER_LEARN_TALENT_FAILED:0:nil,SPEC_INVOLUNTARILY_CHANGED:1:false,PLAYER_LEARN_PVP_TALENT_FAILED:0:nil,SPEC_INVOLUNTARILY_CHANGED:1:true]")

test("Forever PvP talent queries agree on selected talents and unspent slots", function()
    W.ok(9, function(ctx)
        local spec = C_SpecializationInfo
        ctx.character({ pvp = { canUseTalentUI = true }, traits = {
            pvpTalents = { [3] = 73 },
            pvpTalentSlots = {
                { enabled = true, selectedTalentID = 71, availableTalentIDs = { 71, 72 } },
                { enabled = false },
                { enabled = true },
            },
            pvpTalentInfo = {
                [71] = { name = "First", icon = 141, unlocked = true, selected = true },
                [72] = { name = "Second", icon = 142, available = true, spellID = 202, unlocked = true,
                    row = 1, column = 2, known = false, grantedByAura = false, selected = false },
                [73] = { name = "Third", icon = 143, unlocked = true },
            },
            pvpTalentLocks = { [73] = true },
        } })
        assert(table.concat(spec.GetAllSelectedPvpTalentIDs(), ",") == "71,73")
        assert(spec.GetInspectSelectedPvpTalent("player", 1) == 71)
        local unspent, new = spec.GetPvpTalentAlertStatus()
        assert(not unspent and new)
        spec.SetPvpTalentLocked(73, false)
        unspent, new = spec.GetPvpTalentAlertStatus()
        assert(not unspent and not new)
        assert(LearnPvpTalent(72, 1))
        assert(table.concat(spec.GetAllSelectedPvpTalentIDs(), ",") == "72,73")
        local selectedInfo = spec.GetPvpTalentInfo(72)
        assert(selectedInfo.talentID == 72 and selectedInfo.selected and not spec.GetPvpTalentInfo(71).selected)
        local id, name, icon, selected, available, spellID, unlocked, row, column, known, aura = GetPvpTalentInfoByID(72)
        assert(id == 72 and name == "Second" and icon == 142 and selected and available and spellID == 202 and unlocked)
        assert(row == 1 and column == 2 and known == false and aura == false)
    end, W.FOREVER)
end)

W.finish()
