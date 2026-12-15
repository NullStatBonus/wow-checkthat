local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era talent inspection reads the ready unit and pet snapshots", function()
    W.ok(9, function(ctx)
        ctx.character({
            talents = { tabs = { { talents = { { id = 10, name = "Local", rank = 2 } } } } },
            target = { name = "Inspectee", class = "WARRIOR",
                specializations = { { talents = { { id = 20, name = "Inspected", rank = 1 } } } },
                pet = { specializations = { { talents = { { id = 30, name = "Inspected pet" } } } } },
            },
        })
        local query = { specializationIndex = 1, talentIndex = 1, groupIndex = 1 }
        local function talent() return C_SpecializationInfo.GetTalentInfo(query) end
        assert(talent().talentID == 10)
        query.isInspect = true
        assert(talent() == nil)
        NotifyInspect("target")
        assert(talent() == nil)
        ctx.advance(0.01)
        assert(talent().talentID == 20 and talent().rank == 1 and talent().name == "Inspected")
        query.target = "player"
        assert(talent() == nil)
        query.target = "target"
        query.isPet = true
        assert(talent().talentID == 30)
        query.talentIndex = 2
        assert(talent() == nil)
        query.talentIndex = 1
        ClearInspectPlayer()
        assert(talent() == nil)
    end, W.ERA)
end)

W.finish()
