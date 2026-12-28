-- The public settings keys, shared by the settings window and /ct get|set so both validate the same way.
-- Plain Lua: the saved profile comes from ns.addon.db or the defaults, and Settings.onChange is set by the card.
local _, ns = ...
local L = ns.L

local Settings = { onChange = function() end }
ns.Settings = Settings

local function profile()
    return ns.addon and ns.addon.db and ns.addon.db.profile or ns.defaults.profile
end
Settings.profile = profile

-- key -> { field in profile.card, kind = "int" | "bool", min, max }
Settings.keys = {
    ["card.scale"] = { field = "scale", kind = "int", min = 50, max = 200 },
    ["card.background-opacity"] = { field = "backgroundOpacity", kind = "int", min = 0, max = 100 },
    ["card.text-opacity"] = { field = "textOpacity", kind = "int", min = 0, max = 100 },
    ["card.locked"] = { field = "locked", kind = "bool" },
    ["card.sound"] = { field = "sound", kind = "bool" },
}
Settings.order = { "card.scale", "card.background-opacity", "card.text-opacity", "card.locked", "card.sound" }

function Settings.Syntax(key)
    local k = Settings.keys[key]
    if not k then
        return L["Unknown setting. Type /ct get."]
    end
    if k.kind == "bool" then return L["Wrong value. %s accepts on or off."]:format(key) end
    return L["Wrong value. %s accepts a whole number from %d to %d."]:format(key, k.min, k.max)
end

function Settings.Get(key)
    local k = Settings.keys[key]
    if not k then return nil end
    return profile().card[k.field]
end

-- Value as shown to the player.
function Settings.Value(key)
    local v = Settings.Get(key)
    if type(v) == "boolean" then return v and "on" or "off" end
    return tostring(v)
end

-- Validates and stores. value is a string (command) or a number/boolean (settings window).
-- Returns ok, message. Nothing is written on a rejected value.
function Settings.Set(key, value)
    local k = Settings.keys[key]
    if not k then return false, Settings.Syntax(key) end
    local v
    if k.kind == "bool" then
        if value == true or value == "on" then v = true
        elseif value == false or value == "off" then v = false
        else return false, Settings.Syntax(key) end
    else
        local n = tonumber(value)
        if type(value) == "string" and not value:match("^%d+$") then n = nil end
        if not n or n ~= math.floor(n) or n < k.min or n > k.max then return false, Settings.Syntax(key) end
        v = n
    end
    profile().card[k.field] = v
    Settings.onChange()
    if ns.App and ns.App.Log then ns.App.Log(("setting %s = %s"):format(key, tostring(v))) end -- a plan can check a change from chat
    return true, L["%s = %s"]:format(key, Settings.Value(key))
end

function Settings.ResetPosition()
    profile().card.pos = nil
    Settings.onChange()
end

-- The Card tab's Default look: size and opacity, not the position or the lock.
function Settings.DefaultLook()
    for _, field in ipairs({ "scale", "backgroundOpacity", "textOpacity" }) do
        profile().card[field] = ns.defaults.profile.card[field]
    end
    Settings.onChange()
end

-- One theme for every CheckThat window. The id of the own theme is saved in profiles, and must never match a theme of the library. Made again when a newer LibThatThat replaces the one that made it.
-- A window that is already there stays with the themes that made it, so those follow each later choice.
local themes, factory
local older = {}
function Settings.Themes()
    local lib = ns.LTTProvider and ns.LTTProvider(21, "NewThemes")
    local db = ns.addon and ns.addon.db
    if not (lib and db) then return nil end
    if themes and factory == lib.NewThemes then return themes end
    if themes then older[#older + 1] = themes end
    local made
    made = assert(lib.NewThemes({
        id = "CheckThat", addon = L["CheckThat"], saved = db.global,
        themes = { { id = "checkthat-black", title = L["Black"], style = { ["surface.panel.fill"] = { 0, 0, 0 } } } },
        look = function() return profile().look end,
        get = function() return profile().theme end,
        set = function(id) profile().theme = id; return true end,
        applied = function()
            Settings.onChange()
            if made == themes then for _, old in ipairs(older) do old.Refresh() end end
        end,
    }))
    themes, factory = made, lib.NewThemes
    return themes
end

-- card = true for the card, Categories and the picker: they have their own size and opacity in the Card tab.
function Settings.Style(card)
    local t = Settings.Themes()
    return t and t.Style(card and { look = false } or nil) or nil
end

-- Players from before the themes keep the black card at the opacity they saw. sv is the saved table before AceDB opens it:
-- every profile in it is old, also one that a character uses and that saved nothing. Later profiles start with the defaults.
function Settings.KeepLook(sv)
    if type(sv) ~= "table" or type(sv.global) == "table" and sv.global.lookRev then return end
    if type(sv.profiles) ~= "table" then sv.profiles = {} end
    local names = {}
    for name, saved in pairs(sv.profiles) do if type(saved) == "table" then names[name] = true end end
    for _, name in pairs(type(sv.profileKeys) == "table" and sv.profileKeys or {}) do names[name] = true end
    for name in pairs(names) do
        local saved = type(sv.profiles[name]) == "table" and sv.profiles[name] or {}
        sv.profiles[name] = saved
        if type(saved.card) ~= "table" then saved.card = {} end
        if saved.theme == nil then saved.theme = "checkthat-black" end
        if saved.card.backgroundOpacity == nil then saved.card.backgroundOpacity = 90 end
    end
end

-- The name of the profile in use, or nil before the saved settings load.
function Settings.ProfileName()
    local db = ns.addon and ns.addon.db
    if not db then return nil end
    local ok, name = pcall(db.GetCurrentProfile, db)
    return ok and type(name) == "string" and name or nil
end

local function profileKey(key)
    return type(key) == "string" and key:find("%S") and not key:find("%z")
end

-- Read raw saved keys so drawing the page does not initialize lazy AceDB sections.
local function profileStore()
    local db = ns.addon and ns.addon.db
    local active = Settings.ProfileName()
    local character = db and db.keys and db.keys.char
    if not profileKey(active) or not profileKey(character) or type(db.sv) ~= "table" then
        return nil, L["Profile management is unavailable."]
    end
    local current = { owner = db, active = active, character = character, default = "Default", names = {}, deletable = {} }
    local reserved = { [active] = true, [character] = true, Default = true }
    if type(db.sv.profileKeys) ~= "table" or (db.sv.profiles ~= nil and type(db.sv.profiles) ~= "table") then
        return nil, L["Profile management is unavailable."]
    end
    -- AceDB deletion clears assignments. Protect both the character and its selected key.
    for name, assigned in pairs(db.sv.profileKeys) do
        reserved[name] = true
        if profileKey(assigned) then reserved[assigned] = true end
    end
    local saved = db.sv.profiles or {}
    for name, values in pairs(saved) do
        if profileKey(name) and type(values) == "table" then
            current.names[#current.names + 1] = name
            if not reserved[name] then current.deletable[name] = true end
        end
    end
    return current, saved, reserved
end

function Settings.ReadProfiles()
    local current, reason = profileStore()
    if not current then return nil, reason end
    return current
end

function Settings.ApplyProfile(op, key, from)
    local current, saved, reserved = profileStore()
    if not current then return false, saved end
    if from ~= current.active or not profileKey(key) then
        return false, L["Profile changed. Select it again."]
    end
    local db, existing = current.owner, type(saved[key]) == "table"
    if op == "create" then
        if key:find("[|%c]") or key:match("^%s") or key:match("%s$") or select(2, key:gsub("[^\128-\191]", "")) > 50 then
            return false, L["Enter a name of 1 to 50 characters without vertical bars."]
        end
        local lower = key:lower()
        for _, names in ipairs({ reserved, saved }) do
            for name in pairs(names) do
                if type(name) == "string" and name:lower() == lower then return false, L["Choose a unique profile name."] end
            end
        end
        db:SetProfile(key)
    elseif op == "switch" and key ~= current.active and select(2, key:gsub("[^\128-\191]", "")) <= 50
        and (existing or (saved[key] == nil and (key == current.character or key == current.default))) then
        db:SetProfile(key)
    elseif op == "reset" and key == current.active then
        db:ResetProfile()
    elseif op == "copy" and key ~= current.active and existing then
        db:CopyProfile(key)
    elseif op == "delete" and current.deletable[key] then
        db:DeleteProfile(key)
    else
        return false, L["Profile changed. Select it again."]
    end
    return true
end

-- Raw text for chat. The existing settings description keeps its escaped bars.
function Settings.ProfileLine(raw)
    local name = Settings.ProfileName()
    return name and L["Profile in use: %s."]:format(raw and name or ns.Slash.Esc(name)) or nil
end

-- After a switch to another profile (the Profiles page): the debug switch keeps the value it had, the pages
-- show the new profile, and chat names it.
function Settings.ProfileChanged(debug)
    local p = profile()
    if debug ~= nil then p.debug = debug end
    local name = Settings.ProfileName() or "?"
    if ns.App then ns.App.Log("profile changed to " .. name) end
    if ns.Slash then ns.Slash.Print(L["Profile changed. Profile in use: %s."]:format(name)) end
    if ns.Options then pcall(ns.Options.Notify, true) end -- a redraw that fails leaves the switch as it is
end

-- Every saved setting as "key = value" lines for the status command.
function Settings.Status()
    local out = {}
    for _, key in ipairs(Settings.order) do out[#out + 1] = L["%s = %s"]:format(key, Settings.Value(key)) end
    return out
end
