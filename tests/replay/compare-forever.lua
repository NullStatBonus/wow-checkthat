-- Hooks for plans/compare-forever.yaml, plans/compare-era.yaml and plans/sample.yaml: the simulator's answer, which is the plan's expectation, stands in for the addon's report.
-- H.wrong[id] = answer makes the game answer something else.
local M = { wrong = {} }
M.action = setmetatable({}, { __index = function(_, id)
    return function(R)
        local time = R.env.time -- the game takes half a second or more for each step, and CheckThat drops reports over 30 a second
        R.env.time = function() return time() + 1 end
        local _, _, step = R.App.Current()
        R.env.CheckThat.Report(step.assertions[1].addon, id, M.wrong[id] or id == "collect" and "(2300 jobs 0 errors)" or step.assertions[1].value)
        local a = R.App.AutoSettle()
        if M.wrong[id] then -- a wrong answer is only sure when the time of the step is over
            assert(not a, id .. " waits")
            R.env.time = function() return time() + (M.late or 7) end
            a = R.App.AutoSettle()
            M.verdict = a and a.verdict
        end
        if not M.wrong[id] then assert(a and a.verdict == "pass", id .. ": " .. tostring(a and a.verdict)) end
    end
end })
return M
