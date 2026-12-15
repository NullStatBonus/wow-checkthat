local _, test, T, finish, H = dofile("tests/harness.lua")()

test("Era legacy GM feedback records request types for enabled forms", function()
    T.finally(H.snapshot())
    local st = H.stubClient({client=assert(H.clientSurface("era", ".")), widgets=true,
        gameData=true, level8=true, level9=true})
    local state = st.character.state()

    GMSubmitBug("Bug")
    GMSubmitSuggestion("Suggestion")
    T.eq(state.supportRequests, nil)

    st.character.set({player={gmEuropaBugsEnabled=true, gmEuropaSuggestionsEnabled=false}})
    GMSubmitBug(false)
    GMSubmitSuggestion("Suggestion")
    T.eq(state.supportRequests, nil)
    T.eq(select("#", GMSubmitBug("Bug")), 0)

    st.character.set({player={gmEuropaSuggestionsEnabled=true}})
    GMSubmitSuggestion()
    T.eq(select("#", GMSubmitSuggestion("Suggestion")), 0)
    st.character.set({player={gmEuropaBugsEnabled=true, gmEuropaSuggestionsEnabled=true, gmQuickTicketThrottled=true}})
    GMSubmitBug("Busy")
    GMSubmitSuggestion("Busy")
    T.same(state.supportRequests, {"GMSubmitBug", "GMSubmitSuggestion"})
    T.eq(st.character.forReload().supportRequests, nil)
end)

test("Forever omits Era legacy GM feedback functions", function()
    T.finally(H.snapshot())
    H.stubClient({client=assert(H.clientSurface("forever", ".")), widgets=true,
        gameData=true, level8=true, level9=true})
    T.eq(GMSubmitBug, nil)
    T.eq(GMSubmitSuggestion, nil)
end)

for _, client in ipairs({"era", "forever"}) do
    test(client .. " GM lag reports record only the request type", function()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client, ".")), widgets=true,
            gameData=true, level8=true, level9=true})
        local state = st.character.state()

        GMReportLag()
        GMReportLag("Loot")
        GMReportLag(STATIC_CONSTANTS.STATIC_CONSTANTS)
        GMReportLag(7)
        GMReportLag(2.5)
        T.eq(state.supportRequests, nil)

        for _, name in ipairs({"Loot", "AuctionHouse", "Mail", "Chat", "Movement", "Spell"}) do
            T.eq(select("#", GMReportLag(assert(STATIC_CONSTANTS[name]))), 0)
        end
        T.same(state.supportRequests, {
            "GMReportLag", "GMReportLag", "GMReportLag", "GMReportLag", "GMReportLag", "GMReportLag",
        })
    end)
end

finish()
