-- Hooks for plans/collect-v21.yaml: what CTProbe writes in the game, so the automatic steps settle in the fake client.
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
        ["v.version"] = function(R) settle(R, function(db) db.version = 21 end) end,
        ["v.scenes"] = function(R) settle(R, function(db) said(db, "gaps: scenes on") end) end,
        ["v.c1"] = function(R) settle(R, function(db) said(db, "gaps: C1 read; /reload to save") end) end,
        ["v.c2"] = function(R) settle(R, function(db) said(db, "gaps: C2 read; /reload to save") end) end,
        ["v.u1"] = function(R) settle(R, function(db) said(db, "gaps: U1 read; /reload to save") end) end,
        ["v.s3"] = function(R) settle(R, function(db) said(db, "gaps: S3 read; /reload to save") end) end,
        ["v.putdown_empty"] = function(R) settle(R, function(db) db.gapsStatus.I10_putdownEmpty = true end) end,
        ["v.putdown_same"] = function(R) settle(R, function(db) db.gapsStatus.I10_putdownSame = true end) end,
        ["v.w13"] = function(R) settle(R, function(db) db.gapsStatus.W13_complete = true end) end,
        ["v.reload"] = function(R) R.App.MarkReloaded(); settle(R, function() end) end,
    },
}
