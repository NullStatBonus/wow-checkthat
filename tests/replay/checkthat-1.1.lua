-- What the game answers in plans/checkthat-1.1.yaml, where the fake client has no money, bags, items or minimap text.
return {
    action = {
        -- Two /ct status lines 5 seconds apart: the plain sequence passes, the diagnostic within 2 does not.
        ["ct1100.late"] = function(R)
            local e = R.env.CheckThatDB.global.log.entries
            e[#e + 1] = { t = 1000, msg = "[ct] status requested" }
            e[#e + 1] = { t = 1005, msg = "[ct] status requested" }
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the late step passes: " .. tostring(a and a.verdict))
            local d = a.outcomes[2]
            assert(d.diagnostic and d.result == "unverified" and d.stoppedAt == 2, "the late line is refused: " .. tostring(d.result) .. " " .. tostring(d.stoppedAt))
        end,
        ["ct1100.state"] = function(R)
            R.env.GetMoney = function() return 12345 end
            R.env.ContainerFreeSlots = function() return 4 end
            R.env.ItemCount = function(id) return id == 6948 and 1 or 0 end
            R.env.FrameText = function(name) return name == "MinimapZoneText" and "Stormwind City" or nil end
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the state checks pass: " .. tostring(a and a.verdict))
            local d = a.outcomes[2]
            assert(d.diagnostic and d.result == "fail" and d.rule == "money le 0" and d.observed == nil, "a failed money check keeps no amount")
        end,
    },
}
