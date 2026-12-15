local _, test, T, finish, H = dofile("tests/harness.lua")()

for _, client in ipairs({"era", "forever"}) do
    test(client .. " shared survey choices drive count, labels and zero-based replies", function()
        T.finally(H.snapshot())
        local st = H.stubClient({client=assert(H.clientSurface(client, ".")), widgets=true,
            gameData=true, level8=true, level9=true})
        local answers = {"No", "Partly", "Yes"}
        local questions = {{text="Clear?"}, {text="Helpful?"}}
        st.character.set({player={gmSurveyQuestions=questions, gmSurveyAnswers=answers}})
        answers[1] = "Changed"
        local chosen, missing
        st.onChosen = function(name) chosen = name end
        st.onEmpty = function(name) missing = name end
        T.eq(GMSurveyNumAnswers(), 3)
        T.eq(chosen, "GMSurveyNumAnswers")
        T.eq(GMSurveyAnswer(1, 1), "No")
        T.eq(GMSurveyAnswer(2, 3), "Yes")
        T.eq(GMSurveyAnswer(3, 1), nil)
        T.eq(GMSurveyAnswer(1, 4), nil)
        GMSurveyAnswerSubmit(2, 3, "")
        GMSurveyAnswerSubmit(2, 2, "")
        T.same(st.character.state().gmSurveyRequests, {{question=2,rank=2,comment=""}})
        T.eq(select("#", GMSurveyNumAnswers(1)), 0)
        T.eq(missing, "GMSurveyNumAnswers")
        for _, bad in ipairs({false, {}, {[2]="Yes"}, {"Yes", 2}}) do
            T.raises(function()
                st.character.set({player={gmSurveyQuestions=questions, gmSurveyAnswers=bad}})
            end, "gmSurveyAnswers")
        end
        T.raises(function()
            st.character.set({player={gmSurveyAnswers={"No"}, gmSurveyQuestions={{text="Clear?", answers={"Yes"}}}}})
        end, "gmSurveyAnswers")
        T.eq(GMSurveyNumAnswers(), 3)
        st.character.set({player={gmSurveyQuestions={{text="Clear?", answers={"Yes"}}}}})
        missing = nil
        T.eq(select("#", GMSurveyNumAnswers()), 0)
        T.eq(missing, "GMSurveyNumAnswers")
        T.eq(GMSurveyAnswer(1, 1), "Yes")
    end)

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
