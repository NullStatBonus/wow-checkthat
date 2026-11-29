-- What the game answers in plans/checkthat-1.1-probes-captures.yaml: the fake client has no Hearthstone, no combat and no
-- combat answer for the entry dispatcher, so the hooks give them.
return {
    action = {
        ["ct1101.state"] = function(R)
            R.env.BindLocation = function() return "Goldshire" end
            R.env.InCombat = function() return false end
            R.env.InCombatLockdown = function() return false end -- the entry dispatcher runs out of combat only (ct1101.call)
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the state checks pass: " .. tostring(a and a.verdict))
            local d = a.outcomes[3]
            assert(d.diagnostic and d.result == "fail" and d.rule == "in-combat eq true" and d.observed == "false", "the probe reads false, not unknown")
        end,
        ["ct1101.combat"] = function(R)
            -- The probe and the entry dispatcher read the same combat, as in the game.
            R.env.InCombat = function() return true end
            R.env.InCombatLockdown = function() return true end
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the combat check passes: " .. tostring(a and a.verdict))
            R.env.InCombat = function() return false end
            R.env.InCombatLockdown = function() return false end
        end,
        ["ct1101.call"] = function(R)
            -- The entry ran when the step opened (a player step, #225): its fact is in the list before the player presses Pass.
            local a = R.press("pass")
            assert(a and a.verdict == "pass" and a.evidence == "matched", "the player's pass is judged with the fact: " .. tostring(a and a.verdict))
            assert(a.captures and a.captures.sum == "5", "the answer is kept: " .. tostring(a.captures and a.captures.sum))
        end,
    },
}
