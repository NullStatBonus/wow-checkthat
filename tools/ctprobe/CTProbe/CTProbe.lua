-- Development probe for CheckThat tests/harness.lua assumptions. Not shipped; kept in tools/ctprobe so the measurements can be repeated.
-- The game runs this file first and loads the saved variables afterwards, then fires ADDON_LOADED. A CTProbeDB made here
-- would be replaced by the table from disk, and every line written to the old one would be lost. So the saved table is
-- only touched in ADDON_LOADED (see the event handler below).
local ctNS = select(2, ...) or {} -- the addon's private table: AtlasNames.lua puts its list in ctNS.atlasNames
local VERSION = 21 -- v21 (#468): C1 saves every console command row (packed), C2 saves the full macro icon picker lists (packed chunks), W13 reads every named frame in resumable 3,000-frame parts over /reload (packed), and I10 keeps a pick-up burst open while an item is held and records putdownSame and putdownEmpty variants. v20: the readers of three gaps v19 left open (#425): U6 tells a red creature (hostile) from a yellow attackable one (neutralAttackable) and an attackable friendly unit (attackableFriendly), and moves a v19 yellow "hostile" to "neutralAttackable"; I10 starts a pick-up only on an item lock or a cursor that is no longer the default one; I17 reads the Encounter Timeline events with Edit Mode open. v19: the gap readers of issue #424 (Gaps*.lua, CTProbeDB.gaps, /ctp gaps), /ctp collect skips the harvests already saved, and on Forever the values and shapes stages read every name in parts that /ctp collect crashed splits after a crash. v18: /ctp collect works in parts (one bounded batch, then /reload and /ctp collect to go on), packs harvested rows into strings, and paces item requests on Forever. v17: /ctp harvest atlases, traits, itemclasses and spellflags <first> <last> (static game data, CTProbeDB.harvest), /ctp harvest items records more static fields, /ctp measure widgets (CTProbeDB.measure.widgets), /ctp collect runs every reading in order and resumes after a /reload, /ctp values has more exact-return entries. v16: /ctp values records, in CTProbeDB.values, the return values of the read-only game functions the fake client still answers with typed or chosen values (numbers, booleans, tables of those, and only the strings the game itself writes). v15: /ctp shapes records the count and Lua types of what the most-used undocumented read-only functions return, in CTProbeDB.shapes; /ctp harvest items <first> <last> records item names and other data that is the same for every player. v14: measure.gameTypes records which AllowLoadGameType values loaded in the CTProbeGameType companion (#406); measure.timers (an After(0) made inside an After(0) and inside an OnUpdate, #388), measure.debugstack (#389) and measure.virtualFont (#390); measure.addons.checkThat holds C_AddOns.GetAddOnMetadata for each TOC field of CheckThat (Title, Notes, Author, Version, Interface, SavedVariables, OptionalDeps, Category, IconTexture, Group, X- fields and others), and measure.chatFrame ChatFrame1's object type (#393). v13: /ctp harvest maps and /ctp harvest spells <first> <last> fill CTProbeDB.harvest, game data that is the same for every player (#373). v12: a CHAT_MSG_ event ChatFrame1 does not get reads false in measure.chat.registered (v11 wrote "error" for it, and for a call that failed). v11: completed combat, Shift, chat order and tooltip readings survive a relog. v10: /ctp measure, /ctp item <id>, /ctp tooltip scan and automatic readings of the level 7 guesses in CTProbeDB.measure (#298); !CTEarly beside it (#286). v9: /ctp record <call> records one read-only call a developer names (#214). v8: table returns kept three levels deep, table arguments stored, Forever auction house scenes (browse, itemsearch, commodity) (#234). v7: last update wins per opening, headers skipped, trainer filter and kind recorded, auction waits for complete rows, old window rows cleared at arm, record status (review of #240). v6: one window opening fills one scene; a nil IsTradeskillTrainer is a class trainer. v5: two scenes per window, money, item info for vendor rows, trainer level, auction links (issue 240). v4: armed window capture and candidate items (ctprobe-window-recordings). v2: taint probe (issue 98). v3: lifecycle order (163), tooltip hooks (151), hooksecurefunc taint (154), script time (190), fixtures (153). The saved file carries it, so a stale copy of this addon shows up in CTProbe.lua.
local log -- CTProbeDB.log, set in ADDON_LOADED
local measureLoaded, measureItem, measureScan, measureStatus -- the v10 measurements (#298), set further down
local collectResume -- v17: /ctp collect picks up after a /reload, set further down
local early = {} -- lines made before ADDON_LOADED, written to the log when it arrives
local realGetTime = GetTime -- say() reads the clock through this, so a hook on GetTime from /ctp taint hookerror cannot reach the log
local function say(msg)
    local line = ("%.2f combat=%s %s"):format(realGetTime(), tostring(InCombatLockdown()), msg)
    if log then log[#log + 1] = line else early[#early + 1] = line end
    print("|cff66ccffCTProbe|r " .. line)
end
local function loaded()
    CTProbeDB = CTProbeDB or {}
    CTProbeDB.version = VERSION
    CTProbeDB.fix = 2 -- v19 fixes after the first sessions (1: Era, 2: Forever secret values and I14); a plan checks it to catch an old copy
    CTProbeDB.armed = nil -- arming lasts one session, so a scene left open does not record on a later visit
    CTProbeDB.log = CTProbeDB.log or {} -- kept across reloads, so a second reload cannot erase earlier lines
    log = CTProbeDB.log
    log[#log + 1] = "---- session start v" .. VERSION
    for _, line in ipairs(early) do log[#log + 1] = line end
    early = {}
    measureLoaded()
    if ctNS.gaps then pcall(ctNS.gaps.loaded) end
end

-- Issue 163: the order of the lifecycle events and what the game passes. Every event below is logged with its arguments,
-- IsLoggedIn() and the order number of the session; do a login, a /reload and a logout, then read CTProbeDB.log (or /ctp life).
-- At file scope the saved variables are not loaded yet: the first line says whether CTProbeDB exists then.
local lifeSeq = 0
local LIFE = { "ADDON_LOADED", "VARIABLES_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT",
    "ADDONS_UNLOADING", "SPELLS_CHANGED", "UPDATE_BINDINGS", "PLAYER_ALIVE" }
local function args(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    return table.concat(t, ",")
end
local function life(e, ...)
    lifeSeq = lifeSeq + 1
    say(("life #%d %s(%s) IsLoggedIn=%s"):format(lifeSeq, e, args(...), tostring(IsLoggedIn and IsLoggedIn())))
end
say(("life file scope: CTProbeDB is %s; IsLoggedIn=%s"):format(type(rawget(_G, "CTProbeDB")), tostring(IsLoggedIn and IsLoggedIn())))

local b, shows, plain = nil, 0, nil
local function build()
    if b or InCombatLockdown() then return end
    b = CreateFrame("Button", "CTProbeButton", UIParent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    b:SetSize(80, 24); b:SetPoint("CENTER", 0, -120); b:SetText("Probe")
    b:SetAttribute("type", "macro"); b:SetAttribute("macrotext", "/run print('probe click')")
    b:HookScript("OnShow", function() shows = shows + 1; if shows <= 12 then say("button OnShow #" .. shows) end end)
    b:HookScript("OnHide", function() say("button OnHide") end)
    RegisterStateDriver(b, "visibility", "[combat] hide; show")
    plain = CreateFrame("Frame", "CTProbePlain", UIParent)
    say("built; build=" .. table.concat({ GetBuildInfo() }, " ") .. " shown=" .. tostring(b:IsShown()))
end

local function try(label, f, ...)
    local ok, err = pcall(f, ...)
    say(("%s: %s%s"):format(label, ok and "no error" or "ERROR ", ok and "" or tostring(err)))
end

local function probe()
    if not b then say("no button; build it out of combat first") return end
    say("probe start; button shown=" .. tostring(b:IsShown()) .. " macrotext=" .. tostring(b:GetAttribute("macrotext")))
    try("protected SetAttribute", b.SetAttribute, b, "macrotext", "/run print('changed in combat')")
    say("  macrotext now=" .. tostring(b:GetAttribute("macrotext")))
    try("protected Show", b.Show, b); say("  shown now=" .. tostring(b:IsShown()))
    try("protected Hide", b.Hide, b); say("  shown now=" .. tostring(b:IsShown()))
    try("protected SetPoint", b.SetPoint, b, "CENTER", UIParent, "CENTER", 0, -140)
    try("protected ClearAllPoints", b.ClearAllPoints, b)
    try("protected SetSize", b.SetSize, b, 90, 24); say("  width now=" .. tostring(b:GetWidth()))
    try("plain Hide", plain.Hide, plain)
    try("plain Show", plain.Show, plain)
    say("probe end")
end

local opened = {} -- window kind -> the scene this opening fills; its _SHOW and _CLOSED events clear it, so one window fills one scene
local windowEvents = {} -- window event -> true when this client has it
local WINDOW_EVENT, ITEM_FIXTURES, capture, store, captureModern, MODERN_EVENT -- set further down, where the calls they use are defined
local ev = CreateFrame("Frame")
local watched = {}
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN",
    "VARIABLES_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_LOGOUT", "ADDONS_UNLOADING", "SPELLS_CHANGED", "UPDATE_BINDINGS", "PLAYER_ALIVE" }) do
    local ok = pcall(ev.RegisterEvent, ev, e)
    watched[e] = ok
end
for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_UPDATE", "MERCHANT_CLOSED", "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED", "AUCTION_ITEM_LIST_UPDATE", "GET_ITEM_INFO_RECEIVED",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_CLOSED" }) do
    windowEvents[e] = pcall(ev.RegisterEvent, ev, e) -- a client without the event raises here; arm() stores why that window is missing
end
local isLife = {}
for _, e in ipairs(LIFE) do isLife[e] = true end
ev:SetScript("OnEvent", function(_, e, ...)
    if e == "ADDON_LOADED" then
        if (...) == "CTProbe" then loaded(); life(e, ...) end -- the other addons' loads are not logged
    elseif isLife[e] and e ~= "PLAYER_LOGIN" then
        life(e, ...)
    elseif e == "PLAYER_LOGIN" then
        life(e, ...)
        build()
        if collectResume then collectResume() end
        say("v" .. VERSION .. " loaded. /ctp measure, item <id>, tooltip scan, taint run, tooltip, budget, record, record <call>, record arm, life")
    elseif e == "PLAYER_REGEN_DISABLED" then
        shows = 0
        say("event PLAYER_REGEN_DISABLED; button shown=" .. tostring(b and b:IsShown()))
        C_Timer.After(1, probe) -- one second into combat
    elseif e == "PLAYER_REGEN_ENABLED" then
        shows = 0
        say("event PLAYER_REGEN_ENABLED; button shown=" .. tostring(b and b:IsShown()))
        C_Timer.After(2, function() say("2 s after combat; button shown=" .. tostring(b and b:IsShown())) end)
    elseif e == "AUCTION_HOUSE_CLOSED" then
        for _, scene in pairs(MODERN_EVENT) do opened[scene] = nil end
    elseif MODERN_EVENT[e] then
        captureModern(MODERN_EVENT[e], ...)
    elseif WINDOW_EVENT[e] then
        local win = WINDOW_EVENT[e]
        if e == "MERCHANT_SHOW" or e == "TRAINER_SHOW" or e == "MERCHANT_CLOSED" or e == "TRAINER_CLOSED" then opened[win] = nil end
        if CTProbeDB and CTProbeDB.armed and not e:find("_CLOSED$") then capture(win, e) end -- capture checks the window's scenes: a filled plain scene leaves the other armed
    elseif e == "GET_ITEM_INFO_RECEIVED" then
        local id = ...
        if CTProbeDB and CTProbeDB.fixtures and ITEM_FIXTURES[id] then
            for _, f in ipairs(ITEM_FIXTURES[id]) do store(f[1], f[2], f[3], f[4]) end
            say(("item %d delivered; its GetItemInfo records are replaced"):format(id))
            if opened.merchant and CTProbeDB.armed then capture("merchant", e) end -- the open vendor's rows now have the name and link
        end
    else
        say("event " .. e .. " " .. table.concat({ tostring((...)), tostring(select(2, ...)) }, " "))
    end
end)

-- Issue 98: does replacing a global, or calling an addon function from insecure code, taint?
-- /ctp taint run     the whole test in one go, no clicks: it needs no protected action. Then /reload (the taint stays until then).
-- /ctp taint on|off  the same steps by hand, with time in between for you to open a vendor or click a spell.
-- /ctp taint entry   call a function this addon registered, from insecure code, the way CheckThat does.
-- issecurevariable(name) returns isSecure and the name of the addon that tainted it. That answer is the measurement.
local realGetMoney
local function secure(name)
    local ok, isSecure, by = pcall(issecurevariable, name)
    if not ok then return "issecurevariable failed: " .. tostring(isSecure) end
    return ("secure=%s by=%s"):format(tostring(isSecure), tostring(by))
end
local function replace()
    if realGetMoney then say("taint: GetMoney is already replaced") return false end
    realGetMoney = GetMoney
    say("taint: GetMoney before: " .. secure("GetMoney"))
    GetMoney = function(...) return realGetMoney(...) end
    say("taint: GetMoney after replacing: " .. secure("GetMoney"))
    return true
end
local function restore()
    if not realGetMoney then say("taint: GetMoney is not replaced") return end
    GetMoney = realGetMoney; realGetMoney = nil
    say("taint: GetMoney after restoring the original: " .. secure("GetMoney"))
end
-- An entry that writes a global when called. A global that this addon wrote at load is always tainted by it, so the
-- check that means something is the one made after the call: did calling the function taint anything it did not write itself?
function CTProbeEntry(a, b) CTProbeEntryRan = (CTProbeEntryRan or 0) + 1; return a + b end
local function entry()
    local ok, r = pcall(_G.CTProbeEntry, 2, 3)
    say(("taint: entry call ok=%s result=%s; GetMoney %s; GetTime %s; the global it wrote, CTProbeEntryRan %s"):format(
        tostring(ok), tostring(r), secure("GetMoney"), secure("GetTime"), secure("CTProbeEntryRan")))
end
local function taint(arg)
    if InCombatLockdown() then say("taint: refused in combat") return end
    if arg == "run" then
        say("taint: v" .. VERSION .. " run start")
        entry() -- first, so its readings are not changed by the replacement below
        if replace() then restore() end
        say("taint: run end. Type /reload now: a global that addon code wrote stays tainted until then.")
    elseif arg == "on" then
        if replace() then say("taint: GetMoney is replaced. Now open a vendor and buy something (or cast a spell), out of combat and then in combat; ADDON_ACTION_BLOCKED lines show here (issue 154). Then /ctp taint off") end
    elseif arg == "off" then restore()
    elseif arg == "entry" then entry()
    elseif arg == "hook" then
        -- Issue 154: does hooksecurefunc taint the name it hooks? UnitName is hooked because it takes an argument.
        say("taint: UnitName before hooking: " .. secure("UnitName"))
        local got
        local ok, err = pcall(hooksecurefunc, "UnitName", function(...) got = args(...) end)
        say("taint: hooksecurefunc ok=" .. tostring(ok) .. (ok and "" or " " .. tostring(err)))
        say("taint: UnitName after hooking: " .. secure("UnitName"))
        local n = UnitName("player")
        say(("taint: the hook ran=%s with the arguments (%s); the original returned a %s. /reload to remove the hook."):format(tostring(got ~= nil), tostring(got), type(n)))
    elseif arg == "hookerror" then
        -- Does a throwing hook change what the original returns?
        local armed = true -- the hook stays until /reload, so it raises only for the one call below
        pcall(hooksecurefunc, "GetTime", function() if armed then error("CTProbe hook error, on purpose", 0) end end)
        local ok, t = pcall(GetTime)
        armed = false
        say(("taint: after a throwing hook, GetTime() ok=%s returned a %s; %s. /reload to remove the hook."):format(tostring(ok), type(t), secure("GetTime")))
    else say("taint: use /ctp taint run, or on, off, entry, hook, hookerror") end
end

-- Issue 151: which tooltip hook path does this client run? The OnTooltipSetItem script, TooltipDataProcessor.AddTooltipPostCall,
-- both or neither. Both are registered at file scope, then /ctp tooltip sets the tooltip to an item and counts what fired. It also
-- logs whether the tooltip is shown after SetOwner, SetText and AddLine (CheckThat's fake tooltip starts hidden and does not show it).
local tipFired, tipHooks = { script = 0, processor = 0 }, {}
if GameTooltip and GameTooltip.HookScript then
    tipHooks.script = pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function() tipFired.script = tipFired.script + 1 end)
end
if rawget(_G, "TooltipDataProcessor") and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    tipHooks.processor = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function() tipFired.processor = tipFired.processor + 1 end)
end
local function tooltip()
    local tip = GameTooltip
    if not (tip and tip.SetOwner) then say("tooltip: this client has no GameTooltip") return end
    say(("tooltip: OnTooltipSetItem hook registered=%s; TooltipDataProcessor is a %s, Enum.TooltipDataType is a %s, post call registered=%s"):format(
        tostring(tipHooks.script), type(rawget(_G, "TooltipDataProcessor")), type(Enum and Enum.TooltipDataType), tostring(tipHooks.processor)))
    local function state(what) say(("tooltip: %s: IsShown=%s NumLines=%s"):format(what, tostring(tip:IsShown()), tostring(tip:NumLines()))) end
    state("before SetOwner"); tip:SetOwner(UIParent, "ANCHOR_CURSOR"); state("after SetOwner")
    tip:SetText("CTProbe title"); state("after SetText"); tip:AddLine("CTProbe line"); state("after AddLine")
    tip:Show(); state("after Show")
    tipFired.script, tipFired.processor = 0, 0
    local ok, err = pcall(tip.SetHyperlink, tip, "item:6948")
    say(("tooltip: SetHyperlink item:6948 ok=%s%s; hooks fired at once: script=%d post call=%d; NumLines=%s"):format(
        tostring(ok), ok and "" or " " .. tostring(err), tipFired.script, tipFired.processor, tostring(tip:NumLines())))
    C_Timer.After(0.5, function()
        say(("tooltip: 0.5 s later: script=%d post call=%d; line 1 is %s"):format(tipFired.script, tipFired.processor, tostring(_G.GameTooltipTextLeft1 and GameTooltipTextLeft1:GetText())))
        tip:Hide()
    end)
end

-- Issue 190: how much work can one script do before the game stops it? Each stage runs in its own timer callback, in doubling sizes,
-- for a plain loop and for a loop that makes a call each turn. It stops a family when the next stage would take longer than the cap
-- (4 s; /ctp budget force raises it to 30 s: the game may freeze for that long). The log gives n and milliseconds for each stage,
-- and the error when the game stops a script.
local clock = debugprofilestop or function() return GetTime() * 1000 end
local FAMILIES = {
    { "loop", function(n) local x = 0; for i = 1, n do x = x + i end return x end },
    { "calls", function(n) local abs, x = math.abs, 0; for i = 1, n do x = x + abs(i) end return x end },
}
local function budget(arg)
    local cap = arg == "force" and 30000 or (CTProbeDB and CTProbeDB.budgetCapMs) or 4000 -- budgetCapMs is for the tests
    local rate = {}
    local function stage(fi, n, lastMs)
        local fam = FAMILIES[fi]
        if not fam then
            local loop, calls = rate.loop, rate.calls
            say(("budget: done. loop %s iterations per ms, calls %s per ms%s"):format(loop and tostring(loop) or "unknown", calls and tostring(calls) or "unknown",
                (loop and calls and calls > 0) and (", so one call costs about %.1f loop iterations"):format(loop / calls) or " (no stage took a measurable time)"))
            return
        end
        if lastMs and lastMs * 2 > cap then say(("budget: %s stops at n=%.0f: the next stage would take over %d ms"):format(fam[1], math.floor(n / 2), cap)); return stage(fi + 1, 100000) end
        say(("budget: starting %s n=%.0f"):format(fam[1], n)) -- %d raises past 2^31 on Classic Era -- a stage the game aborts writes no result line: this one shows where it stopped
        local t0 = clock()
        local ok, err = pcall(fam[2], n)
        local ms = clock() - t0
        say(("budget: %s n=%.0f ok=%s %.0f ms%s"):format(fam[1], n, tostring(ok), ms, ok and "" or " " .. tostring(err)))
        if ok and ms > 0 then rate[fam[1]] = math.floor(n / ms) end
        if not ok then return C_Timer.After(0.2, function() stage(fi + 1, 100000) end) end
        C_Timer.After(0.2, function() stage(fi, n * 2, ms) end)
    end
    say("budget: start, cap " .. cap .. " ms per stage")
    stage(1, 100000)
end

-- Issue 153: what do read-only calls return in this client? /ctp record writes CTProbeDB.fixtures[label] = { n, values }. A value
-- that is personal (money, names, counts) is recorded by its type only.
local FIXTURES = {
    { "GetBuildInfo()", function() return GetBuildInfo() end },
    { "GetLocale()", function() return GetLocale() end },
    { "C_ColorUtil.ConvertRGBToHSV(0,1,0)", function() return C_ColorUtil.ConvertRGBToHSV(0, 1, 0) end },
    { "C_ColorUtil.ConvertRGBToHSV(0,0,0)", function() return C_ColorUtil.ConvertRGBToHSV(0, 0, 0) end },
    { "C_ColorUtil.ConvertHSVToHSL(0,0.5,0.5)", function() return C_ColorUtil.ConvertHSVToHSL(0, 0.5, 0.5) end },
    { "GetCurrentRegion()", function() return GetCurrentRegion() end },
    { "GetItemInfo(6948)", function() return GetItemInfo(6948) end },
    { "C_Item.GetItemInfo(6948)", function() return C_Item.GetItemInfo(6948) end },
    { "GetContainerNumSlots(0)", function() return GetContainerNumSlots(0) end },
    { "C_Container.GetContainerNumSlots(0)", function() return C_Container.GetContainerNumSlots(0) end },
    { "UnitClass(player)", function() return UnitClass("player") end },
    { "UnitRace(player)", function() return UnitRace("player") end },
    { "UnitFactionGroup(player)", function() return UnitFactionGroup("player") end },
    { "IsLoggedIn()", function() return IsLoggedIn() end },
    { "InCombatLockdown()", function() return InCombatLockdown() end },
    { "GetMoney()", function() return GetMoney() end, true },
    { "GetItemCount(6948)", function() return GetItemCount(6948) end, true },
    { "GetTime()", function() return GetTime() end, true },
    { "GetServerTime()", function() return GetServerTime() end, true },
    { "UnitName(player)", function() return UnitName("player") end, true },
    { "GetRealmName()", function() return GetRealmName() end, true },
}
local ITEMS = { 12640, 12784 } -- candidate armor (Lionheart Helm) and weapon (Arcanite Reaper); the reviewer keeps those that sell for more than 1 silver
ITEM_FIXTURES = {}
for _, id in ipairs(ITEMS) do
    ITEM_FIXTURES[id] = {
        { ("GetItemInfo(%d)"):format(id), function() return GetItemInfo(id) end },
        { ("C_Item.GetItemInfo(%d)"):format(id), function() return C_Item.GetItemInfo(id) end },
    }
    for _, f in ipairs(ITEM_FIXTURES[id]) do FIXTURES[#FIXTURES + 1] = f end
end
-- A table is copied three levels deep with up to 32 keys each (an auction result's itemKey is the third level). cut marks a table that
-- was copied in part, so ct.py does not mistake a sample for the whole answer.
local function shape(v, typeOnly, depth)
    local t = type(v)
    if typeOnly or t == "function" or t == "userdata" or t == "thread" then return { type = t } end
    if t == "table" then
        depth = depth or 1
        if depth > 3 then return { type = t, cut = true } end
        local copy, n, cut = {}, 0, nil
        for k, x in pairs(v) do
            n = n + 1
            if n > 32 then cut = true; break end
            local s = shape(x, nil, depth + 1)
            if s.cut then cut = true end
            copy[tostring(k)] = s
        end
        return { type = t, value = copy, cut = cut }
    end
    return { type = t, value = v }
end
local function pack(...) return { n = select("#", ...), ... } end
-- Runs fn once and stores what it returned under label. n counts the nils too, so a nil before a value is kept. window tags a call that
-- was recorded with a window open; ct.py recordings carries the tag into the recording.
store = function(label, fn, typeOnly, window, scene, args)
    local r = pack(pcall(fn))
    local values = {}
    for i = 2, r.n do values[#values + 1] = shape(r[i], typeOnly) end
    local entry = r[1] and { n = math.max(r.n - 1, 0), values = values, typeOnly = typeOnly or nil, window = window, scene = scene } or { error = tostring(r[2]), window = window, scene = scene }
    if args then -- a table argument (an auction itemKey) cannot be read back from the label, so the arguments are stored with the call
        entry.args = {}
        for i = 1, args.n or #args do entry.args[i] = shape(args[i]) end
    end
    CTProbeDB.fixtures[label] = entry
    return entry
end
local function record()
    if not CTProbeDB then say("record: saved variables are not loaded yet") return end
    local kept = {}
    for label, entry in pairs(CTProbeDB.fixtures or {}) do if entry.window or entry.picked then kept[label] = entry end end -- what the windows and /ctp record <call> recorded stays
    CTProbeDB.fixtures = kept
    local good, bad = 0, 0
    for _, id in ipairs(ITEMS) do
        local request = C_Item and C_Item.RequestLoadItemDataByID
        if request then pcall(request, id) end -- an uncached item returns nothing until the client has loaded it
    end
    for _, f in ipairs(FIXTURES) do
        if store(f[1], f[2], f[3]).error then bad = bad + 1 else good = good + 1 end
    end
    CTProbeDB.fixturesBuild = table.concat({ GetBuildInfo() }, " ")
    say(("record: %d calls recorded, %d raised an error (see CTProbeDB.fixtures); build %s"):format(good, bad, CTProbeDB.fixturesBuild))
end

-- Armed window capture. Vendor, trainer and auction calls return nothing unless their window is open, so /ctp record arm waits for the
-- window's events and records the count and the first rows then. Only read-only calls are made: the probe never calls anything that
-- changes state. A call the client lacks is stored as an error entry, which ct.py recordings reports as left out.
-- Scenes: each window kind has slots, one per kind of NPC. A vendor that sells armor or weapons fills gear, any other vendor the plain
-- vendor scene; a class trainer (IsTradeskillTrainer() answers nil or false) fills class, a profession trainer the plain trainer scene;
-- the auction list has one scene. The plain scene keeps the v4 labels; another scene's labels start with its name
-- ("gear:GetMerchantItemInfo(1)"). One opening of a window fills one scene, and every later update of that opening records it again
-- (the last one wins), so names and links that arrive late are kept. Each scene stores the balance ("<scene>:GetMoney()"), and each
-- vendor row's item gets GetItemInfo and C_Item.GetItemInfo.
local ROWS = 3
local WINDOWS = {
    merchant = { count = "GetMerchantNumItems", rows = { "GetMerchantItemInfo", "GetMerchantItemLink", "GetMerchantItemID", "C_MerchantFrame.GetItemInfo" },
        money = true, scenes = { "gear", "merchant" } },
    trainer = { count = "GetNumTrainerServices", rows = { "GetTrainerServiceInfo", "GetTrainerServiceCost", "GetTrainerServiceSkillReq", "GetTrainerServiceLevelReq" },
        money = true, scenes = { "class", "trainer" } },
    auction = { count = "GetNumAuctionItems", arg = "list", rows = { "GetAuctionItemInfo", "GetAuctionItemLink" }, scenes = { "auction" } }, -- the plain word list, so the label reads back
}
-- Forever's auction house (C_AuctionHouse): three windows, each one scene with plain labels, tagged auction. Their events carry the search.
local MODERN = {
    browse = { event = "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", calls = function() return { { "C_AuctionHouse.HasFullBrowseResults" }, { "C_AuctionHouse.GetBrowseResults" } } end },
    itemsearch = { event = "ITEM_SEARCH_RESULTS_UPDATED", calls = function(key)
        local list = { { "C_AuctionHouse.GetNumItemSearchResults", key }, { "C_AuctionHouse.HasFullItemSearchResults", key }, { "C_AuctionHouse.GetItemKeyInfo", key } }
        for i = 1, ROWS do list[#list + 1] = { "C_AuctionHouse.GetItemSearchResultInfo", key, i } end
        return list
    end },
    commodity = { event = "COMMODITY_SEARCH_RESULTS_UPDATED", calls = function(id)
        local list = { { "C_AuctionHouse.GetNumCommoditySearchResults", id }, { "C_AuctionHouse.HasFullCommoditySearchResults", id } }
        for i = 1, ROWS do list[#list + 1] = { "C_AuctionHouse.GetCommoditySearchResultInfo", id, i } end
        return list
    end },
}
MODERN_EVENT = {} -- declared at the top, where the event handler reads it
for scene, m in pairs(MODERN) do MODERN_EVENT[m.event] = scene end
local SCENE_ROWS = { class = 10 } -- a class trainer lists several ranks of one spell, so more rows are kept
local FILTERS = { "available", "unavailable", "used" } -- the trainer window's filter boxes; a hidden row is not in the count
WINDOW_EVENT = { MERCHANT_SHOW = "merchant", MERCHANT_UPDATE = "merchant", MERCHANT_CLOSED = "merchant", TRAINER_SHOW = "trainer",
    TRAINER_UPDATE = "trainer", TRAINER_CLOSED = "trainer", AUCTION_ITEM_LIST_UPDATE = "auction" } -- an auction list exists only after a search
local function call(name, ...) -- a dotted name such as C_Item.GetItemInfo is looked up table by table
    local f = _G
    for part in name:gmatch("[^.]+") do f = type(f) == "table" and f[part] or nil end
    return f(...)
end
local function label(prefix, name, ...)
    local parts = {}
    for i = 1, select("#", ...) do local v = select(i, ...); if v ~= nil then parts[#parts + 1] = tostring(v) end end -- a missing argument is not written
    return prefix .. name .. "(" .. table.concat(parts, ",") .. ")"
end
local function recordCall(win, scene, prefix, name, ...)
    local args = { ... }
    return store(label(prefix, name, ...), function() return call(name, unpack(args)) end, nil, win, scene)
end
local function try(name, ...) local r = pack(pcall(call, name, ...)); if r[1] then return unpack(r, 2, r.n) end end -- r.n keeps the values after a nil
local function itemId(i)
    local id = try("GetMerchantItemID", i) -- both clients' own vendor frames read the id this way; a currency row has none
    if type(id) == "number" then return id end
    local link = try("GetMerchantItemLink", i)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end
local function isGear(n) -- any row a weapon (class 2) or armor (class 4); the class comes from the item id and needs no cache
    local instant = C_Item and C_Item.GetItemInfoInstant and "C_Item.GetItemInfoInstant" or "GetItemInfoInstant"
    for i = 1, n do
        local id = itemId(i)
        local classID = id and select(6, try(instant, id))
        if classID == 2 or classID == 4 then return true end
    end
    return false
end
local function recordItem(id)
    if ITEM_FIXTURES[id] then for _, f in ipairs(ITEM_FIXTURES[id]) do store(f[1], f[2], f[3], f[4]) end return end
    local request = C_Item and C_Item.RequestLoadItemDataByID
    if request then pcall(request, id) end
    local list = {}
    for _, name in ipairs({ "GetItemInfo", "C_Item.GetItemInfo" }) do
        local f = { ("%s(%d)"):format(name, id), function() return call(name, id) end, nil, "merchant" }
        list[#list + 1] = f
        store(f[1], f[2], f[3], f[4]) -- an uncached item records nothing now and is replaced when GET_ITEM_INFO_RECEIVED arrives
    end
    ITEM_FIXTURES[id] = list
end
-- The scene this window's opening fills, or nil and the reason. The plain scene takes only its own kind of NPC.
local function sceneFor(win, n)
    local armed = CTProbeDB.armed
    if win == "merchant" then
        local gear = isGear(n)
        if gear then return armed.gear and "gear" or nil, "a gear vendor, and the gear scene is recorded already" end
        return armed.merchant and "merchant" or nil, "a vendor, and the vendor scene is recorded already"
    elseif win == "trainer" then
        local ok, tradeskill = pcall(IsTradeskillTrainer)
        if ok and not tradeskill then return armed.class and "class" or nil, "a class trainer, and the class scene is recorded already" end -- Era answers 1 or nil
        return armed.trainer and "trainer" or nil, "a profession trainer, and the trainer scene is recorded already"
    end
    return armed.auction and "auction" or nil, "the auction scene is recorded already"
end
-- The row indices to record: a trainer's header rows are skipped (type is return 3 on Era, return 2 on Forever) and the real index is kept.
local function rowsFor(win, scene, n)
    local limit, rows = SCENE_ROWS[scene] or ROWS, {}
    for i = 1, n do
        if #rows >= limit then break end
        if win ~= "trainer" then rows[#rows + 1] = i
        else
            local _, a, b = try("GetTrainerServiceInfo", i)
            if a ~= "header" and b ~= "header" then rows[#rows + 1] = i end
        end
    end
    return rows
end
local function complete(rows) -- an auction row is complete when hasAllInfo (return 18) is not false; Blizzard's list hides the others
    for _, i in ipairs(rows) do if select(18, try("GetAuctionItemInfo", "list", i)) == false then return false end end
    return true
end
capture = function(win, e)
    local w = WINDOWS[win]
    local scene = opened[win]
    local free = scene
    for _, s in ipairs(w.scenes) do if CTProbeDB.armed[s] then free = true end end
    if not free then return end
    local countLabel = label("", w.count, w.arg)
    local ok, n = pcall(call, w.count, w.arg) -- read first: the scene decides the label it is stored under
    say(("window %s: %s, count %s"):format(win, e or "update", ok and tostring(n) or "error")) -- every armed event, so the order shows
    if not ok then
        store(countLabel, function() return call(w.count, w.arg) end, nil, win) -- the error entry tells ct.py why the window is missing
        for _, s in ipairs(w.scenes) do CTProbeDB.armed[s] = nil end
        say(("window %s: %s raised an error, so nothing more is recorded"):format(win, w.count))
        return
    end
    if type(n) ~= "number" or n < 1 then
        if win == "trainer" then
            local f = {}
            for _, t in ipairs(FILTERS) do f[#f + 1] = t .. "=" .. tostring((try("GetTrainerServiceTypeFilter", t))) end
            local shown = try("GetTrainerServiceTypeFilter", "available") or try("GetTrainerServiceTypeFilter", "unavailable")
            if shown then say(("window trainer: no rows yet (filter %s); waiting for the next update"):format(table.concat(f, " "))) -- the first event comes before the rows
            else say(("window trainer: no rows (filter %s); tick Available and Unavailable in the trainer's filter"):format(table.concat(f, " "))) end
        else say(("window %s: no rows yet; waiting for the next update"):format(win)) end
        return
    end
    local why
    if not scene then scene, why = sceneFor(win, n) end
    if not scene then say(("window %s: %s"):format(win, why)) return end
    local rows = rowsFor(win, scene, n)
    if win == "trainer" and #rows == 0 then say("window trainer: only header rows; open the categories or tick Unavailable and Used in the filter") return end
    if win == "auction" and not complete(rows) then say("window auction: rows not complete yet; waiting for the next update") return end
    local prefix = scene == w.scenes[#w.scenes] and "" or scene .. ":"
    for l, entry in pairs(CTProbeDB.fixtures) do if entry.scene == scene then CTProbeDB.fixtures[l] = nil end end -- the last update wins
    store(prefix .. countLabel, function() return call(w.count, w.arg) end, nil, win, scene)
    for _, i in ipairs(rows) do
        for _, name in ipairs(w.rows) do
            if w.arg then recordCall(win, scene, prefix, name, w.arg, i) else recordCall(win, scene, prefix, name, i) end -- a nil first argument would end the list
        end
    end
    if w.money then recordCall(win, scene, scene .. ":", "GetMoney") end
    if win == "trainer" then
        recordCall(win, scene, scene .. ":", "IsTradeskillTrainer") -- what told the scene, and the client's 1 or nil
        for _, t in ipairs(FILTERS) do recordCall(win, scene, scene .. ":", "GetTrainerServiceTypeFilter", t) end
    end
    if win == "merchant" then for _, i in ipairs(rows) do local id = itemId(i); if id then recordItem(id) end end end
    CTProbeDB.armed[scene] = nil
    if win ~= "auction" then opened[win] = scene end
    say(("window %s: recorded the count and %d rows as %s"):format(win, #rows, scene))
end
-- An itemKey argument is written as itemKey:<itemID> in the label and stored whole with the call. The results stay until the search changes:
-- the last event of an armed scene wins, and the scene counts as recorded after its first event with rows.
local function argText(v) return type(v) == "table" and ("itemKey:" .. tostring(v.itemID)) or tostring(v) end
captureModern = function(scene, ...)
    if not (CTProbeDB and CTProbeDB.armed and (CTProbeDB.armed[scene] or opened[scene])) then return end
    local first = ...
    if scene ~= "browse" and first == nil then return end
    for l, entry in pairs(CTProbeDB.fixtures) do if entry.scene == scene then CTProbeDB.fixtures[l] = nil end end
    local n = 0
    for _, c in ipairs(MODERN[scene].calls(first)) do
        local name, args, parts, hasTable = c[1], { n = #c - 1 }, {}, false
        for i = 2, #c do args[i - 1] = c[i]; parts[i - 1] = argText(c[i]); if type(c[i]) == "table" then hasTable = true end end
        local e = store(name .. "(" .. table.concat(parts, ",") .. ")", function() return call(name, unpack(args, 1, args.n)) end, nil, "auction", scene, hasTable and args or nil)
        if e.values and e.values[1] and e.values[1].type == "table" then n = n + 1 end
    end
    if n > 0 then CTProbeDB.armed[scene] = nil; opened[scene] = true end
    say(("window auction: %s, %d table results recorded as %s"):format(MODERN[scene].event, n, scene))
end
local function arm(only)
    if not CTProbeDB then say("record arm: saved variables are not loaded yet") return end
    CTProbeDB.fixtures = CTProbeDB.fixtures or {}
    for l, entry in pairs(CTProbeDB.fixtures) do if entry.window then CTProbeDB.fixtures[l] = nil end end -- a new run starts with no old window rows
    CTProbeDB.armed = { merchant = true, gear = true, trainer = true, class = true, auction = true }
    for k in pairs(opened) do opened[k] = nil end -- a window left open from before arming counts as a new opening
    if rawget(_G, "C_AuctionHouse") and C_AuctionHouse.GetBrowseResults then -- Forever's auction house; Era has the list calls instead
        for scene, m in pairs(MODERN) do if windowEvents[m.event] then CTProbeDB.armed[scene] = true end end
    end
    if not windowEvents.AUCTION_ITEM_LIST_UPDATE then
        CTProbeDB.armed.auction = nil
        CTProbeDB.fixtures["GetNumAuctionItems(list)"] = { error = "AUCTION_ITEM_LIST_UPDATE is not an event on this client", window = "auction" }
    end
    if only and only ~= "" then -- /ctp record arm class browse: only the named scenes, so a focused run ends with nothing left
        local want, unknown = {}, {}
        for w in only:gmatch("%S+") do if CTProbeDB.armed[w] then want[w] = true else unknown[#unknown + 1] = w end end
        for s in pairs(CTProbeDB.armed) do if not want[s] then CTProbeDB.armed[s] = nil end end
        if #unknown > 0 then say("record arm: not a scene on this client: " .. table.concat(unknown, ", ")) end
    end
    CTProbeDB.armedList = {}
    for _, s in ipairs({ "gear", "merchant", "class", "trainer", "auction", "browse", "itemsearch", "commodity" }) do
        if CTProbeDB.armed[s] then CTProbeDB.armedList[#CTProbeDB.armedList + 1] = s end
    end
    say("armed: open an armor or weapon vendor and another vendor, a class trainer and a profession trainer, and search the auction house; /ctp record status shows what is left; then /reload. Run /ctp record first")
end
local function status()
    if not (CTProbeDB and CTProbeDB.armed) then say("record status: not armed") return end
    local left, done = {}, {}
    for _, s in ipairs(CTProbeDB.armedList or {}) do -- only what this arm asked for
        if CTProbeDB.armed[s] then left[#left + 1] = s else done[#done + 1] = s end
    end
    say(("record status: recorded %s; still waiting for %s"):format(#done > 0 and table.concat(done, ", ") or "nothing", #left > 0 and table.concat(left, ", ") or "nothing"))
end

-- /ctp record <call> (#214): one call a developer names, such as /ctp record GetItemInfo(6948). The last part of the name must read as a
-- query (Get, Is, Has, Can or Num, or a Unit read, then a capital letter) and not be on ACTS, the query-named calls that act. Each
-- argument is a literal (a number, true, false, nil, quoted text or a bare word read as text): nothing in the command runs as code.
local QUERY = { "Get", "Is", "Has", "Can", "Num", "Unit" }
local ACTS = { GetQuestReward = true } -- takes the quest reward the argument names
local function literal(s)
    s = s:match("^%s*(.-)%s*$")
    local n = s:match("^%-?%d+%.?%d*$") and tonumber(s)
    if n then return true, n end
    if s == "true" then return true, true elseif s == "false" then return true, false elseif s == "nil" then return true, nil end
    local q = s:sub(1, 1)
    if (q == '"' or q == "'") and #s >= 2 and s:sub(-1) == q and not s:sub(2, -2):find(q, 1, true) and not s:find("\\", 1, true) then return true, s:sub(2, -2) end
    if s:match("^[%a_][%w_]*$") then return true, s end
    return false
end
local function splitArgs(text) -- commas inside quotes stay in the argument; nil when a quote is not closed
    local parts, cur, quote = {}, "", nil
    for i = 1, #text do
        local c = text:sub(i, i)
        if quote then cur = cur .. c; if c == quote then quote = nil end
        elseif c == '"' or c == "'" then quote = c; cur = cur .. c
        elseif c == "," then parts[#parts + 1] = cur; cur = ""
        else cur = cur .. c end
    end
    if quote then return nil end
    if #parts > 0 or cur:match("%S") then parts[#parts + 1] = cur end
    return parts
end
local function argText(v)
    if type(v) == "string" then return v:match("^[%a_][%w_]*$") and v or ("%q"):format(v) end
    return tostring(v)
end
-- A personal call: an argument that names a player unit, or a return that is or holds the character's name, realm, GUID or money.
local function personal(args, r)
    for i = 1, args.n do
        local a = args[i]
        if type(a) == "string" and UnitIsPlayer then local ok, p = pcall(UnitIsPlayer, a); if ok and p then return true end end
    end
    local function get(f, ...) if type(f) == "function" then local ok, v = pcall(f, ...); if ok then return v end end end
    local words, money = {}, get(GetMoney)
    for _, w in ipairs({ get(UnitName, "player"), get(GetRealmName), get(GetNormalizedRealmName), get(UnitGUID, "player") }) do
        if type(w) == "string" and w ~= "" then words[#words + 1] = w end
    end
    local function holds(v, depth)
        if type(v) == "string" then for _, w in ipairs(words) do if v:find(w, 1, true) then return true end end
        elseif type(v) == "number" then return money ~= nil and v == money
        elseif type(v) == "table" and depth < 4 then for k, x in pairs(v) do if holds(k, depth + 1) or holds(x, depth + 1) then return true end end end
        return false
    end
    for i = 2, r.n do if holds(r[i], 1) then return true end end
    return false
end
local function recordOne(text)
    if not CTProbeDB then say("record: saved variables are not loaded yet") return end
    local name, inner = text:match("^%s*([%a_][%w_%.]*)%s*%((.*)%)%s*$")
    if not name then say("record: write one call, such as /ctp record GetItemInfo(6948)") return end
    local last, query = name:match("([^.]+)$"), false
    for _, p in ipairs(QUERY) do if last:match("^" .. p .. "%u") then query = true end end
    if not query or ACTS[last] then say(("record: %s is not a read-only call; the name must start with Get, Is, Has, Can, Num or Unit"):format(name)) return end
    local parts = splitArgs(inner)
    if not parts then say("record: a quote is not closed") return end
    local args, shown = { n = #parts }, {}
    for i, p in ipairs(parts) do
        local ok, v = literal(p)
        if not ok then say(("record: argument %d (%s) is not a number, true, false, nil or text"):format(i, p)) return end
        args[i], shown[i] = v, argText(v)
    end
    CTProbeDB.fixtures = CTProbeDB.fixtures or {}
    if not CTProbeDB.fixtures["GetBuildInfo()"] then store("GetBuildInfo()", function() return GetBuildInfo() end) end -- ct.py reads the client from it
    local label = name .. "(" .. table.concat(shown, ", ") .. ")"
    local r = pack(pcall(call, name, unpack(args, 1, args.n)))
    local typeOnly = r[1] and personal(args, r) or nil
    local entry = store(label, function() if not r[1] then error(r[2], 0) end; return unpack(r, 2, r.n) end, typeOnly, nil, nil, args)
    entry.picked = true
    if entry.error then say(("record: %s raised an error: %s"):format(label, entry.error))
    else say(("record: %s recorded, %d values%s; /reload to save it"):format(label, entry.n, typeOnly and ", by type only (it holds a personal value)" or "")) end
end

-- v10 (#298, #286): measures the fake client's level 7 guesses. CTProbeDB.measure holds plain data, never a name, realm, money or
-- another player's text: chat is recorded by event name only. What runs at load and login fills itself; combat, Shift, /ctp item
-- and /ctp tooltip scan wait for the player. /ctp measure says what is done and what is still waiting.
do
    local M = { version = VERSION } -- this session's readings; CTProbeDB.measure at ADDON_LOADED (items are kept across sessions there)
    local precise = rawget(_G, "GetTimePreciseSec")
    local function now() return precise and precise() or realGetTime() end
    local frameNo = 0 -- drawn frames since load, from an OnUpdate on a shown frame with no parent (Alt-Z cannot hide it)
    local ticker = CreateFrame("Frame")
    ticker:SetScript("OnUpdate", function() frameNo = frameNo + 1 end)
    local seq = 0
    local function nextSeq() seq = seq + 1; return seq end
    local function shape1(...) -- n and the first values, by type and value (these are game constants, not personal)
        local r = { n = select("#", ...) }
        for i = 1, math.min(r.n, 4) do
            local v = select(i, ...)
            r[i] = { type = type(v) }
            if type(v) ~= "table" and type(v) ~= "function" and type(v) ~= "userdata" then r[i].value = v end
        end
        return r
    end
    local function packed(ok, ...) if not ok then return { error = tostring((...)) } end return shape1(...) end
    local function callShape(f, ...)
        if type(f) ~= "function" then return { missing = true } end
        return packed(pcall(f, ...))
    end
    local function method(obj, name, ...) return callShape(obj and obj[name], obj, ...) end

    -- C_AddOns.IsAddOnLoaded for this addon at file scope, at its ADDON_LOADED and at PLAYER_LOGIN.
    local CA = rawget(_G, "C_AddOns")
    local function isLoaded(name) return callShape(CA and CA.IsAddOnLoaded, name) end
    M.addons = { fileScope = isLoaded("CTProbe"), oldGlobals = { GetAddOnMetadata = type(rawget(_G, "GetAddOnMetadata")), IsAddOnLoaded = type(rawget(_G, "IsAddOnLoaded")) } }
    M.addons.meta = {}
    for _, key in ipairs({ "Title", "title", "TITLE", "Notes", "X-CTProbe", "x-ctprobe", "SavedVariables", "Interface", "Author", "Version", "Dependencies", "IconTexture" }) do
        M.addons.meta[key] = callShape(CA and CA.GetAddOnMetadata, "CTProbe", key)
    end
    -- #393: CheckThat's own TOC has every field; which ones the game returns (the wiki lists more than the fake answers).
    M.addons.checkThat = {}
    for _, key in ipairs({ "Title", "Notes", "Author", "Version", "Interface", "SavedVariables", "OptionalDeps", "Dependencies", "RequiredDeps", "Category", "Group",
        "IconTexture", "IconAtlas", "X-Curse-Project-ID", "x-wago-id", "X-NoSuchField" }) do
        M.addons.checkThat[key] = callShape(CA and CA.GetAddOnMetadata, "CheckThat", key)
    end
    M.addons.checkThatOld = callShape(rawget(_G, "GetAddOnMetadata"), "CheckThat", "Title") -- the older global, when a client has it
    -- #406: which [AllowLoadGameType] lines of the CTProbeGameType companion loaded (a file there sets CTProbeGameTypes[name]); nil without the companion.
    do
        local g = rawget(_G, "CTProbeGameTypes")
        M.gameTypes = { companionLoaded = isLoaded("CTProbeGameType"), loaded = {} }
        for k, v in pairs(type(g) == "table" and g or {}) do M.gameTypes.loaded[k] = v end
    end
    -- #393: what ChatFrame1 is (the census read "Frame"): its own GetObjectType, and whether it has a ScrollingMessageFrame's SetFont.
    local cf = rawget(_G, "ChatFrame1")
    M.chatFrame = { objectType = method(cf, "GetObjectType"), setFont = type(cf and cf.SetFont), setFontObject = type(cf and cf.SetFontObject),
        addMessage = type(cf and cf.AddMessage) }
    -- #388: does a C_Timer.After(0) made inside a timer callback (or an OnUpdate handler) run in the same drawn frame? frameNo counts OnUpdates.
    M.timers = {}
    do
        local function record(key, first, second)
            M.timers[key] = { frame1 = first.frame, frame2 = second.frame, time1 = first.time, time2 = second.time, sameFrame = first.frame == second.frame,
                sameTime = first.time == second.time }
        end
        C_Timer.After(0, function()
            local first = { frame = frameNo, time = now() }
            C_Timer.After(0, function() record("afterInAfter", first, { frame = frameNo, time = now() }) end)
        end)
        local once = CreateFrame("Frame")
        once:SetScript("OnUpdate", function(self)
            self:SetScript("OnUpdate", nil)
            local first = { frame = frameNo, time = now() }
            C_Timer.After(0, function() record("afterInOnUpdate", first, { frame = frameNo, time = now() }) end)
        end)
    end
    -- #389: the text debugstack returns from a nested call in this file (a -> b -> debugstack), as the game wrote it.
    M.debugstack = {}
    do
        local function b()
            local ok1, s1 = pcall(debugstack, 1, 5, 5)
            local ok2, s2 = pcall(debugstack, 1, 1, 0)
            M.debugstack.nested = { ok = ok1, type = type(s1), text = type(s1) == "string" and s1 or nil }
            M.debugstack.one = { ok = ok2, type = type(s2), text = type(s2) == "string" and s2 or nil }
            return true
        end
        local function a() local r = b(); return r end
        a()
    end
    -- #390: does <Font name="CTProbeVirtualFont" inherits="GameFontNormal" virtual="true"/> (CTProbeFont.xml) make a global?
    do
        local f = rawget(_G, "CTProbeVirtualFont")
        M.virtualFont = { type = type(f) }
        if type(f) == "table" then
            M.virtualFont.getFont = callShape(f.GetFont, f)
            M.virtualFont.objectType = callShape(f.GetObjectType, f)
        end
    end
    M.addons.unknown = callShape(CA and CA.GetAddOnMetadata, "CTProbeNoSuchAddon", "Title") -- the error text for an addon not installed

    -- New-frame defaults, and IsEventRegistered after RegisterAllEvents.
    M.defaults = {}
    for _, kind in ipairs({ "Frame", "Button", "CheckButton", "Slider", "StatusBar" }) do
        local ok, f = pcall(CreateFrame, kind)
        if ok and f then
            M.defaults[kind] = { GetAlpha = method(f, "GetAlpha"), GetScale = method(f, "GetScale"), GetID = method(f, "GetID"), IsShown = method(f, "IsShown"),
                GetChecked = f.GetChecked and method(f, "GetChecked") or nil, GetValue = f.GetValue and method(f, "GetValue") or nil }
            if kind == "Frame" and f.CreateFontString then
                local okFs, fs = pcall(f.CreateFontString, f)
                M.defaults.FontString = okFs and fs and { GetTextColor = method(fs, "GetTextColor"), GetText = method(fs, "GetText") } or { error = tostring(fs) }
            end
            f:Hide()
        else M.defaults[kind] = { error = tostring(f) } end
    end
    do
        local f = CreateFrame("Frame")
        local reg = method(f, "RegisterAllEvents")
        M.events = { RegisterAllEvents = reg, PLAYER_LOGIN = method(f, "IsEventRegistered", "PLAYER_LOGIN"), BAG_UPDATE = method(f, "IsEventRegistered", "BAG_UPDATE"),
            notAnEvent = method(f, "IsEventRegistered", "CTPROBE_NOT_AN_EVENT") }
        method(f, "UnregisterEvent", "BAG_UPDATE")
        M.events.BAG_UPDATE_afterUnregister = method(f, "IsEventRegistered", "BAG_UPDATE")
        method(f, "UnregisterAllEvents")
        M.events.PLAYER_LOGIN_afterUnregisterAll = method(f, "IsEventRegistered", "PLAYER_LOGIN")
    end

    -- ColorMixin:GenerateHexColor: r=1 g=0 b=0.8 a=0.2 reads "33ff00cc" when it is aarrggbb in lower case.
    do
        local CC = rawget(_G, "CreateColor")
        local ok, c = pcall(function() return CC(1, 0, 0.8, 0.2) end)
        M.color = ok and c and { GenerateHexColor = method(c, "GenerateHexColor"), GenerateHexColorNoAlpha = method(c, "GenerateHexColorNoAlpha"),
            GenerateHexColorMarkup = method(c, "GenerateHexColorMarkup") } or { error = tostring(c) }
    end

    -- Click on a button that is hidden, and on a shown one inside a hidden parent, against a visible one.
    local function clicks()
        local function try(setup)
            local parent = CreateFrame("Frame")
            local btn = CreateFrame("Button", nil, parent)
            local got
            btn:SetScript("OnClick", function(_, button, down) got = { ran = true, button = tostring(button), down = tostring(down) } end)
            setup(parent, btn)
            local ok, err = pcall(btn.Click, btn)
            local r = got or { ran = false }
            r.isShown, r.isVisible, r.error = btn:IsShown(), btn:IsVisible(), not ok and tostring(err) or nil
            btn:SetScript("OnClick", nil); parent:Hide()
            return r
        end
        M.button = {
            visible = try(function() end),
            hidden = try(function(_, btn) btn:Hide() end),
            hiddenParent = try(function(parent) parent:Hide() end),
        }
    end

    -- Chat: which CHAT_MSG_ events ChatFrame1 is registered for (the union of both clients' event lists), and which frame sees a chat
    -- event first, ChatFrame1 or this addon's frame. Only event names are kept.
    local CHAT = { "CHAT_MSG_ACHIEVEMENT", "CHAT_MSG_ADDON", "CHAT_MSG_ADDON_LOGGED", "CHAT_MSG_AFK", "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE",
        "CHAT_MSG_BG_SYSTEM_NEUTRAL", "CHAT_MSG_BN", "CHAT_MSG_BN_INLINE_TOAST_ALERT", "CHAT_MSG_BN_INLINE_TOAST_BROADCAST", "CHAT_MSG_BN_INLINE_TOAST_BROADCAST_INFORM",
        "CHAT_MSG_BN_INLINE_TOAST_CONVERSATION", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE", "CHAT_MSG_CHANNEL",
        "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE", "CHAT_MSG_CHANNEL_LEAVE_PREVENTED", "CHAT_MSG_CHANNEL_LIST", "CHAT_MSG_CHANNEL_NOTICE",
        "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_COLLECTED_APPEARANCE", "CHAT_MSG_COMBAT_FACTION_CHANGE", "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_COMBAT_MISC_INFO",
        "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_COMMUNITIES_CHANNEL", "CHAT_MSG_CURRENCY", "CHAT_MSG_DND", "CHAT_MSG_EMOTE", "CHAT_MSG_FILTERED", "CHAT_MSG_GUILD",
        "CHAT_MSG_GUILD_ACHIEVEMENT", "CHAT_MSG_GUILD_DISCORD", "CHAT_MSG_GUILD_ITEM_LOOTED", "CHAT_MSG_IGNORED", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
        "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "CHAT_MSG_MONSTER_EMOTE", "CHAT_MSG_MONSTER_PARTY", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_WHISPER", "CHAT_MSG_MONSTER_YELL",
        "CHAT_MSG_OFFICER", "CHAT_MSG_OPENING", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_PET_BATTLE_COMBAT_LOG", "CHAT_MSG_PET_BATTLE_INFO", "CHAT_MSG_PET_INFO",
        "CHAT_MSG_PING", "CHAT_MSG_RAID", "CHAT_MSG_RAID_BOSS_EMOTE", "CHAT_MSG_RAID_BOSS_WHISPER", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_RESTRICTED",
        "CHAT_MSG_SAY", "CHAT_MSG_SKILL", "CHAT_MSG_SYSTEM", "CHAT_MSG_TARGETICONS", "CHAT_MSG_TEXT_EMOTE", "CHAT_MSG_TRADESKILLS", "CHAT_MSG_VOICE_TEXT",
        "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_YELL" }
    local ORDER_EVENTS = { "CHAT_MSG_SYSTEM", "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE", "CHAT_MSG_LOOT",
        "CHAT_MSG_MONEY", "CHAT_MSG_SKILL", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_PARTY" }
    local ORDER_MAX = 1 -- one chat line shows which frame gets it first; any line counts (guild, system, /played)
    M.chat = { order = {} }
    local seen = { probe = {}, chat = {} } -- per event, how many dispatches each side has seen since the hook went on
    local hooked = false
    local function orderSeen(side, e)
        if not hooked or #M.chat.order >= ORDER_MAX then return end
        local other = side == "probe" and "chat" or "probe"
        seen[side][e] = (seen[side][e] or 0) + 1
        if (seen[other][e] or 0) >= seen[side][e] then -- the other side saw this dispatch already, so it was first
            M.chat.order[#M.chat.order + 1] = { event = e, first = other == "chat" and "ChatFrame1" or "probe" }
        end
    end
    local function chatRead(when) -- ChatFrame1 registers most chat events at UPDATE_CHAT_WINDOWS, per the player's chat tab settings
        local cf = rawget(_G, "ChatFrame1")
        if not (cf and cf.IsEventRegistered) then M.chat.error = "no ChatFrame1"; return end
        local registered, missing, yes = {}, {}, 0
        for _, e in ipairs(CHAT) do
            local ok, r = pcall(cf.IsEventRegistered, cf, e)
            registered[e] = (not ok) and "error" or (r and true or false)
            if ok and r then yes = yes + 1 else missing[#missing + 1] = e end
        end
        M.chat.reads = M.chat.reads or {}
        M.chat.reads[when] = { count = yes, t = now(), frame = frameNo, seq = nextSeq() }
        M.chat.registered, M.chat.notRegistered, M.chat.registeredCount, M.chat.readAt = registered, missing, yes, when
        return yes, missing
    end
    local cof -- the order frame: made after ChatFrame1 has registered its chat events (the frame after the first UPDATE_CHAT_WINDOWS)
    local function startOrder(why)
        if cof then return end
        cof = CreateFrame("Frame")
        for _, e in ipairs(ORDER_EVENTS) do pcall(cof.RegisterEvent, cof, e) end
        cof:SetScript("OnEvent", function(self, e)
            orderSeen("probe", e)
            if #M.chat.order >= ORDER_MAX then self:UnregisterAllEvents() end
        end)
        local cf = rawget(_G, "ChatFrame1")
        if cf and cf.HookScript then hooked = pcall(cf.HookScript, cf, "OnEvent", function(_, e) orderSeen("chat", e) end) end
        M.chat.orderStart = { after = why, t = now(), frame = frameNo, seq = nextSeq(), hooked = hooked }
    end

    -- Combat: the order of PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED and a [combat] state driver on a plain frame, with
    -- InCombatLockdown() and the frame number at each. Shift: MODIFIER_STATE_CHANGED's payload and [mod:shift] and [mod:lshift] drivers.
    M.combat = { order = {} }
    M.modifier = { presses = {}, drivers = {} }
    local MOD_MAX, COMBAT_MAX = 8, 16
    local combatEnded -- set at the first PLAYER_REGEN_ENABLED: the order stops 3 s later
    local function combatNote(what)
        if M.combat.done or #M.combat.order >= COMBAT_MAX then return end
        M.combat.order[#M.combat.order + 1] = { what = what, lockdown = InCombatLockdown(), frame = frameNo, t = now(), seq = nextSeq() }
    end
    local drv = CreateFrame("Frame", "CTProbeDriver")
    drv:SetScript("OnAttributeChanged", function(_, name, value)
        if name == "state-combat" then combatNote("driver combat=" .. tostring(value))
        elseif (name == "state-shift" or name == "state-lshift") and #M.modifier.drivers < MOD_MAX * 2 then
            M.modifier.drivers[#M.modifier.drivers + 1] = { attribute = name, value = tostring(value), frame = frameNo, seq = nextSeq() }
        end
    end)
    local function drivers()
        local RSD = rawget(_G, "RegisterStateDriver")
        if type(RSD) ~= "function" then M.combat.error = "no RegisterStateDriver"; return end
        M.drivers = {}
        for state, values in pairs({ combat = "[combat] on; off", shift = "[mod:shift] down; up", lshift = "[mod:lshift] down; up" }) do
            local ok, err = pcall(RSD, drv, state, values)
            M.drivers[state] = ok and "registered" or tostring(err)
        end
    end

    -- Items: /ctp item <id> [request|continue]. One way of asking per run, so the events answer that way alone: info calls only
    -- GetItemInfo, request only C_Item.RequestLoadItemDataByID, continue only Item:CreateFromItemID(id):ContinueOnItemLoad. Every
    -- GET_ITEM_INFO_RECEIVED and ITEM_DATA_LOAD_RESULT for the id is kept with its payload, the time and the frames since the ask.
    -- 5 s later the cache flag is read again; a request run then requests the item a second time, now with its data, for 2 s more.
    local items -- CTProbeDB.measure.items, a list of runs kept across sessions
    local run, phase
    local function cached(id) local r = callShape(C_Item and C_Item.IsItemDataCachedByID, id); return r[1] and r[1].value end
    local function info(id)
        local name = rawget(_G, "GetItemInfo") and "GetItemInfo" or "C_Item.GetItemInfo"
        local f = rawget(_G, "GetItemInfo") or (C_Item and C_Item.GetItemInfo)
        local r = callShape(f, id)
        return { call = name, n = r.n, nameType = r[1] and r[1].type, error = r.error }
    end
    local function itemEvent(e, id, success)
        if not (run and phase and id == run.id) then return end
        local list = phase == "again" and run.again.events or run.events
        list[#list + 1] = { event = e, success = tostring(success), dt = now() - run.t0, dtGetTime = realGetTime() - run.g0, frames = frameNo - run.f0, seq = nextSeq() }
    end
    local MODES = { [""] = "info", info = "info", request = "request", continue = "continue" }
    local function itemDone()
        local names = {}
        for _, ev in ipairs(run.events) do names[#names + 1] = ("%s(%s) %.3fs %df"):format(ev.event, ev.success, ev.dt, ev.frames) end
        local extra = ""
        if run.mode == "continue" then
            extra = "; ContinueOnItemLoad " .. (run.continue and run.continue.dt and ("%.3fs %df"):format(run.continue.dt, run.continue.frames) or "no callback")
        elseif run.mode == "request" then
            local again = {}
            for _, ev in ipairs(run.again.events) do again[#again + 1] = ev.event end
            extra = "; again with data: " .. (#again > 0 and table.concat(again, ", ") or "no event")
        end
        say(("item %d (%s): events %s%s. /reload to save"):format(run.id, run.mode, #names > 0 and table.concat(names, ", ") or "none", extra))
        run, phase = nil, nil
    end
    local function itemCmd(arg)
        if not CTProbeDB then say("item: saved variables are not loaded yet") return end
        local id, word = arg:match("^(%d+)%s*(%a*)$")
        id = tonumber(id)
        local mode = word and MODES[word]
        if not (id and mode) then say("item: write an item id and a way to ask, such as /ctp item 13262, /ctp item 17782 request or /ctp item 18563 continue") return end
        if run then say("item: a run is still waiting; try again in a few seconds") return end
        local req = C_Item and C_Item.RequestLoadItemDataByID
        run = { id = id, mode = mode, build = table.concat({ GetBuildInfo() }, " "), events = {} }
        run.cachedBefore = cached(id)
        run.t0, run.g0, run.f0, phase = now(), realGetTime(), frameNo, "first"
        if mode == "info" then run.firstInfo = info(id); run.cachedAfterInfo = cached(id)
        elseif mode == "request" then run.request = callShape(req, id)
        else
            local ItemApi = rawget(_G, "Item")
            if ItemApi and ItemApi.CreateFromItemID then
                local ok, err = pcall(function()
                    ItemApi:CreateFromItemID(id):ContinueOnItemLoad(function(...)
                        if not run then return end
                        run.continue = { n = select("#", ...), dt = now() - run.t0, dtGetTime = realGetTime() - run.g0, frames = frameNo - run.f0, seq = nextSeq(), phase = phase }
                    end)
                end)
                if not ok then run.continue = { error = tostring(err) } end
            else run.continue = { missing = true } end
        end
        items[#items + 1] = run
        while #items > 10 do table.remove(items, 1) end
        say(("item %d (%s): cached before %s%s; waiting 5 s"):format(id, mode, tostring(run.cachedBefore),
            run.firstInfo and ("; %s gave %d values first"):format(run.firstInfo.call, run.firstInfo.n or 0) or ""))
        C_Timer.After(5, function()
            run.final = { cached = cached(id) }
            if mode == "info" then run.final.info = info(id) end
            if mode ~= "request" then itemDone() return end
            run.again = { cachedBefore = run.final.cached, events = {} }
            run.t0, run.g0, run.f0, phase = now(), realGetTime(), frameNo, "again"
            run.again.request = callShape(req, id)
            C_Timer.After(2, itemDone)
        end)
    end

    -- /ctp tooltip scan [id]: a private scanning tooltip (GameTooltipTemplate, owner WorldFrame, ANCHOR_NONE). Which calls fire
    -- OnTooltipCleared, the TextLeftN and TextRightN regions before use, a right text after a single line, GetItem, the default colour.
    local scanTip, cleared = nil, 0
    local function regions(name, side) local n = 0; while rawget(_G, name .. "Text" .. side .. (n + 1)) do n = n + 1 end return n end
    local function scanCmd(arg)
        if not CTProbeDB then say("tooltip scan: saved variables are not loaded yet") return end
        local id = tonumber(arg) or 6948
        local name = "CTProbeScanTip"
        local T = { id = id }
        if not scanTip then
            local ok, tip = pcall(CreateFrame, "GameTooltip", name, nil, "GameTooltipTemplate")
            if not ok then say("tooltip scan: " .. tostring(tip)) return end
            scanTip = tip
            T.leftBefore, T.rightBefore = regions(name, "Left"), regions(name, "Right")
            pcall(tip.HookScript, tip, "OnTooltipCleared", function() cleared = cleared + 1 end)
        else T.reused = true end
        local tip = scanTip
        local function L(i) return rawget(_G, name .. "TextLeft" .. i) end
        local function R(i) return rawget(_G, name .. "TextRight" .. i) end
        T.defaultColor = method(L(1), "GetTextColor")
        T.steps = {}
        local function step(label, fn, ...)
            local before = cleared
            local ok, err = pcall(fn, tip, ...)
            T.steps[#T.steps + 1] = { call = label, cleared = cleared - before, NumLines = tip:NumLines(), IsShown = tip:IsShown(), error = not ok and tostring(err) or nil }
        end
        step("SetOwner", tip.SetOwner, WorldFrame, "ANCHOR_NONE")
        step("SetText", tip.SetText, "CTProbe one")
        step("AddLine", tip.AddLine, "CTProbe two")
        T.addLineColor = method(L(2), "GetTextColor")
        T.right2 = { IsShown = method(R(2), "IsShown"), GetText = method(R(2), "GetText") }
        step("AddDoubleLine", tip.AddDoubleLine, "CTProbe left", "CTProbe right")
        step("ClearLines", tip.ClearLines)
        T.left1AfterClear = method(L(1), "GetText") -- our own text, or nil
        step("AddLine 1", tip.AddLine, "CTProbe again one"); step("AddLine 2", tip.AddLine, "CTProbe again two"); step("AddLine 3", tip.AddLine, "CTProbe again three")
        T.right3AfterReuse = { IsShown = method(R(3), "IsShown"), GetText = method(R(3), "GetText") } -- line 3 had a right text before ClearLines
        step("Show", tip.Show)
        step("Hide", tip.Hide)
        T.left1AfterHide = method(L(1), "GetText")
        step("SetOwner again", tip.SetOwner, WorldFrame, "ANCHOR_NONE")
        step("SetText again", tip.SetText, "CTProbe three")
        step("SetOwner with lines", tip.SetOwner, WorldFrame, "ANCHOR_NONE")
        step("SetHyperlink", tip.SetHyperlink, "item:" .. id)
        local function item()
            local ok, n, link = pcall(tip.GetItem, tip)
            if not ok then return { error = tostring(n) } end
            return { nameType = type(n), linkType = type(link), linkHasId = type(link) == "string" and (link .. "|"):find("item:" .. id .. "[^%d]") ~= nil }
        end
        T.getItemHyperlink = item()
        T.leftAfterItem, T.rightAfterItem = regions(name, "Left"), regions(name, "Right")
        if tip.SetItemByID then step("SetItemByID", tip.SetItemByID, id); T.getItemByID = item() else T.getItemByID = { missing = true } end
        local real = (rawget(_G, "GetItemInfo") or (C_Item and C_Item.GetItemInfo))
        local realName = real and select(2, pcall(real, id))
        pcall(tip.ClearLines, tip); pcall(tip.Hide, tip); pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE") -- so the item from before cannot answer GetItem
        local _, stale = pcall(tip.GetItem, tip)
        step("SetHyperlink renamed link", tip.SetHyperlink, ("|cffffffff|Hitem:%d::::::::::::::::|h[CTProbe Renamed]|h|r"):format(id))
        local renamed = T.steps[#T.steps]
        if renamed.error then T.renamedLink = { error = renamed.error, staleNameType = type(stale) }
        else
            local _, n2 = pcall(tip.GetItem, tip)
            T.renamedLink = { nameIsLinkText = n2 == "CTProbe Renamed", nameIsItemInfo = realName ~= nil and n2 == realName, nameType = type(n2), staleNameType = type(stale) }
        end
        step("Hide at end", tip.Hide)
        CTProbeDB.measure.tooltip = T
        local fired = {}
        for _, s in ipairs(T.steps) do if s.cleared > 0 then fired[#fired + 1] = s.call end end
        say(("tooltip scan: %s TextLeft and %s TextRight regions before use; OnTooltipCleared on %s; /reload to save"):format(tostring(T.leftBefore or "?"), tostring(T.rightBefore or "?"),
            #fired > 0 and table.concat(fired, ", ") or "nothing"))
    end

    local mf = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_LOGIN", "UPDATE_CHAT_WINDOWS", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "MODIFIER_STATE_CHANGED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
        pcall(mf.RegisterEvent, mf, e)
    end
    mf:SetScript("OnEvent", function(self, e, ...)
        if e == "PLAYER_LOGIN" then
            M.addons.login = isLoaded("CTProbe")
            local rcc = rawget(_G, "RAID_CLASS_COLORS")
            local w = type(rcc) == "table" and rcc.WARRIOR or nil
            M.color.classColors = { type = type(rcc), warrior = type(w), GenerateHexColor = w and type(w.GenerateHexColor), GetRGB = w and type(w.GetRGB),
                WrapTextInColorCode = w and type(w.WrapTextInColorCode), colorStr = w and w.colorStr, metatable = w and type(getmetatable(w)) }
            M.color.GetClassColor = callShape(rawget(_G, "GetClassColor"), "WARRIOR")
            M.chat.login = { t = now(), frame = frameNo, seq = nextSeq() }
            chatRead("PLAYER_LOGIN")
            C_Timer.After(10, function() startOrder("10 s after PLAYER_LOGIN") end) -- in case UPDATE_CHAT_WINDOWS came before this frame registered
            clicks(); drivers()
            say(("measure: v%d automatic readings done; Click on a hidden button ran OnClick=%s. /ctp measure lists what is left"):format(VERSION, tostring(M.button.hidden.ran)))
        elseif e == "UPDATE_CHAT_WINDOWS" then
            M.chat.updateChatWindows = M.chat.updateChatWindows or {}
            local list = M.chat.updateChatWindows
            if #list < 3 then list[#list + 1] = { t = now(), frame = frameNo, seq = nextSeq(), afterLogin = M.chat.login ~= nil } end
            if #list == 1 then C_Timer.After(0, function() chatRead("UPDATE_CHAT_WINDOWS"); startOrder("UPDATE_CHAT_WINDOWS") end) end -- after ChatFrame1's own handler
        elseif e == "PLAYER_REGEN_DISABLED" or e == "PLAYER_REGEN_ENABLED" then
            combatNote(e)
            if e == "PLAYER_REGEN_ENABLED" and not combatEnded then
                combatEnded = true
                C_Timer.After(3, function() M.combat.done = true; say("measure: combat order recorded; /reload to save") end)
            end
        elseif e == "MODIFIER_STATE_CHANGED" then
            if #M.modifier.presses >= MOD_MAX then return end -- kept from an earlier session
            local key, down = ...
            local shift = rawget(_G, "IsShiftKeyDown")
            M.modifier.presses[#M.modifier.presses + 1] = { key = tostring(key), keyType = type(key), down = tostring(down), downType = type(down), n = select("#", ...),
                shiftDown = shift and tostring(shift()) or nil, frame = frameNo, seq = nextSeq() }
            if #M.modifier.presses >= MOD_MAX then self:UnregisterEvent("MODIFIER_STATE_CHANGED"); say("measure: modifier presses recorded; /reload to save") end
        else itemEvent(e, ...) end
    end)

    measureLoaded = function()
        M.addons.addonLoaded = isLoaded("CTProbe")
        local old = CTProbeDB.measure or {}
        local keep = old.items or {}
        -- Readings that wait for a player action stay once complete, so a relog or /reload before the copy keeps them (v11)
        if old.combat and old.combat.done then M.combat = old.combat end
        if old.modifier and #(old.modifier.presses or {}) >= MOD_MAX then M.modifier = old.modifier end
        if old.chat and #(old.chat.order or {}) >= ORDER_MAX then M.chat.order = old.chat.order end
        if old.tooltip then M.tooltip = old.tooltip end
        M.behavior = old.behavior
        M.freezeWrites, M.tableKeys = old.freezeWrites, old.tableKeys
        if old.widgets then M.widgets = old.widgets end -- v17: the widget readings are slow to repeat, and a collect run spans reloads
        CTProbeDB.measure = M
        M.build = table.concat({ GetBuildInfo() }, " ")
        M.items = keep
        items = keep
    end
    measureItem, measureScan = itemCmd, scanCmd
    measureStatus = function()
        local done, wait = { "frame defaults", "events", "addons", "colours" }, {}
        if M.button then done[#done + 1] = "button" else wait[#wait + 1] = "button (log in)" end
        local yes, missing = chatRead("measure")
        if yes then say(("measure: ChatFrame1 is registered now for %d of %d CHAT_MSG_ events (it follows the chat tab settings); not for %s"):format(yes, #CHAT, table.concat(missing, " "))) end
        if yes then done[#done + 1] = "chat registration" else wait[#wait + 1] = "chat registration (no ChatFrame1)" end
        if #M.chat.order >= ORDER_MAX then done[#done + 1] = "chat order" else wait[#wait + 1] = ("chat order (%d of %d chat lines; any chat line counts)"):format(#M.chat.order, ORDER_MAX) end
        if M.combat.done then done[#done + 1] = "combat" else wait[#wait + 1] = "combat (enter combat, then leave it)" end
        if #M.modifier.presses >= MOD_MAX then done[#done + 1] = "Shift" else wait[#wait + 1] = ("Shift (%d of %d key changes; press and release Shift)"):format(#M.modifier.presses, MOD_MAX) end
        local modes = {}
        for _, r in ipairs(items or {}) do modes[r.mode] = true end
        for _, m in ipairs({ "info", "request", "continue" }) do
            if modes[m] then done[#done + 1] = "item " .. m else wait[#wait + 1] = ("item %s (/ctp item <id>%s)"):format(m, m == "info" and "" or " " .. m) end
        end
        if CTProbeDB and CTProbeDB.measure and CTProbeDB.measure.tooltip then done[#done + 1] = "tooltip" else wait[#wait + 1] = "tooltip (/ctp tooltip scan)" end
        say("measure: done: " .. table.concat(done, ", "))
        say("measure: waiting for: " .. (#wait > 0 and table.concat(wait, "; ") or "nothing"))
        local early = rawget(_G, "CTEarlyDB")
        local last = type(early) == "table" and type(early.runs) == "table" and early.runs[#early.runs]
        if last then
            local fr = last.frames or {}
            say(("measure: !CTEarly: CheckThat global at ADDON_LOADED for the frame made before AceAddon's %s, after it %s; AceAddon's frame existed before %s"):format(
                tostring(fr.before and fr.before.global), tostring(fr.after and fr.after.global), tostring(last.fileScope and last.fileScope.aceFrame)))
        else say("measure: !CTEarly is not loaded (see tools/ctprobe/README.md for #286)") end
    end
end

-- /ctp harvest (#373): game data that is the same for every player, for the fake client's level 8 answers. It reads only: no
-- character, realm or money is stored. CTProbeDB.harvest = { build, maps = { [id] = { name, mapType, parent, instance, rect } },
-- spells = { [id] = { name, icon } }, items = { [id] = { name, quality, level, equipLoc, icon, classID, subClassID } } }. A map's rect is its world top, left, width and height from GetWorldPosFromMapPos at 0,0 and
-- 1,1. Items: see harvestItems. Spells are read a batch at a time on a timer so the game does not freeze; /ctp harvest status says how far it got.
local HARVEST_BATCH = 500
-- The harvest of this build: one from another build is dropped, so no entry is labelled with a build that did not read it.
local function harvestDB()
    CTProbeDB = CTProbeDB or {}
    local build = { GetBuildInfo() }
    local h = CTProbeDB.harvest
    if type(h) ~= "table" or type(h.build) ~= "table" or h.build[1] ~= build[1] or h.build[2] ~= build[2] then
        h = {}
        CTProbeDB.harvest = h
    end
    h.build = build
    return h
end
-- v18: a harvested row is kept as one string (JSON text, keys sorted) so the saved file holds one constant per row, not a table with fields.
-- The Python reader (tools/ct.py probe_harvest) reads it and still reads the tables v17 wrote. unpackRow(row) gives a table for either form.
local JSON_ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local JSON_UNESC = { n = "\n", r = "\r", t = "\t" }
local function packValue(v, depth)
    local ty = type(v)
    if ty == "number" then
        if v ~= v or v == math.huge or v == -math.huge then error("not finite") end
        return ("%.17g"):format(v)
    elseif ty == "boolean" then return tostring(v)
    elseif ty == "string" then return '"' .. (v:gsub('[%c"\\]', function(c) return JSON_ESC[c] or ("\\u%04x"):format(c:byte()) end)) .. '"'
    elseif ty == "table" and depth < 6 then
        local n, count = #v, 0
        for _ in pairs(v) do count = count + 1 end
        local out = {}
        if count == n then
            for i = 1, n do out[i] = packValue(v[i], depth + 1) end
            return n == 0 and "{}" or "[" .. table.concat(out, ",") .. "]"
        end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            local na, nb = type(a) == "number", type(b) == "number"
            if na ~= nb then return na end
            return a < b
        end)
        for i, k in ipairs(keys) do out[i] = packValue(tostring(k), 0) .. ":" .. packValue(v[k], depth + 1) end
        return "{" .. table.concat(out, ",") .. "}"
    end
    error("cannot pack a " .. ty)
end
local function packRow(row) -- the string for a row, or the row itself when it holds something that cannot be written as text
    local ok, s = pcall(packValue, row, 0)
    return ok and s or row
end
local function unpackRow(row)
    if type(row) ~= "string" then return row end
    local s, i = row, 1
    local read
    local function str()
        local out = {}
        i = i + 1
        while true do
            local c = s:sub(i, i)
            if c == "" then error("bad row") end
            if c == '"' then i = i + 1 return table.concat(out) end
            if c == "\\" then
                local n = s:sub(i + 1, i + 1)
                if n == "u" then out[#out + 1] = string.char(tonumber(s:sub(i + 2, i + 5), 16) % 256); i = i + 6
                else out[#out + 1] = JSON_UNESC[n] or n; i = i + 2 end
            else out[#out + 1] = c; i = i + 1 end
        end
    end
    local function skip(c) if s:sub(i, i) ~= c then error("bad row") end i = i + 1 end
    read = function()
        local c = s:sub(i, i)
        if c == '"' then return str()
        elseif c == "{" then
            local t = {}
            i = i + 1
            if s:sub(i, i) == "}" then i = i + 1 return t end
            while true do
                local k = str()
                skip(":")
                t[tonumber(k) or k] = read()
                local d = s:sub(i, i)
                i = i + 1
                if d == "}" then return t elseif d ~= "," then error("bad row") end
            end
        elseif c == "[" then
            local t = {}
            i = i + 1
            while true do
                t[#t + 1] = read()
                local d = s:sub(i, i)
                i = i + 1
                if d == "]" then return t elseif d ~= "," then error("bad row") end
            end
        elseif s:sub(i, i + 3) == "true" then i = i + 4 return true
        elseif s:sub(i, i + 4) == "false" then i = i + 5 return false end
        local num = s:match("^-?[%d%.eE+-]+", i)
        if not num then error("bad row") end
        i = i + #num
        return tonumber(num)
    end
    local ok, t = pcall(read)
    return ok and t or nil
end
ctNS.packRow, ctNS.unpackRow = packRow, unpackRow -- the tests read the rows through these
local spellRun = 0 -- the running spell scan; a new one stops the one before
local function vec(x, y)
    local v = CreateVector2D and CreateVector2D(x, y)
    return v or { x = x, y = y, GetXY = function(self) return self.x, self.y end }
end
local function harvestMaps()
    if not (C_Map and C_Map.GetMapInfo and C_Map.GetMapChildrenInfo) then say("harvest: this client has no C_Map") return end
    local h = harvestDB()
    h.maps = {}
    local n = 0
    local function add(id)
        if h.maps[id] then return end
        local info = C_Map.GetMapInfo(id)
        if not info then return end
        local m = { name = info.name, mapType = info.mapType, parent = info.parentMapID }
        if type(info.flags) == "number" then m.flags = info.flags end
        if type(info.areaID) == "number" then m.areaID = info.areaID end -- only when this client's map info carries one
        local okg, group = pcall(C_Map.GetMapGroupID, id)
        if okg and type(group) == "number" then
            m.group = group
            local okm, members = pcall(C_Map.GetMapGroupMembersInfo, group)
            for _, mem in ipairs(okm and type(members) == "table" and members or {}) do
                if type(mem) == "table" and mem.mapID == id and type(mem.relativeHeightIndex) == "number" then m.groupIndex = mem.relativeHeightIndex end
            end
        end
        local ok, inst, p0 = pcall(C_Map.GetWorldPosFromMapPos, id, vec(0, 0))
        local ok2, _, p1 = pcall(C_Map.GetWorldPosFromMapPos, id, vec(1, 1))
        if ok and ok2 and p0 and p1 then
            local top, left = p0:GetXY()
            local bottom, right = p1:GetXY()
            m.instance, m.rect = inst, { top, left, left - right, top - bottom }
        end
        h.maps[id] = m
        n = n + 1
        for _, c in ipairs(C_Map.GetMapChildrenInfo(id) or {}) do add(c.mapID) end
    end
    for _, root in ipairs({ 946, 947 }) do add(root) end
    say(("harvest: %d maps. /reload to save them"):format(n))
end
local HARVEST_MAX_ID = 1000000
local function harvestRange(first, last) -- positive whole ids up to HARVEST_MAX_ID, first <= last; nil otherwise
    first, last = tonumber(first), tonumber(last)
    if not (first and last and first >= 1 and last >= first and last <= HARVEST_MAX_ID and first % 1 == 0 and last % 1 == 0) then return nil end
    return first, last
end
local function harvestSpells(first, last, onDone)
    first, last = harvestRange(first, last)
    if not first then say("harvest: write the spell id range, such as /ctp harvest spells 1 60000") return end
    local h = harvestDB()
    h.spells = h.spells or {}
    spellRun = spellRun + 1
    local run = spellRun
    local name = C_Spell and C_Spell.GetSpellName or function(id) return (GetSpellInfo(id)) end
    local icon = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture or function(id) return select(3, GetSpellInfo(id)) end
    local id, found = first, 0
    local function batch()
        if run ~= spellRun then return end -- a newer scan took over
        local stop = math.min(id + HARVEST_BATCH - 1, last)
        for s = id, stop do
            local ok, n = pcall(name, s)
            if ok and type(n) == "string" and n ~= "" then
                local ok2, ic = pcall(icon, s)
                h.spells[s] = packRow({ name = n, icon = ok2 and ic or nil })
                found = found + 1
            else h.spells[s] = nil end -- an id the client no longer has drops its old entry
        end
        id = stop + 1
        h.spellsNext = id <= last and id or nil
        if id <= last then C_Timer.After(0, batch) else say(("harvest: spells %d to %d done, %d found. /reload to save them"):format(first, last, found)); if onDone then onDone() end end
    end
    batch()
end
-- /ctp harvest items <first> <last>: per item id, only what is the same for every player: name, quality, item level, equip location, icon file
-- and class and subclass ids, in h.items[id]. An id the client does not cache is asked for with C_Item.RequestLoadItemDataByID and read when
-- ITEM_DATA_LOAD_RESULT (or GET_ITEM_INFO_RECEIVED where a client sends that) names it. Batches of ITEM_BATCH ids run on a timer; after the
-- last one the scan waits until nothing is pending or 3 s pass without an answer. h.itemsNext says where a stopped scan stands.
local ITEM_BATCH = 300
local itemRun = 0
local itemEvents
-- v18: how many item data requests one frame makes, and how many may wait for an answer. Forever (a v17 run crashed the game there, most likely
-- from a flood of item data requests) asks for few at a time; Era keeps its old pace (nil: no limit).
local function itemPace()
    local _, _, _, toc = GetBuildInfo()
    -- 100 a frame with up to 1,000 waiting: 20 and 100 made a part very slow, and since only ids the client knows are asked for and a
    -- crash loses one part at most, the stricter guard is not needed.
    if (tonumber(toc) or 0) >= 16000 then return 100, 1000 end
end
local itemPending = {} -- id -> true, for the running scan
local function plainNumbers(t) -- a table of field name = number, copied
    local out, n = {}, 0
    for k, v in pairs(type(t) == "table" and t or {}) do
        if type(k) == "string" and k:find("^[A-Z][A-Z0-9_]*$") and type(v) == "number" and v == v and n < 60 then out[k] = v; n = n + 1 end
    end
    return next(out) and out or nil
end
local function itemInfo(id, instantOnly)
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    local inst = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local r = pack(pcall(get, id))
    local name = r[2]
    if not (r[1] and type(name) == "string" and name ~= "") then return nil end
    local e = { name = name, quality = r[4], level = r[5], equipLoc = r[10], icon = r[11], bindType = type(r[15]) == "number" and r[15] or nil }
    local nils = {}
    for p = 2, r.n do if r[p] == nil then nils[#nils + 1] = p - 1 end end
    if type(r[9]) == "number" and r[9] > 0 and r[9] % 1 == 0 then e.maxStack = r[9] end -- GetItemInfo return 8 after pcall
    -- The pcall status precedes the static item returns. Keep zero, false and empty text.
    e.minLevel, e.sellPrice, e.expansionID, e.setID = r[6], r[12], r[16], r[17]
    if type(r[18]) == "boolean" then e.isCraftingReagent = r[18] end
    if type(r[19]) == "string" then e.itemDescription = r[19] end
    e.nReturns = r.n - 1 -- v17: how many values the client returns, and which of them are nil
    if #nils > 0 then e.nilReturns = nils end
    if inst then
        local ok2, _, _, _, _, iconI, classID, subClassID = pcall(inst, id)
        if ok2 then e.icon = e.icon or iconI; e.classID = classID; e.subClassID = subClassID end
    end
    -- v17: static fields only, read by item id. Never an owner, a GUID, a unique or suffix id, a random enchant, or a bound or locked state.
    e.family = try("C_Item.GetItemFamily", id) or try("GetItemFamily", id)
    e.stats = plainNumbers(try("C_Item.GetItemStats", "item:" .. id) or try("GetItemStats", "item:" .. id))
    local spellName, spellID = try("C_Item.GetItemSpell", id)
    if spellName == nil and spellID == nil then spellName, spellID = try("GetItemSpell", id) end
    e.spellName, e.spellID = spellName, spellID
    local usable, noMana = try("C_Item.IsUsableItem", id)
    if usable == nil then usable, noMana = try("IsUsableItem", id) end
    e.usable, e.noMana = usable, noMana -- what the idle character at the probe's login can use
    e.set = try("C_Item.GetItemSetInfo", id) or try("GetItemSetInfo", id)
    e.isKeystone = try("C_Item.IsItemKeystoneByID", id)
    return e
end
-- An id the client knows by GetItemInfoInstant only (no name yet): the seven values, kept apart in h.itemsInstant.
local function itemInstant(id)
    local r = pack(try(C_Item and C_Item.GetItemInfoInstant and "C_Item.GetItemInfoInstant" or "GetItemInfoInstant", id))
    if type(r[1]) ~= "number" then return nil end
    local e = {}
    for p = 1, math.min(r.n, 7) do
        local v = r[p]
        if type(v) == "number" or type(v) == "string" and #v <= 80 then e[p] = v end
    end
    return { n = math.min(r.n, 7), v = e }
end
local function harvestItems(first, last, onDone)
    first, last = harvestRange(first, last)
    if not first then say("harvest: write the item id range, such as /ctp harvest items 1 60000") return end
    local h = harvestDB()
    h.items = h.items or {}
    ctNS.harvestingItems = true
    itemRun = itemRun + 1
    local run = itemRun
    itemPending = {}
    local found, id, idle = 0, first, 0
    local pendingN, waited, lastN = 0, 0, 0
    local late, lateN = {}, 0 -- ids that did not answer in time: they no longer hold the wait back, but a late answer is still taken
    local perFrame, maxPending = itemPace()
    local function pend(i) if not itemPending[i] then itemPending[i] = true; pendingN = pendingN + 1 end end
    local function unpend(i)
        if itemPending[i] then itemPending[i] = nil; pendingN = pendingN - 1
        elseif late[i] then late[i] = nil; lateN = lateN - 1 end
    end
    if not itemEvents then
        itemEvents = CreateFrame("Frame")
        for _, ev in ipairs({ "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED" }) do pcall(itemEvents.RegisterEvent, itemEvents, ev) end
    end
    itemEvents:SetScript("OnEvent", function(_, ev, got, success)
        if (itemPending[got] or late[got]) and run == itemRun then
            if ev == "ITEM_DATA_LOAD_RESULT" and success == false then unpend(got); h.items[got] = nil; idle = 0 return end -- the client says there is no such item
            local e = itemInfo(got)
            if e then h.items[got] = packRow(e); found = found + 1; unpend(got); idle = 0; if h.itemsInstant then h.itemsInstant[got] = nil end end
        end
    end)
    local request = C_Item and C_Item.RequestLoadItemDataByID
    local function finish()
        ctNS.harvestingItems = nil
        itemEvents:SetScript("OnEvent", nil)
        local silent = pendingN + lateN -- no answer in time: an old row stays, it is not proof the item is gone
        itemPending = {}
        h.itemsNext = nil
        say(("harvest: items %d to %d done, %d found%s. /reload to save them"):format(first, last, found, silent > 0 and (", " .. silent .. " did not answer in time") or ""))
        if onDone then onDone() end
    end
    local function settle()
        if run ~= itemRun then return end
        if pendingN + lateN == 0 or idle >= 3 then finish() return end
        idle = idle + 1
        C_Timer.After(1, settle)
    end
    local function batch()
        if run ~= itemRun then return end -- a newer scan took over
        -- v18, Forever: wait until the answers to the requests so far have come back before the next burst. Answers that stay away for 3 s
        -- stop holding the scan back (an id the client never answers for), so the scan cannot stall; a late answer is still taken.
        if maxPending and pendingN >= maxPending then
            if pendingN < lastN then waited = 0 end
            lastN = pendingN
            waited = waited + 1
            if waited >= 15 then
                for k in pairs(itemPending) do late[k] = true; lateN = lateN + 1 end
                itemPending = {}; pendingN = 0; waited = 0
            else C_Timer.After(0.2, batch) return end
        end
        waited = 0
        local stop = math.min(id + ITEM_BATCH - 1, last)
        local asked = 0
        local room = perFrame and maxPending and math.min(perFrame, maxPending - pendingN) or perFrame -- never past the cap
        for i = id, stop do
            local e = itemInfo(i)
            if e then h.items[i] = packRow(e); found = found + 1
            else
                local ins = itemInstant(i)
                h.itemsInstant = h.itemsInstant or {}
                h.itemsInstant[i] = ins and packRow(ins) -- nil drops an old row
                -- Only an id the client's own item data knows (GetItemInfoInstant answers) is asked of the server: an id that does not exist
                -- never answers, and asking for every one made the scan wait out each burst (very slow on Forever).
                if request and ins then
                    pcall(request, i)
                    pend(i)
                    asked = asked + 1
                end
            end
            if perFrame and asked >= room then stop = i; break end
        end
        id = stop + 1
        h.itemsNext = id <= last and id or nil
        if id <= last then C_Timer.After(0, batch) else settle() end
    end
    batch()
end
local harvestAtlases, harvestTraits, harvestItemClasses, harvestSpellFlags -- v17, defined with /ctp collect below
local function harvest(arg)
    local what, a, b = (arg or ""):match("^(%S*)%s*(%S*)%s*(%S*)")
    if what == "maps" then harvestMaps()
    elseif what == "atlases" then harvestAtlases()
    elseif what == "traits" then harvestTraits()
    elseif what == "itemclasses" then harvestItemClasses()
    elseif what == "spellflags" then harvestSpellFlags(a, b)
    elseif what == "spells" then harvestSpells(a, b)
    elseif what == "items" then harvestItems(a, b)
    elseif what == "status" then
        local h = CTProbeDB and CTProbeDB.harvest or {}
        local nm, ns, ni = 0, 0, 0
        for _ in pairs(h.maps or {}) do nm = nm + 1 end
        for _ in pairs(h.spells or {}) do ns = ns + 1 end
        for _ in pairs(h.items or {}) do ni = ni + 1 end
        local running = spellRun > 0 and h.spellsNext -- spellsNext from a session before a /reload is not a running scan
        local extra = {}
        for _, k in ipairs({ "atlases", "spellflags", "itemsInstant" }) do local n = 0; for _ in pairs(h[k] or {}) do n = n + 1 end; extra[#extra + 1] = ("%d %s"):format(n, k) end
        say(("harvest: %s, traits %s, item classes %s"):format(table.concat(extra, ", "), tostring(h.traits ~= nil), tostring(h.itemclasses ~= nil)))
        say(("harvest: %d maps, %d spells, %d items%s"):format(nm, ns, ni, running and (", spells still running at " .. h.spellsNext) or (h.spellsNext and (", a scan stopped at " .. h.spellsNext) or "") .. (h.itemsNext and (", an item scan stopped at " .. h.itemsNext) or "")))
    else say("harvest: /ctp harvest maps, spells <first> <last>, items <first> <last>, spellflags <first> <last>, atlases, traits, itemclasses, status") end
end

-- /ctp shapes (v15): what the most-used undocumented read-only functions return, by shape only. The names are the top of the
-- corpus ranking of calls the fake client does not document; each is a Get, Is, Has, Can, Unit or Num read that acts on nothing.
-- Each is called in pcall with a few fixed argument lists, and CTProbeDB.shapes[build][name][template] = { n = count, t = { type per
-- position } } keeps only the count and the Lua type of each return (a boolean as "true" or "false", a missing one as "nil"): never a
-- string, number, link or name, so nothing personal is saved. A call that raised stores { err = true } with no message. The calls are
-- spread over frames so the game does not stop the script. ct.py shapes turns the saved table into tools/clients/measured-shapes.json.
local SHAPE_NAMES = [[
GetInventoryItemLink GetInventoryItemID GetInventoryItemTexture GetShapeshiftFormInfo
GetSpecializationInfoByID GetPartyAssignment GetLootSlotLink GetPetActionInfo GetQuestLogItemLink
GetNumQuestLeaderBoards GetNumShapeshiftForms GetShapeshiftForm GetRaidRosterInfo GetSpecializationRole
GetQuestItemLink GetAchievementInfo GetClassInfo GetText GetQuestLogLeaderBoard GetNumClasses
GetNumGuildMembers GetActiveTitle GetNumQuestChoices GetNumAvailableQuests GetNumActiveQuests
GetInventoryItemQuality GetCurrentKeyBoardFocus GetChannelName GetShapeshiftFormID GetNumSpecializations
GetPetActionCooldown GetLootSlotInfo GetGuildRosterInfo GetBattlefieldStatus GetAchievementNumCriteria
GetAchievementCriteriaInfo GetQuestID GetLootRollItemInfo GetChannelList GetFlyoutSlotInfo GetFlyoutInfo
UnitAura GetQuestLogTitle GetMoney GetCombatRatingBonus GetNumMacros GetNumBindings GetInventoryItemDurability
GetInboxHeaderInfo GetBinding GetAvailableTitle GetAvailableQuestInfo GetArenaOpponentSpec HasPetUI
GetReadyCheckStatus UnitClassification GetWeaponEnchantInfo GetSpellCritChance GetSpellBonusHealing
GetSpellBonusDamage GetCritChance GetMacroSpell IsSpellKnownOrOverridesKnown GetShapeshiftFormCooldown
HasNewMail GetNumArenaOpponentSpecs UnitRangedDamage UnitAttackPower IsSpellInRange GetUnitSpeed
GetRangedCritChance GetPlayerFacing GetInventorySlotInfo IsActiveBattlefieldArena GetRepairAllCost
GetQuestLink GetNumBattlefieldScores GetLootRollTimeLeft GetLootRollItemLink GetInboxNumItems
GetBattlefieldPortExpiration GetAverageItemLevel GetAchievementLink CanMerchantRepair UnitStat
UnitRangedAttackPower UnitAttackSpeed GetTalentInfo GetRuneCooldown GetParryChance GetNumQuestLogEntries
GetManaRegen GetItemCount GetDodgeChance GetComboPoints GetBlockChance IsQuestCompletable GetProfessions
GetProfessionInfo GetNumGuildBankTabs GetLootSlotType GetInventoryItemCooldown GetInventoryItemCount
UnitIsTapDenied UnitIsFeignDeath UnitInVehicle UnitHasVehicleUI UnitDefense UnitBuff UnitArmor IsItemInRange
IsFlying GetSpellHitModifier GetHitModifier GetCombatRating GetArmorPenetration GetActiveTalentGroup
GetGuildBankItemInfo GetTalentInfoByID GetSpellBaseCooldown GetPetActionSlotUsable GetNumLanguages
GetLanguageByIndex GetLFGQueueStats GetInboxItem GetFramesRegisteredForEvent CanGuildBankRepair
UnitHasIncomingResurrection GetPetExperience IsMounted IsMetaKeyDown GetSpellSubtext GetSpellPowerCost
GetSpellLink GetSpellCharges GetQuestLogSelection GetNumTalents GetNumQuestWatches GetItemInfoInstant GetHaste
GetCoinTextureString IsGuildMember GetTalentLink GetQuestLogSpecialItemInfo GetQuestItemInfo
GetMerchantItemCostItem GetGuildBankTabInfo GetGuildBankItemLink GetCurrentGuildBankTab GetCategoryList
]]
local SHAPE_PER_FRAME = 10
local shapeRun -- the frame of the running scan, nil when none runs
local function shapeJobs(name)
    local jobs = {}
    local function add(key, ...) jobs[#jobs + 1] = { key = key, args = pack(...) } end
    add("")
    add("player", "player")
    add("target", "target")
    add("1", 1)
    -- Forever crashes the client on a lone index 0 (GetCombatRatingBonus(0), #424): no lone 0 there, except bag 0
    if (tonumber((select(4, GetBuildInfo()))) or 0) < 16000 or name:find("Container", 1, true) or name:find("Bag", 1, true) then add("0", 0) end
    add("1,1", 1, 1)
    if name:find("Inventory", 1, true) then -- equipment slots 1 to 19, alone and after a unit
        for slot = 1, 19 do add("slot:" .. slot, slot); add("player,slot:" .. slot, "player", slot) end
    end
    if name:find("Container", 1, true) or name:find("Bag", 1, true) then add("bag:0,1", 0, 1) end
    return jobs
end
local function shapeOf(...)
    local n = select("#", ...)
    local t = {}
    for i = 1, n do
        local v = select(i, ...)
        local ty = type(v)
        t[i] = ty == "boolean" and tostring(v) or ty
    end
    return { n = n, t = t }
end
local function shapes(onDone, names, merge) -- names: only these (v19, Forever parts); merge adds to this build's shapes
    if shapeRun then say("shapes: a run is still going, " .. shapeRun.left .. " calls left") return end
    CTProbeDB = CTProbeDB or {}
    local v, b, _, toc = GetBuildInfo()
    local key = tostring(v) .. "." .. tostring(b)
    CTProbeDB.shapes = CTProbeDB.shapes or {}
    CTProbeDB.shapesInfo = CTProbeDB.shapesInfo or {}
    -- Keep queued names out of the saved completion list until the part finishes.
    local db, info = {}, { toc = toc }
    if merge then
        for name, rows in pairs(CTProbeDB.shapes[key] or {}) do db[name] = rows end
    end
    local queue, funcs = {}, 0
    local only
    if names then only = {}; for _, n in ipairs(names) do only[n] = true end end
    for name in SHAPE_NAMES:gmatch("%S+") do -- fixed: no global can change which functions are called
        if type(_G[name]) == "function" and (not only or only[name]) then
            funcs = funcs + 1
            db[name] = {}
            for _, j in ipairs(shapeJobs(name)) do queue[#queue + 1] = { name = name, key = j.key, args = j.args } end
        end
    end
    local f = CreateFrame("Frame")
    local i = 0
    shapeRun = { left = #queue }
    f:SetScript("OnUpdate", function(self)
        for _ = 1, SHAPE_PER_FRAME do
            i = i + 1
            local job = queue[i]
            if not job then
                self:SetScript("OnUpdate", nil)
                CTProbeDB.shapes[key], CTProbeDB.shapesInfo[key] = db, info
                shapeRun = nil
                say(("shapes: %d functions recorded; /reload to save"):format(funcs))
                if onDone then onDone() end
                return
            end
            local crashName, crashArgs = job.name, job.key -- a game crash dump lists the locals of this frame: it names the call
            local r = pack(pcall(_G[crashName], unpack(job.args, 1, job.args.n)))
            db[job.name][job.key] = r[1] and shapeOf(unpack(r, 2, r.n)) or { err = true }
            shapeRun.left = #queue - i
        end
    end)
end

-- /ctp values (v16): what the read-only game functions the fake client still answers with typed or chosen values return on this
-- character, so the fake client can answer with a measured value (tests/harness.lua, installedFrom "measured-values"). The names
-- are the fixed list below, local so no global can change which functions run: the corpus's most-used Get, Is, Has, Can, Num and Unit
-- reads (three or more addon families), none that acts on anything. Each is called in pcall with a few fixed argument lists
-- (templates: the key is the argument list, "" for none: unit tokens, small numbers, ids from VALUE_SPELLS, VALUE_ITEMS and VALUE_MAPS, CVar names from
-- VALUE_CVARS, and "guid:<unit>" for a GUID). CTProbeDB.values[build][name][template] = { n = count, v = { [i] = value } }, spread
-- over frames. PRIVACY: a number (finite), a boolean or nil is kept; a table of those is kept to three levels. A string is kept only
-- when it is a GUID (written as the placeholder "Player-0-00000000"), an enum-like token, a colour code, a file path of the game
-- (Interface, Fonts, Sound, Textures), a game string (the value of a global string, a class name, a name from the harvest in
-- CTProbeDB.harvest) and not the name of a unit in use, the realm, the guild or the BattleTag. Every other string is stored as
-- { redacted = true, len = n }. A table key must look like a field name (lower case first, or an enum token), else the entry is
-- dropped. A function, a userdata or a table that does not fit makes the template { err = true }. ct.py values re-checks it all.
local VALUE_NAMES = [[
C_ActionBar.GetActionChargeDuration C_ActionBar.GetActionCharges C_ActionBar.GetActionCooldown
C_ActionBar.GetActionCooldownDuration C_ActionBar.GetActionDisplayCount
C_ActionBar.GetActionLossOfControlCooldownDuration C_ActionBar.GetActionLossOfControlCooldownInfo
C_ActionBar.GetActionTexture C_ActionBar.HasAction C_ActionBar.IsActionInRange C_ActionBar.IsAssistedCombatAction
C_AddOns.DoesAddOnExist C_AddOns.GetAddOnEnableState C_AddOns.GetAddOnInfo C_AddOns.GetNumAddOns
C_AddOns.IsAddOnLoadOnDemand C_ArtifactUI.IsEquippedArtifactDisabled C_AssistedCombat.GetNextCastSpell
C_AzeriteItem.FindActiveAzeriteItem C_AzeriteItem.GetAzeriteItemXPInfo C_AzeriteItem.GetPowerLevel
C_AzeriteItem.IsAzeriteItemAtMaxLevel C_AzeriteItem.IsAzeriteItemEnabled C_CVar.GetCVar C_CVar.GetCVarBitfield
C_CVar.GetCVarBool C_CVar.GetCVarDefault C_CVar.GetCVarInfo C_ChallengeMode.GetActiveChallengeMapID
C_ChallengeMode.GetActiveKeystoneInfo C_ChallengeMode.GetAffixInfo C_ChallengeMode.GetDungeonScoreRarityColor
C_ChallengeMode.GetMapTable C_ChallengeMode.GetMapUIInfo C_ChallengeMode.GetOverallDungeonScore
C_ChallengeMode.GetSlottedKeystoneInfo C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor
C_ChallengeMode.HasSlottedKeystone C_ChallengeMode.IsChallengeModeActive C_ClassColor.GetClassColor
C_ClassTalents.GetActiveConfigID C_ClassTalents.GetConfigIDsBySpecID C_ClassTalents.GetLastSelectedSavedConfigID
C_Container.GetContainerItemCooldown C_Container.GetContainerItemID C_Container.GetContainerItemInfo
C_Container.GetContainerItemLink C_Container.GetContainerItemQuestInfo C_Container.GetContainerNumFreeSlots
C_Container.GetContainerNumSlots C_Container.GetItemCooldown C_ContentTracking.GetTrackedIDs
C_CooldownViewer.GetCooldownViewerCooldownInfo C_CooldownViewer.IsCooldownViewerAvailable C_CreatureInfo.GetClassInfo
C_CreatureInfo.GetRaceInfo C_CurrencyInfo.GetCoinTextureString C_CurrencyInfo.GetCurrencyInfo
C_DateAndTime.GetCurrentCalendarTime C_DateAndTime.GetSecondsUntilDailyReset C_EditMode.GetLayouts
C_EncounterJournal.GetSectionInfo C_EncounterTimeline.GetEventInfo C_EncounterTimeline.GetEventList
C_EncounterTimeline.GetEventState C_EncounterTimeline.GetEventTimeRemaining C_EncounterTimeline.GetViewType
C_EncounterTimeline.HasActiveEvents C_EncounterTimeline.IsFeatureAvailable C_Engraving.GetRuneForEquipmentSlot
C_Engraving.IsEngravingEnabled C_EquipmentSet.GetEquipmentSetIDs C_EquipmentSet.GetEquipmentSetInfo
C_EventUtils.IsEventValid C_GameRules.IsGameRuleActive C_GameRules.IsHardcoreActive C_GossipInfo.GetActiveQuests
C_GossipInfo.GetAvailableQuests C_GossipInfo.GetFriendshipReputation C_GossipInfo.GetNumActiveQuests
C_GossipInfo.GetNumAvailableQuests C_GossipInfo.GetOptions C_HouseEditor.IsHouseEditorActive
C_IncomingSummon.HasIncomingSummon C_InputInterfaceStyle.GetCurrentStyle C_InstanceEncounter.IsEncounterInProgress
C_InstanceEncounter.IsEncounterSuppressingRelease C_Item.CanScrapItem C_Item.DoesItemExist C_Item.DoesItemExistByID
C_Item.GetCurrentItemLevel C_Item.GetDetailedItemLevelInfo C_Item.GetItemClassInfo C_Item.GetItemCooldown
C_Item.GetItemCount C_Item.GetItemFamily C_Item.GetItemGem C_Item.GetItemIDByGUID C_Item.GetItemIDForItemInfo
C_Item.GetItemIcon C_Item.GetItemIconByID C_Item.GetItemInfo C_Item.GetItemInfoInstant C_Item.GetItemLink
C_Item.GetItemLinkByGUID C_Item.GetItemNameByID C_Item.GetItemQualityByID C_Item.GetItemQualityColor
C_Item.GetItemSetInfo C_Item.GetItemSpell C_Item.GetItemStats C_Item.GetItemSubClassInfo C_Item.IsBound
C_Item.IsBoundToAccountUntilEquip C_Item.IsConsumableItem C_Item.IsCosmeticItem C_Item.IsCurrentItem
C_Item.IsEquippableItem C_Item.IsEquippedItem C_Item.IsItemInRange C_Item.IsItemKeystoneByID C_Item.IsLocked
C_Item.IsUsableItem C_LFGList.GetActivityInfoTable C_LFGList.GetSearchResultInfo C_LootHistory.GetItem
C_LootHistory.GetNumItems C_LootHistory.GetPlayerInfo C_LossOfControl.GetActiveLossOfControlData
C_LossOfControl.GetActiveLossOfControlDataCount C_Map.CanSetUserWaypointOnMap C_Map.GetAreaInfo
C_Map.GetBestMapForUnit C_Map.GetMapArtLayers C_Map.GetMapChildrenInfo C_Map.GetMapGroupID
C_Map.GetMapGroupMembersInfo C_Map.GetMapInfo C_Map.GetMapRectOnMap C_Map.GetMapWorldSize C_Map.GetPlayerMapPosition
C_Map.GetWorldPosFromMapPos C_MapExplorationInfo.GetExploredMapTextures C_Minimap.GetNumTrackingTypes
C_Minimap.GetTrackingInfo C_Minimap.GetViewRadius C_MountJournal.GetMountInfoByID
C_MythicPlus.GetOwnedKeystoneChallengeMapID C_MythicPlus.GetOwnedKeystoneLevel C_NamePlate.GetNamePlateForUnit
C_NamePlate.GetNamePlates C_PartyInfo.GetLootMethod C_PetBattles.IsInBattle C_PetInfo.GetPetFoodTypes
C_PetInfo.GetPetHappiness C_PlayerInfo.GetContentDifficultyCreatureForPlayer
C_PlayerInfo.GetContentDifficultyQuestForPlayer C_PlayerInfo.GetPlayerMythicPlusRatingSummary C_PvP.GetScoreInfo
C_PvP.GetZonePVPInfo C_PvP.IsWarModeDesired C_QuestLog.GetAllCompletedQuestIDs C_QuestLog.GetInfo
C_QuestLog.GetLogIndexForQuestID C_QuestLog.GetMaxNumQuestsCanAccept C_QuestLog.GetNextWaypointText
C_QuestLog.GetNumQuestLogEntries C_QuestLog.GetQuestInfo C_QuestLog.GetQuestObjectives C_QuestLog.GetQuestTagInfo
C_QuestLog.GetQuestWatchType C_QuestLog.GetSelectedQuest C_QuestLog.GetTitleForQuestID C_QuestLog.IsComplete
C_QuestLog.IsFailed C_QuestLog.IsOnQuest C_QuestLog.IsPushableQuest C_QuestLog.IsQuestFlaggedCompleted
C_Reputation.GetFactionDataByID C_Reputation.GetGuildFactionData C_Reputation.GetWatchedFactionData
C_RestrictedActions.IsAddOnRestrictionActive C_Scenario.GetStepInfo C_ScenarioInfo.GetCriteriaInfo
C_Seasons.GetActiveSeason C_Seasons.HasActiveSeason C_Secrets.CanCompareUnitTokens C_Secrets.GetSpellAuraSecrecy
C_Secrets.HasSecretRestrictions C_Secrets.ShouldAurasBeSecret C_Secrets.ShouldCooldownsBeSecret
C_Secrets.ShouldUnitIdentityBeSecret C_SpecializationInfo.GetActiveSpecGroup
C_SpecializationInfo.GetAllSelectedPvpTalentIDs C_SpecializationInfo.GetInspectSpecialization
C_SpecializationInfo.GetNumSpecializationsForClassID C_SpecializationInfo.GetPvpTalentSlotInfo
C_SpecializationInfo.GetSpecialization C_SpecializationInfo.GetSpecializationInfo C_SpecializationInfo.GetTalentInfo
C_Spell.DoesSpellExist C_Spell.GetOverrideSpell C_Spell.GetSchoolString C_Spell.GetSpellCastCount
C_Spell.GetSpellChargeDuration C_Spell.GetSpellCharges C_Spell.GetSpellCooldown C_Spell.GetSpellDescription
C_Spell.GetSpellIDForSpellIdentifier C_Spell.GetSpellInfo C_Spell.GetSpellLink
C_Spell.GetSpellLossOfControlCooldownInfo C_Spell.GetSpellMaxCumulativeAuraApplications C_Spell.GetSpellName
C_Spell.GetSpellPowerCost C_Spell.GetSpellSubtext C_Spell.GetSpellTexture C_Spell.IsAutoRepeatSpell
C_Spell.IsCurrentSpell C_Spell.IsSpellDataCached C_Spell.IsSpellHarmful C_Spell.IsSpellHelpful
C_Spell.IsSpellImportant C_Spell.IsSpellInRange C_Spell.IsSpellPassive C_Spell.IsSpellUsable
C_SpellActivationOverlay.IsSpellOverlayed C_SpellBook.FindSpellBookSlotForSpell C_SpellBook.GetNumSpellBookSkillLines
C_SpellBook.GetSpellBookItemInfo C_SpellBook.GetSpellBookItemName C_SpellBook.GetSpellBookItemTexture
C_SpellBook.GetSpellBookItemType C_SpellBook.GetSpellBookSkillLineInfo C_SpellBook.HasPetSpells
C_SpellBook.IsSpellInSpellBook C_SpellBook.IsSpellKnown C_SpellBook.IsSpellKnownOrInSpellBook C_StorePublic.IsEnabled
C_Texture.GetAtlasInfo C_TooltipInfo.GetHyperlink C_TooltipInfo.GetUnit C_ToyBox.GetToyInfo C_Traits.GetConfigInfo
C_Traits.GetDefinitionInfo C_Traits.GetEntryInfo C_Traits.GetGroupCurrencyInfo C_Traits.GetGroupDisplayInfoByTreeID
C_Traits.GetNodeInfo C_Traits.GetTreeInfo C_Traits.GetTreeNodes C_UIFileAsset.IsKnownFile
C_UnitAuras.GetAuraDataByAuraInstanceID C_UnitAuras.GetAuraDataByIndex C_UnitAuras.GetAuraDataBySlot
C_UnitAuras.GetAuraDataBySpellName C_UnitAuras.GetAuraDispelTypeColor C_UnitAuras.GetAuraDuration
C_UnitAuras.GetAuraSlots C_UnitAuras.GetBuffDataByIndex C_UnitAuras.GetDebuffDataByIndex
C_UnitAuras.GetPlayerAuraBySpellID C_UnitAuras.GetUnitAuraBySpellID C_UnitAuras.GetUnitAuras
C_UnitAuras.IsAuraFilteredOutByInstanceID C_XMLUtil.GetTemplateInfo CanExitVehicle CanInspect ConsoleGetAllCommands CanMerchantRepair
DoesTemplateExist FindSpellBookSlotBySpellID GetAchievementCriteriaInfo GetAchievementInfo GetAchievementLink
GetAchievementNumCriteria GetActionCharges GetActionCooldown GetActionInfo GetActionLossOfControlCooldown
GetActiveQuestID GetActiveTalentGroup GetActiveTitle GetArenaOpponentSpec GetArmorPenetration GetAvailableQuestInfo
GetAvailableTitle GetAverageItemLevel GetBattlefieldPortExpiration GetBattlefieldScore GetBattlefieldStatus
GetBindLocation GetBinding GetBindingAction GetBindingFromClick GetBindingKey GetBindingName GetBindingText
GetBlockChance GetCVar GetCVarBool GetCVarDefault GetClassInfo GetCoinTextureString GetCombatRating
GetCombatRatingBonus GetComboPoints GetCraftDisplaySkillLine GetCraftInfo GetCraftItemLink GetCraftNumReagents
GetCraftReagentInfo GetCraftReagentItemLink GetCritChance GetCurrentBindingSet GetCurrentCombatTextEventInfo
GetCurrentKeyBoardFocus GetCursorInfo GetDetailedItemLevelInfo GetDifficultyColor GetDifficultyInfo GetDodgeChance
GetExpansionLevel GetExpertise GetExpertisePercent GetFactionInfo GetFactionInfoByID GetFileIDFromPath GetFlyoutInfo
GetFlyoutSlotInfo GetFramerate GetGameTime GetGroupPreviewTalentPointsSpent GetGuildBankItemInfo GetHaste
GetHitModifier GetInspectSpecialization GetInstanceInfo GetInventoryItemCooldown GetInventoryItemCount
GetInventoryItemDurability GetInventoryItemID GetInventoryItemLink GetInventoryItemQuality GetInventoryItemTexture
GetInventorySlotInfo GetItemCount GetItemIcon GetItemInfoInstant GetItemQualityColor GetItemStats GetLifesteal
GetLooseMacroIcons GetLooseMacroItemIcons GetLootRollItemInfo GetLootRollItemLink GetLootRollTimeLeft GetLootSlotInfo
GetLootSlotLink GetLootSlotType GetLootSpecialization GetMacroIcons GetMacroItemIcons GetMacroSpell GetManaRegen
GetMasteryEffect GetMaxLevelForExpansionLevel GetMaxLevelForPlayerExpansion GetMaxPlayerLevel GetMeleeHaste
GetMinimapZoneText GetMirrorTimerInfo GetMirrorTimerProgress GetModifiedClick GetMouseFoci GetNetStats
GetNumActiveQuests GetNumArenaOpponentSpecs GetNumAvailableQuests GetNumBattlefieldScores GetNumBindings GetNumClasses
GetNumCrafts GetNumGroupMembers GetNumGuildBankTabs GetNumGuildMembers GetNumLootItems GetNumMacros GetNumQuestChoices
GetNumQuestLeaderBoards GetNumQuestLogEntries GetNumQuestWatches GetNumShapeshiftForms GetNumSkillLines
GetNumSpecGroups GetNumSpecializations GetNumSpellTabs GetNumSubgroupMembers GetNumTalentGroups GetNumTalentTabs
GetNumTalents GetNumTradeSkills GetParryChance GetPartyAssignment GetPetActionCooldown GetPetActionInfo
GetPetExperience GetPhysicalScreenSize GetPlayerFacing GetPlayerInfoByGUID GetPowerRegen GetPrimaryTalentTree
GetProfessionInfo GetProfessions GetPvpTalentInfoByID GetQuestID GetQuestIndexForWatch GetQuestItemInfo
GetQuestItemLink GetQuestLink GetQuestLogIndexByID GetQuestLogItemLink GetQuestLogLeaderBoard GetQuestLogRewardMoney
GetQuestLogRewardXP GetQuestLogSelection GetQuestLogSpecialItemInfo GetQuestLogTitle GetQuestProgressBarPercent
GetQuestsCompleted GetRaidTargetIndex GetRangedCritChance GetRangedHaste GetReadyCheckStatus GetRealZoneText
GetRepairAllCost GetRestState GetRuneCooldown GetRuneType GetScreenHeight GetScreenWidth GetServerTime
GetShapeshiftForm GetShapeshiftFormCooldown GetShapeshiftFormID GetShapeshiftFormInfo GetShieldBlock GetSkillLineInfo
GetSpecializationInfoByID GetSpecializationInfoForClassID GetSpecializationRole GetSpellBaseCooldown
GetSpellBonusDamage GetSpellBonusHealing GetSpellBookItemInfo GetSpellBookItemName GetSpellBookItemTexture
GetSpellCharges GetSpellCooldown GetSpellCount GetSpellCritChance GetSpellHitModifier GetSpellInfo GetSpellLink
GetSpellPenetration GetSpellPowerCost GetSpellSubtext GetSpellTabInfo GetSpellTexture GetSubZoneText
GetTalentGroupRole GetTalentInfo GetTalentInfoByID GetTalentLink GetTalentTabInfo GetText GetThreatStatusColor
GetTickTime GetTotemDuration GetTotemInfo GetTrackingTexture GetTradeSkillInfo GetTradeSkillItemLink GetTradeSkillLine
GetTradeSkillNumReagents GetTradeSkillReagentInfo GetTradeSkillReagentItemLink GetUnitChargedPowerPoints
GetUnitEmpowerHoldAtMaxTime GetUnitEmpowerStageDuration GetUnitPowerBarInfo GetUnitPowerBarInfoByID GetUnitSpeed
GetUnitTotalModifiedMaxHealthPercent GetUnspentTalentPoints GetValueOrCallFunction GetVersatilityBonus
GetWeaponEnchantInfo GetXPExhaustion GetZoneText HasArtifactEquipped HasLFGRestrictions HasPetSpells HasPetUI
IsActiveBattlefieldArena IsArenaSkirmish IsCurrentSpell IsEveryoneAssistant IsFalling IsFlying IsGuildMember IsInGroup
IsInGuild IsInInstance IsInRaid IsItemInRange IsMacClient IsMetaKeyDown IsModifiedClick IsMounted IsMouseButtonDown
IsPassiveSpell IsPlayerAtEffectiveMaxLevel IsPlayerMoving IsPlayerSpell IsQuestCompletable IsQuestWatched IsResting
IsSecureCmd IsSpellInRange IsSpellKnown IsSpellKnownOrOverridesKnown IsStealthed IsSwimming IsTradeskillTrainer
IsTrialAccount IsUsableSpell IsWindowsClient IsXPUserDisabled UnitAffectingCombat UnitArmor UnitAttackBothHands
UnitAttackPower UnitAttackSpeed UnitAura UnitBattlePetLevel UnitBuff UnitCanAssist UnitCanAttack UnitCastingDuration
UnitCastingInfo UnitChannelDuration UnitChannelInfo UnitClassBase UnitClassification UnitCreatureFamily
UnitCreatureType UnitDamage UnitDebuff UnitDefense UnitDefenseSkill UnitDetailedThreatSituation UnitDistanceSquared
UnitEffectiveLevel UnitEmpoweredChannelDuration UnitEmpoweredStagePercentages UnitExists UnitGUID
UnitGetDetailedHealPrediction UnitGetIncomingHeals UnitGetTotalAbsorbs UnitGetTotalHealAbsorbs UnitGroupRolesAssigned
UnitHasEffectivelyTankAura UnitHasIncomingResurrection UnitHasLFGDeserter UnitHasLFGRandomCooldown UnitHasPowerType
UnitHasRelicSlot UnitHasVehiclePlayerFrameUI UnitHasVehicleUI UnitHealth UnitHealthMax UnitHealthMissing
UnitHealthPercent UnitHonor UnitHonorLevel UnitHonorMax UnitInBattleground UnitInParty UnitInPartyIsAI UnitInPhase
UnitInRaid UnitInRange UnitInVehicle UnitIsAFK UnitIsBattlePet UnitIsBattlePetCompanion UnitIsBossMob UnitIsCharmed
UnitIsConnected UnitIsCorpse UnitIsDND UnitIsDead UnitIsDeadOrGhost UnitIsEnemy UnitIsFeignDeath UnitIsFriend
UnitIsGameObject UnitIsGhost UnitIsGroupAssistant UnitIsGroupLeader UnitIsInMyGuild UnitIsLieutenant UnitIsMercenary
UnitIsOtherPlayersPet UnitIsPVP UnitIsPVPFreeForAll UnitIsPVPSanctuary UnitIsPlayer UnitIsQuestBoss UnitIsSameServer
UnitIsTapDenied UnitIsUnit UnitIsVisible UnitIsWildBattlePet UnitLevel UnitOnTaxi UnitPVPRank UnitPhaseReason
UnitPlayerControlled UnitPlayerOrPetInParty UnitPlayerOrPetInRaid UnitPosition UnitPower UnitPowerBarID
UnitPowerDisplayMod UnitPowerMax UnitPowerMissing UnitPowerPercent UnitPowerType UnitPvpClassification
UnitRangedAttack UnitRangedAttackPower UnitRangedDamage UnitReaction UnitResistance UnitSelectionColor
UnitSelectionType UnitSex UnitSpellHaste UnitSpellTargetClass UnitStagger UnitStat UnitThreatPercentageOfLead
UnitThreatSituation UnitTokenFromGUID UnitUsingVehicle UnitWatchRegistered UnitXP UnitXPMax
C_GameRules.GetGameRuleAsFloat C_SpecializationInfo.GetNumSpecGroups C_ChatInfo.GetChannelShortcutForChannelID SecondsFormatterMixin.Format
]]
local VALUE_SPELLS, VALUE_ITEMS, VALUE_MAPS = { 133, 6603, 1459 }, { 6948, 2589, 25 }, { 1415, 1414, 1429 } -- ids the game has on both clients
local VALUE_CVARS = { "uiScale", "useUiScale", "Sound_EnableAllSound", "autoLootDefault", "scriptErrors" }
local VALUE_UNITS = { "player", "target", "pet", "party1", "focus", "mouseover" }
local VALUE_PER_FRAME = 20
local VALUE_MAX_RETURNS, VALUE_MAX_ENTRIES, VALUE_MAX_DEPTH = 40, 300, 3
local valueRun -- the running scan, nil when none runs
-- v17 (values): exact-return entries. VALUE_EXTRA gives a function its own argument lists (ids from the harvest or the game's enums); only = true
-- drops the generic lists. VALUE_WRAP reads one value through a small wrapper that makes no change the player can see (the minimap zoom is
-- put back) and is used only when the client has the function or table it needs. Channel ids come from GetChannelList and are kept only for
-- the client's default channels; no channel name is saved.
local VALUE_EXTRA, VALUE_WRAP
local function valueLookup(path)
    local t = _G
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return t
end
local function tokenRange(a, b) local t = {}; for i = a, b do t[#t + 1] = { tostring(i) } end return t end
local function harvestIds(group, field, limit)
    local h = CTProbeDB and CTProbeDB.harvest
    local seen, ids = {}, {}
    for id, row in pairs(type(h) == "table" and type(h[group]) == "table" and h[group] or {}) do
        row = unpackRow(row)
        local v = field and type(row) == "table" and row[field] or (not field and id) or nil
        if type(v) == "number" and v >= 0 and v % 1 == 0 and v <= 9999999 and not seen[v] then seen[v] = true; ids[#ids + 1] = v end
    end
    table.sort(ids)
    local out = {}
    for i = 1, math.min(#ids, limit or 300) do out[i] = { tostring(ids[i]) } end
    return out
end
local function gameRuleTokens()
    local t, seen = {}, {}
    local e = rawget(_G, "Enum")
    for _, v in pairs(type(e) == "table" and type(e.GameRule) == "table" and e.GameRule or {}) do
        if type(v) == "number" and v >= 0 and v % 1 == 0 and v <= 9999999 and not seen[v] then seen[v] = true; t[#t + 1] = v end
    end
    table.sort(t)
    for i, v in ipairs(t) do t[i] = { tostring(v) } end
    return t
end
local DEFAULT_CHANNELS = { "GENERAL", "TRADE", "LOCAL_DEFENSE", "WORLD_DEFENSE", "LOOK_FOR_GROUP", "LOOKING_FOR_GROUP", "LOCALDEFENSE", "GUILD_RECRUITMENT_CHANNEL" }
local function channelTokens()
    local list, t = rawget(_G, "GetChannelList"), {}
    if type(list) ~= "function" then return t end
    local r = pack(pcall(list))
    if not r[1] then return t end
    local defaults = {}
    for _, g in ipairs(DEFAULT_CHANNELS) do local s = rawget(_G, g); if type(s) == "string" and s ~= "" then defaults[#defaults + 1] = s end end
    for i = 2, r.n, 3 do
        local id, name = r[i], r[i + 1]
        if type(id) == "number" and id % 1 == 0 and id >= 1 and id <= 99 and type(name) == "string" then
            for _, d in ipairs(defaults) do
                if name:sub(1, #d) == d then t[#t + 1] = { tostring(id) }; break end
            end
        end
    end
    return t
end
local FORMAT_SECONDS = { 0, 5, 59, 60, 93, 3600, 3700, 90000 }
local function formatTokens()
    local t = {}
    for _, s in ipairs(FORMAT_SECONDS) do
        for abbr = 1, 3 do
            t[#t + 1] = { tostring(s), tostring(abbr) }
            t[#t + 1] = { tostring(s), tostring(abbr), "2" } -- SetMaxInterval(2): minutes
        end
    end
    return t
end
local AREA_FALLBACK = { 1, 12, 14, 141, 215, 1519, 1537, 1637, 1657 }
VALUE_EXTRA = {
    ["C_GameRules.IsGameRuleActive"] = { jobs = gameRuleTokens, only = true },
    ["C_GameRules.GetGameRuleAsFloat"] = { jobs = gameRuleTokens, only = true },
    ["C_SpecializationInfo.GetNumSpecializationsForClassID"] = { jobs = function() return tokenRange(1, 13) end, only = true },
    ["C_SpecializationInfo.GetSpecializationInfo"] = { jobs = function() return tokenRange(1, 6) end, only = true },
    ["C_Map.GetAreaInfo"] = { jobs = function()
        local t = harvestIds("maps", "areaID", 300)
        if #t == 0 then for _, a in ipairs(AREA_FALLBACK) do t[#t + 1] = { tostring(a) } end end
        return t
    end, only = true },
    ["C_Map.GetMapGroupID"] = { jobs = function() local t = harvestIds("maps", nil, 300); if #t == 0 then for _, id in ipairs(VALUE_MAPS) do t[#t + 1] = { tostring(id) } end end return t end, only = true },
    ["C_Map.GetMapGroupMembersInfo"] = { jobs = function() return harvestIds("maps", "group", 300) end, only = true },
    ["C_ChatInfo.GetChannelShortcutForChannelID"] = { jobs = channelTokens, only = true },
    ["C_Minimap.GetViewRadius"] = { jobs = function() return tokenRange(0, 5) end, only = true },
    ["SecondsFormatterMixin.Format"] = { jobs = formatTokens, only = true },
}
VALUE_WRAP = {
    ["C_DateAndTime.GetSecondsUntilDailyReset"] = { need = "C_DateAndTime.GetSecondsUntilDailyReset", fn = function()
        local reset = C_DateAndTime.GetSecondsUntilDailyReset() -- read together with the server time, so the reset moment can be worked out
        return reset, rawget(_G, "GetServerTime") and GetServerTime() or nil
    end },
    ["C_Minimap.GetViewRadius"] = { need = "C_Minimap.GetViewRadius", fn = function(zoom)
        local m = rawget(_G, "Minimap")
        if not (type(m) == "table" and m.GetZoom and m.SetZoom) then return C_Minimap.GetViewRadius() end
        local old = m:GetZoom()
        m:SetZoom(zoom)
        local ok, r = pcall(C_Minimap.GetViewRadius)
        m:SetZoom(old) -- the player's zoom comes back
        if not ok then error(r, 0) end
        return r
    end },
    ["SecondsFormatterMixin.Format"] = { need = "SecondsFormatterMixin", text = true, fn = function(seconds, abbr, maxInterval)
        local mixin = rawget(_G, "SecondsFormatterMixin")
        local f = rawget(_G, "CreateFromMixins") and CreateFromMixins(mixin) or setmetatable({}, { __index = mixin })
        f:Init(0, abbr)
        if maxInterval and f.SetMaxInterval then f:SetMaxInterval(maxInterval) end
        return f:Format(seconds, abbr)
    end },
}
local function valueJobs(name)
    local jobs, seen = {}, {}
    local function add(...)
        local t = { ... }
        local k = table.concat(t, ",")
        if not seen[k] then seen[k] = true; jobs[#jobs + 1] = t end
    end
    local extra = VALUE_EXTRA[name]
    if extra then
        for _, t in ipairs(extra.jobs()) do add(unpack(t)) end
        if extra.only then return jobs end
    end
    add(); add("player"); add("target")
    -- Forever crashes the client on a lone index 0 (GetCombatRatingBonus(0), #424): no lone 0 there, except bag 0
    if (tonumber((select(4, GetBuildInfo()))) or 0) < 16000 or name:find("Container", 1, true) or name:find("Bag", 1, true) then add("0") end
    add("1"); add("2"); add("1", "1"); add("1", "2"); add("player", "1")
    local unitFn = name:find("^Unit") or name:find("^GetUnit") or name:find("%.Unit") or name:find("%.GetUnit")
    if unitFn then
        for _, u in ipairs(VALUE_UNITS) do add(u); add(u, "1") end
        add("player", "target"); add("player", "pet"); add("target", "player")
    end
    if name:find("Aura", 1, true) or name:find("Buff", 1, true) then
        for _, u in ipairs(VALUE_UNITS) do add(u, "1", "HELPFUL"); add(u, "1", "HARMFUL") end
    end
    if name:find("Inventory", 1, true) then -- equipment slots 1 to 19, alone and after a unit
        for slot = 1, 19 do add(tostring(slot)); add("player", tostring(slot)) end
    end
    if name:find("Container", 1, true) or name:find("Bag", 1, true) then add("0", "1"); add("0", "2"); add("1", "1"); add("4", "1") end
    if name:find("Spell", 1, true) or name:find("Aura", 1, true) or name:find("Cooldown", 1, true) or name:find("Talent", 1, true) or name:find("Action", 1, true) then
        for _, id in ipairs(VALUE_SPELLS) do add(tostring(id)); add(tostring(id), "target"); add(tostring(id), "player") end
    end
    if name:find("Item", 1, true) or name:find("Merchant", 1, true) then
        for _, id in ipairs(VALUE_ITEMS) do add(tostring(id)); add(tostring(id), "1") end
    end
    if name:find("Map", 1, true) or name:find("Zone", 1, true) or name:find("Area", 1, true) or name:find("Position", 1, true) then
        for _, id in ipairs(VALUE_MAPS) do add(tostring(id)); add(tostring(id), "1") end
    end
    if name:find("GUID", 1, true) then add("guid:player"); add("guid:target"); add("guid:pet") end
    if name:find("CVar", 1, true) then for _, c in ipairs(VALUE_CVARS) do add(c) end end
    return jobs
end
local function valueArgs(tokens)
    local args = {}
    for i, tok in ipairs(tokens) do
        local unit = tok:match("^guid:(.+)$")
        if unit then args[i] = UnitGUID(unit) elseif tok:match("^%d+$") then args[i] = tonumber(tok) else args[i] = tok end
    end
    return args, #tokens
end
local function valueResolve(path)
    local w = VALUE_WRAP[path]
    if w then return valueLookup(w.need) ~= nil and w.fn or nil end
    local t = valueLookup(path)
    return type(t) == "function" and t or nil
end
-- The strings a value may keep: the game's own (global string values, class names, harvest names).
local function valueAllowed()
    local set = {}
    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "string" and #v <= 500 and k:find("^[A-Z][A-Z0-9_]+$") then set[v] = true end
    end
    for _, g in ipairs({ "LOCALIZED_CLASS_NAMES_MALE", "LOCALIZED_CLASS_NAMES_FEMALE" }) do
        local t = rawget(_G, g)
        if type(t) == "table" then for _, v in pairs(t) do if type(v) == "string" then set[v] = true end end end
    end
    local h = CTProbeDB and CTProbeDB.harvest
    if type(h) == "table" then
        for _, group in ipairs({ "maps", "spells", "items" }) do
            if type(h[group]) == "table" then for _, row in pairs(h[group]) do row = unpackRow(row); if type(row) == "table" and type(row.name) == "string" then set[row.name] = true end end end
        end
    end
    return set
end
-- The names this character, its units, realm, guild and BattleTag use: never recorded, even when a game string says the same.
local function valueForbidden(set)
    local function add(s) if type(s) == "string" and s ~= "" then set[s] = true end end
    local function try(fn, ...) if type(fn) == "function" then local r = pack(pcall(fn, ...)); if r[1] then for i = 2, r.n do add(r[i]) end end end end
    for _, u in ipairs(VALUE_UNITS) do try(UnitName, u); try(GetUnitName, u, true); try(UnitFullName, u); try(UnitPVPName, u) end
    try(GetRealmName); try(GetNormalizedRealmName); try(GetGuildInfo, "player")
    if type(BNGetInfo) == "function" then
        local r = pack(pcall(BNGetInfo))
        if r[1] then for i = 2, r.n do add(r[i]); if type(r[i]) == "string" then add(r[i]:match("^(.-)#")) end end end
    end
end
-- Other players' names are never kept, whatever strings the game also uses: the return positions (or table fields) that hold a person's name.
local VALUE_PEOPLE = {
    GetBattlefieldScore = { 1 }, GetRaidRosterInfo = { 1 }, GetGuildRosterInfo = { 1 }, GetPlayerInfoByGUID = { 5, 6 },
    ["C_LootHistory.GetPlayerInfo"] = { 1 }, ["C_LootHistory.GetItem"] = { 5 },
    ["C_EquipmentSet.GetEquipmentSetInfo"] = { 1 }, ["C_AddOns.GetAddOnInfo"] = { 1, 2, 3 }, -- names the player typed or an addon folder: all capitals pass the enum rule
}
local VALUE_PEOPLE_FIELDS = { name = true, realm = true, guid = true, fullName = true, playerName = true, ownerName = true, winner = true, owner = true }
local function valueScrub(t, depth) -- a table result of a per-player reader: no name or GUID field, at any depth
    if type(t) ~= "table" or depth > VALUE_MAX_DEPTH then return t end
    local out = {}
    for k, x in pairs(t) do
        if type(k) == "string" and VALUE_PEOPLE_FIELDS[k] then out[k] = nil else out[k] = valueScrub(x, depth + 1) end
    end
    return out
end
local PEOPLE_TABLE = { ["C_Traits.GetConfigInfo"] = true, ["C_PvP.GetScoreInfo"] = true, ["C_Map.GetMapGroupMembersInfo"] = true, ["C_LootHistory.GetItem"] = true }
local GUID_PLACEHOLDER = "Player-0-00000000"
local function valueString(s, allowed, forbidden)
    if forbidden[s] then return { redacted = true, len = #s } end
    if s:find("^%a+%-%d+%-[%x%-]+$") then return GUID_PLACEHOLDER end
    if #s <= 200 and (s:find("^[A-Z0-9_]+$") or s:find("^|c%x%x%x%x%x%x%x%x$") or s == "|r") then return s end
    if #s <= 260 and s:find("^[%w_%-%.\\/ ]+$") and s:find("^[A-Za-z]+[\\/]") and (s:find("^Interface[\\/]") or s:find("^Fonts[\\/]") or s:find("^Sound[\\/]") or s:find("^Textures[\\/]")) then return s end
    if allowed[s] then return s end
    return { redacted = true, len = #s }
end
-- One value for CTProbeDB.values, or nil, "why" when it cannot be kept (the template becomes { err = true }).
local function valueEncode(v, depth, budget, allowed, forbidden)
    local isSecret = rawget(_G, "issecretvalue") -- Forever: a secret value raises on compare, so it is kept as a marker only
    if isSecret then local okS, s = pcall(isSecret, v); if okS and s then return { secret = true } end end
    local ty = type(v)
    if ty == "boolean" then return v end
    if ty == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return nil, "number" end
        return v
    end
    if ty == "string" then return valueString(v, allowed, forbidden) end
    if ty ~= "table" then return nil, ty end
    if depth > VALUE_MAX_DEPTH then return nil, "depth" end
    local out, count, ints, strs = {}, 0, 0, 0
    for k, x in pairs(v) do
        budget.left = budget.left - 1
        if budget.left < 0 then return nil, "size" end
        if type(k) == "number" and k >= 1 and k % 1 == 0 then ints = ints + 1
        elseif type(k) == "string" and #k <= 32 and (k:find("^[a-z_][%w_]*$") or k:find("^[A-Z][A-Z0-9_]*$")) then strs = strs + 1
        elseif type(k) == "string" then k = nil -- not a field name (maybe a person's name): the entry is dropped
        else return nil, "key" end
        if k ~= nil then
            local e, why = valueEncode(x, depth + 1, budget, allowed, forbidden)
            if e == nil and x ~= nil then return nil, why end
            out[k] = e
            count = count + 1
        end
    end
    if ints > 0 and (strs > 0 or ints ~= count or #v ~= ints) then return nil, "keys" end
    return out
end
-- v18, Forever: /ctp collect reads a short fixed list in parts of 10 functions (the client crashed in a full run). names is that part (each
-- must be on VALUE_NAMES); merge adds to the CTProbeDB.values of this build instead of replacing it.
local function values(onDone, names, merge, refresh, focused)
    if valueRun then say("values: a run is still going, " .. valueRun.left .. " calls left") return end
    CTProbeDB = CTProbeDB or {}
    local v, b, _, toc = GetBuildInfo()
    local key = tostring(v) .. "." .. tostring(b)
    CTProbeDB.values = CTProbeDB.values or {}
    CTProbeDB.valuesInfo = CTProbeDB.valuesInfo or {}
    -- Keep queued names out of the saved completion list until the part finishes.
    local db, info = {}, { toc = toc, locale = GetLocale and GetLocale() or nil }
    if merge then
        for name, rows in pairs(CTProbeDB.values[key] or {}) do db[name] = rows end
    end
    local allowed, forbidden = valueAllowed(), {}
    local queue, funcs = {}, 0
    local fixed = {}
    for name in VALUE_NAMES:gmatch("%S+") do fixed[#fixed + 1] = name end -- fixed: no global can change which functions are called
    if names then
        local on = {}
        for _, n in ipairs(fixed) do on[n] = true end
        fixed = {}
        for _, n in ipairs(names) do if on[n] then fixed[#fixed + 1] = n end end
    end
    for _, name in ipairs(fixed) do
        if (not focused or focused[name]) and valueResolve(name) then
            funcs = funcs + 1
            local prior = focused and db[name]
            db[name] = {}
            if prior then for k, row in pairs(prior) do db[name][k] = row end end
            for _, tokens in ipairs(focused and focused[name] or valueJobs(name)) do
                if not refresh or refresh[name][table.concat(tokens, ",")] then
                    queue[#queue + 1] = { name = name, tokens = tokens }
                end
            end
        end
    end
    local f = CreateFrame("Frame")
    local i = 0
    valueRun = { left = #queue }
    f:SetScript("OnUpdate", function(self)
        if (refresh or focused) and InCombatLockdown() then return end
        valueForbidden(forbidden) -- units change while the scan runs
        for _ = 1, VALUE_PER_FRAME do
            i = i + 1
            local job = queue[i]
            if not job then
                self:SetScript("OnUpdate", nil)
                CTProbeDB.values[key], CTProbeDB.valuesInfo[key] = db, info
                valueRun = nil
                if not refresh and not focused then say(("values: %d functions recorded; /reload to save"):format(funcs)) end
                if onDone then onDone() end
                return
            end
            local crashName = job.name -- a game crash dump lists the locals of this frame: it names the call
            local fn = valueResolve(crashName)
            local rec = { err = true }
            local ok = pcall(function()
                local args, n = valueArgs(job.tokens)
                local r = pack(pcall(fn, unpack(args, 1, n)))
                if not r[1] or r.n - 1 > VALUE_MAX_RETURNS then return end
                local wrap = VALUE_WRAP[job.name]
                if wrap and wrap.text then -- a formatter writes the game's own words, with the numbers in them
                    for p = 2, r.n do if type(r[p]) == "string" and #r[p] <= 40 and r[p]:find("^[%w %.<>%-]*$") then allowed[r[p]] = true end end
                end
                local got, budget = {}, { left = VALUE_MAX_ENTRIES }
                local people = {}
                for _, pos in ipairs(VALUE_PEOPLE[job.name] or {}) do people[pos + 1] = true end
                for p = 2, r.n do
                    if people[p] and r[p] ~= nil then
                        got[p - 1] = { redacted = true, len = type(r[p]) == "string" and #r[p] or nil } -- a person's name: never kept
                    elseif r[p] ~= nil then
                        if PEOPLE_TABLE[job.name] then r[p] = valueScrub(r[p], 1) end
                        local e = valueEncode(r[p], 1, budget, allowed, forbidden)
                        if e == nil then return end
                        got[p - 1] = e
                    end
                end
                rec = { n = r.n - 1, v = got }
            end)
            local template = table.concat(job.tokens, ",")
            local old = focused and db[job.name][template]
            if not old or not old.n or (ok and rec.n and rec.n >= old.n) then
                db[job.name][template] = ok and rec or { err = true }
            end
            valueRun.left = #queue - i
        end
    end)
end


-- M4 already reads the same two functions. Only publish complete functions:
-- the values stage skips a name once this build has an entry for it.
function ctNS.saveRuleValues(flags, numbers)
    if valueRun then return end
    local jobs = gameRuleTokens()
    if #jobs == 0 then return end
    local key = ctNS.gaps.build()
    local function save(name, results, expected)
        if CTProbeDB.values and CTProbeDB.values[key] and CTProbeDB.values[key][name] then return end
        local rows = {}
        for _, job in ipairs(jobs) do
            local value = results[tonumber(job[1])]
            if type(value) ~= expected then return end
            rows[job[1]] = { n = 1, v = { value } }
        end
        CTProbeDB.values = CTProbeDB.values or {}
        CTProbeDB.valuesInfo = CTProbeDB.valuesInfo or {}
        CTProbeDB.values[key] = CTProbeDB.values[key] or {}
        CTProbeDB.valuesInfo[key] = CTProbeDB.valuesInfo[key] or { toc = select(4, GetBuildInfo()), locale = GetLocale and GetLocale() or nil }
        CTProbeDB.values[key][name] = rows
    end
    save("C_GameRules.IsGameRuleActive", flags, "boolean")
    save("C_GameRules.GetGameRuleAsFloat", numbers, "number")
end

-- v19: the gap readers (Gaps.lua) use the same filters.
ctNS.say, ctNS.pack, ctNS.VERSION = say, pack, VERSION
ctNS.valueEncode, ctNS.valueAllowed, ctNS.valueForbidden = valueEncode, valueAllowed, valueForbidden
ctNS.valueResolve = valueResolve
ctNS.valueNames = {}
for name in VALUE_NAMES:gmatch("%S+") do ctNS.valueNames[#ctNS.valueNames + 1] = name end

-- ---- v17: static game data for the fake client (atlases, traits, item classes, spell flags) and widget behaviour ------------------------------
-- Everything below reads game data that is the same for every player, and writes no character, realm, guild, money, chat or unit name.
-- A talent or trait reading never copies a rank, a loadout or a config name (only the fields named in the code). The runs spread their calls over
-- frames and wait while the player is in combat.
local v17Runs = {}
local function v17Start(key) v17Runs[key] = (v17Runs[key] or 0) + 1; local mine = v17Runs[key]; return function() return v17Runs[key] == mine end end
local function spread(list, per, step, finish, alive)
    local i = 0
    local function batch()
        if not alive() then return end
        if InCombatLockdown() then C_Timer.After(1, batch) return end -- paused in combat
        local stop = math.min(i + per, #list)
        for k = i + 1, stop do pcall(step, list[k]) end
        i = stop
        if i < #list then C_Timer.After(0, batch) else finish() end
    end
    batch()
end
local function isnum(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
local function gamePath(s) return type(s) == "string" and #s <= 260 and s:find("^[%w_%-%.\\/ ]+$") and (s:find("^Interface[\\/]") or s:find("^Textures[\\/]") or s:find("^Fonts[\\/]")) and s or nil end
local function fileValue(v) if isnum(v) then return v end return gamePath(v) end

local ATLAS_PER_FRAME = 200
harvestAtlases = function(onDone)
    local get = C_Texture and C_Texture.GetAtlasInfo or rawget(_G, "GetAtlasInfo")
    if type(get) ~= "function" then say("harvest: this client has no C_Texture.GetAtlasInfo"); if onDone then onDone() end return end
    local list = {}
    for name in tostring(ctNS.atlasNames or ""):gmatch("[^\r\n]+") do list[#list + 1] = name end
    if #list == 0 then say("harvest: AtlasNames.lua holds no names; it is generated by tools/ctprobe/gen_atlas_names.py"); if onDone then onDone() end return end
    local h = harvestDB()
    h.atlases = {}
    local found = 0
    spread(list, ATLAS_PER_FRAME, function(name)
        local ok, info = pcall(get, name)
        if not (ok and type(info) == "table") then return end
        local e = {}
        for _, k in ipairs({ "width", "height", "leftTexCoord", "rightTexCoord", "topTexCoord", "bottomTexCoord" }) do if isnum(info[k]) then e[k] = info[k] end end
        for _, k in ipairs({ "tilesHorizontally", "tilesVertically" }) do if type(info[k]) == "boolean" then e[k] = info[k] end end
        local rs = info.rawSize
        if type(rs) == "table" then
            local x, y = rs.x or rs.width, rs.y or rs.height
            if isnum(x) and isnum(y) then e.rawSize = { x = x, y = y } end
        end
        e.file, e.filename = fileValue(info.file), fileValue(info.filename)
        h.atlases[name] = packRow(e)
        found = found + 1
    end, function()
        say(("harvest: %d of %d atlas names answered. /reload to save them"):format(found, #list))
        if onDone then onDone() end
    end, v17Start("atlases"))
end

local function gfnExists(path) local t = _G; for part in path:gmatch("[^%.]+") do if type(t) ~= "table" then return false end t = t[part] end return type(t) == "function" end
local function traitIcon(v) return fileValue(v) end
local function legacyTraits(t)
    local n = try("GetNumTalentTabs")
    if type(n) ~= "number" or n < 1 then return end
    local _, cls = try("UnitClass", "player")
    if type(cls) == "string" and cls ~= "" then t.class = cls end
    t.tabs = {}
    for tab = 1, math.min(n, 5) do
        -- Era 1.15.9 GetTalentTabInfo shim returns (specId, name, desc, icon, pointsSpent, background, ...); older clients return (name, icon, pointsSpent, background, ...).
        local tr = pack(try("GetTalentTabInfo", tab))
        local name, icon, background
        if type(tr[1]) == "number" then name, icon, background = tr[2], tr[4], tr[6]
        else name, icon, background = tr[1], tr[2], tr[4] end
        local row = { name = type(name) == "string" and name or nil, icon = traitIcon(icon), background = gamePath(background), talents = {} }
        local count = try("GetNumTalents", tab)
        for i = 1, math.min(type(count) == "number" and count or 0, 60) do
            local r = pack(try("GetTalentInfo", tab, i))
            -- Vanilla shim result 7 is eligibility. Older layouts put exceptional there.
            local exceptional = r[r.n >= 12 and 10 or 7]
            if type(exceptional) ~= "boolean" then exceptional = nil end
            local p = pack(try("GetTalentPrereqs", tab, i)) -- tier, column, learnable, repeated
            local pre = {}
            for k = 1, p.n, 3 do if isnum(p[k]) and isnum(p[k + 1]) then pre[#pre + 1] = { tier = p[k], column = p[k + 1] } end end
            row.talents[i] = { name = type(r[1]) == "string" and r[1] or nil, icon = traitIcon(r[2]), tier = isnum(r[3]) and r[3] or nil, column = isnum(r[4]) and r[4] or nil,
                maxRank = isnum(r[6]) and r[6] or nil, exceptional = exceptional, prereqs = #pre > 0 and pre or nil }
        end
        t.tabs[tab] = row
    end
end
local function modernTraits(t) -- returns true when a node's view-configuration data could be read
    local viewRead = false
    local classes = try("GetNumClasses")
    if not (type(classes) == "number" and gfnExists("C_ClassTalents.GetTraitTreeForSpec")) then return false end
    -- v18: no C_ClassTalents.InitializeViewLoadout. Calling it for every spec crashed the Forever client (2026-12-06, stage 9 of /ctp collect);
    -- the trees are read from whatever view configuration the client already has, and node data may be missing.
    local initView = nil
    local maxLevel = try("GetMaxLevelForPlayerExpansion")
    local cfg = Constants and Constants.TraitConsts and Constants.TraitConsts.VIEW_TRAIT_CONFIG_ID
    t.specs, t.entries, t.definitions = {}, {}, {}
    for classID = 1, classes do
        local specs = try("C_SpecializationInfo.GetNumSpecializationsForClassID", classID) or try("GetNumSpecializationsForClassID", classID)
        for i = 1, math.min(type(specs) == "number" and specs or 0, 4) do
            local specID, name, _, icon, role = try("GetSpecializationInfoForClassID", classID, i)
            local treeID = isnum(specID) and try("C_ClassTalents.GetTraitTreeForSpec", specID)
            if isnum(specID) then
                local spec = { classID = classID, index = i, name = type(name) == "string" and name or nil, icon = traitIcon(icon),
                    role = type(role) == "string" and role:find("^[A-Z_]+$") and role or nil, treeID = isnum(treeID) and treeID or nil, nodes = {} }
                if initView and isnum(maxLevel) then pcall(initView, specID, maxLevel) end
                local nodes = isnum(treeID) and try("C_Traits.GetTreeNodes", treeID)
                for k, nodeID in ipairs(type(nodes) == "table" and nodes or {}) do
                    if k > 300 then break end
                    local info = cfg and try("C_Traits.GetNodeInfo", cfg, nodeID)
                    local row = {}
                    if type(info) == "table" and info.ID == nodeID then
                        viewRead = true
                        for _, f in ipairs({ "type", "maxRanks", "posX", "posY", "flags" }) do if isnum(info[f]) then row[f] = info[f] end end -- never currentRank, activeRank or ranksPurchased
                        local ents = {}
                        for j, eid in ipairs(type(info.entryIDs) == "table" and info.entryIDs or {}) do
                            if j > 8 then break end
                            if isnum(eid) then
                                ents[#ents + 1] = eid
                                local ei = try("C_Traits.GetEntryInfo", cfg, eid)
                                if type(ei) == "table" and not t.entries[eid] then
                                    t.entries[eid] = { definitionID = isnum(ei.definitionID) and ei.definitionID or nil, type = isnum(ei.type) and ei.type or nil, maxRanks = isnum(ei.maxRanks) and ei.maxRanks or nil }
                                    local def = isnum(ei.definitionID) and try("C_Traits.GetDefinitionInfo", ei.definitionID)
                                    if type(def) == "table" and isnum(def.spellID) then t.definitions[ei.definitionID] = { spellID = def.spellID } end
                                end
                            end
                        end
                        row.entryIDs = #ents > 0 and ents or nil
                    end
                    spec.nodes[nodeID] = row
                end
                t.specs[specID] = spec
            end
        end
    end
    return viewRead
end
-- onDone(needsView): needsView is true when trait trees were found but the view configuration gave no node data, so a stage may ask for the talent window.
harvestTraits = function(onDone, quiet)
    local h = harvestDB()
    local t = {}
    pcall(legacyTraits, t)
    local _, viewRead = pcall(modernTraits, t)
    h.traits = (t.tabs or t.specs) and t or nil
    local needsView = t.specs ~= nil and viewRead ~= true
    if not quiet then say(h.traits and ("harvest: traits: %s%s. /reload to save them"):format(t.tabs and "talent tabs" or "trait trees", needsView and " (no node data yet)" or "") or "harvest: this client answers no talent or trait data") end
    if onDone then onDone(needsView) end
end

harvestItemClasses = function(onDone)
    local h = harvestDB()
    local classes, n = {}, 0
    for classID = 0, 24 do
        local name = try("C_Item.GetItemClassInfo", classID) or try("GetItemClassInfo", classID)
        if type(name) == "string" and name ~= "" then
            local row = { name = name, sub = {} }
            for sub = 0, 40 do
                local r = pack(try("C_Item.GetItemSubClassInfo", classID, sub))
                if r.n == 0 or type(r[1]) ~= "string" then r = pack(try("GetItemSubClassInfo", classID, sub)) end
                if type(r[1]) == "string" and r[1] ~= "" then row.sub[sub] = { name = r[1] }
                    if type(r[2]) == "boolean" then row.sub[sub].isArmorType = r[2] end
                    n = n + 1 end
            end
            classes[classID] = row
        end
    end
    h.itemclasses = next(classes) and classes or nil
    say(("harvest: item classes: %d subclasses. /reload to save them"):format(n))
    if onDone then onDone() end
end

local SPELLFLAG_PER_FRAME = 100
local function spellCall(cname, gname, ...)
    local f = C_Spell and C_Spell[cname]
    if type(f) ~= "function" then f = rawget(_G, gname) end
    if type(f) ~= "function" then return end
    local r = pack(pcall(f, ...))
    if r[1] then return unpack(r, 2, r.n) end
end
local function spellFlags(id)
    local e = {}
    e.passive = spellCall("IsSpellPassive", "IsPassiveSpell", id)
    e.harmful = spellCall("IsSpellHarmful", "IsHarmfulSpell", id)
    e.helpful = spellCall("IsSpellHelpful", "IsHelpfulSpell", id)
    e.hasRange = spellCall("SpellHasRange", "SpellHasRange", id)
    e.autoRepeat = spellCall("IsAutoRepeatSpell", "IsAutoRepeatSpell", id)
    e.important = spellCall("IsSpellImportant", "IsSpellImportant", id)
    local usable, noMana = spellCall("IsSpellUsable", "IsUsableSpell", id)
    e.usable, e.noMana = usable, noMana
    local sub = spellCall("GetSpellSubtext", "GetSpellSubtext", id)
    if type(sub) == "string" and sub ~= "" and #sub <= 80 then e.subtext = sub end
    local desc = spellCall("GetSpellDescription", "GetSpellDescription", id)
    if type(desc) == "string" and desc ~= "" and #desc <= 1000 then e.description = desc end -- game text; the probe keeps what the client returns
    local cd, gcd = spellCall("GetSpellBaseCooldown", "GetSpellBaseCooldown", id)
    if isnum(cd) then e.baseCooldown = cd end
    if isnum(gcd) then e.baseGcd = gcd end
    local cost = spellCall("GetSpellPowerCost", "GetSpellPowerCost", id)
    if type(cost) == "table" then
        local list = {}
        for i, c in ipairs(cost) do
            if i > 6 then break end
            if type(c) == "table" then
                local row = {}
                for _, k in ipairs({ "type", "cost", "minCost", "costPercent", "costPerSec" }) do if isnum(c[k]) then row[k] = c[k] end end
                list[#list + 1] = row
            end
        end
        e.powerCost = list
    end
    local stacks = spellCall("GetSpellMaxCumulativeAuraApplications", "GetSpellMaxCumulativeAuraApplications", id)
    if isnum(stacks) then e.maxStacks = stacks end
    local count = spellCall("GetSpellCastCount", "GetSpellCount", id)
    if count ~= nil then e.castCountType = type(count) end -- how many casts the bags allow is the character's, so only the type is kept
    return e
end
harvestSpellFlags = function(first, last, onDone)
    first, last = harvestRange(first, last)
    if not first then say("harvest: write the spell id range, such as /ctp harvest spellflags 1 60000"); return end
    local h = harvestDB()
    h.spellflags = h.spellflags or {}
    local ids = {}
    for id in pairs(h.spells or {}) do if type(id) == "number" and id >= first and id <= last then ids[#ids + 1] = id end end
    table.sort(ids)
    local schools = {}
    local gs = rawget(_G, "GetSchoolString")
    if type(gs) == "function" then
        for mask = 1, 127 do local ok, s = pcall(gs, mask); if ok and type(s) == "string" and s ~= "" and #s <= 60 then schools[mask] = s end end
        h.schoolStrings = schools
    end
    local n = 0
    spread(ids, SPELLFLAG_PER_FRAME, function(id) h.spellflags[id] = packRow(spellFlags(id)); n = n + 1 end, function()
        say(("harvest: spell flags %d to %d done, %d spells. /reload to save them"):format(first, last, n))
        if onDone then onDone() end
    end, v17Start("spellflags"))
end

-- /ctp measure widgets (v17): new-frame defaults and behaviours, in CTProbeDB.measure.widgets. A value is a number, a boolean, an enum token
-- (strata, anchor points), or { object = type } for a game object and { type = t } for anything else; the cursor sections keep booleans only.
local function wplain(v)
    local ty = type(v)
    if ty == "number" then if isnum(v) then return v end return { type = "number" } end
    if ty == "boolean" then return v end
    if ty == "string" then if #v <= 40 and v:find("^[A-Z][A-Z0-9_]*$") then return v end return { type = "string", len = #v } end
    if ty == "table" then
        local ok, ot = pcall(function() return v.GetObjectType and v:GetObjectType() end)
        if ok and type(ot) == "string" then return { object = ot } end
        return { type = "table" }
    end
    return { type = ty }
end
local function wread(obj, name, ...)
    local ok0, f = pcall(function() return obj and obj[name] end)
    if not (ok0 and type(f) == "function") then return { missing = true } end
    local r = pack(pcall(f, obj, ...))
    if not r[1] then return { error = true } end
    local o = { n = r.n - 1 }
    for i = 2, r.n do if r[i] ~= nil then o[i - 1] = wplain(r[i]) end end
    return o
end
local function wnew(ty, parent)
    local ok, f = pcall(CreateFrame, ty, nil, parent or UIParent)
    return ok and f or nil
end
local function wreads(obj, names, out)
    out = out or {}
    for _, n in ipairs(names) do out[n] = wread(obj, n) end
    return out
end
local WIDGET_TYPES = { "Frame", "Button", "CheckButton", "EditBox", "Slider", "ScrollFrame", "StatusBar", "Cooldown" }
local WIDGET_SECTIONS = {}
local function wsection(name, fn) WIDGET_SECTIONS[#WIDGET_SECTIONS + 1] = { name = name, fn = fn } end
wsection("defaults", function(W)
    W.defaults = {}
    for _, ty in ipairs(WIDGET_TYPES) do
        local f = wnew(ty)
        W.defaults[ty] = f and wreads(f, { "IsMouseEnabled", "IsKeyboardEnabled", "IsMouseWheelEnabled", "IsMovable", "IsResizable", "IsClampedToScreen", "IsUserPlaced" }) or { missing = true }
        if f then pcall(f.Hide, f) end
    end
end)
wsection("levels", function(W)
    local L = {}
    local plain = wnew("Frame")
    L.underUIParent = plain and { level = wread(plain, "GetFrameLevel"), strata = wread(plain, "GetFrameStrata") } or { missing = true }
    L.uiParent = { level = wread(UIParent, "GetFrameLevel"), strata = wread(UIParent, "GetFrameStrata") }
    local parent = wnew("Frame")
    if parent then
        pcall(parent.SetFrameStrata, parent, "DIALOG"); pcall(parent.SetFrameLevel, parent, 7)
        local child = wnew("Frame", parent)
        L.underDialog7 = child and { level = wread(child, "GetFrameLevel"), strata = wread(child, "GetFrameStrata") } or { missing = true }
        pcall(parent.SetFrameStrata, parent, "TOOLTIP")
        L.afterParentStrata = child and { strata = wread(child, "GetFrameStrata"), level = wread(child, "GetFrameLevel") } or { missing = true }
        pcall(parent.SetFrameLevel, parent, 20)
        L.afterParentLevel = child and { level = wread(child, "GetFrameLevel") } or { missing = true }
        pcall(parent.Hide, parent)
    end
    if plain then pcall(plain.Hide, plain) end
    W.levels = L
end)
wsection("textures", function(W)
    local T = {}
    local function texture(f, m)
        local r = wread(f, m)
        if r.missing or r.error then return r end
        return { n = r.n, isNil = r[1] == nil, object = type(r[1]) == "table" and r[1].object or nil }
    end
    for ty, methods in pairs({ Button = { "GetNormalTexture", "GetHighlightTexture", "GetPushedTexture", "GetDisabledTexture" },
        CheckButton = { "GetNormalTexture", "GetHighlightTexture", "GetPushedTexture", "GetDisabledTexture", "GetCheckedTexture", "GetDisabledCheckedTexture" },
        Slider = { "GetThumbTexture" }, StatusBar = { "GetStatusBarTexture" } }) do
        local f = wnew(ty)
        T[ty] = {}
        for _, m in ipairs(methods) do T[ty][m] = f and texture(f, m) or { missing = true } end
        if f then pcall(f.Hide, f) end
    end
    W.textures = T
end)
local WIDGET_LONG = "The quick brown fox jumps over the lazy dog and keeps running"
local WIDGET_TEXTS = { { "empty", "" }, { "abcd", "abcd" }, { "twoLines", "abcd\nefgh" }, { "long", WIDGET_LONG } }
wsection("fontstrings", function(W)
    local F = {}
    local host = wnew("Frame")
    local fs = host and host.CreateFontString and host:CreateFontString(nil, "OVERLAY")
    if not fs then W.fontstrings = { missing = true } return end
    for _, size in ipairs({ 10, 12, 20 }) do
        local row = {}
        pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", size, "")
        pcall(fs.SetWidth, fs, 0)
        for _, t in ipairs(WIDGET_TEXTS) do
            pcall(fs.SetText, fs, t[2])
            row[t[1]] = { width = wread(fs, "GetStringWidth"), height = wread(fs, "GetStringHeight"), lines = wread(fs, "GetNumLines"),
                unbounded = wread(fs, "GetUnboundedStringWidth"), letters = wread(fs, "GetNumLetters") }
        end
        pcall(fs.SetText, fs, WIDGET_LONG)
        pcall(fs.SetWidth, fs, 60)
        for _, wrap in ipairs({ true, false }) do
            pcall(fs.SetWordWrap, fs, wrap)
            row[wrap and "width60Wrap" or "width60NoWrap"] = { width = wread(fs, "GetStringWidth"), lines = wread(fs, "GetNumLines"), truncated = wread(fs, "IsTruncated") }
        end
        F[tostring(size)] = row
    end
    pcall(host.Hide, host)
    W.fontstrings = F
end)
wsection("geometry", function(W)
    local G = {}
    local function rect(f) return { left = wread(f, "GetLeft"), bottom = wread(f, "GetBottom"), right = wread(f, "GetRight"), top = wread(f, "GetTop"), rect = wread(f, "GetRect"), center = wread(f, "GetCenter") } end
    local a = wnew("Frame")
    if a then
        pcall(a.SetScale, a, 2); pcall(a.SetSize, a, 100, 50); pcall(a.SetPoint, a, "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 20)
        local b = wnew("Frame")
        if b then pcall(b.SetSize, b, 20, 20); pcall(b.SetPoint, b, "LEFT", a, "RIGHT", 0, 0) end
        G.scaled = rect(a)
        G.anchoredToScaled = b and { left = wread(b, "GetLeft") } or { missing = true }
        local loose = wnew("Frame")
        G.unanchored = loose and { point = wread(loose, "GetPoint"), numPoints = wread(loose, "GetNumPoints"), left = wread(loose, "GetLeft"), rect = wread(loose, "GetRect") } or { missing = true }
        G.uiParent = { left = wread(UIParent, "GetLeft"), rect = wread(UIParent, "GetRect") }
        W.geometry = G
        C_Timer.After(0.1, function() -- a second reading after a frame: does the client lay out at once or on the next frame?
            G.scaledLater = rect(a)
            G.anchoredToScaledLater = b and { left = wread(b, "GetLeft") } or { missing = true }
            for _, f in ipairs({ a, b, loose }) do if f then pcall(f.Hide, f) end end
        end)
    else W.geometry = { missing = true } end
end)
wsection("cursor", function(W)
    local C = {}
    local f = wnew("Frame")
    local foci = rawget(_G, "GetMouseFoci")
    local list = type(foci) == "function" and select(2, pcall(foci))
    C.mouseFoci = type(list) == "table" and { n = #list, first = list[1] and wplain(list[1]) or nil } or { missing = type(foci) ~= "function" }
    local focus = rawget(_G, "GetMouseFocus")
    if type(focus) == "function" then local ok, o = pcall(focus); C.mouseFocus = ok and o ~= nil and wplain(o) or { isNil = ok and o == nil } end
    local x, y = nil, nil
    if rawget(_G, "GetCursorPosition") then local ok, cx, cy = pcall(GetCursorPosition); if ok then x, y = cx, cy end end
    local sw, sh = rawget(_G, "GetScreenWidth") and GetScreenWidth(), rawget(_G, "GetScreenHeight") and GetScreenHeight()
    local scale = wread(UIParent, "GetEffectiveScale")
    local s = scale[1]
    C.cursorPosition = { numbers = isnum(x) and isnum(y), insideScreenWidth = isnum(x) and isnum(sw) and x <= sw or nil,
        insideScaledScreenWidth = isnum(x) and isnum(sw) and type(s) == "number" and x <= sw * s or nil,
        insideScreenHeight = isnum(y) and isnum(sh) and y <= sh or nil, insideScaledScreenHeight = isnum(y) and isnum(sh) and type(s) == "number" and y <= sh * s or nil }
    if f and isnum(x) and isnum(y) and type(s) == "number" and s > 0 then
        pcall(f.SetSize, f, 10, 10); pcall(f.ClearAllPoints, f)
        pcall(f.SetPoint, f, "BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / s - 11, y / s - 5) -- the right edge is 1 pixel left of the cursor
        C.nearEdge = { isMouseOver = wread(f, "IsMouseOver"), pad2Right = wread(f, "IsMouseOver", 0, 0, 0, 2), padMinus2Right = wread(f, "IsMouseOver", 0, 0, 0, -2),
            pad2All = wread(f, "IsMouseOver", 2, -2, -2, 2) }
        pcall(f.SetPoint, f, "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0) -- far corner again: away from the cursor in a normal setup
        pcall(f.ClearAllPoints, f); pcall(f.SetPoint, f, "TOPRIGHT", UIParent, "TOPRIGHT", 0, 0)
        C.awayFromCursor = { isMouseOver = wread(f, "IsMouseOver") }
    end
    if f then pcall(f.Hide, f) end
    W.cursor = C
end)
wsection("security", function(W)
    local S = {}
    local frame = wnew("Frame")
    local function reads(obj)
        local row = {}
        for _, m in ipairs({ "IsForbidden", "HasSecretValues", "CanBeAccessedInContext", "IsAnchoringRestricted" }) do
            row[m] = wread(obj, m) -- this file is addon code, so the call is already made from tainted code
            local f = obj and obj[m]
            local sc = rawget(_G, "securecall")
            if type(f) == "function" and type(sc) == "function" then
                local r = pack(pcall(sc, f, obj))
                row[m .. "ViaSecurecall"] = r[1] and wplain(r[2]) or { error = true }
            end
        end
        local issecure = rawget(_G, "issecure")
        if type(issecure) == "function" then row.callSiteSecure = select(2, pcall(issecure)) end
        return row
    end
    S.addonFrame = frame and reads(frame) or { missing = true }
    S.gameTooltip = rawget(_G, "GameTooltip") and reads(GameTooltip) or { missing = true }
    if frame then pcall(frame.Hide, frame) end
    W.security = S
end)
wsection("playermodel", function(W)
    local m = wnew("PlayerModel")
    if not m then W.playermodel = { missing = true } return end
    local P = {}
    local function snap() return { displayInfo = wread(m, "GetDisplayInfo"), fileID = wread(m, "GetModelFileID"), unitGUIDType = wread(m, "GetModelUnitGUID") } end
    P.before = snap()
    pcall(m.SetDisplayInfo, m, 5); P.afterDisplayInfo5 = snap()
    pcall(m.SetModel, m, 123); P.afterModel123 = snap()
    pcall(m.SetModel, m, "path.m2"); P.afterModelPath = snap()
    pcall(m.ClearModel, m); P.afterClear = snap()
    pcall(m.Hide, m)
    W.playermodel = P
end)
wsection("simplehtml", function(W)
    local H = {}
    for _, fixed in ipairs({ true, false }) do
        local h = wnew("SimpleHTML")
        if not h then W.simplehtml = { missing = true } return end
        pcall(h.SetFont, h, "p", "Fonts\\FRIZQT__.TTF", 12, ""); pcall(h.SetFont, h, "Fonts\\FRIZQT__.TTF", 12, "")
        if fixed then pcall(h.SetWidth, h, 200) end
        pcall(h.SetHeight, h, 200)
        local row = {}
        for _, n in ipairs({ 1, 2, 5 }) do
            pcall(h.SetText, h, "<html><body>" .. ("<p>Line of text</p>"):rep(n) .. "</body></html>")
            row[tostring(n)] = wread(h, "GetContentHeight")
        end
        H[fixed and "fixedWidth" or "noWidth"] = row
        pcall(h.Hide, h)
    end
    W.simplehtml = H
end)
local widgetRunning = false
local function measureWidgets(onDone)
    if widgetRunning then say("measure: the widget readings are still running") return end
    local meas = CTProbeDB and CTProbeDB.measure
    if not meas then say("measure: saved variables are not loaded yet") return end
    widgetRunning = true
    local W = { version = VERSION, build = { GetBuildInfo() } }
    meas.widgets = W
    W.sections = {}
    local i = 0
    local function nextSection()
        if InCombatLockdown() then C_Timer.After(1, nextSection) return end
        i = i + 1
        local s = WIDGET_SECTIONS[i]
        if not s then
            widgetRunning = false
            say(("measure: widgets: %d sections recorded; /reload to save"):format(#W.sections))
            if onDone then onDone() end
            return
        end
        local ok, err = pcall(s.fn, W)
        W.sections[#W.sections + 1] = s.name
        if not ok then W[s.name] = { error = true } end
        C_Timer.After(0, nextSection)
    end
    nextSection()
end

-- /ctp collect (v17, in parts since v18): every reading in order, spread over frames, safe in a city (reads only), paused in combat, and resumable.
-- WoW writes the saved variables only at /reload or logout, so a long run that ends in a game crash loses all it read (a v17 run on Forever did).
-- So the run is cut into parts: a part is one bounded batch (items 100000 ids, spells 250000 ids, spell flags 100000 spells, the shapes, the values;
-- the atlases run with the first items part). A whole Forever run is at most 10 parts and Era 5. After each part the run stops and asks for a /reload; /ctp collect then goes on with the next part. The state is
-- CTProbeDB.collect = { running, stage, pos, part }: pos is where the next batch of the stage starts (an id) and
-- part counts the parts finished. The small stages (measure, maps, widgets, atlases, item classes, traits) run in front of the next batch's part.
local COLLECT_RANGE = { era = { items = 60000, spells = 100000 }, forever = { items = 260000, spells = 500000 } } -- the highest ids a run asks for
local ITEM_PART, SPELL_PART, FLAG_PART = 100000, 250000, 100000 -- Forever: 3 + 2 + about 3 spell flag parts + the shapes + the values: 10 at most; Era: 5
local function collectClient() local _, _, _, toc = GetBuildInfo(); return (tonumber(toc) or 0) >= 16000 and "forever" or "era" end
local function collectMax(field) return (CTProbeDB.collectRange or COLLECT_RANGE[collectClient()])[field] end -- collectRange is for the tests
local function chunked(field, size, run) -- one stage in id chunks; st.pos is where the next chunk starts
    return function(st, done, again)
        local max = collectMax(field)
        local first = st.pos or 1
        local last = math.min(first + size - 1, max)
        run(first, last, function()
            if last >= max then done() else st.pos = last + 1; again() end
        end)
    end
end
local function whenFree(busy, go) -- wait until a run that is still going has ended
    if busy() then C_Timer.After(1, function() whenFree(busy, go) end) else go() end
end
local function countRows(t) local n = 0; for _ in pairs(type(t) == "table" and t or {}) do n = n + 1 end return n end
-- Spell flags in batches of FLAG_PART harvested spells: st.pos is the first spell id of the next batch.
local function flagStage(st, done, again)
    local h = harvestDB()
    local ids, first = {}, st.pos or 1
    for id in pairs(h.spells or {}) do if type(id) == "number" and id >= first then ids[#ids + 1] = id end end
    table.sort(ids)
    if #ids == 0 then done() return end
    local last = ids[math.min(#ids, FLAG_PART)]
    local more = #ids > FLAG_PART
    ids = nil -- the list of ids is not kept beyond this batch
    harvestSpellFlags(first, last, function()
        if more then st.pos = last + 1; again() else done() end
    end)
end
-- v18: on Forever the values stage reads only these functions, ten to a part (a full run crashed the client in stage 10). The list is fixed.
local FOREVER_VALUE_NAMES = {}
for name in ([[
GetSpecializationInfoByID GetSpecializationInfoForClassID GetAchievementInfo GetPvpTalentInfoByID GetUnitTotalModifiedMaxHealthPercent
C_Item.GetItemSubClassInfo GetAchievementCriteriaInfo GetAchievementNumCriteria UnitHasPowerType C_Minimap.GetViewRadius
C_Spell.GetSpellCastCount GetUnitPowerBarInfoByID UnitPowerDisplayMod C_Item.GetItemStats C_Item.IsBoundToAccountUntilEquip
C_SpecializationInfo.GetPvpTalentSlotInfo ConsoleGetAllCommands GetAchievementLink GetDifficultyInfo
GetLooseMacroIcons GetLooseMacroItemIcons GetMacroIcons GetMacroItemIcons GetUnitPowerBarInfo HasLFGRestrictions
C_CooldownViewer.GetCooldownViewerCooldownInfo C_EncounterTimeline.IsFeatureAvailable C_InputInterfaceStyle.GetCurrentStyle
C_Item.CanScrapItem C_Item.GetItemClassInfo C_Item.IsCosmeticItem C_Map.GetMapArtLayers C_MapExplorationInfo.GetExploredMapTextures
C_PetInfo.GetPetFoodTypes C_PlayerInfo.GetContentDifficultyCreatureForPlayer C_PlayerInfo.GetContentDifficultyQuestForPlayer
C_QuestLog.GetQuestTagInfo
]]):gmatch("%S+") do FOREVER_VALUE_NAMES[#FOREVER_VALUE_NAMES + 1] = name end
local VALUE_PART = 10
local function foreverClient() local _, _, _, toc = GetBuildInfo(); return (tonumber(toc) or 0) >= 16000 end
local function valuePartNames(pos) -- the functions of the values part that starts at pos
    local out = {}
    for i = pos or 1, math.min((pos or 1) + VALUE_PART - 1, #FOREVER_VALUE_NAMES) do out[#out + 1] = FOREVER_VALUE_NAMES[i] end
    return out
end
-- v18: /ctp values on Forever reads the same fixed list, ten functions a part: /ctp values 1, /ctp values 2 and so on (part 1 replaces the saved values, the others add).
local function valuesCommand(arg)
    if not foreverClient() then values() return end
    local parts = math.ceil(#FOREVER_VALUE_NAMES / VALUE_PART)
    local part = tonumber(arg) or 1
    if part < 1 or part > parts or part % 1 ~= 0 then say(("values: this client has %d parts; type /ctp values 1 to /ctp values %d, or /ctp collect"):format(parts, parts)) return end
    local pos = (part - 1) * VALUE_PART + 1
    say(("values: part %d of %d reads %s"):format(part, parts, table.concat(valuePartNames(pos), " ")))
    values(function() if part < parts then say(("values: type /ctp values %d for the next part"):format(part + 1)) end end, valuePartNames(pos), part > 1)
end
-- v19: on Forever the values and shapes stages read every name, in parts of PART19 functions. When the game crashes
-- in a part, /ctp collect crashed splits that part in two (Gaps.lua, G.crashed), so a few crashes find the function and the run skips it.
-- The list stages: the names of a part and its size (one table: the main chunk is near Lua 5.1's limit of 200 locals). Gap readers in
-- G.SOLO get a part of their own. Era reads shapes and values whole, so only the gaps stage is a list there.
local PART19 = { values = 60, shapes = 40, gaps = 25 }
local function valueNames19() -- every VALUE_NAMES function this client has and the saved values of this build do not hold yet
    local v, b = GetBuildInfo()
    local saved = CTProbeDB.values and CTProbeDB.values[tostring(v) .. "." .. tostring(b)] or {}
    local out = {}
    for name in VALUE_NAMES:gmatch("%S+") do if valueResolve(name) and not saved[name] then out[#out + 1] = name end end
    return out
end
local function shapeNames19()
    local out = {}
    for name in SHAPE_NAMES:gmatch("%S+") do if type(_G[name]) == "function" then out[#out + 1] = name end end
    return out
end
-- A harvest stage is skipped when its rows are already saved (v19: the 1.3.0 harvests are done); /ctp collect full runs it again.
local function savedRows(group) local h = CTProbeDB.harvest; return h and countRows(h[group]) or 0 end
local HARVEST_SAVED = {
    maps = function() return savedRows("maps") > 0 end, atlases = function() return savedRows("atlases") > 0 end,
    items = function() return savedRows("items") > 0 end, spells = function() return savedRows("spells") > 0 end,
    spellflags = function() return savedRows("spellflags") > 0 end, itemclasses = function() return savedRows("itemclasses") > 0 end,
    traits = function() return CTProbeDB.harvest ~= nil and CTProbeDB.harvest.traits ~= nil end,
    widgets = function() return CTProbeDB.measure ~= nil and CTProbeDB.measure.widgets ~= nil end,
}
local function gaps() return ctNS.gaps end
-- Only the positive map IDs omitted by the current 300-map sample and
-- stateful calls that previously returned fewer fields on an empty character.
function ctNS.finishReadings()
    if InCombatLockdown() then return say("finish: wait until combat ends") end
    ctNS.inventoryContext()
    local function done() say("finish: done; /reload to save") end
    if not foreverClient() then done(); return end
    local bags = { { "1", "1" }, { "1", "2" }, { "4", "1" } }
    local worn = { { "player", "9" }, { "player", "11" } }
    local spells = {}
    for _, id in ipairs({ "133", "1459" }) do
        for _, args in ipairs({ { id }, { id, "player" }, { id, "target" } }) do spells[#spells + 1] = args end
    end
    local maps = tokenRange(1430, 1461)
    for _, id in ipairs({ 947, 1411, 1412, 1413, 1416, 1417, 1418, 1419, 1420, 1421, 1422, 1423, 1424, 1425, 1426, 1427, 1428, 2482, 2521, 2524, 2548, 2652 }) do
        maps[#maps + 1] = { tostring(id) }
    end
    say("finish: checking maps, equipment, bags and spells")
    values(done, nil, true, nil, {
        ["C_Map.GetMapGroupID"] = maps, ["C_Container.GetContainerItemInfo"] = bags,
        ["C_Container.GetContainerItemID"] = bags, GetInventoryItemID = worn, GetInventoryItemLink = worn,
        GetInventoryItemDurability = { { "9" } }, ["C_Spell.GetSpellDescription"] = spells,
        ["C_SpellBook.FindSpellBookSlotForSpell"] = spells,
    })
end

-- Refresh only previously answered functions from this client line. Saved names
-- cannot expand VALUE_NAMES or supply arguments. Publish each complete batch.
function ctNS.refreshValues(single)
    if not foreverClient() then return say("values refresh: Forever only") end
    local key = gaps().build()
    local prefix = key:match("^(.+%.)%d+$")
    local known = {}
    for build, saved in pairs(CTProbeDB.values or {}) do
        if prefix and type(build) == "string" and build ~= key and build:sub(1, #prefix) == prefix and type(saved) == "table" then
            for name, rows in pairs(saved) do
                if type(rows) == "table" then
                    for template, rec in pairs(rows) do
                        if type(rec) == "table" and type(rec.n) == "number" and not rec.err then
                            known[name] = known[name] or {}
                            known[name][template] = true
                        end
                    end
                end
            end
        end
    end
    local parts = gaps().buildList(function()
        local names = {}
        for _, name in ipairs(valueNames19()) do
            if known[name] then names[#names + 1] = name end
        end
        return names
    end, PART19.values)
    if parts.total == 0 then return say("values refresh: no more previously answered functions on this build") end
    local function batch(i)
        say(("values refresh: part %d of %d"):format(i, parts.total))
        values(function()
            if i == parts.total then say("values refresh: done; /reload to save")
            elseif single then say("values refresh: /reload to save, then /ctp values next")
            else batch(i + 1) end
        end, parts.queue[i], true, known)
    end
    batch(1)
end

local STAGES = {
    { "measure", function(_, done) measureStatus(); done() end },
    { "maps", function(_, done) harvestMaps(); done() end },
    { "widgets", function(_, done) whenFree(function() return widgetRunning end, function() measureWidgets(done) end) end },
    { "atlases", function(_, done) harvestAtlases(done) end }, -- with the first items part
    { "items", chunked("items", ITEM_PART, harvestItems), part = true },
    { "spells", chunked("spells", SPELL_PART, harvestSpells), part = true }, -- spellflags reads the spells this stage harvested
    { "spellflags", flagStage, part = true },
    { "itemclasses", function(_, done) harvestItemClasses(done) end },
    { "traits", function(_, done) -- v18: one read, no waiting for the talent window (InitializeViewLoadout crashed Forever)
        local function fin() done(not foreverClient()) end -- on Forever the part ends here, so the traits are saved before the next stage
        if InCombatLockdown() then C_Timer.After(2, function() harvestTraits(fin) end) return end
        harvestTraits(fin)
    end, part = true },
    -- v19: the gap readers (idle ones; the scenes turn on here and record while the player does the session steps)
    -- in parts of PART19.gaps readers, so /ctp collect crashed finds a reader that crashes the game, like the values
    { "gaps", function(st, done, again)
        CTProbeDB.gapsScenes = true
        gaps().scenesOn()
        gaps().listStage("gaps", gaps().idleIds, PART19.gaps, function(ids, _, fin) gaps().idleStage(fin, ids) end, gaps().SOLO)(st, done, again)
    end, part = true },
    -- the harvests run before values and shapes, so the names they saved are strings the game writes and values keeps them
    { "shapes", function(st, done, again)
        if not foreverClient() then whenFree(function() return shapeRun end, function() shapes(done) end) return end
        gaps().listStage("shapes", shapeNames19, PART19.shapes, function(names, _, fin)
            whenFree(function() return shapeRun end, function() shapes(fin, names, true) end)
        end)(st, done, again)
    end, part = true },
    { "values", function(st, done, again)
        if not foreverClient() then whenFree(function() return valueRun end, function() values(done) end) return end
        gaps().listStage("values", valueNames19, PART19.values, function(names, _, fin)
            whenFree(function() return valueRun end, function() values(fin, names, true) end)
        end)(st, done, again)
    end, part = true },
    -- v19: the readers that describe the run (V1, V2, M14) read after the values
    { "late", function(_, done) gaps().idleStage(done, gaps().lateIds()) end },
}
local function stageIndex(name) for i, s in ipairs(STAGES) do if s[1] == name then return i end end end
ctNS.gapStages = {}
function ctNS.addCollectStage(s) -- an area file (loaded after this one) adds a stage before shapes: the item fields
    ctNS.gapStages[#ctNS.gapStages + 1] = s
    table.insert(STAGES, stageIndex("shapes"), s)
end
-- How many parts the whole run has: the parts of each stage that will run. Spell flags are counted from the harvested spells once the
-- spells are in; before that, one part for each spell part (about one spell id in five is a spell). A Forever list stage counts its queue.
local function listParts(kind, names, size, solo)
    local L = CTProbeDB.collect and CTProbeDB.collect.lists and CTProbeDB.collect.lists[kind]
    if L then return L.total or #L.queue end -- parts done and still to run
    return math.max(1, #gaps().buildList(names, size, solo).queue)
end
local function collectParts()
    local st = CTProbeDB.collect or {}
    local skip = st.skip or {}
    local n = 0
    if not skip.items then n = n + math.ceil(collectMax("items") / ITEM_PART) end
    if not skip.spells then n = n + math.ceil(collectMax("spells") / SPELL_PART) end
    if not skip.spellflags then
        local flags
        if st.stage and st.stage > stageIndex("spells") then flags = math.ceil(countRows(CTProbeDB.harvest and CTProbeDB.harvest.spells) / FLAG_PART) end
        n = n + math.max(1, flags or math.ceil(collectMax("spells") * 0.6 / FLAG_PART))
    end
    if foreverClient() and not skip.traits then n = n + 1 end
    n = n + listParts("gaps", function() return gaps().idleIds() end, PART19.gaps, gaps().SOLO) + 1 -- and the late readers' part
    for _, s in ipairs(ctNS.gapStages or {}) do if s.part then n = n + (s.parts and s.parts() or 1) end end
    if foreverClient() then n = n + listParts("shapes", shapeNames19, PART19.shapes) + listParts("values", valueNames19, PART19.values)
    else n = n + 2 end
    return n
end
local collectBusy, collectPaused = false, false
local collectGen = 0 -- /ctp collect stop starts a new generation: the callbacks of a scan the stop left running are ignored
local function collectRun()
    local st = CTProbeDB and CTProbeDB.collect
    if not (st and st.running) or collectBusy then return end
    if InCombatLockdown() then
        if not collectPaused then collectPaused = true; say("collect: paused in combat; it goes on when the combat ends") end
        C_Timer.After(2, collectRun)
        return
    end
    collectPaused = false
    while STAGES[st.stage] and st.skip and st.skip[STAGES[st.stage][1]] do st.stage = st.stage + 1; st.pos = nil end
    local stage = STAGES[st.stage]
    if not stage then
        st.running = false
        say("collect: done; /reload to save")
        pcall(gaps().report)
        return
    end
    collectBusy = true
    if not st.pos then say(("collect: stage %d of %d: %s"):format(st.stage, #STAGES, stage[1])) end
    local gen = collectGen
    local function release() collectBusy = false end
    local function after(batchEnded) -- a batch ended: stop for a reload unless the whole run is over
        release()
        if batchEnded and STAGES[st.stage] then
            st.part = (st.part or 0) + 1
            st.running = false
            local gc = rawget(_G, "collectgarbage")
            if gc then pcall(gc) end -- the batch's temporary tables go before the next part
            local total = collectParts()
            local left = math.max(total - st.part, 0)
            say(("collect: part %d of %d saved in memory; type /reload, then /ctp collect (%d part%s left)"):format(st.part, total, left, left == 1 and "" or "s"))
            return
        end
        if batchEnded then st.part = (st.part or 0) + 1 end
        C_Timer.After(0, collectRun)
    end
    local ok, err = pcall(stage[2], st,
        function(noPart)
            if gen ~= collectGen then return end
            if HARVEST_SAVED[stage[1]] then CTProbeDB.harvestDone = CTProbeDB.harvestDone or {}; CTProbeDB.harvestDone[stage[1]] = true end
            st.pos = nil; st.stage = st.stage + 1; after(stage.part and not noPart)
        end,
        function() if gen ~= collectGen then return end; after(true) end)
    if not ok then
        release()
        say(("collect: stage %s failed (%s); it goes on with the next one"):format(stage[1], tostring(err)))
        st.pos = nil; st.stage = st.stage + 1
        C_Timer.After(0, collectRun)
    end
end
local function collectSaved() -- what the saved variables hold from the harvest so far
    local h = CTProbeDB.harvest or {}
    return ("saved: %d maps, %d items, %d spells, %d spell flags, %d atlases%s"):format(countRows(h.maps), countRows(h.items), countRows(h.spells),
        countRows(h.spellflags), countRows(h.atlases), CTProbeDB.shapes and CTProbeDB.values and ", shapes and values" or "")
end
local function collect(arg)
    CTProbeDB = CTProbeDB or {}
    local st = CTProbeDB.collect
    if arg == "stop" then
        if st then st.running = false end
        collectBusy = false
        collectGen = collectGen + 1
        say("collect: stopped. /ctp collect starts again at the stage it stopped in; /ctp collect reset starts over")
    elseif arg == "status" then
        if st and st.stage and STAGES[st.stage] then
            local part = st.part or 0
            say(("collect: %s; %d of %d parts saved; next is part %d, stage %d of %d (%s)"):format(st.running and "running" or "stopped", part, collectParts(), part + 1, st.stage, #STAGES, STAGES[st.stage][1]))
            say("collect: " .. collectSaved())
            local L = st.lists and st.lists[STAGES[st.stage][1]]
            if L and L.queue[1] then say(("collect: the next %s part reads %s"):format(STAGES[st.stage][1], table.concat(L.queue[1], " "))) end
        elseif st and st.stage then say("collect: done; " .. collectSaved()); pcall(gaps().report)
        else say("collect: nothing running") end
    else
        if arg == "crashed" then
            local name = st and STAGES[st.stage or 0] and STAGES[st.stage][1]
            local G = gaps()
            local build = name == "gaps" and function() return G.buildList(G.idleIds, PART19.gaps, G.SOLO) end
                or foreverClient() and name == "shapes" and function() return G.buildList(shapeNames19, PART19.shapes) end
                or foreverClient() and name == "values" and function() return G.buildList(valueNames19, PART19.values) end or nil
            if not G.crashed(st, name, build) then say("collect: no part was running; type /ctp collect") return end
        end
        if arg == "" and st and st.stage and not STAGES[st.stage] and (st.v or 18) >= 19 then -- a finished v19 run: Run pressed again in the plan
            say("collect: done already; " .. collectSaved() .. ". /ctp collect reset starts a new run")
            return
        end
        if arg == "reset" or arg == "full" or not st or (st.stage and not STAGES[st.stage]) or (st.v or 18) < 19 then
            st = { stage = 1, part = 0, v = VERSION, skip = {} }
            -- a harvest counts as saved when it ended (harvestDone, or a v18 run went past its stage), or, with no run before, when it has rows
            local old, doneH = CTProbeDB.collect, CTProbeDB.harvestDone or {}
            if arg ~= "full" then for name, saved in pairs(HARVEST_SAVED) do
                if doneH[name] or (old and (old.stage or 0) > (stageIndex(name) or math.huge)) or (not old and saved()) then st.skip[name] = true end
            end end
            CTProbeDB.collect = st
        end
        if st.running and collectBusy then say("collect: already running") return end
        st.running = true
        say(("collect: v%d starts at stage %d of %d, part %d of %d. Stay in a safe place; it pauses in combat. It stops after each part and asks for a /reload"):format(VERSION, st.stage, #STAGES, (st.part or 0) + 1, collectParts()))
        collectRun()
    end
end
collectResume = function() -- a /reload while a part ran: the part starts again at /ctp collect, never on its own (a crash must not start a run at login)
    local st = CTProbeDB and CTProbeDB.collect
    if st and st.running then
        st.running = false
        say(("collect: part %d was running when the game reloaded; type /ctp collect to start it again"):format((st.part or 0) + 1))
    end
end

SLASH_CTPROBE1 = "/ctp"
local function measureBehavior()
    CTProbeDB.measure = CTProbeDB.measure or {}
    local version, build, _, interface = GetBuildInfo()
    local out = { build = version .. "." .. build, interface = interface, clickOrder = {}, editOrder = {} }
    CTProbeDB.measure.behavior = out
    local btn = CreateFrame("Button", nil, UIParent)
    btn:SetSize(40, 20); btn:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    btn:SetMovable(true)
    for _, ev in ipairs({ "OnMouseDown", "OnMouseUp", "PreClick", "OnClick", "PostClick" }) do
        btn:SetScript(ev, function(_, button) out.clickOrder[#out.clickOrder + 1] = ev .. ":" .. tostring(button) end)
    end
    local clicked = pcall(btn.Click, btn, "LeftButton", false)
    local started = pcall(btn.StartMoving, btn)
    local stopped = pcall(btn.StopMovingOrSizing, btn)
    local pt = btn.GetPoint and select(1, btn:GetPoint(1))
    out.dragAnchor = pt
    local eb = CreateFrame("EditBox", nil, UIParent)
    eb:SetAutoFocus(false)
    eb:SetScript("OnTextChanged", function(self, user) out.editOrder[#out.editOrder + 1] = "changed:" .. tostring(self:GetText()) .. ":" .. tostring(user) end)
    local set = pcall(eb.SetText, eb, "a")
    local inserted = pcall(eb.Insert, eb, "b")
    out.insertedText = (eb:GetText() or ""):find("b", 1, true) ~= nil
    out.complete = clicked and started and stopped and set and inserted and pt ~= nil and #out.clickOrder > 0
    btn:Hide()
    eb:Hide()
    if not out.complete then say("behavior incomplete"); return end
    say("behavior measured: clicks=" .. #out.clickOrder .. " anchor=" .. tostring(out.dragAnchor) .. " edits=" .. #out.editOrder)
end


-- Passive, session-only opt-in. Never index, stringify or save callback arguments.
ctNS.eventTypes = (function()
    local frame, active, received, dropped, window
    local evidence, observe
    local function kind(value)
        if issecretvalue then
            local ok, secret = pcall(issecretvalue, value)
            if not ok or secret then return "secret" end
        end
        return type(value)
    end
    local function register(event)
        local ok, result = pcall(frame.RegisterEvent, frame, event)
        if not ok or result == false then return false end
        if result ~= nil then return true end
        local checked, registered = pcall(frame.IsEventRegistered, frame, event)
        return checked and registered == true
    end
    local function countSignature(data, event, signature)
        local counts = data[event]
        if counts == nil then counts = {} end
        if type(counts) ~= "table" then return false end
        local count = counts[signature]
        if count == nil then
            local size = 0
            for _ in pairs(counts) do
                size = size + 1
                if size >= 16 then return false end
            end
        elseif not isnum(count) or count < 1 or count % 1 ~= 0 then
            return false
        end
        counts[signature] = (count or 0) + 1
        data[event] = counts
        return true
    end
    return function(msg)
        local start = msg == "evidence on"
        local report = start or msg == "evidence" or msg == "evidence off"
        local key, interface
        if (start and not observe) or (msg == "eventtypes on" and not active) then
            local version, build, _, id = GetBuildInfo()
            key, interface = version .. "." .. build, id
        end
        if start and not observe then
            if InCombatLockdown() then return say("evidence: wait until combat ends") end
            local db = CTProbeDB.observations
            if db ~= nil and (type(db) ~= "table" or (db[key] ~= nil and
                (type(db[key]) ~= "table" or db[key].revision ~= 1 or type(db[key].samples) ~= "table"))) then
                return say("evidence: incompatible saved data")
            end
        end
        if (msg == "eventtypes off" or (msg == "evidence off" and observe)) and active then
            frame:UnregisterAllEvents()
            frame:SetScript("OnEvent", nil)
            active, observe = false, nil
        elseif (msg == "eventtypes on" or start) and not active then
            local events = { "CANCEL_PLAYER_COUNTDOWN", "PLAYER_SOFT_INTERACT_CHANGED",
                "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_EMPOWER_STOP", "UPDATE_EXPANSION_LEVEL" }
            local controls
            if interface >= 11500 and interface < 11600 then
                events[6], events[7], events[8] = "ACCOUNT_MONEY", "SUPER_TRACKING_CHANGED", "HONOR_LEVEL_UPDATE"
                controls = {"PLAYER_MONEY", "QUEST_WATCH_UPDATE", "PLAYER_PVP_KILLS_CHANGED", "PLAYER_PVP_RANK_CHANGED"}
            elseif interface >= 16000 and interface < 16100 then
                events[6] = "PLAYERBANKBAGSLOTS_CHANGED"
                controls = {"BANK_TABS_CHANGED"}
            else return say("eventtypes: unsupported client") end
            if CTProbeDB.eventTypes == nil then CTProbeDB.eventTypes = {} end
            if type(CTProbeDB.eventTypes) ~= "table" then return say("eventtypes: invalid saved data") end
            local data = CTProbeDB.eventTypes[key]
            if data == nil then data = {} end
            if type(data) ~= "table" then return say("eventtypes: invalid saved build data") end
            local sessions = CTProbeDB.eventTypeSessions
            if sessions == nil then sessions = {} end
            if type(sessions) ~= "table" then return say("eventtypes: invalid saved sessions") end
            window = {registered={}, samples={}, controls={}, dropped=0}
            CTProbeDB.eventTypes[key] = data
            CTProbeDB.eventTypeSessions = sessions
            sessions[key] = window
            frame, active, received, dropped = frame or CreateFrame("Frame"), true, 0, 0
            for _, event in ipairs(controls) do
                window.controls[event] = 0
                events[#events + 1] = event
            end
            for _, event in ipairs(events) do
                window.registered[event] = register(event)
                if not window.registered[event] then say("eventtypes: unavailable " .. event) end
            end
            frame:SetScript("OnEvent", function(_, event, ...)
                if observe and evidence.registered[event] then return observe(event, ...) end
                if window.controls[event] ~= nil then
                    window.controls[event] = window.controls[event] + 1
                    return
                end
                received = received + 1
                local n = select("#", ...)
                if n <= 8 then
                    local types = {}
                    for i = 1, n do types[i] = kind(select(i, ...)) end
                    local signature = n .. ":" .. table.concat(types, ",")
                    if not countSignature(data, event, signature) then dropped = dropped + 1 end
                    if not countSignature(window.samples, event, signature) then window.dropped = window.dropped + 1 end
                else
                    dropped = dropped + 1
                    window.dropped = window.dropped + 1
                end
            end)
        end
        if start and not observe then
            evidence, observe = ctNS.startObservations(key, interface < 11600, register, say)
        end
        if report then
            local count = 0
            if evidence then for _ in pairs(evidence.samples) do count = count + 1 end end
            say(("evidence: %s, %d samples, %d skipped, %d errors. /reload saves and stops."):format(
                observe and "on" or "off", count, evidence and evidence.skipped or 0, evidence and evidence.errors or 0))
        end
        local related, detail = 0, ""
        if window then
            for _, count in pairs(window.controls) do related = related + count end
            if window.dropped ~= dropped then
                detail = (" Build table recorded %d, dropped %d."):format(received - dropped, dropped)
            end
        end
        local lost = window and window.dropped or 0
        say(("eventtypes: %s, window recorded %d, dropped %d, related %d.%s /reload saves and stops."):format(
            active and "on" or "off", (received or 0) - lost, lost, related, detail))
    end
end)()

-- Each operation gets a new probe-owned table. Never freeze a game object.
function ctNS.tableCheck()
    if InCombatLockdown() then say("tablecheck: wait until combat ends") return end
    local version, build, _, interface = GetBuildInfo()
    local out = {revision=1, build=version .. "." .. build, interface=interface, status="unavailable"}
    CTProbeDB.measure = CTProbeDB.measure or {}
    CTProbeDB.measure.freezeWrites = out
    if type(table.freeze) == "function" then
        out.status = "complete"
        local function check(label, fn)
            local t = {x=1}
            if not pcall(table.freeze, t) then out.status = "freeze-rejected"; return end
            local before = getmetatable(t)
            out[label] = pcall(fn, t)
            out[label .. "Changed"] = t.x ~= 1 or t.y ~= nil or getmetatable(t) ~= before
        end
        check("add", function(t) t.y = 2 end)
        check("replace", function(t) t.x = 2 end)
        check("delete", function(t) t.x = nil end)
        check("rawAdd", function(t) rawset(t, "y", 2) end)
        check("rawReplace", function(t) rawset(t, "x", 2) end)
        check("metatable", function(t) setmetatable(t, {}) end)
    end
    say("tablecheck: " .. out.status .. "; /reload to save")
end

SlashCmdList.CTPROBE = function(msg)
    if msg == "eventtypes" or msg == "eventtypes on" or msg == "eventtypes off" or msg == "evidence" or msg == "evidence off" then
        return ctNS.eventTypes(msg)
    end
    if ctNS.gaps and ctNS.gaps.batch then
        if msg == "gaps stop" then
            if ctNS.gaps.stopEditMode then ctNS.gaps.stopEditMode() end
            ctNS.gaps.batch = nil
            say("gaps: paused. Repeat the command to resume")
        else say("gaps: scan in progress. /ctp gaps stop to pause") end
        return
    end
    if ctNS.gaps and ctNS.gaps.pendingBatch then
        say(ctNS.gaps.pendingBatch == true and "gaps: /reload before continuing" or "gaps: waiting for the pending reader")
        return
    end
    if ctNS.gaps and ctNS.gaps.itemScan then
        if msg == "gaps stop" then
            ctNS.gaps.itemScan(true)
            ctNS.gaps.itemScan = nil
        else
            ctNS.gaps.itemScan()
        end
        return
    end
    local group = msg:match("^gaps (%a+)$")
    local focused = group and (group == "selection" or group == "watch" or group == "play" or group == "companions" or group == "editmode" or gaps().isBatch(group))
    if focused or msg == "evidence on" or msg == "finish" or msg == "gaps items" or msg == "gaps nodes" or msg == "quick" or msg == "values refresh" or msg == "values next" then
        if not CTProbeDB or valueRun or widgetRunning or shapeRun or collectBusy or ctNS.inventoryRunning()
            or ctNS.harvestingItems
            or (CTProbeDB.collect and CTProbeDB.collect.running) then
            say("gaps: wait for login and other scans to finish")
        elseif msg == "finish" then
            ctNS.finishReadings()
        elseif msg == "values refresh" or msg == "values next" then
            ctNS.refreshValues(msg == "values next")
        elseif msg == "evidence on" then
            ctNS.eventTypes(msg)
        elseif msg == "quick" then
            gaps().quickWidgets()
        elseif group == "selection" then
            if gaps().refreshBuild() ~= "1.60.1.71427" then return say("selection requires Forever build 71427") end
            CTProbeDB.gapsScenes = nil
            gaps().scenesOn("selection")
            say("selection: target friendly NPCs with yellow and green selection circles. /ctp gaps off to stop.")
            gaps().readSelection()
        elseif focused and not gaps().refreshBuild() then
            say("gaps: this refresh requires Forever 1.60.1 build 71346 or 71427")
        elseif group == "watch" or group == "play" then
            CTProbeDB.gapsScenes = nil
            gaps().scenesOn(group == "play" and "play" or true)
            say("gaps: watching selected scenes until reload in " ..
                (group == "play" and "play mode." or "watch mode. C7 is off."))
            if group == "watch" then gaps().watchFriendly() end
        elseif group == "editmode" then
            gaps().readEditMode()
        elseif group == "companions" then
            gaps().companions()
        elseif focused then
            gaps().startBatch(group)
        elseif msg == "gaps items" then
            gaps().refreshItems()
        else
            gaps().treeNodesOnly(function(value, err)
                if not value then say("gaps: " .. err) return end
                gaps().put("S4", value)
                say("gaps: S4 node lists read. /reload to save")
            end)
        end
        return
    end
    if msg == "build" then build()
    elseif msg == "inventory" or msg:match("^inventory%s") then
        if valueRun or collectBusy or (CTProbeDB and CTProbeDB.collect and CTProbeDB.collect.running) then
            say("inventory: wait for the existing scan to finish")
        else
            ctNS.inventory(msg:match("^inventory%s*(.-)%s*$"))
        end
    elseif msg == "tablecheck" then ctNS.tableCheck()
    elseif msg == "tablekeys" then say("tablekeys: disabled because the client can block table marking")
    elseif msg == "behavior" then measureBehavior()
    elseif msg == "clear" then if log then wipe(log) end; say("cleared")
    elseif msg == "now" then probe()
    elseif msg == "tooltip" then tooltip()
    elseif msg:match("^tooltip scan") then measureScan(msg:match("^tooltip scan%s*(%S*)"))
    elseif msg == "measure" then measureStatus()
    elseif msg == "measure widgets" then measureWidgets()
    elseif msg:match("^collect") then collect(msg:match("^collect%s*(%S*)"))
    elseif msg:match("^item") then measureItem(msg:match("^item%s*(.-)%s*$"))
    elseif msg == "record arm" or msg:match("^record arm ") then arm(msg:match("^record arm%s+(.+)$"))
    elseif msg == "record status" then status()
    elseif msg == "record" then record()
    elseif msg:match("^record%s+[%a_][%w_%.]*%s*%(") then recordOne(msg:match("^record%s+(.+)$"))
    elseif msg:match("^budget") then budget(msg:match("^budget%s*(%S*)"))
    elseif msg:match("^gaps") then gaps().command(msg:match("^gaps%s*(.-)%s*$"))
    elseif msg == "shapes" then shapes()
    elseif msg == "values" or msg:match("^values%s+%d+$") then valuesCommand(msg:match("^values%s+(%d+)$"))
    elseif msg:match("^harvest") then harvest(msg:match("^harvest%s*(.-)%s*$"))
    elseif msg == "life" then
        for _, l in ipairs(log or early) do if l:find("life", 1, true) then print(l) end end -- the whole log, all sessions
    elseif msg:match("^taint") then taint(msg:match("^taint%s*(%S*)"))
    else say("button=" .. tostring(b and b:IsShown()) .. "; /ctp inventory, tablecheck, measure, item <id>, tooltip scan, now, taint, tooltip, budget, record, record <call>, record arm, eventtypes on or off, evidence on or off, harvest, shapes, values, collect, gaps, life, clear") end
end
