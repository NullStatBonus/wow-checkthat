-- Gap W23 (and I5, W13): what level 9 of the fake client had to choose. Runs by itself a few seconds after login, out of combat.
-- PRIVACY: it keeps numbers, booleans, widget names and the game's error texts. It reads no unit, chat line, item or account value.
-- It writes only to frames it makes. It reads Blizzard's frames and never calls a function on them that changes one.
local out = { version = 2, load = {}, results = {}, errors = {} }
local frameNo = 0
local unpack = unpack or table.unpack

local function resolve(path)
    local t = _G
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return t
end
local function name(f)
    if type(f) ~= "table" then return f == nil and "nil" or type(f) end
    local ok, n = pcall(function() return f:GetName() or f:GetObjectType() end)
    return ok and tostring(n) or "table"
end

-- What exists while addon files load, at ADDON_LOADED, at login and in the world.
local WATCH = { "PartyFrame", "PartyFrame.MemberFrame1", "PartyFrame.MemberFrame4", "PartyFrame.PartyMemberFramePool",
    "PartyMemberFrame1", "TargetFrameToT", "FocusFrame", "FocusFrameToT", "PetFrame", "TargetFrameSpellBar", "TargetFrameSpellBar.Icon",
    "GENERAL_CHAT_DOCK", "GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES", "GENERAL_CHAT_DOCK.primary", "ChatFrame1.ResizeButton",
    "ChatFrame1.ScrollBar", "ChatFrame1.historyBuffer", "ZoneAbilityFrame.SpellButtonContainer" }
local function snapshot(phase)
    local s = {}
    for _, path in ipairs(WATCH) do s[path] = name(resolve(path)) end
    s.partyShown = type(PartyFrame) == "table" and PartyFrame.IsShown and PartyFrame:IsShown() or false
    local docked = resolve("GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES")
    if type(docked) == "table" then
        s.docked = {}
        for i, f in ipairs(docked) do s.docked[i] = name(f) end
    end
    out.load[phase] = s
end
snapshot("file")

-- A log of what ran and in which frame, counted from the start of the step.
local function recorder()
    local log, first = {}, frameNo
    return log, function(...)
        local row = { frameNo - first }
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            row[#row + 1] = v == nil and "nil" or type(v) == "number" and math.floor(v * 100 + 0.5) / 100 or v
        end
        log[#log + 1] = row
    end
end

local steps = {}
local function step(id, fn, frames) steps[#steps + 1] = { id = id, fn = fn, frames = frames or 4 } end
local function errText(fn, ...)
    local ok, e = pcall(fn, ...)
    return ok and "no error" or tostring(e)
end

-- Edit boxes. An edit box takes the keyboard when it is made, so switch that off at once.
local function box(parent)
    local b = CreateFrame("EditBox", nil, parent or UIParent)
    b:SetAutoFocus(false)
    b:ClearFocus()
    b:SetFontObject(ChatFontNormal)
    b:SetSize(80, 20)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 2, -2)
    b:SetAlpha(0)
    return b
end
local function watch(b, add)
    b:SetScript("OnTextChanged", function(self, user) add("changed", self:GetText(), user) end)
    pcall(b.SetScript, b, "OnTextSet", function(self) add("set", self:GetText()) end)
end
local function text(id, setup, act, later)
    step("text." .. id, function()
        local log, add = recorder()
        local b = box()
        if setup then setup(b) end
        watch(b, add)
        act(b, add)
        add("acted")
        return log, function() if later then later(b, add) end return function() b:Hide() end end
    end, 4)
end
text("one", nil, function(b) b:SetText("a") end)
text("twoInOneFrame", nil, function(b) b:SetText("a") b:SetText("b") end)
text("sameText", function(b) b:SetText("a") end, function(b) b:SetText("a") end)
text("thereAndBack", function(b) b:SetText("a") end, function(b) b:SetText("b") b:SetText("a") end)
text("insert", nil, function(b) b:Insert("x") b:Insert("y") end)
text("setNumber", nil, function(b) b:SetNumber(12) end)
text("hiddenThenShown", function(b) b:Hide() end, function(b) b:SetText("a") end, function(b, add) add("show") b:Show() end)
text("hiddenTwiceThenShown", function(b) b:Hide() end, function(b) b:SetText("a") b:SetText("b") end,
    function(b, add) add("show") b:Show() end)
text("hiddenSameFrame", nil, function(b) b:SetText("a") b:Hide() end, function(b, add) add("show") b:Show() end)
text("inHandler", nil, function(b, add)
    local once
    b:HookScript("OnTextChanged", function(self) if not once then once = true self:SetText("z") add("nested") end end)
    b:SetText("a")
end)
text("maxLetters", nil, function(b, add)
    b:SetMaxLetters(3) b:SetText("abcdef") add("long", b:GetText())
    b:SetText("") b:Insert("abcdef") add("insert", b:GetText())
    b:SetMaxLetters(0) b:SetText("abcdef") b:SetMaxLetters(3) add("narrowed", b:GetText())
end)
text("numeric", nil, function(b, add)
    b:SetNumeric(true) b:SetText("abc") add("letters", b:GetText()) b:SetText("12a") add("mixed", b:GetText())
    b:SetNumeric(false) b:SetText("abc") b:SetNumeric(true) add("after", b:GetText())
end)

-- OnSizeChanged: with and without an anchor, by size, by points, hidden, and through a parent.
local function size(id, setup, act)
    step("size." .. id, function()
        local log, add = recorder()
        local parent = CreateFrame("Frame", nil, UIParent)
        parent:SetAlpha(0)
        parent:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10)
        parent:SetSize(100, 50)
        local f = CreateFrame("Frame", nil, parent)
        if setup then setup(f, parent) end
        f:SetScript("OnSizeChanged", function(_, w, h) add("size", w, h) end)
        act(f, parent, add)
        add("acted")
        add("read", f:GetWidth(), f:GetHeight())
        return log, function() add("later", f:GetWidth(), f:GetHeight()) return function() parent:Hide() end end
    end, 4)
end
local function anchored(f, p) f:SetPoint("TOPLEFT", p, "TOPLEFT") f:SetSize(10, 10) end
size("noAnchor", nil, function(f) f:SetSize(20, 30) end)
size("noAnchorTwice", nil, function(f) f:SetSize(20, 30) f:SetSize(40, 50) end)
size("noAnchorThenPoint", nil, function(f, p, add) f:SetSize(20, 30) add("point") f:SetPoint("CENTER", p) end)
size("anchored", anchored, function(f) f:SetSize(20, 30) end)
size("anchoredWidthThenHeight", anchored, function(f) f:SetWidth(20) f:SetHeight(30) end)
size("anchoredSame", anchored, function(f) f:SetSize(10, 10) end)
size("anchoredThenRead", anchored, function(f, _, add) f:SetSize(20, 30) add("beforeRead") f:GetWidth() add("read1") f:GetLeft() add("read2") end)
size("hidden", function(f, p) anchored(f, p) f:Hide() end, function(f) f:SetSize(20, 30) end)
size("hiddenParent", function(f, p) anchored(f, p) p:Hide() end, function(f) f:SetSize(20, 30) end)
size("allPoints", nil, function(f, p) f:SetAllPoints(p) end)
size("parentGrows", function(f, p) f:SetAllPoints(p) f:GetWidth() end, function(_, p, add) p:SetSize(200, 90) add("parent") end)
size("inHandler", anchored, function(f, _, add)
    f:HookScript("OnSizeChanged", function(self, w) if w < 40 then self:SetWidth(w + 10) add("nested") end end)
    f:SetWidth(20)
end)

-- Ranges.
for _, kind in ipairs({ "Slider", "StatusBar" }) do
    step("range." .. kind, function()
        local log, add = recorder()
        local s = CreateFrame(kind, nil, UIParent)
        s:SetAlpha(0) s:SetSize(100, 10) s:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 2, -2)
        s:SetScript("OnValueChanged", function(_, v, user) add("value", v, user) end)
        pcall(s.SetScript, s, "OnMinMaxChanged", function(_, a, b) add("range", a, b) end)
        local function show(tag) local a, b = s:GetMinMaxValues() add(tag, s:GetValue(), a, b) end
        local function run(tag, fn, ...) local e = errText(fn, s, ...) if e ~= "no error" then add(tag, e) else show(tag) end end
        show("new")
        run("valueBeforeRange", s.SetValue, 5)
        run("range0to10", s.SetMinMaxValues, 0, 10)
        run("above", s.SetValue, 20) run("below", s.SetValue, -5) run("inside", s.SetValue, 8) run("same", s.SetValue, 8)
        run("narrower", s.SetMinMaxValues, 0, 4) run("wider", s.SetMinMaxValues, 0, 10)
        run("reversed", s.SetMinMaxValues, 10, 0) run("reversedValue", s.SetValue, 5) run("reversedAbove", s.SetValue, 20)
        run("empty", s.SetMinMaxValues, 3, 3) run("emptyValue", s.SetValue, 9)
        return log
    end)
end

-- Clicks: a disabled button, a click inside a click, and when a check box flips.
step("click", function()
    local log, add = recorder()
    local b = CreateFrame("Button", nil, UIParent)
    b:SetScript("OnClick", function(self, button, down) add("click", button, down) if not self.again then self.again = true self:Click() add("inner") end end)
    b:Click()
    b:Disable() add("disabled") b:Click() add("after")
    local c = CreateFrame("CheckButton", nil, UIParent)
    c:SetScript("PreClick", function(self) add("pre", self:GetChecked()) end)
    c:SetScript("OnClick", function(self) add("on", self:GetChecked()) end)
    c:SetScript("PostClick", function(self) add("post", self:GetChecked()) end)
    c:Click() c:Click() c:Disable() c:Click() add("end", c:GetChecked())
    b:Hide() c:Hide()
    return log
end)

-- The label a button makes, and the font it gets.
step("label", function()
    local log, add = recorder()
    local function font(tag, b)
        local fs = b:GetFontString()
        add(tag, fs and "label" or "none", fs and fs:GetFontObject() and name(fs:GetFontObject()) or "nil", b:GetText())
    end
    local b = CreateFrame("Button", nil, UIParent)
    font("new", b)
    add("setText", errText(b.SetText, b, "a")) font("noFont", b)
    b = CreateFrame("Button", nil, UIParent)
    b:SetNormalFontObject(GameFontNormal) b:SetText("a") font("normalFont", b)
    b = CreateFrame("Button", nil, UIParent)
    local fs = b:CreateFontString()
    b:SetFontString(fs) b:SetNormalFontObject(GameFontNormal)
    add("given", errText(b.SetText, b, "a")) font("givenLabel", b)
    return log
end)

step("attribute", function()
    local f, r = CreateFrame("Frame", nil, UIParent), {}
    f:SetAttribute("*type1", "star") f:SetAttribute("shift-type*", "suffix") f:SetAttribute("*unit*", "both") f:SetAttribute("spell", "bare")
    for _, a in ipairs({ { "shift-", "type", "1" }, { "ctrl-", "type", "1" }, { "shift-", "type", "2" }, { "", "unit", "3" },
        { "", "spell", "1" }, { "", "none", "1" } }) do
        r[#r + 1] = { a[1], a[2], a[3], tostring((f:GetAttribute(a[1], a[2], a[3]))) }
    end
    return r
end)

step("errors", function()
    local r = {}
    local function frame() return CreateFrame("Frame", nil, UIParent) end
    local a, b = frame(), frame()
    b:SetPoint("CENTER", a)
    r.badPoint = errText(a.SetPoint, a, "MIDDLE")
    r.badRelativePoint = errText(a.SetPoint, a, "CENTER", UIParent, "MIDDLE")
    r.nilPoint = errText(a.SetPoint, a, nil)
    r.missingRelative = errText(a.SetPoint, a, "CENTER", "CTProbeNoSuchFrame")
    r.selfAnchor = errText(a.SetPoint, a, "CENTER", a)
    r.cycle = errText(a.SetPoint, a, "CENTER", b)
    r.badType = errText(CreateFrame, "CTProbeNoSuchType")
    r.badTemplate = errText(CreateFrame, "Frame", nil, UIParent, "CTProbeNoSuchTemplate")
    r.startMoving = errText(a.StartMoving, a)
    r.startSizing = errText(a.StartSizing, a)
    r.badScript = errText(a.SetScript, a, "OnCTProbe", function() end)
    r.badEvent = errText(a.RegisterEvent, a, "CTPROBE_NO_SUCH_EVENT")
    r.badStrata = errText(a.SetFrameStrata, a, "CTPROBE")
    r.badAlpha = errText(a.SetAlpha, a, "x")
    r.nilWidth = errText(a.SetWidth, a, nil)
    local fs = a:CreateFontString()
    r.textWithNoFont = errText(fs.SetText, fs, "a")
    a:Hide() b:Hide()
    return r
end)

-- Version 2 (#1061): the order of OnShow and OnHide when a handler, or the code that builds a frame, hides or shows it again.
-- A row is the frame count, the frame, the event, and what IsShown and IsVisible say inside the handler.
local function noted(f, tag, add, act)
    local once
    f:SetScript("OnShow", function(self) add(tag, "show", self:IsShown(), self:IsVisible()) if act and not once then once = true act(self) add(tag, "acted") end end)
    f:SetScript("OnHide", function(self) add(tag, "hide", self:IsShown(), self:IsVisible()) end)
end
local function family(add, acts)
    local p = CreateFrame("Frame", nil, UIParent)
    p:SetSize(10, 10) p:SetPoint("TOPLEFT") p:SetAlpha(0) p:Hide()
    local a, b = CreateFrame("Frame", nil, p), CreateFrame("Frame", nil, p)
    noted(p, "parent", add, acts.parent) noted(a, "first", add, acts.first) noted(b, "second", add, acts.second)
    return p, a, b
end
local function order(id, make, act)
    step("order." .. id, function()
        local log, add = recorder()
        local acts, kin = {}, {}
        make(acts, kin)
        kin.p, kin.a, kin.b = family(add, acts)
        if act then act(kin, add) else kin.p:Show() end
        add("end", kin.p:IsShown(), kin.a:IsVisible(), kin.b:IsVisible())
        return log, function() return function() kin.p:Hide() end end
    end, 3)
end
order("plain", function() end)
order("ownHide", function(acts) acts.parent = function(self) self:Hide() end end)
order("ownHideShow", function(acts) acts.parent = function(self) self:Hide() self:Show() end end)
order("parentHidesChild", function(acts, kin) acts.parent = function() kin.a:Hide() end end)
order("parentHideShowsChild", function(acts, kin) acts.parent = function() kin.a:Hide() kin.a:Show() end end)
order("childHidesParent", function(acts, kin) acts.first = function() kin.p:Hide() end end)
order("childHideShowsParent", function(acts, kin) acts.first = function() kin.p:Hide() kin.p:Show() end end)
order("childHidesNext", function(acts, kin) acts.first = function() kin.b:Hide() end end)
order("outsideHideShow", function() end, function(kin, add) kin.p:Show() add("shown") kin.p:Hide() add("hidden") kin.p:Show() end)
order("reparent", function() end, function(kin, add)
    local hidden = CreateFrame("Frame", nil, UIParent) hidden:Hide()
    kin.p:Show() add("shown") kin.a:SetParent(hidden) add("away") kin.a:SetParent(kin.p) add("back")
end)
-- The template's OnLoad (CTProbeWidgets.xml) calls this while CreateFrame still runs.
local building
function CTProbeWidgetsBuild(self, event) if building then building(self, event) end end
for id, act in pairs({ plain = function() end, hide = function(f) f:Hide() end, hideShow = function(f) f:Hide() f:Show() end }) do
    step("order.load." .. id, function()
        local log, add = recorder()
        building = function(self, event)
            add("template", event, self:IsShown(), self:IsVisible())
            if event == "load" then act(self) add("loaded") end
        end
        local f = CreateFrame("Frame", nil, UIParent, "CTProbeWidgetsBuildTemplate")
        add("made", f:IsShown())
        return log, function() building = nil return function() f:Hide() end end
    end, 3)
end

-- Where a scroll child is (#1061 session): its rectangle less the scroll frame's, at once and on a later frame.
local function scrolled(id, setup)
    step("scroll." .. id, function()
        local r, s, c = {}, CreateFrame("ScrollFrame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
        s:SetSize(100, 50) s:SetPoint("CENTER") s:SetAlpha(0)
        c:SetSize(100, 200)
        local function read(when)
            local l, t, sl, st = c:GetLeft(), c:GetTop(), s:GetLeft(), s:GetTop()
            r[when] = { x = l and sl and math.floor((l - sl) * 100 + 0.5) / 100 or "nil", y = t and st and math.floor((t - st) * 100 + 0.5) / 100 or "nil",
                points = c:GetNumPoints(), range = math.floor((s:GetVerticalScrollRange() or 0) + 0.5), scroll = s:GetVerticalScroll(),
                parent = c:GetParent() == s }
        end
        setup(s, c, read)
        read("atOnce")
        return r, function() read("later") return function() s:Hide() end end
    end, 3)
end
scrolled("plain", function(s, c) s:SetScrollChild(c) end)
scrolled("vertical", function(s, c, read) s:SetScrollChild(c) read("before") s:SetVerticalScroll(30) end)
scrolled("horizontal", function(s, c) c:SetSize(300, 50) s:SetScrollChild(c) s:SetHorizontalScroll(20) end)
scrolled("ownAnchor", function(s, c) c:SetPoint("TOPLEFT", s, "TOPLEFT", 5, -7) s:SetScrollChild(c) s:SetVerticalScroll(30) end)
scrolled("anchorAfter", function(s, c) s:SetScrollChild(c) c:ClearAllPoints() c:SetPoint("TOPLEFT", s, "TOPLEFT", 5, -7) end)
scrolled("scaled", function(s, c) c:SetScale(0.5) s:SetScrollChild(c) s:SetVerticalScroll(30) end)
scrolled("beyondRange", function(s, c) s:SetScrollChild(c) s:SetVerticalScroll(500) end)

step("client", function()
    local r = { atLeast = {}, atMost = {} }
    for i = 0, 12 do
        if ClassicExpansionAtLeast then r.atLeast[i + 1] = tostring(ClassicExpansionAtLeast(i)) end
        if ClassicExpansionAtMost then r.atMost[i + 1] = tostring(ClassicExpansionAtMost(i)) end
    end
    for _, fn in ipairs({ "GetClassicExpansionLevel", "GetExpansionLevel", "GetServerExpansionLevel", "GetQuestGreenRange", "C_QuestLog.GetTrivialRange" }) do
        local f = resolve(fn)
        if type(f) == "function" then local ok, v = pcall(f) r[fn] = ok and tostring(v) or "error" else r[fn] = "missing" end
    end
    if UnitQuestTrivialLevelRange then r.trivial = tostring(UnitQuestTrivialLevelRange("player")) end
    r.level = UnitLevel("player")
    r.chat = {}
    for i = 1, 10 do
        local f = _G["ChatFrame" .. i]
        if f then
            r.chat[i] = { max = f.GetMaxLines and f:GetMaxLines() or false,
                buffer = type(f.historyBuffer) == "table" and f.historyBuffer.maxElements or false }
        end
    end
    local icon = resolve("TargetFrameSpellBar.Icon")
    if icon then
        local ok, p, rel, rp, x, y = pcall(icon.GetPoint, icon, 1)
        r.spellIcon = ok and { tostring(p), name(rel), tostring(rp), x or 0, y or 0 } or "error"
    end
    if strlenutf8 then r.strlenutf8 = { strlenutf8("abc"), strlenutf8("\195\169") } end
    return r
end)

-- One step at a time: run it, wait its frames, run its second half, wait again, clean up.
local driver = CreateFrame("Frame")
local index, current, waiting, running = 0, nil, 0, false
local function finish()
    running = false
    out.done = true
    local v, b, _, toc = GetBuildInfo()
    out.build, out.toc = tostring(v) .. "." .. tostring(b), toc
    CTProbeWidgetsDB = type(CTProbeWidgetsDB) == "table" and CTProbeWidgetsDB or {}
    CTProbeWidgetsDB[out.build] = out
    local failed = 0
    for _ in pairs(out.errors) do failed = failed + 1 end
    print(("|cff33ff99CTProbeWidgets|r: done, %d checks, %d failed. Type /reload now to save."):format(#steps, failed))
end
driver:SetScript("OnUpdate", function()
    frameNo = frameNo + 1
    if not running then return end
    if waiting > 0 then waiting = waiting - 1 return end
    if current then
        local s = current
        if s.later then
            local ok, clean = pcall(s.later)
            if not ok then out.errors[s.id] = tostring(clean) end
            s.later, s.clean, waiting = nil, ok and clean or nil, s.frames
            return
        end
        if s.clean then pcall(s.clean) end
        current = nil
        return
    end
    index = index + 1
    local s = steps[index]
    if not s then finish() return end
    local ok, result, later = pcall(s.fn)
    if ok then out.results[s.id], s.later = result, later else out.errors[s.id] = tostring(result) end
    current, waiting = s, s.frames
end)
local function start()
    if running or out.done then return end
    if InCombatLockdown() then
        print("|cff33ff99CTProbeWidgets|r: waiting for combat to end.")
        driver:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    print("|cff33ff99CTProbeWidgets|r: running for a few seconds.")
    running = true
end
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" then
        if arg == "CTProbeWidgets" then snapshot("addonLoaded") self:UnregisterEvent("ADDON_LOADED") end
    elseif event == "PLAYER_LOGIN" then snapshot("login")
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        snapshot("world")
        C_Timer.After(5, function() snapshot("world5") start() end)
    else self:UnregisterEvent(event) start() end
end)
