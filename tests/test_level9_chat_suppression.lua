local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("chat suppression and regional alerts deliver only their documented notifications", function(ctx)
    local common = { "ALERT_REGIONAL_CHAT_DISABLED", "NOTIFY_CHAT_SUPPRESSED" }
    local foreverOnly = { "CHAT_REGIONAL_SEND_FAILED", "ALERT_AGE_VERIFICATION_RESTRICTED" }
    local frame = CreateFrame("Frame")
    local events = {}
    frame:SetScript("OnEvent", function(_, event, ...)
        events[#events + 1] = { event, select("#", ...) }
    end)
    for _, event in ipairs(common) do frame:RegisterEvent(event) end
    local forever = select(4, GetBuildInfo()) == 16001
    if forever then
        for _, event in ipairs(foreverOnly) do frame:RegisterEvent(event) end
    end
    local function notify(event, text)
        ctx.state({ incomingChat = { distribution = event, text = text } })
    end
    T.raises(function() notify(common[1], "Unexpected payload") end, "takes no payload")
    T.same(events, {})
    local expected = {}
    for _, event in ipairs(common) do
        notify(event)
        expected[#expected + 1] = { event, 0 }
    end
    for _, event in ipairs(foreverOnly) do
        if forever then
            notify(event)
            expected[#expected + 1] = { event, 0 }
        else
            T.raises(function() notify(event) end, "supported distribution")
        end
    end
    notify(common[2])
    expected[#expected + 1] = { common[2], 0 }
    T.same(events, expected)
end, "returned []", nil, true)

W.finish()
