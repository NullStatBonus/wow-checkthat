local _, ns = ...
local L, Export = ns.L, {}
ns.Export = Export

local window, field, dropdown, request, copy, copyFactory
local choices = {}
local function close() if window then window.Close() end end
function Export.IsOpen()
    return request ~= nil or (copy and copy.IsOpen()) or false
end

local function apply(fn, value)
    local current = request
    if not current or current.busy or not fn then return false end
    current.busy = true
    local ok, accepted, reason = pcall(fn, value)
    if request ~= current then return false end
    if ok and accepted ~= false then close(); return true end
    current.busy = nil
    current.hint = ok and reason or L["Check the plan string."]
    window.Refresh()
    field.Focus()
    return false
end

local function prompt(lib, title, content, onAccept, label, hint, opts)
    request = { accept = onAccept, choose = opts.onChoose, hint = hint }
    for i = #choices, 1, -1 do choices[i] = nil end
    for i, plan in ipairs(opts.choices or {}) do choices[i] = { id = plan.id, title = plan.text } end
    if not choices[1] then choices[1] = { id = "empty", title = L["No recent plans"] } end
    window = window or assert(lib.NewWindow({
        title = title, width = 520, height = 430, style = ns.Settings.Style(), closeStyle = ns.CloseStyle(lib),
        closed = function() request = nil end,
        status = function() return request.hint end,
        render = function(body, width, _, available)
            if not field then
                dropdown = assert(lib.NewControl(body, { kind = "dropdown", choices = choices,
                    title = L["Choose a plan"], get = function() return nil end,
                    disabled = function() if choices[1].id == "empty" then return L["No recent plans"] end end,
                    set = function(id) apply(request.choose, id) end }))
                field = assert(lib.NewMultiline(body, { mode = "paste", maxBytes = ns.Codec.LIMITS.encoded,
                    submitTitle = label, cancelTitle = L["Cancel"], cancel = close,
                    limitReason = L["Plan string too long."], invalidReason = L["Check the plan string."],
                    validate = function(s)
                        if not s:find("^%s*!CT1!") then return false, L["Check the plan string."] end
                        return true, L["%d bytes pasted."]:format(#s)
                    end,
                    commit = function(s) return apply(request.accept, s) end }))
                dropdown.frame:SetPoint("TOPLEFT")
                field.frame:SetPoint("TOPLEFT", dropdown.frame, "BOTTOMLEFT", 0, -12)
            end
            local top = dropdown.Refresh(width) + 12
            return top + field.Refresh(width, nil, math.max(0, available - top))
        end }))
    window.Open(ns.Adapter.KeyboardFocus())
    assert(window.frame:IsVisible() and field)
    field.SetDraft(content or "")
    field.Focus()
end

function Export.Prompt(title, content, onAccept, label, hint, _, opts)
    local lib = ns.LTTProvider(18, "NewWindow", "NewControl", "NewMultiline")
    if request then field.Focus(); return false end
    if lib and (not copy or copy.Close()) then
        local ok = pcall(prompt, lib, title, content, onAccept, label, hint, opts or {})
        if ok then return true end
        close()
        window, field, dropdown, request = nil, nil, nil, nil
    end
    ns.Slash.Print(L["Import unavailable. Reload and try again."])
    return false
end

function Export.Show(title, text, note, kind)
    local lib = ns.LTTProvider(17, "NewCopyWindow")
    if lib and not request then
        if copyFactory ~= lib.NewCopyWindow then
            if copy and not copy.Close() then return false end
            local ok, result = pcall(lib.NewCopyWindow, nil, { native = true, selectTitle = L["Select all"], style = ns.Settings.Style(), closeStyle = ns.CloseStyle(lib) })
            copy = ok and result or nil
            copyFactory = copy and lib.NewCopyWindow
        end
        local press = L["Press Ctrl+A to select everything, then Ctrl+C to copy."]
        if copy and copy.Show(kind or "diagnostics", title, text, note and (note .. " " .. press) or press) then return true end
    end
    ns.Slash.Print(L["Copy unavailable. Close other dialogs and try again."])
    return false
end
