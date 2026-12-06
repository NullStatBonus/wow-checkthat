-- Offline level 9: measured return values, the guessed-default warning, review fixes for the secure environment and the core.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local handled, withMeasured = W.handled, W.withMeasured

-- ==== feat/ctprobe-values: measured return values (tests/fake_measured.lua, tools/clients/measured-values.json) ====
-- The fixture names typed defaults (IsIndoors, UnitNumPowerBarTimers, ...): a state model (character-state: IsMounted, UnitArmor) keeps its answer.
local MV = "tests/fixtures/measured-values.json"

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
W.finish()
