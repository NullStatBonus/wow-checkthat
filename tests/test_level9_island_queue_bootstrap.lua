-- The Camelot TOC exposes the Island Queue loader before its panel loads.
local _, test, T, finish, H = dofile("tests/harness.lua")()

local function sourceClient(client)
    local source = H.uiSourceDir(client)
    if not source then return end
    T.finally(H.snapshot())
    return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
end

test("Forever Island Queue delegates panel availability to the stock addon loader", function()
    local st = sourceClient("forever")
    if not st then return end
    T.eq(st.installedFrom.IslandsQueue_LoadUI, "blizzard-ui")
    T.eq(IslandsQueueFrame, nil)
    local available, requests = false, 0
    local frame = CreateFrame("Frame")
    frame:Hide()
    H.stub(_G, "IslandsQueueFrame", nil)
    H.stub(_G, "LoadAddOnWithErrorHandling", function(name)
        T.eq(name, "Blizzard_IslandsQueueUI")
        requests = requests + 1
        if not available then return false, "DISABLED" end
        _G.IslandsQueueFrame = frame
        return true
    end)
    H.stub(_G, "ShowUIPanel", function(panel) if panel then panel:Show() end end)
    T.same({IslandsQueue_LoadUI()}, {false, "DISABLED"})
    T.eq(IslandsQueueFrame, nil)

    available = true
    local manager = Mixin(CreateFrame("Frame"), PlayerInteractionFrameManagerMixin)
    manager:ShowFrame(Enum.PlayerInteractionType.IslandQueue)
    T.eq(requests, 2)
    T.eq(frame:IsShown(), true)
end)

test("Era omits the Island Queue loader", function()
    if not sourceClient("era") then return end
    T.eq(IslandsQueue_LoadUI, nil)
end)

finish()
