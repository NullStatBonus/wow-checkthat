-- Adapter reads that guard protected frames: a missing or failing game function never reads as "safe".
local ns, test, T, finish, H = dofile("tests/harness.lua")()
H.plain(ns)
local A = ns.Adapter

test("InCombat reads as in combat when the game cannot say", function()
    local saved = _G.InCombatLockdown
    _G.InCombatLockdown = nil
    T.eq(A.InCombat(), true, "function missing")
    _G.InCombatLockdown = function() error("broken") end
    T.eq(A.InCombat(), true, "function raises")
    _G.InCombatLockdown = function() return nil end
    T.eq(A.InCombat(), false, "the game's own answer on older clients")
    _G.InCombatLockdown = function() return 1 end
    T.eq(A.InCombat(), true)
    _G.InCombatLockdown = saved
end)

test("state probe reads are guarded, and a secret value reads nil (#67)", function()
    H.stub(_G, "GetMoney", function() return 12345 end)
    T.eq(A.Env().GetMoney(), 12345)
    H.stub(_G, "GetMoney", function() error("boom") end)
    T.eq(A.Env().GetMoney(), nil, "a raising read")
    H.stub(_G, "GetMoney", nil)
    T.eq(A.Env().GetMoney(), nil, "a missing read")
    H.stub(_G, "C_Item", { GetItemCount = function(id) return id == 6948 and 5 or 0 end })
    T.eq(A.Env().ItemCount(6948), 5, "the client table")
    H.stub(_G, "C_Item", nil)
    H.stub(_G, "GetItemCount", function() return 3 end)
    T.eq(A.Env().ItemCount(6948), 3, "the older global, when the table is not there")
    H.stub(_G, "C_Item", { GetItemCount = function() return 7 end })
    H.stub(_G, "issecretvalue", function(v) return v == 7 end)
    T.eq(A.Env().ItemCount(6948), nil, "a secret value is nil, never the hidden answer")
    H.stub(_G, "GetItemCount", function() return 7 end)
    T.eq(A.Env().ItemCount(6948), nil, "the older global is guarded too")
    H.stub(_G, "C_Container", { GetContainerNumFreeSlots = function(bag) return bag * 2 end })
    T.eq(A.Env().ContainerFreeSlots(3), 6, "the client table")
    H.stub(_G, "C_Container", nil)
    H.stub(_G, "GetContainerNumFreeSlots", function(bag) return bag * 2 end)
    T.eq(A.Env().ContainerFreeSlots(3), 6, "the older global")
end)

test("FrameText reads a named frame's text and is nil for a hidden, raising, missing or non-text read", function()
    H.stub(_G, "MyFrame", { GetText = function() return "Bank" end })
    T.eq(A.Env().FrameText("MyFrame"), "Bank")
    H.stub(_G, "issecretvalue", function(v) return v == "Bank" end)
    T.eq(A.Env().FrameText("MyFrame"), nil, "a secret value is nil, never the hidden text")
    H.stub(_G, "issecretvalue", nil)
    H.stub(_G, "MyFrame", { GetText = function() error("boom") end })
    T.eq(A.Env().FrameText("MyFrame"), nil, "a raising read")
    H.stub(_G, "MyFrame", { GetText = function() return 5 end })
    T.eq(A.Env().FrameText("MyFrame"), nil, "text only")
    H.stub(_G, "MyFrame", nil)
    T.eq(A.Env().FrameText("MyFrame"), nil, "no such frame")
    T.eq(A.Env().FrameText(nil), nil, "no name")
end)

test("BindLocation and InCombat read the game, and are nil for a missing, raising or secret read (#67)", function()
    H.stub(_G, "GetBindLocation", function() return "Goldshire" end)
    T.eq(A.Env().BindLocation(), "Goldshire")
    H.stub(_G, "issecretvalue", function(v) return v == "Goldshire" end)
    T.eq(A.Env().BindLocation(), nil, "a secret value is nil, never the hidden text")
    H.stub(_G, "issecretvalue", nil)
    H.stub(_G, "GetBindLocation", function() error("boom") end)
    T.eq(A.Env().BindLocation(), nil, "a raising read")
    H.stub(_G, "GetBindLocation", function() return 5 end)
    T.eq(A.Env().BindLocation(), nil, "text only")
    H.stub(_G, "GetBindLocation", nil)
    T.eq(A.Env().BindLocation(), nil, "a missing read")
    H.stub(_G, "InCombatLockdown", function() return true end)
    T.eq(A.Env().InCombat(), true)
    H.stub(_G, "InCombatLockdown", function() return false end)
    T.eq(A.Env().InCombat(), false, "out of combat is false, not nil")
    H.stub(_G, "issecretvalue", function(v) return v == false end)
    T.eq(A.Env().InCombat(), nil, "a secret value is nil, never a guess")
    H.stub(_G, "issecretvalue", nil)
    H.stub(_G, "InCombatLockdown", function() error("boom") end)
    T.eq(A.Env().InCombat(), nil, "a raising read is nil (the probe), not in combat (the guard)")
    H.stub(_G, "InCombatLockdown", nil)
    T.eq(A.Env().InCombat(), nil, "a missing read")
    T.eq(A.Env().InCombatLockdown(), true, "the guard still reads a missing function as in combat")
end)

test("Confirm closes an open dialog of the same key, so the new text shows", function()
    local hidden, shown = {}, {}
    local d, h, s = _G.StaticPopupDialogs, _G.StaticPopup_Hide, _G.StaticPopup_Show
    _G.StaticPopupDialogs = {}
    _G.StaticPopup_Hide = function(k) hidden[#hidden + 1] = k end
    _G.StaticPopup_Show = function(k) shown[#shown + 1] = k end
    T.ok(A.Confirm("first", function() end))
    T.ok(A.Confirm("second", function() end))
    T.eq(#hidden, 2, "each call closes an earlier dialog first")
    T.eq(_G.StaticPopupDialogs["WOWCHECKTHAT_CONFIRM"].text, "second")
    _G.StaticPopupDialogs, _G.StaticPopup_Hide, _G.StaticPopup_Show = d, h, s
end)
-- Reads every member of a table global through the step reads, the way the census does.
local function walkTable(name)
    local h, isFrame, filtered = A.CensusOpen(name)
    if not h then return nil, isFrame end
    local members, unknown, cursor = {}, false, nil
    while true do
        local ok, k, ty, keep, unk = A.CensusMember(h, cursor)
        T.ok(ok, "reaching the end of " .. name .. " must not report a failed read")
        if k == nil then break end
        cursor = k
        if unk then unknown = true end
        if keep then members[k] = ty end
    end
    return members, isFrame, filtered and not unknown
end
test("SlashOwner names the addon that wrote the SLASH_ global, the game for a secure one, and nil when unknown (#244)", function()
    H.stub(_G, "SlashCmdList", { MYADDON = function() end, HELP = function() end, OTHER = function() end })
    H.stub(_G, "SLASH_MYADDON1", "/my"); H.stub(_G, "SLASH_MYADDON2", "/MyAddon")
    H.stub(_G, "SLASH_HELP1", "/help"); H.stub(_G, "SLASH_OTHER1", "/oth")
    local owners = { SLASH_MYADDON1 = "MyAddon", SLASH_MYADDON2 = "MyAddon", SLASH_OTHER1 = "OtherAddon" }
    H.stub(_G, "issecurevariable", function(name) if owners[name] then return false, owners[name] end return true end)
    T.eq(A.SlashOwner("/my"), "MyAddon"); T.eq(A.SlashOwner("/myaddon"), "MyAddon", "any case")
    T.eq(A.SlashOwner("/help"), "game"); T.eq(A.SlashOwner("/oth"), "OtherAddon")
    T.eq(A.SlashOwner("/none"), nil, "not registered")
    T.eq(select(2, A.SlashOwner("/my")), "SLASH_MYADDON1 by MyAddon", "the debug log says how")
    T.eq(select(2, A.SlashOwner("/help")), "SLASH_HELP1 secure")
    T.eq(select(2, A.SlashOwner("/none")), "no SLASH_ global holds it (3 keys)")
    H.stub(_G, "issecurevariable", nil)
    T.eq(A.SlashOwner("/my"), nil, "a client that cannot say")
    T.eq(select(2, A.SlashOwner("/my")), "no issecurevariable")
end)

test("SlashOwner reads the game's SlashCmdList proxy: entries in its metatable's __index table (#269)", function()
    -- As Blizzard's ChatFrameUtil leaves it: the list itself is empty, the entries live in __index; a later one is in the list.
    H.stub(_G, "SlashCmdList", setmetatable({ LATE = function() end }, { __index = { CTPROBE = function() end, HELP = function() end } }))
    H.stub(_G, "SLASH_CTPROBE1", "/ctp"); H.stub(_G, "SLASH_HELP1", "/help"); H.stub(_G, "SLASH_LATE1", "/late")
    H.stub(_G, "issecurevariable", function(name) if name == "SLASH_CTPROBE1" or name == "SLASH_LATE1" then return false, "CTProbe" end return true end)
    T.eq(A.SlashOwner("/ctp"), "CTProbe", "an entry in __index is found")
    T.eq(A.SlashOwner("/late"), "CTProbe", "an entry in the list itself too")
    T.eq(A.SlashOwner("/help"), "game")
    T.eq(select(2, A.SlashOwner("/none")), "no SLASH_ global holds it (3 keys)")
end)

test("census reads use rawget and next, skip frames, and fail to nil", function()
    _G.CensusProbe = setmetatable({ Alpha = function() end, [1] = true }, { __index = function() error("an __index ran") end })
    T.eq(A.CensusType("CensusProbe"), "table"); T.eq(A.CensusType("CensusNoSuchName"), nil)
    local found
    local cursor = nil
    while true do
        local ok, k = A.CensusNextKey(cursor)
        T.ok(ok, "next works"); if k == nil then break end
        cursor = k
        if k == "CensusProbe" then found = true end
    end
    T.ok(found, "CensusNextKey steps through the keys")
    T.eq(select(1, A.CensusNextKey("CensusNoSuchKeyAnywhere")), false, "a key that is gone fails, not a nil end")
    local members, isFrame = walkTable("CensusProbe")
    T.eq(isFrame, false); T.eq(members.Alpha, "function"); T.eq(members[1], "boolean")
    _G.CensusFrame = setmetatable({ [0] = newproxy() }, { __index = function() error("an __index ran") end })
    local m, frame = walkTable("CensusFrame")
    T.eq(m, nil); T.eq(frame, true)
    _G.CensusFake = setmetatable({ GetObjectType = function() end }, { __index = function() error("an __index ran") end })
    T.eq(select(2, walkTable("CensusFake")), false, "a table with a GetObjectType member and no [0] userdata is no frame")
    _G.CensusFake = nil
    T.eq(walkTable("CensusNoSuchName"), nil)
    _G.CensusProbe, _G.CensusFrame = nil, nil
end)

test("census rev 3 reads: no-argument answers, CVar defaults, fonts and quality colours, each guarded (#369)", function()
    H.stub(_G, "IsMacClient", function() return false end)
    H.stub(_G, "GetPhysicalScreenSize", function() return 2560, 1440 end)
    H.stub(_G, "C_GameRules", { IsHardcoreActive = function() return true end })
    H.stub(_G, "Broken", function() error("boom") end)
    H.stub(_G, "Tabled", function() return {} end)
    local r = A.CensusReturns({ "IsMacClient", "GetPhysicalScreenSize", "C_GameRules.IsHardcoreActive", "Broken", "Missing", "Tabled" })
    T.same(r, { IsMacClient = { n = 1, false }, GetPhysicalScreenSize = { n = 2, 2560, 1440 }, ["C_GameRules.IsHardcoreActive"] = { n = 1, true } },
        "a raising, missing or table answer is left out")
    H.stub(_G, "NilFirst", function() return nil, 5 end)
    H.stub(_G, "OneNil", function() return nil end)
    T.same(A.CensusReturns({ "NilFirst", "OneNil" }), { NilFirst = { n = 2, [2] = 5 }, OneNil = { n = 1 } }, "a nil answer is counted")
    H.stub(_G, "C_Console", { GetAllCommands = function() return { { command = "minimapZoom", commandType = 0 }, { command = "reload", commandType = 1 } } end })
    H.stub(_G, "C_CVar", { GetCVarDefault = function(n) return n == "minimapZoom" and "0" or nil end })
    T.same(A.CensusCVarNames(), { "minimapZoom" }, "only CVars")
    T.eq(A.CensusCVarDefault("minimapZoom"), "0"); T.eq(A.CensusCVarDefault("nope"), nil)
    H.stub(_G, "C_Console", nil)
    T.eq(A.CensusCVarNames(), nil, "a client that cannot list them")
    H.stub(_G, "ConsoleGetAllCommands", function() return { { command = "rotateMinimap", commandType = 0 }, { command = "reloadui", commandType = 1 } } end)
    T.same(A.CensusCVarNames(), { "rotateMinimap" }, "the global the clients have (no C_Console)")
    H.stub(_G, "CTFontA", { GetFont = function() return "Fonts\\A.TTF", 12, "OUTLINE" end })
    H.stub(_G, "CTFontB", { GetFont = function() error("no") end })
    T.same(A.CensusFonts({ "CTFontA", "CTFontB", "CTFontMissing" }), { CTFontA = { "Fonts\\A.TTF", 12, "OUTLINE" } })
    H.stub(_G, "C_Item", { GetItemQualityColor = function(q) if q == 3 then return 0, 0.44, 0.87, "ff0070dd" elseif q == 4 then return 1, "x", 1, "ff" end end })
    T.same(A.CensusQualityColors(), { [3] = { 0, 0.44, 0.87, "ff0070dd" } })
end)

test("census skips what an addon defined when issecurevariable can tell, and cuts a huge table", function()
    local isv = _G.issecurevariable
    local g = { CensusMine = true }
    _G.CensusMine, _G.CensusBlizz = {}, {}
    _G.issecurevariable = function(a, b)
        if b == nil then return not (a == "CensusMine"), nil end
        if type(a) ~= "table" then error("bad table") end
        return b ~= "Added"
    end
    local ty, secure = A.CensusType("CensusMine"); T.eq(ty, "table"); T.eq(secure, false)
    ty, secure = A.CensusType("CensusBlizz"); T.eq(secure, true)
    _G.CensusBlizz = { Own = 1, Added = 2 }
    local members, frame, filtered = walkTable("CensusBlizz")
    T.eq(members.Own, "number"); T.eq(members.Added, nil, "an added member is left out"); T.eq(filtered, true)
    _G.issecurevariable = function() error("no table form") end
    ty, secure = A.CensusType("CensusBlizz"); T.eq(ty, "table"); T.eq(secure, nil, "unknown, not true")
    members, frame, filtered = walkTable("CensusBlizz")
    T.eq(members.Added, "number"); T.eq(filtered, false)
    _G.issecurevariable = nil
    T.eq(select(2, A.CensusType("CensusBlizz")), nil)
    _G.issecurevariable = setmetatable({}, { __call = function() return true end })
    T.eq(select(2, A.CensusType("CensusBlizz")), nil, "a callable table cannot certify a global")
    _G.CensusMine, _G.CensusBlizz, _G.issecurevariable = nil, nil, isv
end)

test("a member check that works on a probe and fails on the real table reports unfiltered", function()
    local isv = _G.issecurevariable
    _G.CensusOdd = { One = 1, Two = 2 }
    local real
    _G.issecurevariable = function(a, b)
        if a == real then error("refuses this table") end
        return true
    end
    real = _G.CensusOdd
    local members, _, filtered = walkTable("CensusOdd")
    T.eq(members.One, "number", "the member is kept")
    T.eq(filtered, false, "but the table is unfiltered")
    local h, _, f = A.CensusOpen("CensusOdd")
    T.eq(f, true, "the probe was accepted")
    local ok, k, _, keep, unknown = A.CensusMember(h, nil)
    T.ok(ok and keep and unknown, "an unknown answer on a real key")
    _G.CensusOdd, _G.issecurevariable = nil, isv
end)

test("census rev 2 reads: scalar values, proxy tables, a second level, frames, scripts and templates", function()
    -- A global's value comes with its type when it is a number, a boolean or a string.
    H.stub(_G, "CT_TEST_NUM", 7); H.stub(_G, "CT_TEST_TEXT", "hi"); H.stub(_G, "CT_TEST_TAB", { a = 1 })
    T.eq(select(3, A.CensusType("CT_TEST_NUM")), 7); T.eq(select(3, A.CensusType("CT_TEST_TEXT")), "hi")
    T.eq(select(3, A.CensusType("CT_TEST_TAB")), nil, "a table has no value")
    -- A table whose entries live in its metatable's __index table is read through it, and says so.
    local index = { HELP = function() end }
    H.stub(_G, "CT_TEST_PROXY", setmetatable({}, { __index = index }))
    local h, isFrame, _, proxy = A.CensusOpen("CT_TEST_PROXY")
    T.eq(isFrame, false); T.eq(proxy, true)
    local ok, k, t, _, _, v = A.CensusMember(h, nil)
    T.eq(ok, true); T.eq(k, "HELP"); T.eq(t, "function"); T.eq(v, nil)
    T.eq(select(4, A.CensusOpen("CT_TEST_TAB")), nil, "a plain table is no proxy")
    local _, _, _, _, _, one = A.CensusMember(A.CensusOpen("CT_TEST_TAB"), nil)
    T.eq(one, 1, "a member's value comes with it")
    -- One level down.
    H.stub(_G, "CT_TEST_DEEP", { inner = { r = 0.5 }, frame = { [0] = newproxy() }, n = 3 })
    local hp = A.CensusOpenPath("CT_TEST_DEEP", "inner")
    T.eq(select(6, A.CensusMember(hp, nil)), 0.5)
    T.eq(select(2, A.CensusOpenPath("CT_TEST_DEEP", "frame")), true, "a frame is not opened")
    T.eq(A.CensusOpenPath("CT_TEST_DEEP", "n"), nil); T.eq(A.CensusOpenPath("CT_TEST_NONE", "x"), nil)
    H.stub(_G, "CT_TEST_PROXY2", setmetatable({}, { __index = { SAY = { r = 1 } } }))
    T.eq(select(6, A.CensusMember(A.CensusOpenPath("CT_TEST_PROXY2", "SAY"), nil)), 1, "one level down a proxy table too (ChatTypeInfo.SAY)")
    -- A named frame: kind, protected flag and child keys; a forbidden frame is only named.
    local child = { [0] = newproxy() }
    local methods = { IsForbidden = function() return false end, GetObjectType = function() return "Button" end, IsProtected = function() return true end }
    H.stub(_G, "CT_TEST_LOOKALIKE", methods)
    T.eq(A.CensusFrame("CT_TEST_LOOKALIKE"), nil, "methods alone do not identify a frame")
    H.stub(_G, "CT_TEST_FRAME", setmetatable({ [0] = newproxy(), Icon = child, label = "text" }, { __index = methods }))
    T.same(A.CensusFrame("CT_TEST_FRAME"), { kind = "Button", objType = "Button", protected = true, keys = { "Icon" } }, "frame differs")
    -- #393: the type the metatable's GetObjectType names, when the frame's own lookup answers another (a mixin put one on it)
    local meta = { IsForbidden = function() return false end, GetObjectType = function() return "ScrollingMessageFrame" end }
    H.stub(_G, "CT_TEST_CHAT", setmetatable({ [0] = newproxy(), GetObjectType = function() return "Frame" end }, { __index = meta }))
    T.same(A.CensusFrame("CT_TEST_CHAT"), { kind = "Frame", objType = "ScrollingMessageFrame" }, "chat frame differs")
    H.stub(_G, "CT_TEST_CHAT2", setmetatable({ [0] = newproxy() }, { __index = { GetObjectType = function() error("no") end } }))
    T.eq(A.CensusFrame("CT_TEST_CHAT2"), nil, "a failing GetObjectType gives no frame")
    H.stub(_G, "CT_TEST_FORBIDDEN", setmetatable({ [0] = newproxy() }, { __index = { IsForbidden = function() return true end,
        GetObjectType = function() error("forbidden") end } }))
    T.same(A.CensusFrame("CT_TEST_FORBIDDEN"), { forbidden = true }, "forbidden differs")
    T.eq(A.CensusFrame("CT_TEST_TAB"), nil, "not a frame")
    -- Templates come from C_XMLUtil.GetTemplates, and nil when the client cannot list them.
    H.stub(_G, "C_XMLUtil", { GetTemplates = function() return { { name = "UIPanelButtonTemplate", type = "Button" }, { type = "x" } } end })
    T.same(A.CensusTemplates(), { { name = "UIPanelButtonTemplate", type = "Button" } }, "templates differ")
    H.stub(_G, "C_XMLUtil", { GetTemplates = function() error("no") end }); T.eq(A.CensusTemplates(), nil)
    H.stub(_G, "C_XMLUtil", nil); T.eq(A.CensusTemplates(), nil)
    T.eq(A.CensusScripts("NoSuchKind"), nil, "no sample frame, no scripts")
end)

test("After reports whether it scheduled", function()
    local ct = _G.C_Timer
    _G.C_Timer = nil
    T.eq(A.After(0, function() end), false)
    local ran
    _G.C_Timer = { After = function(_, fn) ran = fn end }
    T.eq(A.After(0, function() end), true); T.ok(ran)
    _G.C_Timer = { After = function() error("refused") end }
    T.eq(A.After(0, function() end), false)
    _G.C_Timer = ct
end)

test("census widget methods come from the metatable, and a refused type is nil", function()
    local cf, up = _G.CreateFrame, _G.UIParent
    _G.UIParent = {}
    local methods = { SetPoint = function() end, Hide = function() end, Data = 1 }
    _G.CreateFrame = function(kind)
        if kind == "Nope" then error("unknown frame type") end
        return setmetatable({}, { __index = methods })
    end
    local list = A.CensusWidget("Slider")
    table.sort(list)
    T.eq(table.concat(list, ","), "Hide,SetPoint", "functions only")
    T.eq(A.CensusWidget("Nope"), nil)
    _G.CreateFrame, _G.UIParent = cf, up
end)

test("census clock and addon list are nil when the client has none", function()
    local dp, g1, g2 = _G.debugprofilestop, _G.GetNumAddOns, _G.C_AddOns
    _G.debugprofilestop, _G.GetNumAddOns, _G.C_AddOns = nil, nil, nil
    T.eq(A.Clock(), nil); T.eq(A.LoadedAddons(), nil)
    _G.debugprofilestop = function() return 5 end
    T.eq(A.Clock(), 5)
    _G.C_AddOns = { GetNumAddOns = function() return 2 end, GetAddOnInfo = function(i) return i == 1 and { name = "B" } or "A" end, IsAddOnLoaded = function() return true end }
    T.eq(table.concat(A.LoadedAddons(), ","), "A,B", "string or table answers, sorted")
    _G.debugprofilestop, _G.GetNumAddOns, _G.C_AddOns = dp, g1, g2
end)

test("Adapter guards all return positions against secret values (#476)", function()
    local sec = {}
    H.stub(_G, "issecretvalue", function(v) return v == sec end)
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71309", sec, 16000 end)
    local env = A.Env()
    T.eq(env.GetBuildInfo(), nil, "secret value in return position 3 masks whole call")
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71309", "Dec 2026", 16000 end)
    local v, b = env.GetBuildInfo()
    T.eq(v, "1.60.1"); T.eq(b, "71309")
end)

finish()
