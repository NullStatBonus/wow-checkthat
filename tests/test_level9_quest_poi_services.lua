local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever auto-accept sound plays the supplied sound kit", function()
    T.eq(W.withState(9, function(ctx, st)
        local before = #st.activeSounds
        PlayAutoAcceptQuestSound()
        ctx.character({ sounds = { autoAcceptQuestSoundKitID = 1234 } })
        PlayAutoAcceptQuestSound()
        ctx.character({ sounds = {} })
        PlayAutoAcceptQuestSound()
        return W.J(#st.activeSounds - before, (st.activeSounds[before + 1] or {}).kit)
    end, W.FOREVER), "returned [1|1234]")
end)

test("Forever clears future quest sound requests without stopping existing playback", function()
    W.withState(9, function(ctx, st)
        T.eq(QuestPOIGetQuestIDByIndex, nil)
        local before, chosen, empty = #st.activeSounds, nil, 0
        local sounds = { autoAcceptQuestSoundKitID = 1234, entryCounts = { [1234] = 2 } }
        ctx.character({ sounds = sounds })
        st.onChosen = function(name) chosen = name end
        st.onEmpty = function(name) if name == "ClearAutoAcceptQuestSound" then empty = empty + 1 end end
        ClearAutoAcceptQuestSound(nil)
        PlayAutoAcceptQuestSound()
        T.eq(select("#", ClearAutoAcceptQuestSound()), 0)
        T.eq(chosen, "ClearAutoAcceptQuestSound")
        ClearAutoAcceptQuestSound()
        T.eq(empty, 2)
        PlayAutoAcceptQuestSound()
        T.eq(#st.activeSounds, before + 1)
        T.eq(st.activeSounds[before + 1].kit, 1234)
        T.eq(ctx.character().sounds.entryCounts[1234], 2)
        ctx.character({ sounds = sounds })
        PlayAutoAcceptQuestSound()
        T.eq(#st.activeSounds, before + 2)
    end, W.FOREVER)
end)

W.finish()
