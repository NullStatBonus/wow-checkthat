-- Hooks for the plans/journal-*.yaml tours: what CTJournal writes when the situation is noted. Every step is watched, so each one settles alone.
return setmetatable({}, { __index = function(_, key)
    if key ~= "action" then return end
    return setmetatable({}, { __index = function(_, id)
        return function(R)
            local db = R.env.CTJournalDB or { status = {} }
            R.env.CTJournalDB = db
            local name = id:match("^j%.(%w+)$")
            local before = R.App.AutoSettle()
            assert(not before, id .. " waits until it is noted")
            db.status[name] = name == "version" and 1 or true
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", id .. " passes: " .. tostring(a and a.verdict))
        end
    end })
end })
