-- Compares the game with CheckThat's simulator (#1108). Each check makes a few ordinary calls and answers with a short text. The simulator's
-- answers were written down before anybody played (tools/ctprobe/gen_compare.py), and the plan compares them with the game's.
-- Classic Era has crashed on a call with a wrong number (docs/contracts.md, Client crash evidence), and pcall does not catch that. So the checks
-- that ask the client's tables for an entry that does not exist, and the notes, run on WoW Forever only.
-- A check never uses a protected action, money, a setting or the data of another player, and its answer names no character.
local addon, ns = ...
local WAIT = 4 -- seconds until a check that waits for the game answers "(no answer)"; the step ends after 5
local ERA = (select(4, GetBuildInfo())) < 16000
local NOT_ON_ERA = { ["item.missing"] = true, ["spell.name"] = true, ["bag.size"] = true, ["map.info"] = true }
ns.checks, ns.order, ns.made = {}, {}, {}
-- check(id, title, fn): fn returns its answers. later(id, title, fn): fn(done) calls done(...) when it has them.
function ns.check(id, title, fn, later)
    assert(not ns.checks[id], id)
    if ERA and NOT_ON_ERA[id] then return end
    ns.checks[id] = { title = title, fn = fn, later = later }
    ns.order[#ns.order + 1] = id
end
function ns.later(id, title, fn) return ns.check(id, title, fn, true) end
local function word(v)
    if type(v) == "number" then
        local n = math.floor(v * 100 + 0.5) / 100
        return n == math.floor(n) and ("%.0f"):format(n) or tostring(n)
    end
    if type(v) == "table" or type(v) == "function" or type(v) == "userdata" then return type(v) end
    return (tostring(v):gsub("|", "!"):gsub("%c", "/"))
end
function ns.text(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = word((select(i, ...))) end
    return "(" .. table.concat(t, " "):sub(1, 118) .. ")" -- the brackets keep "(1)" and "(true)" a text
end

-- Everything a check made goes away with it. A widget cannot be deleted, so it is hidden and hears no events.
local function clear()
    for _, f in ipairs(ns.made) do
        if f.UnregisterAllEvents then f:UnregisterAllEvents() end
        if f.Hide then f:Hide() end
    end
    ns.made = {}
end
local turn = 0 -- a late answer of an earlier check is dropped
local finish
-- The callbacks of a check go through guard: an error in one becomes the answer "(error)", with the text in CTCompareDB.
function ns.guard(fn)
    local mine, now = finish, turn
    return function(...)
        if now ~= turn then return end -- the check is over: a late callback must not touch a widget
        local ok, why = pcall(fn, ...)
        if not ok then mine(nil, why) end
    end
end
function ns.after(seconds, fn) C_Timer.After(seconds, ns.guard(fn)) end

CheckThat.Entry(addon, "check", function(id)
    local c = assert(ns.checks[id], "no such check")
    if not CheckThat.ActiveRun(addon) then return end -- CheckThat's own check at login calls entries too
    clear()
    turn = turn + 1
    local mine, build = turn, (select(2, GetBuildInfo()))
    if id == ns.order[1] or not CTCompareDB or CTCompareDB.build ~= build then -- a new run starts empty
        CTCompareDB = { build = build, answers = {}, errors = {}, dropped = {}, notes = {} }
        if ns.notes and not ERA then pcall(ns.notes, CTCompareDB.notes) end
    end
    finish = function(answer, why)
        if mine ~= turn then return end
        turn = turn + 1
        CTCompareDB.answers[id], CTCompareDB.errors[id] = answer or "(error)", why and tostring(why) or nil
        local ok, reason = CheckThat.Report(addon, id, answer or "(error)")
        if ok == false then CTCompareDB.dropped[id] = tostring(reason) end
        clear()
    end
    local mineFinish = finish
    local function done(...) mineFinish(ns.text(...)) end
    if c.later then
        C_Timer.After(WAIT, function() mineFinish("(no answer)") end)
        local ok, why = pcall(c.fn, done)
        if not ok then mineFinish(nil, why) end
    else
        local function answer(ok, ...)
            if ok then done(...) else mineFinish(nil, (...)) end
        end
        answer(pcall(c.fn))
    end
end)
