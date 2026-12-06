-- Offline level 9: answers that changed from level 8, each gated on level 9 unless it is a fix. Each test runs a hook at level 9
-- and, where an answer changed, at level 8 to show the old answer stays.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local Runner = dofile("tools/entry_runner.lua")
local FAKE_MEASURED = dofile("tests/fake_measured.lua") -- the entry runner hides dofile after the first run

-- The tests read their own fixtures, not the committed real data: the real measured values and the real recordings (atlases, spell flags,
-- traits, item classes, widget readings) would replace what a test sets up. A test that checks the real data opts in with withRealData.
local NO_MEASURED = "tests/fixtures/measured-values-none.json"
package.loaded["checkthat.measuredValuesFile"] = NO_MEASURED
package.loaded["checkthat.recordedBundled"] = false
local function withRealData()
    package.loaded["checkthat.measuredValuesFile"] = nil
    package.loaded["checkthat.recordedBundled"] = nil
    T.finally(function()
        package.loaded["checkthat.measuredValuesFile"] = NO_MEASURED
        package.loaded["checkthat.recordedBundled"] = false
    end)
end

local FX = "tests/fixtures/Level9/"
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

test("the runner knows level 9", function() T.eq(Runner.LEVEL, 9) end)

-- #385: typed defaults
test("level 9: a documented count answers 0, level 8 answers nothing", function()
    local function f() return C_Container.GetContainerNumSlots(1) end
    T.eq(ok(9, f), "returned [0]")
    T.eq(ok(8, f), "returned []")
end)

test("level 9: an idle character has a 16-slot backpack and no skill lines (#396)", function()
    T.eq(ok(9, function() return C_Container.GetContainerNumSlots(0), GetNumSkillLines and GetNumSkillLines() end), "returned [16, 0]")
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

-- #388: the game runs a timer made in a frame no earlier than the next frame (wiki: API C_Timer.After; unmeasured, CTProbe not yet run)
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
    T.raises(function() H.gameFormat("%3$s", 1, 2) end, "bad argument #4 to 'format' (no value)")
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
local BOTH = { { "era", ERA }, { "forever", FOREVER } }
local function both(name, fn, expect, old)
    test(name, function()
        for _, c in ipairs(BOTH) do
            T.eq((ok(9, fn, c[2])), expect, c[1])
            if old ~= nil then T.eq((ok(8, fn, c[2])), old, c[1] .. " at level 8") end
        end
    end)
end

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
            table.concat({ GetActionCooldown(1) }, ","), select("#", GetSpellCooldown())
    end
    T.eq(ok(9, f, ERA), "returned [0,0,1,1, 0, 0, true, 1, 0,0,1,1, 0]")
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

-- === Blizzard Lua helpers (feat/l9-helpers) ===
-- Ports of getglobal, FauxScrollFrame_*, MouseIsOver, UIDropDownMenu_*, ChatEdit_InsertLink, CloseSpecialWindows, AuraUtil,
-- ItemLocation, MinimalSliderWithSteppersMixin, MenuVariants and DropdownButton:SetupMenu. Level 8 keeps the stubs (answer nothing).
local HB = { { "era", ERA }, { "forever", FOREVER } }
local function helpers(name, fn, expect, old)
    test(name, function()
        for _, c in ipairs(HB) do
            T.eq((ok(9, fn, c[2])), expect, c[1])
            if old ~= nil then T.eq((ok(8, fn, c[2])), old, c[1] .. " at level 8") end
        end
    end)
end

helpers("level 9: getglobal and setglobal read and write a global", function()
    setglobal("CTHelperVar", 5)
    return getglobal("CTHelperVar"), CTHelperVar, getglobal("NoSuchGlobalAtAll")
end, "returned [5, 5, nil]", "returned [nil, nil]")

helpers("level 9: FauxScrollFrame offset, update and vertical scroll", function()
    local f = CreateFrame("ScrollFrame")
    local before = FauxScrollFrame_GetOffset(f)
    FauxScrollFrame_SetOffset(f, 4)
    local set = FauxScrollFrame_GetOffset(f)
    local updated
    FauxScrollFrame_OnVerticalScroll(f, 40, 16, function(self) updated = FauxScrollFrame_GetOffset(self) end)
    local show = FauxScrollFrame_Update(f, 30, 10, 16)
    local hide = FauxScrollFrame_Update(f, 5, 10, 16)
    return before, set, updated, show, hide, f:IsShown()
end, "returned [0, 4, 3, 1, nil, false]", "returned [nil, nil, nil, nil, nil, true]")

helpers("level 9: CloseSpecialWindows hides the shown frames named in UISpecialFrames", function()
    local a = CreateFrame("Frame", "CTHelperSpecialA"); a:Show()
    local b = CreateFrame("Frame", "CTHelperSpecialB")
    UISpecialFrames = { "CTHelperSpecialA", "CTHelperSpecialB" }
    local first = CloseSpecialWindows()
    local second = CloseSpecialWindows()
    return first, second, a:IsShown()
end, "returned [1, nil, false]", "returned [nil, nil, true]")

helpers("level 9: ChatEdit_InsertLink is false when no chat edit box is active", function()
    return ChatEdit_InsertLink("|cff0070dd|Hitem:6948::::::::1:::::|h[Hearthstone]|h|r"), ChatEdit_InsertLink()
end, "returned [false, false]", "returned [nil]")

test("level 9: MouseIsOver is false for a region the mouse is not over (era)", function()
    T.eq((ok(9, function() return MouseIsOver(CreateFrame("Frame")), MouseIsOver(CreateFrame("Frame"), 1, -1, -1, 1) end)), "returned [false, false]")
    T.eq((ok(8, function() return select("#", MouseIsOver(CreateFrame("Frame"))) end)), "returned [0]")
end)

helpers("level 9: UIDropDownMenu records buttons, text, width and the selected value", function()
    local dd = CreateFrame("Frame", "CTHelperDropDown", UIParent)
    local seen
    UIDropDownMenu_Initialize(dd, function(self, level, menuList)
        seen = level
        local info = UIDropDownMenu_CreateInfo()
        info.text, info.value = "One", 1
        UIDropDownMenu_AddButton(info)
        info = UIDropDownMenu_CreateInfo()
        info.text, info.value = "Two", 2
        UIDropDownMenu_AddButton(info, 1)
    end)
    UIDropDownMenu_SetWidth(dd, 100)
    UIDropDownMenu_SetSelectedValue(dd, 2)
    local text, value = UIDropDownMenu_GetText(dd), UIDropDownMenu_GetSelectedValue(dd)
    UIDropDownMenu_DisableDropDown(dd)
    local off = dd.dropDownEnabled
    UIDropDownMenu_EnableDropDown(dd)
    UIDropDownMenu_SetText(dd, "Custom")
    return seen, #dd.dropDownButtons[1], dd.dropDownButtons[1][2].text, text, value, off, dd.dropDownEnabled, UIDropDownMenu_GetText(dd), dd:GetWidth()
end, "returned [nil, 2, Two, Two, 2, false, true, Custom, 150]")

helpers("level 9: AuraUtil finds nothing on an idle character and unpacks aura data", function()
    local calls = 0
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function() calls = calls + 1 end)
    local found = AuraUtil.FindAuraByName("Power Word: Fortitude", "player")
    local byPredicate = AuraUtil.FindAura(function() return true end, "player", "HARMFUL")
    local name, icon, count = AuraUtil.UnpackAuraData({ name = "A", icon = 1, applications = 2, points = {} })
    return calls, found, byPredicate, name, icon, count, AuraUtil.UnpackAuraData(nil), AuraUtil.CreateFilterString("HELPFUL", "PLAYER")
end, "returned [0, nil, nil, A, 1, 2, nil, HELPFUL|PLAYER]", "returned [0, nil, nil, nil, nil, nil, nil]")

helpers("level 9: AuraUtil.ForEachAura stops when the callback answers true", function()
    local data = { { name = "A" }, { name = "B" }, { name = "C" } }
    local real = C_UnitAuras
    local seen = {}
    C_UnitAuras = setmetatable({
        GetAuraSlots = function(_, _, _, token) if not token then return nil, 1, 2, 3 end end,
        GetAuraDataBySlot = function(_, slot) return data[slot] end,
        GetAuraDataBySpellName = function(_, n) for _, a in ipairs(data) do if a.name == n then return a end end end,
    }, { __index = real })
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function(name) seen[#seen + 1] = name; return name == "B" end)
    local byName = AuraUtil.FindAuraByName("C", "player")
    C_UnitAuras = real
    return table.concat(seen, ","), byName
end, "returned [A,B, C]", "returned [, nil]")

helpers("level 9: ItemLocation from a bag slot and an equipment slot", function()
    local bag = ItemLocation:CreateFromBagAndSlot(0, 3)
    local eq = ItemLocation:CreateFromEquipmentSlot(16)
    local empty = ItemLocation:CreateEmpty()
    local b, s = bag:GetBagAndSlot()
    return b, s, bag:IsBagAndSlot(), bag:IsEquipmentSlot(), eq:GetEquipmentSlot(), eq:IsEquipmentSlot(), empty:HasAnyLocation(),
        bag:IsEqualTo(ItemLocation:CreateFromBagAndSlot(0, 3)), bag:IsEqualTo(eq), bag:IsEqualToBagAndSlot(0, 4), bag:IsValid() == true
end, "returned [0, 3, true, false, 16, true, false, true, false, false, false]")

helpers("level 9: MinimalSliderWithSteppersMixin keeps the value and calls OnValueChanged", function()
    local s = CreateFromMixins(MinimalSliderWithSteppersMixin)
    s:Init(5, 0, 10, 10)
    local got = {}
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(owner, v) got[#got + 1] = v end, s)
    s:SetValue(7)
    s:SetValue(7)
    local lo, hi = s:GetMinMaxValues()
    return s:GetValue(), table.concat(got, ","), lo, hi, MinimalSliderWithSteppersMixin.Label.Top
end, "returned [7, 7, 0, 10, 3]")

helpers("level 9: MenuVariants has the shared constants", function()
    return MenuVariants.DisabledHighlightOpacity, type(MenuVariants.GetDefaultMenuMixin())
end, "returned [0.4, table]")

helpers("level 9: DropdownButton:SetupMenu runs the generator with a root description", function()
    local d = CreateFrame("DropdownButton", nil, UIParent)
    d:Hide()
    local order = {}
    d:SetupMenu(function(owner, root)
        order[#order + 1] = owner == d and "owner" or "other"
        root:CreateTitle("Pick")
        root:CreateButton("One", function() end)
    end)
    local shownEarly = #order
    d:GenerateMenu()
    local desc = d:GetMenuDescription()
    return shownEarly, table.concat(order, ","), desc and #desc.elements, d:HasElements(), desc.elements[2].text
end, "returned [0, owner, 2, true, One]")
test("level 9: DropdownButton:SetupMenu runs the generator at once for a shown dropdown", function()
    for _, c in ipairs(HB) do
        T.eq((ok(9, function() local n = 0; CreateFrame("DropdownButton", nil, UIParent):SetupMenu(function() n = n + 1 end); return n end, c[2])), "returned [1]", c[1])
    end
end)
test("level 8: the stubbed helpers keep answering nothing", function()
    T.eq((ok(8, function() return CreateFrame("Frame", "CTL8DD", UIParent).dropDownButtons, UIDropDownMenu_Initialize(CreateFrame("Frame", "CTL8DD2", UIParent), function() end), ItemLocation:CreateFromBagAndSlot(0, 3) end)), "returned [nil, nil]")
end)
-- === end of Blizzard Lua helpers ===

-- === load on demand (feat/l9-lod) === #400
local LOADER = FX .. "L9Loader/L9Loader_Vanilla.toc"
local function lodRun(level)
    local seen
    local r = Runner.run({ toc = LOADER, level = level, steps = { { hook = "t" } } }, { hooks = { t = function(ctx)
        local R = rawget(_G, "L9_LOADER")
        local function s(v) local o = {} for i = 1, #v do o[i] = tostring(v[i]) end return table.concat(o, "/") end
        seen = table.concat({ s(R.first), s(R.second), tostring(R.global), s(R.loaded), s(R.legacy), s(R.plain), s(R.bad), s(R.none),
            tostring(rawget(_G, "L9_LOD_CHILD")), tostring(rawget(_G, "L9_LOD_SELF")), table.concat(rawget(_G, "L9_LOD_EVENTS") or {}, ","),
            tostring(C_AddOns.IsAddOnLoaded("L9LodDep")), tostring(C_AddOns.DoesAddOnExist("L9Lod")) }, " | ")
        return seen
    end } })
    return r, r.steps[#r.steps]
end
test("level 9: LoadAddOn loads a load-on-demand sibling, its dependency first, and fires ADDON_LOADED once", function()
    local r, s = lodRun(9)
    T.ok(s.ok, tostring(s.detail))
    T.eq(s.detail:match("returned %[(.*)%]"),
        "true | true | dep first, 2 | true/true | true | false/NOT_DEMAND_LOADED | false/CORRUPT | false/MISSING | true | true | L9Lod,L9LodChild | true | true")
    local warned = false
    for _, w in ipairs(r.warnings or {}) do if w:find("L9BadLod", 1, true) then warned = true end end
    T.ok(warned, "a compile error in the load-on-demand addon is a run warning")
end)
test("level 8: LoadAddOn loads no load-on-demand addon", function()
    local _, s = lodRun(8)
    T.ok(s.ok, tostring(s.detail))
    T.ok(not s.detail:find("dep first", 1, true) and not s.detail:find("L9LodDep", 1, true), s.detail) -- level 8 answers nothing and loads nothing
    T.eq(rawget(_G, "L9_LOD_CHILD"), nil)
end)
-- === end of load on demand ===

-- fix/l9-regress-loads
test("level 9: getmetatable(f).__index of a census frame is a table of methods (EllesmereUI PixelPerfect)", function()
    local function f()
        local mk = getmetatable(SettingsPanel).__index
        local tx = getmetatable(SettingsPanel:CreateTexture()).__index
        return type(mk), type(tx.SetTexture)
    end
    T.eq(ok(9, f, FOREVER), "returned [table, function]")
    -- #410: the metatable is not protected: a library sets its own (DBM-GUI_DropDownNEW).
    T.eq(ok(9, function()
        local fr = CreateFrame("ItemButton")
        setmetatable(fr, { __index = getmetatable(fr).__index })
        return type(fr.GetFoo), type(fr._x), type(fr.Border)
    end, FOREVER), "returned [function, nil, table]")
end)

test("level 9: hooksecurefunc on a mixin method the child-frame guess took for a frame hooks it (GameMenuFrame.Layout, MoveAny)", function()
    local function f()
        local called = 0
        local ok1 = pcall(hooksecurefunc, GameMenuFrame, "Layout", function() called = called + 1 end)
        local fn = type(GameMenuFrame.Layout)
        GameMenuFrame.Layout(GameMenuFrame)
        return ok1, fn, called
    end
    T.eq(ok(9, f, FOREVER), "returned [true, function, 1]")
    -- a real child frame the addon never read as a method still errors in a hook on a non-function
    T.eq(ok(9, function() return (pcall(hooksecurefunc, {}, "Nope", function() end)) end, FOREVER), "returned [false]")
end)

-- === loop until nil (fix/l9-regress-timeouts) ===
test("level 9: a loop that reads an index-taking function until it answers nil ends at the first call", function()
    withRealData()
    local _, r = ok(9, function()
        if not GetSpecializationInfoForClassID then return "missing" end
        local n = 0
        while GetSpecializationInfoForClassID(1, n + 1) ~= nil do n = n + 1; if n > 100000 then return "endless" end end
        return n
    end)
    local detail = r.steps[#r.steps].detail
    T.eq(detail, "returned [2]") -- the measured Era values answer (1, 1) and (1, 2) and nothing after: the loop ends
end)
-- === end of loop until nil ===

test("level 9: the runner's own work while a load-on-demand addon loads is not charged to the running script (EllesmereUI timer)", function()
    local function work() for i = 1, 3000 do math.floor(i) end end
    local ok1 = H.budgeted(20000, function() work() end)
    T.ok(not ok1, "unpaused work trips a small budget")
    local ok2, err = H.budgeted(20000, function() H.budgetPaused = true; work(); H.budgetPaused = false end)
    T.ok(ok2, tostring(err))
    T.eq(H.budgetPaused, false)
    local r, s = (function()
        local rr = Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "t" } } }, { hooks = { t = function() return C_AddOns.LoadAddOn("Nope") end } })
        return rr, rr.steps[#rr.steps]
    end)()
    T.ok(s.ok, tostring(s.detail))
    T.eq(H.budgetPaused, false)
end)

-- === feat/l9-docobj: documented functions that answer nilable values, tables and objects ===
test("level 9: unit queries answer for the player and for a unit that is not there (docobj)", function()
    local function f()
        return UnitHealthPercent("player"), UnitHealthPercent("target"), UnitPowerPercent("player"), UnitReaction("player", "player"),
            UnitReaction("target", "player") == nil, UnitThreatSituation("player") == nil, UnitCastingDuration("player"):IsZero(),
            UnitChannelDuration("player"):IsZero(), GetRaidTargetIndex("player") == nil, UnitTokenFromGUID(UnitGUID("player")),
            UnitTokenFromGUID("Creature-0") == nil, GetPlayerFacing(), GetXPExhaustion() == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [100, 0, 100, 5, true, true, true, true, true, player, true, 0, true]")
    T.eq(ok(8, function() return UnitHealthPercent("player") end, FOREVER), "returned []")
end)

-- 1006948: an item no data knows (6948 is in the recordings since feat/bar-capi, so it answers its icon).
test("level 9: the nameplate, range and item lookups answer nil and the list functions answer an empty table (docobj)", function()
    local function f()
        return C_NamePlate.GetNamePlateForUnit("target") == nil, C_Spell.IsSpellInRange(133, "target") == nil,
            C_Item.IsItemInRange(6948, "target") == nil, C_Item.GetItemIconByID(1006948) == nil, C_Spell.GetSpellCharges(133) == nil,
            #C_NamePlate.GetNamePlates(), #C_GossipInfo.GetOptions(), #C_EquipmentSet.GetEquipmentSetIDs(), #C_Spell.GetSpellPowerCost(133),
            C_UnitAuras.GetPlayerAuraBySpellID(133) == nil, C_QuestLog.GetLogIndexForQuestID(1) == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true, true, 0, 0, 0, 0, true, true]")
end)

test("level 9: a class colour comes from RAID_CLASS_COLORS and an unknown class has none (docobj)", function()
    local function f()
        local c = C_ClassColor.GetClassColor("DRUID")
        local none = C_ClassColor.GetClassColor("NOTACLASS")
        return c and c.r, c and c.g, none == nil, c and type(c.GetRGB)
    end
    T.eq(ok(9, f, FOREVER), "returned [1, 0.48627451062202, true, function]")
end)

test("level 9: a currency the character never earned has zero quantity (docobj)", function()
    local function f()
        local i = C_CurrencyInfo.GetCurrencyInfo(1792)
        return i.quantity, i.maxQuantity, i.discovered, C_CurrencyInfo.GetCurrencyInfo("x") == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [0, 0, false, true]")
end)

test("level 9: a duration object keeps its span, a spell off cooldown has a zero one (docobj)", function()
    local function f()
        local z = C_Spell.GetSpellCooldownDuration(133)
        local dur = C_DurationUtil.CreateDuration()
        local now = GetTime()
        dur:SetTimeFromStart(now - 2, 10)
        local c = dur:Copy()
        return z:IsZero(), z:HasExpired(), z:GetRemainingDuration(), dur:GetTotalDuration(), dur:IsActive(), dur:HasExpired(),
            math.floor(dur:GetRemainingDuration() + 0.5), c:GetTotalDuration(), dur:GetEndTime() - dur:GetStartTime()
    end
    T.eq(ok(9, f, FOREVER), "returned [true, false, 0, 10, true, false, 8, 10, 10]")
end)

test("level 9: the numeric rule formatter, abbreviate config, text binding and heal calculator keep what they are given (docobj)", function()
    local function f()
        local fm = C_StringUtil.CreateNumericRuleFormatter()
        fm:AddBreakpoint({ breakpoint = 1000 })
        local cfg = CreateAbbreviateConfig({ { breakpoint = 1 } })
        local bind = C_DurationUtil.CreateDurationTextBinding()
        bind:SetExpiredText("gone")
        local calc = CreateUnitHealPredictionCalculator()
        calc:SetIncomingHealClampMode(2)
        return #fm:GetBreakpoints(), fm:FormatNumber(5), #cfg:GetAbbreviateNumberData(), bind:GetExpiredText(), bind:IsEnabled(),
            calc:GetIncomingHealClampMode(), calc:GetTotalIncomingHeals(), calc:HasSecretValues(), bind.NotAMethod == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [1, 5, 1, gone, false, 2, 0, false, true]")
end)

test("level 9: a loop over the answered idle functions ends (docobj)", function()
    T.eq(ok(9, function() return IsKeyDown and IsKeyDown("A"), C_PlayerInfo.IsConnected and C_PlayerInfo.IsConnected("x") end, FOREVER),
        "returned [false, false]")
end)

-- ===== fix/l9-405: XML and region engine semantics (#405) =====
local X405 = FX .. "L9Xml405/L9Xml405_Vanilla.toc"

test("#405 level 9: a virtual root's parentArray, hidden and parentKey reach an instance that does not set them", function()
    local function f()
        local h = L9Host
        return #h.Layouts, h.Layouts[1]:IsShown(), h.Layouts[2]:IsShown(), type(h.Keyed), type(h.Own), h.Keyed ~= h.Own
    end
    T.eq(ok(9, f, X405), "returned [2, false, true, table, table, true]")
    local function g() return L9Host.Layouts, L9Host.Keyed end
    T.eq(ok(8, g, X405), "returned [nil, nil]")
end)

test("#405 level 9: a Lua CreateFrame with a template applies the template's parentArray to the parent", function()
    local function f()
        local p = CreateFrame("Frame")
        CreateFrame("Frame", nil, p, "L9RootTemplate")
        return p.Layouts and #p.Layouts, p.Layouts and p.Layouts[1]:IsShown()
    end
    T.eq(ok(9, f, X405), "returned [1, false]")
    T.eq(ok(8, f, X405), "returned [nil, nil]")
end)

test("#405 level 9: element and attribute names are read without regard to case, and DropdownButton is a Button", function()
    local function f()
        local h = L9Host
        return type(h.Lower), type(h.Lowers) == "table" and #h.Lowers, type(h.Menu), h.Menu and h.Menu:IsObjectType("Button")
    end
    T.eq(ok(9, f, X405), "returned [table, 1, table, true]")
    T.eq(ok(8, f, X405), "returned [function, false, nil, nil]")
end)

test("#405 level 9: a named texture or font string is a global with $parent filled in; level 8 sets none", function()
    local function f()
        local p = CreateFrame("Frame", "L9Named")
        local fs = p:CreateFontString("$parentText")
        local tx = p:CreateTexture("L9Tex")
        local mk = p:CreateMaskTexture("$parentMask")
        return L9NamedText == fs, fs:GetName(), L9Tex == tx, L9NamedMask == mk, tx:GetObjectType(), mk:GetObjectType()
    end
    T.eq(ok(9, f), "returned [true, L9NamedText, true, true, Texture, MaskTexture]")
    T.eq(ok(8, function() local p = CreateFrame("Frame", "L9Named"); p:CreateFontString("$parentText"); return L9NamedText end), "returned [nil]")
end)

test("#405 level 9: an EditBox has a text font string and a caret texture; level 8 has none", function()
    local function f()
        local eb = CreateFrame("EditBox")
        local a, b = eb:GetRegions()
        return eb:GetNumRegions(), a and a:GetObjectType(), b and b:GetObjectType()
    end
    T.eq(ok(9, f), "returned [2, FontString, Texture]")
    T.eq(ok(8, f), "returned [0, nil, nil]")
end)
-- === census frames of measured kind (fix/l9-410) === #410
test("fix/l9-410 level 9: a census tooltip has the tooltip model and a census frame has its widget type", function()
    local f = function()
        return type(ItemRefTooltip:NumLines()), ItemRefTooltip:GetObjectType(), type(PlayerFrame.healthBar), type(PlayerFrame._textOverlay),
            type(PlayerFrame.SetAlpha), type(PlayerFrame.UpdateSomething)
    end
    T.eq(ok(9, f, FOREVER), "returned [number, GameTooltip, nil, nil, function, function]")
    T.ok(ok(8, function() return type(PlayerFrame.healthBar) end, FOREVER):find("function", 1, true), "level 8 keeps the stub")
end)

test("fix/l9-410 level 9: a frame of unknown kind answers a function for a method-shaped key only", function()
    T.eq(ok(9, function()
        local f = CreateFrame("ItemButton")
        return type(f.count), type(f._x), type(f:GetFoo()), type(f.UpdateFoo), type(f.Border)
    end, FOREVER), "returned [nil, nil, table, function, table]")
end)
test("fix/l9-410 level 9: Minimap, a type the census lists with no method, keeps the Frame methods", function()
    T.eq(ok(9, function() return type(Minimap.SetScript), type(Minimap.HookScript), type(Minimap._x) end, FOREVER), "returned [function, function, nil]")
end)

test("fix/l9-410 level 9: a census Frame has no method of another widget type (FriendsTooltip:NumLines)", function()
    T.eq(ok(9, function() return type(FriendsTooltip.NumLines), type(FriendsTooltip.UpdateFoo), type(FriendsTooltip.SetAlpha) end, FOREVER),
        "returned [nil, function, function]")
end)

test("fix/l9-410: a registered settings category has SettingsCategoryMixin's methods", function()
    local function f()
        local c = Settings.RegisterCanvasLayoutCategory(CreateFrame("Frame"), "Spoken")
        c:SetExpanded(true)
        local sub = Settings.RegisterCanvasLayoutSubcategory(c, CreateFrame("Frame"), "Page")
        local v = Settings.RegisterVerticalLayoutCategory("V")
        v:SetShouldSortAlphabetically(true)
        return c:IsExpanded(), sub:HasParentCategory(), c:HasSubcategories(), v:ShouldSortAlphabetically(), c:GetOrder() == c:GetID(),
            sub:GetQualifiedName() ~= nil, c:CreateSubcategory("X"):GetParentCategory() == c
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true, true, true, true]")
    T.eq(ok(9, f, ERA), "returned [true, true, true, true, true, true, true]")
end)
test("fix/l9-410 level 9: a walk down a same-named key ends (frame.NineSlice.NineSlice)", function()
    T.eq(ok(9, function()
        local f, n = FriendsTooltip, 0
        while f.NineSlice and n < 50 do f = f.NineSlice; n = n + 1 end
        return n < 50
    end, FOREVER), "returned [true]")
end)
test("fix/l9-410 level 9: a ScrollBox answers its values (ScrollBox.lua)", function()
    local function f()
        local sb = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
        local a, b = sb:CalculateEdgeFade()
        local before = sb:HasScrollableExtent()
        local ok1, err = pcall(sb.SetDataProvider, sb, CreateDataProvider({ 1 }))
        local view = CreateScrollBoxListLinearView(1, 2, 3, 4, 0)
        sb:Init(view)
        sb:SetDataProvider(CreateDataProvider({ "a", "b", "c" }))
        sb:ScrollToEnd()
        local p1 = sb:GetScrollPercentage()
        local c, d = sb:CalculateEdgeFade()
        sb:ScrollToBegin()
        return a, b, before, ok1, sb:GetVisibleExtentPercentage(), sb:GetDerivedScrollRange(), sb:GetDerivedExtent(), p1, c, d,
            sb:GetDataProviderSize(), sb:FindElementDataByPredicate(function(v) return v == "b" end), sb:GetScrollPercentage(),
            sb:GetTopPadding(), sb:GetRightPadding(), sb:HasEdgeFade(), sb:GetDataProvider():GetSize()
    end
    T.eq(ok(9, f, FOREVER), "returned [0, 1, false, false, 0, 0, 0, 1, 1, 0, 3, b, 0, 1, 4, false, 3]")
end)
test("fix/l9-410 level 9: a child key named ScrollBox has the ScrollBox methods", function()
    T.eq(ok(9, function()
        local sb = SettingsPanel.Container.SettingsList.ScrollBox
        return sb:CalculateEdgeFade()
    end, FOREVER), "returned [0, 1]")
end)
test("fix/l9-410 level 9: a chat frame has the font methods, a ScrollBar has its getters, a CloseButton key is a frame", function()
    T.eq(ok(9, function()
        local sb = SettingsPanel.Container.SettingsList.ScrollBar
        local c = SettingsPanel.Container
        return type(ChatFrame1.SetFont), sb:GetVisibleExtentPercentage(), sb:GetScrollPercentage(), sb:HasScrollableExtent(),
            type(c.CloseButton), type(c.ShowText), type(c.SetTitle), WorldMapFrame.questLogWidth
    end, FOREVER), "returned [function, 0, 0, false, table, table, table, 333]")
end)

test("fix/l9-410 level 9: a number getter answers 0; a stub frame is no number", function()
    T.eq(ok(9, function()
        local frame = CreateFrame("ItemButton")
        local v = frame:UpdateSomething()
        return frame:GetSettingValue(3) > 0, frame:GetValidFrameLevel("X") + 1, type(frame:GetWidth()), (pcall(function() return v + 1 end))
    end, FOREVER), "returned [false, 1, number, false]")
end)
test("fix/l9-410 level 9: a ScrollingMessageFrame and a chat frame keep ScrollingMessageFrameMixin's values", function()
    T.eq(ok(9, function()
        local m = CreateFrame("ScrollingMessageFrame")
        m:SetFading(false); m:SetMaxLines(50); m:SetTimeVisible(12)
        local c = ChatFrame2
        c:SetFading(true); c:SetFadeDuration(3)
        return m:GetFading(), m:GetMaxLines(), m:GetTimeVisible(), c:GetFading(), c:GetFadeDuration(), c:GetNumMessages(), type(c.AtBottom)
    end, FOREVER), "returned [false, 50, 12, true, 3, 0, function]")
    T.eq(ok(8, function() return type(CreateFrame("ScrollingMessageFrame").SetFading) end, FOREVER), "returned [nil]")
end)
-- === end of census frames of measured kind ===

-- ===== #407: typed arrays, spec groups, loaded item names (branch fix/l9-407) =====

test("#407 level 9: a documented non-nilable list answers a fresh empty table, level 8 answers nothing", function()
    local function f()
        local a, b = C_PartyInfo.GetAvailableLootMethods(), C_PartyInfo.GetAvailableLootMethods()
        a[1] = "x"
        local n = 0
        for _ in ipairs(b) do n = n + 1 end
        return type(a), #b, n, a ~= b
    end
    T.eq(ok(9, f, FOREVER), "returned [table, 0, 0, true]")
    T.eq(ok(8, function() return C_PartyInfo.GetAvailableLootMethods() end, FOREVER), "returned []")
end)

test("#407 level 9: GetNumSpecGroups and GetActiveSpecGroup answer 1 where the client has them", function()
    local function f() return GetNumSpecGroups and GetNumSpecGroups(), C_SpecializationInfo.GetActiveSpecGroup() end
    T.eq(ok(9, f, FOREVER), "returned [1, 1]")
    T.eq(ok(8, function() return GetNumSpecGroups and GetNumSpecGroups() end, FOREVER), "returned [nil]")
end)

test("#407 level 9: after Item:ContinueOnItemLoad a loaded item has a name, before it has none", function()
    local function f(ctx)
        local before = C_Item.GetItemNameByID(1006948)
        local item = Item:CreateFromItemID(1006948)
        local called
        item:ContinueOnItemLoad(function() called = C_Item.GetItemNameByID(1006948) end)
        ctx.advance(0)
        local name = C_Item.GetItemNameByID(1006948)
        return before, called, name, C_Item.GetItemNameByID(424242)
    end
    T.eq(ok(9, f, FOREVER), "returned [nil, Item 1006948, Item 1006948]")
    T.eq(ok(8, function(ctx)
        Item:CreateFromItemID(1006948):ContinueOnItemLoad(function() end); ctx.advance(0); return C_Item.GetItemNameByID(1006948)
    end, FOREVER), "returned []")
    local function g(ctx)
        Item:CreateFromItemID(1006948):ContinueOnItemLoad(function() end); ctx.advance(0)
        return (GetItemInfo(1006948)), (GetItemInfo(6948))
    end
    T.eq(ok(9, g, ERA), "returned [Item 1006948, Hearthstone]") -- a recorded item has its measured name
end)

test("#407 function-returns.json lists the documented arrays, and an older file without the key still loads", function()
    local _, _, arrays = H.functionReturns("forever")
    T.same(arrays["C_PartyInfo.GetAvailableLootMethods"], { 1 })
    local st, calls = { generated = {} }, nil
    rawset(_G, "C_Fake", { Rows = function() end }); st.generated["C_Fake.Rows"] = C_Fake.Rows
    T.finally(function() rawset(_G, "C_Fake", nil) end)
    local paths = dofile("tests/fake_typed.lua")(st, { ["C_Fake.Rows"] = { { "table", false, "struct" } } }, nil, nil)
    T.eq(#paths, 0, "no arrays key: a table stays nil")
end)

test("#405 level 9: a file an XML names is looked for from the addon folder when it is not beside the XML; level 8 skips it", function()
    local function f() return L9FromAddonRoot end
    local ROOTTOC = FX .. "L9Xml405/L9Xml405Root_Vanilla.toc"
    T.eq(ok(9, f, ROOTTOC), "returned [true]")
    T.eq(ok(8, f, ROOTTOC), "returned [nil]")
end)

test("#405 level 9: CreateScrollBoxListGridView keeps stride, padding and spacing; SetStrideExtent checks its argument", function()
    local function f()
        local v = CreateScrollBoxListGridView(3, 1, 2, 3, 4, 5, 6)
        v:SetElementInitializer("X", function() end)
        local bad = pcall(v.SetStrideExtent, v, 0)
        v:SetStrideExtent(40)
        return v:GetStride(), v:GetStrideExtent(), v:GetHorizontalSpacing(), v:GetVerticalSpacing(), bad, v:GetPadding().top
    end
    T.eq(ok(9, f), "returned [3, 40, 5, 6, false, 1]")
end)

test("#405 level 9: ScrollUtil drag behaviors keep what is set; there is no grid drag function", function()
    local function f()
        local sb = CreateFrame("Frame")
        local d = ScrollUtil.InitDefaultLinearDragBehavior(sb)
        d:SetReorderable(true)
        d:SetAreaIntersectMargin(4)
        local tree = ScrollUtil.InitDefaultTreeDragBehavior(sb)
        ScrollUtil.AddInitializedFrameCallback(sb, function() end, sb)
        return d:GetReorderable(), d:GetAreaIntersectMargin(), tree:GetAreaIntersectMargin(), ScrollUtil.InitDefaultGridDragBehavior
    end
    T.eq(ok(9, f), "returned [true, 4, 5, nil]")
end)

test("#405 level 9: C_Calendar answers the month SetAbsMonth names, with no events; GetNumPetSources is a count", function()
    local function f()
        C_Calendar.SetAbsMonth(2, 2024)
        local m, n = C_Calendar.GetMonthInfo(), C_Calendar.GetMonthInfo(1)
        return m.month, m.year, m.numDays, m.firstWeekday, n.month, n.numDays, C_Calendar.GetNumDayEvents(0, 1), C_PetJournal.GetNumPetSources()
    end
    T.eq(ok(9, f), "returned [2, 2024, 29, 5, 3, 31, 0, 0]")
    T.eq(ok(8, function() return C_Calendar.GetMonthInfo() end), "returned []")
end)
-- === fix/l9-409: errors that reach the error handler ===
local function handled(r) local n = {} for _, w in ipairs(r.warnings or {}) do if w:find("reached the error handler", 1, true) then n[#n + 1] = w end end return n end
test("an error that reaches the default handler is a warning at every level, and the step still passes (#409)", function()
    for _, lv in ipairs({ 5, 8, 9 }) do
        local r, s = at(lv, function()
            xpcall(function() error("boom409", 0) end, geterrorhandler())
            xpcall(function() error("viaxpcall409", 0) end, geterrorhandler())
            if lv == 9 then CallErrorHandler("called409") end
        end)
        local w = handled(r)
        if lv < 9 then T.eq(#w, 0, "level " .. lv .. " keeps main's report: no handler warning")
        else
            T.ok(#w >= 2, "level " .. lv .. ": " .. #w)
            T.ok(table.concat(w, "\n"):find("viaxpcall409", 1, true), "xpcall")
        end
    end
end)
test("CallErrorHandler calls the current handler; an addon's own handler gets it and nothing is warned (#409)", function()
    local seen
    local r, s = at(9, function() seterrorhandler(function(e) seen = e; return "h" end); return CallErrorHandler("mine409") end)
    T.eq(seen, "mine409")
    T.eq(#handled(r), 0)
    T.ok(s.ok, tostring(s.detail))
end)
-- === end of fix/l9-409 ===

-- === fix/l9-409 (cont.): secure handlers (#408) and template children of an intrinsic type ===
test("level 9: a SecureHandler*Template frame has SetFrameRef, Execute, WrapScript and UnwrapScript; level 8 keeps none (#408)", function()
    local function f()
        local a = CreateFrame("Frame", "CT408A", UIParent, "SecureHandlerStateTemplate")
        local b = CreateFrame("Button", "CT408B", UIParent, "SecureActionButtonTemplate")
        a:SetFrameRef("other", b)
        a:Execute([[ local o = self:GetFrameRef("other"); o:SetAttribute("hit", "x"); count = (count or 0) + 1; seen = count ]])
        a:Execute([[ owner:SetAttribute("count", count) ]])
        a:SetAttribute("_onstate-foo", [[ self:SetAttribute("seen", newstate .. stateid) ]])
        a:SetAttribute("state-foo", "on")
        a:WrapScript(b, "OnClick", [[ return false ]], [[ owner:SetAttribute("post", message) ]])
        local clicked = 0
        local h, pre = a:UnwrapScript(b, "OnClick")
        return tostring(b:GetAttribute("hit")), a:GetAttribute("seen"), a:GetAttribute("count"), h == nil and "nowrap" or "wrapped"
    end
    local d9, r9 = ok(9, f, FOREVER)
    T.eq(d9, "returned [x, onfoo, 1, wrapped]")
    T.eq(#handled(r9), 0)
    local _, s8 = at(8, f, FOREVER)
    T.ok(not s8.ok and tostring(s8.detail):find("SetFrameRef", 1, true), tostring(s8.detail))
end)

test("level 9: a wrapped click runs the pre snippet, can block the handler, and an unwrap restores it (#408)", function()
    local d = ok(9, function()
        local a = CreateFrame("Frame", "CT408H", UIParent, "SecureHandlerBaseTemplate")
        local b = CreateFrame("Button", "CT408C", UIParent, "SecureActionButtonTemplate")
        local ran = 0
        b:SetScript("OnClick", function() ran = ran + 1 end)
        a:WrapScript(b, "OnClick", [[ if button == "RightButton" then return false end ]])
        b:GetScript("OnClick")(b, "LeftButton", false)
        b:GetScript("OnClick")(b, "RightButton", false)
        local header, pre = a:UnwrapScript(b, "OnClick")
        b:GetScript("OnClick")(b, "RightButton", false)
        return ran, header == a, pre ~= nil
    end, FOREVER)
    T.eq(d, "returned [2, true, true]")
end)

test("level 9: a snippet error goes to the error handler as a warning and the caller goes on (#408)", function()
    local d, r = ok(9, function()
        local a = CreateFrame("Frame", "CT408E", UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ nosuchfunction() ]])
        return "went on"
    end, FOREVER)
    T.eq(d, "returned [went on]")
    T.eq(#handled(r), 1)
end)

test("level 9: SetFrameRef is refused in combat and for a frame that is no frame (#408)", function()
    local d = ok(9, function()
        local a = CreateFrame("Frame", "CT408F", UIParent, "SecureHandlerBaseTemplate")
        local ok1, e1 = pcall(a.SetFrameRef, a, "x", "notaframe")
        return tostring(ok1), tostring(e1):find("Invalid reference frame", 1, true) and "invalid" or tostring(e1)
    end, FOREVER)
    T.eq(d, "returned [false, invalid]")
end)

test("level 9: SetAttributeNoHandler sets the attribute and runs no script (#408)", function()
    local d = ok(9, function()
        local f = CreateFrame("Frame", "CT408N", UIParent)
        local n = 0
        f:SetScript("OnAttributeChanged", function() n = n + 1 end)
        f:SetAttributeNoHandler("k", 5)
        return f:GetAttribute("k"), n
    end, FOREVER)
    T.eq(d, "returned [5, 0]")
end)

test("level 9: UIDropDownMenuTemplate has its Button child; level 8 keeps the old entry (#408)", function()
    local function f()
        CreateFrame("Frame", "CT408D", UIParent, "UIDropDownMenuTemplate")
        local b = _G.CT408DButton
        return b ~= nil and b.GetObjectType ~= nil, b and b:GetObjectType()
    end
    local d9 = ok(9, f, FOREVER)
    T.ok(d9:find("true", 1, true), d9)
    local _, s8 = at(8, f, FOREVER)
    T.ok(s8.ok and tostring(s8.detail):find("returned [false", 1, true), tostring(s8.detail))
end)
-- === end of fix/l9-409 (cont.) ===
-- === feat/l9-undoc: undocumented globals (wiki signatures, tools/clients/undocumented-returns.json) ===
test("level 9: an undocumented number answers its typed default, level 8 answers nothing (feat/l9-undoc)", function()
    local function f() return GetParryChance(), GetCritChance() end
    T.eq(ok(9, f), "returned [0, 0]")
    T.eq(ok(8, f), "returned [nil]")
end)

test("level 9: an undocumented function the wiki lists with no return counts as answered, marked defaulted (feat/l9-undoc)", function()
    local _, r = ok(9, function() return AcceptDuel() end)
    local found
    for _, e in ipairs(r.emptyCalls or {}) do if e.name == "AcceptDuel" then found = e end end
    T.ok(found and found.defaulted, "defaulted entry")
end)

test("level 9: an undocumented lookup by index or by id stays a stub, so a loop that reads until nil ends (feat/l9-undoc)", function()
    T.eq(ok(9, function() return GetLootSlotLink(1), GetAchievementInfo and GetAchievementInfo(5) end), "returned [nil, nil]")
end)

test("level 9: a naked idle character has no gear, no auras, no quests, no form and no gold (feat/l9-undoc)", function()
    local function f()
        return GetInventoryItemLink("player", 16), GetInventoryItemID("player", 16), GetInventoryItemTexture("player", 16),
            UnitAura("player", 1), GetNumQuestLogEntries(), GetShapeshiftForm(), GetNumShapeshiftForms(), GetMoney()
    end
    T.eq(ok(9, f), "returned [nil, nil, nil, nil, 0, 0, 0, 0]")
end)

test("level 9: CombatLogGetCurrentEventInfo answers the payload of the last combat log event a hook fired (feat/l9-undoc)", function()
    local function f(ctx)
        local before = { CombatLogGetCurrentEventInfo() }
        ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", 1, "SPELL_DAMAGE", false, "guid")
        local a, b, c, d = CombatLogGetCurrentEventInfo()
        return #before, a, b, c, d
    end
    T.eq(ok(9, f), "returned [0, 1, SPELL_DAMAGE, false, guid]")
end)

test("level 9: an undocumented nilable value stays nil: the first return of UnitSelectionColor is a number, a link is not (feat/l9-undoc)", function()
    T.eq(ok(9, function() return UnitSelectionColor("player") end), "returned [0, 0, 1, 1]") -- the measured Era answer (tools/clients/measured-values.json)
end)

test("the undocumented data file reads in the shape the harness expects", function()
    local u = H.undocumentedReturns("era")
    T.same(u.returns.GetMoney, { { "number", false } })
    T.ok(u.voids.CloseLoot, "a function with no return is a void")
    T.ok(u.voids.GetLootSlotLink == nil, "an index lookup stays a stub")
    T.ok(u.voids.GetInventoryItemLink, "a function whose returns can all be nil answers nothing")
    T.ok(not u.voids.GetMoney, "a number that cannot be nil is typed")
    T.same(u.args.GetLootSlotLink, { { "index", "number" } })
    T.eq(#H.undocumentedReturns("nothing").returns, 0)
end)
-- === end of feat/l9-undoc ===

-- === AllowLoadGameType on each client (fix/l9-406) ===
test("AllowLoadGameType: Forever reads camelot, forever and mainline but not standard; the companion TOC loads what the wiki says (#406)", function()
    local toc = assert(io.open("tools/ctprobe/CTProbeGameType/CTProbeGameType_Camelot.toc")):read("*a")
    local function loaded(client)
        local set = {}
        for line in toc:gmatch("[^\r\n]+") do
            if line:find("^Types") then
                local kept = H.tocLine(line, client)
                if kept then set[line:match("Types\\(%a+)%.lua")] = true end
            end
        end
        return set
    end
    local f = loaded("forever")
    for _, k in ipairs({ "camelot", "forever", "mainline", "notstandard", "nosuchtype" }) do T.ok(f[k], "forever loads " .. k) end
    for _, k in ipairs({ "standard", "classic", "vanilla", "tbc", "wrath", "cata", "mists" }) do T.ok(not f[k], "forever skips " .. k) end
    local e = loaded("era")
    for _, k in ipairs({ "classic", "vanilla", "notstandard", "nosuchtype" }) do T.ok(e[k], "era loads " .. k) end
    for _, k in ipairs({ "standard", "forever", "camelot", "mainline", "tbc" }) do T.ok(not e[k], "era skips " .. k) end
end)
test("AllowLoadGameType: a file for standard only is skipped on Forever (the DBM LibKeystone line)", function()
    T.eq(H.tocLine("Libs\\LibKeystone\\LibKeystone.lua [AllowLoadGameType standard]", "forever"), nil)
end)
-- === end of AllowLoadGameType ===

-- === lower-case <script> and <include> in XML (fix/l9-406) ===
-- DBM's LibLatency.xml and LibDurability.xml are written <script file=...>; DBM-Core needs both libraries, and the game loads them.
test("level 9: <ui>, <script> and <include> in lower case load their files; level 8 skips them", function()
    local f = function() return L9LOWER end
    T.eq(ok(9, f, FX .. "L9LowerXml/L9LowerXml_Vanilla.toc"), "returned [11]")
    T.eq(ok(8, f, FX .. "L9LowerXml/L9LowerXml_Vanilla.toc"), "returned [nil]")
end)
-- === end of lower-case XML tags ===

-- === ButtonGroup (fix/l9-406) ===
test("level 9: CreateRadioButtonGroup selects one button at a time and fires Selected and Unselected; level 8 answers nothing", function()
    local f = function()
        local g = CreateRadioButtonGroup()
        local a, b = CreateFrame("Button"), CreateFrame("Button")
        for _, x in ipairs({ a, b }) do -- a template button: the mixin and its OnClick
            for k, v in pairs(SelectableButtonMixin) do x[k] = v end
            x:SetScript("OnClick", x.OnClick)
        end
        g:AddButton(a); g:AddButton(b)
        local log = {}
        g:RegisterCallback("Selected", function(_, btn, i) log[#log + 1] = "S" .. i end)
        g:RegisterCallback("Unselected", function(_, btn, i) log[#log + 1] = "U" .. i end)
        g:SelectAtIndex(1); g:SelectAtIndex(2)
        a:GetScript("OnClick")(a) -- a click on the first button selects it
        local before = #g:GetSelectedButtons()
        a:GetScript("OnClick")(a) -- the selected button cannot be deselected in a radio group
        return table.concat(log, ",") .. " n=" .. before .. "/" .. #g:GetSelectedButtons() .. " " .. tostring(g:GetButtonIndex(b))
    end
    T.eq(ok(9, f), "returned [S1,U1,S2,U2,S1 n=1/1 2]")
    local _, s = at(8, f)
    T.ok(not (s.detail or ""):find("S1", 1, true), "level 8 keeps the stub")
end)
-- === end of ButtonGroup ===

-- === $parent in a CreateFrame name (fix/l9-406) ===
test("level 9: CreateFrame fills in $parent from the nearest named ancestor; level 8 keeps the literal name", function()
    local f = function()
        local top = CreateFrame("Frame", "L9Top", UIParent)
        local wrap = CreateFrame("Frame", nil, top)
        local child = CreateFrame("ScrollFrame", "$parentBox", wrap)
        local fs = child:CreateFontString("$parentText", "OVERLAY")
        return tostring(child:GetName()) .. " " .. type(_G.L9TopBox) .. " " .. type(_G["$parentBox"]) .. " " .. tostring(_G.L9TopBoxText == fs)
    end
    T.eq(ok(9, f), "returned [L9TopBox table nil true]")
    T.eq(ok(8, f), "returned [$parentBox nil table false]")
end)
-- === end of $parent ===
-- feat/ctprobe-shapes: the harvested items (tools/recordings/<client>-items.json) reach env.data.items, the shape the level 9 loaded item names read.
test("feat/ctprobe-shapes: H.harvestData reads <client>-items.json beside maps and spells", function()
    local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
    local f = assert(io.open(dir .. "/era-items.json", "w")); f:write('{"format":1,"client":"era","build":"1","items":{"6948":{"name":"Hearthstone","icon":134414}}}'); f:close()
    local data = H.harvestData("era", { dir })
    T.eq(data.items[6948].name, "Hearthstone"); T.eq(data.items[6948].icon, 134414)
    os.execute("rm -rf " .. dir)
end)


-- === fix/l9-idle2: idle character's money, channels, spellbook, currency; ItemButton regions; ChatFrame hash tables; ScrollFrame pan extent ===
test("level 9: GetMoneyString builds the gold, silver and copper texture string; level 8 answers nothing", function()
    local function f()
        return GetMoneyString(1234567, true), GetMoneyString(0), GetMoneyString(0, false, false, true), GetMoneyString(100000000, true, true)
    end
    local d = ok(9, f, FOREVER)
    T.ok(d:find("123|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 45|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 67|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t", 1, true), d)
    T.ok(d:find("0|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t, 0|TInterface\\MoneyFrame\\UI-GoldIcon", 1, true), d) -- zero: copper alone, then gold
    T.eq((ok(8, function() return GetMoneyString(1234567, true) end, FOREVER)), "returned []")
end)

test("level 9: GetMoneyString separates thousands of gold with commas", function()
    local d = ok(9, function() return (GetMoneyString(12345670000, true):match("^([%d,]+)|T")) end, FOREVER)
    T.eq(d, "returned [1,234,567]")
end)

test("level 9: an idle character has no channel and no currency; level 8 answers nothing", function()
    local f = function() return GetNumDisplayChannels(), GetCurrencyListSize and GetCurrencyListSize() end
    T.eq(ok(9, f, ERA), "returned [0, 0]")
    T.eq(ok(8, f, ERA), "returned [nil, nil]")
end)

test("level 9: a spell the idle character has not learned is in no spellbook slot", function()
    local f = function() return C_SpellBook.FindSpellBookSlotForSpell(1234) == nil end
    T.eq(ok(9, f, FOREVER), "returned [true]")
end)

test("level 9: an ItemButton has the icon, Count and overlay regions of Blizzard's template; level 8 has none", function()
    local f = function()
        local b = CreateFrame("ItemButton", "CTL9Item", UIParent)
        local t = { type(b.icon), type(b.Count), type(b.IconBorder), type(b.IconOverlay2), type(b.searchOverlay) }
        if type(b.icon) == "table" then b.icon:SetAlpha(1) end
        return table.concat(t, ","), tostring(CTL9ItemIconTexture == b.icon)
    end
    T.eq(ok(9, f, FOREVER), "returned [table,table,table,table,table, true]")
    local d = ok(8, f, FOREVER)
    T.ok(not d:find("^returned %[table,"), d)
end)

test("level 9: an ItemButton made with an addon template keeps its icon region", function()
    local f = function()
        local b = CreateFrame("ItemButton", nil, UIParent, "BackdropTemplate")
        return type(b.icon)
    end
    T.eq(ok(9, f, FOREVER), "returned [table]")
end)

test("level 9: hash_ChatTypeInfoList maps a slash command's upper-case text to its key, hash_EmoteTokenList an emote", function()
    local f = function()
        return type(hash_ChatTypeInfoList), hash_ChatTypeInfoList["/S"], type(hash_EmoteTokenList), type(hash_SlashCmdList), next(hash_SlashCmdList) == nil
    end
    local d = ok(9, f, FOREVER)
    T.eq(d, "returned [table, SAY, table, table, true]")
    T.eq(ok(8, function() return type(hash_ChatTypeInfoList) end, FOREVER), "returned [nil]")
end)

test("level 9: a ScrollFrameTemplate frame has a ScrollBar, GetPanExtent (30) and SetPanExtent; level 8 has no SetPanExtent", function()
    local f = function()
        local s = CreateFrame("ScrollFrame", nil, UIParent, "ScrollFrameTemplate")
        local first = s:GetPanExtent()
        s:SetPanExtent(7)
        return type(s.ScrollBar), first, s:GetPanExtent()
    end
    T.eq(ok(9, f, FOREVER), "returned [table, 30, 7]")
    local _, s8 = at(8, f, FOREVER)
    T.ok(not s8.ok, "level 8 raises")
end)

test("level 9: every frame carries [0], its userdata handle", function()
    local f = function() return type(CreateFrame("Frame")[0]), type(UIParent:CreateTexture()[0]) end
    T.eq(ok(9, f, FOREVER), "returned [userdata, userdata]")
    T.eq(ok(8, f, FOREVER), "returned [nil, nil]")
end)

test("level 9: a census frame's key that ends in Button is a child button, not a method", function()
    local f = function() return type(WorldMapFrame.BorderFrame.CloseButton) end
    T.eq(ok(9, f, FOREVER), "returned [table]")
end)

-- fix/l9-idle2 (cont.): animation groups, nine-slice panels, quest info, world map fields, secure drivers, widget metatables
test("level 9: an animation group keeps whether it plays; level 8 answers a frame", function()
    local f = function()
        local g = UIParent:CreateAnimationGroup()
        local log = {}
        g:SetScript("OnPlay", function() log[#log + 1] = "play" end)
        g:SetScript("OnFinished", function(_, requested) log[#log + 1] = "fin" .. tostring(requested) end)
        local a = tostring(g:IsPlaying())
        g:Play()
        local b = tostring(g:IsPlaying())
        g:Stop()
        local c = tostring(g:IsPlaying())
        g:Play(); g:Pause()
        local d = tostring(g:IsPaused())
        g:Finish()
        return a .. "," .. b .. "," .. c .. "," .. d .. "," .. tostring(g:IsDone()) .. " " .. table.concat(log, ",")
    end
    T.eq(ok(9, f, FOREVER), "returned [false,true,false,true,true play,fintrue,play,finfalse]")
    T.eq(ok(8, function() local g = UIParent:CreateAnimationGroup(); g:Play(); return tostring(g:IsPlaying()) end, FOREVER), "returned [false]")
end)

test("level 9: the XML reader keeps an AnimationGroup and its animations as children only when asked", function()
    local X = dofile("tests/fake_xml.lua")
    local xml = [[<Ui><Button name="B" virtual="true"><Animations><AnimationGroup parentKey="flashAnim"><Alpha parentKey="a1"/><Alpha/></AnimationGroup></Animations></Button></Ui>]]
    local function kids(on)
        local d = X.items(X.parse(xml), nil, on)[1].def
        return d.children
    end
    T.eq(#kids(false), 0)
    T.eq(X.animations, nil, "no module flag: the argument decides")
    local c = kids(true)
    T.eq(#c, 1); T.eq(c[1].type, "AnimationGroup"); T.eq(c[1].parentKey, "flashAnim"); T.eq(#c[1].children, 2); T.eq(c[1].children[1].parentKey, "a1")
end)

test("level 9: Blizzard's ContainerFrameItemButtonTemplate has flashAnim and newitemglowAnim (era)", function()
    local f = function()
        local b = CreateFrame("Button", "CTL9Cont", UIParent, "ContainerFrameItemButtonTemplate")
        local before = tostring(b.flashAnim and b.flashAnim:IsPlaying())
        b.flashAnim:Play()
        return type(b.flashAnim), type(b.newitemglowAnim), before, tostring(b.flashAnim:IsPlaying())
    end
    T.eq(ok(9, f, ERA), "returned [table, table, false, true]")
    local d = ok(8, function() return type(CreateFrame("Button", "CTL9Cont", UIParent, "ContainerFrameItemButtonTemplate").flashAnim) end, ERA)
    T.ok(d ~= "returned [table]", d)
end)

test("level 9: a panel with a layout type makes its nine-slice pieces, so GetRegions is not nil", function()
    local f = function()
        local p = CreateFrame("Frame", nil, UIParent)
        p.layoutType = "TestLayout"
        local n = CreateFrame("Frame", nil, p, "NineSlicePanelTemplate")
        return tostring(select("#", n:GetRegions()) >= 9), type(n.TopLeftCorner), type(n.Center)
    end
    T.eq(ok(9, f, FOREVER), "returned [true, table, table]")
    local g = function() return tostring(CreateFrame("Frame", nil, UIParent, "NineSlicePanelTemplate"):GetRegions() == nil) end
    T.eq(ok(9, g, FOREVER), "returned [true]")
end)

test("level 9: an empty container slot has a quest info table with no quest", function()
    local f = function() local q = C_Container.GetContainerItemQuestInfo(0, 1); return tostring(q.isQuestItem), tostring(q.isActive), tostring(q.questID) end
    T.eq(ok(9, f, ERA), "returned [false, false, nil]")
end)

test("level 9: WorldMapFrame has questLogWidth 333 (forever), overlayFrames and a canvas scale of 1", function()
    local f = function() return tostring(WorldMapFrame.questLogWidth), type(WorldMapFrame.overlayFrames), tostring(WorldMapFrame:GetCanvasScale()) end
    T.eq(ok(9, f, FOREVER), "returned [333, table, 1]")
    local d = ok(8, function() return type(WorldMapFrame.questLogWidth) end, FOREVER)
    T.ok(d ~= "returned [number]", d)
end)

test("level 9: a secure snippet can call RegisterAttributeDriver on a frame handle", function()
    local f = function()
        local got
        local old = RegisterAttributeDriver
        RegisterAttributeDriver = function(frame, attr, values) got = { frame, attr, values } end
        local a = CreateFrame("Frame", "CTL9Drv", UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ RegisterAttributeDriver(self, "state-x", "[combat] a; b") ]])
        RegisterAttributeDriver = old
        return tostring(got and got[1] == a), got and got[2], got and got[3]
    end
    T.eq(ok(9, f, FOREVER), "returned [true, state-x, [combat] a; b]")
end)

test("level 9: a widget type's metatable __index lists every method, so next() sees SetWidth", function()
    local f = function()
        local idx = getmetatable(CreateFrame("Frame")).__index
        return tostring(type(idx) == "table" and rawget(idx, "SetWidth") ~= nil and rawget(idx, "SetPoint") ~= nil)
    end
    T.eq(ok(9, f, FOREVER), "returned [true]")
    T.eq(ok(8, f, FOREVER), "returned [false]")
end)
-- === end of fix/l9-idle2 (cont.) ===
-- === end of fix/l9-idle2 ===
-- === feat/l9-undoc2: more undocumented globals and the GameTooltip widget methods ===
test("level 9: UnitStat answers the base stats of the profile's level, level 8 answers nothing (feat/l9-undoc2)", function()
    local function f()
        local lvl = UnitLevel("player")
        local s1, e1, p1, n1 = UnitStat("player", 1)
        local s3 = UnitStat("player", 3)
        return lvl, s1, e1, p1, n1, s3 > 0, UnitStat("target", 1), UnitStat("player", 9)
    end
    local d = ok(9, f)
    local lvl = tonumber(d:match("returned %[(%d+),"))
    T.eq(d, ("returned [%d, %d, %d, 0, 0, true, nil]"):format(lvl, math.floor(23 + 1.5 * (lvl - 1)), math.floor(23 + 1.5 * (lvl - 1))))
    T.eq(ok(8, function() return UnitStat("player", 1) end), "returned []")
    T.eq(ok(9, function() return UnitDefense("player") end), "returned [300, 0]")
end)

test("level 9: an idle character has no new mail, no ready check, no title, no focus and no meta key (feat/l9-undoc2)", function()
    local function f()
        return HasNewMail(), IsMetaKeyDown(), GetCurrentKeyBoardFocus(), GetReadyCheckStatus("player"), UnitBuff("player", 1), UnitDebuff("player", 1),
            GetActiveTitle and GetActiveTitle(1), GetAvailableTitle and GetAvailableTitle(1), GetQuestLogSelection(), GetNumGuildBankTabs()
    end
    T.eq(ok(9, f), "returned [false, false, nil, nil, nil, nil, nil, nil, 0, 0]")
    T.eq(ok(8, function() return HasNewMail() end), "returned []")
end)

test("level 9: an undocumented action that returns nothing counts as answered (feat/l9-undoc2)", function()
    for _, name in ipairs({ "AbandonSkill", "AcceptTrade", "SetChatWindowAlpha" }) do
        local _, r = ok(9, function() return _G[name](1) end)
        local found
        for _, e in ipairs(r.emptyCalls or {}) do if e.name == name then found = e end end
        T.ok(found and found.defaulted, name .. " is a defaulted entry")
    end
end)

test("level 9: EnumerateFrames walks the frames in the order they were made and ends with nil (feat/l9-undoc2)", function()
    local function f()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        local f1, seenA, seenB, n = EnumerateFrames(), false, false, 0
        while f1 do
            n = n + 1
            if f1 == a then seenA = true elseif f1 == b then seenB = true end
            f1 = EnumerateFrames(f1)
        end
        return seenA, seenB, n >= 2, EnumerateFrames(b)
    end
    T.eq(ok(9, f), "returned [true, true, true, nil]")
    T.eq(ok(8, function() return EnumerateFrames() end), "returned []")
end)

test("level 9: undocumented list and string helpers answer tables and compares (feat/l9-undoc2)", function()
    withRealData()
    local function f()
        local parts = strsplittable(",", "a,b,c")
        local limited = strsplittable(",", "a,b,c", 2)
        local t = FillLocalizedClassList({})
        return #GetSpellPowerCost(133), #parts, parts[3], #limited, limited[2], strcmputf8i("ABC", "abc"), strcmputf8i("a", "b"), strcmputf8i("b", "a"),
            type(t), next(GetQuestsCompleted()), #GetCategoryList(), difftime(10, 4)
    end
    T.eq(ok(9, f), "returned [1, 3, c, 2, b,c, 0, -1, 1, table, nil, 0, 6]") -- GetSpellPowerCost(133): the recorded Era cost of Fireball
end)

local TIPSPELL = { mocks = { GetSpellInfo = { args = { 133 }, returns = { "Fireball" } } } }
test("level 9: GameTooltip:SetSpellByID fills the first line with the spell name and GetSpell answers name, id (feat/l9-undoc2)", function()
    local function f()
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        GameTooltip:SetSpellByID(133)
        local n, id = GameTooltip:GetSpell()
        local line, count, shown = GameTooltip:GetName() and _G[GameTooltip:GetName() .. "TextLeft1"]:GetText(), GameTooltip:NumLines(), GameTooltip:IsShown()
        GameTooltip:SetSpellByID(999999)
        return n, id, line, count, shown, GameTooltip:GetSpell(), GameTooltip:NumLines()
    end
    T.eq(ok(9, f, nil, TIPSPELL), "returned [Fireball, 133, Fireball, 1, true, nil, 0]")
end)

test("level 9: an empty slot, bag slot, action or aura shows nothing in the tooltip and GetUnit answers nil, nil (feat/l9-undoc2)", function()
    local function f()
        GameTooltip:SetText("old")
        local has = GameTooltip:SetInventoryItem("player", 16)
        local a = GameTooltip:NumLines()
        GameTooltip:SetText("old")
        GameTooltip:SetBagItem(0, 1)
        local b = GameTooltip:NumLines()
        GameTooltip:SetText("old")
        GameTooltip:SetAction(1)
        GameTooltip:SetText("old")
        GameTooltip:SetUnitAura("player", 1)
        GameTooltip:SetUnitBuffByAuraInstanceID("player", 1)
        GameTooltip:SetUnitDebuffByAuraInstanceID("player", 1)
        return has, a, b, GameTooltip:NumLines(), select("#", GameTooltip:GetUnit()), (GameTooltip:GetUnit())
    end
    T.eq(ok(9, f), "returned [false, 0, 0, 0, 2, nil]")
end)

test("level 9: GameTooltip keeps its padding and anchor type, appends to the title and fades out (feat/l9-undoc2)", function()
    local function f()
        local p0 = { GameTooltip:GetPadding() }
        GameTooltip:SetPadding(1, 2, 3, 4)
        local r, b, l, t = GameTooltip:GetPadding()
        local anchor0 = GameTooltip:GetAnchorType()
        GameTooltip:SetAnchorType("ANCHOR_CURSOR", 5, 6)
        local anchor1 = GameTooltip:GetAnchorType()
        GameTooltip:AppendText("x")
        local none = GameTooltip:NumLines()
        GameTooltip:SetText("Title")
        GameTooltip:AppendText(" (rank 2)")
        GameTooltip:AddLine("body")
        GameTooltip:AddTexture("icon")
        local title = _G[GameTooltip:GetName() .. "TextLeft1"]:GetText()
        GameTooltip:FadeOut()
        return #p0, r, b, l, t, anchor0, anchor1, none, title, GameTooltip:IsShown()
    end
    T.eq(ok(9, f), "returned [4, 1, 2, 3, 4, ANCHOR_NONE, ANCHOR_CURSOR, 0, Title (rank 2), false]")
end)

test("level 9: SetOwner sets the anchor type of the tooltip (feat/l9-undoc2)", function()
    T.eq(ok(9, function() GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT"); return GameTooltip:GetAnchorType() end), "returned [ANCHOR_RIGHT]")
end)

test("level 8: the GameTooltip widget methods keep answering as stub widgets (feat/l9-undoc2)", function()
    T.eq(ok(8, function() return type(GameTooltip:GetSpell()), type(GameTooltip:SetInventoryItem("player", 1)) end), "returned [table, table]")
end)
-- === end of feat/l9-undoc2 ===
-- === census frames: fields and nested keys from Blizzard's source (fix/l9-399) === #399
test("fix/l9-399 level 9: SkillsFrame.SkillDetailFrame has the rowPools its OnLoad makes; level 8 has none", function()
    local function f()
        local d = SkillsFrame.SkillDetailFrame
        local n = 0
        for _ in d.rowPools:EnumerateActiveByTemplate("CharacterFrameSidePaneCategoryTemplate") do n = n + 1 end
        return type(d.rowPools), n, d.layoutIndex
    end
    local detail = ok(9, f, FOREVER)
    T.ok(detail:find("table, 0", 1, true), detail)
    T.eq(ok(8, function() return type(SkillsFrame.SkillDetailFrame.rowPools) end, FOREVER), "returned [function]")
end)

test("fix/l9-399 level 9: a parentKey chain of the XML is real frames and regions of their type", function()
    T.eq(ok(9, function()
        local d = SkillsFrame.SkillDetailFrame
        return d.Content:GetObjectType(), d.Title:GetObjectType(), d.Divider:GetObjectType(), d.Description.ScrollBox:GetObjectType()
    end, FOREVER), "returned [Frame, FontString, Texture, Frame]")
end)

test("fix/l9-399: a frame pool collection has CreatePool, HasPool and the by-template calls of Pools.lua", function()
    T.eq(ok(9, function()
        local c = CreateFramePoolCollection()
        c:CreatePool("Frame", UIParent, nil)
        local n = 0
        for _ in c:EnumerateActiveByTemplate("NoSuchTemplate") do n = n + 1 end
        c:ReleaseAllByTemplate("NoSuchTemplate")
        local f = c:Acquire(nil)
        return n, c:GetNumActive(), type(f)
    end), "returned [0, 1, table]")
end)

test("fix/l9-399 level 9: frame.CloseButton is a key, not a method, and GetChildren leaves out a guessed key", function()
    T.eq(ok(9, function()
        local f = SkillsFrame
        local before = f:GetNumChildren()
        local cb, sb = f.CloseButton, f.SearchBox
        return type(cb), type(sb), f:GetNumChildren() == before
    end, FOREVER), "returned [table, table, true]")
    T.eq(ok(8, function() return type(SkillsFrame.CloseButton) end, FOREVER), "returned [function]")
end)

test("fix/l9-399: SetParent moves a frame in GetChildren", function()
    T.eq(ok(9, function()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        local c = CreateFrame("Frame", nil, a)
        local x = a:GetNumChildren()
        c:SetParent(b)
        return x, a:GetNumChildren(), b:GetNumChildren(), select(1, b:GetChildren()) == c
    end), "returned [1, 0, 1, true]")
end)

test("fix/l9-399 level 9: GetParent of a census frame is its XML parent or the census frame it is named after", function()
    T.eq(ok(9, function() return rawequal(ChatFrame2EditBox:GetParent(), ChatFrame2), rawequal(AddFriendFrame:GetParent(), UIParent) end, FOREVER), "returned [true, true]")
    T.eq(ok(8, function() return ChatFrame2EditBox:GetParent() == nil end, FOREVER), "returned [true]")
end)

test("fix/l9-399: frame-fields.json keeps format 1, a node is a type or { t, f, c }", function()
    local f = assert(io.open("tools/clients/frame-fields.json", "r"))
    local m = dofile("tests/harness.lua") and nil
    f:close()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
    local data = jns.Json.Decode(fh:read("*a")); fh:close()
    T.eq(data.format, 1)
    local node = data.clients.forever.SkillsFrame.c.SkillDetailFrame
    T.eq(type(node), "table")
    T.eq(node.f.rowPools[1], "CreateFramePoolCollection")
    T.eq(node.c.Content.f.spacing, 2)
    T.eq(data.clients.forever.SkillsFrame.c.ScrollBox ~= nil, true)
end)
-- === end of census frame fields ===
-- === Blizzard Lua ports, second batch (feat/l9-blizzlua) ===
-- CooldownFrame_*, SetDesaturation, SetRaidTargetIconTexture, difficulty colors, color and math helpers, drop-down toggling, the deprecated
-- action bar answers and the no-op hook targets. Level 8 keeps the stubs.
-- A name a client does not have is skipped for that client (a def goes in only where the client has the name); one client must run it.
local function helpers2(name, guard, fn, expect, old)
    test(name, function()
        local ran = 0
        for _, c in ipairs(HB) do
            local wrapped = function() if not rawget(_G, guard) then return "missing" end return fn() end
            local detail = ok(9, wrapped, c[2])
            if detail ~= "returned [missing]" then
                ran = ran + 1
                T.eq(detail, expect, c[1])
                if old ~= nil then T.eq((ok(8, fn, c[2])), old, c[1] .. " at level 8") end
            end
        end
        T.ok(ran > 0, "no client has " .. guard)
    end)
end

helpers("level 9: CooldownFrame_Set starts the cooldown and CooldownFrame_Clear clears it", function()
    local log = {}
    local f = { SetDrawEdge = function(_, e) log[#log + 1] = "edge" .. tostring(e) end, SetCooldown = function(_, s, d) log[#log + 1] = "cd" .. s .. "/" .. d end,
        Clear = function() log[#log + 1] = "clear" end }
    CooldownFrame_Set(f, 5, 10, 1, true)
    CooldownFrame_Set(f, 0, 10, 1)
    CooldownFrame_Clear(f)
    return table.concat(log, ",")
end, "returned [edgetrue,cd5/10,clear,clear]", "returned []")

helpers2("level 9: SetDesaturation and SetRaidTargetIconTexture set the texture", "SetDesaturation", function()
    local got = {}
    local t = { SetDesaturated = function(_, v) got.d = v end, SetTexCoord = function(_, ...) got.c = table.concat({ ... }, ",") end }
    SetDesaturation(t, true)
    SetRaidTargetIconTexture(t, 6)
    return got.d, got.c
end, "returned [true, 0.25,0.5,0.25,0.5]", "returned [nil, nil]")

helpers2("level 9: WrapTextInColorCode, CreateColorFromHexString, Wrap, MergeTable, GetClassAtlas", "WrapTextInColorCode", function()
    local c = CreateColorFromHexString("ff0000ff")
    local t = { a = 1 }
    MergeTable(t, { b = 2 })
    return WrapTextInColorCode("hi", "ffff0000"), c and c.r, c and c.b, c and c.a, Wrap(5, 4), Wrap(0, 4), t.b, GetClassAtlas("MAGE")
end, "returned [|cffff0000hi|r, 0, 1, 1, 1, 4, 2, classicon-MAGE]", "returned [nil, nil, nil, nil, nil, nil, nil]")

helpers2("level 9: SecondsToTimeAbbrev picks the unit and GetMoneyString joins the coins", "SecondsToTimeAbbrev", function()
    local a1, n1 = SecondsToTimeAbbrev(30)
    local a2, n2 = SecondsToTimeAbbrev(7200)
    local money = GetMoneyString(10203) or ""
    return n1, n2, money:find("1|T", 1, true) ~= nil and money:find("2|T", 1, true) ~= nil and money:find("3|T", 1, true) ~= nil, (GetMoneyString(0, false, false, true) or ""):find("0|T", 1, true) ~= nil
end, "returned [30, 2, true, true]", "returned [nil, nil, false, false]")

helpers2("level 9: the difficulty colors follow the level gap", "GetRelativeDifficultyColor", function()
    local imp = GetRelativeDifficultyColor(10, 15)
    local very = GetRelativeDifficultyColor(10, 13)
    local diff = GetRelativeDifficultyColor(10, 10)
    local triv = GetRelativeDifficultyColor(60, 1)
    local c1, c2 = GetQuestDifficultyColor(1), GetCreatureDifficultyColor(1)
    return imp == QuestDifficultyColors.impossible, very == QuestDifficultyColors.verydifficult, diff == QuestDifficultyColors.difficult,
        triv == QuestDifficultyColors.trivial, c1 ~= nil and c2 ~= nil
end, "returned [true, true, true, true, true]", "returned [false, false, false, false, false]")

helpers2("level 9: ToggleDropDownMenu opens a menu and fills its buttons, a second call closes it, CloseDropDownMenus closes it", "ToggleDropDownMenu", function()
    local menu = CreateFrame("Frame")
    menu.initialize = function(_, level) UIDropDownMenu_AddButton({ text = "One", value = 1 }, level) end
    ToggleDropDownMenu(1, nil, menu)
    local open, count = UIDROPDOWNMENU_OPEN_MENU == menu, menu.dropDownButtons and #menu.dropDownButtons[1]
    ToggleDropDownMenu(1, nil, menu)
    local closed = UIDROPDOWNMENU_OPEN_MENU == nil
    ToggleDropDownMenu(1, nil, menu)
    CloseDropDownMenus()
    return open, count, closed, UIDROPDOWNMENU_OPEN_MENU == nil
end, "returned [true, 1, true, true]", "returned [false, nil, true, true]")

helpers2("level 9: an idle character has no action, no weapon enchant and no encounter", "HasAction", function()
    local usable, nomana = IsUsableAction(1)
    return HasAction(1), usable, nomana, GetActionTexture(1), GetActionCount(1), IsActionInRange(1), GetBonusBarOffset(), IsEncounterInProgress()
end, "returned [false, false, false, nil, 0, nil, 0, false]", "returned [nil, nil, nil, nil, nil, nil, nil]")

helpers2("level 9: hook targets and SetItemRef answer without opening anything", "SetItemRef", function()
    ContainerFrameItemButton_OnClick({}, "LeftButton")
    SetItemRef("item:6948", "|Hitem:6948|h[Hearthstone]|h", "LeftButton")
    ToggleCharacter("PaperDollFrame")
    local ran
    RunNextFrame(function() ran = true end)
    return ran, ChatEdit_GetActiveWindow(), HandleModifiedItemClick("x"), type(MergeTable)
end, "returned [nil, nil, false, function]", "returned [nil, nil, nil, function]")

test("level 9: GetWeaponEnchantInfo answers false for each slot in forever", function()
    T.eq(ok(9, function() return select("#", GetWeaponEnchantInfo()), (GetWeaponEnchantInfo()) end, FOREVER), "returned [12, false]")
end)
-- === end of Blizzard Lua ports, second batch ===

-- === fix/l9-last: ScrollFrame scroll child, restricted tables, restricted-environment functions, UnitNameUnmodified ===
test("fix/l9-last level 9: a census ScrollFrame answers GetScrollChild with its XML ScrollChild frame, level 8 with nothing", function()
    local function f()
        local c = ItemTextScrollFrame:GetScrollChild()
        return c ~= nil and c:GetName(), c ~= nil and rawequal(c:GetParent(), ItemTextScrollFrame)
    end
    T.eq(ok(9, f, FOREVER), "returned [ItemTextPageScrollChild, true]")
    T.eq(ok(8, function() return ItemTextScrollFrame:GetScrollChild() == nil end, FOREVER), "returned [true]")
    T.eq(ok(9, function()
        local other = CreateFrame("Frame")
        ItemTextScrollFrame:SetScrollChild(other)
        return rawequal(ItemTextScrollFrame:GetScrollChild(), other)
    end, FOREVER), "returned [true]")
end)

test("fix/l9-last: frame-fields.json records the ScrollChild name (s), also for a ScrollFrame nested in another frame", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
    local data = jns.Json.Decode(fh:read("*a")); fh:close()
    T.eq(data.format, 1)
    T.eq(data.clients.forever.ItemTextScrollFrame.s, "ItemTextPageScrollChild")
    T.eq(data.clients.forever.ItemTextScrollFrame.t, "ScrollFrame")
    T.eq(data.clients.era.QuestLogDetailScrollFrame.s, "QuestLogDetailScrollChildFrame")
end)

test("fix/l9-last: a ScrollBar answers GetTrack and GetThumb from its Track and Thumb keys", function()
    T.eq(ok(9, function()
        local bar = CreateFrame("Frame")
        bar.Track = CreateFrame("Frame"); bar.Track.Thumb = CreateFrame("Frame")
        for k, v in pairs(ScrollBarMixin) do bar[k] = v end
        return rawequal(bar:GetTrack(), bar.Track), rawequal(bar:GetThumb(), bar.Track.Thumb)
    end, FOREVER), "returned [true, true]")
end)

local function snippet(body)
    local f = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
    f:Execute(body)
    return f, GetManagedEnvironment(f)
end

test("fix/l9-last level 9: newtable() makes a restricted table, a userdata outside the environment and a table inside", function()
    T.eq(ok(9, function()
        local f, env = snippet("T = newtable(10, 20, 30); N = type(T); L = #T; S = strmatch('ab1', '%d')")
        return type(env.T), env.N, env.L, env.T[2], env.S, rtable.type(env.T)
    end, FOREVER), "returned [userdata, table, 3, 20, 1, table]")
end)

test("fix/l9-last level 9: restricted tables work with the restricted pairs, ipairs, next, unpack, wipe, insert and rtgsub", function()
    T.eq(ok(9, function()
        local f, env = snippet([[T = newtable("a", "b"); tinsert(T, "c"); local s = ""
            for i, v in ipairs(T) do s = s .. i .. v end
            for k in pairs(newtable(1)) do s = s .. "k" .. k end
            R = s .. select("#", unpack(T)) .. tostring(next(T) == 1)
            C = copytable(T); C[1] = "z"; W = wipe(newtable(1, 2))
            local map = newtable(); map.x = "1"; G = rtgsub("x-y", "%a", map)]])
        return env.R, env.T[1], env.C[1], rtable.next(env.W), env.G, type(env.C)
    end, FOREVER), "returned [1a2b3ck13true, a, z, nil, 1-y, userdata]")
end)

test("fix/l9-last level 9: a Ware-style handle writes into the restricted table it reads back (a table, not the function written)", function()
    T.eq(ok(9, function()
        local f, env = snippet("A = newtable(); A.inner = newtable(1)")
        local inner = env.A.inner
        return type(inner), inner[1]
    end, FOREVER), "returned [userdata, 1]")
end)

test("fix/l9-last: UnitNameUnmodified answers a non-nil realm cstring at level 9, nil at level 8", function()
    T.eq(ok(9, function() local n, r = UnitNameUnmodified("player"); return n, r end), "returned [Tester, ]")
    T.eq(ok(8, function() local n, r = UnitNameUnmodified("player"); return n, r end), "returned [Tester, nil]")
end)
-- === end of fix/l9-last ===
-- ==== feat/ctprobe-values: measured return values (tests/fake_measured.lua, tools/clients/measured-values.json) ====
-- The fixture names typed defaults (IsIndoors, UnitNumPowerBarTimers, ...): a state model (character-state: IsMounted, UnitArmor) keeps its answer.
local MV = "tests/fixtures/measured-values.json"
local function withMeasured(path)
    local old = package.loaded["checkthat.measuredValuesFile"]
    package.loaded["checkthat.measuredValuesFile"] = path
    T.finally(function() package.loaded["checkthat.measuredValuesFile"] = old end)
end

test("feat/ctprobe-values level 9: a typed default or a chosen answer becomes the measured one; level 8 keeps its answer", function()
    withMeasured(MV)
    local function f() return IsIndoors(), GetNumLanguages(), GetNumTitles(), IsOutdoors(), UnitCharacterPoints("player") end
    T.eq(ok(9, f), "returned [true, 3, 2, true, 10, 20, 30]")
    T.eq(ok(8, f), "returned [nil, nil, nil, nil]", "level 8 answers nothing for all but the first")
end)

test("feat/ctprobe-values level 9: the exact template answers, and a call after the template reads the nearest one", function()
    withMeasured(MV)
    T.eq(ok(9, function() return UnitNumPowerBarTimers("player") end), "returned [1234, xxxxx]", "a redacted string is x repeated")
    T.eq(ok(9, function() return UnitNumPowerBarTimers("party1") end), "returned [0]", "party1 is no template: the redacted string of another argument is never the answer, so the prior answer stays")
    T.eq(ok(9, function() return UnitNumPowerBarTimers("target") end), "returned []", "a template that answered nothing answers nothing")
    T.eq(ok(9, function() return IsIndoors("player") end), "returned [true]", "one argument more than the template: still the nearest")
    T.eq(ok(9, function() return UnitHasPowerType("player", 1) end), "returned [1]")
    T.eq(ok(9, function() return UnitHasPowerType("target", 1) end), "returned [1]", "the arguments of the nearest template are like")
    T.eq(ok(9, function() return UnitCharacterPoints("player", 1, 2, 3) end), "returned [0]", "three arguments too many: the answer from before")
end)

test("feat/ctprobe-values level 9: a state model keeps its answer (bags, quests, the character, the clock)", function()
    withMeasured(MV)
    T.eq(ok(9, function() return C_Container.GetContainerNumSlots(0) end), "returned [16]", "a typed bag count")
    T.eq(ok(9, function() return GetNumQuestLogEntries() end), "returned [0, 0]", "a chosen quest count")
    T.eq(ok(9, function() return UnitLevel("player") end), "returned [60]", "the idle character's level")
    T.ok(ok(9, function() return GetTime() ~= 99 end) == "returned [true]", "the virtual clock")
end)

test("feat/ctprobe-values level 9: a table answer is a new table for each call, and the client picks its own entry", function()
    withMeasured(MV)
    T.eq(ok(9, function()
        -- an id the item database lacks: the measured answer fills its answer of nothing (a known id keeps the database's answer)
        local a, b, c, d, e, f, g = C_Item.GetItemInfoInstant(424242)
        c[2].a[1] = 100
        local _, _, c2 = C_Item.GetItemInfoInstant(424242)
        return a, b, #c, c2[2].a[1], g.itemLevel, g.ENUM, d
    end), "returned [424242, xxxx, 2, 1, 5, true, nil]")
    T.eq(ok(9, function() return UnitNumPowerBarTimers("player") end, FOREVER), "returned [4321]", "Forever has its own measurement")
end)

test("feat/ctprobe-values level 9: a measured function is marked measured-values, a file without the client is ignored", function()
    withMeasured(MV)
    T.finally(H.snapshot()) -- the client built by hand must not stay in the process: the tests after it run through the runner
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true })
    T.eq(st.installedFrom["IsIndoors"], "measured-values")
    T.eq(st.installedFrom["UnitLevel"], "character-state") -- a state model keeps its answer
    T.eq(H.measuredValues("camelot"), nil, "no such client")
    withMeasured("tests/fixtures/no-such-file.json")
    T.eq(H.measuredValues("era"), nil, "no file: nothing measured")
    T.same(FAKE_MEASURED({ installedFrom = {}, generated = {} }, nil), {}, "no data installs nothing")
end)
-- === end of feat/ctprobe-values ===

-- fix/review-guess: a key, call or number default the model guessed is a run warning, once per name; level 8 has none
test("level 9: a typo on a census frame is a guessed warning, once per name (fix/review-guess)", function()
    local function f()
        local a = GameMenuFrame.Tilte
        local b = GameMenuFrame.Tilte
        local c = GameMenuFrame.NoSuchThing.Deeper.Deepest
        local n = GameMenuFrame:GetBogusCount() + 1
        GameMenuFrame:Layout()
        return n
    end
    local r = at(9, f, FOREVER)
    local seen, count = {}, 0
    for _, w in ipairs(r.warnings) do if w:find("^guessed: ") then seen[w] = (seen[w] or 0) + 1; count = count + 1 end end
    T.eq(seen["guessed: GameMenuFrame.Tilte is in no client data"], 1)
    T.eq(seen["guessed: GameMenuFrame.NoSuchThing is in no client data"], 1)
    T.eq(seen["guessed: GameMenuFrame.NoSuchThing.Deeper is in no client data"], 1)
    T.eq(seen["guessed: GameMenuFrame.NoSuchThing.Deeper.Deepest is in no client data"], 1)
    T.eq(seen["guessed: GameMenuFrame.GetBogusCount() is in no client data"], 1)
    T.ok(count >= 5, count)
end)

test("level 9: a call on a guessed frame is a guessed warning (fix/review-guess)", function()
    local r = at(9, function() GameMenuFrame.NoSuchThing() end, FOREVER)
    local hit
    for _, w in ipairs(r.warnings) do if w == "guessed: GameMenuFrame.NoSuchThing() is in no client data" then hit = true end end
    T.ok(hit, "call warned")
end)

test("level 8 makes no guessed warning, as on main (fix/review-guess)", function()
    local r = at(8, function() return GameMenuFrame.Tilte end, FOREVER)
    for _, w in ipairs(r.warnings) do T.ok(not w:find("^guessed:"), w) end
end)

-- === fix/review-secure: review findings on tests/fake_secure.lua ===
test("level 9: ChildUpdate and GetChildList reach every child, not the first only (review)", function()
    local d = ok(9, function()
        local a = CreateFrame("Frame", "CTRvA", UIParent, "SecureHandlerBaseTemplate")
        local kids = {}
        for i = 1, 3 do
            kids[i] = CreateFrame("Frame", "CTRvK" .. i, a, "SecureHandlerBaseTemplate")
            kids[i]:SetAttribute("_childupdate", [[ self:SetAttribute("got", "y") ]])
        end
        a:Execute([[ self:ChildUpdate("x", "m"); local t = newtable(); self:GetChildList(t); self:SetAttribute("n", #t) ]])
        return a:GetAttribute("n"), kids[1]:GetAttribute("got"), kids[2]:GetAttribute("got"), kids[3]:GetAttribute("got")
    end, FOREVER)
    T.eq(d, "returned [3, y, y, y]")
end)

test("level 9: a frame handle forwards only the methods RestrictedFrames.lua lists (review)", function()
    local function f()
        local a = CreateFrame("Frame", "CTRvF", UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ self:SetWidth(50); self:SetAttribute("m", tostring(self.RegisterEvent) .. tostring(self.SetScript) .. tostring(self.SetWidth ~= nil)) ]])
        return a:GetWidth(), a:GetAttribute("m")
    end
    T.eq(ok(9, f, FOREVER), "returned [50, nilniltrue]")
end)

test("level 9: a snippet with goto, which Lua 5.1 rejects, does not run (review)", function()
    local d, r = ok(9, function()
        local a = CreateFrame("Frame", "CTRvG", UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ self:SetAttribute("ran", "yes"); goto done; ::done:: ]])
        return tostring(a:GetAttribute("ran"))
    end, FOREVER)
    T.eq(d, "returned [nil]")
    T.eq(#handled(r), 1)
end)

test("level 9: a re-entrant snippet with the same body keeps its own environment and owner (review)", function()
    local d = ok(9, function()
        local a = CreateFrame("Frame", "CTRvE", UIParent, "SecureHandlerBaseTemplate")
        local b = CreateFrame("Frame", "CTRvE2", a, "SecureHandlerBaseTemplate")
        local body = [[ mark = owner:GetName()
            if self:GetName() == "CTRvE" then (self:GetChildren()):RunAttribute("body") end
            self:SetAttribute("mark", mark) ]]
        a:SetAttribute("body", body); b:SetAttribute("body", body)
        a:Execute(body)
        a:Execute([[ local h = owner; owner = "custom"; h:Run(""); self:SetAttribute("o", tostring(owner)) ]])
        return a:GetAttribute("mark"), b:GetAttribute("mark"), a:GetAttribute("o")
    end, FOREVER)
    T.eq(d, "returned [CTRvE, CTRvE2, custom]")
end)

test("level 9: the fake client's C_Widget is a copy; a table the test made keeps its fields (review)", function()
    local orig = { Marker = 1 }
    _G.C_Widget = orig
    local restore = H.snapshot()
    H.stubClient({ widgets = true, level8 = true, level9 = true, client = "forever" })
    local made = _G.C_Widget
    local during = { made ~= orig, made.Marker, type(made.IsFrameWidget) }
    restore()
    T.same(during, { true, 1, "function" })
    T.eq(_G.C_Widget, orig)
    T.eq(orig.IsFrameWidget, nil)
end)

test("level 8: a SecureHandler frame has no Execute (review, as on main)", function()
    T.eq(ok(8, function() return tostring(CreateFrame("Frame", "CTRv8", UIParent, "SecureHandlerBaseTemplate").Execute) end, FOREVER), "returned [nil]")
end)
-- === end of fix/review-secure ===
-- fix/review-defs: a function answered with nothing (or an empty list) on purpose reaches the answered-nothing report, marked defaulted
test("level 9: fake_defaults answers of nothing and of an empty list are in the answered-nothing report, marked defaulted", function()
    -- a tail call, as the existing typed-default test makes it: the report counts the runner frame as the caller
    local function reported(name, f, expect)
        local d, r = ok(9, f, FOREVER)
        T.ok(d:match(expect), d)
        local found
        for _, e in ipairs(r.emptyCalls or {}) do if e.name == name then found = e end end
        T.ok(found and found.defaulted, name)
    end
    reported("C_DeathInfo.GetCorpseMapPosition", function() return C_DeathInfo.GetCorpseMapPosition() end, "^returned %[%]$") -- C_AzeriteItem is modeled since feat/bar-capi
    reported("C_TaxiMap.GetAllTaxiNodes", function() return C_TaxiMap.GetAllTaxiNodes() end, "^returned %[table")
end)

test("level 9: H.level8 sources a fake_defaults nothing answer as '(nothing)' and a real answer plainly", function()
    local restore = H.snapshot() -- a client built here strips dofile and the like from _G: put them back
    local restore = H.snapshot() -- a client build hides the runner's globals; the tests after this one need them
    T.finally(restore)
    local restore = H.snapshot() -- a client made by hand hides globals the next test needs (feat/l9-charstate: a test follows it now)
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
        clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
    T.eq(st.installedFrom["C_DeathInfo.GetCorpseMapPosition"], "fake_defaults.lua (nothing)")
    T.eq(st.installedFrom["C_TaxiMap.GetAllTaxiNodes"], "fake_defaults.lua (nothing)")
    T.eq(st.installedFrom["GetNumDisplayChannels"], "fake_defaults.lua")
    restore()
end)

-- === review-core fixes ===
-- The XML file fallback: a file an XML names that is not beside it is looked for from the addon folder; that candidate stays inside the root too.
test("review-core: the XML fallback does not open a file outside the addons root through a .. path", function()
    local warnings = {}
    local files = assert(H.tocFiles(FX .. "L9Escape/L9Escape_Vanilla.toc", { root = FX:gsub("/$", ""), xml = true, xmlCaseless = true, l9 = true, warnings = warnings }))
    for _, f in ipairs(files) do T.ok(not tostring(type(f) == "table" and f.file or f):find("EscapeMe", 1, true), "loaded " .. tostring(f)) end
    T.ok(warnings[1] and warnings[1]:find("does not exist", 1, true), tostring(warnings[1]))
    T.ok(io.open("tests/fixtures/EscapeMe.lua"), "the file the .. path reaches exists, so only the check keeps it out")
end)

-- A parent chain that loops back: $parent stops at the first frame it meets again.
test("review-core level 9: a $parent name under a parent chain that loops back ends and takes no name from it", function()
    local f = function()
        local a = CreateFrame("Frame")
        local b = CreateFrame("Frame", nil, a)
        a:SetParent(b)
        local c = CreateFrame("Frame", "$parentLoopFx", a)
        return c:GetName()
    end
    T.eq(ok(9, f), "returned [LoopFx]")
end)

-- Item names: one call of the item function, its arity kept, no name for a quality, the placeholder reported as a default.
test("review-core level 9: a loaded item's name fallback calls the function once, skips GetItemQualityByID and is reported as a default", function()
    local st
    local function run(level, tail)
        local calls = 0
        local r = Runner.run({ toc = ERA, level = level, steps = { { hook = "t" } } }, { loaded = function(_, s) st = s end, hooks = { t = function()
            st.items.loaded[1006948] = true
            C_Item.GetItemNameByID = function() calls = calls + 1 end
            C_Item.GetItemQualityByID = function() calls = calls + 100 end
            C_Item.GetItemInfo = function() calls = calls + 10000 end
            st.gateItems("C_Item.GetItemNameByID"); st.gateItems("C_Item.GetItemQualityByID"); st.gateItems("C_Item.GetItemInfo")
            local name = C_Item.GetItemNameByID(1006948)
            local n = select("#", C_Item.GetItemQualityByID(1006948))
            local n2 = select("#", C_Item.GetItemInfo(1006948))
            if tail then return C_Item.GetItemNameByID(1006948) end -- a tail call: the report counts a call from the addon's side
            return name, n, n2, calls
        end } })
        return r, r.steps[#r.steps]
    end
    local r, s = run(9)
    T.ok(s.ok, tostring(s.detail))
    T.eq(s.detail, "returned [Item 1006948, 0, 1, 10101]")
    local found
    for _, e in ipairs(select(1, run(9, true)).emptyCalls or {}) do if e.name == "C_Item.GetItemNameByID" then found = e end end
    T.ok(found and found.defaulted, "the placeholder name is a default in the answered-nothing report")
    local _, s8 = run(8)
    T.eq(s8.detail, "returned [nil, 0, 0, 10101]") -- level 8 keeps main: no name, no default
end)

-- ctx.fire of the combat log event runs the level 4 check first
test("review-core level 9: ctx.fire of COMBAT_LOG_EVENT_UNFILTERED fails for a client without that event, as at level 8", function()
    local real = io.open
    H.stub(io, "open", function(p, ...)
        if type(p) == "string" and p:find("tools/events/era.json", 1, true) then
            local f = assert(real(p, "r")); local text = f:read("*a"); f:close()
            text = assert(text:gsub('"COMBAT_LOG_EVENT_UNFILTERED"%s*:%s*{[^}]*},?', ""), "the event is in the list")
            return { read = function() return text end, close = function() end }
        end
        return real(p, ...)
    end)
    for _, lv in ipairs({ 8, 9 }) do
        local _, s = at(lv, function(ctx) ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", 1, "SPELL_DAMAGE") end)
        T.ok(not s.ok and tostring(s.detail):find("the client has no event COMBAT_LOG_EVENT_UNFILTERED", 1, true), "level " .. lv .. ": " .. tostring(s.detail))
    end
end)

-- The error handler warning names the game's path, not a path on this machine
test("review-core: the handler warning gives the Interface/AddOns path of the addon's file at levels 8 and 9", function()
    T.eq(#handled(at(8, function() end, FX .. "L9Handler/L9Handler_Vanilla.toc")), 0, "level 8 keeps main's report")
    for _, lv in ipairs({ 9 }) do
        local r = at(lv, function() end, FX .. "L9Handler/L9Handler_Vanilla.toc")
        local w = handled(r)
        T.eq(#w, 1, "level " .. lv)
        T.ok(w[1]:find("boom-handler-fx", 1, true) and w[1]:find("Interface/AddOns/L9Handler/Handler.lua:1:", 1, true), w[1])
        T.ok(not w[1]:find("tests/fixtures", 1, true), w[1])
    end
end)

test("review-core level 8: CallErrorHandler is the census stub and answers nothing; level 9 calls the handler", function()
    local f = function() return select("#", CallErrorHandler("x")) end
    T.eq(ok(8, f), "returned [0]")
    local seen
    local _, s = at(9, function() seterrorhandler(function(e) seen = e; return "h" end); return CallErrorHandler("mine") end)
    T.eq(seen, "mine"); T.eq(s.detail, "returned [h]")
end)

-- A hook that calls LoadAddOn keeps the host's globals out of the addon's chunks and ADDON_LOADED handler; an addon that calls it keeps its own values
test("review-core level 9: a load-on-demand addon loaded by a hook or by a handler runs without the host's io, os and require", function()
    local seen = ok(9, function()
        local r1 = { C_AddOns.LoadAddOn("L9HostLodA") }
        local S = L9_HOST_SEEN
        return r1[1], S["L9HostLodA chunk"], S["L9HostLodA event"], S["L9HostLodB chunk"], S["L9HostLodB event"], L9_HOST_FFI_AFTER, type(io), type(require)
    end, FX .. "L9HostLoader/L9HostLoader_Vanilla.toc")
    T.eq(seen, "returned [true, nil/nil/nil, nil/nil/nil, nil/nil/nil, nil/nil/nil, addon's own, table, function]")
end)
-- A client built outside Runner.run (and not restored) strips dofile and loadfile from _G: the next run still starts, and its hidden globals come back
test("review-core: a run starts after a fake client removed dofile and loadfile, and leaves the hidden globals as it found them", function()
    local restore = H.snapshot()
    T.finally(restore)
    H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
        clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
    T.eq(rawget(_G, "dofile"), nil, "the setup removed dofile")
    local before = { io = rawget(_G, "io"), os = rawget(_G, "os"), require = rawget(_G, "require") }
    local _, s = at(9, function() return type(io), type(dofile) end)
    T.eq(s.detail, "returned [table, nil]") -- a hook is test code: it has the host's io; the client has no dofile
    -- the hidden names are the host's again after the run
    for _, n in ipairs({ "io", "os", "require" }) do T.ok(rawget(_G, n) == before[n], n .. " is back") end
end)
-- === end of review-core fixes ===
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
-- === feat/l9-charstate: the character state model (tests/fake_character.lua, ctx.character) ===
-- Each area: the idle answer, then the answer with a filled state, then the level 8 answer (ctx.character needs level 9).
local function J(...) local o = {}; for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end; return table.concat(o, "|") end
local function watch(...) -- a frame that records the events it gets
    local got = {}
    local f = CreateFrame("Frame")
    for _, ev in ipairs({ ... }) do f:RegisterEvent(ev) end
    f:SetScript("OnEvent", function(_, ev, ...) got[#got + 1] = J(ev, ...) end)
    return got
end
local function charError(spec, text)
    local _, s = at(9, function(ctx) ctx.character(spec) end, ERA)
    T.eq(s.ok, false)
    T.ok(tostring(s.detail):find(text, 1, true), tostring(s.detail))
end

test("level 9 character: the idle character is the same as before (no gear, empty bags, no group, no target)", function()
    T.eq(ok(9, function()
        return J(GetInventoryItemLink("player", 1), C_Container.GetContainerNumSlots(0), J(C_Container.GetContainerNumFreeSlots(0)), C_Container.GetContainerNumSlots(1),
            GetNumGroupMembers(), IsInGroup(), UnitExists("target"), UnitExists("player"), GetMoney(), J(GetNumQuestLogEntries()), GetNumSpellTabs(),
            UnitName("target"), IsInGuild(), GetNumFactions(), HasNewMail(), GetInboxNumItems(), GetCursorInfo(), GetNumSkillLines(), IsInInstance(),
            UnitName("player"), UnitHealth("player"), UnitHealth("target"), GetCursorPosition())
    end, ERA), "returned [nil|16|16|0|0|0|false|false|true|0|0|0|1|nil|false|0|false|0|nil|0|false|Tester|100|0|960|540]")
end)

test("level 9 character: every function the model answers is installed from character-state", function()
    local restore = H.snapshot()
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
        clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
    for _, name in ipairs({ "UnitExists", "UnitName", "UnitHealth", "GetInventoryItemLink", "C_Container.GetContainerItemInfo", "UnitAura", "GetQuestLogTitle",
        "GetSpellBookItemName", "GetActionInfo", "GetRaidRosterInfo", "GetFactionInfo", "GetSkillLineInfo", "GetInboxHeaderInfo", "GetGuildRosterInfo",
        "GetSpellCooldown", "GetCursorInfo", "GetInstanceInfo", "IsInGroup", "GetMoney" }) do
        T.eq(st.installedFrom[name], "character-state", name)
    end
    T.ok(st.character and st.character.set, "st.character")
    T.eq(st.installedFrom.GetCVar, "fake_defaults.lua (behavior)")
    restore()
end)

test("level 9 character: ctx.character needs level 9, and a bad area or item raises", function()
    local d8, s8 = at(8, function(ctx) ctx.character({ money = 1 }) end, ERA)
    T.eq(s8.ok, false)
    T.ok(tostring(s8.detail):find("needs offline level 9", 1, true), s8.detail)
    charError({ nonsense = 1 }, "unknown area nonsense")
    charError({ equipment = { [30] = 1 } }, "not an inventory slot")
    charError({ equipment = { [1] = "x" } }, "an item is an id")
    charError({ bags = { [0] = { slots = { [99] = 1 } } } }, "outside its 16 slots")
    charError({ group = { type = "guild", members = {} } }, "party")
    charError({ money = -1 }, "number of copper")
    charError({ auras = { player = { { spellId = 1 } } } }, "needs a name")
end)

test("level 9 character: equipment answers from the slots and fires its events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED")
        ctx.character({ equipment = { [1] = { id = 12640, quality = 4, durability = 30, maxDurability = 60, texture = 133070 }, [16] = 19019 } })
        local dur, max = GetInventoryItemDurability(1)
        return J(GetInventoryItemLink("player", 1), GetInventoryItemID("player", 1), GetInventoryItemTexture("player", 1), GetInventoryItemQuality("player", 1),
            dur, max, GetInventoryItemID("player", 16), GetInventoryItemLink("player", 2), GetInventoryItemID("target", 1), (GetInventorySlotInfo("HEADSLOT")),
            (GetRepairAllCost()), table.concat(got, ","))
    end, ERA), "returned [|cffa335ee|Hitem:12640:0:0:0:0:0:0:0:60:0:0:0:0:0:0|h[Lionheart Helm]|h|r|12640|133070|4|30|60|19019|nil|nil|1|300|PLAYER_EQUIPMENT_CHANGED|1|false,PLAYER_EQUIPMENT_CHANGED|16|false,UNIT_INVENTORY_CHANGED|player]")
end)

test("level 9 character: bags answer item info, free slots and counts, and fire BAG_UPDATE", function()
    T.eq(ok(9, function(ctx)
        local got = watch("BAG_UPDATE", "BAG_UPDATE_DELAYED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 20 }, [3] = { id = 2592, count = 5, quality = 1, bound = true } } },
            [1] = { size = 6, slots = { [2] = { id = 2589, count = 7, locked = true } } } }, equipment = { [15] = 2589 } })
        local info, one = C_Container.GetContainerItemInfo(0, 3), C_Container.GetContainerItemInfo(1, 2)
        return J(C_Container.GetContainerNumSlots(0), C_Container.GetContainerNumSlots(1), J(C_Container.GetContainerNumFreeSlots(0)),
            J(C_Container.GetContainerNumFreeSlots(1)), one.iconFileID, one.stackCount, one.isLocked, one.quality, one.itemID, one.isBound, info.stackCount, info.itemID,
            info.isBound, C_Container.GetContainerItemID(0, 1), C_Container.GetContainerItemLink(0, 2), C_Item.GetItemCount(2589), C_Item.GetItemCount("Wool Cloth"),
            table.concat(got, ","))
    end, ERA), "returned [16|6|14|0|5|0|132889|7|true|1|2589|false|5|2592|true|2589|nil|28|5|BAG_UPDATE|0,BAG_UPDATE|1,BAG_UPDATE_DELAYED]")
end)

test("level 9 character: auras answer UnitAura, UnitBuff, UnitDebuff and the C_UnitAuras forms with their filters", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UNIT_AURA")
        ctx.character({ target = { name = "Defias Thug", level = 12, hostile = true }, auras = { player = { { name = "Power Word: Fortitude", spellId = 1243, count = 1,
            duration = 1800, expires = 1900, source = "player" }, { name = "Weakened Soul", spellId = 6788, harmful = true, dispelName = "Magic", duration = 15, expires = 20 },
            { name = "Arcane Intellect", spellId = 1459, source = "party1" } }, target = { { name = "Rend", harmful = true, spellId = 772, source = "player" } } } })
        local n1, icon, count = UnitAura("player", 1)
        local data = C_UnitAuras.GetAuraDataByIndex("player", 2, "HELPFUL")
        local byName = C_UnitAuras.GetAuraDataBySpellName("player", "Weakened Soul", "HARMFUL")
        return J(n1, count, (UnitDebuff("player", 1)), (UnitBuff("player", 2)), data.name, data.isHelpful, byName.dispelName, byName.isHarmful, UnitAura("player", 4),
            (UnitDebuff("target", 1)), UnitBuff("target", 1), #C_UnitAuras.GetUnitAuras("player", "HELPFUL|PLAYER"), C_UnitAuras.GetPlayerAuraBySpellID(1459).auraInstanceID,
            table.concat(got, ","))
    end, ERA), "returned [Power Word: Fortitude|1|Weakened Soul|Arcane Intellect|Arcane Intellect|true|Magic|true|nil|Rend|nil|1|3|UNIT_AURA|player,UNIT_AURA|target]")
end)

test("level 9 character: quests answer the quest log, objectives and watch list", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_LOG_UPDATE")
        ctx.character({ quests = { { title = "Elwynn Forest", header = true },
            { id = 7, title = "Kobold Camp Cleanup", level = 5, watched = true, objectives = { { text = "Kobold Vermin slain: 3/10", have = 3, need = 10 } } },
            { id = 33, title = "Wolves Across the Border", level = 3, objectives = { { text = "Wolves slain: 8/8", have = 8, need = 8, done = true } } },
            completed = { 62 } } })
        local title, lvl, _, header, _, complete, _, id = GetQuestLogTitle(3)
        return J(J(GetNumQuestLogEntries()), title, lvl, header, complete, id, GetQuestLogIndexByID(7), GetQuestLogIndexByID(99), GetNumQuestWatches(), GetQuestIndexForWatch(1),
            GetNumQuestLeaderBoards(2), J(GetQuestLogLeaderBoard(1, 2)), (GetQuestLogTitle(1)), IsQuestComplete(33), IsQuestComplete(7),
            C_QuestLog.IsQuestFlaggedCompleted(62), C_QuestLog.IsQuestFlaggedCompleted(7), C_QuestLog.IsOnQuest(7), #C_QuestLog.GetQuestObjectives(7), table.concat(got, ","))
    end, ERA), "returned [3|2|Wolves Across the Border|3|false|1|33|2|0|1|2|1|Kobold Vermin slain: 3/10|monster|false|Elwynn Forest|true|false|true|false|true|1|QUEST_LOG_UPDATE]")
end)

test("level 9 character: the spellbook, known spells and talents answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("SPELLS_CHANGED")
        ctx.character({ spellbook = { tabs = { { name = "General", spells = { 78, { id = 100, rank = "Rank 1" } } }, { name = "Arms", spells = { 772 } } } }, known = { 2457 },
            talents = { tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 2, maxRank = 5, tier = 1, column = 2 } } } }, unspent = 3 } })
        local name, _, offset, num = GetSpellTabInfo(2)
        local tab1 = J(GetSpellTabInfo(1))
        return J(GetNumSpellTabs(), name, offset, num, tab1, J(GetSpellBookItemName(2, "spell")), J(GetSpellBookItemInfo(3, "spell")), IsSpellKnown(772), IsSpellKnown(2457), IsSpellKnown(1),
            GetNumTalentTabs(), J(GetTalentTabInfo(1)), J(GetTalentInfo(1, 1)), GetUnspentTalentPoints(), table.concat(got, ","))
    end, ERA), "returned [2|Arms|2|1|General|134400|0|2|Charge|Rank 1|SPELL|772|true|true|false|1|Arms|134400|2|Arms|0|Deflection|134400|1|2|2|5|false|true|2|true|3|SPELLS_CHANGED,SPELLS_CHANGED]")
end)

test("level 9 character: action bar slots answer type, id, texture and count", function()
    T.eq(ok(9, function(ctx)
        local got = watch("ACTIONBAR_SLOT_CHANGED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 4 } } } }, actionbars = { [1] = { type = "spell", id = 78 }, [2] = { type = "item", id = 118 }, [3] = { type = "macro", id = 1, text = "Sap" } } })
        return J(J(GetActionInfo(1)), J(GetActionInfo(2)), GetActionInfo(9), HasAction(1), HasAction(9), GetActionTexture(1), GetActionCount(2), GetActionText(3), table.concat(got, ","))
    end, ERA), "returned [spell|78||item|118||nil|true|false|132282|4|Sap|ACTIONBAR_SLOT_CHANGED|1,ACTIONBAR_SLOT_CHANGED|2,ACTIONBAR_SLOT_CHANGED|3]")
end)

test("level 9 character: a party answers the roster, roles and unit tokens, and fires GROUP_ROSTER_UPDATE", function()
    T.eq(ok(9, function(ctx)
        local got = watch("GROUP_ROSTER_UPDATE")
        ctx.character({ group = { type = "party", members = { { name = "Anna", class = "PRIEST", role = "HEALER", level = 58, health = 40, maxHealth = 80 }, { name = "Bob", class = "MAGE" } } } })
        return J(IsInGroup(), IsInRaid(), GetNumGroupMembers(), GetNumSubgroupMembers(), UnitName("party1"), select(2, UnitClass("party1")), UnitGroupRolesAssigned("party1"),
            UnitGroupRolesAssigned("player"), UnitHealth("party1"), UnitHealthMax("party1"), UnitInParty("party2"), UnitInParty("target"), UnitInRaid("party1"), UnitExists("party3"),
            UnitIsUnit("party1", "party1"), UnitIsUnit("party1", "party2"), UnitIsGroupLeader("player"), UnitLevel("party1"), (got[1]))
    end, ERA), "returned [true|false|3|2|Anna|PRIEST|HEALER|NONE|40|80|true|false|nil|false|true|false|true|58|GROUP_ROSTER_UPDATE]")
end)

test("level 9 character: a raid answers GetRaidRosterInfo, raid tokens and ranks", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ group = { type = "raid", player = { subgroup = 2 }, members = { { name = "Lead", class = "WARRIOR", leader = true, subgroup = 1 },
            { name = "Asst", class = "PALADIN", assist = true, subgroup = 1, dead = true }, { name = "Zed", class = "ROGUE", subgroup = 2, connected = false } } } })
        return J(IsInRaid(), GetNumGroupMembers(), GetNumSubgroupMembers(), J(GetRaidRosterInfo(1)), J(GetRaidRosterInfo(2)), J(GetRaidRosterInfo(4)), GetRaidRosterInfo(5),
            UnitName("raid1"), UnitInRaid("player"), UnitInRaid("raid3"), UnitIsGroupLeader("raid1"), UnitIsGroupAssistant("raid2"), UnitIsUnit("raid4", "player"), UnitIsDeadOrGhost("raid2"),
            UnitIsConnected("raid3"), UnitName("party1"))
    end, ERA), "returned [true|4|1|Lead|2|1|60|Warrior|WARRIOR|Stormwind City|true|false|nil|false|nil|Tester|0|2|60|Warrior|WARRIOR|Stormwind City|true|false|nil|false|nil|Zed|0|2|60|Rogue|ROGUE|Stormwind City|false|false|nil|false|nil|nil|Lead|1|2|true|false|false|false|true|nil]")
end)

test("level 9 character: target, focus, mouseover and pet answer UnitName, UnitHealth, reaction and friendliness, and fire their events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT", "UNIT_PET")
        ctx.character({ target = { name = "Defias Thug", level = 12, health = 30, maxHealth = 120, hostile = true, classification = "elite", creatureType = "Humanoid", combat = true },
            focus = { name = "Friend", class = "DRUID", level = 60 }, mouseover = { name = "Boar", npcID = 3098, level = 2, maxHealth = 50 }, pet = { name = "Rex", level = 40, health = 10 } })
        local r = J(UnitExists("target"), UnitName("target"), UnitLevel("target"), UnitHealth("target"), UnitHealthMax("target"), UnitIsPlayer("target"), UnitCanAttack("player", "target"),
            UnitIsFriend("player", "target"), UnitIsEnemy("player", "target"), UnitReaction("target", "player"), UnitClassification("target"), UnitCreatureType("target"),
            UnitAffectingCombat("target"), UnitIsUnit("target", "player"), UnitIsUnit("target", "target"), UnitName("focus"), select(2, UnitClass("focus")), UnitIsFriend("player", "focus"),
            UnitName("mouseover"), UnitGUID("mouseover"):match("^Creature%-0%-0%-0%-0%-3098"), UnitName("pet"), UnitHealth("pet"), UnitName("targettarget"), (UnitClass("target")), (UnitRace("target")),
            UnitTokenFromGUID(UnitGUID("target")))
        ctx.character({ target = false })
        return r .. "#" .. J(UnitExists("target"), UnitName("target"), UnitHealth("target"), table.concat(got, ","))
    end, ERA), "returned [true|Defias Thug|12|30|120|false|true|false|true|2|elite|Humanoid|true|false|true|Friend|DRUID|true|Boar|Creature-0-0-0-0-3098|Rex|10|nil|nil|nil|target#false|nil|0|PLAYER_TARGET_CHANGED,PLAYER_FOCUS_CHANGED,UPDATE_MOUSEOVER_UNIT,UNIT_PET|player,PLAYER_TARGET_CHANGED]")
end)

test("level 9 character: money, rest, instance, stats and the player's own health answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_MONEY", "UNIT_HEALTH")
        ctx.character({ money = 12345, rest = { resting = false, id = 2, name = "Normal", multiplier = 1 }, instance = { name = "Deadmines", type = "party", difficultyID = 1, maxPlayers = 5, instanceID = 36 },
            stats = { crit = 7.5, dodge = 5, meleeHaste = 3 }, player = { health = 40, maxHealth = 200, power = 10, level = 33 } })
        return J(GetMoney(), IsResting(), J(GetRestState()), J(IsInInstance()), J(GetInstanceInfo()), GetCritChance(), GetDodgeChance(), GetMeleeHaste(), UnitHealth("player"), UnitHealthMax("player"),
            UnitPower("player"), UnitLevel("player"), UnitIsDeadOrGhost("player"), table.concat(got, ","))
    end, ERA), "returned [12345|false|2|Normal|1|true|party|Deadmines|party|1|Normal|5|0|false|36|5|nil|7.5|5|3|40|200|10|33|false|UNIT_HEALTH|player,PLAYER_MONEY]")
end)

test("level 9 character: reputation, skills and professions answer from the state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ reputation = { factions = { { name = "Alliance", header = true }, { name = "Stormwind", id = 72, standingID = 6, min = 9000, max = 21000, value = 12000 } }, watched = 2 },
            skills = { { name = "Professions", header = true }, { name = "Mining", rank = 150, max = 225 } },
            professions = { prof1 = { name = "Mining", rank = 150, max = 225, skillLine = 186 }, cooking = { name = "Cooking", rank = 30, max = 75 } },
            tradeskill = { name = "Cooking", recipes = { { name = "Spiced Wolf Meat", reagents = { { id = 12208, count = 2 } } } } } })
        return J(GetNumFactions(), J(GetFactionInfo(2)), GetNumSkillLines(), J(GetSkillLineInfo(2)), J(GetProfessions()), J(GetProfessionInfo(1)),
            GetNumTradeSkills(), GetTradeSkillNumReagents(1), J(GetTradeSkillReagentInfo(1, 1)), J(GetTradeSkillLine()))
    end, ERA), "returned [2|Stormwind||6|9000|21000|12000|false|false|false|false|false|true|false|72|false|false|2|Mining|nil|nil|150|0|0|225|nil|0|0|0|0||1|nil|nil|nil|5|Mining|134400|150|225|0|0|186|0|0|0|1|1|Tender Wolf Meat|133970|2|0|Cooking|0|0]")
end)

test("level 9 character: mail, guild, currencies, cooldowns and the cursor answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UPDATE_PENDING_MAIL", "PLAYER_GUILD_UPDATE", "SPELL_UPDATE_COOLDOWN", "CURSOR_CHANGED")
        ctx.character({ mail = { { sender = "Auctioneer", subject = "Auction won", money = 500, items = { 2589 } } },
            guild = { name = "The Few", rank = "Officer", rankIndex = 2, ranks = { "Master", "Co", "Officer" }, members = { { name = "Ann", class = "MAGE", online = true, level = 60 }, { name = "Bo", class = "ROGUE" } },
                bank = { tabs = { { name = "Tab1", slots = { [3] = { id = 2589, count = 20 } } } }, money = 9000 } },
            currencies = { list = { { name = "Honor", header = true }, { id = 1901, name = "Honor Points", count = 40, max = 4000 } } },
            cooldowns = { spells = { [133] = { start = 90, duration = 10 } }, items = { [6948] = { start = 100, duration = 30 } } }, cursor = { type = "item", id = 2589 } })
        return J(HasNewMail(), J(GetInboxNumItems()), J(GetInboxHeaderInfo(1)), J(GetInboxItem(1, 1)), IsInGuild(), J(GetGuildInfo("player")), J(GetNumGuildMembers()), J(GetGuildRosterInfo(1)),
            GuildControlGetNumRanks(), GetNumGuildBankTabs(), J(GetGuildBankItemInfo(1, 3)), GetGuildBankMoney(), GetCurrencyListSize(), J(GetCurrencyListInfo(2)),
            J(GetSpellCooldown(133)), J(C_Container.GetItemCooldown(6948)), J(GetSpellCooldown(1)), C_Spell.GetSpellCooldown(133).duration, J(GetCursorInfo()), table.concat(got, ","))
    end, ERA), "returned [true|1|1|nil|nil|Auctioneer|Auction won|500|0|30|1|false|false|true|true|false|Linen Cloth|2589|132889|1|1|true|true|The Few|Officer|2|2|1|1|Ann|Member|1|60|Mage||||true|0|MAGE|0|0|false|false|0|nil|3|1|132889|20|false|false|1|9000|2|Honor Points|false|false|false|false|40|134400|4000|90|10|1|1|100|30|1|0|0|1|1|10|item|2589||cffffffff|Hitem:2589:0:0:0:0:0:0:0:60:0:0:0:0:0:0|h[Linen Cloth]|h|r|UPDATE_PENDING_MAIL,PLAYER_GUILD_UPDATE|player,SPELL_UPDATE_COOLDOWN,CURSOR_CHANGED]")
end)

test("level 9 character: the state stays across ctx.reload, ctx.character() reads it and reset clears it, and the state option sets it up", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ money = 77, target = { name = "Thug" } })
        ctx.reload()
        local after = J(GetMoney(), UnitName("target"))
        local copyOf = ctx.character()
        ctx.character({ reset = true })
        return J(after, copyOf.money, GetMoney(), UnitExists("target"))
    end, ERA), "returned [77|Thug|nil|77|0|false]")
    T.eq(ok(9, function() return J(GetMoney(), UnitName("target"), IsInGroup()) end, ERA, { state = { money = 9, target = { name = "Boar" } } }), "returned [9|Boar|false]")
end)

test("level 9 character: Forever answers the same state through its own functions", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3 } } } }, auras = { player = { { name = "Fortitude", spellId = 21562 } } },
            quests = { { id = 1, title = "A", objectives = {} } }, spellbook = { tabs = { { name = "General", spells = { 78 } } } }, group = { type = "party", members = { { name = "Anna" } } } })
        local b = C_Container.GetContainerItemInfo(0, 1)
        return J(b.stackCount, C_UnitAuras.GetAuraDataByIndex("player", 1).name, C_QuestLog.GetNumQuestLogEntries(), C_QuestLog.GetInfo(1).questID,
            C_SpellBook.GetNumSpellBookSkillLines(), C_SpellBook.GetSpellBookItemInfo(1, 0).spellID, C_SpellBook.IsSpellKnown(78), IsInGroup(), UnitName("party1"))
    end, FOREVER), "returned [3|Fortitude|1|1|1|78|true|true|Anna|nil]")
end)

test("level 9 character: loot, a trainer, inspect, movement, the platform and LearnTalent answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_OPENED", "CHARACTER_POINTS_CHANGED")
        local idle = J(GetNumLootItems(), IsTradeskillTrainer(), IsFalling(), IsWindowsClient(), IsMacClient(), IsPlayerAtEffectiveMaxLevel())
        ctx.character({ loot = { 2589, { id = 2592, count = 3, quality = 2 }, { money = 150 } }, merchant = { tradeskillTrainer = true },
            player = { falling = true, platform = "mac", level = 60 }, talents = { tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 0, maxRank = 2 } } } }, unspent = 1 } })
        LearnTalent(1, 1); LearnTalent(1, 1)
        NotifyInspect("target")
        return idle .. "#" .. J(GetNumLootItems(), LootSlotHasItem(1), LootSlotHasItem(3), J(GetLootSlotInfo(2)), IsTradeskillTrainer(), IsFalling(), IsWindowsClient(), IsMacClient(),
            IsPlayerAtEffectiveMaxLevel(), select(5, GetTalentInfo(1, 1)), GetUnspentTalentPoints(), ctx.character().inspecting, table.concat(got, ","))
    end, ERA), "returned [0|false|false|true|false|true#3|true|false|132911|Wool Cloth|3|2|false|true|true|false|true|true|1|0|target|CHARACTER_POINTS_CHANGED|0,LOOT_OPENED|false,CHARACTER_POINTS_CHANGED|-1]")
end)

test("level 8 character: level 8 keeps its idle answers (a unit that is not there still answers the player's name, the lists answer nothing)", function()
    T.eq(ok(8, function()
        return J(UnitName("target"), select("#", GetInventoryItemLink("player", 1)), GetNumGroupMembers(), select("#", C_Container.GetContainerNumSlots(0)), GetMoney(), UnitHealth("target"))
    end, ERA), "returned [Tester|0|0|0|nil|0]")
end)

-- === end of feat/l9-charstate ===

-- === feat/bar-capi: item database, event list, game rules, specialization, registries, strings ===
local function withState(level, fn, toc, spec)
    local st
    local r = Runner.run(spec and (function() local s = { toc = toc or ERA, level = level, steps = { { hook = "t" } } }; for k, v in pairs(spec) do s[k] = v end; return s end)()
        or { toc = toc or ERA, level = level, steps = { { hook = "t" } } }, { loaded = function(_, s) st = s end, hooks = { t = function(ctx) return fn(ctx, st) end } })
    local s = r.steps[#r.steps]
    T.ok(s and s.ok, tostring(s and s.detail))
    return s.detail, r
end

test("bar-capi: a recorded item answers as recorded, a call without the data asks for it (level 8 keeps nothing)", function()
    local function f(ctx)
        local got = watch("GET_ITEM_INFO_RECEIVED")
        local name, link, quality = C_Item.GetItemInfo(12640)
        local id, itemType, subType, loc, icon, classID, subClassID = C_Item.GetItemInfoInstant(12640)
        local before = select("#", C_Item.GetItemInfo(424242))
        ctx.advance(0)
        return J(name, quality, id, itemType, subType, loc, icon, classID, subClassID, before, C_Item.GetItemInfo(424242), table.concat(got, ","))
    end
    T.eq(ok(9, f), "returned [Lionheart Helm|4|12640|Armor|Plate|INVTYPE_HEAD|133138|4|4|0|Item 424242|GET_ITEM_INFO_RECEIVED|424242|true]")
    T.eq(ok(8, function() return J(C_Item.GetItemInfo(12640)) end), "returned []")
end)

test("bar-capi: items a recordings folder holds answer equippable, ranged, consumable and by name", function()
    local spec = { recordings = "tests/fixtures/Level9/rec" }
    T.eq(ok(9, function()
        return J(C_Item.IsEquippableItem(90001), C_Item.IsEquippableItem(90003), C_Item.ItemHasRange(90002), C_Item.ItemHasRange(90001),
            C_Item.IsConsumableItem(90003), C_Item.IsConsumableItem(90001), C_Item.DoesItemExistByID(90001), C_Item.DoesItemExistByID(5),
            C_Item.GetItemIDForItemInfo("Test Bow"), C_Item.GetItemIDForItemInfo("item:90003"), C_Item.GetItemIDForItemInfo("|cff|Hitem:90001::::|h[x]|h|r"),
            C_Item.GetDetailedItemLevelInfo(90001), (C_Item.GetItemInfo("Test Blade")), select(7, C_Item.GetItemInfoInstant(90001)))
    end, ERA, spec), "returned [true|false|true|false|true|false|true|false|90002|90003|90001|40|Test Blade|8]")
end)

test("bar-capi: IsEquippedItem answers from the worn items of the character state", function()
    T.eq(ok(9, function(ctx)
        local before = C_Item.IsEquippedItem(12640)
        ctx.character({ equipment = { [1] = 12640 } })
        local after, other = C_Item.IsEquippedItem(12640), C_Item.IsEquippedItem(12784)
        ctx.character({ equipment = false })
        return J(before, after, other, C_Item.IsEquippedItem(12640))
    end), "returned [false|true|false|false]")
end)

test("bar-capi: IsEventValid reads the client's event list and the report names it", function()
    T.eq(ok(9, function() return J(C_EventUtils.IsEventValid("BAG_UPDATE"), C_EventUtils.IsEventValid("NOT_AN_EVENT"), C_EventUtils.IsEventValid(5)) end),
        "returned [true|false|false]")
    T.eq(withState(9, function(_, st) return st.installedFrom["C_EventUtils.IsEventValid"] end), "returned [events-list]")
end)

test("bar-capi: game rules keep what the test sets, by number or by name, and hardcore reads its rule", function()
    T.eq(withState(9, function(ctx, st)
        local rule = Enum.GameRule.NoDebuffLimit
        local before = J(C_GameRules.IsGameRuleActive(rule), C_GameRules.IsHardcoreActive(), C_GameRules.GetGameRuleAsFloat(rule))
        st.capi.set({ gameRules = { [rule] = true, [Enum.GameRule.HardcoreRuleset] = true, [Enum.GameRule.MicrobarScale] = 0.5 } })
        return before .. "#" .. J(C_GameRules.IsGameRuleActive(rule), C_GameRules.IsGameRuleActive("NoDebuffLimit"), C_GameRules.IsHardcoreActive(),
            C_GameRules.GetGameRuleAsFloat(Enum.GameRule.MicrobarScale), C_GameRules.IsGameRuleActive(Enum.GameRule.MacrosDisabled))
    end, FOREVER), "returned [false|false|0#true|true|true|0.5|false]")
end)

test("bar-capi: the specialization is the talent tree with the most points, the group comes from the state", function()
    T.eq(withState(9, function(ctx, st)
        local idle = J(C_SpecializationInfo.GetSpecialization(), C_SpecializationInfo.GetSpecializationInfo(1))
        ctx.character({ talents = { tabs = { { name = "Arms", icon = 111, talents = { { name = "a", rank = 3, maxRank = 5 } } },
            { name = "Fury", icon = 222, talents = { { name = "b", rank = 3, maxRank = 5 } } } } } })
        local tie = C_SpecializationInfo.GetSpecialization() -- equal points: the first tree
        ctx.character({ talents = { tabs = { { name = "Arms", icon = 111, talents = { { name = "a", rank = 1, maxRank = 5 } } },
            { name = "Fury", icon = 222, talents = { { name = "b", rank = 3, maxRank = 5 } } } } } })
        local spec = C_SpecializationInfo.GetSpecialization()
        local id, name, _, icon = C_SpecializationInfo.GetSpecializationInfo(spec)
        local group = J(C_SpecializationInfo.GetActiveSpecGroup(), GetNumSpecGroups())
        local events = st.capi.set({ specGroup = 2, numSpecGroups = 2 })
        return idle .. "#" .. J(tie, spec, id, name, icon, group, C_SpecializationInfo.GetActiveSpecGroup(), GetNumSpecGroups(), events[1][1],
            C_SpecializationInfo.GetNumSpecializationsForClassID(1), C_SpecializationInfo.GetNumSpecializationsForClassID(11))
    end, FOREVER), "returned [nil|nil#1|2|2|Fury|222|1|1|2|2|ACTIVE_TALENT_GROUP_CHANGED|3|4]")
end)

test("bar-capi: aura sounds and private aura anchors keep what is added and answer ids", function()
    T.eq(withState(9, function(ctx, st)
        local a = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 1, throttleSeconds = 2 })
        local b = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 2 })
        local bad = C_UnitAuras.AddAuraSound({ unit = "player" }, { soundKitID = 3, throttleSeconds = 6 })
        local p1 = C_UnitAuras.AddPrivateAuraAnchor({ unitToken = "player", auraIndex = 1, parent = CreateFrame("Frame") })
        local p2 = C_UnitAuras.AddPrivateAuraAnchor({ unitToken = "player" })
        C_UnitAuras.RemoveAuraSound(a); C_UnitAuras.RemovePrivateAuraAnchor(p1)
        local s = st.capi.get()
        return J(a, b, bad, p1, p2, s.auraSounds[a], s.auraSounds[b] and s.auraSounds[b].sound.soundKitID, s.anchors[p1])
    end, FOREVER), "returned [1|2|nil|1|nil|nil|2|nil]")
end)

test("bar-capi: encounter timeline script events keep their state on the game's clock", function()
    T.eq(withState(9, function(ctx)
        local T = C_EncounterTimeline
        local none = J(T.HasAnyEvents(), T.HasActiveEvents(), #T.GetEventList())
        local id = T.AddScriptEvent({ spellID = 1, iconFileID = 2, duration = 5 })
        local id2 = T.AddScriptEvent({ spellID = 3, iconFileID = 4, duration = 1, paused = true })
        local live = J(id, id2, T.HasActiveEvents(), T.GetEventState(id), T.GetEventState(id2), T.GetEventInfo(id).spellID, #T.GetEventList())
        ctx.advance(2)
        local mid = J(T.GetEventTimeElapsed(id), T.GetEventTimeRemaining(id))
        ctx.advance(4) -- past the 5 seconds of the event: it has finished by itself
        mid = mid .. "|" .. J(T.GetEventState(id), T.HasActiveEvents(), T.GetEventTimeRemaining(id))
        T.FinishScriptEvent(id2); T.CancelScriptEvent(id)
        local after = J(#T.GetEventList(), T.GetEventState(id), T.GetEventState(id2), T.HasActiveEvents())
        T.CancelAllScriptEvents()
        local out = J(T.AddEditModeEvents(), #T.GetEventList())
        T.CancelEditModeEvents()
        local ok2 = pcall(T.AddScriptEvent, { spellID = 1 })
        return J(none, live, mid, after, out, #T.GetEventList(), ok2)
    end, FOREVER), "returned [false|false|0|1|2|true|0|1|1|2|2|3|2|false|0|1|nil|2|false|30|3|0|false]")
end)

test("bar-capi: gossip, friends and the flags answer from the state the test sets", function()
    T.eq(withState(9, function(ctx, st)
        local idle = J(C_GossipInfo.GetNumActiveQuests(), #C_GossipInfo.GetOptions(), C_FriendList.GetNumFriends(), C_FriendList.IsFriend("Player-1"), C_PvP.IsWarModeDesired(),
            C_PetBattles.IsInBattle(), C_ChallengeMode.IsChallengeModeActive())
        local ev = st.capi.set({ gossip = { options = { { gossipOptionID = 7, name = "Train" } }, activeQuests = { { questID = 1 } },
            availableQuests = { { questID = 2 }, { questID = 3 } } }, friends = { { guid = "Player-1", name = "Ann" } }, warMode = true, petBattle = true, challengeMode = true })
        C_GossipInfo.SelectOption(7, "x", true); C_GossipInfo.SelectAvailableQuest(3)
        local list = C_GossipInfo.GetOptions(); list[1].name = "changed"
        return idle .. "#" .. J(C_GossipInfo.GetNumActiveQuests(), C_GossipInfo.GetNumAvailableQuests(), C_GossipInfo.GetOptions()[1].name, C_FriendList.GetNumFriends(),
            C_FriendList.IsFriend("Player-1"), C_FriendList.IsFriend("Player-2"), C_PvP.IsWarModeDesired(), C_PetBattles.IsInBattle(), C_ChallengeMode.IsChallengeModeActive(),
            ctx.character().gossip.selected.id, ctx.character().gossip.selected.available, #ev)
    end, FOREVER), "returned [0|0|0|false|false|false|false#1|2|Train|1|true|false|true|true|true|7|3|5]")
end)

test("bar-capi: st.capi.set rejects an unknown area and changes nothing", function()
    T.eq(withState(9, function(ctx, st)
        local ok1, err = pcall(st.capi.set, { warMode = true, nope = 1 })
        return J(ok1, tostring(err):match("unknown area nope") ~= nil, C_PvP.IsWarModeDesired())
    end, FOREVER), "returned [false|true|false]")
end)

test("bar-capi: seasons, strings, coin text, school names and spell links compute from census data", function()
    T.eq(withState(9, function(ctx, st)
        local f = C_StringUtil.CreateSecondsFormatter()
        f:SetDesiredUnitCount(1)
        local f2 = C_StringUtil.CreateSecondsFormatter()
        return J(C_Seasons.HasActiveSeason(), C_StringUtil.TruncateWhenZero(0.9), C_StringUtil.TruncateWhenZero(12.9), C_StringUtil.WrapString("", "<", ">"),
            C_StringUtil.WrapString("a", "<", ">"), C_StringUtil.WrapString("a"), f2:Format(93), f2:Format(3700), f:Format(3700), f2:Format(0), f:GetDesiredUnitCount(),
            C_Spell.GetSchoolString(2), C_Spell.GetSchoolString(3), C_Spell.GetSchoolString(64),
            (C_CurrencyInfo.GetCoinTextureString(5):gsub("|T.-|t", "T")), (C_CurrencyInfo.GetCoinTextureString(10203):gsub("|T.-|t", "T")), (C_CurrencyInfo.GetCoinTextureString(0):gsub("|T.-|t", "T")))
    end, ERA), "returned [false||12||<a>|a|1m 33s|1h 1m|1h|0s|1|Holy|nil|Arcane|5T|1T 2T 3T|0T]")
end)

test("bar-capi: spell links and identifiers come from the harvested spells", function()
    T.eq(ok(9, function()
        return J(C_Spell.GetSpellLink(1), C_Spell.GetSpellLink("Charge"), C_Spell.GetSpellIDForSpellIdentifier("Blizzard"), C_Spell.GetSpellIDForSpellIdentifier(10),
            C_Spell.GetSpellIDForSpellIdentifier("|cff71d5ff|Hspell:100:0|h[Charge]|h|r"), C_Spell.GetSpellIDForSpellIdentifier("No Such Spell"),
            C_Spell.IsSpellDataCached(100), C_Spell.IsSpellDataCached(99999999), (C_Spell.GetSpellLink(99999999)))
    end, ERA), "returned [|cff71d5ff|Hspell:1:0|h[Word of Recall (OLD)]|h|r||cff71d5ff|Hspell:100:0|h[Charge]|h|r|10|10|100|nil|true|false|nil]")
end)

-- === end of feat/bar-capi ===

-- === feat/bar-capi (state): ctx.state and the C_* functions that keep a list, a flag or the character's slots ===
test("bar-capi state: ctx.state needs level 9, rejects a bad area, returns the state and survives ctx.reload", function()
    local d8, s8 = at(8, function(ctx) ctx.state({ warMode = true }) end, FOREVER)
    T.ok(not s8.ok and tostring(s8.detail):find("needs offline level 9"), tostring(s8.detail))
    T.eq(ok(9, function(ctx)
        local bad = select(2, pcall(ctx.state, { nope = 1 }))
        local badType = select(2, pcall(ctx.state, 5))
        ctx.state({ warMode = true, flags = { houseEditor = true } })
        ctx.reload()
        return J(tostring(bad):match("unknown area nope") ~= nil, tostring(badType):match("a table") ~= nil, C_PvP.IsWarModeDesired(), C_HouseEditor.IsHouseEditorActive(), ctx.state().warMode)
    end, FOREVER), "returned [true|true|true|true|true]")
end)

test("bar-capi state: ctx.state fires the events of an area at the addon's frames", function()
    T.eq(ok(9, function(ctx)
        local got = watch("MOUNT_JOURNAL_USABILITY_CHANGED", "NEW_MOUNT_ADDED", "FRIENDLIST_UPDATE")
        ctx.state({ mounts = { { mountID = 1, name = "Horse", spellID = 458 } }, friends = { { guid = "Player-1" } } })
        return table.concat(got, ",")
    end, FOREVER), "returned [FRIENDLIST_UPDATE,NEW_MOUNT_ADDED]")
end)

test("bar-capi state: picking up and using a bag item locks it, fills the cursor and records the use; the events come next frame", function()
    T.eq(ok(9, function(ctx)
        local got = watch("ITEM_LOCK_CHANGED", "CURSOR_CHANGED")
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 3, bound = true } } } } })
        local loc = { GetBagAndSlot = function() return 0, 1 end, IsBagAndSlot = function() return true end }
        local empty = { GetBagAndSlot = function() return 0, 2 end, IsBagAndSlot = function() return true end }
        local before = J(C_Item.DoesItemExist(loc), C_Item.DoesItemExist(empty), C_Item.IsLocked(loc), C_Item.IsBound(loc), C_Item.IsCurrentItem(2589), #got)
        C_Container.PickupContainerItem(0, 1)
        local mid = J(C_Item.IsLocked(loc), C_Item.IsCurrentItem(2589), ctx.character().cursor.id, #got)
        ctx.advance(0)
        C_Container.UseContainerItem(0, 1)
        C_Container.PickupContainerItem(0, 2) -- an empty slot changes nothing
        return before .. "#" .. mid .. "#" .. J(table.concat(got, ","), #ctx.state().used, ctx.state().used[1].id, C_Container.ContainerIDToInventoryID(1), C_Container.ContainerIDToInventoryID(4))
    end), "returned [true|false|false|true|false|0#true|true|2589|0#ITEM_LOCK_CHANGED|0|1,CURSOR_CHANGED|false|1|1|1|2589|20|23]")
end)

test("bar-capi state: C_Item.PickupItem fills the cursor, GetItemGem reads the link and the item data", function()
    T.eq(ok(9, function(ctx)
        C_Item.PickupItem(12640)
        local link = "|cffa335ee|Hitem:12784:0:12640:0:0:0:0:0:60|h[x]|h|r"
        return J(C_Item.IsCurrentItem(12640), C_Item.IsCurrentItem(12784), (C_Item.GetItemGem(link, 1)), C_Item.GetItemGem(link, 2))
    end), "returned [true|false|Lionheart Helm|nil]")
end)

test("bar-capi state: the action bar functions answer from the slots of the character", function()
    T.eq(ok(9, function(ctx)
        local idle = J(C_ActionBar.HasAction(1), C_ActionBar.GetActionTexture(1), C_ActionBar.GetActionCooldown(1), C_ActionBar.GetActionCharges(1), (C_ActionBar.IsActionInRange(1)))
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 118, count = 12 } } } }, actionbars = { [1] = { type = "spell", id = 78, charges = 2, maxCharges = 3, inRange = false, assisted = true },
            [2] = { type = "item", id = 118 }, [3] = { type = "macro", id = 1, lossOfControl = { startTime = 5, duration = 3, displayText = "Stun", displayType = 2 } } } })
        local range1 = C_ActionBar.IsActionInRange(1)
        C_ActionBar.EnableActionRangeCheck(1, true)
        local ch = C_ActionBar.GetActionCharges(1)
        local cd = C_ActionBar.GetActionCooldown(2)
        local loc = C_ActionBar.GetActionLossOfControlCooldownInfo(3)
        local out = J(C_ActionBar.HasAction(1), C_ActionBar.HasAction(9), range1, C_ActionBar.IsActionInRange(1), ch.currentCharges, ch.maxCharges, cd.duration, cd.isEnabled,
            C_ActionBar.IsAssistedCombatAction(1), C_ActionBar.IsAssistedCombatAction(2), C_ActionBar.GetActionDisplayCount(2, 9, "*"), C_ActionBar.GetActionDisplayCount(2, 99, "*"),
            C_ActionBar.GetActionDisplayCount(1, 9, "*"), loc.displayText, loc.duration, C_ActionBar.GetActionLossOfControlCooldownInfo(9))
        C_ActionBar.EnableActionRangeCheck(1, false)
        return idle .. "#" .. out .. "#" .. tostring((C_ActionBar.IsActionInRange(1)))
    end), "returned [false|nil|nil|nil|nil#true|false|nil|false|2|3|0|true|true|false|*|12||Stun|3#nil]")
end)

test("bar-capi state: the quest log answers watch, selection, failure and abandon from the quest model", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_WATCH_LIST_CHANGED", "QUEST_REMOVED")
        local function q(name, ...) local f = C_QuestLog[name]; if f then return f(...) end end -- GetQuestInfo is Era's, IsFailed Forever's
        ctx.character({ quests = { { id = 11, title = "Wolves", objectives = {}, failed = true, pushable = true, waypointText = "Go east" }, { id = 12, title = "Bears", objectives = {} } } })
        local a = J(q("GetQuestInfo", 11), q("GetQuestInfo", 99), q("IsFailed", 11), q("IsFailed", 12), C_QuestLog.IsPushableQuest(11), C_QuestLog.IsPushableQuest(12),
            C_QuestLog.GetNextWaypointText(11), C_QuestLog.GetSelectedQuest(), C_QuestLog.GetQuestWatchType(12))
        local w = J(C_QuestLog.AddQuestWatch(12), C_QuestLog.AddQuestWatch(12), C_QuestLog.AddQuestWatch(99), C_QuestLog.GetQuestWatchType(12) ~= nil)
        C_QuestLog.RemoveQuestWatch(12)
        C_QuestLog.SetSelectedQuest(11)
        local sel = C_QuestLog.GetSelectedQuest()
        local before = ctx.character().quests and #ctx.character().quests
        C_QuestLog.AbandonQuest()
        local left = #ctx.character().quests
        ctx.advance(0)
        return a .. "#" .. w .. "#" .. J(before, left, sel, C_QuestLog.GetSelectedQuest(), q("GetQuestInfo", 11), q("GetQuestInfo", 12), q("GetMaxNumQuestsCanAccept") == MAX_QUESTLOG_QUESTS, table.concat(got, ","))
    end, FOREVER), "returned [nil|nil|true|false|true|false|Go east|0#true|true|false|true#2|1|11|0|nil|nil|true|QUEST_WATCH_LIST_CHANGED|12|true,QUEST_WATCH_LIST_CHANGED|12|false,QUEST_REMOVED|11|false]")
end)

test("bar-capi state: Era's C_QuestLog.GetQuestInfo answers the title of a quest id, the maximum comes from the census", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 11, title = "Wolves", objectives = {} } } })
        return J(C_QuestLog.GetQuestInfo(11), (C_QuestLog.GetQuestInfo(12)), C_QuestLog.GetMaxNumQuestsCanAccept() == MAX_QUESTLOG_QUESTS)
    end, ERA), "returned [Wolves|nil|true]")
end)

test("bar-capi state: equipment sets are a store that compares its items with the worn ones and the bags", function()
    T.eq(ok(9, function(ctx)
        local got = watch("EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED")
        ctx.character({ equipment = { [1] = 12640, [16] = 19019 } })
        C_EquipmentSet.CreateEquipmentSet("Tank", 132345)
        local id = C_EquipmentSet.GetEquipmentSetID("Tank")
        local full = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        ctx.character({ equipment = { [1] = 12640 }, bags = { [0] = { slots = { [1] = 19019 } } } })
        local part = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        ctx.character({ equipment = false, bags = false })
        local lost = J(C_EquipmentSet.GetEquipmentSetInfo(id))
        C_EquipmentSet.CreateEquipmentSet("Spare")
        local emptyEquipped = select(4, C_EquipmentSet.GetEquipmentSetInfo(C_EquipmentSet.GetEquipmentSetID("Spare"))) -- a set of nothing is never equipped
        local ids = C_EquipmentSet.GetEquipmentSetIDs()
        local used = C_EquipmentSet.UseEquipmentSet(id)
        C_EquipmentSet.PickupEquipmentSet(id)
        local cursor = ctx.character().cursor.type
        C_EquipmentSet.DeleteEquipmentSet(id)
        ctx.advance(0)
        return J(full, part, lost) .. "#" .. J(emptyEquipped, #ids, ids[2], used, C_EquipmentSet.UseEquipmentSet(99), cursor, #C_EquipmentSet.GetEquipmentSetIDs(), C_EquipmentSet.GetEquipmentSetID("Tank"),
            C_EquipmentSet.GetItemIDs(ids[2])[1], (C_EquipmentSet.GetEquipmentSetInfo(99)), table.concat(got, ","))
    end, FOREVER), "returned [Tank|132345|0|true|2|2|0|0|0|Tank|132345|0|false|2|1|1|0|0|Tank|132345|0|false|2|0|0|2|0#false|2|1|true|false|equipmentset|1|nil|nil|nil|EQUIPMENT_SETS_CHANGED,EQUIPMENT_SETS_CHANGED,EQUIPMENT_SWAP_FINISHED|true|0,EQUIPMENT_SETS_CHANGED]")
end)

test("bar-capi state: a mount list the test fills answers the journal, and summoning marks one mount active", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ mounts = { { mountID = 7, name = "Brown Horse", spellID = 458, icon = 132261, isFavorite = true }, { mountID = 8, name = "Wolf", spellID = 459, isCollected = false } } })
        local n, ids = C_MountJournal.GetNumMounts(), C_MountJournal.GetMountIDs()
        local a = J(C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(8) -- not collected: nothing happens
        local none = select(4, C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(7)
        local on = select(4, C_MountJournal.GetMountInfoByID(7))
        C_MountJournal.SummonByID(7)
        return J(n, #ids, ids[2], a, none, on, select(4, C_MountJournal.GetMountInfoByID(7)), (C_MountJournal.GetMountInfoByID(99)), (select(5, C_MountJournal.GetMountInfoByID(8))))
    end, FOREVER), "returned [2|2|8|Brown Horse|458|132261|false|true|0|true|false|nil|false|true|7|false|false|true|false|nil|false]")
end)

test("bar-capi state: loss of control, loot history, engraving, keystone, azerite and the scenario read their lists", function()
    T.eq(ok(9, function(ctx)
        local idle = J(C_LossOfControl.GetActiveLossOfControlDataCount(), C_LossOfControl.GetActiveLossOfControlData(1), C_LootHistory.GetNumItems(), C_LootHistory.GetItem(1),
            C_Engraving.GetRuneForEquipmentSlot(5), C_MythicPlus.GetOwnedKeystoneLevel(), C_MythicPlus.GetOwnedKeystoneChallengeMapID(), C_AzeriteItem.FindActiveAzeriteItem(),
            C_AzeriteItem.IsAzeriteItemAtMaxLevel(), C_Scenario.GetStepInfo(), C_ScenarioInfo.GetCriteriaInfo(1))
        ctx.state({ lossOfControl = { { locType = "STUN", displayText = "Stunned", duration = 4 } },
            lootHistory = { { rollID = 5, itemLink = "[Sword]", players = { { name = "Ann", class = "MAGE", rollType = 1, roll = 90, isWinner = true }, { name = "Me", isMe = true } }, winnerIdx = 1, isDone = true } },
            engravings = { enabled = true, [5] = { name = "Rune", equipmentSlot = 5 } }, keystone = { mapID = 375, level = 12 },
            azerite = { level = 50, xp = 10, totalLevelXP = 100 },
            scenario = { name = "Brawl", currentStage = 2, numStages = 3, criteria = { { description = "Kill", completed = false, quantity = 1, totalQuantity = 5 } } } })
        local loc, loot = C_LossOfControl.GetActiveLossOfControlData(1), J(C_LootHistory.GetItem(1))
        return idle .. "#" .. J(C_LossOfControl.GetActiveLossOfControlDataCount(), loc.locType, C_LootHistory.GetNumItems(), loot, J(C_LootHistory.GetPlayerInfo(1, 1)), J(C_LootHistory.GetPlayerInfo(1, 2)),
            C_Engraving.IsEngravingEnabled(), C_Engraving.GetRuneForEquipmentSlot(5).name, C_MythicPlus.GetOwnedKeystoneLevel(), C_MythicPlus.GetOwnedKeystoneChallengeMapID(),
            type(C_AzeriteItem.FindActiveAzeriteItem()), C_AzeriteItem.IsAzeriteItemAtMaxLevel(), J(C_AzeriteItem.GetAzeriteItemXPInfo()), C_AzeriteItem.GetPowerLevel(), C_AzeriteItem.IsAzeriteItemEnabled(),
            J(C_Scenario.GetStepInfo()), C_ScenarioInfo.GetCriteriaInfo(1).totalQuantity, C_ScenarioInfo.GetCriteriaInfo(2))
    end, ERA), "returned [0|nil|0|nil|nil|0|0|nil|false|nil|nil#1|STUN|1|5|[Sword]|2|true|1|false|Ann|MAGE|1|90|true|false|Me|nil|nil|nil|false|true|true|Rune|12|375|table|true|10|100|50|true|Brawl|2|3|0|false|false|false|0|0|5|nil]")
end)

test("bar-capi state: the keystone is slotted into the challenge mode frame, maps and affixes answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("CHALLENGE_MODE_KEYSTONE_SLOTTED")
        local idle = J(C_ChallengeMode.IsChallengeModeActive(), (C_ChallengeMode.GetActiveChallengeMapID()), C_ChallengeMode.HasSlottedKeystone(), C_ChallengeMode.GetOverallDungeonScore(), #C_ChallengeMode.GetMapTable(), (C_ChallengeMode.GetMapUIInfo(1)))
        ctx.state({ keystone = { mapID = 375, level = 12, affixes = { 9 } }, challenge = { maps = { [375] = { name = "Mists", timeLimit = 1800, texture = 5, backgroundTexture = 6 }, [376] = { name = "Wake" } },
            affixes = { [9] = { name = "Tyrannical", description = "More", fileDataID = 77 } }, score = 1234 } })
        C_ChallengeMode.SlotKeystone()
        ctx.advance(0)
        local mid = J(C_ChallengeMode.HasSlottedKeystone(), C_ChallengeMode.GetOverallDungeonScore(), #C_ChallengeMode.GetMapTable(), J(C_ChallengeMode.GetMapUIInfo(375)), J(C_ChallengeMode.GetAffixInfo(9)),
            (C_ChallengeMode.GetSlottedKeystoneInfo()), #select(2, C_ChallengeMode.GetSlottedKeystoneInfo()), select(3, C_ChallengeMode.GetSlottedKeystoneInfo()), table.concat(got, ","), C_ChallengeMode.IsChallengeModeActive())
        ctx.state({ challenge = { active = { mapID = 375, level = 12, affixes = { 9 }, wasEnergized = true } } })
        local level, affixes, energized = C_ChallengeMode.GetActiveKeystoneInfo()
        return idle .. "#" .. mid .. "#" .. J(C_ChallengeMode.IsChallengeModeActive(), C_ChallengeMode.GetActiveChallengeMapID(), level, affixes[1], energized, C_ChallengeMode.HasSlottedKeystone())
    end, FOREVER), "returned [false|nil|false|0|0|nil#true|1234|2|Mists|375|1800|5|6|0|Tyrannical|More|77|375|1|12|CHALLENGE_MODE_KEYSTONE_SLOTTED|375|false#true|375|12|9|true|false]")
end)

test("bar-capi state: Battle.net friends answer by index, id and guid, and a whisper needs a friend", function()
    T.eq(ok(9, function(ctx)
        local idle = J((C_BattleNet.GetFriendAccountInfo(1)), C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.SendWhisper(1, "hi"))
        ctx.state({ bnet = { friends = { { account = { bnetAccountID = 5, accountName = "Ann#1", battleTag = "Ann#1" },
            gameAccounts = { { gameAccountID = 50, characterName = "Annchar", playerGuid = "Player-1" }, { gameAccountID = 51, characterName = "Alt", playerGuid = "Player-2" } } } } },
            friends = { { guid = "Player-9", name = "Bob", connected = true }, { guid = "Player-8", name = "Cy" } } })
        local a = C_BattleNet.GetFriendAccountInfo(1)
        a.battleTag = "changed"
        return idle .. "#" .. J(C_BattleNet.GetFriendAccountInfo(1).battleTag, C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.GetFriendGameAccountInfo(1, 2).characterName, C_BattleNet.GetFriendGameAccountInfo(1, 3),
            C_BattleNet.GetAccountInfoByID(5).accountName, C_BattleNet.GetAccountInfoByID(6), C_BattleNet.GetGameAccountInfoByID(51).characterName, C_BattleNet.GetGameAccountInfoByGUID("Player-1").gameAccountID,
            C_BattleNet.GetGameAccountInfoByGUID("x"), C_BattleNet.SendWhisper(5, "hi"), C_BattleNet.SendWhisper(6, "hi"), ctx.state().whispers[1].text,
            C_FriendList.GetFriendInfoByIndex(1).name, C_FriendList.GetFriendInfoByIndex(1).connected, C_FriendList.GetFriendInfoByIndex(2).connected, (C_FriendList.GetFriendInfoByIndex(3)))
    end, FOREVER), "returned [nil|0|false#Ann#1|2|Alt|nil|Ann#1|nil|Alt|50|nil|true|false|hi|Bob|true|false|nil]")
end)

test("bar-capi state: map areas, groups and waypoints read the harvested map tree and the state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(C_Map.GetAreaInfo(14), C_Map.GetMapGroupID(1411), (C_Map.GetMapGroupMembersInfo(1)))
        ctx.state({ areas = { [14] = "Durotar" }, mapGroups = { [1411] = 5, [1412] = 5 } })
        local m = C_Map.GetMapGroupMembersInfo(5)
        local can = J(C_Map.CanSetUserWaypointOnMap(1411), C_Map.CanSetUserWaypointOnMap(1414), C_Map.CanSetUserWaypointOnMap(1), C_Map.CanSetUserWaypointOnMap(947))
        local set = J(C_Map.SetUserWaypoint({ uiMapID = 1411, position = { x = .5, y = .5 } }), C_Map.SetUserWaypoint({ uiMapID = 5 }), C_Map.GetUserWaypoint().uiMapID)
        C_Map.ClearUserWaypoint()
        local queued = #ctx.state().queue
        ctx.advance(0)
        return idle .. "#" .. J(C_Map.GetAreaInfo(14), C_Map.GetMapGroupID(1411), #m, m[1].mapID, m[1].name, m[2].mapID, can, set, C_Map.GetUserWaypoint(), queued, #ctx.state().queue)
    end, FOREVER), "returned [nil|nil|nil#Durotar|5|2|1411|Durotar|1412|true|true|false|false|true|false|1411|nil|2|0]")
end)

test("bar-capi state: CVar bit fields read and write the bits of a CVar, the daily reset counts down on the server clock", function()
    withRealData()
    T.eq(ok(9, function(ctx)
        SetCVar("closedInfoFrames", "5")
        local a = J(C_CVar.GetCVarBitfield("closedInfoFrames", 1), C_CVar.GetCVarBitfield("closedInfoFrames", 2), C_CVar.GetCVarBitfield("closedInfoFrames", 3), C_CVar.GetCVarBitfield("noSuchCvar", 1))
        local set = J(C_CVar.SetCVarBitfield("closedInfoFrames", 2, true), C_CVar.SetCVarBitfield("closedInfoFrames", 1, false), C_CVar.SetCVarBitfield("noSuchCvar", 1, true), GetCVar("closedInfoFrames"))
        local r = C_DateAndTime.GetSecondsUntilDailyReset()
        local real = GetServerTime
        GetServerTime = function() return 15 * 3600 end
        local atReset = C_DateAndTime.GetSecondsUntilDailyReset()
        GetServerTime = function() return 14 * 3600 + 86400 end
        local before = C_DateAndTime.GetSecondsUntilDailyReset()
        ctx.state({ flags = { dailyResetHour = 4 } })
        local custom = C_DateAndTime.GetSecondsUntilDailyReset()
        GetServerTime = real
        return J(a, set, r > 0 and r <= 86400, atReset, before, custom)
    end, ERA), "returned [true|false|true|nil|true|true|false|6|true|86399|3599|50400]") -- the reset moment is the measured Era one (one second before the hour)
end)

test("bar-capi state: calls that change the game record it, and flags answer from ctx.state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("START_PLAYER_COUNTDOWN", "GUILD_ROSTER_UPDATE", "EDIT_MODE_LAYOUTS_UPDATED")
        local idle = J(C_PartyInfo.DoCountdown(5), C_ChatInfo.InChatMessagingLockdown(), C_RestrictedActions.IsAddOnRestrictionActive(1), C_Secrets.ShouldUnitIdentityBeSecret("target"),
            C_Secrets.CanCompareUnitTokens("a", "b"), C_Secrets.ShouldCooldownsBeSecret(), J(C_CooldownViewer.IsCooldownViewerAvailable()), C_InstanceEncounter.IsEncounterInProgress(),
            C_StorePublic.IsEnabled(), C_SpellActivationOverlay.IsSpellOverlayed(5), C_IncomingSummon.HasIncomingSummon("player"), C_SpellBook.HasPetSpells(), C_PvP.GetZonePVPInfo(), C_Minimap.GetNumTrackingTypes())
        ctx.state({ flags = { chatLockdown = true, cooldownViewer = true, encounterInProgress = true, store = true }, restrictions = { [1] = true }, secrets = { unitIdentity = true, cooldowns = true },
            overlays = { 5 }, summons = { player = true }, petSpells = 3, zonePvP = { type = "contested", isFFA = false }, tracking = { { name = "Herbs", active = true } }, toyBox = { [100] = { name = "Ball" } } })
        ctx.character({ group = { type = "party", members = { { name = "Ann" } } } })
        local count = C_PartyInfo.DoCountdown(5)
        C_GuildInfo.GuildRoster(); C_UI.Reload(); C_SettingsUtil.OpenSettingsPanel(3, "x"); C_PartyInfo.InviteUnit("Bob"); C_EditMode.SetActiveLayout(2)
        ctx.advance(0)
        local s = ctx.state()
        return idle .. "#" .. J(count, C_ChatInfo.InChatMessagingLockdown(), C_RestrictedActions.IsAddOnRestrictionActive(1), C_RestrictedActions.IsAddOnRestrictionActive(2), C_Secrets.ShouldUnitIdentityBeSecret("target"),
            C_Secrets.CanCompareUnitTokens("a", "b"), C_Secrets.ShouldCooldownsBeSecret(), J(C_CooldownViewer.IsCooldownViewerAvailable()), C_InstanceEncounter.IsEncounterInProgress(), C_StorePublic.IsEnabled(),
            C_SpellActivationOverlay.IsSpellOverlayed(5), C_SpellActivationOverlay.IsSpellOverlayed(6), C_IncomingSummon.HasIncomingSummon("player"), J(C_SpellBook.HasPetSpells()), J(C_PvP.GetZonePVPInfo()),
            C_Minimap.GetNumTrackingTypes(), C_Minimap.GetTrackingInfo(1).name, J(C_ToyBox.GetToyInfo(100)), s.reloadRequested, s.settingsPanel.category, s.invites[1], C_EditMode.GetLayouts().activeLayout, table.concat(got, ","))
    end, FOREVER), "returned [false|false|false|false|true|false|false|nil|false|false|false|false|nil|nil|0#true|true|true|false|true|false|true|true||true|true|true|false|true|3|PET|contested|false|nil|1|Herbs|100|Ball|134400|false|false|1|true|3|Bob|2|START_PLAYER_COUNTDOWN|player|5|5,GUILD_ROSTER_UPDATE|false,EDIT_MODE_LAYOUTS_UPDATED]")
end)

test("bar-capi state: an aura is filtered out by its instance id against HELPFUL, HARMFUL and PLAYER", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ auras = { player = { { name = "Fort", spellId = 21562, isHelpful = true, source = "player" }, { name = "Curse", spellId = 1, harmful = true, isHarmful = true, source = "target" } } } })
        local f, id1, id2 = C_UnitAuras.IsAuraFilteredOutByInstanceID, C_UnitAuras.GetAuraDataByIndex("player", 1).auraInstanceID, C_UnitAuras.GetAuraDataByIndex("player", 1, "HARMFUL").auraInstanceID
        return J(f("player", id1, "HELPFUL"), f("player", id1, "HARMFUL"), f("player", id2, "HARMFUL"), f("player", id2, "HARMFUL|PLAYER"), f("player", id1, "HELPFUL|PLAYER"), f("player", 9999, "HELPFUL"))
    end, FOREVER), "returned [false|true|false|true|false|true]")
end)

-- === end of feat/bar-capi (state) ===
-- === feat/bar-defaults: the fake_defaults answers the coverage report counted defaulted now come from state or data ===
-- The screen from the CVars and the screen area, the character's place from the map tree, the mouse and keyboard from the widget model, raid
-- markers, the season and the addon list's enable state. The idle answers stay what level 8 and the idle level 9 character answered.
do
    local function J(...) local o = {}; for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end; return table.concat(o, "|") end
    local function watch(...)
        local got = {}
        local f = CreateFrame("Frame")
        for _, ev in ipairs({ ... }) do f:RegisterEvent(ev) end
        f:SetScript("OnEvent", function(_, ev, ...) got[#got + 1] = J(ev, ...) end)
        return got
    end

    test("level 9 bar: the idle character keeps its old answers for the screen, the place, the mouse and the season", function()
        T.eq(ok(9, function()
            return J(GetScreenWidth(), GetScreenHeight(), GetPhysicalScreenSize(), GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(),
                C_Map.GetBestMapForUnit("player"), UnitOnTaxi("player"), GetPlayerFacing(), UnitXP("player"), UnitXPMax("player"),
                IsMouseButtonDown("LeftButton"), #GetMouseFoci(), GetShapeshiftForm(), C_Seasons.GetActiveSeason(), GetFramerate(), IsModifiedClick("CHATLINK"),
                IsMetaKeyDown(), tostring(GetCurrentKeyBoardFocus()), tostring(GetRaidTargetIndex("player")), GetMaxPlayerLevel())
        end, ERA), "returned [1920|1080|1920|Stormwind City|Stormwind City||Stormwind City|1453|false|0|0|60000|false|0|0|0|60|false|false|nil|nil|60]")
    end)

    test("level 9 bar: the screen follows the resolution CVar and the screen area, and the UI scale divides 768 into the height", function()
        T.eq(ok(9, function(ctx)
            local got = watch("DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED")
            SetCVar("gxWindowedResolution", "1280x720")
            local a = J(GetPhysicalScreenSize()) .. "/" .. J(GetScreenWidth(), GetScreenHeight())
            ctx.character({ screen = { width = 1024, height = 768, uiScale = 0.5, framerate = 144 } })
            local b = J(GetPhysicalScreenSize()) .. "/" .. J(GetScreenWidth(), GetScreenHeight(), GetFramerate())
            ctx.character({ screen = false })
            return a .. "#" .. b .. "#" .. table.concat(got, ",") .. "#" .. J(GetScreenHeight())
        end, ERA), "returned [1280|720/1280|720#1024|768/2048|1536|144#DISPLAY_SIZE_CHANGED,UI_SCALE_CHANGED,DISPLAY_SIZE_CHANGED,UI_SCALE_CHANGED#720]")
    end)

    test("level 9 bar: a UI scale CVar sets the screen height when the scale is in use", function()
        T.eq(ok(9, function()
            SetCVar("useUiScale", "1"); SetCVar("uiScale", "0.64")
            return J(GetScreenHeight(), GetScreenWidth())
        end, ERA), "returned [1200|2133.3333333333]")
    end)

    test("level 9 bar: the character's map names the zone, gives the position and the world position, and fires the zone events", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED")
            ctx.character({ location = { mapID = 1411, subzone = "Razor Hill", x = 0.5, y = 0.5, facing = 1.5, taxi = true } })
            local x, y, z, instance = UnitPosition("player")
            local pos = C_Map.GetPlayerMapPosition(1411, "player")
            local kal = C_Map.GetPlayerMapPosition(1414, "player")
            local off = C_Map.GetPlayerMapPosition(1415, "player") -- another instance
            local outside = C_Map.GetPlayerMapPosition(1412, "player") -- Mulgore: the same instance, a place the character is not in
            return J(C_Map.GetBestMapForUnit("player"), GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(), GetPlayerFacing(), UnitOnTaxi("player"),
                ("%.2f"):format(x), ("%.2f"):format(y), z, instance, ("%.2f"):format(pos.x), ("%.2f"):format(pos.y), ("%.3f"):format(kal.x), ("%.3f"):format(kal.y),
                tostring(off), tostring(outside)) .. "#" .. table.concat(got, ",")
        end, ERA), "returned [1411|Durotar|Durotar|Razor Hill|Razor Hill|1.5|true|45.83|-4606.25|0|1|0.50|0.50|0.589|0.520|nil|nil#ZONE_CHANGED_NEW_AREA,ZONE_CHANGED]")
    end)

    test("level 9 bar: a zone text in the state wins over the map's name, and an unlocated character keeps the idle place", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ location = { zone = "Elwynn Forest", minimapZone = "Goldshire" } })
            return J(GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(), C_Map.GetBestMapForUnit("player"), UnitPosition("player") ~= nil)
        end, ERA), "returned [Elwynn Forest|Elwynn Forest||Goldshire|1453|true]")
        local _, s = at(9, function(ctx) ctx.character({ location = { mapID = "Durotar" } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("location.mapID is a number", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: the mouse buttons held, the frame under the pointer and the edit box with the keyboard come from the state", function()
        T.eq(ok(9, function(ctx)
            local low = CreateFrame("Button", nil, UIParent); low:SetSize(100, 100); low:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local high = CreateFrame("Button", nil, UIParent); high:SetSize(40, 40); high:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 10)
            high:SetFrameLevel(low:GetFrameLevel() + 5)
            local plain = CreateFrame("Frame", nil, UIParent); plain:SetSize(400, 400); plain:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local idle = J(IsMouseButtonDown("LeftButton"), #GetMouseFoci())
            ctx.character({ input = { buttons = { "LeftButton" }, pointer = { 20, 20 } } })
            local over = GetMouseFoci()[1]
            local a = J(IsMouseButtonDown("LeftButton"), IsMouseButtonDown(1), IsMouseButtonDown("RightButton"), IsMouseButtonDown(), over == high, GetCursorPosition())
            ctx.character({ input = { pointer = { 80, 80 } } })
            local b = J(GetMouseFoci()[1] == low, IsMouseButtonDown())
            ctx.character({ input = { pointer = { 300, 300 } } })
            local c = J(#GetMouseFoci())
            high:Hide()
            ctx.character({ input = { pointer = { 20, 20 } } })
            local d = J(GetMouseFoci()[1] == low)
            local eb = CreateFrame("EditBox", nil, UIParent)
            eb:SetFocus()
            local e = J(GetCurrentKeyBoardFocus() == eb)
            eb:ClearFocus()
            return idle .. "#" .. a .. "#" .. b .. "#" .. c .. "#" .. d .. "#" .. e .. "#" .. tostring(GetCurrentKeyBoardFocus())
        end, ERA), "returned [false|0#true|true|false|true|true|20|20#true|false#0#true#true#nil]")
    end)

    test("level 9 bar: a frame in a higher strata takes the mouse focus over a frame of a higher level", function()
        T.eq(ok(9, function(ctx)
            local a = CreateFrame("Button", nil, UIParent); a:SetSize(100, 100); a:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local b = CreateFrame("Button", nil, UIParent); b:SetSize(100, 100); b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            a:SetFrameStrata("DIALOG"); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(a:GetFrameLevel() + 10)
            ctx.character({ input = { pointer = { 5, 5 } } })
            return J(GetMouseFoci()[1] == a, GetMouseFoci()[1] == b)
        end, ERA), "returned [true|false]")
    end)

    test("level 9 bar: a modified click is down when the modifier key it names is down, SetModifiedClick changes the key", function()
        T.eq(ok(9, function(ctx)
            local up = J(IsModifiedClick("CHATLINK"), IsModifiedClick("DRESSUP"), IsModifiedClick("FOCUSCAST"), IsModifiedClick(), GetModifiedClick("CHATLINK"), GetModifiedClick("NOSUCH"))
            ctx.modifier("shift", true)
            local shift = J(IsModifiedClick("CHATLINK"), IsModifiedClick("DRESSUP"), IsModifiedClick())
            SetModifiedClick("CHATLINK", "CTRL")
            local moved = J(IsModifiedClick("CHATLINK"), GetModifiedClick("CHATLINK"))
            SetModifiedClick("FOCUSCAST", "SHIFT")
            return up .. "#" .. shift .. "#" .. moved .. "#" .. J(IsModifiedClick("FOCUSCAST"), IsMetaKeyDown())
        end, ERA), "returned [false|false|false|false|SHIFT-BUTTON1|NONE#true|false|true#false|CTRL#true|false]")
    end)

    test("level 9 bar: a raid marker sits on one unit, SetRaidTarget moves it and fires RAID_TARGET_UPDATE", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Boar" }, markers = { target = 8 } })
            local got = watch("RAID_TARGET_UPDATE")
            local a = J(GetRaidTargetIndex("target"), tostring(GetRaidTargetIndex("player")), tostring(GetRaidTargetIndex("focus")))
            SetRaidTarget("player", 8)
            local b = J(tostring(GetRaidTargetIndex("target")), GetRaidTargetIndex("player"))
            SetRaidTarget("player", 0)
            return a .. "#" .. b .. "#" .. J(tostring(GetRaidTargetIndex("player")), #got)
        end, ERA), "returned [8|nil|nil#nil|8#nil|2]")
        local _, s = at(9, function(ctx) ctx.character({ markers = { target = 9 } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("needs a symbol 1 to 8", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: the player's xp, season, form, stats, range and item names come from the state", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 20, xp = 1234, season = "SeasonOfDiscovery", form = 1, forms = 3, maxLevel = 70 },
                stats = { attributes = { [1] = 77 }, defense = { 100, 5 } },
                target = { name = "Boar", inRange = true, incomingHeal = 12 },
                bags = { [0] = { slots = { [1] = { id = 2589, name = "Linen Cloth", quality = 1, texture = 132 } } } } })
            return J(UnitXP("player"), UnitXPMax("player"), C_Seasons.GetActiveSeason(), GetShapeshiftForm(), GetNumShapeshiftForms(), GetMaxPlayerLevel(),
                UnitStat("player", 1), tostring(UnitStat("player", 2) ~= nil), UnitDefense("player"), tostring((C_Spell.IsSpellInRange(1, "target"))),
                tostring((C_Item.IsItemInRange(2589, "target"))), UnitGetIncomingHeals("target"), C_Item.GetItemNameByID(2589), C_Item.GetItemIconByID(2589),
                C_Item.GetItemQualityByID(2589), tostring((C_Item.GetItemNameByID(999999))))
        end, ERA), "returned [1234|20000|2|1|3|70|77|true|100|true|true|12|Linen Cloth|132|1|nil]")
        local _, s = at(9, function(ctx) ctx.character({ player = { season = "NoSuchSeason" } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("not in Enum.SeasonID", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: DisableAddOn and EnableAddOn keep a flag per addon; level 8 keeps the old answers", function()
        local function f()
            local name = C_AddOns.GetAddOnInfo(1)
            local a = J(C_AddOns.GetAddOnEnableState(name), select(4, C_AddOns.GetAddOnInfo(name)), tostring(select(5, C_AddOns.GetAddOnInfo(name))))
            C_AddOns.DisableAddOn(name)
            local b = J(C_AddOns.GetAddOnEnableState(name), select(4, C_AddOns.GetAddOnInfo(name)), tostring(select(5, C_AddOns.GetAddOnInfo(name))))
            C_AddOns.EnableAddOn(name)
            return a .. "#" .. b .. "#" .. J(C_AddOns.GetAddOnEnableState(name), C_AddOns.IsAddOnLoadOnDemand(name))
        end
        T.eq(ok(9, f, ERA), "returned [2|true|nil#0|false|DISABLED#2|false]")
        T.eq(ok(8, f, ERA), "returned [2|true|nil#2|true|nil#2|false]")
    end)

    test("level 9 bar: GetBindingText joins the census's modifier and key strings, and the binding set follows SaveBindings", function()
        T.eq(ok(9, function()
            local text = GetBindingText("ALT-CTRL-ENTER")
            local want = (ALT_KEY_TEXT or "ALT") .. "-" .. (CTRL_KEY_TEXT or "CTRL") .. "-" .. (KEY_ENTER or "ENTER")
            local a = J(text == want, GetBindingText("F13") , GetBindingText("X", "NO_SUCH_"), GetBindingText(nil) == "", GetCurrentBindingSet())
            SaveBindings(2)
            return a .. "#" .. J(GetCurrentBindingSet())
        end, ERA), "returned [true|F13|X|true|1#2]")
    end)

    test("level 9 bar: the coverage report counts the state-backed calls modeled and the harvest-backed ones measured", function()
        local restore = H.snapshot()
        T.finally(restore)
        local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
            clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
        for _, name in ipairs({ "GetScreenHeight", "GetScreenWidth", "GetPhysicalScreenSize", "GetRealZoneText", "GetMouseFoci", "IsMouseButtonDown",
            "C_Map.GetBestMapForUnit", "UnitOnTaxi", "UnitPosition", "GetRaidTargetIndex", "IsModifiedClick", "UnitXP", "C_Seasons.GetActiveSeason",
            "GetBindingKey", "GetBindingAction", "GetBindingFromClick", "SetOverrideBindingClick", "SetBinding", "SaveBindings", "GetCurrentBindingSet", "C_KeyBindings.GetBindingByKey" }) do
            T.eq(st.installedFrom[name], "character-state", name)
        end
        for _, name in ipairs({ "C_AddOns.LoadAddOn", "C_AddOns.GetAddOnInfo", "C_ChatInfo.RegisterAddonMessagePrefix", "CombatLogGetCurrentEventInfo", "GetBindingText", "C_ClassColor.GetClassColor", "C_UIFileAsset.IsKnownFile" }) do
            T.eq(st.installedFrom[name], "fake_defaults.lua (behavior)", name)
        end
        for _, name in ipairs({ "C_Map.GetMapInfo", "C_Map.GetMapChildrenInfo", "C_Map.GetWorldPosFromMapPos" }) do
            T.eq(st.installedFrom[name], "harvest", name)
        end
    end)
end
-- === end of feat/bar-defaults ===

-- === feat/l9-widgetstate (second part): scale in the anchors, the cursor, object security, content height and the model ===
test("level 9 widget state: a scaled frame's rectangle is in its own units and moves the frames anchored to it", function()
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(100, 50); f:SetScale(2); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 20)
        local g = CreateFrame("Frame", nil, UIParent)
        g:SetSize(10, 10); g:SetPoint("LEFT", f, "RIGHT", 0, 0)
        local kid = CreateFrame("Frame", nil, f)
        kid:SetSize(10, 10); kid:SetPoint("BOTTOMLEFT", 5, 5)
        return table.concat({ table.concat({ f:GetRect() }, "-"), f:GetRight(), g:GetLeft(), kid:GetLeft(), kid:GetBottom() }, ",")
    end, FOREVER), "returned [10-20-100-50,110,220,15,25]")
end)

test("level 9 widget state: the cursor is over the frame a test moved it to; IsMouseOver reads the rectangle and its offsets", function()
    T.eq(ok(9, function(ctx)
        local H = { moveCursor = ctx.moveCursor }
        local f = CreateFrame("Button", nil, UIParent) -- a plain Frame takes no mouse focus
        f:SetSize(100, 100); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        local out = { tostring(f:IsMouseOver()), tostring(f:IsMouseMotionFocus()), #GetMouseFoci() }
        H.moveCursor(f)
        local x, y = GetCursorPosition()
        out[#out + 1] = tostring(f:IsMouseOver()); out[#out + 1] = tostring(f:IsMouseMotionFocus()); out[#out + 1] = tostring(GetMouseFoci()[1] == f)
        out[#out + 1] = x .. "-" .. y
        H.moveCursor(nil, 50, 120)
        out[#out + 1] = tostring(f:IsMouseOver()); out[#out + 1] = tostring(f:IsMouseOver(30, 0, 0, 0)); out[#out + 1] = tostring(f:IsMouseMotionFocus())
        H.moveCursor(f); f:Hide()
        out[#out + 1] = tostring(f:IsMouseOver())
        H.moveCursor()
        return table.concat(out, ",")
    end, FOREVER), "returned [false,false,0,true,true,true,50-50,false,true,false,false]")
end)

test("level 9 widget state: a forbidden frame restricts anchoring and tainted code cannot access it; secret values stay off", function()
    withRealData() -- the recorded security reading of an addon frame must not hide what the model says of a forbidden one
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        local before = { f:IsForbidden(), f:IsAnchoringRestricted(), f:CanBeAccessedInContext(), f:HasSecretValues() }
        f:AddForbiddenAspects(1)
        local was = issecure
        issecure = function() return false end
        local tainted = f:CanBeAccessedInContext()
        issecure = function() return true end
        local clean = f:CanBeAccessedInContext()
        issecure = was
        return table.concat({ tostring(before[1]), tostring(before[2]), tostring(before[3]), tostring(before[4]), tostring(f:IsForbidden()),
            tostring(f:IsAnchoringRestricted()), tostring(tainted), tostring(clean), tostring(f:HasSecretValues()) }, ",")
    end, FOREVER), "returned [false,false,true,false,true,true,false,true,false]")
end)

test("level 9 widget state: content height follows the text, and a model keeps what it shows", function()
    T.eq(ok(9, function()
        local h = CreateFrame("SimpleHTML", nil, UIParent)
        local none = h:GetContentHeight()
        h:SetText("one\ntwo")
        local m = CreateFrame("PlayerModel", nil, UIParent)
        local out = { tostring(m:GetDisplayInfo()), tostring(m:GetModelFileID()) }
        m:SetDisplayInfo(5)
        out[#out + 1] = tostring(m:GetDisplayInfo()); m:SetModel(123)
        out[#out + 1] = tostring(m:GetDisplayInfo()); out[#out + 1] = tostring(m:GetModelFileID())
        m:SetModel("Creature\\x.m2"); out[#out + 1] = tostring(m:GetModelFileID())
        m:SetModel(77); m:ClearModel(); out[#out + 1] = tostring(m:GetModelFileID())
        return none .. "," .. h:GetContentHeight() .. "," .. table.concat(out, ",")
    end, FOREVER), "returned [0,24,nil,nil,5,nil,123,nil,nil]")
end)
test("level 9 widget state: ctx.moveCursor and ctx.character input drive one cursor and one mouse focus rule", function()
    T.eq(ok(9, function(ctx)
        local lo = CreateFrame("Button", nil, UIParent); lo:SetSize(100, 100); lo:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        local hi = CreateFrame("Button", nil, UIParent); hi:SetSize(40, 40); hi:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 10)
        hi:SetFrameLevel(lo:GetFrameLevel() + 5)
        ctx.character({ input = { buttons = { "LeftButton" }, pointer = { 20, 20 } } })
        local a = { tostring(hi:IsMouseOver()), tostring(GetMouseFoci()[1] == hi), tostring(hi:IsMouseMotionFocus()) }
        ctx.moveCursor(lo) -- the center of lo (50, 50) is under hi too: the topmost frame takes the focus, not the frame moved to
        local x, y = GetCursorPosition()
        local b = { x .. "-" .. y, tostring(GetMouseFoci()[1] == hi), tostring(lo:IsMouseOver()), tostring(lo:IsMouseMotionFocus()) }
        ctx.moveCursor(nil, 80, 80)
        local c = { tostring(GetMouseFoci()[1] == lo), tostring(IsMouseButtonDown("LeftButton")) }
        ctx.character({ input = { pointer = { 20, 20 } } })
        local d = { tostring(GetMouseFoci()[1] == hi), tostring(hi:IsMouseOver()) }
        ctx.moveCursor()
        local e = { tostring(#GetMouseFoci()), GetCursorPosition() }
        return table.concat(a, ",") .. "#" .. table.concat(b, ",") .. "#" .. table.concat(c, ",") .. "#" .. table.concat(d, ",") .. "#" .. table.concat(e, ",")
    end, FOREVER), "returned [true,true,true#50-50,true,true,false#true,true#true,true#0,960,540]")
end)

test("level 8: ctx.moveCursor needs level 9", function()
    local _, s = at(8, function(ctx) return ctx.moveCursor() end, FOREVER)
    T.ok(not s.ok and tostring(s.detail):find("needs offline level 9", 1, true), tostring(s.detail))
end)
-- === end of feat/l9-widgetstate (second part) ===
-- === feat/bar-api: API answers that read the state (casting, cursor, stats, quest giver, loot, pvp, bindings, census data) ===
-- Each test sets the state with ctx.character and reads the answer the function gives; level 8 keeps its old answer where one test shows it.
test("level 9 bar-api: UnitCastingInfo and UnitChannelInfo answer from the casting state, and the cast events fire", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_STOP")
        local idle = J(UnitCastingInfo("target"), UnitChannelInfo("target"))
        ctx.character({ target = { name = "Mage", class = "MAGE", hostile = true },
            casting = { target = { name = "Fireball", spellID = 133, duration = 3, elapsed = 1, notInterruptible = true, targetName = "Tester", targetClass = "WARRIOR" },
                player = { name = "Arcane Missiles", spellID = 5143, duration = 5, channel = true } } })
        local n, _, _, s, e, trade, castID, noInt, id = UnitCastingInfo("target")
        local cn, _, _, cs, ce, _, cNoInt, cid = UnitChannelInfo("player")
        local now = math.floor(GetTime() * 1000 + 0.5)
        local mid = J(n, e - s, now - s, trade, castID ~= nil, noInt, id, UnitChannelInfo("target"), cn, ce - cs, cNoInt, cid, UnitCastingInfo("player"),
            UnitSpellTargetName("target"), UnitSpellTargetClass("target"))
        ctx.character({ casting = false })
        return idle .. "#" .. mid .. "#" .. J(UnitCastingInfo("target"), UnitChannelInfo("player")) .. "#" .. table.concat(got, ",")
    end, FOREVER), "returned [nil|nil#Fireball|3000|1000|false|true|true|133|nil|Arcane Missiles|5000|false|5143|nil|Tester|WARRIOR#nil|nil#UNIT_SPELLCAST_CHANNEL_START|player|nil|5143,UNIT_SPELLCAST_START|target|Cast-3-0-0-0-133-0000000000|133,UNIT_SPELLCAST_STOP|target|Cast-3-0-0-0-133-0000000000|133]")
end)

test("level 9 bar-api: an empowered cast answers its stages and hold time", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ casting = { player = { name = "Fire Breath", spellID = 357208, duration = 3.5, channel = true, empower = { stages = { 1, 0.75, 0.75 }, hold = 1 } } } })
        local _, _, _, _, _, _, _, _, empowered, stages = UnitChannelInfo("player")
        return J(empowered, stages, GetUnitEmpowerStageDuration("player", 0), GetUnitEmpowerStageDuration("player", 2), GetUnitEmpowerStageDuration("player", 5),
            GetUnitEmpowerHoldAtMaxTime("player"), GetUnitEmpowerHoldAtMaxTime("target"))
    end, FOREVER), "returned [true|3|1000|750|0|1000|0]")
    charError({ casting = { player = {} } }, "casting: player is")
end)

test("level 9 bar-api: the cursor keeps what is picked up, an action swap goes through the cursor, a bag takes the item", function()
    T.eq(ok(9, function(ctx)
        local got = watch("CURSOR_CHANGED", "ACTIONBAR_SLOT_CHANGED", "BAG_UPDATE")
        ctx.character({ known = { 78 }, bags = { [0] = { slots = {} } }, actionbars = { [3] = { type = "item", id = 118 } } })
        local a = J(CursorHasItem(), GetCursorInfo())
        PickupSpell(78)
        local b = J(CursorHasItem(), GetCursorInfo())
        PlaceAction(3) -- the spell goes in the slot, the item the slot held comes onto the cursor
        local c = J(GetActionInfo(3), CursorHasItem(), GetCursorInfo())
        PutItemInBackpack()
        local d = J(CursorHasItem(), C_Container.GetContainerNumFreeSlots(0), (C_Container.GetContainerItemInfo(0, 1) or {}).itemID)
        PickupAction(3)
        ClearCursor()
        return table.concat({ a, b, c, d, J(GetCursorInfo(), HasAction(3)), table.concat(got, ",") }, "#")
    end, ERA), "returned [false|nil#false|spell|1|spell|78#spell|true|item|118||cffffffff|Hitem:118:0:0:0:0:0:0:0:60:0:0:0:0:0:0|h[Minor Healing Potion]|h|r#false|15|118#nil|false#BAG_UPDATE|0,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED,BAG_UPDATE|0,CURSOR_CHANGED,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED,CURSOR_CHANGED]")
end)

test("level 9 bar-api: unit flags, absorbs, range, interact distance, threat and the GUID registry answer from the unit state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { guid = nil, role = "TANK" },
            target = { name = "Defias", level = 12, hostile = true, tapDenied = true, feignDeath = true, absorb = 40, healAbsorb = 5, distance = 20,
                threatDetail = { tanking = true, status = 3, scaledPct = 100, rawPct = 90, value = 1234 }, family = "Wolf", familyID = 1 },
            group = { type = "party", members = { { name = "Anna", class = "PRIEST", outOfRange = true, readyCheck = "ready", mainTank = true, health = 30, maxHealth = 100, mana = nil, vehicle = true },
                { name = "Bob", class = "MAGE", guid = "Player-0000-0000BEEF" } } } })
        local _, _, _, _, _, name = GetPlayerInfoByGUID("Player-0000-0000BEEF")
        return table.concat({ J(UnitIsTapDenied("target"), UnitIsFeignDeath("target"), UnitIsTapDenied("party1"), UnitGetTotalAbsorbs("target"), UnitGetTotalHealAbsorbs("target")),
            J(UnitInRange("party1"), UnitInRange("party2"), UnitInRange("player"), UnitInRange("target")),
            J(CheckInteractDistance("target", 1), CheckInteractDistance("target", 3), UnitDistanceSquared("target"), UnitDistanceSquared("focus")),
            J(UnitDetailedThreatSituation("target")), J(UnitDetailedThreatSituation("party1")), J(GetThreatStatusColor(3)),
            J(UnitCreatureFamily("target"), UnitPVPName("party1"), UnitHealthMissing("party1"), UnitInVehicle("party1"), UnitHasVehicleUI("party2")),
            J(GetPartyAssignment("MAINTANK", "party1"), GetPartyAssignment("MAINTANK", "party2"), GetPartyAssignment("MAINASSIST", "party1"), GetReadyCheckStatus("party1")),
            J(name, select(2, GetPlayerInfoByGUID("Player-0000-0000BEEF")), GetPlayerInfoByGUID("nope"), UnitNameFromGUID and UnitNameFromGUID("Player-0000-0000BEEF")) }, "#")
    end, FOREVER), "returned [true|true|false|40|5#false|true|true|false|false#true|false|400|0|false#true|3|100|90|1234#nil#1|0|0#Wolf|Anna|70|true|false#true|false|false|ready#Bob|MAGE|nil|Bob]")
end)

test("level 9 bar-api: UnitSetRole, TargetUnit and SetRaidTarget change the state and fire their events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_ROLES_ASSIGNED", "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE")
        ctx.character({ group = { type = "party", members = { { name = "Anna", class = "PRIEST" } } } })
        UnitSetRole("party1", "HEALER")
        TargetUnit("party1")
        SetRaidTarget("target", 8)
        local a = J(UnitGroupRolesAssigned("party1"), UnitName("target"), GetRaidTargetIndex("target"), GetRaidTargetIndex("player"))
        SetRaidTarget("target", 0)
        return a .. "#" .. J(GetRaidTargetIndex("target")) .. "#" .. table.concat(got, ",")
    end, ERA), "returned [HEALER|Anna|8|nil#nil#PLAYER_ROLES_ASSIGNED,PLAYER_TARGET_CHANGED,RAID_TARGET_UPDATE,RAID_TARGET_UPDATE]")
end)

test("level 9 bar-api: combat statistics, speed and the player's conditions answer from the state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetSpellCritChance(2), GetCombatRating(1), GetHaste(), GetExpertise(), UnitAttackPower("player"), UnitArmor("player"), IsFlying(), GetComboPoints("player", "target"))
        ctx.character({ stats = { spellCrit = { [2] = 7.5, default = 1 }, rating = { [1] = 80 }, haste = 12, expertiseList = { 3, 4, 5 },
            attackPower = { 100, 20, -5 }, armorList = { 500, 900, 900, 0, 0 }, spellDamage = { [4] = 30 }, resistance = { [2] = { 0, 40, 40, 0 } } },
            player = { flying = true, mounted = true, comboPoints = 4, swimming = false, moving = true, currentSpeed = 14, runSpeed = 7 } })
        return idle .. "#" .. J(GetSpellCritChance(2), GetSpellCritChance(3), GetCombatRating(1), GetCombatRating(2), GetHaste(), GetExpertise()) ..
            "#" .. J(UnitAttackPower("player"), UnitArmor("player")) .. "#" .. J(GetSpellBonusDamage(4), UnitResistance("player", 2)) ..
            "#" .. J(IsFlying(), IsMounted(), IsSwimming(), IsPlayerMoving(), GetComboPoints("player", "target"), GetUnitSpeed("player"), select(2, GetUnitSpeed("player")), select(4, GetUnitSpeed("player")), GetUnitSpeed("target"))
    end, FOREVER), "returned [0|0|0|0|0|0|false|0#7.5|1|80|0|12|3|4|5#100|500|900|900|0|0#30|0|40|40|0#true|true|false|true|4|14|7|4.722222|0|0|0|0]")
end)

test("level 9 bar-api: forms, runes and totems answer from the player's lists", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetNumShapeshiftForms(), GetShapeshiftForm(), GetShapeshiftFormID(), GetTotemInfo(1))
        ctx.character({ player = { forms = { { name = "Bear Form", spellID = 5487, formID = 5, icon = 132276 }, { name = "Cat Form", spellID = 768, formID = 1, active = true } },
            runes = { { start = 10, duration = 10, ready = false, type = 1 } }, totems = { [1] = { name = "Searing Totem", start = 5, duration = 60 } } },
            cooldowns = { spells = { [768] = { start = 100, duration = 1.5 } } } })
        return idle .. "#" .. J(GetNumShapeshiftForms(), GetShapeshiftForm(), GetShapeshiftFormID(), GetShapeshiftFormInfo(2)) .. "#" .. J(GetShapeshiftFormCooldown(2)) ..
            "#" .. J(GetRuneCooldown(1), GetRuneType(1), GetRuneCooldown(2)) .. "#" .. J(GetTotemInfo(1)) .. "#" .. J(GetTotemInfo(2))
    end, ERA), "returned [0|0|nil|false||0|0|nil#2|2|1|134400|Cat Form|true|true|768#100|1.5|1#10|1#true|Searing Totem|5|60|134400#false||0|0|nil]")
end)

test("level 9 bar-api: the quest giver, the quest log and a turn in answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_DETAIL", "QUEST_ACCEPTED", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_TURNED_IN", "QUEST_FINISHED", "PLAYER_MONEY")
        local idle = J(GetNumAvailableQuests(), GetNumActiveQuests(), GetQuestID(), IsQuestCompletable(), GetNumQuestChoices())
        ctx.character({ questgiver = { available = { { id = 100, title = "Wolves", level = 5, rewardMoney = 300, rewardXP = 450, choices = { 2589, 2592 } } },
            active = { { id = 200, title = "Sacks", completable = true, rewardMoney = 50 } } },
            quests = { { id = 200, title = "Sacks", level = 4, objectives = { { text = "Sack 1/1", done = true } } } } })
        local a = J(GetNumAvailableQuests(), GetNumActiveQuests(), GetAvailableTitle(1), GetActiveTitle(1), GetAvailableQuestInfo(1))
        SelectAvailableQuest(1)
        local b = J(GetQuestID(), GetNumQuestChoices(), GetQuestItemInfo("choice", 1), GetQuestItemLink("choice", 2))
        AcceptQuest()
        local c = J(GetNumAvailableQuests(), GetNumQuestLogEntries(), GetQuestID())
        SelectActiveQuest(1)
        local d = J(GetQuestID(), IsQuestCompletable(), GetActiveQuestID and GetActiveQuestID(1))
        CompleteQuest()
        GetQuestReward()
        local e = J(GetNumActiveQuests(), GetNumQuestLogEntries(), GetMoney(), C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(200))
        SelectQuestLogEntry(1)
        return table.concat({ idle, a, b, c, d, e, table.concat(got, ",") }, "#")
    end, ERA), "returned [0|0|0|false|0#1|1|Wolves|Sacks|false|0|false|false|100#100|2|Linen Cloth||cffffffff|Hitem:2592:0:0:0:0:0:0:0:60:0:0:0:0:0:0|h[Wool Cloth]|h|r#0|2|0#200|true|nil#0|1|50|true#QUEST_DETAIL,QUEST_ACCEPTED|2|100,QUEST_FINISHED,QUEST_PROGRESS,QUEST_COMPLETE,PLAYER_MONEY,QUEST_TURNED_IN|200|0|50,QUEST_FINISHED]")
end)

test("level 9 bar-api: a quest with a reward choice is not turned in without the choice; the quest log entry reads its rewards and XP", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ questgiver = { available = {}, active = { { id = 7, title = "Choose", completable = true, choices = { 2589, 2592 }, rewardMoney = 10 } } },
            quests = { { id = 7, title = "Choose", objectives = {}, rewardXP = 900, rewards = { { id = 2589, count = 2 } }, watched = true } } })
        SelectActiveQuest(1)
        GetQuestReward(nil)
        local kept = GetNumQuestLogEntries()
        GetQuestReward(2)
        local logged = J(GetNumQuestLogEntries(), GetMoney())
        ctx.character({ quests = { { id = 7, title = "Choose", objectives = {}, rewardXP = 900, rewards = { { id = 2589, count = 2 } }, watched = true } } })
        SelectQuestLogEntry(1)
        local a = J(GetQuestLogRewardXP(), GetQuestLogItemLink("reward", 1) ~= nil, GetQuestLogItemLink("reward", 2), IsQuestWatched(1))
        RemoveQuestWatch(1)
        return J(kept, logged, a, IsQuestWatched(1))
    end, ERA), "returned [1|0|10|900|true|nil|true|false]")
end)

test("level 9 bar-api: loot slots, loot rolls and a repair answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_SLOT_CLEARED", "LOOT_CLOSED", "CANCEL_LOOT_ROLL", "START_LOOT_ROLL", "PLAYER_MONEY")
        ctx.character({ loot = { 2589, { money = 150 }, { id = 2592, count = 2 } }, money = 100,
            lootRolls = { { item = 2592, timeLeft = 30000, canNeed = false, bop = true } },
            equipment = { [1] = { id = 12640, durability = 20, maxDurability = 60, repairCost = 5 } }, merchant = { canRepair = true } })
        local a = J(GetLootSlotType(1), GetLootSlotType(2), GetLootSlotType(3), GetLootSlotType(4))
        LootSlot(1); LootSlot(2)
        local b = J(LootSlotHasItem(1), GetLootSlotLink(1), GetMoney(), C_Container.GetContainerNumFreeSlots(0), GetNumLootItems(), GetLootSlotType(1))
        local c = J(GetLootRollItemInfo(1)) .. "|" .. J(GetLootRollTimeLeft(1), GetLootRollItemLink(1) ~= nil, GetLootRollTimeLeft(2))
        RollOnLoot(1, 2)
        local d = J(GetLootRollTimeLeft(1), CanMerchantRepair())
        CloseLoot()
        local before = GetMoney()
        RepairAllItems()
        return table.concat({ a, b, c, d, J(GetNumLootItems(), before, GetMoney(), GetInventoryItemDurability(1)), table.concat(got, ",") }, "#")
    end, ERA), "returned [1|2|1|0#false|nil|250|15|3|0#132911|Wool Cloth|1|1|true|false|true|false|30000|true|0#0|true#0|250|50|60|60#PLAYER_MONEY,START_LOOT_ROLL|1|30000,LOOT_SLOT_CLEARED|1,PLAYER_MONEY,LOOT_SLOT_CLEARED|2,CANCEL_LOOT_ROLL|1,LOOT_CLOSED,PLAYER_MONEY]")
end)

test("level 9 bar-api: crafts, battlegrounds, arena opponents, bindings, channels, Battle.net friends, mirror timers and the Encounter Journal selection", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetNumCrafts(), GetBattlefieldStatus(1), GetNumBattlefieldScores(), GetNumBindings(), GetModifiedClick("AUTOLOOTTOGGLE"), GetChannelName(1), BNGetNumFriends(),
            GetMirrorTimerInfo(1), GetNumMacros())
        ctx.character({ craft = { name = "Enchanting", recipes = { { name = "Enchant Bracer", reagents = { { 2589, 2 } }, item = 2592 } } },
            tradeskill = { name = "Tailoring", rank = 5, max = 75, recipes = { { name = "Linen Bag", reagents = { { 2589, 6 } }, item = 4238 } } },
            pvp = { queues = { { status = "queued", mapName = "Warsong Gulch", instanceID = 0, teamSize = 0, expires = 5000 } },
                scores = { { name = "Anna", killingBlows = 2, honorableKills = 5, deaths = 1, faction = 1, class = "Priest", classToken = "PRIEST" } }, arena = { { specID = 62, gender = 3 } } },
            bindings = { list = { { command = "ACTIONBUTTON1", category = "ACTIONBAR", key1 = "1" } }, modifiedClick = { AUTOLOOTTOGGLE = "SHIFT" } },
            channels = { { name = "General - Elwynn Forest", instanceID = 1 }, { name = "Trade" } }, bnet = { friends = { { online = true, favorite = true }, {} } },
            mirror = { { timer = "BREATH", value = 30000, max = 60000, scale = -1, label = "Breath" } },
            macros = { { name = "Heal", body = "/cast Flash Heal" }, { name = "Mine", body = "#showtooltip\n/cast [@mouseover] Smite", character = true } }, known = { 2061, 585 },
            spellbook = { tabs = { { name = "General", spells = { 2061, 585 } } } } })
        SetModifiedClick("SELFCAST", "ALT")
        EJ_SelectTier(3); EJ_SelectInstance(63)
        return table.concat({ idle, J(GetNumCrafts(), GetCraftInfo(1)), J(GetCraftNumReagents(1), GetCraftReagentInfo(1, 1)), J(GetCraftItemLink(1) ~= nil, GetCraftReagentItemLink(1, 1) ~= nil, GetCraftDisplaySkillLine()),
            J(GetTradeSkillItemLink(1) ~= nil, GetTradeSkillReagentItemLink(1, 1) ~= nil), J(GetBattlefieldStatus(1)), J(GetBattlefieldPortExpiration(1), GetNumBattlefieldScores(), GetBattlefieldScore(1)),
            J(GetNumArenaOpponentSpecs(), GetArenaOpponentSpec(1)), J(GetNumBindings(), GetBinding(1), GetModifiedClick("AUTOLOOTTOGGLE"), GetModifiedClick("SELFCAST")),
            J(GetChannelName(2), GetChannelName("General - Elwynn Forest"), GetChannelName(3), GetChannelList()), J(BNGetNumFriends()), J(GetMirrorTimerInfo(1)),
            J(GetNumMacros(), GetMacroInfo(1), GetMacroInfo(121), GetMacroSpell(1), GetMacroSpell(121)), J(EJ_GetCurrentTier()) }, "#")
    end, ERA), "returned [0|none|0|0|SHIFT|0|0|UNKNOWN|0|0#1|Enchant Bracer||optimal|0|false|0|0#1|Linen Cloth|132889|2|0#true|true|Enchanting#true|true#queued|Warsong Gulch|0|0|0|0|false#5000|1|Anna|2|5|1|0|1|0|nil|Priest|PRIEST|0|0#1|62|3#1|ACTIONBUTTON1|SHIFT|ALT#2|1|0|1|General - Elwynn Forest|false|2|Trade|false#2|1|1|1#BREATH|30000|60000|-1|0|Breath#1|Heal|Mine|2061|585#3]")
end)

test("level 9 bar-api: macros and spells go on the cursor, a spell link and sub text answer from the spellbook", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ macros = { { name = "Heal", body = "/cast Flash Heal" } }, known = { 2061 },
            spellbook = { tabs = { { name = "General", spells = { 2061, { id = 585, rank = "Rank 2", passive = false }, { id = 20580, passive = true } } } } } })
        PickupMacro(1)
        local a = J(GetCursorInfo())
        PickupSpellBookItem(2, "spell")
        local b = J(GetCursorInfo())
        PickupSpell("Spell 20580")
        ClearCursor()
        local link, id = GetSpellLink(585)
        return table.concat({ a, b, J(link, id), J(GetSpellSubtext(585), IsPassiveSpell(20580), IsPassiveSpell(585), IsUsableSpell(2061), IsUsableSpell(9999), IsSpellKnownOrOverridesKnown(2061)) }, "#")
    end, ERA), "returned [macro|1#spell|2|spell|585#|cff71d5ff|Hspell:585:0|h[Smite]|h|r|585#Rank 2|true|false|true|false|true]")
end)

test("level 9 bar-api: the pet's actions, experience and spells answer from the pet state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(PetHasActionBar(), GetPetActionInfo(1), HasPetSpells(), GetPetExperience())
        ctx.character({ pet = { name = "Rex", actions = { { name = "Attack", texture = 132152, active = true, autoCastAllowed = false, spellID = 1 } }, spells = 4, xp = 50, xpMax = 200 },
            cooldowns = { petactions = { [1] = { start = 10, duration = 5 } } } })
        PickupPetAction(1)
        return idle .. "#" .. J(PetHasActionBar(), GetPetActionInfo(1), GetPetActionInfo(2), HasPetSpells(), GetPetExperience(), GetPetActionCooldown(1), GetCursorInfo())
    end, ERA), "returned [false|nil|nil|0|0#true|Attack|nil|4|50|10|petaction|1]")
end)

test("level 9 bar-api: the census gives the classes, the expansion, number abbreviation, coin strings and GetText", function()
    T.eq(ok(9, function()
        return J(GetNumClasses(), GetClassInfo(1), GetClassInfo(11), GetClassInfo(6), GetClassInfo(99)) .. "#" .. J(AbbreviateNumbers(999), AbbreviateNumbers(1000), AbbreviateNumbers(1234), AbbreviateNumbers(15500), AbbreviateNumbers(1250000),
            AbbreviateNumbers(25000000), AbbreviateNumbers(123456789)) .. "#" .. (J(GetCoinTextureString(0), GetCoinTextureString(12345, 12), GetCoinTextureString(30000)):gsub("\\", "/")) .. "#" ..
            J(GetText("FACTION_STANDING_LABEL1", 2), GetText("FACTION_STANDING_LABEL1", 3), GetText("NOT_A_TOKEN"), GetExpansionLevel(), GetMaxLevelForPlayerExpansion(),
            ClassicExpansionAtLeast and ClassicExpansionAtLeast(0), DoesTemplateExist and DoesTemplateExist("NoSuchTemplate"))
    end, ERA), "returned [9|Warrior|Druid|nil#999|1K|1.2K|15K|1.2M|25M|12M#0|TInterface/MoneyFrame/UI-CopperIcon:14:14:2:0|t|1|TInterface/MoneyFrame/UI-GoldIcon:12:12:2:0|t 23|TInterface/MoneyFrame/UI-SilverIcon:12:12:2:0|t 45|TInterface/MoneyFrame/UI-CopperIcon:12:12:2:0|t|3|TInterface/MoneyFrame/UI-GoldIcon:14:14:2:0|t#Hated|Hated|nil|0|60|true|false]")
    T.eq(ok(8, function() return J(UnitCastingInfo("player"), GetNumClasses(), AbbreviateNumbers(1234)) end, ERA), "returned [nil|nil]")
end)

test("level 9 bar-api: the spec groups, a title, the net stats, the time played and a screenshot answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("TIME_PLAYED_MSG", "SCREENSHOT_SUCCEEDED", "PLAYER_ALIVE")
        local idle = J(GetNumTalentGroups(), GetActiveTalentGroup(), GetNetStats(), IsTrialAccount(), LoggingCombat(), GetBindLocation())
        ctx.character({ player = { net = { bandwidthIn = 1.5, latencyHome = 30, latencyWorld = 45 }, timePlayed = { total = 1000, level = 60 }, trial = true, bindLocation = "Goldshire",
            dead = true }, talents = { groups = 2, activeGroup = 2, tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 3, maxRank = 5, id = 9 } } }, { name = "Fury", talents = {} } } } })
        RequestTimePlayed(); Screenshot(); LoggingCombat(true); RepopMe()
        return idle .. "#" .. J(GetNumTalentGroups(), GetActiveTalentGroup(), GetNetStats(), IsTrialAccount(), LoggingCombat(), GetBindLocation(), GetPrimaryTalentTree(), UnitIsGhost("player"), UnitIsDead("player")) ..
            "#" .. table.concat(got, ",")
    end, ERA), "returned [1|1|0|false|false|#2|2|1.5|true|true|Goldshire|1|true|false#TIME_PLAYED_MSG|1000|60,SCREENSHOT_SUCCEEDED,PLAYER_ALIVE]")
end)

test("level 9 bar-api: a clean state gives the old idle answers and a bad area raises", function()
    charError({ questgiver = { available = { {} } } }, "needs a title")
    charError({ macros = { {} } }, "needs a name")
    charError({ lootRolls = { {} } }, "needs an item")
    T.eq(ok(9, function(ctx)
        ctx.character({ casting = { player = { name = "X", spellID = 1 } }, questgiver = { available = { { title = "A" } } }, cursor = { type = "item", id = 2589 } })
        ctx.character({ reset = true })
        return J(UnitCastingInfo("player"), GetNumAvailableQuests(), CursorHasItem(), GetCursorInfo())
    end, ERA), "returned [nil|0|false|nil]")
end)
test("level 9 bar-api: abandoning a quest, weapon enchants, inspect range and the guild invite setting answer from the state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 1, title = "A", objectives = {} }, { id = 2, title = "B", objectives = {} } },
            player = { weaponEnchants = { main = { expires = 600000, charges = 0, id = 1 } } },
            target = { name = "Anna", class = "PRIEST", distance = 20 }, focus = { name = "Far", class = "MAGE", distance = 40 }, mouseover = { name = "Wolf", distance = 5 } })
        SelectQuestLogEntry(1); SetAbandonQuest(); AbandonQuest()
        local before = J(GetWeaponEnchantInfo())
        ctx.character({ player = { weaponEnchants = false } })
        SetAutoDeclineGuildInvites(true)
        return J((GetNumQuestLogEntries()), (GetQuestLogTitle(1))) .. "#" .. before .. "#" .. J(GetWeaponEnchantInfo()) .. "#" ..
            J(CanInspect("target"), CanInspect("focus"), CanInspect("mouseover"), CanInspect("nobody")) .. "#" .. J(GetAutoDeclineGuildInvites and GetAutoDeclineGuildInvites())
    end, ERA), "returned [1|B#true|600000|0|1|false|0|0|0|false|0|0|0#false|0|0|0|false|0|0|0|false|0|0|0#true|false|false|false#true]")
end)
-- === end of feat/bar-api ===

-- === feat/bar-defaults2: casts, nameplates, gossip, the encounter timeline, friends, the group finder, challenge mode, secrets and traits ===
-- Each area is empty at first and a test fills it with ctx.character; the answers follow the documented shapes.
do
    local function J(...) local o = {}; for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end; return table.concat(o, "|") end
    local function watch(...)
        local got = {}
        local f = CreateFrame("Frame")
        for _, ev in ipairs({ ... }) do f:RegisterEvent(ev) end
        f:SetScript("OnEvent", function(_, ev, ...) got[#got + 1] = J(ev, ...) end)
        return got
    end
    local function nz(...) return tostring((...)) end
    local function r1(x) return ("%.1f"):format(x) end

    test("level 9 bar2: a unit's cast answers the cast and channel info and the duration objects, and nothing without a cast", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(UnitCastingInfo("target")), nz(UnitChannelInfo("player")), UnitCastingDuration("player"):IsZero(), UnitChannelDuration("player"):GetTotalDuration())
            ctx.character({ target = { name = "Boar", cast = { name = "Fireball", spellID = 133, duration = 2.5, elapsed = 0.5, notInterruptible = true } },
                player = { cast = { name = "Fire Breath", spellID = 357208, channel = true, duration = 3, stages = { 1, 1, 1 }, hold = 1 } } })
            local name, text, _, startMs, endMs, trade, castID, noInt, spellID = UnitCastingInfo("target")
            local d = UnitCastingDuration("target")
            local cname, _, _, _, _, _, cNoInt, cSpell, empowered, nStages = UnitChannelInfo("player")
            local p, ph = UnitEmpoweredStagePercentages("player"), UnitEmpoweredStagePercentages("player", true)
            return idle .. "#" .. J(name, text, endMs - startMs, trade, noInt, spellID, nz(UnitChannelInfo("target")), nz(UnitCastingInfo("player"))) .. "#" ..
                J(d:GetTotalDuration(), r1(d:GetRemainingDuration()), cname, cNoInt, cSpell, empowered, nStages, UnitChannelDuration("player"):GetTotalDuration(),
                UnitEmpoweredChannelDuration("player"):GetTotalDuration(), UnitEmpoweredChannelDuration("player", true):GetTotalDuration(), #p, r1(p[1] * 3), p[3],
                r1(ph[1] * 4), ph[3], J(unpack(UnitEmpoweredStageDurations("player"))))
        end, FOREVER), "returned [nil|nil|true|0#Fireball|Fireball|2500|false|true|133|nil|nil#2.5|2.0|Fire Breath|false|357208|true|3|3|3|4|3|1.0|1|1.0|0.75|1|1|1]")
    end)

    test("level 9 bar2: a bad cast raises with its shape", function()
        local _, s = at(9, function(ctx) ctx.character({ target = { name = "Boar", cast = { name = "Fireball" } } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(nz(s.detail):find("a cast is { name", 1, true), nz(s.detail))
    end)

    test("level 9 bar2: a nameplate per listed unit, the added and removed events, and the plate of a unit by token", function()
        T.eq(ok(9, function(ctx)
            local got = watch("NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED")
            local idle = J(#C_NamePlate.GetNamePlates(), nz(C_NamePlate.GetNamePlateForUnit("nameplate1")))
            ctx.character({ nameplates = { { name = "Boar", guid = "Creature-0-0-0-0-1-0000000001" }, { name = "Wolf" } },
                target = { name = "Boar", guid = "Creature-0-0-0-0-1-0000000001" } })
            local plates = C_NamePlate.GetNamePlates()
            local viaTarget = C_NamePlate.GetNamePlateForUnit("target")
            local a = J(#plates, plates[2].namePlateUnitToken, plates[2].UnitFrame.unit, UnitName("nameplate2"), viaTarget == plates[1], nz(C_NamePlate.GetNamePlateForUnit("focus")))
            C_NamePlate.SetNamePlateSize(120, 50)
            local size = J(C_NamePlate.GetNamePlateSize())
            ctx.character({ nameplates = {} })
            return idle .. "#" .. a .. "#" .. size .. "#" .. J(#C_NamePlate.GetNamePlates(), UnitExists("nameplate1")) .. "#" .. table.concat(got, ",")
        end, ERA), "returned [0|nil#2|nameplate2|nameplate2|Wolf|true|nil#120|50#0|false#NAME_PLATE_UNIT_ADDED|nameplate1,NAME_PLATE_UNIT_ADDED|nameplate2,NAME_PLATE_UNIT_REMOVED|nameplate1,NAME_PLATE_UNIT_REMOVED|nameplate2]")
    end)

    test("level 9 bar2: gossip options, quests and friendship answer the documented structs and are empty at first", function()
        T.eq(ok(9, function(ctx)
            local idle = J(#C_GossipInfo.GetOptions(), #C_GossipInfo.GetAvailableQuests(), #C_GossipInfo.GetActiveQuests(), GetNumAvailableQuests(), C_GossipInfo.GetFriendshipReputation(1).standing)
            ctx.character({ gossip = { options = { { gossipOptionID = 40, name = "Browse your goods", icon = 130 }, { name = "Train me" } },
                availableQuests = { { title = "Wolves", questID = 77 } }, activeQuests = { { title = "Boars", questID = 78, isComplete = true } },
                friendship = { friendshipFactionID = 9, standing = 4200, name = "Friend", text = "Pal" } } })
            local o = C_GossipInfo.GetOptions()
            C_GossipInfo.SelectOption(40, "x", true)
            return idle .. "#" .. J(#o, o[1].name, o[1].orderIndex, o[2].gossipOptionID, o[2].status, #o[1].rewards, C_GossipInfo.GetAvailableQuests()[1].title,
                C_GossipInfo.GetAvailableQuests()[1].isTrivial, C_GossipInfo.GetActiveQuests()[1].isComplete, GetNumAvailableQuests(), GetNumActiveQuests(),
                C_GossipInfo.GetNumActiveQuests(), C_GossipInfo.GetFriendshipReputation(9).standing, C_GossipInfo.GetFriendshipReputation(9).maxRep) .. "#" ..
                J(ctx.character().gossip.selected.id, ctx.character().gossip.selected.confirmed)
        end, FOREVER), "returned [0|0|0|0|0#2|Browse your goods|0|2|0|0|Wolves|false|true|0|0|1|4200|0#40|true]")
    end)

    test("level 9 bar2: the encounter timeline lists the events, their state and the time left, and fires the added event", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ENCOUNTER_TIMELINE_EVENT_ADDED", "ENCOUNTER_TIMELINE_EVENT_REMOVED")
            local idle = J(#C_EncounterTimeline.GetEventList(), nz(C_EncounterTimeline.GetEventInfo(1)), C_EncounterTimeline.GetViewType())
            ctx.character({ encounters = { viewType = 1, events = { { id = 5, spellID = 99, spellName = "Cleave", duration = 30, elapsed = 10 },
                { id = 6, spellName = "Pause", duration = 20, elapsed = 5, state = 1 } } } })
            local info = C_EncounterTimeline.GetEventInfo(5)
            local out = J(#C_EncounterTimeline.GetEventList(), info.spellName, info.severity, nz(info.elapsed), C_EncounterTimeline.GetEventState(5), C_EncounterTimeline.GetEventState(6),
                r1(C_EncounterTimeline.GetEventTimeRemaining(5)), C_EncounterTimeline.GetEventTimeRemaining(6), C_EncounterTimeline.GetViewType(), nz(C_EncounterTimeline.GetEventState(9)))
            ctx.character({ encounters = { events = {} } })
            return idle .. "#" .. out .. "#" .. #got
        end, FOREVER), "returned [0|nil|0#2|Cleave|0|nil|0|1|20.0|15|1|nil#4]")
    end)

    test("level 9 bar2: friends and Battle.net accounts answer from the social state, empty at first", function()
        T.eq(ok(9, function(ctx)
            local idle = J(C_FriendList.GetNumFriends(), BNGetNumFriends(), nz(C_BattleNet.GetAccountInfoByID(1)), nz(C_FriendList.GetFriendInfo("Nobody")))
            ctx.character({ social = { friends = { { name = "Anna", level = 20, connected = true, className = "Mage" }, { name = "Bob", level = 5 } },
                bnet = { { bnetAccountID = 11, accountName = "Pal", battleTag = "Pal#0001", games = { { gameAccountID = 21, characterName = "Palchar", isOnline = true, playerGuid = "Player-1-2" } } },
                    { bnetAccountID = 12, games = {} } } } })
            local a = C_BattleNet.GetAccountInfoByID(11)
            return idle .. "#" .. J(C_FriendList.GetNumFriends(), C_FriendList.GetNumOnlineFriends(), C_FriendList.GetFriendInfo("Anna").className, C_FriendList.GetFriendInfo(2).name,
                C_FriendList.GetFriendInfo("Bob").connected, J(BNGetNumFriends()), a.battleTag, a.gameAccountInfo.characterName, a.gameAccountInfo.clientProgram,
                C_BattleNet.GetFriendAccountInfo(2).bnetAccountID, C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.GetFriendGameAccountInfo(1, 1).gameAccountID,
                C_BattleNet.GetGameAccountInfoByID(21).isOnline, C_BattleNet.GetGameAccountInfoByGUID("Player-1-2").characterName, nz(C_BattleNet.GetGameAccountInfoByID(99)))
        end, FOREVER), "returned [0|0|nil|nil#2|1|Mage|Bob|false|2|1|0|0|Pal#0001|Palchar|WoW|12|1|21|true|Palchar|nil]")
    end)

    test("level 9 bar2: the group finder and challenge mode answer from their areas", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(C_LFGList.GetActivityInfoTable(5)), nz(C_LFGList.GetSearchResultInfo(1)), nz(C_ChallengeMode.GetActiveChallengeMapID()),
                C_ChallengeMode.IsChallengeModeActive(), #C_ChallengeMode.GetMapTable(), nz(C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player")))
            ctx.character({ lfg = { activities = { [5] = { fullName = "Dungeon", shortName = "Dg", categoryID = 2 } },
                results = { { searchResultID = 3, name = "Group", numMembers = 4, activityIDs = { 5 } } } },
                challenge = { active = 375, maps = { { id = 375, name = "Mists", timeLimit = 1800, texture = 5 }, { id = 376, name = "Necrotic" } }, rating = { currentSeasonScore = 1500 } } })
            local nm, id, limit, tex, bg, map = C_ChallengeMode.GetMapUIInfo(375)
            return idle .. "#" .. J(C_LFGList.GetActivityInfoTable(5).fullName, C_LFGList.GetActivityInfoTable(5).isPvpActivity, C_LFGList.GetSearchResultInfo(3).numMembers,
                C_LFGList.GetSearchResultInfo(3).isDelisted, nz(C_LFGList.GetSearchResultInfo(4)), C_ChallengeMode.GetActiveChallengeMapID(), C_ChallengeMode.IsChallengeModeActive(),
                table.concat(C_ChallengeMode.GetMapTable(), ","), nm, id, limit, tex, bg, map, C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player").currentSeasonScore,
                #C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player").runs)
        end, FOREVER), "returned [nil|nil|nil|false|0|nil#Dungeon|false|4|false|nil|375|true|375,376|Mists|375|1800|5|0|0|1500|0]")
    end)

    test("level 9 bar2: secrets are never restricted on the classic client, and follow the secrets area on the other", function()
        local function f(ctx)
            local idle = J(C_Secrets.ShouldAurasBeSecret(), C_Secrets.HasSecretRestrictions(), C_Secrets.GetSpellAuraSecrecy(1))
            ctx.character({ secrets = { auras = true, spellAuras = { [7] = 1 } } })
            local a = J(C_Secrets.ShouldAurasBeSecret(), C_Secrets.ShouldUnitAuraIndexBeSecret(), C_Secrets.ShouldUnitIdentityBeSecret(), C_Secrets.HasSecretRestrictions(),
                C_Secrets.GetSpellAuraSecrecy(7), C_Secrets.GetSpellAuraSecrecy(8), issecretvalue(1))
            ctx.character({ secrets = { all = true } })
            return idle .. "#" .. a .. "#" .. J(C_Secrets.ShouldUnitIdentityBeSecret(), C_Secrets.CanCompareUnitTokens())
        end
        T.eq(ok(9, f, FOREVER), "returned [false|false|0#true|true|false|true|1|0|false#true|false]")
        T.eq(ok(9, f, ERA), "returned [false|false|0#false|false|false|false|0|0|false#false|true]")
    end)

    test("level 9 bar2: trait trees, configs and talents answer what a test fills, and nothing before", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(C_ClassTalents.GetActiveConfigID()), nz(C_Traits.GetConfigInfo(1)), #C_Traits.GetTreeNodes(2), #C_ClassTalents.GetConfigIDsBySpecID(71), #C_SpecializationInfo.GetAllSelectedPvpTalentIDs())
            ctx.character({ traits = { activeConfigID = 1, configs = { [1] = { ID = 1, name = "Build", treeIDs = { 2 } } }, nodes = { [10] = { ID = 10, ranksPurchased = 1 } },
                entries = { [20] = { definitionID = 30 } }, definitions = { [30] = { spellID = 99 } }, trees = { [2] = { nodes = { 10 }, info = { ID = 2 } } },
                bySpec = { [71] = { 1 } }, lastSelected = { [71] = 1 }, pvpTalents = { 5, 6 }, talents = { [8] = { talentID = 8, name = "Sprint" } } } })
            return idle .. "#" .. J(C_ClassTalents.GetActiveConfigID(), C_Traits.GetConfigInfo(1).name, C_Traits.GetNodeInfo(1, 10).ranksPurchased, C_Traits.GetEntryInfo(1, 20).definitionID,
                C_Traits.GetDefinitionInfo(30).spellID, C_Traits.GetTreeNodes(2)[1], C_Traits.GetTreeInfo(1, 2).ID, C_ClassTalents.GetConfigIDsBySpecID(71)[1],
                C_ClassTalents.GetLastSelectedSavedConfigID(71), #C_SpecializationInfo.GetAllSelectedPvpTalentIDs(), C_SpecializationInfo.GetTalentInfo({ talentID = 8 }).name,
                nz(C_Traits.GetNodeInfo(1, 11)))
        end, FOREVER), "returned [nil|nil|0|0|0#1|Build|1|30|99|10|2|1|1|2|Sprint|nil]")
    end)

    test("level 9 bar2: mirror timers, equipment sets, spell costs, loot method, summons, race and tooltip data come from the state", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(GetMirrorTimerProgress("BREATH")), RegionalUniqueNamesEnabled(), #C_EquipmentSet.GetEquipmentSetIDs(), #C_Spell.GetSpellPowerCost(1), C_PartyInfo.GetLootMethod() == Enum.LootMethod.Personal,
                C_IncomingSummon.IncomingSummonStatus("player"), UnitRealmRelationship("player"), nz(UnitPvpClassification("player")), nz(UnitPhaseReason("player")))
            ctx.character({ mirrors = { { timer = "BREATH", value = 30000, maxvalue = 60000, scale = -1, label = "Breath" } }, equipmentSets = { [4] = { name = "Tank" }, [2] = { name = "Heal" } },
                player = { regionalNames = true, spellCosts = { [1] = { { name = "RAGE", cost = 10, type = 1 } } }, summonStatus = 1, realmRelation = 2, pvpClassification = "FlagCarrierHorde", phaseReason = 1, nextCast = 77 },
                group = { type = "party", members = { { name = "Anna" } } }, chatBubbles = { 1 }, cooldowns = { spells = { [9] = { charges = { current = 1, max = 2, start = 100, duration = 8 }, lossOfControl = { start = 5, duration = 3 } } } } })
            local c = C_Spell.GetSpellPowerCost(1)[1]
            local t = C_TooltipInfo.GetUnit("player")
            local d = C_Spell.GetSpellChargeDuration(9)
            return idle .. "#" .. J(GetMirrorTimerProgress("BREATH"), J(GetMirrorTimerInfo(1)), RegionalUniqueNamesEnabled(), table.concat(C_EquipmentSet.GetEquipmentSetIDs(), ","), c.name, c.cost, c.minCost,
                C_PartyInfo.GetLootMethod() == Enum.LootMethod.Group, C_IncomingSummon.IncomingSummonStatus("player"), UnitRealmRelationship("player"), UnitPvpClassification("player") == Enum.PvPUnitClassification.FlagCarrierHorde,
                UnitPhaseReason("player"), C_AssistedCombat.GetNextCastSpell(), #C_ChatBubbles.GetAllChatBubbles(), d:GetTotalDuration(), C_Spell.GetSpellLossOfControlCooldownInfo(9).duration,
                C_Spell.GetSpellLossOfControlCooldownInfo(10).duration, t.type, t.lines[1].leftText == UnitName("player"), nz(C_TooltipInfo.GetUnit("focus")))
        end, FOREVER), "returned [nil|false|0|0|true|0|1|nil|nil#30000|BREATH|30000|60000|-1|0|Breath|true|2,4|RAGE|10|10|true|1|2|true|1|77|1|8|3|0|2|true|nil]")
    end)
end
-- === end of feat/bar-defaults2 ===
-- ==== feat/l9-v17-consumers: CTProbe v17 recordings (tests/fake_recorded.lua, tests/fake_measured.lua) ====
-- The fixtures are small and invented (tests/fixtures/Level9Rec, tests/fixtures/measured-values-v17.json); the real recordings are not in the tests.
local REC = { recordings = "tests/fixtures/Level9Rec" }
local MV17 = "tests/fixtures/measured-values-v17.json"

test("feat/l9-v17-consumers: a recorded atlas answers its size and coordinates; level 8 and an unrecorded atlas keep the 16 by 16 stub", function()
    local function f()
        local a = C_Texture.GetAtlasInfo("Fixture-Icon")
        local other = C_Texture.GetAtlasInfo("Not-Recorded")
        return a.width, a.height, a.rawSize.x, a.rightTexCoord, a.file, other and other.width
    end
    T.eq(ok(9, f, nil, REC), "returned [24, 32, 24, 0.5, 12345, 16]")
    T.eq(ok(8, f, nil, REC), "returned [16, 16, 16, 1, 0, 16]")
    T.eq(ok(9, function() return C_Texture.GetAtlasInfo("fixture-icon").height end, nil, REC), "returned [32]", "the name is not case sensitive")
    T.eq(ok(9, f), "returned [16, 16, 16, 1, 0, 16]", "no recording: the answer before")
end)

test("feat/l9-v17-consumers: SetAtlas with useAtlasSize takes the recorded atlas size, and the markup helper reads it", function()
    local function f()
        local t = CreateFrame("Frame"):CreateTexture()
        t:SetAtlas("Fixture-Icon")
        local plain = t:GetWidth()
        t:SetAtlas("Fixture-Icon", true)
        return plain, t:GetWidth(), t:GetHeight(), t:GetAtlas()
    end
    T.eq(ok(9, f, nil, REC), "returned [0, 24, 32, Fixture-Icon]")
    T.eq(ok(9, function() return CreateAtlasMarkupWithAtlasSize("Fixture-Icon", 1, 2, nil, nil, nil, 2) end, FOREVER, REC), "returned [|A:Fixture-Icon:64:48:1:2|a]")
end)

test("feat/l9-v17-consumers: spell flags and text come from the recording; an unrecorded spell keeps the old answer", function()
    local function f()
        return IsPassiveSpell(1001), IsHarmfulSpell(1002), IsHelpfulSpell(1001), SpellHasRange(1001), IsAutoRepeatSpell(1002), GetSpellSubtext(1001),
            GetSpellDescription and GetSpellDescription(1001), (GetSpellBaseCooldown(1001)), select(2, GetSpellBaseCooldown(1001)), GetSpellPowerCost(1001)[1].cost,
            (IsPassiveSpell(99999999)) -- an id neither the fixture nor the bundled Era recording has
    end
    T.eq(ok(9, f, nil, REC), "returned [true, true, true, true, true, Rank 3, Fixture spell text, 6000, 1500, 25, nil]")
    T.eq(ok(9, function() return IsPassiveSpell(1001, "spell") end, nil, REC) ~= "returned [true]", true, "a spell book slot is not a spell id")
    T.eq(ok(9, function() return GetSchoolString(4), GetSchoolString(1) end, nil, REC), "returned [Fire, Physical]")
    T.eq(ok(8, function() return IsPassiveSpell(1001) end, nil, REC), "returned []")
end)

test("feat/l9-v17-consumers: Era talents come from the recorded trees with no points until the character has some", function()
    local function f()
        local name, icon, spent, bg = GetTalentTabInfo(1)
        local tn, ti, tier, col, rank, max, exc, avail = GetTalentInfo(1, 2)
        local pt, pc = GetTalentPrereqs(1, 2)
        return GetNumTalentTabs(), name, spent, bg, GetNumTalents(1), tn, tier, col, rank, max, exc, avail, pt, pc
    end
    T.eq(ok(9, f, nil, REC), "returned [2, Fixture Tree, 0, FixtureBackground, 2, Second, 2, 2, 0, 1, true, false, 1, 2]")
    T.eq(ok(9, function() GetNumTalents(1); return (select(5, GetTalentInfo(2, 1))) end, nil, REC), "returned [0]")
    T.ok(ok(8, function() return GetNumTalentTabs() end, nil, REC) ~= "returned [2]", "level 8 does not read the recording")
end)

test("feat/l9-v17-consumers: Forever traits come from the recorded specializations", function()
    local function f()
        local tree = C_ClassTalents.GetTraitTreeForSpec(9001)
        local nodes = C_Traits.GetTreeNodes(tree)
        local n = C_Traits.GetNodeInfo(1, nodes[1])
        local e = C_Traits.GetEntryInfo(1, n.entryIDs[1])
        local d = C_Traits.GetDefinitionInfo(e.definitionID)
        local specID, name, _, icon, role = GetSpecializationInfoForClassID(7, 1)
        return tree, #nodes, n.posX, n.currentRank, e.maxRanks, d.spellID, specID, name, role
    end
    T.eq(ok(9, f, FOREVER, REC), "returned [77, 1, 100, 0, 2, 1001, 9001, Fixture Spec, DAMAGER]")
end)

test("feat/l9-v17-consumers: item class names come from the recording", function()
    local function f() return GetItemClassInfo(2), (GetItemSubClassInfo(2, 7)), select(2, GetItemSubClassInfo(4, 1)), select(2, GetItemSubClassInfo(2, 7)), GetItemClassInfo(0) end
    local r9 = ok(9, f, nil, REC)
    T.ok(r9:find("^returned %[Fixture Weapon, Fixture Sword, true, false, "), r9)
    T.ok(ok(8, f, nil, REC):find("Fixture", 1, true) == nil)
end)

test("feat/l9-v17-consumers: item fields feed GetItemInfo and the item functions; the arity and nil positions are the recorded ones", function()
    local function f()
        local r = { GetItemInfo(5001) }
        local n = select("#", GetItemInfo(5001))
        return n, r[1], r[3], r[4], r[6], r[7], r[9], r[10], r[12], r[13], r[16], (r[2] or ""):find("Fixture Blade", 1, true) ~= nil
    end
    T.eq(ok(9, f, nil, REC), "returned [17, Fixture Blade, 3, 20, Fixture Weapon, Fixture Sword, INVTYPE_WEAPON, 135349, 2, 7, nil, true]")
    T.eq(ok(9, function() return GetItemFamily(5001), GetItemSpell(5001) end, nil, REC), "returned [0, Fixture Strike, 1001]")
    T.eq(ok(9, function() return IsUsableItem(5001), GetItemSetInfo(5001), GetItemStats("item:5001").ITEM_MOD_STRENGTH_SHORT end, nil, REC), "returned [true, 99, 4]")
    T.eq(ok(9, function() return GetItemInfoInstant(5002) end, nil, REC), "returned [5002, Fixture Weapon, Fixture Sword, INVTYPE_WEAPON, 135350, 2, 7]")
    T.eq(ok(9, function() return GetItemInfoInstant(5001) end, nil, REC), "returned [5001, Fixture Weapon, Fixture Sword, INVTYPE_WEAPON, 135349, 2, 7]")
    T.eq(ok(9, function() return GetItemInfo(5999) end, nil, REC), "returned []", "an item the recording lacks answers as before")
    T.eq(ok(8, function() return GetItemInfo(5001) end, nil, REC), "returned []", "level 8 answers nothing for it")
end)

test("feat/l9-v17-consumers: map groups and the area id come from the recorded maps", function()
    local function f()
        local list = C_Map.GetMapGroupMembersInfo(12)
        return C_Map.GetMapGroupID(100), C_Map.GetMapGroupID(102), #list, list[1].mapID, list[2].mapID, list[2].relativeHeightIndex, C_Map.GetMapInfo(100).areaID
    end
    T.eq(ok(9, f, nil, REC), "returned [12, nil, 2, 101, 100, 2, 4321]", "a map the recording gives no group has none (the map model, tests/fake_capi_state.lua)")
    T.eq(ok(8, function() return C_Map.GetMapGroupID(100), C_Map.GetMapInfo(100) and C_Map.GetMapInfo(100).areaID end, nil, REC), "returned [nil, nil]")
end)

test("feat/l9-v17-consumers: new frames answer the measured defaults, and a setter changes them", function()
    local function f()
        local fr, b = CreateFrame("Frame"), CreateFrame("Button")
        local before = { fr:IsMouseEnabled(), b:IsMouseEnabled(), fr:IsMovable(), fr:IsUserPlaced() }
        fr:EnableMouse(true); fr:SetMovable(true)
        return before[1], before[2], before[3], before[4], fr:IsMouseEnabled(), fr:IsMovable(), fr:IsForbidden(), fr.HasSecretValues and fr:HasSecretValues()
    end
    T.eq(ok(9, f, nil, REC), "returned [false, true, false, false, true, true, false, false]")
    T.eq(ok(9, function() return CreateFrame("Button"):IsMouseEnabled() end), "returned [true]", "no recording: the widget state model's default, which agrees with the recording")
end)

test("feat/l9-v17-consumers: frame level and strata follow the measured rules", function()
    local function f()
        local plain = CreateFrame("Frame")
        local parent = CreateFrame("Frame")
        parent:SetFrameStrata("DIALOG"); parent:SetFrameLevel(7)
        local child = CreateFrame("Frame", nil, parent)
        local a, b = child:GetFrameLevel(), child:GetFrameStrata()
        parent:SetFrameStrata("TOOLTIP"); parent:SetFrameLevel(20)
        child:SetFrameLevel(3)
        return plain:GetFrameLevel(), plain:GetFrameStrata(), a, b, child:GetFrameStrata(), child:GetFrameLevel(), UIParent:GetFrameLevel()
    end
    T.eq(ok(9, f, nil, REC), "returned [1, MEDIUM, 8, DIALOG, TOOLTIP, 3, 0]")
end)

test("feat/l9-v17-consumers: a button has no normal texture until one is set; a slider has a thumb at once", function()
    local function f()
        local b, s = CreateFrame("Button"), CreateFrame("Slider")
        local none = b:GetNormalTexture()
        b:SetNormalTexture("Interface\\Fixture\\Normal")
        local got = b:GetNormalTexture()
        return none, got and got:GetObjectType(), got and got:GetTexture(), s:GetThumbTexture() and s:GetThumbTexture():GetObjectType()
    end
    T.eq(ok(9, f, nil, REC), "returned [nil, Texture, Interface\\Fixture\\Normal, Texture]")
end)

test("fix/l9-test-isolation: the widget state model wins over a recorded reading: a button part keeps its blend mode and clears", function()
    local function f()
        local b = CreateFrame("Button")
        b:SetHighlightTexture("Interface\\Fixture\\H", "ADD")
        b:SetNormalTexture("Interface\\Fixture\\N")
        local nt = b:GetNormalTexture()
        b:ClearNormalTexture()
        return b:GetHighlightTexture():GetBlendMode(), b:GetNormalTexture() ~= nt
    end
    T.eq(ok(9, f, nil, REC), "returned [ADD, true]")
end)

test("feat/l9-v17-consumers: font string metrics scale from the measured sizes and wrap at a width", function()
    local function f()
        local fs = CreateFrame("Frame"):CreateFontString()
        fs:SetFont("Fonts\\FRIZQT__.TTF", 20, "")
        fs:SetText("abcd")
        local w20, h20 = fs:GetStringWidth(), fs:GetStringHeight()
        fs:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
        local w10 = fs:GetStringWidth()
        fs:SetText("abcdefgh")
        local w8 = fs:GetStringWidth()
        fs:SetText("The quick brown fox jumps over the lazy dog and keeps running")
        fs:SetWidth(60)
        local wrapLines, trunc = fs:GetNumLines(), fs:IsTruncated()
        fs:SetWordWrap(false)
        return w20, h20, w10, w8, wrapLines, trunc, fs:GetNumLines(), fs:IsTruncated()
    end
    T.eq(ok(9, f, nil, REC), "returned [40, 20, 20, 40, 6, false, 1, true]")
end)

test("feat/l9-v17-consumers: the mouse is over the world, and a PlayerModel keeps what was set", function()
    T.eq(ok(9, function() WorldFrame = WorldFrame or CreateFrame("Frame"); local list = GetMouseFoci(); return #list, list[1] == WorldFrame end, nil, REC), "returned [1, true]")
    local function f()
        local m = CreateFrame("PlayerModel")
        local a = m:GetDisplayInfo()
        m:SetDisplayInfo(77)
        local b = m:GetDisplayInfo()
        m:SetModel(123)
        local c = m:GetModelFileID()
        m:SetModel("path.m2")
        local d = m:GetModelFileID()
        m:ClearModel()
        return a, b, c, d, m:GetModelFileID()
    end
    T.eq(ok(9, f, nil, REC), "returned [nil, 77, 123, 166, nil]")
end)

test("feat/l9-v17-consumers: SimpleHTML content height follows the recorded paragraphs", function()
    local function f()
        local h = CreateFrame("SimpleHTML")
        h:SetWidth(200)
        h:SetText("<html><body><p>a</p><p>b</p></body></html>")
        local two = h:GetContentHeight()
        h:SetText("<html><body><p>a</p></body></html>")
        local one = h:GetContentHeight()
        h:SetWidth(0)
        return one, two, h:GetContentHeight()
    end
    T.eq(ok(9, f, nil, REC), "returned [14, 28, 15]")
end)

test("feat/l9-v17-consumers: new measured values answer by exact template, the formatter, the daily reset and the minimap zoom", function()
    withMeasured(MV17)
    T.eq(ok(9, function() return C_Map.GetAreaInfo(4321), C_Map.GetAreaInfo(4322) end), "returned [Fixture Area, nil]", "another area is not the nearest one: the area model answers it (nothing)")
    T.eq(ok(9, function() return C_ChatInfo.GetChannelShortcutForChannelID(1), C_ChatInfo.GetChannelShortcutForChannelID(2) end), "returned [G, ]", "another channel is not the nearest one")
    T.eq(ok(9, function() local id, name, _, icon, role = GetSpecializationInfoForClassID(7, 1); return id, name, icon, role, GetSpecializationInfoForClassID(8, 1) end),
        "returned [9001, Fixture Spec, 135000, DAMAGER]")
    T.eq(ok(9, function() local f = CreateFromMixins(SecondsFormatterMixin); f:Init(0, 2); return f:Format(93), f:Format(93, 2), f:Format(5, 2) end),
        "returned [1m 33s, 1m 33s, 5 Secs]")
    -- 3600 s left at server time 1000000: the reset is at 1003600; a day apart from there
    T.eq(ok(9, function()
        local now = 1000600
        _G.GetServerTime = function() return now end
        local a = C_DateAndTime.GetSecondsUntilDailyReset()
        now = 1003700
        return a, C_DateAndTime.GetSecondsUntilDailyReset()
    end), "returned [3000, 86300]", "the next reset is a day on")
    T.eq(ok(9, function() return C_GameRules.IsGameRuleActive(10), C_GameRules.IsGameRuleActive(213) end, FOREVER), "returned [true, false]")
    T.eq(ok(9, function() return C_Minimap.GetViewRadius() end, FOREVER), "returned [300]", "zoom 0")
end)
-- === end of feat/l9-v17-consumers ===

-- === feat/bar-final: state models of the last calls addons make, and the Blizzard source the fake client reads for them ===
local function tmpTree(files)
    local dir = os.tmpname()
    os.remove(dir)
    os.execute("mkdir -p " .. dir)
    for path, text in pairs(files) do
        local sub = path:match("^(.*)/[^/]*$")
        if sub then os.execute("mkdir -p " .. dir .. "/" .. sub) end
        local f = assert(io.open(dir .. "/" .. path, "w")); f:write(text); f:close()
    end
    return dir
end

test("feat/bar-final: a TOC lists a [Family] and a [Game] folder, an XML file's Lua and a vanilla-only line", function()
    local U = dofile("tests/fake_uisource.lua")
    U.loadfile = loadfile
    local dir = tmpTree({
        ["Blizzard_X/Classic/MapUtil.lua"] = "MapUtil = {}", ["Blizzard_X/Vanilla/Quest.lua"] = "A = 1", ["Blizzard_X/Vec.xml"] = '<Ui><Script file="Vector.lua"/><Include file="Sub\\More.xml"/></Ui>',
        ["Blizzard_X/Vector.lua"] = "V = 1", ["Blizzard_X/Sub/More.xml"] = '<Ui><Script file="Deep.lua"/></Ui>', ["Blizzard_X/Sub/Deep.lua"] = "D = 1",
    })
    local toc = "[Family]\\MapUtil.lua\n[Game]\\Quest.lua [AllowLoadGameType vanilla, tbc]\n[Game]\\Cata.lua [AllowLoadGameType cata]\nVec.xml\nVector.lua\n"
    T.same(U.luaFiles(dir, "Blizzard_X", toc, U.GAME_TYPES.era, "era", true), { "Classic/MapUtil.lua", "Vanilla/Quest.lua", "Vector.lua", "Sub/Deep.lua" }, "late: folders resolve, XML Lua joins in order")
    T.same(U.luaFiles(dir, "Blizzard_X", toc, U.GAME_TYPES.era, "era", false), { "Vector.lua", "Sub/Deep.lua" }, "first pass: the folders stay unresolved, the XML Lua is read")
end)

test("feat/bar-final: a flavored TOC is read by the late pass only, for an addon with no plain TOC", function()
    local U = dofile("tests/fake_uisource.lua")
    local dir = tmpTree({ ["Blizzard_A/Blizzard_A_Vanilla.toc"] = "A.lua", ["Blizzard_B/Blizzard_B.toc"] = "B.lua", ["Blizzard_B/Blizzard_B_Vanilla.toc"] = "Other.lua",
        ["Blizzard_C/Blizzard_C_Classic.toc"] = "C.lua" })
    T.eq(U.readToc(dir, "Blizzard_A", "era", false), nil)
    T.eq(U.readToc(dir, "Blizzard_A", "era", true), "A.lua")
    T.eq(U.readToc(dir, "Blizzard_B", "era", false), "B.lua", "the plain TOC wins")
    T.eq(U.readToc(dir, "Blizzard_C", "era", true), "C.lua", "a family TOC is read too")
    T.eq(U.readToc(dir, "Blizzard_C", "forever", true), nil, "another client has no such suffix")
end)

test("feat/bar-final: the sandbox gives the files of one addon one private table", function()
    local U = dofile("tests/fake_uisource.lua")
    local dir = tmpTree({ ["Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "One.lua\nTwo.lua\n", ["Blizzard_SharedXMLBase/One.lua"] = "local _, ns = ...; ns.style = { atlas = 'x' }",
        ["Blizzard_SharedXMLBase/Two.lua"] = "local _, ns = ...; SeenAtlas = ns.style and ns.style.atlas" })
    local restore = H.snapshot()
    T.finally(restore)
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true })
    U.loadfile = loadfile
    local E = U.sandbox(U.index(dir, "era"), st)
    T.eq(rawget(E, "SeenAtlas"), "x")
end)

local function final(fn, toc, spec) return withState(9, fn, toc, spec) end

test("feat/bar-final: StopSound keeps the handle, a portrait is the unit's texture and a texture file clears it", function()
    T.eq(final(function(ctx, st)
        local tex = CreateFrame("Frame"):CreateTexture()
        SetPortraitTexture(tex, "player")
        local shown = st.character.state().portraits
        local a = shown[tex] ~= nil
        SetPortraitTexture(tex, "target") -- no target: no portrait
        local b = shown[tex] ~= nil
        SetPortraitTexture(tex, "player")
        SetPortraitToTexture(tex, 136116)
        StopSound(7, 250)
        return J(a, b, shown[tex], tex:GetTexture(), st.character.state().sounds.stopped[7])
    end), "returned [true|false|nil|136116|250]")
end)

test("feat/bar-final: the specialization role comes from the class, the tab's own role wins, and a group answers the active spec", function()
    local f = function(ctx)
        local fresh = J(GetSpecializationRole(1), GetSpecializationRole(3), GetNumSpecializations())
        ctx.character({ talents = { tabs = { { name = "Arms", talents = { { name = "a", rank = 0, maxRank = 3 } } },
            { name = "Fury", talents = { { name = "b", rank = 0, maxRank = 3 } } },
            { name = "Protection", role = "TANK", talents = { { name = "c", rank = 5, maxRank = 5 } } } } } })
        return J(fresh, GetSpecializationRole(), GetTalentGroupRole(1), GetTalentGroupRole(2), GetNumSpecializations())
    end
    T.eq(final(f, ERA), "returned [DAMAGER|TANK|3|TANK|TANK|nil|3]")
    T.eq(final(function() return GetNumSpecializations() end, FOREVER), "returned [3]")
end)

test("feat/bar-final: a talent is found by its id and preview points stop at the rank limit", function()
    T.eq(final(function(ctx, st)
        ctx.character({ talents = { tabs = { { name = "Arms", talents = { { name = "Deflection", id = 77, rank = 1, maxRank = 3, tier = 1, column = 2 } } } } } })
        local id, name, _, selected = GetTalentInfoByID(77)
        AddPreviewTalentPoints(1, 1, 5)
        local up = st.character.state().talentPreview["1:1"]
        AddPreviewTalentPoints(1, 1, -9)
        return J(id, name, selected, up, st.character.state().talentPreview["1:1"], GetTalentInfoByID(78))
    end, ERA), "returned [77|Deflection|true|2|0]", "preview points stop at the rank limit and at zero")
end)

test("feat/bar-final: heal prediction splits the heals and absorbs from the unit's state", function()
    T.eq(final(function(ctx)
        ctx.character({ target = { name = "Ally", level = 60, incomingHeal = 40 } })
        local mine, others = UnitGetDetailedHealPrediction("target", "player")
        local noHealer, others2 = UnitGetDetailedHealPrediction("target")
        return J(mine, others, noHealer, others2, UnitBattlePetLevel("target"))
    end, ERA), "returned [40|0|0|40|0]")
end)

test("feat/bar-final: a unit's selection type follows its reaction, a missing unit is the player's own", function()
    T.eq(final(function(ctx)
        local none = J(UnitSelectionType("target"), UnitSelectionType("target", true), UnitSelectionType("player"))
        ctx.character({ target = { name = "Defias Thug", level = 12, hostile = true } })
        local r, g, b = UnitSelectionColor("player")
        return J(none, UnitSelectionType("target"), r, g, b, UnitInBattleground("player"))
    end, FOREVER), "returned [4|5|4|0|0|0|1|nil]")
end)

test("feat/bar-final: a data request answers with its load event, true for an item (through the item queue) and a spell the client has data for", function()
    T.eq(final(function(ctx)
        local got = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("ITEM_DATA_LOAD_RESULT"); f:RegisterEvent("SPELL_DATA_LOAD_RESULT")
        f:SetScript("OnEvent", function(_, e, id, okay) got[#got + 1] = e .. ":" .. id .. ":" .. tostring(okay) end)
        C_Item.RequestLoadItemData(12640)
        C_Spell.RequestLoadSpellData(1459)
        local before = #got
        ctx.advance(1)
        return J(before, table.concat(got, ","))
    end, FOREVER), "returned [0|ITEM_DATA_LOAD_RESULT:12640:true,SPELL_DATA_LOAD_RESULT:1459:true]")
end)

test("feat/bar-final: a trainer service is bought once, for its cost, and the filters are kept", function()
    T.eq(final(function(ctx, st)
        ctx.character({ money = 500 })
        st.character.state().trainer = { services = { { name = "Heroic Strike", rank = 2, category = "available", cost = 300 }, { name = "Rend", category = "unavailable", cost = 10 } } }
        BuyTrainerService(2); local a = GetMoney()
        BuyTrainerService(1); local b = GetMoney()
        BuyTrainerService(1)
        SetTrainerServiceTypeFilter("used", 0)
        return J(a, b, GetMoney(), st.character.state().trainer.services[1].category, GetTrainerServiceTypeFilter("used"), GetTrainerServiceTypeFilter("available"))
    end, ERA), "returned [500|200|200|used|0|1]")
end)

test("feat/bar-final: the Encounter Journal answers from its tiers, instances and encounters, and nothing when empty", function()
    T.eq(final(function(ctx, st)
        local empty = J(EJ_GetNumTiers(), EJ_GetInstanceByIndex(1, false))
        st.character.state().journal = { tier = 1, tiers = { { name = "Classic", instances = { { id = 63, name = "Deadmines", isRaid = false, mapID = 36, link = "L",
            encounters = { { id = 89, name = "Edwin", description = "D", creatures = { { id = 1, name = "Edwin VanCleef", displayInfo = 11 } } } } },
            { id = 741, name = "Molten Core", isRaid = true } } } }, sections = { [5] = { title = "Phase" } } }
        local id, name = EJ_GetInstanceByIndex(1, false)
        local rid, rname = EJ_GetInstanceByIndex(1, true)
        local ename, _, eid = EJ_GetEncounterInfoByIndex(1, 63)
        return J(empty, EJ_GetNumTiers(), EJ_GetTierInfo(1), id, name, rid, rname, EJ_GetInstanceInfo(63), ename, eid, EJ_GetEncounterInfo(89), EJ_GetCreatureInfo(1, 89), C_EncounterJournal.GetSectionInfo(5).title)
    end, ERA), "returned [0|1|Classic|63|Deadmines|741|Molten Core|Deadmines|Edwin|89|Edwin|1|Phase]")
end)

test("feat/bar-final: a flyout lists its spells and is known when one is", function()
    T.eq(final(function(ctx, st)
        st.character.state().flyouts = { [9] = { name = "Poisons", description = "d", slots = { 8679, 2823 } } }
        local before = J(GetFlyoutInfo(9))
        ctx.character({ known = { 8679 } })
        local _, _, n, known = GetFlyoutInfo(9)
        local spell, override, slotKnown = GetFlyoutSlotInfo(9, 1)
        return J(before, n, known, spell, override, slotKnown, GetFlyoutSlotInfo(9, 3), GetFlyoutInfo(1))
    end, ERA), "returned [Poisons|d|2|false|2|true|8679|8679|true|nil|nil|nil|0|false]")
end)

test("feat/bar-final: the item family, quest info and link come from the item data and the bags", function()
    withRealData()
    T.eq(final(function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 11836, count = 1 }, [2] = { id = 10006, count = 1 } } } }, equipment = { [1] = { id = 10037, quality = 1 } } })
        local q, plain = C_Container.GetContainerItemQuestInfo(0, 1), C_Container.GetContainerItemQuestInfo(0, 2)
        return J(C_Item.GetItemFamily(3043), C_Item.GetItemFamily(19285), C_Item.GetItemFamily(10006), C_Item.GetItemFamily(424242), q.isQuestItem, plain.isQuestItem,
            C_Container.GetContainerItemQuestInfo(0, 5).isQuestItem, C_Item.GetItemLink({ bagID = 0, slotIndex = 1 }) == C_Container.GetContainerItemLink(0, 1),
            C_Item.GetItemLink({ equipmentSlotIndex = 1 }) == GetInventoryItemLink("player", 1), C_Item.GetItemLink({}))
    end, ERA), "returned [1|2|0|nil|true|false|false|true|true]")
    T.eq(withState(8, function() return (C_Item.GetItemFamily(3043)) end, ERA), "returned [nil]", "level 8 answers nothing")
    T.eq(final(function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 12640 } } } }, equipment = { [1] = { id = 12640, quality = 4 } } })
        local bagGUID, worn = C_Item.GetItemGUID({ bagID = 0, slotIndex = 1 }), C_Item.GetItemGUID({ equipmentSlotIndex = 1 })
        return J(bagGUID ~= worn, C_Item.GetItemIDByGUID(bagGUID), C_Item.GetItemLinkByGUID(bagGUID) == C_Container.GetContainerItemLink(0, 1), C_Item.GetItemIDByGUID(worn),
            C_Item.GetItemGUID({ bagID = 0, slotIndex = 9 }), C_Item.GetItemIDByGUID("Item-9"))
    end, FOREVER), "returned [true|12640|true|12640|nil]", "an item is found by the guid of its place; an empty slot has none")
end)

test("feat/bar-final: a boolean picks a color value, the combat log call is the combat log's, CVar info is the CVar's", function()
    T.eq(final(function()
        SetCVar("autoLootDefault", "1")
        local value, default = C_CVar.GetCVarInfo("autoLootDefault")
        return J(C_CurveUtil.EvaluateColorValueFromBoolean(true, 0.25, 0.75), C_CurveUtil.EvaluateColorValueFromBoolean(false, 0.25, 0.75),
            value, default, C_CVar.GetCVarInfo("noSuchCVar"))
    end, FOREVER), "returned [0.25|0.75|1|0|nil]")
    T.eq(final(function() return select("#", C_CombatLog.GetCurrentEventInfo()), select("#", CombatLogGetCurrentEventInfo()) end, ERA), "returned [0, 0]")
end)

test("feat/bar-final: AbbreviateLargeNumbers follows the breakpoint data and falls back to AbbreviateNumbers", function()
    T.eq(final(function()
        local data = { { breakpoint = 1000000, abbreviation = "M", significandDivisor = 100000, fractionDivisor = 10 }, { breakpoint = 1000, abbreviation = "K", significandDivisor = 100, fractionDivisor = 10 } }
        return J(AbbreviateLargeNumbers(1234567, { breakpointData = data }), AbbreviateLargeNumbers(15500, { breakpointData = data }), AbbreviateLargeNumbers(999, { breakpointData = data }),
            AbbreviateLargeNumbers(15500) == AbbreviateNumbers(15500), AbbreviateLargeNumbers("x"))
    end, FOREVER), "returned [1.2M|15.5K|999|true|nil]")
end)

test("feat/bar-final: spell overrides, spellbook membership and the spellbook item type come from the character", function()
    T.eq(final(function(ctx, st)
        ctx.character({ known = { 8679 } })
        st.character.state().spellOverrides = { [8679] = 999 }
        return J(C_Spell.GetOverrideSpell(8679), C_Spell.GetOverrideSpell(1459), C_SpellBook.IsSpellKnownOrInSpellBook(8679), C_SpellBook.IsSpellKnownOrInSpellBook(1459),
            C_SpellBook.IsSpellKnownOrInSpellBook("x"), C_SpellBook.GetSpellBookItemType(99, 0))
    end, FOREVER), "returned [999|1459|true|false|false|nil]")
end)

test("feat/bar-final: tracking, the user waypoint, nameplate insets, a cinematic, a taxi and a shared quest keep their state", function()
    T.eq(final(function(ctx, st)
        C_ContentTracking.StartTracking(2, 11); C_ContentTracking.StartTracking(2, 5)
        local ids = J(unpack(C_ContentTracking.GetTrackedIDs(2)))
        C_ContentTracking.StopTracking(2, 5)
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        C_NamePlateManager.SetNamePlateHitTestInsets(1, 2, 3, 4, 5)
        local s = st.character.state()
        s.cinematic = { playing = true }; StopCinematic()
        s.sharedQuest = { id = 4001, title = "Shared Errand" }
        ConfirmAcceptQuest()
        return J(ids, C_ContentTracking.IsTracking(2, 5), C_ContentTracking.IsTracking(2, 11), C_SuperTrack.IsSuperTrackingUserWaypoint(),
            C_NamePlateManager.GetNamePlateHitTestInsets(1), s.cinematic.playing, s.sharedQuest, s.quests[1].title)
    end, FOREVER), "returned [5|11|false|true|true|2|false|nil|Shared Errand]")
end)

test("feat/bar-final: a guild faction, a score row and an unguilded character", function()
    T.eq(final(function(ctx)
        local none = J(C_Reputation.GetGuildFactionData(), C_PvP.GetScoreInfo(1), UnitInBattleground("player"))
        ctx.character({ guild = { name = "Order" }, reputation = { factions = { { name = "Order", factionID = 1168, standingID = 5, min = 0, max = 100, value = 40 } } },
            pvp = { scores = { { name = UnitName("player"), killingBlows = 3 } } } })
        local g = C_Reputation.GetGuildFactionData()
        return J(none, g.factionID, g.currentStanding, C_PvP.GetScoreInfo(1).killingBlows, C_PvP.GetScoreInfo(2), UnitInBattleground("player"))
    end, FOREVER), "returned [nil|nil|nil|1168|40|3|nil|1]")
end)

test("feat/bar-final: issecure is true in Blizzard's own code only, StaticPopup walks the shown dialogs, a font family takes its first member", function()
    T.eq(final(function()
        local shown = {}
        for i = 1, 2 do local p = CreateFrame("Frame", "StaticPopup" .. i); if i == 2 then p:Hide() else p:Show() end end
        StaticPopup_ForEachShownDialog(function(d) shown[#shown + 1] = d:GetName() end)
        local fam = CreateFontFamily("FinalFamily", { { alphabet = "roman", file = "Fonts\\FRIZQT__.TTF", height = 13, flags = "" } })
        local file, size = fam:GetFont()
        local fromBlizzard = loadstring("local secure = issecure(); return secure", "@Interface/AddOns/Blizzard_Fake/Fake.lua")
        setfenv(fromBlizzard, { issecure = issecure })
        return J(issecure(), fromBlizzard(), table.concat(shown, ","), size, #fam.members)
    end, ERA), "returned [false|true|StaticPopup1|13|1]", "the caller's own file decides: Blizzard's is secure, the test's is not")
end)

test("feat/bar-final: a duration comes from the action, totem or aura state, a color from the dispel type", function()
    T.eq(final(function(ctx)
        ctx.character({ player = { totems = { [1] = { name = "Stoneclaw", start = 100, duration = 15, icon = 1 } } },
            auras = { player = { { name = "Weakened Soul", spellId = 6788, harmful = true, dispelName = "Curse", duration = 30, expires = 130 } } } })
        local totem, none = GetTotemDuration(1), GetTotemDuration(2)
        local aura = C_UnitAuras.GetAuraDataByIndex("player", 1, "HARMFUL")
        local d = C_UnitAuras.GetAuraDuration("player", aura.auraInstanceID)
        return J(totem:GetTotalDuration(), none, d:GetTotalDuration(), C_UnitAuras.GetAuraDuration("player", 424242), C_ActionBar.GetActionCooldownDuration(1))
    end, FOREVER), "returned [15|nil|30|nil|nil]")
end)

test("feat/bar-final: the inspect specialization, the equipped artifact and a private aura sound", function()
    T.eq(final(function(ctx)
        local id = C_UnitAuras.AddPrivateAuraAppliedSound({ unitToken = "player", spellID = 1, soundFileID = 5 })
        local before = C_SpecializationInfo.GetInspectSpecialization("player")
        ctx.character({ equipment = { [16] = { id = 19019, quality = 6, artifactDisabled = true } } })
        local a = J(HasArtifactEquipped(), C_ArtifactUI.IsEquippedArtifactDisabled())
        C_UnitAuras.RemovePrivateAuraAppliedSound(id)
        return J(id, before, a, C_SpecializationInfo.GetInspectSpecialization("target"))
    end, FOREVER), "returned [1|0|true|true|0]")
end)

test("feat/bar-final: the coverage report counts these calls modeled, a mock still wins, and level 8 has none of them", function()
    local restore = H.snapshot()
    T.finally(restore)
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
        clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
    for _, name in ipairs({ "StopSound", "EJ_GetNumTiers", "UnitSelectionType", "C_Spell.GetOverrideSpell", "C_Item.GetItemFamily" }) do
        T.eq(st.installedFrom[name], "fake_final.lua", name)
    end
    restore() -- the level 9 client above installed its globals: the level 8 run starts from the client's own
    T.eq(withState(8, function() return (C_Item.GetItemFamily(3043)) end, ERA), "returned [nil]", "level 8 answers nothing")
end)


test("feat/bar-final: a rarity color is the step at or under the score from the season's steps, nothing for an idle character or a low score", function()
    local f = function(ctx, st)
        local none = J((C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(500)))
        st.character.state().challenge = { scoreColors = { { 0, 0.5, 0.5, 0.5 }, { 1000, 0, 1, 0 }, { 2000, 0, 0.5, 1 } } }
        local c, d, e = C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(1500), C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(2500), C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(-1)
        return J(none, c.g, d.b, e)
    end
    T.eq(final(f, ERA), "returned [nil|1|1|nil]")
    T.eq(final(f, FOREVER), "returned [nil|1|1|nil]")
end)

test("feat/bar-final: a watched unit frame is registered until it is unregistered", function()
    T.eq(final(function()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        RegisterUnitWatch(a); RegisterUnitWatch(b, true)
        local both = J(UnitWatchRegistered(a), UnitWatchRegistered(b), UnitWatchRegistered(CreateFrame("Frame")))
        UnregisterUnitWatch(a)
        return J(both, UnitWatchRegistered(a), UnitWatchRegistered(b), UnitWatchRegistered(nil))
    end, FOREVER), "returned [true|true|false|false|true|false]")
end)

test("feat/bar-final: a template the census names is read from the XML of the source, with its type, parent template and key values", function()
    local U = dofile("tests/fake_uisource.lua")
    U.loadfile = loadfile
    local dir = tmpTree({ ["Blizzard_AuraContainer/Blizzard_AuraContainer.toc"] = "Thing.xml\n",
        ["Blizzard_AuraContainer/Thing.xml"] = '<Ui><AuraContainer name="CustomThingTemplate" inherits="BaseTemplate" virtual="true"><KeyValues><KeyValue key="a" value="1" type="number"/></KeyValues></AuraContainer>'
            .. '<Frame name="Other" virtual="true"/><Frame name="NotWanted" virtual="true"/></Ui>' })
    local got = U.sourceTemplates(dir, "forever", { CustomThingTemplate = true, Other = true, Missing = true })
    T.eq(got.CustomThingTemplate.type, "AuraContainer")
    T.eq(got.CustomThingTemplate.inherits, "BaseTemplate")
    T.same(got.CustomThingTemplate.keyValues, { { "a", "1", "number" } })
    T.eq(got.Other.type, "Frame")
    T.eq(got.NotWanted, nil, "a name the census does not list is left")
    T.eq(got.Missing, nil)
end)

-- === feat/bar-forever-last: a measured value replaces a typed or chosen default, and the macro icons, console commands, trait export, scrapping, account bind and criteria are modeled ===
local MV18 = "tests/fixtures/measured-values-v18.json"

test("feat/bar-forever-last: a measured value replaces a chosen constant or a chosen nothing of a state family, also an answer of no values; level 8 keeps its answer", function()
    withMeasured(MV18)
    local function f(ctx, st)
        return J(C_Item.IsCosmeticItem(6948), (C_QuestLog.GetQuestTagInfo(1) or {}).tagName, select("#", GetUnitPowerBarInfoByID(1)),
            st.installedFrom["C_Item.IsCosmeticItem"], st.installedFrom["C_QuestLog.GetQuestTagInfo"], st.installedFrom["GetUnitPowerBarInfoByID"])
    end
    T.eq(withState(9, f, FOREVER), "returned [true|Fixture Tag|0|measured-values|measured-values|measured-values]")
    T.eq(withState(8, function() return J(C_Item.IsCosmeticItem(6948), (C_QuestLog.GetQuestTagInfo(1))) end, FOREVER), "returned [nil|nil]")
end)

test("feat/bar-forever-last: a state model keeps its answer when a recording names it", function()
    withMeasured(MV18)
    T.eq(withState(9, function(_, st) return J(st.installedFrom.UnitArmor) end, FOREVER), "returned [character-state]")
end)

test("feat/bar-forever-last: the macro icon pickers fill the table with the harvested icons, once each, ascending", function()
    local function f()
        local spells, items = GetMacroIcons({}), GetMacroItemIcons({})
        local sorted = true
        for i = 2, #spells do if spells[i] <= spells[i - 1] then sorted = false end end
        for i = 2, #items do if items[i] <= items[i - 1] then sorted = false end end
        local t = { 1 }
        GetMacroIcons(t)
        return J(#spells > 1000, #items > 1000, sorted, type(spells[1]), t[1], t[2] == spells[1], GetMacroIcons(nil))
    end
    T.eq(final(f, FOREVER), "returned [true|true|true|number|1|true|nil]")
    T.eq(withState(8, function() return J(GetMacroIcons({})) end, FOREVER), "returned []")
end)

test("feat/bar-forever-last: the console commands are the CVars, sorted, and a new CVar joins them", function()
    T.eq(final(function()
        local before = ConsoleGetAllCommands()
        C_CVar.SetCVar("zzFixtureCVar", "1")
        local after = ConsoleGetAllCommands()
        local sorted = true
        for i = 2, #after do if after[i].command:lower() < after[i - 1].command:lower() then sorted = false end end
        local last = after[#after]
        return J(#before > 100, #after - #before, sorted, last.command, last.commandType, type(last.help), type(last.category))
    end, FOREVER), "returned [true|1|true|zzfixturecvar|0|string|number]")
end)

test("feat/bar-forever-last: the trait export string is empty for no config and the layout of Blizzard's export for a config", function()
    T.eq(final(function(ctx, st)
        local none = C_Traits.GenerateImportString(1)
        st.character.state().traits = { configs = { [7] = { specID = 0, treeIDs = { 5 } }, [8] = { specID = 0, treeIDs = { 5 } } }, trees = { [5] = { nodes = { 11 } } },
            nodes = { [11] = { ranksPurchased = 1, maxRanks = 1 } } }
        local full = C_Traits.GenerateImportString(7)
        st.character.state().traits.nodes[11] = { ranksPurchased = 2, maxRanks = 3 }
        local partial = C_Traits.GenerateImportString(8)
        st.character.state().traits.nodes[11] = {}
        return J(none == "", full, partial, C_Traits.GenerateImportString(7))
    end, FOREVER), "returned [true|C" .. ("A"):rep(24) .. "M|C" .. ("A"):rep(24) .. "cB|C" .. ("A"):rep(24) .. "A]")
end)

test("feat/bar-forever-last: scrapping and account bind answer for a bag item by the state and the item record, never for a worn or empty place", function()
    T.eq(final(function(ctx, st)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 1 } } } } })
        local bag, empty, worn = ItemLocation:CreateFromBagAndSlot(0, 1), ItemLocation:CreateFromBagAndSlot(0, 2), ItemLocation:CreateFromEquipmentSlot(1)
        local idle = J(C_Item.CanScrapItem(bag), C_Item.IsBoundToAccountUntilEquip(bag))
        st.character.state().scrapping = { items = { [2589] = true } }
        local scrap = J(C_Item.CanScrapItem(bag), C_Item.CanScrapItem(empty), C_Item.CanScrapItem(worn), C_Item.CanScrapItem(nil))
        local real = C_Item.GetItemInfo
        C_Item.GetItemInfo = function() return "n", "l", 1, 1, 1, "t", "s", 1, "", 1, 1, 0, 0, 8 end
        local bound = J(C_Item.IsBoundToAccountUntilEquip(bag), C_Item.IsBoundToAccountUntilEquip(empty), C_Item.IsBoundToAccountUntilEquip(worn))
        C_Item.GetItemInfo = real
        return J(idle, scrap, bound)
    end, FOREVER), "returned [false|false|true|false|false|false|true|false|false]")
end)

test("feat/bar-forever-last: a criterion is read from the achievement state, nil for an unknown achievement or index", function()
    T.eq(final(function(ctx, st)
        local none = J(GetAchievementCriteriaInfo(6, 1)) .. "~"
        st.character.state().achievements = { [6] = { criteria = { { criteriaString = "Kill 5", criteriaType = 0, completed = true, quantity = 5, reqQuantity = 5, criteriaID = 99 } } } }
        return J(none, J(GetAchievementCriteriaInfo(6, 1)), J(GetAchievementCriteriaInfo(6, 2)), J(GetAchievementCriteriaInfo(7, 1)))
    end, FOREVER), "returned [nil~|Kill 5|0|true|5|5||0|0|5|99|true|nil|nil]")
end)
-- === end of feat/bar-forever-last ===
-- fix/final-regress: real-addon re-test regressions
test("fix/final-regress: Button:SetNormalAtlas makes the normal texture, with its atlas (Baganator CurrencyPanel)", function()
local function f()
local b = CreateFrame("Button")
local before = b:GetNormalTexture()
b:SetNormalAtlas("warbands-icon")
local t = b:GetNormalTexture()
return before, t and t:GetObjectType(), t and t:GetAtlas()
end
T.eq(ok(9, f, nil, REC), "returned [nil, Texture, warbands-icon]")
end)

test("fix/final-regress: an XML frame has its Size and Anchors at level 9, as the game sets them before OnLoad (Decursive GetRect)", function()
local function f()
local r = { L9Box:GetRect() }
local kid = L9Box.Kid
return table.concat(r, ","), L9Box:GetNumPoints(), kid:GetWidth(), kid:GetHeight(), kid:GetLeft(), kid:GetTop()
end
local TOC = FX .. "L9Layout/L9Layout_Vanilla.toc"
T.eq(ok(9, f, TOC), "returned [200,250,20,30, 1, 5, 6, 201, 248]")
T.eq(ok(8, f, TOC), "returned [0,0,0,0, 0, 0, 0, 0, 0]")
end)

test("fix/final-regress: a frame anchored twice to a chain of frames finds its rectangle at once (Spoken fade strips)", function()
local function f()
local top = CreateFrame("Frame", nil, UIParent)
top:SetSize(100, 10); top:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
local prev = top
for i = 1, 22 do
local s = CreateFrame("Frame", nil, UIParent)
s:SetHeight(2)
s:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, 0)
s:SetPoint("TOPRIGHT", prev, "BOTTOMRIGHT", 0, 0)
prev = s
end
return prev:GetLeft(), prev:GetRight()
end
local t0 = os.clock()
T.eq(ok(9, f), "returned [0, 100]")
T.ok(os.clock() - t0 < 3, "two anchors to the same frame are read once, not once for each path (22 levels)")
end)

test("fix/final-regress: the fake client's own calls do not use the script budget when it is level 9", function()
-- H.keyedMixin is the harness's own function; 5000 calls would cost 100000 units of a 70000 budget if counted
local function work() for _ = 1, 5000 do H.keyedMixin("x", {}) end end
local was = H.budgetFakeFree
T.finally(function() H.budgetFakeFree = was end)
H.budgetFakeFree = false
T.ok(not H.budgeted(70000, work), "counted: trips")
H.budgetFakeFree = true
T.ok(H.budgeted(70000, work), "not counted: runs")
-- the addon's own work still counts
T.ok(not H.budgeted(70000, function() local t = {} for _ = 1, 20000 do t[#t + 1] = type(t) end end), "addon work trips")
end)

test("fix/final-regress: a Spell object answers GetSpellSubtext, GetSpellTexture and GetSpellDescription (WhatsTraining)", function()
local function f()
local s = Spell:CreateFromSpellID(1)
return type(s.GetSpellSubtext), type(s.GetSpellTexture), type(s.GetSpellDescription), pcall(s.GetSpellSubtext, s)
end
T.eq(ok(9, f, FOREVER):sub(1, 33), "returned [function, function, fun")
end)

test("fix/final-regress: GetMerchantNumItems answers 0 with no vendor open (Ellesmere merchant skin)", function()
T.eq(ok(9, function() return GetMerchantNumItems() end), "returned [0]")
T.eq(ok(9, function() return GetMerchantNumItems() end, FOREVER), "returned [0]")
end)

test("fix/final-regress: a nested census child takes the scroll mixins of its node, gets an empty view; a page mixin and a top-level node do not", function()
local function f()
ScrollBoxSelectorMixin = { GetStride = function() return 10 end }
PortraitMixin = { SetTitle = function() end }
ScrollBoxListMixin = { ForEachFrame = function(self, fn) return self:GetView():ForEachFrame(fn) end,
GetView = function(self) return rawget(self, "theView") end, SetView = function(self, v) rawset(self, "theView", v) end }
CreateScrollBoxListLinearView = function() return { ForEachFrame = function() end } end
local fr = CreateFrame("Frame", nil, UIParent)
H.applyFields9(H.activeFrames or { l9 = true }, fr, { m = { "ScrollBoxSelectorMixin" }, c = {
Sel = { t = "Frame", m = { "ScrollBoxSelectorMixin", "PortraitMixin" } },
ScrollBox = { t = "Frame", m = { "ScrollBoxListMixin" } } } })
return rawget(fr, "GetStride"), fr.Sel:GetStride(), rawget(fr.Sel, "SetTitle"), fr.ScrollBox:ForEachFrame(function() end), type(fr.ScrollBox:GetView())
end
T.eq(ok(9, f, nil, REC), "returned [nil, 10, nil, nil, table]")
end)

test("fix/final-regress: an intrinsic frame type of the source makes the frames its XML lists (ScrollingMessageFrame's FontStringContainer)", function()
uisClient("era", UIS)
local f = CreateFrame("FixtureBoxFrame", nil, UIParent)
local holder = rawget(f, "Holder")
T.ok(holder ~= nil, "the keyed child exists")
T.eq(holder:GetParent() == f, true)
end)

test("fix/final-regress: frame-fields names QuestFrameGreetingPanel and its titleButtonPool; scroll widgets carry m", function()
local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
local text = fh:read("*a"); fh:close()
T.ok(text:find('"QuestFrameGreetingPanel":', 1, true), "nested named frame present")
T.ok(text:find('"titleButtonPool":["CreateFramePool"]', 1, true), "its OnLoad field")
T.ok(text:find('"m":["ScrollBoxSelectorMixin"]', 1, true) or text:find('"ScrollBoxSelectorMixin"', 1, true), "mixin names kept")
end)

test("review: ctx.state and ctx.character replay in the order written, and a group starts with no state of the one before", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ gossip = { options = { { name = "A", gossipOptionID = 1 } } } })
        ctx.character({ gossip = { options = { { name = "B", gossipOptionID = 2 } } } })
        local before = C_GossipInfo.GetOptions()[1].name
        ctx.reload()
        return J(before, C_GossipInfo.GetOptions()[1].name)
    end, FOREVER), "returned [B|B]")
    local r = Runner.run({ toc = ERA, level = 9, groups = { { steps = { { hook = "set" } } }, { steps = { { hook = "read" } } } } },
        { hooks = { set = function(ctx) ctx.character({ money = 123 }) end, read = function() return GetMoney() end } })
    T.eq(r.steps[#r.steps].detail, "returned [0]")
end)

test("review: ctx.state with gameRules = false clears to an empty table, and the game rule reads false", function()
    T.eq(ok(9, function(ctx)
        ctx.state({ gameRules = { [1] = true } })
        ctx.state({ gameRules = false })
        return J(C_GameRules.IsGameRuleActive(1), C_SpecializationInfo and 1 or 1)
    end, FOREVER), "returned [false|1]")
end)

test("review: a measured template answers only its own id; another id keeps the answer it had", function()
    withMeasured(MV18)
    local function f(ctx, st)
        return J(C_Item.IsCosmeticItem(6948), C_Item.IsCosmeticItem(99999), (C_QuestLog.GetQuestTagInfo(2) or {}).tagName)
    end
    T.eq(withState(9, f, FOREVER), "returned [true|false|nil]")
end)

test("review: a redacted measured string is never the answer for another argument", function()
    withMeasured("tests/fixtures/measured-values-review.json")
    T.eq(withState(9, function() return J(GetBindingName("player"), GetBindingName("TOGGLEBACKPACK") == "xxxxxx") end, ERA), "returned [xxxxxx|false]")
end)

test("review: a recorded nil or count never clears or cuts a value the item model gave", function()
    local d = ok(9, function() return J(select(2, pcall(function() local _, _, q = C_Item.GetItemInfo(12640); return q end)), select("#", C_Item.GetItemInfo(12640)) >= 14) end,
        ERA, { recordings = "tests/fixtures/Level9RecNil" })
    T.eq(d, "returned [4|true]")
end)

test("review: a frame with a function, a table or a region as parent does not raise, and SetParent moves the level and strata it follows", function()
    local function f()
        local tex = CreateFrame("Frame"):CreateTexture()
        local a = CreateFrame("Frame", nil, function() end)
        local b = CreateFrame("Frame", nil, {})
        local c = CreateFrame("Frame", nil, tex)
        local okAll = select(1, pcall(function() return a:GetFrameStrata(), b:GetFrameLevel(), c:GetFrameStrata(), c:GetFrameLevel() end))
        local dialog = CreateFrame("Frame")
        dialog:SetFrameStrata("DIALOG"); dialog:SetFrameLevel(7)
        local moved = CreateFrame("Frame")
        moved:SetParent(dialog)
        return tostring(okAll), moved:GetFrameStrata(), moved:GetFrameLevel()
    end
    T.eq(ok(9, f, nil, REC), "returned [true, DIALOG, 8]")
end)

test("review: a tooltip made with a template keeps the level 9 tooltip model for the methods the template lists", function()
    local function f()
        C_Spell.GetSpellName = function() return "Fireball" end
        local tip = CreateFrame("GameTooltip", "CTReviewTip", UIParent, "GameTooltipTemplate")
        tip:SetOwner(UIParent, "ANCHOR_NONE")
        tip:SetSpellByID(133)
        return tip:NumLines() > 0, select(2, tip:GetSpell()) == 133
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true]")
end)

-- fix/retest-last
test("retest-last: SELECTED_CHAT_FRAME is the chat frame print writes to, so AddMessage works on it", function()
    local function f()
        SELECTED_CHAT_FRAME:AddMessage("hello")
        return tostring(SELECTED_CHAT_FRAME == DEFAULT_CHAT_FRAME), type(SELECTED_CHAT_FRAME.AddMessage)
    end
    T.eq(ok(9, f, FOREVER), "returned [true, function]")
end)

test("retest-last: a button of the census has its Normal and Pushed textures, as its XML gives it; an addon's own button has none", function()
    withRealData()
    local function f()
        local b = CharacterFrame.RightPaneToggleButton
        local plain = CreateFrame("Button", nil, UIParent)
        return type(b:GetNormalTexture()), type(b:GetPushedTexture()), tostring(plain:GetNormalTexture())
    end
    T.eq(ok(9, f, FOREVER), "returned [table, table, nil]")
end)

test("retest-last: a button made from a template has the texture parts the template's XML names", function()
    withRealData()
    local function f()
        local c = CreateFrame("CheckButton", nil, UIParent, "UICheckButtonTemplate")
        local plain = CreateFrame("CheckButton", nil, UIParent)
        return type(c:GetCheckedTexture()), type(c:GetNormalTexture()), tostring(plain:GetCheckedTexture())
    end
    T.eq(ok(9, f, FOREVER), "returned [table, table, nil]")
end)

test("retest-last: the XML reader keeps a button part under its own tag without a parentKey only when asked", function()
    local X = dofile("tests/fake_xml.lua")
    local xml = [[<Ui><CheckButton name="B" virtual="true"><NormalTexture file="x"/><CheckedTexture parentKey="Tick" file="y"/></CheckButton></Ui>]]
    local off = X.items(X.parse(xml), nil, true)[1].def.children
    T.eq(#off, 1); T.eq(off[1].parentKey, "Tick")
    local on = X.items(X.parse(xml), nil, true, true)[1].def.children
    T.eq(#on, 2); T.eq(on[1].part, "Normal"); T.eq(on[1].parentKey, nil)
end)

test("retest-last: an object the addon dropped is finalized while the run's globals are still readable", function()
    local seen
    local function f()
        local p = newproxy(true)
        getmetatable(p).__gc = function() seen = type(InCombatLockdown) end
        return "made"
    end
    ok(9, f, FOREVER)
    collectgarbage(); collectgarbage()
    T.eq(seen, "function")
end)

-- perf/surface-cache: the fake client's own proxies (tests/fake_secure.lua's restricted tables) are not the addon's finalizers, so a run whose
-- addon makes none ends with no forced full collection; an addon's newproxy(true) still gets one (the test above).
test("perf/surface-cache: a level 9 run whose addon makes no finalizer forces no full collection", function()
    local collects, real = 0, collectgarbage
    H.stub(_G, "collectgarbage", function(what, ...) if what == nil or what == "collect" then collects = collects + 1 end return real(what, ...) end)
    ok(9, function() return "plain" end, FOREVER)
    T.eq(collects, 0, "no collect for the fake client's proxies")
    ok(9, function() local p = newproxy(true); getmetatable(p).__gc = function() end; return "made" end, FOREVER)
    T.ok(collects > 0, "the addon's own finalizer still gets one")
end)

-- perf/surface-cache: the recordings over 5 MB (tools/recordings/<client>-items.json, -spellflags.json) are decoded on the first call that needs
-- them, so a run with no item call opens no items file.
test("perf/surface-cache: a level 9 run with no item call opens no items file, and an item call reads it", function()
    withRealData()
    local shared = package.loaded["checkthat.harvestCache"] -- this file's harness keeps its cache here
    H.stub(package.loaded, "checkthat.harvestCache", {}) -- a run's harness starts with an empty one
    local opened, realOpen = {}, io.open
    H.stub(io, "open", function(p, ...)
        if type(p) == "string" and p:find("%-items%.json$") then opened[#opened + 1] = p end
        return realOpen(p, ...)
    end)
    local function decoded(name)
        for k, v in pairs(package.loaded["checkthat.harvestCache"]) do if k:find(name, 1, true) and type(v) == "table" and k:find("^recorded%z") then return k end end
    end
    T.eq(ok(9, function() return "plain" end, ERA), "returned [plain]")
    T.same(opened, {}, "no items file is opened")
    T.eq(decoded("era-spellflags.json"), nil, "the spell flags are not decoded")
    -- The calls come from the addon's own code, which runs with io hidden: the first read still opens the files.
    local dir = tmpTree({ ["Lazy/Lazy.toc"] = "## Interface: 11507\nLazy.lua\n",
        ["Lazy/Lazy.lua"] = "LazyPassive = tostring(IsPassiveSpell(1)); LazyClass = select(2, GetItemInfoInstant(10006))" })
    T.eq(ok(9, function() return LazyClass, type(LazyPassive) end, dir .. "/Lazy/Lazy.toc"), "returned [Armor, string]", "the recorded instant row")
    T.ok(#opened > 0, "the item call read the items file")
    T.ok(decoded("era-spellflags.json"), "a spell flag call decodes them")
    -- The first read can come while an addon runs, and a strict client hides io from it: the decode does not read the global io.
    local saved = {}
    for k, v in pairs(shared) do saved[k] = v; shared[k] = nil end
    T.finally(function() for k in pairs(shared) do shared[k] = nil end; for k, v in pairs(saved) do shared[k] = v end end)
    local harvest, recorded = H.harvestData("era"), H.recordedData("era")
    local host = rawget(_G, "io")
    rawset(_G, "io", nil)
    local readOk, items, flags = pcall(function() return harvest.items, recorded.spellflags end)
    rawset(_G, "io", host)
    T.ok(readOk, tostring(items))
    T.ok(next(items) and next(flags), "both read with io hidden")
end)

-- perf/surface-cache: the client surface (tools/clients/<client>.json and the files beside it) is decoded once per process; each run gets its own
-- copy, so what one run writes into its surface does not reach the next.
test("perf/surface-cache: two runs share one surface decode and a run's change to its surface stays in that run", function()
    local cache = H.surfaceCache()
    H.stub(cache, "entries", {})
    local before = cache.decodes
    local seen = {}
    local function run(mutate)
        Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "t" } } }, { hooks = { t = function() return 1 end }, prepare = function(_, st)
            seen[#seen + 1] = { leaked = st.surface.functions.LeakedByRunOne, frames = st.surface.game.frames.LeakedFrame }
            if mutate then st.surface.functions.LeakedByRunOne = true; st.surface.game.frames.LeakedFrame = { kind = "Frame" } end
        end })
    end
    run(true); run(false)
    T.eq(cache.decodes - before, 1, "one decode for two runs")
    T.eq(#seen, 2)
    T.eq(seen[2].leaked, nil, "a function the first run added is not in the second run's surface")
    T.eq(seen[2].frames, nil, "nor a nested frame entry")
    local a, b = H.clientSurface("forever", "."), H.clientSurface("forever", ".")
    T.ok(a ~= b and a.functions ~= b.functions, "each call gets its own copy")
    T.eq(a.widgetsByLower.frame, a.widgets.Frame, "a copy keeps the tables the surface shares")
end)

-- fix/binding-state: ONE binding state answers the whole family; the tester's measured ACTIONBUTTON1 never answers the idle character.
test("level 9 binding state: one state answers GetBindingFromClick, GetBindingKey, GetBindingAction, GetBindingByKey, GetBinding and the Set calls", function()
    local script = function(ctx)
        local idle = J(GetBindingFromClick("LeftButton"), GetBindingAction("1"), GetBindingKey("ACTIONBUTTON1"), C_KeyBindings.GetBindingByKey("ACTIONBUTTON1"), GetNumBindings())
        ctx.character({ bindings = { list = { { command = "ACTIONBUTTON1", category = "ACTIONBAR", key1 = "1" } } } })
        local defined = J(GetBindingAction("1"), GetBindingKey("ACTIONBUTTON1"), C_KeyBindings.GetBindingByKey("ACTIONBUTTON1"), GetBinding(1))
        SetBinding("shift-button1", "ACTIONBUTTON1")
        ctx.modifier("shift", true)
        local click = J(GetBindingFromClick("LeftButton"), GetBindingFromClick("RightButton"))
        ctx.modifier("shift", false)
        local noMod = GetBindingFromClick("LeftButton")
        SetBinding("1") -- clears the defined key
        SetBindingClick("F5", "MyButton", "RightButton")
        SetOverrideBinding("owner", false, "F6", "ACTIONBUTTON2")
        local after = J(GetBindingAction("1"), GetBindingAction("F5"), GetBindingAction("F6"), GetBindingAction("F6", true), GetBindingKey("ACTIONBUTTON1"), GetBinding(1))
        SaveBindings(2); SetBinding("F5"); local cleared = GetBindingAction("F5"); LoadBindings(2)
        return table.concat({ idle, defined, click, noMod, after, J(cleared, GetBindingAction("F5"), GetCurrentBindingSet()) }, "#")
    end
    T.eq(ok(9, script, ERA), "returned [||nil||0#ACTIONBUTTON1|1|1|ACTIONBUTTON1|ACTIONBAR|1|nil#ACTIONBUTTON1|##|CLICK MyButton:RightButton||ACTIONBUTTON2|SHIFT-BUTTON1|ACTIONBUTTON1|ACTIONBAR|SHIFT-BUTTON1|nil#|CLICK MyButton:RightButton|2]")
end)

finish()
