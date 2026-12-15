local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, toc in ipairs({ W.ERA, W.FOREVER }) do
    test(toc .. " pet book requests preserve the target and leave the action bar alone", function()
        W.withState(9, function(ctx, st)
            local missing, chosen = {}, {}
            st.onEmpty = function(name) missing[#missing + 1] = name end
            st.onChosen = function(name) chosen[#chosen + 1] = name end
            SetSpellbookPetAction(1, 2)
            ctx.character({ pet = { name = "Fox", traceSpellbookActions = true,
                actions = { { name = "Bite", spellID = 17 } } } })
            local events = W.watch("PET_BAR_UPDATE", "CURSOR_CHANGED")
            SetSpellbookPetAction(0, 2)
            SetSpellbookPetAction(1, {})
            SetSpellbookPetAction(1, 2, nil)
            T.eq(#missing, 4)
            T.eq(ctx.character().petSpellbookRequests, nil)
            T.eq(select("#", SetSpellbookPetAction(1, 2)), 0)
            SetSpellbookPetAction(2, "target")
            T.same(chosen, { "SetSpellbookPetAction", "SetSpellbookPetAction" })
            T.same(ctx.character().petSpellbookRequests, { {slot=1,target=2}, {slot=2,target="target"} })
            T.eq(GetPetActionInfo(1), "Bite")
            T.same(events, {})
            T.eq(st.character.forReload().petSpellbookRequests, nil)
            T.raises(function() ctx.character({pet={name="Fox",traceSpellbookActions=1}}) end, "traceSpellbookActions")
            ctx.character({reset=true})
            T.eq(ctx.character().petSpellbookRequests, nil)
            if toc == W.ERA then T.eq(SetTradeCurrency, nil) end
        end, toc)
    end)
end

test("Forever currency requests require an open trade and never change acceptance or balances", function()
    W.withState(9, function(ctx, st)
        local missing, chosen = 0, {}
        st.onEmpty = function(name) if name == "SetTradeCurrency" then missing = missing + 1 end end
        st.onChosen = function(name) chosen[#chosen + 1] = name end
        ctx.character({trade={traceCurrency=true,request="Partner"}})
        SetTradeCurrency(3, 1)
        ctx.character({trade={playerMoney=200}})
        SetTradeCurrency(3, 1)
        ctx.character({trade={traceCurrency=true,playerMoney=200,playerAccepted=true,targetAccepted=true}})
        local events = W.watch("PLAYER_TRADE_CURRENCY","TRADE_CURRENCY_CHANGED","TRADE_ACCEPT_UPDATE")
        SetTradeCurrency(3, -1)
        SetTradeCurrency(0, 1)
        SetTradeCurrency(3, 1.5)
        SetTradeCurrency(3, 1, nil)
        T.eq(missing, 6)
        T.eq(ctx.character().tradeCurrencyRequests, nil)
        T.eq(select("#", SetTradeCurrency(3, 4)), 0)
        SetTradeCurrency(3, 0)
        T.same(chosen, {"SetTradeCurrency","SetTradeCurrency"})
        T.same(ctx.character().tradeCurrencyRequests, {{type=3,amount=4},{type=3,amount=0}})
        local trade = ctx.character().trade
        T.eq(trade.playerMoney, 200)
        T.ok(trade.playerAccepted and trade.targetAccepted)
        T.same(events, {})
        T.raises(function() ctx.character({trade={traceCurrency=1}}) end, "traceCurrency")
        T.eq(st.character.forReload().tradeCurrencyRequests, nil)
        ctx.character({reset=true})
        T.eq(ctx.character().tradeCurrencyRequests, nil)
    end, W.FOREVER)
end)

W.finish()
