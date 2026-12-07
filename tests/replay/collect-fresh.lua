-- Hooks for plans/collect-fresh.yaml: what CTProbe writes in the game, so the automatic steps settle in the fake client.
-- The replay proves the plan flow; the flags below are set by the readers in game (tools/ctprobe/CTProbe/Gaps*.lua).
local function settle(R, set)
    local db = R.env.CTProbeDB
    db.gapsStatus = db.gapsStatus or {}
    set(db)
    local a = R.App.AutoSettle()
    assert(a and a.verdict == "pass", "the step passes: " .. tostring(a and a.verdict))
end
return {
    action = {
        ["f.version"] = function(R)
            settle(R, function(db)
                db.version = 19
            end)
        end,
        ["f.again"] = function(R)
            settle(R, function(db)
                db.log = db.log or {}
                db.log[#db.log + 1] = "gaps: M5 read; /reload to save"
                db.gapsStatus.H10 = true
            end)
        end,
        ["f.read"] = function(R)
            settle(R, function(db)
                db.log = db.log or {}
                db.log[#db.log + 1] = "gaps: fresh character readings done; /reload to save"
                db.gapsStatus.U1 = true
                db.gapsStatus.U2 = true
                db.gapsStatus.U4 = true
                db.gapsStatus.U12 = true
                db.gapsStatus.S2 = true
                db.gapsStatus.S3 = true
                db.gapsStatus.I12 = true
                db.gapsStatus.C5 = true
            end)
        end,
        ["f.reload"] = function(R)
            R.App.MarkReloaded()
            settle(R, function() end)
        end,
        ["f.era"] = function(R)
            settle(R, function(db)
                db.gapsStatus.S5 = true
            end)
        end,
        ["f.forever"] = function(R)
            settle(R, function(db)
                db.gapsStatus.S4 = true
            end)
        end,
    },
}
