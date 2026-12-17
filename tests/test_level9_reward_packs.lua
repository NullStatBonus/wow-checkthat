local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever reward packs expose only configured rows and title names", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ pvp = {
            rewardPacks = {
                [21] = { items = { 45, 56 }, currencies = { { currencyType = 7, quantity = 2 } }, money = 900, title = 19 },
                [22] = { items = {}, money = 0 },
            },
            rewardPackTitleNames = { [19] = "Champion" },
        } })
        GetRewardPackItems(21)[1] = 99
        GetRewardPackCurrencies(21)[1].quantity = 99
        local currency = GetRewardPackCurrencies(21)[1]
        local title = GetRewardPackTitle(21)
        local found = J(GetRewardPackMoney(21), title, GetRewardPackTitleName(title), currency.currencyType, currency.quantity,
            unpack(GetRewardPackItems(21)))
        local missing = J(GetRewardPackTitleName(21), GetRewardPackCurrencies(22), GetRewardPackTitle(99))
        local empty = J(#GetRewardPackItems(22), GetRewardPackMoney(22))
        ctx.character({ pvp = false })
        return J(found, missing, empty, GetRewardPackMoney(21), GetRewardPackTitleName(19))
    end, W.FOREVER), "returned [900|19|Champion|7|2|45|56|nil|nil|nil|0|0|nil|nil]")
end)

test("reward pack fixtures reject invalid IDs, quantities and names", function()
    T.eq(ok(9, function(ctx)
        local function valid(packs, names)
            return (pcall(ctx.character, { pvp = { rewardPacks = packs, rewardPackTitleNames = names } }))
        end
        return J(valid({ [0] = {} }), valid({ [21] = { items = { [2] = 45 } } }),
            valid({ [21] = { currencies = { { currencyType = 7, quantity = -1 } } } }),
            valid({ [21] = { money = 2.5 } }), valid({ [21] = { title = "Champion" } }),
            valid({}, { [19] = false }))
    end, W.FOREVER), "returned [false|false|false|false|false|false]")
end)

test("reward pack queries are absent on Era", function()
    T.eq(ok(9, function()
        return J(type(GetRewardPackItems), type(GetRewardPackCurrencies), type(GetRewardPackMoney),
            type(GetRewardPackTitle), type(GetRewardPackTitleName))
    end, W.ERA), "returned [nil|nil|nil|nil|nil]")
end)

test("Forever dungeon reward caps use the configured dungeon's currency and limits", function()
    T.eq(ok(9, function(ctx)
        local cap = {
            currencyID = 7, currencyQuantity = 2, specificQuantity = 3, specificLimit = 9,
            overallQuantity = 6, overallLimit = 18, periodPurseQuantity = 0, periodPurseLimit = 0,
            purseQuantity = 5, purseLimit = 11, isWeekly = false,
        }
        local function update()
            return (pcall(ctx.character, { lfg = { dungeons = { [21] = { rewardCap = cap }, [22] = {} } } }))
        end
        local valid = update()
        cap.currencyQuantity = -1
        local invalidQuantity = update()
        cap.currencyQuantity = 2
        cap.isWeekly = "weekly"
        local invalidPeriod = update()
        local configured = J(GetLFGDungeonRewardCapInfo(21))
        return J(valid, invalidQuantity, invalidPeriod, configured,
            (GetLFGDungeonRewardCapInfo(22)), (GetLFGDungeonRewardCapInfo(99)))
    end, W.FOREVER), "returned [true|false|false|7|2|3|9|6|18|0|0|5|11|false|nil|nil]")
end)

finish()
