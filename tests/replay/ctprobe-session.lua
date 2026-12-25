-- Hooks for plans/ctprobe-session.yaml: what !CTProbeSession writes in the game, so the automatic steps settle in the fake client.
local function settle(R, key)
    R.env.CTProbeSessionDB = R.env.CTProbeSessionDB or { status = {} }
    R.env.CTProbeSessionDB.status[key] = true
    local a = R.App.AutoSettle()
    assert(a and a.verdict == "pass", "the step passes: " .. tostring(a and a.verdict))
end
return {
    action = {
        ["s.tests"] = function(R) settle(R, "tests") end,
        ["s.combat"] = function(R) settle(R, "combat") end,
        ["s.reload"] = function(R) R.App.MarkReloaded(); settle(R, "reload") end,
    },
}
