local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " legacy support records request types only", function()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client, ".")), widgets=true,
            gameData=true, level8=true, level9=true})
        local state = st.character.state()

        ReportBug()
        ReportSuggestion(false)
        T.eq(state.supportRequests, nil)

        st.character.set({player={webTicket={caseIndex=5, caseTitle="Web ticket remains open"}}})
        T.eq(select("#", GetGMTicket()), 0)
        T.eq(select("#", DeleteGMTicket()), 0)
        T.eq(select("#", GMResponseResolve()), 0)
        T.eq(select("#", ReportBug("Test bug description")), 0)
        T.eq(select("#", ReportSuggestion("Test suggestion description")), 0)
        ReportBug("Second test bug")
        T.same(state.supportRequests, {
            "GetGMTicket", "DeleteGMTicket", "GMResponseResolve", "ReportBug", "ReportSuggestion", "ReportBug",
        })
        T.eq(state.player.webTicket.caseIndex, 5)
        T.eq(st.character.forReload().supportRequests, nil)
        st.character.set({reset=true})
        T.eq(state.supportRequests, nil)
    end)
end

finish()
