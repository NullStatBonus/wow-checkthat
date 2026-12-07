-- Hooks for plans/collect-session.yaml: what CTProbe writes in the game, so the automatic steps settle in the fake client.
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
        ["s1.version"] = function(R)
            settle(R, function(db)
                db.version = 19
            end)
        end,
        ["s1.addons"] = function(R)
            settle(R, function()
                for _, n in ipairs({ "CTProbeGameTypes", "CTProbeDepADB", "CTProbeDepBDB", "CTProbeQuirks", "CTEarlyDB" }) do R.env[n] = R.env[n] or {} end
            end)
        end,
        ["s1.parts"] = function(R)
            settle(R, function(db)
                db.collect = { stage = 15, running = false }
                db.gapsStatus.U3 = true
            end)
        end,
        ["s1.companions"] = function(R)
            settle(R, function(db)
                db.gapsStatus.H1 = true
                db.gapsStatus.H2 = true
                db.gapsStatus.H7 = true
                db.gapsStatus.H10 = true
            end)
        end,
        ["s2.targets"] = function(R)
            settle(R, function(db)
                db.gapsStatus.U6 = true
                db.gapsStatus.U6_friendly = true
                db.gapsStatus.U6_hostile = true
                db.gapsStatus.U6_dead = true
            end)
        end,
        ["s2.tapped"] = function(R)
            settle(R, function(db)
                db.gapsStatus.U6_tapped = true
            end)
        end,
        ["s3.cast"] = function(R)
            settle(R, function(db)
                db.gapsStatus.U8 = true
                db.gapsStatus.U8_succeeded = true
                db.gapsStatus.U10 = true
                db.gapsStatus.U10_buff = true
            end)
        end,
        ["s4.repair"] = function(R)
            settle(R, function(db)
                db.gapsStatus.I3 = true
                db.gapsStatus.I3_repair = true
            end)
        end,
        ["s5.bank"] = function(R)
            settle(R, function(db)
                db.gapsStatus.I7 = true
            end)
        end,
        ["s5.gossip"] = function(R)
            settle(R, function(db)
                db.gapsStatus.I13 = true
            end)
        end,
        ["s6.map"] = function(R)
            settle(R, function(db)
                db.gapsStatus.W22 = true
                db.gapsStatus.W22_open = true
            end)
        end,
        ["s6.panels"] = function(R)
            settle(R, function(db)
                db.gapsStatus.W6 = true
                db.gapsStatus.W6_ReputationFrame = true
                db.gapsStatus.W6_FriendsFrame = true
                db.gapsStatus.W6_SpellBookFrame = true
            end)
        end,
        ["s7.hover"] = function(R)
            settle(R, function(db)
                db.gapsStatus.W17 = true
                db.gapsStatus.W17_hover = true
            end)
        end,
        ["s7.chat"] = function(R)
            settle(R, function(db)
                db.gapsStatus.W18 = true
                db.gapsStatus.W18_open = true
            end)
        end,
        ["s8.loot"] = function(R)
            settle(R, function(db)
                db.gapsStatus.I9 = true
            end)
        end,
        ["s8.cursor"] = function(R)
            settle(R, function(db)
                db.gapsStatus.I10 = true
            end)
        end,
        ["s9.breath"] = function(R)
            settle(R, function(db)
                db.gapsStatus.I18 = true
                db.gapsStatus.I18_BREATH = true
            end)
        end,
        ["s10.chat"] = function(R)
            settle(R, function(db)
                db.gapsStatus.C7 = true
            end)
        end,
        ["s10.reload"] = function(R)
            R.App.MarkReloaded()
            settle(R, function(db)
                db.gapsStatus.H3 = true
                db.gapsStatus.H5 = true
            end)
        end,
    },
}
