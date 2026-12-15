local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, track in ipairs({"Vanilla", "Camelot"}) do
    local toc = W.FX .. "L9Environment/L9Environment_" .. track .. ".toc"
    test(track .. " addon calls restore their environment and preserve result slots", function()
        W.ok(9, function(ctx)
            local f, scope = ctx.ns.read, { Marker = "inner" }
            local original = getfenv(f)
            T.eq(select("#", pcallwithenv(f, scope, 4)), 5)
            local ok, value, hole, arg = pcallwithenv(f, scope, 4)
            T.ok(ok and value == "inner" and hole == nil and arg == 4)
            T.eq(getfenv(f), original)
            local err = {}
            local success, result = pcallwithenv(f, scope, 4, err)
            T.eq(success, false)
            T.eq(result, err)
            T.eq(getfenv(f), original)
            T.ok(pcallwithenv(ctx.ns.write, scope))
            T.eq(scope.Marker, "local")
            T.eq(rawget(original, "Marker"), nil)
            local ran = false
            local function outsideAddon() ran = true end
            pcallwithenv(outsideAddon, scope)
            T.eq(ran, false)
            T.eq(getfenv(outsideAddon), _G)
            setfenv(f, setmetatable({}, { __environment = false }))
            T.eq(pcall(pcallwithenv, f, scope), false)
            setfenv(f, original)
        end, toc)
    end)

    test(track .. " FrameXML logging flag is local to one client", function()
        W.ok(9, function()
            T.eq(C_Debug.FrameXMLDebug(), 0)
            T.eq(C_Debug.FrameXMLDebug(1), 1)
            T.eq(C_Debug.FrameXMLDebug(), 1)
            T.eq(C_Debug.FrameXMLDebug(0), 0)
            T.eq(C_Debug.FrameXMLDebug(), 0)
        end, toc)
    end)
end
W.finish()
