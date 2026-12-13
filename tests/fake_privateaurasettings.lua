-- Blizzard_UnitFrame/Shared/CompactUnitFrame.lua. Settings only, no private aura registration or layout.
local st, installed, era = ...
local mixin = rawget(_G, "PrivateAuraAnchorSettingsContainerMixin")
if not mixin then return end

local function bind(key, fn)
    local path = "PrivateAuraAnchorSettingsContainerMixin." .. key
    if st.generated[path] and mixin[key] == st.generated[path] then
        mixin[key] = fn
        st.generated[path], st.installedFrom[path] = nil, "fake_privateaurasettings.lua"
        installed[#installed + 1] = path
    end
end

local function setting(key, default)
    local field = key:sub(1, 1):lower() .. key:sub(2)
    bind("Set" .. key, function(self, value) self[field] = value end)
    bind("Get" .. key, function(self)
        if default == nil then return self[field] end
        return self[field] or default
    end)
end

setting("AuraOrganizationType", Enum.RaidAuraOrganizationType.Legacy)
setting("PowerBarUsedHeight", 0)
if era then
    setting("BorderScale")
    setting("AuraSize", 11)
    setting("CenterDefensiveAuraSize", 22)
else
    setting("DebuffBorderScale")
    setting("BuffBorderScale")
    setting("DebuffAuraSize", 11)
    setting("BuffAuraSize", 11)
    setting("BigDefensiveAuraSize", 22)
end
