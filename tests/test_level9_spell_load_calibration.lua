-- CTProbe M16 measures request delivery in the listener's OnUpdate frame count.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " CTProbe M16 spell and quest load responses", function()
        W.final(function(ctx, st)
            local expected = sample(st, "M16")
            local frames, events = 0, {}
            local listener = CreateFrame("Frame")
            for event, registered in pairs(expected.registered) do
                T.eq(pcall(listener.RegisterEvent, listener, event), registered, event)
            end
            listener:SetScript("OnUpdate", function() frames = frames + 1 end)
            listener:SetScript("OnEvent", function(_, event, ...)
                local seen = events[event] or {}
                events[event] = seen
                seen[#seen + 1] = { args = { ... }, frame = frames }
            end)

            local spell = C_Spell.RequestLoadSpellData or RequestLoadSpellData
            local quest = C_QuestLog.RequestLoadQuestByID
            T.eq(select("#", spell(133)), expected.calls.requestSpell.result.n)
            T.eq(quest == nil, expected.calls.requestQuest.result.missing == true)
            if quest then T.eq(select("#", quest(1)), expected.calls.requestQuest.result.n) end
            T.same(events, {})
            ctx.advance(1)

            local measured = {}
            for event, captured in pairs(expected.events) do
                measured[event] = {}
                for i, response in ipairs(captured) do
                    measured[event][i] = { args = response.args, frame = response.frame }
                end
            end
            T.same(events, measured)
        end, client[2])
    end)
end

finish()
