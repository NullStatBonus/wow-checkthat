local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local readers = W.probeReaders("Unit")

test("Forever S4 trait tree mappings and ordered node lists", function()
    W.withRealData("1.60.1.71309")
    W.final(function(_, st)
        sample(st, "S4", function(expected)
            for _, spec in ipairs(expected.specs) do
                T.eq(C_ClassTalents.GetTraitTreeForSpec(spec.specID), spec.treeID)
            end
            for _, tree in ipairs(expected.trees) do
                local nodes = C_Traits.GetTreeNodes(tree.treeID)
                T.same(nodes, tree.nodeList.v[1])
                nodes[1] = 1
                T.same(C_Traits.GetTreeNodes(tree.treeID), tree.nodeList.v[1])
            end
        end)
    end, W.FOREVER)
end)

test("Forever S6 specialization counts", function()
    W.withRealData("1.60.1.71309")
    W.final(function(_, st)
        T.same(readers()("S6"), sample(st, "S6"))
    end, W.FOREVER)
end)

test("Forever S13 trait tree hash", function()
    W.withRealData("1.60.1.71309")
    W.final(function(ctx, st)
        sample(st, "S13", function(expected, sourceBuild)
            -- The archived 71309 Mage recording predates the explicit class ID.
            local archivedMage = sourceBuild == "1.60.1.71309" and expected.classID == nil
            local classID = assert(archivedMage and 8 or expected.classID, "S13 capture has no class ID")
            local _, token = GetClassInfo(classID)
            ctx.character({ player = { class = assert(token) } })
            local function check()
                local actual = readers()("S13")
                if archivedMage then actual.classID = nil end
                T.same(actual, expected)
            end
            check()
            for _, row in ipairs(expected.hashes) do
                local hash = C_Traits.GetTreeHash(row.treeID)
                hash[1] = -1
            end
            check()
        end)
    end, W.FOREVER)
end)

test("Forever trait calibration preserves fixture trees and scope", function()
    W.withRealData("1.60.1.71309")
    local unmatched = H.recordedData("forever", nil, "1.60.1.0")
    T.eq(unmatched and unmatched.traitCalibration, nil)
    W.final(function(ctx)
        T.same(C_Traits.GetTreeNodes(99999), {})
        T.eq(C_Traits.GetTreeHash(99999), nil)
        ctx.character({ traits = { trees = { [1112] = { nodes = {}, hash = {} }, [1114] = { nodes = { 3, 1 }, hash = { 7 } } } } })
        T.same(C_Traits.GetTreeNodes(1112), {})
        T.same(C_Traits.GetTreeHash(1112), {})
        T.same(C_Traits.GetTreeNodes(1114), { 3, 1 })
        T.same(C_Traits.GetTreeHash(1114), { 7 })
    end, W.FOREVER)
end)

test("Forever explicit recording takes precedence for its trait tree", function()
    W.withRealData("1.60.1.71309")
    local dir = W.tmpTree({
        ["forever-traits.json"] = [[{"traits":{"specs":{"1482":{"classID":8,"index":1,"treeID":1112,"nodes":{"99":{}}}}}}]],
    })
    T.finally(function() os.execute("rm -rf " .. dir) end)
    W.final(function(ctx, st)
        T.same(C_Traits.GetTreeNodes(1112), { 99 })
        -- Only compare other trees actually observed in this profile.
        sample(st, "S4", function(expected)
            for _, tree in ipairs(expected.trees) do
                if tree.treeID ~= 1112 then T.same(C_Traits.GetTreeNodes(tree.treeID), tree.nodeList.v[1]) end
            end
        end)
        ctx.character({ traits = { trees = { [1112] = { nodes = {} } } } })
        T.same(C_Traits.GetTreeNodes(1112), {})
    end, W.FOREVER, { recordings = dir })
end)

W.finish()
