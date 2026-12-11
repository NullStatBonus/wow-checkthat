-- Offline level 9: Blizzard UI Lua read from a local source, and the widget state model (a setter keeps its state).
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok

-- === feat/l9-uisource (#157): Blizzard's own UI Lua from a local source, for names the census only stubs ===
local UIS = "tests/fixtures/UISource"
local uisRestore
local function uisClient(client, source)
    if uisRestore then uisRestore() end -- a client leaves its globals behind: each starts from the state before the first
    uisRestore = H.snapshot()
    T.finally(function() if uisRestore then uisRestore(); uisRestore = nil end end)
    local surface = assert(H.clientSurface(client, "."))
    return H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = true, uiSource = source })
end

test("feat/l9-uisource: the TOC reader takes a client's game types, drops [Family] paths and keeps order", function()
    local U = dofile("tests/fake_uisource.lua")
    local toc = io.open(UIS .. "/Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"):read("*a")
    local era, forever = U.tocFiles(toc, U.GAME_TYPES.era), U.tocFiles(toc, U.GAME_TYPES.forever)
    T.same(era, { "Util.lua", "Frames.lua", "Engine.lua", "Alias.lua", "Broken.lua", "Retry.lua", "Helper.lua", "Classic.lua" })
    T.same(forever, { "Util.lua", "Frames.lua", "Engine.lua", "Alias.lua", "Broken.lua", "Retry.lua", "Helper.lua", "Mainline.lua" })
end)

test("feat/l9-uisource: the index names the file that defines each top-level function, mixin and utility table", function()
    local U = dofile("tests/fake_uisource.lua")
    local index = U.index(UIS .. "/Interface/AddOns", "era")
    T.same(index.byName.Square, { "Blizzard_SharedXMLBase/Util.lua" })
    T.same(index.byName.AuraUtil, { "Blizzard_SharedXMLBase/Util.lua" }) -- AuraUtil = {} and AuraUtil.member
    T.same(index.byName.ApproximatelyEqual, { "Blizzard_SharedXML/Scroll/Widget.lua" })
    T.eq(index.byName.Sign[1], "Blizzard_SharedXMLBase/Classic.lua")
    T.eq(index.byName.RoundToSignificantDigits, nil, "a forever-only file is not in the era index")
end)

test("feat/l9-uisource: no source configured, the hand ports and census stubs stay", function()
    uisClient("era", nil)
    T.eq(Square(), nil, "still the census stub")
    T.ok(CopyValuesAsKeys({ 7 }) ~= "fixture-copy", "the hand port")
end)

test("feat/l9-uisource: a folder without Blizzard UI files installs nothing and says so", function()
    local st = uisClient("era", UIS .. "/nowhere")
    T.eq(Square(), nil)
    T.ok(st.uiSource.error, "the report names the problem")
end)

test("feat/l9-uisource: a stub and a hand port give way to the real definition; a table keeps its identity", function()
    local before = rawget(_G, "AuraUtil")
    local st = uisClient("era", UIS)
    T.eq(Square(), "fixture-square", "census stub")
    T.eq(CopyValuesAsKeys(), "fixture-copy", "hand port")
    T.eq(st.installedFrom.Square, "blizzard-ui")
    T.eq(st.installedFrom.CopyValuesAsKeys, "blizzard-ui")
    T.eq(st.generated.Square, nil, "no longer a stub")
    T.ok(AuraUtil ~= nil and AuraUtil.ForEachAura() == "fixture-aura", "the census table's member")
    T.eq(st.installedFrom["AuraUtil.ForEachAura"], "blizzard-ui")
    T.eq(AuraUtil.NotInTheCensus(), "fixture-extra", "a member the census lacks is added: a mixin gathers its methods from the mixins it builds on")
    T.ok(st.installedFrom["AuraUtil.FindAura"] ~= "blizzard-ui", "a member that aliases a stub is no definition: the hand port stays")
    T.eq(FixtureOnlyName, nil, "a name the census lacks stays out")
    T.eq(st.generated["AuraUtil.ForEachAura"], nil)
end)

test("feat/l9-uisource: a read-only addon stays out; a frame-making, failing or aliasing file installs nothing; a later helper is found", function()
    local st = uisClient("era", UIS)
    T.eq(ApproximatelyEqual(), "fixture-widget", "a widget file (Scroll) installs too")
    T.eq(GetValueOrCallFunction(), nil, "an addon the list only reads (Blizzard_StaticPopup) never installs")
    T.eq(ClampMod(), "fixture-sharedxml", "another Blizzard_SharedXML file installs")
    T.eq(NegateIf(), "fixture-frame-file", "a file that makes a frame while loading is read: the frame is the fake client's own")
    T.eq(CalculateDistance(), nil, "an error undoes the file's definitions")
    T.eq(select(1, ClampDegrees()), nil, "an alias of a stub is no definition")
    T.eq(st.installedFrom.ClampDegrees, nil)
    T.eq(CalculateDistanceSq(), "fixture-retry", "Retry.lua ran again after Helper.lua")
    local skipped = st.uiSource.skipped
    T.eq(skipped["Blizzard_SharedXMLBase/Frames.lua"], nil)
    T.ok(skipped["Blizzard_SharedXMLBase/Broken.lua"]:find("fixture failure", 1, true))
    T.eq(skipped["Blizzard_SharedXMLBase/Retry.lua"], nil)
end)

test("feat/l9-uisource: the client picks the TOC game types", function()
    uisClient("forever", UIS)
    T.eq(RoundToSignificantDigits and RoundToSignificantDigits(), "fixture-mainline")
    T.eq(Sign and Sign(), nil, "the classic-only file stays out of Forever")
    uisClient("era", UIS)
    T.eq(Sign(), "fixture-classic")
end)

test("feat/l9-uisource: the real function reads the fake client through the sandbox", function()
    uisClient("era", UIS)
    T.eq(FixtureCallsGlobals, nil, "not a census name, so not installed")
end)

test("feat/l9-uisource: the source is level 9 only", function()
    if uisRestore then uisRestore() end
    uisRestore = H.snapshot()
    T.finally(function() if uisRestore then uisRestore(); uisRestore = nil end end)
    local surface = assert(H.clientSurface("era", "."))
    H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, uiSource = UIS })
    T.eq(Square(), nil, "level 8 ignores the source")
end)

test("feat/l9-uisource: the runner uses opts.uiSource, false turns it off, and the environment is the default", function()
    local restore = H.snapshot()
    T.finally(restore)
    local function run(opts)
        opts.hooks = { t = function() return Square() end }
        local r = Runner.run({ toc = ERA, level = 9, steps = { { hook = "t" } } }, opts)
        local s = r.steps[#r.steps]
        T.ok(s and s.ok, tostring(s and s.detail))
        return s.detail
    end
    T.eq(run({ uiSource = UIS }), "returned [fixture-square]")
    T.eq(run({ uiSource = false }), "returned []")
    T.eq(H.uiSourceDir("era", false), nil)
    T.eq(H.uiSourceDir("era", "x"), "x")
    if not (os.getenv("CT_UI_SOURCE_ERA") or os.getenv("CT_UI_SOURCE_FOREVER")) then T.eq(H.uiSourceDir("era"), nil, "unset: no source") end
end)
test("Enum meta values are the smallest and largest member value, as measured (gap H12)", function()
    uisClient("era", UIS)
    local _, _, _, _, _, _, _, range = CalculateAngleBetween()
    T.same(range, { 1, 190, 139, 0, 127, 46 }, "Era: GameRule 1 to 190 in 139 members, Damageclass 0 to 127 in 46")
end)

test("feat/l9-uisource: load-time engine answers: CreateSecureDelegate, an inert answer, a number for a missing Enum member", function()
    local st = uisClient("era", UIS)
    local wrapped, early, member, later, secret, count, pad = CalculateAngleBetween()
    T.eq(secret, false, "issecretvalue is false while loading")
    T.eq(count, 2, "Enum.XMeta.NumValues counts the members of Enum.X the file read")
    T.eq(pad, nil, "no gamepad state")
    T.eq(wrapped, "wrapped")
    T.eq(early, "table", "a census stub answered an inert value while the file loaded")
    T.eq(member, "number")
    T.eq(later, 0, "at run time GetHaste answers as the fake client does (its typed default), not inert")
    T.eq(CreateSecureDelegate, nil, "the engine function is for the sandbox, not the fake client")
    T.eq(AuraUtil.fixtureState.count, 1, "an object's state reaches the census table")
    T.eq(st.installedFrom.CalculateAngleBetween, "blizzard-ui")
end)
test("feat/l9-uisource: an intrinsic frame type of the source's XML runs its mixin's OnLoad on a frame of that type", function()
    uisClient("era", UIS)
    local f = CreateFrame("EventFrame", nil, UIParent)
    T.eq(rawget(f, "fixtureReady"), true, "OnLoad_Intrinsic ran")
end)

test("feat/l9-uisource: a child's OnLoad runs before its parent's at level 9, in document order at level 8", function()
    local function order(level9)
        local surface = assert(H.clientSurface("era", "."))
        if uisRestore then uisRestore() end
        uisRestore = H.snapshot()
        T.finally(function() if uisRestore then uisRestore(); uisRestore = nil end end)
        local st = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = level9 })
        local seen = {}
        _G.FxKidLoad = function() seen[#seen + 1] = "kid" end
        _G.FxParentLoad = function() seen[#seen + 1] = "parent" end
        -- the OnLoad comes from an inherited template, as ScrollBarBaseTemplate's does, so it is queued before the derived template's children
        st.frames.addonTemplates.FxBase = { name = "FxBase", scripts = { { handler = "OnLoad", func = "FxParentLoad" } } }
        st.frames.addonTemplates.FxParent = { name = "FxParent", inherits = "FxBase",
            children = { { type = "Frame", parentKey = "Kid", scripts = { { handler = "OnLoad", func = "FxKidLoad" } } } } }
        CreateFrame("Frame", nil, UIParent, "FxParent")
        return table.concat(seen, ",")
    end
    T.eq(order(true), "kid,parent")
    T.eq(order(false), "parent,kid")
end)
test("feat/l9-uisource: C math and table helpers Blizzard's MathUtil aliases, Font:SetIndentedWordWrap, and a template found without regard to case", function()
    if uisRestore then uisRestore() end
    uisRestore = H.snapshot()
    T.finally(function() if uisRestore then uisRestore(); uisRestore = nil end end)
    H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true, level8 = true, level9 = true })
    T.eq(math.wrap(370, 0, 360), 10)
    T.eq(math.sign(-3), -1)
    T.eq(math.normalize(5, 0, 10), 0.5)
    T.eq(table.count({ a = 1, b = 2 }), 2)
    local font = CreateFont("FxFont")
    font:SetIndentedWordWrap(true)
    T.eq(font:GetIndentedWordWrap(), true)
    local f = CreateFrame("Frame", nil, UIParent, "wowtrimscrollbar")
    T.ok(f.Track ~= nil, "wowtrimscrollbar is WowTrimScrollBar")
end)
test("feat/l9-uisource: a census frame whose callback tables were never set up gets them on first use", function()
    uisClient("era", UIS)
    local object = {} -- a frame the fake client made without its XML OnLoad
    T.eq(CallbackRegistryMixin.RegisterCallback(object), true, "OnLoad ran first")
    T.ok(object.callbackTables ~= nil)
end)
-- === end of feat/l9-uisource ===
-- === feat/l9-widgetstate: a setter keeps its state and the getter of its slot answers it (tests/fake_widgetstate.lua) ===
test("level 9 widget state: a setter's value is read back by its getter, level 8 answers the typed default", function()
    local function f()
        local b = CreateFrame("Button", nil, UIParent)
        local before = { b:IsMovable(), b:IsEnabled(), b:IsMouseEnabled(), b:GetFrameStrata() }
        b:SetMovable(true); b:EnableMouse(false); b:Disable(); b:SetFrameStrata("DIALOG"); b:SetClampedToScreen(true)
        b:EnableKeyboard(true); b:SetFrameLevel(7); b:SetToplevel(true)
        local mid = { b:IsMovable(), b:IsEnabled(), b:IsMouseEnabled(), b:GetFrameStrata(), b:IsClampedToScreen(), b:IsKeyboardEnabled(), b:GetFrameLevel() }
        b:Enable(); b:SetEnabled(false)
        local late = b:IsEnabled()
        b:SetEnabled(true)
        return table.concat({ tostring(before[1]), tostring(before[2]), tostring(before[3]), tostring(before[4]) }, ",") .. "|"
            .. table.concat({ tostring(mid[1]), tostring(mid[2]), tostring(mid[3]), tostring(mid[4]), tostring(mid[5]), tostring(mid[6]), tostring(mid[7]) }, ",")
            .. "|" .. tostring(late) .. "," .. tostring(b:IsEnabled())
    end
    T.eq(ok(9, f, FOREVER), "returned [false,true,true,MEDIUM|true,false,false,DIALOG,true,true,7|false,true]")
    -- level 8 keeps the typed defaults: nothing was kept
    T.eq(ok(8, f, FOREVER), "returned [false,false,false,nil|false,false,false,nil,false,false,0|false,false]")
end)

test("level 9 widget state: font string, texture and bar getters answer what was set, and a new object its default", function()
    T.eq(ok(9, function()
        local fs = UIParent:CreateFontString()
        local a = { fs:GetJustifyH(), fs:GetJustifyV(), select("#", fs:GetShadowOffset()) }
        fs:SetJustifyH("LEFT"); fs:SetJustifyV("TOP"); fs:SetShadowOffset(1, -1); fs:SetSpacing(3); fs:SetWordWrap(false)
        local eb = CreateFrame("EditBox", nil, UIParent); eb:SetTextInsets(1, 2, 3, 4)
        local x, y = fs:GetShadowOffset()
        local t = UIParent:CreateTexture()
        local r1, g1, b1, a1 = t:GetVertexColor()
        t:SetVertexColor(0.5, 0.25, 0.125); t:SetBlendMode("ADD"); t:SetDrawLayer("OVERLAY", 3); t:SetDesaturated(true)
        local r2, g2, b2, a2 = t:GetVertexColor()
        local layer, sub = t:GetDrawLayer()
        local s = CreateFrame("StatusBar", nil, UIParent)
        s:SetOrientation("VERTICAL"); s:SetStatusBarColor(1, 0, 0)
        return table.concat({ a[1], a[2], a[3], fs:GetJustifyH(), fs:GetJustifyV(), x, y, fs:GetSpacing(), tostring(fs:CanWordWrap()), table.concat({ eb:GetTextInsets() }, "-"),
            r1, g1, b1, a1, r2, g2, b2, a2, t:GetBlendMode(), layer, sub, tostring(t:IsDesaturated()), s:GetOrientation(), s:GetStatusBarColor() }, ",")
    end, FOREVER), "returned [CENTER,MIDDLE,2,LEFT,TOP,1,-1,3,false,1-2-3-4,1,1,1,1,0.5,0.25,0.125,1,ADD,OVERLAY,3,true,VERTICAL,1,0,0,1]")
end)

test("level 9 widget state: anchors are kept, replaced by point name, cleared, and give the frame's rectangle", function()
    local function f()
        local p = CreateFrame("Frame", nil, UIParent)
        local lonely = { p:GetLeft(), p:GetNumPoints(), select("#", p:GetPoint()) }
        p:SetSize(100, 50); p:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 20)
        local c = CreateFrame("Frame", nil, p)
        c:SetSize(20, 10); c:SetPoint("CENTER")
        local cx, cy = c:GetCenter()
        local pt, rel, relPt, x, y = p:GetPoint()
        local out = { p:GetLeft(), p:GetBottom(), p:GetRight(), p:GetTop(), cx, cy, pt, tostring(rel == UIParent), relPt, x, y, p:GetNumPoints() }
        p:SetPoint("BOTTOMLEFT", 5, 6)
        local x2, y2 = select(4, p:GetPoint(1))
        p:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -5, -5)
        local n = p:GetNumPoints()
        local w, h = select(3, p:GetRect())
        p:ClearAllPoints()
        local all = CreateFrame("Frame", nil, p); all:SetAllPoints()
        local ap = all:GetPoint(2)
        return table.concat({ tostring(lonely[1]), lonely[2], lonely[3], table.concat(out, ","), x2, y2, n, w > 0 and "wide" or "flat", p:GetNumPoints(),
            tostring(p:GetLeft()), tostring(ap), all:GetNumPoints(), all:GetLeft() == nil and "nil" or "set" }, ";")
    end
    T.eq(ok(9, f, FOREVER), "returned [nil;0;0;10,20,110,70,60,45,BOTTOMLEFT,true,BOTTOMLEFT,10,20,1;5;6;2;wide;0;nil;BOTTOMRIGHT;2;nil]")
    -- level 8 keeps the measured constant GetPoint
    T.eq(ok(8, function() local p = CreateFrame("Frame"); p:SetPoint("TOP"); return p:GetNumPoints(), (p:GetPoint()) end, FOREVER), "returned [0, CENTER]")
end)

test("level 9 widget state: text sizes follow the text and the font, a fixed width wraps and truncates", function()
    T.eq(ok(9, function()
        local fs = UIParent:CreateFontString()
        local empty = { fs:GetStringWidth(), fs:GetStringHeight(), 0, fs:GetNumLines() }
        fs:SetFont("Fonts\\FRIZQT__.TTF", 10, ""); fs:SetText("abcd|cff00ff00efgh|r")
        local eb = CreateFrame("EditBox"); eb:SetText("abcd|cff00ff00efgh|r")
        local one = { fs:GetStringWidth(), fs:GetStringHeight(), eb:GetNumLetters(), fs:GetNumLines() }
        fs:SetFormattedText("%d lines\nof %s", 2, "text")
        local two = { fs:GetStringWidth(), fs:GetStringHeight(), fs:GetNumLines(), fs:GetText() }
        fs:SetWidth(20); fs:SetWordWrap(false)
        local cut = { fs:IsTruncated(), fs:GetStringWidth() > 20, fs:GetUnboundedStringWidth() > 20 }
        fs:SetWordWrap(true)
        local wrapped = { fs:IsTruncated(), fs:GetStringWidth(), fs:GetNumLines() }
        return table.concat({ table.concat(empty, ","), table.concat(one, ","), table.concat(two, ","), tostring(cut[1]), tostring(cut[2]), tostring(cut[3]),
            tostring(wrapped[1]), wrapped[2], wrapped[3] }, ";")
    end, FOREVER), "returned [0,0,0,0;40,10,8,1;35,20,2,2 lines" .. "\n" .. "of text;true;true;true;false;20;4]")
    T.eq(ok(8, function() local fs = UIParent:CreateFontString(); fs:SetText("abcd"); return fs:GetStringWidth() end, FOREVER), "returned [80]")
end)

test("level 9 widget state: edit box focus moves between boxes and runs the focus scripts; Insert and numbers use the text", function()
    T.eq(ok(9, function()
        local log = {}
        local a, b = CreateFrame("EditBox", nil, UIParent), CreateFrame("EditBox", nil, UIParent)
        a:SetScript("OnEditFocusGained", function() log[#log + 1] = "a+" end); a:SetScript("OnEditFocusLost", function() log[#log + 1] = "a-" end)
        b:SetScript("OnEditFocusGained", function() log[#log + 1] = "b+" end)
        local none = a:HasFocus()
        a:SetFocus(); a:SetFocus(); local first = { a:HasFocus(), b:HasFocus() } -- a second call keeps focus and runs no script
        b:SetFocus(); local second = { a:HasFocus(), b:HasFocus() }
        b:ClearFocus()
        a:SetText("12"); a:Insert("5")
        local n = a:GetNumber()
        a:SetNumber(7)
        return table.concat({ tostring(none), tostring(first[1]), tostring(first[2]), tostring(second[1]), tostring(second[2]), tostring(b:HasFocus()),
            table.concat(log, "/"), a:GetText(), n, a:GetNumber() }, ",")
    end, FOREVER), "returned [false,true,false,false,true,false,a+/a-/b+,7,125,7]")
end)

test("level 9 widget state: texture coordinates, atlas, masks and the button textures are kept", function()
    T.eq(ok(9, function()
        local t = UIParent:CreateTexture()
        local d = { t:GetTexCoord() }
        t:SetTexCoord(0.1, 0.9, 0.2, 0.8)
        local c = { t:GetTexCoord() }
        t:SetTexCoord(0, 1, 1, 0, 0, 0, 1, 1)
        local e = { t:GetTexCoord() }
        t:SetAtlas("bag-border")
        local m1, m2 = UIParent:CreateMaskTexture(), UIParent:CreateMaskTexture()
        t:AddMaskTexture(m1); t:AddMaskTexture(m2); t:AddMaskTexture(m1); t:RemoveMaskTexture(m1)
        local b = CreateFrame("Button", nil, UIParent)
        b:SetNormalTexture("Interface\\Icons\\X"); b:SetHighlightTexture("Interface\\Icons\\Y", "ADD")
        local nt, ht = b:GetNormalTexture(), b:GetHighlightTexture()
        local again = b:GetNormalTexture() == nt
        b:ClearNormalTexture()
        return table.concat({ table.concat(d, ""), table.concat(c, ","), table.concat(e, ""), t:GetAtlas(), t:GetNumMaskTextures(), tostring(t:GetMaskTexture(1) == m2),
            tostring(nt:GetTexture()), ht:GetBlendMode(), tostring(again), tostring(b:GetNormalTexture() ~= nt) }, ";")
    end, FOREVER), "returned [00011011;0.1,0.2,0.1,0.8,0.9,0.2,0.9,0.8;01100011;bag-border;1;true;Interface\\Icons\\X;ADD;true;true]")
end)

test("level 9 widget state: events, dragging, animations and ranges answer what was done", function()
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        local none = f:IsEventRegistered("PLAYER_LOGIN")
        f:RegisterEvent("PLAYER_LOGIN"); f:RegisterEvent("BAG_UPDATE")
        local on = f:IsEventRegistered("PLAYER_LOGIN")
        f:UnregisterEvent("PLAYER_LOGIN")
        local mid = { f:IsEventRegistered("PLAYER_LOGIN"), f:IsEventRegistered("BAG_UPDATE") }
        f:UnregisterAllEvents()
        local d0 = f:IsDragging(); f:StartMoving(); local d1 = f:IsDragging(); f:StopMovingOrSizing(); local d2 = f:IsDragging()
        local g = f:CreateAnimationGroup()
        local a1, a2 = g:CreateAnimation("Alpha"), g:CreateAnimation("Translation")
        a1:SetDuration(0.5); a1:SetOrder(1); a1:SetStartDelay(2)
        local sf = CreateFrame("ScrollFrame", nil, UIParent); local ch = CreateFrame("Frame", nil, sf)
        sf:SetSize(100, 100); ch:SetSize(100, 340); sf:SetScrollChild(ch); sf:SetVerticalScroll(50)
        return table.concat({ tostring(none), tostring(on), tostring(mid[1]), tostring(mid[2]), tostring(f:IsEventRegistered("BAG_UPDATE")),
            tostring(d0), tostring(d1), tostring(d2), select("#", g:GetAnimations()), a1:GetDuration(), a2:GetDuration(),
            sf:GetVerticalScrollRange(), sf:GetHorizontalScrollRange(), sf:GetVerticalScroll(), tostring(f:IsMouseOver()), tostring(f:IsForbidden()) }, ",")
    end, FOREVER), "returned [false,true,false,true,false,false,true,false,2,0.5,0,240,0,50,false,false]")
end)

test("level 9 widget state: a stored value is the one the setter was given, nilable arguments and defaults included", function()
    T.eq(ok(9, function()
        local t = UIParent:CreateTexture()
        t:SetVertexColor(1, 0, 0)
        local _, _, _, a = t:GetVertexColor()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetHitRectInsets(1, 2, 3, 4)
        return a, select(4, f:GetHitRectInsets()), (select(2, f:GetResizeBounds()))
    end, FOREVER), "returned [1, 4, 0]")
end)

test("level 9 widget state: every widget method used by three addon families is modeled; level 8 keeps defaulting them", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local f = assert(io.open("tools/clients/usage.json")); local usage = jns.Json.Decode(f:read("*a")); f:close()
    local unmodeled = {}
    for _, client in ipairs({ "era", "forever" }) do
        local surface = assert(H.clientSurface(client, "."))
        -- each client build hides the runner's globals, so the globals come back after each
        local function classes(level9)
            local back = H.snapshot()
            local frames = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = level9, taint = true,
                clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } }).frames
            local out = {}
            for name, row in pairs(usage.usage[client].widgetMethods) do if row[1] >= 3 then out[name] = H.memberClass(frames, name) end end
            back()
            return out
        end
        local c9, c8 = classes(true), classes(false)
        local defaulted8 = 0
        for name, class in pairs(c9) do
            if class ~= "modeled" then unmodeled[#unmodeled + 1] = client .. ":" .. name end
            if c8[name] == "defaulted" then defaulted8 = defaulted8 + 1 end
        end
        T.ok(defaulted8 > 100, client .. " defaulted at level 8: " .. defaulted8)
    end
    table.sort(unmodeled)
    T.same(unmodeled, {})
end)

test("widget-returns.json keeps its level 8 keys and adds the state model by addition", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local f = assert(io.open("tools/clients/widget-returns.json")); local d = jns.Json.Decode(f:read("*a")); f:close()
    T.eq(d.format, 1)
    T.same(d.clients.forever.SetAlpha, {})
    T.same(d.clients.forever.GetAlpha, { { "SingleColorValue", false } })
    T.same(d.state.forever.SetAlpha, { "s", "Alpha" })
    T.same(d.state.forever.GetAlpha, { "g", "Alpha" })
    T.same(d.state.forever.EnableMouse, { "en", "MouseEnabled" })
    T.same({ d.state.forever.IsMouseEnabled[1], d.state.forever.IsMouseEnabled[2] }, { "g", "MouseEnabled" })
    T.same(d.state.forever.SetEnabled[3], { ["1"] = false }) -- a documented argument default rides along
    T.same(d.state.forever.Disable, { "dis", "Enabled" })
    T.same(d.state.forever.SetSize, { "s", "Size" })
    T.same(d.state.forever.DoesClipChildren, { "g", "ClipsChildren" })
    -- a pair needs matching shapes: SetTexCoord (4 values) and GetTexCoord (8) stay apart, and a lone setter keeps its own slot
    T.same(d.state.forever.SetTexCoord, { "s", "TexCoord!" })
    T.eq(d.state.forever.GetTexCoord, nil)
end)
-- === end of feat/l9-widgetstate ===

test("fix/final-regress: an intrinsic frame type of the source makes the frames its XML lists (ScrollingMessageFrame's FontStringContainer)", function()
uisClient("era", UIS)
local f = CreateFrame("FixtureBoxFrame", nil, UIParent)
local holder = rawget(f, "Holder")
T.ok(holder ~= nil, "the keyed child exists")
T.eq(holder:GetParent() == f, true)
end)

test("fake_uisource.sourceTemplates persists its cache across loadfile reloads and separates wanted sets", function()
    local prev = package.loaded["checkthat.uiSourceTemplates"]
    package.loaded["checkthat.uiSourceTemplates"] = nil
    T.finally(function() package.loaded["checkthat.uiSourceTemplates"] = prev end)
    local addonsDir = UIS .. "/Interface/AddOns"
    local u1 = assert(loadfile("tests/fake_uisource.lua"))()
    local scans = 0
    local origLuaFiles = u1.luaFiles
    u1.luaFiles = function(...) scans = scans + 1; return origLuaFiles(...) end
    local first = u1.sourceTemplates(addonsDir, "era", { FixtureBoxFrame = true })
    T.ok(scans > 0, "first call scans XML files")
    local afterFirst = scans
    local u2 = assert(loadfile("tests/fake_uisource.lua"))()
    u2.luaFiles = function(...) scans = scans + 1; return origLuaFiles(...) end
    local second = u2.sourceTemplates(addonsDir, "era", { FixtureBoxFrame = true })
    T.eq(scans, afterFirst)
    T.eq(second, first)
    local third = u2.sourceTemplates(addonsDir, "era", { OtherTemplate = true })
    T.ok(scans > afterFirst, "different wanted set scans separately")
    T.ok(third ~= first, "different wanted set gets its own cache entry")
end)

test("review: containsInert prevents Blizzard UI Lua from overwriting census tables like RAID_CLASS_COLORS with inert placeholders", function()
    local dir = W.tmpTree({
        ["Interface/AddOns/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "InertTest.lua\n",
        ["Interface/AddOns/Blizzard_SharedXMLBase/InertTest.lua"] = table.concat({
            -- Calling a census stub (Square) during UI source load returns the inert placeholder.
            "RAID_CLASS_COLORS = {",
            "    WARRIOR = { r = 0, g = 0, b = 0, colorStr = Square() },",
            "    MAGE = Square(),",
            "}",
        }, "\n") .. "\n",
    })
    uisClient("era", dir)
    T.ok(type(RAID_CLASS_COLORS.WARRIOR) == "table", "WARRIOR entry remains a table")
    T.ok(RAID_CLASS_COLORS.WARRIOR.r > 0.5, "WARRIOR keeps its census r value instead of being overwritten by table containing inert")
    T.ok(type(RAID_CLASS_COLORS.MAGE) == "table" and RAID_CLASS_COLORS.MAGE.b > 0.5, "MAGE keeps its census table instead of inert")
end)

test("#417: DropdownButton frames carry intrinsic='DropdownButton' and DropdownButton.lua is not skipped", function()
    local U = dofile("tests/fake_uisource.lua")
    T.eq(U.LATE_SKIP["Blizzard_Menu/DropdownButton.lua"], nil, "DropdownButton.lua is no longer skipped")
    uisClient("forever", UIS)
    local d = CreateFrame("DropdownButton", nil, UIParent)
    T.eq(d.intrinsic, "DropdownButton", "CreateFrame DropdownButton sets intrinsic")
end)

W.finish()
