-- Source-backed entry points for stock panels that load on demand.
local _, test, T, finish, H = dofile("tests/harness.lua")()

local function sourceClient(client)
    local source = H.uiSourceDir(client)
    if not source then return end
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
end

test("Forever adventure map uses the TOC bootstrap loader", function()
    local st = sourceClient("forever")
    if not st then return end
    T.eq(st.installedFrom.AdventureMapFrame_LoadUI, "blizzard-ui")
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_AdventureMap")
        return false, "DISABLED"
    end)
    T.same({AdventureMapFrame_LoadUI()}, {false, "DISABLED"})
end)

test("Forever allied race bootstrap forwards the selected race after load", function()
    local st = sourceClient("forever")
    if not st then return end
    T.eq(st.installedFrom.AlliedRaces_LoadUI, "blizzard-ui")
    T.eq(st.installedFrom.AlliedRacesFrame_TryShow, "blizzard-ui")
    local loaded, calls = false, {}
    local panel = {LoadRaceData = function(_, race) calls[#calls + 1] = {"race", race} end}
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_AlliedRacesUI")
        return loaded
    end)
    H.stub(_G, "AlliedRacesFrame", panel)
    H.stub(_G, "ShowUIPanel", function(frame)
        T.eq(frame, panel)
        calls[#calls + 1] = {"show"}
    end)
    AlliedRacesFrame_TryShow(27)
    T.same(calls, {})
    loaded = true
    AlliedRacesFrame_TryShow(27)
    T.same(calls, {{"race", 27}, {"show"}})
end)

test("Forever archaeology bootstrap dispatches survey and toggle after load", function()
    local st = sourceClient("forever")
    if not st then return end
    for _, api in ipairs({"ArchaeologyFrame_LoadUI", "ArchaeologyFrame_ToggleUI", "ArcheologyDigsiteProgressBar_OnSurveyCast"}) do
        T.eq(st.installedFrom[api], "blizzard-ui", api)
    end
    local loaded, calls = false, {}
    local frame = CreateFrame("Frame")
    frame:Hide()
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_ArchaeologyUI")
        return loaded
    end)
    H.stub(_G, "ArcheologyDigsiteProgressBar", {OnEvent = function(_, ...) calls[#calls + 1] = {...} end})
    H.stub(_G, "ArchaeologyFrame", frame)
    H.stub(_G, "ShowUIPanel", function(panel) panel:Show() end)
    H.stub(_G, "HideUIPanel", function(panel) panel:Hide() end)
    ArchaeologyFrame_ToggleUI()
    ArcheologyDigsiteProgressBar_OnSurveyCast("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 80451)
    T.same(calls, {})
    T.eq(frame:IsShown(), false)
    loaded = true
    ArchaeologyFrame_ToggleUI()
    T.eq(frame:IsShown(), true)
    ArchaeologyFrame_ToggleUI()
    T.eq(frame:IsShown(), false)
    ArcheologyDigsiteProgressBar_OnSurveyCast("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 80451)
    T.same(calls, {{"UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 80451}})
end)

test("Forever Legacy challenge bootstrap forwards the achievement after load", function()
    local st = sourceClient("forever")
    if not st then return end
    T.eq(st.installedFrom.ShowLegacyChallenge, "blizzard-ui")
    local loaded, calls = false, {}
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_LegacySystem")
        return loaded
    end)
    H.stub(_G, "LegacySystemFrame", {OpenToChallenge = function(_, ...) calls[#calls + 1] = {...} end})
    ShowLegacyChallenge(1234, false)
    T.same(calls, {})
    loaded = true
    ShowLegacyChallenge(1234, false)
    T.same(calls, {{1234, false}})
end)

test("Era omits the Forever panel bootstrap entry points", function()
    if not sourceClient("era") then return end
    for _, api in ipairs({"AdventureMapFrame_LoadUI", "AlliedRaces_LoadUI", "AlliedRacesFrame_TryShow",
        "ArchaeologyFrame_LoadUI", "ArchaeologyFrame_ToggleUI", "ArcheologyDigsiteProgressBar_OnSurveyCast",
        "ShowLegacyChallenge"}) do
        T.eq(_G[api], nil, api)
    end
end)

finish()
