local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    test(client .. " legacy GM survey records requests only with a fixture", function()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client, ".")), widgets=true,
            gameData=true, level8=true, level9=true})
        local state = st.character.state()
        GMSurveyAnswerSubmit(1, 2, "")
        GMSurveyCommentSubmit("Ignored")
        GMSurveySubmit()
        T.eq(state.gmSurveyRequests, nil)

        st.character.set({player={gmSurveyQuestions={
            {text="Was the reply clear?", answers={"Yes", "No"}},
            {text="Additional information"},
        }}})
        GMSurveyAnswerSubmit(3, 1, "")
        GMSurveyAnswerSubmit(1, 2, "")
        GMSurveyAnswerSubmit(1, -1, "")
        GMSurveyAnswerSubmit(1, "0", "")
        GMSurveyAnswerSubmit(1, 1, false)
        GMSurveyCommentSubmit(false)
        T.eq(state.gmSurveyRequests, nil)
        T.eq(select("#", GMSurveyAnswerSubmit(1, 0, "")), 0)
        GMSurveyAnswerSubmit(1, 1, "Partly")
        T.eq(select("#", GMSurveyCommentSubmit("Test comment")), 0)
        T.eq(select("#", GMSurveySubmit()), 0)
        T.same(state.gmSurveyRequests, {
            {question=1, rank=0, comment=""},
            {question=1, rank=1, comment="Partly"},
            {comment="Test comment"},
            {submit=true},
        })
        T.eq(GMSurveyQuestion(1), "Was the reply clear?")
        T.eq(st.character.forReload().gmSurveyRequests, nil)
        st.character.set({reset=true})
        T.eq(state.gmSurveyRequests, nil)
    end)
end

finish()
