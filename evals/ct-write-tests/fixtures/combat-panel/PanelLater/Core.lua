-- PanelLater shows a panel with /panel. In combat it waits and shows the panel when combat ends.
local panel = CreateFrame("Frame", "PanelLaterFrame", UIParent)
panel:SetSize(120, 60)
panel:SetPoint("CENTER")
panel:Hide()

local waiting = false
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:SetScript("OnEvent", function()
    if waiting then
        waiting = false
        panel:Show()
    end
end)

SLASH_PANELLATER1 = "/panel"
SlashCmdList["PANELLATER"] = function()
    if InCombatLockdown() then
        waiting = true
        print("PanelLater: the panel opens after combat.")
    else
        panel:Show()
    end
end
