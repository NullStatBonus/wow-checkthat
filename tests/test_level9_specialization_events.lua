local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era explicit specialization switches report the player token", function()
    W.ok(9, function(ctx)
        local events = {}
        local f = CreateFrame("Frame")
        f:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
        f:SetScript("OnEvent", function(_, _, ...)
            events[#events + 1] = {
                n = select("#", ...), unit = ..., selected = C_SpecializationInfo.GetSpecialization(),
            }
        end)
        local function snapshot(selectedSpec, group)
            ctx.character({ talents = { selectedSpec = selectedSpec, groups = 2, activeGroup = group, tabs = {
                { id = 71, name = "Arms" }, { id = 72, name = "Fury" },
                { id = 73, name = "Protection", isUnlocked = false },
            } } })
        end
        snapshot(1, 1)
        snapshot(1, 1)
        snapshot(2, 1)
        snapshot(2, 1)
        snapshot(3, 1)
        snapshot(1, 2)
        snapshot(nil, 2)
        snapshot(1, 2)
        ctx.character({ talents = { activeGroup = 2, selectedSpec = 2, tabs = { {}, 72 } } })
        snapshot(1, 2)
        ctx.character({ talents = { activeGroup = 2, selectedSpec = 2, tabs = { {}, { id = 71 } } } })
        T.same(events, { { n = 1, unit = "player", selected = 2 } })
    end, W.ERA)
end)

W.finish()
