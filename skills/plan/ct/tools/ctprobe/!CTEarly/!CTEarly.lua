-- !CTEarly: a development probe for CheckThat issue 286. Not shipped. Its name sorts before CheckThat both case-sensitively and not, so
-- the game loads it first. It answers both load orders in one login: this file makes a frame before AceAddon's frame exists, then the
-- TOC loads the embedded LibStub and AceAddon-3.0 (AceAddon-3.0.lua line 38: AceAddon.frame = AceAddon.frame or CreateFrame(...), and
-- CheckThat's copy of the same version does not run again, so AceAddon's frame is the one made here), then !CTEarlyAfter.lua makes a
-- second frame. Each frame records whether the CheckThat global exists when ADDON_LOADED("CheckThat") reaches it. CheckThat sets the
-- global in OnInitialize, which AceAddon runs from its own frame's ADDON_LOADED. Saved in CTEarlyDB.runs, one entry per session, the last
-- ten kept. Only types and booleans: no names.
local _, ns = ...
local VERSION = 2 -- v2: one run, frames before and after AceAddon's (#286 review). v1: one frame, two runs.
ns.VERSION = VERSION
local function ace()
    local stub = rawget(_G, "LibStub")
    if type(stub) ~= "table" and type(stub) ~= "function" then return false, nil end
    local ok, lib, minor = pcall(stub, "AceAddon-3.0", true)
    return ok and lib ~= nil, ok and minor or nil
end
ns.ace = ace
local function caLoaded(name) -- C_AddOns.IsAddOnLoaded's two answers, or nil where the client lacks it
    local ca = rawget(_G, "C_AddOns")
    if not (ca and ca.IsAddOnLoaded) then return nil end
    local ok, a, b = pcall(ca.IsAddOnLoaded, name)
    if not ok then return { error = tostring(a) } end
    return { loadedOrLoading = a, loaded = b }
end
-- #424 H10: what geterrorhandler() returns before any addon sets one (type only; seterrorhandler is tried by CTProbe's H10 reader).
local function errorHandlerType()
    local g = rawget(_G, "geterrorhandler")
    if type(g) ~= "function" then return { fn = type(g) } end
    local ok, h = pcall(g)
    return { fn = "function", ok = ok, handler = ok and type(h) or tostring(h):sub(1, 80) }
end
local aceHere, aceMinor = ace()
local run = {
    version = VERSION,
    fileScope = { checkThat = type(rawget(_G, "CheckThat")), libStub = type(rawget(_G, "LibStub")), aceAddon = aceHere, aceAddonMinor = aceMinor,
        aceFrame = rawget(_G, "AceAddon30Frame") ~= nil, errorHandler = errorHandlerType() }, -- true only when an addon that sorts before this one made AceAddon's frame
    frames = {}, -- before, after: what each frame read at ADDON_LOADED("CheckThat"), with the order it got the event in
    addonsBefore = 0, -- ADDON_LOADED events the first frame saw before CheckThat's, its own included
}
ns.run = run
local seq = 0
local function reading()
    seq = seq + 1
    local a = ace()
    local g = rawget(_G, "CheckThat")
    local r = { seq = seq, global = g ~= nil, globalType = type(g), aceAddon = a, isAddOnLoaded = caLoaded("CheckThat") }
    local stub = rawget(_G, "LibStub")
    if a and stub then
        local ok, lib = pcall(stub, "AceAddon-3.0", true)
        if ok and lib and lib.GetAddon then
            local okGet, obj = pcall(lib.GetAddon, lib, "CheckThat", true)
            r.aceKnowsCheckThat = okGet and obj ~= nil
        end
    end
    return r
end
-- A frame that records the reading; the first one ("before") also keeps the saved variable, counts the loads and prints at login.
function ns.watch(label)
    local f = CreateFrame("Frame")
    f:RegisterEvent("ADDON_LOADED")
    if label == "before" then f:RegisterEvent("PLAYER_LOGIN") end
    f:SetScript("OnEvent", function(_, e, name)
        if e == "ADDON_LOADED" then
            if label == "before" then
                if name == "!CTEarly" then
                    CTEarlyDB = type(CTEarlyDB) == "table" and CTEarlyDB or {}
                    CTEarlyDB.runs = CTEarlyDB.runs or {}
                    run.build = table.concat({ GetBuildInfo() }, " ")
                    local runs = CTEarlyDB.runs
                    runs[#runs + 1] = run
                    while #runs > 10 do table.remove(runs, 1) end
                elseif name ~= "CheckThat" and not run.frames.before then
                    run.aceBeforeCheckThat = ace() -- at each load before CheckThat's; the last says whether AceAddon existed before CheckThat's files ran
                end
                if name ~= "CheckThat" and not run.frames.before then run.addonsBefore = run.addonsBefore + 1 end
            end
            if name == "CheckThat" and not run.frames[label] then
                run.frames[label] = reading()
                if label == "before" then C_Timer.After(0, function() run.nextFrame = reading() end) end -- after every handler of the event
            end
        elseif e == "PLAYER_LOGIN" then
            run.atLogin = reading()
            local b, a = run.frames.before, run.frames.after
            print(("|cff66ccff!CTEarly|r v%d: CheckThat global at ADDON_LOADED for the frame made before AceAddon's %s, after it %s; at PLAYER_LOGIN %s; AceAddon's frame existed before %s"):format(
                VERSION, tostring(b and b.global), tostring(a and a.global), tostring(run.atLogin.global), tostring(run.fileScope.aceFrame)))
        end
    end)
    return f
end
ns.watch("before")
