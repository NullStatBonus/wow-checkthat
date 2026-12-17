local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("inferred legacy inspect talent reads only the ready matching target and known row", function(ctx)
    local target = { name = "Inspectee", class = "WARRIOR", guid = "Player-1-00000001", specializations = {
        { talents = { { id = 10, inspectResult = { n = 3, "Known", [3] = 2 } }, { id = 11 } } },
    } }
    ctx.character({ target = target })
    assert(GetInspectTalent(1, 1) == nil)
    NotifyInspect("target")
    assert(GetInspectTalent(1, 1) == nil)
    ctx.advance(0.01)
    local name, icon, rank = GetInspectTalent(1, 1)
    assert(select("#", GetInspectTalent(1, 1)) == 3 and name == "Known" and icon == nil and rank == 2)
    assert(GetInspectTalent(1, 2) == nil and GetInspectTalent(2, 1) == nil)
    assert(GetInspectTalent(1, 1, 1) == nil)
    target.guid = "Player-1-00000002"
    ctx.character({ target = target })
    assert(GetInspectTalent(1, 1) == nil)
    NotifyInspect("target")
    ctx.advance(0.01)
    assert(GetInspectTalent(1, 1) == "Known")
    ClearInspectPlayer()
    assert(GetInspectTalent(1, 1) == nil)
end, "returned []")

test("inferred PvP talent by specialization resolves the explicit index through the ID provider", function()
    W.ok(9, function(ctx)
        assert(GetPvpTalentInfoBySpecialization(71, 1) == nil)
        ctx.character({ traits = {
            pvpTalentInfo = { [17] = { name = "Guard", spellID = 52 } },
            pvpTalentIDsBySpecialization = { [71] = { [2] = 17 } },
        } })
        local id, name, icon, selected, available, spellID = GetPvpTalentInfoBySpecialization(71, 2)
        assert(select("#", GetPvpTalentInfoBySpecialization(71, 2)) == select("#", GetPvpTalentInfoByID(17)))
        assert(id == 17 and name == "Guard" and spellID == 52)
        assert(icon == nil and selected == nil and available == nil)
        assert(GetPvpTalentInfoBySpecialization(71, 1) == nil and GetPvpTalentInfoBySpecialization(72, 2) == nil)
        assert(GetPvpTalentInfoBySpecialization(71, 2, 1) == nil)
        T.raises(function()
            ctx.character({ traits = { pvpTalentIDsBySpecialization = { [71] = { [2] = 20 } } } })
        end, "known talent ID")
        assert(GetPvpTalentInfoBySpecialization(71, 2) == 17)
    end, W.FOREVER)
end)

W.finish()
