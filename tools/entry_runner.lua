-- Offline runner for addon code. Prototype for issue 94: it reads its own spec file, not a plan.
--
--   luajit tools/entry_runner.lua SPEC.json      (from the repository root; prints the result as JSON)
--
-- SPEC.json: { "toc": "path/Addon.toc", "level": 4,
--              "mocks": { "GetItemInfo": [ {"args": [1], "returns": ["A"]}, {"returns": ["Z"]} ],
--                         "C_Item.GetItemCount": {"returns": [3]} },
--              "mockAfterLoad": false,
--              "steps": [ {"call": {"addon": "A", "entry": "add", "args": [1, 2]}, "returns": [3]},
--                         {"call": {"addon": "A", "entry": "boom"}, "throws": "bad input"},
--                         {"event": {"name": "MERCHANT_SHOW", "args": []}},
--                         {"mockCalls": {"api": "GetItemInfo", "count": 2}},
--                         {"reload": true} ] }
-- Level 3 also takes "savedVariables": {"AddonDB": {...}}, and "groups": [{"label", "mocks", "savedVariables", "steps"}]
-- in place of "steps": each group gets a fresh load. Level 4 adds {"wait": seconds} steps. Level 9 also accepts "failOnError": true
-- to fail the run when an error reaches the default error handler.
-- Everything in a spec is data. A step can only call an entry the addon registered through CheckThat.Entry.
-- Mocks are set before the addon loads (a file-scope "local f = f" then sees them) unless mockAfterLoad is set,
-- and the earlier values come back when the run ends. Every step result says whether mocks were in play.
local Runner = {}
-- CheckThat.Commands' checks (App.DeclareCommands in CheckThat/Model/App.lua, which needs the whole addon), on CheckThat's own Plan
-- rules. tests/test_app.lua checks that both give the same answers.
function Runner.declareCommands(Plan, addon, list)
    if type(addon) ~= "string" or #addon > Plan.ADDON_MAX or not addon:match(Plan.ADDON_NAME) then return false end
    if type(list) ~= "table" or #list == 0 or #list > Plan.COMMANDS_MAX then return false end
    for _, c in ipairs(list) do if Plan.CommandProblem(c, addon) then return false end end
    return true
end
local loadfile = loadfile -- read now: the fake client hides it from addon code, and CheckThat's modules load during a load
local hostPackage = package
local getinfo, getlocal, realMetatable = debug.getinfo, debug.getlocal, debug.getmetatable
local nativePcall, nativeXpcall = pcall, xpcall

-- The newest offline level. A plan without a level runs at level 1, so its results do not change.
Runner.LEVEL = 11
-- What ct test runs when a test names no level. Level 11 since the owner's decision of 2026-12-28: six addons passed the same tests at 10 and 11 (#1142).
Runner.DEFAULT = 11
-- Level 10 is level 9 with Blizzard's own UI code on every load (#1129). Without the code it stops: it never uses the packaged copies alone.
function Runner.needsSource(client, level)
    return ("offline level %d runs Blizzard's own UI code, and the code for %s is not set up. Run once: ct setup --ui-source %s. To run without the code, name level 9"):format(level or 10, client, client)
end
-- The CheckThat API level each public function came in (docs/agent-integration.md, "Since api"). ct test's checkThat = { api = n }
-- leaves out every function above n. tools/test_ct.py fails when Facts.API() has a function this list lacks.
Runner.API_SINCE = { Report = 1, Entry = 2, OnRun = 3, ActiveRun = 3, Commands = 4, Snapshot = 5 }

-- The APIs a spec may mock. The runner owns this list; a spec cannot add to it. A name here needs a test.
Runner.MOCKABLE = {}
for _, n in ipairs({ "GetItemInfo", "GetItemCount", "C_Item.GetItemInfo", "C_Item.GetItemCount", "GetMoney", "GetTime",
    "UnitName", "IsInGuild", "GetNumGroupMembers", "GetContainerNumFreeSlots", "C_Container.GetContainerNumFreeSlots",
    "C_Container.GetContainerItemInfo",
    -- the read-only vendor, trainer and auction window calls CTProbe records (#240); the calls that buy, learn or bid stay off the list
    "GetMerchantNumItems", "GetMerchantItemInfo", "GetMerchantItemLink", "GetMerchantItemID", "GetNumTrainerServices", "GetTrainerServiceInfo",
    "GetTrainerServiceCost", "GetTrainerServiceSkillReq", "GetTrainerServiceLevelReq", "IsTradeskillTrainer", "GetTrainerServiceTypeFilter",
    "GetNumAuctionItems", "GetAuctionItemInfo", "GetAuctionItemLink",
    -- Forever's vendor row and auction house results return tables (#234)
    "C_MerchantFrame.GetItemInfo", "C_AuctionHouse.GetBrowseResults", "C_AuctionHouse.HasFullBrowseResults", "C_AuctionHouse.GetNumItemSearchResults",
    "C_AuctionHouse.HasFullItemSearchResults", "C_AuctionHouse.GetItemSearchResultInfo", "C_AuctionHouse.GetItemKeyInfo",
    "C_AuctionHouse.GetNumCommoditySearchResults", "C_AuctionHouse.HasFullCommoditySearchResults", "C_AuctionHouse.GetCommoditySearchResultInfo" }) do Runner.MOCKABLE[n] = true end

-- From level 5 a spec may also mock any function the client's surface lists (#214), except Lua's own (H.luaFunction) and these: the
-- fake client's taint, frame, combat, error and timer model rests on them, so a mock would fake that model rather than a game answer.
-- A name ending in "." covers its whole table.
Runner.UNMOCKABLE = {}
for _, n in ipairs({ "CreateFrame", "hooksecurefunc", "issecurevariable", "issecure", "securecall", "securecallfunction", "secureexecuterange",
    "forceinsecure", "InCombatLockdown", "RunScript", "seterrorhandler", "geterrorhandler", "C_Timer." }) do Runner.UNMOCKABLE[n] = true end

-- Whether a spec may mock api. surface is the level 5 client surface, or nil below level 5 (the closed list only). A name the surface
-- lacks is allowed here: the load step then fails it as a function the client does not have.
function Runner.mockable(api, surface, H)
    if Runner.MOCKABLE[api] then return true end
    if not surface then return false end
    local ns = api:match("^([^%.]+)%.")
    return not (H.luaFunction(api) or Runner.UNMOCKABLE[api] or (ns and Runner.UNMOCKABLE[ns .. "."]))
end

-- H4 records availability separately from loadability. Keep the prior fallback
-- for unprobed panels, including the deliberately skipped Forever talent UI.
local function stockAddons(era)
    local catalog = {}
    local function add(names, demand, reason)
        for suffix in names:gmatch("%S+") do
            local name = "Blizzard_" .. suffix
            catalog[name:lower()] = { name = name, fields = { loadondemand = demand and "1" or "0" }, reason = reason }
        end
    end
    add("BarbershopUI BlackMarketUI CombatLog DeathRecap GlyphUI GuildUI ItemAlterationUI LookingForGroupUI MapCanvas " ..
        "OrderHallUI ScrappingMachineUI Settings SharedMapDataProviders SharedXML SocialUI Soulbinds StoreUI SubZoneMap TalkingHeadUI VoidStorageUI", true)
    add("BattlefieldMap Calendar CombatText DebugTools GMChatUI InspectUI ItemSocketingUI MacroUI RaidUI TalentUI TrainerUI", true)
    add("GroupFinder_VanillaStyle", true) -- not in H4: the census of both clients has its frames, which the login loads
    if era then
        add("ArenaUI AuctionUI BindingUI CraftUI TradeSkillUI", true)
        add("AchievementUI AuctionHouseUI GuildBankUI", true, "WRONG_GAME_TYPE")
        add("PetBattleUI", false, "WRONG_GAME_TYPE")
    else
        add("AchievementUI AuctionHouseUI ClassTalentUI Collections FlightMap GuildBankUI ItemUpgradeUI PlayerChoice " ..
            "Professions ProfessionsBook WeeklyRewards", true)
        add("ChallengesUI EncounterJournal PVPUI", true, "WRONG_GAME_TYPE")
    end
    return catalog
end
local STOCK_ADDONS = { era = stockAddons(true), forever = stockAddons(false) }

-- An absolute path (/x, C:\x, C:/x or \\server\x) is kept; any other is under root.
local function pathJoin(root, p)
    if p:sub(1, 1) == "/" or p:match("^%a:[/\\]") or p:sub(1, 2) == "\\\\" then return p end
    return root .. "/" .. p
end
Runner.pathJoin = pathJoin

local function deepEq(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not deepEq(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- got is a packed list (n counts trailing nils); want is a decoded array.
local function sameList(got, want)
    if got.n ~= #want then return false end
    for i = 1, got.n do if not deepEq(got[i], want[i]) then return false end end
    return true
end

local function show(list)
    local parts = {}
    for i = 1, list.n or #list do parts[i] = tostring(list[i]) end
    return "[" .. table.concat(parts, ", ") .. "]"
end

local function pack(...) return { n = select("#", ...), ... } end

-- Mocks. A mock replaces one global (or one field of a table global) with a function that answers from rules.
local function walk(path, create)
    local parts = {}
    for p in path:gmatch("[^%.]+") do parts[#parts + 1] = p end
    local t = _G
    for i = 1, #parts - 1 do
        if type(t[parts[i]]) ~= "table" then
            if not create then return nil end
            t[parts[i]] = {}
        end
        t = t[parts[i]]
    end
    return t, parts[#parts]
end

local function copyValue(v)
    if type(v) ~= "table" then return v end
    local c = {}
    for k, x in pairs(v) do c[k] = copyValue(x) end
    return c
end

-- One rule ({ args, returns }) or a list of them, as a list.
local function ruleList(rules)
    if rules.returns or rules.args then return { rules } end
    return rules
end

-- box.rules is read at each call, so ctx.mock can change the answers of a mock already in place: a file-scope capture of the
-- mock sees the change too.
local function makeMock(box, counts, api, observe)
    return function(...)
        counts[api] = (counts[api] or 0) + 1
        local args = pack(...)
        for _, rule in ipairs(box.rules) do
            local ok = true
            for i, want in ipairs(rule.args or {}) do
                if not deepEq(args[i], want) then ok = false; break end
            end
            if ok then -- n keeps the nils of a recording; a table return is a fresh copy each call, as the game's is
                if observe then observe(api, "matched") end
                local out, want = {}, rule.returns or {}
                for i = 1, rule.n or #want do out[i] = copyValue(want[i]) end
                return unpack(out, 1, rule.n or #want)
            end
        end
        if observe then observe(api, "unmatched") end
    end
end

-- boxes maps each mocked name to the box its mock reads (see makeMock).
local function applyMock(api, rules, counts, saved, boxes, observe)
    local t, key = walk(api, true)
    saved[#saved + 1] = { t = t, key = key, old = t[key] }
    boxes[api] = { rules = ruleList(rules) }
    t[key] = makeMock(boxes[api], counts, api, observe)
end

local function applyMocks(mocks, counts, saved, boxes, observe)
    for api, rules in pairs(mocks or {}) do applyMock(api, rules, counts, saved, boxes, observe) end
end

local function restoreMocks(saved)
    for i = #saved, 1, -1 do saved[i].t[saved[i].key] = saved[i].old end
end

-- Loads every file a TOC lists (following its XML files, see H.tocFiles), with the addon's own (name, ns) arguments.
-- The Lua 5.1 scanner (tools/lua51_check.lua) runs over every file first: LuaJIT accepts syntax the game rejects.
-- An escape the game reads as a plain letter (\x, \M) is a warning, not a failure (#375): the file loads with the string
-- Lua 5.1 makes of it (Lua51.fixText). Returns chunks, nil, warnings or false, err.
local tocCompileCache = {}
local function materializeChunks(H, items)
    local chunks = {}
    for i = 1, #items do
        local it = items[i]
        if it.widget then
            local def = it.widget
            chunks[i] = function() H.xmlWidget(def) end
        else
            chunks[i] = it.chunk
            if it.guarded then
                chunks.guarded = chunks.guarded or {}
                chunks.guarded[it.chunk] = it.guarded
            end
            if it.moduleFile then chunks[it.chunk] = it.moduleFile end
        end
    end
    return chunks
end
-- TOC text already passed the scanner. Keep the host compiler for late loads.
local hostJitOff = jit and jit.off
local function nojitChunk(fn)
    if hostJitOff and type(fn) == "function" then hostJitOff(fn, true) end
    return fn
end
local function compileChunk(code, name, mode)
    local fn, err = loadstring(code, name, mode)
    if fn then nojitChunk(fn) end
    return fn, err
end
-- LuaJIT's bytecode (not stripped) starts with ESC LJ, a version, the flags, and the length and text of the chunk name. Both numbers are
-- ULEB128. Gives the same code under another name, for messages and stack traces.
local function renameChunk(code, name)
    local function number(at)
        local value, scale, byte = 0, 1
        repeat
            byte = code:byte(at)
            value, scale, at = value + byte % 128 * scale, scale * 128, at + 1
        until byte < 128
        return value, at
    end
    local _, lengthAt = number(5)
    local length, nameAt = number(lengthAt)
    local bytes, left = "", #name
    while left >= 128 do bytes, left = bytes .. string.char(left % 128 + 128), math.floor(left / 128) end
    return code:sub(1, lengthAt - 1) .. bytes .. string.char(left) .. name .. code:sub(nameAt + length)
end
-- A cache entry that the same text in another folder made, with the paths of this file. Each finding starts with the path.
local function movedEntry(entry, file)
    local findings = {}
    for i, m in ipairs(entry.findings) do findings[i] = file .. m:sub(#entry.file + 1) end
    return { findings = findings, usesFreeze = entry.usesFreeze, hasGuardedText = entry.hasGuardedText, bytecode = renameChunk(entry.bytecode, "@" .. file) }
end
local SecretGuard -- tools/secret_guard.lua, set by Runner.run
local function compileToc(Lua51, H, path, tocOpts)
    local cacheKey
    if tocOpts and tocOpts.cache then
        cacheKey = table.concat({ tostring(path), tostring(tocOpts.client), tostring(tocOpts.xml), tostring(tocOpts.xmlCaseless), tostring(tocOpts.l9), tostring(tocOpts.secrets) }, "\0")
        local hit = tocCompileCache[cacheKey]
        if hit then
            local outWarn = tocOpts.warnings or {}
            for _, w in ipairs(hit.warnings) do outWarn[#outWarn + 1] = w end
            if not hit.ok then return false, hit.err end
            return materializeChunks(H, hit.items), nil, outWarn
        end
    end
    local ownWarn = {}
    local optsForToc = tocOpts
    if cacheKey then
        optsForToc = {}
        for k, v in pairs(tocOpts) do optsForToc[k] = v end
        optsForToc.warnings = ownWarn
    end
    -- The option secrets (#1176): an operation on a secret value that the game forbids fails in the addon's code.
    local function rewrite(text, file)
        local code, why = SecretGuard.rewrite(text)
        if code then
            local fine
            fine, why = compileChunk(code, "@" .. file)
            if not fine then code = nil end
        end
        if not code then ownWarn[#ownWarn + 1] = ("%s: operations on secret values are not checked in this file: %s"):format(file, tostring(why)) end
        return code
    end
    if tocOpts and tocOpts.secrets then
        if not cacheKey then ownWarn = tocOpts.warnings or ownWarn; tocOpts.warnings = ownWarn end
        optsForToc.rewrite = rewrite
    end
    local files, err = H.tocFiles(path, optsForToc)
    if not files then
        if cacheKey then tocCompileCache[cacheKey] = { ok = false, err = err, warnings = ownWarn } end
        return false, err
    end
    local secrets = tocOpts and tocOpts.secrets
    local found, warnings, fix = {}, cacheKey and ownWarn or (tocOpts and tocOpts.warnings or {}), {}
    local sources, usesFreeze = {}, false
    local bc = hostPackage.loaded["checkthat.binCache"]
    local compilerStamp = type(bc) == "table" and bc.enabled() and bc.stamps.tocCompiler or nil
    local fileHits, fileStamps, fileFindings, fileFreezes, fileGuardedWarn = {}, {}, {}, {}, {}
    local function stampOf(file)
        local fh = io.open(file, "rb")
        if not fh then return nil end
        local raw = fh:read("*a"); fh:close()
        -- Without the path: a project that copies its addon to a new folder for each run uses the same entries (#1296).
        return bc.hashBytes(raw .. "\0" .. tostring(secrets and true or false) .. "\0" .. compilerStamp), raw
    end
    -- The file is read more than once on the way here. An edit in between must not go into the cache under the old text.
    local function keep(file, chunk, hasGuardedText)
        local stamp = fileStamps[file]
        if not stamp or not string.dump or stampOf(file) ~= stamp then return end
        bc.put("tocf_" .. stamp:sub(1, 20), stamp, { file = file, findings = fileFindings[file] or {}, usesFreeze = fileFreezes[file] or false,
            guardedWarn = fileGuardedWarn[file], hasGuardedText = hasGuardedText, bytecode = string.dump(chunk) })
    end
    for _, file in ipairs(files) do
        if type(file) == "table" then -- level 8 (#374): an XML widget or inline script; its file was scanned as XML
        else
            local hit, findings, text
            if compilerStamp then
                local stKey, raw = stampOf(file)
                if stKey then
                    fileStamps[file] = stKey
                    local got = bc.get("tocf_" .. stKey:sub(1, 20), stKey)
                    -- guardedWarn can hold a shortened path, so only the same path uses it again.
                    if type(got) == "table" and type(got.findings) == "table" and type(got.bytecode) == "string" and type(got.file) == "string"
                        and (got.file == file or not got.guardedWarn) then
                        hit = got.file == file and got or movedEntry(got, file)
                        findings = hit.findings
                        text = raw:sub(1, 3) == "\239\187\191" and raw:sub(4) or raw
                        fileHits[file] = hit
                    end
                end
            end
            if not hit then
                findings, _, text = Lua51.check(file)
                fileFindings[file] = findings
            end
            if tocOpts and tocOpts.l9 and text then
                if tocOpts.scan then tocOpts.scan(text, file) end
                sources[file] = text
                local uf = hit and hit.usesFreeze or (text:find("%f[%w_]freeze%f[^%w_]") ~= nil)
                fileFreezes[file] = uf
                usesFreeze = usesFreeze or uf
            end
            for _, m in ipairs(findings) do
                if Lua51.isWarning(m) then warnings[#warnings + 1] = m; fix[file] = true else found[#found + 1] = m end
            end
        end
    end
    if #found > 0 then
        local ferr = table.concat(found, "; ")
        if cacheKey then tocCompileCache[cacheKey] = { ok = false, err = ferr, warnings = ownWarn } end
        return false, ferr
    end
    local items, guardedText = {}, {}
    for _, file in ipairs(secrets and files or {}) do
        local text = type(file) == "string" and sources[file]
        if text then
            local hit = fileHits[file]
            if hit then
                if hit.guardedWarn then ownWarn[#ownWarn + 1] = hit.guardedWarn end
            else
                local beforeN = #ownWarn
                guardedText[file] = rewrite(Lua51.fixText(text), file)
                if #ownWarn > beforeN then fileGuardedWarn[file] = ownWarn[#ownWarn] end
            end
        end
    end
    for _, file in ipairs(files) do
        local chunk, lerr
        local hit = type(file) == "string" and fileHits[file] or nil
        if type(file) == "table" and file.widget then
            items[#items + 1] = { widget = file.widget }
        elseif type(file) == "table" then -- an inline <Script> body: scanned and read as a .lua file is
            for _, m in ipairs(Lua51.checkText(file.script, file.file .. " <Script>")) do
                if Lua51.isWarning(m) then warnings[#warnings + 1] = m else found[#found + 1] = m end
            end
            if #found > 0 then
                local ferr = table.concat(found, "; ")
                if cacheKey then tocCompileCache[cacheKey] = { ok = false, err = ferr, warnings = ownWarn } end
                return false, ferr
            end
            local script = Lua51.fixText(file.script)
            chunk, lerr = compileChunk(secrets and rewrite(script, file.file) or script, "@" .. file.file)
            if not chunk then
                if cacheKey then tocCompileCache[cacheKey] = { ok = false, err = lerr, warnings = ownWarn } end
                return false, lerr
            end
            items[#items + 1] = { chunk = chunk }
        elseif hit then
            chunk, lerr = compileChunk(hit.bytecode, "@" .. file, "b")
            if not chunk then
                if cacheKey then tocCompileCache[cacheKey] = { ok = false, err = lerr, warnings = ownWarn } end
                return false, lerr
            end
            local modFile
            if hit.hasGuardedText or fix[file] then
                modFile = hit.hasGuardedText and tocOpts.client == "forever" and file:gsub("\\", "/") or nil
            else
                modFile = tocOpts and tocOpts.l9 and tocOpts.client == "forever" and file:gsub("\\", "/")
            end
            items[#items + 1] = { chunk = chunk, moduleFile = modFile }
        elseif fix[file] or guardedText[file] then
            local f = assert(io.open(file, "rb")); local text = f:read("*a"); f:close()
            chunk, lerr = compileChunk(guardedText[file] or Lua51.fixText(text), "@" .. file)
            if not chunk then
                if cacheKey then tocCompileCache[cacheKey] = { ok = false, err = lerr, warnings = ownWarn } end
                return false, lerr
            end
            items[#items + 1] = { chunk = chunk, moduleFile = guardedText[file] and tocOpts.client == "forever" and file:gsub("\\", "/") or nil }
            keep(file, chunk, guardedText[file] ~= nil)
        else
            chunk, lerr = loadfile(file)
            if not chunk then
                local split = lerr:find("has more than 65536 constants", 1, true)
                if split then
                    local f = assert(io.open(file, "rb")); local text = f:read("*a"); f:close()
                    text = Lua51.split(text)
                    chunk = text and compileChunk(text, "@" .. file)
                end
                if split and not chunk then
                    lerr = lerr .. " (a limit of LuaJIT; the game's Lua 5.1 allows 262144, so this file can still load in the game)"
                end
                if not chunk then
                    if cacheKey then tocCompileCache[cacheKey] = { ok = false, err = lerr, warnings = ownWarn } end
                    return false, lerr
                end
            end
            nojitChunk(chunk)
            items[#items + 1] = { chunk = chunk, moduleFile = tocOpts and tocOpts.l9 and tocOpts.client == "forever" and file:gsub("\\", "/") }
            keep(file, chunk, false)
        end
        if usesFreeze and sources[file] then
            local gtext = guardedText[file]
            if not gtext and hit and hit.hasGuardedText then gtext = rewrite(Lua51.fixText(sources[file]), file) end
            local text = gtext or fix[file] and Lua51.fixText(sources[file]) or sources[file]
            items[#items].guarded = nojitChunk(Lua51.guardWrites(text, "@" .. file))
        end
    end
    if cacheKey then
        tocCompileCache[cacheKey] = { ok = true, items = items, warnings = ownWarn }
        local outWarn = tocOpts.warnings or {}
        for _, w in ipairs(ownWarn) do outWarn[#outWarn + 1] = w end
        return materializeChunks(H, items), nil, outWarn
    end
    return materializeChunks(H, items), nil, warnings
end

-- The host's loadfile and dofile, taken when this file loads: a fake client built outside Runner.run (H.stubClient with no restore)
-- strips them from _G, and a run (which loads the harness again) must still start. Run puts them back first.
local hostLoadfile, hostDofile, hostRequire = loadfile, dofile, require
-- The harness compiles once per runner (perf/surface-cache) and its instance is reused across non-nested runs so
-- LuaJIT keeps stable closure identities and native traces across tests and reloads.
local harnessChunks, harnessPool, harnessBusy = {}, {}, {}
local function harnessChunk(path)
    local chunk = harnessChunks[path]
    if not chunk then chunk = assert(hostLoadfile(path)); harnessChunks[path] = chunk end
    return chunk
end
local function acquireHarness(root)
    local path = root .. "/tests/harness.lua"
    if not harnessBusy[path] then
        harnessBusy[path] = true
        local H = harnessPool[path]
        if not H then
            local _, _, _, _, inst = harnessChunk(path)(hostRequire)()
            H = inst
            harnessPool[path] = H
        end
        H.deadBornCutoff = nil
        return H, function()
            H.visual, H.visualXML, H.addonRoots, H.budgetNojit = nil, nil, {}, false
            H.activeFrames, H.errorState = nil, nil
            if H.state9 then
                if H.state9.setFrames then H.state9.setFrames(nil) end
                H.state9.pointerGet, H.state9.pointerSet = nil, nil
            end
            harnessBusy[path] = false
        end
    end
    local _, _, _, _, H = harnessChunk(path)(hostRequire)()
    return H, function() end
end
local function restoreHostLoaders()
    if rawget(_G, "loadfile") == nil then rawset(_G, "loadfile", hostLoadfile) end
    if rawget(_G, "dofile") == nil then rawset(_G, "dofile", hostDofile) end
end
local cachedLua51, cachedSavedFile, cachedJson = {}, {}, {}
local function getLua51(root)
    local m = cachedLua51[root]
    if not m then m = hostDofile(root .. "/tools/lua51_check.lua"); cachedLua51[root] = m end
    return m
end
local function getSavedFile(root)
    local m = cachedSavedFile[root]
    if not m then m = hostDofile(root .. "/tools/saved_file.lua"); cachedSavedFile[root] = m end
    return m
end
local function getJson(root)
    local m = cachedJson[root]
    if not m then
        local ns = {}
        assert(hostLoadfile(root .. "/CheckThat/Model/Json.lua"))("CheckThat", ns)
        m = ns.Json
        cachedJson[root] = m
    end
    return m
end

function Runner.isDeadWidget(root, t)
    local H = harnessPool[root .. "/tests/harness.lua"]
    return H and H.isDeadWidget and H.isDeadWidget(t) or false
end
function Runner.dropDeadWidgets(root)
    local H = harnessPool[root .. "/tests/harness.lua"]
    if H and H.dropBornAfter and H.deadBornCutoff then H.dropBornAfter(H.deadBornCutoff) end
end
-- Pre-boots a clean level-9+ client once in a zygote process so forked test workers can activate it in ~3ms via CoW.
function Runner.warmClient(init)
    restoreHostLoaders()
    local root = init.root or "."
    local H, releaseHarness = acquireHarness(root)
    H.visual, H.visualXML, H.addonRoots, H.budgetNojit = nil, nil, {}, false
    local Lua51 = getLua51(root)
    SecretGuard = SecretGuard or hostDofile(root .. "/tools/secret_guard.lua")
    SecretGuard.lua51 = Lua51
    SecretGuard.remove()
    getSavedFile(root)
    getJson(root)
    local level = init.level or Runner.DEFAULT
    local tocPath = pathJoin(root, init.toc)
    local iface = init.interface or tocInterface(tocPath)
    local surface = assert(H.clientSurface(init.client or (iface and iface >= 16000 and "forever" or "era"), root))
    local events = assert(H.eventList(surface.client))
    local uiSource = level >= 9 and H.uiSourceDir(surface.client, init.uiSource) or nil
    local folder = tocPath:match("^(.*)[/\\][^/\\]+$") or "."
    local addonsRoot = folder:match("^(.*)[/\\][^/\\]+$") or ".."
    local recDirs = type(init.recordings) == "string" and { pathJoin(root, init.recordings) } or nil
    -- Precompile the addon TOC into tocCompileCache so forked workers skip reading/lexing/rewriting addon files.
    local secrets = level >= 11 and (iface or 0) >= 16000
    local tocOpts = { client = surface.client, root = addonsRoot, warnings = {}, xml = true, xmlCaseless = true, l9 = true, cache = true, secrets = secrets }
    pcall(compileToc, Lua51, H, tocPath, tocOpts)
    -- Capture clean Lua _G before stubClient() populates WoW globals.
    local preBorn, preFrozen = H.wSerial()
    local preGlobals = {}
    for k in next, _G do preGlobals[k] = true end
    local preSnap = H.snapshot()
    local preCells = H.captureStateCells()
    local count = math.max(1, tonumber(init.slots) or 1)
    local slots = {}
    for i = 1, count do
        -- Seed stock Blizzard preloaded addons so fake_stock.build() sees the exact same addon list as normal boot.
        local baseAddons = {}
        local function preloaded(suffix, demand)
            baseAddons[#baseAddons + 1] = { name = "Blizzard_" .. suffix, fields = { loadondemand = demand and "1" or "0" },
                stock = true, state = function() return true, true end }
        end
        for _, suffix in ipairs({ "CUFProfiles", "Communities", "Minimap", "TokenUI" }) do preloaded(suffix) end
        preloaded("TimeManager", true)
        if surface.client == "forever" then preloaded("ObjectiveTracker"); preloaded("PetBattleUI") end
        local bornLo, frozenLo = H.wSerial()
        H.budgetFakeFree = true
        H.budgetNojit = true
        local st = H.stubClient({
            taint = true,
            scriptBudget = H.DEFAULT_BUDGET,
            toc = iface,
            allInsecure = false,
            loggedIn = false,
            clock = { precise = true, frameStep = H.FRAME_STEP },
            client = surface,
            widgets = true,
            gameData = true,
            level8 = true,
            level9 = true,
            level10 = level >= 10,
            level11 = level >= 11,
            uiSource = uiSource,
            events = events,
            recordingsDirs = recDirs,
            addonsRoot = addonsRoot,
            addons = baseAddons,
            rebindable = true,
            name = "Tester",
            realm = "Realm",
            reloadingUI = false,
        })
        local bornHi, frozenHi = H.wSerial()
        local postSnap = H.snapshot()
        local postCells = H.captureStateCells()
        -- Park _G back to clean Lua while keeping st and all frames/widget-states alive in CoW pages.
        preSnap(true)
        H.applyStateCells(preCells)
        slots[i] = {
            st = st,
            bornLo = bornLo,
            bornHi = bornHi,
            frozenLo = frozenLo,
            frozenHi = frozenHi,
            postSnap = postSnap,
            postCells = postCells,
        }
    end
    releaseHarness()
    Runner.zygote = {
        root = root,
        H = H,
        client = surface.client,
        level = level,
        tocIface = iface,
        uiSource = uiSource,
        recordings = type(init.recordings) == "string" and init.recordings or false,
        addonsRoot = addonsRoot,
        preBorn = preBorn,
        preFrozen = preFrozen,
        preGlobals = preGlobals,
        slots = slots,
        nextSlot = 1,
    }
    return Runner.zygote
end

local function runChunks(chunks, name, ns, st)
    local exports = st.moduleValue and {}
    for _, chunk in ipairs(chunks) do
        setfenv(chunk, _G)
        -- A nested LoadAddOn has its own exports, even when both TOCs use the same filenames.
        local path = exports and chunks[chunk]
        -- Bind the current client's registry even when compileToc reused a cached factory.
        local factory = chunks.guarded and chunks.guarded[chunk]
        if factory and st.writeTarget then chunk = factory(st.writeTarget) end
        local previous, directory = st.moduleExports, st.moduleDirectory
        st.moduleExports, st.moduleDirectory = exports, path and (path:match("^.*/") or "")
        local ok, e = st.pathCall(pcall, chunk, name, ns)
        st.moduleExports, st.moduleDirectory = previous, directory
        if not ok then return false, tostring(e) end
        if path then exports[path] = e end
    end
    return true
end

-- What the game gives no addon: file, process and JIT access. Hidden while the addon's code runs; a guard such as
-- "if io then" sees nil and a call fails with Lua's own message.
Runner.HIDDEN = { "io", "os", "jit", "ffi", "require", "package", "loadfile", "dofile" }
-- At the strict levels (5 and up) the debug library is hidden too: neither client's census has a debug global.
Runner.HIDDEN_STRICT = { "debug" }
local function hiddenNames(strict)
    if not strict then return Runner.HIDDEN end
    local list = {}
    for _, n in ipairs(Runner.HIDDEN) do list[#list + 1] = n end
    for _, n in ipairs(Runner.HIDDEN_STRICT) do list[#list + 1] = n end
    return list
end
local function hideGlobals(names)
    local saved = {}
    for _, n in ipairs(names) do saved[n] = rawget(_G, n); rawset(_G, n, nil) end
    -- every name goes back, nil included: an addon that assigned one (such as ffi) must not leak it to the host
    return function() for _, n in ipairs(names) do rawset(_G, n, saved[n]) end end
end

local function tocInterface(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    for l in (text .. "\n"):gmatch("([^\r\n]*)[\r\n]") do -- the key counts only at the start of a line
        local n = l:match("^%s*##%s*Interface%s*:%s*(%d+)")
        if n then return tonumber(n) end
    end
    return nil
end

-- What the game writes for a saved variable: strings, numbers, booleans and tables with such keys. Functions, userdata
-- and threads are dropped, two references to one table come back as two tables, and a reference to a table the copy is
-- already inside is dropped.
local SavedFile -- tools/saved_file.lua, set by Runner.run
-- file is true for a save at level 9. Measured on both clients (CTProbeSaved): infinity and not-a-number are saved as nil, minus
-- zero comes back as zero, a number keeps 16 significant digits, and a frame comes back as a table without its userdata.
local function savedCopy(v, inside, file)
    local t = type(v)
    if file and t == "number" then return SavedFile.number(v) end
    if file and t == "table" and type(rawget(v, 0)) == "userdata" then return {} end
    if t == "string" or t == "number" or t == "boolean" then return v end
    if t ~= "table" then return nil end
    inside = inside or {}
    if inside[v] then return nil end
    inside[v] = true
    local out = {}
    for k, x in next, v do
        local kt = type(k)
        if kt == "string" or kt == "number" or kt == "boolean" then
            local key = k
            if file and kt == "number" then key = SavedFile.number(k) end -- an infinite key cannot be saved
            if key ~= nil then out[key] = savedCopy(x, inside, file) end
        end
    end
    inside[v] = nil
    return out
end

local function hasReload(steps)
    for _, s in ipairs(steps or {}) do if s.reload then return true end end
    return false
end

-- Match the unambiguous Lua representations used by coverage._event_report.
-- UnitTokenType can carry tokens rather than enum values. Unknown aliases stay unchecked.
local function eventKinds(manifest, surface)
    local kinds = { number = "number", luaIndex = "number", bool = "boolean", boolean = "boolean",
        cstring = "string", string = "string", table = "table", WOWGUID = "string",
        UnitTokenVariant = "string", UnitCastBarID = "number", VoiceChatID = "number",
        time_t = "number", WOWMONEY = "number", fileID = "number",
        ItemLocation = "table", AzeriteItemLocation = "table", AzeriteEmpoweredItemLocation = "table",
        NamePlateFrame = "table", ScriptRegion = "table", GarrisonFollower = "string",
        textureKit = "string", SpellIdentifier = { number = true, string = true } }
    if surface and surface.game and surface.build == manifest.build then
        local enums = surface.game.enums or {}
        for name, declaration in pairs(manifest.fieldKinds or {}) do
            if declaration == "Structure" then kinds[name] = "table"
            elseif declaration == "Enumeration" and name ~= "UnitTokenType" then
                local values = enums[name]
                if values and next(values) then
                    kinds[name] = "number"
                    for _, v in pairs(values) do
                        if type(v) ~= "number" then kinds[name] = nil; break end
                    end
                end
            end
        end
    end
    return kinds
end

local function wrongEventArity(event, count)
    return event.payload and (count < event.required or count > event.payload)
end

local function uncheckedPayload(name, event, kinds, ...)
    if not event or event.documented == false then return true end
    local count = select("#", ...)
    if wrongEventArity(event, count) then return true end
    for i = 1, count do
        local field = event.types and event.types[i]
        if not field then return true end
        local alias, optional = field:gsub("%?$", "")
        local actual = type(select(i, ...))
        if actual ~= "nil" or optional == 0 then
            local expected = kinds[alias]
            if alias == "UnitTokenType" and (name:match("^NAME_PLATE_UNIT_") or name:match("^FORBIDDEN_NAME_PLATE_UNIT_")) then
                expected = "string"
            end
            -- Missing required GUIDs still lack live confirmation (#875).
            if actual ~= expected and not (type(expected) == "table" and expected[actual]) then return true end
        end
    end
    return false
end

-- Optional maintainer trace. Observe the first matching call before confidence
-- filtering, including the stock Lua caller behind a simulator bridge.
local function traceGaps(st, trace, prefix, deps, foldPath, events)
    local roots = {}
    local function addRoot(path, owner)
        if path then roots[#roots + 1] = { path, owner } end
    end
    addRoot(st.testPrefix, "test")
    addRoot(prefix, "addon")
    if st.uiSource then addRoot("@" .. st.uiSource.folder .. "/", "stock") end
    for _, d in ipairs(deps) do
        local folder = foldPath(d.toc):match("^.*/")
        if folder then addRoot("@" .. folder, "dependency") end
    end
    -- Tests can be inside the addon, or contain a fixture addon.
    table.sort(roots, function(a, b) return #a[1] > #b[1] end)
    local function source(path)
        for _, root in ipairs(roots) do
            local base = root[1]
            if path:sub(1, #base) == base then return root[2], path:sub(#base + 1) end
        end
    end
    -- A callback can lose its frame on a tail call. A directly scheduled
    -- game function has no addon definition, so retain only its registering caller.
    st.callbackTraceSite = function(fn)
        local info = getinfo(fn, "S")
        local owner, file = source(info.source)
        if owner then return {owner = owner, file = file, line = info.linedefined} end
        if info.what ~= "C" and info.source:sub(1, 1) ~= "@" then return end
        for level = 2, 18 do
            local caller = getinfo(level, "S")
            if not caller then break end
            owner = source(caller.source)
            if owner then return {owner = owner} end
        end
    end
    st.scriptSites = setmetatable({}, {__mode = "k"})
    st.traceScript = function(slots, key, fn)
        local sites = st.scriptSites[slots]
        if sites then sites[key] = nil end
        if type(fn) ~= "function" then return end
        local site = st.callbackTraceSite(fn)
        if not site or site.file then return end
        if not sites then sites = {}; st.scriptSites[slots] = sites end
        site.fn = fn
        sites[key] = site
    end
    st.gapPhase = "load"
    st.traceGap = function(name, phase, handler, mock, script)
        if not trace.wanted[name] then return end
        local owner, file, line, via
        local timer = not handler and st.timerTraceOrigin
        for level = 2, 18 do
            if script then owner = script.owner; break end
            local info = getinfo(handler or level, timer and "Slf" or "Sl")
            if not info then break end
            if timer and info.func == st.pathCall and not owner then
                owner, file, line = timer.owner, timer.file, timer.line
                break
            end
            local src = info.source or ""
            if info.what ~= "C" then
                if src:sub(1, 1) ~= "@" then break end
                local kind, path = source(src)
                if kind and not owner then
                    owner, file = kind, path
                    -- Inline XML handlers compile as separate chunks starting at line 1.
                    local n = handler and info.linedefined or info.currentline
                    if n > 0 and file:lower():match("%.lua$") then line = n end
                    if owner ~= "stock" then break end
                elseif kind and kind ~= "stock" then
                    via = kind
                    break
                end
            end
            if handler then break end
        end
        owner = owner or "unknown"
        phase = phase or st.gapPhase
        local event = st.currentEvent and events[st.currentEvent] and st.currentEvent or nil
        local key = table.concat({name, owner, phase, event or "", via or "", mock or ""}, ":")
        if trace.seen[key] then return end
        trace.seen[key] = true
        trace.rows[#trace.rows + 1] = { name = name, owner = owner, phase = phase,
            file = file, line = line, event = event, via = via, mock = mock }
    end
end

-- Whether the client's data has this global.
local function clientName(surface, name)
    if not surface then return true end
    if surface.functions[name] or surface.namespaces[name] then return true end
    for _, group in ipairs({ "values", "strings", "enums", "tables", "keyed", "frames", "fonts" }) do
        if ((surface.game or {})[group] or {})[name] ~= nil then return true end
    end
    return false
end

-- Evidence stays local to one test. A present value on any load invalidates the entire claim.
local function absenceTracker(rules, surface, toc, folder, H, level9, root)
    if not rules then return end
    local invalid, observed, settled = {}, {}, {}
    local parent = folder:match("^(.*)[/\\][^/\\]+$") or ".."
    for key, rule in pairs(rules) do
        if not level9 or not surface or surface.build ~= rule.build or surface.client ~= rule.client or rule.present then
            invalid[key] = true
        elseif rule.provider then
            invalid[key] = true
            -- A provider with another name than its global shows a Lua file that sets the global. The file is read, never run.
            local chunk = rule.source and hostLoadfile(rule.source)
            local shown = not rule.source or chunk and assert(hostLoadfile(root .. "/tools/lua_globals.lua"))(hostRequire)(chunk)[key]
            for _, dep in ipairs(H.tocDeps(toc, surface.client)) do
                if shown and not dep.required and dep.name == rule.provider
                        and not H.pickToc(parent .. "/" .. dep.name, dep.name, surface.client) then
                    invalid[key] = nil
                end
            end
        end
    end
    local tracker = {}
    -- Once the required check passed with the global absent, the addon or the test may make it. This holds only for a name that Blizzard's code
    -- never makes (rule.settles): another one was only late. A check of the same label that finds the global present ends the claim.
    function tracker.sample(counts, label, passed)
        for key, rule in pairs(rules) do
            if rawget(_G, key) ~= nil and (not settled[key] or rule.check == label) then invalid[key] = true end
            if counts and counts[key] and rule.check == label then
                observed[key] = true
                settled[key] = settled[key] or passed and rule.settles
            end
        end
    end
    function tracker.finish(checks, failed, reads)
        local accepted, result = {}, {}
        for _, label in ipairs(checks or {}) do accepted[label] = true end
        for key, rule in pairs(rules) do
            local tested = observed[key] and (accepted[rule.check] or failed == rule.check)
            result[key] = not invalid[key] and (not rule.check or (tested and reads[key] ~= nil)) or false
        end
        return result
    end
    return tracker
end

-- spec is a decoded table. opts.root is the repository root (default "."); opts.prepare(H, st) runs after the
-- fake client is built, so a test can add the "real" values a mock will replace. opts.loaded(ns, st, n) runs after
-- load n of the addon (1 for the first, then once for each reload or group), so a test can drive the addon's own code.
local realIoOpen = io.open
local function run(spec, opts)
    -- The host's own values of the hidden names, taken before a level 5 surface strips require, dofile and loadfile: a hook gets them all.
    local host = {}
    for _, n in ipairs(hiddenNames(true)) do host[n] = rawget(_G, n) end
    opts = opts or {}
    if spec.failOnError ~= nil and type(spec.failOnError) ~= "boolean" then
        error("entry_runner: spec.failOnError must be a boolean", 0)
    end
    local ctApi -- ct test's checkThat = { api = n }: CheckThat loads early with the API of level n only (#339)
    if type(opts.checkThat) == "table" then
        ctApi = opts.checkThat.api
        local copy = {}
        for k, v in pairs(opts) do copy[k] = v end
        copy.checkThat = "early"
        opts = copy
    end
    restoreHostLoaders()
    local root = opts.root or "."
    local jns = { Json = getJson(root) }
    local H, releaseHarness = acquireHarness(root)
    H.visual, H.visualXML, H.addonRoots, H.budgetNojit = nil, nil, {}, false
    local origEventOrders = H.eventOrders
    local function finishHarness()
        H.eventOrders = origEventOrders
        releaseHarness()
    end
    if opts and opts.eventOrders then -- CheckThat's own tests plant a fault in the recorded orders
        local load = H.eventOrders
        H.eventOrders = function() local M = load(); opts.eventOrders(M); return M end
    end
    if opts.visual then
        H.visual = opts.visual
        H.visualXML = hostLoadfile(root .. "/tests/fake_xml.lua")("visual")
    end
    local Lua51 = getLua51(root)
    SecretGuard = SecretGuard or hostDofile(root .. "/tools/secret_guard.lua")
    SecretGuard.lua51 = Lua51
    SecretGuard.remove() -- an earlier run in this process can have had the option
    SavedFile = getSavedFile(root)
    local tocPath = pathJoin(root, spec.toc)
    -- The TOC's interface: its first number, or the one ct test names for the client it runs (opts, never a plan's key).
    local function tocIface() return opts.interface or tocInterface(tocPath) end
    -- Offline level: what a plan opted in to. Level 1 (no level) keeps the fake client's first answers: interface 11507
    -- and issecurevariable false for every name. Level 2 answers with the TOC's interface and the secure game names.
    -- Level 3 adds the game's load order: saved variables, login events, reload and groups. Level 4 adds the client's
    -- event list (tools/events/<client>.json) and a virtual clock with wait steps.
    local level = spec.level or 1
    local badLevel = type(level) ~= "number" or level % 1 ~= 0 or level < 1 or level > Runner.LEVEL
    if badLevel then level = 1 end
    local lifecycle = level >= 3
    local timed = level >= 4
    local strict = level >= 5
    local real = level >= 7 -- level 7: widget getters, event registration, OnUpdate, combat events, addon metadata and the profiling clocks
    local l8 = level >= 8 -- level 8: typed widget methods, dependencies and TOC conditions, default answers (#367, #368, #370, #371, #374)
    local l9 = level >= 9 -- level 9: typed function defaults, next-frame timers, Blizzard frame state (#385, #386, #388, #390-#393)
    local l10 = level >= 10 -- level 10: Blizzard's own UI code is required (#1129)
    -- Level 11 (#1142): the shared server answers with a delay, also when the test names no server option, and an assumed answer that Blizzard's code
    -- asks for counts, as one that the addon asks for does.
    if level >= 11 and spec.server == nil then spec = setmetatable({ server = true }, { __index = spec }) end
    -- #1225: a dungeon on Forever hides who a unit is, so the operations on a secret are checked without the option.
    if level >= 11 and spec.secrets == nil then spec = setmetatable({ secrets = (tocIface() or 0) >= 16000, secretsByDefault = true }, { __index = spec }) end
    local hidden = hiddenNames(strict)
    local groups = spec.groups or { { steps = spec.steps } }
    local grouped = spec.groups ~= nil
    local needs3
    if spec.groups then needs3 = "groups" elseif spec.savedVariables then needs3 = "savedVariables" end
    for _, g in ipairs(groups) do
        if not needs3 and g.savedVariables then needs3 = "savedVariables" end
        if not needs3 and hasReload(g.steps) then needs3 = "a reload step" end
    end
    local needs4
    for _, g in ipairs(groups) do
        for _, s in ipairs(g.steps or {}) do if s.wait ~= nil then needs4 = "a wait step" end end
    end
    local needs5
    for _, g in ipairs(groups) do
        for _, s in ipairs(g.steps or {}) do if s.tooltip ~= nil then needs5 = "a tooltip step" end end
    end
    if spec.recordings ~= nil then needs5 = needs5 or "recordings" end
    -- Level 7 keys (#304, #305): uncachedItems, character and perCharacter.
    local needs7
    for _, k in ipairs({ "uncachedItems", "character", "perCharacter" }) do if spec[k] ~= nil and not needs7 then needs7 = k end end
    local needs9 = spec.state ~= nil and "state" or spec.server and "server" or nil
    -- Lua hooks (#273's first slice): the developer's own file, named by the block and loaded once before the addon. A hook step calls
    -- hooks[name](ctx, ...). The names are checked here, so a typo fails the load step before any addon file runs.
    local hookNames = {}
    for _, g in ipairs(groups) do
        for _, s in ipairs(g.steps or {}) do if s.hook ~= nil then hookNames[#hookNames + 1] = s.hook end end
    end
    if spec.hooks ~= nil then needs5 = needs5 or "hooks" end
    if #hookNames > 0 then needs5 = needs5 or "a hook step" end
    local hooks
    local function loadHooks() -- after the other load checks pass, so the file runs only for a load that goes ahead; returns an error or nil
        if spec.hooks == nil and #hookNames == 0 then return nil end
        local hooksErr
        if type(opts.hooks) == "table" then -- ct test (tools/addon_test.lua): the test file's functions, never a plan's
            hooks = opts.hooks
            for _, n in ipairs(hookNames) do
                if type(hooks[n]) ~= "function" then return ("hook %s is not in %s"):format(tostring(n), tostring(opts.hooksFile)) end
            end
            return nil
        end
        if type(spec.hooks) ~= "string" then
            hooksErr = "a hook step needs a hooks file (offline.hooks)"
        else
            local chunk, lerr = loadfile(pathJoin(root, spec.hooks))
            local ok, t = false, lerr
            if chunk then ok, t = pcall(chunk) end
            if not chunk then hooksErr = ("hooks %s cannot be loaded: %s"):format(spec.hooks, tostring(lerr))
            elseif not ok then hooksErr = ("hooks %s raised %s"):format(spec.hooks, tostring(t))
            elseif type(t) ~= "table" then hooksErr = ("hooks %s returned %s, not a table of functions"):format(spec.hooks, type(t))
            else
                hooks = t
                for _, n in ipairs(hookNames) do
                    if type(t[n]) ~= "function" then hooksErr = ("hook %s is not in %s"):format(tostring(n), spec.hooks); break end
                end
            end
        end
        return hooksErr
    end
    -- Level 5: the client's real surface (tools/clients/<client>.json): only its game functions, its build, and frames
    -- with only their widget type's methods. A mock of a function the client lacks would hide the gap: it fails the load.
    local surface, surfaceErr
    if strict then
        local n = tocIface() or 11507
        surface, surfaceErr = H.clientSurface(n >= 16000 and "forever" or "era", root)
    end
    -- Level 4: the events of the client the TOC names (below interface 16000 Era, from 16000 Forever), from Blizzard's
    -- generated API documentation and the events Blizzard's own code registers. An event step is checked before load.
    local events, eventsErr, fieldKinds
    -- What is wrong with firing name with nargs values on this client (level 4), or nil. who names the step or ctx.fire.
    local function eventProblem(evName, nargs, who)
        local e = events and events[evName]
        if not e then return ("the client has no event %s"):format(tostring(evName)) end
        if wrongEventArity(e, nargs) then
            return ("%s carries %d value(s), %d of them always, and %s gives %d"):format(evName, e.payload, e.required, who, nargs)
        end
    end
    if timed then
        local n = tocIface() or 11507
        local client = n >= 16000 and "forever" or "era"
        local evCache = hostPackage.loaded["checkthat.runnerEvents"]
        if not evCache then evCache = {}; hostPackage.loaded["checkthat.runnerEvents"] = evCache end
        local evKey = root .. "\0" .. client
        local useEvCache = io.open == realIoOpen
        if not useEvCache or evCache[evKey] == nil then
            local evVal = false
            local f = io.open(root .. "/tools/events/" .. client .. ".json", "r")
            if f then
                local m = jns.Json.Decode(f:read("*a")); f:close()
                if m and m.events then evVal = m end
            end
            if useEvCache then evCache[evKey] = evVal end
            events = evVal or nil
        else
            events = evCache[evKey] or nil
        end
        if events then
            if l9 then fieldKinds = eventKinds(events, surface) end
            events = events.events
        end
        if not events then eventsErr = ("no event list for %s (tools/events/%s.json)"):format(client, client) end
        for _, g in ipairs(groups) do
            for _, s in ipairs(g.steps or {}) do
                local ev = s.event
                if ev and events and not eventsErr then eventsErr = eventProblem(ev.name, #(ev.args or {}), "the step") end
            end
        end
    end
    local meta = lifecycle and H.tocMeta(tocPath) or { savedVariables = {} }
    local declared = {}
    for _, n in ipairs(meta and meta.savedVariables or {}) do declared[n] = true end
    local undeclared
    local function checkDeclared(sv) for n in pairs(sv or {}) do if not undeclared and not declared[n] then undeclared = n end end end
    checkDeclared(spec.savedVariables)
    for _, g in ipairs(groups) do checkDeclared(g.savedVariables) end
    -- Level 7 (#305): the character that logs in first, the saved variables of other characters, and item ids without data.
    local perChar = {} -- the names on the TOC's SavedVariablesPerCharacter lines
    for _, n in ipairs(meta and meta.perCharacter or {}) do perChar[n] = true end
    local function charProblem(c, what)
        if type(c) ~= "table" or type(c.name) ~= "string" or c.name == "" or c.name:find("-", 1, true)
            or (c.realm ~= nil and (type(c.realm) ~= "string" or c.realm == "")) then
            return ("%s is { name = text without a hyphen, realm = text }, the realm optional"):format(what)
        end
    end
    local charErr
    if spec.character ~= nil then charErr = charProblem(spec.character, "character") end
    if not charErr and spec.perCharacter ~= nil then
        if type(spec.perCharacter) ~= "table" then charErr = "perCharacter maps Name-Realm to saved variables" end
        for key, vars in pairs(type(spec.perCharacter) == "table" and spec.perCharacter or {}) do
            if charErr then break end
            if type(key) ~= "string" or not key:match("^[^%-]+%-.+$") or type(vars) ~= "table" then
                charErr = "perCharacter maps Name-Realm to saved variables"
            else
                for n in pairs(vars) do
                    if not perChar[n] then charErr = ("perCharacter names %s, which the TOC does not declare as SavedVariablesPerCharacter"):format(tostring(n)); break end
                end
            end
        end
    end
    if not charErr and spec.uncachedItems ~= nil then
        local u = spec.uncachedItems
        local bad = type(u) ~= "table"
        for _, id in pairs(type(u) == "table" and u or {}) do if type(id) ~= "number" or id < 1 or id % 1 ~= 0 then bad = true end end
        if bad then charErr = "uncachedItems is a list of item ids" end
    end
    local function charKey(c) return c.name .. "-" .. c.realm end
    local freshLogin = false -- this load is a login after ctx.quit or ctx.crash, not a reload
    local committed -- the saved variables as the last save, or the start of the test, left them
    local savedText = {} -- the text of the files a test began with, until the next save
    local curChar -- level 7: { name, realm } of the character logged in now
    local charStore -- level 7: the per-character saved variables of each character of the group, by Name-Realm
    local editLayouts
    local function restoreLayouts(mode, old, sameCharacter)
        mode.accountSettings = savedCopy(old.accountSettings)
        if sameCharacter then
            mode.layouts, mode.active = savedCopy(old.layouts), old.active
            return
        end
        -- EditModeManager orders presets, account layouts, then character layouts.
        -- Account insertions can move the returning character's selected layout.
        local mine = editLayouts[charKey(curChar)] or mode
        if not old.layouts and not mine.layouts then return end
        local types = Enum.EditModeLayoutType
        local rows, active = {}, nil
        local selected = (mine.layouts or {})[mine.active or 1]
        local function append(row)
            rows[#rows+1] = savedCopy(row)
            if selected and (row == selected or (row.layoutType == types.Account and
                selected.layoutType == types.Account and row.layoutName == selected.layoutName)) then active = #rows end
        end
        for _,row in ipairs(mine.layouts or {}) do
            if row.layoutType ~= types.Character and row.layoutType ~= types.Account then append(row) end
        end
        for _,row in ipairs(old.layouts or {}) do if row.layoutType == types.Account then append(row) end end
        for _,row in ipairs(mine.layouts or {}) do if row.layoutType == types.Character then append(row) end end
        mode.layouts, mode.active = rows, active or mode.defaultLayout or 1
    end
    -- Level 9: the character state (tests/fake_character.lua). The states a test set (spec.state, then each ctx.character call) are replayed
    -- on every load, with no events, so a reload keeps the character.
    -- One history for ctx.character and ctx.state, replayed in the order they were written (two writes to the same state keep their order),
    -- and started again for each group.
    local stateHistory = {}
    local serverWorld = {} -- what the shared server keeps across a reload (tests/fake_server.lua)
    local function resetStateHistory()
        stateHistory, serverWorld = {}, {}
        if l9 and spec.state ~= nil then stateHistory[1] = { "character", spec.state } end
        if l9 and spec.clientState ~= nil then stateHistory[#stateHistory + 1] = { "capi", spec.clientState } end -- ctx.state before the addon loads (#1211)
    end
    resetStateHistory()
    local function replayState(st)
        if not l9 then return end
        for _, h in ipairs(stateHistory) do
            local model = st[h[1]]
            if model then
                local ok, err = pcall(model.set, h[2])
                if not ok then error((h[2] == spec.clientState and "clientState: " or "") .. tostring(err), 0) end
                if h.line then
                    local chat = model.get().chat
                    chat.lines = chat.lines or {}
                    chat.lines[h.line.lineID] = copyValue(h.line)
                end
            end
        end
    end
    -- Level 9 (feat/bar-capi): ctx.state keeps the other C_* state (st.capi: game rules, mounts, equipment sets, gossip, ...). Replayed like the character.
    local groupItems -- level 7: the uncached item ids of the group (a set); data that came in stays across a reload

    local folder = tocPath:match("^(.*)[/\\][^/\\]+$") or "."
    local uiSource = l9 and surface and H.uiSourceDir(surface.client, opts.uiSource) or nil
    local activeZygote
    do
        local z = Runner.zygote
        if z and z.H == H and z.slots and z.nextSlot <= #z.slots and surface and z.client == surface.client and z.level == level
            and z.tocIface == tocIface() and z.uiSource == uiSource
            and z.recordings == (type(spec.recordings) == "string" and spec.recordings or false)
            and z.addonsRoot == (folder:match("^(.*)[/\\][^/\\]+$") or "..")
            and level >= 9 and not opts.visual and not opts.gapTrace then
            activeZygote = z
        end
    end
    local restoreGlobals = activeZygote and H.snapshot(activeZygote.preBorn, activeZygote.preFrozen) or H.snapshot()
    -- Level 9: whether the addon made an object with a finalizer (newproxy(true), the one way Lua 5.1 gives __gc), so the end of the run collects only then.
    local finalizers = 0
    if l9 then
        local realNewproxy = newproxy
        _G.newproxy = function(a) if a then finalizers = finalizers + 1 end return realNewproxy(a) end
    end
    local plainCreate, oldCT -- what the run puts back at the end: the stub client's CreateFrame and CheckThat after prepare
    -- The game passes the folder name; ct test names the addon from its TOC files (opts.addonName), as a checkout's folder may differ.
    local name = opts.addonName or spec.toc:match("([^/\\]+)[/\\][^/\\]+%.toc$") or spec.toc:match("([^/\\]+)%.toc$") or "Addon"
    local absence = absenceTracker(spec.absenceRules, surface, tocPath, folder, H, l9, root)
    -- ADDON_LOADED's second value: whether the addon folder holds Bindings.xml. ADDONS_UNLOADING gets closingClient false.
    local hasBindings, ctBindings = false, false
    do local f = io.open(folder .. "/Bindings.xml"); if f then f:close(); hasBindings = true end end
    do local f = io.open(root .. "/CheckThat/Bindings.xml"); if f then f:close(); ctBindings = true end end -- for ct test's late CheckThat
    local reports, results, nilSeen, emptySeen = {}, {}, {}, {}
    local interface
    local deps = {} -- level 8: the addons the TOC needs first, each { name, chunks, toc, saved } (#368)
    local runWarnings = {} -- level 8: what went wrong while a dependency loaded; the addon loads on (#368)
    local cur = {} -- the current load: st, entries, saved mocks, counts, unhide, stopNil, facts, api, runEvents
    local loads = 0
    -- ct test (opts.checkThat): the run ctx.run opened, in RunEvents' shape. It lives outside the load, so it stays open across a reload.
    local openRun
    local ctModules -- CheckThat's own Plan, Facts, Entries and RunEvents, compiled once
    -- The table the game gives as the global CheckThat (Facts.API), built from CheckThat's own modules for each load, as the game loads
    -- CheckThat again at a reload. Entry also keeps the function for ctx.entry.
    local function realCheckThat()
        if not ctModules then
            ctModules = {}
            for _, m in ipairs({ "Plan", "Facts", "Entries", "RunEvents" }) do
                ctModules[#ctModules + 1] = assert(loadfile(root .. "/CheckThat/Model/" .. m .. ".lua"))
            end
        end
        local cns = {}
        for _, chunk in ipairs(ctModules) do chunk("CheckThat", cns) end
        if opts.observer then opts.observer.entries(cns.Entries) end
        local Plan = cns.Plan
        -- An OnRun error goes to CheckThat's error list in game; here ctx.run and ctx.reload raise with it.
        cns.Errors = { Record = function(msg) cur.runErrs[#cur.runErrs + 1] = (tostring(msg):gsub("^run callback: ", "")) end }
        cns.App = { DeclareCommands = function(addon, list) return Runner.declareCommands(Plan, addon, list) end }
        cns.Facts.Bind(cur.facts, function() return math.floor(cur.st.now or 0) end, function() return openRun ~= nil end)
        cns.RunEvents.Bind(function() return openRun end)
        cur.runEvents = cns.RunEvents
        local api = cns.Facts.API()
        local store, entries = api.Entry, cur.entries
        api.Entry = function(addon, ename, fn)
            local stored = store(addon, ename, fn)
            if stored then entries[addon] = entries[addon] or {}; entries[addon][ename] = fn end
            return stored
        end
        if ctApi then
            if ctApi > api.API_VERSION then
                error(("checkThat = { api = %d }: CheckThat's API goes up to %d"):format(ctApi, api.API_VERSION), 0)
            end
            for k in pairs(api) do
                if k ~= "API_VERSION" then
                    local since = Runner.API_SINCE[k]
                    if not since then error(("checkThat = { api = n }: the API level of CheckThat.%s is not known (Runner.API_SINCE)"):format(k), 0) end
                    if since > ctApi then api[k] = nil end
                end
            end
            api.API_VERSION = ctApi
        end
        return api
    end

    local allMocks = {}
    for api in pairs(spec.mocks or {}) do allMocks[api] = true end
    for _, g in ipairs(groups) do for api in pairs(g.mocks or {}) do allMocks[api] = true end end
    local mockNames = {}
    for api in pairs(allMocks) do mockNames[#mockNames + 1] = api end
    table.sort(mockNames)
    local unlisted
    for _, api in ipairs(mockNames) do if not Runner.mockable(api, surface, H) then unlisted = api; break end end
    -- A mock entry { recording = "GetItemInfo(6948)" } takes its args and returns from tools/recordings/<client>.json (made from a CTProbe
    -- run by ct.py recordings) for the client the TOC names. The entry is filled in place: makeMock then reads it like any other.
    local recErr, recFileErr
    local serverErr = spec.server and H.serverProblem(spec.server)
    local recPaths = {} -- the files a recording label is looked up in, for the error
    -- Returns why the entry cannot be filled, or nil.
    local function fill(api, entry)
        if type(entry) ~= "table" or not entry.recording then return end
        local label = entry.recording
        if entry.args ~= nil or entry.returns ~= nil then return ("mock %s: a recording cannot be combined with args or returns"):format(api) end
        if not surface then return ("mock %s: a recording needs offline level 5"):format(api) end
        local bare = tostring(label):gsub("^%l+:", "", 1) -- a scene name ("gear:", recording rev 3) comes before the call
        if bare:sub(1, #api + 1) ~= api .. "(" then return ("mock %s: the recording %s is for another function"):format(api, tostring(label)) end
        local call = surface.recordings and surface.recordings.calls and surface.recordings.calls[label]
        if recFileErr then return recFileErr end
        if not call then
            return ("mock %s: no recording %s for the %s client (%s)"):format(api, tostring(label), surface.client, table.concat(recPaths, " or "))
        end
        local function copy(list) local c = {}; for i, v in pairs(list or {}) do c[i] = v end; return c end -- the recording stays as it was read
        entry.recording, entry.args, entry.returns, entry.n = nil, copy(call.args), copy(call.returns), call.n
        for _, i in ipairs(call.nils or {}) do entry.returns[i] = nil end -- the JSON has no null: a nil return is listed in nils
    end
    local function fillOne(api, v)
        if type(v) ~= "table" then return end
        local e = fill(api, v)
        for _, entry in ipairs(v) do e = e or fill(api, entry) end
        return e
    end
    local function fillMocks(mocks)
        local names = {}
        for api in pairs(mocks or {}) do names[#names + 1] = api end
        table.sort(names)
        for _, api in ipairs(names) do recErr = recErr or fillOne(api, mocks[api]) end
    end
    -- The bundled recordings, then the addon's own folder (spec.recordings, #214): for the same label the addon's entry wins.
    -- A folder without the client's file adds nothing.
    if surface then
        local calls = {}
        local recCache = hostPackage.loaded["checkthat.runnerRecordings"]
        if not recCache then recCache = {}; hostPackage.loaded["checkthat.runnerRecordings"] = recCache end
        local function read(path, shown, useCache)
            recPaths[#recPaths + 1] = shown
            local entry = useCache and recCache[path] or nil
            if entry == nil then
                local rf = io.open(path, "r")
                if not rf then
                    if useCache then recCache[path] = { missing = true } end
                    return
                end
                local rec, derr = jns.Json.Decode(rf:read("*a")); rf:close()
                entry = { rec = rec, derr = derr }
                if useCache then recCache[path] = entry end
            end
            if entry.missing then return end
            local rec, derr = entry.rec, entry.derr
            if type(rec) ~= "table" then recFileErr = recFileErr or ("%s cannot be read: %s"):format(shown, tostring(derr))
            elseif rec.format ~= 1 then recFileErr = recFileErr or ("%s has format %s: this runner reads format 1"):format(shown, tostring(rec.format))
            else for label, call in pairs(type(rec.calls) == "table" and rec.calls or {}) do calls[label] = call end end
        end
        read(root .. "/tools/recordings/" .. surface.client .. ".json", "tools/recordings/" .. surface.client .. ".json", io.open == realIoOpen)
        if type(spec.recordings) == "string" then read(pathJoin(root, spec.recordings) .. "/" .. surface.client .. ".json", spec.recordings .. "/" .. surface.client .. ".json", false) end
        surface.recordings = { calls = calls }
    end
    fillMocks(spec.mocks); for _, g in ipairs(groups) do fillMocks(g.mocks) end
    local function clientHas(api) -- whether the level 5 surface lists api
        -- Level 7 installs the named game-data tables. Admit this reviewed read
        -- without treating every census table (including UI mixins) as an API.
        if real and api == "Kiosk.ShouldDeleteAllCharacters" then
            local tables = surface.game and surface.game.tables
            return tables and tables.Kiosk and tables.Kiosk.ShouldDeleteAllCharacters == "function"
        end
        local ns, member = api:match("^([^%.]+)%.(.+)$")
        return ns and surface.namespaces[ns] and surface.namespaces[ns][member] or (not ns and surface.functions[api])
    end
    local absent
    if surface then
        for _, api in ipairs(mockNames) do
            if not clientHas(api) then absent = api; break end
        end
    end

    local function stateViolation(st)
        local blocked = st.blockedActions
        if blocked and #blocked > 0 then
            local kind = "combat"
            for _, action in ipairs(blocked) do
                if action.restriction then kind = "protected"; break end
            end
            return ("%d blocked %s action(s), first: %s"):format(#blocked, kind, tostring(blocked[1].action))
        end
        if st.frozenTableChanged and st.frozenTableChanged() then
            return "frozen table contents or metatable changed"
        end
        if st.hasDisallowedSecretKey and st.hasDisallowedSecretKey() then
            return "table marked DisallowSecretKeys contains a secret key"
        end
    end

    local function stopLoad()
        -- Audit while the old globals and addon namespace still retain their tables.
        if l9 and cur.st and (opts.testName or opts.forceErrors) then
            local violation = stateViolation(cur.st)
            if violation and opts.forceErrors then
                results[#results + 1] = { step = 0, kind = "error", ok = false, detail = violation }
            elseif violation then
                runWarnings[#runWarnings + 1] = "Level 9 state violation: " .. opts.testName .. ": " .. violation
            end
        end
        if cur.unhide then cur.unhide(); cur.unhide = nil end
        if cur.stopNil then
            if absence then absence.sample() end
            for _, n in ipairs(cur.stopNil()) do
                if not (opts.checkThat and n == "CheckThat") then
                    -- A single unexplained read wins across reloads.
                    local self = cur.made[n] == cur.nilCounts[n]
                    nilSeen[n] = nilSeen[n] ~= false and (self or cur.fresh[n] == true and cur.nilCounts[n] == 1)
                end
            end
            cur.stopNil = nil
        end
        if cur.stopEmpty then
            for _, e in ipairs(cur.stopEmpty()) do
                local seen = emptySeen[e.name]
                if seen then
                    seen.count = seen.count + e.count
                    if e.uiSourceError then seen.uiSourceError, seen.defaulted, seen.args, seen.at = true, nil, nil, seen.at or e.at end
                else emptySeen[e.name] = e end
            end
            cur.stopEmpty = nil
        end
        if cur.saved then restoreMocks(cur.saved); cur.saved = nil end
    end

    -- H.tocFiles folds chunk paths when loading with a level 8+ addon root.
    local sourcePrefix = "@" .. (l8 and H.foldPath(folder) or folder) .. "/"
    -- Attribute a delivery to the callback source, including shipped libraries but excluding test helpers.
    local function addonHandler(fn, unchecked)
        local src = getinfo(fn, "S").source
        if src:sub(1, #sourcePrefix) ~= sourcePrefix then return false end
        local rel = "/" .. src:sub(#sourcePrefix + 1):lower()
        for _, skip in ipairs(cur.testSkip) do if rel:find(skip, 1, true) then return false end end
        -- A caught callback error invalidates delivery credit, but the addon saw the payload.
        if unchecked then opts.chosenDefaults["eventPayloads." .. unchecked] = true end
        return true
    end

    -- Fires an event at each frame that registered it. Returns the number of frames, or nil and the error.
    local function deliverEvent(source, ev, ...)
        local fired, observed = 0, false
        -- Both simulator transitions and explicit injections can supply unsupported arguments.
        local unchecked = l9 and opts.chosenDefaults and events
            and uncheckedPayload(ev, events[ev], fieldKinds, ...) and ev
        local track = opts.eventSequence or unchecked
        local answer = cur.st.auctionAnswer and cur.st.foreignCode and cur.st.auctionAnswer(ev)
        local function observe(fn)
            if cur.st.traceGap then cur.st.traceGap(ev, nil, fn) end
            if answer and cur.st.foreignCode(fn) then cur.st.auctionUsed() end
            if answer then cur.st.eventListener = fn end -- forwards of this listener are observed, too
            if not track or observed then return end
            observed = addonHandler(fn, unchecked)
            if l9 then cur.st.eventListener = fn end
        end
        if l9 then cur.st.observeListener = (track or answer) and observe or nil end
        if l9 and (ev == "PLAYER_ENTERING_WORLD" or ev == "PLAYER_LEAVING_WORLD") then
            cur.st.inWorld = ev == "PLAYER_ENTERING_WORLD"
        end
        if ev == "FRAME_MANAGER_UPDATE_FRAME" and cur.st.frameVisibility then
            local kind, show = ...
            if type(kind) == "number" and kind == kind and type(show) == "boolean" then
                cur.st.frameVisibility[kind] = show
            end
        end
        -- level 7: Blizzard's item listener (ObjectAPI Item.lua) is registered for ITEM_DATA_LOAD_RESULT and gets it first (#310)
        if ev == "ITEM_DATA_LOAD_RESULT" and cur.st.itemLoadResult then cur.st.itemLoadResult(...) end
        if ev == "VARIABLES_LOADED" and cur.st.variablesLoaded then cur.st.variablesLoaded() end
        local listeners = cur.st.eventListeners and cur.st.eventListeners[ev]
        if listeners then
            for _, row in ipairs(listeners) do
                local fn = not row.removed and cur.st.eventFunction(row.cb)
                if fn and (not row.unit or row.unit == (...)) then
                    observe(fn)
                    local ok, err = cur.st.pathCall(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, nil, ...)
                    if not ok then return nil, tostring(err) end
                end
            end
        end
        -- Only scan frames that ever registered an event, in rising creation order (same semantics as scanning all frames).
        local frames, allEvents = cur.st.frames, H.state9.ALL_EVENTS
        local evFrames = frames.eventFrames
        local index = 0
        while true do
            local f
            if evFrames then
                local nextSlot = H.nextUpdater(evFrames, index, 1)
                if not nextSlot then break end
                index = nextSlot
                f = frames[index]
            else
                index = index + 1
                f = frames[index]
                if f == nil then break end
            end
            local evs = f and rawget(f, "events")
            local heard = type(evs) == "table" and (evs[ev] or evs[allEvents])
            local units = heard and rawget(f, "units")
            local forUnit = heard and (not (units and units[ev]) or units[ev][(...)])
            if not forUnit then -- not registered, or for another unit
            elseif l9 and type(evs[ev]) == "function" then
                local fn = evs[ev]
                observe(fn)
                local ok, err = cur.st.pathCall(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, f, ...)
                if not ok then return nil, tostring(err) end
                if not rawget(f, "_blizzard") then fired = fired + 1 end
            elseif rawget(f, "scripts") and f.scripts.OnEvent then
                observe(f.scripts.OnEvent)
                -- WorldMapFrame forwards events to addon providers. Registration alone is not delivery.
                local st = cur.st
                local previous = st.providerDelivered
                if track and f == rawget(_G, "WorldMapFrame") then
                    st.providerDelivered = function(event, handler)
                        if event == ev then observe(handler) end
                    end
                end
                local ok, err = cur.st.pathCall(H.budgeted, strict and H.DEFAULT_BUDGET or nil, f.scripts.OnEvent, f, ev, ...) -- the script-time budget is level 5
                st.providerDelivered = previous
                if not rawget(f, "_blizzard") then fired = fired + 1 end -- level 7: Blizzard's ChatFrame1 is not one of the addon's frames
                if not ok then return nil, tostring(err) end
                if real then -- level 7: HookScript("OnEvent") hooks run after the handler, in the order they were added
                    local fh = rawget(f, "hooks")
                    for _, hook in ipairs(fh and fh.OnEvent or {}) do
                        observe(hook)
                        ok, err = cur.st.pathCall(H.budgeted, strict and H.DEFAULT_BUDGET or nil, hook, f, ev, ...)
                        if not ok then return nil, tostring(err) end
                    end
                end
            end
        end
        -- Count each successful dispatch once regardless of frame count. Keep only the matched prefix.
        if opts.eventSequence and observed and (ev ~= "ADDON_LOADED" or (...) == name) then
            local nextIndex = #opts.matchedEvents + 1
            local expected = opts.eventSequence[nextIndex]
            if expected == ev or (type(expected) == "table" and expected.event == ev and expected.source == source) then
                opts.matchedEvents[nextIndex] = expected
            end
        end
        return fired
    end
    local function dispatch(source, ev, ...)
        if not l9 then return deliverEvent(source, ev, ...) end
        local st = cur.st
        if ev == "FIRST_FRAME_RENDERED" then st.pendingFirstFrame = nil end
        local previous, listener, observer = st.currentEvent, st.eventListener, st.observeListener
        local phase = st.gapPhase
        if st.traceGap and phase ~= "injected" then st.gapPhase = source end
        st.currentEvent, st.eventListener = ev, nil
        local count, err = deliverEvent(source, ev, ...)
        if st.traceGap then st.gapPhase = phase end
        st.currentEvent, st.eventListener, st.observeListener = previous, listener, observer
        return count, err
    end
    local function fire(...) return dispatch("simulator", ...) end
    local function login(reloading)
        reloading = reloading and not freshLogin
        -- Measured in game on Era and Forever (docs/contracts.md): VARIABLES_LOADED comes after ADDON_LOADED and before PLAYER_LOGIN,
        -- and SPELLS_CHANGED after PLAYER_ENTERING_WORLD. Five UPDATE_BINDINGS fire as well; they are not played.
        local events = { { "ADDON_LOADED", name, hasBindings and true or false, n = 3 }, { "VARIABLES_LOADED" }, { "PLAYER_LOGIN" },
            { "PLAYER_ENTERING_WORLD", not reloading, reloading and true or false, n = 3 }, { "SPELLS_CHANGED" } }
        -- Order relative to PLAYER_LOGIN is simulated. Both signals are per UI load.
        if l9 then
            table.insert(events, 3, { "BINDINGS_LOADED" })
            cur.st.pendingFirstFrame = true
        end
        for _, e in ipairs(events) do
            if e[1] == "PLAYER_LOGIN" then cur.st.loggedIn = true end
            if e[1] == "ADDON_LOADED" then cur.addonDone = true end -- level 7's IsAddOnLoaded: finished as its ADDON_LOADED fires
            local n, err = fire(unpack(e, 1, e.n or #e)) -- exactly the values the game passes: none for VARIABLES_LOADED
            if not n then return false, ("%s handler threw %s"):format(e[1], err) end
            if e[1] == "ADDON_LOADED" and opts.checkThat == "late" then
                -- CheckThat loads after the addon. In game it sets its global in its own ADDON_LOADED handler (AceAddon's OnInitialize);
                -- which frame gets that event first is not measured, so the addon's handlers get it before the global is there.
                cur.checkThatDone = true
                n, err = fire("ADDON_LOADED", "CheckThat", ctBindings)
                if not n then return false, ("ADDON_LOADED handler threw %s"):format(err) end
                _G.CheckThat = cur.api
            end
        end
        return true
    end

    local clockStart, sessionStart -- Preserve both the clock and its origin across UI reloads.
    -- Level 7: the addons C_AddOns answers for. The addon is loading from its first file and loaded once its files and saved
    -- variables are in, as its ADDON_LOADED fires; CheckThat is loaded before the addon, after it ("late", once its own
    -- ADDON_LOADED fires) or not installed ("missing"). An offline block's fake CheckThat counts as loaded before the addon.
    local lodLoad -- level 9 (#400): loads a load-on-demand sibling addon on LoadAddOn; set after loadDeps
    local curList, lodSeen -- the list the current client answers for, and the lower-case names of the load-on-demand addons loaded
    local depCache = {}
    local function dependencies(toc)
        if not depCache[toc] then depCache[toc] = H.tocDeps(toc, surface.client) end
        return depCache[toc]
    end
    local addonPreferences = {}
    local function addonList()
        local list = { { name = name, fields = H.tocFields(tocPath) or {}, deps = l9 and dependencies(tocPath), state = function() return true, cur.addonDone == true end } }
        if opts.checkThat ~= "missing" and opts.checkThat ~= "installed" and name:lower() ~= "checkthat" then -- "installed" is among deps
            local ctToc = root .. "/CheckThat/CheckThat_" .. (surface and surface.client == "forever" and "Camelot" or "Vanilla") .. ".toc"
            list[2] = { name = "CheckThat", fields = H.tocFields(ctToc) or {}, deps = l9 and dependencies(ctToc), state = function()
                local on = opts.checkThat ~= "late" or cur.checkThatDone == true
                return on, on
            end }
        end
        for _, d in ipairs(deps) do -- level 8: a dependency is loaded before the addon
            list[#list + 1] = { name = d.name, fields = H.tocFields(d.toc) or {}, deps = l9 and dependencies(d.toc), loader = d, state = function() return true, d.done == true end }
        end
        if l9 then
            local function preloaded(suffix, demand)
                list[#list + 1] = { name = "Blizzard_" .. suffix, fields = { loadondemand = demand and "1" or "0" },
                    stock = true, state = function() return true, true end }
            end
            for _, suffix in ipairs({ "CUFProfiles", "Communities", "Minimap", "TokenUI" }) do preloaded(suffix) end
            preloaded("TimeManager", true)
            if surface.client == "forever" then preloaded("ObjectiveTracker"); preloaded("PetBattleUI") end
        end
        list.preferences = addonPreferences
        curList, lodSeen = list, {} -- a reload unloads the load-on-demand addons
        return list
    end
    local madeClients = {} -- the fake clients of every load, for the templates no data knows (#391)
    -- What the report below reads of a client. A reload replaces the client by this, because a whole one holds 100 to 200 MB (#1248).
    -- The lists are the client's own, so an old frame that the test still holds can add to them.
    local function reportOf(st)
        local frames, source = st.frames, st.uiSource
        for _, name in ipairs({ "onLoadErrors", "guessedKeysList", "guessed9", "unknownTemplates" }) do frames[name] = frames[name] or {} end
        return { handled = st.handled, stockErrors = st.stockErrors, errors = st.errors, installedFrom = st.installedFrom, interactions = st.interactions,
            needsLevel10 = st.needsLevel10,
            frames = { onLoadErrors = frames.onLoadErrors, guessedKeysList = frames.guessedKeysList, guessed9 = frames.guessed9, unknownTemplates = frames.unknownTemplates },
            uiSource = source and { error = source.error, skipped = source.skipped, late = source.late and { skipped = source.late.skipped } } }
    end
    local function client(reloading)
        H.budgetFakeFree = l9 and true or false
        H.budgetNojit = l9 and opts.nojitUserCode and true or false
        if activeZygote and Runner.zygote == activeZygote and activeZygote.nextSlot <= #activeZygote.slots then
            local z = activeZygote
            local slot = z.slots[z.nextSlot]
            z.slots[z.nextSlot] = nil
            z.nextSlot = z.nextSlot + 1
            if z.nextSlot > #z.slots then Runner.zygote = nil end
            local extraGlobals = {}
            for k, v in next, _G do
                if z.preGlobals[k] == nil then extraGlobals[k] = v end
            end
            local wrappedNewproxy = rawget(_G, "newproxy")
            slot.postSnap(true)
            H.applyStateCells(slot.postCells)
            rawset(_G, "newproxy", wrappedNewproxy)
            local st = slot.st
            if st.stockScopeHeld then st.stockScopeHeld.st = st end
            for k, v in next, extraGlobals do
                if rawget(_G, k) == nil then
                    rawset(_G, k, v)
                    if st.secure then st.secure[k] = true end
                    if st.secureValue then st.secureValue[k] = v end
                end
            end
            st.scriptBudget = strict and H.DEFAULT_BUDGET or nil
            st.loadOnDemand = l9 and lodLoad or nil
            st.reloadingUI = (reloading and not freshLogin) and true or false
            if reloading or clockStart ~= nil or sessionStart ~= nil then
                local newNow = clockStart or 1
                local delta = newNow - (st.now or 1)
                st.now = newNow
                st.sessionStart = sessionStart or newNow
                if st.profileStart then st.profileStart = st.profileStart + delta end
                if delta ~= 0 and st.queue then
                    for i = 1, #st.queue do st.queue[i].due = st.queue[i].due + delta end
                end
            end
            if real and st.setAddons then curList = st.setAddons(addonList()) end
            if st.setPlayerIdentity then st.setPlayerIdentity(curChar and curChar.name, curChar and curChar.realm) end
            interface = select(4, _G.GetBuildInfo())
            madeClients[#madeClients + 1] = st
            local timing = opts.timing -- the counters of ct test --timing
            if timing then
                local kind = reloading and "reloads" or "loads"
                timing[kind], st.timing = timing[kind] + 1, timing
            end
            return st
        end
        if opts.pauseGC then collectgarbage("stop") end -- ct test: a build makes little garbage, and each pass would walk the whole client
        local st = H.stubClient({ taint = level >= 6, scriptBudget = strict and H.DEFAULT_BUDGET or nil, toc = level >= 2 and tocIface() or nil, allInsecure = level < 2, loggedIn = not lifecycle,
            clock = timed and { start = clockStart, sessionStart = sessionStart, precise = real, frameStep = real and H.FRAME_STEP or nil } or nil, client = surface, widgets = real, gameData = real, level8 = l8, level9 = l9, level10 = level >= 10, level11 = level >= 11, uiSource = uiSource, events = l8 and events or nil, recordingsDirs = l8 and type(spec.recordings) == "string" and { pathJoin(root, spec.recordings) } or nil, addonsRoot = l8 and (folder:match("^(.*)[/\\][^/\\]+$") or "..") or nil, loadOnDemand = l9 and lodLoad or nil,
            addons = real and addonList() or nil, name = curChar and curChar.name, realm = curChar and curChar.realm, reloadingUI = reloading and not freshLogin })
        if opts.pauseGC then collectgarbage("restart", -1) end
        interface = select(4, _G.GetBuildInfo())
        madeClients[#madeClients + 1] = st
        local timing = opts.timing -- the counters of ct test --timing
        if timing then
            local kind = reloading and "reloads" or "loads"
            timing[kind], st.timing = timing[kind] + 1, timing
        end
        return st
    end

    local function restoreSaved(names)
        for _, key in ipairs(names) do
            if cur.deferred[key] ~= nil then
                rawset(_G, key, savedCopy(cur.deferred[key]))
                cur.deferred[key] = nil
            end
        end
    end

    -- One load of the addon. sv is what the saved-variables file holds; mocks and counts belong to the group.
    local function load(chunks, mocks, counts, sv, reloading, liveChar, itemGUIDs, switched)
        if loads > 0 then
            stopLoad()
            local mode = opts.singleShot and "fastCarry" or "carry"
            local z = activeZygote
            if z and Runner.zygote == z and z.nextSlot <= #z.slots then
                local nxt, last = z.slots[z.nextSlot], z.slots[#z.slots]
                restoreGlobals(mode, nxt.bornLo, last.bornHi, nxt.frozenLo, last.frozenHi)
            else
                restoreGlobals(mode)
            end
        end -- a reload: a frame the test holds keeps its widget state (dropped at the end of the run)
        loads = loads + 1
        local st = client(reloading)
        local previous = reloading and cur and cur.st
        if previous then
            st.itemGUIDSerial = previous.itemGUIDSerial
            madeClients[#madeClients - 1] = reportOf(previous)
        end
        cur = { st = st, entries = {}, counts = counts, saved = {}, boxes = {}, mocks = mocks, facts = {}, runErrs = {} }
        local rok, rerr = pcall(replayState, st)
        if not rok then return false, tostring(rerr) end
        if previous and l9 then
            -- Account data belongs to the client, outside the tested addon's TOC.
            if st.savedSets and previous.savedSets then
                for key, row in pairs(savedCopy(previous.savedSets)) do st.savedSets[key] = row end
            end
            if st.capi and previous.capi then
                local mode, old = st.capi.get().editMode, previous.capi.get().editMode
                restoreLayouts(mode, old, liveChar ~= nil and not switched)
            end
        end
        -- Same-character transactions must be visible to addon initialization and PLAYER_LOGIN.
        if liveChar then
            local state = st.character.state()
            state.money, state.bags, state.equipment = liveChar.money, liveChar.bags, liveChar.equipment
            st.itemGUIDs = itemGUIDs
            state.mail, state.loot = liveChar.mail, liveChar.loot
            if spec.server then -- what the server sold stays sold
                state.currencies, state.trainer = liveChar.currencies, liveChar.trainer
                -- What a fight, a cast or a death changed stays too.
                state.reputation, state.rest, state.auras = liveChar.reputation, liveChar.rest, liveChar.auras
                state.cooldowns.spells = liveChar.cooldowns.spells
                state.group, state.invitation = liveChar.group, liveChar.invitation
                if state.group then state.group.readyUntil, state.group.answers = nil, nil end -- the new client heard no ready check
                state.guild, state.guildInvitation = liveChar.guild, liveChar.guildInvitation
                state.channels, state.player.afk, state.player.dnd = liveChar.channels, liveChar.player.afk, liveChar.player.dnd
                -- A listing, a queue, a battleground, a place after a journey and a summon. fake_meetserver.lua drops what a logout ends.
                state.lfg, state.pvp, state.instance, state.location = liveChar.lfg, liveChar.pvp, liveChar.instance, liveChar.location
                if state.location then state.location.taxiMapID = nil end -- the window is closed
                for _, key in ipairs({ "health", "power", "dead", "ghost", "releaseAt", "reclaimAt", "resurrectOffer", "summon" }) do state.player[key] = liveChar.player[key] end
                if previous and not switched and st.capi and previous.capi then
                    local screen, before = st.capi.get(), previous.capi.get()
                    screen.bank, screen.duel = before.bank, before.duel
                end
            end
            -- The delayed server queue belongs to the old client. An unsent draft can be retried.
            if state.mail and state.mail.draft then state.mail.draft.pending = nil end
            if state.mail then state.mail.pendingCommands = nil end
            state.quests, state.questgiver = liveChar.quests, liveChar.questgiver
            -- Fixture replay would start the POI countdown again at reload time.
            if state.location and liveChar.location then state.location.maps = liveChar.location.maps end
            for _, key in ipairs({ "level", "xp", "xpMax" }) do state.player[key] = liveChar.player[key] end
        end
        if previous and l9 then st.character.closeWindows() end
        plainCreate = _G.CreateFrame
        -- What the shared fake client lacked: a record of the events a frame registered.
        -- Hoist the event methods once per client so every frame shares the same closures instead of allocating ~9 closures per frame.
        local unitOrder = setmetatable({}, { __mode = "k" }) -- level 7: the units of a unit event, in the order they were named
        local create = _G.CreateFrame
        local function noteEv(self)
            local fr = rawget(self, "_frames8") or st.frames
            if fr and H.noteEventFrame then H.noteEventFrame(fr, self) end
        end
        local regEvent, unregEvent, regUnitEvent, unregAllEvents, isEvRegistered
        regEvent = function(self, ev)
            local evs = rawget(self, "events")
            if not evs then evs = {}; rawset(self, "events", evs) end
            evs[ev] = true
            noteEv(self)
        end
        if lifecycle then
            unregEvent = function(self, ev)
                local evs = rawget(self, "events")
                if evs then evs[ev] = nil end
            end
        end
        if timed then -- the client refuses an event it does not have
            -- Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap H6): the client reads an event name in any case; an unknown name
            -- (a number or "" too) raises the text with its function name twice for RegisterEvent and UnregisterEvent and once for
            -- RegisterUnitEvent; no name at all raises the usage text.
            local function canon(ev)
                if type(ev) == "string" and not events[ev] and events[ev:upper()] then return ev:upper() end
                return ev
            end
            local function register(self, ev, unit)
                if ev == nil then error("bad argument #2 to '?' (Usage: local registered = self:" .. (unit and "RegisterUnitEvent(eventName [, unit...])" or "RegisterEvent(eventName)") .. ")", 3) end
                ev = canon(ev)
                if not events[ev] then
                    local name = unit and "Frame:RegisterUnitEvent(): " or "Frame:RegisterEvent(): Frame:RegisterEvent(): "
                    error((name .. "Attempt to register unknown event \"%s\""):format(tostring(ev)), 3)
                end
                local unavailable = l9 and st.character.state().unavailableEvents
                if unavailable and unavailable[ev] then
                    local level, caller = 3, getinfo(3, "f")
                    -- Skip the API's protected call and the harness's protected dispatch.
                    for _ = 1, 2 do
                        if not caller or (caller.func ~= nativePcall and caller.func ~= nativeXpcall) then break end
                        level = level + 1
                        caller = getinfo(level, "f")
                    end
                    local target = caller and caller.func
                    local tailTarget
                    if target == st.pathCall then
                        local _, protect = getlocal(level, 1)
                        local slot = protect == H.budgeted and -2 or -1
                        -- LuaJIT can remove a tail-returning chunk or callback.
                        -- pathCall retains that target in its dispatch arguments.
                        local _, dispatched = getlocal(level, slot)
                        if type(dispatched) == "function" then
                            target, tailTarget = dispatched, dispatched
                        end
                    end
                    if opts.chosenDefaults and target and addonHandler(target) then
                        opts.chosenDefaults["inferred.eventRegistration." .. ev] = true
                    end
                    if st.traceGap then st.traceGap(ev, "registration-refused", tailTarget) end
                    return
                end
                local evs = rawget(self, "events")
                if not evs then evs = {}; rawset(self, "events", evs) end
                local had = evs[ev]
                evs[ev] = true
                noteEv(self)
                if st.traceGap then st.traceGap(ev, "registration") end
                return ev, not had
            end
            -- Level 10: true, or false for an event the frame has already (wiki: API Frame RegisterEvent, #1108).
            local function registered(new) if st.level10 then return new end end
            regEvent = function(self, ev)
                local new
                ev, new = register(self, ev)
                if not ev then return end
                local u = rawget(self, "units"); if u then u[ev] = nil end
                if unitOrder[self] then unitOrder[self][ev] = nil end
                return registered(new)
            end
            -- A unit event reaches the frame only for its units: the first value of the event names the unit.
            regUnitEvent = function(self, ev, ...)
                local new
                ev, new = register(self, ev, true)
                if not ev then return end
                local units, order = {}, {}
                for i = 1, select("#", ...) do local u = select(i, ...); if u and not units[u] then units[u] = true; order[#order + 1] = u end end
                if next(units) then local u = rawget(self, "units") or {}; rawset(self, "units", u); u[ev] = units end
                unitOrder[self] = unitOrder[self] or {}
                unitOrder[self][ev] = order[1] and order or nil
                return registered(new)
            end
        end
        if real then -- level 7: the rest of the game's event registration (wiki: Frame:UnregisterAllEvents, RegisterAllEvents, IsEventRegistered)
            unregAllEvents = function(self) self.events = {}; rawset(self, "units", nil); unitOrder[self] = nil end
            isEvRegistered = function(self, ev)
                if l9 and ev == nil then error("Usage: IsEventRegistered(event)", 2) end
                local evs = rawget(self, "events")
                if not evs then
                    if l9 then return false, nil end
                    return false
                end
                if type(ev) == "string" and not evs[ev] and evs[ev:upper()] then ev = ev:upper() end -- any case (gap H6)
                local registered = not not evs[ev]
                local order = registered and unitOrder[self] and unitOrder[self][ev]
                if order then return true, unpack(order) end
                if l9 then return registered, nil end -- H6 on both clients includes the empty unit result
                return registered
            end
            unregEvent = function(self, ev)
                if timed and events then -- gap H6: an event the client does not have raises
                    if type(ev) == "string" and not events[ev] and events[ev:upper()] then ev = ev:upper() end
                    if ev ~= nil and not events[ev] then
                        error(("Frame:UnregisterEvent(): Frame:UnregisterEvent(): Attempt to unregister unknown event \"%s\""):format(tostring(ev)), 2)
                    end
                end
                local evs = rawget(self, "events")
                if evs then evs[ev] = nil end
                local u = rawget(self, "units"); if u then u[ev] = nil end
                if unitOrder[self] then unitOrder[self][ev] = nil end
            end
        end
        local registration = function(f)
            if not rawget(f, "events") then f.events = {} end
            rawset(f, "RegisterEvent", regEvent)
            if unregEvent then rawset(f, "UnregisterEvent", unregEvent) end
            if regUnitEvent then rawset(f, "RegisterUnitEvent", regUnitEvent) end
            if real then
                rawset(f, "UnregisterAllEvents", unregAllEvents)
                rawset(f, "RegisterAllEvents", H.state9.registerAllEvents)
                rawset(f, "IsEventRegistered", isEvRegistered)
            end
            return f
        end
        if not l9 then _G.CreateFrame = function(...) return registration(create(...)) end end
        -- Level 9 installs event methods before template OnLoad, so its registrations and unit filters survive creation.
        if l9 then
            st.frames.registerCreated = registration
            -- Index any frames already registered before the runner attached (e.g. stock frames from stubClient).
            st.frames.eventFrames = st.frames.eventFrames or {}
            st.frames.eventListed = st.frames.eventListed or {}
            for i = 1, #st.frames do
                local evs = rawget(st.frames[i], "events")
                if type(evs) == "table" and next(evs) ~= nil then H.noteEventFrame(st.frames, st.frames[i]) end
            end
        end
        -- Level 7: Blizzard's ChatFrame1 registers the client's chat events, with the same registration methods as an addon's frame.
        local cf = real and rawget(_G, "ChatFrame1")
        if type(cf) == "table" and rawget(cf, "_blizzard") then
            registration(cf)
            for ev in pairs(events or {}) do if H.isChatEvent(ev, surface and surface.client) then cf.events[ev] = true end end
            noteEv(cf)
        end
        if opts.prepare then opts.prepare(H, st) end
        if real then -- level 7: item data that comes in fires its events at the addon's frames; the group's uncached items
            st.fireEvent = function(ev, ...) return fire(ev, ...) end
            st.items.uncached = groupItems or st.items.uncached
        end
        oldCT = _G.CheckThat
        local entries, facts = cur.entries, cur.facts
        if opts.checkThat then -- ct test: CheckThat's own API, there before the addon (early), after it (late) or not at all (missing).
            -- "installed" is the whole addon from the folder beside this one. It sets its global itself.
            cur.api = opts.checkThat ~= "missing" and opts.checkThat ~= "installed" and realCheckThat() or nil
            _G.CheckThat = opts.checkThat == "early" and cur.api or nil
        else _G.CheckThat = {
            PROTOTYPE = true,
            Entry = function(addon, ename, fn)
                -- The same rules as CheckThat.Entry in the game (CheckThat/Model/Entries.lua).
                if type(addon) ~= "string" or #addon < 1 or #addon > 32 or addon:find("[^%w_%-]")
                    or type(ename) ~= "string" or #ename < 1 or #ename > 42 or ename:find("[^%w_%.%-]") or type(fn) ~= "function" then return false end
                entries[addon] = entries[addon] or {}
                entries[addon][ename] = fn
                return true
            end,
            API_VERSION = 2,
            Report = function(addon, key, value)
                local line = ("[%s] %s=%s"):format(addon, key, tostring(value))
                reports[#reports + 1] = line
                facts[#facts + 1] = line
                return true
            end,
        } end
        -- H3/H5: restore each addon's data once, after its files and before
        -- ADDON_LOADED. A later assignment must not rewind a dependency.
        if l9 then
            cur.deferred = {}
            for n, v in pairs(sv or {}) do cur.deferred[n] = v end
        end
        local function assign()
            if not l9 then
                for n, v in pairs(sv or {}) do rawset(_G, n, savedCopy(v)) end
                return
            end
            restoreSaved(meta.savedVariables)
        end
        if lifecycle then
            for n in pairs(declared) do rawset(_G, n, nil) end
            if meta.savedVariablesFirst then assign() end
        end
        local skip = { "/libs/", "/libraries/" }
        local hooksFile = opts.hooksFile or spec.hooks -- ct test names its test file in opts.hooksFile
        if type(hooksFile) == "string" then -- a hooks file inside the addon folder is test code: its nil reads are not the addon's
            local hp = pathJoin(root, hooksFile)
            if hp:sub(1, #folder + 1) == folder .. "/" then skip[#skip + 1] = "/" .. hp:sub(#folder + 2):lower() end
        end
        if type(opts.testDir) == "string" then -- ct test: the addon's whole tests folder (helpers too) is test code
            local td = pathJoin(root, opts.testDir)
            cur.st.testPrefix = "@" .. H.foldPath(td) .. "/"
            if td:sub(1, #folder + 1) == folder .. "/" then skip[#skip + 1] = "/" .. td:sub(#folder + 2):lower() .. "/" end
        end
        H.addonRoots[(folder:gsub("^%./", ""))] = folder:match("[^/\\]+$") -- debugstack names the addon's files by its folder (#389)
        if l8 then H.addonRoots[(H.foldPath(folder):gsub("^%./", ""))] = H.foldPath(folder):match("[^/\\]+$") end -- the chunks' own names
        cur.nilCounts, cur.fresh, cur.made = {}, {}, {}
        if absence then absence.sample() end
        cur.stopNil = H.recordNilReads({ sourcePrefix }, skip, cur.nilCounts)
        -- Calls that answered nothing (#372): the addon's libraries count too (a library's call fails the addon), test code does not.
        local testSkip = {}
        for i = 3, #skip do testSkip[#testSkip + 1] = skip[i] end
        cur.testSkip = testSkip
        if opts.visual then opts.visual.source(folder:match("[^/\\]+$"), testSkip) end
        if l9 and rawget(_G, "loadstring") then
            _G.loadstring = function(text, name, mode)
                local fn, err = Lua51.loadstring(text, name, mode)
                if fn then nojitChunk(fn) end
                return fn, err
            end
        end
        if l9 and spec.secrets then
            cur.st.startSecrets(level >= 11)
            SecretGuard.install(cur.st.secretParts)
            if rawget(_G, "loadstring") then
                _G.loadstring = function(text, name, mode)
                    local fine, why = Lua51.loadstring(text, name, mode)
                    local code = fine and type(text) == "string" and SecretGuard.rewrite(Lua51.fixText(text))
                    local guarded = code and Lua51.loadstring(code, name or text, mode)
                    if guarded then return nojitChunk(guarded) end
                    if fine and type(text) == "string" and text:byte() ~= 27 then
                        runWarnings[#runWarnings + 1] = ("loadstring %s: operations on secret values are not checked in this text"):format(tostring(name or "without a name"))
                    end
                    return nojitChunk(fine), why
                end
            end
        end
        cur.unhide = hideGlobals(hidden)
        local ns = {}
        cur.ns = ns -- a hook's ctx.ns: the namespace of this load
        if l9 and opts.gapTrace then traceGaps(cur.st, opts.gapTrace, sourcePrefix, deps, H.foldPath, events) end
        cur.stopEmpty = H.recordEmptyCalls(cur.st, { sourcePrefix }, testSkip, opts.measuredCalls, opts.chosenDefaults, ns, opts.mockAnswers)
        if level >= 11 and opts.windowAnswers then
            cur.st.onLoginAnswer = function(name) opts.windowAnswers["login." .. name] = true end
            cur.st.onStockAnswer = function(name) opts.windowAnswers["blizzard." .. name] = true end
        end
        local ok, err
        local lok, lerr = xpcall(function()
            -- Level 8 (#368, #377): each dependency loads first, as the game loads addons in order: its files, then its ADDON_LOADED.
            -- Its saved variables start empty unless seeded in savedVariables. Its globals and frames are its own; the nil-read and empty-call reports stay the addon's.
            local function runDeps()
                for _, d in ipairs(deps) do d.done, d.loadError, d.namespace = false, false, nil end
                for _, d in ipairs(deps) do
                    for _, n in ipairs(d.saved) do rawset(_G, n, nil) end -- empty before its files run, so their defaults stay (as the addon's own)
                    d.namespace = {}
                    local dok, derr = runChunks(d.chunks, d.name, d.namespace, cur.st)
                    -- the game goes on loading after an error in another addon's file: a warning, and the addon still loads
                    if not dok then
                        d.loadError = true
                        local w = ("the dependency %s raised %s"):format(d.name, derr)
                        local dup = false
                        for _, x in ipairs(runWarnings) do if x == w then dup = true end end
                        if not dup then runWarnings[#runWarnings + 1] = w end
                    end
                    if l9 then restoreSaved(d.saved)
                    else
                        for _, n in ipairs(d.saved) do
                            if sv and sv[n] ~= nil then rawset(_G, n, savedCopy(sv[n])) end
                        end
                    end
                    d.done = true -- loaded once its ADDON_LOADED fires, as the addon itself (level 7)
                    if lifecycle then
                        local n, ferr = fire("ADDON_LOADED", d.name, false)
                        if not n then return false, ("ADDON_LOADED handler threw %s"):format(ferr) end
                    end
                    -- The test asked for the whole addon. One that did not start must not pass a test that guards its calls.
                    if opts.checkThat == "installed" and d.name:lower() == "checkthat" and (not dok or rawget(_G, "CheckThat") == nil) then
                        return false, ("checkThat = \"installed\": CheckThat did not start: %s"):format(tostring(derr or "it set no global CheckThat"))
                    end
                end
                if l9 then curList[1].namespace = ns end
                return true
            end
            if spec.delayedServer then st.delayedServer = true end
            if spec.server then
                -- A rule answers, not a recording, so the run cannot count as checked against the game.
                st.server.onUse = function(kind) if opts.chosenDefaults then opts.chosenDefaults["serverRules." .. kind] = true end end
                -- Only Blizzard's window asked, and nothing here used the answer so far (#1202): named in the report, without an effect on the score.
                st.server.onWindow = level >= 11 and opts.windowAnswers and function(kind) opts.windowAnswers["serverRules." .. kind] = true end or nil
                st.server.start(spec.server, serverWorld, charKey(curChar))
            end
            if spec.mockAfterLoad then
                if st.refreshSecure then st.refreshSecure() end
                ok, err = runDeps()
                if ok then ok, err = runChunks(chunks, name, ns, cur.st) end
                applyMocks(mocks, counts, cur.saved, cur.boxes, cur.st.onMock)
                if real then st.gateItems() end
            else
                applyMocks(mocks, counts, cur.saved, cur.boxes, cur.st.onMock)
                if real then st.gateItems() end -- the uncached item gate goes over the mocks
                if st.refreshSecure then st.refreshSecure() end
                ok, err = runDeps()
                if ok then ok, err = runChunks(chunks, name, ns, cur.st) end
            end
            -- A library that looks for itself and then makes itself (LibStub). A name of the client stays a gap: the game would have answered.
            if ok and l9 then
                for n, count in pairs(cur.nilCounts) do
                    if rawget(_G, n) ~= nil and not clientName(surface, n) then cur.made[n] = count end
                end
            end
            if ok and lifecycle then
                if not meta.savedVariablesFirst then assign() end
                -- Only own variables absent after assignment on the initial load qualify.
                if loads == 1 then
                    for _, n in ipairs(meta.savedVariables) do
                        if (not sv or sv[n] == nil) and not cur.nilCounts[n] and rawget(_G, n) == nil then cur.fresh[n] = true end
                    end
                end
                ok, err = login(reloading)
                if l9 then st.frames.tick9 = (st.frames.tick9 or 0) + 1 end -- the first frame in the world passes before a test acts
                st.countStock = level >= 11 -- from here on: the login builds every window, whatever the test is about
                for n in pairs(cur.fresh) do
                    if not ok or cur.nilCounts[n] ~= 1 or rawget(_G, n) == nil then cur.fresh[n] = nil end
                end
            end
        end, tostring)
        if st.traceGap then st.gapPhase = "call" end
        if not lok then return false, "the runner failed while loading: " .. lerr end
        if ok and opts.loaded then -- test code: it runs with the hidden globals back, and its error fails the load
            cur.unhide()
            local cok, cerr = xpcall(function() opts.loaded(ns, st, loads) end, debug.traceback)
            cur.unhide = hideGlobals(hidden)
            if not cok then return false, "opts.loaded failed: " .. tostring(cerr) end
        end
        return ok, err
    end

    -- The hook context (ctx), the first public fake-client API: fields are only added, never removed or changed in meaning.
    -- A hook is test code, so the globals hidden from addon code are back while it runs.
    -- While a hook runs the hidden names hold the host's values (lend); the addon's own values, such as an ffi it set, go back after
    -- it (giveBack). Addon code a hook runs through ctx.fire and ctx.advance gets the addon's values for that time (asAddon).
    local lent
    local function lend() lent = {}; for _, n in ipairs(hidden) do lent[n] = rawget(_G, n); rawset(_G, n, host[n]) end end
    local function giveBack() for _, n in ipairs(hidden) do rawset(_G, n, lent[n]) end; lent = nil end
    local function asAddon(f, ...)
        if not lent then return f(...) end -- already addon code: a handler or timer that ctx.fire or ctx.advance runs
        giveBack()
        local r = pack(pcall(f, ...))
        lend()
        if not r[1] then error(r[2], 0) end
        return unpack(r, 2, r.n)
    end
    H.runnerSource, H.inputDispatch = getinfo(1, "S").source, asAddon -- what st.clientWrite asks: this file is not addon code, and a ctx call stands for the player
    local reloadNow -- the game's reload, as a reload step does it; set once chunks is known
    local failedCheck, rejectedChecks
    -- Metamethods can throw before failCheck runs. Each nested attempt must finish.
    local pendingChecks = opts.checks and {}
    local function beginCheck(label)
        if pendingChecks and type(label) == "string" then
            pendingChecks[label] = (pendingChecks[label] or 0) + 1
        end
    end
    local function rejectCheck(label)
        if opts.checks and type(label) == "string" then
            -- Repeating the label cannot turn a rejected assertion into evidence.
            rejectedChecks = rejectedChecks or {}
            rejectedChecks[label] = true
        end
    end
    local function failCheck(label, detail)
        if opts.checks and type(label) == "string" then
            if absence then absence.sample(cur.nilCounts, label) end
            rejectCheck(label)
            local site = getinfo(3, "Sl")
            if site then failedCheck = { label = label, message = ("%s:%d: %s"):format(site.short_src, site.currentline, detail) } end
        end
        error(detail, 3)
    end
    -- Scenario evidence must come from the message, even when a handler wraps another error.
    local function errorMessage(detail)
        local start = 1
        while true do
            local prefix, nextStart = detail:match("^([^\r\n]-):%d+: ()", start)
            if not prefix or not (prefix:match("%.lua$") or prefix:match('%[string ".*"%]$')) then
                local trace = detail:find("\r?\nstack traceback:", start)
                return detail:sub(start, trace and trace - 1 or -1)
            end
            start = nextStart
        end
    end
    local function checked(label)
        if opts.visual then opts.visual.take(cur.st, "assert", label) end
        if pendingChecks and type(label) == "string" then
            if absence then absence.sample(cur.nilCounts, label, true) end
            pendingChecks[label] = pendingChecks[label] - 1
            opts.checks[#opts.checks + 1] = label
            if opts.observer then opts.observer.check(label, cur.facts, openRun, opts.forceErrors) end
        end
    end
    -- A picture shows each frame after its layout ran.
    local function settle() if cur.st.frames.l9 then H.reportSizes(cur.st.frames) end end
    local function ctxFor(counts, mocks)
        local function differ(a, b, path, seen, label)
            if type(a) ~= type(b) or type(a) ~= "table" then
                if a ~= b then return path, a, b end
                return nil
            end
            -- Each actual table can recur against several distinct expected tables.
            if seen[a] and seen[a][b] then return nil end
            seen[a] = seen[a] or {}
            seen[a][b] = true
            -- Check presence before __index can supply or even insert a default.
            -- Keep the original lookup and diagnostic for ordinary test execution.
            for k, v in pairs(b) do
                if opts.checks and rawget(a, k) == nil then rejectCheck(label) end
                local p, x, y = differ(a[k], v, path .. "." .. tostring(k), seen, label)
                if p then return p, x, y end
            end
            for k, v in pairs(a) do
                if opts.checks and rawget(b, k) == nil then rejectCheck(label) end
                if b[k] == nil then return path .. "." .. tostring(k), v, nil end
            end
            return nil
        end
        local ctx, leave
        local function again(kind, how)
            if not lent then error("ctx." .. kind .. " runs from the test or hook itself, not from a handler or timer it fires", 2) end
            local character
            if how ~= nil then -- level 7: { character = { name =, realm = } } logs in as that character (realm: the current one)
                if type(how) ~= "table" then error("ctx." .. kind .. ": the option is a table, such as { character = { name = \"Alt\" } }", 2) end
                if how.character ~= nil then
                    if not real then error("ctx." .. kind .. " with a character needs offline level 7", 2) end
                    local c = how.character
                    if type(c) == "table" and c.realm == nil and curChar then c = { name = c.name, realm = curChar.realm } end
                    local p = charProblem(c, "ctx." .. kind .. ": character")
                    if p then error(p, 2) end
                    character = { name = c.name, realm = c.realm }
                end
            end
            if opts.observer and openRun then opts.observer.reload(cur.facts) end
            local server = cur.st.server -- level 9
            if server and server.world then server.world.loggedOut = kind ~= "reload" end
            local rok, rerr = asAddon(reloadNow, mocks, counts, character, kind)
            if not rok then error(("the %s failed: "):format(kind == "reload" and kind or "login after the " .. kind) .. tostring(rerr), 2) end
            ctx.ns = cur.ns
            -- An open run sends start again when the addon registers in the new load.
            if #(cur.runErrs or {}) > 0 then error("the addon's OnRun function raised at the reload: " .. table.concat(cur.runErrs, "; "), 2) end
        end
        -- The text of the last save, as the game writes it. A file's own text stays until the next save.
        local function savedFileText(kind)
            if not l9 then error("ctx.savedText needs offline level 9", 2) end
            kind = kind or "account"
            if kind ~= "account" and kind ~= "character" then error('ctx.savedText: the file is "account" or "character", got ' .. tostring(kind), 2) end
            if savedText[kind] then return savedText[kind] end
            local names = {}
            for _, n in ipairs(meta.savedVariables) do if (perChar[n] == true) == (kind == "character") then names[#names + 1] = n end end
            local vars = {}
            for _, n in ipairs(names) do vars[n] = savedCopy(committed and committed[n], nil, true) end
            return SavedFile.write(names, vars)
        end
        ctx = {
            ns = cur.ns, client = surface and surface.client, level = level,
            fire = function(ev, ...)
                -- Level 9: the client fires COMBAT_LOG_EVENT_UNFILTERED with no value; the payload is what CombatLogGetCurrentEventInfo
                -- answers (wiki: API CombatLogGetCurrentEventInfo). ctx.fire keeps its values for that call and gives the handlers none.
                if ev == "COMBAT_LOG_EVENT_UNFILTERED" and cur.st.level9 then
                    if events then -- the level 4 check first (the event must exist); the payload is no event value, so it counts none
                        local p = eventProblem(ev, 0, "ctx.fire")
                        if p then error(p, 2) end
                    end
                    cur.st.combatLog = { n = select("#", ...), ... }
                    if cur.st.recordCombatLog then cur.st.recordCombatLog(cur.st.combatLog) end
                    local n, ferr = asAddon(dispatch, "injected", ev)
                    if not n then error(("%s handler threw %s"):format(tostring(ev), tostring(ferr)), 2) end
                    return n
                end
                if events then -- level 4 and up: the same check as an event step
                    local p = eventProblem(ev, select("#", ...), "ctx.fire")
                    if p then error(p, 2) end
                end
                local n, ferr = asAddon(dispatch, "injected", ev, ...)
                if not n then error(("%s handler threw %s"):format(tostring(ev), tostring(ferr)), 2) end
                return n
            end,
            -- Level 7: entering combat fires PLAYER_REGEN_DISABLED while InCombatLockdown() is still false, then locks; leaving unlocks,
            -- then fires PLAYER_REGEN_ENABLED. The state drivers resolve right after the event, in the same call (measured, CTProbe v11,
            -- Era 1.15.9 and Forever 1.60.1: a [combat] driver changes in the same frame, after the event). No event fires when the
            -- state does not change. A handler that raises raises here, after the state and the drivers changed. Below level 7 only
            -- the state changes.
            combat = function(on)
                on = on and true or false
                if not real then return cur.st.setCombat(on) end
                if on == cur.st.combat then return end
                local n, ferr
                -- Level 9: PLAYER_IN_COMBAT_CHANGED comes after PLAYER_REGEN_DISABLED and before the lock, and before PLAYER_REGEN_ENABLED
                -- (measured, #1086, both clients).
                local changed, cerr = true, nil
                local function inCombatChanged()
                    if not l9 or cur.st.character.state().player.combat then return end
                    -- Blizzard's own frames read UnitAffectingCombat("player") in this event to show themselves, so it is already true.
                    cur.st.enteringCombat = on
                    changed, cerr = asAddon(fire, "PLAYER_IN_COMBAT_CHANGED", on)
                    cur.st.enteringCombat = nil
                end
                if on then
                    n, ferr = asAddon(fire, "PLAYER_REGEN_DISABLED")
                    inCombatChanged()
                    cur.st.setCombat(true)
                else
                    cur.st.setCombat(false)
                    inCombatChanged()
                    n, ferr = asAddon(fire, "PLAYER_REGEN_ENABLED")
                end
                asAddon(cur.st.resolveDrivers)
                if not n then error(("%s handler threw %s"):format(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED", tostring(ferr)), 2) end
                if not changed then error("PLAYER_IN_COMBAT_CHANGED handler threw " .. tostring(cerr), 2) end
            end,
            -- Level 9: moveCursor(frame) puts the cursor at the frame's center with the frame as mouse focus; moveCursor(nil, x, y) puts
            -- it at a point with none; moveCursor() puts it back at the screen's center.
            moveCursor = function(frame, x, y)
                cur.st.interactions = (cur.st.interactions or 0) + 1
                if not cur.st.level9 then error("ctx.moveCursor: needs offline level 9", 2) end
                H.moveCursor(frame, x, y)
            end,
            -- Behavioral UI interaction primitives (ct.API 6): simulate real player input on addon frames so tests exercise behavior, not just load.
            click = function(frame, button)
                local st = cur.st
                st.interactions = (st.interactions or 0) + 1
                if type(frame) == "string" then
                    if frame == "WorldFrame" and st.requestCursorDeletion then frame = _G.WorldFrame
                    else frame = rawget(_G, frame) end
                end
                if type(frame) ~= "table" then error("ctx.click: expected a frame or global frame name", 2) end
                if opts.visual then opts.visual.clicking(frame) end
                if type(frame.IsVisible) == "function" and not frame:IsVisible() then
                    error(("ctx.click: frame %s is not visible"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                if type(frame.IsEnabled) == "function" and frame:IsEnabled() == false then
                    error(("ctx.click: frame %s is disabled"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                local world = st.requestCursorDeletion and frame == rawget(_G, "WorldFrame")
                if not world and type(frame.IsMouseEnabled) == "function" and frame:IsMouseEnabled() == false then
                    error(("ctx.click: frame %s does not have mouse enabled"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                if st.level9 and not world and type(frame.GetRect) == "function" and not frame:GetRect() then
                    local w = ("ctx.click: frame %s has no place on the screen (no SetPoint, or its anchors lead nowhere), so a player cannot click it"):format(
                        (H.widgetName and H.widgetName(frame)) or rawget(frame, "name") or "without a name")
                    local dup
                    for _, old in ipairs(runWarnings) do dup = dup or old == w end
                    if not dup then runWarnings[#runWarnings + 1] = w end
                end
                local btn = button or "LeftButton"
                local function fireScript(ev, ...)
                    local sc = rawget(frame, "scripts")
                    local fn = type(sc) == "table" and sc[ev] or (type(frame.GetScript) == "function" and frame:GetScript(ev))
                    if type(fn) == "function" then
                        if opts.visual and ev == "OnClick" then opts.visual.callback(frame, fn) end
                        local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, frame, ...))
                        if not r[1] then error(("ctx.click %s threw %s"):format(ev, tostring(r[2])), 3) end
                    end
                    local hk = rawget(frame, "hooks")
                    if type(hk) == "table" and type(hk[ev]) == "table" then
                        for _, hfn in ipairs(hk[ev]) do
                            if opts.visual and ev == "OnClick" then opts.visual.callback(frame) end
                            local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, hfn, frame, ...))
                            if not r[1] then error(("ctx.click %s hook threw %s"):format(ev, tostring(r[2])), 3) end
                        end
                    end
                end
                -- WoW order: OnMouseDown -> OnMouseUp -> PreClick -> OnClick -> PostClick (only if button is registered for clicks).
                local mouse = cur.st.level9 and H.state9
                if mouse and mouse._passThrough(frame, btn) then return end
                if mouse then
                    local old = st.clickButton
                    local ok, err = pcall(function()
                        st.clickButton = btn
                        local n, why = asAddon(fire, "GLOBAL_MOUSE_DOWN", btn)
                        if not n then error(why, 0) end
                        if mouse._mouseRegistered(frame, btn, "down") then fireScript("OnMouseDown", btn) end
                        st.clickButton = old
                        n, why = asAddon(fire, "GLOBAL_MOUSE_UP", btn)
                        if not n then error(why, 0) end
                        if mouse._mouseRegistered(frame, btn, "up") then fireScript("OnMouseUp", btn) end
                        if world and btn == "LeftButton" then asAddon(st.requestCursorDeletion) end
                    end)
                    st.clickButton = old
                    if not ok then error(err, 2) end
                else
                    fireScript("OnMouseDown", btn)
                    fireScript("OnMouseUp", btn)
                end
                local regOk = not (H.state9 and H.state9._clickRegistered) or H.state9._clickRegistered(frame, btn)
                if regOk then
                    if cur.st.level9 then H.toggleChecked(frame); H.setClicking(frame, true) end
                    local ok, err = pcall(function()
                        fireScript("PreClick", btn, false)
                        fireScript("OnClick", btn, false)
                        fireScript("PostClick", btn, false)
                    end)
                    if cur.st.level9 then H.setClicking(frame) end
                    if not ok then error(err, 0) end
                    if rawget(frame, "protected") and type(frame.GetAttribute) == "function" then
                        local atype = frame:GetAttribute("type") or frame:GetAttribute("type1")
                        if atype == "macro" then
                            local mtext = frame:GetAttribute("macrotext") or frame:GetAttribute("macrotext1")
                            if type(mtext) == "string" then
                                for line in (mtext .. "\n"):gmatch("([^\r\n]+)") do
                                    local trimmed = line:match("^%s*(.-)%s*$")
                                    if trimmed:sub(1, 1) == "/" then
                                        ctx.slash(trimmed)
                                    end
                                end
                            end
                        end
                    end
                end
            end,
            hover = function(frame)
                cur.st.interactions = (cur.st.interactions or 0) + 1
                if type(frame) == "string" then frame = rawget(_G, frame) end
                if type(frame) ~= "table" then error("ctx.hover: expected a frame or global frame name", 2) end
                if type(frame.IsVisible) == "function" and not frame:IsVisible() then
                    error(("ctx.hover: frame %s is not visible"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                if type(frame.IsMouseEnabled) == "function" and frame:IsMouseEnabled() == false then
                    error(("ctx.hover: frame %s does not have mouse enabled"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                if cur.st.hovered and cur.st.hovered ~= frame then
                    leave(cur.st.hovered)
                end
                if cur.st.level9 then H.moveCursor(frame) end
                cur.st.hovered = frame
                local sc = rawget(frame, "scripts")
                local fn = type(sc) == "table" and sc.OnEnter or (type(frame.GetScript) == "function" and frame:GetScript("OnEnter"))
                if type(fn) == "function" then
                    local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, frame, true))
                    if not r[1] then error(("ctx.hover OnEnter threw %s"):format(tostring(r[2])), 2) end
                end
                local hk = rawget(frame, "hooks")
                if type(hk) == "table" and type(hk.OnEnter) == "table" then
                    for _, hfn in ipairs(hk.OnEnter) do
                        local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, hfn, frame, true))
                        if not r[1] then error(("ctx.hover OnEnter hook threw %s"):format(tostring(r[2])), 2) end
                    end
                end
            end,
            leave = function(frame)
                if type(frame) == "string" then frame = rawget(_G, frame) end
                local target = frame or cur.st.hovered
                if type(target) ~= "table" then return end
                local sc = rawget(target, "scripts")
                local fn = type(sc) == "table" and sc.OnLeave or (type(target.GetScript) == "function" and target:GetScript("OnLeave"))
                if type(fn) == "function" then
                    local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, target, true))
                    if not r[1] then error(("ctx.leave OnLeave threw %s"):format(tostring(r[2])), 2) end
                end
                local hk = rawget(target, "hooks")
                if type(hk) == "table" and type(hk.OnLeave) == "table" then
                    for _, hfn in ipairs(hk.OnLeave) do
                        local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, hfn, target, true))
                        if not r[1] then error(("ctx.leave OnLeave hook threw %s"):format(tostring(r[2])), 2) end
                    end
                end
                if cur.st.hovered == target then cur.st.hovered = nil end
                if cur.st.level9 then H.moveCursor() end
            end,
            type = function(editbox, text, pressEnter)
                cur.st.interactions = (cur.st.interactions or 0) + 1
                if type(editbox) == "string" then editbox = rawget(_G, editbox) end
                if type(editbox) ~= "table" then error("ctx.type: expected an EditBox or global name", 2) end
                if type(editbox.IsVisible) == "function" and not editbox:IsVisible() then
                    error(("ctx.type: editbox %s is not visible"):format(tostring(rawget(editbox, "name") or editbox)), 2)
                end
                text = tostring(text or "")
                if type(editbox.SetFocus) == "function" then editbox:SetFocus() end
                local function fireEdit(ev, ...)
                    local sc = rawget(editbox, "scripts")
                    local fn = type(sc) == "table" and sc[ev] or (type(editbox.GetScript) == "function" and editbox:GetScript(ev))
                    if type(fn) == "function" then
                        local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, editbox, ...))
                        if not r[1] then error(("ctx.type %s threw %s"):format(ev, tostring(r[2])), 3) end
                    end
                    local hk = rawget(editbox, "hooks")
                    if type(hk) == "table" and type(hk[ev]) == "table" then
                        for _, hfn in ipairs(hk[ev]) do
                            local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, hfn, editbox, ...))
                            if not r[1] then error(("ctx.type %s hook threw %s"):format(ev, tostring(r[2])), 3) end
                        end
                    end
                end
                -- Incremental UTF-8 character insertion: each character updates text, fires OnChar, then OnTextChanged(true).
                -- Level 9: a numeric box takes digits only and SetMaxLetters stops further letters, so neither fires a script.
                local typing = cur.st.level9 and H.state9 and H.state9.setTyping
                local numeric = typing and type(editbox.IsNumeric) == "function" and editbox:IsNumeric()
                local function read() return type(editbox.GetText) == "function" and editbox:GetText() or "" end
                for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                    if not numeric or ch:match("^%d$") then
                        local before = read()
                        if typing then typing(editbox, true) end
                        local ok, err = pcall(function()
                            if type(editbox.Insert) == "function" then editbox:Insert(ch)
                            elseif type(editbox.SetText) == "function" then editbox:SetText(before .. ch) end
                        end)
                        if typing then typing(editbox, false) end
                        if not ok then error(err, 2) end
                        if not typing or read() ~= before then
                            fireEdit("OnChar", ch)
                            fireEdit("OnTextChanged", true)
                        end
                    end
                end
                if pressEnter then
                    fireEdit("OnEnterPressed")
                end
            end,
            key = function(frame, keyName)
                cur.st.interactions = (cur.st.interactions or 0) + 1
                if type(frame) == "string" then frame = rawget(_G, frame) end
                if type(frame) ~= "table" then error("ctx.key: expected a frame or global name", 2) end
                if type(frame.IsVisible) == "function" and not frame:IsVisible() then
                    error(("ctx.key: frame %s is not visible"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                if type(frame.IsKeyboardEnabled) == "function" and frame:IsKeyboardEnabled() == false then
                    error(("ctx.key: frame %s does not have keyboard enabled"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                local sc = rawget(frame, "scripts")
                local hk = rawget(frame, "hooks")
                for _, ev in ipairs({ "OnKeyDown", "OnKeyUp" }) do
                    if ev == "OnKeyUp" and cur.st.level9 then H.state9.historyKey(frame, keyName, cur.st.mods.alt) end
                    local fn = type(sc) == "table" and sc[ev] or (type(frame.GetScript) == "function" and frame:GetScript(ev))
                    if type(fn) == "function" then
                        local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, frame, keyName))
                        if not r[1] then error(("ctx.key %s threw %s"):format(ev, tostring(r[2])), 2) end
                    end
                    if type(hk) == "table" and type(hk[ev]) == "table" then
                        for _, hfn in ipairs(hk[ev]) do
                            local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, hfn, frame, keyName))
                            if not r[1] then error(("ctx.key %s hook threw %s"):format(ev, tostring(r[2])), 2) end
                        end
                    end
                end
            end,
            drag = function(frame, dx, dy, button)
                cur.st.interactions = (cur.st.interactions or 0) + 1
                if type(frame) == "string" then frame = rawget(_G, frame) end
                if type(frame) ~= "table" then error("ctx.drag: expected a frame or global name", 2) end
                if type(frame.IsVisible) == "function" and not frame:IsVisible() then
                    error(("ctx.drag: frame %s is not visible"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                if type(frame.IsMouseEnabled) == "function" and frame:IsMouseEnabled() == false then
                    error(("ctx.drag: frame %s does not have mouse enabled"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                local btn = button or "LeftButton"
                if H.state9 and H.state9._dragRegistered and not H.state9._dragRegistered(frame, btn) then
                    return
                end
                local function fireDrag(frame, ev, ...)
                    local sc = rawget(frame, "scripts")
                    local fn = type(sc) == "table" and sc[ev] or (type(frame.GetScript) == "function" and frame:GetScript(ev))
                    if type(fn) == "function" then
                        local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, frame, ...))
                        if not r[1] then error(("ctx.drag %s threw %s"):format(ev, tostring(r[2])), 3) end
                    end
                    local hk = rawget(frame, "hooks")
                    if type(hk) == "table" and type(hk[ev]) == "table" then
                        for _, hfn in ipairs(hk[ev]) do
                            local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, hfn, frame, ...))
                            if not r[1] then error(("ctx.drag %s hook threw %s"):format(ev, tostring(r[2])), 3) end
                        end
                    end
                end
                -- ScrollUtil transfers the captured drag during OnDragStart so
                -- the delegate still gets OnDragStop after the source hides.
                local frames = cur.st.level9 and rawget(frame, "_frames8")
                if frames then
                    local capture = { owner = frame }
                    function capture:transfer(source, delegate)
                        if source ~= self.owner or not H.visible(source) then return false end
                        if type(delegate) ~= "table" or rawget(delegate, "_frames8") ~= frames or not H.visible(delegate) then
                            return false
                        end
                        self.owner = delegate
                        return true
                    end
                    function capture:abort(owner)
                        if self.owner ~= owner then return end
                        self.owner = nil
                        fireDrag(owner, "OnDragStop")
                    end
                    local previous = frames.dragCapture
                    frames.dragCapture = capture
                    local function simulateDrag()
                        local x, y, scale
                        if dx or dy then x, y, scale = H.state9.dragOrigin(frame) end
                        if x then H.moveCursor(nil, x, y) end
                        fireDrag(frame, "OnDragStart", btn)
                        if x and capture.owner and capture.owner ~= frame then
                            H.moveCursor(nil, x + (dx or 0) * scale, y + (dy or 0) * scale)
                            fireDrag(capture.owner,"OnUpdate",0)
                        end
                    end
                    local ok, err = pcall(simulateDrag)
                    frames.dragCapture = previous
                    if not ok then error(err, 0) end
                    frame = capture.owner
                    if not frame then return end
                else
                    fireDrag(frame, "OnDragStart", btn)
                end
                -- Only move if the addon actually called StartMoving() on a movable frame (never manufacture movement).
                local dragging = type(frame.IsDragging) == "function" and frame:IsDragging()
                local movable = type(frame.IsMovable) ~= "function" or frame:IsMovable()
                if dragging and movable and type(frame.GetPoint) == "function" and type(frame.SetPoint) == "function" and (dx or dy) then
                    local pt, rel, rpt, x, y = frame:GetPoint(1)
                    if pt then
                        if type(frame.ClearAllPoints) == "function" then frame:ClearAllPoints() end
                        frame:SetPoint(pt, rel or rawget(_G, "UIParent"), rpt or pt, (tonumber(x) or 0) + (dx or 0), (tonumber(y) or 0) + (dy or 0))
                    end
                end
                fireDrag(frame, "OnDragStop")
            end,
            scroll = function(frame, delta)
                cur.st.interactions = (cur.st.interactions or 0) + 1
                if type(frame) == "string" then frame = rawget(_G, frame) end
                if type(frame) ~= "table" then error("ctx.scroll: expected a frame or global name", 2) end
                if type(frame.IsVisible) == "function" and not frame:IsVisible() then
                    error(("ctx.scroll: frame %s is not visible"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                if type(frame.IsMouseWheelEnabled) == "function" and frame:IsMouseWheelEnabled() == false then
                    error(("ctx.scroll: frame %s does not have mouse wheel enabled"):format(tostring(rawget(frame, "name") or frame)), 2)
                end
                -- A player scrolls in a later frame than the code before it, so a new scroll child has its range by then.
                local frames = cur.st.level9 and cur.st.frames
                if frames then frames.tick9 = (frames.tick9 or 0) + 1 end
                local sc = rawget(frame, "scripts")
                local fn = type(sc) == "table" and sc.OnMouseWheel or (type(frame.GetScript) == "function" and frame:GetScript("OnMouseWheel"))
                if type(fn) == "function" then
                    local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, frame, delta or 1))
                    if not r[1] then error(("ctx.scroll OnMouseWheel threw %s"):format(tostring(r[2])), 2) end
                end
                local hk = rawget(frame, "hooks")
                if type(hk) == "table" and type(hk.OnMouseWheel) == "table" then
                    for _, hfn in ipairs(hk.OnMouseWheel) do
                        local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, hfn, frame, delta or 1))
                        if not r[1] then error(("ctx.scroll OnMouseWheel hook threw %s"):format(tostring(r[2])), 2) end
                    end
                end
            end,
            tooltipLines = function(tip)
                tip = tip or rawget(_G, "GameTooltip")
                if type(tip) ~= "table" then return {} end
                if type(tip.IsShown) == "function" and not tip:IsShown() then return {} end
                local out = {}
                local n = type(tip.NumLines) == "function" and (tonumber(tip:NumLines()) or 0) or 0
                local tname = type(tip.GetName) == "function" and tip:GetName() or rawget(tip, "name")
                for i = 1, n do
                    local lf = (tname and rawget(_G, tname .. "TextLeft" .. i)) or rawget(tip, "TextLeft" .. i)
                    local rf = (tname and rawget(_G, tname .. "TextRight" .. i)) or rawget(tip, "TextRight" .. i)
                    local lt = type(lf) == "table" and type(lf.GetText) == "function" and lf:GetText() or nil
                    local rt = type(rf) == "table" and type(rf.GetText) == "function" and rf:GetText() or nil
                    out[#out + 1] = { left = lt, right = rt }
                end
                return out
            end,
            assertClean = function(aopts)
                aopts = aopts or {}
                if cur.st.checkTaint then cur.st.checkTaint() end
                local handledList = cur.st.handled or {}
                if #handledList > 0 then
                    error(("ctx.assertClean: %d handled error(s), first: %s"):format(#handledList, tostring(handledList[1].message)), 2)
                end
                local violation = stateViolation(cur.st)
                if violation then error("ctx.assertClean: " .. violation, 2) end
                if not aopts.allowTaint then
                    if cur.st.tainted and next(cur.st.tainted) ~= nil then
                        local k = next(cur.st.tainted)
                        error(("ctx.assertClean: tainted global %s"):format(tostring(k)), 2)
                    end
                    for tbl, fields in pairs(cur.st.taintedTables or {}) do
                        local fk = next(fields)
                        if fk ~= nil then
                            error(("ctx.assertClean: tainted table field %s"):format(tostring(fk)), 2)
                        end
                    end
                end
                if aopts.strictStubs and cur.st.peekEmptyCalls then
                    for _, e in ipairs(cur.st.peekEmptyCalls()) do
                        if e.uiSourceError then
                            error(("ctx.assertClean: UI source failed for %s (%d times)"):format(e.name, e.count), 2)
                        elseif not e.defaulted then
                            error(("ctx.assertClean: unmodeled stub %s called (%d times)"):format(tostring(e.name), tonumber(e.count) or 1), 2)
                        end
                    end
                end
            end,
            advance = function(seconds)
                if seconds and seconds > 0 and cur.st.settleServer then
                    asAddon(cur.st.settleServer, true)
                end
                local ran, werr = asAddon(cur.st.advance, seconds)
                if werr then error(("a timer callback threw %s"):format(tostring(werr)), 2) end
                return ran
            end,
            -- Drains queued server-bound mutations (delayedServer = true) and flushes resulting timers/events (ct.API 7).
            settle = function()
                cur.st.interactions = (cur.st.interactions or 0) + 1
                local ran = 0
                if cur.st.settleServer then
                    ran = asAddon(cur.st.settleServer) or 0
                end
                local tRan, werr = asAddon(cur.st.advance, 0)
                if werr then error(("a timer callback threw %s"):format(tostring(werr)), 2) end
                return ran + (tRan or 0)
            end,
            -- The shared server (option server, ct.API 11): plan the next reply, act as another player, read what the server did.
            server = {
                plan = function(kind, plan)
                    if not l9 then error("ctx.server needs offline level 9", 2) end
                    local ok, err = pcall(cur.st.server.plan, kind, plan)
                    if not ok then error("ctx.server.plan: " .. tostring(err), 2) end
                end,
                act = function(who, kind, args)
                    if not l9 then error("ctx.server needs offline level 9", 2) end
                    local ok, result = pcall(cur.st.server.act, who, kind, args)
                    if not ok then error("ctx.server.act: " .. tostring(result), 2) end
                    return result
                end,
                happen = function(kind, args)
                    if not l9 then error("ctx.server needs offline level 9", 2) end
                    local ok, result = pcall(cur.st.server.happen, kind, args)
                    if not ok then error("ctx.server.happen: " .. tostring(result), 2) end
                end,
                orders = function(kind)
                    if not l9 then error("ctx.server needs offline level 9", 2) end
                    local ok, result = pcall(cur.st.server.orders, kind)
                    if not ok then error("ctx.server.orders: " .. tostring(result), 2) end
                    return result
                end,
                log = function()
                    if not l9 or not cur.st.server.on then error("ctx.server.log: set the server option of the test first, such as server = true", 2) end
                    if cur.st.auctionUsed then cur.st.auctionUsed() end
                    return copyValue(serverWorld.log)
                end,
            },
            -- #1176: these methods of the frame answer the addon with secret values from now on (ct.API 11). Without a name: all that can. false
            -- ends it. Returns whether the client has such answers: Era has none.
            secretAnswers = function(frame, ...)
                if spec.secretsByDefault and not spec.secrets then return false end -- Era at level 11, without the option (#1303)
                if not (l9 and spec.secrets) then error("ctx.secretAnswers: set secrets = true in the options of the test first", 2) end
                local ok, result = pcall(cur.st.secretAnswers, frame, ...)
                if not ok then error("ctx.secretAnswers: " .. tostring(result), 2) end
                return result
            end,
            mockCalls = function(api) return counts[api] or 0 end,
            -- #309: replace the answers of a mock while the test runs, with the shapes and allow list of a block's mocks (a rule, a list
            -- of rules, { recording = ... }). It applies from the next call and keeps the call count; a mock already in place keeps its
            -- function, so a file-scope capture of it sees the new answers. The new answers stay for the rest of the test or group,
            -- across a reload. A name not mocked before is mocked from now on: a capture made earlier keeps the old function.
            mock = function(api, rules)
                if type(api) ~= "string" or api == "" then error("ctx.mock: the first value is the function's name, such as \"GetMoney\"", 2) end
                if not Runner.mockable(api, surface, H) then error(("ctx.mock: mock %s is not on the allow list"):format(api), 2) end
                if surface and not clientHas(api) then error(("ctx.mock: mock %s: the %s client has no such function"):format(api, surface.client), 2) end
                if type(rules) ~= "table" then error(("ctx.mock: the answers of %s are a table such as { returns = { 1 } }"):format(api), 2) end
                local function copyRule(r)
                    if type(r) ~= "table" then error(("ctx.mock: each rule of %s is a table such as { args = { 1 }, returns = { 2 } }"):format(api), 3) end
                    for k, v in pairs(r) do
                        if k ~= "args" and k ~= "returns" and k ~= "recording" then error(("ctx.mock: a rule of %s has an unknown key %s (args, returns or recording)"):format(api, tostring(k)), 3) end
                        if k ~= "recording" and type(v) ~= "table" then error(("ctx.mock: %s of %s is a list"):format(k, api), 3) end
                    end
                    return { args = r.args and copyValue(r.args), returns = r.returns and copyValue(r.returns), recording = r.recording }
                end
                local copy
                if rules.args or rules.returns or rules.recording then copy = copyRule(rules)
                else
                    copy = {}
                    for k in pairs(rules) do
                        if type(k) == "string" then error(("ctx.mock: a rule of %s has an unknown key %s (args, returns or recording)"):format(api, k), 2) end
                        if type(k) ~= "number" or k < 1 or k > #rules or k % 1 ~= 0 then error(("ctx.mock: the answers of %s are a rule or a list of rules"):format(api), 2) end
                    end
                    for i = 1, #rules do copy[i] = copyRule(rules[i]) end
                end
                local ferr = fillOne(api, copy)
                if ferr then error("ctx.mock: " .. ferr, 2) end
                mocks[api] = copy -- a reload installs the new answers
                local box = cur.boxes and cur.boxes[api]
                if box then box.rules = ruleList(copy); return end
                applyMock(api, copy, counts, cur.saved, cur.boxes, cur.st.onMock)
                if real then cur.st.gateItems(api) end -- the uncached item gate goes over the new mock
            end,
            -- Level 7 (#302): the chat. said() is the lines added to the chat so far (print, DEFAULT_CHAT_FRAME:AddMessage, chat events
            -- the filters let through), a copy, with colour codes kept. sent() is the SendChatMessage calls, each { message, chatType,
            -- language, target }. slash("/cmd args") runs the slash command as the chat edit box does (ChatFrameEditBox.lua ParseText,
            -- era 206-281 / forever 218-293): the command is the text up to the first space, matched in upper case against each
            -- SLASH_<NAME><n> of SlashCmdList (ChatFrameUtil.ImportListToHash, era 717-736 / forever 809-828), and the handler gets
            -- the rest without leading and trailing spaces, and ChatFrame1EditBox. It raises when no addon owns the command. Chat types
            -- (/s), emotes and Blizzard's secure commands are not modeled.
            uiSourceInstalled = function(path)
                if not l9 then error("ctx.uiSourceInstalled needs offline level 9", 2) end
                if type(path) ~= "string" or path == "" then error("ctx.uiSourceInstalled needs a helper name", 2) end
                return cur.st.installedFrom[path] == "blizzard-ui"
            end,
            namedTextColors = function(font)
                if not l9 then error("ctx.namedTextColors needs offline level 9", 2) end
                return H.state9.namedTextColors(cur.st.frames, font)
            end,
            itemTextColors = function(font)
                if not l9 then error("ctx.itemTextColors needs offline level 9", 2) end
                return H.state9.itemTextColors(cur.st.frames, font)
            end,
            said = function()
                if not real then error("ctx.said needs offline level 7", 2) end
                local c = {}
                for i, l in ipairs(cur.st.said) do c[i] = l end
                return c
            end,
            -- Level 8 (#370): the addon messages the addon sent (C_ChatInfo.SendAddonMessage and its kin), in order. None arrives.
            -- Level 9: fills the character the fake client answers from (tests/fake_character.lua): equipment, bags, auras, quests, spellbook,
            -- talents, actionbars, group, target, focus, mouseover, pet, money, reputation, skills, professions, tradeskill, mail, guild,
            -- currencies, cooldowns, cursor, instance, stats, rest, known, active, merchant. Each area the table names replaces that
            -- area (false clears it; reset = true clears everything first) and fires its events at the addon's frames, for the events the
            -- client has. No value returns the state. It stays across ctx.reload.
            character = function(c)
                if not l9 then error("ctx.character needs offline level 9", 2) end
                if c == nil then return cur.st.character.get() end
                if type(c) ~= "table" then error("ctx.character: the state is a table such as { money = 5000, target = { name = \"Defias\" } }", 2) end
                local ok, evs = pcall(cur.st.character.set, c)
                if not ok then error(tostring(evs), 2) end
                stateHistory[#stateHistory + 1] = { "character", c }
                for _, x in ipairs(evs) do
                    if not events or events[x[1]] then
                        local n, ferr = asAddon(fire, x[1], unpack(x, 2, x.n))
                        if not n then error(("%s handler threw %s"):format(x[1], tostring(ferr)), 2) end
                    end
                end
                if cur.st.resolveDrivers then asAddon(cur.st.resolveDrivers) end
            end,
            -- Level 9: fills the state of the other C_* functions (tests/fake_capi.lua, tests/fake_capi_state.lua). Each area the table
            -- names replaces that area (false clears it) and fires its events at the addon's frames, as ctx.character does. No value returns
            -- the live state. It stays across ctx.reload.
            state = function(c)
                if not l9 then error("ctx.state needs offline level 9", 2) end
                if c == nil then
                    if cur.st.auctionUsed then cur.st.auctionUsed() end -- the test can read the answer of a query here (#1202)
                    return cur.st.capi.get()
                end
                if type(c) ~= "table" then error("ctx.state: the state is a table such as { warMode = true, mounts = { ... } }", 2) end
                local ok, evs = pcall(cur.st.capi.set, c)
                if not ok then error(tostring(evs), 2) end
                -- Replay accepted history, never re-route a packet against a later roster or prefix list.
                local record = { "capi", c }
                if c.incomingChat or c.incomingAddon then
                    record[2] = {}
                    for k, v in pairs(c) do
                        if k ~= "incomingChat" and k ~= "incomingAddon" then record[2][k] = v end
                    end
                    local lines = cur.st.capi.get().chat.lines
                    if c.incomingChat and lines then record.line = copyValue(lines[c.incomingChat.lineID]) end
                end
                if record.line or next(record[2]) then stateHistory[#stateHistory + 1] = record end
                for _, x in ipairs(evs) do
                    if not events or events[x[1]] then
                        local n, ferr = asAddon(fire, x[1], unpack(x, 2, x.n))
                        if not n then error(("%s handler threw %s"):format(x[1], tostring(ferr)), 2) end
                    end
                end
                if cur.st.resolveDrivers then asAddon(cur.st.resolveDrivers) end
            end,
            addonSent = function()
                if not l8 then error("ctx.addonSent needs offline level 8", 2) end
                local c = {}
                for i, m in ipairs(cur.st.addonSent or {}) do c[i] = { prefix = m.prefix, message = m.message, chatType = m.chatType, target = m.target } end
                return c
            end,
            sent = function()
                if not real then error("ctx.sent needs offline level 7", 2) end
                local c = {}
                for i, m in ipairs(cur.st.sent or {}) do c[i] = { message = m.message, chatType = m.chatType, language = m.language, target = m.target } end
                return c
            end,
            slash = function(line)
                cur.st.interactions = (cur.st.interactions or 0) + 1
                if not real then error("ctx.slash needs offline level 7", 2) end
                if type(line) ~= "string" then error("ctx.slash: the line is text such as \"/cmd args\"", 2) end
                local command = line:match("^(/[^%s]+)")
                if not command then error(("ctx.slash: %q does not start with a slash command"):format(line), 2) end
                local msg = line:sub(#command + 2):match("^%s*(.-)%s*$")
                local want, handler = command:upper(), nil
                local list = rawget(_G, "SlashCmdList")
                if type(list) == "table" then
                    -- Scan SLASH_<KEY><n> globals first and resolve via list[key] so metatable __index proxies work (#476).
                    for gkey, tag in pairs(_G) do
                        if type(gkey) == "string" and type(tag) == "string" and tag:upper() == want then
                            local key = gkey:match("^SLASH_(.+)%d+$")
                            if key then
                                local ok, fn = pcall(function() return list[key] end)
                                if ok and type(fn) == "function" then handler = fn; break end
                            end
                        end
                    end
                end
                if type(handler) ~= "function" then error(("ctx.slash: no addon owns %s (no SLASH_<NAME><n> global names it with a SlashCmdList entry)"):format(command), 2) end
                local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, handler, msg, rawget(_G, "ChatFrame1EditBox")))
                if not r[1] then error(("slash command %s threw %s"):format(command, tostring(r[2])), 2) end
                if opts.observer and openRun then opts.observer.command(line) end
            end,
            -- Level 7 (#306): presses (true) or lets go (false) shift, ctrl or alt. IsShiftKeyDown and the others answer it,
            -- MODIFIER_STATE_CHANGED fires with ("LSHIFT", "LCTRL" or "LALT", 1 or 0), two values, and the state drivers resolve right
            -- after it, in the same call (measured, CTProbe v11, Era 1.15.9 and Forever 1.60.1, for Shift: IsShiftKeyDown already
            -- answers in the handler, and [mod:shift] and [mod:lshift] change in the same frame). Nothing fires when the key is already so.
            modifier = function(key, down)
                if not real then error("ctx.modifier needs offline level 7", 2) end
                local names = { shift = "LSHIFT", ctrl = "LCTRL", alt = "LALT" }
                if not names[key] then error('ctx.modifier: the key is "shift", "ctrl" or "alt", got ' .. tostring(key), 2) end
                down = down and true or false
                if cur.st.mods[key] == down then return end
                cur.st.setModifier(key, down)
                local n, ferr = asAddon(fire, "MODIFIER_STATE_CHANGED", names[key], down and 1 or 0)
                asAddon(cur.st.resolveDrivers)
                if not n then error(("MODIFIER_STATE_CHANGED handler threw %s"):format(tostring(ferr)), 2) end
            end,
            eq = function(got, want, what)
                beginCheck(what)
                if got ~= want then
                    local detail = ("%s: expected %s, got %s"):format(what or "value", tostring(want), tostring(got))
                    failCheck(what, detail)
                end
                checked(what)
            end,
            same = function(got, want, what)
                beginCheck(what)
                local p, x, y = differ(got, want, what or "value", {}, what)
                if p then failCheck(what, ("%s: expected %s, got %s"):format(p, tostring(y), tostring(x))) end
                checked(what)
            end,
            ok = function(v, what)
                beginCheck(what)
                if not v then failCheck(what, ("%s: expected a true value, got %s"):format(what or "value", tostring(v))) end
                checked(what)
            end,
            -- fn must raise, with the plain text in its error when text is given. Returns the error.
            raises = function(fn, text, what)
                beginCheck(what)
                if opts.checks and type(fn) ~= "function" then
                    -- An invalid call fails before the callback can run. __metatable can mask __call.
                    local mt = realMetatable(fn)
                    if not mt or type(rawget(mt, "__call")) ~= "function" then rejectCheck(what) end
                end
                local rok, rerr = pcall(fn)
                if rok then failCheck(what, ("%s: expected an error, the call returned"):format(what or "raises")) end
                local detail = text ~= nil and tostring(rerr)
                local expected = detail and tostring(text)
                if detail and not detail:find(expected, 1, true) then
                    failCheck(what, ("%s: expected an error containing %q, got %q"):format(what or "raises", expected, detail))
                end
                if opts.checks and detail and not errorMessage(detail):find(expected, 1, true) then
                    rejectCheck(what)
                else
                    checked(what)
                end
                return rerr
            end,
            -- Calls the entry the addon registered under its name, as addon code, and returns its values; nil when there is none.
            entry = function(ename, ...)
                cur.st.interactions = (cur.st.interactions or 0) + 1
                local fn = cur.entries[name] and cur.entries[name][ename]
                if not fn then return nil end
                local ic = rawget(_G, "InCombatLockdown")
                if ic and ic() then error(("entry %s is refused in combat, as a plan's call is"):format(tostring(ename)), 2) end
                local r = pack(asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, fn, ...)) -- the script-time budget, as for a handler
                if not r[1] then error(("entry %s threw %s"):format(tostring(ename), tostring(r[2])), 2) end
                if opts.observer and openRun then opts.observer.entry(name, ename, pack(...), r) end
                return unpack(r, 2, r.n)
            end,
            -- The fact lines Report recorded in this load (with ct test, only while a run is open, as in game).
            reports = function()
                local c = {}
                for i, l in ipairs(cur.facts or {}) do c[i] = l end
                return c
            end,
            -- Opens ("start") or ends ("end") a run of a plan for the addon, as CheckThat does in game: OnRun gets the event, ActiveRun
            -- answers, Report records. A start while a run is open ends that one first ("replaced").
            run = function(event, info)
                if not opts.checkThat then error("ctx.run needs CheckThat's own API, which ct test gives; an offline block has the older fake", 2) end
                if opts.checkThat == "installed" then error('ctx.run is for the stand-in; with checkThat = "installed", start a run in CheckThat itself', 2) end
                if event ~= "start" and event ~= "end" then error('ctx.run: the event is "start" or "end", got ' .. tostring(event), 2) end
                if info ~= nil and type(info) ~= "table" then error("ctx.run: info is a table", 2) end
                info = info or {}
                local before, reason = openRun, "replaced"
                if event == "start" then
                    openRun = { addon = info.addon or name, planTitle = info.plan or "Test plan", planDigest = info.digest or "00000000",
                        runId = info.runId or "ct-test-1" }
                    if opts.observer then opts.observer.start(cur.facts, openRun) end
                else
                    if not openRun then error("ctx.run: no run is open", 2) end
                    reason = info.reason or "ended"
                    if reason ~= "ended" and reason ~= "replaced" and reason ~= "deleted" then
                        error("ctx.run: the reason is ended, replaced or deleted, got " .. tostring(reason), 2)
                    end
                    openRun = nil
                end
                local errs = #cur.runErrs
                if cur.api then
                    local cok, cerr = asAddon(H.budgeted, strict and H.DEFAULT_BUDGET or nil, cur.runEvents.Changed, before, openRun, reason)
                    if not cok then error("the addon's OnRun function raised " .. tostring(cerr), 2) end
                end
                if #cur.runErrs > errs then error("the addon's OnRun function raised " .. table.concat(cur.runErrs, "; ", errs + 1), 2) end
            end,
            -- The game's reload, as a reload step does it (hooks run at level 5 and up): ctx.ns then names the new load's namespace.
            reload = function(how) return again("reload", how) end,
            quit = function(how)
                if not l9 then error("ctx.quit needs offline level 9", 2) end
                return again("quit", how)
            end,
            crash = function()
                if not l9 then error("ctx.crash needs offline level 9", 2) end
                return again("crash")
            end,
            savedText = savedFileText,
        }
        -- Switching hover targets fires OnLeave without a second input.
        leave = ctx.leave
        ctx.leave = function(frame)
            cur.st.interactions = (cur.st.interactions or 0) + 1
            return leave(frame)
        end
        if opts.visual then
            ctx.capture = function(label, bindings)
                assert(type(label) == "string" and label ~= "", "ctx.capture needs a label")
                settle()
                return opts.visual.take(cur.st, "checkpoint", label, ctx, bindings)
            end
        end
        return ctx
    end
    local function runHook(name, args, counts, mocks)
        lend()
        if opts.testCallbacks then opts.testCallbacks.observe = cur.st.observeTestCall end
        local r = pack(cur.st.pathCall(pcall, hooks[name], ctxFor(counts, mocks), unpack(args, 1, #args)))
        if opts.visual then
            if r[1] then
                local ok, err = pcall(function() settle(); return opts.visual.finish() end)
                if not ok then r = pack(false, err) end
            end
            opts.visual.take(cur.st, r[1] and "end" or "failure")
        end
        if opts.testCallbacks then opts.testCallbacks.observe = nil end
        giveBack()
        return r
    end

    local chunks, loadErr, warnings
    -- Level 8 (#368): each dependency found as a sibling folder, its own dependencies first; CheckThat (the run decides) and
    -- Blizzard's addons are left out. A required one that is missing fails the load; an optional one is skipped.
    local function loadDeps(tocOpts, startToc, seen)
        local list = {}
        seen = seen or { [name:lower()] = true }
        local function visit(toc)
            for _, d in ipairs(dependencies(toc)) do
                local lower = d.name:lower()
                if (d.required or opts.optionalDeps ~= false) and not seen[lower] and (lower ~= "checkthat" or opts.checkThat == "installed") and not lower:match("^blizzard_") then
                    local dfolder = tocOpts.root .. "/" .. d.name
                    local dtoc = H.pickToc(dfolder, d.name, surface.client)
                    if not dtoc and d.required then
                        return ("the TOC needs the addon %s, which is not in %s: put its folder next to the addon's"):format(d.name, tocOpts.root)
                    end
                    if dtoc then seen[lower] = true end -- a missing optional one stays unseen: a later TOC may require it
                    if dtoc then
                        H.addonRoots[(dfolder:gsub("^%./", ""))] = dfolder:match("[^/\\]+$") -- its files' debugstack paths too (#389)
                        local derr = visit(dtoc)
                        if derr then return derr end
                        local dchunks, cerr = compileToc(Lua51, H, dtoc, { client = surface.client, root = tocOpts.root, warnings = tocOpts.warnings, xml = true, xmlCaseless = l9, l9 = l9, cache = tocOpts.cache, secrets = tocOpts.secrets })
                        -- a dependency that does not compile is not loaded: the addon loads without it, as in the game, with a warning
                        if not dchunks then
                            tocOpts.warnings[#tocOpts.warnings + 1] = ("the dependency %s does not load, so the addon loads without it: %s"):format(d.name, tostring(cerr))
                            if d.required then return ("the TOC needs the addon %s, which does not load: %s"):format(d.name, tostring(cerr)) end
                        end
                        if dchunks then
                        local dmeta = H.tocMeta(dtoc) or { savedVariables = {} }
                        list[#list + 1] = { name = d.name, chunks = dchunks, toc = dtoc, saved = dmeta.savedVariables, perCharacter = dmeta.perCharacter }
                        end
                    end
                end
            end
        end
        local err = visit(startToc or tocPath)
        if err then return nil, err end
        return list
    end

    -- Level 9 (#400): C_AddOns.LoadAddOn of a folder beside the addon whose TOC says "## LoadOnDemand: 1" compiles and runs it as
    -- a dependency is (its own dependencies first, saved variables empty), then fires its ADDON_LOADED. Answers loaded, reason
    -- (wiki: API C_AddOns.LoadAddOn: "MISSING", "NOT_DEMAND_LOADED", "CORRUPT", "DEP_MISSING"). Called only for a name the
    -- run's addon list does not hold, so a second call, or a call from the addon being loaded, never gets here.
    lodLoad = function(n, inspect)
        if type(n) ~= "string" or n == "" or n:find("[/\\]") or n:find("%z") or n:sub(1, 1) == "." or not surface or not curList then return false, "MISSING" end
        local stock = STOCK_ADDONS[surface.client][n:lower()]
        if stock then n = stock.name end
        -- Bootstrap code has already run. Use the regular TOC compiler for
        -- pinned panels, but publish a load only after their root exists.
        local panel = stock and cur.st.stockPanels and cur.st.stockPanels[n]
        local stockToc = panel and panel.toc or n == "Blizzard_MacroUI" and cur.st.stockMacroUIToc
        local function warn(w)
            for _, x in ipairs(runWarnings) do if x == w then return end end
            runWarnings[#runWarnings + 1] = w
        end
        local function publishStock()
            curList[#curList + 1] = { name = n, fields = { loadondemand = "1" }, state = function() return true, true end }
            lodSeen[n:lower()] = true
            if n == "Blizzard_TalentUI" and cur.st.loadTalentUI then cur.st.loadTalentUI() end
            if n == "Blizzard_PlayerChoice" and cur.st.loadPlayerChoiceUI then cur.st.loadPlayerChoiceUI() end
            if lifecycle then
                local sent, err = asAddon(fire, "ADDON_LOADED", n, false)
                if not sent then warn(("ADDON_LOADED handler threw %s"):format(tostring(err))) end
            end
            return true
        end
        if stock and (not stockToc or panel) then
            if inspect then return stock end
            if stock.reason then return false, stock.reason end
            if not panel then return publishStock() end
            -- Failed or reentrant loads may have left objects behind. A
            -- successful repeat is handled by the installed addon list.
            if panel.started or rawget(_G, panel.host) then return false, "CORRUPT" end
            panel.started = true
        end
        local root = panel and panel.root or stockToc and stockToc:match("^(.*)/Blizzard_MacroUI/[^/]+$")
            or folder:match("^(.*)[/\\][^/\\]+$") or ".."
        local ldeps
        -- Reads the folder as the runner: addon code runs with io hidden, so it is back for this (a hook's call already has it).
        local function prepare()
            local dfolder = root .. "/" .. n
            local dtoc = stockToc or H.pickToc(dfolder, n, surface.client)
            if not dtoc then return "MISSING" end
            if inspect then return { name = n, fields = H.tocFields(dtoc) or {}, deps = dependencies(dtoc) } end
            local fields = H.tocFields(dtoc)
            if panel and not fields then return "CORRUPT", "missing " .. dtoc end
            if tostring((fields or {}).loadondemand) ~= "1" then return "NOT_DEMAND_LOADED" end
            if opts.visual and not stockToc then opts.visual.dependency(n) end
            local seen = { [name:lower()] = true, [n:lower()] = true }
            for _, a in ipairs(curList) do seen[a.name:lower()] = true end
            local tocOpts = { client = surface.client, root = root, warnings = runWarnings, xml = true, xmlCaseless = l9, l9 = l9, secrets = l9 and spec.secrets }
            local derr, cerr, chunks
            if panel then
                -- The pinned startup pass already installed the stock dependencies.
                tocOpts.skipBootstrap, tocOpts.scan, tocOpts.warnings = true, panel.scan, {}
                chunks, cerr = compileToc(Lua51, H, dtoc, tocOpts)
                if not chunks then return "CORRUPT", cerr end
                if #tocOpts.warnings > 0 then return "CORRUPT", table.concat(tocOpts.warnings, "; ") end
                panel.chunks = chunks
                return
            end
            ldeps, derr = loadDeps(tocOpts, dtoc, seen)
            if not ldeps then return "DEP_MISSING", derr end
            tocOpts.skipBootstrap = stockToc ~= nil
            chunks, cerr = compileToc(Lua51, H, dtoc, tocOpts)
            if not chunks then return "CORRUPT", cerr end
            H.addonRoots[(dfolder:gsub("^%./", ""))] = dfolder:match("[^/\\]+$")
            local meta = H.tocMeta(dtoc) or { savedVariables = {} }
            ldeps[#ldeps + 1] = { name = n, chunks = chunks, toc = dtoc, saved = meta.savedVariables, perCharacter = meta.perCharacter }
            for _, d in ipairs(ldeps) do d.fields = H.tocFields(d.toc) or {} end
        end
        -- The host's globals are visible only while prepare reads the folder. Addon code that calls this keeps the values it gave the
        -- hidden names (ffi, say): they go back after the host's come off. A hook (lent) already has the host's values.
        local hid = not lent and cur.unhide ~= nil -- while the client is made, nothing is hidden yet
        local mine
        if hid then
            mine = {}
            for _, n in ipairs(hidden) do mine[n] = rawget(_G, n) end
            cur.unhide()
        end
        H.budgetPaused = true
        local pok, reason, why = pcall(prepare)
        H.budgetPaused = false
        if hid then
            cur.unhide = hideGlobals(hidden)
            for _, n in ipairs(hidden) do rawset(_G, n, mine[n]) end
        end
        if inspect then return pok and type(reason) == "table" and reason or nil end
        if not pok then warn(("the load-on-demand addon %s does not load: %s"):format(n, tostring(reason))); return false, "CORRUPT" end
        if reason then
            if why then warn(("the load-on-demand addon %s does not load: %s"):format(n, tostring(why))) end
            return false, reason
        end
        if panel then
            local templateErrors = #(cur.st.frames.templateErrors or {})
            local ok, err = asAddon(runChunks, panel.chunks, n, {}, cur.st)
            panel.chunks = nil
            local errors = cur.st.frames.templateErrors or {}
            if ok and #errors > templateErrors then ok, err = false, errors[templateErrors + 1] end
            if ok and not rawget(_G, panel.host) then ok, err = false, "missing " .. panel.host end
            if ok then ok, err = pcall(panel.finish) end
            if not ok then
                warn(n .. " load failed: " .. tostring(err))
                return false, "CORRUPT"
            end
            return publishStock()
        end
        for _, d in ipairs(ldeps) do
            d.done = false
            curList[#curList + 1] = { name = d.name, fields = d.fields, deps = depCache[d.toc], loader = d, state = function() return true, d.done == true end }
        end
        lodSeen[n:lower()] = true
        for _, d in ipairs(ldeps) do
            for _, key in ipairs(d.perCharacter or {}) do perChar[key] = true end
            for _, key in ipairs(d.saved) do
                declared[key] = true
                rawset(_G, key, nil)
            end
            -- Through asAddon: from a hook (lent) the chunks and the ADDON_LOADED handlers still run without the host's globals.
            d.namespace = {}
            local rok, rerr = asAddon(runChunks, d.chunks, d.name, d.namespace, cur.st)
            restoreSaved(d.saved)
            d.loadError = not rok
            if not rok then warn(("the load-on-demand addon %s raised %s"):format(d.name, tostring(rerr))) end
            d.done = true
            if lifecycle then
                local fn, ferr = asAddon(fire, "ADDON_LOADED", d.name, false)
                if not fn then warn(("ADDON_LOADED handler threw %s"):format(tostring(ferr))) end
            end
        end
        return true
    end
    reloadNow = function(mocks, counts, character, how)
        how = how or "reload"
        freshLogin = how ~= "reload"
        -- ADDONS_UNLOADING says whether the client closes (Blizzard's API documentation). A crash sends nothing.
        for _, ev in ipairs(how == "crash" and {} or { { "PLAYER_LEAVING_WORLD" }, { "ADDONS_UNLOADING", how == "quit" }, { "PLAYER_LOGOUT" } }) do -- measured order
            local n, ferr = fire(unpack(ev, 1, #ev))
            if not n then return false, ("%s handler threw %s"):format(ev[1], ferr) end
        end
        clockStart, sessionStart = cur.st.now, not freshLogin and cur.st.sessionStart or nil
        if how == "crash" then -- the files stay as the last save left them; the server keeps the character
            local liveChar, itemGUIDs
            if cur.st.character then liveChar, itemGUIDs = cur.st.character.forReload() end
            return load(chunks, mocks, counts, committed, true, liveChar, itemGUIDs)
        end
        savedText = {}
        local saved = {}
        for n in pairs(declared) do saved[n] = savedCopy(rawget(_G, n), nil, l9) end
        -- A demand-loaded addon can stay closed for an entire session.
        for n, v in pairs(cur.deferred or {}) do saved[n] = v end
        local liveChar, itemGUIDs
        if cur.st.character and (not character or spec.server) then liveChar, itemGUIDs = cur.st.character.forReload() end
        if character and spec.server then -- the server keeps each character: what it bought is there when it comes back
            serverWorld.chars = serverWorld.chars or {}
            serverWorld.chars[charKey(curChar)] = { liveChar, itemGUIDs }
            local back = serverWorld.chars[charKey(character)] or {}
            liveChar, itemGUIDs = back[1], back[2]
        end
        if character then -- level 7: the per-character variables go to this character's store, the next character's come back
            local mine = {}
            for n in pairs(perChar) do mine[n] = saved[n]; saved[n] = nil end
            if l9 and cur.st.capi then
                local mode = cur.st.capi.get().editMode
                editLayouts[charKey(curChar)] = { layouts = savedCopy(mode.layouts), active = mode.active }
            end
            charStore[charKey(curChar)] = mine
            curChar = character
            for n, v in pairs(charStore[charKey(curChar)] or {}) do saved[n] = savedCopy(v) end
        end
        committed = saved
        return load(chunks, mocks, counts, saved, true, liveChar, itemGUIDs, character ~= nil)
    end
    if badLevel then
        loadErr = ("offline level %s is not supported (this runner knows 1 to %d)"):format(tostring(spec.level), Runner.LEVEL)
    elseif l10 and not uiSource then
        loadErr = Runner.needsSource(surface and surface.client or "era", level)
    elseif spec.groups and spec.steps then
        loadErr = "a block holds steps or groups, not both"
    elseif spec.groups and (type(spec.groups) ~= "table" or #spec.groups == 0) then
        loadErr = "groups is empty"
    elseif needs3 and level < 3 then
        loadErr = ("%s needs offline level 3"):format(needs3)
    elseif needs4 and level < 4 then
        loadErr = ("%s needs offline level 4"):format(needs4)
    elseif needs5 and level < 5 then
        loadErr = ("%s needs offline level 5"):format(needs5)
    elseif needs7 and level < 7 then
        loadErr = ("%s needs offline level 7"):format(needs7)
    elseif needs9 and level < 9 then
        loadErr = ("%s needs offline level 9"):format(needs9)
    elseif charErr then
        loadErr = charErr
    elseif eventsErr then
        loadErr = eventsErr
    elseif surfaceErr then
        loadErr = surfaceErr
    elseif undeclared and not l8 then
        loadErr = ("savedVariables names %s, which the TOC does not declare"):format(undeclared)
    elseif serverErr then
        loadErr = serverErr
    elseif recErr then
        loadErr = recErr
    elseif unlisted then
        loadErr = ("mock %s is not on the allow list"):format(unlisted)
    elseif absent then
        loadErr = ("mock %s: the %s client has no such function"):format(absent, surface.client)
    else
        loadErr = loadHooks()
        -- Level 8 (#368): the TOC's directives and variables for the client, sibling folders, a missing file skipped with a warning.
        local tocOpts = l8 and surface and { client = surface.client, root = folder:match("^(.*)[/\\][^/\\]+$") or "..", warnings = {}, xml = true, xmlCaseless = l9, l9 = l9, cache = opts.cacheToc, secrets = l9 and spec.secrets } or nil
        if not loadErr then chunks, loadErr, warnings = compileToc(Lua51, H, tocPath, tocOpts) end
        if chunks and tocOpts then deps, loadErr = loadDeps(tocOpts); deps = deps or {} end
        if not loadErr and opts.checkThat == "installed" then
            local there = false
            for _, d in ipairs(deps) do there = there or d.name:lower() == "checkthat" end
            if not there then
                loadErr = 'checkThat = "installed" needs CheckThat on the Dependencies or OptionalDeps line of the TOC, and its folder next to the addon\'s'
                    .. ' (level 8 or higher, without optionalDeps = false or --no-optional-deps)'
            end
        end
        -- Level 8 (#377): a dependency's TOC-declared SavedVariables may also be seeded in savedVariables.
        if not loadErr and l8 then
            for _, d in ipairs(deps) do
                for _, n in ipairs(d.saved or {}) do declared[n] = true end
                if l9 then for _, key in ipairs(d.perCharacter or {}) do perChar[key] = true end end
            end
            undeclared = nil
            checkDeclared(spec.savedVariables)
            for _, g in ipairs(groups) do checkDeclared(g.savedVariables) end
            if undeclared then loadErr = ("savedVariables names %s, which the TOC does not declare"):format(undeclared) end
        end
        if loadErr then chunks = nil end
    end
    if not chunks then -- no load: the fake client is still built once, as before, for the caller's prepare
        cur = { st = client() }
        plainCreate = _G.CreateFrame
        if opts.prepare then opts.prepare(H, cur.st) end
        oldCT = _G.CheckThat
    end

    local mockCalls = {}
    if loadErr and #groups == 0 then groups = { {} } end -- one load result says why
    for gi, g in ipairs(groups) do
        local function add(i, kind, ok, detail)
            if cur.st and cur.st.checkTaint then cur.st.checkTaint() end -- level 6: a replaced game global latches at the end of a step
            results[#results + 1] = { step = i, group = grouped and gi or nil, kind = kind, ok = ok and true or false,
                detail = detail, mocked = next(cur.mocks or {}) ~= nil }
        end
        local mocks = {}
        for api, r in pairs(spec.mocks or {}) do mocks[api] = r end
        for api, r in pairs(g.mocks or {}) do mocks[api] = r end
        local counts = {}
        mockCalls[gi] = counts
        clockStart, sessionStart = nil, nil
        resetStateHistory()
        local sv = g.savedVariables or spec.savedVariables
        freshLogin, savedText = false, {}
        for _, kind in ipairs({ "account", "character" }) do -- ct test's savedVariablesFile
            local from = spec.savedFiles and spec.savedFiles[kind]
            if from then
                sv, savedText[kind] = sv or {}, from.text
                if from.damaged then
                    runWarnings[#runWarnings + 1] = ("the %s saved variables file is damaged (%s). The game loads nothing from it, so the addon starts without saved data"):format(kind, from.damaged)
                end
                for n, v in pairs(from.vars) do
                    if declared[n] and (kind == "character") == (perChar[n] == true) then sv[n] = v
                    else runWarnings[#runWarnings + 1] = ("the %s saved variables file holds %s, which the TOC does not declare there, so it was left out"):format(kind, n) end
                end
            end
        end
        if real then -- level 7: each group starts with the block's character and stores, and its uncached item ids
            local c = spec.character or {}
            curChar = { name = c.name or "Tester", realm = c.realm or "Realm" }
            charStore, editLayouts = {}, {}
            for key, vars in pairs(type(spec.perCharacter) == "table" and spec.perCharacter or {}) do charStore[key] = vars end
            local mine = charStore[charKey(curChar)]
            if mine then -- the first character's own store goes over savedVariables
                local merged = {}
                for n, v in pairs(sv or {}) do merged[n] = v end
                for n, v in pairs(mine) do merged[n] = v end
                sv = merged
            end
            groupItems = {}
            for _, id in ipairs(type(spec.uncachedItems) == "table" and spec.uncachedItems or {}) do groupItems[id] = true end
        end
        committed = sv
        local ok, err = false, loadErr
        if chunks then ok, err = load(chunks, mocks, counts, sv, false) end
        if not ok then
            add(0, "load", false, err)
            if not chunks then break end
        else
            if opts.forkPoint then opts.forkPoint() end -- ct test: each test goes on from here in a copy of the process (tools/fork_tests.lua)
            local at = 0
            local sok, serr = xpcall(function()
            local steps = g.steps or {}
            for i, step in ipairs(steps) do
                at = i
                if step.call then
                    local entries = cur.entries
                    local fn = entries[step.call.addon] and entries[step.call.addon][step.call.entry]
                    if not fn then
                        add(i, "call", false, ("entry %s.%s is not registered"):format(tostring(step.call.addon), tostring(step.call.entry)))
                    else
                        local args = step.call.args or {}
                        local r = pack(cur.st.pathCall(pcall, fn, unpack(args, 1, #args)))
                        if step.throws ~= nil then
                            if r[1] then add(i, "call", false, "expected a throw, got " .. show({ n = r.n - 1, unpack(r, 2, r.n) }))
                            elseif tostring(r[2]):find(step.throws, 1, true) then add(i, "call", true, tostring(r[2]))
                            else add(i, "call", false, ("threw %q, expected text %q"):format(tostring(r[2]), step.throws)) end
                        elseif not r[1] then
                            add(i, "call", false, "threw " .. tostring(r[2]))
                        else
                            local got = { n = r.n - 1, unpack(r, 2, r.n) }
                            if step.returns == nil then add(i, "call", true, "returned " .. show(got))
                            elseif sameList(got, step.returns) then add(i, "call", true, "returned " .. show(got))
                            else add(i, "call", false, ("returned %s, expected %s"):format(show(got), show(step.returns))) end
                        end
                    end
                elseif step.event then
                    local ev = step.event
                    local fired, ferr = dispatch("injected", ev.name, unpack(ev.args or {}, 1, #(ev.args or {})))
                    if not fired then add(i, "event", false, "handler threw " .. ferr)
                    elseif fired == 0 then add(i, "event", false, "no frame registered " .. tostring(ev.name))
                    else add(i, "event", true, ("fired at %d frame(s)"):format(fired)) end
                elseif step.mockCalls then
                    local n = counts[step.mockCalls.api] or 0
                    add(i, "mockCalls", n == step.mockCalls.count, ("%s called %d time(s), expected %d"):format(step.mockCalls.api, n, step.mockCalls.count))
                elseif step.wait ~= nil then
                    local ran, werr = cur.st.advance(step.wait)
                    if werr then add(i, "wait", false, ("a timer callback threw %s"):format(werr))
                    else add(i, "wait", true, ("waited %ss, ran %d timer callback(s)"):format(tostring(step.wait), ran)) end
                elseif step.reload then
                    local rok, rerr = reloadNow(mocks, counts)
                    add(i, "reload", rok, rok and "reloaded" or rerr)
                    if not rok then
                        for j = i + 1, #steps do add(j, "skipped", false, "not run: the reload failed") end
                        break
                    end
                elseif step.hook ~= nil then
                    failedCheck = nil
                    local r = runHook(step.hook, step.args or {}, counts, mocks)
                    if step.throws ~= nil then
                        if r[1] then add(i, "hook", false, "expected a throw, got " .. show({ n = r.n - 1, unpack(r, 2, r.n) }))
                        elseif tostring(r[2]):find(step.throws, 1, true) then add(i, "hook", true, tostring(r[2]))
                        else add(i, "hook", false, ("threw %q, expected text %q"):format(tostring(r[2]), step.throws)) end
                    elseif not r[1] then
                        add(i, "hook", false, "threw " .. tostring(r[2]))
                        if failedCheck and r[2] == failedCheck.message then results[#results].failedCheck = failedCheck.label end
                    else
                        local got = { n = r.n - 1, unpack(r, 2, r.n) }
                        if step.returns == nil or sameList(got, step.returns) then add(i, "hook", true, "returned " .. show(got))
                        else add(i, "hook", false, ("returned %s, expected %s"):format(show(got), show(step.returns))) end
                    end
                elseif step.tooltip then
                    local t, lines = step.tooltip, H.tooltipLines(rawget(_G, "GameTooltip"))
                    local function has(l) -- a line matches by its left or right text
                        for _, side in ipairs({ "left", "right" }) do
                            local s = l[side]
                            if s ~= nil and ((t.equals ~= nil and s == t.equals) or (t.contains ~= nil and tostring(s):find(t.contains, 1, true))) then return true end
                        end
                        return false
                    end
                    local fmtLine = function(l) return ("%s | %s"):format(tostring(l.left), tostring(l.right)) end
                    if not lines then
                        add(i, "tooltip", false, rawget(_G, "GameTooltip") == nil and "there is no GameTooltip: the client has none at this level"
                            or "GameTooltip is not the client's tooltip: a mock or the addon replaced it, so there are no lines to read")
                    elseif t.lines ~= nil then add(i, "tooltip", #lines == t.lines, ("the tooltip has %d line(s), expected %d"):format(#lines, t.lines))
                    elseif t.line ~= nil then
                        local l = lines[t.line]
                        if not l then add(i, "tooltip", false, ("the tooltip has %d line(s), so there is no line %d"):format(#lines, t.line))
                        elseif has(l) then add(i, "tooltip", true, ("line %d is %s"):format(t.line, fmtLine(l)))
                        else add(i, "tooltip", false, ("line %d is %s, expected %s %q"):format(t.line, fmtLine(l), t.equals ~= nil and "equals" or "contains", t.equals or t.contains)) end
                    else
                        local hit
                        for n, l in ipairs(lines) do if has(l) then hit = n; break end end
                        local shown = {}
                        for n, l in ipairs(lines) do shown[n] = l.right and (tostring(l.left) .. " | " .. tostring(l.right)) or tostring(l.left) end
                        if hit then add(i, "tooltip", true, ("line %d matches"):format(hit))
                        else add(i, "tooltip", false, ("no line %s %q; the lines are %s"):format(t.equals ~= nil and "equals" or "contains", t.equals or t.contains, show(shown))) end
                    end
                else
                    add(i, "unknown", false, "step has no call, event, mockCalls, wait, tooltip, hook or reload")
                end
            end
            end, tostring)
            if not sok then add(at, "error", false, "the runner failed: " .. serr) end
        end
    end

    stopLoad()
    _G.CheckThat = oldCT
    _G.CreateFrame = plainCreate
    -- Level 3 puts the global table back as the run found it, so a later run in the same process starts clean (its
    -- LibStub and libraries included). Levels 1 and 2 leave the fake client in place, as they always did.
    SecretGuard.remove()
    if lifecycle then
        local fake = l9 and finalizers > 0 and (function() local c = {}; for k, v in next, _G do c[k] = v end; return c end)()
        local endMode = (opts.singleShot and not fake) and "fastEnd" or nil
        local z = activeZygote
        if z and Runner.zygote == z and z.nextSlot <= #z.slots then
            local nxt, last = z.slots[z.nextSlot], z.slots[#z.slots]
            restoreGlobals(endMode, nxt.bornLo, last.bornHi, nxt.frozenLo, last.frozenHi)
        else
            restoreGlobals(endMode)
        end
        if fake then
            -- Level 9: an addon's __gc handler (OPie's Ware.lua calls InCombatLockdown) that runs once the run's globals are gone raised
            -- "ERROR in finalizer" at the end of the process. The objects nothing holds now are finalized here, with the run's globals visible.
            local gmt = getmetatable(_G)
            setmetatable(_G, { __index = function(t, k)
                local v = fake[k]
                if v ~= nil then return v end
                local old = gmt and gmt.__index
                if type(old) == "function" then return old(t, k) elseif type(old) == "table" then return old[k] end
            end })
            collectgarbage("collect"); collectgarbage("collect")
            setmetatable(_G, gmt)
        end
    end
    finishHarness()
    local nilReads, fresh = {}, {}
    for n, expected in pairs(nilSeen) do
        nilReads[#nilReads + 1] = n
        if expected then fresh[n] = true end
    end
    table.sort(nilReads)
    local emptyCalls = {}
    for _, e in pairs(emptySeen) do emptyCalls[#emptyCalls + 1] = e end
    table.sort(emptyCalls, function(a, b) return a.name < b.name end)
    local ok = true
    for _, r in ipairs(results) do if not r.ok then ok = false end end
    local want = 0
    for _, g in ipairs(groups) do want = want + math.max(#(g.steps or {}), 0) end
    local steps = 0
    for _, r in ipairs(results) do if r.step > 0 then steps = steps + 1 end end
    if chunks and steps ~= want then ok = false end
    local handledErrors, seenHandled, addonErrors = {}, {}, {}
    for _, c in ipairs(l9 and madeClients or {}) do -- level 9 only, matching warnings below
        for _, e in ipairs(c.handled or {}) do
            local key = e.message .. "\0" .. e.stack
            local entry = seenHandled[key] or { message = e.message, stack = e.stack }
            if e.addon then addonErrors[#addonErrors + 1] = entry end
            if not seenHandled[key] then
                seenHandled[key] = entry
                handledErrors[#handledErrors + 1] = entry
            end
        end
    end
    -- An OnLoad error of the addon's own template (#1154): the game shows it and keeps the frame.
    local stockOnLoads = {}
    for _, c in ipairs(l8 and madeClients or {}) do
        for _, e in ipairs(c.stockErrors or {}) do -- level 10: a window of the login that Blizzard's code could not finish. The error text stays out.
            local key = "login\0" .. e.what .. "\0" .. e.at
            if not seenHandled[key] and not seenHandled[e.at] then
                seenHandled[key], seenHandled[e.at] = true, true
                stockOnLoads[#stockOnLoads + 1] = ("Blizzard's code failed at %s while the login built %s, so that window can lack parts the game gives it"):format(e.at, e.what)
            end
        end
        for _, e in ipairs(c.frames and c.frames.onLoadErrors or {}) do
            local key = e.message .. "\0" .. e.stack
            if not e.addon then
                if l9 and not seenHandled[e.stack] then
                    seenHandled[e.stack] = true
                    stockOnLoads[#stockOnLoads + 1] = ("a frame's stock OnLoad failed at %s, so the frame can lack parts the game gives it"):format(e.stack)
                end
            else
                if not seenHandled[key] then
                    seenHandled[key] = true
                    local entry = { message = e.message, stack = e.stack }
                    addonErrors[#addonErrors + 1] = entry
                    if l9 then handledErrors[#handledErrors + 1] = entry end
                    stockOnLoads[#stockOnLoads + 1] = ("an error in a template's OnLoad, so part of the addon did not run: %s (%s)"):format(e.message, e.stack)
                end
            end
        end
    end
    -- A custom handler can consume a secure callback failure before reload.
    -- Keep the richer default handler diagnostic when one already fails verification.
    if opts.forceErrors and #handledErrors == 0 then
        for _, c in ipairs(madeClients) do
            if c.errors and c.errors[1] then
                handledErrors[1] = { message = c.errors[1], stack = "" }
                break
            end
        end
    end
    local failOnError = opts.forceErrors or spec.failOnError
    if failOnError == nil then failOnError = opts.failOnError end
    -- Level 10: an addon error the game shows fails the test unless it says failOnError = false.
    local blamed = failOnError == nil and l10 and addonErrors[1]
    if blamed then
        failOnError = true
        for _, e in ipairs(addonErrors) do e.failedTest = true end
    end
    if failOnError and #handledErrors > 0 then
        ok = false
        local first = blamed or addonErrors[1] or handledErrors[1]
        local msg = ("an error reached the error handler: %s%s"):format(first.message, first.stack ~= "" and (" (" .. first.stack .. ")") or "")
        local marked = false
        for _, r in ipairs(results) do
            if not r.ok then marked = true; break end
        end
        if not marked then
            results[#results + 1] = { step = 0, kind = "error", ok = false, detail = msg }
        end
    end
    local guessedKeys, seenGK, totalInteractions = {}, {}, 0
    local providers, missing
    for _, w in ipairs(stockOnLoads) do runWarnings[#runWarnings + 1] = w end
    -- Blizzard's files that did not load (#1154), so no function of theirs was there.
    local notLoaded, seenFile = nil, {}
    for _, c in ipairs(madeClients) do
        for _, phase in ipairs({ c.uiSource or {}, c.uiSource and c.uiSource.late or {} }) do
            for id in pairs(phase.skipped or {}) do
                if not seenFile[id] then seenFile[id] = true; notLoaded = notLoaded or {}; notLoaded[#notLoaded + 1] = id end
            end
        end
    end
    if notLoaded then table.sort(notLoaded) end
    for loadIndex, c in ipairs(madeClients) do
        for _, name in ipairs(spec.uiHelpers or {}) do
            if not c.installedFrom or c.installedFrom[name] ~= "blizzard-ui" then
                missing = missing or {}
                missing[#missing + 1] = ("missing Blizzard UI helper %s on load %d"):format(name, loadIndex)
            end
        end
        if uiSource then
            local count = 0
            for _, source in pairs(c.installedFrom or {}) do
                if source == "blizzard-ui" then count = count + 1 end
            end
            providers = math.min(providers or count, count)
        end
        totalInteractions = totalInteractions + (c.interactions or 0)
        for _, gk in ipairs(c.frames and c.frames.guessedKeysList or {}) do
            if not seenGK[gk] then seenGK[gk] = true; guessedKeys[#guessedKeys + 1] = gk end
        end
    end
    if missing then
        ok = false
        results[#results + 1] = { step = 0, kind = "source", ok = false, detail = table.concat(missing, ", ") }
    end
    if pendingChecks then
        local checks, kept = opts.checks, 0
        for _, label in ipairs(checks) do
            if pendingChecks[label] == 0 and not (rejectedChecks and rejectedChecks[label]) then
                kept = kept + 1
                checks[kept] = label
            end
        end
        for i = kept + 1, #checks do checks[i] = nil end
    end
    table.sort(guessedKeys)
    if providers == 0 then
        local reason = madeClients[1].uiSource and madeClients[1].uiSource.error and "folder unavailable" or "no providers installed"
        local fix = l10 and ". Run ct setup --ui-source " .. surface.client or ". Check tools/ui_source.py --prepare " .. surface.client
        if l10 then
            ok = false
            table.insert(results, 1, { step = 0, kind = "source", ok = false, detail = "offline level " .. level .. " loaded none of Blizzard's own UI code (" .. reason .. ")" .. fix })
        else
            runWarnings[#runWarnings + 1] = "CT_UI_SOURCE_" .. surface.client:upper() .. ": " .. reason .. ". Using packaged fallback" .. fix
        end
    end
    return { ok = ok, level = level, uiSourceProviders = providers, uiSourceNotLoaded = notLoaded, interface = interface, build = surface and surface.build or nil,
        absenceEvidence = absence and absence.finish(opts.checks, not ok and failedCheck and failedCheck.label, nilSeen),
        needsLevel10 = (function()
            local names, seen = {}, {}
            for _, c in ipairs(madeClients) do
                for name in pairs(c.needsLevel10 or {}) do if not seen[name] then seen[name] = true; names[#names + 1] = name end end
            end
            table.sort(names)
            return names[1] and names or nil
        end)(),
        nilReads = nilReads, freshSavedReads = fresh, emptyCalls = emptyCalls, handledErrors = handledErrors, guessedKeys = guessedKeys, interactions = totalInteractions, warnings = (function()
            local all = {}
            for _, w in ipairs(warnings or {}) do all[#all + 1] = w end
            for _, w in ipairs(runWarnings) do all[#all + 1] = w end
            -- Level 9: a key, call or number the model guessed with no client data behind it, once per name (a typo answers silently)
            local guessedSaid = {}
            for _, c in ipairs(madeClients) do
                for _, n in ipairs(c.frames.guessed9 or {}) do
                    if not guessedSaid[n] then
                        guessedSaid[n] = true
                        all[#all + 1] = ("guessed: %s is in no client data"):format(n)
                    end
                end
            end
            -- Level 8 and up (#391): a template a frame names that neither the addon nor the client data knows, once per name
            local said = {}
            for _, c in ipairs(l9 and madeClients or {}) do -- level 9 only: levels 1 to 8 report what main reports
                for _, n in ipairs(c.frames.unknownTemplates or {}) do
                    if not said[n] then
                        said[n] = true
                        all[#all + 1] = ("the template %s is not defined by the addon or known to the client data, so a frame made from it lacks what the template gives"):format(n)
                    end
                end
            end
            -- Every level (#409, report only): an error that reached the default error handler, once per message and place.
            local seenErr = {}
            for _, c in ipairs(l9 and madeClients or {}) do -- level 9 only
                for _, e in ipairs(c.handled or {}) do
                    local key = e.message .. "\0" .. e.stack
                    if not seenErr[key] then
                        seenErr[key] = true
                        all[#all + 1] = ("an error reached the error handler, so part of %s did not run: %s%s"):format(e.addon and "the addon" or "the UI", e.message, e.stack ~= "" and (" (" .. e.stack .. ")") or "")
                    end
                end
            end
            return all
        end)(), mocks = mockNames,
        mockCalls = grouped and mockCalls or mockCalls[1] or {}, reports = reports, steps = results }, jns.Json
end

function Runner.run(spec, opts)
    local load, execute = rawget(_G, "loadfile"), rawget(_G, "dofile")
    if load and execute then return run(spec, opts) end
    -- A nested run borrows loaders for setup. Its caller still owns the outer client.
    local ok, result, json = pcall(run, spec, opts)
    rawset(_G, "loadfile", load)
    rawset(_G, "dofile", execute)
    if not ok then error(result, 0) end
    return result, json
end

local function main()
    local here = arg[0]:match("^(.*)/tools/[^/]*$") or "."
    local f = assert(io.open(arg[1], "r")); local text = f:read("*a"); f:close()
    local jns = {}
    assert(loadfile(here .. "/CheckThat/Model/Json.lua"))("CheckThat", jns)
    local spec, err = jns.Json.Decode(text)
    if not spec then io.stderr:write(err, "\n"); os.exit(2) end
    -- Verification supplies the target selected from the addon TOCs, independent of the plan.
    -- Level 11 always names its assumed answers.
    local measured, chosen, mocks = arg[3] and {}, (arg[3] or (tonumber(spec.level) or 1) >= 11) and {} or nil, arg[3] and {}
    local windows = chosen and {}
    local result, Json = Runner.run(spec, { root = here, interface = tonumber(arg[2]), addonName = arg[3],
        checkThat = arg[3] and "early" or nil, forceErrors = arg[3] ~= nil and (spec.level or 1) >= 9,
        measuredCalls = measured, chosenDefaults = chosen, mockAnswers = mocks, windowAnswers = windows })
    result.windowAnswers = windows and next(windows) and windows or nil
    result.measuredCalls, result.chosenDefaults, result.mockAnswers = measured, chosen, mocks
    io.write(Json.Encode(result), "\n")
    os.exit(result.ok and 0 or 1)
end

if arg and arg[0] and arg[0]:find("entry_runner%.lua$") then main() end
return Runner
