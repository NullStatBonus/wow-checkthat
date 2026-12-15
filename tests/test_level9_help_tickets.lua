local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    local function helpTest(name, fn)
        test(client .. " help: " .. name, function()
            T.finally(H.snapshot())
            local st = H.stubClient({client=assert(H.clientSurface(client,".")), widgets=true,
                gameData=true, level8=true, level9=true, clock={start=1}})
            fn(st)
        end)
    end

    helpTest("quick-ticket and restoration status transitions", function(st)
        local function flags()
            return {GMQuickTicketSystemEnabled(), GMQuickTicketSystemThrottled(), GMItemRestorationButtonEnabled()}
        end
        T.same(flags(), {})
        local state = {gmQuickTicketEnabled=true, gmQuickTicketThrottled=false, gmItemRestorationEnabled=true}
        local function queueEvents(spec)
            local out = {}
            for _, row in ipairs(st.character.set(spec)) do
                if row[1]:find("QUICK_TICKET", 1, true) or row[1] == "ITEM_RESTORATION_BUTTON_STATUS" then
                    out[#out+1] = {row[1], row.n or #row}
                end
            end
            return out
        end
        T.same(queueEvents({player=state}), {
            {"QUICK_TICKET_SYSTEM_STATUS",1}, {"QUICK_TICKET_THROTTLE_CHANGED",1}, {"ITEM_RESTORATION_BUTTON_STATUS",1},
        })
        T.same(flags(), {true,false,true})
        T.same(queueEvents({player=state}), {})
        state.gmQuickTicketThrottled = true
        state.gmItemRestorationEnabled = false
        T.same(queueEvents({player=state}), {{"QUICK_TICKET_THROTTLE_CHANGED",1},{"ITEM_RESTORATION_BUTTON_STATUS",1}})
        T.same(flags(), {true,true,false})
        T.raises(function() st.character.set({player={gmQuickTicketThrottled=0}}) end, "player.gmQuickTicketThrottled")
        T.same(flags(), {true,true,false})
    end)

    helpTest("GM player information replies only to fixture matches", function(st)
        local events = {}
        st.fireEvent = function(event, ...) events[#events+1] = {event, ...} end
        st.character.set({player={gmClient=true, gmPlayerInfo={["Tester-Realm"]="Details"}}})
        GMRequestPlayerInfo("Unknown")
        GMRequestPlayerInfo("Tester-Realm")
        T.same(events, {})
        st.advance(.01)
        T.same(events, {{"GM_PLAYER_INFO","Tester-Realm","Details"}})
        T.raises(function() st.character.set({player={gmPlayerInfo={Tester=false}}}) end, "player.gmPlayerInfo")
    end)

    helpTest("survey server reply consumes the matching fixture once", function(st)
        local events = {}
        st.fireEvent = function(event, ...) events[#events+1] = {event, n=select("#", ...)} end
        local moment = Enum.SurveyDeliveryMoment.ProfessionTable
        C_WowSurvey.TriggerSurveyServe(moment)
        st.advance(.01)
        T.same(events, {})
        st.character.set({player={surveyDeliveryMoment=moment}})
        C_WowSurvey.TriggerSurveyServe(Enum.SurveyDeliveryMoment.ChestLooted)
        C_WowSurvey.TriggerSurveyServe(moment)
        C_WowSurvey.TriggerSurveyServe(moment)
        T.same(events, {})
        st.advance(.01)
        T.same(events, {{"SURVEY_DELIVERED",n=0}})
        T.raises(function() st.character.set({player={surveyDeliveryMoment=99}}) end, "player.surveyDeliveryMoment")

        if client == "forever" then
            moment = Enum.SurveyDeliveryMoment.BattlegroundEnd
            st.character.set({player={surveyDeliveryMoment=moment}})
            C_WowSurvey.TriggerSurveyServe(moment)
            st.advance(.01)
            T.same(events, {{"SURVEY_DELIVERED",n=0},{"SURVEY_DELIVERED",n=0}})
        else
            T.raises(function() st.character.set({player={surveyDeliveryMoment=7}}) end, "player.surveyDeliveryMoment")
        end
    end)
end

finish()
