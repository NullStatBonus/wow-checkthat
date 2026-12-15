local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever returns nearby object coordinates keyed separately from creatures", function()
    T.eq(ok(9, function(ctx)
        local location = {
            closestObjects = { [42] = { x = 0.1, y = 0.2, distance = 3 } },
            closestUnits = { [42] = { x = 0.4, y = 0.5, distance = 6 } },
        }
        ctx.character({ location = location })
        local object = J(ClosestGameObjectPosition(42))
        local unit = J(ClosestUnitPosition(42))
        local missing = select("#", ClosestGameObjectPosition(43))
        location.closestObjects[42].distance = -1
        local valid = pcall(ctx.character, { location = location })
        local retained = J(ClosestGameObjectPosition(42)) == object
        ctx.character({ location = false })
        return J(object, unit, missing, valid, retained, select("#", ClosestGameObjectPosition(42)))
    end, W.FOREVER), "returned [0.1|0.2|3|0.4|0.5|6|0|false|true|0]")
end)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("an explicit player impulse emits a zero-payload event on " .. client, function()
        T.eq(ok(9, function(ctx)
            local payloadCounts = {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("PLAYER_IMPULSE_APPLIED")
            frame:SetScript("OnEvent", function(_, _, ...)
                payloadCounts[#payloadCounts + 1] = select("#", ...)
            end)
            ctx.character({ player = { impulseID = 1 } })
            ctx.character({ player = { impulseID = 1, moving = true } })
            local valid = pcall(ctx.character, { player = { impulseID = true } })
            ctx.character({ player = { impulseID = 2, moving = true } })
            ctx.character({ player = false })
            return J(table.concat(payloadCounts, ","), valid)
        end, client), "returned [0,0|false]")
    end)
end

test("Forever announces quest waypoint changes after applying quest state", function()
    T.eq(ok(9, function(ctx)
        local waypoints = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("WAYPOINT_UPDATE")
        frame:SetScript("OnEvent", function(_, _, ...)
            waypoints[#waypoints + 1] = J(select("#", ...), C_QuestLog.GetNextWaypoint(42))
        end)
        local quest = { id = 42, title = "Trace" }
        ctx.character({ quests = { quest } })
        quest.waypoint = { mapID = 84, x = 0.2, y = 0.3 }
        ctx.character({ quests = { quest } })
        quest.title = "Trace route"
        ctx.character({ quests = { quest } })
        quest.waypoint.x = 0.4
        ctx.character({ quests = { quest } })
        ctx.character({ quests = false })
        return table.concat(waypoints, ",")
    end, W.FOREVER), "returned [0|84|0.2|0.3,0|84|0.4|0.3,0]")
end)

W.finish()
