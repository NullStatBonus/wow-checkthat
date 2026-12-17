local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("idle cast and channel queries return no values", function()
    for _, query in ipairs({ UnitChannelInfo, UnitCastingDuration, UnitChannelDuration,
        UnitEmpoweredChannelDuration, UnitEmpoweredStagePercentages }) do
        assert(select("#", query("player")) == 0)
        assert(select("#", query("target")) == 0)
    end
end, "returned []")

W.both("empty cursor and missing aura return no values", function()
    assert(select("#", GetCursorInfo()) == 0)
    assert(select("#", C_UnitAuras.GetAuraDuration("target", 1)) == 0)
end, "returned []")

W.both("LFG penalties distinguish missing units from false", function()
    for _, query in ipairs({ UnitHasLFGDeserter, UnitHasLFGRandomCooldown }) do
        assert(select("#", query("target")) == 0)
        assert(query("player") == false)
    end
end, "returned []")

W.both("absent charged points and missing tooltip return no values", function(ctx)
    if not GetUnitChargedPowerPoints then return end
    assert(select("#", GetUnitChargedPowerPoints("player")) == 0)
    assert(select("#", C_TooltipInfo.GetUnit("target")) == 0)
    ctx.character({ player = { chargedPowerPoints = { 2 } }, target = { name = "Scout" } })
    assert(GetUnitChargedPowerPoints("player")[1] == 2)
    assert(C_TooltipInfo.GetUnit("target").lines[1].leftText == "Scout")
end, "returned []")

W.finish()
