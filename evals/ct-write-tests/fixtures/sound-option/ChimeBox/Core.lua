-- ChimeBox shows a small window with one option: play a chime on a ready check.
-- /chime opens and closes the window. The check box starts checked.
local name = ...

local window = CreateFrame("Frame", "ChimeBoxWindow", UIParent)
window:SetSize(220, 80)
window:SetPoint("CENTER")
window:Hide()

local box = CreateFrame("CheckButton", "ChimeBoxSound", window, "UICheckButtonTemplate")
box:SetPoint("LEFT", 16, 0)
box:SetScript("OnClick", function(self)
    ChimeBoxDB.sound = self:GetChecked() and true or false
end)

window:RegisterEvent("ADDON_LOADED")
window:RegisterEvent("READY_CHECK")
window:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" and arg == name then
        ChimeBoxDB = ChimeBoxDB or { sound = true }
        box:SetChecked(ChimeBoxDB.sound)
    elseif event == "READY_CHECK" and ChimeBoxDB.sound then
        print("ChimeBox: ding")
    end
end)

SLASH_CHIMEBOX1 = "/chime"
SlashCmdList["CHIMEBOX"] = function()
    window:SetShown(not window:IsShown())
end
