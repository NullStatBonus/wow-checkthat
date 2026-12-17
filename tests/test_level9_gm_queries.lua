local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    local function gmTest(name, fn)
        test(client .. " GM: " .. name, function()
            T.finally(H.snapshot())
            local st = H.stubClient({client=assert(H.clientSurface(client, ".")), widgets=true,
                gameData=true, level8=true, level9=true, clock={start=1}})
            fn(st)
        end)
    end

    gmTest("acknowledging the current web survey clears a single-ticket fixture", function(st)
        local function setTicket(status, count)
            st.character.set({player={webTicket={ticketStatus=status, caseIndex=81, numTickets=count}}})
        end
        local function ticket() return st.character.get().player.webTicket end
        AcknowledgeSurvey(81)
        T.eq(ticket(), nil)
        setTicket(LE_TICKET_STATUS_SURVEY, 1)
        AcknowledgeSurvey(17)
        T.eq(ticket().caseIndex, 81)
        setTicket(LE_TICKET_STATUS_RESPONSE, 1)
        AcknowledgeSurvey(81)
        T.eq(ticket().ticketStatus, LE_TICKET_STATUS_RESPONSE)
        setTicket(LE_TICKET_STATUS_SURVEY, 2)
        AcknowledgeSurvey(81)
        T.eq(ticket().numTickets, 2)
        setTicket(LE_TICKET_STATUS_SURVEY, 1)
        AcknowledgeSurvey(81)
        AcknowledgeSurvey(81)
        T.eq(ticket(), false)
        local events = {}
        st.fireEvent = function(event, ...)
            events[#events+1] = {event, {n=select("#", ...), ...}}
        end
        GetWebTicket()
        st.advance(.01)
        T.same(events, {{"UPDATE_WEB_TICKET", {false, n=8}}})
    end)

    gmTest("report submission fixtures deliver only the submitted player GUID", function(st)
        local guid = "Player-1-00000002"
        local function submitted(player)
            local events = {}
            for _, event in ipairs(st.character.set({player=player})) do
                if event[1] == "PLAYER_REPORT_SUBMITTED" then events[#events+1] = event end
            end
            return events
        end
        T.same(submitted({}), {})
        T.same(submitted({reportSubmittedGUID=guid}), {{"PLAYER_REPORT_SUBMITTED", guid, n=2}})
        T.eq(st.character.get().player.reportSubmittedGUID, nil)
        T.same(submitted({reportSubmittedGUID=guid}), {{"PLAYER_REPORT_SUBMITTED", guid, n=2}})
        T.raises(function() submitted({reportSubmittedGUID=""}) end, "player.reportSubmittedGUID")
    end)
end

finish()
