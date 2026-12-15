local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")
local classes = { [1] = "WARRIOR", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST", [8] = "MAGE" }

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " S3 specialization catalogs and talent trees", function()
        W.withRealData("1.60.1.71309")
        W.final(function(ctx, st)
            local read = readers()
            sample(st, "S3", function(expected)
                ctx.character({ player = { class = assert(classes[expected.classID]) } })
                T.same(read("S3"), expected)
            end)
        end, toc)
    end)
end

test("Era S5 fresh-character talent availability and exceptional flags", function()
    W.withRealData("1.60.1.71309")
    W.final(function(ctx, st)
        local read = readers()
        sample(st, "S5", function(expected)
            local class = assert(({ [1] = "WARRIOR", [10] = "HUNTER" })[expected.level])
            ctx.character({ player = { class = class, level = expected.level } })
            T.same(read("S5"), expected)
        end)
    end, W.ERA)
end)

test("Era calibrated catalogs keep their scope and explicit talent state", function()
    W.withRealData("1.60.1.71309")
    local unmatched = H.recordedData("era", nil, "1.15.9.0")
    T.eq(unmatched and unmatched.talentCalibration, nil)
    W.final(function(ctx)
        ctx.character({ player = { class = "WARRIOR", level = 1 } })
        local query = { specializationIndex = 1, talentIndex = 1 }
        T.eq(select("#", GetSpecializationInfoForClassID(1, 1)), 9)
        T.eq(select("#", C_SpecializationInfo.GetSpecializationInfo(1)), 10)
        T.eq(select("#", GetTalentPrereqs(1, 1)), 3)
        local idle = C_SpecializationInfo.GetTalentInfo(query)
        T.eq(idle.meetsPrereq, true)
        idle.name = "Local mutation"
        T.eq(C_SpecializationInfo.GetTalentInfo(query).name, "Deep Wounds")
        ctx.character({ player = { level = 2 } })
        T.eq(C_SpecializationInfo.GetTalentInfo(query).meetsPrereq, nil)
        ctx.character({ player = { class = "MAGE" } })
        T.eq(C_SpecializationInfo.GetTalentInfo(query), nil)
        T.eq(GetNumTalents(1), 0)

        ctx.character({ player = { class = "WARRIOR", level = 1 }, talents = { tabs = { {
            name = "Test tree", talents = { { name = "Test talent", rank = 2, maxRank = 3 } },
        } } } })
        T.eq(select(2, C_SpecializationInfo.GetSpecializationInfo(1)), "Test tree")
        T.eq(GetNumTalents(1), 1)
        local talent = C_SpecializationInfo.GetTalentInfo(query)
        T.eq(talent.name, "Test talent")
        T.eq(talent.rank, 2)
        T.eq(select("#", GetTalentPrereqs(1, 1)), 0)
    end, W.ERA)
end)

test("Era explicit recordings take precedence over the bundled talent trees", function()
    W.withRealData("1.60.1.71309")
    local dir = W.tmpTree({
        ["era-traits.json"] = [[{"traits":{"tabs":{"1":{"name":"Custom tree","talents":[{"name":"Custom talent"}]}}}}]],
    })
    T.finally(function() os.execute("rm -rf " .. dir) end)
    W.final(function()
        T.eq(GetTalentTabInfo(1), "Custom tree")
        T.eq(GetTalentInfo(1, 1), "Custom talent")
    end, W.ERA, { recordings = dir })
end)

W.finish()
