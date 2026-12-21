-- Shared settings presentation. The registered Ace tree and its domain callbacks stay in Options.
local _, ns = ...
local L = ns.L

local UI = {}
ns.SettingsUI = UI

local function description(value) return { description = value } end

function UI.Appearance(lib)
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
                description(L["Set size, opacity and position here. The card background is black."]),
                { heading = L["Size and opacity"] },
                row("card.scale"), row("card.background-opacity"), row("card.text-opacity"),
                { heading = L["Position"] }, description(args.posHelp.name), row("card.locked"),
                { actions = { { title = args.reset.name, run = function() ns.Settings.ResetPosition() end } } },
                description(args.resetHelp.name),
                { heading = L["Sound"] }, row("card.sound"),
                description(L["Sound samples do not change result sounds. The game's sound effects volume applies."]),
                { create = function(parent) return assert(ns.Sound.NewPicker(parent)) end },
            }, view.Refresh))
            body.form.frame:SetPoint("TOPLEFT")
        end
        return body.form.Refresh(width)
    end
end

function UI.About(lib)
    local args, report = ns.Options.About(6).args, ns.Options.Advanced(4).args.report
    local rows = { { heading = args.version.name }, description(args.what.name) }
    for _, key in ipairs({ "h_cmds", "cmd_ct", "cmd_import", "cmd_start", "cmd_debug", "cmd_log",
        "h_help", "helpAppearance", "helpRuns", "helpDiagnostics", "commandHelp" }) do
        local item = args[key]
        rows[#rows + 1] = item.type == "header" and { heading = item.name } or description(item.name)
    end
    local about, form
    return function(body, width, view)
        if not about then
            about = assert(lib.NewAbout(body, width, ns.LibThatThatPins, {
                libraries = L["Show versions and providers"], embedded = L["Embedded"], active = L["Active"],
                missing = L["Missing"], older = L["Older"], newer = L["Newer"], matching = L["Matching"],
                available = L["Available"], unavailable = L["Unavailable"],
                copyTitle = report.name, onCopy = report.func,
            }))
            about.toggle:HookScript("OnClick", function() view.Refresh() end)
            form = assert(lib.NewForm(body, rows))
        end
        assert(about.Refresh(width))
        local y = about.height + 8
        form.frame:SetPoint("TOPLEFT", 0, -y)
        return y + form.Refresh(width)
    end
end
