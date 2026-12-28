-- Compares the game with CheckThat's simulator (#1108). Each check makes a few ordinary calls and answers with a short text. The simulator's
-- answers were written down before anybody played (tests/predicted.lua), and the plan compares them with the game's.
-- WoW Forever only: collection on Classic Era is passive, and these checks call the game. So there is no Vanilla TOC.
-- A check never uses a protected action, money or the server's data of another player, and its answer names no character.
local addon, ns = ...
ns.checks, ns.order = {}, {}
-- check(id, title, fn): fn returns its answers, or nothing and calls done(...) later.
function ns.check(id, title, fn)
    assert(not ns.checks[id], id)
    ns.checks[id] = { title = title, fn = fn }
    ns.order[#ns.order + 1] = id
end
local function word(v)
    if type(v) == "number" then
        local n = math.floor(v * 100 + 0.5) / 100
        return n == math.floor(n) and ("%.0f"):format(n) or tostring(n)
    end
    if type(v) == "table" or type(v) == "function" or type(v) == "userdata" then return type(v) end
    return (tostring(v):gsub("|", "!"):gsub("\n", "/"))
end
function ns.text(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = word((select(i, ...))) end
    return "(" .. table.concat(t, " "):sub(1, 118) .. ")" -- the brackets keep "(1)" and "(true)" a text
end
CheckThat.Entry(addon, "check", function(id)
    local c = assert(ns.checks[id], "no such check")
    local reported
    local function done(...)
        if reported then return end
        reported = true
        local answer = ns.text(...)
        CTCompareDB = CTCompareDB or {}
        CTCompareDB.build, CTCompareDB.answers = (select(2, GetBuildInfo())), CTCompareDB.answers or {}
        CTCompareDB.answers[id] = answer
        CheckThat.Report(addon, id, answer)
        if ns.note then local note = ns.note; ns.note = nil; pcall(note) end
    end
    local function finish(ok, ...)
        if not ok then done("error") elseif select("#", ...) > 0 then done(...) end
    end
    finish(pcall(c.fn, done))
end)
