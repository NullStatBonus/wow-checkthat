local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("trainer refreshes the selected service when its description changes", function(ctx)
    local function trainer(description, otherDescription)
        ctx.character({ trainer = { open = true, services = {
            { spellID = 12001, name = "Spark", category = "available", description = description },
            { spellID = 12002, name = "Flash", category = "available", description = otherDescription },
        } } })
    end
    trainer(nil, nil)
    SelectTrainerService(1)
    local got = W.watch("TRAINER_DESCRIPTION_UPDATE")
    trainer(nil, "Other description")
    trainer("Selected description", "Other description")
    trainer("Selected description", "Other description")
    return W.J(GetTrainerSelectionIndex(), GetTrainerServiceDescription(1), #got, got[1])
end, "returned [1|Selected description|1|TRAINER_DESCRIPTION_UPDATE]")

test("Era craft window refreshes when an open recipe list changes", function()
    T.eq(W.ok(9, function(ctx)
        local function craft(name, open)
            ctx.character({ craft = { open = open, name = "Enchanting", recipes = { { name = name } } } })
        end
        local got = W.watch("CRAFT_SHOW", "CRAFT_UPDATE", "CRAFT_CLOSE")
        craft("Boots", true)
        craft("Boots", true)
        craft("Gloves", true)
        local recipe = GetCraftInfo(1)
        craft("Gloves", false)
        return W.J(table.concat(got, ","), recipe)
    end, W.ERA), "returned [CRAFT_SHOW,CRAFT_UPDATE,CRAFT_CLOSE|Gloves]")
end)

W.finish()
