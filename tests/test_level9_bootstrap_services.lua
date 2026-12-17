-- Source-backed entry points for load-on-demand services.
local _, test, T, finish, H = dofile("tests/harness.lua")()

local function sourceClient(client)
    local source = H.uiSourceDir(client)
    if not source then return end
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
end

local panelServices = {
    {"Transmog_LoadUI", "Blizzard_Transmog", "Transmogrifier", "TransmogFrame"},
    {"ChromieTimeFrame_LoadUI", "Blizzard_ChromieTimeUI", "ChromieTime", "ChromieTimeFrame"},
    {"ItemInteraction_LoadUI", "Blizzard_ItemInteractionUI", "ItemInteraction", "ItemInteractionFrame"},
}

test("Forever cooldown broadcaster delegates the stock load request", function()
    local st = sourceClient("forever")
    if not st then return end
    T.eq(st.installedFrom.CooldownBroadcaster_LoadUI, "blizzard-ui")
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_CooldownBroadcaster")
        return false, "DISABLED"
    end)
    T.same({CooldownBroadcaster_LoadUI()}, {false, "DISABLED"})
end)

for _, service in ipairs(panelServices) do
    local api, addon, interaction, frameName = unpack(service)
    test("Forever " .. api .. " registers the stock interaction load request", function()
        local st = sourceClient("forever")
        if not st then return end
        T.eq(st.installedFrom[api], "blizzard-ui")
        T.eq(_G[frameName], nil)
        local requested = 0
        local frame = CreateFrame("Frame")
        frame:Hide()
        H.stub(_G, frameName, nil)
        H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
            T.eq(name, addon)
            requested = requested + 1
            _G[frameName] = frame
            return true
        end)
        H.stub(_G, "ShowUIPanel", function(panel) if panel then panel:Show() end end)
        local manager = Mixin(CreateFrame("Frame"), PlayerInteractionFrameManagerMixin)
        manager:ShowFrame(Enum.PlayerInteractionType[interaction])
        T.eq(requested, 1)
        T.eq(frame:IsShown(), true)
    end)
end

test("Forever Black Market entry points honor the panel load result", function()
    local st = sourceClient("forever")
    if not st then return end
    for _, api in ipairs({"BlackMarket_LoadUI", "ShowBlackMarketFrame", "HideBlackMarketFrame"}) do
        T.eq(st.installedFrom[api], "blizzard-ui")
    end
    T.eq(BlackMarketFrame, nil)
    local loaded, calls = false, {}
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_BlackMarketUI")
        return loaded
    end)
    H.stub(C_AddOns, "IsAddOnLoaded", function(name)
        T.eq(name, "Blizzard_BlackMarketUI")
        return loaded
    end)
    H.stub(_G, "BlackMarketFrame_Show", function() calls[#calls + 1] = "show" end)
    H.stub(_G, "BlackMarketFrame_Hide", function() calls[#calls + 1] = "hide" end)
    ShowBlackMarketFrame()
    HideBlackMarketFrame()
    T.same(calls, {})
    loaded = true
    ShowBlackMarketFrame()
    HideBlackMarketFrame()
    T.same(calls, {"show", "hide"})
end)

test("Era omits the Forever service entry points", function()
    if not sourceClient("era") then return end
    for _, service in ipairs(panelServices) do T.eq(_G[service[1]], nil) end
    for _, api in ipairs({"CooldownBroadcaster_LoadUI", "BlackMarket_LoadUI", "ShowBlackMarketFrame", "HideBlackMarketFrame"}) do
        T.eq(_G[api], nil)
    end
end)

finish()
