local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("guild news refreshes only for changed calendar guild rows", function(ctx)
    local seen, frame = {}, CreateFrame("Frame")
    frame:RegisterEvent("CALENDAR_UPDATE_GUILD_EVENTS")
    frame:SetScript("OnEvent", function(_, _, ...)
        local event = C_Calendar.GetGuildEventInfo(1)
        seen[#seen + 1] = W.J(select("#", ...), C_Calendar.GetNumGuildEvents(), event and event.title)
    end)
    local day = { { event = { title = "Gather", calendarType = "GUILD_EVENT" } },
        { event = { title = "Personal", calendarType = "PLAYER" } } }
    local calendar = { days = { ["2027-01-02"] = day } }
    ctx.state({ calendar = calendar })
    day[2].event.title = "Private"
    ctx.state({ calendar = calendar })
    day[1].event = { title = "News", calendarType = "GUILD_ANNOUNCEMENT" }
    ctx.state({ calendar = calendar })
    ctx.state({ calendar = calendar })
    ctx.state({ calendar = false })
    ctx.state({ calendar = false })
    return table.concat(seen, ",")
end, "returned [0|1|Gather,0|1|News,0|0|nil]")

W.both("calendar pending transitions coexist with guild updates and alarms", function(ctx)
    local seen = W.watch("CALENDAR_ACTION_PENDING", "CALENDAR_UPDATE_GUILD_EVENTS", "CALENDAR_EVENT_ALARM")
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CALENDAR_ACTION_PENDING")
    frame:SetScript("OnEvent", function(_, _, pending)
        T.eq(C_Calendar.IsActionPending(), pending)
    end)
    local calendar = { actionPending = true, days = { ["2026-05-01"] = {
        { event = { title = "Gather", calendarType = "GUILD_EVENT" } },
    } }, alarm = { title = "Gather", hour = 0, minute = 15 } }
    ctx.state({ calendar = calendar })
    T.eq(ctx.state().calendar.alarm, nil)
    calendar.alarm = nil
    ctx.state({ calendar = calendar })
    ctx.state({ calendar = false })
    return table.concat(seen, ",")
end, "returned [CALENDAR_UPDATE_GUILD_EVENTS,CALENDAR_ACTION_PENDING|true,CALENDAR_EVENT_ALARM|Gather|0|15,"
    .. "CALENDAR_UPDATE_GUILD_EVENTS,CALENDAR_ACTION_PENDING|false]")

W.both("calendar errors keep numeric counts distinct from player names", function(ctx)
    local seen = W.watch("CALENDAR_UPDATE_ERROR", "CALENDAR_UPDATE_ERROR_WITH_COUNT", "CALENDAR_UPDATE_ERROR_WITH_PLAYER_NAME")
    local function report(value) ctx.state({ calendar = { updateError = value } }) end
    report({ errorReason = "BUSY" })
    report({ errorReason = "LIMIT", count = 0 })
    report({ errorReason = "UNKNOWN", playerName = "Scout" })
    T.eq(ctx.state().calendar.updateError, nil)
    return table.concat(seen, ",")
end, "returned [CALENDAR_UPDATE_ERROR|BUSY,CALENDAR_UPDATE_ERROR_WITH_COUNT|LIMIT|0,"
    .. "CALENDAR_UPDATE_ERROR_WITH_PLAYER_NAME|UNKNOWN|Scout]")

W.both("invalid calendar replies do not replace the pending snapshot", function(ctx)
    ctx.state({ calendar = { actionPending = true } })
    for _, invalid in ipairs({
        { actionPending = 0 }, { alarm = { title = "Raid", hour = 24, minute = 0 } },
        { alarm = { title = "Raid", hour = 21, minute = -1 } },
        { updateError = { errorReason = "X", count = 5, playerName = "Scout" } },
        { updateError = { count = 5 } }, { updateError = { errorReason = "X", count = -1 } },
    }) do
        T.raises(function() ctx.state({ calendar = invalid }) end, "calendar")
    end
    return C_Calendar.IsActionPending()
end, "returned [true]")

W.finish()
