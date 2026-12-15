local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    test(client .. " legacy GM survey reads and help gates", function()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client, ".")), widgets=true,
            gameData=true, level8=true, level9=true})
        T.eq(GMSurveyQuestion(1), nil)
        T.eq(GMSurveyAnswer(1, 1), nil)
        T.eq(GMEuropaTicketsEnabled(), nil)

        st.character.set({player={
            gmSurveyQuestions={
                {text="Was your problem solved?", answers={"Yes", "No"}},
                {text="Was the reply clear?", answers={"Yes"}},
            },
            gmEuropaBugsEnabled=true,
            gmEuropaComplaintsEnabled=false,
            gmEuropaSuggestionsEnabled=false,
            gmEuropaTicketsEnabled=true,
        }})
        T.eq(GMSurveyQuestion(2), "Was the reply clear?")
        T.eq(GMSurveyAnswer(1, 2), "No")
        T.eq(GMSurveyAnswer(2, 1), "Yes")
        T.eq(GMSurveyAnswer(2, 2), nil)
        T.eq(GMSurveyAnswer(1, 0), nil)
        T.eq(GMSurveyQuestion(3), nil)
        T.eq(GMEuropaBugsEnabled(), true)
        T.eq(GMEuropaComplaintsEnabled(), false)
        T.eq(GMEuropaSuggestionsEnabled(), false)
        T.eq(GMEuropaTicketsEnabled(), true)

        T.raises(function()
            st.character.set({player={gmSurveyQuestions={{text="Question", answers={false}}}}})
        end, "player.gmSurveyQuestions")
        T.raises(function()
            st.character.set({player={gmEuropaTicketsEnabled=1}})
        end, "player.gmEuropaTicketsEnabled")
    end)
end

finish()
