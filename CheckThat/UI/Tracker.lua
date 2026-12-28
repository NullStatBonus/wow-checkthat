-- The category tracker and picker share a compact panel. The host owns the
-- run, picks and saved position. LTT owns controls, paging input and focus.
local _, ns = ...
local L, App, A, Card = ns.L, ns.App, ns.Adapter, ns.Card
local Tracker = {}
ns.Tracker = Tracker

local WIDTH, ROW, MAXROWS, MAX_HEIGHT = 380, 20, 14, 500
local leaving = false

local function cfg()
    return (ns.addon and ns.addon.db and ns.addon.db.profile.card) or ns.defaults.profile.card
end

local function place(frame, parent, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
end

local function label(parent, font, width)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    return text
end

local function shell(v)
    local lib = assert(ns.LTTProvider(17, "NewPanel", "NewCloseButton", "NewMove", "NewStatus", "ApplySurface"))
    local win, paint = lib.NewPanel(UIParent, nil, ns.Settings.Style(true))
    win:Hide()
    win:SetSize(WIDTH, 80)
    win:SetMovable(true); win:EnableMouse(true); win:SetClampedToScreen(true); win:RegisterForDrag("LeftButton")
    assert(ns.Review.Movable(win, v.position, v.owner.ApplyPosition))
    v.close = assert(lib.NewCloseButton(win, {onClose = v.owner.Hide, closeStyle = ns.CloseStyle(lib)}))
    v.title = label(win, "GameFontHighlight", WIDTH - 54)
    v.title:SetText(v.titleText)
    place(v.title, win, 12, 9)
    v.status = assert(lib.NewStatus(win))
    -- Nonvisual layout group. Hide the entire binding, including any partially
    -- constructed commands, before displaying one retry action.
    v.body = CreateFrame("Frame", nil, win)
    v.body:SetAllPoints(win)
    v.more = label(v.body, "GameFontHighlightSmall", WIDTH - 24)
    v.caption = label(v.body, "GameFontHighlightSmall", WIDTH - 174)
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta) if not v.failed then v.page(-delta) end end)
    win:HookScript("OnHide", function()
        if v.position and not leaving then cfg().trackerOpen = false end
    end)
    win:RegisterEvent("PLAYER_REGEN_DISABLED"); win:RegisterEvent("PLAYER_REGEN_ENABLED")
    win:SetScript("OnEvent", v.owner.Refresh)
    v.frame, v.paint = win, paint
    _G[v.name] = win
    A.SpecialFrame(v.name)
    if v.position then v.owner.ApplyPosition() else win:SetPoint("CENTER") end
end

-- Windows stay usable if one constructor goes missing. Retry paints the
-- current model. It never repeats the click or the operation that preceded it.
local function render(v)
    local lib = assert(ns.LTTProvider(18, "NewControl", "ApplySurface", "NewStatus", "NewMove",
        "NewCloseButton", "NewPanel", unpack(v.required)))
    local c = cfg()
    local bg, ink = (c.backgroundOpacity or 90) / 100, (c.textOpacity or 100) / 100
    v.frame:SetScale((c.scale or 100) / 100)
    assert(lib.ApplySurface(v.paint, bg, ink, ink))
    ns.Ink(v.title, ns.INK)
    v.title:SetAlpha(ink); v.status.frame:SetAlpha(ink)
    v.more:SetAlpha(ink); v.caption:SetAlpha(ink)
    v.up = v.up or ns.Command(v.body, L["Previous"], 82, 24, function() v.page(-MAXROWS) end)
    v.down = v.down or ns.Command(v.body, L["Next"], 82, 24, function() v.page(MAXROWS) end)
    v.up.ctCommand.SetOpacity(bg, ink, ink)
    v.down.ctCommand.SetOpacity(bg, ink, ink)
    v.more:Hide(); v.up:Hide(); v.down:Hide(); v.status.frame:Hide()
    v.render(lib, bg, ink)
    v.body:SetShown(ink > 0)
end

local function refresh(v)
    if not (v.frame and v.frame:IsShown()) or v.failed then return end
    if pcall(render, v) then return end
    App.Log(v.name .. " presentation unavailable")
    v.failed = true
    v.body:Hide()
    v.status.frame:SetAlpha(1)
    place(v.status.frame, v.frame, 12, 34)
    local ok, height = pcall(v.status.Render, WIDTH - 24, "error", L["Unavailable"],
        L["The category list could not be displayed."], L["Retry"], function()
            if not (v.failed and v.frame:IsShown()) then return end
            v.failed = false
            v.owner.Refresh()
        end)
    if ok and height then
        v.frame:SetHeight(46 + height)
        v.status.frame:Show()
    else
        v.frame:Hide()
        ns.Slash.Print(L["The category list could not be displayed. Try again."])
    end
end

local function open(v)
    if not v.frame and not pcall(shell, v) then
        ns.Slash.Print(L["The category list could not be displayed. Try again."])
        return
    end
    v.failed = false
    v.frame:Show()
    v.owner.Refresh()
    return v.frame:IsShown()
end

local function paging(v, total, visible, y)
    place(v.more, v.body, 12, y)
    v.more:SetText(L["Showing %d to %d of %d. Use the mouse wheel to see more."]:format(v.offset + 1, v.offset + visible, total))
    v.more:Show()
    ns.DisableCommand(v.up, v.offset == 0 and L["First page"] or nil)
    ns.DisableCommand(v.down, v.offset + visible == total and L["Last page"] or nil)
    v.up:Show(); v.down:Show()
end

Tracker.Panel = {open = open, refresh = refresh, label = label, place = place, paging = paging,
    width = WIDTH, maxRows = MAXROWS}

local v = {owner = Tracker, name = "CheckThatCategories", titleText = L["Categories"],
    position = "trackerPos", required = {"NewTracker", "NewActionMenu"}, filterId = "all", offset = 0}
Tracker.window = v

function Tracker.ApplyPosition()
    local win = v.frame
    if not win then return end
    local pos = cfg().trackerPos
    win:ClearAllPoints()
    if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else win:SetPoint("LEFT", UIParent, "LEFT", 20, 0) end
end

-- Expand downwards whatever anchor a profile saved.
local function setHeight(height)
    if math.abs(v.frame:GetHeight() - height) < 0.01 then return end
    local top, left = v.frame:GetTop(), v.frame:GetLeft()
    v.frame:SetHeight(height)
    if type(top) == "number" and type(left) == "number" then
        v.frame:ClearAllPoints(); v.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
end

function Tracker.MenuOpen()
    return (v.menu and v.menu.frame:IsVisible()) or (v.filter and v.filter.menu.frame:IsVisible())
end

function v.page(direction)
    if not v.run or not v.body:IsVisible() then return false end
    local nextOffset = math.max(0, math.min(v.offset + direction, v.total - MAXROWS))
    if nextOffset == v.offset then return false end
    v.offset = nextOffset
    Tracker.Refresh()
    return true
end

local function current(id)
    if v.body:IsVisible() and App.Current() == v.run and v.run and v.run.revision == v.revision then
        return v.byId[id]
    end
end

local function expand(id)
    local entry = current(id)
    if not entry or entry.step then return end
    local key = entry.cat.id
    v.expanded[key] = not v.expanded[key] or nil
    App.Log(("tracker %s %s"):format(v.expanded[key] and "expand" or "collapse", key))
    Tracker.Refresh()
end

local function more(id)
    local entry = current(id)
    if not entry or entry.step or A.InCombat() or v.run.endedAt or Card.NoteOpen() then return end
    if v.menu.frame:IsVisible() then
        v.menu.Close()
        if v.menuId == id then return end
    end
    v.filter.menu.Close()
    local items = Card.CategoryItems(entry.cat)
    if (App.RerunCount(ns.Run.FAILED) or 0) > 0 then
        items[#items + 1] = {L["Rerun failed and unverified steps in all categories"], function() Card.AskRerun(ns.Run.FAILED) end}
    end
    if #items == 0 then
        ns.Slash.Print(L["Nothing to do in %s: it has no open step and no result to rerun."]:format(ns.Slash.Esc(entry.cat.title)))
        return
    end
    local choices = {}
    for i, item in ipairs(items) do choices[i] = {id = tostring(i), title = item[1]} end
    local anchor = v.rows.Anchor(id, "secondary", v.menu.Close)
    if not anchor then return end
    v.menuId = id
    v.menu.Open(anchor, choices, function(key)
        local action = items[tonumber(key)]
        if action and current(id) == entry and not A.InCombat() and not Card.NoteOpen() then action[2]() end
    end, WIDTH - 30)
end

local function jump(id)
    local entry = current(id)
    if not entry or not entry.target or v.run.endedAt or Card.NoteOpen() then return end
    local ok, err = App.ShowStep(entry.target)
    if not ok then ns.Slash.Print(err); Tracker.Refresh(); return end
    v.selected, v.current = id, entry.target
    Card.EndHold()
    Card.Show()
end

local function bind(lib)
    v.menu = v.menu or assert(lib.NewActionMenu(v.body))
    v.rows = v.rows or assert(lib.NewTracker(v.body, {
        rowHeight = ROW, search = false, fit = true, expandIcon = "plain", outline = false,
        items = function() return v.items end, selected = function() return v.selected end,
        select = jump, expand = expand, secondary = more, page = v.page,
    }))
    v.filter = v.filter or assert(lib.NewControl(v.body, {
        kind = "dropdown", width = 120, emphasis = "quiet", align = "right",
        choices = {{id = "all", title = L["All checks"]}, {id = "open", title = L["Open"]},
            {id = "review", title = L["Needs review"]}},
        get = function() return v.filterId end,
        disabled = function() if A.InCombat() then return L["Wait until combat ends."] end end,
        set = function(id)
            if not v.body:IsVisible() or A.InCombat() then return end
            v.filterId, v.offset, v.fromTop = id, 0, true
            Tracker.Refresh()
        end,
    }))
end

local STEP_MARK = {
    pass = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t", fail = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12|t",
    partial = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12|t", unverified = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12|t",
}

local function collect(cats, run)
    local rows, targets = {}, {}
    local currentStep = ns.Run.CurrentId(run)
    if currentStep ~= v.current then
        v.current = currentStep
        local category = currentStep and run.cat[currentStep]
        v.selected = category and ("category:" .. category) or nil
    end
    local blocked = Card.NoteOpen() and L["Save or cancel the note first."] or run.endedAt and L["This run has ended."]
    -- Resolve a category to a step without picking it. A step and category
    -- can have the same ID, so pass only the exact step to ShowStep.
    for _, id in ipairs(run.order) do
        local cat, state = run.cat[id], run.steps[id].verdict
        if not targets[cat] and not (run.bg and run.bg[id]) and (state == "pending" or state == "unverified") then
            targets[cat] = id
        end
    end
    for _, c in ipairs(cats) do
        local counts = c.counts
        if v.filterId == "all" or (v.filterId == "open" and c.picked and targets[c.id] and not run.endedAt)
            or (v.filterId == "review" and counts.fail + counts.partial + counts.unverified > 0) then
            rows[#rows + 1] = {cat = c, target = c.picked and targets[c.id]}
            if v.expanded[c.id] then
                for _, step in ipairs(App.CategorySteps(c.id)) do
                    rows[#rows + 1] = {cat = c, step = step, target = step.offered and step.id}
                end
            end
        end
    end
    v.total = #rows
    local visible = math.min(v.total, MAXROWS)
    v.offset = math.max(0, math.min(v.offset, v.total - visible))
    for i = 1, visible do
        local entry = rows[v.offset + i]
        local c, step = entry.cat, entry.step
        local item = {disabledReason = blocked}
        if step then
            item.id = "step:" .. step.id
            local word = (STEP_MARK[step.verdict] and STEP_MARK[step.verdict] .. " " or "") .. step.word
            item.indent, item.separator = 47, true
            item.title = step.title .. "  " .. Card.Colored(word, Card.STEP_STATE[step.verdict])
            item.tip = L["%s (%s)"]:format(step.title, step.word)
            if entry.target then item.tip = item.tip .. "\n" .. L["Click to show this step."]
            else item.disabledReason = step.word end
        else
            item.id = "category:" .. c.id
            item.title = c.title .. "  " .. Card.Colored(App.RowDetail(c), c.state)
            item.tip = App.CategoryLine(c)
            if entry.target then item.tip = item.tip .. "\n" .. L["Go to first open step: %s"]:format(c.title)
            else item.disabledReason = L["No open step. Use More for other actions."] end
            local open = not not v.expanded[c.id]
            item.expand = {expanded = open, title = open and L["Hide the steps of this category."] or L["Show the steps of this category."]}
            item.secondary = {icon = "more", title = L["More for %s"]:format(c.title),
                disabledReason = blocked or A.InCombat() and L["Wait until combat ends."] or nil}
        end
        v.items[i], v.byId[item.id] = item, entry
    end
    return visible
end

function v.render(lib, bg, ink)
    bind(lib)
    local cats, overall, sum, run = App.Categories()
    if v.run ~= run then
        v.run, v.expanded, v.offset, v.fromTop, v.selected, v.current = run, {}, 0, true, nil, nil
        v.filterId = "all"
    end
    v.items, v.byId, v.revision = {}, {}, run and run.revision
    v.rows.frame:SetAlpha(ink)
    v.menu.SetOpacity(bg, ink, ink)
    if not v.divider then
        v.divider = v.body:CreateTexture(nil, "ARTWORK")
        v.divider:SetSize(WIDTH - 24, 1)
        v.divider:SetColorTexture(.22, .26, .30, 1)
    end
    v.divider:Hide()
    v.filter.SetOpacity(bg, ink, ink)
    v.caption:SetShown(not not cats)
    v.filter.frame:SetShown(not not cats)
    local top = 32
    local visible = 0
    if cats then
        v.caption:SetText(Card.Caption(overall, sum))
        place(v.caption, v.body, 12, 35)
        place(v.filter.frame, v.body, WIDTH - 132, 32)
        assert(v.filter.Refresh())
        top = math.max(40 + v.filter.frame:GetHeight(), 43 + v.caption:GetStringHeight())
        visible = collect(cats, run)
    end
    local footer = v.total and v.total > visible and 80 or 10
    local limit = math.min(MAX_HEIGHT, UIParent:GetHeight() / v.frame:GetScale() - 24) - top - footer
    local ok, height = v.rows.Refresh(WIDTH - 24, math.max(ROW, math.floor(limit)), v.fromTop or v.lastOffset ~= v.offset)
    assert(ok)
    v.fromTop, v.lastOffset = nil, v.offset
    v.rows.frame:SetShown(visible > 0)
    if visible == 0 then
        place(v.status.frame, v.frame, 12, top)
        v.status.frame:Show()
        setHeight(top + v.status.Render(WIDTH - 24, "info", cats and L["No matching checks"] or L["No run"],
            cats and L["Choose a different filter."] or L["Start a checklist to see its categories."]) + 10)
        return
    end
    place(v.rows.frame, v.body, 12, top)
    if v.total > visible then
        local y = top + height + 22
        paging(v, v.total, visible, y)
        place(v.divider, v.body, 12, y - 10)
        v.divider:SetShown(bg > 0)
        place(v.up, v.body, WIDTH - 180, y + 22)
        place(v.down, v.body, WIDTH - 94, y + 22)
    end
    setHeight(top + height + footer)
end

function Tracker.Refresh() refresh(v) end
function Tracker.ApplyAppearance() Tracker.Refresh() end

function Tracker.Show()
    if open(v) then
        cfg().trackerOpen = true
        App.Log("tracker open")
    end
end

function Tracker.Hide()
    cfg().trackerOpen = false
    if v.frame then v.frame:Hide() end
end

function Tracker.Leaving() leaving = true end

function Tracker.Toggle()
    if v.frame and v.frame:IsShown() then Tracker.Hide() else Tracker.Show() end
end

ns.Start(function()
    if cfg().trackerOpen then Tracker.Show() end
end)
