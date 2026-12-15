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

W.finish()
