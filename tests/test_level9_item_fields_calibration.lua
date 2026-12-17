local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local ns = {}
assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test(name .. " I6 all measured item fields by ID", function()
        W.withRealData("1.60.1.71309")
        T.finally(H.snapshot())
        local st = H.stubClient({ client = assert(H.clientSurface(name, ".")), widgets = true,
            gameData = true, level8 = true, level9 = true })
        local row, build = sample(st, "I6")
        T.eq(row.complete, true)
        local required = { "b", "l", "p", "s", "x" }
        local count = 0
        for id, packed in pairs(row.items) do
            local v = assert(ns.Json.Decode(packed))
            T.ok(v.r == 0 or v.r == 1, id .. " missing or invalid reagent flag")
            for _, key in ipairs(required) do
                local n = v[key]
                if type(n) ~= "number" or n < 0 or n % 1 ~= 0 then error(id .. " invalid field " .. key) end
            end
            T.ok(v.s > 0 and (v.t == nil or v.t > 0 and v.t % 1 == 0), id .. " invalid stack or set ID")
            local info = { C_Item.GetItemInfo(tonumber(id)) }
            T.eq(info[5], v.l, id .. " minimum level")
            T.eq(info[8], v.s, id .. " stack size")
            T.eq(info[11], v.p, id .. " sell price")
            T.eq(info[14], v.b, id .. " bind type")
            T.eq(info[15], v.x, id .. " expansion")
            T.eq(info[16], v.t, id .. " set ID")
            T.eq(info[17], v.r == 1, id .. " reagent")
            count = count + 1
        end
        T.eq(count, name == "era" and 17593 or build == "1.60.1.71309" and 20280 or 20294)
    end)
    test(name .. " I6 merchant sale uses the measured unit price unless overridden", function()
        W.withRealData("1.60.1.71309")
        W.final(function(ctx)
            ctx.character({ merchant = {}, money = 0, bags = { [0] = { slots = {
                { id = 2589, count = 3 }, { id = 2589, sellPrice = 0 }, { id = 2589, sellPrice = 4 },
            } } } })
            C_Container.UseContainerItem(0, 1)
            T.eq(GetMoney(), 39)
            T.eq(select(3, GetBuybackItemInfo(1)), 39)
            C_Container.UseContainerItem(0, 2)
            T.eq(GetMoney(), 39)
            C_Container.UseContainerItem(0, 3)
            T.eq(GetMoney(), 43)
            ctx.character({ merchant = { items = { { id = 2589, price = 40 } } } })
            BuyMerchantItem(1)
            T.eq(GetMoney(), 3)
            C_Container.UseContainerItem(0, 1)
            T.eq(GetMoney(), 16)
        end, toc)
    end)
    test(name .. " I6 build and fixture isolation", function()
        W.withRealData("1.60.1.71309")
        local build = H.clientSurface(name, ".").build
        local current = H.harvestData(name, nil, build)
        T.eq(current.items[2589].sellPrice, 13)
        T.eq(H.harvestData(name, nil, "stale").items[2589].sellPrice, nil)
        T.eq(H.harvestData(name).items[2589].sellPrice, nil)
        local dir = W.tmpTree({ [name .. "-items.json"] =
            [[{"items":{
                "2589":{"name":"Fixture","maxStack":8,"sellPrice":7,"isCraftingReagent":false},
                "9000001":{"returns":["Sample","link",1,1,1,"","",1,"",1,7]},
                "9000002":{"returns":["Other","link",1,1,1,"","",1,"",1,0],"nils":[11]}
            }}]] })
        T.finally(function() os.execute("rm -rf " .. dir) end)
        local items = H.harvestData(name, { dir }, build).items
        T.eq(items[9000001].sellPrice, 7)
        T.eq(items[9000002].sellPrice, nil)
        local item = items[2589]
        T.same({ item.maxStack, item.sellPrice, item.isCraftingReagent }, { 8, 7, false })
        T.eq(current.items[2589].sellPrice, 13)
    end)
    test(name .. " I6 item links and bag slots share stack limits", function()
        W.withRealData("1.60.1.71309")
        W.final(function(ctx)
            ctx.character({ bags = { [0] = { slots = { 2589, { id = 2589, maxStack = 7 } } } } })
            local info = { C_Item.GetItemInfo("item:2589") }
            T.eq(info[8], 20)
            T.eq(info[11], 13)
            T.eq(info[17], name == "forever")
            T.eq(C_Item.GetItemMaxStackSizeByID(2589), 20)
            T.eq(C_Item.GetItemMaxStackSize({ bagID = 0, slotIndex = 1 }), 20)
            T.eq(C_Item.GetItemMaxStackSize({ bagID = 0, slotIndex = 2 }), 7)
        end, toc)
    end)
end
W.finish()
