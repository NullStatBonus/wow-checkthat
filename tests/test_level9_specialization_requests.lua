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

test("Forever does not infer a specialization without a configured target", function()
    T.eq(W.withState(9, function(_, st)
        UnlearnSpecialization(2)
        return W.J(st.character.state().unlearnSpecializationRequest == nil)
    end, W.FOREVER), "returned [true]")
end)

test("Forever records the requested player or pet specialization without changing either", function()
    W.withState(9, function(ctx, st)
        ctx.character({
            talents = { selectedSpec = 1, tabs = { { id = 62, name = "Arcane" }, { id = 63, name = "Fire" } } },
            pet = { name = "Fox", specializations = { { id = 74, name = "Ferocity" } } },
        })
        local events = W.watch("PLAYER_TALENT_UPDATE", "PET_BAR_UPDATE")
        UnlearnSpecialization(2, true)
        UnlearnSpecialization(1, "pet")
        UnlearnSpecialization(1, false, nil)
        T.eq(ctx.character().unlearnSpecializationRequest, nil)
        T.eq(select("#", UnlearnSpecialization(2, false)), 0)
        T.same(ctx.character().unlearnSpecializationRequest, { specIndex = 2, isPet = false })
        UnlearnSpecialization(1, true)
        T.same(ctx.character().unlearnSpecializationRequest, { specIndex = 1, isPet = true })
        T.eq(ctx.character().talents.selectedSpec, 1)
        T.eq(ctx.character().pet.specializations[1].id, 74)
        T.same(events, {})
        T.eq(st.character.forReload().unlearnSpecializationRequest, nil)
    end, W.FOREVER)
end)

W.finish()
