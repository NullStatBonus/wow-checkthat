-- Every game API read lives here, guarded, returning nil when the function is missing. Model code never
-- calls the game directly: it gets Adapter.Env(), a table of the few reads it needs (plus read-only
-- access to other addons' saved globals, which is what the evidence checks read).
local _, ns = ...

local Adapter = {}
ns.Adapter = Adapter

-- A value the game hides (a secret value) reads as nil: a probe never guesses (#67).
local function secret(v)
    local f = _G.issecretvalue
    if type(f) ~= "function" then return false end
    local ok, s = pcall(f, v)
    return ok and s and true or false
end

local function pack(...) return { n = select("#", ...), ... } end

local function anySecret(r)
    for i = 2, r.n do if secret(r[i]) then return true end end
    return false
end

local function call(name, ...)
    local f = _G[name]
    if type(f) ~= "function" then return nil end
    local r = pack(pcall(f, ...))
    if r[1] then
        if anySecret(r) then return nil end
        return unpack(r, 2, r.n)
    end
end

-- A read on a client table (C_Item.GetItemCount), or the older global of the same name when the table or its function
-- is not there. The first spelling that has the function answers, also with nil. Missing, raising and secret reads are nil.
local function callName(space, name, ...)
    local t = _G[space]
    local f = type(t) == "table" and t[name] or nil
    if type(f) ~= "function" then return call(name, ...) end
    local r = pack(pcall(f, ...))
    if r[1] then
        if anySecret(r) then return nil end
        return unpack(r, 2, r.n)
    end
end

Adapter.IsSecret = secret

function Adapter.Env()
    local env = { IsSecret = secret }
    for _, name in ipairs({ "GetBuildInfo", "UnitName", "GetRealmName", "GetNormalizedRealmName", "UnitFullName", "time", "date", "GetMoney", "GetGuildInfo", "GetLocale", "BNGetInfo" }) do
        env[name] = function(...) return call(name, ...) end
    end
    -- Reads for the state probes (#67). Model asks for these names, so the client's spelling of each function stays here.
    env.ContainerFreeSlots = function(bag) return callName("C_Container", "GetContainerNumFreeSlots", bag) end
    env.ItemCount = function(id) return callName("C_Item", "GetItemCount", id) end
    -- What a named frame says: nil for a missing frame, one with no GetText, a raising read, a hidden (secret) value or one that is not text.
    env.FrameText = function(name)
        local ok, t = pcall(function()
            local f = type(name) == "string" and _G[name] or nil
            if type(f) ~= "table" or type(f.GetText) ~= "function" then return nil end
            local v = f:GetText()
            if secret(v) or type(v) ~= "string" then return nil end
            return v
        end)
        return ok and t or nil
    end
    -- The bind-location and in-combat probes (#67): text and true or false, and nil when the game does not answer or hides it.
    env.BindLocation = function()
        local v = call("GetBindLocation")
        return type(v) == "string" and v or nil
    end
    env.InCombat = function()
        local f = _G.InCombatLockdown
        if type(f) ~= "function" then return nil end
        local ok, r = pcall(f)
        if not ok or secret(r) then return nil end
        return r and true or false
    end
    -- Plan.REV = 5 read-only probes (#478): layout, tooltip, CVar, and global-taint checks, all secret()-guarded.
    local function frameOf(name)
        local f = type(name) == "string" and _G[name] or nil
        if secret(f) or type(f) ~= "table" then return nil end
        return f
    end
    local function frameVis(f)
        if type(f.IsVisible) == "function" then
            local ok, v = pcall(f.IsVisible, f)
            if not ok or secret(v) then return nil end
            return v and true or false
        elseif type(f.IsShown) == "function" then
            local ok, v = pcall(f.IsShown, f)
            if not ok or secret(v) then return nil end
            return v and true or false
        end
        return true
    end
    local function scaledBounds(f)
        if not frameVis(f) then return nil end
        if type(f.GetRect) ~= "function" then return nil end
        local ok, l, b, w, h = pcall(f.GetRect, f)
        if not ok or secret(l) or secret(b) or secret(w) or secret(h) then return nil end
        if type(l) ~= "number" or type(b) ~= "number" or type(w) ~= "number" or type(h) ~= "number" then return nil end
        local s = 1
        if type(f.GetEffectiveScale) == "function" then
            local sok, sv = pcall(f.GetEffectiveScale, f)
            if sok and not secret(sv) and type(sv) == "number" and sv > 0 then s = sv end
        end
        return l * s, b * s, w * s, h * s
    end
    env.FrameRect = function(name)
        local f = frameOf(name); if not f then return nil end
        local l, b, w, h = scaledBounds(f)
        if not l then return nil end
        return ("%.1f,%.1f,%.1f,%.1f"):format(l, b, w, h)
    end
    env.FrameOverlap = function(name, other)
        local f1, f2 = frameOf(name), frameOf(other)
        if not (f1 and f2) then return nil end
        if frameVis(f1) == false or frameVis(f2) == false then return false end
        local l1, b1, w1, h1 = scaledBounds(f1)
        local l2, b2, w2, h2 = scaledBounds(f2)
        if not (l1 and l2) then return nil end
        return (l1 < l2 + w2) and (l1 + w1 > l2) and (b1 < b2 + h2) and (b1 + h1 > b2)
    end
    env.FrameAlpha = function(name)
        local f = frameOf(name); if not f then return nil end
        local fn = type(f.GetEffectiveAlpha) == "function" and f.GetEffectiveAlpha or (type(f.GetAlpha) == "function" and f.GetAlpha or nil)
        if not fn then return nil end
        local ok, v = pcall(fn, f)
        if not ok or secret(v) or type(v) ~= "number" then return nil end
        return v
    end
    env.FrameStrata = function(name)
        local f = frameOf(name); if not f or type(f.GetFrameStrata) ~= "function" then return nil end
        local ok, v = pcall(f.GetFrameStrata, f)
        if not ok or secret(v) or type(v) ~= "string" then return nil end
        return v
    end
    env.FrameTexture = function(name)
        local f = frameOf(name); if not f then return nil end
        local target = type(f.GetTexture) == "function" and f or (type(f.texture) == "table" and type(f.texture.GetTexture) == "function" and f.texture)
            or (type(f.icon) == "table" and type(f.icon.GetTexture) == "function" and f.icon) or nil
        if not target then return nil end
        local ok, v = pcall(target.GetTexture, target)
        if not ok or secret(v) or v == nil then return nil end
        return tostring(v)
    end
    env.FrameEnabled = function(name)
        local f = frameOf(name); if not f or type(f.IsEnabled) ~= "function" then return nil end
        local ok, v = pcall(f.IsEnabled, f)
        if not ok or secret(v) then return nil end
        return v and true or false
    end
    env.CVarValue = function(name)
        if type(name) ~= "string" or name == "" then return nil end
        local v = callName("C_CVar", "GetCVar", name)
        return type(v) == "string" and v or nil
    end
    env.TooltipLine = function(name, line)
        local base = type(name) == "string" and name ~= "" and name or "GameTooltip"
        local tt = frameOf(base)
        if not tt then return nil end
        if line ~= nil then
            local fs = frameOf(base .. "TextLeft" .. tostring(line))
            if not fs or type(fs.GetText) ~= "function" then return nil end
            local ok, v = pcall(fs.GetText, fs)
            if not ok or secret(v) or type(v) ~= "string" then return nil end
            return v
        end
        local parts = {}
        local n = type(tt.NumLines) == "function" and select(2, pcall(tt.NumLines, tt)) or 10
        if type(n) ~= "number" or n < 1 then n = 10 end
        for i = 1, math.min(n, 30) do
            local fs = frameOf(base .. "TextLeft" .. i)
            if fs and type(fs.GetText) == "function" then
                local ok, v = pcall(fs.GetText, fs)
                if ok and not secret(v) and type(v) == "string" and v ~= "" then parts[#parts + 1] = v end
            end
        end
        return #parts > 0 and table.concat(parts, "\n") or nil
    end
    env.IsSecure = function(name, key)
        local f = _G.issecurevariable
        if type(f) ~= "function" or type(name) ~= "string" or name == "" then return nil end
        local ok, sec
        if type(key) == "string" and key ~= "" then
            local tbl = _G[name]
            if type(tbl) ~= "table" then return nil end
            ok, sec = pcall(f, tbl, key)
        else
            ok, sec = pcall(f, name)
        end
        if not ok or secret(sec) then return nil end
        return sec and true or false
    end
    -- Missing or failing reads as in combat: nothing may run when the game cannot say.
    env.InCombatLockdown = function()
        local f = _G.InCombatLockdown
        if type(f) ~= "function" then return true end
        local ok, r = pcall(f)
        if not ok then return true end
        return r and true or false
    end
    env.IsAddOnLoaded = function(addon)
        local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
        if type(f) ~= "function" then return nil end
        local ok, loaded = pcall(f, addon)
        if not ok then return nil end -- unknown, never "false": a missing answer must not satisfy an eq false check
        return loaded and true or false
    end
    -- Reads for the client census (Model/Census.lua); the functions are below.
    for _, name in ipairs({ "After", "Clock", "CensusNextKey", "CensusType", "CensusOpen", "CensusMember", "CensusEnumOpen", "CensusEnumMember", "CensusOpenPath", "CensusFrame", "CensusScripts", "CensusTemplates", "CensusWidget", "CensusWidgetKinds", "LoadedAddons", "SlashOwner", "CensusReturns", "CensusCVarNames", "CensusCVarDefault", "CensusFonts", "CensusQualityColors" }) do
        env[name] = function(...) return Adapter[name](...) end
    end
    return setmetatable(env, { __index = _G })
end

-- Publishes a table as a game global, for the one public API other addons call.
function Adapter.Export(name, value) return (pcall(rawset, _G, name, value)) end

function Adapter.Now() return call("time") end
function Adapter.LogTimestamp() return call("date", "%H:%M:%S") end

-- The addon's own version from the TOC ("unknown" when the client cannot say).
function Adapter.Version()
    local f = (_G.C_AddOns and _G.C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
    if type(f) ~= "function" then return "unknown" end
    local ok, v = pcall(f, ns.name, "Version")
    return ok and type(v) == "string" and v ~= "" and v or "unknown"
end
ns.version = Adapter.Version()
-- The TOC version of another addon (the one under test), or nil when it is not installed, has no version or the client cannot say.
function Adapter.AddonVersion(name)
    if type(name) ~= "string" or name == "" then return nil end
    local f = (_G.C_AddOns and _G.C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, name, "Version")
    if ok and type(v) == "string" and v ~= "" and v ~= "unknown" then return v end
    return nil
end
-- The player's class token (MAGE, HUNTER...), or nil when the game cannot say. env is the game, or a fake in tests.
function Adapter.ClassToken(env)
    env = env or _G
    local f = env.UnitClass
    if type(f) ~= "function" then return nil end
    local ok, _, token = pcall(f, "player")
    return ok and type(token) == "string" and token ~= "" and token or nil
end
-- The names of the professions the player knows, as a set, or nil when the game cannot say. A client with
-- GetProfessions lists only professions; an older one lists every skill line that is not a header.
function Adapter.Professions(env)
    env = env or _G
    local names = {}
    if type(env.GetProfessions) == "function" and type(env.GetProfessionInfo) == "function" then
        local got = { pcall(env.GetProfessions) }
        if not got[1] then return nil end
        for i = 2, 7 do
            local ix = got[i]
            if ix ~= nil then
                local ok, name = pcall(env.GetProfessionInfo, ix)
                if ok and type(name) == "string" then names[name] = true else return nil end
            end
        end
        return names
    end
    if type(env.GetNumSkillLines) == "function" and type(env.GetSkillLineInfo) == "function" then
        local ok, n = pcall(env.GetNumSkillLines)
        if not ok or type(n) ~= "number" or n == 0 then return nil end -- no lines yet (before the skill data loads)
        for i = 1, n do
            local ok2, name, header, expanded = pcall(env.GetSkillLineInfo, i)
            if ok2 and header and not expanded then return nil end -- a collapsed header hides its lines: unknown, not missing
            if ok2 and type(name) == "string" and not header then names[name] = true end
        end
        return names
    end
    return nil
end
-- Runs fn after sec seconds. Returns true when it is scheduled, false when the client has no timers or refuses.
function Adapter.After(sec, fn)
    local f = _G.C_Timer and _G.C_Timer.After
    if type(f) ~= "function" then return false end
    return (pcall(f, sec, fn))
end
-- Plays a sound file on a sound channel (#229). True when the game accepted it, nil when it cannot play files.
function Adapter.PlaySoundFile(path, channel)
    local f = _G.PlaySoundFile
    if type(f) ~= "function" then return nil end
    local ok, willPlay = pcall(f, path, channel)
    if not ok then return nil end
    return willPlay ~= false
end
-- Milliseconds from the profiling clock, or nil when the client has none.
function Adapter.Clock()
    local ok, v = pcall(function() return _G.debugprofilestop() end)
    return ok and type(v) == "number" and v or nil
end
-- The census reads globals with rawget and next, so no __index or __newindex of a game table runs.
-- One step through _G: the key after cursor (nil starts, and nil comes back at the end), as ok, key. ok is false
-- when next fails (the table changed under the walk). The caller keeps the cursor between frames.
function Adapter.CensusNextKey(cursor)
    local ok, k = pcall(next, _G, cursor)
    if ok then return true, k end
    return false
end
-- Who registered a slash command (#244): the addon that wrote the SLASH_<KEY><n> global whose value is cmd, "game" when the game
-- defined it, or nil when no registered command has that text or the client cannot say. issecurevariable names the addon that
-- last wrote a global (measured on both clients, docs/contracts.md).
-- The second value says how it was decided, for the debug log: the SLASH_ global and its owner, or why there is none.
function Adapter.SlashOwner(cmd)
    if type(cmd) ~= "string" then return nil, "not text" end
    local list, check = _G.SlashCmdList, _G.issecurevariable
    if type(list) ~= "table" then return nil, "no SlashCmdList" end
    if type(check) ~= "function" then return nil, "no issecurevariable" end
    cmd = cmd:lower()
    local keys = {}
    -- The game's SlashCmdList is a proxy: Blizzard moves the entries into its metatable's __index table and wipes the list
    -- (measured by the census on both clients, 2026-11-28; #269). Read both, with next, so no metamethod runs.
    local okKeys = pcall(function()
        local seen = {}
        local function add(t) for key in next, t do if not seen[key] then seen[key] = true; keys[#keys + 1] = key end end end
        add(list)
        local mt = getmetatable(list)
        if type(mt) == "table" and type(rawget(mt, "__index")) == "table" then add(rawget(mt, "__index")) end
    end)
    if not okKeys then return nil, "SlashCmdList cannot be listed" end
    local found
    for _, key in ipairs(keys) do
        -- One key at a time: a key that cannot be read skips itself, never the rest.
        local ok, name = pcall(function()
            if type(key) ~= "string" then return nil end
            for n = 1, 20 do
                local g = "SLASH_" .. key .. n
                local v = _G[g]
                if v == nil then return nil end
                if type(v) == "string" and v:lower() == cmd then return g end
            end
        end)
        if ok and name then found = name; break end
    end
    if not found then return nil, ("no SLASH_ global holds it (%d keys)"):format(#keys) end
    local ok2, secure, by = pcall(check, found)
    if not ok2 then return nil, found .. ": issecurevariable failed" end
    if secure then return "game", found .. " secure" end
    if type(by) == "string" and by ~= "" then return by, found .. " by " .. by end
    return nil, found .. " insecure, owner not named"
end
-- The Lua type of one global, or nil when it is gone. The second value is false for a name an addon defined
-- (issecurevariable), true for one the game defined, and nil when the client cannot tell.
-- The third value is the global itself when it is a number, a boolean or a string (a value the census may keep), else nil.
function Adapter.CensusType(name)
    local ok, v = pcall(rawget, _G, name)
    if not ok or v == nil then return nil end
    local secure
    if type(_G.issecurevariable) == "function" then
        local ok2, s = pcall(_G.issecurevariable, name)
        if ok2 and type(s) == "boolean" then secure = s end
    end
    local tv = type(v)
    return tv, secure, (tv == "number" or tv == "boolean" or tv == "string") and v or nil
end
-- The member check of a table: issecurevariable(table, key), when this client accepts a table; nil when it does not.
local function memberCheck()
    local f = _G.issecurevariable
    if type(f) ~= "function" then return nil end
    local ok, r = pcall(f, {}, "x")
    if not ok or type(r) ~= "boolean" then return nil end
    return function(t, k)
        local ok2, s = pcall(f, t, k)
        if ok2 and type(s) == "boolean" then return s end
        return nil
    end
end
-- Opens a table global for member reads: a handle, whether it is a frame (its [0] is the userdata) and whether addon
-- members can be told apart. The handle is nil when the global is not a table or cannot be read, or is a frame.
-- A table whose entries live in its metatable's __index table (Blizzard's SlashCmdList and ChatTypeInfo: the list is
-- wiped and read through __index) is read through that table instead; the fourth value is then true. Only rawget,
-- next and getmetatable touch it, so no metamethod runs.
local function proxied(t)
    local okn, first = pcall(next, t)
    if not okn or first ~= nil then return nil end
    local okm, mt = pcall(getmetatable, t)
    if not okm or type(mt) ~= "table" then return nil end
    local oki, index = pcall(rawget, mt, "__index")
    if oki and type(index) == "table" then return index end
end
function Adapter.CensusOpen(name)
    local ok, t = pcall(rawget, _G, name)
    if not ok or type(t) ~= "table" then return nil end
    local okz, zero = pcall(rawget, t, 0)
    if okz and type(zero) == "userdata" then return nil, true end
    local check = memberCheck()
    local index = proxied(t)
    if index then return { t = index, check = check }, false, check ~= nil, true end
    return { t = t, check = check }, false, check ~= nil
end
-- Opens the table at _G[name][key] (one level below a table global) for member reads, as CensusOpen does. Returns nil
-- for a value that is not a table, cannot be read, or is a frame (the second value is then true).
function Adapter.CensusOpenPath(name, key)
    local ok, t = pcall(function() local top = rawget(_G, name); return rawget(proxied(top) or top, key) end)
    if not ok or type(t) ~= "table" then return nil end
    local okz, zero = pcall(rawget, t, 0)
    if okz and type(zero) == "userdata" then return nil, true end
    return { t = proxied(t) or t, check = memberCheck() }
end
-- One member of an opened table: the key after cursor, as ok, key, type, keep, unknown. ok is false when next fails;
-- key is nil at the end. keep is false for a member an addon added. unknown is true when the member check gave no
-- answer for this key (the member is kept). Only next touches the table, so no __index runs.
-- The sixth value is the member itself when it is a number, a boolean or a string, else nil.
function Adapter.CensusMember(h, cursor)
    local ok, k, v = pcall(next, h.t, cursor)
    if not ok then return false end
    if k == nil then return true end
    local tv = type(v)
    local scalar = (tv == "number" or tv == "boolean" or tv == "string") and v or nil
    if not h.check then return true, k, tv, true, false, scalar end
    local s = h.check(h.t, k)
    return true, k, tv, s ~= false, s == nil, scalar
end
-- One named frame: { kind, protected, keys }, or { forbidden = true } for a forbidden frame (any call but IsForbidden
-- raises), or nil when the global is not a frame. keys are its child keys (string keys whose value is a frame or
-- region), at most 40, from at most 200 members. GetObjectType and IsProtected only read.
function Adapter.CensusFrame(name)
    local ok, f = pcall(rawget, _G, name)
    if not ok or type(f) ~= "table" then return nil end
    local okz, zero = pcall(rawget, f, 0)
    if not okz or type(zero) ~= "userdata" then return nil end
    local okf, forbidden = pcall(function() return f:IsForbidden() end)
    if okf and forbidden then return { forbidden = true } end
    local okk, kind = pcall(function() return f:GetObjectType() end)
    if not okk or type(kind) ~= "string" then return nil end
    local okp, protected = pcall(function() return f:IsProtected() end)
    -- The type the widget's own metatable answers (its GetObjectType, not one a mixin put on the frame), for ChatFrame1 (#393).
    local objType
    pcall(function()
        local mt = getmetatable(f)
        local idx = type(mt) == "table" and rawget(mt, "__index")
        local fn = type(idx) == "table" and rawget(idx, "GetObjectType")
        if type(fn) == "function" then
            local t = fn(f)
            if type(t) == "string" then objType = t end
        end
    end)
    local keys, seen = {}, 0
    pcall(function()
        for k, v in next, f do
            seen = seen + 1
            if seen > 200 or #keys >= 40 then break end
            if type(k) == "string" and type(v) == "table" and type(rawget(v, 0)) == "userdata" then keys[#keys + 1] = k end
        end
    end)
    return { kind = kind, objType = objType, protected = okp and protected and true or nil, keys = keys[1] and keys or nil }
end
-- Opens one enum, Enum[name], for value reads: a handle, or nil when Enum or the enum is not a table or cannot be read.
function Adapter.CensusEnumOpen(name)
    local ok, e = pcall(rawget, _G, "Enum")
    if not ok or type(e) ~= "table" then return nil end
    local ok2, t = pcall(rawget, e, name)
    if not ok2 or type(t) ~= "table" then return nil end
    return { t = t, check = memberCheck() }
end
-- One value of an opened enum: ok, key, the value when it is a number (else nil), keep. As CensusMember, only next
-- touches the table, and keep is false for a key an addon added.
function Adapter.CensusEnumMember(h, cursor)
    local ok, k, v = pcall(next, h.t, cursor)
    if not ok then return false end
    if k == nil then return true end
    local keep = true
    if h.check then keep = h.check(h.t, k) ~= false end
    return true, k, type(v) == "number" and v or nil, keep
end
-- The widget types the census samples.
function Adapter.CensusWidgetKinds()
    return { "Frame", "Button", "CheckButton", "EditBox", "ScrollFrame", "Slider", "StatusBar", "Cooldown", "Model", "MessageFrame",
        "ScrollingMessageFrame", "SimpleHTML", "ColorSelect", "GameTooltip", "FontString", "Texture",
        "Font", "AnimationGroup", "Animation", "Line", "MaskTexture", "PlayerModel", "DressUpModel", "ModelScene" }
end
-- Hidden sample frames with no name, kept for the session: a frame cannot be freed.
local samples
-- The sorted method names on the metatable of a sample widget, or nil when CreateFrame refuses the type.
function Adapter.CensusWidget(kind)
    samples = samples or {}
    local ok, obj = pcall(function()
        if samples[kind] then return samples[kind] end
        local made
        local REGION = { FontString = "CreateFontString", Texture = "CreateTexture", Line = "CreateLine", MaskTexture = "CreateMaskTexture",
            AnimationGroup = "CreateAnimationGroup" }
        if REGION[kind] then
            samples.Frame = samples.Frame or _G.CreateFrame("Frame", nil, _G.UIParent)
            made = samples.Frame[REGION[kind]](samples.Frame)
        elseif kind == "Animation" then
            samples.Frame = samples.Frame or _G.CreateFrame("Frame", nil, _G.UIParent)
            samples.AnimationGroup = samples.AnimationGroup or samples.Frame:CreateAnimationGroup()
            made = samples.AnimationGroup:CreateAnimation()
        elseif kind == "Font" then
            made = _G.CreateFont("CheckThatCensusFont")
        else
            made = _G.CreateFrame(kind, nil, _G.UIParent)
            made:Hide()
        end
        samples[kind] = made
        return made
    end)
    if not ok or type(obj) ~= "table" then return nil end
    local methods
    ok = pcall(function()
        local index = getmetatable(obj).__index
        if type(index) ~= "table" then return end
        methods = {}
        for k, v in next, index do if type(k) == "string" and type(v) == "function" then methods[#methods + 1] = k end end
    end)
    return ok and methods or nil
end
-- The script handlers a widget type has, from a closed list of the names Blizzard's UI.xsd defines (HasScript only reads).
local SCRIPTS = { "OnLoad", "OnShow", "OnHide", "OnEvent", "OnUpdate", "OnSizeChanged", "OnAttributeChanged", "OnEnter", "OnLeave",
    "OnMouseDown", "OnMouseUp", "OnMouseWheel", "OnDragStart", "OnDragStop", "OnReceiveDrag", "OnClick", "OnDoubleClick", "PreClick",
    "PostClick", "OnValueChanged", "OnMinMaxChanged", "OnTextChanged", "OnTextSet", "OnChar", "OnCharComposition", "OnKeyDown", "OnKeyUp",
    "OnGamePadButtonDown", "OnGamePadButtonUp", "OnGamePadStick", "OnEnterPressed", "OnEscapePressed", "OnSpacePressed", "OnTabPressed",
    "OnArrowPressed", "OnEditFocusGained", "OnEditFocusLost", "OnInputLanguageChanged", "OnCursorChanged", "OnHyperlinkClick",
    "OnHyperlinkEnter", "OnHyperlinkLeave", "OnMessageScrollChanged", "OnVerticalScroll", "OnHorizontalScroll", "OnScrollRangeChanged",
    "OnTooltipSetItem", "OnTooltipSetUnit", "OnTooltipSetSpell", "OnTooltipSetQuest", "OnTooltipSetAchievement", "OnTooltipSetFramestack",
    "OnTooltipSetEquipmentSet", "OnTooltipSetDefaultAnchor", "OnTooltipCleared", "OnTooltipAddMoney", "OnCooldownDone", "OnColorSelect",
    "OnModelLoaded", "OnAnimFinished", "OnAnimStarted", "OnDressModel", "OnUpdateModel", "OnPlay", "OnPause", "OnStop", "OnFinished",
    "OnLoop", "OnExternalLink", "OnButtonUpdate", "OnError", "OnMovieFinished", "OnMovieShowSubtitle", "OnMovieHideSubtitle" }
function Adapter.CensusScripts(kind)
    local obj = samples and samples[kind]
    if type(obj) ~= "table" then return nil end
    local list = {}
    for _, n in ipairs(SCRIPTS) do
        local ok, has = pcall(function() return obj:HasScript(n) end)
        if ok and has then list[#list + 1] = n end
    end
    return list
end
-- The XML templates the client defines: a list of { name, type }, or nil when C_XMLUtil cannot list them. Nothing is created.
function Adapter.CensusTemplates()
    local x = _G.C_XMLUtil
    if type(x) ~= "table" or type(x.GetTemplates) ~= "function" then return nil end
    local ok, list = pcall(x.GetTemplates)
    if not ok or type(list) ~= "table" then return nil end
    local out = {}
    for _, t in ipairs(list) do
        if type(t) == "table" and type(t.name) == "string" then out[#out + 1] = { name = t.name, type = type(t.type) == "string" and t.type or nil } end
    end
    return out
end
-- Census rev 3 (#369): values the same for every player. A function by its name ("IsMacClient", "C_GameRules.IsHardcoreActive"),
-- read with rawget table by table so no metamethod runs.
local function gameFunction(name)
    local t, last = _G, nil
    for part in name:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        last = rawget(t, part)
        t = last
    end
    return type(last) == "function" and last or nil
end
-- What each named function answers with no arguments: { [name] = { n = count, [i] = value } }, numbers, booleans and strings
-- only (another value is left out of the list). A function the client lacks or that raises is left out.
function Adapter.CensusReturns(names)
    local out = {}
    for _, name in ipairs(names or {}) do
        local f = gameFunction(name)
        if f then
            local function collect(ok, ...) -- select("#") counts trailing and inner nils, which # on a table does not
                if not ok then return end
                local rec, keep = { n = select("#", ...) }, true
                for i = 1, rec.n do
                    local v = select(i, ...)
                    local tv = type(v)
                    if tv == "number" or tv == "boolean" or tv == "string" then rec[i] = v elseif v ~= nil then keep = false end
                end
                if keep then out[name] = rec end
            end
            collect(pcall(f))
        end
    end
    return out
end
-- The names of the console variables, or nil when the client cannot list them (one read). Era 1.15.9 and Forever 1.60.1 have
-- only the global ConsoleGetAllCommands (measured by the 1.2.0 census, 2026-12-05); a client with C_Console uses that.
function Adapter.CensusCVarNames()
    local console = _G.C_Console
    local all = (type(console) == "table" and console.GetAllCommands) or _G.ConsoleGetAllCommands
    if type(all) ~= "function" then return nil end
    local ok, list = pcall(all)
    if not ok or type(list) ~= "table" then return nil end
    local kind = _G.Enum and _G.Enum.ConsoleCommandType and _G.Enum.ConsoleCommandType.Cvar or 0
    local out = {}
    for _, c in ipairs(list) do
        if type(c) == "table" and c.commandType == kind and type(c.command) == "string" then out[#out + 1] = c.command end
    end
    return out
end
-- One console variable's default, never what the player set; nil when it cannot be read.
function Adapter.CensusCVarDefault(name)
    local cvar = _G.C_CVar
    local default = (type(cvar) == "table" and cvar.GetCVarDefault) or _G.GetCVarDefault
    if type(default) ~= "function" then return nil end
    local ok, v = pcall(default, name)
    if ok and type(v) == "string" then return v end
    return nil
end
-- The font of each named font object: { [name] = { path, size, flags } }.
function Adapter.CensusFonts(names)
    local out = {}
    for _, name in ipairs(names or {}) do
        local obj = rawget(_G, name)
        if type(obj) == "table" then
            local ok, path, size, flags = pcall(function() return obj:GetFont() end)
            if ok and type(path) == "string" and type(size) == "number" then out[name] = { path, size, type(flags) == "string" and flags or "" } end
        end
    end
    return out
end
-- The colour of each item quality 0 to 8: { [q] = { r, g, b, hex } }.
function Adapter.CensusQualityColors()
    local f = (_G.C_Item and _G.C_Item.GetItemQualityColor) or _G.GetItemQualityColor
    if type(f) ~= "function" then return nil end
    local out = {}
    for q = 0, 8 do
        local ok, r, g, b, hex = pcall(f, q)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" and type(hex) == "string" then out[q] = { r, g, b, hex } end
    end
    return out
end

-- The folder names of the loaded addons, or nil when the client cannot list them.
function Adapter.LoadedAddons()
    local ns_ = _G.C_AddOns or {}
    local count, info, loaded = ns_.GetNumAddOns or _G.GetNumAddOns, ns_.GetAddOnInfo or _G.GetAddOnInfo, ns_.IsAddOnLoaded or _G.IsAddOnLoaded
    if type(count) ~= "function" or type(info) ~= "function" or type(loaded) ~= "function" then return nil end
    local names = {}
    local ok = pcall(function()
        for i = 1, count() do
            local name = info(i)
            if type(name) == "table" then name = name.name end -- newer clients answer with a table
            if type(name) == "string" and loaded(name) then names[#names + 1] = name end
        end
    end)
    if ok then table.sort(names); return names end
end
-- The error handler is one slot shared by every addon. HookErrors sets ours over the current one (make(previous)
-- builds it) and does nothing when ours is still the current handler. Some addons take the slot and turn
-- seterrorhandler into a no-op (BugGrabber does: docs/contracts.md), so the call is checked by reading the
-- handler back. Returns true when ours is set. Returns nil when the client has no handler functions, and nil and
-- "blocked" when the set had no effect.
local oursHandler, previousHandler, blocked
-- Both client error frames receive type 0 (error) and type 1 (warning).
-- Leave Blizzard in charge of stack collection and dispatch. Never read locals.
local observedFrame, observedHandler, observing
function Adapter.HookErrors(make, record)
    local get, set = _G.geterrorhandler, _G.seterrorhandler
    if type(get) ~= "function" or type(set) ~= "function" then return nil end
    local ok, current = pcall(get)
    if not ok then return nil end
    local frame, hook = _G.ScriptErrorsFrame, _G.hooksecurefunc
    if record and type(frame) == "table" and type(frame.DisplayMessageInternal) == "function" and type(hook) == "function" then
        if _G.BugGrabber or type(current) ~= "function" then
            observing, blocked = false, true
            return nil, "blocked"
        end
        if frame ~= observedFrame then
            local installed = pcall(hook, frame, "DisplayMessageInternal", function(self, msg, kind, stack)
                if not observing or self ~= observedFrame or secret(kind) or kind ~= 0 or secret(msg) then return end
                if secret(stack) then stack = nil end
                pcall(record, msg, stack)
            end)
            if not installed then observing, blocked = false, true; return nil, "blocked" end
            observedFrame, observedHandler = frame, current
        end
        observing, blocked = true, false
        if current ~= observedHandler then return nil, "replaced" end
        return true, "observer"
    end
    if oursHandler ~= nil and current == oursHandler then return true end
    local built = make(current)
    if not (pcall(set, built)) then return nil end
    local ok2, now = pcall(get)
    if not ok2 or now ~= built then oursHandler, previousHandler, blocked = nil, nil, true; return nil, "blocked" end
    oursHandler, previousHandler, blocked = built, current, false
    return true
end
-- Restore only the slot we own. Another addon may have replaced our wrapper.
function Adapter.ReleaseErrors()
    observing = false
    if not oursHandler then return end
    local get, set = _G.geterrorhandler, _G.seterrorhandler
    if type(get) ~= "function" then return end
    local ok, current = pcall(get)
    if not ok then return end
    if current == oursHandler then
        if type(set) ~= "function" or type(previousHandler) ~= "function" or not pcall(set, previousHandler) then return end
        ok, current = pcall(get)
        if not ok or current == oursHandler then return end
    end
    oursHandler, previousHandler = nil, nil
end
-- Passes a message to the current error handler, as the game does for a Lua error. For the self-test only. Returns
-- false when the client has no handler.
function Adapter.RaiseTestError(msg)
    local get = _G.geterrorhandler
    if type(get) ~= "function" then return false end
    local ok, handler = pcall(get)
    if not ok or type(handler) ~= "function" then return false end
    pcall(handler, msg)
    return true
end
-- "current" when ours is the handler now, "replaced" when another addon set one after us, "blocked" when the set had no
-- effect, "off" before the hook or where the client has no handler functions.
function Adapter.ErrorHookState()
    local get = _G.geterrorhandler
    if type(get) ~= "function" then return "off" end
    local ok, current = pcall(get)
    if not ok then return "off" end
    if observing then
        if current == observedHandler and _G.ScriptErrorsFrame == observedFrame then return "current" end
        return "blocked"
    end
    if oursHandler ~= nil then return current == oursHandler and "current" or "replaced" end
    return blocked and "blocked" or "off"
end
-- The call stack as one string (debugstack), without the frames of the handler. Locals are never read. nil when the
-- client has no debugstack or it raises.
function Adapter.Stack()
    local f = _G.debugstack
    if type(f) ~= "function" then return nil end
    local ok, s = pcall(f, 4, 20, 0)
    return ok and type(s) == "string" and s or nil
end
-- Esc closes a named frame listed in UISpecialFrames. Registered once.
function Adapter.SpecialFrame(name)
    local list = _G.UISpecialFrames
    if type(list) ~= "table" then return false end
    for _, v in ipairs(list) do if v == name then return true end end
    list[#list + 1] = name
    return true
end
function Adapter.Editing()
    return call("GetCurrentKeyBoardFocus") ~= nil
end

-- Missing or failing reads as in combat, like Adapter.Env: a protected frame must not be changed when the game cannot say.
function Adapter.InCombat()
    local f = _G.InCombatLockdown
    if type(f) ~= "function" then return true end
    local ok, r = pcall(f)
    if not ok then return true end
    return r and true or false
end
function Adapter.Reload() return call("ReloadUI") end
-- Hide a frame for the whole of combat, and show it again when combat ends (the owner re-checks it then).
function Adapter.HideInCombat(frame) return call("RegisterStateDriver", frame, "visibility", "[combat] hide; show") end
-- The driver shows its frame again every 0.2 seconds, so release a frame that must stay hidden. Out of combat only.
function Adapter.ReleaseCombatHide(frame) return call("UnregisterStateDriver", frame, "visibility") end

-- Macros the player can click. Never used in combat (callers check InCombat first).
function Adapter.MacroIndex(name) return call("GetMacroIndexByName", name) or 0 end
function Adapter.MacroBody(index)
    local _, _, body = call("GetMacroInfo", index)
    return body
end
function Adapter.EditMacro(index, name, body) return call("EditMacro", index, name, nil, body) end
function Adapter.CreateMacro(name, body)
    local f = _G.CreateMacro
    if type(f) ~= "function" then return false end
    return (pcall(f, name, "INV_Misc_QuestionMark", body, false))
end

-- A native subcategory can launch a shared page without constructing an Ace pane.
function Adapter.SettingsLauncher(parentID, title, open)
    local parent = parentID and callName("Settings", "GetCategory", parentID)
    if not parent then return end
    local frame = call("CreateFrame", "Frame")
    if not frame then return end
    frame:Hide()
    frame:SetScript("OnShow", open)
    return callName("Settings", "RegisterCanvasLayoutSubcategory", parent, frame, title)
end

-- Close the game's own Settings window before opening ours.
function Adapter.CloseGameSettings()
    if _G.SettingsPanel and _G.HideUIPanel then pcall(_G.HideUIPanel, _G.SettingsPanel)
    elseif _G.InterfaceOptionsFrame and _G.InterfaceOptionsFrame.Hide then pcall(_G.InterfaceOptionsFrame.Hide, _G.InterfaceOptionsFrame) end
end

-- A context menu at the cursor. items = { { text, onClick }, ... }. Returns false when the game has no menu API,
-- so the caller can fall back to a plain action. Newer clients have MenuUtil; older ones have UIDropDownMenu.
function Adapter.ContextMenu(owner, items)
    if _G.MenuUtil and _G.MenuUtil.CreateContextMenu then
        -- A menu that raises is not the end: the older dropdown may still work.
        if pcall(_G.MenuUtil.CreateContextMenu, owner, function(_, root)
            for _, it in ipairs(items) do root:CreateButton(it[1], it[2]) end
        end) then return true end
    end
    local g = _G
    if g.UIDropDownMenu_Initialize and g.ToggleDropDownMenu and g.UIDropDownMenu_CreateInfo and g.CreateFrame and g.UIParent then
        return (pcall(function()
            g.CheckThatMenu = g.CheckThatMenu or g.CreateFrame("Frame", "CheckThatMenu", g.UIParent, "UIDropDownMenuTemplate")
            g.UIDropDownMenu_Initialize(g.CheckThatMenu, function()
                for _, it in ipairs(items) do
                    local info = g.UIDropDownMenu_CreateInfo()
                    info.text, info.func, info.notCheckable = it[1], it[2], true
                    g.UIDropDownMenu_AddButton(info)
                end
            end, "MENU")
            g.ToggleDropDownMenu(1, nil, g.CheckThatMenu, "cursor", 0, 0)
        end))
    end
    return false
end

-- A tooltip with the given text next to owner. Returns false when the game has no tooltip.
function Adapter.Tooltip(owner, text)
    local tip = _G.GameTooltip
    if not (tip and tip.SetOwner and tip.SetText and text) then return false end
    return (pcall(function() tip:SetOwner(owner, "ANCHOR_BOTTOM"); tip:SetText(text, 1, 1, 1, 1, true); tip:Show() end))
end

function Adapter.TooltipHide()
    local tip = _G.GameTooltip
    if tip and tip.Hide then pcall(tip.Hide, tip) end
end

-- A native confirmation dialog. onAccept runs only on the player's click.
local pendingConfirmCancel
function Adapter.Confirm(text, onAccept, onCancel)
    if pendingConfirmCancel then pendingConfirmCancel() end
    local lib = ns.LTTProvider and ns.LTTProvider(14, "NewConfirmation", "NewPanel", "NewStatus")
    if ns.Review then
        ns.Review.Cancel()
        if lib and not Adapter.InCombat() then return ns.Review.Confirm(lib, text, onAccept, onCancel) end
    end
    if not (_G.StaticPopupDialogs and _G.StaticPopup_Show) then return false end
    if type(_G.StaticPopup_Hide) == "function" then pcall(_G.StaticPopup_Hide, "WOWCHECKTHAT_CONFIRM") end -- an open one would keep its old text
    local accept, cancel = onAccept, nil
    if onCancel then
        cancel = function()
            if pendingConfirmCancel ~= cancel then return end
            pendingConfirmCancel = nil
            onCancel()
        end
        accept = function(...)
            if pendingConfirmCancel ~= cancel then return end
            pendingConfirmCancel = nil
            return onAccept(...)
        end
        pendingConfirmCancel = cancel
    end
    _G.StaticPopupDialogs["WOWCHECKTHAT_CONFIRM"] = {
        text = text, button1 = _G.YES or "Yes", button2 = _G.NO or "No", timeout = 0, whileDead = true,
        hideOnEscape = true, preferredIndex = 3, OnAccept = accept, OnCancel = cancel, OnHide = cancel,
    }
    _G.StaticPopup_Show("WOWCHECKTHAT_CONFIRM")
    return true
end
