-- Explicit unit and movement snapshots drive the documented client notifications.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local J, ok, watch = W.J, W.ok, W.watch

for _, toc in ipairs({W.ERA, W.FOREVER}) do
    test("forbidden nameplate uses its own events and requires explicit lookup", function()
        T.eq(ok(9, function(ctx)
            local found
            local watcher = CreateFrame("Frame")
            watcher:RegisterEvent("FORBIDDEN_NAME_PLATE_CREATED")
            watcher:SetScript("OnEvent", function(_, _, frame) found = frame end)
            local changes = watch("FORBIDDEN_NAME_PLATE_UNIT_ADDED", "FORBIDDEN_NAME_PLATE_UNIT_REMOVED",
                "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED")
            local plate = {name = "Scout", guid = "Creature-0-0-0-0-1-0000000001", forbidden = true}
            ctx.character({nameplates = {plate}})
            local visible = C_NamePlate.GetNamePlateForUnit("nameplate1", true)
            local query = J(visible ~= nil and visible == found, visible and visible:IsForbidden(),
                C_NamePlate.GetNamePlateForUnit("nameplate1") == nil,
                #C_NamePlate.GetNamePlates(), #C_NamePlate.GetNamePlates(true))
            ctx.character({nameplates = {plate}})
            plate.forbidden = false
            ctx.character({nameplates = {plate}})
            local ordinary = C_NamePlate.GetNamePlateForUnit("nameplate1")
            ctx.character({nameplates = {}})
            return J(query, ordinary ~= nil and ordinary ~= visible, table.concat(changes, ","))
        end, toc), "returned [true|true|true|0|1|true|FORBIDDEN_NAME_PLATE_UNIT_ADDED|nameplate1,FORBIDDEN_NAME_PLATE_UNIT_REMOVED|nameplate1,NAME_PLATE_UNIT_ADDED|nameplate1,NAME_PLATE_UNIT_REMOVED|nameplate1]")
    end)
end

test("Forever glide signals follow the effective state and skip duplicate snapshots", function()
    T.eq(ok(9, function(ctx)
        local events = watch("PLAYER_CAN_GLIDE_CHANGED", "PLAYER_IS_GLIDING_CHANGED")
        ctx.character({location = {canGlide = true}})
        ctx.character({location = {gliding = true}})
        ctx.character({location = {gliding = true, canGlide = false, forwardSpeed = 12}})
        local moving = J(C_PlayerInfo.GetGlidingInfo())
        ctx.character({location = {canGlide = true}})
        ctx.character({location = false})
        return J(moving, C_PlayerInfo.GetGlidingInfo(), table.concat(events, ","))
    end, W.FOREVER), "returned [true|true|12|false|PLAYER_CAN_GLIDE_CHANGED|true,PLAYER_IS_GLIDING_CHANGED|true,PLAYER_IS_GLIDING_CHANGED|false,PLAYER_CAN_GLIDE_CHANGED|false]")
end)

test("Era glide fixtures do not enable the unavailable flight mode", function()
    T.eq(ok(9, function(ctx)
        local events = watch("PLAYER_CAN_GLIDE_CHANGED", "PLAYER_IS_GLIDING_CHANGED")
        ctx.character({location = {gliding = true}})
        ctx.character({location = false})
        return J(type(C_PlayerInfo.GetGlidingInfo), #events)
    end, W.ERA), "returned [nil|0]")
end)

W.finish()
