-- #393: the census's object type for a named frame, and the TOC fields GetAddOnMetadata answers. The ScrollingMessageFrame
-- type below is a test value: in game ChatFrame1 is a Frame on both clients (measured 2026-12-06), and objTypes is empty.
-- Both answer only when st.level9 is on (H.stubClient level9 = true); without it the fake client answers as before.
local ns, test, T, finish, H = dofile("tests/harness.lua")()

local function client(frame)
    local surf = H.clientSurface("forever")
    surf.frames = surf.frames or {}
    surf.game = surf.game or {}
    surf.game.frames = surf.game.frames or {}
    surf.game.frames.ChatFrame1 = frame
    return surf
end

test("a named frame has its measured object type at level 9 only", function()
    local restore = H.snapshot()
    T.finally(restore)
    local measured = { kind = "Frame", objType = "ScrollingMessageFrame", keys = { "buttonFrame" } }
    H.stubClient({ client = client(measured), widgets = true, gameData = true, level8 = true })
    T.eq(ChatFrame1:GetObjectType(), "Frame", "no level 9: the kind, as before")
    restore()
    H.stubClient({ client = client(measured), widgets = true, gameData = true, level8 = true, level9 = true })
    T.eq(ChatFrame1:GetObjectType(), "ScrollingMessageFrame", "level 9: the measured object type")
    T.eq(ChatFrame1:IsObjectType("ScrollingMessageFrame"), true, "and IsObjectType agrees")
end)

test("an old frame entry (no objType) keeps its kind at level 9", function()
    local restore = H.snapshot()
    T.finally(restore)
    H.stubClient({ client = client({ kind = "Frame" }), widgets = true, gameData = true, level8 = true, level9 = true })
    T.eq(ChatFrame1:GetObjectType(), "Frame")
end)

test("level 9: GetAddOnMetadata answers any TOC key, without regard to case; level 8 answers the five it measured", function()
    local restore = H.snapshot()
    T.finally(restore)
    local list = { { name = "Mock", fields = { title = "Mock", iconTexture = nil, icontexture = "Interface\\X", category = "Dev", group = "G",
        interface = "11509", savedvariables = "MockDB", optionaldeps = "A", requireddeps = "B", dependencies = "C", iconatlas = "At", ["x-site"] = "s" }, state = function() return true, true end } }
    H.stub(_G, "C_AddOns", { GetAddOnMetadata = function() end, IsAddOnLoaded = function() end })
    H.addons(list)
    T.eq(C_AddOns.GetAddOnMetadata("Mock", "Title"), "Mock")
    T.eq(C_AddOns.GetAddOnMetadata("Mock", "IconTexture"), nil, "not level 9: IconTexture reads nil")
    T.eq(C_AddOns.GetAddOnMetadata("Mock", "Interface"), nil)
    H.addons(list, true)
    for key, want in pairs({ IconTexture = "Interface\\X", CATEGORY = "Dev", group = "G", ["X-Site"] = "s" }) do
        T.eq(C_AddOns.GetAddOnMetadata("Mock", key), want, key)
    end
    -- gap W4: measured on Era 1.15.9 and Forever 1.60.1 (CTProbe v14), a TOC line the game keeps to itself reads nil in any case
    for _, key in ipairs({ "Interface", "INTERFACE", "SavedVariables", "OptionalDeps", "RequiredDeps", "Dependencies", "IconAtlas" }) do
        T.eq(C_AddOns.GetAddOnMetadata("Mock", key), nil, key .. " reads nil")
    end
    T.eq(C_AddOns.GetAddOnMetadata("Mock", "NoSuch"), nil, "a key with no TOC line reads nil")
    T.eq(select("#", C_AddOns.GetAddOnMetadata("Nobody", "Title")), 1, "an addon that is not installed answers one nil")
end)

finish()
