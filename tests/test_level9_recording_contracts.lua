local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local J = W.J
local function recordings(client)
    local json = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", json)
    local f = assert(io.open("tools/recordings/" .. client .. ".json"))
    local text = f:read("*a")
    f:close()
    return assert(json.Json.Decode(text)).calls
end

test("visible trainer requirements match profession and class recordings without mocks", function()
    for client, toc in pairs({ era = W.ERA, forever = W.FOREVER }) do
        local calls = recordings(client)
        local skill = calls["GetTrainerServiceSkillReq(3)"].returns
        local level = calls["class:GetTrainerServiceLevelReq(3)"].returns[1]
        T.eq(W.ok(9, function(ctx)
            ctx.character({ trainer = { filter = { used = false }, services = {
                { category = "used" },
                { category = "unavailable", skillRequirement = { name = skill[1], rank = skill[2], met = skill[3] } },
                { category = "available", requiredLevel = level },
            } } })
            return J(GetTrainerServiceLevelReq(1), J(GetTrainerServiceSkillReq(1)), GetTrainerServiceLevelReq(2),
                J(GetTrainerServiceSkillReq(2)), select("#", GetTrainerServiceSkillReq(3)))
        end, toc), "returned [" .. J(0, J(unpack(skill)), level, J(nil, 0, true), 0) .. "]")
    end
end)

test("auction key information uses exact keys and separate filtered copies", function()
    local call = recordings("forever")["C_AuctionHouse.GetItemKeyInfo(itemKey:4577)"]
    T.eq(W.ok(9, function(ctx)
        local a, k, info = C_AuctionHouse, call.args[1], call.returns[1]
        ctx.state({ auctions = { rows = { { itemKey = k, itemKeyInfo = info, filteredItemKeyInfo = { quality = 1 } } } } })
        local first = a.GetItemKeyInfo(k)
        T.same(first, info)
        first.quality = 0
        local quality = a.GetItemKeyInfo(k, false).quality
        local filtered = a.GetItemKeyInfo(k, true).quality
        for field, value in pairs(k) do
            k[field] = value + 1
            assert(a.GetItemKeyInfo(k) == nil)
            k[field] = value
        end
        ctx.state({ auctions = { rows = { { itemKey = k, itemKeyInfo = info } } } })
        return J(quality, filtered, a.GetItemKeyInfo(k, true) == nil)
    end, W.FOREVER), "returned [2|1|true]")
end)

test("trainer requirements need an explicit eligibility result", function()
    W.charError({ trainer = { services = { { skillRequirement = { name = "Herbalism", rank = 50 } } } } }, "skillRequirement")
end)

W.finish()
