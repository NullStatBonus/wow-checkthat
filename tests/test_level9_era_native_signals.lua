local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era explicit bonus-roll fixtures deliver the documented result without granting loot", function()
    W.ok(9, function(ctx)
        local seen = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("BONUS_ROLL_STARTED")
        frame:RegisterEvent("BONUS_ROLL_RESULT")
        frame:SetScript("OnEvent", function(_, event, ...)
            seen[#seen + 1] = W.J(event, select("#", ...), ...)
        end)
        ctx.state({ bonusRoll = { started = true } })
        local reward = { typeIdentifier = "item", itemLink = "item:90", quantity = 1, specID = 0, sex = 2,
            personalLootToast = false, isSecondaryResult = true, corrupted = false }
        ctx.state({ bonusRoll = { result = reward } })
        reward.corrupted = "invalid"
        T.raises(function() ctx.state({ bonusRoll = { started = true, result = reward } }) end,
            "bonusRoll.result needs the documented result fields")
        T.same(seen, { "BONUS_ROLL_STARTED|0", "BONUS_ROLL_RESULT|9|item|item:90|1|0|2|false|nil|true|false" })
        T.eq(GetItemCount(90), 0)
    end, W.ERA)
end)

finish()
