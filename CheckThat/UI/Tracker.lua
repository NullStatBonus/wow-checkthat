-- The Categories window: one row per category with its state in words, its counts and a color, for runs with many
-- categories. It is a second movable window, apart from the card. A click on a row opens the items for that category.
-- Only the player's clicks do anything.
local _, ns = ...
local L = ns.L
local App = ns.App
local A = ns.Adapter
local Card = ns.Card

local Tracker = {}
ns.Tracker = Tracker

local win, shared, failedProvider, failedFactory
local list -- the item list that stands in for a context menu (Tracker.ItemList)
local function closeList()
    if list then list:Hide() end
    if shared then shared.menu.Close() end
end
function Tracker.MenuOpen()
    return (list and list:IsVisible()) or (shared and shared.active and shared.menu.frame:IsVisible())
end

local ROW, MAXROWS, WIDTH, MAX_HEIGHT = 20, 14, 380, 500
local offset = 0 -- first row shown (a category or a step): the mouse wheel and the page buttons move it when the list is longer than the window
local shownRun -- the run the list was drawn for
local leaving = false -- the game is logging out or reloading: hiding the window then is not the player closing it
local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }

local function cfg()
    return (ns.addon and ns.addon.db and ns.addon.db.profile.card) or ns.defaults.profile.card
end

local function text(parent, font, w, justify)
    local f = parent:CreateFontString(nil, "OVERLAY", font)
    f:SetWidth(w); f:SetJustifyH(justify or "LEFT"); f:SetWordWrap(false)
    return f
end

local function place(frame, x, y, anchor)
    frame:ClearAllPoints(); frame:SetPoint("TOPLEFT", anchor or win, "TOPLEFT", x, -y)
end

-- Grow and shrink downward: the top edge stays put, whatever point the window hangs from.
local function setHeight(h)
    local top, left = win:GetTop(), win:GetLeft()
    win:SetHeight(h)
    if type(top) == "number" and type(left) == "number" then
        win:ClearAllPoints(); win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
end

local function rowFrame(i)
    local r = win.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, win)
    r:SetSize(WIDTH - 24, ROW)
    r:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    r:GetHighlightTexture():SetAlpha(0.35)
    -- The standard plus and minus buttons of Blizzard's collapsible lists open and close the steps of a category.
    r.toggle = CreateFrame("Button", nil, r)
    r.toggle:SetSize(14, 14); r.toggle:SetPoint("LEFT", 0, 0)
    r.toggle:SetScript("OnClick", function() Tracker.ToggleSteps(r.cat) end)
    r.toggle:SetScript("OnEnter", function(self) A.Tooltip(self, self.tip) end)
    r.toggle:SetScript("OnLeave", function() A.TooltipHide() end)
    r.swatch = r:CreateTexture(nil, "ARTWORK"); r.swatch:SetSize(10, 10); r.swatch:SetPoint("LEFT", 16, 0)
    r.label = text(r, "GameFontHighlightSmall", 98)
    r.arrow = r:CreateTexture(nil, "OVERLAY")
    r.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow"); r.arrow:SetSize(10, 10); r.arrow:SetRotation(-math.pi / 2)
    r.arrow:SetPoint("RIGHT", -2, 0)
    r.detail = text(r, "GameFontHighlightSmall", 215, "RIGHT")
    r:SetScript("OnClick", function(self) if self.stepData then Tracker.StepClick(self) else Tracker.RowMenu(self) end end)
    r:SetScript("OnEnter", function(self) A.Tooltip(self, self.tip) end)
    r:SetScript("OnLeave", function() A.TooltipHide() end)
    win.rows[i] = r
    return r
end

local function build()
    win = CreateFrame("Frame", "CheckThatCategories", UIParent, "BackdropTemplate")
    win:SetSize(WIDTH, 80)
    win:SetMovable(true); win:EnableMouse(true); win:SetClampedToScreen(true); win:RegisterForDrag("LeftButton")
    if not (ns.Review and ns.Review.Movable(win, "trackerPos", Tracker.ApplyPosition)) then
        win:SetScript("OnDragStart", function(self) if not cfg().locked then self:StartMoving() end end)
        win:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local p, _, rp, x, y = self:GetPoint()
            cfg().trackerPos = { p, rp, x, y }
        end)
    end
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta) offset = offset - delta; Tracker.Refresh() end)
    win.texts, win.rows = {}, {}
    win.title = text(win, "GameFontHighlight", 200); place(win.title, 12, 9)
    win.texts[#win.texts + 1] = win.title
    win.title:SetText(L["Categories"])
    -- No overall count in the header: each row says what happened to its steps, and the card's caption has the total.
    win.caption = text(win, "GameFontHighlightSmall", WIDTH - 24); place(win.caption, 12, 28) -- only for "no run"
    win.texts[#win.texts + 1] = win.caption
    win.more = text(win, "GameFontHighlightSmall", WIDTH - 24 - 56)
    win.texts[#win.texts + 1] = win.more
    -- Page buttons beside the mouse wheel: 14 categories a page.
    win.up = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); win.up:SetSize(26, 20); win.up:SetText("<")
    win.down = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); win.down:SetSize(26, 20); win.down:SetText(">")
    win.up:SetScript("OnClick", function() offset = offset - MAXROWS; Tracker.Refresh() end)
    win.down:SetScript("OnClick", function() offset = offset + MAXROWS; Tracker.Refresh() end)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 3, 3)
    close:SetScript("OnClick", function() Tracker.Hide() end)
    win:SetScript("OnShow", function() Tracker.Refresh() end)
    win:SetScript("OnHide", function() closeList(); if not leaving then cfg().trackerOpen = false end end) -- Esc, or the close button
    A.SpecialFrame("CheckThatCategories")
    Tracker.ApplyPosition()
    Tracker.ApplyAppearance()
    win:Hide()
end

function Tracker.ApplyPosition()
    if not win then return end
    local pos = cfg().trackerPos
    win:ClearAllPoints()
    if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else win:SetPoint("LEFT", UIParent, "LEFT", 20, 0) end
end

-- Pure black fill at the card's opacity, nothing drawn at zero, text and swatches at the text opacity.
function Tracker.ApplyAppearance()
    if not win then return end
    local c = cfg()
    win:SetScale((c.scale or 100) / 100)
    local bg = (c.backgroundOpacity or 90) / 100
    if shared and shared.active then
        win:SetBackdrop(nil)
    elseif bg > 0 then win:SetBackdrop(BACKDROP); win:SetBackdropColor(0, 0, 0, bg); win:SetBackdropBorderColor(0.3, 0.3, 0.3, bg)
    else win:SetBackdrop(nil) end
    local ta = (c.textOpacity or 100) / 100
    for _, f in ipairs(win.texts) do f:SetAlpha(ta) end
    for _, r in ipairs(win.rows) do r.swatch:SetAlpha(ta); r.label:SetAlpha(ta); r.detail:SetAlpha(ta); r.arrow:SetAlpha(ta) end
    if win:IsShown() then Tracker.Refresh() end
end

-- The list that stands in for a context menu where the game has none (or its menu failed): one button per item, nothing runs
-- until the player picks one. Esc closes only this list: it takes the key before UISpecialFrames can close the window.
function Tracker.ItemList(row, items)
    if A.InCombat() then return end
    if not list then
        list = CreateFrame("Frame", "CheckThatCategoryList", UIParent, "BackdropTemplate")
        list:SetFrameStrata("DIALOG"); list:SetClampedToScreen(true); list:EnableMouse(true)
        list.buttons = {}
        list:SetScript("OnEvent", function(self) self:Hide() end)
        list:SetScript("OnHide", function(self)
            self:UnregisterEvent("PLAYER_REGEN_DISABLED")
            self:EnableKeyboard(false)
        end)
        list:SetScript("OnKeyDown", function(self, key)
            if A.InCombat() then return end
            if key == "ESCAPE" then self:SetPropagateKeyboardInput(false); self:Hide() else self:SetPropagateKeyboardInput(true) end
        end)
    end
    local c = cfg()
    local bg = (c.backgroundOpacity or 90) / 100
    if bg > 0 then list:SetBackdrop(BACKDROP); list:SetBackdropColor(0, 0, 0, bg); list:SetBackdropBorderColor(0.3, 0.3, 0.3, bg)
    else list:SetBackdrop(nil) end
    for i, it in ipairs(items) do
        local b = list.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, list, "UIPanelButtonTemplate"); b:SetSize(WIDTH - 40, ROW)
            b:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - (i - 1) * ROW)
            list.buttons[i] = b
        end
        b:SetText(it[1])
        b:SetScript("OnClick", function() closeList(); it[2]() end)
        b:Show()
    end
    for i = #items + 1, #list.buttons do list.buttons[i]:Hide() end
    list:SetSize(WIDTH - 28, 12 + #items * ROW)
    list:ClearAllPoints(); list:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, 0)
    list:RegisterEvent("PLAYER_REGEN_DISABLED")
    list:SetPropagateKeyboardInput(true)
    list:EnableKeyboard(true)
    list:Show()
end

-- The items of one category row.
local function rowItems(cat)
    local items = Card.CategoryItems(cat)
    if (App.RerunCount(ns.Run.FAILED) or 0) > 0 then
        items[#items + 1] = { L["Rerun failed and unverified steps in all categories"], function() Card.AskRerun(ns.Run.FAILED) end }
    end
    if #items == 0 then ns.Slash.Print(L["Nothing to do in %s: it has no open step and no result to rerun."]:format(ns.Slash.Esc(cat.title))) end
    return items
end

function Tracker.RowMenu(row)
    local items = rowItems(row.cat)
    if #items > 0 and not A.ContextMenu(row, items) then Tracker.ItemList(row, items) end
end

-- A step's result as a mark and a color: the word is the main cue, so color is never the only one.
local STEP_MARK = {
    pass = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t", fail = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12|t",
    partial = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12|t", unverified = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:12|t",
}
local STEP_STATE = { pass = "green", fail = "red", partial = "yellow", unverified = "yellow", pending = "blue" }

local expanded, expandedFor = {}, nil -- category ids whose steps show, for the run they were chosen in

-- The flat list the window pages over: a row for each category, then a row for each step of an expanded one.
local function flatten(rows)
    local out = {}
    for _, c in ipairs(rows) do
        out[#out + 1] = { cat = c }
        if expanded[c.id] then
            for _, s in ipairs(App.CategorySteps(c.id)) do out[#out + 1] = { step = s, cat = c } end
        end
    end
    return out
end

function Tracker.ToggleSteps(c)
    expanded[c.id] = not expanded[c.id] or nil
    App.Log(("tracker %s %s"):format(expanded[c.id] and "expand" or "collapse", c.id))
    Tracker.Refresh()
end

-- A click on a step row shows that step. A step that is not offered does nothing.
function Tracker.StepClick(row)
    if not row.stepData.offered then return end
    local ok, err = App.ShowStep(row.stepData.id)
    if not ok then ns.Slash.Print(err); return end
    Card.Refresh()
end

local function activeProvider()
    if ns.LTTProvider then
        return ns.LTTProvider(14, "NewTracker", "NewControl", "NewPanel", "ApplySurface", "NewStatus", "NewActionMenu")
    end
end

-- The native scroll template can show its bar again after the tracker finishes
-- measuring. Wrapped rows need a bar only when the page no longer fits.
local function syncScrollBar(scroll)
    local body = scroll:GetScrollChild()
    if body and scroll.ScrollBar then
        scroll.ScrollBar:SetShown(body:GetHeight() > scroll:GetHeight() + 0.5)
    end
end

local function buildShared(lib, root)
    local v = { root = root, lib = lib, factory = lib.NewTracker, items = {}, byId = {}, filterId = "all" }
    v.panel, v.surface = lib.NewPanel(root, { 0, 0, 0 })
    if not v.panel then return end
    v.panel:SetAllPoints(win); v.panel:SetFrameLevel(math.max(0, win:GetFrameLevel() - 1))
    v.menu = assert(lib.NewActionMenu(root))
    local function toggleMenu(id, anchor, items, choose, width)
        if v.menu.frame:IsVisible() then
            v.menu.Close()
            if v.menuId == id then return end
        end
        if A.InCombat() then return end
        v.menuId = id
        v.menu.Open(anchor, items, choose, width)
    end
    v.status = assert(lib.NewStatus(root))
    v.rows = lib.NewTracker(root, {
        rowHeight = ROW, search = false, empty = L["No matching checks."],
        items = function() return v.items end,
        selected = function() return v.selected end,
        select = function(id)
            local e = v.byId[id]
            if not (shared == v and v.active and win:IsShown() and App.Current() == v.run and e) then return end
            v.selected = id
            if e.step then
                Tracker.StepClick({ stepData = e.step })
            else
                local items = rowItems(e.cat)
                if #items == 0 then return end
                local choices = {}
                for i, item in ipairs(items) do choices[i] = { id = tostring(i), title = item[1] } end
                local run = v.run
                toggleMenu(id, v.rows.frame, choices, function(key)
                    local item = items[tonumber(key)]
                    if item and shared == v and v.active and win:IsShown() and App.Current() == run then item[2]() end
                end, WIDTH - 30)
            end
        end,
        secondary = function(id)
            local e = v.byId[id]
            if shared == v and v.active and win:IsShown() and App.Current() == v.run and e and not e.step then
                closeList(); Tracker.ToggleSteps(e.cat)
            end
        end,
    })
    -- Shared rows have a key handler, but this list uses mouse navigation only.
    v.rows.frame:EnableKeyboard(false)
    v.rows.scroll:HookScript("OnScrollRangeChanged", syncScrollBar)
    local filters = {
        { id = "all", title = L["All checks"] },
        { id = "open", title = L["Open"] },
        { id = "review", title = L["Needs review"] },
    }
    v.filter = ns.TextAction(root, filters[1].title, 146, "RIGHT", function(button)
        toggleMenu("filter", button, filters, function(id)
            if shared ~= v or not v.active or not win:IsShown() then return end
            v.filterId, offset = id, 0
            for _, item in ipairs(filters) do
                if item.id == id then button.label:SetText(item.title) end
            end
            Tracker.Refresh()
        end)
    end, true)
    v.rows.scroll:HookScript("OnMouseWheel", function(scroll, delta)
        local position = scroll:GetVerticalScroll()
        if shared == v and v.active and win:IsShown() and position == v.wheelOffset
            and ((delta < 0 and position == scroll:GetVerticalScrollRange()) or (delta > 0 and position == 0)) then
            offset = offset - delta
            Tracker.Refresh()
        else v.wheelOffset = position end
    end)
    v.up = ns.Command(root, L["Previous"], 82, 24, function() closeList(); offset = offset - MAXROWS; Tracker.Refresh() end)
    v.down = ns.Command(root, L["Next"], 82, 24, function() closeList(); offset = offset + MAXROWS; Tracker.Refresh() end)
    assert(v.panel and v.surface and v.status)
    return v
end

local function mountShared(lib)
    if shared and shared.lib == lib and shared.factory == lib.NewTracker then
        shared.root:Show()
        return shared
    end
    if failedProvider == lib and failedFactory == lib.NewTracker then return end
    if shared then
        shared.active = false
        shared.root:Hide()
    end
    local root = CreateFrame("Frame", nil, win)
    root:SetAllPoints(win); root:Hide()
    local ok, view = pcall(buildShared, lib, root)
    if not ok or not view then
        failedProvider, failedFactory = lib, lib.NewTracker
        App.Log("tracker shared presentation unavailable")
        return
    end
    failedProvider, failedFactory = nil, nil
    shared = view
    root:Show()
    return view
end

local function visibleCategories(cats, filter)
    if filter == "all" then return cats end
    local result = {}
    for _, c in ipairs(cats) do
        local counts = c.counts
        if (filter == "open" and counts.open > 0) or (filter == "review" and ((counts.fail or 0) + (counts.partial or 0) + (counts.unverified or 0) > 0)) then
            result[#result + 1] = c
        end
    end
    return result
end

local function colored(word, state)
    local c = Card.STATE_TEXT[state] or Card.STATE_TEXT.grey
    return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, word)
end

local function refreshShared(v, cats, overall, sum, run)
    v.active = true
    v.panel:Show()
    win:SetBackdrop(nil)
    local opacity = (cfg().textOpacity or 100) / 100
    v.lib.ApplySurface(v.surface, (cfg().backgroundOpacity or 90) / 100, 1, 1)
    v.rows.frame:SetAlpha(opacity); v.status.frame:SetAlpha(opacity); v.filter:SetAlpha(opacity)
    for _, r in ipairs(win.rows) do r:Hide() end
    win.caption:Hide(); win.more:Hide(); win.up:Hide(); win.down:Hide()
    v.up:Hide(); v.down:Hide()
    if run ~= v.run then closeList(); v.selected = nil; v.run = run; v.rows.scroll:SetVerticalScroll(0) end
    if not cats then
        v.items, v.byId = {}, {}
        v.rows.Refresh(WIDTH - 24, ROW)
        v.filter:Hide(); v.rows.frame:Hide()
        place(v.status.frame, 12, 32)
        v.status.frame:Show()
        setHeight(42 + v.status.Render(WIDTH - 24, "info", L["No run"], L["Start a checklist to see its categories."]))
        return
    end
    v.status.frame:Hide()
    win.caption:SetText(Card.Caption(overall, sum)); win.caption:SetWidth(WIDTH - 170); win.caption:SetWordWrap(true); win.caption:Show()
    place(v.filter, WIDTH - 158, 29)
    v.filter:Show()
    local rows = flatten(visibleCategories(cats, v.filterId))
    local visible = math.min(#rows, MAXROWS)
    offset = math.max(0, math.min(offset, #rows - visible))
    if offset ~= v.offset then v.rows.scroll:SetVerticalScroll(0); v.offset = offset end
    v.items, v.byId = {}, {}
    for i = 1, visible do
        local e = rows[i + offset]
        local c, step = e.cat, e.step
        local id = step and ("step:" .. step.id) or ("category:" .. c.id)
        local item = { id = id, title = step and ("    " .. step.title) or c.title }
        if step then
            item.title = item.title .. "  " .. colored((STEP_MARK[step.verdict] and STEP_MARK[step.verdict] .. " " or "") .. step.word, STEP_STATE[step.verdict])
            item.tip = L["%s (%s)"]:format(step.title, step.word)
            if step.offered then item.tip = item.tip .. "\n" .. L["Click to show this step."]
            else item.disabledReason = step.word end
        else
            item.title = item.title .. "  " .. colored(App.RowDetail(c), c.state)
            item.tip = App.CategoryLine(c) .. "\n" .. L["Click for actions."]
            item.secondary = { title = expanded[c.id] and "−" or "+", tip = expanded[c.id] and L["Hide the steps of this category."] or L["Show the steps of this category."] }
        end
        v.items[i], v.byId[id] = item, e
    end
    local height = math.max(ROW, visible * ROW)
    local top = math.max(64, 36 + win.caption:GetStringHeight() + 4)
    if visible == 0 then
        v.rows.Refresh(WIDTH - 24, ROW)
        v.rows.frame:Hide()
        place(v.status.frame, 12, top)
        v.status.frame:Show()
        setHeight(top + v.status.Render(WIDTH - 24, "info", L["No matching checks"], L["Choose a different filter."]) + 10)
        return
    end
    local footer = #rows > visible and 58 or 10
    local available = math.min(MAX_HEIGHT, UIParent:GetHeight() / win:GetScale() - 24)
    local limit = math.max(48, math.floor(available - top - footer))
    height = math.min(height, limit)
    place(v.rows.frame, 12, top)
    v.rows.Refresh(WIDTH - 24, height)
    -- The tracker measures wrapped labels. Grow to fit them before offering a scrollbar.
    local measured = math.min(limit, math.ceil(v.rows.scroll:GetScrollChild():GetHeight()))
    if measured > height then
        height = measured
        v.rows.Refresh(WIDTH - 24, height)
    end
    syncScrollBar(v.rows.scroll)
    v.wheelOffset = v.rows.scroll:GetVerticalScroll()
    v.rows.frame:Show()
    height = top + height
    if #rows > visible then
        win.more:SetWidth(WIDTH - 24)
        place(win.more, 12, height)
        win.more:SetText(L["Showing %d to %d of %d. Use the mouse wheel to see more."]:format(offset + 1, offset + visible, #rows))
        win.more:Show()
        place(v.up, WIDTH - 180, height + 22); place(v.down, WIDTH - 94, height + 22)
        ns.DisableCommand(v.up, offset == 0 and L["First page"] or nil)
        ns.DisableCommand(v.down, offset + visible == #rows and L["Last page"] or nil)
        v.up:Show(); v.down:Show()
        height = height + 48
    end
    setHeight(height + 10)
end

function Tracker.Refresh()
    if not (win and win:IsShown()) then return end
    local cats, overall, sum, run = App.Categories()
    if run and run.runId ~= shownRun then shownRun, offset = run.runId, 0 end -- another run starts at the top
    if run and run ~= expandedFor then expandedFor, expanded = run, {} end -- and collapsed
    local lib = activeProvider()
    if lib then
        local v = mountShared(lib)
        if v then refreshShared(v, cats, overall, sum, run); return end
    end
    if shared and shared.active then
        shared.active = false; shared.menu.Close()
        shared.root:Hide()
    end
    local bg = (cfg().backgroundOpacity or 90) / 100
    if bg > 0 then win:SetBackdrop(BACKDROP); win:SetBackdropColor(0, 0, 0, bg); win:SetBackdropBorderColor(0.3, 0.3, 0.3, bg)
    else win:SetBackdrop(nil) end
    for _, r in ipairs(win.rows) do r:Hide() end
    win.more:Hide(); win.up:Hide(); win.down:Hide()
    local ta = (cfg().textOpacity or 100) / 100
    if not cats then
        win.caption:SetWidth(WIDTH - 24); win.caption:SetWordWrap(false); win.caption:SetText(L["There is no run."]); win.caption:SetTextColor(0.67, 0.67, 0.67); win.caption:Show()
        setHeight(52); return
    end
    win.caption:Hide()
    local rows = flatten(cats)
    local visible = math.min(#rows, MAXROWS)
    offset = math.max(0, math.min(offset, #rows - visible))
    for i = 1, visible do
        local e = rows[i + offset]
        local c, s = e.cat, e.step
        local r = rowFrame(i)
        r.cat, r.stepData = c, s or false -- false, not nil: a row frame is reused for either kind
        place(r, 12, 30 + (i - 1) * ROW)
        r.label:ClearAllPoints(); r.detail:ClearAllPoints()
        if s then
            -- a step: indented under its category, no menu arrow, no expand button
            r.tip = L["%s (%s)"]:format(s.title, s.word) .. (s.offered and ("\n" .. L["Click to show this step."]) or "")
            r.toggle:Hide(); r.arrow:Hide(); r.swatch:Hide()
            r.label:SetPoint("LEFT", 44, 0); r.label:SetWidth(165)
            r.detail:SetPoint("RIGHT", -4, 0); r.detail:SetWidth(120)
            r.label:SetText(s.title)
            r.detail:SetText((STEP_MARK[s.verdict] and (STEP_MARK[s.verdict] .. " ") or "") .. s.word)
            local tc = Card.STATE_TEXT[STEP_STATE[s.verdict] or "grey"]
            r.detail:SetTextColor(tc[1], tc[2], tc[3])
        else
            r.tip = App.CategoryLine(c) .. "\n" .. L["Click for actions."]
            r.toggle.tip = expanded[c.id] and L["Hide the steps of this category."] or L["Show the steps of this category."]
            r.toggle:SetNormalTexture(expanded[c.id] and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
            r.toggle:Show(); r.arrow:Show(); r.swatch:Show()
            local sc = Card.STATE_COLOR[c.state]
            r.swatch:SetColorTexture(sc[1], sc[2], sc[3], 1)
            r.label:SetPoint("LEFT", 32, 0); r.label:SetWidth(98)
            r.detail:SetPoint("RIGHT", -16, 0); r.detail:SetWidth(215)
            r.label:SetText(c.title)
            r.detail:SetText(App.RowDetail(c))
            local tc = Card.STATE_TEXT[c.state]
            r.detail:SetTextColor(tc[1], tc[2], tc[3])
        end
        r.swatch:SetAlpha(ta); r.label:SetAlpha(ta); r.detail:SetAlpha(ta); r.arrow:SetAlpha(ta); r.toggle:SetAlpha(ta)
        r:Show()
    end
    local height = 36 + visible * ROW
    if #rows > visible then
        place(win.more, 12, height - 2)
        win.more:SetText(L["Showing %d to %d of %d. Use the mouse wheel to see more."]:format(offset + 1, offset + visible, #rows))
        win.more:SetTextColor(0.67, 0.67, 0.67); win.more:Show()
        place(win.up, WIDTH - 12 - 56, height - 6); place(win.down, WIDTH - 12 - 28, height - 6)
        win.up:SetEnabled(offset > 0); win.down:SetEnabled(offset + visible < #rows)
        win.up:Show(); win.down:Show()
        height = height + 22
    end
    setHeight(height + 8)
end

function Tracker.Show()
    if not win then build() end
    cfg().trackerOpen = true
    win:Show()
    App.Log("tracker open")
    Tracker.Refresh()
end

function Tracker.Hide()
    cfg().trackerOpen = false
    if win then win:Hide() end
end

-- Called at logout and reload: the window hides with the interface, and that must not read as the player closing it.
function Tracker.Leaving() leaving = true end

function Tracker.Toggle()
    if win and win:IsShown() then Tracker.Hide() else Tracker.Show() end
end

-- The window comes back after a reload if it was open.
ns.Start(function()
    if cfg().trackerOpen then Tracker.Show() end
end)
