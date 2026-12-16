-- Era's banking table retains its census row and uses the stock title callback.
local _, test, T, finish, H = dofile("tests/harness.lua")()

test("Era bank panel title uses the current banker", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    T.finally(H.snapshot())
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
    T.eq(st.installedFrom["BANK_PANELS.#1.SetTitle"], "blizzard-ui")
    T.eq(BANK_PANELS[1].name, "BankSlotsFrame")
    local frame = CreateFrame("Frame")
    local title = frame:CreateFontString(nil, nil, "GameFontNormal")
    H.stub(_G, "BankFrameTitleText", title)
    H.stub(_G, "UnitName", function(unit)
        T.eq(unit, "npc")
        return "Banker"
    end)
    BANK_PANELS[1].SetTitle()
    T.eq(title:GetText(), "Banker")
end)

finish()
