-- Offline level 9: regressions found by re-testing real addons.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local withMeasured, J, withState, REC, tmpTree, final = W.withMeasured, W.J, W.withState, W.REC, W.tmpTree, W.final

-- === feat/bar-forever-last: a measured value replaces a typed or chosen default, and the macro icons, console commands, trait export, scrapping, account bind and criteria are modeled ===
local MV18 = "tests/fixtures/measured-values-v18.json"

test("feat/bar-forever-last: a measured value replaces a chosen constant or a chosen nothing of a state family, also an answer of no values; level 8 keeps its answer", function()
    withMeasured(MV18)
    local function f(ctx, st)
        local exact = 0
        local previous = st.onMeasured
        st.onMeasured = function(path, kind, ...)
            if path == "GetUnitPowerBarInfoByID" and kind == "exact" then exact = exact + 1 end
            if previous then previous(path, kind, ...) end
        end
        local idle = select("#", GetUnitPowerBarInfoByID(1))
        ctx.character({ stats = { powerBars = { [1] = { info = { minPower = 15 } } } } })
        local bar = GetUnitPowerBarInfoByID(1)
        st.onMeasured = previous
        return J(C_Item.IsCosmeticItem(6948), (C_QuestLog.GetQuestTagInfo(1) or {}).tagName, idle, exact, bar.minPower,
            st.installedFrom["C_Item.IsCosmeticItem"], st.installedFrom["C_QuestLog.GetQuestTagInfo"], st.installedFrom["GetUnitPowerBarInfoByID"])
    end
    T.eq(withState(9, f, FOREVER), "returned [true|Fixture Tag|0|1|15|measured-values|measured-values|character-state]")
    T.eq(withState(8, function() return J(C_Item.IsCosmeticItem(6948), (C_QuestLog.GetQuestTagInfo(1))) end, FOREVER), "returned [nil|nil]")
end)

test("feat/bar-forever-last: a state model keeps its answer when a recording names it", function()
    withMeasured(MV18)
    T.eq(withState(9, function(_, st) return J(st.installedFrom.UnitArmor) end, FOREVER), "returned [character-state]")
end)

test("feat/bar-forever-last: the macro icon pickers fill the table in measured picker order", function()
    local function f()
        local spells, items = GetMacroIcons({}), GetMacroItemIcons({})
        local t = { 1 }
        GetMacroIcons(t)
        return J(#spells, #items, type(spells[1]), spells[1], t[1], t[2] == spells[1], GetMacroIcons(nil))
    end
    T.eq(final(f, FOREVER), "returned [2688|25038|number|236285|1|true|nil]")
    T.eq(withState(8, function() return J(GetMacroIcons({})) end, FOREVER), "returned []")
end)

test("client runtime: unanswered display data remains visible in the report", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        local function check(name, f)
            local _, result = ok(9, f, toc)
            for _, row in ipairs(result.emptyCalls or {}) do
                if row.name == name and row.defaulted then return end
            end
            error("missing fallback for " .. name)
        end
        check("C_CurrencyInfo.GetCoinIcon", function() return C_CurrencyInfo.GetCoinIcon(100) end)
        if toc == FOREVER then check("GetItemLevelColor", function() return GetItemLevelColor() end) end
    end
end)

test("client runtime: console edits use the CVar store and reject unsupported commands", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function(ctx)
            C_CVar.RegisterCVar("ExampleSwitch", "0")
            local changed = ConsoleExec("SET ExampleSwitch 1", true)
            local read = GetCVar("ExampleSwitch")
            local unknown = ConsoleExec("NotARealCommand 44")
            local direct = ConsoleExec("ExampleSwitch 0")
            local reload = ConsoleExec("reloadUI")
            return J(changed, read, direct, GetCVar("ExampleSwitch"), unknown, GetCVar("NotARealCommand"),
                reload, ctx.state().reloadRequested, ConsoleExec("ExampleSwitch 1; reloadUI"), GetCVar("ExampleSwitch"))
        end, toc), "returned [true|1|true|0|false|nil|true|true|false|0]")
    end
end)

for _, client in ipairs({ "era", "forever" }) do
    test("client runtime #639: " .. client .. " console output, settings, and logging", function()
        T.finally(H.snapshot())
        local st = H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local events = {}
        st.fireEvent = function(...) events[#events + 1] = { ... } end

        T.eq(ConsoleGetFontHeight(), 14)
        ConsoleSetFontHeight(18)
        ConsoleSetFontHeight(18)
        T.eq(ConsoleGetFontHeight(), 18)
        SetConsoleKey("F9")
        T.eq(st.consoleKey, "F9")

        local text = "reloadUI"
        T.eq(ConsoleEcho(text, true, "> "), true)
        T.same(st.consoleHistory, { text })
        T.eq(st.reloadRequested, nil)
        ConsolePrintAllMatchingCommands("WHOIS")
        local colors = Enum.ConsoleColorType
        T.same(events, {
            { "CONSOLE_FONT_SIZE_CHANGED" },
            { "CONSOLE_MESSAGE", "> " .. text, colors.EchoColor },
            { "CONSOLE_MESSAGE", "whois", colors.DefaultColor },
        })

        if client == "forever" then
            local console = CreateFrame("Frame")
            H.stub(_G, "DeveloperConsole", console)
            console:Hide()
            T.eq(ConsoleIsActive(), false)
            console:Show()
            T.eq(ConsoleIsActive(), true)
        end

        local priority = Enum.LogPriority
        C_Log.LogMessage("normal")
        C_Log.LogErrorMessage("error")
        C_Log.LogWarningMessage("warning")
        C_Log.LogMessageWithPriority(priority.Debug, "debug")
        T.same(st.consoleLog, {
            { priority = priority.Normal, message = "normal" },
            { priority = priority.Error, message = "error" },
            { priority = priority.Warning, message = "warning" },
            { priority = priority.Debug, message = "debug" },
        })
        T.same(events[4], { "CONSOLE_LOG", "normal" })
    end)

    test("client runtime #639: " .. client .. " error callstack height can be set and cleared", function()
        T.finally(H.snapshot())
        H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local function inner()
            local height = GetCallstackHeight()
            return height
        end
        local outerHeight = GetCallstackHeight()
        local innerHeight = inner()
        T.eq(innerHeight, outerHeight + 1)
        T.eq(GetErrorCallstackHeight(), nil)
        SetErrorCallstackHeight(outerHeight)
        T.eq(GetErrorCallstackHeight(), outerHeight)
        SetErrorCallstackHeight(nil)
        T.eq(GetErrorCallstackHeight(), nil)
    end)
end

test("client runtime: Era translates static constants from a fresh census snapshot", function()
    T.eq(ok(9, function()
        local a, b = { other = 7 }, {}
        RegisterStaticConstants(a)
        a.Chat = 99
        RegisterStaticConstants(b)
        return J(a.other, b.Chat, b.STATIC_CONSTANTS, b.Movement, b.Spell)
    end, ERA), "returned [7|4|0|5|6]")
end)

test("client runtime: Era class constructors, inherited mixins and identity share one root", function()
    T.eq(ok(9, function()
        local base = class("Base")
        function base:initialize(v) self.value = v end
        local feature = { static = { flag = 7 }, get = function(self) return self.value end }
        base:include(feature)
        local child = class("Child", base)
        local o = child(4)
        return J(o:get(), child.flag, instanceOf(base, o), instanceOf(Object, o), subclassOf(base, child),
            subclassOf(base, base), includes(feature, child), tostring(o))
    end, ERA), "returned [4|7|true|true|true|false|true|instance of class Child]")
end)

test("client runtime: local diagnostics only inspect addon code and omit host objects", function()
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(ok(9, function()
            local probe = assert(loadstring([[
                local amount, ready, callback = 17, false, function() end
                local locals = debuglocals(1, true)
                return locals, debuglocals(2, true)
            ]], "@Interface/AddOns/LocalFixture/Probe.lua"))
            local text, host = probe()
            return J(text:find("amount = 17", 1, true) ~= nil, text:find("ready = false", 1, true) ~= nil,
                text:find("callback", 1, true) == nil, host == nil, debuglocals(999) == nil)
        end, toc), "returned [true|true|true|true|true]")
    end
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

test("level 9 (#418): the console commands hold the measured non-CVar commands with their category and help, and a measured CVar its own", function()
    local function f()
        local by = {}
        for _, e in ipairs(ConsoleGetAllCommands()) do by[e.command:lower()] = e end
        local w, c = by.whois, by.combatwarningsenabled
        return J(w and w.commandType, w and w.category, w and w.help, c and c.commandType, c and c.category, c and c.help)
    end
    T.eq(final(f, ERA), "returned [1|0|Ask the server to do an account/real name lookup on a character name|0|4|If set, enables combat warning UI functionality such as the boss timeline or warnings displays]")
    T.eq(final(function() return J(ConsoleGetAllCommands()[1] ~= nil, (function() for _, e in ipairs(ConsoleGetAllCommands()) do if e.command == "whois" then return e.help end end end)()) end, FOREVER),
        "returned [true|Ask the server to do an account/real name lookup on a character name]")
    T.eq(withState(8, function() for _, e in ipairs(ConsoleGetAllCommands() or {}) do if e.command == "whois" then return "found" end end return "none" end, ERA), "returned [none]")
    -- The rows of each client's file join the census list: 60 commands of type 1, in place by name, and a CVar outside the sample keeps the default category.
    local function g()
        C_CVar.SetCVar("zzFixtureCVar", "1")
        local list = ConsoleGetAllCommands()
        local commands, sorted, idx, by = 0, true, {}, {}
        for i, e in ipairs(list) do
            if e.commandType == 1 then commands = commands + 1 end
            if i > 1 and e.command:lower() < list[i - 1].command:lower() then sorted = false end
            idx[e.command:lower()] = i
            by[e.command:lower()] = e
        end
        local z = by.zzfixturecvar
        local d3d = by.d3d11
        local whois = idx.whois
        local between = whois and whois > 1 and whois < #list and list[whois - 1].command:lower() < "whois" and "whois" < list[whois + 1].command:lower()
        return J(commands, sorted, between, z.category == Enum.ConsoleCategory.Default, z.help, z.commandType, d3d and d3d.commandType, d3d and d3d.category, by.texturefilteringmode.category, by["repeat"].category)
    end
    T.eq(final(g, ERA), "returned [74|true|true|true||0|1|1|1|2]")
    T.eq(final(g, FOREVER), "returned [77|true|true|true||0|1|1|1|2]")
end)

test("feat/bar-forever-last: the trait export string is empty for no config and the layout of Blizzard's export for a config", function()
    T.eq(final(function(ctx, st)
        local none = C_Traits.GenerateImportString(1)
        st.character.state().traits = { configs = { [7] = { specID = 0, treeIDs = { 5 } }, [8] = { specID = 0, treeIDs = { 5 } } }, trees = { [5] = { nodes = { 11 } } },
            nodes = { [11] = { ranksPurchased = 1, maxRanks = 1 } } }
        local full = C_Traits.GenerateImportString(7)
        st.character.state().traits.nodes[11] = { ranksPurchased = 2, maxRanks = 3 }
        local partial = C_Traits.GenerateImportString(8)
        st.character.state().traits.nodes[11] = { ranksPurchased = 0, activeRank = 1, maxRanks = 1 }
        local granted = C_Traits.GenerateImportString(7)
        st.character.state().traits.nodes[11] = {}
        return J(none == "", full, partial, granted, C_Traits.GenerateImportString(7))
    end, FOREVER), "returned [true|C" .. ("A"):rep(24) .. "M|C" .. ("A"):rep(24) .. "cB|C" .. ("A"):rep(24) .. "E|C" .. ("A"):rep(24) .. "A]")
end)

test("feat/bar-forever-last: scrapping and account bind answer for a bag item by the state and the item record, never for a worn or empty place", function()
    T.eq(final(function(ctx, st)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 2589, count = 1 } } } } })
        local bag, empty, worn = ItemLocation:CreateFromBagAndSlot(0, 1), ItemLocation:CreateFromBagAndSlot(0, 2), ItemLocation:CreateFromEquipmentSlot(1)
        local idle = J(C_Item.CanScrapItem(bag), C_Item.IsBoundToAccountUntilEquip(bag))
        st.character.state().scrapping = { items = { [2589] = true } }
        local scrap = J(C_Item.CanScrapItem(bag), C_Item.CanScrapItem(empty), C_Item.CanScrapItem(worn), C_Item.CanScrapItem(nil))
        local real = C_Item.GetItemInfo
        C_Item.GetItemInfo = function() return "n", "l", 1, 1, 1, "t", "s", 1, "", 1, 1, 0, 0, Enum.ItemBind.ToBnetAccountUntilEquipped end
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
local loaded = package.loaded -- the addon under test does not see package
local function f()
local before = loaded["checkthat.testWork"].rectsComputed -- counted in the hook: building the client computes its own frames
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
local left, right = prev:GetLeft(), prev:GetRight()
return left, right, loaded["checkthat.testWork"].rectsComputed - before
end
-- The work is counted in rectangles computed (tests/fake_widgetstate.lua), not in seconds, so the result does not depend on the machine: one for each frame
-- of the chain (23 of them), where reading every path took 2^22 steps.
local got = ok(9, f, nil, {}) -- its own client in this process, so the counter is ours
local computed = tonumber(got:match("^returned %[0, 100, (%d+)%]$"))
T.ok(computed, got)
T.ok(computed < 100, "two anchors to the same frame are read once, not once for each path (22 levels): " .. computed .. " rectangles computed")
T.ok(computed >= 22, "the hook computed the chain: " .. computed)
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
-- Blizzard's Lua counts for its caller: free for the fake client, charged to an addon.
local util = assert(loadstring("return function() for _ = 1, 20000 do local x = 1 end end", "@Interface/AddOns/Blizzard_X/Util.lua"))()
local fake = assert(loadstring("local util = ... return function() for _ = 1, 20 do util() end return true end", "@tests/fake_x.lua"))(util)
local addon = assert(loadstring("local util = ... return function() for _ = 1, 20 do util() end return true end", "@MyAddon/Core.lua"))(util)
T.ok(H.budgeted(70000, fake), "Blizzard code the fake client calls: runs")
T.ok(not H.budgeted(70000, addon), "Blizzard code the addon calls: trips")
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
    local function binding(ctx, st)
        return J(st.installedFrom.GetBindingName, GetBindingName("player"), GetBindingName("TOGGLEBACKPACK") == "xxxxxx")
    end
    T.eq(withState(9, binding, ERA, nil, false), "returned [measured-values|xxxxxx|false]")
    if H.uiSourceDir("era") then
        T.eq(withState(9, binding, ERA), "returned [blizzard-ui|player|false]")
    end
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

-- fix/perf-review: the big recordings are decoded on the first call that needs them, which often comes inside an addon's handler. The decode
-- is the fake client's work: it runs off the addon's script budget (a forever items file costs more than H.DEFAULT_BUDGET to decode).
test("fix/perf-review: the first item or spell call inside a budgeted handler decodes the recordings off the addon's budget (forever)", function()
    withRealData()
    H.stub(package.loaded, "checkthat.harvestCache", {}) -- a fresh process: nothing decoded yet
    local calls = {
        function() return (C_Item.GetItemInfo(19019)) end,
        function() return tostring(C_Spell.IsSpellPassive(116)) .. "/" .. tostring(C_Spell.GetSpellDescription(116)):sub(1, 8) end,
    }
    for i, call in ipairs(calls) do
        package.loaded["checkthat.harvestCache"] = {}
        local got, after
        local r = Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "t" }, { hook = "u" } } }, { hooks = {
            t = function(ctx)
                local f = CreateFrame("Frame"); f:RegisterEvent("BAG_UPDATE")
                f:SetScript("OnEvent", function()
                    got = call()
                    local n = 0
                    for k = 1, 1000 do n = n + #tostring(k) end
                    after = n
                end)
                ctx.fire("BAG_UPDATE", 0)
                return J(got, after)
            end,
            u = function() return call() end } })
        local s1, s2 = r.steps[1], r.steps[2]
        T.ok(s1.ok, i .. ": " .. tostring(s1.detail))
        T.ok(s2.ok, i .. ": " .. tostring(s2.detail))
        local later = tostring(s2.detail):match("^returned %[(.*)%]$")
        T.ok(later and later ~= "" and later ~= "nil" and later ~= "false/", i .. ": the recorded answer: " .. tostring(s2.detail))
        T.eq(s1.detail, "returned [" .. tostring(later) .. "|2893]", i .. ": the handler got the recorded answer and finished")
    end
end)

local function bigItems(n, extra)
    local rows = {}
    for id = 1, n do rows[#rows + 1] = ('"%d":{"name":"Thing %d","quality":2}'):format(id, id) end
    return '{"format":1' .. (extra or "") .. ',"items":{' .. table.concat(rows, ",") .. '}}'
end

test("fix/perf-review: a recording whose decode failed is decoded again on the next read, not kept empty", function()
    local dir = tmpTree({ ["retryclient-spells.json"] = '{"spells":{"1":{"name":"S"}}}', ["retryclient-items.json"] = bigItems(3000),
        ["retryclient-atlases.json"] = '{"atlases":{"a":{"file":"x"}}}',
        ["retryclient-spellflags.json"] = '{"spellflags":{' .. bigItems(3000):match('"items":{(.*)}}$') .. '}}' })
    T.finally(function() os.execute("rm -rf " .. dir) end)
    H.stub(package.loaded, "checkthat.recordedBundled", false)
    local data, rec = H.harvestData("retryclient", { dir }), H.recordedData("retryclient", { dir })
    T.ok(data and rec, "both read")
    -- As before the fix: the decode charged to the script, which a small budget stops inside the decode.
    local real = H.offBudget
    T.finally(function() H.offBudget = real end)
    H.offBudget = function(fn, ...) return fn(...) end
    local _, item = H.budgeted(2000, function() return data.items[2] end)
    local _, flag = H.budgeted(2000, function() return rec.spellflags[2] end)
    H.offBudget = real
    T.eq(item, nil, "the items decode ran out of the budget")
    T.eq(flag, nil, "the spell flags decode ran out of the budget")
    T.eq((data.items[2] or {}).name, "Thing 2", "the items file is decoded again")
    T.eq((rec.spellflags[2] or {}).name, "Thing 2", "the spell flags file is decoded again")
    -- with the fix, the same small budget is not charged for the decode at all
    local fresh = tmpTree({ ["retry2-spells.json"] = '{"spells":{"1":{"name":"S"}}}', ["retry2-items.json"] = bigItems(3000) })
    T.finally(function() os.execute("rm -rf " .. fresh) end)
    local d2 = H.harvestData("retry2", { fresh })
    local ok2, item = H.budgeted(2000, function() return d2.items[3] end)
    T.ok(ok2, tostring(item))
    T.eq(item and item.name, "Thing 3")
end)

test("fix/perf-review: whether a recording has a key reads only its top-level keys, not a key of the same name inside an entry", function()
    T.eq(H.topLevelHas('{"items":{"5":{"instant":{"n":1}}}}', "instant"), false, "an item row's instant")
    T.eq(H.topLevelHas('{"items":{},"instant":{"5":{"n":1}}}', "instant"), true)
    T.eq(H.topLevelHas('{"instant" : [ ] , "x":1}', "instant"), false, "an empty list")
    T.eq(H.topLevelHas('{"s":"\\"instant\\":{1}","n":{"instant":[1]}}', "instant"), false, "inside a string and an entry")
    T.eq(H.topLevelHas('{"s":"a\\\\","instant":[1]}', "instant"), true, "after a string that ends in an escaped backslash")
    T.eq(H.topLevelHas('{"instant":"text"}', "instant"), false, "not an object or a list")
    H.stub(package.loaded, "checkthat.recordedBundled", false)
    local dir = tmpTree({ ["hasone-atlases.json"] = '{"atlases":{"a":{"file":"x"}}}', ["hasone-items.json"] = '{"items":{"5":{"instant":{"n":1}}}}',
        ["hastwo-atlases.json"] = '{"atlases":{"a":{"file":"x"}}}', ["hastwo-items.json"] = '{"items":{},"instant":{"5":{"n":1}}}' })
    T.finally(function() os.execute("rm -rf " .. dir) end)
    T.eq(H.dataHas(H.recordedData("hasone", { dir }), "instant"), false, "only per-item instant rows")
    T.eq(H.dataHas(H.recordedData("hastwo", { dir }), "instant"), true, "a top-level instant")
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
        return table.concat({ idle, defined, click, J(noMod), after, J(cleared, GetBindingAction("F5"), GetCurrentBindingSet()) }, "#")
    end
    T.eq(ok(9, script, ERA), "returned [nil||nil||0#ACTIONBUTTON1|1|1|ACTIONBUTTON1|ACTIONBAR|1#ACTIONBUTTON1|nil#nil#|CLICK MyButton:RightButton||ACTIONBUTTON2|SHIFT-BUTTON1|ACTIONBUTTON1|ACTIONBAR|SHIFT-BUTTON1#|CLICK MyButton:RightButton|2]")
end)

-- fix/fake-client-bugs: five correctness and isolation fixes in the level 9 fake client.
test("fix/fake-client-bugs: C_XMLUtil.GetTemplateInfo returns keyValues from XML template entries", function()
    local dir = tmpTree({
        ["KvAddon.toc"] = "## Interface: 120000\n## Title: KvAddon\nKv.xml\n",
        ["Kv.xml"] = [[<Ui><Frame name="KvTpl" virtual="true"><Size x="40" y="20"/><KeyValues><KeyValue key="pad" value="8" type="number"/></KeyValues></Frame></Ui>]],
    })
    T.finally(function() os.execute("rm -rf " .. dir) end)
    local out = Runner.run({ toc = dir .. "/KvAddon.toc", client = "forever", level = 9, steps = { { hook = "t" } } }, {
        hooks = { t = function()
            local matches = 0
            for _, row in ipairs(C_XMLUtil.GetTemplates()) do
                if row.name == "KvTpl" and row.type == "Frame" then matches = matches + 1 end
            end
            assert(matches == 1, "XML template must be listed exactly once")
            local info = C_XMLUtil.GetTemplateInfo("KvTpl")
            local kv = info and info.keyValues and info.keyValues[1]
            return J(info and info.type, info and info.width, info and info.height, kv and kv.key, kv and kv.value, kv and kv.type)
        end },
    })
    T.eq(out.ok, true, out.steps[1] and out.steps[1].detail)
    T.eq(out.steps[1].detail, "returned [Frame|40|20|pad|8|number]")
end)

test("fix/fake-client-bugs: Era selects quests by index and Forever selects quests by ID", function()
    local function seed(ctx)
        ctx.character({ quests = { { id = 101, title = "First", rewardMoney = 111 }, { id = 202, title = "Second", rewardMoney = 222 } } })
    end
    T.eq(ok(9, function(ctx)
        seed(ctx)
        SelectQuestLogEntry(2)
        return J(GetQuestLogSelection(), GetQuestLogSelectedID(), GetQuestLogRewardMoney())
    end, ERA), "returned [2|202|222]")
    T.eq(ok(9, function(ctx)
        seed(ctx)
        C_QuestLog.SetSelectedQuest(101)
        local first = GetQuestLogRewardMoney()
        C_QuestLog.SetSelectedQuest(202)
        local second = GetQuestLogRewardMoney()
        C_QuestLog.AbandonQuest()
        return J(first, second, C_QuestLog.GetSelectedQuest(), C_QuestLog.IsOnQuest(101), C_QuestLog.IsOnQuest(202))
    end, FOREVER), "returned [111|222|0|true|false]")
end)

test("fix/fake-client-bugs: AcceptQuest and ConfirmAcceptQuest fire QUEST_ACCEPTED with 2 args on Era and 1 on Forever", function()
    local function runFor(toc)
        local charState
        local out = Runner.run({ toc = toc, level = 9, steps = { { hook = "t" } } }, {
            prepare = function(_, st) charState = st.character.state() end,
            hooks = { t = function(ctx)
                local got = {}
                local f = CreateFrame("Frame")
                f:RegisterEvent("QUEST_ACCEPTED")
                f:SetScript("OnEvent", function(_, _, a, b)
                    got[#got + 1] = tostring(a) .. ":" .. tostring(b)
                end)
                ctx.character({ questgiver = { available = { { id = 301, title = "Giver" } } } })
                charState.sharedQuest = { id = 302, title = "Shared" }
                SelectAvailableQuest(1)
                AcceptQuest()
                ConfirmAcceptQuest()
                return table.concat(got, ",")
            end },
        })
        T.eq(out.ok, true, out.steps[1] and out.steps[1].detail)
        return out.steps[1].detail
    end
    T.eq(runFor(ERA), "returned [1:301,2:302]")
    T.eq(runFor(FOREVER), "returned [301:nil,302:nil]")
end)

test("fix/fake-client-bugs: fake_widgetstate resets keyboard focus across fake-client reloads", function()
    local out = Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "focus" }, { reload = true }, { hook = "check" } } }, {
        hooks = {
            focus = function()
                local eb = CreateFrame("EditBox", "FocusLeakBox", UIParent)
                eb:SetFocus()
                return eb:HasFocus() and GetCurrentKeyBoardFocus() == eb
            end,
            check = function()
                return GetCurrentKeyBoardFocus() == nil
            end,
        },
    })
    T.eq(out.ok, true, out.steps[3] and out.steps[3].detail)
    T.eq(out.steps[1].detail, "returned [true]")
    T.eq(out.steps[3].detail, "returned [true]")
end)

test("fix/fake-client-bugs: entry_runner rejects spec.state below level 9 and restores globals when replayState throws", function()
    local low = Runner.run({ toc = FOREVER, level = 8, state = { combat = true }, steps = {} })
    T.eq(low.ok, false)
    T.ok((low.steps[1].detail or ""):find("state needs offline level 9", 1, true), low.steps[1].detail)

    local hadCreateFrame = rawget(_G, "CreateFrame")
    local bad = Runner.run({ toc = FOREVER, level = 9, state = { character = { guild = {} } }, steps = {} })
    T.eq(bad.ok, false)
    T.ok((bad.steps[1].detail or ""):find("guild", 1, true), bad.steps[1].detail)
    T.eq(rawget(_G, "CreateFrame"), hadCreateFrame, "globals restored after replayState error")
end)

test("feat/phase1-offline-speed-strict: lazyHas persists across harness reloads so Run 2 does not decode items/spellflags", function()
    -- Reset harvestCache and lazyHas so we measure a clean two-run sequence.
    local savedHarvest = package.loaded["checkthat.harvestCache"]
    local savedLazy = package.loaded["checkthat.lazyHas"]
    package.loaded["checkthat.harvestCache"] = {}
    package.loaded["checkthat.lazyHas"] = setmetatable({}, { __mode = "k" })
    T.finally(function()
        package.loaded["checkthat.harvestCache"] = savedHarvest
        package.loaded["checkthat.lazyHas"] = savedLazy
    end)
    local r1 = Runner.run({ toc = ERA, level = 9, steps = { { hook = "noop" } } }, { hooks = { noop = function() return true end } })
    local r2 = Runner.run({ toc = ERA, level = 9, steps = { { hook = "noop" } } }, { hooks = { noop = function() return true end } })
    T.eq(r1.ok, true)
    T.eq(r2.ok, true)
    local hc = package.loaded["checkthat.harvestCache"]
    local decodedItems, decodedSpellflags = false, false
    for k in pairs(hc) do
        if type(k) == "string" and k:find("^recorded\0") then
            if k:find("era-items.json", 1, true) then decodedItems = true end
            if k:find("era-spellflags.json", 1, true) then decodedSpellflags = true end
        end
    end
    T.eq(decodedItems, false, "era-items.json stays undecoded when no item API is called across two runs")
    T.eq(decodedSpellflags, false, "era-spellflags.json stays undecoded when no spellflag API is called across two runs")
end)

test("feat/phase1-offline-speed-strict: failOnError fails when an error reaches the error handler (#411)", function()
    local hooks = {
        boom = function()
            pcall(geterrorhandler(), "handler boom")
            return true
        end,
    }
    local warnOnly = Runner.run({ toc = ERA, level = 9, steps = { { hook = "boom" } } }, { hooks = hooks })
    T.eq(warnOnly.ok, true, "without failOnError the error is warning-only")
    T.ok(#(warnOnly.handledErrors or {}) >= 1, "handledErrors records the error")
    T.ok((warnOnly.handledErrors[1].message or ""):find("handler boom", 1, true), warnOnly.handledErrors[1].message)

    local strict = Runner.run({ toc = ERA, level = 9, steps = { { hook = "boom" } } }, { hooks = hooks, failOnError = true })
    T.eq(strict.ok, false, "with failOnError the run fails")
    local sawDetail = false
    for _, s in ipairs(strict.steps) do
        if not s.ok and (s.detail or ""):find("handler boom", 1, true) then sawDetail = true end
    end
    T.eq(sawDetail, true, "failing step detail names the handled error")
end)

test("fix/offline-installed-addon-gaps: SetAtlas(nil), synthesized item link/icon, UnitName Forever, CallMethod, restrictions, and Settings layout", function()
    local outFor = Runner.run({ toc = FOREVER, level = 9, uncachedItems = { 987654 }, recordings = REC.recordings, steps = { { hook = "check" } } }, {
        hooks = {
            check = function(ctx)
                -- Texture:SetAtlas(nil) clears atlas without calling C_Texture.GetAtlasInfo(nil) (which raises at level 9)
                local f = CreateFrame("Frame")
                local tex = f:CreateTexture()
                tex:SetAtlas("Fixture-Icon")
                tex:SetAtlas(nil)
                local afterNil = tex:GetAtlas()
                tex:SetAtlas("")
                local afterEmpty = tex:GetAtlas()
                -- Synthesized item load gives name, Forever |cnIQ1: link, and icon
                local item = Item:CreateFromItemID(987654)
                local gotName, gotLink, gotIcon
                item:ContinueOnItemLoad(function()
                    gotName = item:GetItemName()
                    gotLink = item:GetItemLink()
                    gotIcon = item:GetItemIcon()
                end)
                ctx.advance(0)
                -- Forever UnitName("player") returns name and normalized realm (unmeasured, chosen; matches UnitNameUnmodified gap U7)
                local uname, urealm = UnitName("player")
                -- C_RestrictedActions.GetAddOnRestrictionState returns Inactive (0)
                local rstate = C_RestrictedActions.GetAddOnRestrictionState(0)
                -- Handle:CallMethod invokes method on underlying frame, scrubs non-primitive args (e.g. handles) to nil, and returns 0 values
                local calledWith, scrubbedHandle, retCount
                local h = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
                function h:OnPing(v, argFrame)
                    calledWith = v
                    scrubbedHandle = (argFrame == nil)
                    return "ignored"
                end
                h:Execute([[
                    local n = select("#", self:CallMethod("OnPing", 42, self))
                    self:SetAttribute("retCount", n)
                ]])
                retCount = h:GetAttribute("retCount")
                -- Modeled helpers: CreateVerticalLayout, Settings.GetValue, ProxySettingMixin.Init, SettingsListMixin.OnLoad,
                -- table.freeze, GameTooltip_OnLoad, GameTooltipUnitHealthBarMixin.OnLoad
                local layout = CreateVerticalLayout()
                local cat = Settings.RegisterVerticalLayoutCategory("TestCat")
                local tbl = { flag = true }
                local s1 = Settings.RegisterAddOnSetting(cat, "X_flag", "flag", tbl, "boolean", "Flag", false)
                local v1 = Settings.GetValue("X_flag")
                s1:SetValue(false)
                local v2 = Settings.GetValue("X_flag")
                local pval = 7
                Settings.RegisterProxySetting(cat, "X_proxy", "number", "Proxy", 0, function() return pval end, function(v) pval = v end)
                local v3 = Settings.GetValue("X_proxy")
                local init = Settings.CreateCheckboxInitializer(s1)
                layout:AddInitializer(init)
                local proxyObj = {}
                local gfn, sfn = function() return 1 end, function() end
                ProxySettingMixin.Init(proxyObj, "PName", "PVar", "number", 5, gfn, sfn)
                CreateFrame("Frame",nil,UIParent,"SettingsListTemplate")
                GameTooltip_OnLoad(GameTooltip)
                GameTooltipUnitHealthBarMixin.OnLoad(CreateFrame("StatusBar"))
                local t = { a = 1 }
                local frozen = table.freeze(t)
                return table.concat({
                    tostring(afterNil),
                    tostring(afterEmpty),
                    tostring(gotName),
                    tostring(gotLink == "|cnIQ1:|Hitem:987654::::::::60:1482:::::::::|h[Item 987654]|h|r"),
                    tostring(gotIcon),
                    tostring(uname),
                    tostring(urealm),
                    tostring(rstate),
                    tostring(calledWith),
                    tostring(scrubbedHandle),
                    tostring(retCount),
                    tostring(v1),
                    tostring(v2),
                    tostring(v3),
                    tostring(#layout:GetInitializers()),
                    tostring(proxyObj.name == "PName" and proxyObj.variable == "PVar" and proxyObj.variableType == "number" and proxyObj.defaultValue == 5 and proxyObj.getValue == gfn and proxyObj.setValue == sfn),
                    tostring(frozen == t),
                }, "|")
            end,
        },
    })
    T.eq(outFor.ok, true, outFor.steps[1] and outFor.steps[1].detail)
    T.eq(outFor.steps[1].detail, "returned [nil||Item 987654|true|134400|Tester|Realm|0|42|true|0|true|false|7|1|true|true]")
    local mixinSource = H.uiSourceDir("forever") and "blizzard-ui" or "fake_defaults.lua"
    local listSource = H.uiSourceDir("forever") and "blizzard-ui" or "fake_settingsnavigation.lua"
    T.eq(withState(9, function(_, st)
        return J(st.installedFrom["Settings.GetValue"], st.installedFrom["ProxySettingMixin.Init"],
            st.installedFrom["SettingsListMixin.OnLoad"], st.installedFrom["GameTooltip_OnLoad"],
            st.installedFrom["GameTooltipUnitHealthBarMixin.OnLoad"])
    end, FOREVER), "returned [fake_defaults.lua (behavior)|fake_settingsmodel.lua|" .. listSource .. "|fake_defaults.lua (behavior)|" .. mixinSource .. "]")

    -- Era UnitName("player") returns nil realm; Era synthesized ItemMixin:GetItemLink uses |cffffffff format and calls onDefault
    local outEra = Runner.run({ toc = ERA, level = 9, uncachedItems = { 987654 }, steps = { { hook = "era" } } }, {
        hooks = {
            era = function(ctx)
                local uname, urealm = UnitName("player")
                local item = Item:CreateFromItemID(987654)
                local gotLink, gotIcon
                item:ContinueOnItemLoad(function()
                    gotLink = item:GetItemLink()
                    gotIcon = item:GetItemIcon()
                end)
                ctx.advance(0)
                return table.concat({
                    tostring(uname),
                    tostring(urealm),
                    tostring(gotLink == "|cffffffff|Hitem:987654::::::::60::::::::::|h[Item 987654]|h|r"),
                    tostring(gotIcon),
                }, "|")
            end,
        },
    })
    T.eq(outEra.ok, true, outEra.steps[1] and outEra.steps[1].detail)
    T.eq(outEra.steps[1].detail, "returned [Tester|nil|true|134400]")
    -- Verify onDefault fires for synthesized ItemMixin:GetItemLink and ItemMixin:GetItemIcon
    local defaulted = {}
    local eraDefaults = withState(9, function(ctx, st)
        local orig = st.onDefault
        st.onDefault = function(name, ...) defaulted[name] = true; if orig then return orig(name, ...) end end
        st.items.loaded[987654] = true
        local item = Item:CreateFromItemID(987654)
        local _ = item:GetItemLink(), item:GetItemIcon()
        return J(defaulted["ItemMixin:GetItemLink"] == true, defaulted["ItemMixin:GetItemIcon"] == true)
    end, ERA)
    T.eq(eraDefaults, "returned [true|true]")
end)

test("review: Handle:CallMethod sends invalid method and non-string name to error handler and continues on invalid method", function()
    local out = Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "check" } } }, {
        hooks = {
            check = function()
                local h = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
                h:Execute([[
                    self:CallMethod("NoSuchMethod")
                    self:SetAttribute("continued", true)
                ]])
                h:Execute([[self:CallMethod(123)]])
                return tostring(h:GetAttribute("continued"))
            end,
        },
    })
    T.eq(out.ok, true, out.steps[1] and out.steps[1].detail)
    T.eq(out.steps[1].detail, "returned [true]", "snippet continues after invalid method (SoftError)")
    local msgs = {}
    for _, e in ipairs(out.handledErrors or {}) do msgs[#msgs + 1] = e.message end
    local joined = table.concat(msgs, "\n")
    T.ok(joined:find("Invalid method 'NoSuchMethod'", 1, true), joined)
    T.ok(joined:find("Method name must be a string", 1, true), joined)
end)

test("review: handledErrors and failOnError are gated on level 9, and spec.failOnError validates boolean", function()
    local hooks = { boom = function() pcall(geterrorhandler(), "l8 boom"); return true end }
    local l8 = Runner.run({ toc = ERA, level = 8, steps = { { hook = "boom" } } }, { hooks = hooks, failOnError = true })
    T.eq(l8.ok, true, "level 8 does not fail on handledErrors")
    T.eq(#(l8.handledErrors or {}), 0, "level 8 collects no handledErrors")
    T.raises(function()
        Runner.run({ toc = ERA, level = 9, failOnError = "yes", steps = {} })
    end, "spec.failOnError must be a boolean")
end)

test("review: SHARED_SURFACE_KEYS and SHARED_GAME_KEYS remain unchanged after a full level 9 run", function()
    local cache = H.surfaceCache()
    local s = assert(H.clientSurface("forever", "."))
    local key = ".\0forever"
    local cached = cache.entries[key]
    T.ok(cached ~= nil, "surface is cached")
    local function shallowCopy(t)
        local c = {}
        for k, v in next, t do c[k] = v end
        return c
    end
    local function snapshot()
        return {
            frameFields9 = shallowCopy(cached.frameFields9),
            parents9 = shallowCopy(cached.parents9),
            templates8 = shallowCopy(cached.templates8),
            widgetReturns = shallowCopy(cached.widgetReturns),
            widgetState = shallowCopy(cached.widgetState),
            cvars = shallowCopy(cached.cvars),
            returns = shallowCopy(cached.returns),
            fonts = shallowCopy(cached.fonts),
            qualityColors = shallowCopy(cached.qualityColors),
            values = shallowCopy(cached.game.values),
            strings = shallowCopy(cached.game.strings),
            enums = shallowCopy(cached.game.enums),
            scripts = shallowCopy(cached.game.scripts),
            templateNames = shallowCopy(cached.game.templateNames),
        }
    end
    local before = snapshot()
    local out = Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "noop" } } }, { hooks = { noop = function() return true end } })
    T.eq(out.ok, true)
    local after = snapshot()
    T.same(after, before, "shared surface tables stay immutable across runs")
end)

test("table extensions: client size hints do not expose the host allocator", function()
    for _, toc in ipairs({ERA, FOREVER}) do
        final(function()
            assert(table.new == nil, "private LuaJIT allocator leaked")
            local t = table.create(0, 2)
            assert(type(t) == "table" and next(t) == nil)
        end, toc)
    end
end)

test("table extensions: Forever create accepts size hints and isempty checks all keys", function()
    final(function()
        local a, b = table.create(10), table.create(0, 4)
        assert(a ~= b and next(a) == nil and next(b) == nil)
        assert(table.isempty(a) == true and table.isempty({ flag = false }) == false)
    end, FOREVER)
end)

test("table extensions: Forever getcountinfo counts entries, positive integer keys and their maximum", function()
    final(function()
        local t = { false, [7] = true, [0] = true, [-1] = true, [1.5] = true, x = true }
        assert(J(table.getcountinfo(t)) == "6|2|7")
        assert(J(table.getcountinfo({ x = false })) == "1|0|0")
    end, FOREVER)
end)

test("table extensions: Forever removeunordered swaps in the tail and defaults to the last index", function()
    final(function()
        local t = { false, "b", "c" }
        assert(table.removeunordered(t, 0) == nil and table.removeunordered(t, 4) == nil and #t == 3)
        assert(table.removeunordered(t, 1) == false and #t == 2 and t[1] == "c" and t[2] == "b")
        assert(table.removeunordered(t) == "b" and #t == 1)
        assert(table.removeunordered({}) == nil)
    end, FOREVER)
end)

test("table extensions: Forever removevalue removes all array matches and leaves named keys alone", function()
    final(function()
        local t = { "a", "a", "b", "a", "c", x = "a" }
        assert(table.removevalue(t, "a") == 3 and #t == 2 and t[1] == "b" and t[2] == "c")
        assert(table.removevalue(t, "a") == 0 and t.x == "a")
    end, FOREVER)
end)

test("installed-addons: Settings initializers, TooltipDataProcessor line hooks, ITEM_QUALITY_COLORS.color, BackdropTemplate pieces, Minimap rect, and GetBagID", function()
    local installed
    local out = Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "check" } } }, {
        loaded = function(_, st) installed = st.installedFrom end,
        hooks = {
            check = function()
                local cat = Settings.RegisterVerticalLayoutCategory("TestCat")
                local s = Settings.RegisterAddOnSetting(cat, "TEST_VAR", "val", { val = 1 }, "number", "Val", 1)
                local si = Settings.CreateSliderInitializer(s, Settings.CreateSliderOptions(0, 10, 1), "tip")
                local di = Settings.CreateDropdownInitializer(s, nil, "tip")
                local ci = Settings.CreateControlInitializer("MyTpl", s, nil, "tip")
                local ei = Settings.CreateElementInitializer("MyElem", { setting = s })
                local bi = CreateSettingsButtonInitializer("Btn", "Click", function() end, "tip", true)
                local hi = CreateSettingsListSectionHeaderInitializer("Hdr", "tip")
                assert(type(si) == "table" and si:GetSetting() == s, "slider initializer")
                assert(type(di) == "table" and di:GetSetting() == s, "dropdown initializer")
                assert(type(ci) == "table" and type(ci:GetData()) == "table", "control initializer")
                assert(type(ei) == "table" and ei:GetSetting() == s, "element initializer")
                assert(type(bi) == "table" and bi:GetName() == "Btn", "button initializer")
                assert(type(hi) == "table" and hi:GetName() == "Hdr", "header initializer")

                TooltipDataProcessor.AddLinePreCall(0, function() end)
                TooltipDataProcessor.AddLinePostCall(0, function() end)

                local wrapped = ITEM_QUALITY_COLORS[1].color:WrapTextInColorCode("Common")
                assert(type(wrapped) == "string" and wrapped:find("Common", 1, true), "ITEM_QUALITY_COLORS.color")

                local bf = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
                bf:SetBackdrop({ bgFile = "bg", edgeFile = "edge", edgeSize = 16 })
                assert(bf.Center ~= nil and bf.TopLeftCorner ~= nil, "BackdropTemplate nine-slice pieces")

                local icon = CreateFrame("Button", nil, Minimap)
                icon:SetSize(32, 32)
                icon:SetPoint("CENTER", Minimap, "BOTTOMLEFT", 16, 16)
                assert(type(icon:GetLeft()) == "number" and icon:GetLeft() > 0, "Minimap default rect")

                local nSpecs = C_SpecializationInfo.GetNumSpecializationsForClassID(1)
                assert(type(nSpecs) == "number" and nSpecs >= 1, "C_SpecializationInfo.GetNumSpecializationsForClassID")

                local cf = ContainerFrame1
                local kids = cf and { cf:GetChildren() } or {}
                if kids[1] and kids[1].GetBagID then
                    assert(type(kids[1]:GetBagID()) == "number", "GetBagID returns number, not table")
                end

                local rev = {}
                for i, v in ipairs_reverse({ "a", "b", "c" }) do rev[#rev + 1] = i .. ":" .. v end
                assert(table.concat(rev, ",") == "3:c,2:b,1:a", "ipairs_reverse")

                local u = ConvertSecondsToUnits(90061)
                assert(u.days == 1 and u.hours == 1 and u.minutes == 1 and u.seconds == 1, "ConvertSecondsToUnits")

                assert(GetMaxLevelForExpansionLevel(GetExpansionLevel()) == 60, "GetMaxLevelForExpansionLevel")

                local g = GearManagerPopupFrame and GearManagerPopupFrame.IconSelector
                if g then
                    local _, _, pad, _, gap = g:GetPadding()
                    assert(type(pad) == "number" and type(gap) == "number" and type(g:GetStride()) == "number" and type(g:GetButtonWidth()) == "number", "IconSelector grid")
                end

                local fnt = CreateFont("TestAlphaFont")
                fnt:SetAlpha(0.5)
                assert(fnt:GetAlpha() == 0.5, "Font SetAlpha/GetAlpha")
                si:Indent()
                assert(type(table.keys({ a = 1 })) == "table" and #table.keys({ a = 1 }) == 1, "table.keys")
                assert(type(GetKeysArray({ a = 1 })) == "table" and #GetKeysArray({ a = 1 }) == 1, "GetKeysArray")
                assert(type(GetValuesArray({ a = 42 })) == "table" and GetValuesArray({ a = 42 })[1] == 42, "GetValuesArray")
                local np, no = C_PetJournal.GetNumPets()
                assert(np == 0 and no == 0, "C_PetJournal.GetNumPets")
                assert(select("#", GetBattlefieldScore(1)) == 17, "GetBattlefieldScore returns 17 values")
                assert(type(ChatFrame1.visibleLines) == "table", "ChatFrame1.visibleLines")

                local sf = CreateFrame("ScrollFrame", "TestFauxScroll", UIParent, "FauxScrollFrameTemplate")
                FauxScrollFrame_Update(sf, 20, 5, 16)
                assert(sf.offset == 0, "FauxScrollFrame_Update initializes offset")

                local sh = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
                sh:Execute([[self:RegisterAutoHide(1); self:AddToAutoHide(self); self:UnregisterAutoHide()]])

                local curve = C_CurveUtil.CreateColorCurve()
                curve:AddPoint(0, CreateColor(1, 0, 0, 1))
                curve:AddPoint(1, CreateColor(0, 1, 0, 1))
                local col = UnitHealthPercent("player", true, curve)
                assert(type(col) == "table" and type(col.GetRGB) == "function", "UnitHealthPercent evaluates ColorCurve")

                assert(GetCurrentEnvironment() == _G, "GetCurrentEnvironment returns _G")
                assert(ContainerFrame1:IsShown() == false, "ContainerFrame1 starts hidden")
                local anon = CreateFrame("Frame")
                anon.name = {}
                assert(anon:GetName() == nil, "GetName returns nil for non-string name")

                local addonObj = { fn = function() end }
                local sec, owner = issecurevariable(addonObj, "fn")
                assert(sec == false and owner == "Addon", "issecurevariable marks addon table entries insecure")
                assert(issecurevariable({}, "missing") == true, "issecurevariable keeps missing keys secure")

                local sdata = Settings.CreateSettingInitializerData(s, nil, "tip")
                assert(type(sdata) == "table" and sdata.setting == s, "Settings.CreateSettingInitializerData")
                si:SetSetting(s)
                assert(ChatFrame2 ~= nil and ChatFrame2EditBox ~= nil, "ChatFrame2..10 and EditBoxes exist")
                assert(type(ChatFrame2.AddMessage) == "function", "ChatFrame2.AddMessage")
                assert(type(ChatFrame1EditBox.OnEditFocusGained) == "function", "ChatFrame1EditBox.OnEditFocusGained")
                assert(type(DebuffTypeColor) == "table" and DebuffTypeColor.Magic ~= nil, "DebuffTypeColor")
                assert(Settings.GetSetting("TEST_VAR") == s, "Settings.GetSetting")
                if StripHyperlinks then assert(StripHyperlinks("|cffff0000Hello|r") == "Hello", "StripHyperlinks") end
                if CalculateTotalNumberOfFreeBagSlots then assert(type(CalculateTotalNumberOfFreeBagSlots()) == "number", "CalculateTotalNumberOfFreeBagSlots") end
                local cb = CreateFrame("CheckButton", nil, UIParent)
                local fs = cb:CreateFontString()
                UICheckButtonFontString_SetParentKeyAlias(fs)
                assert(cb.text == fs, "UICheckButtonFontString_SetParentKeyAlias sets parent.text")
                local view = CreateScrollBoxListLinearView()
                assert(type(view.templateInfoCache:GetTemplateInfos()) == "table", "CreateScrollBoxListLinearView template cache")
                if view.templateInfos then assert(view.templateInfos == view.templateInfoCache:GetTemplateInfos(), "legacy template table") end
                view:SetFrameFactoryResetter(function() end)
                assert(type(view.RegisterCallback) == "function", "CreateScrollBoxListLinearView CallbackRegistryMixin")
                assert(type(ChatFrame1EditBox.OnTextChanged) == "function", "ChatFrame1EditBox.OnTextChanged")
                if C_Texture and C_Texture.GetAtlasElements then assert(type(C_Texture.GetAtlasElements()) == "table", "C_Texture.GetAtlasElements") end
                assert(GetChatWindowInfo(1) == "General", "GetChatWindowInfo(1)")
                assert(type(ChatFrame1:AcquireFontString()) == "table", "ChatFrame1:AcquireFontString")
                if DeveloperConsole then assert(type(DeveloperConsole.AddMessage) == "function", "DeveloperConsole.AddMessage") end
                if MicroMenu then assert(type(MicroMenu:GenerateButtonInfos()) == "table", "MicroMenu:GenerateButtonInfos") end
                if EnumUtil and EnumUtil.MakeEnum then
                    local e = EnumUtil.MakeEnum("Alpha", "Beta")
                    assert(e.Alpha == 1 and e.Beta == 2, "EnumUtil.MakeEnum")
                end
                local ctr = CreateCounter()
                assert(ctr() == 1 and ctr() == 2, "CreateCounter")
                assert(CreateTextureMarkup("tex", 32, 32, 16, 16, 0, 1, 0, 1) == "|Ttex:16:16:0:0:32:32:0:32:0:32|t")
                local accepted, markup = pcall(CreateTextureMarkup, "tex", nil, nil, 16, 16)
                if installed.CreateTextureMarkup == "blizzard-ui" then
                    assert(not accepted, "source requires dimensions and coordinates")
                else
                    assert(accepted and type(markup) == "string", "legacy nil-safe markup")
                end

                local smf = CreateFrame("ScrollingMessageFrame", nil, UIParent)
                smf:AddMessage("hello")
                local isf = CreateFrame("ScrollFrame", nil, UIParent, "InputScrollFrameTemplate")
                assert(isf.EditBox ~= nil and isf:GetScrollChild() == isf.EditBox, "InputScrollFrameTemplate.EditBox")
                assert(isf.EditBox:GetParent() == isf, "SetScrollChild parents child to ScrollFrame")

                local ab = CreateFrame("CheckButton", "TestEraActionBtn", UIParent, "ActionButtonTemplate")
                assert(ab.HotKey ~= nil and ab.Count ~= nil and ab.Name ~= nil and ab.icon ~= nil, "ActionButtonTemplate children")
                assert(_G.TestEraActionBtnHotKey == ab.HotKey and _G.TestEraActionBtnIcon == ab.icon, "ActionButtonTemplate globals")

                if C_StringUtil and C_StringUtil.StripHyperlinks then
                    assert(C_StringUtil.StripHyperlinks("|cffff0000Hi|r") == "Hi", "C_StringUtil.StripHyperlinks")
                end
                if C_Container and C_Container.CalculateTotalNumberOfFreeBagSlots then
                    assert(type(C_Container.CalculateTotalNumberOfFreeBagSlots()) == "number", "C_Container.CalculateTotalNumberOfFreeBagSlots")
                end
                sh:Execute([[local _ = HasAction(1), GetActionBarPage(), GetBonusBarOffset(), HasBonusActionBar()]])
                assert(ChatFrame2.editBox == ChatFrame2EditBox, "ChatFrame2.editBox wired")
                assert(UIParent:GetName() == "UIParent", "UIParent:GetName()")
                assert(GameTooltip.ARKTTD == nil, "ALL-CAPS private tag is not guessed as child frame or method")
                assert(type(Minimap.SetMaskTexture) == "function", "Minimap:SetMaskTexture is a method, not guessed child")
                Minimap:SetMaskTexture("Interface\\ChatFrame\\ChatFrameBackground")

                local itEq = Item:CreateFromEquipmentSlot(1)
                assert(type(itEq) == "table" and itEq:IsItemEmpty() == true, "Item:CreateFromEquipmentSlot")
                local itBag = Item:CreateFromBagAndSlot(0, 1)
                assert(type(itBag) == "table" and itBag:IsItemEmpty() == true, "Item:CreateFromBagAndSlot")

                local ag = CreateFrame("Frame"):CreateAnimationGroup()
                local anim = ag:CreateAnimation("Translation")
                assert(ag:GetAnimations() == anim, "AnimationGroup CreateAnimation/GetAnimations")

                local cd = CreateFrame("Cooldown", nil, UIParent)
                local cdReg = cd:GetRegions()
                assert(cdReg ~= nil and cdReg:GetObjectType() == "FontString", "Cooldown has built-in FontString region")

                local nsFrame = CreateFrame("Frame", nil, UIParent)
                NineSliceUtil.ApplyLayout(nsFrame, { Center = { atlas = "UI-Frame-InnerTop" } })
                local center = nsFrame.Center
                assert(center ~= nil and center:GetObjectType() == "Texture", "NineSliceUtil.ApplyLayout creates Texture pieces")
                if CharacterFrameCloseButton and CharacterFrameCloseButton.GetNineSlicePiece then
                    assert(CharacterFrameCloseButton:GetNineSlicePiece("Center") == nil, "GetNineSlicePiece returns nil when absent")
                end
                assert(string.format("%c%s", 0, "abc") == "abc", "Lua 5.1 string.format(%c, 0) produces empty string")
                local feFrame = CreateFrame("Frame", nil, UIParent)
                feFrame.Label = feFrame:CreateFontString()
                local sawNonWidget = false
                foreach(feFrame, function(_, v)
                    if type(v) == "table" and type(v.GetObjectType) ~= "function" then sawNonWidget = true end
                end)
                assert(sawNonWidget == false, "foreach on frame skips internal harness fields")
                if CreateSettingsCheckboxSliderInitializer then
                    assert(type(CreateSettingsCheckboxSliderInitializer(s, "L", "T", s, nil, "SL", "ST")) == "table", "CreateSettingsCheckboxSliderInitializer")
                end
                if CreateSettingsCheckboxDropdownInitializer then
                    assert(type(CreateSettingsCheckboxDropdownInitializer(s, "L", "T", s, nil, "DL", "DT")) == "table", "CreateSettingsCheckboxDropdownInitializer")
                end
                if CreateSettingsExpandableSectionInitializer then
                    assert(type(CreateSettingsExpandableSectionInitializer("Sec")) == "table", "CreateSettingsExpandableSectionInitializer")
                end
                assert(ChatFrame1:GetID() == 1 and ChatFrame2:GetID() == 2, "ChatFrame1..10 GetID")
                assert(type(ChatFrame1EditBox.ClearChat) == "function", "ChatFrameEditBox.ClearChat")
                if C_ToyBox and C_ToyBox.GetNumFilteredToys then
                    assert(C_ToyBox.GetNumFilteredToys() == 0, "C_ToyBox.GetNumFilteredToys")
                end
                if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
                    assert(C_CurrencyInfo.GetCurrencyInfo(1792).iconFileID == nil, "unrecorded currency has nil iconFileID")
                end
                if ProxyUtil and ProxyUtil.CreateProxyDirectory and ProxyUtil.CreateProxyMixin and ProxyUtil.CreateProxy then
                    local dir = ProxyUtil.CreateProxyDirectory()
                    local pm = ProxyUtil.CreateProxyMixin(dir, { Ping = function(self) return self.v end }, { "Ping" })
                    pm.__index = pm
                    local obj = CreateFromMixins(ProxyConvertableMixin)
                    obj.v = 7
                    local px = ProxyUtil.CreateProxy(obj, pm)
                    obj:Init(px, dir)
                    assert(px:Ping() == 7, "ProxyUtil proxy forwards method")
                end
                if ColorManager and ColorManager.GetFormattedStringForItemQuality then
                    assert(ColorManager.GetFormattedStringForItemQuality("hi", 1) == "hi", "ColorManager.GetFormattedStringForItemQuality")
                end
                return "ok"
            end,
        },
    })
    T.eq(out.ok, true, out.steps[1] and out.steps[1].detail)
    T.eq(out.steps[1].detail, "returned [ok]")
end)

test("installed-addons: XML <ScrollChild> sets parentKey and GetScrollChild, and <NormalTexture parentKey> wires GetNormalTexture", function()
    local Xml = H.xmlModule()
    local tree = Xml.parse([[
        <Ui>
            <ScrollFrame name="TestScrollTpl" virtual="true">
                <ScrollChild>
                    <Frame parentKey="StepContainer"><Size x="100" y="50"/></Frame>
                </ScrollChild>
            </ScrollFrame>
            <Button name="TestBtnTpl" virtual="true">
                <NormalTexture parentKey="ntx"/>
            </Button>
        </Ui>
    ]], true)
    local items = Xml.items(tree, true, false, true)
    T.eq(#items, 2)
    T.eq(items[1].def.children[1].parentKey, "StepContainer")
    T.eq(items[1].def.children[1].scrollChild, true)
    T.eq(items[2].def.children[1].parentKey, "ntx")
    T.eq(items[2].def.children[1].part, "Normal")
end)

test("UI source indexes documented hooks with inline signature comments and flavor overrides", function()
    local source = "Blizzard_MapCanvas/HookFixture.lua"
    local dir = tmpTree({
        ["Blizzard_MapCanvas/Blizzard_MapCanvas.toc"] = "HookFixture.lua\n",
        [source] = [[function PinMixin:OnAcquired(...) -- acquisition arguments
    -- Override in your mixin, called before the pin is added
end
function FrameMixin:OnLoad()
    -- Overridden by certain flavors.
end
function CompactAuraTooltipMixin:UpdateTooltip()
    -- Implement this
end
function OtherMixin:UpdateTooltip()
    -- Implement this
end
function FrameMixin:ApplyVisualState()
    -- Overrides the base mixin. This frame has a fixed display.
end
]],
    })
    T.finally(function() os.execute("rm -rf " .. dir) end)
    local index = dofile("tests/fake_uisource.lua").index(dir, "forever", true)
    local path = "@" .. dir .. "/" .. source
    T.eq(index.hooks.OnAcquired and index.hooks.OnAcquired[path][1], true, "inline signature comment")
    T.eq(index.hooks.OnLoad[path][4], true)
    T.eq(index.hooks.UpdateTooltip[path][7], true)
    T.eq(index.hooks.UpdateTooltip[path][10], nil)
    T.eq(index.hooks.ApplyVisualState, nil)
end)

W.both("ExecuteAttribute dispatches only stored callbacks", function()
    local frame = CreateFrame("Frame")
    frame:SetAttribute("menu-function", function(owner, unit, button)
        return owner == frame, unit, button, "tail"
    end)
    local called = J(frame:ExecuteAttribute("MENU-FUNCTION", frame, "player", nil))
    frame:SetAttribute("menu-function", "error('attribute text must stay inert')")
    local inert = J(frame:ExecuteAttribute("menu-function"))
    frame:SetAttribute("menu-function", nil)
    return J(called, inert, frame:ExecuteAttribute("menu-function"))
end, "returned [true|true|player|nil|tail|false|false]", "returned [false|nil|false|nil|false|nil]")

W.finish()
