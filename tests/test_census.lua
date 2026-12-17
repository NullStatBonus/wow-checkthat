local ns, test, T, finish, H = dofile("tests/harness.lua")()
-- The census walk over a fake env: no game, no frames.
H.module(ns, "Model/Census")

-- A fake env. world = { globals = { name = value }, tables = { name = { key = type } }, kinds = {...}, widgets = { kind = { methods } } }.
local function fake(world, opts)
    opts = opts or {}
    local t = { combat = false, timers = {}, clock = 0, done = 0, logged = {} }
    local env = {}
    function env.GetBuildInfo() return "1.15.9", "70576", "Nov 1 2026", 11509 end
    function env.date() return "2026-11-25" end
    function env.InCombatLockdown() return t.combat end
    function env.After(sec, fn)
        t.afters = (t.afters or 0) + 1
        if opts.noTimers or (opts.afterLimit and t.afters > opts.afterLimit) then return false end
        t.timers[#t.timers + 1] = { sec, fn }
        return true
    end
    if opts.clock then env.Clock = function() t.clock = t.clock + opts.clock; return t.clock end end
    t.reads = 0
    local function sorted(map) local k = {}; for name in pairs(map) do k[#k + 1] = name end; return k end -- in pairs order: the game does not sort
    local function after(list, cursor)
        if cursor == nil then return list[1] end
        for i, k in ipairs(list) do if k == cursor then return list[i + 1] end end
        error("invalid key to 'next'")
    end
    function env.CensusNextKey(cursor)
        t.reads = t.reads + 1
        if world.keysFail and t.reads >= world.keysFail then return false end
        t.keys = t.keys or sorted(world.globals)
        return true, after(t.keys, cursor)
    end
    function env.CensusType(name)
        t.reads = t.reads + 1
        local v = world.globals[name]
        if v == nil then return nil end
        local tv = type(v)
        local scalar = (tv == "number" or tv == "boolean" or tv == "string") and v or nil
        if world.unknownSecurity then return tv, nil, scalar end
        return tv, not (world.addon and world.addon[name]), scalar
    end
    function env.UnitName() return world.player end
    function env.GetRealmName() return world.realm end
    function env.GetNormalizedRealmName() return world.realm and world.realm:gsub("%s", "") end
    function env.GetGuildInfo() return world.guild end
    function env.BNGetInfo() return 1, world.tag end
    function env.GetLocale() return "enUS" end
    function env.CensusOpenPath(name, key)
        local path = name .. "." .. (type(key) == "number" and "#" .. key or tostring(key))
        if world.nestedFrames and world.nestedFrames[path] then return nil, true end
        local m = world.nested and world.nested[path]
        if not m then return nil end
        return { m = m, keys = sorted(m), vals = world.nestedVals and world.nestedVals[path] or {} }
    end
    function env.CensusFrame(name) return world.frameInfo and world.frameInfo[name] end
    function env.CensusScripts(kind) return world.scripts and world.scripts[kind] end
    function env.CensusTemplates() return world.templates end
    function env.CensusOpen(name)
        if world.frames and world.frames[name] then return nil, true end
        local m = world.tables[name]
        if not m then return nil end
        return { m = m, keys = sorted(m), vals = world.fieldValues and world.fieldValues[name] or {}, addon = world.addonMembers and world.addonMembers[name] or {} },
            false, not world.unknownSecurity, world.proxies and world.proxies[name] or nil
    end
    function env.CensusMember(h, cursor)
        t.reads = t.reads + 1
        if world.changes and h.m == world.tables[world.changes] then return false end
        local k = after(h.keys, cursor)
        if k == nil then return true end
        return true, k, h.m[k], not (h.addon and h.addon[k]), world.unknownKey == k, h.vals and h.vals[k]
    end
    if not opts.noEnums then
        function env.CensusEnumOpen(name)
            local m = world.enums and world.enums[name]
            if not m then return nil end
            return { m = m, keys = sorted(m), name = name }
        end
        function env.CensusEnumMember(h, cursor)
            t.reads = t.reads + 1
            if world.enumFails == h.name then return false end
            local k = after(h.keys, cursor)
            if k == nil then return true end
            local v = h.m[k]
            return true, k, type(v) == "number" and v or nil, not (world.enumAddon and world.enumAddon[k])
        end
    end
    function env.CensusWidgetKinds() return world.kinds or {} end
    function env.CensusWidget(kind) return world.widgets and world.widgets[kind] end
    function env.LoadedAddons() return { "CheckThat" } end
    ns.Log = { Record = function(area, msg) t.logged[#t.logged + 1] = ("[%s] %s"):format(area, msg) end }
    t.env = env
    t.db = {}
    ns.Census.Init(t.db, env)
    -- Runs the queued timers until none is left (or limit runs); returns how many ran.
    function t.pump(limit)
        local n = 0
        while #t.timers > 0 and n < (limit or 1000) do
            local timer = table.remove(t.timers, 1)
            timer[2](); n = n + 1
        end
        return n
    end
    return t
end

-- The entries of a packed census list (strings, templates): { name = value }.
local function unpackList(chunks)
    local out = {}
    for _, c in ipairs(chunks or {}) do
        for name, value in c:gmatch("([^\31\30]*)\31([^\30]*)\30") do out[name] = value end
    end
    return out
end

local function has(list, s) for _, v in ipairs(list or {}) do if v == s then return true end end return false end

local function world()
    return {
        globals = { CreateFrame = function() end, MenuUtil = {}, C_AddOns = {}, Enum = {}, YES = "yes", someLower = {}, UIParent = {}, CheckThatDB = {} },
        tables = {
            C_AddOns = { GetAddOnMetadata = "function", IsAddOnLoaded = "function", ["Tester-Realm"] = "table", [1] = "number", ["has space"] = "string" },
            MenuUtil = { CreateContextMenu = "function" },
            Enum = { ItemQuality = "table", GameRule = "table", Words = "table", Gone = "table", NUM_THINGS = "number" },
            UIParent = { GetObjectType = "function" },
            someLower = { X = "function" },
            CheckThatDB = {},
        },
        enums = { ItemQuality = { Poor = 0, Common = 1, ["has space"] = 2, Label = "text", MyAddonQuality = 9 },
                  GameRule = { RPRuleset = 214 }, Words = { A = "a" } },
        enumAddon = { MyAddonQuality = true },
        frames = { UIParent = true },
        kinds = { "Frame", "Cooldown", "FontString" },
        widgets = { Frame = { "SetPoint", "ClearAllPoints", "not an identifier" }, FontString = { "SetText" } },
    }
end

test("census checks loaded addons at start and completion on both clients", function()
    for _, toc in ipairs({ 11509, 16001 }) do
        local t = fake(world())
        t.env.GetBuildInfo = function() return "1.0.0", "12345", "", toc end
        local names = { "CheckThat", "CTProbe", "!CTEarly" }
        t.env.LoadedAddons = function() return names end
        local done
        local status, warning = ns.Census.Start(function(w) done = w end)
        T.eq(status, "started")
        T.eq(warning, nil)
        names[4] = "PrivateAddon"
        t.pump()
        T.eq(done, "extra")
        T.eq(t.db.census.addons[4], names[4])
        T.eq(select(2, ns.Census.Start()), "extra")
        t.pump()
        names = nil
        T.eq(select(2, ns.Census.Start(function(w) done = w end)), "unknown")
        t.pump()
        T.eq(done, "unknown")
        for _, line in ipairs(t.logged) do T.ok(not line:find("PrivateAddon")) end
    end
end)

test("the walk records globals, tables and widgets, and stores them by build", function()
    local t = fake(world())
    T.eq(ns.Census.Start(), "started")
    T.eq(t.db.census, nil, "nothing is stored before the walk completes")
    t.pump()
    local c = t.db.census
    T.ok(c, "stored")
    T.eq(c.interface, 11509); T.eq(c.date, "2026-11-25"); T.eq(c.addons[1], "CheckThat")
    T.eq(c.globals.CreateFrame, "function"); T.eq(c.globals.YES, "string"); T.eq(c.globals.MenuUtil, "table")
    T.eq(c.tables.MenuUtil.CreateContextMenu, "function")
    T.eq(c.tables.Enum.ItemQuality, "table")
    table.sort(c.widgets.Frame) -- the game does not sort; ct.py does
    T.same(c.widgets.Frame, { "ClearAllPoints", "SetPoint" }, "c.widgets.Frame differs")
    T.same(c.widgets.FontString, { "SetText" }, "c.widgets.FontString differs")
    T.same(c.unavailable, { "Cooldown" }, "c.unavailable differs")
    T.ok(not ns.Census.Running(), "finished")
end)

test("the enums phase records the number values of each enum the game made", function()
    local t = fake(world())
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.same(c.enums.ItemQuality, { Poor = 0, Common = 1 }, "only numbers under plain names the game wrote")
    T.same(c.enums.GameRule, { RPRuleset = 214 }, "c.enums.GameRule differs")
    T.eq(c.enums.Words, nil, "an enum with no number value is not listed")
    T.eq(c.enums.Gone, nil, "an enum that cannot be opened is left out")
    T.eq(c.enums.NUM_THINGS, nil, "a number member of Enum is not an enum")
    T.ok(has(t.logged, "[census] enums 2 with 3 values"), table.concat(t.logged, " | "))
end)

test("the enums phase: a failed read leaves the enum out, a long enum is cut, Enum itself has a higher cap", function()
    local w = world()
    w.enumFails = "GameRule"
    for i = 1, 5 do w.tables.Enum["Extra" .. i] = "number" end
    w.enums.ItemQuality.Rare, w.enums.ItemQuality.Epic = 3, 4
    local t = fake(w)
    H.stub(ns.Census, "MEMBER_CAP", 4); H.stub(ns.Census, "ENUM_CAP", 20)
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.eq(c.enums.GameRule, nil, "the read failed")
    T.eq(c.tables.Enum.Extra5, "number", "Enum is read past MEMBER_CAP")
    T.ok(c.truncated and has(c.truncated, "Enum.ItemQuality"), "the long enum is cut and reported")
    local n = 0; for _ in pairs(c.enums.ItemQuality) do n = n + 1 end
    T.ok(n <= 4, "at most MEMBER_CAP members read: " .. n)
end)

test("a client without the enum reads completes the census with no enums", function()
    local t = fake(world(), { noEnums = true })
    ns.Census.Start(); t.pump()
    T.ok(t.db.census, "stored"); T.eq(t.db.census.enums, nil)
end)

local function full()
    local w = world()
    w.player, w.realm, w.guild, w.tag = "Tester", "Some Realm", "Night Owls", "Bnet#1234"
    w.globals.GUILD_LINE, w.globals.TAG_LINE, w.globals.NORM_LINE = "night owls rule", "see Bnet soon", "on SomeRealm"
    w.globals.CUSTOM_TEXT = "a testers' custom" -- "tester" inside a longer word is not the player's name
    w.globals.Tester = "x" -- a global named after the player
    w.globals.WOW_PROJECT_ID, w.globals.IS_ON, w.globals.ERR_NOPE = 2, true, "You cannot do that."
    w.globals.lowerText, w.globals.GREETING, w.globals.WHERE = "plain", "Hello Tester", "on somerealm"
    w.globals.LONG_TEXT = ("x"):rep(2001)
    w.globals.RAID_CLASS_COLORS, w.globals.ITEM_QUALITY_COLORS, w.globals.SlashCmdList = {}, {}, {}
    w.globals.string, w.globals.Minimap = string, {}
    w.tables.RAID_CLASS_COLORS = { WARRIOR = "table", MAGE = "table", Gone = "table" }
    w.tables.ITEM_QUALITY_COLORS = { [0] = "table", [1] = "table", [1.5] = "table" }
    w.tables.SlashCmdList = { HELP = "function" }
    w.tables.string = { format = "function", split = "function" }
    w.tables.Minimap = {}
    w.tables.C_AddOns.LoadAddOn = "function"
    w.fieldValues = { C_AddOns = { ["Tester-Realm"] = "secret" }, MenuUtil = { Tester = 1 } }
    w.tables.MenuUtil.Tester = "number" -- a member keyed by the player's name
    w.tables.MenuUtil.MAX = "number"; w.fieldValues.MenuUtil.MAX = 20
    w.tables.MenuUtil.NOTE = "string"; w.fieldValues.MenuUtil.NOTE = "for Tester only"
    w.addonMembers = { C_AddOns = { LoadAddOn = true } }
    w.proxies = { SlashCmdList = true }
    w.nested = { ["RAID_CLASS_COLORS.WARRIOR"] = { r = "number", colorStr = "string" }, ["RAID_CLASS_COLORS.MAGE"] = { r = "number" },
                 ["ITEM_QUALITY_COLORS.#0"] = { hex = "string" }, ["ITEM_QUALITY_COLORS.#1"] = { hex = "string" } }
    w.nestedVals = { ["RAID_CLASS_COLORS.WARRIOR"] = { r = 0.78, colorStr = "ffc69b6d" }, ["ITEM_QUALITY_COLORS.#0"] = { hex = "|cff9d9d9d" } }
    w.frames.Minimap = true
    w.frameInfo = { UIParent = { kind = "Frame", keys = { "Child", "not ok" } }, Minimap = { kind = "Minimap", protected = true } }
    w.scripts = { Frame = { "OnShow", "OnEvent" } }
    w.templates = { { name = "UIPanelButtonTemplate", type = "Button" }, { name = "Bad\31Name", type = "Frame" }, { name = "NoType" } }
    return w
end

test("rev 2: the values of number, boolean and upper-case string globals, without private text", function()
    local t = fake(full())
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.eq(c.rev, 4); T.eq(c.locale, "enUS")
    T.eq(c.values.WOW_PROJECT_ID, 2); T.eq(c.values.IS_ON, true)
    local s = unpackList(c.strings)
    T.eq(s.ERR_NOPE, "You cannot do that.")
    T.eq(s.YES, "yes", "an upper-case string global")
    T.eq(s.lowerText, nil, "a lower-case name is not a game string")
    T.eq(s.GREETING, nil, "a text naming the player is left out"); T.eq(s.WHERE, nil, "so is one naming the realm")
    T.eq(s.LONG_TEXT, nil, "a text over STRING_LEN is left out")
    T.eq(s.GUILD_LINE, nil, "the guild"); T.eq(s.TAG_LINE, nil, "the BattleTag's name"); T.eq(s.NORM_LINE, nil, "the normalized realm")
    T.eq(s.CUSTOM_TEXT, "a testers' custom", "a whole word only")
    T.eq(c.globals.Tester, nil, "a global named after the player is left out")
    T.ok(has(t.logged, "[census] values 2 strings 3 fields 3 nested 4 frames 2 templates 2 skipped 1"), table.concat(t.logged, " | "))
end)

test("rev 3: the CVar defaults are read within the walk's budget, a step at a time", function()
    local t = fake(full())
    local names = {}
    for i = 1, 1000 do names[i] = "cvar" .. i end
    local inTick, maxInTick = 0, 0
    t.env.CensusCVarNames = function() return names end
    t.env.CensusCVarDefault = function() inTick = inTick + 1; if inTick > maxInTick then maxInTick = inTick end; return "0" end
    local after = t.env.After
    t.env.After = function(sec, fn) return after(sec, function() inTick = 0; fn() end) end
    ns.Census.Start(); t.pump()
    local n = 0
    for _ in pairs(unpackList(t.db.census.cvars)) do n = n + 1 end
    T.eq(n, 1000, "every CVar read")
    T.ok(maxInTick <= ns.Census.BUDGET_READS, "at most one budget of CVar reads in one frame: " .. maxInTick)
end)

test("rev 3: the fixed answers, CVar defaults, fonts and quality colours, without private text; rtable is listed", function()
    local w = full()
    w.globals.rtable = {}; w.tables.rtable = { pairs = "function" }
    w.globals.GameFontNormal = {}; w.tables.GameFontNormal = {}; w.frames.GameFontNormal = true; w.frameInfo.GameFontNormal = { kind = "Font" }
    local t = fake(w)
    local asked
    t.env.CensusReturns = function(names)
        asked = names
        return { IsBetaBuild = { n = 1, false }, GetExpansionLevel = { n = 1, 0 }, GetServerExpansionLevel = { n = 1, "Tester's" } }
    end
    local cvarReads = 0
    t.env.CensusCVarNames = function() return { "minimapZoom", "Tester" } end
    t.env.CensusCVarDefault = function(n) cvarReads = cvarReads + 1; return ({ minimapZoom = "0", Tester = "1" })[n] end
    local fontsAsked
    t.env.CensusFonts = function(names)
        fontsAsked = names
        return { GameFontNormal = { "Fonts\\FRIZQT__.TTF", 12, "" }, GameFontSmall = { "Fonts\\Tester.TTF", 10, "" },
            GameFontHighlight = { "Interface\\AddOns\\SomeAddon\\x.ttf", 12, "" } }
    end
    t.env.CensusQualityColors = function() return { [3] = { 0, 0.44, 0.87, "ff0070dd" } } end
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.eq(c.rev, 4)
    T.same(asked, ns.Census.RETURNS, "the closed list")
    T.same(c.returns.GetExpansionLevel, { n = 1, 0 })
    T.eq(c.returns.IsBetaBuild[1], false)
    T.eq(c.returns.GetServerExpansionLevel, nil, "an answer naming the player is left out")
    for _, n in ipairs(ns.Census.RETURNS) do
        T.ok(not n:find("Screen", 1, true) and not n:find("Region", 1, true) and not n:find("GameRules", 1, true) and not n:find("Seasons", 1, true),
            n .. " depends on the machine, region or realm")
    end
    local cv = unpackList(c.cvars)
    T.eq(cv.minimapZoom, "0"); T.eq(cv.Tester, nil, "a CVar named after the player is left out")
    T.same(c.fonts.GameFontNormal, { "Fonts\\FRIZQT__.TTF", 12, "" })
    T.same(fontsAsked, { "GameFontNormal" }, "the font objects among the named frames")
    T.eq(c.fonts.GameFontSmall, nil, "a font path naming the player is left out")
    T.eq(c.fonts.GameFontHighlight, nil, "an addon's font is not the game's")
    T.eq(cvarReads, 2, "one read for each CVar")
    T.same(c.qualityColors[3], { 0, 0.44, 0.87, "ff0070dd" })
    T.ok(c.tables.rtable and c.tables.rtable.pairs == "function", "a lower-case table the game makes")
    T.ok(has(t.logged, "[census] returns 2 cvars 1 fonts 1"), table.concat(t.logged, " | "))
end)

test("rev 2: fields, number keys, a second level, proxies, replaced members and Lua's tables", function()
    local t = fake(full())
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.eq(c.fields.MenuUtil.MAX, 20); T.eq(c.fields.MenuUtil.NOTE, nil, "a field naming the player is left out")
    T.eq(c.fields.MenuUtil.Tester, nil, "a key that is the player's name is left out"); T.eq(c.tables.MenuUtil.Tester, nil)
    T.eq(c.fields.C_AddOns, nil, "a key that is not an identifier or whole number is left out")
    T.same(c.keyed.ITEM_QUALITY_COLORS, { ["#0"] = "table", ["#1"] = "table" }, "number keys as #n; a fraction is left out")
    T.same(c.nested["RAID_CLASS_COLORS.WARRIOR"], { r = "number", colorStr = "string" }, "the second level's types")
    T.eq(c.fields["RAID_CLASS_COLORS.WARRIOR"].r, 0.78); T.eq(c.fields["ITEM_QUALITY_COLORS.#0"].hex, "|cff9d9d9d")
    T.eq(c.nested["RAID_CLASS_COLORS.Gone"], nil)
    T.ok(has(c.skipped, "RAID_CLASS_COLORS.Gone: unreadable"), "a table that cannot be opened is named in skipped")
    T.same(c.insecureMembers, { ["C_AddOns.LoadAddOn"] = "function" }, "a member an addon replaced is recorded apart (#289)")
    T.eq(c.tables.C_AddOns.LoadAddOn, nil, "and not as the game's")
    T.same(c.proxies, { "SlashCmdList" }); T.eq(c.tables.SlashCmdList.HELP, "function")
    T.eq(c.tables.string.split, "function", "Lua's own tables are read for the members the game adds")
end)

test("rev 4: a frame's metatable type is kept where it differs from its kind (#393)", function()
    local w = full()
    w.frames.ChatFrame1, w.frames.Same = true, true
    w.globals.ChatFrame1, w.globals.Same = {}, {}
    w.tables.ChatFrame1, w.tables.Same = {}, {}
    w.frameInfo.ChatFrame1 = { kind = "Frame", objType = "ScrollingMessageFrame" }
    w.frameInfo.Same = { kind = "Frame", objType = "Frame" }
    local t = fake(w)
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.same(c.objTypes, { ChatFrame1 = "ScrollingMessageFrame" }, "only a differing type; the frame string keeps its rev 3 shape")
    T.eq(c.frames.ChatFrame1, "Frame")
    local t2 = fake(full())
    ns.Census.Start(); t2.pump()
    T.eq(t2.db.census.objTypes, nil, "no type to add: no key")
end)

test("rev 2: frames, scripts and templates", function()
    local t = fake(full())
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.eq(c.frames.UIParent, "Frame;Child", "kind and child keys; a key that is not an identifier is left out")
    T.eq(c.frames.Minimap, "Minimap,protected")
    T.same(c.scripts.Frame, { "OnShow", "OnEvent" })
    local tp = unpackList(c.templates)
    T.eq(tp.UIPanelButtonTemplate, "Button"); T.eq(tp.NoType, ""); T.eq(tp["Bad\31Name"], nil)
end)

test("rev 2: reaching the cap of second-level tables is reported in truncated", function()
    local t = fake(full())
    H.stub(ns.Census, "NESTED_CAP", 1)
    ns.Census.Start(); t.pump()
    T.ok(has(t.db.census.truncated, "nested"), "truncated names the cut")
end)

test("rev 2: a table that changes during the walk is named in skipped", function()
    local w = full(); w.changes = "MenuUtil"
    local t = fake(w)
    ns.Census.Start(); t.pump()
    T.ok(has(t.db.census.skipped, "MenuUtil: changed during the walk"), "skipped")
    T.eq(t.db.census.tables.MenuUtil, nil)
end)

test("member rules: capital names only, no frames, only identifier keys", function()
    local t = fake(world())
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.same(c.tables.C_AddOns, { GetAddOnMetadata = "function", IsAddOnLoaded = "function" }, "c.tables.C_AddOns differs")
    T.eq(c.tables.UIParent, nil, "a frame has no member list")
    T.eq(c.tables.someLower, nil, "a lower-case table is not a public table")
    T.eq(c.tables.CheckThatDB, nil, "an empty table is not listed")
    T.eq(c.globals.someLower, "table", "but it is still a global")
end)

test("the walk is chunked by the time budget", function()
    local t = fake(world(), { clock = 3 }) -- 3 ms a read: the 8 ms budget allows three steps for each frame
    ns.Census.Start()
    local frames = t.pump()
    T.ok(frames > 3, "several frames: " .. frames)
    T.ok(t.db.census, "stored at the end")
    for _, tm in ipairs(t.timers) do T.eq(tm[1], 0) end
end)

test("with no clock the walk is chunked by a step count", function()
    local w = world()
    for i = 1, 600 do w.globals["Name" .. i] = i end
    local t = fake(w)
    ns.Census.Start()
    local frames = t.pump()
    T.ok(frames >= 3, "at least three frames for 600 names: " .. frames)
    T.eq(t.db.census.globals.Name600, "number")
end)

test("it refuses to start in combat", function()
    local t = fake(world())
    t.combat = true
    T.eq(ns.Census.Start(), "combat")
    T.ok(not ns.Census.Running()); T.eq(#t.timers, 0); T.eq(#t.logged, 0)
end)

test("a second start says it is busy", function()
    local t = fake(world())
    T.eq(ns.Census.Start(), "started"); T.eq(ns.Census.Start(), "busy")
end)

test("combat pauses the walk and the end of combat resumes it", function()
    local t = fake(world(), { clock = 3 })
    ns.Census.Start()
    t.pump(2)
    t.combat = true
    t.pump(3)
    T.ok(ns.Census.Running(), "still waiting")
    T.eq(t.db.census, nil, "nothing stored while paused")
    local paused = 0
    for _, l in ipairs(t.logged) do if l == "[census] paused for combat" then paused = paused + 1 end end
    T.eq(paused, 1, "the pause is logged once")
    t.combat = false
    ns.Census.Resume()
    t.pump()
    T.ok(t.db.census, "complete after combat")
    T.eq(t.logged[1], "[census] started 1.15.9.70576")
    T.eq(t.logged[#t.logged], "[census] done 1.15.9.70576 8 globals 3 tables 2 widget types 0 addon")
end)

test("the next tick out of combat resumes without the event", function()
    local t = fake(world(), { clock = 3 })
    ns.Census.Start(); t.pump(2)
    t.combat = true; t.pump(1)
    t.combat = false
    t.pump()
    T.ok(t.db.census)
end)

test("a finished census replaces the stored one of any build; an unfinished one does not", function()
    local t = fake(world(), { clock = 3 })
    t.db.census = { old = true, build = "0.0.0.1" }
    ns.Census.Start(); t.pump(3)
    T.ok(t.db.census.old, "the old census stays until the walk completes")
    t.pump()
    T.eq(t.db.census.old, nil); T.eq(t.db.census.build, "1.15.9.70576")
    T.eq(t.db.census["1.15.9.70576"], nil, "one record, not one for each build")
end)

test("a census saved by the per-build format is dropped at Init", function()
    local t = fake(world())
    t.db.census = { ["1.15.9.70576"] = { globals = {} } }
    ns.Census.Init(t.db, t.env)
    T.eq(t.db.census, nil)
    t.db.census = { build = "x", globals = {} }
    ns.Census.Init(t.db, t.env)
    T.ok(t.db.census, "the current format stays")
end)

test("globals that an addon defined are not recorded and are counted in the log", function()
    local w = world()
    w.globals.SomeAddonGlobal = {}; w.globals.AddonData = 1
    w.addon = { SomeAddonGlobal = true, AddonData = true, CheckThatDB = true }
    w.tables.SomeAddonGlobal = { Secret = "function" }
    local t = fake(w)
    ns.Census.Start(); t.pump()
    local c = t.db.census
    T.eq(c.globals.SomeAddonGlobal, nil); T.eq(c.globals.AddonData, nil); T.eq(c.globals.CheckThatDB, nil)
    T.eq(c.insecure.SomeAddonGlobal, "table", "kept apart with its type"); T.eq(c.insecure.AddonData, "number")
    T.eq(c.tables.SomeAddonGlobal, nil, "an addon table is not walked")
    T.eq(c.unfiltered, nil, "the client could tell")
    T.eq(t.logged[#t.logged], "[census] done 1.15.9.70576 7 globals 3 tables 2 widget types 3 addon")
end)

test("a client that cannot tell the game's names is marked unfiltered and keeps every name", function()
    local w = world(); w.unknownSecurity = true
    local t = fake(w)
    ns.Census.Start(); t.pump()
    T.eq(t.db.census.unfiltered, true); T.eq(t.db.census.globals.CheckThatDB, "table")
    T.ok(t.logged[#t.logged]:find(" unfiltered$"), t.logged[#t.logged])
end)

test("a table that was cut at the member cap is recorded as truncated", function()
    local cap = ns.Census.MEMBER_CAP
    ns.Census.MEMBER_CAP = 2
    local t = fake(world())
    ns.Census.Start(); t.pump()
    ns.Census.MEMBER_CAP = cap
    T.same(t.db.census.truncated, { "C_AddOns", "Enum.ItemQuality" }, "only the table and the enum over the cap are cut (Enum itself has ENUM_CAP)")
    local t2 = fake(world()); ns.Census.Start(); t2.pump()
    T.eq(t2.db.census.truncated, nil)
end)

test("the names are not sorted in the game", function()
    local t = fake(world())
    local sort = table.sort
    local calls = 0
    table.sort = function(...) calls = calls + 1; return sort(...) end
    ns.Census.Start(); t.pump()
    table.sort = sort
    T.eq(calls, 0)
end)

test("a timer left over after Resume finished the walk does nothing", function()
    local t = fake(world())
    ns.Census.Start()
    t.combat = true; t.pump(1) -- paused: a retry timer is queued
    t.combat = false
    ns.Census.Resume()
    T.ok(t.db.census, "Resume finished the walk")
    T.ok(#t.timers > 0, "a timer is still queued")
    local ok, err = pcall(t.pump)
    T.ok(ok, tostring(err)); T.eq(#t.timers, 0)
end)

test("a second census does not start a second timer chain", function()
    local w = world()
    for i = 1, 600 do w.globals["Pad" .. i] = i end -- more than one frame of work
    local t = fake(w)
    ns.Census.Start()
    t.combat = true; t.pump(1) -- paused: a retry timer is queued
    t.combat = false
    ns.Census.Resume() -- carries on; the retry timer stays queued
    while ns.Census.Running() do ns.Census.Tick() end -- finish without the timers
    local stale = #t.timers
    T.ok(stale >= 1, "a timer is left over")
    t.timers = { t.timers[1] }
    stale = 1
    T.eq(ns.Census.Start(), "started")
    T.eq(#t.timers, 2, "the new walk queues one timer")
    t.pump(1) -- the old walk's timer runs first
    T.eq(#t.timers, 1, "it did nothing")
    while ns.Census.Running() do
        t.pump(1)
        T.ok(#t.timers <= 1, "one chain: " .. #t.timers)
    end
    T.ok(t.db.census)
end)

test("the done callback runs once at the end", function()
    local t = fake(world())
    local n = 0
    ns.Census.Start(function() n = n + 1 end)
    T.eq(n, 0); t.pump(); T.eq(n, 1)
    T.eq(ns.Census.Start(), "started", "a new walk can start")
end)

test("a key list that cannot be read stops the walk, keeps the saved census and says so", function()
    local w = world(); w.keysFail = 3
    local t = fake(w)
    t.db.census = { old = true, globals = {} }
    local failed = 0
    T.eq(ns.Census.Start(nil, function() failed = failed + 1 end), "started")
    t.pump()
    T.eq(failed, 1); T.ok(t.db.census.old, "the saved census is unchanged")
    T.ok(not ns.Census.Running(), "not busy")
    T.eq(t.logged[#t.logged], "[census] failed names unreadable")
    T.eq(ns.Census.Start(), "started", "a new census can start")
end)

test("reads are counted: no frame reads more than the budget, whatever the table size", function()
    local w = world()
    local big = {}
    for i = 1, 3000 do big["K" .. i] = "number" end
    w.globals.Huge = {}; w.tables.Huge = big
    for i = 1, 700 do w.globals["N" .. i] = i end
    local t = fake(w)
    local worst, last = 0, 0
    ns.Census.Start()
    while #t.timers > 0 do
        t.pump(1)
        worst = math.max(worst, t.reads - last); last = t.reads
    end
    T.ok(worst <= ns.Census.BUDGET_READS, "reads in one frame: " .. worst)
    T.ok(t.db.census, "stored")
    T.same(t.db.census.truncated, { "Huge" }, "cut at the member cap")
    local n = 0; for _ in pairs(t.db.census.tables.Huge) do n = n + 1 end
    T.eq(n, ns.Census.MEMBER_CAP)
end)

test("a client with no timers walks in one pass and is never busy", function()
    local t = fake(world(), { noTimers = true })
    local done = 0
    T.eq(ns.Census.Start(function() done = done + 1 end), "started")
    T.eq(done, 1); T.ok(t.db.census, "stored"); T.ok(not ns.Census.Running(), "not busy")
    local t2 = fake(world(), { noTimers = true })
    t2.combat = false
    local env = t2.env
    local c = env.InCombatLockdown
    local calls = 0
    env.InCombatLockdown = function() calls = calls + 1; return calls > 5 end -- combat starts mid-pass
    ns.Census.Start()
    T.ok(not ns.Census.Running(), "stopped by combat, not busy")
    T.eq(t2.db.census, nil)
end)

test("a timer that fails mid-walk finishes the walk in one pass", function()
    local w = world()
    for i = 1, 600 do w.globals["Q" .. i] = i end
    local t = fake(w, { afterLimit = 1 }) -- the first timer works, the next one is refused
    ns.Census.Start(); t.pump()
    T.ok(t.db.census, "finished"); T.ok(not ns.Census.Running())
end)

test("a member with no answer on a real key marks the census unfiltered", function()
    local w = world(); w.unknownKey = "GetAddOnMetadata"
    local t = fake(w)
    ns.Census.Start(); t.pump()
    T.eq(t.db.census.unfiltered, true)
    T.eq(t.db.census.tables.C_AddOns.GetAddOnMetadata, "function", "the member is kept")
end)

finish()
