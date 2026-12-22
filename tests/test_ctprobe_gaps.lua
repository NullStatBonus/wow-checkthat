-- CTProbe v19 (#424): every gap reader runs in the fake client at offline level 9 on both clients, writes its key, keeps nothing
-- private and calls nothing that acts. Writes build/ctprobe-gaps-run.json, which tools/test_ctprobe_gaps.py checks against
-- tools/ctprobe/gaps.json. Scene readers wait for something the player does: tests/ctprobe_gaps_sims/<area>.lua sets the fake state
-- and fires the events for each (id -> function(st, fire, G)).
local io, os, dofile, loadfile = io, os, dofile, loadfile
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local CP = dofile("tests/ctprobe_helpers.lua")
local L51 = dofile("tools/lua51_check.lua")
local SIMS = {}
for _, area in ipairs({ "unit", "items", "ui", "system" }) do
    local f = loadfile("tests/ctprobe_gaps_sims/" .. area .. ".lua")
    if f then for id, sim in pairs(f()) do assert(not SIMS[id], "one sim per gap: " .. id); SIMS[id] = sim end end
end

-- The names the privacy check plants: no saved string may hold them.
local SECRET = { name = "Zyxquorth", realm = "Qwertyrealm", guild = "Plughguild", bnet = "Vexbattle#1234", other = "Otherpersonx" }
-- Functions a reader never calls: they act, spend, change the player's configuration or read a loadout or money.
local ACTS = { "RepairAllItems", "PickupContainerItem", "C_Container.PickupContainerItem", "UseContainerItem", "C_Container.UseContainerItem",
    "SendChatMessage", "SetCVar", "C_CVar.SetCVar", "DisableAddOn", "EnableAddOn", "C_AddOns.DisableAddOn", "C_AddOns.EnableAddOn",
    "BuyMerchantItem", "DeleteCursorItem", "PutItemInBackpack", "SetBinding", "SaveBindings", "C_Traits.GenerateImportString",
    "C_Traits.GetConfigInfo", "GetMoney", "CastSpellByName", "CastSpellByID", "AcceptTrade", "PlaceAuctionBid", "C_GossipInfo.SelectOption",
    "SelectGossipOption", "LootSlot", "ConfirmLootSlot", "C_Container.UseHearthstone", "Logout", "Quit", "ReloadUI" }

local function walk(v, fn, path)
    if type(v) == "table" then for k, x in pairs(v) do walk(k, fn, path .. ".<key>"); walk(x, fn, path .. "." .. tostring(k)) end
    else fn(v, path) end
end

local function stubAt(path, value)
    local t, last = _G, nil
    local parts = {}
    for p in path:gmatch("[^%.]+") do parts[#parts + 1] = p end
    for i = 1, #parts - 1 do
        if type(rawget(t, parts[i])) ~= "table" then return end
        t = t[parts[i]]
    end
    H.stub(t, parts[#parts], value)
end

local written = {}
local function dryRun(client)
    local st, fire, pns = CP.probe(H, T, { client = client, widgets = true, gameData = true, level8 = true, level9 = true, clock = { frameStep = 1 / 32 } })
    local G = pns.gaps
    -- plant the private names
    H.stub(_G, "UnitName", function(u) if u == "player" then return SECRET.name, nil end if u == "target" then return SECRET.other, nil end end)
    H.stub(_G, "GetUnitName", function(u) if u == "player" then return SECRET.name end end)
    H.stub(_G, "UnitFullName", function(u) if u == "player" then return SECRET.name, SECRET.realm end end)
    H.stub(_G, "GetRealmName", function() return SECRET.realm end)
    H.stub(_G, "GetNormalizedRealmName", function() return SECRET.realm end)
    H.stub(_G, "GetGuildInfo", function() return SECRET.guild, "Member", 1 end)
    H.stub(_G, "BNGetInfo", function() return 1, SECRET.bnet end)
    local called = {}
    for _, name in ipairs(ACTS) do stubAt(name, function() called[#called + 1] = name end) end
    fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD", true, false)
    SlashCmdList.CTPROBE("gaps on")
    local done = false
    G.idleStage(function() done = true end)
    for _ = 1, 32 * 60 do if done then break end st.advance(1 / 32) end
    T.ok(done, client .. ": the idle stage ends")
    for id, sim in pairs(SIMS) do
        local ok, err = pcall(sim, st, fire, G)
        T.ok(ok, client .. ": the sim of " .. id .. " runs: " .. tostring(err))
    end
    for _ = 1, 32 * 5 do st.advance(1 / 32) end
    done = false
    G.idleStage(function() done = true end, G.lateIds()) -- the last collect stage: the readers that describe the run
    for _ = 1, 32 * 10 do if done then break end st.advance(1 / 32) end
    T.ok(done, client .. ": the late stage ends")
    T.same(called, {}, client .. ": no reader calls a function that acts or reads money or a loadout")
    local b = CTProbeDB.gaps and CTProbeDB.gaps[G.build()] or {}
    local ids, empty = {}, {}
    -- a reading that measured nothing: an error, {missing = true} or {loaded = false}; a scene gap is empty when every case is
    local function isEmpty(rec)
        if type(rec) ~= "table" then return false end
        if rec.err ~= nil then return true end
        if rec.v ~= nil then return type(rec.v) == "table" and (rec.v.missing == true or rec.v.loaded == false) end
        local any = false
        for _, sub in pairs(rec) do any = true; if not isEmpty(sub) then return false end end
        return any
    end
    for key, recs in pairs(b) do
        T.ok(not key:find(SECRET.name, 1, true), "the character key holds no name")
        for id, rec in pairs(recs) do ids[id] = true; if isEmpty(rec) then empty[id] = true end end
    end
    local el = {}
    for id in pairs(empty) do if not ids[id .. "_ok"] then el[#el + 1] = id end end
    table.sort(el)
    written[client .. "_empty"] = el
    walk(CTProbeDB.gaps, function(v, path)
        if type(v) == "string" then
            for what, s in pairs(SECRET) do T.ok(not v:find(s, 1, true), ("%s: %s holds the %s"):format(client, path, what)) end
            T.ok(not v:find("%a+%-%d+%-%x*[1-9a-fA-F]"), ("%s: %s holds an unmasked GUID: %s"):format(client, path, v))
        end
    end, "gaps")
    local list = {}
    for id in pairs(ids) do list[#list + 1] = id end
    table.sort(list)
    written[client] = list
    return list, pns
end

test("the gap reader files are Lua 5.1", function()
    for _, f in ipairs(CP.files()) do T.same(L51.check(f), {}, f) end
end)

test("every reader names a gap of the list, once", function()
    local _, _, pns = CP.probe(H, T, { client = "era" })
    local known = {}
    for _, g in ipairs(pns.gapList) do known[g.id] = g end
    for _, id in ipairs(pns.gaps.order) do
        T.ok(known[id], id .. " is in tools/ctprobe/gaps.json")
        T.ok(known[id] and known[id].cat:find("^[ABC]$"), id .. " is a gap the probe reads")
    end
end)

for _, client in ipairs({ "era", "forever" }) do
    test(client .. ": every probe gap of this client is written by the dry run at level 9, with nothing private in it", function()
        local list, pns = dryRun(client)
        local got, missing = {}, {}
        for _, id in ipairs(list) do got[id] = true end
        for _, g in ipairs(pns.gapList) do
            local on = (" " .. g.clients .. " "):find(" " .. client .. " ", 1, true)
            if on and g.cat:find("^[ABC]$") and g.source and (g.source:find("^probe:") or g.source:find("^companion:")) and not got[g.id] then
                missing[#missing + 1] = g.id
            end
        end
        T.same(missing, {}, client .. ": gaps no reader wrote")
    end)
end

test("gapsStatus names each reading and each scene case, and a reload rebuilds it for this character", function()
    local st, fire, pns = CP.probe(H, T, { client = "era" })
    local G = pns.gaps
    G.put("U3", { xp = 0 })
    G.sceneRead("U6", "hostile", { 1 }) -- scenes are off: nothing is written
    T.eq(CTProbeDB.gapsStatus.U6, nil)
    CTProbeDB.gapsScenes = true
    G.sceneRead("U6", "hostile", { 1 })
    T.eq(CTProbeDB.gapsStatus.U3, true)
    T.eq(CTProbeDB.gapsStatus.U6_hostile, true)
    local db = CTProbeDB
    db.gapsStatus = nil
    CP.probe(H, T, { client = "era", db = db })
    T.eq(CTProbeDB.gapsStatus.U6_hostile, true, "the reload rebuilds the status from the saved readings")
    T.eq(CTProbeDB.gapsStatus.U3, true)
end)


-- Review fixes (reader safety): each test breaks if the reader goes back to the old behaviour.
local function session(client)
    local st, fire, pns = CP.probe(H, T, { client = client, widgets = true, gameData = true, level8 = true, level9 = true, clock = { frameStep = 1 / 32 } })
    fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD", true, false)
    return st, fire, pns.gaps, pns
end
local function runIds(st, G, ids, seconds)
    local done = false
    G.idleStage(function() done = true end, ids)
    for _ = 1, 32 * (seconds or 30) do if done then break end st.advance(1 / 32) end
    T.ok(done, "the stage of " .. table.concat(ids, " ") .. " ends")
end

test("S4 node lists are opt-in and read each Forever tree once without a configuration", function()
    local _, _, G = session("forever")
    local called = {}
    local function forbidden() called[#called + 1] = "configuration access" end
    H.stub(_G, "Constants", setmetatable({}, { __index = forbidden }))
    H.stub(_G, "UnitClass", function() return nil, "MAGE", 8 end)
    H.stub(_G, "C_SpecializationInfo", {
        GetNumSpecializationsForClassID = function() return 3 end,
        GetSpecializationInfoForClassID = function(_, i) return 60 + i end,
    })
    H.stub(_G, "C_ClassTalents", {
        GetTraitTreeForSpec = function(id) return id == 63 and 700 or 600 end,
        InitializeViewLoadout = forbidden,
    })
    H.stub(_G, "C_Traits", {
        GetTreeNodes = function(tree)
            called[#called + 1] = tree
            return tree == 600 and { 301, 302 } or { 303 }
        end,
        GetConfigInfo = forbidden,
        GetNodeInfo = forbidden,
        GetEntryInfo = forbidden,
        GetDefinitionInfo = forbidden,
    })
    H.stub(G, "put", forbidden)
    local value, why, finished
    G.treeNodesOnly(function(result, err)
        value, why, finished = result, err, (finished or 0) + 1
    end)
    T.eq(finished, 1)
    T.eq(why, nil)
    T.same(value, {
        specs = { { specID = 61, treeID = 600 }, { specID = 62, treeID = 600 }, { specID = 63, treeID = 700 } },
        treeIDs = { 600, 700 },
        trees = {
            { treeID = 600, nodeList = { n = 1, v = { { 301, 302 } } }, nodeCount = 2 },
            { treeID = 700, nodeList = { n = 1, v = { { 303 } } }, nodeCount = 1 },
        },
    })
    T.same(called, { 600, 700 })
    H.stub(C_Traits, "GetTreeNodes", function(tree)
        if tree == 600 then return { 301, 302 } end
        return {}
    end)
    G.treeNodesOnly(function(result, err)
        T.eq(result, nil)
        T.ok(type(err) == "string" and err:find("700", 1, true))
    end)
    H.stub(_G, "InCombatLockdown", function() return true end)
    H.stub(C_ClassTalents, "GetTraitTreeForSpec", forbidden)
    G.treeNodesOnly(function(result, err)
        T.eq(result, nil)
        T.ok(type(err) == "string" and err:find("combat", 1, true))
    end)
    T.same(called, { 600, 700 })
end)

test("S4 node lists reject Era before reading a trait API", function()
    local _, _, G = session("era")
    local called = false
    H.stub(_G, "C_ClassTalents", { GetTraitTreeForSpec = function() called = true end })
    H.stub(_G, "C_Traits", { GetTreeNodes = function() called = true end })
    local finished
    G.treeNodesOnly(function(value, err)
        finished = true
        T.eq(value, nil)
        T.ok(type(err) == "string" and err:find("Forever", 1, true))
    end)
    T.ok(finished)
    T.eq(called, false)
end)

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " quick widget diagnostic stays separate and hides the edit box", function()
        local _, _, G = session(client)
        local create, box, invalid = CreateFrame, nil, true
        H.stub(_G, "CreateFrame", function(kind, ...)
            local f = create(kind, ...)
            if kind == "EditBox" then
                box = f
                if invalid then f.GetCursorPosition = function() return "private" end end
            end
            return f
        end)
        H.stub(_G, "InCombatLockdown", function() return true end)
        SlashCmdList.CTPROBE("quick")
        T.eq(box, nil)
        H.stub(_G, "InCombatLockdown", function() return false end)
        SlashCmdList.CTPROBE("quick")
        T.eq(CTProbeDB.quickWidgets, nil)
        T.eq(box:IsShown(), false)
        invalid = false
        SlashCmdList.CTPROBE("quick")
        local row = assert(CTProbeDB.quickWidgets and CTProbeDB.quickWidgets[G.build()], "missing widget sample")
        T.eq(row.cursor.SetText, 5)
        T.eq(row.cursor.SetMaxLetters, 5)
        T.eq(row.cursor.SetNumeric, 0)
        T.eq(row.cursor.SetMultiLine, 0)
        T.eq(row.cursor.SetEnabled, 0)
        T.eq(row.cursor.SetCursorPosition, 0)
        T.eq(row.lineHeight, 0)
        T.eq(row.fontHeight, row.height)
        T.eq(#row.Button, 2)
        T.eq(#row.CheckButton, 2)
        T.eq(type(row.htmlHeight), "number")
        T.eq(box:IsShown(), false)
        T.eq(G.db().W23, nil)
        T.ok(CP.has("quick: complete"))
        box = nil
        SlashCmdList.CTPROBE("quick")
        T.eq(box, nil)
        T.eq(CTProbeDB.quickWidgets[G.build()], row)
    end)
    test(client .. " W23 isolates EditBox cursor changes between text and position setters", function()
        local st, _, G = session(client)
        local create = CreateFrame
        local stages = { SetText = 5, SetMaxLetters = 4, SetNumeric = 3, SetMultiLine = 2, SetEnabled = 1 }
        H.stub(_G, "CreateFrame", function(kind, ...)
            local f = create(kind, ...)
            if kind == "EditBox" then
                local cursor = 0
                for method, value in pairs(stages) do
                    f[method] = function() cursor = value end
                end
                f.GetCursorPosition = function() return cursor end
            end
            return f
        end)
        runIds(st, G, { "W23" })
        local setters = G.db().W23.v.types.EditBox.setters
        for method, value in pairs(stages) do
            T.eq(setters[method].cursorAfter, value, client .. " " .. method)
        end
        T.eq(setters.SetCursorPosition.cursorAfter, nil)
    end)
end

test("W23 and the template readers make EditBoxes that never take the keyboard and end hidden", function()
    local st, _, G = session("era")
    local boxes, auto = {}, {}
    local make = CreateFrame
    H.stub(_G, "CreateFrame", function(kind, ...)
        local f = make(kind, ...)
        if kind == "EditBox" and type(f) == "table" then
            boxes[#boxes + 1] = f
            local set = f.SetAutoFocus
            f.SetAutoFocus = function(self, v) auto[f] = v; if set then return set(self, v) end end
        end
        return f
    end)
    runIds(st, G, { "W23" })
    T.ok(#boxes >= 1, "W23 made an EditBox")
    for i, f in ipairs(boxes) do
        T.eq(auto[f], false, "EditBox " .. i .. " has auto focus off")
        T.eq(f:IsShown(), false, "EditBox " .. i .. " is hidden")
        if f.IsKeyboardEnabled then T.eq(f:IsKeyboardEnabled(), false, "EditBox " .. i .. " has the keyboard off") end
    end
    local n = #boxes
    runIds(st, G, { "W11" })
    T.ok(#boxes > n, "W11 made EditBoxes")
    for i = n + 1, #boxes do
        T.eq(auto[boxes[i]], false, "W11 EditBox " .. i .. " has auto focus off")
        T.eq(boxes[i]:IsShown(), false, "W11 EditBox " .. i .. " is hidden")
    end
end)

test("S3 and S5 read talents by the C_SpecializationInfo calls by field name, and never save a rank", function()
    local st, _, G = session("era")
    H.stub(_G, "GetNumTalentTabs", function() return 1 end)
    H.stub(_G, "GetNumTalents", function() return 1 end)
    H.stub(C_SpecializationInfo, "GetSpecializationInfo", function() return 123, "Arms", "d", 132355, "DAMAGER", 1, 41, "ArmsBackground" end)
    H.stub(C_SpecializationInfo, "GetTalentInfo", function(q)
        T.eq(q.specializationIndex, 1); T.eq(q.talentIndex, 1)
        return { name = "Improved Rend", icon = 132155, tier = 1, column = 2, rank = 7, maxRank = 3, meetsPrereq = true, previewRank = 6, meetsPreviewPrereq = true, isExceptional = false }
    end)
    H.stub(_G, "GetTalentTabInfo", function() error("the global shim must not be used when the C_ call answers") end)
    H.stub(_G, "GetTalentInfo", function() error("the global shim must not be used when the C_ call answers") end)
    runIds(st, G, { "S3", "S5" })
    local s3, s5 = G.db().S3.v.tabs[1], G.db().S5.v.tabs[1][1]
    T.eq(s3.source, "C_SpecializationInfo.GetSpecializationInfo")
    T.eq(s3.talents[1].source, "C_SpecializationInfo.GetTalentInfo")
    T.eq(s3.talents[1].maxRank, 3)
    T.eq(s3.talents[1].tier, 1); T.eq(s3.talents[1].column, 2)
    T.eq(s5.available, true); T.eq(s5.exceptional, false)
    local seen = {}
    local function walkKeys(t) for k, v in pairs(t) do seen[tostring(k)] = true; if type(v) == "table" then walkKeys(v) end end end
    walkKeys(G.db().S3.v.tabs); walkKeys(G.db().S5.v.tabs)
    for _, k in ipairs({ "rank", "previewRank", "pointsSpent" }) do T.eq(seen[k], nil, k .. " is never saved") end
end)

test("S3 and S5 fall back to the global shims and tell the 1.15.9 return order from the old one", function()
    local st, _, G = session("era")
    H.stub(_G, "GetNumTalentTabs", function() return 1 end)
    H.stub(_G, "GetNumTalents", function() return 1 end)
    H.stub(C_SpecializationInfo, "GetSpecializationInfo", nil)
    H.stub(C_SpecializationInfo, "GetTalentInfo", nil)
    H.stub(_G, "GetTalentTabInfo", function() return 123, "Arms", "d", 132355, 41, "ArmsBackground", 0, true end)
    H.stub(_G, "GetTalentInfo", function() return "Improved Rend", 132155, 2, 3, 7, 5, true, 6, true, false, false, 99 end)
    runIds(st, G, { "S3", "S5" })
    local t = G.db().S3.v.tabs[1]
    T.eq(t.source, "GetTalentTabInfo (specId first)")
    T.eq(t.name, "Arms"); T.eq(t.background, "ArmsBackground")
    T.same({ t.talents[1].source, t.talents[1].tier, t.talents[1].column, t.talents[1].maxRank }, { "GetTalentInfo (shim order)", 2, 3, 5 })
    T.eq(G.db().S5.v.tabs[1][1].available, true, "available is meetsPrereq, not the preview rank")
    T.eq(G.db().S5.v.tabs[1][1].exceptional, false)
end)

test("W18 touches the chat box only when it is the active window and empty, and saves no text", function()
    local st, _, G = session("era")
    local function box(text)
        local b = { text = text, sets = 0 }
        function b:GetObjectType() return "EditBox" end
        function b:GetText() return self.text end
        function b:SetText(t) self.sets = self.sets + 1; self.text = t end
        function b:Insert(t) self.text = self.text .. t end
        function b:IsShown() return true end
        function b:HasFocus() return true end
        return b
    end
    local b = box("/w Someone ")
    H.stub(_G, "ChatEdit_GetActiveWindow", function() return b end)
    H.stub(_G, "ChatEdit_InsertLink", function(l) b:Insert(l); return true end)
    T.eq(G.chatReading(b), nil, "a box with text is not read")
    T.eq(b.text, "/w Someone ", "the typed text is untouched")
    T.eq(b.sets, 0, "SetText was not called on the typed box")
    local other = box("")
    T.eq(G.chatReading(other), nil, "a box that is not the active window is not read")
    T.eq(other.sets, 0)
    local e = box("")
    H.stub(_G, "ChatEdit_GetActiveWindow", function() return e end)
    H.stub(_G, "ChatEdit_InsertLink", function(l) e:Insert(l); return true end)
    local out = G.chatReading(e)
    T.ok(out and out.hasLink, "an empty active box is read")
    T.eq(out.before, nil, "the text before is not saved")
    T.eq(out.textBefore, 0, "only its length is")
    T.eq(e.text, "", "the box is empty again")
end)

test("W18 skips unreadable, unfocused and uncleanable chat boxes", function()
    local _, _, G = session("forever")
    local b = { GetObjectType = function() return "EditBox" end, IsShown = function() return true end,
        HasFocus = function() return true end, SetText = function() error("unexpected write") end }
    H.stub(_G, "ChatEdit_GetActiveWindow", function() return b end)
    local writes = 0
    H.stub(_G, "ChatEdit_InsertLink", function() writes = writes + 1 end)
    for _, read in ipairs({ false, function() return nil end, function() error("unreadable") end }) do
        b.GetText = read
        T.eq(G.chatReading(b), nil)
    end
    b.GetText = function() return "" end
    b.HasFocus = function() return false end
    T.eq(G.chatReading(b), nil)
    b.HasFocus = function() return true end
    b.SetText = nil
    T.eq(G.chatReading(b), nil)
    T.eq(writes, 0)
end)

test("W18 preserves a replacement draft and discards failed cleanup", function()
    local _, _, G = session("forever")
    local b = { text = "", GetObjectType = function() return "EditBox" end, IsShown = function() return true end,
        HasFocus = function() return true end, GetText = function(self) return self.text end,
        SetText = function(self, text) self.text = text end }
    H.stub(_G, "ChatEdit_GetActiveWindow", function() return b end)
    H.stub(_G, "ChatEdit_InsertLink", function() b.text = "replacement draft"; return true end)
    T.eq(G.chatReading(b), nil)
    T.eq(b.text, "replacement draft")
    b.text = ""
    b.SetText = function() error("blocked") end
    H.stub(_G, "ChatEdit_InsertLink", function(link) b.text = link; return true end)
    T.eq(G.chatReading(b), nil)
end)

test("M10 reads a forced budget run that stopped before \"budget: done\" (Classic Era)", function()
    local _, _, G = session("era")
    CTProbeDB.log = { "1.00 combat=false budget: start, cap 30000 ms per stage",
        "1.00 combat=false budget: starting loop n=819200000", "1.00 combat=false budget: loop n=819200000 ok=true 5577 ms",
        "6.00 combat=false budget: starting loop n=1638400000", "6.00 combat=false budget: loop n=1638400000 ok=true 11229 ms",
        "40.0 combat=false life #11 PLAYER_LEAVING_WORLD() IsLoggedIn=true" }
    local out = G.readers.M10.fn()
    T.ok(type(out) == "table" and out ~= G.WAIT, "the stages are read")
    T.eq(#out.stages, 2)
    T.eq(out.stages[2].ms, 11229)
end)

test("M10 keeps the failed stage and both rates from a completed budget log", function()
    local _, _, G = session("forever")
    CTProbeDB.log = { "budget: start, cap 30000 ms per stage",
        "budget: calls n=400 ok=false 40 ms script ran too long",
        "budget: done. loop 110400 iterations per ms, calls 16134 per ms" }
    local out = G.readers.M10.fn()
    T.ok(out.done)
    T.eq(out.callsPerMs, 16134)
    T.eq(out.loopPerMs, 110400)
    T.eq(out.stages[1].ok, false)
    T.eq(out.stages[1].err, "script ran too long")
end)

test("M14 V1 V2 separate names, template outcomes and shape errors", function()
    local _, _, G = session("forever")
    local version, build = GetBuildInfo()
    local key = version .. "." .. build
    CTProbeDB.values, CTProbeDB.shapes = {}, {}
    T.eq(G.readers.M14.fn().saved, false)
    T.eq(G.readers.V2.fn().saved, false)
    CTProbeDB.values[key] = { Read = { { n = 1 }, { n = 0 }, { err = "unknown" } } }
    CTProbeDB.shapes[key] = { Other = { { n = 1 }, { err = "unknown" } } }
    CTProbeDB.collect = { stage = 14, lists = { values = { queue = {} } } }
    local values = G.readers.M14.fn()
    T.same(values, { saved = true, names = 1, templates = 3, errors = 1, empty = 1, withValues = 1 })
    local summary = G.readers.V1.fn()
    for field, count in pairs(values) do T.eq(summary[field], count) end
    T.eq(summary.collectStage, 14)
    T.eq(summary.valuesQueueLeft, 0)
    T.same(G.readers.V2.fn(), { saved = true, names = 1, templates = 2, errors = 1 })
end)

test("U4 keeps a secret number as a marker (Forever returns secret unit health)", function()
    local _, _, G = session("forever")
    H.stub(_G, "issecretvalue", function(x) return x == 4242 end)
    H.stub(_G, "UnitHealth", function() return 4242 end)
    local out = G.readers.U4.fn()
    T.same(out.health.v[1], { secret = true })
    T.ok(type(out.healthMax.v[1]) == "number", "a plain number is kept")
end)

test("M5 keeps its readings when string.format raises on a number past 32 bits (Classic Era)", function()
    local _, _, G = session("era")
    local real = string.format
    H.stub(string, "format", function(f, v, ...)
        if f == "%d" and v == 2 ^ 31 then error("integer overflow attempting to store 2147483648") end
        return real(f, v, ...)
    end)
    local out = G.readers.M5.fn()
    T.eq(out.hugeInt.ok, false, "the error is kept as the reading")
    T.ok(tostring(out.hugeInt.err):find("integer overflow", 1, true))
    T.ok(next(out.snippets) ~= nil, "the other readings are kept")
end)

test("W21 never calls SettingsCategoryMixin:Init", function()
    local st, _, G = session("era")
    local inits = 0
    local M = {}
    function M:Init() inits = inits + 1 end
    function M:GetQualifiedName() return tostring(self.name) end
    function M:SetParentCategory(p) self.parentCategory = p end
    function M:HasParentCategory() return self.parentCategory ~= nil end
    function M:GetID() return self.ID end
    function M:GetOrder() return self.order end
    H.stub(_G, "SettingsCategoryMixin", M)
    H.stub(_G, "CreateFromMixins", function(m) local t = {}; for k, v in pairs(m) do t[k] = v end return t end)
    local out = G.readers.W21.fn()
    T.eq(inits, 0, "Init (it takes Blizzard's id counter) is not called")
    T.eq(out.hasParent.v[1], true)
end)

test("W24 hides the panel before ShowUIPanel and does not call SetItemRef while a modifier key is down", function()
    local st, _, G = session("era")
    local shownAtCall, refs, down = nil, 0, true
    H.stub(_G, "ShowUIPanel", function(p) shownAtCall = p:IsShown() end)
    H.stub(_G, "HideUIPanel", function() end)
    H.stub(_G, "SetItemRef", function() refs = refs + 1 end)
    H.stub(_G, "IsModifierKeyDown", function() return down end)
    local done = false
    G.readers.W24.fn(function() done = true end)
    for _ = 1, 32 * 3 do st.advance(1 / 32) end
    T.eq(shownAtCall, false, "the panel is hidden when ShowUIPanel gets it")
    T.eq(refs, 0, "no SetItemRef while Shift, Ctrl or Alt is down")
    down = false
    for _ = 1, 32 * 3 do st.advance(1 / 32) end
    T.eq(refs, 1, "SetItemRef runs once the keys are up")
    T.ok(done)
end)

test("H4 loads no Blizzard add-on in combat and never the talent or trait UI on Forever", function()
    local st, _, G = session("forever")
    local loaded, combat = {}, true
    H.stub(_G, "InCombatLockdown", function() return combat end)
    H.stub(C_AddOns, "DoesAddOnExist", function() return true end)
    H.stub(C_AddOns, "LoadAddOn", function(n) loaded[#loaded + 1] = n; return true end)
    local done = false
    G.readers.H4.fn(function() done = true end)
    for _ = 1, 32 * 3 do st.advance(1 / 32) end
    T.same(loaded, {}, "nothing loads in combat")
    combat = false
    for _ = 1, 32 * 5 do st.advance(1 / 32) end
    T.ok(#loaded > 20, "the add-ons load after the combat")
    for _, n in ipairs(loaded) do T.ok(not n:find("Talent") and not n:find("Trait"), n .. " is a talent or trait UI") end
end)

test("W17 shows the hover frame only for a character above level 1 that has not read it, ", function()
    local st, fire, G = session("era")
    SlashCmdList.CTPROBE("gaps on")
    local f = G.hoverFrame
    T.ok(f, "the frame exists")
    local level = 1
    H.stub(_G, "UnitLevel", function() return level end)
    G.hoverUpdate()
    T.eq(f:IsShown(), false, "hidden on a fresh character")
    level = 20
    G.hoverUpdate()
    T.eq(f:IsShown(), true, "shown above level 1")
    CTProbeDB.gapsScenes = nil
    G.hoverUpdate()
    T.eq(f:IsShown(), false, "hidden with the scenes off")
    CTProbeDB.gapsScenes = true
    G.put("W17", { x = 1 }, "hover")
    G.hoverUpdate()
    T.eq(f:IsShown(), false, "hidden once read")
end)

test("T3 redacts the Equipment Sets line, made-by lines and nothing else", function()
    local st, _, G = session("era")
    H.stub(_G, "EQUIPMENT_SETS", "Equipment Sets: %s")
    H.stub(_G, "ITEM_CREATED_BY", "|cff00ff00<Made by %s>|r")
    H.stub(_G, "ITEM_WRAPPED_BY", "|cff00ff00<Gift from %s>|r")
    T.eq(G.nameLine("|cFFFFFFFFEquipment Sets: My Private Set|r"), true)
    T.eq(G.nameLine("Equipment Sets: A, B"), true)
    T.eq(G.nameLine("|cff00ff00<Made by Zed>|r"), true)
    T.eq(G.nameLine("Binds when picked up"), false)
    T.eq(G.nameLine("Equip: Increases your armor."), false)
end)

test("I6 paces item requests on Forever, packs rows, and skips when another character has it complete", function()
    local st, _, G = session("forever")
    CTProbeDB.harvest = { items = {} }
    for id = 1, 250 do CTProbeDB.harvest.items[id] = "{}" end
    local requests, perFrame, maxFrame = 0, 0, 0
    H.stub(C_Item, "GetItemInfo", function() return nil end)
    H.stub(C_Item, "RequestLoadItemDataByID", function() requests = requests + 1; perFrame = perFrame + 1 end)
    local ended, parts = false, 0
    local cstate = {}
    G.itemFieldsStage[2](cstate, function() ended = true end, function() parts = parts + 1 end)
    for _ = 1, 32 * 30 do
        if ended then break end
        maxFrame = math.max(maxFrame, perFrame); perFrame = 0
        st.advance(1 / 32)
    end
    T.ok(ended, "the stage ends when no answer comes (silence gives up)")
    T.ok(maxFrame <= 100, "at most 100 requests a frame on Forever: " .. maxFrame)
    T.eq(requests, 250)
    T.eq(G.db().I6.v.complete, true)
end)

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " I6 readiness requires a finished stage with at least one item", function()
        local _, _, G = session(client)
        local r = { v = { items = {} } }
        T.ok(not G.DONE.I6(r))
        r.v.complete = true
        T.ok(not G.DONE.I6(r))
        r.v.items[2589] = '{"p":13}'
        T.ok(G.DONE.I6(r))
        r.v.complete = nil
        T.ok(not G.DONE.I6(r))
    end)
end

test("I6 stores a row as a packed string", function()
    local st2, _, G2 = session("forever")
    CTProbeDB.harvest = { items = { [6948] = "{}" } }
    H.stub(C_Item, "GetItemInfo", function() return "Hearthstone", "l", 1, 1, 0, "t", "s", 1, "", 134414, 0, 1, 0, 0, 0, 0, 0, 0 end)
    local ended2 = false
    G2.itemFieldsStage[2]({}, function() ended2 = true end, function() end)
    for _ = 1, 32 * 5 do if ended2 then break end st2.advance(1 / 32) end
    T.eq(type(G2.db().I6.v.items[6948]), "string", "a row is a packed string")
end)

test("I6 is skipped when another character of this build has it complete", function()
    local st3, _, G3 = session("forever")
    G3.db()
    CTProbeDB.gaps[G3.build()]["OTHER-Race-60"] = { I6 = { v = { complete = true, items = {} } } }
    local skipped, noPart = false, nil
    G3.itemFieldsStage[2]({}, function(np) skipped = true; noPart = np end, function() end)
    T.ok(skipped and noPart == true, "the stage is skipped without a part")
    T.eq(G3.itemFieldsStage.parts(), 0)
end)

test("C7 records the chat line whether ChatFrame1 or CTProbe gets the event first, and not a line of a later frame", function()
    local st, fire, G = session("era")
    local cf = rawget(_G, "ChatFrame1")
    T.ok(cf and cf.AddMessage, "the fake client has ChatFrame1")
    -- the fake client's hooksecurefunc does nothing at this level: a working one, so the AddMessage hook runs
    H.stub(_G, "hooksecurefunc", function(t, name, fn)
        if type(t) == "string" then t, name, fn = _G, t, name end
        local orig = t[name]
        rawset(t, name, function(...) local r = orig(...); fn(...); return r end)
    end)
    SlashCmdList.CTPROBE("gaps on")
    cf:AddMessage("|cff888888 12:34:56|r a line")
    fire("CHAT_MSG_SAY", "x", "Foo")
    st.advance(0.1)
    T.ok(G.has("C7", "SAY"), "line before the event")
    fire("CHAT_MSG_YELL", "x", "Foo")
    cf:AddMessage("|cff888888 12:34:56|r a line")
    st.advance(0.1)
    T.ok(G.has("C7", "YELL"), "line after the event")
    fire("CHAT_MSG_EMOTE", "x", "Foo")
    st.advance(0.1)
    cf:AddMessage("|cff888888 12:34:56|r unrelated later line")
    st.advance(0.1)
    T.ok(not G.has("C7", "EMOTE"), "a line of a later frame is not the event's line")
end)

test("C8 separates channel choice from immediate kit repeats", function()
    local st, _, G = session("forever")
    local calls, out = {}, nil
    H.stub(_G, "PlaySound", function(id, ...)
        if type(id) ~= "number" or id == 0 or id == 99999999 then return end
        calls[#calls + 1] = { id, select("#", ...), ... }
        if #calls % 2 == 0 then return end
        return false, 731
    end)
    G.readers.C8.fn(function(row) out = row end)
    T.eq(#calls, 2)
    st.advance(1.9)
    T.eq(#calls, 2)
    st.advance(0.2)
    T.eq(#calls, 4)
    T.eq(out, nil)
    st.advance(2)
    local kit = calls[1][1]
    T.same(calls, { {kit, 1, "SFX"}, {kit, 0}, {kit, 0}, {kit, 0}, {kit, 1, "SFX"}, {kit, 1, "SFX"} })
    for _, pair in ipairs({out.controls.default, out.controls.sfx}) do
        T.ok(pair.elapsed >= 2)
        T.same(pair.first, { n = 2, v = { false, "number" } })
        T.eq(pair.repeatCall.n, 0)
    end
end)

test("C8 skips delayed sounds if combat begins", function()
    local st, _, G = session("era")
    local calls, out = 0, nil
    H.stub(_G, "PlaySound", function() calls = calls + 1 end)
    G.readers.C8.fn(function(row) out = row end)
    local initial = calls
    H.stub(_G, "InCombatLockdown", function() return true end)
    st.advance(5)
    T.eq(calls, initial)
    T.eq(out.controls.interrupted, true)
    T.eq(out.controls.default, nil)
end)

test("P7 plays the tick once and I17 reads and cancels the timeline events in one call", function()
    local st, _, G = session("forever")
    local ticks = 0
    local play = PlaySoundFile
    H.stub(_G, "PlaySoundFile", function(path, ...) if tostring(path):find("tick.ogg", 1, true) then ticks = ticks + 1 end return play(path, ...) end)
    G.readers.P7.fn()
    T.eq(ticks, 1, "the tick plays once")
    H.stub(_G, "EditModeManagerFrame", { IsShown = function() return false end })
    local calls = {}
    H.stub(_G, "C_EncounterTimeline", {
        AddEditModeEvents = function() calls[#calls + 1] = "add" end,
        GetEventList = function() return { 1, 2 } end,
        GetEventInfo = function() return { duration = 5 } end,
        CancelEditModeEvents = function() calls[#calls + 1] = "cancel" end })
    local out
    G.readers.I17.fn(function(v) out = v end)
    T.same(calls, { "add", "cancel" }, "add and cancel happen with no frame between")
    T.ok(out and out.closed.list.count == 2)
end)

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " readiness requires bank open, breath and the right vendor variants", function()
        local _, _, G = session(client)
        local function done(id) return G.collected({ id = id, cat = "B" }) end
        G.put("I7", { containers = {} }, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
        G.put("I18", { args = {} }, "EXHAUSTION")
        G.put("I3", { cost = 1 }, "repair")
        T.eq(done("I7"), false)
        T.eq(done("I18"), false)
        T.eq(done("I3"), client == "era")
        G.put("I7", { containers = {} }, "BANKFRAME_OPENED")
        G.put("I18", { args = {} }, "BREATH")
        G.put("I3", { cost = 0 }, "norepair")
        for _, id in ipairs({ "I3", "I7", "I18" }) do T.ok(done(id)) end
    end)
end

test("Forever readiness combines current scenes without suggesting bulk collection", function()
    local _, _, G = session("forever")
    local other = {}
    G.db()
    CTProbeDB.gaps[G.build()]["WARRIOR-Human-10"] = other
    for id, names in pairs({
        I13 = { "options", "quests", "empty" },
        U6 = { "friendly", "dead", "hostile", "neutralAttackable", "player", "tapped" },
        C7 = { "SAY", "CHANNEL", "SYSTEM", "YELL" },
    }) do
        local gap = { id = id, cat = "B" }
        for i = 1, #names - 1 do G.put(id, { ok = true }, names[i]) end
        T.eq(G.collected(gap), false)
        other[id] = { v = { [names[#names]] = { ok = true } } }
        T.ok(G.collected(gap))
    end
    G.report()
    T.ok(not CP.has("type /ctp collect"))
end)

test("v20: I17 reads the timeline with Edit Mode open without adding events, and waits for Edit Mode once the closed reading is saved", function()
    local st, _, G = session("forever")
    local calls, list = {}, {}
    H.stub(_G, "C_EncounterTimeline", {
        AddEditModeEvents = function() calls[#calls + 1] = "add"; return 0 end,
        GetEventList = function() return list end,
        GetEventInfo = function() return { duration = 5 } end,
        CancelEditModeEvents = function() calls[#calls + 1] = "cancel" end })
    local shown = false
    H.stub(_G, "EditModeManagerFrame", { IsShown = function() return shown end })
    G.put("I17", { add = { n = 1, v = { 0 } }, list = { count = 0 } }) -- the v19 reading, saved with Edit Mode closed
    local out = "none"
    G.readers.I17.fn(function(v) out = v end)
    T.eq(out, G.WAIT, "Edit Mode closed and the closed reading saved: wait")
    shown = true
    G.readers.I17.fn(function(v) out = v end)
    list = { 1, 2, 3 } -- Blizzard adds the events a frame after Edit Mode opens
    st.advance(0.2)
    T.same(calls, {}, "the reader never adds or cancels events with Edit Mode open")
    T.eq(out.open.list.count, 3)
    T.eq(out.closed.add.v[1], 0, "the v19 reading is kept as the closed one")
end)

test("v20: I17's closed reading keeps an Edit Mode reading, and only the Edit Mode reading counts as collected", function()
    local _, _, G = session("forever")
    H.stub(_G, "C_EncounterTimeline", { AddEditModeEvents = function() return 0 end, GetEventList = function() return { 1 } end,
        GetEventInfo = function() return {} end, CancelEditModeEvents = function() end })
    H.stub(_G, "EditModeManagerFrame", { IsShown = function() return false end })
    local g17
    for _, g in ipairs(G.gapList or {}) do if g.id == "I17" then g17 = g end end
    g17 = g17 or { id = "I17", cat = "B" }
    G.put("I17", { open = { list = { count = 3 } } }) -- a character that read Edit Mode first
    T.ok(G.collected(g17), "the Edit Mode reading counts")
    local out
    G.readers.I17.fn(function(v) out = v end)
    T.eq(out.open.list.count, 3, "the closed reading keeps the Edit Mode one")
    G.put("I17", { closed = out.closed })
    T.eq(G.collected(g17), false, "a closed reading alone does not count")
end)

test("v20: with Edit Mode open and no timeline event, I17 saves the settings and does not say the events were read", function()
    local st, _, G, pns = session("forever")
    H.stub(_G, "C_EncounterTimeline", { AddEditModeEvents = function() return 0 end, GetEventList = function() return {} end,
        GetEventInfo = function() return {} end, CancelEditModeEvents = function() end })
    H.stub(_G, "EditModeManagerFrame", { IsShown = function() return true end })
    local out
    G.readers.I17.fn(function(v) out = v end)
    st.advance(2)
    T.eq(out.open.list.count, 0)
    local said = table.concat(CTProbeDB.log or {}, "\n")
    T.eq(said:find("timeline events read", 1, true), nil)
    T.ok(said:find("no timeline events with Edit Mode open", 1, true))
end)

test("v20: opening Edit Mode reads I17 by itself when the scenes are on", function()
    local st, _, G = session("forever")
    local callbacks = {}
    H.stub(_G, "EventRegistry", { RegisterCallback = function(_, e, fn) callbacks[e] = fn end, TriggerEvent = function(_, e) if callbacks[e] then callbacks[e]() end end })
    SlashCmdList.CTPROBE("gaps on")
    T.ok(callbacks["EditMode.Enter"], "the reader listens for Edit Mode")
    H.stub(_G, "C_EncounterTimeline", { AddEditModeEvents = function() return 0 end, GetEventList = function() return { 7 } end,
        GetEventInfo = function() return { duration = 5 } end, CancelEditModeEvents = function() end })
    H.stub(_G, "EditModeManagerFrame", { IsShown = function() return true end })
    EventRegistry:TriggerEvent("EditMode.Enter")
    st.advance(1)
    local rec = G.db().I17
    T.ok(rec and rec.v and rec.v.open, "the Edit Mode reading is saved")
    T.eq(rec.v.open.list.count, 1)
end)

test("U6 records both friendly reaction directions independently", function()
    local st, fire, G = session("forever")
    H.stub(_G, "GetBuildInfo", function() return "1.60.1", "71427", "", 16001 end)
    SlashCmdList.CTPROBE("gaps watch")
    for k, v in pairs({ UnitExists = true, UnitIsUnit = false, UnitIsPlayer = false, UnitIsDead = false,
        UnitIsTapDenied = false, UnitCanAttack = false, UnitIsFriend = true }) do
        H.stub(_G, k, function() return v end)
    end
    H.stub(_G, "UnitReaction", function(a, b)
        if a == "player" and b == "target" then return 5 end
        if a == "target" and b == "player" then return 4 end
    end)
    fire("PLAYER_TARGET_CHANGED"); st.advance(0.1)
    local rec = G.db().U6.v.friendly
    T.same(rec.reaction, { n = 1, v = { 5 } })
    T.same(rec.targetReaction, { n = 1, v = { 4 } })
end)

test("v20: U6 reads a red creature as hostile and moves a v19 yellow hostile reading to neutralAttackable", function()
    local st, fire, G = session("era")
    SlashCmdList.CTPROBE("gaps on")
    G.put("U6", { reaction = { n = 1, v = { 4 } } }, "hostile")
    G.rebuildStatus()
    T.eq(G.has("U6", "hostile"), false, "the v19 yellow reading is no longer hostile")
    T.ok(G.has("U6", "neutralAttackable"))
    T.eq(CTProbeDB.gapsStatus.U6_hostile, nil)
    local stubs = { UnitExists = true, UnitIsUnit = false, UnitIsPlayer = false, UnitIsDead = false, UnitIsTapDenied = false, UnitCanAttack = true,
        UnitIsFriend = false, UnitReaction = 2 }
    for k, v in pairs(stubs) do H.stub(_G, k, function() return v end) end
    fire("PLAYER_TARGET_CHANGED"); st.advance(0.1)
    T.ok(G.has("U6", "hostile"), "a red creature is read as hostile")
end)

test("v20: U6 reads a yellow attackable creature as neutralAttackable and an attackable friendly unit apart", function()
    local st, fire, G = session("era")
    SlashCmdList.CTPROBE("gaps on")
    local stubs = { UnitExists = true, UnitIsUnit = false, UnitIsPlayer = false, UnitIsDead = false, UnitIsTapDenied = false, UnitCanAttack = true,
        UnitIsFriend = false, UnitReaction = 4 }
    for k, v in pairs(stubs) do H.stub(_G, k, function() return v end) end
    fire("PLAYER_TARGET_CHANGED"); st.advance(0.1)
    T.ok(G.has("U6", "neutralAttackable"), "a yellow attackable creature")
    T.eq(G.has("U6", "hostile"), false)
    T.eq(G.has("U6", "neutral"), false, "neutral stays the yellow unit that cannot be attacked")
    H.stub(_G, "UnitReaction", function() return 5 end)
    fire("PLAYER_TARGET_CHANGED"); st.advance(0.1)
    T.ok(G.has("U6", "attackableFriendly"), "a duel or free-for-all target is not neutral")
end)

test("v20: the U6 fix at login keeps a yellow attackable reading already there", function()
    local _, _, G = session("era")
    G.put("U6", { reaction = { n = 1, v = { 4 } }, mark = "v20" }, "neutralAttackable")
    G.put("U6", { reaction = { n = 1, v = { 4 } }, mark = "v19" }, "hostile")
    G.rebuildStatus()
    T.eq(G.db().U6.v.neutralAttackable.mark, "v20")
    T.eq(G.db().U6.v.hostile, nil)
end)

test("v20: I10 starts a pick-up only on an item lock or a cursor that leaves the default", function()
    local st, fire, G = session("era")
    SlashCmdList.CTPROBE("gaps on")
    for _ = 1, 4 do fire("CURSOR_CHANGED", true, 0, 0, 0); st.advance(3) end
    T.eq(G.has("I10"), false, "the default cursor alone is no pick-up")
    fire("ITEM_LOCK_CHANGED", 0, 1); st.advance(0.1); fire("CURSOR_CHANGED", false, 1, 0, 0)
    T.ok(G.has("I10", "pickup1"))
    T.eq(#G.db().I10.v.pickup1, 2, "both events of the pick-up")
end)

test("v21: C1 saves every console command row packed as a string beyond the 60+5 sample", function()
    local _, _, G = session("era")
    local list = {}
    for i = 1, 80 do list[i] = { command = "cmd" .. i, category = 1, commandType = i <= 70 and 1 or 0, help = "help " .. i } end
    H.stub(_G, "ConsoleGetAllCommands", function() return list end)
    local out = G.readers.C1.fn()
    T.eq(out.n, 80)
    T.eq(#out.others, 60, "legacy sample kept")
    T.eq(#out.cvarSample, 5, "legacy cvar sample kept")
    T.eq(#out.rows, 80, "every row is saved")
    T.eq(type(out.rows[1]), "string", "rows are packed as strings")
    T.ok(out.rows[80]:find('"command":"cmd80"', 1, true), "last row is present")
end)

test("v21: C2 saves full macro icon lists packed in chunks in picker order", function()
    local _, _, G = session("era")
    local oldChunk = G.C2_CHUNK
    G.C2_CHUNK = 5
    T.finally(function() G.C2_CHUNK = oldChunk end)
    local icons = {}
    for i = 1, 13 do icons[i] = 130000 + i end
    H.stub(_G, "GetMacroIcons", function(t) for i, v in ipairs(icons) do t[i] = v end return t end)
    local out = G.readers.C2.fn()
    T.eq(out.GetMacroIcons.filled, 13)
    T.eq(#out.GetMacroIcons.chunks, 3, "13 icons in chunks of 5 -> 3 chunks")
    T.eq(out.GetMacroIcons.chunks[1], "[130001,130002,130003,130004,130005]")
    T.eq(out.GetMacroIcons.chunks[3], "[130011,130012,130013]")
end)

for _, client in ipairs({ "era", "forever" }) do
    test(client .. " W13 resumes by name when the sorted frame list changes", function()
        local st, _, G = session(client)
        G.W13_PART = 5
        CreateFrame("Frame", "000OldFrame")
        SlashCmdList.CTPROBE("gaps read W13")
        st.advance(0.5)
        local first = G.db().W13.v.frames
        T.ok(first["000OldFrame"])
        _G["000OldFrame"] = nil
        CreateFrame("Frame", "000NewFrame")
        CreateFrame("Frame", "001NewFrame")
        G.W13_PART = 50000
        G.frameParentsStage[2]({}, function() end, function() error("expected final part") end)
        for _ = 1, 200 do if G.db().W13.v.complete then break end; st.advance(0.05) end
        local capture = G.db().W13.v
        T.ok(capture.complete)
        T.ok(capture.frames["000NewFrame"] and capture.frames["001NewFrame"], "new frames before the old cursor")
        T.eq(capture.frames["000OldFrame"], nil)
        local count = 0
        for _ in pairs(capture.frames) do count = count + 1 end
        T.eq(count, capture.total)
    end)
end

test("W13 enumeration failure preserves previous readings without reporting success", function()
    local st, _, G = session("era")
    local old = { v = { total = 1, complete = true, frames = { UIParent = '{"root":true}' } } }
    G.db().W13 = old
    local text = G.text
    G.text = function(s) if s == "UIParent" then error("enumeration interrupted") end return text(s) end
    SlashCmdList.CTPROBE("gaps read W13")
    st.advance(0.5)
    T.ok(G.db().W13 == old)
    old.v.complete = false
    T.eq(G.frameParentsStage.parts(), 0)
    local skipped
    G.frameParentsStage[2]({}, function(noPart) skipped = noPart end, function() error("unexpected retry") end)
    T.eq(skipped, true, "a failed zero-part scan cannot add a reload")
    T.ok(G.db().W13 == old)
    for _, line in ipairs(CTProbeDB.log or {}) do
        T.ok(not line:find("gaps: W13 read", 1, true), "failed scan must not log success")
    end
end)

test("v21: W13 reads every named frame in resumable parts over /reload", function()
    local st, _, G = session("era")
    local oldPart, oldFrame = G.W13_PART, G.W13_FRAME
    G.W13_PART, G.W13_FRAME = 5, 2
    T.finally(function() G.W13_PART, G.W13_FRAME = oldPart, oldFrame end)
    SlashCmdList.CTPROBE("gaps read W13")
    for _ = 1, 50 do st.advance(0.05) end
    local rec = G.db().W13
    T.ok(rec and rec.v, "first part saved")
    T.eq(rec.v.complete, false, "not complete after first part")
    T.eq(CTProbeDB.w13Pos, 6, "resume position saved")
    T.eq(CTProbeDB.gapsStatus.W13_complete, nil)
    local hasW13Read = false
    for _, line in ipairs(CTProbeDB.log or {}) do if line:find("gaps: W13 read", 1, true) then hasW13Read = true end end
    T.eq(hasW13Read, false, "a partial W13 part must not log 'gaps: W13 read'")
    -- Resume until all frames are read (simulating reloads via repeated /ctp gaps read W13)
    local guard = 0
    while not (G.db().W13 and G.db().W13.v and G.db().W13.v.complete) do
        guard = guard + 1
        assert(guard < 500, "W13 should finish")
        SlashCmdList.CTPROBE("gaps read W13")
        for _ = 1, 50 do st.advance(0.05) end
    end
    local count = 0
    for _, v in pairs(G.db().W13.v.frames) do count = count + 1; T.eq(type(v), "string") end
    T.eq(count, G.db().W13.v.total, "every named frame was read")
    T.eq(CTProbeDB.w13Pos, nil, "resume position cleared on completion")
    T.eq(CTProbeDB.gapsStatus.W13_complete, true, "status flag set on completion")
end)

test("v21: I10 keeps a pick-up open while held and records putdownEmpty and putdownSame", function()
    local st, fire, G = session("era")
    SlashCmdList.CTPROBE("gaps on")
    -- Pick up from (0, 7), wait 6 seconds (longer than idle window), drop into empty slot (0, 6)
    H.stub(_G, "GetCursorInfo", function() return "item", 4865 end)
    fire("CURSOR_CHANGED", false, 1, 0, 0)
    fire("ITEM_LOCK_CHANGED", 0, 7)
    fire("ITEM_LOCKED", 0, 7)
    st.advance(6)
    H.stub(_G, "GetCursorInfo", function() return nil end)
    fire("CURSOR_CHANGED", true, 0, 1, 0)
    fire("ITEM_LOCK_CHANGED", 0, 6)
    fire("ITEM_UNLOCKED", 0, 6)
    fire("ITEM_UNLOCKED", 0, 7) -- trailing unlock on source slot
    T.ok(G.has("I10", "putdownEmpty"), "empty-slot put-down recorded")
    T.eq(#G.db().I10.v.putdownEmpty, 7, "all 7 events including trailing source unlock kept in one burst")
    -- Next burst after idle gap: pick up (0, 6) and put back in same slot (0, 6)
    st.advance(6)
    H.stub(_G, "GetCursorInfo", function() return "item", 4865 end)
    fire("ITEM_LOCKED", 0, 6)
    H.stub(_G, "GetCursorInfo", function() return nil end)
    fire("ITEM_UNLOCKED", 0, 6)
    fire("CURSOR_CHANGED", true, 0, 1, 0)
    T.ok(G.has("I10", "putdownSame"), "same-slot put-down recorded")
    T.eq(#G.db().I10.v.putdownSame, 3, "trailing CURSOR_CHANGED kept in putdownSame")
end)

test("the dry run's keys are written for tools/test_ctprobe_gaps.py", function()
    os.execute("mkdir -p build")
    local fh = assert(io.open("build/ctprobe-gaps-run.json", "w"))
    local parts = {}
    for _, client in ipairs({ "era", "forever", "era_empty", "forever_empty" }) do
        local q = {}
        for _, id in ipairs(written[client] or {}) do q[#q + 1] = '"' .. id .. '"' end
        parts[#parts + 1] = '"' .. client .. '": [' .. table.concat(q, ", ") .. "]"
    end
    fh:write("{" .. table.concat(parts, ", ") .. "}\n")
    fh:close()
end)

finish()
