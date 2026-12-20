-- The category picker: a checkbox per category of the plan on the card's start screen, for plans with more categories
-- than the card lists inline. It pages like the Categories window and changes the same picked set as the Home page.
-- Only the player's clicks do anything.
local _, ns = ...
local L = ns.L
local App = ns.App
local A = ns.Adapter

local Picker = {}
ns.Picker = Picker

local win, shared, failedProvider, failedFactory
local addon -- the plan being picked
local offset = 0
local total = 0 -- categories listed
local ROW, MAXROWS, WIDTH = 24, 14, 380
local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }

local function cfg()
    return (ns.addon and ns.addon.db and ns.addon.db.profile.card) or ns.defaults.profile.card
end

local function text(parent, font, w)
    local f = parent:CreateFontString(nil, "OVERLAY", font)
    f:SetWidth(w); f:SetJustifyH("LEFT"); f:SetWordWrap(false)
    return f
end

local function place(frame, x, y)
    frame:ClearAllPoints(); frame:SetPoint("TOPLEFT", win, "TOPLEFT", x, -y)
end

local function setPick(id, on)
    App.SetPick(addon, id, on)
    if ns.Card then ns.Card.Refresh() else Picker.Refresh() end
    if ns.Options and ns.Options.Notify then ns.Options.Notify() end
end

local function rowFrame(i)
    local r = win.rows[i]
    if r then return r end
    r = {}
    r.check = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    r.check:SetSize(24, 24)
    r.check:SetScript("OnClick", function(self)
        setPick(self.cat, self:GetChecked() and true or false)
    end)
    r.label = text(win, "GameFontHighlight", WIDTH - 60)
    win.rows[i] = r
    return r
end

local function build()
    win = CreateFrame("Frame", "CheckThatPicker", UIParent, "BackdropTemplate")
    win:SetSize(WIDTH, 80)
    win:SetMovable(true); win:EnableMouse(true); win:SetClampedToScreen(true); win:RegisterForDrag("LeftButton")
    if not (ns.Review and ns.Review.Movable(win, nil, nil)) then
        win:SetScript("OnDragStart", function(self) if not cfg().locked then self:StartMoving() end end)
        win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    end
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta) offset = math.max(0, math.min(offset - delta, total - MAXROWS)); Picker.Refresh() end)
    win.texts, win.rows = {}, {}
    win.title = text(win, "GameFontHighlight", 200); place(win.title, 12, 9)
    win.title:SetText(L["Choose categories"])
    win.more = text(win, "GameFontHighlightSmall", WIDTH - 24 - 56)
    win.none = text(win, "GameFontHighlightSmall", WIDTH - 24)
    win.texts = { win.title, win.more, win.none }
    win.up = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); win.up:SetSize(26, 20); win.up:SetText("<")
    win.down = CreateFrame("Button", nil, win, "UIPanelButtonTemplate"); win.down:SetSize(26, 20); win.down:SetText(">")
    win.up:SetScript("OnClick", function() offset = offset - MAXROWS; Picker.Refresh() end)
    win.down:SetScript("OnClick", function() offset = offset + MAXROWS; Picker.Refresh() end)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 3, 3)
    close:SetScript("OnClick", function() Picker.Hide() end)
    win:SetScript("OnShow", function() Picker.Refresh() end)
    win:RegisterEvent("PLAYER_REGEN_DISABLED"); win:RegisterEvent("PLAYER_REGEN_ENABLED")
    win:SetScript("OnEvent", function() Picker.Refresh() end)
    A.SpecialFrame("CheckThatPicker")
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    win:Hide()
end

function Picker.Appearance()
    if not win then return end
    local c = cfg()
    local scale = (c.scale or 100) / 100
    if win:GetScale() ~= scale then
        win:SetScale(scale)
        if shared and shared.active and win:IsShown() then Picker.Refresh(); return end
    end
    local bg = (c.backgroundOpacity or 90) / 100
    if shared and shared.active then
        win:SetBackdrop(nil)
        local lib = ns.LTTProvider(14, "ApplySurface")
        if lib == shared.lib then lib.ApplySurface(shared.surface, bg, 1, 1)
        elseif win:IsShown() then Picker.Refresh(); return end
    elseif bg > 0 then win:SetBackdrop(BACKDROP); win:SetBackdropColor(0, 0, 0, bg); win:SetBackdropBorderColor(0.3, 0.3, 0.3, bg)
    else win:SetBackdrop(nil) end
    local ta = (c.textOpacity or 100) / 100
    for _, f in ipairs(win.texts) do f:SetAlpha(ta) end
    if shared and shared.active then shared.scroll.frame:SetAlpha(ta); shared.status.frame:SetAlpha(ta); shared.caption:SetAlpha(ta) end
    for _, r in ipairs(win.rows) do r.label:SetAlpha(ta) end
end

-- The plan the window lists. A new plan starts at the top.
function Picker.Follow(id)
    if id ~= addon then addon, offset = id, 0 end
    Picker.Refresh()
end

function Picker.Show(id)
    if not win then build() end
    offset = 0
    Picker.Follow(id)
    win:Show()
    Picker.Refresh()
end

function Picker.Hide() if win then win:Hide() end end

local function activeProvider()
    if ns.LTTProvider then return ns.LTTProvider(14, "NewControl", "NewScrollArea", "NewPanel", "ApplySurface", "NewStatus") end
end

local pickRow
local function buildShared(lib, root)
    local v = { root = root, lib = lib, factory = lib.NewScrollArea, rows = {} }
    v.panel, v.surface = lib.NewPanel(root, { 0, 0, 0 })
    if not v.panel then return end
    v.panel:SetAllPoints(win); v.panel:SetFrameLevel(math.max(0, win:GetFrameLevel() - 1))
    v.scroll = assert(lib.NewScrollArea(root))
    v.scroll.frame:HookScript("OnMouseWheel", function(scroll, delta)
        local position = scroll:GetVerticalScroll()
        if shared == v and v.active and win:IsShown() and position == v.wheelOffset
            and ((delta < 0 and position == scroll:GetVerticalScrollRange()) or (delta > 0 and position == 0)) then
            offset = math.max(0, math.min(offset - delta, total - MAXROWS))
            Picker.Refresh()
        else v.wheelOffset = position end
    end)
    v.status = assert(lib.NewStatus(root))
    v.caption = text(root, "GameFontHighlightSmall", WIDTH - 148)
    local function setAll(on)
        if shared ~= v or not v.active or not win:IsShown() then return end
        for _, c in ipairs(App.Picks(addon)) do App.SetPick(addon, c.id, on) end
        if ns.Card then ns.Card.Refresh() else Picker.Refresh() end
        if ns.Options and ns.Options.Notify then ns.Options.Notify() end
    end
    v.all = ns.Command(root, L["All"], 48, 24, function() setAll(true) end)
    v.none = ns.Command(root, L["None"], 60, 24, function() setAll(false) end)
    v.up = ns.Command(root, L["Previous"], 82, 24, function() offset = offset - MAXROWS; Picker.Refresh() end)
    v.down = ns.Command(root, L["Next"], 82, 24, function() offset = offset + MAXROWS; Picker.Refresh() end)
    v.start = ns.Command(root, L["Start run"], 124, 24, function()
        if shared == v and v.active and win:IsShown() and ns.Card and not A.InCombat()
            and addon == (App.db.ui.pendingStart or App.db.ui.lastImport) then ns.Card.StartPicked() end
    end)
    v.commands = { v.all, v.none, v.up, v.down, v.start }
    for i = 1, MAXROWS do pickRow(v, i) end
    assert(v.panel and v.surface and v.status)
    return v
end

local function mountShared(lib)
    if shared and shared.lib == lib and shared.factory == lib.NewScrollArea then
        shared.root:Show()
        return shared
    end
    if failedProvider == lib and failedFactory == lib.NewScrollArea then return end
    if shared then
        shared.active = false
        shared.root:Hide()
    end
    local root = CreateFrame("Frame", nil, win)
    root:SetAllPoints(win); root:Hide()
    local ok, view = pcall(buildShared, lib, root)
    if not ok or not view then
        failedProvider, failedFactory = lib, lib.NewScrollArea
        App.Log("picker shared presentation unavailable")
        return
    end
    failedProvider, failedFactory = nil, nil
    shared = view
    root:Show()
    return view
end

pickRow = function(v, i)
    local r = v.rows[i]
    if r then return r end
    r = {}
    r.check = v.lib.NewControl(v.scroll.body, {
        kind = "check", width = 28,
        get = function() return r.picked end,
        set = function(on)
            if shared ~= v or not v.active or not win:IsShown() or r.addon ~= addon or not r.cat then return end
            setPick(r.cat, on)
        end,
        scope = function() return r.cat end,
    })
    assert(r.check)
    r.label = text(v.scroll.body, "GameFontHighlight", WIDTH - 84)
    r.label:SetWordWrap(true)
    v.rows[i] = r
    return r
end

local function refreshShared(v, list)
    v.active = true
    win:SetScale((cfg().scale or 100) / 100)
    v.panel:Show()
    for _, r in ipairs(win.rows) do r.check:Hide(); r.label:Hide() end
    win.more:Hide(); win.none:Hide(); win.up:Hide(); win.down:Hide()
    total = #list
    offset = math.max(0, math.min(offset, #list - 1))
    local visible = math.min(#list - offset, MAXROWS)
    local picked, any = 0, false
    for _, c in ipairs(list) do
        if c.picked then
            picked = picked + 1
            if c.steps > 0 then any = true end
        end
    end
    v.caption:SetText(L["%d of %d categories picked."]:format(picked, #list))
    place(v.caption, 12, 36); v.caption:Show()
    place(v.all, WIDTH - 126, 30); place(v.none, WIDTH - 74, 30)
    v.all:Show(); v.none:Show()
    local y = 62
    v.status.frame:Hide()
    local reason = not any and L["Select at least one category."] or A.InCombat() and L["Leave combat before starting."] or nil
    if reason then
        place(v.status.frame, 12, y)
        v.status.frame:Show()
        y = y + v.status.Render(WIDTH - 24, "warning", L["Cannot start"], reason) + 6
    end
    local extent = 0
    for i = 1, visible do
        local c, r = list[i + offset], pickRow(v, i)
        r.addon, r.cat, r.picked = addon, c.id, c.picked
        r.check.Refresh(28)
        r.check.frame:ClearAllPoints(); r.check.frame:SetPoint("TOPLEFT", v.scroll.body, "TOPLEFT", 0, -extent)
        r.label:ClearAllPoints(); r.label:SetPoint("TOPLEFT", v.scroll.body, "TOPLEFT", 32, -extent - 6)
        r.label:SetText(c.steps == 1 and L["%s: 1 step"]:format(c.title) or L["%s: %d steps"]:format(c.title, c.steps))
        extent = extent + math.max(28, r.label:GetStringHeight() + 12)
        r.check.frame:Show(); r.label:Show()
    end
    for i = visible + 1, #v.rows do
        local r = v.rows[i]
        r.cat = nil; r.check.frame:Hide(); r.label:Hide()
    end
    local height = math.max(48, math.min(14 * 28, extent, UIParent:GetHeight() / win:GetScale() - y - 72))
    place(v.scroll.frame, 12, y)
    if v.offset ~= offset or v.addon ~= addon then v.scroll.Refresh(WIDTH - 24, height, extent, 0); v.offset, v.addon = offset, addon
    else v.scroll.Refresh(WIDTH - 24, height, extent) end
    v.wheelOffset = v.scroll.frame:GetVerticalScroll()
    v.scroll.frame:Show()
    y = y + height + 8
    if #list > visible or offset > 0 then
        win.more:SetWidth(WIDTH - 24); place(win.more, 12, y)
        win.more:SetText(L["Showing %d to %d of %d. Use the mouse wheel to see more."]:format(offset + 1, offset + visible, #list))
        win.more:Show(); y = y + 28
    end
    place(v.up, 12, y); place(v.down, 98, y); place(v.start, WIDTH - 136, y)
    ns.DisableCommand(v.up, offset == 0 and L["First page"] or nil)
    ns.DisableCommand(v.down, offset + visible == #list and L["Last page"] or nil)
    ns.DisableCommand(v.start, reason)
    v.up:Show(); v.down:Show(); v.start:Show()
    win:SetHeight(y + 36)
    Picker.Appearance()
end

function Picker.Refresh()
    if not (win and win:IsShown()) then return end
    local list = addon and App.db and App.Picks(addon) or {}
    if #list <= (ns.Card and ns.Card.MAX_SEGMENTS or 8) then win:Hide(); return end -- nothing to choose, or the card lists them
    local lib = activeProvider()
    if lib then
        local v = mountShared(lib)
        if v then refreshShared(v, list); return end
    end
    if shared and shared.active then
        shared.active = false
        shared.root:Hide()
    end
    for _, r in ipairs(win.rows) do r.check:Hide(); r.label:Hide() end
    win.more:Hide(); win.up:Hide(); win.down:Hide(); win.none:Hide()
    total = #list
    local visible = math.min(#list - offset, MAXROWS) -- a short last page is fine: the page buttons keep their 14-row steps
    offset = math.max(0, math.min(offset, #list - 1))
    visible = math.min(#list - offset, MAXROWS)
    local any = false
    for _, c in ipairs(list) do if c.picked and c.steps > 0 then any = true; break end end
    for i = 1, visible do
        local c, r = list[i + offset], rowFrame(i)
        r.check.cat = c.id
        r.check:SetChecked(c.picked)
        place(r.check, 10, 30 + (i - 1) * ROW); place(r.label, 38, 35 + (i - 1) * ROW)
        r.label:SetText(c.steps == 1 and L["%s: 1 step"]:format(c.title) or L["%s: %d steps"]:format(c.title, c.steps))
        r.check:Show(); r.label:Show()
    end
    local height = 34 + visible * ROW
    if not any then
        place(win.none, 12, height); win.none:SetText(L["Select at least one category."]); win.none:SetTextColor(1, 0.82, 0.2); win.none:Show()
        height = height + 18
    end
    if #list > visible or offset > 0 then
        place(win.more, 12, height + 2)
        win.more:SetText(L["Showing %d to %d of %d. Use the mouse wheel to see more."]:format(offset + 1, offset + visible, #list))
        win.more:SetTextColor(0.67, 0.67, 0.67); win.more:Show()
        place(win.up, WIDTH - 12 - 56, height - 2); place(win.down, WIDTH - 12 - 28, height - 2)
        win.up:SetEnabled(offset > 0); win.down:SetEnabled(offset + visible < #list)
        win.up:Show(); win.down:Show()
        height = height + 22
    end
    win:SetHeight(height + 10)
    Picker.Appearance()
end
