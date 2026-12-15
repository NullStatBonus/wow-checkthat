local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("callback flag follows documented events on " .. client, function()
        T.eq(W.ok(9, function()
            local callback = C_EventUtils.IsCallbackEvent
            return W.J(callback("MINIMAP_PING"), callback("BAG_UPDATE"), callback("NO_SUCH_EVENT"),
                callback("CLASS_TALENTS_SWITCH_TO_LOADOUT_BY_INDEX"))
        end, client), client == W.ERA and "returned [true|false|false|false]" or "returned [true|false|false|true]")
    end)
end

test("Era indexed mismatch ignores keys and returns the first unequal position", function()
    T.eq(W.ok(9, function()
        local first = C_TableUtil.FindIndexedMismatch
        local shared = {}
        return W.J(first({shared, false, 3}, {shared, true, 4}), first({1}, {1, 2}),
            first({1, 2}, {1}), first({a = true}, {a = false}) == nil,
            first({shared}, {shared}) == nil, first({{}}, {{}}), (pcall(first, {}, false)))
    end, W.ERA), "returned [2|2|2|true|true|1|false]")
end)

test("original event manifests retain validity without callback metadata", function()
    local open = io.open
    H.stub(io, "open", function(path, ...)
        if type(path) == "string" and path:find("tools/events/era.json", 1, true) then
            local f = assert(open(path))
            local data = f:read("*a")
            f:close()
            data = data:gsub('"revision": %d+,', ""):gsub(', "callback": true', "")
            return { read = function() return data end, close = function() end }
        end
        return open(path, ...)
    end)
    T.eq(W.ok(9, function()
        return W.J(C_EventUtils.IsEventValid("MINIMAP_PING"), C_EventUtils.IsCallbackEvent("MINIMAP_PING"))
    end, W.ERA), "returned [true|false]")
end)

finish()
