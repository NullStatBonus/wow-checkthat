-- CTProbe M16 measures request delivery in the listener's OnUpdate frame count.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " CTProbe M16 spell and quest load responses", function()
        W.final(function(ctx, st)
            local expected, build = sample(st, "M16")
            -- 71427 observed a slower quest response. Do not impose that delay on cached requests.
            if build == "1.60.1.71427" and expected.events.QUEST_DATA_LOAD_RESULT[1].frame == 5 then
                ctx.character({ quests = { loadFrames = { [1] = 5 } } })
            end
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

test("Forever quest response timing is per request and survives a fixture change", function()
    W.final(function(ctx)
        local listener, events, frame = CreateFrame("Frame"), {}, 0
        listener:RegisterEvent("QUEST_DATA_LOAD_RESULT")
        listener:SetScript("OnUpdate", function() frame = frame + 1 end)
        listener:SetScript("OnEvent", function(_, _, id, ok)
            events[#events + 1] = { id, ok, frame }
        end)
        local request = C_QuestLog.RequestLoadQuestByID
        local delays = { [1] = 5, [2] = 2, [3] = 0 }
        ctx.character({ quests = { loadFrames = delays } })
        delays[1] = 1
        request(1)
        request(2)
        request(3)
        ctx.character({ quests = {} })
        request(4)
        T.same(events, {})
        ctx.advance(5 / 32)
        T.same(events, { { 3, true, 0 }, { 4, true, 0 }, { 2, true, 2 } })
        ctx.advance(1)
        T.same(events, { { 3, true, 0 }, { 4, true, 0 }, { 2, true, 2 }, { 1, true, 5 } })
        for _, bad in ipairs({ true, { [0] = 1 }, { -1 }, { 1.5 }, { "1" } }) do
            T.raises(function() ctx.character({ quests = { loadFrames = bad } }) end, "loadFrames")
        end
    end, W.BOTH[2][2])
end)

finish()
