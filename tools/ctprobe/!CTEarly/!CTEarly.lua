-- !CTEarly: a development probe for CheckThat issue 286. Not shipped. Its name sorts before CheckThat both case-sensitively and not, so
-- the game loads it first. It records whether the CheckThat global exists when ADDON_LOADED("CheckThat") reaches this addon's frame,
-- and at PLAYER_LOGIN, and whether AceAddon existed at this file's scope (then an earlier addon made AceAddon's event frame before this
-- addon's frame). Saved in CTEarlyDB.runs, one entry per session, the last ten kept. Only types and booleans: no names.
local VERSION = 1 -- v1: the first version (#286).
local function ace()
    local stub = rawget(_G, "LibStub")
    if type(stub) ~= "table" and type(stub) ~= "function" then return false, nil end
    local ok, lib, minor = pcall(stub, "AceAddon-3.0", true)
    return ok and lib ~= nil, ok and minor or nil
end
local function caLoaded(name) -- C_AddOns.IsAddOnLoaded's two answers, or nil where the client lacks it
    local ca = rawget(_G, "C_AddOns")
    if not (ca and ca.IsAddOnLoaded) then return nil end
    local ok, a, b = pcall(ca.IsAddOnLoaded, name)
    if not ok then return { error = tostring(a) } end
    return { loadedOrLoading = a, loaded = b }
end
local aceHere, aceMinor = ace()
local run = {
    version = VERSION,
    fileScope = { checkThat = type(rawget(_G, "CheckThat")), libStub = type(rawget(_G, "LibStub")), aceAddon = aceHere, aceAddonMinor = aceMinor },
    addonsBefore = 0, -- ADDON_LOADED events this frame saw before CheckThat's, its own included
}
local function reading()
    local a = ace()
    local g = rawget(_G, "CheckThat")
    local r = { global = g ~= nil, globalType = type(g), aceAddon = a, isAddOnLoaded = caLoaded("CheckThat") }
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
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, e, name)
    if e == "ADDON_LOADED" then
        if name == "!CTEarly" then
            CTEarlyDB = type(CTEarlyDB) == "table" and CTEarlyDB or {}
            CTEarlyDB.runs = CTEarlyDB.runs or {}
            run.build = table.concat({ GetBuildInfo() }, " ")
            local runs = CTEarlyDB.runs
            runs[#runs + 1] = run
            while #runs > 10 do table.remove(runs, 1) end
        end
        if name == "CheckThat" then
            run.atCheckThatLoaded = reading()
            C_Timer.After(0, function() run.nextFrame = reading() end) -- the next frame, after every handler of the event
        elseif not run.atCheckThatLoaded then
            run.addonsBefore = run.addonsBefore + 1
            run.aceBeforeCheckThat = ace() -- read at each load before CheckThat's; the last one says whether AceAddon existed before CheckThat's files ran
        end
    elseif e == "PLAYER_LOGIN" then
        run.atLogin = reading()
        print(("|cff66ccff!CTEarly|r v%d: CheckThat global at its ADDON_LOADED %s, at PLAYER_LOGIN %s; AceAddon at this file's scope %s"):format(VERSION,
            tostring(run.atCheckThatLoaded and run.atCheckThatLoaded.global), tostring(run.atLogin.global), tostring(run.fileScope.aceAddon)))
    end
end)
