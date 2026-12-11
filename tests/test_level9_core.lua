-- Offline level 9: typed defaults, the core fixes (#387-#390), census child keys, and the Blizzard tables (map canvas, curves, scroll views, menus, anchors, spells, tooltips) with the idle character.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local both = W.both

test("the runner knows level 9", function() T.eq(Runner.LEVEL, 9) end)

-- #385: typed defaults
test("level 9: a documented count answers 0, level 8 answers nothing", function()
    local function f() return C_Container.GetContainerNumSlots(1) end
    T.eq(ok(9, f), "returned [0]")
    T.eq(ok(8, f), "returned []")
end)

test("level 9: an idle character has a 20-slot backpack (measured, gap I1) and no skill lines (#396)", function()
    T.eq(ok(9, function() return C_Container.GetContainerNumSlots(0), GetNumSkillLines and GetNumSkillLines() end), "returned [20, 0]")
end)

test("level 9: a typed default is in the answered-nothing report, marked defaulted", function()
    -- (the backpack count is modeled now, feat/l9-charstate: it answers from the character state, so another typed default stands in)
    local _, r = ok(9, function() return GetTabardCreationCost() end, ERA)
    local found
    for _, e in ipairs(r.emptyCalls or {}) do if e.name == "GetTabardCreationCost" then found = e end end
    T.ok(found and found.defaulted, "defaulted entry")
end)

-- ScrollingMessageFrame's FontableFrameMixin methods (#393 follow-up)
test("level 9: a ScrollingMessageFrame keeps a font, level 8 has no SetFont", function()
    local function f()
        local m = CreateFrame("ScrollingMessageFrame")
        if not m.SetFont then return "none" end
        m:SetFont("Fonts\\ARIALN.TTF", 14, "")
        local _, size = m:GetFont()
        return size
    end
    T.eq(ok(9, f), "returned [14]")
    T.eq(ok(8, f), "returned [none]")
end)

-- ==== core fixes: #387 #388 #389 #390 ====

-- #387 (a crash fix: no gate)
test("IsVisible with a function as parent ends the walk and does not raise", function()
    local function f()
        local fr = CreateFrame("Frame")
        fr:SetParent(function() end)
        return fr:IsVisible()
    end
    T.eq(ok(9, f), "returned [true]")
    T.eq(ok(8, f), "returned [true]")
end)

-- #388: the game runs a timer made in a frame no earlier than the next frame (measured: CTProbe v14 measure.timers, Era 1.15.9 and Forever 1.60.1; gap W3)
test("level 9: H.clock keeps a timer made in a callback for the next frame", function()
    for _, l9 in ipairs({ true, false }) do
        local st = { level9 = l9, frames = {} }
        local keep = _G.C_Timer
        H.clock(st, { frameStep = H.FRAME_STEP })
        local log = {}
        C_Timer.After(0, function() log[#log + 1] = "a:" .. st.now; C_Timer.After(0, function() log[#log + 1] = "b:" .. st.now end) end)
        C_Timer.After(0, function() log[#log + 1] = "c" end)
        st.advance(0)
        local firstWait = table.concat(log, ",")
        st.advance(H.FRAME_STEP)
        _G.C_Timer = keep
        if l9 then
            T.eq(firstWait, "a:1,c", "level 9: b waits for the next frame")
            T.eq(table.concat(log, ","), "a:1,c,b:1")
        else
            T.eq(firstWait, "a:1,c,b:1", "level 8: b runs in the same frame")
        end
    end
end)

test("level 9: a timer that keeps making 0-second timers polls once a frame and the wait ends", function()
    local st = { level9 = true, frames = {} }
    local keep = _G.C_Timer
    H.clock(st, { frameStep = H.FRAME_STEP })
    local n = 0
    local function poll() n = n + 1; if n < 5 then C_Timer.After(0, poll) end end
    C_Timer.After(0, poll)
    local ran = st.advance(1)
    _G.C_Timer = keep
    T.eq(n, 5); T.eq(ran, 5)
end)

-- #389 (fixes: no gate; levels 8 and 9 alike)
test("string.format and format take positional arguments in the game's order", function()
    local function f()
        return string.format("%2$s of %1$d", 3, "x"), ("%1$s %1$s"):format("r"), format("%2$s%%%1$s", "a", "b"),
            string.format("%d-%s", 1, "p"), select("#", pcall(string.format, "%3$s", 1, 2))
    end
    T.eq(ok(9, f), "returned [x of 3, r r, b%a, 1-p, 2]")
    T.raises(function() H.gameFormat("%3$s", 1, 2) end, "bad argument #4 to '?' (string expected, got no value)")
end)
-- gap H6, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): an unknown event raises the text with the function name twice (once for RegisterUnitEvent),
-- UnregisterEvent raises for it too, a lower-case name registers, no name raises the usage text.
test("RegisterEvent, RegisterUnitEvent and UnregisterEvent raise the game's text for an unknown event", function()
    local f = function()
        local fr = CreateFrame("Frame")
        local function e(fn, ...) local ok, err = pcall(fn, fr, ...); return ok and "ok" or err end
        fr:RegisterEvent("player_login")
        return e(fr.RegisterEvent, "NOT_AN_EVENT"), e(fr.RegisterUnitEvent, "NOT_AN_EVENT", "player"), e(fr.UnregisterEvent, "NOT_AN_EVENT"),
            e(fr.RegisterEvent, nil), e(fr.RegisterEvent, 5), fr:IsEventRegistered("PLAYER_LOGIN"), fr:IsEventRegistered("player_login"), fr:IsEventRegistered("NOT_AN_EVENT")
    end
    T.eq(ok(9, f), "returned [Frame:RegisterEvent(): Frame:RegisterEvent(): Attempt to register unknown event \"NOT_AN_EVENT\", "
        .. "Frame:RegisterUnitEvent(): Attempt to register unknown event \"NOT_AN_EVENT\", "
        .. "Frame:UnregisterEvent(): Frame:UnregisterEvent(): Attempt to unregister unknown event \"NOT_AN_EVENT\", "
        .. "bad argument #2 to '?' (Usage: local registered = self:RegisterEvent(eventName)), "
        .. "Frame:RegisterEvent(): Frame:RegisterEvent(): Attempt to register unknown event \"5\", true, true, false]")
end)
-- gap M5: the game's bit library answers unsigned 32-bit numbers and has no bit.tohex (Era 1.15.9.71313 and Forever 1.60.1.71309).
test("the bit library answers unsigned numbers and has no tohex, as the game's does", function()
    local f = function() return bit.bnot(0), bit.lshift(1, 31), bit.bxor(-1, 1), bit.band(0xFFFFFFFF, 0x1F), bit.band(2 ^ 32 + 1, 3), tostring(bit.tohex) end
    T.eq(ok(9, f), "returned [4294967295, 2147483648, 4294967294, 31, 1, nil]")
end)
-- gap M6: string.format as CTProbe measured it (Era 1.15.9.71313, Forever 1.60.1.71309): %s is strict, a number spec reads 0 for a missing or
-- non-numeric argument, a numbered spec counts as a spec, "%0$s" is text, an unknown or unfinished spec raises.
test("string.format reads strings strictly and numbers leniently, as the game does", function()
    local function f()
        local function e(...) local ok, err = pcall(string.format, ...); return ok and "ok" or err end
        return string.format("%1$s %s", "a", "b"), string.format("%0$s", "a"), string.format("%d|%d", "x"), string.format("%5.1f", "2.55"),
            e("%s", nil), e("%s", true), e("%s", {}), e("%s %s", "a"), e("%2$s", "a"), e("%y", 1), e("%"), e("%*d", 5, 1), e("%d", 2 ^ 31), string.format("%s", 12)
    end
    T.eq(ok(9, f), "returned [a b, %0$s, 0|0,   2.5, bad argument #2 to '?' (string expected, got nil), bad argument #2 to '?' (string expected, got boolean), "
        .. "bad argument #2 to '?' (string expected, got table), bad argument #3 to '?' (string expected, got no value), "
        .. "bad argument #3 to '?' (string expected, got no value), invalid option in `format', invalid option in `format', invalid option in `format', "
        .. "integer overflow attempting to store 2147483648, 12]")
end)
test("level 8: string.format keeps the host's own rule, so a positional format raises as on main (review-core)", function()
    local function f()
        local ok1 = pcall(string.format, "%2$s of %1$d", 3, "x")
        local ok2 = pcall(format, "%1$s", "a")
        return ok1, ok2, string.format("%d-%s", 1, "p"), rawequal(string.format, format)
    end
    T.eq(ok(8, f), "returned [false, false, 1-p, true]")
    T.eq(ok(9, f), "returned [true, true, 1-p, true]")
end)

test("debugstack gives the game's Interface/AddOns/<Folder>/<file> path for the addon's file", function()
    local f = function() return L9StackLine, L9StackFormat end
    local d = ok(9, f, FX .. "L9Stack/L9Stack_Vanilla.toc")
    T.ok(d:find("[Interface/AddOns/L9Stack/Stack.lua]:1:", 1, true), d)
    T.ok(d:find("b a", 1, true), d)
end)

-- gap M9: the text CTProbe v14 measured (Era 1.15.9 and Forever 1.60.1): the main chunk reads "in main chunk", a function with no name
-- reads <file:line>, and a read of one line then none (debugstack(1, 1, 0)) ends in "..." with no newline after it.
test("debugstack reads in main chunk for the chunk and ends a cut text without a newline", function()
    local chunk = loadstring("local f = ...; local s = f(1, 5, 5); return s", "@/x/AddOns/L9Stack/chunk.lua")
    H.addonRoots["/x/AddOns/L9Stack"] = "L9Stack"
    T.finally(function() H.addonRoots["/x/AddOns/L9Stack"] = nil end)
    local text = chunk(H.debugstack)
    T.ok(text:find("[Interface/AddOns/L9Stack/chunk.lua]:1: in main chunk\n", 1, true), text)
    local one = (function() return H.debugstack(1, 1, 0) end)()
    T.ok(one:sub(-4) == "\n..." or one:sub(-3) == "...", one)
    T.ok(not one:find("%.%.%.\n"), one)
end)
test("level 8: debugstack keeps the traceback text of main, with no [Interface/AddOns/...] line (review-core)", function()
    local f = function() return debugstack(1, 6, 0) end
    local d9, d8 = ok(9, f), ok(8, f)
    T.ok(d9:find("%[[^%]]*%]:%d+: in function"), d9)
    T.ok(d8:find("in function", 1, true), d8)
    T.ok(not d8:find("[Interface/AddOns", 1, true) and not d8:find("%[[^%]]*%]:%d+: in function"), d8)
end)

test("debugstack cuts to count1 first lines, a ... line, and count2 last lines", function()
    local function deep(n) if n == 0 then return H.debugstack(1, 2, 1) end return (deep(n - 1)) end
    local lines = {}
    for l in deep(6):gmatch("[^\n]+") do lines[#lines + 1] = l end
    T.eq(#lines, 4); T.eq(lines[3], "...")
end)

-- #390
test("level 9: a virtual Font in addon XML is a named font object that inherits, level 8 makes none", function()
    local f = function() return type(L9BaseFont), type(L9ChildFont), L9BaseFont ~= nil and L9BaseFont.GetFont ~= nil end
    T.eq(ok(9, f, FX .. "L9Font/L9Font_Vanilla.toc"), "returned [table, table, true]")
    T.eq(ok(8, f, FX .. "L9Font/L9Font_Vanilla.toc"), "returned [nil, nil, false]")
end)

-- gap W5: measured (CTProbe v14 measure.chatFrame, Era 1.15.9 and Forever 1.60.1): ChatFrame1 is a plain Frame with AddMessage, SetFont and SetFontObject.
test("level 9: ChatFrame1 is a Frame with AddMessage, SetFont and SetFontObject on both clients", function()
    local f = function() return ChatFrame1:GetObjectType(), type(ChatFrame1.AddMessage), type(ChatFrame1.SetFont), type(ChatFrame1.SetFontObject) end
    T.eq(ok(9, f, ERA), "returned [Frame, function, function, function]")
    T.eq(ok(9, f, FOREVER), "returned [Frame, function, function, function]")
end)

-- gap W2: a virtual <Font> global reads as measured (CTProbe v14 measure.virtualFont, Era 1.15.9 and Forever 1.60.1): a table whose
-- GetFont() is Fonts\\FRIZQT__.TTF, 12, "" and whose GetObjectType() is "Font".
test("level 9: a virtual Font global reports the measured type, font and object type", function()
    local f = function() local p, h, fl = L9BaseFont:GetFont(); return type(L9BaseFont), p, h, fl, L9BaseFont:GetObjectType() end
    T.eq(ok(9, f, FX .. "L9Font/L9Font_Vanilla.toc"), "returned [table, Fonts\\FRIZQT__.TTF, 12, , Font]")
end)

-- ===== #391: census child keys are frames, more templates, a warning for an unknown template (branch feat/l9-templates) =====

test("#391 level 9: a key the census lists and a key below it are frames, level 8 answers a function below", function()
    local function f() return type(SettingsPanel.Container), type(SettingsPanel.Container.SettingsList) end
    T.eq(ok(9, f, FOREVER), "returned [table, table]")
    T.eq(ok(8, f, FOREVER), "returned [table, function]")
    T.eq(ok(9, function() return type(SettingsPanel.Container.SettingsList.ScrollBox.ScrollTarget) end, FOREVER), "returned [table]")
end)

test("#391 level 9: a child frame is still callable and a method name stays a method", function()
    T.eq(ok(9, function()
        local c = SettingsPanel.Container
        c.SettingsList:SetShown(true)
        return type(c.Layout), type(c.SetPoint), type(c:MarkDirty()), type(c.SettingsList.Header)
    end, FOREVER), "returned [table, function, table, table]")
end)

test("#391 level 9: a key is the frame Blizzard names by its parent, with the measured kind", function()
    local detail = ok(9, function()
        local k = BankPanel.MoneyDisplay
        return k:GetObjectType(), rawequal(ContainerFrame1.MoneyFrame, ContainerFrame1MoneyFrame)
    end, FOREVER)
    T.ok(detail:find("true]", 1, true), detail)
    T.eq(ok(8, function() return rawequal(ContainerFrame1.MoneyFrame, ContainerFrame1MoneyFrame) end, FOREVER), "returned [false]")
end)

test("#391 level 9: ChatConfigCheckButtonTemplate makes its Text, SecureHandlerStateTemplate its scripts; level 8 makes neither", function()
    local function f()
        local b = CreateFrame("CheckButton", "CTL9Check", UIParent, "ChatConfigCheckButtonTemplate")
        local s = CreateFrame("Frame", "CTL9State", UIParent, "SecureHandlerStateTemplate")
        return type(_G.CTL9CheckText), type(s:GetScript("OnAttributeChanged")), b:GetObjectType()
    end
    T.eq(ok(9, f), "returned [table, function, CheckButton]")
    T.eq(ok(8, f), "returned [nil, nil, CheckButton]")
    T.eq(ok(9, f, FOREVER), "returned [table, function, CheckButton]")
end)

test("#391: a template nothing knows is one warning per name, at level 8 and 9; a known template gives none", function()
    local function f()
        CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate")
        CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate")
        CreateFrame("Frame", nil, UIParent, "BackdropTemplate, CTOtherMissing")
        CreateFrame("CheckButton", nil, UIParent, "ChatConfigCheckButtonTemplate")
    end
    for _, level in ipairs({ 8, 9 }) do
        local _, r = ok(level, f)
        local n, text = 0, ""
        for _, w in ipairs(r.warnings) do if w:find("template", 1, true) then n = n + 1; text = text .. w .. "\n" end end
        if level == 8 then T.eq(n, 0, "level 8 keeps main's report: no unknown-template warning"); goto continue end
        T.eq(n, 2, text)
        T.ok(text:find("CTNoSuchTemplate", 1, true) and text:find("CTOtherMissing", 1, true) and not text:find("ChatConfig", 1, true), text)
        ::continue::
    end
    local _, r7 = ok(7, function() CreateFrame("Frame", nil, UIParent, "CTNoSuchTemplate") end)
    for _, w in ipairs(r7.warnings) do T.ok(not w:find("CTNoSuchTemplate", 1, true), w) end
end)

test("#391: templates.json keeps its level 8 set: a new entry carries since 9", function()
    local s = H.clientSurface("era")
    T.ok(s.templates8.ChatConfigCheckButtonTemplate.since == 9)
    local old = 0
    for _, d in pairs(s.templates8) do if not d.since then old = old + 1 end end
    T.eq(old, 521)
end)

-- === #386, #392 and the Blizzard tables (branch feat/l9-blizzard-state) ===

-- #386: Blizzard_MapCanvas (MapCanvasMixin:AddDataProvider, RemoveDataProvider, AcquirePin; MapCanvas_DataProviderBase.lua)
local function providers()
    local p = CreateFromMixins(MapCanvasDataProviderMixin)
    p.refreshed = 0
    function p:RefreshAllData() self.refreshed = self.refreshed + 1 end
    local before = p:GetMap()
    WorldMapFrame:AddDataProvider(p)
    local added = p:GetMap() == WorldMapFrame
    p:RegisterEvent("PLAYER_ENTERING_WORLD")
    local count = WorldMapFrame.dataProviderEventsCount.PLAYER_ENTERING_WORLD
    WorldMapFrame:SetMapID(1453)
    local mapId, refreshed = WorldMapFrame:GetMapID(), p.refreshed
    WorldMapFrame:RemoveDataProvider(p)
    return tostring(before), added, count, mapId, refreshed, tostring(p:GetMap()), p.registeredEvents == nil
end
both("level 9: WorldMapFrame:AddDataProvider gives the provider its map, and RemoveDataProvider takes it away", providers,
    "returned [nil, true, 1, 1453, 1, nil, true]")
test("level 8: AddDataProvider does not give the provider a map", function()
    T.eq((ok(8, function()
        local p = CreateFromMixins(MapCanvasDataProviderMixin)
        WorldMapFrame:AddDataProvider(p)
        return tostring((p:GetMap()))
    end)), "returned [nil]")
end)
both("level 9: WorldMapFrame pins come from a pool by template, with the pin mixin's map and position", function()
    local pins = {}
    local pin = WorldMapFrame:AcquirePin("BackdropTemplate")
    Mixin(pin, MapCanvasPinMixin)
    pin:SetPosition(0.25, 0.5)
    local x, y = pin:GetPosition()
    local n1, owner = WorldMapFrame:GetNumActivePinsByTemplate("BackdropTemplate"), pin:GetMap() == WorldMapFrame
    for p in WorldMapFrame:EnumeratePinsByTemplate("BackdropTemplate") do pins[#pins + 1] = p end
    WorldMapFrame:RemoveAllPinsByTemplate("BackdropTemplate")
    return n1, owner, x, y, #pins, WorldMapFrame:GetNumActivePinsByTemplate("BackdropTemplate"), tostring(pin.owningMap)
end, "returned [1, true, 0.25, 0.5, 1, 0, nil]")

-- #392: wiki ScriptObject CurveObject / ColorCurveObject
both("level 9: C_CurveUtil.CreateCurve answers a curve that evaluates its points", function()
    local c = C_CurveUtil.CreateCurve()
    c:AddPoint(1, 10); c:AddPoint(0, 0)
    local mid, below, above = c:Evaluate(0.5), c:Evaluate(-1), c:Evaluate(2)
    local count, pt = c:GetPointCount(), c:GetPoint(1)
    local copy = c:Copy(); c:ClearPoints()
    return mid, below, above, count, pt.x, copy:GetPointCount(), c:GetPointCount(), c:HasSecretValues(), c:GetType()
end, "returned [5, 0, 10, 2, 1, 2, 0, false, 0]")
both("level 9: C_CurveUtil.CreateColorCurve evaluates to a color", function()
    local c = C_CurveUtil.CreateColorCurve()
    c:AddPoint(0, CreateColor(1, 0, 0, 1)); c:AddPoint(1, CreateColor(0, 1, 0, 1))
    local color = c:Evaluate(0.5)
    local r, g, b, a = c:EvaluateUnpacked(1)
    return color.r, color.g, r, g, b, a
end, "returned [0.5, 0.5, 0, 1, 0, 1]")
test("level 8: C_CurveUtil.CreateCurve answers nothing", function()
    T.eq((ok(8, function() return select("#", C_CurveUtil.CreateCurve()) end)), "returned [0]")
end)
-- Blizzard_SharedXML/Shared/Scroll/ScrollBoxTreeView.lua, ScrollBoxView.lua, ScrollTemplates.xml
both("level 9: a tree list view keeps its indent, padding and pan extent beside the linear one", function()
    local v = CreateScrollBoxListTreeListView(12, 1, 2, 3, 4, 5)
    local d = CreateScrollBoxListTreeListView()
    v:SetPanExtent(20)
    local lin = CreateScrollBoxLinearView(0, 1, 0, 0, 0)
    lin:SetPanExtent(7)
    return v:GetElementIndent(), v:GetPadding().bottom, v:GetPanExtent(), d:GetElementIndent(), lin:GetPanExtent(), CreateScrollBoxListLinearView():GetPanExtent()
end, "returned [12, 2, 20, 10, 7, 0]")
test("level 9: a tree list view and SetPanExtent exist only at level 9", function()
    T.eq((ok(8, function() return select("#", CreateScrollBoxListTreeListView()), type(CreateScrollBoxListLinearView().SetPanExtent) end)),
        "returned [0, nil]")
end)
both("level 9: ScrollingEditBoxTemplate makes the EditBox inside its ScrollBox", function()
    local f = CreateFrame("Frame", nil, UIParent, "ScrollingEditBoxTemplate")
    local box = f.ScrollBox and f.ScrollBox.EditBox
    return box and box:GetObjectType(), box and box.scrollable, f.ScrollBox and f.ScrollBox.ScrollTarget ~= nil
end, "returned [EditBox, true, true]", "returned [nil, nil, true]")

-- Backdrop.lua
both("level 9: BackdropTemplateMixin keeps the backdrop and its colors as Backdrop.lua answers them", function()
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    local none = f:GetBackdrop()
    f:SetBackdropColor(0, 0, 0, 1)
    local ignored = f:GetBackdropColor()
    local info = { bgFile = "bg", edgeSize = 8, insets = { left = 1 } }
    f:SetBackdrop(info)
    local r, g, b, a = f:GetBackdropColor()
    f:SetBackdropColor(0.1, 0.2, 0.3, 0.4)
    f:SetBackdropBorderColor(0.5, 0.6, 0.7)
    local got = f:GetBackdrop()
    local c1, c2, c3, c4 = f:GetBackdropColor()
    local _, _, _, ba = f:GetBackdropBorderColor()
    local same = f:HasBackdropInfo(info)
    f:SetBackdrop(nil)
    return tostring(none), tostring(ignored), r, a, c1, c4, ba, got.edgeFile == "" and got.edgeSize == 8 and got.insets.left == 1 and got.insets.top == 0 and got.tileEdge, same, tostring(f:GetBackdrop())
end, "returned [nil, nil, 1, 1, 0.1, 0.4, 1, true, true, nil]")

-- MenuUtil.lua, Menu.lua
both("level 9: MenuUtil.CreateContextMenu builds a description that records its elements", function()
    local owner = CreateFrame("Frame")
    local sel = false
    local menu = MenuUtil.CreateContextMenu(owner, function(o, root)
        root:CreateTitle("Title")
        local b = root:CreateButton("Do it", function() end, "data")
        b:CreateButton("Sub")
        root:CreateDivider()
        root:CreateCheckbox("Check", function() return true end, function() sel = true end)
        root:CreateRadio("Radio", function() return false end, function() end)
    end)
    local texts, n = {}, 0
    MenuUtil.TraverseMenu(menu.description, function(d) n = n + 1; texts[#texts + 1] = tostring(MenuUtil.GetElementText(d)) end)
    return menu.owner == owner, n, table.concat(texts, ","), #MenuUtil.GetSelections(menu.description)
end, "returned [true, 6, Title,Do it,Sub,nil,Check,Radio, 1]")
both("level 9: Menu.ModifyMenu callbacks run when a tagged menu is populated", function()
    local seen
    Menu.ModifyMenu("MENU_TEST", function(owner, description) seen = description:CreateButton("Added") end)
    local root = MenuUtil.CreateRootMenuDescription()
    root.tag = "MENU_TEST"
    Menu.PopulateDescription(function(o, d) d:CreateButton("First") end, nil, root)
    local _, second = root:EnumerateElementDescriptions()
    return #root.elements, seen == root.elements[2], MenuUtil.GetElementText(root.elements[1]), (root:SetTag("x"))
end, "returned [2, true, First, nil]")

-- AnchorUtil.lua
both("level 9: AnchorUtil anchors and grid layouts place frames as AnchorUtil.lua does", function()
    local a = CreateAnchor("TOPLEFT", UIParent, nil, 5, 6)
    local p1, rel, p2, x, y = a:Get()
    local frames = {}
    for i = 1, 3 do -- plain tables: the fake frames keep no anchors
        local f = {}
        function f:ClearAllPoints() self.pts = {} end
        function f:SetPoint(...) self.pts[#self.pts + 1] = { ... } end
        function f:GetPoint(n) return unpack(self.pts[n]) end
        function f:GetWidth() return 10 end
        function f:GetHeight() return 10 end
        frames[i] = f
    end
    local layout = AnchorUtil.CreateGridLayout(GridLayoutMixin.Direction.TopLeftToBottomRight, 2, 1, 1)
    AnchorUtil.GridLayout(frames, a, layout)
    local pt, _, _, px, py = frames[2]:GetPoint(1)
    local pt3, _, _, px3, py3 = frames[3]:GetPoint(1)
    local copy = AnchorUtil.CreateAnchorFromPoint(frames[2], 1)
    return p1, rel == UIParent, p2, x, y, pt, px, py, px3, py3, copy.x
end, "returned [TOPLEFT, true, TOPLEFT, 5, 6, TOPLEFT, 16, 6, 5, -5, 16]")

-- Spell.lua
both("level 9: Spell:CreateFromSpellID gives the harvested name and calls back at once", function()
    local spell = Spell:CreateFromSpellID(133)
    local called, name = false, nil
    spell:ContinueOnSpellLoad(function() called = true; name = spell:GetSpellName() end)
    local empty = Spell:CreateFromSpellID(999999999)
    local err = select(2, pcall(empty.ContinueOnSpellLoad, empty, function() end))
    return spell:GetSpellID(), called, name, spell:IsSpellEmpty(), empty:IsSpellEmpty(), tostring(err):find("Usage: NonEmptySpell") ~= nil
end, "returned [133, true, Fireball, false, true, true]")
test("level 8: Spell:CreateFromSpellID answers nothing", function()
    T.eq((ok(8, function() return select("#", Spell:CreateFromSpellID(133)) end)), "returned [0]")
end)
-- PanelTemplates (SharedUIPanelTemplates.lua) hides a tab's tooltip when GameTooltip:IsOwned(tab)
both("level 9: GameTooltip:IsOwned is true for the owner until the tooltip hides", function()
    local a, b = CreateFrame("Frame"), CreateFrame("Frame")
    local before = GameTooltip:IsOwned(a)
    GameTooltip:SetOwner(a, "ANCHOR_RIGHT")
    local owned, other, none = GameTooltip:IsOwned(a), GameTooltip:IsOwned(b), GameTooltip:IsOwned()
    GameTooltip:SetText("x")
    local shown = GameTooltip:IsOwned(a)
    GameTooltip:Hide()
    return before, owned, other, none, shown, GameTooltip:IsOwned(a)
end, "returned [false, true, false, false, true, false]")
test("level 8: GameTooltip:IsOwned keeps its old answer, a stub widget", function()
    T.eq((ok(8, function() local f = CreateFrame("Frame"); GameTooltip:SetOwner(f); return type(GameTooltip:IsOwned(f)) end)), "returned [table]")
end)
-- === end of #386, #392 and the Blizzard tables ===

-- === idle character (feat/l9-idle) ===
-- Answers of the idle character for the most-used functions the coverage report listed as stubs (tests/fake_defaults.lua).
-- Level 8 keeps its stubs, which answer nothing.
test("level 9: C_AddOns.LoadAddOn loads an installed addon and answers MISSING for the rest", function()
    local f = function() return C_AddOns.LoadAddOn("CheckThat"), select("#", C_AddOns.LoadAddOn("Blizzard_Nothing")), select(2, C_AddOns.LoadAddOn("Blizzard_Nothing")) end
    T.eq(ok(9, f), "returned [true, 2, MISSING]")
    T.eq(ok(8, function() return select("#", C_AddOns.LoadAddOn("CheckThat")) end), "returned [0]")
end)

test("level 9: nothing is on cooldown", function()
    local function f()
        local info = C_Spell.GetSpellCooldown(133)
        return table.concat({ GetSpellCooldown(133) }, ","), info.startTime, info.duration, tostring(info.isEnabled), info.modRate,
            W.J(GetActionCooldown(1)), select("#", GetSpellCooldown())
    end
    T.eq(ok(9, f, ERA), "returned [0,0,1,1, 0, 0, true, 1, 0|0|false|1, 0]") -- gap S1: an empty action slot is not enabled (measured)
    T.eq(ok(8, function() return select("#", GetSpellCooldown(133)) end, ERA), "returned [0]")
end)

test("level 9: the experience bar starts empty and the next level has a size", function()
    T.eq(ok(9, function() return UnitXP("player"), UnitXPMax("player") > 0, UnitXPMax("target") end, ERA), "returned [0, true, 0]")
    T.eq(ok(8, function() return select("#", UnitXP("player")) end, ERA), "returned [0]")
end)

test("level 9: the spellbook has one empty General tab", function()
    local function f()
        local name, _, offset, num = GetSpellTabInfo(1)
        return GetNumSpellTabs(), name, offset, num, GetSpellTabInfo(2), GetSpellBookItemName(1, "spell")
    end
    T.eq(ok(9, f, ERA), "returned [1, General, 0, 0, nil, nil]")
    T.eq(ok(8, function() return select("#", GetNumSpellTabs()) end, ERA), "returned [0]")
end)

test("level 9: Era has three talent trees with no points", function()
    local function f()
        local out = {}
        for i = 1, GetNumTalentTabs() do local name, _, points = GetTalentTabInfo(i); out[#out + 1] = name .. points end
        return table.concat(out, ","), GetTalentTabInfo(4)
    end
    T.eq(ok(9, f, ERA), "returned [Arms0,Fury0,Protection0]")
    T.eq(ok(8, function() return select("#", GetTalentTabInfo(1)) end, ERA), "returned [0]")
    local r = Runner.run({
        toc = ERA, level = 9,
        state = { player = { class = "MAGE", level = 60 } },
        steps = { { hook = "t" } },
    }, { hooks = { t = function()
        local out = {}
        for i = 1, GetNumTalentTabs() do local name, icon = GetTalentTabInfo(i); out[#out + 1] = name .. ":" .. tostring(icon) end
        return table.concat(out, ",")
    end } })
    local last = r.steps[#r.steps]
    T.ok(last and last.ok, tostring(last and last.detail))
    T.eq(last.detail, "returned [Arcane:135932,Fire:135810,Frost:135846]")
end)

test("level 9: a key binding an addon sets stays until it clears it", function()
    local function f()
        local btn = CreateFrame("Button", "IdleBtn")
        local before = GetBindingAction("F")
        local r1 = SetBinding("shift-ctrl-f", "TOGGLEWORLDMAP")
        local r2 = SetBindingClick("G", "IdleBtn")
        local act, key = GetBindingAction("CTRL-SHIFT-F"), GetBindingKey("TOGGLEWORLDMAP")
        local click, byClick = GetBindingAction("G"), GetBindingKey("CLICK IdleBtn:LeftButton")
        SetBinding("CTRL-SHIFT-F")
        SetOverrideBindingClick(btn, true, "H", "IdleBtn", "RightButton")
        local plain, over = GetBindingAction("H"), GetBindingAction("H", true)
        ClearOverrideBindings(btn)
        local cleared = GetBindingAction("H", true)
        SaveBindings(GetCurrentBindingSet())
        SetBinding("G")
        local gone = GetBindingAction("G")
        LoadBindings(1)
        return before == "", r1, r2, act, key, click, byClick, GetBindingAction("CTRL-SHIFT-F") == "", plain == "", over, cleared == "", gone == "", GetBindingAction("G"), GetCurrentBindingSet()
    end
    T.eq(ok(9, f, ERA), "returned [true, true, true, TOGGLEWORLDMAP, CTRL-SHIFT-F, CLICK IdleBtn:LeftButton, G, true, true, CLICK IdleBtn:RightButton, true, true, CLICK IdleBtn:LeftButton, 1]")
    T.eq(ok(8, function() return select("#", GetBindingKey("X")), select("#", GetCurrentBindingSet()) end, ERA), "returned [0, 0]")
end)

test("level 9: an empty action slot, no season and no guild answer nothing but the season number", function()
    local function f() return GetActionInfo(1), C_Seasons.GetActiveSeason(), GetGuildInfo("player"), select("#", GetGuildInfo("player")) end
    T.eq(ok(9, f, ERA), "returned [nil, 0, nil, 1]")
    T.eq(ok(8, function() return select("#", GetActionInfo(1)), select("#", C_Seasons.GetActiveSeason()), select("#", GetGuildInfo("player")) end, ERA), "returned [0, 0, 0]")
end)
-- === end of idle character ===

W.finish()
