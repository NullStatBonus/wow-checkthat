local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Items", "System")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " M1 realm and calendar clocks agree through midnight", function()
        T.finally(H.snapshot())
        local surface = assert(H.clientSurface(name, "."))
        local expected = sample({ surface = surface }, "M1")
        local hour, minute = unpack(expected.localGameTime.v)
        local st = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = true,
            clock = { precise = true, epoch = 1763856000 + hour * 3600 + minute * 60 } }) -- Sunday, UTC
        local read = readers()
        T.eq(read("M1").calendarMinusGameMinutes, 0)
        st.character.set({ player = { realmOffsetMinutes = expected.gameMinusLocalMinutes,
            serverLocalOffsetSeconds = expected.serverLocalMinusTimeSeconds } })
        -- The probe stores the realm weekday but no date. Anchor it to this
        -- week, accounting for the realm clock crossing local midnight.
        local weekday = expected.calendarWeekdayRange
        T.ok(weekday >= 1 and weekday <= 7 and weekday % 1 == 0)
        local shift = math.floor((hour * 60 + minute + expected.gameMinusLocalMinutes) / 1440)
        st.now = 1 + (weekday - 1 - shift) * 86400
        -- GetServerTime precedes time(). Replay a one-second tick between calls
        -- only when observed, keeping the same-instant comparison exact.
        T.eq(GetServerTime(), time())
        if expected.serverMinusTimeSeconds == -1 then
            local serverTime = GetServerTime
            H.stub(_G, "GetServerTime", function()
                local result = serverTime()
                st.now = st.now + 1
                return result
            end)
        end
        T.same(read("M1"), expected)
        st.character.set({ player = { realmOffsetMinutes = -1, serverLocalOffsetSeconds = 0 } })
        st.now = 1 + 86400 - hour * 3600 - minute * 60
        T.same({ GetGameTime() }, { 23, 59 })
        T.eq(C_DateAndTime.GetCurrentCalendarTime().weekday, 1)
        st.now = st.now + 60
        T.same({ GetGameTime() }, { 0, 0 })
        T.eq(C_DateAndTime.GetCurrentCalendarTime().weekday, 2)
        st.now = st.now + 7 * 86400 - 60
        T.eq(C_Calendar.GetMonthInfo(0).month, 11)
        st.now = st.now + 60
        T.eq(C_Calendar.GetMonthInfo(0).month, 12)
        T.raises(function() st.character.set({ player = { realmOffsetMinutes = 1.5 } }) end, "realmOffsetMinutes")
        T.raises(function() st.character.set({ player = { serverLocalOffsetSeconds = math.huge } }) end, "serverLocalOffsetSeconds")
    end)

    test(name .. " I16 calendar month and pet journal counts", function()
        W.final(function(ctx, st)
            local expected = sample(st, "I16")
            local month = expected.month.rows[1]
            ctx.state({ calendar = { year = month.year, month = month.month } })

            local total, owned = unpack(expected.numPets.v)
            local pets = {}
            for i = 1, total do
                pets[i] = { speciesID = i, petID = i <= owned and ("BattlePet-" .. i) or nil }
            end
            ctx.state({ petJournal = { pets = pets } })

            T.same(readers()("I16"), expected, name .. " I16")
        end, toc)
    end)
end
W.finish()
