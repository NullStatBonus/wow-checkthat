local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever profession positions point to skill indices, including both trailing nils", function()
    W.ok(9, function(ctx)
        ctx.character({ professions = {
            prof1 = { index = 6, name = "Mining", skillLine = 186 },
            prof2 = { index = 7, name = "Engineering" },
            cooking = { name = "Cooking" },
        } })
        T.eq(W.J(GetProfessions()), "6|7|nil|nil|5|nil|nil")
        T.eq(select("#", GetProfessionInfo(1)), 0)
        T.eq(select("#", GetProfessionInfo(2)), 0)
        T.eq(GetProfessionInfo(6), "Mining")
        T.eq(GetProfessionInfo(7), "Engineering")
        T.eq(GetProfessionInfo(5), "Cooking")
        C_SkillInfo.AbandonSkill(186)
        T.eq(W.J(GetProfessions()), "nil|7|nil|nil|5|nil|nil")
        T.eq(select("#", GetProfessionInfo(6)), 0)
    end, W.FOREVER)
end)

test("Forever profession indices must be unique even with default positions", function()
    W.ok(9, function(ctx)
        ctx.character({ professions = { secondary4 = { name = "Fourth" }, secondary5 = { name = "Fifth" } } })
        T.eq(W.J(GetProfessions()), "nil|nil|nil|nil|nil|6|7")
        for _, index in ipairs({ 0, -1, 1.5, "1", 2 }) do
            T.eq(pcall(ctx.character, { professions = { prof1 = { index = index }, prof2 = {} } }), false)
        end
        T.eq(GetProfessionInfo(7), "Fifth")
    end, W.FOREVER)
end)

test("Era skill headers omit description and missing rows preserve result positions", function()
    W.ok(9, function(ctx)
        ctx.character({ skills = { { name = "Professions", header = true }, { name = "Mining", rank = 50, max = 50, description = "Ore" } } })
        T.eq(W.J(GetSkillLineInfo(1)), "Professions|1|1|0|0|0|0|nil|nil|nil|0|0")
        T.eq(W.J(GetSkillLineInfo(2)), "Mining|nil|nil|50|0|0|50|nil|nil|nil|0|0|Ore")
        T.eq(W.J(GetSkillLineInfo(0)), "nil|nil|nil|0|0|0|0|nil|nil|nil|0|0|nil")
        T.eq(select("#", GetProfessions()), 0)
    end, W.ERA)
end)

W.both("creature type includes numeric identity for players and configured pets", function(ctx)
    T.eq(W.J(UnitCreatureType("player")), "Humanoid|7")
    ctx.character({ pet = { name = "Cat", creatureType = "Beast" },
        target = { name = "Wolf", creatureType = "Localized", creatureTypeID = 1 } })
    T.eq(W.J(UnitCreatureType("pet")), "Beast|1")
    T.eq(W.J(UnitCreatureType("target")), "Localized|1")
end, "returned []")

W.both("missing questgiver active titles still have a completion flag", function(ctx)
    T.eq(W.J(GetActiveTitle(1)), "nil|false")
    ctx.character({ questgiver = { active = { { title = "Delivery", completable = true } } } })
    T.eq(W.J(GetActiveTitle(1)), "Delivery|true")
    T.eq(W.J(GetActiveTitle(2)), "nil|false")
end, "returned []")

test("Era idle crafting and invalid faction index preserve empty fields", function()
    W.ok(9, function(ctx)
        T.eq(W.J(GetCraftDisplaySkillLine()), "nil|0|0")
        local missing = "nil|nil|1|0|0|0|nil|nil|nil|nil|nil|nil|nil"
        T.eq(W.J(GetFactionInfo(0)), missing)
        T.eq(W.J(GetFactionInfoByID(0)), missing)
        ctx.character({ reputation = { factions = { { name = "Alliance", id = 469, header = true } } },
            auras = { player = { { name = "Aspect", spellId = 13163, source = "player" } } } })
        T.eq(select("#", GetFactionInfo(1)), 16)
        T.eq(select("#", GetFactionInfoByID(469)), 16)
        T.eq(select("#", UnitAura("player", 1)), 15)
        T.eq(select("#", UnitBuff("player", 1)), 15)
    end, W.ERA)
end)

W.finish()
