local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever Sanctum reads renown, currencies, and features from the trait fixture", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_CovenantSanctumUI
        ctx.character({ traits = { covenantSanctum = {
            currentTalentTreeID = 77,
            renownLevel = 12, hasMaximumRenown = true, weeklyRenownCapped = true,
            renownLevels = { [2] = { { level = 1, locked = false, isMilestone = true, isCapstone = false } } },
            renownRewards = { [2] = { [12] = { { uiOrder = 1, name = "Reward" } } } },
            anima = { currencyID = 1813, maxDisplayableValue = 35000 }, soulCurrencies = { 1810, 1812 },
            features = { { garrTalentTreeID = 77, featureType = 1, uiOrder = 2 } },
            canAccessReservoir = true, canDepositAnima = true,
        } } })
        api.GetRenownLevels(2)[1].level = 0
        api.GetRenownRewardsForLevel(2, 12)[1].name = "Edited"
        api.GetFeatures()[1].garrTalentTreeID = 0
        api.GetSoulCurrencies()[1] = 0
        return W.J(api.GetRenownLevel(), api.HasMaximumRenown(), api.IsWeeklyRenownCapped(), api.IsPlayerInRenownCatchUpMode(),
            api.GetRenownLevels(2)[1].level, api.GetRenownRewardsForLevel(2, 12)[1].name, #api.GetRenownRewardsForLevel(2, 13),
            W.J(api.GetAnimaInfo()), api.CanAccessReservoir(), api.CanDepositAnima(), api.GetSoulCurrencies()[1],
            api.GetCurrentTalentTreeID(), api.GetFeatures()[1].garrTalentTreeID)
    end, W.FOREVER), "returned [12|true|true|false|1|Reward|0|1813|35000|true|true|1810|77|77]")
end)

test("Forever Anima Diversion returns independent vector positions", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_AnimaDiversion
        ctx.character({ traits = { covenantSanctum = { animaDiversion = {
            textureKit = "NightFae", reinforceProgress = 3, originPosition = { x = .2, y = .4 },
            nodes = { { talentID = 6, name = "Node", description = "Route", normalizedPosition = { x = .3, y = .6 },
                costs = { { currencyID = 1813, quantity = 25 } }, currencyID = 1813, icon = 123, state = 1 } },
        } } } })
        local old = api.GetAnimaDiversionNodes()[1]
        old.normalizedPosition.x, old.costs[1].quantity = 0, 0
        api.GetOriginPosition().x = 0
        local origin, node = api.GetOriginPosition(), api.GetAnimaDiversionNodes()[1]
        local answer = W.J(api.GetTextureKit(), api.GetReinforceProgress(), W.J(origin:GetXY()), node.talentID,
            W.J(node.normalizedPosition:GetXY()), node.costs[1].quantity)
        ctx.character({ traits = {} })
        return W.J(answer, api.GetOriginPosition(), #api.GetAnimaDiversionNodes())
    end, W.FOREVER), "returned [NightFae|3|0.2|0.4|6|0.3|0.6|25|nil|0]")
end)

test("Era exposes neither native Sanctum nor Anima Diversion queries", function()
    T.eq(W.ok(9, function()
        return W.J(type(C_CovenantSanctumUI), type(C_AnimaDiversion))
    end, W.ERA), "returned [nil|nil]")
end)

W.finish()
