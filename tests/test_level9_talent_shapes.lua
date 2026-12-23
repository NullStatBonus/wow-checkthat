local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era legacy talent APIs return the Vanilla shim tuple and miss shapes", function()
    W.final(function(ctx)
        ctx.character({ talents = { tabs = { {
            id = 361, name = "Beast Mastery", description = "", icon = 132164,
            background = "HunterBeastMastery", talents = { {
                id = 1381, name = "Improved Aspect of the Monkey", icon = 132159,
                tier = 2, column = 2, rank = 0, maxRank = 5,
            } },
        } } } })
        local function tuple(...) return { n = select("#", ...), ... } end
        T.same(tuple(GetTalentTabInfo(1)), { n = 8, 361, "Beast Mastery", "", 132164, 0, "HunterBeastMastery", 0, true })
        T.same(tuple(GetTalentTabInfo(0)), { n = 8, [1] = 0, [5] = 0, [7] = 0, [8] = true })
        T.same(tuple(GetTalentInfo(1, 1)), { n = 12, "Improved Aspect of the Monkey", 132159, 2, 2, 0, 5, true, 0, true, false, false, 1381 })
        T.same(tuple(GetTalentInfo(1, 2)), { n = 1 })

        ctx.character({ talents = { tabs = { {
            id = 361, name = "Beast Mastery", isUnlocked = false, talents = { {
                id = 1381, rank = 2, preview = 1, maxRank = 5, exceptional = true, hasGoldBorder = true,
                prereqs = { { tier = 1, column = 1, rank = 3 } },
            }, { tier = 1, column = 1, rank = 2, preview = 1, maxRank = 5 } },
        } } } })
        T.same(tuple(select(7, GetTalentTabInfo(1))), { n = 2, 2, false })
        T.same(tuple(select(7, GetTalentInfo(1, 1))), { n = 6, false, 3, true, true, true, 1381 })
    end, W.ERA)
end)

W.both("specialization fields include spent and preview points before trailing unlock", function(ctx)
    ctx.character({ talents = { tabs = { {
        id = 361, name = "Tree", icon = 132164, background = "TreeArt", isUnlocked = false,
        talents = { { rank = 2, preview = 1 }, { rank = 3 } },
    } } } })
    T.eq(W.J(C_SpecializationInfo.GetSpecializationInfo(1)), "361|Tree||132164|nil|nil|5|TreeArt|1|false")
    T.eq(W.J(C_SpecializationInfo.GetSpecializationInfo(4)), "0|nil|nil|nil|nil|nil|0|nil|0|true")
end, "returned []")

test("Forever archived Rogue details stay absent at the active pin", function()
    W.withRealData()
    local build = H.measuredValues("forever")["C_SpecializationInfo.GetSpecializationInfo"]["1"].build
    W.final(function(ctx, st)
        T.eq(build, "1.60.1.71427")
        T.eq(st.surface.build, "1.60.1.71619")
        ctx.character({ player = { class = "ROGUE" } })
        local spec = C_SpecializationInfo.GetSpecializationInfo
        T.eq(W.J(spec(1)), "0|nil|nil|nil|nil|nil|0|nil|0|true")
        ctx.character({ player = { class = "WARRIOR" } })
        T.ok(spec(1) ~= 1488)
        ctx.character({ player = { class = "ROGUE" }, talents = { tabs = { { id = 51, name = "Fixture" } } } })
        T.eq(spec(1), 51)
    end, W.FOREVER)
end)

test("Forever archived Rogue details do not leak to a different class or override a fixture", function()
    W.withRealData("1.60.1.71309")
    local rows = H.measuredValues("forever")
    local build = rows["C_SpecializationInfo.GetSpecializationInfo"]["1"].build
    W.final(function(ctx, st)
        -- Replay the captured catalog and rebuild its exact-build detail index.
        T.eq(build, "1.60.1.71427")
        H.stub(st.surface, "build", build)
        W.FAKE_MEASURED(st, { ["C_SpecializationInfo.GetSpecializationInfo"] = rows["C_SpecializationInfo.GetSpecializationInfo"] })
        ctx.character({ player = { class = "ROGUE" } })
        local spec = C_SpecializationInfo.GetSpecializationInfo
        T.eq(W.J(spec(1)), "1488|Rogue||626005|DAMAGER|4|0|nil|0|true")
        T.eq(W.J(spec(2)), "0|nil|nil|nil|nil|nil|0|nil|0|true")
        ctx.character({ player = { class = "WARRIOR" } })
        T.ok(spec(1) ~= 1488)
        ctx.character({ player = { class = "ROGUE" }, talents = { tabs = { { id = 51, name = "Fixture" } } } })
        T.eq(spec(1), 51)
    end, W.FOREVER)
end)

W.finish()
