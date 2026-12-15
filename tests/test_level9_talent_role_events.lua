local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era talent snapshots report a change in the active group's explicit role", function()
    W.ok(9, function(ctx)
        local events = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("TALENT_GROUP_ROLE_CHANGED")
        f:SetScript("OnEvent", function(_, _, ...)
            local index, role = ...
            events[#events + 1] = { n = select("#", ...), index = index, role = role, query = GetTalentGroupRole(index) }
        end)
        local function snapshot(arms, protection, protectionRole, activeGroup)
            ctx.character({ talents = { groups = 2, activeGroup = activeGroup, tabs = {
                { name = "Arms", role = "DAMAGER", talents = { { name = "A", rank = arms, maxRank = 5 } } },
                { name = "Protection", role = protectionRole, talents = { { name = "B", rank = protection, maxRank = 5 } } },
            } } })
        end
        snapshot(2, 0, "TANK", 1)
        snapshot(2, 1, "TANK", 1)
        snapshot(2, 3, "TANK", 1)
        snapshot(2, 3, "TANK", 1)
        snapshot(4, 3, "TANK", 2)
        snapshot(4, 5, nil, 2)
        T.same(events, { { n = 2, index = 1, role = "TANK", query = "TANK" } })
    end, W.ERA)
end)

W.finish()
