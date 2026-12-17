-- Offline level 8: typed widget methods (#367), dependencies and TOC conditions (#368), default answers (#370), Blizzard's
-- Lua helpers (#371) and frames from templates and XML (#374). Each test runs a hook at level 8 and, where an answer changed, at
-- level 7 to show the old answer stays.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local Runner = dofile("tools/entry_runner.lua")

local FX = "tests/fixtures/Level8/"
local ERA, FOREVER = "tests/fixtures/MockAddon/Hook.toc", "tests/fixtures/MockAddon/MockAddon_Camelot.toc"
local function at(level, fn, toc, spec)
    local s = { toc = toc or ERA, level = level, steps = { { hook = "t" } } }
    for k, v in pairs(spec or {}) do s[k] = v end
    local r = Runner.run(s, { hooks = { t = fn } })
    return r, r.steps[#r.steps]
end
local function ok(level, fn, toc, spec)
    local r, s = at(level, fn, toc, spec)
    T.ok(s and s.ok, tostring(s and s.detail))
    return s.detail, r
end

test("level 9: the calendar time has a day field on Era only, and the game clock matches the calendar (gap M1); level 8 has none", function()
    local function f()
        local t = C_DateAndTime.GetCurrentCalendarTime()
        local h, m = GetGameTime()
        return t.day ~= nil and t.day == t.monthDay, t.hour == h and t.minute == m
    end
    T.eq(ok(9, function() local t = C_DateAndTime.GetCurrentCalendarTime(); return t.day ~= nil and t.day == t.monthDay end), "returned [true]", "Era")
    T.eq(ok(8, function() local _, same = f(); return same end), "returned [true]", "the game clock matches the calendar")
    T.eq(ok(9, function() return C_DateAndTime.GetCurrentCalendarTime().day end, FOREVER), "returned [nil]", "Forever has no day field")
    T.eq(ok(8, function() return C_DateAndTime.GetCurrentCalendarTime().day end), "returned [nil]", "level 8 keeps the old table (#424)")
end)

test("level 9: the built-in city rectangles are the measured ones, and Era's Stormwind City is smaller than Forever's (gap M13); level 8 keeps the old ones", function()
    local function corners(client, level9)
        local d = dofile("tests/fake_defaults.lua")({ st = {}, client = client, level9 = level9 ~= false })
        local v = function(id, x, y) local _, p = d["C_Map.GetWorldPosFromMapPos"](id, { x = x, y = y }); return ("%.2f,%.2f"):format(p.x, p.y) end
        return v(1453, 0, 0) .. "|" .. v(1453, 1, 1) .. "|" .. v(1455, 0, 0) .. "|" .. v(1454, 0, 0) .. "|" .. v(1456, 1, 1)
    end
    T.eq(corners("era"), "-8278.85,1380.97|-9175.20,36.70|-4569.24,-713.59|2273.88,-3680.60|-1545.83,-527.08", "Era")
    T.eq(corners("forever"), "-7995.83,1722.92|-9154.17,-14.58|-4569.24,-713.59|2273.88,-3680.60|-1545.83,-527.08", "Forever")
    T.eq(corners("era", false), "-8000.00,1000.00|-9200.00,-700.00|-4000.00,-2000.00|2000.00,-3800.00|-1200.00,-2000.00", "level 8 (#424)")
    -- the Era tree is a plain table: every map is listed, not only Stormwind City
    local d = dofile("tests/fake_defaults.lua")({ st = {}, client = "era", level9 = true })
    T.eq(#(d["C_Map.GetMapChildrenInfo"](1415) or {}), 2, "Eastern Kingdoms has Stormwind City and Ironforge")
end)

test("level 9: C_Texture.GetAtlasInfo raises for a nil name, answers nothing for a number or an empty name, and has no filename (gap M17)", function()
    local old = dofile("tests/fake_defaults.lua")({ st = {}, client = "era" })["C_Texture.GetAtlasInfo"]
    T.eq(old(nil), nil, "level 8 answers nothing (#424)"); T.eq(old("Some-Atlas").filename, "", "level 8 keeps the empty filename")
    local d = dofile("tests/fake_defaults.lua")({ st = {}, client = "era", level9 = true })
    local get = d["C_Texture.GetAtlasInfo"]
    T.raises(function() get(nil) end, "Usage: local info = C_Texture.GetAtlasInfo(atlas)")
    T.eq(get(5), nil); T.eq(get(""), nil)
    local a = get("Some-Atlas")
    T.eq(a.width, 16); T.eq(a.filename, nil, "the game's table has no filename field")
    T.eq(get("SOME-ATLAS").width, 16, "the name is not case sensitive")
end)

test("level 8 keeps the difficulty and known-file answers chosen before the v19 measurements (#424)", function()
    T.eq(ok(8, function()
        return GetDungeonDifficultyID(), GetRaidDifficultyID(), C_UIFileAsset.IsKnownFile("Interface\\Icons"), C_UIFileAsset.IsKnownFile(0),
            tostring((pcall(C_UIFileAsset.IsKnownFile)))
    end, FOREVER), "returned [1, 14, true, true, true]")
end)

test("the runner knows level 8", function() T.ok(Runner.LEVEL >= 8) end)

-- #367
test("level 8: an undocumented getter answers its documented type, and level 7 keeps the stub frame", function()
    local function f()
        local fr = CreateFrame("Frame")
        local fs = fr:CreateFontString()
        return type(fr:GetFrameLevel()), type(fr:GetEffectiveScale()), type(fs:GetLineHeight()), type(fr:IsMouseOver()), fr:GetObjectType()
    end
    T.eq(ok(8, f), "returned [number, number, number, boolean, Frame]")
    T.ok(ok(7, f):find("^returned %[table, "), "level 7: the stub frame")
end)

test("level 8: a setter that reports success answers true, and a method with no returns answers nothing", function()
    T.eq(ok(8, function() local t = CreateFrame("Frame"):CreateTexture(); return t:SetTexture("x"), select("#", t:SetSize(1, 2)) end),
        "returned [true, 0]")
end)

test("level 8: getmetatable(frame).__index is the type's method table, shared by every frame of the type", function()
    T.eq(ok(8, function()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        local idx = getmetatable(a).__index
        local h = function() end
        idx.SetScript(b, "OnShow", h)
        idx.CTHello = function(self) return "hi" end
        return type(idx), getmetatable(a) == getmetatable(b), b:GetScript("OnShow") == h, b:CTHello()
    end), "returned [table, true, true, hi]")
    T.eq(ok(7, function() return type(getmetatable(CreateFrame("Frame")).__index) end), "returned [function]")
end)

test("level 8: a key that is no method of the widget reads nil, and GetChildren gives the frames made with it as parent", function()
    T.eq(ok(8, function()
        local p = CreateFrame("Frame")
        local c1, c2 = CreateFrame("Button", nil, p), CreateFrame("Frame", nil, p)
        p:CreateTexture()
        return p.notAMethod, select("#", p:GetChildren()), (p:GetChildren()) == c1, select("#", p:GetRegions())
    end), "returned [nil, 2, true, 1]")
end)

test("level 8: a protected frame anchors to a frame out of combat, and level 7 still raises", function()
    local function f()
        local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
        b:SetPoint("CENTER", CreateFrame("Frame"), "CENTER")
        return true
    end
    T.eq(ok(8, f), "returned [true]")
    local _, s = at(7, f)
    T.ok(not s.ok and s.detail:find("Cannot anchor protected frames to regions", 1, true), s.detail)
end)

-- #368
test("level 8: a dependency loads first from its sibling folder, with its ADDON_LOADED, and is loaded only after it", function()
    local d = ok(8, function(ctx)
        local n = ctx.ns
        return n.parent ~= nil, n.parent.loadedDuring, n.parentLoaded, n.parent.events, n.shared, n.game, n.only, n.german
    end, FX .. "L8Child/L8Child_Vanilla.toc")
    -- gap H1: Era also loads OnlyCamelot.lua (a file that names only camelot loads on Era, measured), after OnlyVanilla.lua, so it sets the last value
    T.eq(d, "returned [true, false, true, L8Parent;L8Child;, true, Vanilla, camelot, nil]", "loaded is the second value of IsAddOnLoaded")
    T.eq(ok(8, function(ctx) return ctx.ns.game, ctx.ns.only end, FX .. "L8Child/L8Child_Camelot.toc"), "returned [Camelot, camelot]")
end)

test("level 8: a dependency keeps the saved-variable default its own file set", function()
    T.eq(ok(8, function(ctx) return ctx.ns.parent.dbAtAddonLoaded end, FX .. "L8Child/L8Child_Vanilla.toc"), "returned [true]")
end)

test("level 8: a file the TOC lists and the disk lacks is skipped with a warning", function()
    local _, r = ok(8, function() return true end, FX .. "L8Child/L8Child_Vanilla.toc")
    local found
    for _, w in ipairs(r.warnings) do if w:find("Missing.lua, which does not exist: the game skips it", 1, true) then found = true end end
    T.ok(found, table.concat(r.warnings, " | "))
end)

test("level 8: a required dependency that is not installed fails the load; level 7 loads the addon alone", function()
    local r = at(8, function() return true end, FX .. "L8NeedsMissing/L8NeedsMissing_Vanilla.toc")
    T.eq(r.ok, false)
    T.ok(r.steps[1].detail:find("needs the addon L8NotInstalled", 1, true), r.steps[1].detail)
    local r7 = at(7, function() return true end, FX .. "L8NeedsMissing/L8NeedsMissing_Vanilla.toc")
    T.eq(r7.ok, true)
end)

test("level 7 keeps refusing a TOC path into a sibling folder", function()
    local r = at(7, function() return true end, FX .. "L8Child/L8Child_Vanilla.toc")
    T.ok(r.steps[1].detail:find("leaves the addon folder", 1, true), r.steps[1].detail)
end)

test("H.tocLine reads variables and load conditions for each client", function()
    T.eq(H.tocLine("a/[Family]/[Game]/[TextLocale].lua", "forever"), "a/Mainline/Camelot/enUS.lua")
    T.eq(H.tocLine("x.lua [AllowLoadGameType standard, camelot]", "era"), nil)
    T.eq(H.tocLine("x.lua [AllowLoadGameType futuregame]", "era"), "x.lua ", "only unknown types: the line stays (wiki)")
    T.eq(H.tocLine("x.lua [ExcludeLoadGameType vanilla]", "era"), nil)
    -- gap H1, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): Era loads a file that names only forever or camelot; Forever skips vanilla and standard
    T.eq(H.tocLine("x.lua [AllowLoadGameType forever]", "era"), "x.lua ")
    T.eq(H.tocLine("x.lua [AllowLoadGameType camelot]", "era"), "x.lua ")
    T.eq(H.tocLine("x.lua [AllowLoadGameType mainline]", "era"), nil)
    T.eq(H.tocLine("x.lua [AllowLoadGameType standard]", "era"), nil)
    T.eq(H.tocLine("x.lua [AllowLoadGameType forever]", "forever"), "x.lua ")
    T.eq(H.tocLine("x.lua [AllowLoadGameType vanilla]", "forever"), nil)
    T.eq(H.tocLine("x.lua [AllowLoadGameType classic]", "forever"), nil)
    T.eq(H.tocLine("x.lua [ExcludeLoadGameType standard]", "era"), "x.lua ")
    T.eq(H.tocLine("x.lua [ExcludeLoadGameType standard]", "forever"), "x.lua ")
    -- gap H2: [Family] and [Game] read Classic and Vanilla on Era, Mainline and Camelot on Forever; AllowLoad takes game in any case, not glue
    T.eq(H.tocLine("a/[Family]/[Game].lua", "era"), "a/Classic/Vanilla.lua")
    T.eq(H.tocLine("x.lua [AllowLoad game]", "forever"), "x.lua "); T.eq(H.tocLine("x.lua [AllowLoad Both]", "era"), "x.lua ")
    T.eq(H.tocLine("x.lua [AllowLoadEnvironment Global]", "era"), "x.lua "); T.eq(H.tocLine("x.lua [AllowLoadEnvironment Secure]", "forever"), nil)
    T.eq(H.tocLine("x.lua [AllowLoadTextLocale enUS,deDE]", "era", "enUS"), "x.lua "); T.eq(H.tocLine("x.lua [AllowLoadTextLocale deDE]", "era", "enUS"), nil)
    T.eq(H.tocLine("x.lua [AllowLoad Glue]", "era"), nil)
    T.eq(H.tocLine("[name].lua", "era"), "[name].lua", "a bracket that is no directive stays")
end)

test("level 8: an optional dependency that raises leaves a warning and the addon loads", function()
    local d, r = ok(8, function(ctx) return ctx.ns.loaded end, FX .. "L8WithBroken/L8WithBroken_Vanilla.toc")
    T.eq(d, "returned [true]")
    local found
    for _, w in ipairs(r.warnings) do if w:find("the dependency L8Broken raised", 1, true) then found = true end end
    T.ok(found, table.concat(r.warnings, " | "))
end)

test("level 8: an optional dependency that is missing is still checked when another dependency requires it", function()
    local r = at(8, function() return true end, FX .. "L8OptThenReq/L8OptThenReq_Vanilla.toc")
    T.eq(r.ok, false)
    T.ok(r.steps[1].detail:find("needs the addon L8NotInstalled", 1, true), r.steps[1].detail)
end)

test("level 8: IsObjectType follows the widget types, and a census type without a method has none", function()
    T.eq(ok(8, function()
        local b, cb, t = CreateFrame("Button"), CreateFrame("CheckButton"), CreateFrame("Frame"):CreateTexture()
        return b:IsObjectType("Frame"), cb:IsObjectType("Button"), t:IsObjectType("Region"), t:IsObjectType("Frame"),
            CreateFrame("Frame").SetFont == nil, t.GetChildren == nil
    end), "returned [true, true, true, false, true, true]")
end)

test("level 8: a method put on a plain frame's type reaches a frame made from a template", function()
    T.eq(ok(8, function()
        getmetatable(CreateFrame("Frame")).__index.CTShared = function() return "shared" end
        local f = CreateFrame("Frame", nil, nil, "BackdropTemplate")
        return f:CTShared(), type(f.SetBackdrop)
    end, FOREVER), "returned [shared, function]")
end)

test("level 8: a getter answers what its setter stored", function()
    T.eq(ok(8, function()
        local f = CreateFrame("Frame"); f:SetSize(10, 20)
        local s = CreateFrame("Slider"); s:SetMinMaxValues(1, 5)
        local t = f:CreateTexture(); t:SetTexture("abc")
        local w, h = f:GetSize()
        local lo, hi = s:GetMinMaxValues()
        return w, h, f:GetWidth(), lo, hi, t:GetTexture()
    end), "returned [10, 20, 10, 1, 5, abc]")
end)

test("level 8: CBOR keeps a named key beside list keys with a hole", function()
    T.eq(ok(8, function()
        local t = { 1, 2, 3, 4 }
        t[2] = nil; t.kind = "record"
        local back = C_EncodingUtil.DeserializeCBOR(C_EncodingUtil.SerializeCBOR(t))
        return back.kind, back[1], back[2], back[4]
    end, FOREVER), "returned [record, 1, nil, 4]")
end)

test("level 8: an empty census CVar list keeps the built-in defaults", function()
    local d = dofile("tests/fake_defaults.lua")({ st = {}, client = "forever", cvars = {} })
    T.eq(d.GetCVar("minimapZoom"), "0")
    local d2 = dofile("tests/fake_defaults.lua")({ st = {}, client = "forever", cvars = { minimapZoom = "3" } })
    T.eq(d2.GetCVar("minimapZoom"), "3", "a measured default wins")
end)

-- #370
test("level 8: the character, the place and the group have default answers, and level 7 answers nothing", function()
    local function f()
        return UnitGUID("player"), UnitExists("player"), UnitExists("target"), UnitLevel("player"), IsInGroup(), GetNumGroupMembers(),
            (IsInInstance()), C_Map.GetBestMapForUnit("player"), C_Map.GetMapInfo(1453).name, (GetPhysicalScreenSize())
    end
    T.eq(ok(8, f, FOREVER), "returned [Player-0000-00000001, true, false, 60, false, 0, false, 1453, Stormwind City, 1920]")
    T.eq(ok(7, function() return select("#", UnitGUID("player")) end, FOREVER), "returned [0]")
end)

test("level 8: CVars answer their defaults, SetCVar keeps a value and fires CVAR_UPDATE", function()
    T.eq(ok(8, function(ctx)
        local seen
        local f = CreateFrame("Frame"); f:RegisterEvent("CVAR_UPDATE"); f:SetScript("OnEvent", function(_, _, name) seen = name end)
        local before = GetCVar("minimapZoom")
        SetCVar("minimapZoom", 3)
        return before, GetCVar("MINIMAPZOOM"), GetCVarBool("minimapZoom"), seen
    end, FOREVER), "returned [0, 3, true, minimapZoom]")
end)

test("level 8: a mock wins over a default", function()
    T.eq(ok(8, function() return UnitLevel("player") end, FOREVER, { mocks = { UnitLevel = { returns = { 12 } } } }), "returned [12]")
end)

test("level 8: the installed addons, addon messages and events have answers", function()
    T.eq(ok(8, function(ctx)
        local reg = C_ChatInfo.RegisterAddonMessagePrefix("CTL8")
        C_ChatInfo.SendAddonMessage("CTL8", "hello", "PARTY")
        local sent = ctx.addonSent()
        return C_AddOns.GetNumAddOns() >= 1, (C_AddOns.GetAddOnInfo(1)), reg, C_ChatInfo.IsAddonMessagePrefixRegistered("CTL8"),
            #sent, sent[1].message, C_EventUtils.IsEventValid("BAG_UPDATE"), C_EventUtils.IsEventValid("NOT_AN_EVENT"), issecretvalue(1)
    end, FOREVER), "returned [true, MockAddon, 0, true, 1, hello, true, false, false]")
end)

test("level 8: the older GetAddOnEnableState(character, addon) reads the addon, not the character", function()
    -- Neither client in the census has the older global; a client that has it gets this def.
    local d = dofile("tests/fake_defaults.lua")({ st = {}, client = "era", addons = { { name = "MockAddon", fields = {} } } })
    T.eq(d.GetAddOnEnableState("Tester", "MockAddon"), 2)
    T.eq(d.GetAddOnEnableState("MockAddon"), 2)
    T.eq(d.GetAddOnEnableState("Tester", "Missing"), 0)
end)

test("level 8: the Settings API keeps a setting in its table and runs the change callback (#361)", function()
    T.eq(ok(8, function()
        local db, changed = {}, nil
        local cat = Settings.RegisterVerticalLayoutCategory("CT")
        local s = Settings.RegisterAddOnSetting(cat, "CT_ON", "on", db, "boolean", "On", true)
        s:SetValueChangedCallback(function(_, v) changed = v end)
        local before = s:GetValue()
        s:SetValue(false)
        Settings.CreateCheckbox(cat, s, "tip"):AddShownPredicate(function() end)
        Settings.RegisterAddOnCategory(cat)
        local old = Settings.RegisterAddOnSetting(cat, "Show icon", "CT_ICON", "boolean", true) -- the older form
        return before, db.on, changed, cat:GetName(), old:GetValue()
    end, FOREVER), "returned [true, false, false, CT, true]")
end)

test("level 8: C_EncodingUtil round-trips Base64, Deflate and CBOR", function()
    T.eq(ok(8, function()
        local E = C_EncodingUtil
        local packed = E.EncodeBase64(E.CompressString(E.SerializeCBOR({ 1, "two", { three = 3 } })))
        local back = E.DeserializeCBOR(E.DecompressString(E.DecodeBase64(packed)))
        return back[1], back[2], back[3].three
    end, FOREVER), "returned [1, two, 3]")
end)

-- gap M11, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): Gzip compresses and round-trips with the gzip header and trailer; no source raises
test("level 9: C_EncodingUtil compresses and decompresses Gzip, and CompressString with no source raises; level 8 has no Gzip", function()
    T.eq(ok(8, function() return C_EncodingUtil.CompressString("abc", 2), tostring((pcall(C_EncodingUtil.CompressString, nil))) end, FOREVER), "returned [nil, true]")
    T.eq(ok(9, function()
        local E, M = C_EncodingUtil, Enum.CompressionMethod
        local src = string.rep("hello world ", 50)
        local g = E.CompressString(src, M.Gzip)
        local crc = E.CompressString("123456789", M.Gzip)
        local bad, err = pcall(E.CompressString, nil)
        return M.Gzip, g:byte(1) .. "," .. g:byte(2), #g < #src, E.DecompressString(g, M.Gzip) == src, crc:byte(-8) .. "," .. crc:byte(-5), tostring(bad), err
    end, FOREVER), "returned [2, 31,139, true, true, 38,203, false, bad argument #1 to '?' (Usage: local output = C_EncodingUtil.CompressString(source [, method, level]))]")
end)

-- #371
test("level 8: Blizzard's Lua helpers work through the client", function()
    T.eq(ok(8, function()
        local reg = CreateFromMixins(CallbackRegistryMixin)
        reg:OnLoad(); reg:GenerateCallbackEvents({ "Ping" })
        local got
        reg:RegisterCallback("Ping", function(_, v) got = v end, {})
        reg:TriggerEvent("Ping", 5)
        local pool = CreateFramePool("Frame")
        local fr = pool:Acquire()
        local v = CreateVector2D(3, 4)
        local font = CreateFont("CTL8Font")
        return got, pool:GetNumActive(), type(fr), v:GetLength(), CTL8Font == font, #GetKeysArray({ a = 1, b = 2 })
    end, FOREVER), "returned [5, 1, table, 5, true, 2]")
end)

-- #374
test("level 8: an addon's XML frames, templates, inline handlers and Script load in order", function()
    local d = ok(8, function()
        local f = L8XmlFrame
        f.scripts.OnEvent(f, "BAG_UPDATE")
        return f.kind, f.size, f.loadedBy, L8XmlLoads, f:Hello(), f.Title ~= nil, #f.Regions, L8XmlFrameClose == f.Close, L8XmlLastEvent,
            L8XmlInlineScript
    end, FX .. "L8Xml/L8Xml_Vanilla.toc")
    T.eq(d, "returned [from template, 7, mixin, 1, hello from L8XmlFrame, true, 1, true, BAG_UPDATE, true]")
end)

test("level 8: XML frames get events, a frame's own OnLoad replaces its template's, and inline handlers read as Lua 5.1", function()
    local d, r = ok(8, function(ctx)
        ctx.fire("PLAYER_TARGET_CHANGED")
        return L8XmlEventSeen, L8XmlOwnLoad, L8XmlLoads, rawget(L8XmlOwn, "loadedBy"), L8XmlPath
    end, FX .. "L8Xml/L8Xml_Vanilla.toc")
    T.eq(d, "returned [PLAYER_TARGET_CHANGED, own, 1, nil, InterfaceIcons]", "the template's OnLoad ran for L8XmlFrame only")
    local broken, escape
    for _, w in ipairs(r.warnings) do
        if w:find("OnLoad handler does not compile", 1, true) then broken = true end
        if w:find("Lua 5.1 reads", 1, true) then escape = true end
    end
    T.ok(broken and escape, table.concat(r.warnings, " | "))
end)

test("level 8: a Blizzard template gives its children and mixin values", function()
    T.eq(ok(8, function()
        local s = L8XmlSearch
        local bar = CreateFrame("EventFrame", nil, UIParent, "MinimalScrollBar")
        return s.Instructions ~= nil, type(bar.Event), bar.Event and bar.Event.OnScroll
    end, FX .. "L8Xml/L8Xml_Camelot.toc"), "returned [true, table, OnScroll]")
end)

-- #369
test("level 8: the census's measured answers, CVar defaults, fonts and quality colours win over the chosen ones", function()
    local restore = H.snapshot()
    T.finally(restore)
    local surf = H.clientSurface("forever")
    surf.returns = { GetPhysicalScreenSize = { n = 2, v = { ["1"] = 2560, ["2"] = 1440 } }, IsMacClient = { n = 1, v = { ["1"] = true } },
        GetNumGroupMembers = { n = 2, v = { ["2"] = 5 } } }
    surf.cvars = { minimapZoom = "2" }
    surf.fonts = { GameFontNormal = { "Fonts\\ARIALN.TTF", 14, "" } }
    surf.qualityColors = { ["3"] = { 0.1, 0.2, 0.3, "ff112233" } }
    H.stubClient({ client = surf, widgets = true, gameData = true, level8 = true })
    local w, h = GetPhysicalScreenSize()
    T.eq(w, 2560); T.eq(h, 1440); T.eq(IsMacClient(), true)
    T.eq(select("#", GetNumGroupMembers()), 2, "a measured nil is kept"); T.eq(select(2, GetNumGroupMembers()), 5)
    T.eq(GetCVar("minimapZoom"), "2")
    T.eq((GameFontNormal:GetFont()), "Fonts\\ARIALN.TTF")
    T.eq(select(4, C_Item.GetItemQualityColor(3)), "ff112233")
    T.eq(select(4, C_Item.GetItemQualityColor(4)), "ffa335ee", "a quality the census lacks keeps the built-in colour")
end)

-- #373
test("level 8: an addon's recordings folder adds harvested maps and spells to the bundled ones", function()
    local d = ok(8, function()
        local kids = {}
        for _, c in ipairs(C_Map.GetMapChildrenInfo(1415)) do kids[c.mapID] = true end
        return C_Map.GetMapInfo(99999).name, kids[99999] == true, C_Map.GetMapInfo(1453).name, C_Spell.GetSpellName(9999999), C_Spell.GetSpellName(133)
    end, FOREVER, { recordings = "tests/fixtures/Level8/recordings" })
    T.eq(d, "returned [CT Test Map, true, Stormwind City, CT Test Spell, Fireball]")
end)

test("level 8: the bundled harvest answers maps and spells on both clients", function()
    T.eq(ok(8, function() return C_Map.GetMapInfo(1453).name, C_Spell.GetSpellName(133), C_Spell.GetSpellName(999999999) end, FOREVER),
        "returned [Stormwind City, Fireball, nil]")
    T.eq(ok(8, function() return C_Map.GetMapInfo(C_Map.GetBestMapForUnit("player")).name, (GetSpellInfo(133)) end), "returned [Stormwind City, Fireball]")
end)

test("level 8: without harvested data the built-in map tree answers and a spell answers nothing", function()
    local d = dofile("tests/fake_defaults.lua")({ st = {}, client = "era" })
    T.eq(d["C_Map.GetMapInfo"](1453).name, "Stormwind City")
    T.eq(d["C_Spell.GetSpellName"](133), nil)
end)

-- Review (fix/review-defs): what level 9 added to the pool collection, the ScrollBox mixins, ScrollUtil and the Settings category stays
-- out of level 8, which answers as on main.
test("level 8 keeps main's answers: no pool collection extras, ScrollBox mixin answers or ScrollUtil behavior", function()
    local function f()
        local c = CreateFramePoolCollection()
        -- Both endpoints implement the callbacks required by SharedXML.
        local function control()
            local t = CreateFromMixins(CallbackRegistryMixin)
            t:OnLoad()
            t:SetUndefinedEventsAllowed(true)
            function t:CanInterpolateScroll() return true end
            return t
        end
        local box, bar = control(), control()
        function box:Init(view) self.view = view end
        function box:GetVisibleExtentPercentage() return .5 end
        function box:CalculatePanExtentPercentage() return .1 end
        function bar:Init(visible, pan) self.visible, self.pan = visible, pan end
        function box:GetView() return self.view end
        ScrollUtil.InitScrollBoxWithScrollBar(box, bar, { tag = "view", IsVirtualized = function() return true end })
        local behavior = ScrollUtil.AddSelectionBehavior(box)
        return type(c.CreatePool), type(c.HasPool), type(c.ReleaseAllByTemplate), type(c.EnumerateActiveByTemplate),
            tostring(box.view and box.view.tag), type(behavior), tostring(ScrollBoxListMixin.IsVirtualized and ScrollBoxListMixin.IsVirtualized(box))
    end
    T.eq(ok(8, f, FOREVER), "returned [nil, nil, nil, nil, nil, nil, nil]")
    -- Pools.lua exposes HasPool on the private collection only. The
    -- packaged compatibility surface keeps its existing public helper.
    local hasPool = H.uiSourceDir("forever") and "nil" or "function"
    T.eq(ok(9, f, FOREVER), "returned [function, "..hasPool..", function, function, view, table, true]")
end)

test("level 8 keeps main's answers: a settings category has no SettingsCategoryMixin methods", function()
    local function f()
        local c = Settings.RegisterCanvasLayoutCategory(CreateFrame("Frame"), "Spoken")
        return type(c.GetID), type(c.SetExpanded), type(c.HasSubcategories), type(c.GetOrder), type(c.CreateSubcategory)
    end
    T.eq(ok(8, f, FOREVER), "returned [function, nil, nil, nil, nil]")
    T.eq(ok(9, f, FOREVER), "returned [function, function, function, function, function]")
end)

test("level 8 keeps main's answers: SetAttributeNoHandler stores nothing below level 9", function()
    local function f()
        local fr = CreateFrame("Frame", "CT8NoHandler", UIParent)
        fr:SetAttributeNoHandler("probe", 42)
        return tostring(fr:GetAttribute("probe"))
    end
    T.eq(ok(8, f, FOREVER), "returned [nil]")
    T.eq(ok(9, f, FOREVER), "returned [42]")
end)

test("level 8 keeps main's answers: table.count, math.sign, math.normalize and math.wrap stay the stub below level 9", function()
    local function f() return tostring(table.count and table.count({ 1, 2, 3 })), tostring(math.sign and math.sign(-4)), tostring(math.wrap and math.wrap(7, 0, 5)) end
    T.eq(ok(8, f, FOREVER), "returned [nil, nil, nil]")
    T.eq(ok(9, f, FOREVER), "returned [3, -1, 2]")
end)

test("level 8 keeps main's warnings: no error-handler or unknown-template warning below level 9", function()
    local function f()
        CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplateXYZ")
        pcall(geterrorhandler(), "boom")
    end
    local r8 = at(8, f, FOREVER)
    local r9 = at(9, f, FOREVER)
    local function has(r, text) for _, w in ipairs(r.warnings or {}) do if w:find(text, 1, true) then return true end end return false end
    T.eq(has(r8, "error handler") or has(r8, "CTNoSuchTemplateXYZ"), false)
    T.eq(has(r9, "error handler"), true)
    T.eq(has(r9, "CTNoSuchTemplateXYZ"), true)
end)

finish()
