-- One recording session for each client (#1086). Log in, then follow the line on the screen: fight one monster, /reload, log out.
-- Answers: the order of events and timers with a time and a frame (#1080, #66), edit box text (#1074), repeated sounds (#882), damaged
-- saved files (#1060, with CTProbeFileA to C), execution warnings (#509), two texts anchored to each other, and a picture of a gradient
-- over an image and the game's font shadows.
-- The name starts with "!" so that it loads before CheckThat and hears the warnings of CheckThat's own load.
-- PRIVACY: it saves event names, numbers and its own made-up values. No names, chat or items. Another addon's name is saved as "other".
local ADDON = ...
local MAX_LOG, MAX_LOADS, MAX_REPEAT = 900, 6, 40
local db, build
local load = { log = {} }
local frames = 0
local function clock() return GetTimePreciseSec and GetTimePreciseSec() or debugprofilestop() / 1000 end
local started = clock()

-- One row: what, the seconds since this file ran, the frame count, the frame's own time, logged in, combat lockdown, extra.
-- An event that repeats a lot keeps its first rows and a count, so that it cannot push out the rows of a fight or a logout.
local NOISY = { SPELLS_CHANGED = true, UPDATE_BINDINGS = true, LUA_WARNING = true, ADDON_LOADED = true }
local function note(what, extra)
    if NOISY[what] then
        load.counts = load.counts or {}
        load.counts[what] = (load.counts[what] or 0) + 1
        if load.counts[what] > MAX_REPEAT then return end
    end
    if #load.log >= MAX_LOG then load.dropped = (load.dropped or 0) + 1; return end
    load.log[#load.log + 1] = { what, clock() - started, frames, GetTime(), IsLoggedIn() and true or false, InCombatLockdown() and true or false, extra }
end
CTProbeSessionNote = note
note("file")
local function later(seconds, what, fn)
    C_Timer.After(seconds, function() note("timer:" .. what); if fn then fn() end end)
end
later(0, "file+0")
later(1, "file+1")

local function returns(fn, ...)
    local function pack(ok, ...)
        local first, second = ...
        if type(first) ~= "boolean" then first = type(first) end
        return { ok = ok, n = select("#", ...), first = first, second = type(second) }
    end
    return pack(pcall(fn, ...))
end

-- What to do next, on the screen.
local panel = CreateFrame("Frame", nil, UIParent)
panel:SetSize(620, 54); panel:SetPoint("TOP", 0, -120); panel:SetFrameStrata("DIALOG")
local back = panel:CreateTexture(nil, "BACKGROUND"); back:SetAllPoints(); back:SetColorTexture(0, 0, 0, 0.85)
local line = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); line:SetPoint("CENTER"); line:SetWidth(600)
local function say(text) line:SetText("CTProbeSession: " .. text) end
local state -- db.state[build]: which parts are done
local function nextStep()
    if not state.tests then say("working. Please wait and do not type.")
    elseif not state.combat then say("Step 1 of 3. Fight one easy monster until combat ends.")
    elseif not state.reload then say("Step 2 of 3. Type /reload")
    else say("Step 3 of 3. Log out to the character screen. Then you are done.") end
end

-- Runs one part and always goes on: an error or a part that never ends is recorded, and the next part starts.
local function part(name, seconds, fn, done)
    local ended
    local function finish(problem)
        if ended then return end
        ended = true
        if problem then load.problems = load.problems or {}; load.problems[name] = tostring(problem):sub(1, 200) end
        done()
    end
    C_Timer.After(seconds, function() finish("did not end in " .. seconds .. " s") end)
    local ok, err = pcall(fn, function() finish() end)
    if not ok then finish(err) end
end

local function editBoxes(done)
    local out = {}
    local function region(box) for _, r in ipairs({ box:GetRegions() }) do if r:GetObjectType() == "FontString" then return r end end end
    local function box() local b = CreateFrame("EditBox", nil, panel, "InputBoxTemplate"); b:SetAutoFocus(false); b:ClearFocus(); b:EnableMouse(false); b:SetPoint("BOTTOM", 0, -40); return b end
    -- Only the made-up texts are saved as they are.
    local function known(t) return (t == nil and "nil") or ((t == "" or t == "A" or t == "before") and t) or "other" end
    local function read(b) local r = region(b); return { box = known(b:GetText()), region = r and known(r:GetText()) or "none", width = r and r:GetStringWidth() or -1, frame = frames } end
    local old = box(); old:SetSize(120, 20); old:SetText("before")
    later(0.5, "editbox", function()
        local cases = { old = old, sizeFirst = box(), sizeAfter = box(), noSize = box() }
        cases.sizeFirst:SetSize(120, 20)
        for name, b in pairs(cases) do b:SetText("A"); out[name] = { read(b) } end
        cases.sizeAfter:SetSize(120, 20)
        out.afterSetSize = read(cases.sizeAfter) -- the same frame
        local reads = 0
        local watcher = CreateFrame("Frame")
        watcher:SetScript("OnUpdate", function()
            reads = reads + 1
            for name, b in pairs(cases) do table.insert(out[name], read(b)) end
            if reads < 12 then return end
            watcher:SetScript("OnUpdate", nil)
            for _, b in pairs(cases) do b:Hide() end
            load.editBoxes = out
            done()
        end)
    end)
end

local function sounds(done)
    local kit = SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856
    local out = { all = GetCVar("Sound_EnableAllSound"), sfx = GetCVar("Sound_EnableSFX") }
    -- first channel, second channel, seconds between the two calls. false: no channel argument.
    local cases = { { false, false, 0 }, { "SFX", "SFX", 0 }, { "Master", "Master", 0 }, { "SFX", false, 0 }, { false, "SFX", 0 }, { "SFX", "Master", 0 },
        { "SFX", "SFX", 0.05 }, { "SFX", "SFX", 0.2 }, { "SFX", "SFX", 0.5 }, { "SFX", "SFX", 1 } }
    local function play(channel) if channel then return returns(PlaySound, kit, channel) end; return returns(PlaySound, kit) end
    local function run(i)
        local c = cases[i]
        if not c then load.sounds = out; return done() end
        local row = { from = c[1] or "none", to = c[2] or "none", wanted = c[3], first = play(c[1]) }
        local t = clock()
        local function again()
            row.waited, row.second = clock() - t, play(c[2])
            out[#out + 1] = row
            C_Timer.After(2, function() run(i + 1) end)
        end
        if c[3] == 0 then again() else C_Timer.After(c[3], again) end
    end
    run(1)
end

local function texts(done)
    local a, b = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal"), panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    a:SetText("first"); b:SetText("second")
    local out = {}
    local function rect(r) local ok, x, y, w, h = pcall(r.GetRect, r); return { ok = ok, x = ok and x or tostring(x), y = y, w = w, h = h } end
    out.one = returns(a.SetPoint, a, "BOTTOM", b, "TOP", 0, 2)
    out.twoOk, out.twoError = pcall(b.SetPoint, b, "TOP", a, "BOTTOM", 0, -2)
    out.twoError = out.twoError and tostring(out.twoError):sub(1, 200)
    out.first, out.second = rect(a), rect(b)
    out.points = { a:GetNumPoints(), b:GetNumPoints() }
    later(0, "texts", function() out.nextFirst, out.nextSecond = rect(a), rect(b); a:Hide(); b:Hide() end)
    load.texts = out
    done()
end

local FONTS = { "GameFontNormal", "GameFontNormalSmall", "GameFontNormalLarge", "GameFontNormalHuge", "GameFontHighlight", "GameFontHighlightSmall",
    "GameFontHighlightLarge", "GameFontDisable", "GameFontRed", "GameFontGreen", "GameFontBlack", "GameTooltipText", "GameTooltipHeaderText",
    "ChatFontNormal", "NumberFontNormal", "NumberFontNormalSmall", "QuestFont", "QuestTitleFont", "SystemFont_Small", "SystemFont_Shadow_Med1" }
-- Covers the whole screen, so the picture shows nothing of the world or the player.
local cover
local function picture(done)
    cover = CreateFrame("Frame", nil, UIParent)
    cover:SetAllPoints(); cover:SetFrameStrata("TOOLTIP")
    local bg = cover:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.75, 0.75, 0.75, 1)
    load.fonts = {}
    for i, name in ipairs(FONTS) do
        local font = _G[name]
        if font then
            local r, g, b, a = font:GetShadowColor()
            local x, y = font:GetShadowOffset()
            local _, size, flags = font:GetFont()
            load.fonts[name] = { r = r, g = g, b = b, a = a, x = x, y = y, size = size, flags = flags }
            local fs = cover:CreateFontString(nil, "OVERLAY", name)
            fs:SetPoint("TOPLEFT", 40 + (i - 1) % 2 * 380, -40 - math.floor((i - 1) / 2) * 38); fs:SetText(name)
        end
    end
    -- Image alone, then the same image with a gradient: vertical, horizontal, fading out, and set before the image.
    local dark, bright = CreateColor(0.2, 0.1, 0, 1), CreateColor(1, 0.5, 0, 1)
    local clear, white = CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 1)
    for i, c in ipairs({ {}, { "VERTICAL", dark, bright }, { "HORIZONTAL", dark, bright }, { "VERTICAL", clear, white }, { "VERTICAL", dark, bright, true } }) do
        local t = cover:CreateTexture(nil, "ARTWORK")
        t:SetSize(96, 96); t:SetPoint("BOTTOMLEFT", 40 + (i - 1) * 120, 60)
        if c[4] then t:SetGradient(c[1], c[2], c[3]) end
        t:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        if c[1] and not c[4] then t:SetGradient(c[1], c[2], c[3]) end
    end
    later(1, "picture", function()
        load.picture = returns(Screenshot).ok
        later(2, "picture done", done)
    end)
end

local function loadOnDemand()
    note("lod:before")
    local fn = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    local ok, reason = fn("CTProbeSessionLoD")
    note("lod:after", tostring(ok) .. " " .. tostring(reason))
end

local function tests()
    if InCombatLockdown() then return later(2, "wait for combat to end", tests) end
    local parts = { { "load on demand", 5, function(done) loadOnDemand(); done() end }, { "texts", 5, texts }, { "edit boxes", 30, editBoxes },
        { "sounds", 60, sounds }, { "picture", 15, picture } }
    local function run(i)
        if cover then cover:Hide() end
        local p = parts[i]
        if p then return part(p[1], p[2], p[3], function() run(i + 1) end) end
        state.tests = true
        nextStep()
    end
    run(1)
end

local combatId = 0
local function combat(event)
    if event == "PLAYER_REGEN_DISABLED" then
        combatId = combatId + 1
        local id, count = combatId, 0
        later(0, "combat+0")
        -- Short timers, so that one ends close to the end of the fight.
        local ticker, last
        ticker = C_Timer.NewTicker(0.05, function()
            count = count + 1
            if id ~= combatId or count > 12000 then return ticker:Cancel() end -- ten minutes
            if InCombatLockdown() then
                last = ("%.4f frame %d"):format(clock() - started, frames)
                if count <= 3 then note("ticker in combat") end
            else
                note("ticker after lockdown", "the last one in combat: " .. tostring(last))
                ticker:Cancel()
            end
        end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        later(0, "combat end+0")
        later(1, "combat end+1", function() if state and state.tests and not state.combat then state.combat = true; nextStep() end end)
    end
end

local main = CreateFrame("Frame")
main:SetScript("OnUpdate", function() frames = frames + 1; if frames <= 3 then note("OnUpdate") end end)
for _, e in ipairs({ "ADDON_LOADED", "VARIABLES_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "ADDONS_UNLOADING", "PLAYER_LOGOUT",
    "SPELLS_CHANGED", "UPDATE_BINDINGS", "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_IN_COMBAT_CHANGED", "SCREENSHOT_STARTED", "SCREENSHOT_SUCCEEDED", "SCREENSHOT_FAILED", "LUA_WARNING" }) do
    if not pcall(main.RegisterEvent, main, e) then load.missing = load.missing or {}; table.insert(load.missing, e) end
end
main:SetScript("OnEvent", function(_, event, a, b)
    local extra
    if event == "ADDON_LOADED" then
        extra = (a == ADDON or a:find("^CTProbe") or a:find("^Blizzard_") or a == "CheckThat") and a or "other"
        if a == ADDON then
            CTProbeSessionDB = type(CTProbeSessionDB) == "table" and CTProbeSessionDB or {}
            db = CTProbeSessionDB
            local version, number = GetBuildInfo()
            build = tostring(version) .. "." .. tostring(number)
            db.loads, db.state = db.loads or {}, db.state or {}
            db.loads[build], db.state[build] = db.loads[build] or {}, db.state[build] or {}
            state = db.state[build]
            local loads = db.loads[build]
            loads[#loads + 1] = load
            while #loads > MAX_LOADS do table.remove(loads, 1) end
            later(0, "ADDON_LOADED+0")
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        extra = tostring(a) .. " " .. tostring(b)
    elseif event == "LUA_WARNING" then
        -- Only the place in CheckThat's own files is saved, never the text (#509).
        extra = tostring(a):match("CheckThat[/\\][%w_/\\]+%.lua[^%w]*%d*") or "other"
    end
    note(event, extra)
    if event == "PLAYER_LOGIN" then
        load.files = CTProbeFiles
        later(0, "PLAYER_LOGIN+0")
    elseif event == "PLAYER_ENTERING_WORLD" then
        later(0, "PLAYER_ENTERING_WORLD+0")
        if b and state.combat then state.reload = true end
        nextStep()
        if not state.tests and not load.running then load.running = true; later(3, "tests", tests) end
    end
    combat(event)
end)
