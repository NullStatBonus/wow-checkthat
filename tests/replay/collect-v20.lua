-- Hooks for plans/collect-v20.yaml: what CTProbe writes in the game, so the automatic steps settle in the fake client.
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
        ["v.version"] = function(R) settle(R, function(db) db.version = 20 end) end,
        ["v.scenes"] = function(R) settle(R, function(db) said(db, "gaps: scenes on") end) end,
        ["v.hostile"] = function(R) settle(R, function(db) db.gapsStatus.U6_hostile = true end) end,
        ["v.neutral"] = function(R) settle(R, function(db) db.gapsStatus.U6_neutralAttackable = true end) end,
        ["v.pickup"] = function(R) settle(R, function(db) db.gapsStatus.I10_pickup1 = true end) end,
        ["v.editmode"] = function(R) settle(R, function(db) said(db, "gaps: I17 timeline events read with Edit Mode open") end) end,
        ["v.reload"] = function(R) R.App.MarkReloaded(); settle(R, function() end) end,
    },
}
