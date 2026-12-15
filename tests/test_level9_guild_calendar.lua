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

W.finish()
