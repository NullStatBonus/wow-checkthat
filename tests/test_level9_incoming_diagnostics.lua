local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("incoming client diagnostics preserve the offender, call and repeated warning", function(ctx)
    local seen = W.watch("LUA_WARNING", "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED")
    local message = "Interface/AddOns/Example/Model.lua:-1: insecure scripts exceeded execution limit for addon Example"
    ctx.state({ incomingWarning = message })
    ctx.state({ incomingForbidden = { addon = "Example", call = "UseAction()" } })
    ctx.state({ incomingWarning = message })
    local badText = pcall(ctx.state, { incomingWarning = 1 })
    local badCall = pcall(ctx.state, { incomingForbidden = { addon = "Example" } })
    local extra = pcall(ctx.state, { incomingForbidden = { addon = "Example", call = "X", event = "PLAYER_LOGIN" } })
    return W.J(#seen, seen[1] == "LUA_WARNING|" .. message, seen[2], seen[3] == seen[1], badText, badCall, extra)
end, "returned [3|true|ADDON_ACTION_FORBIDDEN|Example|UseAction()|true|false|false|false]")

W.finish()
