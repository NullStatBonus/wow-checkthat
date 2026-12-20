-- The copyable text window (debug report, results string, plan import). One reusable frame.
local _, ns = ...
local L = ns.L

local Export = {}
ns.Export = Export

local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
local box

local function build()
    box = CreateFrame("Frame", "CheckThatTextBox", UIParent, "BackdropTemplate")
    box:SetSize(520, 240); box:SetPoint("CENTER"); box:SetFrameStrata("FULLSCREEN_DIALOG") -- above the card and its protected Run button (DIALOG)
    box:SetBackdrop(BACKDROP); box:SetBackdropColor(0, 0, 0, 0.95); box:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
    box:SetMovable(true); box:EnableMouse(true); box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", box.StartMoving); box:SetScript("OnDragStop", box.StopMovingOrSizing)
    box.title = box:CreateFontString(nil, "OVERLAY", "GameFontNormal"); box.title:SetPoint("TOPLEFT", 10, -8)
    box.title:SetWidth(470); box.title:SetJustifyH("LEFT")
    local close = CreateFrame("Button", nil, box, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 2, 2)
    local sf = CreateFrame("ScrollFrame", "CheckThatTextScroll", box, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 10, -32); sf:SetPoint("BOTTOMRIGHT", -30, 40)
    box.edit = CreateFrame("EditBox", nil, sf)
    box.edit:SetMultiLine(true); box.edit:SetFontObject("ChatFontNormal"); box.edit:SetWidth(470)
    box.edit:SetAutoFocus(true); sf:SetScrollChild(box.edit)
    box.edit:SetScript("OnEscapePressed", function() box:Hide() end)
    box.edit:SetScript("OnEditFocusGained", function(self) if box.readOnly then self:HighlightText() end end)
    -- Read-only text (report, results string): typing, cuts and deletes revert so the copy is exact.
    box.edit:SetScript("OnTextChanged", function(self, user)
        if user and box.readOnly then self:SetText(box.value or ""); self:HighlightText() end
    end)
    box.ok = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    box.ok:SetSize(90, 22); box.ok:SetPoint("BOTTOMRIGHT", -10, 10)
    box.ok:SetScript("OnClick", function()
        if not box:IsShown() then return end
        local fn, text = box.onAccept, box.edit:GetText()
        if fn then fn(text) else box:Hide() end
    end)
    box.hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); box.hint:SetPoint("BOTTOMLEFT", 10, 16)

    -- A small dropdown (plain buttons, no template): a "Recent" button opens a list of choices.
    box.recent = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    box.recent:SetSize(170, 22); box.recent:SetPoint("BOTTOMLEFT", 10, 10)
    box.menu = CreateFrame("Frame", nil, box, "BackdropTemplate")
    box.menu:SetBackdrop(BACKDROP); box.menu:SetBackdropColor(0, 0, 0, 1); box.menu:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
    box.menu:SetFrameLevel((tonumber(box:GetFrameLevel()) or 1) + 10); box.menu:SetWidth(300); box.menu:Hide()
    box.menu.items = {}
    box.recent:SetScript("OnClick", function() if box.menu:IsShown() then box.menu:Hide() else Export.OpenMenu() end end)
    box:HookScript("OnHide", function()
        box.menu:Hide()
        box.onAccept, box.onChoose, box.request = nil, nil, nil
        box.edit:ClearFocus()
    end)
end

-- Fill and show the choices list above the button.
function Export.OpenMenu()
    local menu, choices = box.menu, box.choices or {}
    for _, b in ipairs(menu.items) do b:Hide() end
    for i, ch in ipairs(choices) do
        local b = menu.items[i]
        if not b then
            b = CreateFrame("Button", nil, menu, "UIPanelButtonTemplate"); b:SetSize(288, 22)
            b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24); menu.items[i] = b
        end
        b:SetText(ch.text)
        -- The button's text is centred and not clipped: hold it to one line inside the button, cut with "..." (#246).
        local fs = b.GetFontString and b:GetFontString()
        if fs then fs:SetWidth(272); fs:SetWordWrap(false) end
        local choose = box.onChoose
        b:SetScript("OnClick", function() menu:Hide(); if choose then choose(ch.id) end end)
        b:Show()
    end
    menu:SetHeight(12 + math.max(1, #choices) * 24)
    menu:ClearAllPoints(); menu:SetPoint("BOTTOMLEFT", box.recent, "TOPLEFT", 0, 2)
    menu:Show()
end

-- Read-only reports use the shared controller. Keep only our own widget identity
-- through public AceGUI acquisition and release, so a close or Escape clears the key guard.
local window, windowGUI, windowRequest
local copy, copyFactory, copyGUI, copyFrame
local function closeImport(w)
    if not window or (w and window ~= w) then return false end
    local gui, current = windowGUI, window
    window, windowGUI, windowRequest = nil, nil, nil
    gui:Release(current)
    return true
end

local function closeCopy()
    if copy then return copy.Close() end
    return true
end
local function copyAdapter(gui)
    local proxy = {}
    function proxy:Create(kind)
        local widget = gui:Create(kind)
        if not copyFrame then copyFrame = widget end
        return widget
    end
    function proxy:Release(widget)
        if copyFrame == widget then copyFrame = nil end
        return gui:Release(widget)
    end
    -- Minor 14 registers its own copy container. Delegate the public registry
    -- methods too, keeping the same Ace pools shared with all other consumers.
    for _, method in ipairs({ "RegisterWidgetType", "GetWidgetVersion", "RegisterAsContainer" }) do
        if type(gui[method]) == "function" then
            proxy[method] = function(_, ...) return gui[method](gui, ...) end
        end
    end
    return proxy
end

function Export.IsOpen()
    return copyFrame ~= nil or window ~= nil or (box and box:IsShown()) or false
end

local function aceShow(title, text, note, kind)
    local gui = LibStub and LibStub("AceGUI-3.0", true)
    local lib = ns.LTTProvider and ns.LTTProvider(14, "NewCopyWindow")
    local factory = lib and lib.NewCopyWindow
    if factory ~= copyFactory or gui ~= copyGUI then
        if not closeCopy() then return false end
        copy, copyFactory, copyGUI = nil, factory, gui
    end
    if not (factory and gui and gui.Create and gui.Release) then return false end
    closeImport()
    if not copy then copy = factory(copyAdapter(gui)) end
    if not copy then return false end
    local press = L["Press Ctrl+A to select everything, then Ctrl+C to copy."]
    return copy.Show(kind or "diagnostics", title, text, note and (note .. " " .. press) or press)
end

-- note: one sentence before the copy hint, such as what the text includes.
function Export.Show(title, text, note, kind)
    local ok, shown = pcall(aceShow, title, text or "", note, kind)
    if ok and shown then if box then box:Hide() end return end
    if window then pcall(closeImport) end
    if not closeCopy() then return false end
    local press = L["Press Ctrl+C to copy."]
    Export.Prompt(title, text, nil, L["Close"], note and (note .. " " .. press) or press, true)
end

-- The editable import window in the same AceGUI frame: a "Choose a plan" dropdown above a text box with the button.
local function aceImport(title, content, onAccept, label, hint, opts)
    local gui = LibStub and LibStub("AceGUI-3.0", true)
    if not (gui and gui.Create) then return false end
    if not closeCopy() then return false end
    closeImport()
    local w = gui:Create("Frame")
    local request, edit = {}, nil
    window, windowGUI, windowRequest = w, gui, request
    local function close()
        if windowRequest == request then return closeImport(w) end
    end
    local function submit(fn, value)
        if windowRequest ~= request or request.busy or not fn then return true end
        request.busy = true
        local accepted, reason = fn(value)
        if windowRequest == request then
            if accepted == false then
                request.busy = false
                w:SetStatusText(reason or hint or "")
                if edit then edit:SetFocus() end
            else close() end
        end
        return true -- Ace must leave the retry button enabled and not mutate a released widget.
    end
    w:SetTitle(title)
    w:SetStatusText(hint or "")
    w:SetLayout("Flow")
    w:SetCallback("OnClose", close)
    local choices = opts and opts.choices
    if choices then
        local dd = gui:Create("Dropdown")
        local values, order = {}, {}
        for i, ch in ipairs(choices) do values[ch.id] = ch.text; order[i] = ch.id end
        dd:SetLabel(#choices > 0 and L["Choose a plan"] or L["No recent plans"])
        dd:SetList(values, order)
        dd:SetDisabled(#choices == 0)
        dd:SetFullWidth(true)
        dd:SetCallback("OnValueChanged", function(_, _, key)
            submit(opts.onChoose, key)
            if windowRequest == request then dd:SetValue(nil) end
        end)
        w:AddChild(dd)
    end
    edit = gui:Create("MultiLineEditBox")
    edit:SetLabel("")
    edit:SetNumLines(12)
    edit:SetFullWidth(true)
    -- MultiLineEditBox has no SetButtonText: its button is a plain frame (#246 in-game finding).
    if type(edit.button) == "table" and edit.button.SetText then edit.button:SetText(label or L["Import"]) end
    edit:SetText(content or "")
    edit:SetCallback("OnEnterPressed", function(_, _, text) return submit(onAccept, text) end)
    w:AddChild(edit)
    edit:SetFocus()
    return true
end

-- Editable text. onAccept(text) runs when the player presses the button.
-- opts.choices = { { id, text }, ... } adds a "Choose a plan" dropdown; opts.onChoose(id) runs on a pick.
function Export.Prompt(title, content, onAccept, label, hint, readOnly, opts)
    if onAccept and not readOnly then
        local ok, shown = pcall(aceImport, title, content, onAccept, label, hint, opts)
        if ok and shown then if box then box:Hide() end return end
        if ns.App and ns.App.Log then ns.App.Log("import window: plain window, AceGUI " .. (ok and "missing" or "failed: " .. tostring(shown))) end
        if window then pcall(closeImport) end
    end
    if not closeCopy() then return false end
    if window then pcall(closeImport) end
    if not box then build() end
    local request = {}
    box.request = request
    local function submit(fn)
        if not fn then return nil end
        return function(value)
            if box.request ~= request or request.busy or not box:IsShown() then return end
            request.busy = true
            local accepted, reason = fn(value)
            if box.request ~= request then return end
            if accepted == false then
                request.busy = false
                box.hint:SetText(reason or hint or "")
                box.edit:SetFocus()
            else box:Hide() end
        end
    end
    box.choices, box.onChoose = opts and opts.choices or false, submit(opts and opts.onChoose)
    box.menu:Hide()
    if box.choices then
        box.recent:SetText(#box.choices > 0 and L["Choose a plan"] or L["No recent plans"]); box.recent:Show()
        if #box.choices == 0 then box.recent:Disable() else box.recent:Enable() end
        box.hint:ClearAllPoints(); box.hint:SetPoint("BOTTOMLEFT", 190, 16)
    else
        box.recent:Hide(); box.hint:ClearAllPoints(); box.hint:SetPoint("BOTTOMLEFT", 10, 16)
    end
    box.readOnly, box.value = readOnly and true or false, content or ""
    box.title:SetText(title); box.onAccept = submit(onAccept)
    box.ok:SetText(label or L["Close"]); box.hint:SetText(hint or "")
    box.edit:SetText(content or ""); box:Show(); box.edit:HighlightText(); box.edit:SetFocus()
end
