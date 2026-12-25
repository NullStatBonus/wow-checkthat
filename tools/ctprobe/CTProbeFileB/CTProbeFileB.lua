-- Companion of CTProbeSession (#1086, #1060): notes what the game made of this addon's own prepared saved variables file.
-- tools/ctprobe/damaged/README.md says what each prepared file holds. It never touches another addon's file.
local name = ...
local value, late = name .. "Value", name .. "Late"
CTProbeFiles = CTProbeFiles or {}
local seen = { atFile = type(_G[value]), errors = {} }
CTProbeFiles[name] = seen
local before = geterrorhandler()
seterrorhandler(function(message)
    if #seen.errors < 5 and tostring(message):find(name, 1, true) then
        seen.errors[#seen.errors + 1] = (tostring(message):gsub("Account([/\\])[^/\\]+", "Account%1<account>"):sub(1, 300))
    end
    return before(message)
end)
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, loaded)
    if loaded ~= name then return end
    seterrorhandler(before)
    seen.value, seen.late = tostring(_G[value]), tostring(_G[late])
    _G[value], _G[late] = "written by the addon", "written by the addon"
end)
