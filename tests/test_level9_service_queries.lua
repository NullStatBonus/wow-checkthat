local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever requests the active covenant's configured calling slots", function()
    T.eq(ok(9, function(ctx)
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("COVENANT_CALLINGS_UPDATED")
        f:SetScript("OnEvent", function(_, _, callings)
            local row = callings[3]
            seen[#seen + 1] = row and J(callings[1] == nil, row.questID, row.turninRequirementText) or "empty"
            callings[3] = nil
        end)
        C_CovenantCallings.RequestCallings()
        local slots = { [3] = { questID = 31, factionID = 22, icon = 70, numObjectives = 2, turninRequirementText = "Camp" } }
        ctx.state({ progression = { covenantID = 1,
            covenants = { { ID = 1, callingsUnlocked = true, callings = slots }, { ID = 2, callings = {} } } } })
        slots[3].questID = 99
        C_CovenantCallings.RequestCallings()
        ctx.advance(0)
        C_CovenantCallings.RequestCallings()
        ctx.advance(0)
        local hidden = C_Covenants.GetCovenantData(1).callings == nil
        ctx.state({ progression = { covenantID = 2, covenants = { { ID = 2, callings = {} } } } })
        C_CovenantCallings.RequestCallings()
        ctx.advance(0)
        return J(hidden, table.concat(seen, ","))
    end, W.FOREVER), "returned [true|true|31|Camp,true|31|Camp,empty]")
end)

test("Forever level conversions look up an explicit level and follower cap", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ progression = { levelSquish = {
            player = { [100] = 40 }, followersByCap = { [100] = { [90] = 30 }, [110] = { [90] = 33 } },
        } } })
        local api = C_LevelSquish
        local malformed = pcall(ctx.state, { progression = { levelSquish = { player = { [100] = -1 } } } })
        return J(api.ConvertPlayerLevel(100), api.ConvertPlayerLevel(99) == nil,
            api.ConvertFollowerLevel(90, 100), api.ConvertFollowerLevel(90, 110),
            api.ConvertFollowerLevel(90, 99) == nil, malformed)
    end, W.FOREVER), "returned [40|true|30|33|true|false]")
end)

test("Jailer tower queries read explicit state and local labels", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            local runType = Enum.JailersTowerType.UpperReaches
            ctx.state({ scenario = { jailersTowerTypeNames = { [runType] = "Upper Reaches" },
                jailersTower = { level = 5, groundFloor = false, lockedLayers = { [7] = "Come back later" } } } })
            local label = C_ScenarioInfo.GetJailersTowerTypeString(runType)
            if IsInJailersTower then
                return J(label, IsInJailersTower(), GetJailersTowerLevel(), IsOnGroundFloorInJailersTower(),
                    IsJailersTowerLayerTimeLocked(7), IsJailersTowerLayerTimeLocked(6) == nil)
            end
            return J(label, type(IsInJailersTower))
        end, client), client == W.ERA and "returned [Upper Reaches|nil]" or
            "returned [Upper Reaches|true|5|false|Come back later|true]")
    end
end)

test("Forever covenant choices require a changed ID in the supplied catalog", function()
    T.eq(ok(9, function(ctx)
        local events = W.watch("COVENANT_CHOSEN")
        local p = { covenants = { { ID = 1 }, { ID = 2 } } }
        for _, id in ipairs({1, 1, 2, 0, 3}) do
            p.covenantID = id
            ctx.state({ progression = p })
        end
        ctx.state({ progression = false })
        return table.concat(events, ",")
    end, W.FOREVER), "returned [COVENANT_CHOSEN|1,COVENANT_CHOSEN|2]")
end)

finish()
