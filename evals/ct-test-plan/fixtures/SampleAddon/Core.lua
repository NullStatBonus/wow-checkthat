local addonName, ns = ...
SampleAddonDB = SampleAddonDB or { log = { entries = {} }, settings = { enabled = true } }

local function log(msg)
    table.insert(SampleAddonDB.log.entries, { text = "[sample] " .. msg })
end

function ns.FormatGold(copper)
    return math.floor((copper or 0) / 10000)
end

SLASH_SAMPLEADDON1 = "/sample"
SlashCmdList["SAMPLEADDON"] = function(msg)
    if msg == "debug on" then
        log("debug on")
    elseif msg == "alert" then
        log("alert shown")
    elseif msg == "testsettings on" then
        log("test settings enabled")
    elseif msg == "testsettings off" then
        log("settings restored")
    end
end

if CheckThat and CheckThat.Report then
    CheckThat.Report("SampleAddon", "version", 10200)
end
if CheckThat and CheckThat.Entry then
    CheckThat.Entry("SampleAddon", "formatGold", ns.FormatGold)
end
if CheckThat and CheckThat.Commands then
    CheckThat.Commands("SampleAddon", { "/sample" })
end
