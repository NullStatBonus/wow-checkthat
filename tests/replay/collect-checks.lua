-- Hooks for plans/collect-checks.yaml: the lines CheckThat writes for a handled error, a call stack, and the game's answer
-- to the combat check, so the steps settle in the fake client. The replay proves the plan flow, not that the addon writes them.
local function add(R, msg)
    local g = R.env.CheckThatDB.global
    g.log = g.log or {}; g.log.entries = g.log.entries or {}
    local e = g.log.entries
    e[#e + 1] = { t = 7000 + #e, msg = msg }
end
return {
    action = {
        ["k.p2"] = function(R)
            local g = R.env.CheckThatDB.global
            add(R, "[errors] handler current")
            add(R, "[errors] recorded an error")
            g.errors = g.errors or {}; g.errors[#g.errors + 1] = "[?] CheckThat self-test error"
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the error step passes: " .. tostring(a and a.verdict))
        end,
        ["k.p6"] = function(R)
            local g = R.env.CheckThatDB.global
            g.errorStacks = g.errorStacks or {}; g.errorStacks[#g.errorStacks + 1] = "[C]: in function 'error'"
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the stack step passes: " .. tostring(a and a.verdict))
        end,
        ["k.p1"] = function(R)
            R.env.InCombat = function() return false end
            add(R, "[ct] status requested") -- the absence check needs a line written in the step
            local a = R.press("pass")
            assert(a and a.verdict == "pass", "the combat step passes: " .. tostring(a and a.verdict) .. " " .. tostring(a and a.outcomes and a.outcomes[2] and (a.outcomes[2].why or a.outcomes[2].result)))
        end,
    },
}
