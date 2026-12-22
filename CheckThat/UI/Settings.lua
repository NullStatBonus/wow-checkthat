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
    local args = ns.Options.About(6).args
    local function lines(...)
        local result = {}
        for i = 1, select("#", ...) do result[i] = args[select(i, ...)].name end
        return table.concat(result, "\n")
    end
    return lib.NewFeaturePage({
        { id = "home", title = L["CheckThat"], description = lines("version", "what") },
        { id = "plans", title = args.h_cmds.name, description = lines("cmd_ct", "cmd_import", "cmd_start") },
        { id = "advanced", title = args.h_help.name, description = lines("cmd_debug", "cmd_log", "helpAppearance", "helpRuns", "helpDiagnostics", "commandHelp") },
    }, ns.LibThatThatPins, {
        libraries = L["Show versions and providers"], embedded = L["Embedded"], active = L["Active"],
        missing = L["Missing"], older = L["Older"], newer = L["Newer"], matching = L["Matching"],
        available = L["Available"], unavailable = L["Unavailable"],
    })
end
