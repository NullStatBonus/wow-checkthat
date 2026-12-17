-- Stock panel commands use the existing load and eligibility checks.
local _, test, T, finish, H = dofile("tests/harness.lua")()

local function foreverSource()
    local source = H.uiSourceDir("forever")
    if not source then return end
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    return st
end

test("Forever calendar command honors the game rule before requesting its panel", function()
    local st = foreverSource()
    if not st then return end
    T.eq(st.installedFrom["SlashCmdList.CALENDAR"], "blizzard-ui")
    local disabled, loaded, calls = true, false, {}
    H.stub(C_GameRules, "IsGameRuleActive", function(rule)
        T.eq(rule, Enum.GameRule.IngameCalendarDisabled)
        return disabled
    end)
    H.stub(C_AddOns, "IsAddOnLoaded", function(name)
        T.eq(name, "Blizzard_Calendar")
        return loaded
    end)
    H.stub(_G, "Calendar_LoadUI", function() calls[#calls + 1] = "load"; loaded = true end)
    H.stub(_G, "Calendar_Toggle", function() calls[#calls + 1] = "toggle" end)
    SlashCmdList.CALENDAR("")
    T.same(calls, {})
    disabled = false
    SlashCmdList.CALENDAR("")
    SlashCmdList.CALENDAR("")
    T.same(calls, {"load", "toggle", "toggle"})
end)

test("Forever guild finder command honors the trial account restriction", function()
    local st = foreverSource()
    if not st then return end
    T.eq(st.installedFrom["SlashCmdList.GUILDFINDER"], "blizzard-ui")
    local limited, opened, errors = true, 0, {}
    H.stub(_G, "GameLimitedMode_IsActive", function() return limited end)
    H.stub(UIErrorsFrame, "AddMessage", function(_, message) errors[#errors + 1] = message end)
    H.stub(_G, "ToggleGuildFinder", function() opened = opened + 1 end)
    SlashCmdList.GUILDFINDER("")
    T.same(errors, {ERR_RESTRICTED_ACCOUNT_TRIAL})
    T.eq(opened, 0)
    limited = false
    SlashCmdList.GUILDFINDER("")
    T.eq(opened, 1)
end)

test("Forever recruit command honors the stock system-enabled query", function()
    local st = foreverSource()
    if not st then return end
    T.eq(st.installedFrom["SlashCmdList.RAF"], "blizzard-ui")
    local enabled, opened = false, 0
    H.stub(C_RecruitAFriend, "IsSystemEnabled", function() return enabled end)
    H.stub(_G, "ToggleRAFPanel", function() opened = opened + 1 end)
    SlashCmdList.RAF("")
    T.eq(opened, 0)
    enabled = true
    SlashCmdList.RAF("")
    T.eq(opened, 1)
end)

finish()
