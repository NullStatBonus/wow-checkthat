-- Observe normal player actions only. Never load a panel or inspect macro contents.
local ns = select(2, ...)
local G = ns.gaps
local frame = CreateFrame("Frame")
local build, elapsed, before, sawLoad, wasOpen
local function stop()
    frame:UnregisterAllEvents()
    frame:SetScript("OnUpdate", nil)
    build = nil
end

local function panel(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.25 then return end
    elapsed = 0
    local f = MacroFrame
    if not f or f:IsForbidden() then return end
    if not f:IsShown() then wasOpen = false; return end
    if wasOpen or f:GetParent() ~= UIParent or not (before or sawLoad) then return end
    local loaded, finished = C_AddOns.IsAddOnLoaded("Blizzard_MacroUI")
    if not loaded or not finished then return end
    if CheckThat.Report("CTProbe", "macroPanel", 1) then
        CTProbeDB.foreverPlan.macros = { loadedBefore = before, loadedAfter = loaded, finished = finished,
            sawLoad = sawLoad, parent = "UIParent", shown = true }
        frame:SetScript("OnUpdate", nil)
        frame:UnregisterEvent("ADDON_LOADED")
    end
end

local function run(event, info)
    stop()
    if event ~= "start" or info.plan ~= "Forever selection and Macros" then return end
    build = G.refreshBuild()
    if build ~= "1.60.1.71427" then return end
    elapsed, sawLoad = 0, false
    before = C_AddOns.IsAddOnLoaded("Blizzard_MacroUI")
    wasOpen = MacroFrame and not MacroFrame:IsForbidden() and MacroFrame:IsShown()
    local saved = CTProbeDB.foreverPlan
    if type(saved) ~= "table" or saved.runId ~= info.runId then
        saved = { build = build, runId = info.runId }
        CTProbeDB.foreverPlan = saved
    end
    if not saved.yellow then frame:RegisterEvent("PLAYER_TARGET_CHANGED") end
    if not saved.macros then
        frame:RegisterEvent("ADDON_LOADED")
        frame:SetScript("OnUpdate", panel)
    end
    CheckThat.Report("CTProbe", "clientVersion", 71427)
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_LOGIN" then
        frame:UnregisterEvent(event)
        if G.refreshBuild() == "1.60.1.71427" and CheckThat and CheckThat.OnRun and CheckThat.Report then
            CheckThat.OnRun("CTProbe", run)
        end
    elseif event == "ADDON_LOADED" then
        if name == "Blizzard_MacroUI" then sawLoad = true end
    elseif event == "PLAYER_TARGET_CHANGED" then
        local ok, row = pcall(G.planYellow, build)
        if ok and row and CheckThat.Report("CTProbe", "yellowNPC", 1) then
            CTProbeDB.foreverPlan.yellow = row
            frame:UnregisterEvent(event)
        end
    end
end)
