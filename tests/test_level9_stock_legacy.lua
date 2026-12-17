-- Stock compatibility names reuse the active offline providers.
local _, test, T, finish, H = dofile("tests/harness.lua")()

local function sourceClient(client)
    local source = H.uiSourceDir(client)
    if not source then return end
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    return st
end

test("Forever legacy spell target query reads the active cast", function()
    local st = sourceClient("forever")
    if not st then return end
    T.eq(st.installedFrom.UnitIsSpellTarget, "blizzard-ui")
    st.character.set({ target = { name = "Boar", cast = { name = "Charge", target = "player", duration = 2 } } })
    T.eq(UnitIsSpellTarget("target", "player"), true)
    T.eq(UnitIsSpellTarget("target", "target"), false)
    st.character.set({ target = { name = "Boar" } })
    T.eq(UnitIsSpellTarget("target", "player"), false)
end)

test("Era legacy vocal errors use the native sound model", function()
    local st = sourceClient("era")
    if not st then return end
    T.eq(PlayVocalErrorSoundID, C_Sound.PlayVocalErrorSound)
    T.eq(st.inheritedFrom.PlayVocalErrorSoundID, "C_Sound.PlayVocalErrorSound")
    SetCVar("Sound_EnableErrorSpeech", "1")
    local voice = Enum.Vocalerrorsounds.Abilitycooling
    PlayVocalErrorSoundID(voice)
    local _, sound = next(st.activeSounds)
    T.eq(sound.vocalErrorSoundID, voice)
end)

test("Era legacy enchant confirmation reaches the matching pending item", function()
    local st = sourceClient("era")
    if not st then return end
    T.eq(ReplaceEnchant, C_Item.ReplaceEnchant)
    T.eq(st.inheritedFrom.ReplaceEnchant, "C_Item.ReplaceEnchant")
    st.character.set({equipment = {[5] = {id = 920}}})
    st.capi.set({itemPrompt = {location = ItemLocation:CreateFromEquipmentSlot(5),
        event = "REPLACE_ENCHANT", existing = "Old", replacement = "New", enchantID = 82}})
    ReplaceEnchant()
    T.eq(st.character.state().equipment[5].enchantID, 82)
end)

finish()
