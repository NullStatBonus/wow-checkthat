-- Choose categories uses the same picked IDs as the card and Home. Only
-- Start run begins a checklist. Repainting, paging and retrying never do.
local _, ns = ...
local L, App, A = ns.L, ns.App, ns.Adapter
local Picker, Panel = {}, ns.Tracker.Panel
ns.Picker = Picker

local WIDTH, MAXROWS, place = Panel.width, Panel.maxRows, Panel.place
local v = {owner = Picker, titleText = L["Choose categories"], name = "CheckThatPicker",
    required = {"NewScrollArea"}, rows = {}, offset = 0}
Picker.window = v

local function active()
    return v.body:IsVisible() and v.addon == (App.db.ui.pendingStart or App.db.ui.lastImport)
        and v.plan == App.db.plans[v.addon]
end

local function changed()
    ns.Card.Refresh()
    if ns.Options and ns.Options.Notify then ns.Options.Notify() end
end

local function setAll(on)
    if not active() then return end
    for _, c in ipairs(App.Picks(v.addon)) do App.SetPick(v.addon, c.id, on) end
    changed()
end

function v.page(delta)
    if not active() then return end
    local to = math.max(0, v.offset + delta)
    if to < v.total and to ~= v.offset and (delta < 0 or v.offset + MAXROWS < v.total) then
        v.offset, v.fromTop = to, true
        Picker.Refresh()
    end
end

local function bind(lib)
    if not v.scroll then
        v.scroll = assert(lib.NewScrollArea(v.body))
        -- Observe the public viewport after its own wheel handling. A wheel
        -- at either boundary changes page only if the content did not move.
        v.scroll.frame:HookScript("OnMouseWheel", function(area, delta)
            local at = area:GetVerticalScroll()
            if at == v.wheel and ((delta < 0 and at >= area:GetVerticalScrollRange()) or (delta > 0 and at <= 0)) then
                v.page(-delta)
            else v.wheel = at end
        end)
    end
    v.all = v.all or ns.Command(v.body, L["All"], 48, 24, function() setAll(true) end)
    v.none = v.none or ns.Command(v.body, L["None"], 60, 24, function() setAll(false) end)
    v.start = v.start or ns.Command(v.body, L["Start run"], 124, 24, function()
        if active() and not A.InCombat() then ns.Card.StartPicked() end
    end)
end

local function row(lib, i)
    if v.rows[i] then return v.rows[i] end
    local r = {}
    r.check = assert(lib.NewControl(v.scroll.body, {
        kind = "check", width = 28,
        get = function() return r.picked end,
        visible = function() return active() and r.cat ~= nil end,
        scope = function() return r.scope end,
        set = function(on)
            if not active() or not r.cat then return end
            App.SetPick(v.addon, r.cat, on)
            changed()
        end,
    }))
    r.label = Panel.label(v.scroll.body, "GameFontHighlight", WIDTH - 84)
    v.rows[i] = r
    return r
end

function v.render(lib, bg, ink)
    local list = App.Picks(v.addon)
    if #list <= ns.Card.MAX_SEGMENTS then Picker.Hide(); return end
    bind(lib)
    v.plan, v.total = App.db.plans[v.addon], #list
    v.offset = math.max(0, math.min(v.offset, v.total - 1))
    local visible = math.min(v.total - v.offset, MAXROWS)
    local picked, any = 0, false
    for _, c in ipairs(list) do
        if c.picked then
            picked = picked + 1
            if c.steps > 0 then any = true end
        end
    end
    v.caption:SetText(L["%d of %d categories picked."]:format(picked, v.total))
    place(v.caption, v.body, 12, 36)
    place(v.all, v.body, WIDTH - 126, 30)
    place(v.none, v.body, WIDTH - 74, 30)
    v.all.ctCommand.SetOpacity(bg, ink, ink)
    v.none.ctCommand.SetOpacity(bg, ink, ink)
    v.start.ctCommand.SetOpacity(bg, ink, ink)
    local y = math.max(62, 42 + v.caption:GetStringHeight())
    local reason = not any and L["Select at least one category."] or A.InCombat() and L["Leave combat before starting."] or nil
    if reason then
        place(v.status.frame, v.frame, 12, y)
        v.status.frame:Show()
        y = y + v.status.Render(WIDTH - 24, "warning", L["Cannot start"], reason) + 6
    end
    local extent = 0
    for i = 1, visible do
        local c, r = list[i + v.offset], row(lib, i)
        if r.plan ~= v.plan or r.cat ~= c.id then r.scope = {} end
        r.plan, r.cat, r.picked = v.plan, c.id, c.picked
        assert(r.check.Refresh(28))
        place(r.check.frame, v.scroll.body, 0, extent)
        place(r.label, v.scroll.body, 32, extent + 6)
        r.label:SetText(c.steps == 1 and L["%s: 1 step"]:format(c.title) or L["%s: %d steps"]:format(c.title, c.steps))
        extent = extent + math.max(28, r.label:GetStringHeight() + 12)
        r.check.frame:Show(); r.label:Show()
    end
    for i = visible + 1, #v.rows do
        local r = v.rows[i]
        r.plan, r.cat, r.scope = nil, nil, nil
        r.check.frame:Hide(); r.label:Hide()
    end
    local paged = v.total > visible
    local height = math.max(48, math.min(MAXROWS * 28, extent,
        UIParent:GetHeight() / v.frame:GetScale() - y - (paged and 92 or 64)))
    place(v.scroll.frame, v.body, 12, y)
    v.scroll.frame:SetAlpha(ink)
    assert(v.scroll.Refresh(WIDTH - 24, height, extent, v.fromTop and 0 or nil))
    v.fromTop, v.wheel = nil, v.scroll.frame:GetVerticalScroll()
    y = y + height + 8
    if paged then
        Panel.paging(v, v.total, visible, y)
        y = y + math.max(28, v.more:GetStringHeight() + 4)
        place(v.up, v.body, 12, y)
        place(v.down, v.body, 98, y)
    end
    ns.DisableCommand(v.start, reason)
    place(v.start, v.body, WIDTH - 136, y)
    v.frame:SetHeight(y + 36)
end

function Picker.Refresh() Panel.refresh(v) end
function Picker.Appearance() Picker.Refresh() end

function Picker.Follow(id)
    if id ~= v.addon then v.addon, v.offset, v.fromTop = id, 0, true end
    Picker.Refresh()
end

function Picker.Show(id)
    v.addon, v.offset, v.fromTop = id, 0, true
    Panel.open(v)
end

function Picker.Hide()
    if v.frame then v.frame:Hide() end
end
