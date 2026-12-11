-- Offline level 9 (feat/l9-widgetstate): the widget state model. A setter keeps its arguments on the frame and the getter of the same slot
-- answers them (SetAlpha/GetAlpha, EnableMouse/IsMouseEnabled, Lock/Unlock/IsLocked), so a getter reads what an addon set and an
-- addon that sets a value and reads it back sees it. The pairs come from Blizzard's generated API documentation:
-- tools/widget_returns.lua writes them as the "state" key of tools/clients/widget-returns.json (role, slot, documented defaults);
-- the frame's slots live in its widget state (ws(f).s9). Methods that act on the frame tree or on text, and the ones a pair by name
-- cannot describe, are modeled by hand in X below, each with its basis. Every answer is level 9 only: levels 1 to 8 keep their typed
-- defaults. A level 9 answer to a frame that was never set is, in order: the measured or chosen default of a new frame (DEFAULT9), (gap W23)
-- the documented default of the argument, then the typed default of the documented return type (tests/harness.lua defaultReturn).
local ctx = ...
local H, W, ws, runScript = ctx.H, ctx.W, ctx.ws, ctx.runScript
ctx.visible = ctx.visible or function(f) return rawget(f, "shown") ~= false end
local unpack = unpack or table.unpack
local M = {}
-- A work count for tests, shared by every fake client of the process (a runner loads its own harness for each run): not a model of the game.
local work = package.loaded["checkthat.testWork"] or {}
package.loaded["checkthat.testWork"] = work
work.rectsComputed = work.rectsComputed or 0

local function pack(...) return { n = select("#", ...), ... } end
local function slots(self)
    local s = ws(self)
    local t = s.s9
    if not t then t = {}; s.s9 = t end
    return t
end
local function parentOf(self) return W[self] and W[self].parent end
local function kindOf(self) return tostring(type(self) == "table" and rawget(self, "kind") or ""):lower() end
local function D(...) local t = pack(...); return function() return unpack(t, 1, t.n) end end

-- Frame level and strata: a new frame is one above its parent's level and takes its parent's strata (wiki: API Frame GetFrameLevel,
-- GetFrameStrata; measured by CTProbe v17 on Era 1.15.9 and Forever 1.60.1: UIParent is level 0 in the MEDIUM strata, a frame under it is level 1 in MEDIUM).
local function levelOf(f, depth)
    local v = type(f) == "table" and slots(f).FrameLevel
    if v then return v[1] end
    if f == rawget(_G, "UIParent") or (depth or 0) > 30 then return 0 end
    local p = parentOf(f)
    return (p and levelOf(p, (depth or 0) + 1) or 0) + 1
end
local function strataOf(f, depth)
    local v = type(f) == "table" and slots(f).FrameStrata
    if v then return v[1] end
    local p = parentOf(f)
    if not p or (depth or 0) > 30 then return "MEDIUM" end
    return strataOf(p, (depth or 0) + 1)
end
-- What a new frame answers before any setter ran: measured for Frame, Button, CheckButton, Slider and StatusBar and the font string
-- (CTProbe v10, docs/contracts.md), the rest the wiki's default or a chosen one. A function takes the frame (gap W23).
local DEFAULT9 = {
    IsEnabled = D(true),
    GetFrameLevel = function(self) return levelOf(self) end,
    GetFrameStrata = function(self) return strataOf(self) end,
    GetBlendMode = D("BLEND"), GetDrawLayer = D("ARTWORK", 0), GetJustifyH = D("CENTER"), GetJustifyV = D("MIDDLE"),
    GetOrientation = D("HORIZONTAL"), GetShadowColor = D(0, 0, 0, 0), GetShadowOffset = D(0, 0), GetTextScale = D(1),
    GetVertexColor = D(1, 1, 1, 1), GetStatusBarColor = D(1, 1, 1, 1), GetTextInsets = D(0, 0, 0, 0), GetHitRectInsets = D(0, 0, 0, 0),
    GetClampRectInsets = D(0, 0, 0, 0), GetValueStep = D(0), GetSpacing = D(0), GetMaxLetters = D(0), GetMaxBytes = D(0),
    GetCursorPosition = D(0), GetVerticalScroll = D(0), GetHorizontalScroll = D(0),
    -- a button, an edit box and a slider take the mouse by default; a plain frame does not
    IsMouseEnabled = function(self)
        local k = kindOf(self)
        return k == "button" or k == "checkbutton" or k == "editbox" or k == "slider"
    end,
    IsMovable = D(false), IsResizable = D(false), IsClampedToScreen = D(false), IsKeyboardEnabled = D(false),
    IsMouseWheelEnabled = D(false), IsUserPlaced = D(false), IsMultiLine = D(false), IsDesaturated = D(false),
}

-- Measured (gap W23, CTProbe on Era 1.15.9.71313 and Forever 1.60.1.71309, one widget of each type, each getter with no setter first):
-- the defaults below differ by widget type; a type not named keeps the default above.
local function byKind(map, other)
    return function(self)
        local v = map[kindOf(self)]
        if v == nil then v = other end
        if v == nil then return end
        return unpack(v, 1, v.n or #v)
    end
end
local takesMouse = DEFAULT9.IsMouseEnabled
DEFAULT9.IsMouseEnabled = function(self) return takesMouse(self) or kindOf(self) == "colorselect" end
DEFAULT9.IsMouseClickEnabled = DEFAULT9.IsMouseEnabled
DEFAULT9.IsMouseMotionEnabled = DEFAULT9.IsMouseEnabled
DEFAULT9.IsKeyboardEnabled = byKind({ editbox = { true } }, { false })
DEFAULT9.GetOrientation = byKind({ slider = { "VERTICAL" } }, { "HORIZONTAL" })
DEFAULT9.GetJustifyH = byKind({ editbox = { "LEFT" } }, { "CENTER" })
DEFAULT9.GetValueStep = byKind({ slider = { 0.0010000000474975 } }, { 0 })
DEFAULT9.CanChangeProtectedState = D(true)
DEFAULT9.IsObjectLoaded = D(true)
DEFAULT9.GetHighestFrameLevel = function(self) return levelOf(self) end
DEFAULT9.GetDrawBling, DEFAULT9.GetDrawEdge, DEFAULT9.GetDrawSwipe = D(true), D(true), D(true)
DEFAULT9.GetEdgeScale, DEFAULT9.GetCountdownAbbrevThreshold, DEFAULT9.GetMinimumCountdownDuration = D(1.4142135381699), D(120), D(2000)
DEFAULT9.GetFadeDuration, DEFAULT9.GetFadePower, DEFAULT9.GetFading, DEFAULT9.GetInsertMode, DEFAULT9.GetTimeVisible = D(3), D(1), D(true), D("BOTTOM"), D(10)
DEFAULT9.GetBlinkSpeed, DEFAULT9.GetInputLanguage = D(0.5), D("ROMAN")
DEFAULT9.GetHighlightColor = D(0.37647059559822, 0.37647059559822, 0.37647059559822, 1)
DEFAULT9.GetColorHSV = D(0, 0, 1)
DEFAULT9.GetHyperlinksEnabled = byKind({ simplehtml = { true } }, { false })
DEFAULT9.GetHyperlinkFormat = D("|H%s|h%s|h")
DEFAULT9.GetThickness = D(4)
DEFAULT9.GetTexelSnappingBias, DEFAULT9.IsSnappingToPixelGrid = D(0.30000001192093), D(true)

-- The values a typed default gives for the documented returns of a method.
local function typedOut(frames, k)
    local spec = frames.returns and frames.returns[k] or {}
    local out = {}
    for i, r in ipairs(spec) do out[i] = H.defaultReturn(frames, k, r[1], r[2]) end
    return out, #spec
end
local function record(self, k, ...)
    if type(self) ~= "table" then return end
    local c = rawget(self, "calls")
    if not c then c = {}; rawset(self, "calls", c) end
    c[k] = { n = select("#", ...), ... }
end

local function setter(frames, k, role, slot, defaults)
    return function(self, ...)
        record(self, k, ...)
        if type(self) == "table" then
            local t = slots(self)
            if role == "en" then
                local n, a = select("#", ...), ...
                t[slot] = pack(n == 0 or (a and true or false))
            elseif role == "dis" or role == "off" then t[slot] = pack(false)
            elseif role == "on" then t[slot] = pack(true)
            elseif role == "clr" then t[slot] = nil
            else
                local v = pack(...)
                for pos, d in pairs(defaults or {}) do
                    pos = tonumber(pos)
                    if pos and v[pos] == nil then v[pos] = d; if pos > v.n then v.n = pos end end
                end
                t[slot] = v
            end
        end
        local out, n = typedOut(frames, k)
        return unpack(out, 1, n)
    end
end
local function getter(frames, k, slot, defaults)
    local spec = frames.returns and frames.returns[k] or {}
    return function(self)
        local v = type(self) == "table" and slots(self)[slot] or nil
        local dflt = DEFAULT9[k]
        local dv = dflt and pack(dflt(self)) or { n = 0 }
        local out = {}
        for i, r in ipairs(spec) do
            local val
            if v and i <= v.n then val = v[i]
            elseif dv.n >= i then val = dv[i]
            elseif defaults and defaults[tostring(i)] ~= nil then val = defaults[tostring(i)]
            else val = H.defaultReturn(frames, k, r[1], r[2]) end
            if r[1] == "bool" and val ~= nil then val = val and true or false end
            -- a font object is set by name or by object and read back as the object
            if type(val) == "string" and r[1]:match("^Simple") then val = rawget(_G, val) or val end
            out[i] = val
        end
        return unpack(out, 1, #spec)
    end
end

-- The frame's anchors, in the order set (wiki: API ScriptRegionResizing SetPoint: a point name holds one anchor, a second call replaces it).
local function pointsOf(self)
    local t = slots(self)
    if not t.points then t.points = {} end
    return t.points
end
local SIDES = { TOPLEFT = { "L", "T" }, TOP = { "C", "T" }, TOPRIGHT = { "R", "T" }, LEFT = { "L", "M" }, CENTER = { "C", "M" },
    RIGHT = { "R", "M" }, BOTTOMLEFT = { "L", "B" }, BOTTOM = { "C", "B" }, BOTTOMRIGHT = { "R", "B" } }
local function screen()
    local w = type(rawget(_G, "GetScreenWidth")) == "function" and _G.GetScreenWidth() or 1024
    local h = type(rawget(_G, "GetScreenHeight")) == "function" and _G.GetScreenHeight() or 768
    return { l = 0, b = 0, w = w, h = h }
end
-- The frame's rectangle { l, b, w, h } from its anchors and size, or nil while an anchor leads nowhere (the game's GetLeft is nil for
-- a frame with no anchors). Scales are not applied (unmeasured, chosen, gap W23).
local function effScale(f)
    local s, seen = 1, {}
    while type(f) == "table" and not seen[f] do seen[f] = true; s = s * (W[f] and W[f].scale or 1); f = parentOf(f) end
    return s
end
-- Absolute rectangle, in screen units: a size and an anchor offset are in the frame's own scale, so the effective scale of the frame
-- multiplies them (wiki: API Region GetEffectiveScale); the getters divide it again, as the game answers in the frame's units.
-- fix/final-regress: memo holds the rectangles found in this one evaluation. A frame anchored twice to the same chain of frames
-- (two points to a previous strip, Spoken's fade) took 2^depth steps without it; the answer is the same.
local computeRect
local function rectOf(self, depth, memo)
    depth = (depth or 0) + 1
    if depth > 25 or type(self) ~= "table" then return nil end
    memo = memo or {}
    local hit = memo[self]
    if hit ~= nil then return hit or nil end
    local r = computeRect(self, depth, memo)
    memo[self] = r or false
    return r
end
computeRect = function(self, depth, memo)
    work.rectsComputed = work.rectsComputed + 1
    if self == rawget(_G, "UIParent") then
        local r, s = screen(), effScale(self)
        return { l = 0, b = 0, w = r.w * s, h = r.h * s }
    end
    local sc = effScale(self)
    local pts = slots(self).points
    if not pts or #pts == 0 then
        if self == rawget(_G, "Minimap") then
            local r = screen()
            return { l = (r.w - 156) * sc, b = (r.h - 164) * sc, w = 140 * sc, h = 140 * sc }
        end
        return nil
    end
    local w, h = (W[self] and W[self].w or 0) * sc, (W[self] and W[self].h or 0) * sc
    local left, right, cx, bottom, top, cy
    for _, p in ipairs(pts) do
        local rel = p.rel or parentOf(self) or rawget(_G, "UIParent")
        local r = rectOf(rel, depth, memo)
        if not r then return nil end
        local rs, s = SIDES[p.relPoint] or SIDES.CENTER, SIDES[p.point] or SIDES.CENTER
        local ax = rs[1] == "L" and r.l or (rs[1] == "R" and r.l + r.w or r.l + r.w / 2)
        local ay = rs[2] == "B" and r.b or (rs[2] == "T" and r.b + r.h or r.b + r.h / 2)
        local x, y = ax + p.x * sc, ay + p.y * sc
        if s[1] == "L" then left = x elseif s[1] == "R" then right = x else cx = x end
        if s[2] == "B" then bottom = y elseif s[2] == "T" then top = y else cy = y end
    end
    if not left and not right and cx then left = cx - w / 2 end
    if left and not right then right = left + w elseif right and not left then left = right - w end
    if not bottom and not top and cy then bottom = cy - h / 2 end
    if bottom and not top then top = bottom + h elseif top and not bottom then bottom = top - h end
    if not left or not bottom then return nil end
    return { l = left, b = bottom, w = right - left, h = top - bottom }
end

-- Text (wiki: API FontString GetStringWidth, GetStringHeight, GetNumLines, IsTruncated; unmeasured, chosen (gap W7)): half the font size for each
-- character, a line the font size high; a fixed width with word wrap breaks the text into lines.
local function textOf(self)
    local t = rawget(self, "text")
    if t == nil then return "" end
    return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function fontSize(self) local f = W[self] and W[self].font; return f and tonumber(f[2]) or 12 end
local function letters(s) return #(s:gsub("[\128-\191]", "")) end
local function unbounded(self)
    local w = 0
    for line in (textOf(self) .. "\n"):gmatch("(.-)\n") do w = math.max(w, letters(line)) end
    return w * fontSize(self) * 0.5
end
local function wraps(self) local v = slots(self).WordWrap; return v == nil or v[1] ~= false end
local function lineCount(self)
    local s = textOf(self)
    if s == "" then return 0 end
    local n, width, size = 0, W[self] and W[self].w or 0, fontSize(self)
    for line in (s .. "\n"):gmatch("(.-)\n") do
        local lw = letters(line) * size * 0.5
        n = n + ((width > 0 and wraps(self) and lw > width) and math.ceil(lw / width) or 1)
    end
    return n
end
local function boundedWidth(self)
    local w, width = unbounded(self), W[self] and W[self].w or 0
    if width > 0 and wraps(self) and w > width then return width end
    return w
end

-- Keyboard focus: one edit box holds it (wiki: API EditBox SetFocus, ClearFocus, HasFocus; OnEditFocusGained and OnEditFocusLost run).
local focused
local function setFocus(self, on)
    if on then
        if focused == self then return end
        local old = focused
        focused = self
        if old then runScript(old, "OnEditFocusLost") end
        runScript(self, "OnEditFocusGained")
    elseif focused == self then
        focused = nil
        runScript(self, "OnEditFocusLost")
    end
end

-- A button or slider texture is a texture region of the frame, made when it is first set or read (wiki: API Button SetNormalTexture,
-- GetNormalTexture; the game returns nil for a plain button with none: unmeasured, chosen (gap W20): a region, as a template makes one).
local PARTS = { "Normal", "Pushed", "Highlight", "Disabled", "Checked", "DisabledChecked", "Thumb", "StatusBar" }
local function part(self, p, make)
    local t = slots(self)
    t.parts = t.parts or {}
    local r = t.parts[p]
    -- The texture the frame's XML made under its tag (NormalTexture, CheckedTexture) is the part.
    if not r then local named = rawget(self, p .. "Texture"); if type(named) == "table" then r = named end end
    if not r and make then
        local fr = rawget(self, "_frames8")
        if fr then r = H.makeRegion(fr, self, nil, "Texture"); t.parts[p] = r end
    end
    return r
end

local X = {}
-- The texture part a button's XML made (<NormalTexture file=.../>), and the part now, if any (nil: none made, nothing is made here).
function M.setPart(self, p, r) local t = slots(self); t.parts = t.parts or {}; t.parts[p] = r end
function M.getPart(self, p) return part(self, p, false) end
function X.SetPoint(self, point, a, b, c, d)
    record(self, "SetPoint", point, a, b, c, d)
    local rel, relPoint, x, y
    if type(a) == "number" then x, y = a, b
    else
        rel = a
        if type(b) == "string" then relPoint, x, y = b, c, d else x, y = b, c end
    end
    if type(rel) == "string" then rel = rawget(_G, rel) end
    if rel == true then rel = nil end
    local pts = pointsOf(self)
    local entry = { point = point, rel = rel or parentOf(self), relPoint = relPoint or point, x = tonumber(x) or 0, y = tonumber(y) or 0 }
    for i, p in ipairs(pts) do if p.point == point then pts[i] = entry; return end end
    pts[#pts + 1] = entry
end
function X.GetPoint(self, i)
    local p = pointsOf(self)[tonumber(i) or 1]
    if p then return p.point, p.rel, p.relPoint, p.x, p.y end
end
function X.GetNumPoints(self) return #pointsOf(self) end
function X.ClearAllPoints(self) record(self, "ClearAllPoints"); slots(self).points = {} end
function X.SetAllPoints(self, rel)
    record(self, "SetAllPoints", rel)
    if type(rel) == "string" then rel = rawget(_G, rel) end
    if type(rel) ~= "table" then rel = parentOf(self) end
    slots(self).points = { { point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 },
        { point = "BOTTOMRIGHT", rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
end
function X.GetLeft(self) local r = rectOf(self); return r and r.l / effScale(self) or nil end
function X.GetRight(self) local r = rectOf(self); return r and (r.l + r.w) / effScale(self) or nil end
function X.GetBottom(self) local r = rectOf(self); return r and r.b / effScale(self) or nil end
function X.GetTop(self) local r = rectOf(self); return r and (r.b + r.h) / effScale(self) or nil end
function X.GetCenter(self) local r = rectOf(self); if r then local s = effScale(self); return (r.l + r.w / 2) / s, (r.b + r.h / 2) / s end end
function X.GetRect(self) local r = rectOf(self); if r then local s = effScale(self); return r.l / s, r.b / s, r.w / s, r.h / s end end
-- Alpha of the frame and its parents multiplied, up to a frame that ignores its parent's alpha.
function X.GetEffectiveAlpha(self)
    local a, f, seen = 1, self, {}
    while type(f) == "table" and not seen[f] do
        seen[f] = true
        a = a * (W[f] and W[f].alpha or 1)
        local ig = slots(f).IgnoreParentAlpha
        if ig and ig[1] then break end
        f = parentOf(f)
    end
    return a
end
-- ONE cursor and one mouse focus. The cursor is a point in pixels from the lower left (GetCursorPosition answers it); it rests at the
-- screen's center. Two things move it: ctx.moveCursor (a frame's center, or a point in UI units) and ctx.character({ input = { pointer
-- = { x, y } } }); tests/fake_character.lua keeps the pointer in its input state and gives this file the get and set (M.pointerGet,
-- M.pointerSet), so both read and write the same place. The mouse focus is the topmost visible, mouse-enabled frame whose rectangle
-- holds the cursor: a higher strata wins, then a higher level, then the frame made later (M.framesAt; wiki: API GetMouseFoci,
-- Frame EnableMouse; unmeasured, chosen (gap W17), the real client also skips regions and mouse-disabled parents). IsMouseOver(top, bottom,
-- left, right) is true for a shown frame whose rectangle, grown by the offsets (wiki: API ScriptRegion IsMouseOver), holds the cursor,
-- whether or not it takes the mouse.
local cursor, frameList = {}, nil
local function physical()
    local sw, sh = screen().w, screen().h
    if type(rawget(_G, "GetPhysicalScreenSize")) == "function" then
        local pw, ph = _G.GetPhysicalScreenSize()
        if pw and ph then return pw, ph end
    end
    return sw, sh
end
function M.cursorPixels()
    if M.pointerGet then local p = M.pointerGet(); if p then return p[1], p[2] end; return nil end
    return cursor.px, cursor.py
end
local function setPixels(px, py)
    if M.pointerSet then M.pointerSet(px, py) else cursor.px, cursor.py = px, py end
end
-- The cursor in UI units (what anchors use): the screen's center when nothing moved it.
local function cursorXY()
    local s = screen()
    local px, py = M.cursorPixels()
    if not px then return s.w / 2, s.h / 2 end
    local pw, ph = physical()
    return px * s.w / pw, py * s.h / ph
end
-- Called by the harness for each fake client: the frame list the mouse focus searches, clean keyboard focus, and a cursor at rest.
function M.setFrames(frames) frameList = frames; focused = nil; cursor = {}; if M.pointerSet then M.pointerSet(nil) end end
function M.mouseFoci()
    local x, y = cursorXY()
    return M.framesAt(frameList, x, y)
end
function X.IsMouseOver(self, top, bottom, left, right)
    if not ctx.visible(self) then return false end
    local r = rectOf(self)
    local x, y = cursorXY()
    if not r then return false end
    return x >= r.l - (left or 0) and x <= r.l + r.w + (right or 0) and y >= r.b - (bottom or 0) and y <= r.b + r.h + (top or 0)
end
function X.IsMouseMotionFocus(self) return M.mouseFoci()[1] == self end
-- ctx.moveCursor(frame): the frame's center; (nil, x, y): a point in UI units; (): back to rest.
function M.moveCursor(frame, x, y)
    local s = screen()
    local pw, ph = physical()
    if frame then
        local r = rectOf(frame)
        if r then setPixels((r.l + r.w / 2) * pw / s.w, (r.b + r.h / 2) * ph / s.h) else setPixels(nil) end
    elseif x ~= nil and y ~= nil then setPixels(x * pw / s.w, y * ph / s.h)
    else setPixels(nil) end
end

-- StartMoving and StartSizing begin a drag, StopMovingOrSizing ends it (wiki: API Frame StartMoving, IsDragging).
function X.StartMoving(self) record(self, "StartMoving"); slots(self).dragging = true end
function X.StartSizing(self, ...) record(self, "StartSizing", ...); slots(self).dragging = true end
function X.StopMovingOrSizing(self) record(self, "StopMovingOrSizing"); slots(self).dragging = false end
function X.IsDragging(self) return slots(self).dragging and true or false end
function X.SetMovable(self, on) record(self, "SetMovable", on); slots(self).movable = on and true or false end
function X.IsMovable(self) return slots(self).movable and true or false end
function X.RegisterForClicks(self, ...)
    record(self, "RegisterForClicks", ...)
    local set = {}
    for i = 1, select("#", ...) do
        local tok = select(i, ...)
        if type(tok) == "string" then set[tok:lower()] = true end
    end
    slots(self).registeredClicks = set
end
function X.RegisterForDrag(self, ...)
    record(self, "RegisterForDrag", ...)
    local set = {}
    for i = 1, select("#", ...) do
        local tok = select(i, ...)
        if type(tok) == "string" then set[tok:lower()] = true end
    end
    slots(self).registeredDrags = set
end
function X.EnableKeyboard(self, on) record(self, "EnableKeyboard", on); slots(self).keyboardEnabled = on and true or false end
function X.IsKeyboardEnabled(self)
    local s = slots(self)
    if s.keyboardEnabled ~= nil then return s.keyboardEnabled end
    return tostring(rawget(self, "kind") or ""):lower() == "editbox"
end
function X.EnableMouseWheel(self, on) record(self, "EnableMouseWheel", on); slots(self).mouseWheelEnabled = on and true or false end
function X.IsMouseWheelEnabled(self) return slots(self).mouseWheelEnabled and true or false end
function X._clickRegistered(self, button)
    local s = slots(self)
    local reg = s.registeredClicks
    local btn = tostring(button or "LeftButton"):lower()
    if not reg then return btn == "leftbutton" end
    return reg.anyup or reg.anydown or reg[btn .. "up"] or reg[btn .. "down"] or reg[btn] or false
end
function X._dragRegistered(self, button)
    local s = slots(self)
    local reg = s.registeredDrags
    if not reg then return false end
    local btn = tostring(button or "LeftButton"):lower()
    return reg[btn] or false
end
function X.SetParentKey(self, key)
    local p = parentOf(self)
    slots(self).parentKey = key
    if type(p) == "table" and type(key) == "string" then rawset(p, key, self) end
end
function X.GetParentKey(self)
    local k = slots(self).parentKey
    if k then return k end
    local p = parentOf(self)
    if type(p) == "table" then for key, v in pairs(p) do if v == self and type(key) == "string" then return key end end end
end
-- Object security (Blizzard_APIDocumentationGenerated SimpleFrameScriptObject, SimpleScriptRegion): a frame is forbidden once the
-- game's own code forbade it (AddForbiddenAspects with an aspect, SetForbidden(true)); an addon's frame never is. A forbidden
-- frame restricts anchoring, and CanBeAccessedInContext is false only for tainted code that meets a forbidden or restricted
-- object. Secret values come from the combat restrictions the classic clients do not start, so HasSecretValues is false.
local function forbidden(self)
    local s = slots(self)
    return (s.forbiddenAspects and s.forbiddenAspects ~= 0) or (s["Forbidden!"] and s["Forbidden!"][1]) and true or false
end
function X.AddForbiddenAspects(self, aspects) record(self, "AddForbiddenAspects", aspects); local s = slots(self); s.forbiddenAspects = (s.forbiddenAspects or 0) + (tonumber(aspects) or 0) end
function X.GetForbiddenAspects(self) return slots(self).forbiddenAspects or 0 end
function X.IsForbidden(self) return forbidden(self) and true or false end
function X.HasSecretValues() return false end
function X.IsAnchoringRestricted(self) return forbidden(self) and true or false end
function X.CanBeAccessedInContext(self)
    local tainted = type(rawget(_G, "issecure")) == "function" and not _G.issecure()
    return not (tainted and forbidden(self))
end
function X.CanChangeAttribute(self)
    local inCombat = type(rawget(_G, "InCombatLockdown")) == "function" and _G.InCombatLockdown()
    return not (type(self) == "table" and self.protected and inCombat)
end
function X.GetDebugName(self) return rawget(self, "name") or tostring(rawget(self, "kind") or "Frame") end
function X.IsCollapsed(self) local v = slots(self).Collapsed; return v and v[1] and true or false end

-- Text
function X.GetStringWidth(self) return boundedWidth(self) end
function X.GetTextWidth(self) return unbounded(self) end
function X.GetUnboundedStringWidth(self) return unbounded(self) end
function X.GetStringHeight(self) return lineCount(self) * fontSize(self) end
function X.GetNumLetters(self) return letters(textOf(self)) end
function X.GetNumLines(self) return lineCount(self) end
function X.IsTruncated(self)
    local width = W[self] and W[self].w or 0
    return width > 0 and not wraps(self) and unbounded(self) > width
end
function X.SetFormattedText(self, fmt, ...)
    record(self, "SetFormattedText", fmt, ...)
    local ok, s = pcall(string.format, fmt, ...)
    self.text = ok and s or tostring(fmt)
end
function X.ClearText(self) record(self, "ClearText"); self.text = nil end
function X.Insert(self, s) record(self, "Insert", s); self.text = (rawget(self, "text") or "") .. tostring(s) end
function X.SetNumber(self, n) record(self, "SetNumber", n); self.text = tostring(n) end
function X.GetNumber(self) return tonumber(rawget(self, "text")) or 0 end
-- A message frame keeps the lines added to it (wiki: API MessageFrame AddMessage: text, red, green, blue, id).
function X.AddMessage(self, text, r, g, b, id)
    record(self, "AddMessage", text, r, g, b, id)
    local t = slots(self)
    t.messages = t.messages or {}
    t.messages[#t.messages + 1] = { text = text, r = r, g = g, b = b, id = id }
end
function X.SetFocus(self) record(self, "SetFocus"); setFocus(self, true) end
function X.ClearFocus(self) record(self, "ClearFocus"); setFocus(self, false) end
function X.HasFocus(self) return focused == self end

-- Events a frame registered: self.events is the set the runner reads (tools/entry_runner.lua), where it wraps these; a frame the
-- runner did not make keeps the same set here (wiki: API Frame RegisterEvent, IsEventRegistered).
local function eventsOf(self)
    local e = rawget(self, "events")
    if not e then e = {}; rawset(self, "events", e) end
    return e
end
function X.RegisterEvent(self, ev) record(self, "RegisterEvent", ev); eventsOf(self)[ev] = true; return true end
function X.RegisterUnitEvent(self, ev, ...) record(self, "RegisterUnitEvent", ev, ...); eventsOf(self)[ev] = true; return true end
function X.UnregisterEvent(self, ev) record(self, "UnregisterEvent", ev); eventsOf(self)[ev] = nil; return true end
function X.UnregisterAllEvents(self) record(self, "UnregisterAllEvents"); rawset(self, "events", {}) end
function X.IsEventRegistered(self, ev) return eventsOf(self)[ev] and true or false end

-- Textures (wiki: API Texture SetTexCoord, GetTexCoord, SetAtlas, GetAtlas, AddMaskTexture)
function X.SetTexCoord(self, a, b, c, d, e, f, g, h)
    record(self, "SetTexCoord", a, b, c, d, e, f, g, h)
    if e ~= nil then slots(self).texCoord = { a, b, c, d, e, f, g, h }
    else slots(self).texCoord = { a, c, a, d, b, c, b, d } end -- left, right, top, bottom: UL, LL, UR, LR
end
function X.GetTexCoord(self)
    local t = slots(self).texCoord or { 0, 0, 0, 1, 1, 0, 1, 1 }
    return unpack(t, 1, 8)
end
function X.SetAtlas(self, atlas, ...) record(self, "SetAtlas", atlas, ...); slots(self).atlas = atlas; slots(self).atlasArgs = pack(...) end
function X.GetAtlas(self) return slots(self).atlas end
function X.GetTextureFileID(self) local t = W[self] and W[self].texture; return type(t) == "number" and t or nil end
function X.GetTextureFilePath(self) local t = W[self] and W[self].texture; return type(t) == "string" and t or nil end
function X.AddMaskTexture(self, m)
    record(self, "AddMaskTexture", m)
    local t = slots(self)
    t.masks = t.masks or {}
    for _, v in ipairs(t.masks) do if v == m then return end end
    t.masks[#t.masks + 1] = m
end
function X.RemoveMaskTexture(self, m)
    record(self, "RemoveMaskTexture", m)
    local t = slots(self).masks or {}
    for i, v in ipairs(t) do if v == m then table.remove(t, i); return end end
end
function X.GetMaskTexture(self, i) return (slots(self).masks or {})[tonumber(i) or 0] end
function X.GetNumMaskTextures(self) return #(slots(self).masks or {}) end
for _, p in ipairs(PARTS) do
    X["Set" .. p .. "Texture"] = function(self, tex, blend)
        record(self, "Set" .. p .. "Texture", tex, blend)
        if type(tex) == "table" then slots(self).parts = slots(self).parts or {}; slots(self).parts[p] = tex; return end
        local r = part(self, p, true)
        if r then r:SetTexture(tex); if blend then r:SetBlendMode(blend) end end
    end
    X["Get" .. p .. "Texture"] = function(self) return part(self, p, true) end
    X["Clear" .. p .. "Texture"] = function(self) record(self, "Clear" .. p .. "Texture"); if slots(self).parts then slots(self).parts[p] = nil end end
    X["Set" .. p .. "Atlas"] = function(self, atlas, ...)
        record(self, "Set" .. p .. "Atlas", atlas, ...)
        local r = part(self, p, true)
        if r then r:SetAtlas(atlas, ...) end
    end
end
function X.GetCountdownFontString(self)
    local t = slots(self)
    if not t.countdown and rawget(self, "_frames8") then t.countdown = H.makeRegion(rawget(self, "_frames8"), self, nil, "FontString") end
    return t.countdown
end
function X.SetButtonState(self, state, lock) record(self, "SetButtonState", state, lock); slots(self).buttonState = state end
function X.GetButtonState(self) return slots(self).buttonState or "NORMAL" end

-- Animation: a group lists the animations it made, each one keeps its own duration, delay and order (wiki: API AnimationGroup
-- CreateAnimation, GetAnimations; Animation SetDuration, GetDuration, GetElapsed).
function X.CreateAnimation(self, kind, name, template)
    record(self, "CreateAnimation", kind, name, template)
    local fr = rawget(self, "_frames8")
    local a = H.makeRegion(fr, self, name, kind)
    slots(self).anims = slots(self).anims or {}
    table.insert(slots(self).anims, a)
    return a
end
function X.GetAnimations(self) return unpack(slots(self).anims or {}) end
local function held(slot) return function(self) local v = slots(self)[slot]; return v and v[1] or 0 end end
X.GetDuration = held("Duration!")
X.GetElapsed = held("Elapsed")
X.GetCooldownDuration = held("CooldownDuration!")
X.GetTimerDuration = held("TimerDuration!")
-- SimpleHTML's content is its text, a line the font size high, wrapped to the frame's width (wiki: API SimpleHTML GetContentHeight).
function X.GetContentHeight(self) return lineCount(self) * fontSize(self) end
-- A model shows one thing at a time: a display id, a creature, a file or a unit; each setter replaces the last and ClearModel ends it
-- (wiki: API Model SetModel, SetDisplayInfo, SetCreature, ClearModel). GetModelFileID answers a file id and nil for a path.
local MODEL = { "DisplayInfo!", "Creature!", "Model!", "Unit!" }
local function showModel(self, slot, ...)
    local t = slots(self)
    for _, s in ipairs(MODEL) do t[s] = nil end
    t[slot] = pack(...)
end
function X.SetDisplayInfo(self, id) record(self, "SetDisplayInfo", id); showModel(self, "DisplayInfo!", id) end
function X.SetCreature(self, id) record(self, "SetCreature", id); showModel(self, "Creature!", id) end
function X.SetModel(self, file) record(self, "SetModel", file); showModel(self, "Model!", file) end
function X.SetUnit(self, unit, ...) record(self, "SetUnit", unit, ...); showModel(self, "Unit!", unit, ...) end
function X.ClearModel(self) record(self, "ClearModel"); showModel(self, "Model!"); slots(self)["Model!"] = nil end
function X.GetDisplayInfo(self) local v = slots(self)["DisplayInfo!"]; return v and v[1] or nil end
function X.GetModelFileID(self) local v = slots(self)["Model!"]; return v and type(v[1]) == "number" and v[1] or nil end
function X.GetModelUnitGUID(self)
    local v = slots(self)["Unit!"]
    local f = v and rawget(_G, "UnitGUID")
    return f and f(v[1]) or nil
end
-- Measured (gap W23): a new widget answers true to CanChangeProtectedState (false only for a protected frame in combat) and IsObjectLoaded,
-- and its highest frame level is its own level; an edit box reads ROMAN for GetInputLanguage.
X.CanChangeProtectedState = function(self)
    local inCombat = type(rawget(_G, "InCombatLockdown")) == "function" and _G.InCombatLockdown()
    return not (inCombat and type(self.IsProtected) == "function" and self:IsProtected())
end
X.IsObjectLoaded = function() return true end
X.GetHighestFrameLevel = function(self) return levelOf(self) end
X.GetInputLanguage = function() return "ROMAN" end
X.GetAccessRestrictions = function() return 0 end -- Forever only (the method exists there)
X.GetOnUpdateMode = function() return 1 end
X.GetFontObjectForAlphabet = function(self) local v = slots(self).FontObject; return v and v[1] or nil end
local function scrollRange(self, h)
    local child = W[self] and W[self].scrollChild
    if type(child) ~= "table" then return 0 end
    local cs, ss = (W[child] and (h and W[child].h or W[child].w)) or 0, (W[self] and (h and W[self].h or W[self].w)) or 0
    return math.max(0, cs - ss)
end
function X.GetVerticalScrollRange(self) return scrollRange(self, true) end
function X.GetHorizontalScrollRange(self) return scrollRange(self, false) end

-- Methods the harness itself models (tests/harness.lua member and REAL8, the animation group, the Create* methods), counted for the coverage report.
local OTHER = {}
for name in ([[SetScript HookScript GetScript HasScript SetAttribute GetAttribute Show Hide IsShown IsVisible GetText SetText SetShown
    CreateFontString CreateTexture CreateMaskTexture CreateLine CreateAnimationGroup Play Stop Pause Finish Resume Restart IsPlaying IsPaused
    IsDone SetLooping GetLooping SetScale GetScale GetEffectiveScale SetAlpha GetAlpha SetID GetID SetChecked GetChecked SetValue GetValue
    SetMinMaxValues GetMinMaxValues SetTexture GetTexture SetFont GetFont SetSize GetSize SetWidth GetWidth SetHeight GetHeight
    SetParent GetParent GetName GetObjectType IsObjectType SetTextColor GetTextColor SetScrollChild GetScrollChild]]):gmatch("%S+") do
    OTHER[name] = true
end

local cache = setmetatable({}, { __mode = "k" })
function M._clickRegistered(self, button) return X._clickRegistered(self, button) end
function M._dragRegistered(self, button) return X._dragRegistered(self, button) end
-- The level 9 function for method k, or nil when the state model has none (the typed default answers).
function M.member(frames, k)
    local c = cache[frames]
    if not c then c = {}; cache[frames] = c end
    local fn = c[k]
    if fn ~= nil then return fn or nil end
    fn = X[k]
    local spec = frames.state9 and frames.state9[k]
    if not fn and spec then
        local role, slot, defaults = spec[1], spec[2], spec[3]
        if role == "g" then fn = getter(frames, k, slot, defaults) else fn = setter(frames, k, role, slot, defaults) end
    end
    c[k] = fn or false
    return fn
end
-- Does the level 9 model keep or use state for method k (the coverage report)?
function M.modeled(frames, k)
    return X[k] ~= nil or OTHER[k] == true or (frames.state9 ~= nil and frames.state9[k] ~= nil)
end
-- Mouse focus (wiki: API GetMouseFoci; Frame EnableMouse): the visible, mouse-enabled frame whose rectangle holds the point (x, y in
-- UI units), the topmost first: a higher strata wins, then a higher level, then the frame made later. Rectangles come from the
-- anchors (rectOf); a frame with no rectangle takes no focus. Unmeasured: the real client also skips regions and mouse-disabled parents (gap W17).
local STRATA = { WORLD = 1, BACKGROUND = 2, LOW = 3, MEDIUM = 4, HIGH = 5, DIALOG = 6, FULLSCREEN = 7, FULLSCREEN_DIALOG = 8, TOOLTIP = 9 }
function M.framesAt(list, x, y)
    local hits = {}
    for i, f in ipairs(list or {}) do
        if type(f) == "table" and f ~= rawget(_G, "UIParent") then
            local ok, on = pcall(function() return f:IsMouseEnabled() and f:IsVisible() end)
            local r = ok and on and rectOf(f)
            if r and x >= r.l and x <= r.l + r.w and y >= r.b and y <= r.b + r.h then
                hits[#hits + 1] = { f = f, strata = STRATA[strataOf(f)] or 4, level = levelOf(f), order = i }
            end
        end
    end
    table.sort(hits, function(a, b)
        if a.strata ~= b.strata then return a.strata > b.strata end
        if a.level ~= b.level then return a.level > b.level end
        return a.order > b.order
    end)
    local out = {}
    for _, h in ipairs(hits) do out[#out + 1] = h.f end
    return out
end
-- The edit box that holds the keyboard (wiki: API GetCurrentKeyBoardFocus), or nil.
function M.keyboardFocus() return focused end
M.X = X
return M
