-- Drive the probe's real listener with the two 71427 actions in reverse order.
local function settle(R)
    local result = R.App.AutoSettle()
    assert(result and result.verdict == "pass", R.step.id)
end
return { action = {
    ["forever.macros"] = function(R)
        local frame, panel, loaded = {}, {}, false
        function frame:RegisterEvent() end
        function frame:UnregisterEvent() end
        function frame:UnregisterAllEvents() end
        function frame:SetScript(key, fn) self[key] = fn end
        function panel:IsForbidden() return false end
        function panel:IsShown() return loaded end
        function panel:GetParent() return frame end
        local env = setmetatable({
            CTProbeDB = {}, CheckThat = R.env.CheckThat, UIParent = frame, MacroFrame = panel,
            CreateFrame = function() return frame end,
            C_AddOns = { IsAddOnLoaded = function() return loaded, loaded end },
        }, { __index = _G })
        local probe = assert(loadfile("tools/ctprobe/CTProbe/ForeverPlan.lua"))
        setfenv(probe, env)("CTProbe", { gaps = {
            refreshBuild = function() return "1.60.1.71427" end,
            planYellow = function() return { targetReaction = { n = 1, v = { 4 } } } end,
        } })
        frame:OnEvent("PLAYER_LOGIN")
        frame:OnEvent("PLAYER_TARGET_CHANGED")
        assert(not R.App.AutoSettle(), "the NPC cannot pass Macros")
        loaded = true
        frame:OnEvent("ADDON_LOADED", "Blizzard_MacroUI")
        frame:OnUpdate(0.3)
        settle(R)
    end,
    ["forever.yellow"] = settle,
} }
