-- tests/fake_blizzard.lua: Blizzard's pure-Lua UI helpers, as the fake client's offline level 8 installs them (#371).
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local defs = dofile("tests/fake_blizzard.lua")({ client = "forever", level9 = true })
local eraDefs = dofile("tests/fake_blizzard.lua")({ client = "era", level9 = true })
local defs8 = dofile("tests/fake_blizzard.lua")({ client = "forever" }) -- level 8: the answers chosen before the v19 measurements (#424)
H.stubClient({ widgets = true })

local function spy() local log = {} return log, setmetatable({}, { __index = function(_, m) return function(self, ...) log[#log + 1] = { m, ... } end end }) end

test("CallbackRegistryMixin: owner callbacks get the owner first, then the bound and the event arguments", function()
    local reg = setmetatable({}, { __index = defs.CallbackRegistryMixin })
    reg:OnLoad(); reg:SetUndefinedEventsAllowed(true)
    local got = {}
    local owner = {}
    reg:RegisterCallback("E", function(...) got[#got + 1] = { ... } end, owner)
    reg:RegisterCallback("E", function(...) got[#got + 1] = { ... } end, "bound", "b1")
    reg:TriggerEvent("E", 1, 2)
    T.eq(#got, 2)
    T.eq(got[2][1], owner); T.eq(got[2][2], 1); T.eq(got[2][3], 2)
    T.same({ got[1][1], got[1][2], got[1][3], got[1][4] }, { "bound", "b1", 1, 2 })
    T.ok(reg:HasRegistrantsForEvent("E"))
    reg:UnregisterCallback("E", owner)
    got = {}
    reg:TriggerEvent("E")
    T.eq(#got, 1)
    reg:UnregisterEvents()
    T.ok(not reg:HasRegistrantsForEvent("E"))
end)

test("CallbackRegistryMixin: one callback per owner and event, handles, defined events, and callbacks that fail or unregister others", function()
    local reg = setmetatable({}, { __index = defs.CallbackRegistryMixin })
    reg:OnLoad(); reg:GenerateCallbackEvents({ "A" })
    T.eq(reg.Event.A, "A")
    T.raises(function() reg:TriggerEvent("B") end, "event 'B' doesn't exist")
    T.raises(function() reg:RegisterCallback("A", function() end, 5) end, "reserved")
    T.raises(function() reg:RegisterCallback("A", "x") end, "requires function")
    local n = 0
    local owner = {}
    reg:RegisterCallback("A", function() n = n + 1 end, owner)
    reg:RegisterCallback("A", function() n = n + 10 end, owner) -- replaces
    reg:TriggerEvent("A"); T.eq(n, 10)
    local h = reg:RegisterCallbackWithHandle("A", function() n = n + 100 end)
    reg:TriggerEvent("A"); T.eq(n, 120)
    h:Unregister()
    reg:TriggerEvent("A"); T.eq(n, 130)
    -- an error in one callback goes to the error handler and the next still runs
    local errors = {}
    H.stub(_G, "geterrorhandler", function() return function(e) errors[#errors + 1] = e end end)
    reg:RegisterCallback("A", function() error("boom", 0) end)
    reg:RegisterCallback("A", function() n = n + 1000 end)
    reg:TriggerEvent("A")
    T.eq(n, 1140); T.eq(errors[1], "boom")
    -- a callback that unregisters a later one stops it running in the same trigger
    local reg2 = setmetatable({}, { __index = defs.CallbackRegistryMixin })
    reg2:OnLoad(); reg2:SetUndefinedEventsAllowed(true)
    local ran = false
    reg2:RegisterCallback("X", function() reg2:UnregisterCallback("X", "later") end, "first")
    reg2:RegisterCallback("X", function() ran = true end, "later")
    reg2:TriggerEvent("X")
    T.ok(not ran)
end)

test("EventRegistry and EventUtil: a frame event reaches the callbacks; ADDON_LOADED waits for its addon", function()
    local ER, EU = defs.EventRegistry, defs.EventUtil
    local seen = {}
    ER:RegisterFrameEventAndCallback("MY_EVENT", function(owner, a) seen[#seen + 1] = a end, "me")
    local frame = ER.frameEventFrame
    T.ok(frame, "a hidden frame registers the event")
    frame.scripts.OnEvent(frame, "MY_EVENT", "payload")
    T.same(seen, { "payload" })
    ER:UnregisterFrameEventAndCallback("MY_EVENT", "me")
    frame.scripts.OnEvent(frame, "MY_EVENT", "again")
    T.eq(#seen, 1)
    H.stub(_G, "C_AddOns", { IsAddOnLoaded = function(name) return name == "Here", name == "Here" end })
    local calls = {}
    EU.ContinueOnAddOnLoaded("Here", function() calls[#calls + 1] = "here" end)
    T.same(calls, { "here" })
    EU.ContinueOnAddOnLoaded("Later", function() calls[#calls + 1] = "later" end)
    frame.scripts.OnEvent(frame, "ADDON_LOADED", "Other")
    T.eq(#calls, 1)
    frame.scripts.OnEvent(frame, "ADDON_LOADED", "Later")
    frame.scripts.OnEvent(frame, "ADDON_LOADED", "Later")
    T.same(calls, { "here", "later" })
    local both = 0
    EU.ContinueAfterAllEvents(function() both = both + 1 end, "E1", "E2")
    frame.scripts.OnEvent(frame, "E1"); T.eq(both, 0)
    frame.scripts.OnEvent(frame, "E2"); T.eq(both, 1)
    local once = {}
    EU.RegisterOnceFrameEventAndCallback("ONCE", function(...) once[#once + 1] = select("#", ...) end)
    frame.scripts.OnEvent(frame, "ONCE", 1, 2); frame.scripts.OnEvent(frame, "ONCE", 1, 2)
    T.same(once, { 2 })
end)

test("object pools: Acquire reports new, Release resets and reuses, ReleaseAll, enumerators, capacity", function()
    local made, reset = 0, {}
    local pool = defs.CreateObjectPool(function() made = made + 1 return { id = made } end, function(_, obj, new) reset[#reset + 1] = { obj.id, new } end)
    local a, newA = pool:Acquire()
    T.eq(newA, true); T.eq(pool:GetNumActive(), 1)
    local b = pool:Acquire()
    T.ok(a ~= b)
    T.ok(pool:Release(a)); T.eq(pool:GetNumActive(), 1)
    local c, newC = pool:Acquire()
    T.eq(c, a); T.eq(newC, false); T.eq(made, 2)
    T.same(reset, { { 1, true }, { 2, true }, { 1 } }) -- the resetter runs on create (new) and on Release
    local count = 0
    for obj in pool:EnumerateActive() do count = count + 1 end
    T.eq(count, 2)
    pool:ReleaseAll()
    T.eq(pool:GetNumActive(), 0)
    local inactive = 0
    for _ in pool:EnumerateInactive() do inactive = inactive + 1 end
    T.eq(inactive, 2)
    local errors = {}
    H.stub(_G, "geterrorhandler", function() return function(e) errors[#errors + 1] = e end end)
    T.eq(pool:Release(a), false); T.ok(errors[1]:find("inactive object", 1, true))
    local capped = defs.CreateObjectPool(function() return {} end, nil, 1)
    T.ok(capped:Acquire()); T.eq(capped:Acquire(), nil)
end)

test("frame, texture and font string pools make widgets through the fake client and hide them on Release", function()
    local parent = CreateFrame("Frame", nil, UIParent)
    local pool = defs.CreateFramePool("Button", parent)
    local f = pool:Acquire()
    T.ok(f and f.Show)
    f:Show()
    pool:Release(f)
    T.ok(not f:IsShown(), "the default resetter hides the frame")
    T.eq(pool:Acquire(), f)
    local tex = defs.CreateTexturePool(parent, "ARTWORK"):Acquire()
    T.ok(tex)
    local fs = defs.CreateFontStringPool(parent, "OVERLAY"):Acquire()
    T.ok(fs)
    local un = defs.CreateUnsecuredFramePool("Frame", parent, nil, nil, 2)
    T.eq(un:GetNumActive(), 0, "a capacity reserves objects and releases them")
    local coll = defs.CreateFramePoolCollection()
    coll:GetOrCreatePool("Frame", parent, "T1")
    local o = coll:Acquire("T1")
    T.eq(coll:GetNumActive(), 1)
    coll:Release(o); T.eq(coll:GetNumActive(), 0)
end)

test("Vector2D", function()
    local v = defs.CreateVector2D(3, 4)
    T.eq(v:GetLength(), 5)
    T.same({ v:Clone():Normalize():GetXY() }, { 0.6, 0.8 })
    T.same({ v:Clone():Add(defs.CreateVector2D(1, 1)):GetXY() }, { 4, 5 })
    T.same({ v:Clone():Subtract(defs.CreateVector2D(1, 1)):GetXY() }, { 2, 3 })
    T.same({ v:Clone():ScaleBy(2):GetXY() }, { 6, 8 })
    T.same({ v:Clone():DivideBy(2):GetXY() }, { 1.5, 2 })
    T.eq(v:Dot(defs.CreateVector2D(1, 0)), 3)
    T.eq(v:Clone():Cross(defs.CreateVector2D(0, 1)).x, 3)
    T.ok(v:IsEqualTo(defs.CreateVector2D(3, 4))); T.ok(not v:IsEqualTo(defs.CreateVector2D(3, 5)))
    v:SetXY(1, 2); T.same({ v:GetXY() }, { 1, 2 })
end)

test("table helpers", function()
    local keys = defs.GetKeysArray({ a = 1, b = 2 }); table.sort(keys); T.same(keys, { "a", "b" })
    local vals = defs.GetValuesArray({ a = 1, b = 2 }); table.sort(vals); T.same(vals, { 1, 2 })
    T.eq(#defs.GetPairsArray({ a = 1 }), 1); T.same(defs.GetPairsArray({ a = 1 })[1], { key = "a", value = 1 })
    T.same(defs.tInvert({ "x", "y" }), { x = 1, y = 2 })
    T.same(defs.tFilter({ 1, 2, 3, 4 }, function(v) return v % 2 == 0 end, true), { 2, 4 })
    T.same(defs.tFilter({ a = 1, b = 2 }, function(v) return v == 2 end), { b = 2 })
    local t = { 1 }; defs.tAppendAll(t, { 2, 3 }); T.same(t, { 1, 2, 3 })
    T.same(defs.CopyValuesAsKeys({ "a", "b" }), { a = "a", b = "b" })
    local p = defs.SafePack(nil, 2, nil)
    T.eq(p.n, 3); T.eq(select("#", defs.SafeUnpack(p)), 3)
    T.ok(defs.ContainsIf({ 1, 2 }, function(v) return v == 2 end)); T.ok(not defs.ContainsIf({}, function() return true end))
    T.same({ defs.FindInTableIf({ "a", "b" }, function(v) return v == "b" end) }, { 2, "b" })
    local u = { "a", "b", "c" }; T.eq(defs.tUnorderedRemove(u, 1), "a"); T.same(u, { "c", "b" })
    T.ok(defs.tCompare({ 1, { 2 } }, { 1, { 3 } })); T.ok(not defs.tCompare({ 1, { 2 } }, { 1, { 3 } }, 2))
    T.ok(not defs.tCompare({ 1 }, { 1, 2 }))
    T.ok(defs.TableIsEmpty({})); T.ok(not defs.TableIsEmpty({ 1 }))
    T.eq(defs.CountTable({ a = 1, b = 2, 3 }), 3)
    T.eq(defs.tIndexOf({ "a", "b" }, "b"), 2); T.ok(defs.tContains({ "a" }, "a"))
    local d = { "a", "b" }; T.ok(defs.tDeleteItem(d, "a")); T.same(d, { "b" })
end)

test("LinkUtil: handlers, duplicates, ProcessLink and the splitters", function()
    local reg, isReg = defs["LinkUtil.RegisterLinkHandler"], defs["LinkUtil.IsLinkHandlerRegistered"]
    local got
    reg("ctlink", function(link, text, data, ctx) got = { link, text, data.type, data.options, ctx } end)
    T.ok(isReg("ctlink")); T.ok(not isReg("other"))
    T.eq(defs["LinkUtil.ProcessLink"]("ctlink:a:b", "txt", "ctx"), defs.LinkProcessorResponse.Handled)
    T.same(got, { "ctlink:a:b", "txt", "ctlink", "a:b", "ctx" })
    T.eq(defs["LinkUtil.ProcessLink"]("nope:1"), defs.LinkProcessorResponse.Unhandled)
    local errors = {}
    H.stub(_G, "geterrorhandler", function() return function(e) errors[#errors + 1] = e end end)
    reg("ctlink", function() end)
    T.ok(errors[1]:find("duplicate link handler", 1, true))
    T.same({ defs["LinkUtil.SplitLinkData"]("item:123:4") }, { "item", "123:4" })
    T.same({ defs["LinkUtil.SplitLinkData"]("item") }, { "item", "" })
    T.same({ defs["LinkUtil.ExtractLink"]("|cffffffff|Hitem:1:2|hSword|h|r") }, { "item", "1:2", "Sword" })
    T.eq(defs["LinkUtil.FormatLink"]("item", "Sword", 1, 2), "|Hitem:1:2|hSword|h")
    T.ok(defs["LinkUtil.IsLinkType"]("|Hitem:1|hX|h", "item"))
end)

test("DataProvider: events, ordering, find and removal; the scroll view keeps what is set", function()
    local dp = defs.CreateDataProvider({ 3, 1 })
    local events = {}
    for _, e in ipairs({ "OnInsert", "OnRemove", "OnSizeChanged", "OnSort" }) do
        dp:RegisterCallback(e, function(_, ...) events[#events + 1] = e end)
    end
    dp:Insert(2)
    T.same(events, { "OnInsert", "OnSizeChanged" })
    T.eq(dp:GetSize(), 3)
    dp:SetSortComparator(function(a, b) return a < b end)
    T.same(dp:GetCollection(), { 1, 2, 3 }); T.eq(events[#events], "OnSort")
    T.eq(dp:Find(2), 2); T.eq(dp:FindIndex(3), 3)
    local sum = 0; dp:ForEach(function(v) sum = sum + v end); T.eq(sum, 6)
    events = {}
    T.eq(dp:Remove(2), 2)
    T.same(events, { "OnRemove", "OnSizeChanged" })
    local seen = {}; for i, v in dp:Enumerate() do seen[#seen + 1] = i .. "=" .. v end
    T.same(seen, { "1=1", "2=3" })
    dp:Flush(); T.ok(dp:IsEmpty())
    local view = defs.CreateScrollBoxListLinearView(1, 2, 3, 4, 5)
    view:SetElementExtent(20); view:SetElementInitializer("Tpl", function() end); view:SetDataProvider(dp)
    T.eq(view:GetDataProvider(), dp); T.eq(view.elementExtent, 20); T.eq(view.template, "Tpl")
    local box = {}
    defs["ScrollUtil.InitScrollBoxListWithScrollBar"](box, {}, view)
    T.eq(box.view, view)
    view:ForEachFrame(function() error("no frames offline") end)
end)

test("CreateFont: a font object with the Font getters, defaults and copying; a named one is a global", function()
    local f = defs.CreateFont("CtTestFont")
    T.eq(_G.CtTestFont, f); T.eq(f:GetName(), "CtTestFont"); T.eq(f:GetObjectType(), "Font"); T.ok(f:IsObjectType("Font"))
    T.same({ f:GetFont() }, { "Fonts\\FRIZQT__.TTF", 12, "" })
    T.eq(f:SetFont("Fonts\\ARIALN.TTF", 14, "OUTLINE"), true)
    T.same({ f:GetFont() }, { "Fonts\\ARIALN.TTF", 14, "OUTLINE" })
    f:SetTextColor(1, 0, 0); T.same({ f:GetTextColor() }, { 1, 0, 0, 1 })
    f:SetShadowOffset(1, -1); T.same({ f:GetShadowOffset() }, { 1, -1 })
    f:SetJustifyH("LEFT"); f:SetSpacing(2)
    local g = defs.CreateFont()
    g:CopyFontObject(f)
    T.same({ g:GetFont() }, { "Fonts\\ARIALN.TTF", 14, "OUTLINE" }); T.eq(g:GetJustifyH(), "LEFT"); T.eq(g:GetSpacing(), 2)
    g:CopyFontObject("CtTestFont"); T.eq(g:GetName(), nil)
    g:CopyFontObject({}) -- an object that answers nothing changes nothing
    T.eq(select(2, g:GetFont()), 14)
    _G.CtTestFont = nil
end)

local function tab(name)
    local t = { name = name }
    local log = {}
    for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "Text" }) do
        t[k] = setmetatable({}, { __index = function(_, m) return function(self, ...) log[#log + 1] = k .. ":" .. m end end })
    end
    t.GetName = function() return name end
    for _, m in ipairs({ "Enable", "Disable", "SetDisabledFontObject", "Show", "Hide" }) do t[m] = function(self) log[#log + 1] = m end end
    return t, log
end

test("PanelTemplates: SetTab selects one tab and deselects the others, disabled tabs stay disabled; missing regions are skipped", function()
    local t1, l1 = tab("T1")
    local t2, l2 = tab("T2")
    local frame = { Tabs = { t1, t2 }, GetName = function() return "F" end }
    defs.PanelTemplates_SetNumTabs(frame, 2)
    defs.PanelTemplates_SetTab(frame, 2)
        local function has(log, v) for _, x in ipairs(log) do if x == v then return true end end return false end
    T.ok(has(l2, "Disable") and has(l2, "LeftActive:Show"), "the selected tab is disabled and shows its active look")
    T.ok(has(l1, "Enable") and has(l1, "LeftActive:Hide"), "the other tab is enabled")
    T.eq(defs.PanelTemplates_GetSelectedTab(frame), 2)
    defs.PanelTemplates_DisableTab(frame, 1)
    T.eq(t1.isDisabled, 1)
    defs.PanelTemplates_EnableTab(frame, 1)
    T.eq(t1.isDisabled, nil)
    defs.PanelTemplates_SelectTab({}) -- a tab with no regions and no methods is skipped, not an error
    defs.PanelTemplates_DeselectTab({})
    defs.PanelTemplates_SetNumTabs({ GetName = function() return nil end }, 3)
    defs.PanelTemplates_UpdateTabs({ selectedTab = 1, numTabs = 2 })
end)

test("PanelTemplates_TabResize: forever adds 20 to the text and keeps the minimum; era adds 24 plus the sides", function()
    local function resizable(textW, sideW)
        local t = { widths = {} }
        t.Left = { GetWidth = function() return sideW end }
        t.Right = { GetWidth = function() return sideW end }
        t.Text = { GetStringWidth = function() return textW end, GetWidth = function() return textW end, SetWidth = function() end }
        t.SetWidth = function(self, w) self.width = w end
        t.GetName = function() return "R" end
        return t
    end
    local t = resizable(50, 10)
    defs.PanelTemplates_TabResize(t, 4)
    T.eq(t.width, 74)
    t = resizable(5, 10); defs.PanelTemplates_TabResize(t, nil, nil, 40); T.eq(t.width, 40)
    t = resizable(50, 10); defs.PanelTemplates_TabResize(t, nil, 100); T.eq(t.width, 100)
    t = resizable(50, 10); eraDefs.PanelTemplates_TabResize(t); T.eq(t.width, 50 + 24 + 20)
end)

test("tooltip helpers call AddLine with the game's font colors", function()
    local log, tip = spy()
    local function last() return log[#log] end
    defs.GameTooltip_SetTitle(tip, "Title")
    T.same(log[1], { "ClearLines" })
    T.same(log[2], { "AddLine", "Title", 1, 1, 1, true, nil })
    defs.GameTooltip_AddNormalLine(tip, "n", false)
    T.same(last(), { "AddLine", "n", 1, 0.82, 0, false, nil })
    defs.GameTooltip_AddErrorLine(tip, "e"); T.eq(last()[4], 0.1)
    defs.GameTooltip_AddHighlightLine(tip, "h"); T.eq(last()[4], 1)
    defs.GameTooltip_AddBlankLineToTooltip(tip); T.same(last(), { "AddLine", " " })
    H.stub(_G, "NORMAL_FONT_COLOR", { GetRGB = function() return 9, 8, 7 end })
    defs.GameTooltip_AddNormalLine(tip, "c"); T.same({ last()[3], last()[4], last()[5] }, { 9, 8, 7 })
    local hidden = 0
    H.stub(_G, "GameTooltip", { Hide = function() hidden = hidden + 1 end })
    defs.GameTooltip_Hide(); T.eq(hidden, 1)
end)

test("ShowUIPanel and HideUIPanel show and hide the frame", function()
    local f = CreateFrame("Frame")
    defs.ShowUIPanel(f); T.ok(f:IsShown())
    defs.HideUIPanel(f); T.ok(not f:IsShown())
end)

test("number, time and name formatting", function()
    T.eq(defs.BreakUpLargeNumbers(1234567), "1,234,567")
    T.eq(defs.BreakUpLargeNumbers(1234567.89), "1,234,567")
    T.eq(defs.BreakUpLargeNumbers(1234567890), "1,234,567,890")
    T.eq(defs.BreakUpLargeNumbers(999), "999"); T.eq(defs.BreakUpLargeNumbers(123.456789), "123.45"); T.eq(defs.BreakUpLargeNumbers(1000), "1,000")
    -- gap M8, measured (Era 1.15.9.71313, Forever 1.60.1.71309): Forever puts the separator between every triple and keeps the sign; Era puts none and drops the sign
    T.eq(defs.BreakUpLargeNumbers(1e12), "1,000,000,000,000"); T.eq(defs.BreakUpLargeNumbers(-1234567), "-1,234,567"); T.eq(defs.BreakUpLargeNumbers(-5), "-5")
    T.eq(defs.BreakUpLargeNumbers(1234.5), "1,234"); T.eq(defs.BreakUpLargeNumbers(0.5), "0.5")
    -- gap M8, measured: "all" and "mail" give the name as written; "short" drops the realm; "none" keeps another realm
    T.eq(defs.Ambiguate("Foo-Realm", "all"), "Foo-Realm"); T.eq(defs.Ambiguate("Foo", "mail"), "Foo"); T.eq(defs.Ambiguate("Foo-Bar", "mail"), "Foo-Bar")
    T.eq(defs.Ambiguate("Foo-Bar", "short"), "Foo"); T.eq(defs.Ambiguate("Foo-Bar", "none"), "Foo-Bar"); T.eq(defs.Ambiguate("Foo", "all"), "Foo")
    T.eq(eraDefs.BreakUpLargeNumbers(1234567), "1234567"); T.eq(eraDefs.BreakUpLargeNumbers(1e12), "1000000000000"); T.eq(eraDefs.BreakUpLargeNumbers(-1234567), "1234567")
    T.eq(eraDefs.BreakUpLargeNumbers(-5), "5"); T.eq(eraDefs.BreakUpLargeNumbers(1234.5), "1234.5"); T.eq(eraDefs.BreakUpLargeNumbers(0.5), "0.5")
    T.eq(defs.FormatLargeNumber(1234567890), "1,234,567,890"); T.eq(defs.FormatLargeNumber(12), "12")
    T.eq(defs.SecondsToTime(3725), "1 Hr 2 Min")
    T.eq(defs.SecondsToTime(3725, true, true), "1 Hour 2 Minutes")
    T.eq(defs.SecondsToTime(61), "1 Min 1 Sec")
    T.eq(defs.SecondsToTime(61, true), "1 Min")
    T.eq(defs.SecondsToTime(90), "1 Min 30 Sec")
    T.eq(defs.SecondsToTime(90, nil, nil, 1), "1 Min", "one term uses the 1.5 threshold")
    T.eq(defs.SecondsToTime(100, nil, nil, 1), "1 Min")
    T.eq(defs.SecondsToTime(59, nil, nil, 1, true), "59 Sec")
    T.eq(defs.SecondsToTime(86400 * 2 + 3600), "2 Days 1 Hr")
    T.eq(defs.SecondsToTime(0), "")
    H.stub(_G, "GetNormalizedRealmName", function() return "Mine" end)
    T.eq(defs.Ambiguate("Bob-Mine", "none"), "Bob")
    T.eq(defs.Ambiguate("Bob-Other", "none"), "Bob-Other")
    T.eq(defs.Ambiguate("Bob-Other", "short"), "Bob")
    T.eq(defs.Ambiguate("Bob-Other", "all"), "Bob-Other"); T.eq(defs.Ambiguate("Bob-Mine", "guild"), "Bob")
    T.eq(defs.Ambiguate("Bob-Mine", "mail"), "Bob-Mine"); T.eq(defs.Ambiguate("Bob", "mail"), "Bob") -- gap M8: measured, no realm is added
    T.eq(defs.Ambiguate("Bob", "none"), "Bob")
end)

test("below level 9 the number, name, panel and PixelUtil answers chosen before the v19 measurements stay (#424)", function()
    T.eq(defs8.BreakUpLargeNumbers(1234567890), "1234,567,890"); T.eq(defs8.BreakUpLargeNumbers(1234567), "1,234,567")
    H.stub(_G, "GetNormalizedRealmName", function() return "Mine" end)
    T.eq(defs8.Ambiguate("Bob", "mail"), "Bob-Mine"); T.eq(defs8.Ambiguate("Bob-Other", "all"), "Bob-Other")
    T.eq(type(defs8.PixelUtil.SetStatusBarValue), "function")
    local f = CreateFrame("Frame")
    f:Hide()
    H.stub(_G, "UIPanelWindows", { CTPanel8 = { area = "left" } })
    H.stub(f, "GetName", function() return "CTPanel8" end)
    defs8.ShowUIPanel(f)
    T.ok(f:IsShown()); T.eq(f:GetAttribute("UIPanelLayout-defined"), nil, "level 8 lays out no panel")
end)

test("texture markup builds the |T and |A escapes", function()
    T.eq(defs.CreateSimpleTextureMarkup("a.blp", 16), "|Ta.blp:16:16:0:0|t")
    T.eq(defs.CreateSimpleTextureMarkup("a.blp", 16, 8, 1, 2), "|Ta.blp:8:16:1:2|t")
    T.eq(defs.CreateTextureMarkup("a.blp", 64, 32, 16, 8, 0, 0.5, 0.25, 1, 3, 4), "|Ta.blp:8:16:3:4:64:32:0:32:8:32|t")
    T.eq(defs.CreateAtlasMarkup("atlas", 16, 8), "|A:atlas:8:16:0:0|a")
    T.eq(defs.CreateAtlasMarkup("atlas", 16, 8, 1, 2), "|A:atlas:8:16:1:2|a")
    T.eq(defs.CreateAtlasMarkup("atlas", 16, 8, 1, 2, 1, 0, 1), "|A:atlas:8:16:1:2:1:0:1|a")
end)

test("PixelUtil snaps sizes to whole screen pixels and passes them to the region", function()
    local PU = defs.PixelUtil
    H.stub(_G, "GetPhysicalScreenSize", function() return 1920, 1536 end)
    T.eq(PU.GetPixelToUIUnitFactor(), 0.5)
    T.eq(PU.GetNearestPixelSize(1.2, 1), 1, "1.2 UI units is 2.4 pixels, rounded to 2 pixels of 0.5")
    T.eq(PU.GetNearestPixelSize(0, 1), 0)
    T.eq(PU.GetNearestPixelSize(0, 1, 3), 1.5, "the minimum pixels apply")
    T.eq(PU.GetNearestPixelSize(-0.1, 1, 2), -1, "a negative size keeps its sign against the minimum")
    local got = {}
    local region = { GetEffectiveScale = function() return 1 end }
    for _, m in ipairs({ "SetWidth", "SetHeight", "SetPoint" }) do region[m] = function(_, ...) got[#got + 1] = { m, ... } end end
    PU.SetWidth(region, 10); PU.SetHeight(region, 5.1)
    PU.SetSize(region, 2, 3)
    PU.SetPoint(region, "TOP", nil, "BOTTOM", 4, 1.1)
    T.eq(PU.SetStatusBarValue, nil, "measured (gap W24): neither client has PixelUtil.SetStatusBarValue")
    T.same(got, { { "SetWidth", 10 }, { "SetHeight", 5 }, { "SetWidth", 2 }, { "SetHeight", 3 }, { "SetPoint", "TOP", nil, "BOTTOM", 4, 1 } })
    H.stub(_G, "GetPhysicalScreenSize", nil)
    T.eq(PU.GetPixelToUIUnitFactor(), 1, "without the function the screen is 1024x768")
end)

test("SecondsFormatterMixin formats seconds in units, abbreviations, approximation and round-up", function()
    local SF = defs.SecondsFormatter
    -- The text keeps its plural escape (measured). The game resolves it when it draws the text, as this does.
    local function drawn(f, ...)
        return (f:Format(...):gsub("(%d+) |4([^:;]*):([^;]*);", function(n, one, many) return n .. " " .. (n == "1" and one or many) end))
    end
    T.eq(SF.Abbreviation.OneLetter, 3); T.eq(SF.Interval.Days, 4)
    local f = setmetatable({}, { __index = defs.SecondsFormatterMixin })
    f:Init()
    T.eq(f:Format(3725), "1 |4Hour:Hours; 2 |4Minute:Minutes;")
    T.eq(drawn(f, 3725), "1 Hour 2 Minutes")
    T.eq(drawn(f, 3725, SF.Abbreviation.Truncate), "1 Hr 2 Min")
    T.eq(drawn(f, 3725, SF.Abbreviation.OneLetter), "1 h 2 m")
    T.eq(drawn(f, 1), "1 Second"); T.eq(drawn(f, 0), "0 Seconds"); T.eq(drawn(f, nil), "")
    T.eq(drawn(f, 86400 + 3600 * 3 + 5), "1 Day 3 Hours")
    f:SetDesiredUnitCount(3); T.eq(drawn(f, 3725), "1 Hour 2 Minutes 5 Seconds")
    f:SetDesiredUnitCount(1); f:SetMinInterval(SF.Interval.Minutes); T.eq(drawn(f, 3725), "1 Hour")
    f:SetDesiredUnitCount(2); f:SetConvertToLower(true); T.eq(drawn(f, 3725), "1 hour 2 minutes")
    f:SetStripIntervalWhitespace(true); T.eq(drawn(f, 3725, SF.Abbreviation.OneLetter), "1h 2m", "the space inside each unit goes")
    local round = setmetatable({}, { __index = defs.SecondsFormatterMixin })
    round:Init(0, SF.Abbreviation.Truncate, true)
    T.eq(drawn(round, 61), "1 Min 1 Sec"); T.eq(drawn(round, 3661), "1 Hr 2 Min", "the last unit rounds up")
    local approx = setmetatable({}, { __index = defs.SecondsFormatterMixin })
    approx:Init(120)
    T.eq(drawn(approx, 30), "< 1 Minute"); T.eq(drawn(approx, 200), "3 Minutes 20 Seconds")
    local viaMixin = defs.SecondsFormatterMixin
    T.ok(viaMixin.Init and viaMixin.Format and viaMixin.SetDesiredUnitCount)
end)

finish()
