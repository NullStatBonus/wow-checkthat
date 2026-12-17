-- Author recorder. Do nothing until requested, even with a paused research run in CTProbeDB.
local addon, ns = ...
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if (...) ~= addon then return end
        self:UnregisterEvent(event)
        CTProbeDB = CTProbeDB or {}
        CTProbeDB.armed = nil
    else
        ns.handleRecorderEvent(event, ...)
    end
end)

function ns.say(message)
    print("|cff66ccffCTProbe|r " .. message)
end

local recording, timing
local function behavior()
    if timing then return end
    timing = true
    ns.measureBehavior()
    local sample, ticks = CTProbeDB.measure, 0
    sample.build = table.concat({ GetBuildInfo() }, " ")
    frame:SetScript("OnUpdate", function() ticks = ticks + 1 end)
    ns.measureTimers(sample, function() return ticks end, GetTimePreciseSec or GetTime, function()
        frame:SetScript("OnUpdate", nil)
        timing = false
        ns.say("Timer readings complete. Use /reload to save.")
    end)
end

SLASH_CTPROBE1 = "/ctp"
SlashCmdList.CTPROBE = function(msg)
    if not CTProbeDB then return end
    if msg == "behavior" then return behavior() end
    if msg == "record" or msg:match("^record%s") then
        if not recording then
            ns.registerRecorderEvents(frame)
            recording = true
        end
        if ns.recordCommand(msg) then return end
    end
    ns.say("Use /ctp record, /ctp record <call>, /ctp record arm, /ctp record status or /ctp behavior.")
end
