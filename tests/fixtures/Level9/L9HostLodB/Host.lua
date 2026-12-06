-- Records what an addon's chunk and its ADDON_LOADED handler can see of the host's globals.
local name = ...
L9_HOST_SEEN = L9_HOST_SEEN or {}
local function look() return tostring(type(io)) .. "/" .. tostring(type(os)) .. "/" .. tostring(type(require)) end
L9_HOST_SEEN[name .. " chunk"] = look()
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, loaded) if loaded == name then L9_HOST_SEEN[name .. " event"] = look() end end)
