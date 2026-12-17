local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("multicast choices notify once after a changed snapshot", function(ctx)
    local seen = {}
    local listener = CreateFrame("Frame")
    listener:RegisterEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    listener:SetScript("OnEvent", function(_, _, ...)
        seen[#seen + 1] = W.J(select("#", ...), GetMultiCastTotemSpells(2))
    end)
    local function choices(rows) ctx.character({ player = { multiCastTotemSpells = rows } }) end
    choices({ [2] = { 40, 41 } })
    choices({ [2] = { 40, 41 } })
    choices({ [1] = { 33 }, [2] = { 41 } })
    T.raises(function() choices({ [2] = { 42, -1 } }) end, "multiCastTotemSpells")
    T.eq(GetMultiCastTotemSpells(2), 41)
    choices({})
    return table.concat(seen, ",")
end, "returned [0|40|41,0|41,0]")

W.finish()
