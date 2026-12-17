local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

-- These are possible states for individual observations. The captures contain
-- neither account catalogs nor a history of filter changes.
local function setup(client)
    local data = W.inventory(client)
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
        level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    return st, function(path)
        local namespace, method = path:match("^(.+)%.(.+)$")
        local function check(...)
            local expected = assert(data.value[path] or data.match[path], path)
            T.eq(select("#", ...), #expected, path)
            T.same({...}, expected, path)
        end
        check(_G[namespace][method]())
    end
end

test("Era inventory pet search changes the default journal filters", function()
    local _, check = setup("era")
    C_PetJournal.SetSearchFilter("cat")
    check("C_PetJournal.IsUsingDefaultFilters")
    C_PetJournal.SetSearchFilter("")
    T.eq(C_PetJournal.IsUsingDefaultFilters(), true)
end)

test("Forever inventory mount journal separates catalog and visible mounts", function()
    local st, check = setup("forever")
    local mounts = {}
    for i = 1, 136 do
        mounts[i] = { mountID = i, name = (i <= 3 and "Wolf " or "Horse ") .. i }
    end
    st.capi.set({ mounts = mounts })
    C_MountJournal.SetSearch("wolf")
    check("C_MountJournal.GetNumMounts")
    check("C_MountJournal.GetNumDisplayedMounts")
    check("C_MountJournal.HasDisplayableMount")
    C_MountJournal.SetSearch("")
    T.eq(C_MountJournal.GetNumDisplayedMounts(), 136)
end)

test("Forever inventory toy ownership survives a filter reset", function()
    local st, check = setup("forever")
    st.character.set({ player = { toys = { [64488] = true } } })
    C_ToyBox.SetUncollectedShown(false)
    check("C_ToyBoxInfo.IsUsingDefaultFilters")
    C_ToyBoxInfo.SetDefaultFilters()
    T.eq(C_ToyBoxInfo.IsUsingDefaultFilters(), true)
    check("C_ToyBoxInfo.HasAnyToy")
end)

test("Forever inventory transmog separates collection, filter and active outfit", function()
    local st, check = setup("forever")
    st.capi.set({ transmog = { sources = { [71] = { visualID = 13, isCollected = true } },
        equippedOutfitID = 2, outfits = {
            [8] = { name = "Travel", playerFacingOutfitIndex = 1 },
            [2] = { name = "Gear", playerFacingOutfitIndex = 2 },
        } } })
    C_TransmogCollection.SetUncollectedShown(false)
    check("C_TransmogCollection.AreAllCollectionTypeFiltersChecked")
    check("C_TransmogCollection.HasAnyAppearance")
    C_TransmogOutfitInfo.ChangeToOutfit(1, false)
    check("C_TransmogOutfitInfo.IsEquippedGearOutfitDisplayed")
    C_TransmogOutfitInfo.ClearDisplayedOutfit(0, false)
    T.eq(C_TransmogOutfitInfo.IsEquippedGearOutfitDisplayed(), true)
end)

W.finish()
