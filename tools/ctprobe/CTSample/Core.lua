-- Compares random cases of one area with CheckThat's simulator, thousands in one step (#1108).
-- An area is a finite list of cases. The seed picks the cases, so a run says how much of the whole list can differ (tools/ctprobe/gen_sample.py).
-- Expected.lua holds the seed and one hash for each answer of the simulator. Both are committed before anybody plays.
-- A case uses only frames that this addon made. It passes no index to a table of the client, because Classic Era can crash there.
local addon, ns = ...
ns.areas, ns.expected = {}, {}
local BATCH = 100 -- cases for each frame of the game

-- L'Ecuyer's two combined generators: every product is a whole number below 2^53, so the game and the simulator get the same row.
function ns.random(seed)
    local a, b = seed % 2147483561 + 1, seed % 2147483397 + 1
    local function pick(n)
        a, b = a * 40014 % 2147483563, b * 40692 % 2147483399
        return (a - b) % 2147483562 % n + 1
    end
    for _ = 1, 20 do pick(2) end
    return pick
end
-- All cases of a seed come from one row, one after the other. A row of its own for each case would tie the cases together, and the bound needs independent ones.
function ns.cases(area, seed, n)
    local pick, out = ns.random(seed), {}
    local function one(list) return list[pick(#list)] end
    for i = 1, n do out[i] = ns.areas[area].make(one, pick) end
    return out
end
function ns.hash(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 16777216 end
    return ("%06x"):format(h)
end
-- The answer to a case, or nil and the error.
function ns.answer(area, case)
    local ok, got = pcall(ns.areas[area].run, case)
    if ok then return got end
    return nil, "error: " .. tostring(got):gsub("|", "!"):sub(1, 200)
end

-- Runs every case in a mixed order, then a tenth of them again in the other direction: a second answer that differs shows a leak between cases.
local runner
local function start(area, done)
    local want = ns.expected[area]
    local n, order, pick, cases = want.n, {}, ns.random(want.seed + 1), ns.cases(area, want.seed, want.n)
    for i = 1, n do order[i] = i end
    for i = n, 2, -1 do local j = pick(i); order[i], order[j] = order[j], order[i] end
    for i = n, n - math.floor(n / 10) + 1, -1 do order[#order + 1] = order[i] end
    local out = { build = (select(2, GetBuildInfo())), client = (select(4, GetBuildInfo())), seed = want.seed, n = n, different = {}, compared = 0, count = 0, errors = 0,
        unstable = 0, screen = ("%.0f %.0f %.4f"):format(UIParent:GetWidth(), UIParent:GetHeight(), UIParent:GetEffectiveScale()) }
    CTSampleDB = CTSampleDB or {}
    CTSampleDB[area] = out
    runner = runner or CreateFrame("Frame") -- one for all runs, so a new run ends the one before
    local hashes, at, began = {}, 0, debugprofilestop()
    runner:SetScript("OnUpdate", function()
        for _ = 1, BATCH do
            at = at + 1
            local i = order[at]
            if not i then
                runner:SetScript("OnUpdate", nil)
                out.finished, out.milliseconds = true, math.floor(debugprofilestop() - began)
                return done(("(%d compared %d different %d errors %d unstable)"):format(out.compared, out.count, out.errors, out.unstable))
            end
            local got, err = ns.answer(area, cases[i])
            local hash = got and ns.hash(got) or "error"
            if hashes[i] then
                if hashes[i] ~= hash then out.unstable = out.unstable + 1 end
            else
                hashes[i], out.compared = hash, out.compared + 1
                if err then out.errors = out.errors + 1 end
                if hash ~= want.hashes:sub(i * 6 - 5, i * 6) then
                    out.count = out.count + 1
                    if out.count <= 1000 then out.different[i] = got or err end
                end
            end
        end
    end)
end

CheckThat.Entry(addon, "sample", function(area)
    assert(ns.areas[area] and ns.expected[area], "no such area")
    if not CheckThat.ActiveRun(addon) then return end -- CheckThat's own check at login calls entries too
    start(area, function(answer) CheckThat.Report(addon, area, answer) end)
end)
CheckThat.Entry(addon, "collect", function()
    if CheckThat.ActiveRun(addon) then ns.collect(function(answer) CheckThat.Report(addon, "collect", answer) end) end
end)
CheckThat.Entry(addon, "version", function()
    if CheckThat.ActiveRun(addon) then CheckThat.Report(addon, "version", ("(%s)"):format(tostring(C_AddOns.GetAddOnMetadata(addon, "Version")))) end
end)
