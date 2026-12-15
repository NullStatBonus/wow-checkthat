local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever item interaction reads copied frame, charge and item cost data", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_ItemInteraction
        local events = W.watch("ITEM_INTERACTION_CHARGE_INFO_UPDATED")
        ctx.character({ bags = { [0] = { slots = { { id = 2589, conversion = {
            valid = true, currencyCost = { currencyID = 160, amount = 12 },
        } } } } } })
        local spec = {
            info = { titleText = "Convert" },
            charge = { newChargeAmount = 2, rechargeRate = 86400, timeToNextCharge = 20 },
            spellID = 191,
        }
        ctx.state({ itemInteraction = spec })
        ctx.state({ itemInteraction = spec })
        local loc = ItemLocation:CreateFromBagAndSlot(0, 1)
        api.GetItemInteractionInfo().titleText = "Edited"
        api.GetChargeInfo().timeToNextCharge = 0
        api.GetItemConversionCurrencyCost(loc).amount = 0
        local cost = api.GetItemConversionCurrencyCost(loc)
        return W.J(api.GetItemInteractionInfo().titleText, api.GetChargeInfo().timeToNextCharge,
            api.GetItemInteractionSpellId(), cost.currencyID, cost.amount, #events, events[1])
    end, W.FOREVER), "returned [Convert|20|191|160|12|1|ITEM_INTERACTION_CHARGE_INFO_UPDATED]")
end)

test("Forever item interaction reports selection and clears synchronously", function()
    T.eq(W.ok(9, function(ctx)
        ctx.state({ itemInteraction = { info = { titleText = "Convert" } } })
        ctx.character({ bags = { [0] = { slots = { { id = 2589 }, { id = 2592, conversion = { valid = false } } } } } })
        local api = C_ItemInteraction
        local changes = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("ITEM_INTERACTION_ITEM_SELECTION_UPDATED")
        frame:SetScript("OnEvent", function(_, _, loc)
            local bag, slot = loc:GetBagAndSlot()
            changes[#changes + 1] = bag .. ":" .. slot
        end)
        local good = ItemLocation:CreateFromBagAndSlot(0, 1)
        local bad = ItemLocation:CreateFromBagAndSlot(0, 2)
        local rejected = api.SetPendingItem(bad)
        local accepted = api.SetPendingItem(good)
        local selectedImmediately = #changes
        api.SetPendingItem(good)
        api.ClearPendingItem()
        api.SetPendingItem(good)
        api.ClearPendingItem()
        api.ClearPendingItem()
        return W.J(rejected, accepted, selectedImmediately, table.concat(changes, ","))
    end, W.FOREVER), "returned [false|true|1|0:1,0:1,0:1,0:1]")
end)

test("Era has no item interaction namespace", function()
    T.eq(W.ok(9, function() return type(C_ItemInteraction) end, W.ERA), "returned [nil]")
end)

W.finish()
