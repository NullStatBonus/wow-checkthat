-- The checklist card: one step at a time, copy boxes, the secure Run button, Pass / Fail / Skip / Undo.
-- Only the player's clicks do anything. Appearance comes from the profile (Core/Settings.lua).
local _, ns = ...
local L = ns.L
local App = ns.App
local Card = {}
ns.Card = Card

local card, text, content, contentTop
local hold -- { id = step id, verdict, by } while a recorded result stays on screen (Card.Hold)
local A = ns.Adapter

local function cfg()
    return (ns.addon and ns.addon.db and ns.addon.db.profile.card) or ns.defaults.profile.card
end

-- Command frames are public layout anchors. LTT owns input, disabled reasons and tooltips.
function ns.Command(parent, label, width, height, run, tip, options)
    local lib = assert(ns.LTTProvider(17, "NewControl"))
    local view
    options = options or {}
    options.kind, options.title, options.width, options.tip = "button", label, width, tip
    options.run = function() if view.frame:IsVisible() then run(view.frame) end end
    view = assert(lib.NewControl(parent, options))
    view.Resize(width, height)
    view.frame.ctCommand = view
    return view.frame
end

-- The shared window look of LibThatThat 1.0.21. An older library that another addon loaded has neither the glyphs nor this style.
function ns.CloseStyle(lib) return lib.NewGlyphButton and "glyph" or nil end

-- Neutral text follows the theme. Verdict colors keep their meaning in every theme.
local GREY, BODY = { .67, .67, .67 }, { 1, .94, .81 }
function ns.Ink(f, color)
    f.ctColor = color
    local style = (color == BODY or color == GREY) and ns.Settings.Style(true)
    local c = style and (color == BODY and style.text or color == GREY and style.muted) or color
    f:SetTextColor(c[1], c[2], c[3])
end
ns.INK = BODY

function ns.DisableCommand(frame, reason) frame.ctCommand.SetDisabled(reason) end

local function textAction(parent, label, width, align, run, indicator)
    return ns.Command(parent, label, width, 22, run, nil, { emphasis = "quiet", align = align, indicator = indicator })
end

-- A small button in the card's header: a shared glyph, or its letter with an older library.
local function headerAction(glyph, letter, run, tip)
    local lib = ns.LTTProvider(17, "NewControl")
    if not lib.NewGlyphButton then
        local button = ns.Command(card, letter, 24, 22, run, tip, { emphasis = "quiet" })
        button.SetSymbol = function(_, sign) button.ctCommand.SetText(sign) end
        return button
    end
    local blocked
    local button = assert(lib.NewGlyphButton(card, { glyph = glyph, title = tip, quiet = true, run = function(self)
        if self:IsVisible() and not blocked then run(self) end
    end }))
    local function paint() button.SetGlyph(glyph, blocked or tip) end
    button.ctCommand = { buttons = { button },
        SetDisabled = function(reason) blocked = reason; button.glyph.frame:SetAlpha(reason and .4 or 1); paint() end,
        SetOpacity = function(_, ink) button:SetAlpha(ink) end,
    }
    function button:SetSymbol(_, name, title) glyph, tip = name, title; paint() end
    return button
end

local function accent(frame, side)
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, .79, .39, 1)
    line:SetPoint("BOTTOMLEFT")
    if side then line:SetPoint("TOPLEFT"); line:SetWidth(3)
    else line:SetPoint("BOTTOMRIGHT"); line:SetHeight(2) end
    return line
end

local function copyBox(parent)
    local row = textAction(parent, L["Copy"], 268, "left", function(button)
        if button.value then ns.Export.Show(L["Copy"], button.value, nil, "quick") end
    end)
    row.fill = row:CreateTexture(nil, "BACKGROUND")
    row.fill:SetPoint("TOPLEFT"); row.fill:SetPoint("BOTTOMRIGHT", 74, 0)
    row.fill:SetColorTexture(.1, .075, .045, 1)
    row.edge = accent(row, true)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetText(L["Command"]); label:SetTextColor(1, .79, .39)
    label:SetPoint("LEFT", 9, 0)
    local copy = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    copy:SetText(L["Copy"]); copy:SetTextColor(.65, .85, .95)
    copy:SetPoint("RIGHT", -4, 0)
    function row.Layout(value)
        row.value = value
        row.ctCommand.SetText(value)
        local text = row.ctCommand.buttons[1].title
        local function wrap()
            text:ClearAllPoints()
            text:SetPoint("LEFT", row, "LEFT", 17 + label:GetStringWidth(), 0)
            text:SetWidth(math.max(60, 238 - label:GetStringWidth() - copy:GetStringWidth()))
            text:SetWordWrap(true); text:SetNonSpaceWrap(true); text:SetMaxLines(0)
            ns.Ink(text, BODY)
        end
        wrap()
        local height = math.max(38, text:GetStringHeight() + 12)
        row.ctCommand.Resize(268, height)
        wrap()
        return height
    end
    row.commandLabel, row.copyLabel = label, copy
    return row
end

-- The secure button is protected: the game refuses to anchor it to the card's regions or child frames.
-- It is anchored to the screen (UIParent) only, at coordinates read from the first command box after layout.
-- Never in combat; any failure is logged, never raised.
function Card.PlaceSecure()
    if not card or A.InCombat() or not card.secure then return end
    local anchor, secure = card.secureAnchor, card.secure
    if not card.secureWanted then return end
    -- Never let the state driver reveal a command at the last step's coordinates.
    card.clipped = true
    local function place()
        if not (anchor and anchor:IsVisible()) then return false end
        local right, top, bottom = anchor:GetRight(), anchor:GetTop(), anchor:GetBottom()
        local view = card.viewport.frame
        local upper, lower = view:GetTop(), view:GetBottom()
        if type(right) ~= "number" or type(top) ~= "number" or type(bottom) ~= "number"
            or type(upper) ~= "number" or type(lower) ~= "number" or top <= bottom
            or top > upper or bottom < lower then return false end
        local scale = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
        secure:ClearAllPoints()
        secure:SetScale(scale)
        secure:SetPoint("LEFT", UIParent, "BOTTOMLEFT", right + 8, (top + bottom) / 2)
        return true
    end
    local ok, positioned = pcall(place)
    card.clipped = not (ok and positioned)
    secure:SetShown(not card.clipped)
    if not ok and ns.Log then ns.Log.Failure("card", "could not place the Run button: " .. tostring(positioned)) end
end

-- Saved anchor, or the default when none is saved (reset position, profile switch).
function Card.ApplyPosition()
    if not card then return end
    local pos = cfg().pos
    card:ClearAllPoints()
    if pos then card:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else card:SetPoint("RIGHT", UIParent, "RIGHT", -20, 0) end
end

-- Scale, fill opacity (nothing drawn at zero), text opacity, theme colors and lock. Safe to call at any time.
function Card.ApplyAppearance()
    if not card then -- Categories can be open without the card
        if ns.Tracker then ns.Tracker.ApplyAppearance() end
        if ns.Picker then ns.Picker.Appearance() end
        return
    end
    local c = cfg()
    card:SetScale((c.scale or 100) / 100)
    Card.PlaceSecure()
    local bg = (c.backgroundOpacity or 100) / 100
    card.paint.fill:SetAlpha(bg)
    card.paint.edge(bg, bg > 0)
    local ta = (c.textOpacity or 100) / 100
    card.close:SetAlpha(ta)
    for _, f in ipairs(card.texts or {}) do
        f:SetAlpha(ta)
        if f.ctColor then ns.Ink(f, f.ctColor) end
    end
    for _, key in ipairs({"headBtn", "catBtn", "fold", "addNote", "prevBtn", "nextBtn", "collapse",
            "pass", "partial", "fail", "skip", "undo"}) do
        card[key].ctCommand.SetOpacity(bg, ta, ta, bg)
    end
    for _, copy in ipairs(card.copies) do
        copy.ctCommand.SetOpacity(bg, ta, ta, bg)
        copy.fill:SetAlpha(bg); copy.edge:SetAlpha(bg)
        copy.commandLabel:SetAlpha(ta); copy.copyLabel:SetAlpha(ta)
    end
    if ns.Tracker then ns.Tracker.ApplyAppearance() end
    if ns.Picker then ns.Picker.Appearance() end -- also before a run is drawn (#355)
    -- Nothing is drawn at zero: redraw so a hidden or shown tracker follows the setting at once.
    if card.drawn and card:IsShown() and Card.Refresh then Card.Refresh() end
end

local INNER = 356
local AMBER, GREEN, RED = { 1, 0.67, 0 }, { 0.6, 1, 0.6 }, { 1, 0.4, 0.4 }
local blindNow -- set below: does the step read the Lua error list while CheckThat cannot see errors?

-- The title is the strongest text on the card: the game's large font, two points larger, with an outline (game fonts
-- have no bold weight). Returns the font object's name; without CreateFont the stock large font stays.
function Card.TitleFont()
    if type(_G.CreateFont) ~= "function" then return "GameFontHighlightLarge" end
    local base = _G.GameFontHighlightLarge
    if type(base) ~= "table" then return "GameFontHighlightLarge" end
    local ok = pcall(function()
        local f = _G.CheckThatCardTitle or _G.CreateFont("CheckThatCardTitle")
        f:CopyFontObject(base)
        local path, size = base:GetFont()
        if type(path) == "string" and type(size) == "number" then f:SetFont(path, size + 2, "OUTLINE") end
    end)
    return ok and "CheckThatCardTitle" or "GameFontHighlightLarge"
end

local function fs(font, color, width, justify)
    local f = content:CreateFontString(nil, "OVERLAY", font)
    if color then ns.Ink(f, color) end
    if width then f:SetWidth(width) end
    f:SetJustifyH(justify or "LEFT"); f:SetJustifyV("TOP")
    card.texts[#card.texts + 1] = f
    return f
end

-- One line (cut with an ellipsis by the game) or a few wrapped lines; never past the width the font string has.
local function fit(f, lines)
    f:SetWordWrap(lines > 1)
    f:SetMaxLines(lines)
end

local function place(frame, x, y, anchor)
    frame:ClearAllPoints(); frame:SetPoint("TOPLEFT", anchor or content, "TOPLEFT", x, contentTop - y)
end

-- Tracker colors by category state. Blue is untested (the card's progress blue), yellow is partial or unverified.
local STATE_COLOR = { red = { 0.9, 0.2, 0.2 }, yellow = { 1, 0.82, 0 }, green = { 0.1, 0.8, 0.1 }, blue = { 0.4, 0.7, 1 }, grey = { 0.5, 0.5, 0.5 }, off = { 0.3, 0.3, 0.3 } }
local STATE_TEXT = { red = RED, yellow = AMBER, green = GREEN, blue = { 0.5, 0.75, 1 }, grey = GREY, off = GREY }
Card.STATE_COLOR, Card.STATE_TEXT = STATE_COLOR, STATE_TEXT
Card.STEP_STATE = { pass = "green", fail = "red", partial = "yellow", unverified = "yellow", pending = "blue", skip = "grey" }
Card.MAX_SEGMENTS = 8

function Card.Colored(word, state)
    local c = Card.STATE_TEXT[state] or Card.STATE_TEXT.grey
    return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, word)
end

-- "1 failed · 4 of 8 done": the overall result in words, so the colors are never the only signal.
function Card.Caption(overall, sum)
    return L["%s · %d of %d passed"]:format(App.StatePhrase(overall, sum), sum.pass or 0, sum.total)
end



-- The hover text of the result buttons: what each result means.
Card.VERDICT_TIP = {
    pass = L["The step worked as expected."],
    partial = L["The step mostly worked, with a small problem."],
    fail = L["The step did not work as expected."],
    skip = L["You cannot test this step now."],
}

-- A result from a button or a bound key. The result is recorded first; a drawing error afterwards is logged,
-- never allowed to look like a stuck step.
function Card.Verdict(v)
    if hold then
        -- The press came while the last result was on screen (a double press, or one meant for that step); it never judges the next one.
        Card.EndHold()
        App.Log(("result %s ignored: the card was showing a result"):format(v))
        ns.Slash.Print(L["The card now shows the next step. That press recorded no result."])
        Card.Refresh()
        return
    end
    if Card.NoteOpen() and not card.saveNote() then return end
    local a, _, step = App.Verdict(v, card.noteValue)
    if a then
        card.noteValue = nil
        Card.Settled(step, a.verdict, "player")
    end
    local ok, err = pcall(function() Card.AfterVerdict(step); Card.Refresh() end)
    if not ok and ns.Log then ns.Log.Failure("card", "after " .. v .. ": " .. tostring(err)) end
end

-- A bound key (Bindings.xml): the same as the button, only while the card shows a step with its verdict buttons.
function Card.KeyVerdict(v)
    if ns.Review and ns.Review.BlocksKeys() then return end
    local btn = card and card[v]
    local function seen(f) return f and (f.IsVisible and f:IsVisible() or (not f.IsVisible and f:IsShown())) end -- hidden UI (Alt+Z) hides its children
    if card and hold and seen(card) then return Card.Verdict(v) end -- the pause ends; the press judges nothing
    if not (card and seen(card) and seen(btn)) then
        App.Log(("key %s ignored: card not visible"):format(v))
        ns.Slash.Print(L["Open the checklist and show a step to record a result with a key."])
        return
    end
    App.Log(("key %s"):format(v)) -- before the verdict, so a step can check its own key press
    Card.Verdict(v)
end
_G.BINDING_HEADER_CHECKTHAT = "CheckThat"
_G.BINDING_NAME_CHECKTHAT_PASS = L["Pass"]
_G.BINDING_NAME_CHECKTHAT_PARTIAL = L["Partial"]
_G.BINDING_NAME_CHECKTHAT_FAIL = L["Fail"]
_G.BINDING_NAME_CHECKTHAT_SKIP = L["Skip"]
function CheckThat_Key(v) if ns.Card then ns.Card.KeyVerdict(v) end end

function Card.StartPicked()
    local addon = App.PendingPlan()
    local plan = App.db.plans[addon]
    local function active() return App.RunOpen() and App.db.currentByChar[App.Character()] end
    local before, picks = active(), App.PickedIds(addon)
    local function start()
        if active() ~= before or App.PendingPlan() ~= addon or App.db.plans[addon] ~= plan
            or table.concat(App.PickedIds(addon) or {}, " ") ~= table.concat(picks or {}, " ") then
            ns.Slash.Print(L["The plan or run changed. Select Start run again."])
            return
        end
        local run, err = App.Start(addon, picks)
        if not run then ns.Slash.Print(err); Card.Refresh(); return end
        if ns.Picker then ns.Picker.Hide() end
        Card.Show()
        if ns.Options then ns.Options.Notify() end
    end
    if not before or not plan then return start() end
    local ask = L["Start %s? This replaces your active run. Your history limit may remove older runs."]:format(ns.Slash.Esc(plan.plan.title))
    if not A.Confirm(ask, start, nil, { confirm = L["Start run"] }) then
        ns.Slash.Print(L["The confirmation window is not available. The run stays active."])
    end
end

local function build()
    local lib = assert(ns.LTTProvider(17, "NewPanel", "NewControl", "NewForm", "NewCloseButton",
        "NewInlineActions", "NewProgress", "NewScrollArea", "NewStatus", "NewMove"))
    local root, paint = lib.NewPanel(UIParent, nil, ns.Settings.Style(true))
    card = assert(root)
    card.paint = paint
    _G.CheckThatCard = card
    content, contentTop = card, 0
    card:SetSize(380, 300)
    card:SetMovable(true); card:EnableMouse(true); card:SetClampedToScreen(true); card:RegisterForDrag("LeftButton")
    assert(ns.Review.Movable(card, "pos", Card.ApplyPosition))
    card.texts, card.rows = {}, {}
    card.secureAnchor = false
    card.secure = false -- created out of combat by Card.EnsureSecure
    card.ticking = false

    -- Header: where we are, and the controls that always stay in the same place.
    card.head = fs("GameFontHighlightSmall", GREY, 120); card.head:SetPoint("TOPLEFT", 12, -9)
    card.headBtn = textAction(card, L["Menu"], 68, "left", Card.RunMenu, true)
    card.close = assert(lib.NewCloseButton(card, {onClose = Card.Hide, inset = lib.NewGlyphButton and 4 or 2, closeStyle = ns.CloseStyle(lib)}))
    card.collapse = headerAction("minus", "-", function() cfg().collapsed = not cfg().collapsed; Card.Refresh() end, lib.NewGlyphButton and L["Collapse"])
    local apart = lib.NewGlyphButton and -4 or -2
    card.collapse:SetPoint("RIGHT", card.close, "LEFT", apart, 0)
    card.nextBtn = headerAction("chevron-right", ">", function() Card.Go(1) end, L["Next"])
    card.nextBtn:SetPoint("RIGHT", card.collapse, "LEFT", apart, 0)
    card.prevBtn = headerAction("chevron-left", "<", function() Card.Go(-1) end, L["Previous"])
    card.prevBtn:SetPoint("RIGHT", card.nextBtn, "LEFT", lib.NewGlyphButton and -4 or -1, 0)

    card.progress = assert(lib.NewProgress(card))
    card.progress.frame:SetPoint("TOPLEFT", 12, -26)
    card.catBtn = textAction(card, L["Categories"], 96, "right", function() ns.Tracker.Toggle() end)
    card.catBtn:SetPoint("TOPRIGHT", -12, -30)
    card.viewport = assert(lib.NewScrollArea(card))
    content = card.viewport.body
    card.viewport.frame:HookScript("OnVerticalScroll", function(view)
        if card.noteOpen then
            local field = card.notes.Field("note")
            local top, bottom = card.note:GetTop(), card.note:GetBottom()
            if field and top and bottom and view:GetTop() and view:GetBottom()
                and (top <= view:GetBottom() or bottom >= view:GetTop()) then field.Blur() end
        end
        Card.PlaceSecure()
    end)
    card.status = assert(lib.NewStatus(content))
    card.texts[#card.texts+1] = card.status.frame
    card.picks = {}
    card.pickNote = fs("GameFontHighlightSmall", GREY, 340)

    local titleFont = Card.TitleFont()
    card.titleFont = titleFont
    card.title = fs(titleFont, BODY, INNER)
    -- Over the collapsed title: shows the full text on hover and passes a drag on to the card.
    card.titleHit = CreateFrame("Frame", nil, content)
    card.titleHit:EnableMouse(true); card.titleHit:RegisterForDrag("LeftButton")
    card.titleHit:SetPoint("TOPLEFT", card.title, "TOPLEFT"); card.titleHit:SetPoint("BOTTOMRIGHT", card.title, "BOTTOMRIGHT")
    card.titleHit:SetScript("OnEnter", function(self) A.Tooltip(self, self.full) end)
    card.titleHit:SetScript("OnLeave", function() A.TooltipHide() end)
    for _, ev in ipairs({ "OnDragStart", "OnDragStop" }) do
        card.titleHit:SetScript(ev, function() local f = card:GetScript(ev); if f then f(card) end end)
    end
    card.context = fs("GameFontHighlightSmall", GREY, INNER)
    card.reads = fs("GameFontHighlightSmall", GREY, INNER) -- the variables of other addons a plan reads (start screen)
    card.evidence = fs("GameFontHighlight", AMBER, INNER)
    card.hint = fs("GameFontHighlightSmall", GREY, INNER)
    card.tally = fs("GameFontHighlight", BODY, INNER)
    card.blocked = fs("GameFontHighlightSmall", GREY, INNER)
    card.checksHead = fs("GameFontHighlightSmall", GREEN, INNER)
    card.checks = fs("GameFontHighlight", BODY, INNER)
    card.fold = textAction(content, L["Setup"], INNER, "left", function(button)
        Card.ToggleSetup(button.key)
        Card.Refresh()
    end)
    card.addNote = textAction(content, L["+ Add note"], INNER, "left", function()
        if ns.Options.IsOpen() then ns.Options.Close() end
        card.noteOpen = true
        Card.Refresh()
        local field = card.notes.Field("note")
        if field then field.Focus() end
    end)
    card.acts, card.exActs, card.setupOpen = {}, {}, {}
    card.recorded = fs("GameFontHighlight", BODY, INNER)
    card.cleanup = fs("GameFontHighlight", BODY, INNER) -- the last step's cleanup (#247)
    card.result = fs(titleFont, BODY, INNER) -- the result word while the card holds it
    card.redo = ns.Command(card, L["Redo this step"], 126, 24, function() App.Begin(); Card.Refresh() end)
    card.redo:SetPoint("BOTTOMLEFT", 12, 12)

    card.copies = {}
    for i = 1, 4 do card.copies[i] = copyBox(content) end
    Card.EnsureSecure()
    card:HookScript("OnHide", function()
        if ns.Review then ns.Review.Cancel() end
        if A.InCombat() or not card.secure then return end
        -- Release the state driver too, or it shows the button again beside no card.
        card.secureWanted = false
        if card.combatHide ~= false then card.combatHide = false; A.ReleaseCombatHide(card.secure) end
        card.secure:Hide()
    end)
    card:HookScript("OnShow", function() Card.Refresh() end)

    local function dismissNote()
        card.noteOpen = false
        card.notes.Release()
        Card.Refresh()
    end
    function card.commitNote()
        local field = card.notes.Field("note")
        if not field then return false end
        local ok, why = field.Commit()
        return ok or why == "clean"
    end
    function card.saveNote()
        if not card.commitNote() then return false end
        dismissNote()
        return true
    end
    card.notes = assert(lib.NewForm(content, {{ fieldKey = "note", create = function(parent, reflow)
        return assert(lib.NewControl(parent, {
            kind = "text", tip = L["Note"], scope = function() return card.noteKey end,
            get = function() return card.noteValue or "" end,
            validate = function(value) return #value <= 200, L["Use at most 200 bytes."] end,
            set = function(value) card.noteValue = value ~= "" and value or nil end,
            enter = card.saveNote, escape = dismissNote, reflow = reflow,
        }))
    end }}, function() Card.Refresh() end))
    card.note = card.notes.frame
    card.noteButtons = assert(lib.NewInlineActions(content, {
        saveTitle = L["Save note (Enter)"], cancelTitle = L["Discard note (Escape)"],
        save = card.saveNote, cancel = dismissNote,
    }))
    card.noteActions = card.noteButtons.frame
    card.noteActions:SetPoint("TOPLEFT", card.note, "TOPRIGHT", 4, -1)

    -- Verdict buttons keep their positions as the current step changes.
    local last
    for _, key in ipairs({ "pass", "partial", "fail", "skip" }) do
        local label = ({ pass = L["Pass"], partial = L["Partial"], fail = L["Fail"], skip = L["Skip"] })[key]
        local b = ns.Command(card, label, 68, 26, function() Card.Verdict(key) end, Card.VERDICT_TIP[key], { accent = STATE_TEXT[Card.STEP_STATE[key]] })
        if last then b:SetPoint("LEFT", last, "RIGHT", 4, 0) else b:SetPoint("BOTTOMLEFT", 12, 12) end
        card[key], last = b, b
    end
    card.undo = ns.Command(card, L["Undo"], 62, 26, function() App.Undo(); Card.Refresh() end)
    card.undo:SetPoint("BOTTOMRIGHT", -12, 12)
    card.mainBtn = ns.Command(card, L["Start screen"], 112, 24, function()
        -- Back to the card's start screen: show the finished run's plan with Start run and Import a plan.
        local run = App.Current()
        local addon = run and App.db.plans[run.addon] and run.addon or App.db.ui.lastImport
        if addon and App.db.plans[addon] then App.db.ui.pendingStart = addon end
        Card.Refresh()
    end)
    card.resultsBtn = ns.Command(content, L["Results"], 82, 24, function() ns.Review.Show() end)
    card.exportBtn = ns.Command(card, L["Export results"], 118, 24, function() Card.ExportNow() end)
    card.start = ns.Command(card, L["Start run"], 100, 24, Card.StartPicked)
    card.start:SetPoint("BOTTOMLEFT", 12, 12)
    card.importAgain = ns.Command(card, L["Import a plan"], 120, 24, Card.ImportPrompt)
    card.importAgain:SetPoint("LEFT", card.start, "RIGHT", 6, 0)
    card.chooseBtn = ns.Command(content, L["Choose categories"], 160, 24, function()
        if ns.Picker then ns.Picker.Show(App.PendingPlan()) end
    end)
    card.resume = ns.Command(card, L["Resume run"], 112, 24, function() App.db.ui.pendingStart = nil; Card.Refresh() end)
    card.resume:SetPoint("LEFT", card.importAgain, "RIGHT", 6, 0)

    -- Label column rows: Setup / Do / Expect.
    for i = 1, 3 do
        local label = fs("GameFontHighlightSmall", GREY, 46)
        local text = fs("GameFontHighlight", BODY, 298)
        card.rows[i] = { label = label, body = text }
    end
    Card.ApplyPosition()
    Card.ApplyAppearance()
end

-- The secure button is its own top-level frame, so it never makes the card a protected parent: the card can
-- move, resize and hide in combat. The button is created, changed and shown out of combat only. A state driver
-- hides it for the whole of combat, so a stale macro can never be clicked.
function Card.EnsureSecure()
    if card.secure then return card.secure end
    if A.InCombat() then return nil end
    local s = CreateFrame("Button", "CheckThatSecureButton", UIParent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    s:SetSize(60, 26)
    local face = s:CreateTexture(nil, "ARTWORK")
    face:SetAllPoints()
    face:SetColorTexture(.18, .23, .28, 1)
    accent(s, false)
    local label = s:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("CENTER")
    label:SetText(L["Run"])
    label:SetTextColor(1, .94, .81)
    s:SetFrameStrata("HIGH")
    s:SetAttribute("type", "macro")
    s:SetAttribute("useOnKeyDown", false)
    s:RegisterForClicks("AnyUp")
    A.HideInCombat(s); card.combatHide = true
    -- The game's own state driver shows this button again after combat. It must show only with a step that has commands.
    s:HookScript("OnShow", function(self)
        if A.InCombat() then return end
        if card.clipped and card.secureWanted then self:Hide(); return end
        if card.secureWanted then return end -- protected in combat; fine when a step wants it
        self:Hide()
        local _, _, cur = App.Current()
        -- The state driver shows the button about five times a second. One line for each screen is enough.
        local msg = "run button hidden: nothing to run on this screen (step " .. (cur and cur.id or "none") .. ")"
        if card.hiddenLogged ~= msg then card.hiddenLogged = msg; App.Log(msg) end
    end)
    s:Hide()
    card.secure = s
    return s
end

local function setMacro(step, plan)
    local body = App.MacroText(step, plan)
    local s = not A.InCombat() and Card.EnsureSecure()
    if not s then card.pendingMacro = true; return end -- in combat: the button is hidden (state driver) and is set up after combat
    card.pendingMacro = nil
    card.clipped = true
    card.secureWanted = body and card:IsShown() and true or false
    if card.secureWanted then card.hiddenLogged = nil end
    if card.secureWanted then
        if not card.combatHide then card.combatHide = true; A.HideInCombat(s) end -- the driver hides it for the whole of combat
        s:SetAttribute("macrotext", body)
    else
        -- The driver would show the button again every 0.2 seconds. Out of combat it is safe to release it while unused.
        if card.combatHide ~= false then card.combatHide = false; A.ReleaseCombatHide(s) end
        s:SetAttribute("macrotext", ""); s:Hide()
    end
end

-- A plan can ask for evidence to be shared at a point: a reload (logs reach saved variables) or the export string.
function Card.AfterVerdict(step)
    if not step then return end
    if step.share == "export" then Card.ExportNow()
    elseif step.share == "reload" then
        ns.Slash.Print(L["This plan asks for a reload now so the log reaches the saved file. Type /reload."])
        local run = App.Current()
        App.db.ui.shareReload = run and run.runId or nil -- belongs to this run; cleared when the UI loads again
    end
end

-- Ask first, then end the current run. The answer re-checks that the run is still the same one.
function Card.ConfirmEnd()
    local run, err = App.CanEnd()
    if not run then ns.Slash.Print(err); return end
    local runId = run.runId
    local shown = A.Confirm(L["End this run? Your recorded results will be kept. You cannot resume this run."], function()
        local ended, why = App.End(runId)
        if ended then ns.Slash.Print(L["Run ended."]) else ns.Slash.Print(why) end
        Card.Refresh()
    end, nil, { confirm = L["End run"] })
    if not shown then ns.Slash.Print(L["The confirmation window is not available. The run stays active."]) end
end

-- Ask first, then end the run and forget its plan. The results stay for export.
function Card.ConfirmClear()
    local run, err = App.CanEnd()
    if not run then ns.Slash.Print(err); return end
    local runId = run.runId
    local plan = App.db.planStore[run.planDigest or ""]
    local name = ns.Slash.Esc(plan and plan.title or run.addon):gsub("%%", "%%%%") -- the dialog formats its text
    local shown = A.Confirm(L["Clear the plan %s? The run ends, your recorded results stay for export, and the plan leaves your loaded and recent plans."]:format(name), function()
        local cleared, why = App.ClearPlan(runId)
        if cleared then ns.Slash.Print(L["Plan cleared. The run ended."]) else ns.Slash.Print(why) end
        if ns.Options and ns.Options.Notify then ns.Options.Notify() end
        Card.Refresh()
    end, nil, { confirm = L["Clear plan"] })
    if not shown then ns.Slash.Print(L["The confirmation window is not available. The run stays active."]) end
end

-- A failed menu never selects one of its actions.
function Card.NoteOpen()
    return card and card.noteOpen and card.note:IsVisible() or false
end

function Card.RunMenu(owner)
    if Card.NoteOpen() then return false end
    local items = {
        { L["Import..."], Card.ImportPrompt },
        { L["Settings"], function() ns.Options.Open("home") end },
        { L["End run..."], Card.ConfirmEnd },
        { L["Clear plan..."], Card.ConfirmClear },
    }
    if ns.Review and ns.Review.Available() then
        items[#items + 1] = { L["Results"], function() ns.Review.Show() end }
    end
    return ns.Review and ns.Review.Menu(owner, items)
end

function Card.ExportNow(runId)
    local s, err = App.Export(runId)
    if not s then ns.Slash.Print(err); return end
    local run = App.db.runs[runId or App.ShownId()]
    local note = L["The results include your character and realm name."]
    if run and run.endedAt then
        note = L["%s · %s"]:format(ns.Slash.Esc(run.planTitle or run.addon), run.runId) .. "\n" .. note
    end
    ns.Export.Show(L["Results string"], s, note, "export")
end

function Card.ImportPrompt()
    local function importPlan(value, recent)
        local read = recent and App.UseRecent or App.ImportPlan
        local plan, err = read(value)
        if not plan then
            local message = recent and err or L["Import failed. %s"]:format(err)
            ns.Slash.Print(message)
            return false, message
        end
        local format = recent and L["Using %s."] or L["Imported %s."]
        ns.Slash.Print(format:format(plan.title))
        Card.Show()
        if ns.Options and ns.Options.Notify then ns.Options.Notify() end
        Card.Refresh()
        return true
    end
    local function choose(id)
        local builtin = App.BuiltInString(id)
        return importPlan(builtin or id, not builtin)
    end
    ns.Export.Prompt(L["Import a plan"], "", importPlan, L["Import"], L["Paste a plan string that starts with !CT1!, or select one in Choose a plan."], nil,
        { choices = App.ImportChoices(), onChoose = choose })
end

-- Evidence explanations are English for the log and the report; the card shows a translated sentence.
local WHY = {
    ["no matching log line"] = L["no matching log line"],
    ["log rolled over; evidence lost"] = L["the log rolled over"],
    ["value unavailable"] = L["the value is not available"],
    ["no matching fact"] = L["the addon reported no matching fact"],
    [ns.Evidence.TOO_LONG] = L["a log line took too long to check"],
    [ns.Evidence.PENDING] = L["CheckThat is still checking the log"],
    ["log position missing (the step opened without it)"] = L["the step opened without a place in the log"],
    ["run has no start position (it started before CheckThat saved one)"] = L["the run started before CheckThat marked its place in the log"],
    ["log was not readable when the run started"] = L["the log could not be read when the run started"],
    ["log was not readable when the step opened"] = L["the log could not be read when the step opened"],
    ["unknown log source"] = L["the plan names a log that it does not define"],
    ["unknown op"] = L["the plan has a check that CheckThat cannot run"],
    ["unknown probe"] = L["the plan has a check that CheckThat cannot run"],
    ["this log keeps no time for these lines, so a within check cannot be judged"] = L["the log has no times for these lines"],
    ["this log's clock runs back in these lines, so a within check cannot be judged"] = L["the log times run backward in these lines"],
}

-- The reason a check is unverified, in the player's words. addon is the addon under test: a hint to turn on a debug log
-- names it, so it is not read as CheckThat's own /ct debug.
function Card.Why(why, addon)
    if WHY[why] then return WHY[why] end
    local name = (tostring(addon or "?"):gsub("|", "||"))
    if why == "no new log lines (is debug on?)" then return L["no new log lines from %s; check that its debug log is on"]:format(name) end
    if why == "log not readable (is debug on and the addon loaded?)" then
        return L["the log of %s cannot be read; check that it is loaded and its debug log is on"]:format(name)
    end
    if why:find("^log rolled over") then return L["the log rolled over"] end
    local item = why:match("^sequence stopped at item (%d+)$")
    if item then return L["line %d of the sequence did not appear"]:format(tonumber(item)) end
    local n, need = why:match("^(%d+) matched, (%d+) needed$")
    if n then return L["%d of %d matching lines appeared"]:format(tonumber(n), tonumber(need)) end
    local value = why:match("^no value for {(.-)}")
    if value then return L["no earlier step captured {%s}"]:format((value:gsub("|", "||"))) end
    if why:find("; it was not run$") then return L["the plan has a pattern that CheckThat cannot run"] end
    return L["check /ct log for details"]
end

local function hideAll()
    if card.status then card.status.frame:Hide() end
    for _, e in ipairs(card.copies) do e:Hide() end
    for _, k in ipairs({ "pass", "partial", "fail", "skip", "undo", "noteActions", "start", "importAgain", "exportBtn", "resultsBtn", "evidence", "hint", "tally", "context", "pickNote", "reads", "chooseBtn", "title", "resume", "blocked", "checksHead", "fold", "addNote", "checks", "recorded", "result", "redo", "prevBtn", "nextBtn", "mainBtn", "headBtn", "titleHit", "cleanup" }) do card[k]:Hide() end
    for _, r in ipairs(card.rows) do r.label:Hide(); r.body:Hide() end
    card.progress.Clear()
    card.catBtn:Hide()
    for _, p in ipairs(card.picks) do p.check:Hide(); p.label:Hide() end
    for _, r in ipairs(card.acts) do r.box:Hide(); r.label:Hide(); r.hit:Hide() end
    for _, r in ipairs(card.exActs) do r.box:Hide(); r.label:Hide(); r.hit:Hide() end
    card.secureWanted = false
    if not A.InCombat() and card.secure then card.secure:Hide() end
end

local function setText(f, str, color)
    f:SetText(str or "")
    if color then ns.Ink(f, color) end
    f:Show()
end

-- A note belongs to one attempt of one step; the box is cleared when this key changes.
local function noteKeyOf(run, step, rec) return run.runId .. "/" .. step.id .. "/" .. #rec.attempts end

-- Slots stay in plan order even when a category is not selected.
local function segment(counts, picked, tip)
    local base = not picked and { .16, .16, .16 } or counts.pending > 0 and { .12, .21, .3 } or { .25, .25, .25 }
    local parts = {}
    local function part(count, color)
        if count > 0 then parts[#parts + 1] = { fraction = count / counts.total, color = color } end
    end
    if picked and counts.total > 0 then
        part(counts.pass, STATE_COLOR.green)
        part(counts.partial + counts.unverified, STATE_COLOR.yellow)
        part(counts.fail, STATE_COLOR.red)
        part(counts.skip, STATE_COLOR.grey)
    end
    return { base = base, parts = parts, tip = tip }
end

local function progress(rows, overall, counts, inner, mini)
    local slots = {}
    if rows and #rows > 0 and #rows <= Card.MAX_SEGMENTS then
        for i, row in ipairs(rows) do slots[i] = segment(row.counts, row.picked, App.CategoryLine(row)) end
    else
        slots[1] = segment(counts, true)
    end
    local categories = not mini and rows and #rows > 1
    if categories then card.catBtn:Show() end
    local caption = L["%s · %d of %d checked"]:format(App.StatePhrase(overall, counts), counts.resolved, counts.total)
    card.progress.frame:SetAlpha((cfg().textOpacity or 100) / 100)
    local height = assert(card.progress.RenderSegments(inner, Card.Colored(caption, overall), slots, categories and inner - 104 or inner))
    -- Leave two units below the strip at y26 or the Categories button ending at y52.
    return math.max(categories and 52 or 0, 26 + height) + 2
end

-- The items for one category: add it, go to its first open step, or rerun it.
function Card.CategoryItems(r)
    local id, items = r.id, {}
    if not r.picked then
        items[#items + 1] = { L["Add to run: %s"]:format(r.title), function() local _, err = App.Select(id); if err then ns.Slash.Print(err) end; Card.Refresh() end }
        return items
    end
    if r.counts.open > 0 then
        items[#items + 1] = { L["Go to first open step: %s"]:format(r.title), function()
            local kind, err = App.Trigger(id); if not kind then ns.Slash.Print(err) end; Card.Refresh() end }
    end
    if r.counts.resolved > 0 then
        items[#items + 1] = { L["Rerun category: %s"]:format(r.title), function() Card.AskRerun(id) end }
    end
    if App.CanDeselect(id) then
        items[#items + 1] = { L["Remove from run: %s"]:format(r.title), function()
            local ok, err = App.Deselect(id); if not ok then ns.Slash.Print(err) end; Card.Refresh() end }
    end
    return items
end

function Card.AskRerun(id)
    local n, title = App.RerunCount(id)
    if not n then ns.Slash.Print(title); return end
    if n == 0 then ns.Slash.Print(App.NothingToReopen(id, title)); return end
    Card.ConfirmRerun(id, n, title)
end

-- Ask first: a rerun reopens recorded results and takes them out of Undo. Earlier attempts stay in the export.
function Card.ConfirmRerun(id, n, title)
    local count, _, scope = App.RerunCount(id, true)
    if count ~= n or not scope then ns.Slash.Print(L["The run on the card changed. Nothing was reopened."]); return end
    local safe = ns.Slash.Esc(title):gsub("%%", "%%%%") -- the dialog formats its text
    local asked = App.Current()
    local runId = asked and asked.runId
    local ask
    if id == ns.Run.FAILED then
        ask = n == 1 and L["Rerun the 1 failed or unverified step? Earlier attempts stay in the export."]
            or L["Rerun the %d failed or unverified steps? Earlier attempts stay in the export."]:format(n)
    elseif n == 1 then ask = L["Rerun %s? This reopens 1 completed step. Earlier attempts stay in the export."]:format(safe)
    else ask = L["Rerun %s? This reopens %d completed steps. Earlier attempts stay in the export."]:format(safe, n) end
    local shown = A.Confirm(ask, function()
        local now = App.Current()
        if not (now and now.runId == runId) then ns.Slash.Print(L["The run on the card changed. Nothing was reopened."]); return end
        local currentCount, _, current = App.RerunCount(id, true)
        local changed = currentCount ~= n or not current or #current ~= #scope
        if not changed then
            for i, before in ipairs(scope) do
                local after = current[i]
                if before.id ~= after.id or before.verdict ~= after.verdict or before.count ~= after.count
                    or before.last ~= after.last or before.result ~= after.result then changed = true; break end
            end
        end
        if changed then ns.Slash.Print(L["The run on the card changed. Nothing was reopened."]); return end
        local reopened, why = App.Rerun(id)
        if not reopened then ns.Slash.Print(why)
        elseif id == ns.Run.FAILED then
            ns.Slash.Print(reopened == 1 and L["Reopened 1 failed or unverified step."] or L["Reopened %d failed or unverified steps."]:format(reopened))
        elseif reopened == 1 then ns.Slash.Print(L["Reopened 1 step in %s."]:format(title))
        else ns.Slash.Print(L["Reopened %d steps in %s."]:format(reopened, title)) end
        Card.Refresh()
    end, nil, { confirm = L["Rerun"] })
    if not shown then ns.Slash.Print(L["The confirmation window is not available. The run stays as it is."]) end
end

-- A shared checkbox owns its input. The surrounding label still wraps to the available card width.
local function checkbox(row, change)
    local lib = ns.LTTProvider(17, "NewControl")
    return lib.NewControl(content, { kind="check", width=28,
        get=function() return row.on end,
        set=function(value) if not row.locked then change(value) end end,
        disabled=function() if row.locked then return L["This step is read-only."] end end })
end

local function makePick(i)
    local p = {}
    local function change(on)
        App.SetPick(p.check.addon, p.check.cat, on)
        Card.Refresh()
    end
    p.control = checkbox(p, change)
    p.check = assert(p.control).frame
    p.label = fs("GameFontHighlight", BODY, 300)
    card.picks[i] = p
    return p
end

-- Both Do and Expect ticks belong to the attempt. Neither one records a result.
local function makeTick(i, rows, tick)
    local row = {}
    local function change(value)
        if row.locked then return end
        tick(i, value)
        Card.Refresh()
    end
    row.control = checkbox(row, change)
    row.box = assert(row.control).frame
    row.label = fs("GameFontHighlight", BODY, 280)
    row.hit = CreateFrame("Button", nil, content)
    row.hit:SetPoint("TOPLEFT", row.label, "TOPLEFT"); row.hit:SetPoint("BOTTOMRIGHT", row.label, "BOTTOMRIGHT")
    row.hit:SetScript("OnClick", function() change(not row.on) end)
    function row.set(on, locked)
        row.on, row.locked = on, locked
        row.control.Refresh()
    end
    rows[i] = row
    return row
end

function Card.MakeAction(i) return makeTick(i, card.acts, App.Tick) end
function Card.MakeExpect(i) return makeTick(i, card.exActs, App.TickExpect) end

-- Is the Setup fold of this step open? The first time a step shows in a run it opens by itself; then the player decides.
-- What was seen is kept for the current run only, so it survives a reload without growing.
function Card.SetupOpen(key)
    local ui = App.db.ui
    local runId = key:match("^(.-)/") or ""
    if type(ui.setupSeen) ~= "table" or ui.setupSeen.run ~= runId then ui.setupSeen = { run = runId, ids = {} } end
    if card.setupOpen[key] == nil then
        card.setupOpen[key] = not ui.setupSeen.ids[key]
        ui.setupSeen.ids[key] = true
    end
    return card.setupOpen[key]
end
function Card.ToggleSetup(key) if key then card.setupOpen[key] = not Card.SetupOpen(key) end end

-- After every recorded result the card keeps the step on screen with the result and fades to the next step
-- (Card.HOLD seconds). A press on the card or a result key ends it. Without timers there is no hold.
-- A plan's resultPause shortens the pause after a result that CheckThat recorded. The player's own press keeps the full one.
Card.HOLD, Card.FADE_STEPS = ns.Plan.PAUSE, 6
Card.TICK, Card.QUICK = 0.5, 0.1 -- seconds between two looks at an auto step, and in a plan with a pause below TICK
local function planPause()
    local _, ctx = App.Current()
    return ctx and ns.Plan.ResultPause(ctx.plan)
end
local function quick() local pause = planPause(); return pause ~= nil and pause < Card.TICK end
function Card.EndHold()
    if not card then return end
    hold = nil
    card:SetAlpha(1)
end
function Card.Hold(stepId, verdict, by)
    local seconds = math.min(Card.HOLD, by == "auto" and planPause() or Card.HOLD)
    if seconds <= 0 then return false end
    local h = { id = stepId, verdict = verdict, by = by }
    hold = h
    if not A.After(seconds, function() if hold == h then Card.EndHold(); Card.Refresh() end end) then hold = nil; return false end
    for i = 1, Card.FADE_STEPS - 1 do
        A.After(seconds * i / Card.FADE_STEPS, function() if hold == h then card:SetAlpha(1 - 0.6 * i / Card.FADE_STEPS) end end)
    end
    App.Log(("card holds %s for %s s"):format(stepId, tostring(seconds)))
    return true
end

-- A result was recorded for step. Its sound plays on every path, also with the card hidden or collapsed (#229). The card
-- pauses on it only when the run moved on and the card is shown expanded: an unverified result keeps the step open.
-- The sound of a result (#229), on every path that records one: the card's buttons and keys, /ct pass, auto steps.
function Card.ResultSound(step, verdict, by)
    if not (step and ns.Sound) then return end
    local run, _, now = App.Current()
    local name = ns.Sound.For(verdict, by, run ~= nil and now == nil)
    if name == "chime-up" and quick() then return end -- many passes a second would be noise; a fail and the end of the run still sound
    if name then pcall(ns.Sound.Cue, name, step.id) end
end

function Card.Settled(step, verdict, by)
    if not step then return end
    Card.ResultSound(step, verdict, by)
    local _, _, now = App.Current()
    if not card or verdict == "unverified" then return end
    if now and now.id == step.id then return end
    if card:IsShown() and not cfg().collapsed then pcall(Card.Hold, step.id, verdict, by) end
end

local refreshCard, kick
function Card.Refresh()
    refreshCard()
    if ns.Review then ns.Review.Refresh() end
    kick() -- the step may have changed to an auto step while the card was closed (#345)
    if ns.Tracker then ns.Tracker.Refresh() end
    if ns.Picker then
        if not (card and card.chooseBtn:IsShown()) then ns.Picker.Hide() end -- only the start screen of a plan with many categories uses it
        ns.Picker.Refresh()
    end
end
-- The header and verdict row stay fixed. Only the instructions and editors scroll.
local function sizeCard(height, footer)
    local area = card.viewport
    if not area then card:SetHeight(height); return end
    local extent = math.max(1, height - contentTop - footer)
    local available = UIParent:GetHeight() * 100 / (cfg().scale or 100) - contentTop - footer - 24
    local viewport = math.max(48, math.min(extent, available))
    area.frame:ClearAllPoints()
    area.frame:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -contentTop)
    local offset = area.frame:GetVerticalScroll()
    local width = card:GetWidth()
    if math.floor(extent - viewport) > 0 then card:SetWidth(width + 28) end
    area.Refresh(width+28, viewport, extent, card.resetOffset and 0 or tonumber(offset) or 0)
    card:SetHeight(contentTop + viewport + footer)
end

local function message(y, kind, prefix, line, fallback, color)
    if card.status then
        local h = card.status.Render(INNER, kind, prefix, line)
        if h then
            place(card.status.frame, 12, y)
            card.status.frame:Show()
            return y + h + 6
        end
    end
    place(fallback, 12, y); setText(fallback, line, color)
    return y + fallback:GetStringHeight() + 8
end

function refreshCard()
    Card.FollowMacro() -- first: also while the card is collapsed, hidden or not built
    if not card then return end
    if not card:IsShown() and card.secure and not A.InCombat() then card.secure:Hide() end
    local run, ctx, step = App.Current()
    -- While an automatic result is held on screen, the card shows that step, read-only, and not the next one.
    local held = hold and run and ctx and ns.Run.stepOf(ctx, hold.id)
    if hold and (not held or run.endedAt) then Card.EndHold(); held = nil end -- an ended run shows its results at once
    if held then step = held end
    hideAll()
    if not step or held or cfg().collapsed or run.endedAt or App.db.ui.pendingStart then
        card.note:Hide()
        card.noteOpen = false
    end
    local blocked = card.noteOpen and L["Save or cancel the note first."] or nil
    for _, button in ipairs({ card.headBtn, card.prevBtn, card.nextBtn, card.collapse }) do
        ns.DisableCommand(button, blocked)
    end
    local collapsed = cfg().collapsed
    local pendingAddon = App.db.ui.pendingStart
    local starting = not run or (pendingAddon and App.db.plans[pendingAddon]) -- the start screen is always full width
    local mini = collapsed and run and not starting
    if card.viewport then
        local scope = starting and App.PendingPlan() or run and run.runId
        local key = not starting and step and step.id or false
        card.resetOffset = scope ~= card.scope or key ~= card.stepKey or card.mini ~= mini
        card.scope, card.stepKey, card.mini = scope, key, mini
        contentTop = 32
    end
    card:SetWidth(mini and 280 or 380)
    local inner = mini and 256 or INNER
    card.title:SetWidth(inner)
    fit(card.title, mini and 1 or 2)
    card.collapse:SetSymbol(collapsed and "+" or "-", collapsed and "plus" or "minus", collapsed and L["Expand"] or L["Collapse"])
    card.head:SetText(L["CheckThat"])
    if run and not run.endedAt and not starting then
        card.headBtn:ClearAllPoints()
        card.headBtn:SetPoint("TOPLEFT", card.head, "TOPLEFT", card.head:GetStringWidth() + 4, 6)
        card.headBtn:Show()
    end
    if starting then
        -- A plan is waiting to start (just imported or picked): it takes focus, even after a finished run.
        local addon = App.PendingPlan()
        local rec = App.db.plans[addon]
        place(card.title, 12, 36)
        local y, msg
        local none -- the plan has no step for this game client
        if rec then
            local steps = #ns.Plan.Steps(rec.plan, App.Client()) -- only the steps this client runs
            none = steps == 0
            setText(card.title, rec.plan.title)
            card.titleHit.full = rec.plan.title; card.titleHit:Show() -- the full title on hover, as in the collapsed card
            msg = none and L["This plan is not for this game client. None of its steps run here."]
                or steps == 1 and L["1 step. Ready to test. Select Start run."] or L["%d steps. Ready to test. Select Start run."]:format(steps)
            card.start:Show()
        else
            setText(card.title, L["No plan yet"])
            msg = L["Select Import a plan to try the built-in self-test or paste a plan string."]
        end
        y = 36 + card.title:GetStringHeight() + 8
        y = message(y, none and "warning" or "info", none and L["Cannot start"] or L["Plan"], msg, card.context, none and AMBER or BODY) + 4
        local reads = rec and not none and App.ReadsNote(rec.plan)
        local cmds = rec and not none and App.CommandsNote(rec.plan)
        if reads or cmds then
            place(card.reads, 12, y - 4); setText(card.reads, reads and cmds and (reads .. "\n" .. cmds) or reads or cmds, GREY) -- what it reads apart from what it runs
            y = y + card.reads:GetStringHeight() + 8
        end
        ns.DisableCommand(card.start, none and msg or nil)
        local list = rec and not none and App.Picks(addon) or {} -- no categories to pick from
        if #list > 1 and #list <= Card.MAX_SEGMENTS then
            -- Choose what to run: one checkbox per category, all checked until the tester clears one.
            local any = false
            for i, ch in ipairs(list) do
                local p = card.picks[i] or makePick(i)
                p.check.addon, p.check.cat = addon, ch.id
                p.on = ch.picked
                p.control.Refresh()
                place(p.check, 10, y - 4); place(p.label, 38, y + 1)
                p.check:Show()
                setText(p.label, ch.steps == 1 and L["%s: 1 step"]:format(ch.title) or L["%s: %d steps"]:format(ch.title, ch.steps), BODY)
                if ch.picked and ch.steps > 0 then any = true end
                y = y + math.max(p.control and 28 or 24, p.label:GetStringHeight()+6)
            end
            if not any then
                place(card.pickNote, 12, y + 2); setText(card.pickNote, L["Select at least one category."], AMBER)
                y = y + card.pickNote:GetStringHeight() + 8
                ns.DisableCommand(card.start, L["Select at least one category."])
            end
        elseif #list > Card.MAX_SEGMENTS then
            -- Too many for the card: a count and a button that opens the picker window.
            local any, n, runnable = false, 0, 0
            for _, ch in ipairs(list) do
                if ch.steps > 0 then runnable = runnable + 1 end
                if ch.picked and ch.steps > 0 then any = true; n = n + 1 end
            end
            place(card.pickNote, 12, y)
            setText(card.pickNote, any and L["%d of %d categories picked."]:format(n, runnable) or L["Select at least one category."], any and GREY or AMBER)
            y = y + card.pickNote:GetStringHeight() + 6
            place(card.chooseBtn, 12, y); card.chooseBtn:Show()
            y = y + 30
            ns.DisableCommand(card.start, not any and L["Select at least one category."] or nil)
            if ns.Picker then ns.Picker.Follow(addon) end
        end
        card.start:ClearAllPoints(); card.start:SetPoint("BOTTOMLEFT", 12, 12)
        card.importAgain:ClearAllPoints() -- the first visible button sits at the left edge
        if rec then card.importAgain:SetPoint("LEFT", card.start, "RIGHT", 6, 0) else card.importAgain:SetPoint("BOTTOMLEFT", 12, 12) end
        card.importAgain:Show()
        if run and step then card.resume:Show() end -- an unfinished run can still be resumed
        sizeCard(y + 36, 36); return
    end
    ns.DisableCommand(card.undo, blocked or #(run.history or {}) == 0 and L["There is no result to undo."] or nil)
    local c = ns.Run.Counts(run)
    c.resolved = c.pass + c.partial + c.fail + c.skip
    c.total = c.resolved + c.open
    local rows, overall = App.Categories()
    card.drawn = true
    contentTop = progress(rows, overall or ns.Run.Rule(c), c, inner, mini)
    if collapsed then
        local r0 = step and run.steps[step.id]
        if r0 and (r0.verdict == "pending" or r0.verdict == "unverified") then App.Begin() end -- arm evidence and the auto timer while collapsed
        local shownTitle = step and step.title or (run.endedAt and L["Run ended"] or L["Run complete"])
        place(card.title, 12, contentTop); setText(card.title, shownTitle)
        card.titleHit.full = shownTitle; card.titleHit:Show()
        sizeCard(contentTop + 8 + math.min(card.title:GetStringHeight(), 36), 0); return
    end
    if not step then
        -- Results and handoff. An ended run shows the same screen, with nothing to undo or step through.
        local ended = run.endedAt
        place(card.title, 12, contentTop + 4); setText(card.title, ended and L["Run ended"] or L["Run complete"])
        local y = contentTop + 4 + card.title:GetStringHeight() + 6
        place(card.tally, 12, y); setText(card.tally, L["%d passed   %d partial   %d failed   %d skipped"]:format(c.pass, c.partial, c.fail, c.skip), BODY)
        y = y + card.tally:GetStringHeight() + 8
        place(card.context, 12, y)
        local ask = App.db.ui.shareReload == run.runId and not ended -- the last step asked for a reload so the log reaches the saved file
        setText(card.context, L["Type /reload or log out to save this run. Select Export results to copy a results string to share."] .. "\n" .. (ended and "" or ctx.plan.handoff or "")
            .. (ask and ("\n" .. L["Type /reload now so the game saves the log."]) or ""), GREY)
        y = y + card.context:GetStringHeight() + 12
        if not ended then card.prevBtn:Show() end
        card.exportBtn:ClearAllPoints(); card.exportBtn:SetPoint("BOTTOMLEFT", 12, 12); card.exportBtn:Show()
        -- Start screen goes back to the loaded plan. With no plan loaded it would show the same screen, so Import a plan takes its place.
        local loaded = App.db.plans[run.addon] or (App.db.ui.lastImport and App.db.plans[App.db.ui.lastImport])
        local second = loaded and card.mainBtn or card.importAgain
        second:ClearAllPoints(); second:SetPoint("LEFT", card.exportBtn, "RIGHT", 6, 0); second:Show()
        if ns.Review and ns.Review.Available() then
            place(card.resultsBtn, 12, y)
            card.resultsBtn:Show()
            y = y + 32
        end
        if not ended then card.undo:Show() end
        sizeCard(y + 36, 36); return
    end
    local rec0 = run.steps[step.id]
    local resolved = rec0.verdict ~= "pending" and rec0.verdict ~= "unverified"
    if not resolved then
        local _, _, unmet = App.Begin() -- arm evidence before the tester acts
        if unmet then return refreshCard() end -- not for this character: the run moved on
    end
    local lastA = rec0.attempts[#rec0.attempts]
    local open = lastA and not lastA.verdict and lastA or nil
    local viewing = resolved and not open -- a finished step is read-only until Redo
    local holding = hold ~= nil -- an automatic result stays on screen while the card fades to the next step
    local reloaded = open and open.reloaded
    local required = {}
    for _, a in ipairs(step.assertions or {}) do
        if not a.diagnostic then required[#required + 1] = a end
    end
    card.prevBtn:Show(); card.nextBtn:Show()
    local y = contentTop + 4
    place(card.title, 12, y); setText(card.title, step.title)
    y = y + card.title:GetStringHeight() + 6
    if holding then
        -- The result, simply: one word in its color, who recorded it, and the note.
        local word = ({ pass = L["Passed"], partial = L["Partial"], fail = L["Failed"], skip = L["Skipped"] })[hold.verdict] or hold.verdict
        local color = STATE_TEXT[Card.STEP_STATE[hold.verdict]] or GREY
        place(card.result, 12, y + 4); setText(card.result, word, color)
        y = y + 4 + card.result:GetStringHeight() + 6
        local who = hold.by == "auto" and L["Recorded by CheckThat"] or L["Recorded by you"]
        place(card.recorded, 12, y)
        setText(card.recorded, who .. ((lastA and lastA.note) and ("  -  " .. lastA.note) or ""), GREY)
        y = y + card.recorded:GetStringHeight() + 12
        local cleanup = App.Cleanup()
        if cleanup then
            place(card.cleanup, 12, y); setText(card.cleanup, L["Then: %s"]:format(cleanup:sub(1, 300)), AMBER)
            y = y + card.cleanup:GetStringHeight() + 12
        end
        sizeCard(y + 40, 40); return
    end
    local autoLive = step.auto and not (open and open.noauto) -- after an automatic unverified result the retry waits for the player
    local cleanup, from = App.Cleanup()
    if cleanup and from.id ~= step.id and not viewing then
        place(card.cleanup, 12, y); setText(card.cleanup, L["First, after the last step: %s"]:format(cleanup:sub(1, 300)), AMBER)
        y = y + card.cleanup:GetStringHeight() + 8
    end
    -- Setup folds to one line. It holds the step's setup, the plan's preamble at the start and the section intro, and
    -- opens by itself the first time the step shows in this run.
    local extra = {}
    if step.setup then extra[#extra + 1] = step.setup end
    if ctx.plan.preamble and App.AtStart(run) then extra[#extra + 1] = L["Before you start: %s"]:format(ctx.plan.preamble:sub(1, 300)) end
    local intro = App.SectionIntro(run, ctx, step.id)
    if intro then extra[#extra + 1] = L["This section: %s"]:format(intro:sub(1, 240)) end
    if #extra > 0 and not viewing then
        local key = run.runId .. "/" .. step.id
        local opened = Card.SetupOpen(key)
        card.fold.key = key
        local first = extra[1]:match("^(.-[%.!?])%s") or extra[1]
        card.fold.ctCommand.SetText(opened and L["− Setup"] or L["+ Setup: %s"]:format(first))
        place(card.fold, 12, y); card.fold:Show()
        y = y + 26
        if opened then
            place(card.context, 24, y); setText(card.context, table.concat(extra, "\n"), BODY)
            y = y + card.context:GetStringHeight() + 8
        end
    end
    local blocked = ns.Run.Blocked(ctx, step)
    if #blocked > 0 and not viewing then
        place(card.blocked, 12, y); setText(card.blocked, L["Blocked: %s"]:format(table.concat(blocked, "; ")), GREY)
        y = y + card.blocked:GetStringHeight() + 8
    end
    -- Do: one sentence, or one checkbox for each listed action. The player ticks them; a tick is never a result.
    local copies = App.Copyables(step, ctx.plan)
    local acts = type(step.action.text) == "table" and step.action.text or nil
    local doRow, exRow = card.rows[2], card.rows[3]
    if acts or viewing or not copies[1] or step.action.text ~= copies[1] then
        place(doRow.label, 12, y + 2); setText(doRow.label, L["Do"], GREY)
    end
    if acts then
        local ticks = (open or lastA or {}).ticks or {}
        for i, t in ipairs(acts) do
            local row = card.acts[i] or Card.MakeAction(i)
            local on = ticks[i] and true or false
            row.set(on, not open or holding)
            place(row.box, 56, y - 4); row.box:Show()
            place(row.label, 82, y); setText(row.label, t, on and { 1, 1, 1 } or BODY)
            row.hit:Show()
            y = y + math.max(row.label:GetStringHeight(), row.control and 22 or 16) + 6
        end
    elseif viewing or not copies[1] or step.action.text ~= copies[1] then
        place(doRow.body, 62, y)
        setText(doRow.body, step.action.text or (step.action.kind == "wait-event" and (autoLive and L["Wait. CheckThat records the result when the checks below are met."] or L["Repeat the action, then press Pass."])) or L["Use the command below."], BODY)
        y = y + doRow.body:GetStringHeight() + 6
    end
    local firstCopy
    if not viewing then
        for k, e in ipairs(card.copies) do
            if copies[k] then
                place(e, 12, y); e:Show()
                firstCopy = firstCopy or e
                y = y + e.Layout(copies[k]) + 6
            end
        end
    end
    -- Hints belong to the action: a reload, a screenshot, the macro that does not fit.
    local hint = {}
    if reloaded then hint[#hint + 1] = L["|cff99ff99Reloaded.|r Check the result now, then record it."] end
    if not viewing then
        if step.screenshot then hint[#hint + 1] = L["Press Print Screen while the result is on screen."] end
        if step.reload == "after_action" and not reloaded then hint[#hint + 1] = L["Type /reload when done. This step resumes after."] end
        if App.db.ui.shareReload == run.runId then hint[#hint + 1] = L["Type /reload now so the game saves the log."] end
        local _, _, noMacro = Card.MacroBody()
        if ns.addon.db.profile.macroFollow and noMacro then
            hint[#hint + 1] = L["This step has no macro: its commands do not fit in one."]
        end
    end
    if #hint > 0 then place(card.hint, 62, y); setText(card.hint, table.concat(hint, " "), GREY); y = y + card.hint:GetStringHeight() + 6 end
    y = y + 4
    -- Expect: one sentence, or one checkbox for each listed result (#441). Ticks never record a result.
    place(exRow.label, 12, y + 2); setText(exRow.label, L["Expect"], GREY)
    local ex = step.expect
    if type(ex) == "table" then
        local eticks = (open or lastA or {}).expectTicks or {}
        for i, t in ipairs(ex) do
            local row = card.exActs[i] or Card.MakeExpect(i)
            local on = eticks[i] and true or false
            row.set(on, not open or holding)
            place(row.box, 56, y - 4); row.box:Show()
            place(row.label, 82, y); setText(row.label, t, on and { 1, 1, 1 } or BODY)
            row.hit:Show()
            y = y + math.max(row.label:GetStringHeight(), row.control and 22 or 16) + 6
        end
        y = y + 4
    else
        place(exRow.body, 62, y)
        setText(exRow.body, ex, BODY)
        y = y + exRow.body:GetStringHeight() + 10
    end
    -- Live checks, under a small Automatic checks heading. A step with none is the player's step.
    card.checkStep = nil
    if #required > 0 and open then
        card.checkStep = step.id
        place(card.checksHead, 12, y)
        setText(card.checksHead, autoLive and L["Automatic checks (CheckThat records the result)"] or L["Automatic checks"], GREEN)
        y = y + card.checksHead:GetStringHeight() + 4
        place(card.checks, 12, y); card.checks:Show()
        local items, left = ns.Run.Preview(run, ctx, step.id), App.TimeLeft()
        local blind = blindNow(ctx, items) and true or false
        card.blindShown = blind
        card.checks:SetText(Card.ChecksText(items, true, left or 0, blind)) -- measure the longest state so a green list never grows into the buttons
        y = y + card.checks:GetStringHeight() + 14
        card.checks:SetText(Card.ChecksText(items, false, left, blind))
    end
    if viewing then
        -- A finished step: show what was recorded, offer Redo. Nothing here changes the result.
        local word = ({ pass = L["Pass"], partial = L["Partial"], fail = L["Fail"], skip = L["Skip"] })[rec0.verdict] or rec0.verdict
        local last = lastA
        local line
        if rec0.verdict == "inapplicable" then line = L["Does not apply: %s"]:format(rec0.unmet or L["this step is for the other client."])
        elseif last and last.at == "start" then line = L["Recorded: %s (checked by CheckThat when the run started)"]:format(word)
        elseif last and last.by == "auto" then line = L["Recorded: %s (by CheckThat)"]:format(word)
        else line = L["Recorded: %s"]:format(word) end
        local kind = ({pass="success", fail="error", partial="warning"})[rec0.verdict] or "info"
        y = message(y, kind, L["Result"], line .. ((last and last.note) and ("  -  " .. ns.Slash.Esc(last.note)) or ""), card.recorded, holding and GREEN or BODY) + 4
        if not holding and rec0.verdict ~= "inapplicable" then card.redo:Show() end -- a rerun checks a step that does not apply again
        sizeCard(y + 40, 40); return
    end
    -- Evidence status: amber only when something is missing.
    if rec0.verdict == "unverified" then
        local why
        local prev = rec0.attempts[#rec0.attempts - 1]
        for _, o in ipairs(prev and prev.outcomes or {}) do if o.result ~= "pass" and not o.diagnostic then why = o.why; break end end
        y = message(y, "warning", L["Evidence"], L["Unverified: %s. Repeat the action and press Pass again. Fail or Skip moves on."]:format(why and Card.Why(why, ctx.plan.addon) or L["no detail"]), card.evidence, AMBER)
    end
    y = y + 6
    -- The note: one "Add note" line until the player opens it, or the attempt already has text in it.
    local noteKey = noteKeyOf(run, step, rec0)
    if card.noteKey ~= noteKey then
        card.notes.Release()
        card.noteKey, card.noteValue, card.noteOpen = noteKey, nil, false
    end
    if card.noteOpen then
        place(card.note, 12, y)
        card.note:Show()
        y = y + card.notes.Refresh(INNER - card.noteActions:GetWidth() - 4) + 6
        card.noteActions:Show()
    else
        card.note:Hide()
        card.addNote.ctCommand.SetText(card.noteValue and (L["Note"] .. " · " .. ns.Slash.Esc(card.noteValue)) or L["+ Add note"])
        place(card.addNote, 12, y); card.addNote:Show()
        y = y + 26
    end
    for _, k in ipairs({ "pass", "partial", "fail", "skip", "undo" }) do card[k]:Show() end
    -- The secure button sits beside the first command. A reload is the player's /reload, or the Run button of a step that lists it.
    card.secureAnchor = firstCopy or false
    sizeCard(y + 40, 40)
    setMacro(step, ctx.plan)
    Card.PlaceSecure()
    A.After(0.2, Card.PlaceSecure) -- layout settles a moment after the first show
end

-- < and >: move the viewed step. Logged, and a drawing error is recorded instead of looking like a dead button.
function Card.Go(delta)
    if Card.NoteOpen() then return false end
    if card and hold then Card.EndHold() end
    local before = App.Current() and select(3, App.Current())
    local moved = App.Goto(delta)
    local _, _, step = App.Current()
    App.Log(("go %s: %s -> %s (position %s)"):format(delta < 0 and "back" or "next", before and before.id or "-", step and step.id or "results", tostring(moved)))
    local ok, err = pcall(Card.Refresh)
    if not ok and ns.Log then ns.Log.Failure("card", "after go: " .. tostring(err)) end
end

-- The live check list: icon and label per required check.
local ICON = {
    met = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t",
    waiting = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t",
    bad = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t",
    later = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t",
}
local TINT = { met = "|cff66ff66", waiting = "|cffdddddd", bad = "|cffff6666", later = "|cffaaaaaa" }

-- reserve = true adds the final "all detected" line, so the card can be sized for the longest state.
-- left = seconds until an auto step settles itself, shown as the last line.
function Card.ChecksText(items, reserve, left, blind)
    local lines, allMet = {}, #items > 0
    for _, it in ipairs(items) do
        local a = it.assertion
        local label = it.label
        if not label then
            if a.kind == "log-sequence" then label = L["Matching lines in the debug log, in order"]
            elseif a.kind == "state" then label = L["The game state matches"]
            elseif a.kind == "fact" then label = L["A fact from the addon matches"]
            else label = L["A matching line in the debug log"] end
        end
        if it.state ~= "met" then allMet = false end
        local tail = it.state == "later" and ("  " .. L["(checked when the step gets its result)"]) or ""
        lines[#lines + 1] = ICON[it.state] .. " " .. TINT[it.state] .. label .. tail .. "|r"
    end
    local below = {} -- the lines under the checks, set apart from them by one blank line
    if allMet or reserve then below[#below + 1] = L["|cff66ff66All checks detected. Press Pass.|r"] end
    if blind then below[#below + 1] = L["|cffffaa00CheckThat cannot detect new Lua errors.|r"] end
    if left then below[#below + 1] = L["CheckThat records the result in %d s."]:format(left) end
    if #below > 0 and #lines > 0 then lines[#lines + 1] = "" end
    for _, b in ipairs(below) do lines[#lines + 1] = b end
    return table.concat(lines, "\n")
end

-- Does a check of these read the Lua error list? Only then the card warns that CheckThat cannot see errors.
local function readsErrors(ctx, items)
    for _, it in ipairs(items) do
        local src = it.assertion and it.assertion.source
        local def = src and ctx.plan.logs and ctx.plan.logs[src]
        if def and def.global == "CheckThatDB" and def.path == "global.errors" then return true end
    end
    return false
end
blindNow = function(ctx, items) return ns.Errors ~= nil and readsErrors(ctx, items) and ns.Errors.Blind() end

-- Re-reads the live checks of the current step; the loop in Show calls it twice a second.
function Card.UpdateChecks()
    if ns.Errors and card and card:IsShown() then ns.Errors.Watch() end -- another addon may have taken the handler
    if not (card and card:IsShown() and card.checkStep) then return end
    local run, ctx, step = App.Current()
    if run and step and step.id == card.checkStep then
        if ns.Errors then ns.Errors.Sample() end
        local items = ns.Run.Preview(run, ctx, step.id)
        local blind = blindNow(ctx, items) and true or false
        if blind ~= card.blindShown then Card.Refresh(); return end -- the warning changes the height: lay the card out again
        card.checks:SetText(Card.ChecksText(items, false, App.TimeLeft(), blind))
    end
end

-- Auto steps: the runner records the result itself once the checks say so. It reads only, with the card shown or
-- hidden, but not while the game UI is hidden. An error here is logged and never stops the loop.
function Card.AutoSettle()
    if not card then return nil end
    -- A shown card is visible only while the game UI is shown. A hidden card settles unless the game UI is hidden too.
    if card:IsShown() then if not card:IsVisible() then return nil end
    elseif not UIParent:IsShown() then return nil end
    local pending = App.db.ui.pendingStart
    -- The start screen and result hold pause only the foreground step.
    local backgroundOnly = hold ~= nil or (pending and App.db.plans[pending] ~= nil)
    local function note()
        local run, _, cur = App.Current()
        local rec = run and cur and run.steps[cur.id]
        if not rec or card.noteKey ~= noteKeyOf(run, cur, rec) then return nil end
        if card.noteOpen and card.note:IsVisible() and not card.commitNote() then return false end
        return card.noteValue
    end
    local ok, a, step, background = pcall(App.AutoSettle, note, backgroundOnly)
    if not ok then
        if ns.Log then ns.Log.Failure("card", "auto settle: " .. tostring(a)) end
        return nil
    end
    if a then
        card.noteValue = nil
        card.notes.Release()
        Card.Settled(step, a.verdict, "auto")
        local ok2, err = pcall(function() Card.AfterVerdict(step); Card.Refresh() end)
        if not ok2 and ns.Log then ns.Log.Failure("card", "after auto: " .. tostring(err)) end
    elseif background then
        if card:IsShown() and not (pending and App.db.plans[pending]) then
            local refreshed, err = pcall(function()
                refreshCard()
            end)
            if not refreshed and ns.Log then ns.Log.Failure("card", "background card: " .. tostring(err)) end
        end
        if ns.Tracker then
            local refreshed, err = pcall(ns.Tracker.Refresh)
            if not refreshed and ns.Log then ns.Log.Failure("card", "background tracker: " .. tostring(err)) end
        end
    end
    return a
end

local function openAuto()
    local _, _, step = App.Current()
    return (step and step.auto) or App.PendingBackground() ~= nil
end

-- Runs while the card is shown or an automatic check is active. Stops itself otherwise; Card.Show and Card.Refresh restart it.
local function tick()
    if not (card and (card:IsShown() or openAuto())) then if card then card.ticking = false end return end
    Card.AutoSettle()
    local ok, err = pcall(Card.UpdateChecks)
    if not ok and ns.Log then ns.Log.Failure("card", "update checks: " .. tostring(err)) end
    if not A.After(openAuto() and quick() and Card.QUICK or Card.TICK, tick) then card.ticking = false end
end

function kick()
    if card and not card.ticking and (card:IsShown() or openAuto()) then
        card.ticking = true
        if not A.After(quick() and Card.QUICK or Card.TICK, tick) then card.ticking = false end
    end
end

function Card.Show()
    if not card then
        local ok, why = pcall(build)
        if not ok then
            if card then card:Hide() end
            _G.CheckThatCard, card = nil, nil
            App.Log("card unavailable: " .. tostring(why))
            ns.Slash.Print(L["Shared checklist unavailable. Reload and try again."])
            return false
        end
    end
    card:Show(); Card.Refresh()
    kick()
end
function Card.Hide()
    if Card.NoteOpen() and not card.saveNote() then return false end
    if card then card:Hide() end
    return true
end
function Card.Toggle() if card and card:IsShown() then return Card.Hide() else Card.Show() end end

-- Make the CT macro hold the current step's commands (or /ct status). Never in combat. Never overwrites a macro
-- the player made or changed. follow: a changed macro is left alone and no second one is made; returns nil.
-- Returns the macro name, and true when the game was told to change it.
-- reclaim: a macro the player changed is taken back when its first line is still our marker, or when it holds only
-- /ct status, the body CheckThat writes when no step is open.
-- On failure returns nil and the reason, for the debug log.
local EMPTY_BODY = "/ct status"
-- The game may hand a body back with a trailing new line or space, so bodies compare without them.
local function same(a, b) return a ~= nil and b ~= nil and (a:gsub("%s+$", "")) == (b:gsub("%s+$", "")) end
local function writeMacro(body, follow, silent, reclaim)
    local ui = App.db.ui
    local name, idx = ui.macroName, nil
    if name then
        idx = A.MacroIndex(name)
        local now = idx > 0 and A.MacroBody(idx)
        if now and not same(now, ui.macroBody) then -- the player changed it
            local ours = reclaim and (now:find("^/ct macrorun ") or same(now, EMPTY_BODY))
            if not ours then
                if follow then return nil, "changed by the player" end
                idx = 0
            end
        end
        if idx == 0 then idx, name = nil, nil end
    end
    if idx then
        if follow and same(A.MacroBody(idx), body) then ui.macroBody = body; return name, false end
        A.EditMacro(idx, name, body)
        if not same(A.MacroBody(idx), body) then -- the game did not take it: keep the saved body
            if not silent then ns.Slash.Print(L["The CT macro could not be changed. Delete it in the Macros window, and CheckThat makes a new one."]) end
            return nil, "edit not taken"
        end
    else
        for n = 1, 9 do
            local cand = n == 1 and "CT" or ("CT" .. n)
            if A.MacroIndex(cand) == 0 then name = cand; break end
        end
        if not name then if not silent then ns.Slash.Print(L["No free macro name between CT and CT9."]) end; return nil, "no free name" end
        if not A.CreateMacro(name, body) then if not silent then ns.Slash.Print(L["The macro could not be created. The macro slots may be full."]) end; return nil, "create failed" end
    end
    ui.macroName, ui.macroBody = name, body
    return name, true
end

-- The CT macro starts with /ct macrorun <step id>, so a press says which step the macro was written for. A macro
-- never records a result: a body with a result command (/ct pass, /checkthat fail ...) gets /ct status instead.
local function hasResult(body)
    for line in (body .. "\n"):gmatch("(.-)\n") do
        local cmd, sub = line:lower():match("^(/%S+)%s+(%S+)")
        if (cmd == "/ct" or cmd == "/checkthat") and (sub == "pass" or sub == "partial" or sub == "fail" or sub == "skip") then return true end
    end
end
local MACRO_CHARS = 255 -- the game's limit for a macro body
-- Returns the body, the step, and true when the step has commands that no macro can hold. The Run button never
-- gets the marker: it runs App.MacroText.
function Card.MacroBody()
    local _, ctx, step = App.Current()
    if not step then return EMPTY_BODY end
    local marker = "/ct macrorun " .. step.id
    local cmds = App.MacroText(step, ctx.plan)
    local fits = cmds and #marker + 1 + #cmds <= MACRO_CHARS
    if fits and not hasResult(cmds) then return marker .. "\n" .. cmds, step, false end
    return marker .. "\n/ct status", step, not fits and #App.Copyables(step, ctx.plan) > 0
end

-- Create or update the macro for the current step. Never in combat; never overwrites a macro the player made.
function Card.MakeMacro()
    if A.InCombat() then ns.Slash.Print(L["Not available in combat."]); return end
    local name = writeMacro((Card.MacroBody()))
    if name then ns.Slash.Print(L["Macro %s is ready. Type /macro, drag it to an action bar, and click it."]:format(name)) end
end

-- With the setting on, keep the CT macro on the current step. Runs on every card refresh, and when the setting
-- turns on. Nothing is written when the body is unchanged, so a refresh after combat is the whole queue.
local failedOnce, lastFail
function Card.FollowMacro(fresh)
    if not (App.db and ns.addon.db.profile.macroFollow) or A.InCombat() then return end
    if fresh then failedOnce, lastFail = nil, nil end
    local body, step = Card.MacroBody()
    local ui = App.db.ui
    local before = ui.macroName
    local run = App.Current()
    -- A player's edit lasts one run: a new run, or the setting turning on, takes the macro back.
    local reclaim = fresh or (run and ui.macroRun ~= run.runId)
    local name, changed = writeMacro(body, true, failedOnce, reclaim)
    if name and run then ui.macroRun = run.runId end
    if name and name ~= before then ns.Slash.Print(L["Macro %s is ready. Type /macro, drag it to an action bar, and click it."]:format(name)) end
    if name == nil then
        failedOnce = true
        local why = changed or "unknown"
        if why ~= lastFail then App.Log("macro not set " .. (step and step.id or "none") .. ": " .. why) end -- once for each new reason
        lastFail = why
    else lastFail = nil end
    if name and changed then App.Log("macro set " .. (step and step.id or "none")) end
end

ns.Start(function()
    local function apply()
        Card.ApplyPosition(); Card.ApplyAppearance()
        if ns.Tracker then ns.Tracker.ApplyPosition() end -- the Categories window keeps its own place in each profile
    end
    ns.Settings.onChange = apply
    local db = ns.addon.db
    -- Another profile's values: also the CT macro, which follows the step only when that profile says so.
    local function profileApply() apply(); Card.FollowMacro(true); Card.Refresh() end
    for _, event in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do
        db.RegisterCallback(Card, event, profileApply)
    end
end)
