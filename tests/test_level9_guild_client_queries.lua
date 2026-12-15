local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era barber confirmation applies one pending choice", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ money = 50 })
        local barber = { open = true, categories = { { options = {
            { id = 2, currentChoiceIndex = 1, choices = { { id = 31 }, { id = 32, cost = 15 } } },
        } } } }
        ctx.state({ barber = barber })
        C_BarberShop.SetCustomizationChoice(2, 32)
        T.eq(select("#", ConfirmBarbersChoice()), 0)
        T.eq(GetMoney(), 50)
        T.eq(C_BarberShop.HasAnyChanges(), true)

        barber.confirmPending = true
        ctx.state({ barber = barber })
        C_BarberShop.SetCustomizationChoice(2, 32)
        local events = W.watch("PLAYER_MONEY", "BARBER_SHOP_APPEARANCE_APPLIED", "BARBER_SHOP_RESULT")
        T.eq(select("#", ConfirmBarbersChoice()), 0)
        T.eq(GetMoney(), 35)
        T.eq(C_BarberShop.HasAnyChanges(), false)
        T.eq(C_BarberShop.GetAvailableCustomizations()[1].options[1].currentChoiceIndex, 2)

        C_BarberShop.SetCustomizationChoice(2, 31)
        ConfirmBarbersChoice()
        T.eq(C_BarberShop.HasAnyChanges(), true)
        ctx.advance(0)
        return table.concat(events, ",")
    end, W.ERA), "returned [PLAYER_MONEY,BARBER_SHOP_APPEARANCE_APPLIED,BARBER_SHOP_RESULT|true]")
    T.eq(W.ok(9, function() return type(ConfirmBarbersChoice) end, W.FOREVER), "returned [nil]")
end)

W.finish()
