-- Hooks for plans/collect-retry.yaml: what CTProbe writes in the game, so the automatic steps settle in the fake client.
local function settle(R, set)
    local db = R.env.CTProbeDB
    db.gapsStatus = db.gapsStatus or {}
    set(db)
    local a = R.App.AutoSettle()
    assert(a and a.verdict == "pass", "the step passes: " .. tostring(a and a.verdict))
end
local function said(db, line) db.log = db.log or {}; db.log[#db.log + 1] = line end
return {
    action = {
        ["r.version"] = function(R) settle(R, function(db) db.version = 19; db.fix = 2 end) end,
        ["r.u4"] = function(R) settle(R, function(db) said(db, "gaps: U4 read; /reload to save") end) end,
        ["r.i14"] = function(R) settle(R, function(db) said(db, "gaps: I14 read; /reload to save"); db.gapsStatus.I14 = true end) end,
        ["r.reload"] = function(R) R.App.MarkReloaded(); settle(R, function() end) end,
    },
}
