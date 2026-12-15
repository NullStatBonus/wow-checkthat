local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era specialization unlearn records the index without abandoning the profession", function()
    T.eq(W.withState(9, function(ctx, st)
        ctx.character({
            skills = { { name = "Blacksmithing", id = 164, rank = 300, abandonable = true } },
            tradeskill = { name = "Blacksmithing", specialization = "Armorsmith" },
        })
        local state = st.character.state()
        local events = W.watch("SKILL_LINES_CHANGED", "TRADE_SKILL_UPDATE", "TRADE_SKILL_CLOSE")
        UnlearnSpecialization(0)
        UnlearnSpecialization("2")
        local ignored = state.unlearnSpecializationRequest == nil
        local returns = select("#", UnlearnSpecialization(2))
        UnlearnSpecialization(1.5)
        local result = W.J(ignored, returns, state.unlearnSpecializationRequest,
            (GetSkillLineInfo(1)), state.tradeskill.specialization, #events)
        ctx.character({ reset = true })
        return W.J(result, state.unlearnSpecializationRequest == nil)
    end, W.ERA), "returned [true|0|2|Blacksmithing|Armorsmith|0|true]")
end)

test("Forever leaves specialization unlearn on its unmodeled legacy surface", function()
    T.eq(W.withState(9, function(_, st)
        UnlearnSpecialization(2)
        return W.J(st.character.state().unlearnSpecializationRequest == nil)
    end, W.FOREVER), "returned [true]")
end)

W.finish()
