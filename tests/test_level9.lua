-- Offline level 9: answers that changed from level 8, each gated on level 9 unless it is a fix. Each test runs a hook at level 9
-- and, where an answer changed, at level 8 to show the old answer stays.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local Runner = dofile("tools/entry_runner.lua")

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
    local _, r = ok(9, function() return C_Container.GetContainerNumSlots(0) end)
    local found
    for _, e in ipairs(r.emptyCalls or {}) do if e.name == "C_Container.GetContainerNumSlots" then found = e end end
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
    T.eq(ok(8, f), "returned [x of 3, r r, b%a, 1-p, 2]")
    T.raises(function() H.gameFormat("%3$s", 1, 2) end, "bad argument #4 to 'format' (no value)")
end)

test("debugstack gives the game's Interface/AddOns/<Folder>/<file> path for the addon's file", function()
    local f = function() return L9StackLine, L9StackFormat end
    local d = ok(9, f, FX .. "L9Stack/L9Stack_Vanilla.toc")
    T.ok(d:find("[Interface/AddOns/L9Stack/Stack.lua]:1:", 1, true), d)
    T.ok(d:find("b a", 1, true), d)
    T.ok(ok(8, f, FX .. "L9Stack/L9Stack_Vanilla.toc"):find("[Interface/AddOns/L9Stack/Stack.lua]:1:", 1, true))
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
        T.eq(n, 2, text)
        T.ok(text:find("CTNoSuchTemplate", 1, true) and text:find("CTOtherMissing", 1, true) and not text:find("ChatConfig", 1, true), text)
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

finish()
