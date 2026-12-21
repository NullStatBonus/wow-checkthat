-- Shared settings presentation. The registered Ace tree and its domain callbacks stay in Options.
local _, ns = ...
local L = ns.L

local UI = {}
ns.SettingsUI = UI

local function description(value) return { description = value } end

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
    local args, report = ns.Options.About(6).args, ns.Options.Advanced(4).args.report
    local rows = { { heading = args.version.name }, description(args.what.name) }
    local about, form, area
    return function(body, width, view)
        if not about then
            area = CreateFrame("Frame", nil, body)
            about = assert(lib.NewAbout(area, width, ns.LibThatThatPins, {
                libraries = L["Show versions and providers"], embedded = L["Embedded"], active = L["Active"],
                missing = L["Missing"], older = L["Older"], newer = L["Newer"], matching = L["Matching"],
                available = L["Available"], unavailable = L["Unavailable"],
                copyTitle = report.name, onCopy = report.func,
            }))
            about.toggle:HookScript("OnClick", function() view.Refresh() end)
            form = assert(lib.NewForm(body, rows))
        end
        assert(about.Refresh(width))
        form.frame:SetPoint("TOPLEFT")
        local y = form.Refresh(width) + 8
        area:SetSize(width, about.height)
        area:SetPoint("TOPLEFT", 0, -y)
        return y + about.height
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
