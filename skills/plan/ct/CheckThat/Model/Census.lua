-- The client census: the names the running game provides, for the author tools (ct.py census). Plain Lua: every
-- game read comes from the env (Adapter.Env). The walk runs in short steps, a time budget for each frame, and
-- pauses in combat. It reads the game in steps of one read. It stores CheckThatDB.global.census (the newest census of this client) only when the walk is complete.
local _, ns = ...

local Census = {}
ns.Census = Census

Census.BUDGET_MS = 8     -- time for one frame when the client has a clock
Census.BUDGET_READS = 250 -- reads of the game for one frame when it has not
Census.MEMBER_CAP = 2000 -- members read from one table; a larger table is cut and reported
Census.ENUM_CAP = 10000  -- members read from Enum itself (Forever has about 1900 enums; the cap leaves room for later patches)
Census.NESTED_CAP = 20000 -- second-level tables read (Forever has about 1500)
Census.STRING_LEN = 2000  -- a longer game string is left out
Census.FIELD_LEN = 500    -- a longer string member is left out
Census.CHUNK = 400        -- packed entries in one saved string: the saved file stays far below Lua's limit of distinct constants
-- Packed lists: "name" .. SEP .. "value" .. END for each entry. A value holding either byte is left out.
Census.SEP, Census.END = "\31", "\30"
-- Census rev 3 (#369): the functions whose no-argument answers depend only on the client build, so they are the same for every
-- player of it: the kind of build. Nothing that depends on the machine (platform, screen), the region, the realm (game rules,
-- seasons, level cap, server expansion), the account (its expansion level) or the character.
Census.RETURNS = { "IsBetaBuild", "IsTestBuild", "IsPublicBuild", "GetClassicExpansionLevel", "IsUsingLegacyAuctionClient" }
-- Lower-case tables the game makes that addons read (rtable: the restricted environment's table helpers).
Census.LOWER_TABLES = { rtable = true }
-- Lua's own tables the game provides, read for their member names (the game adds wipe, split, trim and the like).
local LUA_LIBS = { string = true, table = true, math = true, bit = true, coroutine = true }

local db, env, state

local function log(msg)
    if ns.Log then ns.Log.Record("census", msg) end
end

function Census.Init(global, e)
    db, env, state = global, e, nil
    -- An older build kept one census for each build; keep only the newest one now.
    if type(db.census) == "table" and db.census.globals == nil then db.census = nil end
end

function Census.Running() return state ~= nil end

-- "1.15.9" and "70576" make the build "1.15.9.70576"; the key is "unknown" when the client cannot say.
local function buildKey()
    local version, build, _, toc = env.GetBuildInfo()
    if type(version) == "string" and build ~= nil then return version .. "." .. tostring(build), toc end
    return "unknown", toc
end

-- A table worth listing: an API namespace (C_*, Enum) or a named public table (MenuUtil). All start with a capital.
local function wanted(name) return name:find("^%u") ~= nil or Census.LOWER_TABLES[name] == true end

local function identifier(k) return type(k) == "string" and k:find("^[%a_][%w_]*$") ~= nil end

-- A member key the census keeps: a plain identifier as it is, a whole number as "#<n>" (ITEM_QUALITY_COLORS[0] is "#0").
local function memberKey(k)
    if identifier(k) then return k end
    if type(k) == "number" and k % 1 == 0 and k >= -1000000 and k <= 1000000 then return "#" .. k end
end

-- Whether a text or a name holds the player's name, realm, guild or BattleTag as a whole word: session data, never game
-- data. A whole word, so a three-letter name does not drop "custom" or "Bottom". s.private holds patterns (privateWords).
local function private(s, v)
    if type(v) ~= "string" then return false end
    local low = v:lower()
    for _, p in ipairs(s.private) do if low:find(p) then return true end end
    return false
end

-- A string the census may keep: not too long, no packing byte, nothing private.
local function keepText(s, v, cap)
    return #v <= cap and not v:find(Census.SEP, 1, true) and not v:find(Census.END, 1, true) and not private(s, v)
end

-- Adds one entry to a packed list (s[field] holds the finished chunks, s[field .. "Buf"] the open one).
local function pack(s, field, name, value)
    local buf = s[field .. "Buf"]
    buf[#buf + 1] = name .. Census.SEP .. value .. Census.END
    if #buf >= Census.CHUNK then s[field][#s[field] + 1] = table.concat(buf); s[field .. "Buf"] = {} end
end
local function flush(s, field)
    local buf = s[field .. "Buf"]
    if #buf > 0 then s[field][#s[field] + 1] = table.concat(buf); s[field .. "Buf"] = {} end
end

-- A timer belongs to the walk that made it: when that walk has ended (or another one began), it does nothing.
-- Returns false when the client cannot schedule (no timers): the caller then works in one pass.
local function schedule(sec)
    local mine = state
    if mine.scheduled then return true end
    mine.scheduled = true
    local ok = env.After and env.After(sec, function()
        if state ~= mine then return end
        mine.scheduled = false
        Census.Tick()
    end)
    if not ok then mine.scheduled = false; return false end
    return true
end

-- The walk cannot go on (the game's names changed under it): keep the stored census, say so, and stop being busy.
local function abort(reason)
    local f = state.onFail
    state = nil
    log("failed " .. reason)
    if f then f() end
    return true
end

-- Rev 3 (#369): after the walk, one read for each call: the CVar names, then one CVar default, then the closed list of answers,
-- the fonts and the quality colours. Returns false when nothing is left. A value holding private text is left out, as every
-- census text is; a font path under Interface\AddOns is an addon's, not the game's, and is left out too.
local function fixedStep()
    local s = state
    if not s.fixed then
        s.fixed = { i = 0, names = env.CensusCVarNames and env.CensusCVarNames() or {}, nCVars = 0 }
        s.cvars, s.cvarsBuf = {}, {}
        return true
    end
    local fx = s.fixed
    if fx.i < #fx.names then
        fx.i = fx.i + 1
        local name = fx.names[fx.i]
        local v = env.CensusCVarDefault and env.CensusCVarDefault(name)
        if type(v) == "string" and keepText(s, name, Census.FIELD_LEN) and keepText(s, v, Census.STRING_LEN) then
            pack(s, "cvars", name, v); fx.nCVars = fx.nCVars + 1
        end
        return true
    end
    if fx.returns == nil then
        local returns = env.CensusReturns and env.CensusReturns(Census.RETURNS) or {}
        for name, rec in pairs(returns) do
            for i = 1, rec.n or 0 do if type(rec[i]) == "string" and not keepText(s, rec[i], Census.FIELD_LEN) then returns[name] = nil end end
        end
        fx.returns = returns
        return true
    end
    if fx.fonts == nil then
        local fontNames = {}
        for name, f in pairs(s.frames) do -- "Kind;keys" or "Kind,protected" (frameRecord)
            local kind = type(f) == "string" and f:match("^([^;,]+)") or (type(f) == "table" and f.kind)
            if kind == "Font" then fontNames[#fontNames + 1] = name end
        end
        local fonts = env.CensusFonts and env.CensusFonts(fontNames) or {}
        for name, f in pairs(fonts) do
            local path = type(f) == "table" and f[1]
            if type(path) ~= "string" or not keepText(s, path, Census.FIELD_LEN) or path:lower():gsub("\\", "/"):find("^interface/addons/") then
                fonts[name] = nil
            end
        end
        fx.fonts = fonts
        return true
    end
    if not fx.qualityRead then
        fx.qualityRead = true
        fx.quality = env.CensusQualityColors and env.CensusQualityColors() or nil
        flush(s, "cvars")
        return true
    end
    return false
end

-- Same allowed companions as tools/client_slice.py.
local function addonWarning(names)
    if not names or not names[1] then return "unknown" end
    for _, name in ipairs(names) do
        if name ~= "CheckThat" and name ~= "CTProbe" and name ~= "!CTEarly" then return "extra" end
    end
end

local function finish()
    local s = state
    local nTables, nWidgets = 0, 0
    for _ in pairs(s.tables) do nTables = nTables + 1 end
    for _ in pairs(s.widgets) do nWidgets = nWidgets + 1 end
    flush(s, "strings"); flush(s, "templates")
    -- Rev 3 (#369): the fixed values, read by fixedStep within the walk's budget.
    local fx = s.fixed or {}
    local returns, fonts, quality, nCVars = fx.returns or {}, fx.fonts or {}, fx.quality, fx.nCVars or 0
    local function some(t) return next(t) and t or nil end
    local nValues, nFields, nNested, nFrames = 0, 0, 0, 0
    for _ in pairs(s.values) do nValues = nValues + 1 end
    for _ in pairs(s.fields) do nFields = nFields + 1 end
    for _ in pairs(s.nested) do nNested = nNested + 1 end
    for _ in pairs(s.frames) do nFrames = nFrames + 1 end
    db.census = { build = s.build, interface = s.toc, date = s.date, addons = env.LoadedAddons and env.LoadedAddons() or nil,
        globals = s.globals, insecure = s.insecure, tables = s.tables, widgets = s.widgets, unavailable = s.unavailable,
        truncated = #s.truncated > 0 and s.truncated or nil, unfiltered = s.unfiltered or nil, enums = some(s.enums),
        -- Added for the complete fake client (rev 2): readers that do not know a key ignore it.
        rev = 2, locale = env.GetLocale and env.GetLocale() or nil, values = some(s.values), strings = some(s.strings),
        keyed = some(s.keyed), fields = some(s.fields), nested = some(s.nested), insecureMembers = some(s.insecureMembers),
        proxies = s.proxies[1] and s.proxies or nil, frames = some(s.frames), scripts = some(s.scripts),
        templates = s.templates[1] and s.templates or nil, skipped = s.skipped[1] and s.skipped or nil,
        -- Added for offline level 8 (rev 3, #369): the answers of Census.RETURNS, CVar defaults (packed as strings are), fonts
        -- and item quality colours.
        returns = some(returns), cvars = s.cvars[1] and s.cvars or nil, fonts = some(fonts), qualityColors = quality and some(quality) or nil }
    db.census.rev = 4
    -- Added for offline level 9 (rev 4, #393): the type a frame's own metatable names, where it differs from its kind.
    db.census.objTypes = some(s.objTypes)
    state = nil
    local nEnums = 0
    for _ in pairs(s.enums) do nEnums = nEnums + 1 end
    log(("enums %d with %d values"):format(nEnums, s.nEnumValues))
    log(("values %d strings %d fields %d nested %d frames %d templates %d skipped %d"):format(nValues, s.nStrings, nFields, nNested,
        nFrames, s.nTemplates, #s.skipped))
    local nReturns, nFonts = 0, 0
    for _ in pairs(returns) do nReturns = nReturns + 1 end
    for _ in pairs(fonts) do nFonts = nFonts + 1 end
    log(("returns %d cvars %d fonts %d"):format(nReturns, nCVars, nFonts))
    log(("done %s %d globals %d tables %d widget types %d addon%s"):format(s.build, s.nGlobals, nTables, nWidgets, s.nAddon,
        s.unfiltered and " unfiltered" or ""))
    local warning = addonWarning(db.census.addons)
    if warning then log("addons " .. warning) end
    if s.onDone then s.onDone(warning) end
end

local function closeTable(cur)
    local s = state
    if cur.filtered ~= true or cur.unknown then s.unfiltered = true end
    if cur.truncated then s.truncated[#s.truncated + 1] = cur.name end
    if cur.any then s.tables[cur.name] = cur.out end
    if cur.anyVal then s.fields[cur.name] = cur.vals end
    if cur.anyKeyed then s.keyed[cur.name] = cur.keyed end
    s.cur = nil
end

-- One small unit of work: one read of the game. Returns false when the walk is complete.
local function step()
    local s = state
    if s.phase == "keys" then
        local ok, k = env.CensusNextKey(s.cursor)
        if not ok then return abort("names unreadable") end
        if k == nil then s.i, s.phase = 0, "types"; return true end
        s.cursor = k
        if type(k) == "string" then s.names[#s.names + 1] = k end
    elseif s.phase == "types" then
        s.i = s.i + 1
        local name = s.names[s.i]
        if not name then
            s.i, s.phase = 0, "scan"
        else
            local t, secure, v = env.CensusType(name)
            if t and private(s, name) then t = nil end -- a global named after the player (a cache keyed by name) is left out
            if t and secure == false then
                s.nAddon = s.nAddon + 1 -- last written by addon code: kept apart, members not walked
                s.insecure[name] = t
            elseif t then
                if secure == nil then s.unfiltered = true end -- the client cannot tell the game's names from an addon's
                s.globals[name] = t; s.nGlobals = s.nGlobals + 1
                -- The values of the game's constants: numbers and booleans, and the game's strings (upper-case names).
                if (t == "number" or t == "boolean") and v ~= nil then s.values[name] = v
                elseif t == "string" and type(v) == "string" and name:find("^%u") and keepText(s, v, Census.STRING_LEN) then
                    pack(s, "strings", name, v); s.nStrings = s.nStrings + 1
                end
            end
        end
    elseif s.phase == "scan" then
        s.i = s.i + 1
        local n = s.names[s.i]
        if not n then s.i, s.phase = 0, "tables"
        elseif s.globals[n] == "table" and (wanted(n) or LUA_LIBS[n]) then s.candidates[#s.candidates + 1] = n end
    elseif s.phase == "tables" then
        local cur = s.cur
        if not cur then
            s.i = s.i + 1
            local name = s.candidates[s.i]
            if not name then s.i, s.phase = 0, "nested"; return true end
            local h, isFrame, filtered, proxy = env.CensusOpen(name)
            if isFrame then s.frameNames[#s.frameNames + 1] = name
            elseif h then
                s.cur = { name = name, h = h, filtered = filtered, out = {}, n = 0, vals = {}, keyed = {} }
                if proxy then s.proxies[#s.proxies + 1] = name end
            else s.skipped[#s.skipped + 1] = name .. ": unreadable" end
        else
            local ok, k, t, keep, unknown, v = env.CensusMember(cur.h, cur.cursor)
            if not ok then s.skipped[#s.skipped + 1] = cur.name .. ": changed during the walk"; s.cur = nil -- it is left out
            elseif k == nil then closeTable(cur)
            elseif cur.n >= (cur.name == "Enum" and Census.ENUM_CAP or Census.MEMBER_CAP) then cur.truncated = true; closeTable(cur)
            else
                cur.n, cur.cursor = cur.n + 1, k
                if unknown then cur.unknown = true end -- an answer is missing for a real key: this table is unfiltered
                local key = memberKey(k)
                if key and private(s, key) then key = nil; keep = false; t = nil end -- a member keyed by the player's name
                if keep and identifier(k) and type(t) == "string" then cur.out[k] = t; cur.any = true end
                if key and not keep and t == "function" then s.insecureMembers[cur.name .. "." .. key] = t -- an addon replaced it (#289)
                elseif key and keep then
                    if key ~= k then cur.keyed[key] = t; cur.anyKeyed = true end -- a number key: its type, apart from tables
                    if v ~= nil and (type(v) ~= "string" or keepText(s, v, Census.FIELD_LEN)) then cur.vals[key] = v; cur.anyVal = true end
                    if t == "table" and cur.name ~= "Enum" then
                        if #s.nestedQueue < Census.NESTED_CAP then s.nestedQueue[#s.nestedQueue + 1] = { cur.name, k, cur.name .. "." .. key }
                        elseif not s.nestedCut then s.nestedCut = true; s.truncated[#s.truncated + 1] = "nested" end -- the cap was reached
                    end
                end
            end
        end
    elseif s.phase == "nested" then
        -- One level below each table: the member types and values of _G[name][key] (Constants.*, RAID_CLASS_COLORS.*).
        local cur = s.nestCur
        if not cur then
            s.i = s.i + 1
            local q = s.nestedQueue[s.i]
            if not q then
                -- The enums phase reads each enum the game made (a table member of the kept Enum) for its number values.
                s.i, s.phase, s.enumNames = 0, "enums", {}
                if env.CensusEnumOpen then for k, t in pairs(s.tables.Enum or {}) do if t == "table" then s.enumNames[#s.enumNames + 1] = k end end end
                return true
            end
            local h, isFrame = env.CensusOpenPath(q[1], q[2])
            if h then s.nestCur = { path = q[3], h = h, out = {}, vals = {}, n = 0 }
            elseif not isFrame then s.skipped[#s.skipped + 1] = q[3] .. ": unreadable" end
        else
            local ok, k, t, keep, _, v = env.CensusMember(cur.h, cur.cursor)
            if not ok then s.skipped[#s.skipped + 1] = cur.path .. ": changed during the walk"; s.nestCur = nil
            elseif k == nil or cur.n >= Census.MEMBER_CAP then
                if k ~= nil then s.truncated[#s.truncated + 1] = cur.path end
                if cur.any then s.nested[cur.path] = cur.out end
                if cur.anyVal then s.fields[cur.path] = cur.vals end
                s.nestCur = nil
            else
                cur.n, cur.cursor = cur.n + 1, k
                local key = memberKey(k)
                if key and keep and not private(s, key) then
                    cur.out[key] = t; cur.any = true
                    if v ~= nil and (type(v) ~= "string" or keepText(s, v, Census.FIELD_LEN)) then cur.vals[key] = v; cur.anyVal = true end
                end
            end
        end
    elseif s.phase == "enums" then
        local cur = s.enumCur
        if not cur then
            s.i = s.i + 1
            local name = s.enumNames[s.i]
            if not name then s.i, s.phase = 0, "frames"; return true end
            local h = env.CensusEnumOpen(name)
            if h then s.enumCur = { name = name, h = h, out = {}, n = 0 } end
        else
            local ok, k, v, keep = env.CensusEnumMember(cur.h, cur.cursor)
            if not ok then s.enumCur = nil -- the enum changed under the walk: it is left out
            elseif k == nil or cur.n >= Census.MEMBER_CAP then
                if k ~= nil then s.truncated[#s.truncated + 1] = "Enum." .. cur.name end
                if cur.any then s.enums[cur.name] = cur.out; s.nEnumValues = s.nEnumValues + cur.n2 end
                s.enumCur = nil
            else
                cur.n, cur.cursor = cur.n + 1, k
                -- Only a number under a plain name the game wrote: an enum value. Anything else is left out.
                if keep and identifier(k) and type(v) == "number" then cur.out[k] = v; cur.any = true; cur.n2 = (cur.n2 or 0) + 1 end
            end
        end
    elseif s.phase == "frames" then
        -- Each named frame the game made: "<kind>", then ",protected", then ";" and its child keys joined by ",".
        s.i = s.i + 1
        local name = s.frameNames[s.i]
        if not name then s.i, s.phase = 0, "widgets"; return true end
        local f = env.CensusFrame and env.CensusFrame(name)
        if f and f.forbidden then s.frames[name] = "forbidden"
        elseif f and identifier(f.kind) then
            local keys = {}
            for _, k in ipairs(f.keys or {}) do if identifier(k) and not private(s, k) then keys[#keys + 1] = k end end
            if identifier(f.objType) and f.objType ~= f.kind then s.objTypes[name] = f.objType end -- rev 4 (#393)
            s.frames[name] = f.kind .. (f.protected and ",protected" or "") .. (keys[1] and ";" .. table.concat(keys, ",") or "")
        end
    elseif s.phase == "widgets" then
        s.i = s.i + 1
        local kind = s.kinds[s.i]
        if not kind then s.phase = "templates"; return true end
        local methods = env.CensusWidget(kind)
        if methods then
            local list = {}
            for _, m in ipairs(methods) do if identifier(m) then list[#list + 1] = m end end
            s.widgets[kind] = list
            local scripts = env.CensusScripts and env.CensusScripts(kind)
            if scripts and scripts[1] then s.scripts[kind] = scripts end
        else
            s.unavailable[#s.unavailable + 1] = kind
        end
    elseif s.phase == "templates" then
        -- The XML template names and types, in one read; nothing is created.
        for _, t in ipairs(env.CensusTemplates and env.CensusTemplates() or {}) do
            if keepText(s, t.name, 200) and (t.type == nil or keepText(s, t.type, 100)) then
                pack(s, "templates", t.name, t.type or ""); s.nTemplates = s.nTemplates + 1
            end
        end
        return false
    end
    return true
end

-- Runs steps until the frame budget is spent, then asks for the next frame. Waits while in combat.
-- When the client cannot schedule, it works in one pass and stops at combat; the next /ct census starts over.
function Census.Tick()
    if not state then return end
    if env.InCombatLockdown() then
        if not state.paused then state.paused = true; log("paused for combat") end
        if not schedule(1) then state = nil; log("stopped for combat: no timers") end
        return
    end
    if state.paused then state.paused = false; log("resumed") end
    local t0, n = env.Clock and env.Clock(), 0
    while true do
        if not state.walked then
            if not step() and state then state.walked = true end -- the table walk is done: the fixed values come next
        elseif not fixedStep() then return finish() end
        if not state then return end -- aborted
        if state.sync then
            if env.InCombatLockdown() then state = nil; return end
        else
            n = n + 1
            local spent
            if t0 then spent = env.Clock() - t0 >= Census.BUDGET_MS else spent = n >= Census.BUDGET_READS end
            if spent then
                if schedule(0) then return end
                state.sync = true
            end
        end
    end
end

-- The player left combat: carry on at once instead of waiting for the next tick.
function Census.Resume()
    if state and state.paused then Census.Tick() end
end

-- The player's name, realm and guild, lower case: a value that holds one is left out of the census.
local function privateWords()
    local words = {}
    local function add(w)
        if type(w) ~= "string" or #w < 2 then return end
        -- A whole word: no letter or digit on either side ("%f" frontiers work in the game's Lua 5.1 too).
        words[#words + 1] = "%f[%w]" .. w:lower():gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0") .. "%f[%W]"
    end
    if env.UnitName then add((env.UnitName("player"))) end
    if env.GetRealmName then add(env.GetRealmName()) end
    if env.GetNormalizedRealmName then add(env.GetNormalizedRealmName()) end
    if env.GetGuildInfo then add((env.GetGuildInfo("player"))) end
    if env.BNGetInfo then local _, tag = env.BNGetInfo(); if type(tag) == "string" then add(tag:match("^[^#]+")) end end
    return words
end

-- Returns "started", "busy" or "combat". onDone(warning) runs when the walk completes; onFail() when it cannot go on.
function Census.Start(onDone, onFail)
    if state then return "busy" end
    if env.InCombatLockdown() then return "combat" end
    local build, toc = buildKey()
    state = { phase = "keys", build = build, toc = toc, date = env.date and env.date("%Y-%m-%d") or nil, onDone = onDone, onFail = onFail, names = {}, candidates = {},
        globals = {}, insecure = {}, tables = {}, widgets = {}, unavailable = {}, truncated = {}, nGlobals = 0, nAddon = 0, enums = {}, nEnumValues = 0,
        values = {}, strings = {}, stringsBuf = {}, nStrings = 0, templates = {}, templatesBuf = {}, nTemplates = 0, fields = {}, keyed = {},
        nested = {}, nestedQueue = {}, insecureMembers = {}, proxies = {}, frameNames = {}, frames = {}, objTypes = {}, scripts = {}, skipped = {},
        private = privateWords(),
        kinds = env.CensusWidgetKinds() or {} } -- a type CreateFrame refuses goes to "unavailable"
    local warning = addonWarning(env.LoadedAddons and env.LoadedAddons())
    log("started " .. build)
    if not schedule(0) then state.sync = true; Census.Tick() end
    return "started", warning
end
