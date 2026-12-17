local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Era legacy item stat delta matches ordered links and accepts an output table", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ equipment = {
            [1] = { id = 91001, link = "item:91001:1" },
        }, bags = { [0] = { slots = {
            { id = 91001, link = "item:91001:2", statDeltas = {
                ["item:91002:2"] = { ITEM_MOD_STAMINA_SHORT = -4, ITEM_MOD_STRENGTH_SHORT = 3 },
            } },
            { id = 91002, link = "item:91002:2" },
        } } } })
        local a, b = "item:91001:2", "item:91002:2"
        T.raises(function()
            ctx.character({ bags = { [0] = { slots = {
                { id = 91001, link = a, statDeltas = { [b] = { HASTE = math.huge } } },
            } } } })
        end, "statDeltas")
        local first = GetItemStatDelta(a, b)
        first.ITEM_MOD_STAMINA_SHORT = 1
        local out = {}
        return J(GetItemStatDelta(a, b, out) == out, out.ITEM_MOD_STAMINA_SHORT, out.ITEM_MOD_STRENGTH_SHORT,
            select("#", GetItemStatDelta("item:91001:1", b)), select("#", GetItemStatDelta(b, a)))
    end, W.ERA), "returned [true|-4|3|0|0]")
end)

test("Forever delivers each explicitly supplied archaeology find", function()
    T.eq(ok(9, function(ctx)
        local received = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ARCHAEOLOGY_FIND_COMPLETE")
        frame:SetScript("OnEvent", function(_, _, ...)
            received[#received + 1] = J(...)
        end)
        local function find(completed, total, branch)
            ctx.character({ location = { archaeologyFind = {
                numFindsCompleted = completed, totalFinds = total, researchBranchID = branch,
            } } })
        end
        local invalid = pcall(find, 4, 3, 12)
        find(1, 3, 12)
        ctx.character({ location = {} })
        find(1, 3, 12)
        return J(invalid, #received, table.concat(received, ";"))
    end, W.FOREVER), "returned [false|2|1|3|12;1|3|12]")
end)

finish()
