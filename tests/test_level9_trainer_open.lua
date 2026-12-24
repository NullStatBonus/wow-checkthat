local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test("OpenTrainer opens only a staged trainer once on " .. toc, function()
        T.eq(W.final(function(ctx, st)
            local chosen, missing = 0, 0
            st.onChosen = function(name) if name == "OpenTrainer" then chosen = chosen + 1 end end
            st.onEmpty = function(name) if name == "OpenTrainer" then missing = missing + 1 end end
            local events = W.watch("TRAINER_SHOW", "TRAINER_CLOSED", "PLAYER_MONEY", "TRAINER_UPDATE")
            local frame, seen = CreateFrame("Frame")
            frame:RegisterEvent("TRAINER_SHOW")
            frame:SetScript("OnEvent", function(_, _, ...)
                seen = W.J(select("#", ...), ctx.character().trainer.open, (GetTrainerServiceInfo(1)))
                OpenTrainer()
            end)
            OpenTrainer()
            ctx.character({ trainer = { open = false, services = {
                { name = "Fire", category = "available", cost = 50 },
            } } })
            OpenTrainer(nil)
            local closed = ctx.character().trainer.open == false and #events == 0
            local n = select("#", OpenTrainer())
            local category = ctx.character().trainer.services[1].category
            CloseTrainer()
            OpenTrainer()
            frame:UnregisterAllEvents()
            -- Blizzard's trainer panel sets its filters as it opens, before the watcher hears TRAINER_SHOW.
            while events[1] == "TRAINER_UPDATE" do table.remove(events, 1) end
            return W.J(closed, n, seen, category, table.concat(events, ","), GetNumTrainerServices(), chosen, missing)
        end, toc), "returned [true|0|0|true|Fire|available|TRAINER_SHOW,TRAINER_CLOSED|0|2|3]")
    end)
end

W.finish()
