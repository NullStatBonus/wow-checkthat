local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era specialization notification follows a changed tree on the same pet", function()
    W.ok(9, function(ctx)
        local seen = W.watch("PET_SPECIALIZATION_CHANGED")
        local pet = { name = "Fox", guid = "Pet-0-0-0-0-1-1", specialization = "Tenacity" }
        ctx.character({ pet = pet })
        pet.specialization = "Ferocity"
        ctx.character({ pet = pet })
        ctx.character({ pet = pet })
        T.eq(GetPetTalentTree(), "Ferocity")
        pet.guid, pet.specialization = "Pet-0-0-0-0-1-2", "Cunning"
        ctx.character({ pet = pet })
        T.same(seen, { "PET_SPECIALIZATION_CHANGED" })
    end, W.ERA)
end)

test("Forever native pet specialization follows explicit snapshots independently of the setter", function()
    W.ok(9, function(ctx)
        local seen = W.watch("PET_SPECIALIZATION_CHANGED")
        local pet = { name = "Fox", guid = "Pet-0-0-0-0-1-1", petNumber = 7, selectedSpec = 1,
            specializations = { { id = 11 }, { id = 12 } } }
        ctx.character({ pet = pet })
        pet.selectedSpec = 2
        ctx.character({ pet = pet })
        ctx.character({ pet = pet })
        T.eq(C_SpecializationInfo.GetSpecialization(false, true), 2)
        T.same(seen, { "PET_SPECIALIZATION_CHANGED" })
    end, W.FOREVER)
end)

finish()
