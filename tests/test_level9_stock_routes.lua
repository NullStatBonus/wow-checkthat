-- The stock initializer and enumerators share the same private cache.
local _, test, T, finish, H = dofile("tests/harness.lua")()

test("Forever container initializer refreshes both stock enumerator caches", function()
    local source = H.uiSourceDir("forever")
    if not source then return end
    T.finally(H.snapshot())
    local stock
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source,
        inspectUISource = function(_, env)
            if rawget(env, "ContainerFrameUtil_EnumerateContainerFrames") then stock = env end
        end })
    T.eq(st.installedFrom.InitializeEnumerateContainerFrames, "blizzard-ui")
    st.onUIFailure = function(path) error("source call failed: " .. path, 0) end
    local manager = stock.ContainerFrameSettingsManager
    H.stub(manager, "IsUsingCombinedBags", function() return false end)
    local frames = stock.ContainerFrameContainer
    local old, new = CreateFrame("Frame"), CreateFrame("Frame")
    local function first(enumerate)
        for _, frame in enumerate() do return frame end
    end
    H.stub(frames, "ContainerFrames", {old})
    InitializeEnumerateContainerFrames()
    T.eq(first(stock.ContainerFrameUtil_EnumerateContainerFrames), old)
    T.eq(first(stock.ContainerFrameUtil_EnumerateBagFrames), old)
    frames.ContainerFrames = {new}
    T.eq(first(stock.ContainerFrameUtil_EnumerateContainerFrames), old)
    T.eq(first(stock.ContainerFrameUtil_EnumerateBagFrames), old)
    InitializeEnumerateContainerFrames()
    T.eq(first(stock.ContainerFrameUtil_EnumerateContainerFrames), new)
    T.eq(first(stock.ContainerFrameUtil_EnumerateBagFrames), new)
end)

test("Era has no stock container cache initializer", function()
    local source = H.uiSourceDir("era")
    if not source then return end
    T.finally(H.snapshot())
    H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true,
        gameData = true, level8 = true, level9 = true, uiSource = source })
    T.eq(InitializeEnumerateContainerFrames, nil)
end)

finish()
