-- The probe's own checklist window and the reading schedule. It touches no Blizzard frame: Reader.lua does that.
local ADDON, ns = ...
local VERSION = 1
local BATCH, POLL, SETTLE = 36, 0.25, 3 -- at most BATCH listed frames in a rendered frame (the limit is 40), never while also polling
local LOGIN_DELAY = 5 -- seconds after entering the world before the login reading
local PREFIX = "|cff33ff99CTProbeWindows|r: "

local db, job, elapsedPoll, waiting, announced = nil, nil, 0, {}, false
local login -- the login reading in progress: { index, states }, set LOGIN_DELAY seconds after entering the world
local rows = {}

local panel = CreateFrame("Frame", "CTProbeWindowsFrame", UIParent)
panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -200)
panel:SetWidth(300)
panel:SetFrameStrata("FULLSCREEN_DIALOG")
panel:SetClampedToScreen(true)
panel:SetMovable(true)
panel:EnableMouse(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", panel.StartMoving)
panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
local back = panel:CreateTexture(nil, "BACKGROUND")
back:SetAllPoints()
back:SetColorTexture(0, 0, 0, 1)
local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
title:SetPoint("TOPLEFT", 10, -8)
title:SetWidth(280)
title:SetJustifyH("LEFT")
title:SetText("Open each window once")

local function button(label, width)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(label)
    return b
end
local finish = button("Finish", 90)
finish:SetPoint("BOTTOMLEFT", 10, 8)
local hide = button("Hide", 70)
hide:SetPoint("LEFT", finish, "RIGHT", 8, 0)
hide:SetScript("OnClick", function() panel:Hide() end)

-- Saved with each window: the UI scale can change between two readings.
local function screen()
    local width, height = UIParent:GetSize()
    return { width = math.floor(width * 100 + 0.5) / 100, height = math.floor(height * 100 + 0.5) / 100,
        scale = math.floor(UIParent:GetEffectiveScale() * 10000 + 0.5) / 10000 }
end

local function done(id) return db.windows[id] ~= nil end
local function remaining()
    local n = 0
    for _, w in ipairs(ns.windows) do
        if not w.extra and not done(w.id) and not db.skipped[w.id] then n = n + 1 end
    end
    return n
end

local function refresh()
    for i, w in ipairs(ns.windows) do
        local mark = done(w.id) and "|cff33ff33done|r  " or db.skipped[w.id] and "|cff999999skipped|r  " or ""
        rows[i]:SetText(mark .. w.label .. ": " .. w.key)
    end
    if not db.login then
        title:SetText("Wait... do not open any window yet.")
    elseif remaining() > 0 then
        title:SetText("Open each window once (" .. remaining() .. " left)")
    elseif next(db.skipped) then
        title:SetText("Finished, some windows skipped. Type /reload to save.")
    else
        title:SetText("All required windows are done. Type /reload to save.")
    end
end

local function announce()
    if announced or remaining() > 0 then return end
    announced = true
    db.done = true
    local n = 0
    for _ in pairs(db.windows) do n = n + 1 end
    local what = next(db.skipped) and "finished, some windows skipped, " or "all required windows are done, "
    print(PREFIX .. what .. n .. " read. Type /reload now to save.")
end

finish:SetScript("OnClick", function()
    if not db or not db.login then return end
    for _, w in ipairs(ns.windows) do
        if not done(w.id) then db.skipped[w.id] = true end
    end
    job, waiting = nil, {} -- a finished result does not change
    announced = false
    announce()
    refresh()
end)

do
    local y, heading = -42, false
    for i, w in ipairs(ns.windows) do
        if w.extra and not heading then
            heading = true
            local h = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
            h:SetPoint("TOPLEFT", 10, y - 4)
            h:SetText("Extra, only if you are there")
            y = y - 20
        end
        rows[i] = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        rows[i]:SetPoint("TOPLEFT", 10, y)
        rows[i]:SetJustifyH("LEFT")
        y = y - 14
    end
    panel:SetHeight(-y + 40)
end

-- Windows that are shown and not yet read join the list of windows to watch.
local function poll()
    for _, w in ipairs(ns.windows) do
        if not done(w.id) and not db.skipped[w.id] and not waiting[w.id] then
            for _, top in ipairs(w.tops) do
                if ns.shown(top) then waiting[w.id] = { window = w, frames = 0 } break end
            end
        end
    end
end

local function openTop(w)
    if w.tab and not ns.visible(w.tab) then return end
    for _, top in ipairs(w.tops) do
        if ns.visible(top) then return top end
    end
end

-- One batch of the current window. A window that closes first is dropped and read again the next time it opens.
local function readBatch()
    local w = job.window
    if not openTop(w) then job = nil return end
    -- First pass: note which table each listed path is, so an anchor to a listed frame is named by its path.
    if job.mapping then
        for _ = 1, BATCH do
            local path = w.paths[job.mapping]
            if not path then job.mapping = nil return end
            local frame = ns.resolve(path)
            if frame and not job.known[frame] then job.known[frame] = path end
            job.mapping = job.mapping + 1
        end
        return
    end
    for _ = 1, BATCH do
        local path = w.paths[job.index]
        if not path then
            db.windows[w.id] = { tops = job.tops, frames = job.frames, ui = job.ui }
            db.skipped[w.id], job, announced = nil, nil, false
            refresh()
            announce()
            return
        end
        job.frames[path] = ns.read(path, job.known)
        job.index = job.index + 1
    end
end

local function startJob(w)
    local tops = {}
    for _, top in ipairs(w.tops) do
        if ns.visible(top) then tops[#tops + 1] = top end
    end
    job = { window = w, index = 1, mapping = 1, frames = {}, known = {}, tops = tops, ui = screen() }
end

-- One batch of the login reading.
local function readLogin()
    for _ = 1, BATCH do
        local name = ns.login[login.index]
        if not name then
            db.login, login = login.states, nil
            refresh()
            print(PREFIX .. "ready. Open the listed windows now. /ctwin shows the list again.")
            return
        end
        login.states[name] = ns.loginState(name)
        login.index = login.index + 1
    end
end

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, elapsed)
    if not db or InCombatLockdown() then return end
    if not db.login then
        if login then readLogin() end
        return
    end
    if job then
        readBatch()
        return
    end
    for id, entry in pairs(waiting) do
        if done(id) or not openTop(entry.window) then
            waiting[id] = nil
        else
            entry.frames = entry.frames + 1
            if entry.frames >= SETTLE then
                waiting[id] = nil
                startJob(entry.window)
                return
            end
        end
    end
    elapsedPoll = elapsedPoll + elapsed
    if elapsedPoll >= POLL then
        elapsedPoll = 0
        poll() -- the top frames only, fewer than the limit
        return
    end
end)

local function start()
    local version, build, _, toc = GetBuildInfo()
    local key = tostring(version) .. "." .. tostring(build)
    local saved = type(CTProbeWindowsDB) == "table" and CTProbeWindowsDB
    if not saved or saved.version ~= VERSION or saved.build ~= key or saved.client ~= ns.client then
        saved = { version = VERSION, build = key, toc = toc, client = ns.client, windows = {}, skipped = {} }
    end
    CTProbeWindowsDB, db = saved, saved
    db.ui = screen()
    announced = db.done == true
    refresh()
end

driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:SetScript("OnEvent", function(self, event)
    self:UnregisterEvent(event)
    if event == "PLAYER_LOGIN" then
        start()
        if db.done then
            print(PREFIX .. "this build is already done and saved. /ctwin reset starts over.")
        elseif db.login then
            print(PREFIX .. "open the listed windows. /ctwin shows the list again.")
        else
            print(PREFIX .. "wait a few seconds, and do not open any window yet.")
        end
    else
        C_Timer.After(LOGIN_DELAY, function()
            if db and not db.login then login = { index = 1, states = {} } end
        end)
    end
end)

SLASH_CTPROBEWINDOWS1 = "/ctwin"
SlashCmdList.CTPROBEWINDOWS = function(msg)
    if msg == "reset" and db then
        -- The login readings stay: they are only right just after login.
        local kept, extra = db.login, db.extra
        CTProbeWindowsDB.build = nil
        job, waiting = nil, {}
        start()
        db.login, db.extra = kept, extra
        refresh()
    end
    panel:Show()
end
