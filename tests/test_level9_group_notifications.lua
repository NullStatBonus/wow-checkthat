local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("arena cooldown notifications follow spectator cooldown changes by unit", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            local seen = {}
            local f = CreateFrame("Frame")
            f:RegisterEvent("UNIT_ARENA_COOLDOWNS_UPDATE")
            f:SetScript("OnEvent", function(_, _, unit)
                local start = C_Commentator.GetPlayerCooldownInfoByUnit(unit, 51)
                seen[#seen + 1] = J(unit, start)
            end)
            local function set(spectating, start, second)
                local function player(unit, time)
                    return { unitToken = unit, cooldowns = time and { [51] = { startTime = time, duration = 7 } } or {} }
                end
                ctx.state({ commentator = { spectating = spectating,
                    teams = { { players = { player("arena1", start), player("arena2", second) } } } } })
            end
            set(false, 1, 1)
            set(true, 2, 1)
            set(true, 2, 1)
            set(true, nil, 4)
            set(false, 5, 5)
            return table.concat(seen, ",")
        end, client), "returned [arena1|2,arena1|nil,arena2|4]")
    end
end)

test("social queue refreshes changed groups and counts new queue IDs", function()
    T.eq(ok(9, function(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("SOCIAL_QUEUE_UPDATE")
        f:SetScript("OnEvent", function(_, _, guid, added)
            local groups = C_SocialQueue.GetAllGroups(true, true)
            seen[#seen + 1] = J(guid, added, #groups)
        end)
        local function set(count, canJoin)
            local groups, queues = {}, {}
            if count then
                for i = 1, count do queues[i] = { clientID = i } end
                groups[1] = { groupGUID = "Party-1-1", canJoin = canJoin, queues = queues }
            end
            ctx.character({ social = { groups = groups, quickJoinSupported = true, quickJoinEnabled = true } })
        end
        set(1, true)
        set(1, true)
        set(2, true)
        set(2, false)
        set(nil)
        return table.concat(seen, ",")
    end, W.FOREVER), "returned [Party-1-1|1|1,Party-1-1|1|1,Party-1-1|nil|1,Party-1-1|nil|0]")
end)

test("active battlefield refreshes when entering or leaving the active queue", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            local seen = {}
            local active = C_PvP.IsActiveBattlefield or InActiveBattlefield
            local f = CreateFrame("Frame")
            f:RegisterEvent("UPDATE_ACTIVE_BATTLEFIELD")
            f:SetScript("OnEvent", function(_, _, ...)
                seen[#seen + 1] = J(select("#", ...), active())
            end)
            local function set(status)
                ctx.character({ pvp = { queues = { { status = status, mapName = "Warsong Gulch" } } } })
            end
            set("queued")
            set("active")
            set("active")
            LeaveBattlefield()
            ctx.advance(0)
            return table.concat(seen, ",")
        end, client), "returned [0|true,0|false]")
    end
end)

finish()
