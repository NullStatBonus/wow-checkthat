-- Read-only run review, independent of which step is open on the card.
local _, ns = ...
local L, App, A = ns.L, ns.App, ns.Adapter
local Review = {}
ns.Review = Review

local moving, watching
local function visible(view) return view and view.frame:IsVisible() end
local function covered()
    return visible(Review.confirm) or visible(Review.menu)
        or (ns.Export and ns.Export.IsOpen and ns.Export.IsOpen())
end

function Review.BlocksKeys()
    return moving or covered() or visible(Review.window) or A.Editing()
        or (ns.Tracker and ns.Tracker.MenuOpen and ns.Tracker.MenuOpen())
        or (ns.Options and ns.Options.IsOpen and ns.Options.IsOpen())
end

local function watchCombat()
    if not watching then watching = ns.Listen(ns.addon, "PLAYER_REGEN_DISABLED", Review.Cancel) end
end

-- Record a point on drag stop only. Hiding, Escape or a profile change cancels the move.
function Review.Movable(frame, field, place)
    local lib = ns.LTTProvider(17, "NewMove")
    if not lib then return false end
    local function owner() return ns.addon.db.profile.card end
    local function point()
        local p, _, rp, x, y = frame:GetPoint()
        if p then return {p, rp, x, y} end
    end
    local session, temporary
    local function escape(self, key)
        if session and key == "ESCAPE" and not A.InCombat() then
            self:SetPropagateKeyboardInput(false)
            if moving then moving() end
        end
    end
    local move = lib.NewMove({
        owner = owner, locked = function() return owner().locked or A.InCombat() or false end,
        preview = function()
            if not field then temporary = point() end
            frame:SetScript("OnKeyDown", escape)
            frame:SetPropagateKeyboardInput(true)
            frame:EnableKeyboard(true)
            frame:StartMoving()
        end,
        stop = function() frame:StopMovingOrSizing() end,
        candidate = point,
        commit = function(pos, profile)
            if field then profile[field] = pos else temporary = pos end
        end,
        apply = function()
            if place then place()
            elseif temporary then
                frame:ClearAllPoints()
                frame:SetPoint(temporary[1], UIParent, temporary[2], temporary[3], temporary[4])
            end
        end,
        finish = function()
            moving, session = nil, nil
            frame:SetScript("OnKeyDown", nil)
            frame:EnableKeyboard(false)
            if field == "pos" then ns.Card.PlaceSecure() end
        end,
    })
    if not move then return false end
    local function cancel() if session then move.Cancel(session) end end
    frame:SetScript("OnDragStart", function()
        if moving or A.InCombat() then return end
        watchCombat()
        session = move.Begin()
        if session then moving = cancel end
    end)
    frame:SetScript("OnDragStop", function() if session then move.Done(session) end end)
    frame:HookScript("OnHide", cancel)
    return true
end

local function closePrompt()
    if visible(Review.confirm) then Review.confirm.Close() end
end

function Review.Confirm(lib, text, accept, cancel, names)
    watchCombat()
    if Review.factory ~= lib.NewConfirmation then
        Review.confirm = lib.NewConfirmation(UIParent, { style = ns.Settings.Style() })
        Review.factory = lib.NewConfirmation
    end
    local dialog = Review.confirm
    if not dialog or not dialog.Open then return false end
    local profile = ns.addon.db.profile
    local id = App.ShownId()
    local function current()
        if A.InCombat() then return false, L["Wait until combat ends."] end
        if profile ~= ns.addon.db.profile or id ~= App.ShownId() then
            return false, L["The run or profile changed. Cancel and try again."]
        end
        return true
    end
    return dialog.Open({
        title = names.title or L["CheckThat"], summary = text:gsub("%%%%", "%%"), label = L["Confirm"],
        reason = L["Review this change before you continue."],
        confirmTitle = names.confirm, cancelTitle = L["Cancel"], canConfirm = current,
        confirm = accept, cancel = cancel,
    })
end

function Review.Cancel()
    if moving then moving() end
    closePrompt()
    if visible(Review.menu) then Review.menu.Close() end
end

function Review.Menu(owner, items)
    if visible(Review.menu) then Review.menu.Close(); return true end
    local lib = ns.LTTProvider(18, "NewActionMenu", "NewPanel")
    if not lib or A.InCombat() then return false end
    watchCombat()
    local menu = Review.menu
    if not menu or Review.menuFactory ~= lib.NewActionMenu then
        if menu then menu.Close() end
        menu = lib.NewActionMenu(owner)
        Review.menu, Review.menuFactory = menu, lib.NewActionMenu
    end
    local entries = {}
    for i, item in ipairs(items) do entries[i] = { id = tostring(i), title = item[1] } end
    local id = App.ShownId()
    return menu and menu.Open(owner, entries, function(i)
        if id == App.ShownId() and not A.InCombat() then items[tonumber(i)][2]() end
    end)
end

local labels = { pass = L["Passed"], partial = L["Partial"], fail = L["Failed"], skip = L["Skipped"],
    unverified = L["Unverified"], pending = L["Open"], inapplicable = L["Does not apply"], deselected = L["Not selected"] }
local filters = { {id="all", title=L["All results"]}, {id="review", title=L["Needs review"]} }
for _, key in ipairs({ "pending", "pass", "partial", "fail", "skip", "unverified", "inapplicable" }) do
    filters[#filters + 1] = { id = key, title = labels[key] }
end

local function provider()
    return ns.LTTProvider(18, "NewWindow", "NewPanel", "NewStatus", "NewDataTable", "NewScrollArea",
        "NewControl", "NewActionMenu")
end
function Review.Available() return provider() ~= nil end

local selected, filter, runId, resetOffset
local function live() return runId and App.db.runs[runId] end
local function include(verdict)
    return filter == "all" or filter == verdict
        or filter == "review" and (verdict == "fail" or verdict == "unverified" or verdict == "partial")
end

local function build(lib)
    local function render(body, width, v)
        local run = live()
        if not run then return 1 end
        local listWidth = math.max(100, width - 134)
        if not v.filter then
            v.filter = lib.NewControl(body, { kind="dropdown", width=listWidth, choices=filters,
                get=function() return filter end, set=function(value)
                    filter, resetOffset = value, true
                    v.Refresh()
                end })
            v.filter.frame:SetPoint("TOPLEFT")
            v.focus = ns.Command(body, L["Focus actions"], 126, 28, function()
                if not (covered() or A.InCombat()) and v.FocusAction then v.FocusAction(1) end
            end)
            v.focus:SetPoint("TOPRIGHT")
            v.table = lib.NewDataTable(body, { columns={
                {id="title", title=L["Check"], weight=2}, {id="word", title=L["Result"]} },
                rowHeight=24, rowSeparator=true, empty=L["No matching results."], selected=function() return selected end,
                select=function(id)
                    selected = id
                    v.details.frame:SetVerticalScroll(0)
                    v.Refresh()
                end })
            v.totals = lib.NewStatus(body)
            v.totals.frame:SetPoint("TOPLEFT", 0, -36)
            v.details = lib.NewScrollArea(body)
            v.detail = v.details.body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            v.detail:SetJustifyH("LEFT")
            v.detail:SetWordWrap(true)
            v.detail:SetPoint("TOPLEFT")
        end
        v.filter.Refresh(listWidth)
        ns.DisableCommand(v.focus, A.InCombat() and L["Wait until combat ends."] or nil)
        local rows, detail = {}, nil
        local plan = App.db.planStore[run.planDigest or ""]
        local titles = {}
        for _, section in ipairs(plan and plan.sections or {}) do
            for _, step in ipairs(section.steps) do titles[step.id] = step.title end
        end
        for _, id in ipairs(run.order) do
            local rec = run.steps[id]
            if rec and include(rec.verdict) then
                local title = titles[id] or id
                local word = labels[rec.verdict] or L["Unknown"]
                rows[#rows+1] = { id=id, title=title, tip=title,
                    word=ns.Card.Colored(word, ns.Card.STEP_STATE[rec.verdict]) }
                if id == selected then
                    local attempts = rec.attempts or {}
                    local last = attempts[#attempts]
                    if last and not last.verdict and #attempts > 1 then last = attempts[#attempts-1] end
                    detail = title .. " — " .. word .. "\n" .. (last and last.note and ns.Slash.Esc(last.note) or L["No note for this step."])
                    for _, outcome in ipairs(last and last.outcomes or {}) do
                        if not outcome.diagnostic and outcome.result ~= "pass" and type(outcome.why) == "string" then
                            detail = detail .. "\n" .. ns.Card.Why(outcome.why, run.addon)
                        end
                    end
                end
            end
        end
        local counts = ns.Run.Counts(run)
        local line = L["%d passed · %d partial · %d failed\n%d skipped · %d unverified · %d pending"]:format(
            counts.pass, counts.partial, counts.fail, counts.skip, counts.unverified, counts.pending)
        local totalsHeight = v.totals.Render(width, "info", L["All results"], line)
        v.table.frame:ClearAllPoints()
        v.table.frame:SetPoint("TOPLEFT", 0, -36 - totalsHeight)
        local height = math.max(96, math.floor((v.frame:GetHeight()-168-totalsHeight)*.68))
        local y = height + 44 + totalsHeight
        v.table.Render(rows, width, height, nil, resetOffset and 0 or nil)
        v.detail:SetWidth(width-28)
        v.detail:SetText(detail or L["Select a row to read the full title and note."])
        local dh = math.max(48, v.frame:GetHeight()-y-154)
        v.details.frame:ClearAllPoints()
        v.details.frame:SetPoint("TOPLEFT", 0, -y)
        v.details.Refresh(width, dh, v.detail:GetStringHeight()+6, resetOffset and 0 or nil)
        resetOffset = nil
        return y + dh
    end
    return lib.NewWindow({ title = L["Results"], width=630, height=520, style=ns.Settings.Style(), closeStyle=ns.CloseStyle(lib), render=render,
        status=function()
            local run = live()
            if not run then return L["There is no run."] end
            local title = ns.Slash.Esc(App.RunText(runId))
            if run.endedAt then title = L["%s · %s"]:format(runId, title) end
            return L["%s · %s"]:format(run.client or L["Unknown"], title)
        end,
        actions={
            { title=L["Export results"], run=function(v)
                if live() and not covered() then
                    if v.BlurAction then v.BlurAction() end
                    ns.Card.ExportNow(runId)
                end
            end },
            { title=L["Close"], run=function(v) v.Close() end },
        }
    })
end

function Review.Show(id)
    local target = App.db.runs[id or App.ShownId() or ""]
    local lib = provider()
    if not target or not lib then return false end
    if Review.windowFactory ~= lib.NewWindow then
        if Review.window then Review.window.Close() end
        Review.window, Review.windowFactory = build(lib), lib.NewWindow
    end
    local v = Review.window
    if not v then return false end
    if runId ~= target.runId then
        runId, selected, filter, resetOffset = target.runId, nil, "all", true
        v.scroll:SetVerticalScroll(0)
    end
    v.Open()
    return true
end

function Review.Refresh()
    local v = Review.window
    if not v or not runId then return end
    if not live() or not Review.Available() then
        runId, selected = nil, nil
        v.Close()
        v.detail:SetText("")
        v.table.Render({}, 160, 100, nil, 0)
        v.status:SetText("")
    elseif visible(v) then v.Refresh() end
end
