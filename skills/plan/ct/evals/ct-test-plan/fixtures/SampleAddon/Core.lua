local addonName, ns = ...
local function log(msg)
    table.insert(SampleAddonDB.log.entries, { msg = msg, text = msg })
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, loaded)
    if loaded == addonName then
        SampleAddonDB = SampleAddonDB or { log = { entries = {} }, settings = { enabled = true } }
        if SampleAddonDB.testing then log("[sample] settings loaded") end
    end
end)

function ns.FormatGold(copper)
    return math.floor((copper or 0) / 10000)
end

local banner = CreateFrame("Frame", nil, UIParent)
banner:SetSize(200, 32)
banner:SetPoint("CENTER")
local label = banner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
label:SetPoint("CENTER")
label:SetSize(180, 24)
label:SetText("Sample alert")
banner:Hide()
ns.banner = banner

SLASH_SAMPLEADDON1 = "/sample"
SlashCmdList["SAMPLEADDON"] = function(msg)
    if msg == "debug on" then
        log("[sample] debug on")
    elseif msg == "dismiss" then
        banner:Hide()
        log("[sample] alert dismissed")
    elseif msg == "testsettings on" then
        SampleAddonDB.testing = true
        log("[sample] test settings enabled")
    elseif msg == "testsettings off" then
        SampleAddonDB.testing = nil
        log("[sample] settings restored")
    elseif msg == "alert" then
        banner:Show()
        log("[sample] alert shown")
    end
end

if CheckThat and CheckThat.Report then
    CheckThat.Report("SampleAddon", "version", 10200)
end
if CheckThat and CheckThat.Entry then
    CheckThat.Entry("SampleAddon", "version", function() return 10200 end)
    CheckThat.Entry("SampleAddon", "testing", function() return SampleAddonDB.testing == true end)
    CheckThat.Entry("SampleAddon", "display", function() return banner:IsShown() and label:GetText() end)
    CheckThat.Entry("SampleAddon", "formatGold", ns.FormatGold)
end
if CheckThat and CheckThat.Commands then
    CheckThat.Commands("SampleAddon", { "/sample" })
end
