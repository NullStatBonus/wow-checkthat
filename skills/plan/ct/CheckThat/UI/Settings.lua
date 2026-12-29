-- Shared settings presentation. The registered Ace tree and its domain callbacks stay in Options.
local _, ns = ...
local L = ns.L

local UI = {}
ns.SettingsUI = UI

local ROW_WIDTH = 600 -- the shared settings window gives its own forms this width (Options.lua, formLayout)
local function description(value) return { description = value } end

-- Use the shared menu with a full-width trigger so run names can include a date.
function UI.Selector(lib, widget, details)
    return function(parent)
        local frame = CreateFrame("Frame", nil, parent)
        local menu = assert(lib.NewActionMenu(frame))
        local button, choices
        local function open()
            if menu.frame:IsShown() then return menu.Close() end
            local selected = widget.get()
            for _, item in ipairs(choices) do item.checked = item.id == selected end
            menu.Open(button.buttons[1], choices, function(id)
                if frame:IsVisible() and widget.values()[id] then
                    widget.set(nil, id)
                    ns.Options.Notify()
                end
            end, frame:GetWidth(), false, button.Focus)
        end
        button = assert(lib.NewControl(frame, {kind="button", title=widget.name, align="left",
            indicator=true, run=open, scope=ns.Settings.ProfileName}))
        button.frame:SetPoint("TOPLEFT")
        frame:SetScript("OnHide", menu.Close)
        local info = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        info:SetJustifyH("LEFT")
        info:SetTextColor(.78, .8, .84)
        info:SetPoint("TOPLEFT", button.frame, "BOTTOMLEFT", 0, -6)
        return {frame=frame, button=button, menu=menu, info=info, Refresh=function(width)
            menu.Close()
            local values = widget.values()
            local order = widget.sorting and widget.sorting() or {}
            if not widget.sorting then
                for id in pairs(values) do order[#order+1] = id end
                table.sort(order)
            end
            if #order == 0 then return 0 end
            choices = {}
            for i, id in ipairs(order) do choices[i] = {id=id, title=values[id], mark="check"} end
            local selected = widget.get()
            button.SetText(values[selected] or widget.name)
            button.Resize(width, 30)
            info:SetWidth(width)
            info:SetText(details(selected))
            return 36 + info:GetStringHeight()
        end}
    end
end

-- Reuse rows as the selected plan, page or displayed run changes. Long names wrap
-- independently of the right-hand count. The domain owns all checkbox writes.
function UI.CategoryRows(lib, args, plan)
    return function(parent)
        local frame, rows = CreateFrame("Frame", nil, parent), {}
        local function create(i)
            local row = {}
            row.name = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            row.name:SetJustifyH("LEFT")
            row.count = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            row.count:SetJustifyH("RIGHT")
            if plan then
                local widget = args["cat"..i]
                row.check = assert(lib.NewControl(frame, {kind="check", title=L["Category"], width=28,
                    scope=function() return row.category end, get=widget.get,
                    set=function(value)
                        if row.category ~= ns.App.db.plans[ns.App.PendingPlan()] then return end
                        widget.set(nil, value)
                        ns.Options.Notify()
                    end}))
            end
            rows[i] = row
            return row
        end
        return {frame=frame, rows=rows, Refresh=function(width)
            local source = plan and ns.App.Picks(ns.App.PendingPlan()) or ns.App.Categories() or {}
            local first = plan and math.min(ns.Options.state.catPage or 0, math.floor(math.max(0,#source-1)/24))*24 or 0
            local n = #source < 2 and 0 or plan and math.min(24,#source-first) or #source
            local x, y = plan and 32 or 0, 0
            local right = math.min(plan and 84 or 220, math.floor((width-x)*.42))
            for i=1,math.max(#rows,n) do
                local row = rows[i] or create(i)
                row.name:SetShown(i<=n)
                row.count:SetShown(i<=n)
                if row.check then row.check.frame:SetShown(i<=n) end
                if i<=n then
                    local c = source[first+i]
                    local detail
                    if plan then
                        row.category = ns.App.db.plans[ns.App.PendingPlan()]
                        row.check.Refresh(28)
                        detail = c.steps==1 and L["1 step"] or L["%d steps"]:format(c.steps)
                    else
                        local counts, parts = c.counts, {}
                        for _,pair in ipairs({{"pass",L["%d passed"]},{"fail",L["%d failed"]},{"partial",L["%d partial"]},
                            {"unverified",L["%d unverified"]},{"skip",L["%d skipped"]},{"pending",L["%d open"]}}) do
                            if counts[pair[1]]>0 then parts[#parts+1] = pair[2]:format(counts[pair[1]]) end
                        end
                        detail = ns.Card.Colored(c.picked and #parts>0 and table.concat(parts," · ") or ns.App.StateWord(c.state,counts), c.state)
                    end
                    row.name:SetWidth(width-x-right-6)
                    row.name:SetText(ns.Slash.Esc(c.title))
                    row.count:SetWidth(right)
                    row.count:SetText(detail)
                    local h = math.max(28,row.name:GetStringHeight()+6,row.count:GetStringHeight()+6)
                    row.name:SetPoint("LEFT",frame,"TOPLEFT",x,-y-h/2)
                    row.count:SetPoint("RIGHT",frame,"TOPRIGHT",0,-y-h/2)
                    if row.check then row.check.frame:SetPoint("LEFT",frame,"TOPLEFT",0,-y-h/2) end
                    y = y+h
                end
            end
            return y
        end}
    end
end

-- The card, Categories and the picker share one look. LTT works in fractions, the saved settings in percent.
local LOOK = { scale = "card.scale", opacity = "card.background-opacity", textOpacity = "card.text-opacity", locked = "card.locked" }
function UI.Card(lib)
    return function(body, width, view)
        if not body.form then
            body.form = assert(lib.NewForm(body, {
                description(L["These settings change the card, Categories and Choose categories. Drag a window to move it."]),
                { create = function(parent, reflow)
                    return assert(lib.NewLookSettings(parent, reflow, {
                        fields = { "scale", "opacity", "textOpacity", "locked" }, strings = L, scope = ns.Settings.ProfileName,
                        get = function(name)
                            local value = ns.Settings.Get(LOOK[name])
                            return name == "locked" and value or name ~= "locked" and value / 100
                        end,
                        set = function(name, value)
                            return ns.Settings.Set(LOOK[name], name == "locked" and value or name ~= "locked" and math.floor(value * 100 + .5))
                        end,
                        sample = function() ns.Card.Show() end,
                        resetPosition = ns.Settings.ResetPosition, defaults = ns.Settings.DefaultLook,
                    }))
                end },
            }, view.Refresh))
            body.form.frame:SetPoint("TOPLEFT")
        end
        return body.form.Refresh(math.min(width, ROW_WIDTH))
    end
end

function UI.Sound(lib)
    return function(body, width, view)
        if not body.form then
            local args = ns.Options.Appearance(3).args
            local function row(key)
                local widget = args[key]
                return {
                    kind = widget.type == "range" and "range" or "check",
                    title = widget.name, help = widget.desc, min = widget.min, max = widget.max, step = widget.step,
                    unit = widget.type == "range" and "%" or nil, exact = widget.type == "range",
                    scope = ns.Settings.ProfileName, get = function() return ns.Settings.Get(key) end,
                    set = function(value) return ns.Settings.Set(key, value) end,
                }
            end
            body.form = assert(lib.NewForm(body, {
                description(L["The sound cue is only a sample. The volume channel applies to result sounds and samples."]),
                row("card.sound"),
                { create = function(parent, reflow) return assert(ns.Sound.NewPicker(parent, reflow)) end },
            }, view.Refresh))
            body.form.frame:SetPoint("TOPLEFT")
        end
        return body.form.Refresh(math.min(width, ROW_WIDTH))
    end
end

function UI.About(lib)
    return function(body, room)
        local width = math.min(room, ROW_WIDTH)
        if not body.about then
            body.about = assert(lib.NewAbout(body, width, ns.LibThatThatPins, {
                heading = L["CheckThat · Version %s"]:format(tostring(ns.version)),
                purpose = L["Guide a test run and record evidence for review."],
                gettingStarted = L["Getting started"],
                guide = L["Import a plan under Plans, select categories, then start a run. Home keeps your past results."],
                libraries = L["Libraries"], libraryHelp = L["Compare the included versions with the ones loaded for this session."],
                library = L["Library"], status = L["Status"], embedded = L["Embedded"], active = L["Active"],
                missing = L["Missing"], older = L["Older"], newer = L["Newer"], matching = L["Matching"],
            }))
        end
        assert(body.about.Refresh(width))
        return body.about.height
    end
end

function UI.CLI(lib)
    local commands, topics = ns.Slash.Commands()
    local function list(entries)
        return { create = function(parent) return assert(lib.NewCommandList(parent, entries)) end }
    end
    return function(body, width, view)
        if not body.form then
            body.form = assert(lib.NewForm(body, {
                { heading = L["Commands"] },
                description(L["Enter commands in chat. Replace text in angle brackets with your own value."]),
                list(commands),
                { heading = L["Find the right command"] },
                description(L["Use topic help for more options and examples."]),
                list(topics),
            }, view.Refresh))
            body.form.frame:SetPoint("TOPLEFT")
        end
        return body.form.Refresh(math.min(width, ROW_WIDTH))
    end
end
