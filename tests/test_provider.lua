local _, test, T, finish, H = dofile("tests/harness.lua")()
local major = "LibThatThat-1.0"
local embeddedMinor = 21

local function checkReport(ns, minor, status)
    local pin = ns.LibThatThatPins[1]
    T.eq(pin.minor, embeddedMinor)
    local line = assert(ns.Log.Report():match("LibThatThat%-1%.0 [^\n]+"))
    T.ok(line:find("embedded=" .. embeddedMinor .. " active=" .. minor .. " status=" .. status, 1, true), line)
    T.ok(line:find("embeddedRevision=" .. pin.revision, 1, true), line)
    T.ok(line:find("embeddedSHA256=" .. pin.sha256, 1, true), line)
    T.ok(line:find("activeSource=unknown", 1, true), line)
    T.ok(not line:find("activeSHA256=", 1, true), line)
end

for _, client in ipairs({ "era", "forever" }) do
    for _, first in ipairs({ "peer", "embedded" }) do
        for _, peerMinor in ipairs({ 13, 14, 15, 16, 17, 18, 20, 21, 22 }) do
            test(client .. " " .. first .. " first with peer minor " .. peerMinor, function()
                T.finally(H.snapshot())
                H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
                H.stub(_G, "LibStub", nil)
                local ns = {}
                H.module(ns, "Core/Init")
                T.eq(ns.LTTProvider(14, "NewControl"), nil)
                H.module(ns, "Libs/LibStub/LibStub")
                local marker = function() return "peer" end
                local function loadPeer()
                    local lib = LibStub:NewLibrary(major, peerMinor)
                    if lib then
                        lib.NewControl = marker
                        lib.NewWindow = false
                        lib.NewProfilesPage = peerMinor < 16 and marker or false
                    end
                    return lib
                end
                local function loadEmbedded()
                    H.loadToc(ns, client == "era" and "CheckThat/CheckThat_Vanilla.toc" or "CheckThat/CheckThat_Camelot.toc")
                end
                if first == "peer" then
                    local peer = assert(loadPeer())
                    T.eq(ns.LTTProvider(14, "NewControl"), peerMinor >= 14 and peer or nil)
                    T.eq(ns.LTTProvider(15, "NewControl"), peerMinor >= 15 and peer or nil)
                    T.eq(ns.LTTProvider(14, "NewWindow"), nil)
                    T.eq(ns.LTTProvider(16, "NewProfilesPage"), nil)
                    loadEmbedded()
                else
                    loadEmbedded()
                    local real, minor = ns.LTTProvider(16, "NewControl", "NewWindow", "NewProfilesPage")
                    T.ok(real)
                    T.eq(minor, embeddedMinor)
                    checkReport(ns, embeddedMinor, "matching")
                    local control = real.NewControl
                    local upgraded = loadPeer()
                    if peerMinor <= embeddedMinor then
                        T.eq(upgraded, nil)
                        T.eq(real.NewControl, control)
                    else
                        T.eq(upgraded, real)
                    end
                end
                local active, minor = ns.LTTProvider(14, "NewControl")
                T.eq(active, LibStub(major))
                T.eq(minor, math.max(embeddedMinor, peerMinor))
                local peerOwns = peerMinor > embeddedMinor or (peerMinor == embeddedMinor and first == "peer")
                if peerOwns then
                    T.eq(active.NewControl, marker)
                    T.eq(active.NewControl(), "peer")
                    T.eq(ns.LTTProvider(14, "NewWindow"), nil)
                    T.eq(ns.LTTProvider(15, "NewControl", "NewWindow"), nil)
                    T.eq(ns.LTTProvider(16, "NewProfilesPage"), nil)
                else
                    T.ok(active.NewControl ~= marker)
                    T.eq(ns.LTTProvider(14, "NewControl", "NewWindow"), active)
                    T.eq(ns.LTTProvider(15, "NewControl", "NewWindow"), active)
                    T.eq(ns.LTTProvider(16, "NewProfilesPage"), active)
                    local page = active.NewProfilesPage({ read = function() end, apply = function() end })
                    T.eq(page.id, "profiles")
                    T.eq(type(page.render), "function")
                end
                checkReport(ns, minor, minor == embeddedMinor and "matching" or "newer")
                local control = active.NewControl
                H.module(ns, "Libs/LibThatThat-1.0/LibThatThat-1.0")
                T.eq(active.NewControl, control)
                active.NewControl = nil
                T.eq(ns.LTTProvider(14, "NewControl"), nil)
            end)
        end
    end
end

finish()
