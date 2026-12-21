-- Shared settings presentation. The registered Ace tree and its domain callbacks stay in Options.
local _, ns = ...
local L = ns.L

local UI = {}
ns.SettingsUI = UI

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

function UI.Appearance(lib, sound)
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
            body.form = assert(lib.NewForm(body, sound and {
                description(L["Sound samples do not change result sounds. The game's sound effects volume applies."]),
                row("card.sound"),
                { create = function(parent) return assert(ns.Sound.NewPicker(parent)) end },
            } or {
                { heading = L["Size and opacity"] },
                description(L["Resize the card or dim its black background and text independently."]),
                row("card.scale"), row("card.background-opacity"), row("card.text-opacity"),
                { heading = L["Position"] }, description(args.posHelp.name), row("card.locked"),
                { actions = { { title = args.reset.name, run = function() ns.Settings.ResetPosition() end } } },
                description(args.resetHelp.name),
            }, view.Refresh))
            body.form.frame:SetPoint("TOPLEFT")
        end
        return body.form.Refresh(width)
    end
end

function UI.About(lib)
    local report = ns.Options.Advanced(4).args.report
    return function(body, width)
        if not body.about then
            body.about = assert(lib.NewAbout(body, width, ns.LibThatThatPins, {
                heading = L["CheckThat · Version %s"]:format(tostring(ns.version)),
                purpose = L["Guide a test run and record evidence for review."],
                gettingStarted = L["Getting started"],
                guide = L["Import a plan under Plans, select categories, then start a run. Home keeps your past results."],
                libraries = L["Libraries"], libraryHelp = L["Compare the included versions with the ones loaded for this session."],
                library = L["Library"], status = L["Status"], embedded = L["Embedded"], active = L["Active"],
                missing = L["Missing"], older = L["Older"], newer = L["Newer"], matching = L["Matching"],
                copyTitle = report.name, onCopy = report.func,
            }))
        end
        assert(body.about.Refresh(width))
        return body.about.height
    end
end

function UI.CLI(lib)
    local commands = {}
    for _, item in ipairs(ns.Options.Commands()) do commands[#commands+1] = { item[2], item[3] } end
    commands[#commands+1] = { "/ct status", L["Check settings."] }
    commands[#commands+1] = { "/ct get <key>", L["Read a value."] }
    commands[#commands+1] = { "/ct set <key> <value>", L["Change a setting."] }
    local topics = {
        { "/ct help appearance", L["Card settings and valid values."] },
        { "/ct help runs", L["Importing plans, verdicts and exports."] },
        { "/ct help diagnostics", L["Recording, copying and clearing diagnostic reports."] },
    }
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
        return body.form.Refresh(width)
    end
end
