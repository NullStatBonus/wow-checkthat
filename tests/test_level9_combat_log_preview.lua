local _, test, T, finish, H = dofile("tests/harness.lua")()

test("Forever formats supplied combat-log previews through stock inbound Lua", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    T.finally(H.snapshot())
    local st = H.stubClient({
        client = assert(H.clientSurface("forever", ".")),
        widgets = true, gameData = true, level8 = true, level9 = true, uiSource = source,
    })
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    T.eq(st.installedFrom["CombatLogInbound.GenerateMessage"], "blizzard-ui")
    local function preview(event, ...)
        return { CombatLogInbound.GenerateMessage({ settings = { fullText = true }, colors = { unitColoring = {} } }, 100, event,
            false, "Player-1", "Scout", 64, 0, "Creature-2", "Dummy", 1024, 0, ...) }
    end
    T.same(preview("SPELL_CAST_SUCCESS", 133, "Fireball", 4), {
        "|Hunit:Player-1:Scout|hScout|h casts |Hspell:133:0:SPELL_CAST_SUCCESS|hFireball|h at |Hunit:Creature-2:Dummy|hDummy|h.",
        1, 1, 1,
    })
    T.same(preview("SWING_DAMAGE", 100, 0, 1, 0, 0, 0, false, false, false), {
        "|Hunit:Player-1:Scout|hScout's|h melee swing hits |Hunit:Creature-2:Dummy|hDummy|h for 100 Physical.(0 Resisted) (0 Blocked)",
        1, 1, 1,
    })
    T.eq(rawget(_G, "CombatLogProcessor"), nil)
    T.eq(rawget(_G, "CombatLogOutbound"), nil)
end)

test("Era omits the Forever combat-log preview bridge", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    T.finally(H.snapshot())
    H.stubClient({
        client = assert(H.clientSurface("era", ".")),
        widgets = true, gameData = true, level8 = true, level9 = true, uiSource = source,
    })
    T.eq(rawget(_G, "CombatLogInbound"), nil)
end)

finish()
