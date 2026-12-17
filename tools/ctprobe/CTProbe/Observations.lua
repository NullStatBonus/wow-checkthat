-- One opt-in window per build. The passive listener owns the frame and stop path.
local ns = select(2, ...)
local scores = { START=true, PLAYER_ENTERING_WORLD=true, PLAYER_REGEN_ENABLED=true,
    UPDATE_BATTLEFIELD_SCORE=true, PVP_MATCH_COMPLETE=true }

function ns.startObservations(key, era, register, say)
    local db = CTProbeDB.observations or {}
    local w = {revision=1, registered={}, samples={}, seen={}, skipped=0, errors=0}
    -- Retain one previous window for recovery. Never compare it as current evidence.
    local old = db[key]
    if old then
        old.previous = nil
        w.previous = old
    end
    db[key], CTProbeDB.observations = w, db
    local events = {"PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "UPDATE_BATTLEFIELD_SCORE",
        "PVP_MATCH_COMPLETE", "QUEST_COMPLETE", "ACHIEVEMENT_EARNED"}
    if not era then
        events[7], events[8] = "TRADE_SHOW", "TRADE_CLOSED"
        events[9], events[10] = "PLAYER_TRADE_CURRENCY", "TRADE_CURRENCY_CHANGED"
    end
    for _, name in ipairs(events) do
        w.registered[name] = register(name)
        if not w.registered[name] then say("evidence: unavailable " .. name) end
    end
    local function put(name, row)
        local first = w.samples[name]
        -- Replace an incomplete snapshot as a unit. Never splice different callbacks.
        if not first or (row.display and not first.display)
            or (row.signature and not first.signature) or (row.count and row.count > 0 and first.count == 0) then
            w.samples[name] = row
        end
    end
    local attempts, lastScore = {}, nil
    local function observe(event, ...)
        w.seen[event] = (w.seen[event] or 0) + 1
        if InCombatLockdown() or select("#", ...) > 16 then w.skipped = w.skipped + 1; return end
        local score = scores[event]
        if score and event == "UPDATE_BATTLEFIELD_SCORE" then
            local now = GetTime()
            if lastScore and now - lastScore < 2 then w.skipped = w.skipped + 1; return end
            lastScore = now
        end
        local n = (attempts[event] or 0) + 1
        if n > (score and 64 or 8) then w.skipped = w.skipped + 1; return end
        attempts[event] = n
        local ok = pcall(score and ns.scoreEvidence or ns.contextEvidence, era, put, event, ...)
        if not ok then w.errors = w.errors + 1 end
    end
    observe("START")
    return w, observe
end
