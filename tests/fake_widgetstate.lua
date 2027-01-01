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
local textChanged
local function kindName(self) return tostring(rawget(self, "kind") or "Frame") end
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
M.levelOf = levelOf
-- Both pins document that the search includes the receiver and its direct children by default.
local function highestFrameLevel(frame, iterateAllChildren)
    local highest = levelOf(frame)
    local children = { frame:GetChildren() }
    local seen = { [frame] = true }
    for _, child in ipairs(children) do
        if not seen[child] then
            seen[child] = true
            highest = math.max(highest, levelOf(child))
            if iterateAllChildren == true then
                for _, descendant in ipairs({ child:GetChildren() }) do
                    children[#children + 1] = descendant
                end
            end
        end
    end
    return highest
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
-- W23 measured a nil FontString reference and Font objects on fresh EditBox and
-- MessageFrame widgets. The reading does not identify either default Font.
local FONT_REFERENCE_KINDS = { fontstring = true, editbox = true, messageframe = true }
local function defaultFontReference(self, slots)
    if kindOf(self) == "fontstring" then return nil end
    local create = rawget(_G, "CreateFont")
    if not create then return nil end
    local font = create()
    slots.FontObject = pack(font)
    slots.initialFont = font
    return font
end
local DEFAULT9 = {
    IsEnabled = D(true), GetWindow = D(nil),
    GetFontString = D(nil), GetNormalFontObject = D(nil), GetHighlightFontObject = D(nil), GetDisabledFontObject = D(nil),
    GetFrameLevel = function(self) return levelOf(self) end,
    GetFrameStrata = function(self) return strataOf(self) end,
    GetBlendMode = D("BLEND"), GetDrawLayer = D("ARTWORK", 0), GetJustifyH = D("CENTER"), GetJustifyV = D("MIDDLE"),
    GetOrientation = D("HORIZONTAL"), GetShadowOffset = D(0, 0), GetTextScale = D(1),
    GetStatusBarColor = D(1, 1, 1, 1), GetTextInsets = D(0, 0, 0, 0), GetHitRectInsets = D(0, 0, 0, 0),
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
-- W23 on both clients, before XML or a script supplies an offset.
DEFAULT9.GetPushedTextOffset = D(2.8366115093231, -2.8366115093231)
DEFAULT9.GetFontHeight = function(self)
    if W[self] and W[self].needsFont then return (select(2, self:GetFont())) end
end
DEFAULT9.IsMouseEnabled = function(self) return takesMouse(self) or kindOf(self) == "colorselect" end
DEFAULT9.IsMouseClickEnabled = DEFAULT9.IsMouseEnabled
DEFAULT9.IsMouseMotionEnabled = DEFAULT9.IsMouseEnabled
DEFAULT9.IsKeyboardEnabled = byKind({ editbox = { true } }, { false })
DEFAULT9.GetOrientation = byKind({ slider = { "VERTICAL" } }, { "HORIZONTAL" })
DEFAULT9.GetJustifyH = byKind({ editbox = { "LEFT" } }, { "CENTER" })
DEFAULT9.GetValueStep = byKind({ slider = { 0.0010000000474975 } }, { 0 })
DEFAULT9.CanChangeProtectedState = D(true)
DEFAULT9.IsObjectLoaded = D(true)
DEFAULT9.GetHighestFrameLevel = highestFrameLevel
DEFAULT9.GetDrawBling, DEFAULT9.GetDrawEdge, DEFAULT9.GetDrawSwipe = D(true), D(true), D(true)
DEFAULT9.GetEdgeScale, DEFAULT9.GetCountdownAbbrevThreshold, DEFAULT9.GetMinimumCountdownDuration = D(1.4142135381699), D(120), D(2000)
DEFAULT9.GetFadeDuration, DEFAULT9.GetFadePower, DEFAULT9.GetFading, DEFAULT9.GetInsertMode, DEFAULT9.GetTimeVisible = D(3), D(1), D(true), D("BOTTOM"), D(10)
DEFAULT9.GetBlinkSpeed, DEFAULT9.GetInputLanguage = D(0.5), D("ROMAN")
DEFAULT9.GetHighlightColor = D(0.37647059559822, 0.37647059559822, 0.37647059559822, 1)
DEFAULT9.GetColorHSV = D(0, 0, 1)
DEFAULT9.GetHyperlinksEnabled = byKind({ simplehtml = { true } }, { false })
DEFAULT9.GetHyperlinkFormat = D("|H%s|h%s|h")
DEFAULT9.GetThickness = D(4)
DEFAULT9.GetFillStyle, DEFAULT9.GetRenderMode = D(0), D(0)
DEFAULT9.GetRadialProgressBarPercent = D(1)
DEFAULT9.GetScaleAnimationMode = D(0)
DEFAULT9.GetAlphaGradient = byKind({ fontstring = { -1, 0 } })
-- The shadow of the game's fonts, the same on both clients (gap W7, CTProbe session of 2026-12-24): { x, y, r, g, b, a }.
-- A game font that is not listed was not read.
local black, brown, none = { 1, -1, 0, 0, 0, 1 }, { 1, -1, 125 / 255, 89 / 255, 13 / 255, 1 }, { 0, 0, 0, 0, 0, 0 }
H.fontShadows = { QuestTitleFont = brown }
for name in ("GameFontNormal GameFontNormalSmall GameFontNormalLarge GameFontNormalHuge GameFontHighlight GameFontHighlightSmall "
    .. "GameFontHighlightLarge GameFontDisable GameFontRed GameFontGreen ChatFontNormal SystemFont_Shadow_Med1"):gmatch("%S+") do
    H.fontShadows[name] = black
end
for name in ("GameFontBlack GameTooltipText GameTooltipHeaderText NumberFontNormal NumberFontNormalSmall QuestFont SystemFont_Small"):gmatch("%S+") do
    H.fontShadows[name] = none
end
-- Level 10 (#1220): the text color that a widget takes from its font object, or nil. A color of its own wins (chosen, gap W7).
function H.fontColor(self, depth)
    local frames = type(self) == "table" and rawget(self, "_frames8")
    local colors = frames and frames.fontColors
    if not colors or (depth or 0) > 20 then return end
    local object = slots(self).FontObject
    object = object and object[1]
    if not object and kindOf(self) == "fontstring" then object = rawget(self, "template") end -- <FontString inherits="GameFontNormal">
    if not object then -- the label of a button takes the button's font
        local owner = W[self] and W[self].parent
        local font = owner and W[owner] and W[owner].buttonLabel == self and slots(owner).NormalFontObject
        object = font and font[1]
    end
    if type(object) == "string" then object = rawget(_G, object) or object end
    if type(object) == "table" then
        if not rawget(object, "_frames8") then local own = rawget(object, "textColor"); return type(own) == "table" and own or nil end -- CreateFont
        return W[object] and W[object].color or H.fontColor(object, (depth or 0) + 1)
    end
    return colors[object or kindOf(self) == "font" and H.widgetName(self) or ""]
end
local function fontShadow(self) return kindOf(self) == "font" and H.fontShadows[H.widgetName(self) or ""] end
local otherShadowColor = byKind({ fontstring = { 0, 0, 0, 1 } }, { 0, 0, 0, 0 })
DEFAULT9.GetShadowColor = function(self)
    local shadow = fontShadow(self)
    if shadow then return unpack(shadow, 3, 6) end
    return otherShadowColor(self)
end
DEFAULT9.GetShadowOffset = function(self)
    local shadow = fontShadow(self) or none
    return shadow[1], shadow[2]
end
DEFAULT9.GetTexelSnappingBias, DEFAULT9.IsSnappingToPixelGrid = D(0.30000001192093), D(true)

-- The values a typed default gives for the documented returns of a method.
local function typedOut(frames, k)
    local cache = frames.typedOutCache
    if not cache then cache = {}; frames.typedOutCache = cache end
    local hit = cache[k]
    if hit ~= nil then
        if hit ~= false then return hit, hit._n end
    end
    local spec = frames.returns and frames.returns[k]
    if not spec or not spec[1] then
        cache[k] = { _n = 0 }
        return cache[k], 0
    end
    local out, static = {}, true
    for i = 1, #spec do
        local r = spec[i]
        local v = H.defaultReturn(frames, k, r[1], r[2])
        if type(v) == "table" then static = false end
        out[i] = v
    end
    if static then
        out._n = #spec
        cache[k] = out
    else
        cache[k] = false
    end
    return out, #spec
end
local function record(self, k, ...)
    if type(self) ~= "table" then return end
    local fr = rawget(self, "_frames8")
    if fr and fr.recorded10 and k ~= "SetGradient" then return end
    local c = rawget(self, "calls")
    if not c then c = {}; rawset(self, "calls", c) end
    c[k] = { n = select("#", ...), ... }
end

local TRUE_PACK, FALSE_PACK = { n = 1, true }, { n = 1, false }
local function setter(frames, k, role, slot, defaults)
    local fallback = (role == "a" or role == "clr") and H.memberClass(frames,k) == "defaulted" and ("widgetMethods."..k)
    local scrollEvent = k=="SetVerticalScroll" and "OnVerticalScroll" or k=="SetHorizontalScroll" and "OnHorizontalScroll"
    local enable = k == "SetEnabled" or k == "Enable" or k == "Disable"
    local defList
    if defaults then
        for pos, d in pairs(defaults) do
            local p = tonumber(pos)
            if p then
                if not defList then defList = {} end
                defList[#defList + 1] = { p, d }
            end
        end
    end
    return function(self, ...)
        record(self, k, ...)
        -- W23 on both tracks: a bare StatusBar stays white until it has a fill texture.
        if k == "SetStatusBarColor" and kindOf(self) == "statusbar" and not M.getPart(self, "StatusBar") then return end
        if fallback and frames.st and frames.st.onDefault then frames.st.onDefault(fallback) end
        if type(self) == "table" then
            local t = slots(self)
            local oldOffset = scrollEvent and (t[slot] and t[slot][1] or 0)
            local oldZoom = k == "SetZoom" and self == rawget(_G, "Minimap") and self:GetZoom()
            local wasEnabled = enable and self:IsEnabled()
            -- /ctp quick: enabling numeric mode with alphabetic text moves the cursor to zero.
            if k == "SetNumeric" and (...) and kindOf(self) == "editbox" and not (t[slot] and t[slot][1])
                    and tostring(rawget(self, "text") or ""):find("%D") then
                t.cursor, t.dropText = 0, true
            end
            if k == "Clear" then t.cooldown, t.messages = nil, nil end
            if role == "en" then
                local n, a = select("#", ...), ...
                t[slot] = (n == 0 or (a and true or false)) and TRUE_PACK or FALSE_PACK
            elseif role == "dis" or role == "off" then t[slot] = FALSE_PACK
            elseif role == "on" then t[slot] = TRUE_PACK
            elseif role == "clr" then t[slot] = nil
            else
                local v = pack(...)
                if defList then
                    for i = 1, #defList do
                        local pair = defList[i]
                        local pos = pair[1]
                        if v[pos] == nil then v[pos] = pair[2]; if pos > v.n then v.n = pos end end
                    end
                end
                -- W23 on both clients: FontString accepts a sublevel but reports zero.
                if k == "SetDrawLayer" and kindOf(self) == "fontstring" then v[2] = 0 end
                if k == "SetFontObject" and FONT_REFERENCE_KINDS[kindOf(self)] and type(v[1]) == "string" then
                    local name = v[1]
                    local font = rawget(_G, name)
                    local measured = frames.fonts and frames.fonts[name]
                    if not font and measured and rawget(_G, "CreateFont") then
                        font = _G.CreateFont(name)
                        font:SetFont(unpack(measured))
                        local shadow = H.fontShadows[name]
                        if shadow then font:SetShadowOffset(shadow[1], shadow[2]); font:SetShadowColor(unpack(shadow, 3, 6)) end
                        local color = frames.fontColors and frames.fontColors[name]
                        if color then font:SetTextColor(unpack(color)) end
                    end
                    v[1] = font or name
                end
                t[slot] = v
                -- Keep the current label for Button:SetText and the renderer, including rebindings.
                if k == "SetFontString" then
                    W[self].buttonLabel = W[v[1]] and kindOf(v[1]) == "fontstring" and v[1] or nil
                end
                -- A button gives its label the button's font when the label has none of its own.
                local label = (k == "SetFontString" or k == "SetNormalFontObject") and W[self].buttonLabel
                local font = label and t.NormalFontObject
                if font and font[1] and not label:GetFont() then label:SetFontObject(font[1]) end
            end
            if t.dropText then -- a numeric box keeps no letters (measured, gap W23)
                local before = tostring(rawget(self, "text"))
                t.dropText, self.text = nil, ""
                textChanged(self, before)
                runScript(self, "OnTextSet")
            end
            if scrollEvent and oldOffset~=t[slot][1] and W[self].intrinsicScripts and W[self].intrinsicScripts[scrollEvent] then
                runScript(self,scrollEvent,t[slot][1])
            end
            if enable and self:IsEnabled() ~= wasEnabled then
                runScript(self, wasEnabled and "OnDisable" or "OnEnable")
            end
            -- HereBeDragons sets and restores the zoom inside this event's handler, so a nested change sends no second event.
            if oldZoom and self:GetZoom() ~= oldZoom and frames.st and frames.st.fireEvent and not t.zooming then
                t.zooming = true
                local dispatched, err = frames.st.fireEvent("MINIMAP_UPDATE_ZOOM")
                t.zooming = nil
                if not dispatched then error(err, 2) end
            end
        end
        local out, n = typedOut(frames, k)
        return unpack(out, 1, n)
    end
end
-- W23 distinguishes no values from a single nil or a tuple of zeros.
local emptyBeforeSet = { GetStartPoint = true, GetEndPoint = true, GetTextureSliceMode = true, GetTextureSliceMargins = true }
local function take1(...) return select("#", ...), (...) end
local function getter(frames, k, slot, defaults)
    local spec = frames.returns and frames.returns[k] or {}
    local nspec = #spec
    if nspec == 1 then
        local r1 = spec[1]
        local rtype, rnil = r1[1], r1[2]
        local isBool = rtype == "bool"
        local isSimple = rtype:match("^Simple") ~= nil
        local def1 = defaults and defaults["1"]
        local dflt = DEFAULT9[k]
        local isFontObj = k == "GetFontObject"
        local isEmptyBefore = emptyBeforeSet[k]
        return function(self)
            local v = type(self) == "table" and slots(self)[slot] or nil
            if not v and isEmptyBefore then return end
            if isFontObj and FONT_REFERENCE_KINDS[kindOf(self)] then
                if not v then return defaultFontReference(self, slots(self)) end
                local font = v[1]
                if type(font) == "string" then return rawget(_G, font) or font end
                return font
            end
            local val
            if v and v.n >= 1 then val = v[1]
            elseif dflt then
                local dn, dv = take1(dflt(self))
                if dn >= 1 then val = dv
                elseif def1 ~= nil then val = def1
                else val = H.defaultReturn(frames, k, rtype, rnil) end
            elseif def1 ~= nil then val = def1
            else val = H.defaultReturn(frames, k, rtype, rnil) end
            if isBool and val ~= nil then val = val and true or false end
            if isSimple and type(val) == "string" then val = rawget(_G, val) or val end
            return val
        end
    end
    return function(self)
        local v = type(self) == "table" and slots(self)[slot] or nil
        if not v and emptyBeforeSet[k] then return end
        if k == "GetFontObject" and FONT_REFERENCE_KINDS[kindOf(self)] then
            if not v then return defaultFontReference(self, slots(self)) end
            local font = v[1]
            if type(font) == "string" then return rawget(_G, font) or font end
            return font
        end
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
        return unpack(out, 1, nspec)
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
    local s, d = 1, 0
    while type(f) == "table" do
        d = d + 1
        if d > 32 then
            local seen = {}
            while type(f) == "table" and not seen[f] do seen[f] = true; s = s * (W[f] and W[f].scale or 1); f = parentOf(f) end
            return s
        end
        local wf = W[f]
        if wf then
            if wf.scale then s = s * wf.scale end
            f = wf.parent
        else
            break
        end
    end
    return s
end
-- Absolute rectangle, in screen units: a size and an anchor offset are in the frame's own scale, so the effective scale of the frame
-- multiplies them (wiki: API Region GetEffectiveScale); the getters divide it again, as the game answers in the frame's units.
-- fix/final-regress: memo holds the rectangles found in this one evaluation. A frame anchored twice to the same chain of frames
-- (two points to a previous strip, Spoken's fade) took 2^depth steps without it; the answer is the same.
-- memo.textSize (the pictures, #1170) answers the font size of a widget. With it a font string without a size takes the estimated size of its text, so what is anchored to it lies
-- beside or below the text. The getters keep the size a font string reads back (gap W23).
-- A chain may be long (each row of a list hangs on the row before it). A frame met again while its own rectangle is being found has none.
local MAX_ANCHOR_DEPTH = 500 -- keeps clear of LuaJIT's stack limit
local computeRect, textHeight, unbounded, rectOf
local function level10(self)
    local frames = type(self) == "table" and rawget(self, "_frames8")
    return frames and frames.st and frames.st.level10
end
-- Moves the rectangle of a frame with SetClampedToScreen into the screen (measured on Forever 1.60.1.71619, #1220). Its anchors keep their offsets.
-- The insets, and which side of a frame larger than the screen stays in view (left and top), are not measured (gap W23).
local function clamp(self, r)
    local t = slots(self)
    local ui = rawget(_G, "UIParent")
    if not (t.ClampedToScreen and t.ClampedToScreen[1]) or self == ui then return end
    local area, sc, inset = screen(), effScale(self), t.ClampRectInsets or {} -- the screen, whatever the scale of UIParent
    local left, right = r.l + (tonumber(inset[1]) or 0) * sc, r.l + r.w + (tonumber(inset[2]) or 0) * sc
    local top, bottom = r.b + r.h + (tonumber(inset[3]) or 0) * sc, r.b + (tonumber(inset[4]) or 0) * sc
    r.l = r.l + math.max(-left, math.min(0, area.w - right))
    r.b = r.b + math.min(area.h - top, math.max(0, -bottom))
end
function rectOf(self, depth, memo)
    depth = (depth or 0) + 1
    if depth > MAX_ANCHOR_DEPTH or type(self) ~= "table" then return nil end
    memo = memo or {}
    local hit = memo[self]
    if hit ~= nil then return hit or nil end
    memo[self] = false
    if depth == MAX_ANCHOR_DEPTH then memo.cut = memo.cut or {} end
    local r = computeRect(self, depth, memo)
    -- A scroll child without its own anchors sits at the top left of its scroll frame, and the scroll offsets move it
    -- (measured on both clients, gap W23).
    local owner = W[self] and W[self].parent
    if owner and W[owner] and W[owner].scrollChild == self then
        local sc, view = effScale(self), not r and rectOf(owner, depth, memo) or nil
        local w, h = (W[self].w or 0) * sc, (W[self].h or 0) * sc
        local points = slots(self).points
        if view and (not level10(self) or w > 0 and h > 0 and not (points and points[1])) then -- level 10: a child without a size or with points follows the rule of any other frame
            r = { l = view.l, b = view.b + view.h - h, w = w, h = h }
        end
        if r then
            local s = slots(owner)
            r.l = r.l - (s.HorizontalScroll and tonumber(s.HorizontalScroll[1]) or 0) * sc
            r.b = r.b + (s.VerticalScroll and tonumber(s.VerticalScroll[1]) or 0) * sc
        end
    end
    if r and level10(self) then clamp(self, r) end
    memo[self] = r or false
    if memo.cut then
        -- Too deep from here is not too deep from there: a question that starts nearer to the end of the chain finds the place.
        if not r then memo.cut[#memo.cut + 1] = self end
        if depth == 1 then for _, f in ipairs(memo.cut) do memo[f] = nil end; memo.cut = nil end
    end
    return r
end
-- Level 10: the rule that CTSample measured (docs/contracts.md, "Random layouts"). When two points give the same line, the first of this list counts.
local POINT_ORDER = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
-- One axis: its low, high and middle line and the size that was set. Answers the low line, the size and whether the lines give the size.
local dependsOn
local function axis(low, high, middle, size, natural)
    if low and high then return low, math.max(0, high - low), true end
    if not (low or high or middle) then return nil end
    if size <= 0 and not natural then
        if middle and low then return low, math.max(0, 2 * (middle - low)), true end
        if middle and high then return 2 * middle - high, math.max(0, 2 * (high - middle)), true end
        return nil
    end
    return low or high and high - size or middle - size / 2, size, false
end
-- A text, a texture with a picture, and a widget that its content sizes have a size of their own, which the simulator does not know (gap W23). They keep their place.
local CONTENT = { fontstring = true, editbox = true, simplehtml = true, gametooltip = true }
local function ownSize(self)
    local kind = kindOf(self)
    return CONTENT[kind] or kind ~= "frame" and W[self] and (W[self].texture ~= nil or slots(self).atlas ~= nil and W[self].picture ~= false)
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
    local measured = level10(self)
    if measured and #pts > 1 then
        local byName = {}
        for _, p in ipairs(pts) do byName[p.point] = p end
        pts = {}
        for _, name in ipairs(POINT_ORDER) do pts[#pts + 1] = byName[name] end
    end
    for _, p in ipairs(pts) do
        local rel = p.rel or parentOf(self) or rawget(_G, "UIParent")
        local r = rectOf(rel, depth, memo)
        if not r and (not measured or memo.cut or type(rel) == "table" and dependsOn(rel, self, {})) then return nil end -- in a circle and in a chain that is too long nothing has a place
        if r then -- level 10: a point on a region without a place does not count, and the other points do
        local rs, s = SIDES[p.relPoint] or SIDES.CENTER, SIDES[p.point] or SIDES.CENTER
        local ax = rs[1] == "L" and r.l or (rs[1] == "R" and r.l + r.w or r.l + r.w / 2)
        local ay = rs[2] == "B" and r.b or (rs[2] == "T" and r.b + r.h or r.b + r.h / 2)
        local x, y = ax + p.x * sc, ay + p.y * sc
        if measured then
            if s[1] == "L" then left = left or x elseif s[1] == "R" then right = right or x else cx = cx or x end
            if s[2] == "B" then bottom = bottom or y elseif s[2] == "T" then top = top or y else cy = cy or y end
        else
            if s[1] == "L" then left = x elseif s[1] == "R" then right = x else cx = x end
            if s[2] == "B" then bottom = y elseif s[2] == "T" then top = y else cy = y end
        end
        end
    end
    local stretchW, stretchH = left and right, bottom and top
    local sized = memo.textSize and kindOf(self) == "fontstring"
    local textW, textH = sized and w == 0 and not stretchW, sized and h == 0 and not stretchH
    local grow = textW and (left and 0 or right and 1 or .5) -- the side the text grows from
    if textW then w = unbounded(self, nil, memo.textSize(self)) * sc end
    -- Only a width that something else gives wraps the text.
    if textH then h = textHeight(self, stretchW and (right - left) / sc or W[self] and W[self].w or 0, memo.textSize(self)) * sc end
    if measured then
        local own = ownSize(self)
        local l, width, wide = axis(left, right, cx, w, own)
        local b, height, high = axis(bottom, top, cy, h, own)
        if not l or not b then return nil end
        return { l = l, b = b, w = width, h = height, stretchW = wide, stretchH = high, textGrow = grow, textSized = textW or textH }
    end
    if not left and not right and cx then left = cx - w / 2 end
    if left and not right then right = left + w elseif right and not left then left = right - w end
    if not bottom and not top and cy then bottom = cy - h / 2 end
    if bottom and not top then top = bottom + h elseif top and not bottom then bottom = top - h end
    if not left or not bottom then return nil end
    return { l = left, b = bottom, w = right - left, h = top - bottom, stretchW = stretchW, stretchH = stretchH, textGrow = grow, textSized = textW or textH }
end

-- Only opposing anchors override the requested dimensions. Keep raw dimensions
-- while the frame has no resolved rectangle or an axis is not stretched.
function M.resolvedSize(self)
    local points = W[self] and W[self].s9 and W[self].s9.points
    if not points or #points < 2 then return end
    local r = rectOf(self)
    if r then
        local scale = effScale(self)
        return r.stretchW and r.w / scale, r.stretchH and r.h / scale
    end
end

-- CTProbe W7 measured natural GetStringWidth even when the text wraps.
-- Approximate each character at half the font size and each line at the font size.
local NAMED_COLOR = "|cn[%a_][%w_]*:"
local function textOf(self)
    local t = rawget(self, "text")
    if W[self] and W[self].buttonLabel then t = W[self].buttonLabel:GetText() end
    if t == nil then return "" end
    return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub(NAMED_COLOR, ""):gsub("|r", ""))
end
local function fontSize(self)
    local f = W[self] and W[self].font
    local t = slots(self)
    local object = t.FontObject and t.FontObject[1]
    if type(object) == "string" then object = rawget(_G, object) end
    if not f and type(object) == "table" and W[object] then
        f = W[object].font
        local frames = rawget(object,"_frames8")
        if not f and frames and frames.fonts then f = frames.fonts[H.widgetName(object)] end
    end
    local scale = t.TextScale
    return (f and tonumber(f[2]) or 12) * (scale and scale[1] or 1)
end
local function letters(s) return #(s:gsub("[\128-\191]", "")) end
-- The lines a font string draws: { text = visible characters, inline = width of its |T and |A textures }. A texture takes its
-- declared width, then its height, then the font size, whatever its path. Markup that is not closed stays text. (gap W7)
local function visibleLines(text, size)
    text = tostring(text or "")
    local out = {}
    if text:find("|", 1, true) then
        text = text:gsub("||", "\1"):gsub("|H[^|]*|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub(NAMED_COLOR, "")
            :gsub("|r", ""):gsub("|n", "\n")
        -- "2 |4Hour:Hours;" draws the word for the number before it.
        text = text:gsub("(%d+)(%s*)|4([^:;]*):([^;]*);", function(n, gap, one, many) return n .. gap .. (tonumber(n) == 1 and one or many) end)
    end
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local inline = 0
        local function texture(fields)
            local height, width = fields:match("^[^:]*:([^:]*):?([^:]*)")
            height, width = tonumber(height) or 0, tonumber(width) or 0
            inline = inline + (width > 0 and width or height > 0 and height or size)
            return ""
        end
        line = line:gsub("|T([^|]*)|t", texture):gsub("|A:?([^|]*)|a", texture):gsub("\1", "|")
        out[#out + 1] = { text = line, letters = letters(line), inline = inline }
    end
    return out
end
M.visibleLines = visibleLines
local function rawText(self)
    if W[self] and W[self].buttonLabel then return W[self].buttonLabel:GetText() end
    return rawget(self, "text")
end
function unbounded(self, text, size)
    local w = 0
    size = size or fontSize(self)
    for _, line in ipairs(visibleLines(text or rawText(self), size)) do w = math.max(w, line.letters * size * 0.5 + line.inline) end
    return w
end
local function wraps(self) local v = slots(self).WordWrap; return v == nil or v[1] ~= false end
local function lineCount(self, width, size)
    if textOf(self) == "" then return 0 end
    local n = 0
    size = size or fontSize(self)
    width = width or W[self] and W[self].w or 0
    for _, line in ipairs(visibleLines(rawText(self), size)) do
        local lw = line.letters * size * 0.5 + line.inline
        n = n + ((width > 0 and wraps(self) and lw > width) and math.ceil(lw / width) or 1)
    end
    return n
end
function textHeight(self, width, size)
    local most = slots(self).MaxLines
    local n = lineCount(self, width, size)
    if most and most[1] and most[1] > 0 then n = math.min(n, most[1]) end
    return n * size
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
local PARTS = { "Normal", "Pushed", "Highlight", "Disabled", "Checked", "DisabledChecked", "Thumb", "StatusBar", "ColorWheel", "ColorAlpha", "ColorValue", "ColorWheelThumb", "ColorAlphaThumb", "ColorValueThumb" }
local function part(self, p, make)
    local t = slots(self)
    t.parts = t.parts or {}
    local r = t.parts[p]
    -- The texture the frame's XML made under its tag (NormalTexture, CheckedTexture) is the part.
    if r == nil then local named = rawget(self, p .. "Texture"); if type(named) == "table" then r = named end end
    -- False means explicitly cleared. Only a setter can create a replacement.
    if not r and make and (r == nil or make ~= "default") then
        local fr = rawget(self, "_frames8")
        if fr then r = H.makeRegion(fr, self, nil, "Texture"); t.parts[p] = r end
    end
    return r or nil
end

local X = {}
X.CanWordWrap = wraps
-- W23: SetAlpha changes vertex alpha and FontString text reads back the vertex channels.
function X.SetVertexColor(self, ...)
    record(self, "SetVertexColor", ...)
    -- One color for all four corners replaces an earlier gradient (inferred, gap W23). The renderer reads this.
    local calls = rawget(self, "calls")
    slots(self).gradientReplaced = calls and calls.SetGradient or nil
    ctx.setColor(self, true, ...)
end
function X.GetVertexColor(self) return ctx.getColor(self, true) end
function X.GetSourceLocation(self) return ws(self).sourceLocation end
function X.SetIsFrameBuffer(self, on) record(self, "SetIsFrameBuffer", on); slots(self).buffer = not not on end
function X.IsFrameBuffer(self) return slots(self).buffer == true end

-- ModelSceneFrameDocumentation and EncounterJournal iterate actors by one-based index, in creation order.
function X.CreateActor(self, name, template)
    local s = slots(self)
    s.actors = s.actors or {}
    local actor = ctx.newActor(self, name, template)
    s.actors[#s.actors + 1] = actor
    if name then _G[name] = actor end
    return actor
end
function X.GetNumActors(self) return #(slots(self).actors or {}) end
function X.GetActorAtIndex(self, index) return (slots(self).actors or {})[index] end

local function input(self)
    local frames = rawget(self, "_frames8")
    local character = frames and frames.st and frames.st.character
    return character and character.state().input or {}
end
-- The chat edit box reads the new input language when this script runs.
function X.GetInputLanguage(self) return slots(self).inputLanguage or "ROMAN" end
function X.ToggleInputLanguage(self)
    local current = X.GetInputLanguage(self)
    local nextLanguage = current == "ROMAN" and input(self).alternateLanguage or "ROMAN"
    if nextLanguage == current then return end
    slots(self).inputLanguage = nextLanguage
    runScript(self, "OnInputLanguageChanged", nextLanguage)
end
function X.IsInIMECompositionMode(self) return focused == self and input(self).composing == true end

-- The pinned methods take and return no values. Effects are opt-in hypotheses
-- for a specific named frame, never a native clock, renderer or ownership claim.
local function inferredEffect(method, apply)
    local name = "widgetMethods." .. method
    return function(self, ...)
        record(self, method, ...)
        local frames = rawget(self, "_frames8")
        local st = frames and frames.st
        local effects = st and st.capi and st.capi.get().widgetEffects
        local row = effects and effects[H.widgetName(self)]
        if row and select("#", ...) == 0 and apply(self, row) then
            if st.onChosen then st.onChosen(name, "inferred") end
        elseif st and st.onDefault then st.onDefault(name) end
    end
end
X.AdvanceTime = inferredEffect("AdvanceTime", function(_, row)
    if not row.stepSeconds then return end
    row.elapsedSeconds = row.elapsedSeconds + row.stepSeconds
    return true
end)
X.ZeroCachedCenterXY = inferredEffect("ZeroCachedCenterXY", function(_, row)
    if not row.centerX then return end
    row.centerX, row.centerY = 0, 0
    return true
end)
X.ResetInputMode = inferredEffect("ResetInputMode", function(self, row)
    if not row.resetComposition or self ~= focused then return end
    input(self).composing = false
    return true
end)
X.TakeActor = inferredEffect("TakeActor", function(self, row)
    local actors, index = slots(self).actors, row.takeActorIndex
    if not index or not actors or not actors[index] then return end
    table.remove(actors, index)
    row.takeActorIndex = nil
    return true
end)
function X.IsDraggingThumb(self)
    local thumb = input(self).draggingThumb
    return thumb == self or (type(thumb) == "string" and thumb == H.widgetName(self))
end

-- Classic PaperDollFrame appends a mastery spell to the tooltip's existing lines.
function X.AddSpellByID(self, id)
    local name = _G.C_Spell.GetSpellName(id)
    if type(name) == "string" and name ~= "" then self:AddLine(name) end
end
-- The texture part a button's XML made (<NormalTexture file=.../>), and the part now, if any (nil: none made, nothing is made here).
function M.setPart(self, p, r) local t = slots(self); t.parts = t.parts or {}; t.parts[p] = r end
function M.getPart(self, p, initial) return part(self, p, initial and "default") end
function dependsOn(region, target, seen)
    if region == target then return true end
    local wr = W[region]
    if not wr or seen[region] then return false end
    local s9 = wr.s9
    local pts = s9 and s9.points
    if not pts or not pts[1] then return false end
    seen[region] = true
    for i = 1, #pts do
        local rel = pts[i].rel
        if type(rel) == "table" and dependsOn(rel, target, seen) then return true end
    end
    return false
end
local function hasCycle(rel, self)
    if rel == self then return true end
    local wr = W[rel]
    local s9 = wr and wr.s9
    local pts = s9 and s9.points
    if not pts or not pts[1] then return false end
    if #pts == 1 then
        local r1 = pts[1].rel
        if r1 == self then return true end
        if type(r1) ~= "table" then return false end
        local wr1 = W[r1]
        local s91 = wr1 and wr1.s9
        local p1 = s91 and s91.points
        if not p1 or not p1[1] then return false end
    end
    return dependsOn(rel, self, {})
end
local function pointOffset(v)
    if type(v) == "number" then return v end
    if v == nil then return 0 end
    local issec = rawget(_G, "issecretvalue")
    if issec and issec(v) then return v end
    return tonumber(v) or 0
end
-- An anchor can change the size, so the next frame lays out again.
local function relayout(self)
    local frames = rawget(self, "_frames8")
    if frames and frames.l9 then frames.sizeDirty = true end
    local w = W[self]
    if w then w.xmlPlaced = nil end
end
function X.SetPoint(self, point, a, b, c, d)
    record(self, "SetPoint", point, a, b, c, d)
    relayout(self)
    local rel, relPoint, x, y
    if type(a) == "number" or (rawget(_G, "issecretvalue") and _G.issecretvalue(a)) then x, y = a, b
    else
        rel = a
        if type(b) == "string" or (b == nil and d ~= nil) then relPoint, x, y = b, c, d else x, y = b, c end
    end
    if type(rel) == "string" then rel = rawget(_G, rel) end
    if rel == true then rel = nil end
    local side = SIDES[point] and point or (type(point) == "string" and point:upper())
    if not SIDES[side] then error(kindName(self) .. (point == nil and ':SetPoint(): Usage: ("point" [, region or nil] [, "relativePoint"] [, offsetX, offsetY]'
        or ":SetPoint(): Invalid region point " .. tostring(point)), 2) end
    point = side
    if type(relPoint) == "string" and not SIDES[relPoint] then
        local up = relPoint:upper()
        if not SIDES[up] then error(kindName(self) .. ":SetPoint(): Unknown region point " .. relPoint, 2) end
        relPoint = up
    end
    if rel == self then error("Action[SetPoint] failed because[Cannot anchor to itself]: attempted from: " .. kindName(self) .. ":SetPoint.", 2) end
    if type(rel) == "table" and hasCycle(rel, self) then
        error("Action[SetPoint] failed because[Cannot anchor to a region dependent on it]: attempted from: " .. kindName(self) .. ":SetPoint.", 2)
    end
    local pts = pointsOf(self)
    local entry = { point = point, rel = rel or parentOf(self), relPoint = relPoint or point, x = pointOffset(x), y = pointOffset(y) }
    for i = 1, #pts do if pts[i].point == point then pts[i] = entry; return end end
    pts[#pts + 1] = entry
end
-- Measured on both clients (CTSample points, #1108): the points come row by row from the top left, not in the order of the SetPoint calls.
local READING = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
local function pointAt(self, i)
    local points, frames = pointsOf(self), rawget(self, "_frames8")
    if #points < 2 or not (frames and frames.st and frames.st.level10) then return points[i] end
    for _, side in ipairs(READING) do
        for _, p in ipairs(points) do
            if p.point == side then
                i = i - 1
                if i == 0 then return p end
            end
        end
    end
end
function X.GetPoint(self, i)
    local p = pointAt(self, tonumber(i) or 1)
    if p then return p.point, p.rel, p.relPoint, p.x, p.y end
end
function X.GetPointByName(self, point)
    for _, p in ipairs(pointsOf(self)) do
        if p.point == point then return p.point, p.rel, p.relPoint, p.x, p.y end
    end
end
function X.ClearPoint(self, point)
    record(self, "ClearPoint", point)
    local points = pointsOf(self)
    for i, p in ipairs(points) do
        if p.point == point then table.remove(points, i); return end
    end
end
function X.GetNumPoints(self) return #pointsOf(self) end
function X.AdjustPointsOffset(self, dx, dy)
    record(self, "AdjustPointsOffset", dx, dy)
    for _, p in ipairs(pointsOf(self)) do
        if p.baseX == nil then p.baseX, p.baseY = p.x, p.y end
        p.x, p.y = p.x + dx, p.y + dy
    end
end
function X.ClearPointsOffset(self)
    record(self, "ClearPointsOffset")
    for _, p in ipairs(pointsOf(self)) do
        if p.baseX ~= nil then p.x, p.y, p.baseX, p.baseY = p.baseX, p.baseY, nil, nil end
    end
end
function X.ClearAllPoints(self)
    record(self, "ClearAllPoints")
    local w = W[self]
    local s9 = w and w.s9
    if s9 and s9.points and s9.points[1] then s9.points = {} end
end
function X.SetAllPoints(self, rel)
    record(self, "SetAllPoints", rel)
    relayout(self)
    if type(rel) == "string" then rel = rawget(_G, rel) end
    if type(rel) ~= "table" then rel = parentOf(self) end
    slots(self).points = { { point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 },
        { point = "BOTTOMRIGHT", rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
end
local placeOf = rectOf -- the rectangle that a getter answers
function X.GetLeft(self) local r = placeOf(self); if r then return r.l / effScale(self) end end
function X.GetRight(self) local r = placeOf(self); if r then return (r.l + r.w) / effScale(self) end end
function X.GetBottom(self) local r = placeOf(self); if r then return r.b / effScale(self) end end
function X.GetTop(self) local r = placeOf(self); if r then return (r.b + r.h) / effScale(self) end end
function X.GetCenter(self) local r = placeOf(self); if r then local s = effScale(self); return (r.l + r.w / 2) / s, (r.b + r.h / 2) / s end end
function X.IsRectValid(self) return rectOf(self) ~= nil end
function X.Intersects(self, region)
    local memo = {}
    local a, b = rectOf(self, 0, memo), rectOf(region, 0, memo)
    -- RectangleMixin:IntersectsRect includes touching edges. Both boxes use screen pixels.
    return a ~= nil and b ~= nil and a.l <= b.l + b.w and b.l <= a.l + a.w
        and a.b <= b.b + b.h and b.b <= a.b + a.h
end
function X.GetScaledRect(self)
    local r = rectOf(self)
    if r then return r.l, r.b, r.w, r.h end
end
local function includeBounds(memo, l, b, right, top, ...)
    for i = 1, select("#", ...) do
        local f = select(i, ...)
        local box = rawget(f, "shown") ~= false and rectOf(f, 0, memo)
        if box then
            l, b = math.min(l, box.l), math.min(b, box.b)
            right, top = math.max(right, box.l + box.w), math.max(top, box.b + box.h)
        end
    end
    return l, b, right, top
end
function X.GetBoundsRect(self)
    local memo = {}
    local r = rectOf(self, 0, memo)
    if not r then return 0, 0, 0, 0 end
    local l, b, right, top = includeBounds(memo, r.l, r.b, r.l + r.w, r.b + r.h, self:GetRegions())
    l, b, right, top = includeBounds(memo, l, b, right, top, self:GetChildren())
    local scale = effScale(self)
    return l / scale, b / scale, (right - l) / scale, (top - b) / scale
end
-- Forever documents resize to child bounds. Use the same shown-rectangle rule as GetBoundsRect.
function X.ResizeToBoundsRect(self)
    local l, b, right, top = includeBounds({}, math.huge, math.huge, -math.huge, -math.huge, self:GetChildren())
    if l ~= math.huge then
        local scale = effScale(self)
        self:SetSize((right - l) / scale, (top - b) / scale)
    end
end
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
-- holds the cursor: strata, level, stacking and creation order (M.framesAt; wiki: API GetMouseFoci,
-- Frame EnableMouse; unmeasured, chosen (gap W17), the real client also skips regions and mouse-disabled parents). IsMouseOver(top, bottom,
-- left, right) is true for a shown frame whose rectangle, grown by the offsets (wiki: API ScriptRegion IsMouseOver), holds the cursor,
-- whether or not it takes the mouse.
local cursor, frameList, stackSequence = {}, nil, 0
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
function M.setFrames(frames)
    frameList, focused, cursor, stackSequence = frames, nil, {}, 0
    if M.pointerSet then M.pointerSet(nil) end
end
-- StoreConfirmationFrame:Raise and ChatFrameUtil's edit box need front-to-back order.
-- Simulate peer stacking independently of explicit frame levels. A parent moves its whole
-- branch, preserving the order inside it. Collect only moved nodes, from leaf to root.
function X.Raise(self)
    record(self, "Raise")
    stackSequence = stackSequence + 1
    slots(self).stackOrder = stackSequence
end
function X.Lower(self)
    record(self, "Lower")
    stackSequence = stackSequence + 1
    slots(self).stackOrder = -stackSequence
end
-- SecureTemplates.lua passes a function attribute and supplies its frame argument explicitly.
function X.ExecuteAttribute(self, name, ...)
    local callback = self:GetAttribute(name)
    if type(callback) ~= "function" then return false end
    return pcall(callback, ...)
end
local function stackOf(frame)
    if stackSequence == 0 then return end
    local path
    for depth = 1, 30 do
        if not frame or not W[frame] then break end
        local rank = W[frame].s9 and W[frame].s9.stackOrder
        if rank then
            path = path or {}
            path[#path + 1] = rank
        end
        frame = parentOf(frame)
    end
    return path
end
function M.mouseFoci(includePassive)
    local x, y = cursorXY()
    return M.framesAt(frameList, x, y, includePassive)
end
function X.IsMouseOver(self, top, bottom, left, right)
    if not ctx.visible(self) then return false end
    local r = rectOf(self)
    local x, y = cursorXY()
    if not r then return false end
    return x >= r.l - (left or 0) and x <= r.l + r.w + (right or 0) and y >= r.b - (bottom or 0) and y <= r.b + r.h + (top or 0)
end
-- Test this frame first: Blizzard's micro buttons ask on every update, and the full search tests every frame in the client.
function X.IsMouseMotionFocus(self)
    local x, y = cursorXY()
    return M.framesAt({ self }, x, y)[1] == self and M.mouseFoci()[1] == self
end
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

-- Snapshot the row before OnDragStart can hide or recycle it.
function M.dragOrigin(frame)
    local r = rectOf(frame)
    if r then return r.l + r.w / 2, r.b + r.h / 2, effScale(frame) end
end

local STRATA = { WORLD = 1, BACKGROUND = 2, LOW = 3, MEDIUM = 4, HIGH = 5, DIALOG = 6, FULLSCREEN = 7, FULLSCREEN_DIALOG = 8, TOOLTIP = 9 }
function X.SetFrameStrata(self, strata)
    H.usage(self, type(strata) == "string" and (STRATA[strata:upper()] or strata:upper() == "PARENT" or strata:upper() == "BLIZZARD"), "SetFrameStrata", "strata")
    record(self, "SetFrameStrata", strata)
    slots(self).FrameStrata = { n = 1, strata }
end

-- StartMoving and StartSizing begin a drag, StopMovingOrSizing ends it (wiki: API Frame StartMoving, IsDragging).
-- A frame CreateFrame made starts out fixed. Stock frames may be movable in ways the census does not hold, so they are not judged.
function X.StartMoving(self)
    record(self, "StartMoving")
    if W[self] and W[self].createdAs and not self:IsMovable() then error("Frame:StartMoving(): Frame is not movable", 2) end
    slots(self).dragging = true
end
function X.StartSizing(self, ...)
    record(self, "StartSizing", ...)
    if W[self] and W[self].createdAs and not self:IsResizable() then error("Frame:StartSizing(): Frame is not resizable", 2) end
    slots(self).dragging = true
end
function X.StopMovingOrSizing(self) record(self, "StopMovingOrSizing"); slots(self).dragging = false end

-- ToolWindowOwnerMixin and TableInspector use window coordinates as anchor targets.
-- The window has its own method set and never creates an operating system window.
do
    local window = { StartMoving = X.StartMoving, StartSizing = X.StartSizing, StopMovingOrSizing = X.StopMovingOrSizing }
    function window:SetTitle(title) slots(self).title = title end
    function window:IsTopmost() return slots(self).topMost end
    function window:SetTopmost(value) slots(self).topMost = value == true end
    function window:SetFocus() slots(self).client.focusedWindow = self end
    function window:Close()
        local state = slots(self)
        if state.client.focusedWindow == self then state.client.focusedWindow = nil end
        X.StopMovingOrSizing(self)
        X.ClearAllPoints(self)
    end
    function window:SetPosition(x, y)
        X.SetPoint(self, "BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    end
    function window:GetPosition() return X.GetLeft(self), X.GetBottom(self) end
    function window:SetWindowSize(width, height)
        local state, region = slots(self), ws(self)
        region.w, region.h = math.max(state.minWidth or 0, width), math.max(state.minHeight or 0, height)
    end
    function window:SetMinSize(width, height)
        local state, region = slots(self), ws(self)
        state.minWidth, state.minHeight = width, height
        self:SetWindowSize(region.w or 0, region.h or 0)
    end
    function M.createWindow(client, popupStyle, topMost)
        local object = setmetatable({}, { __index = window })
        local state = slots(object)
        state.client, state.popupStyle = client, popupStyle ~= false
        object:SetTopmost(topMost)
        object:SetPosition(0, 0)
        return object
    end
end

function X.IsDragging(self) return slots(self).dragging and true or false end
function X.SetMovable(self, on) record(self, "SetMovable", on); slots(self).movable = on and true or false end
function X.IsMovable(self) return slots(self).movable and true or false end
local function buttonSet(...)
    local set = {}
    for i = 1, select("#", ...) do
        local tok = select(i, ...)
        if type(tok) == "string" then set[tok:lower()] = true end
    end
    return set
end
-- The all-events marker cannot collide with event names or imply explicit registration.
M.ALL_EVENTS = {}
function X.RegisterAllEvents(self)
    local events = rawget(self, "events")
    if not events then events = {}; rawset(self, "events", events) end
    events[M.ALL_EVENTS] = true
    local frames = rawget(self, "_frames8")
    if frames and H.noteEventFrame then H.noteEventFrame(frames, self) end
end
M.registerAllEvents = X.RegisterAllEvents
function X.RegisterForClicks(self, ...)
    record(self, "RegisterForClicks", ...)
    slots(self).registeredClicks = buttonSet(...)
end
function X.RegisterForDrag(self, ...)
    record(self, "RegisterForDrag", ...)
    slots(self).registeredDrags = buttonSet(...)
end
-- DropdownButton registers down and up separately. MapCanvasPin clears old pass-through buttons on reuse.
function X.RegisterForMouse(self, ...)
    record(self, "RegisterForMouse", ...)
    slots(self).registeredMouse = buttonSet(...)
end
function M._mouseRegistered(self, button, phase)
    local reg = slots(self).registeredMouse
    return not reg or reg["any" .. phase] or reg[tostring(button):lower() .. phase] or false
end
-- SimpleButton scripted mouse events are separate from Button:Click.
-- Only Forever declares them. No cursor, hardware input or secure action.
local function scriptedMouse(k)
    local down = k == "MouseDown"
    return function(self, button)
        record(self,k,button)
        button = button or "LeftButton"
        if M._mouseRegistered(self,button,down and "down" or "up") then
            if down then runScript(self,"OnMouseDown",button)
            else runScript(self,"OnMouseUp",button,true) end
        end
    end
end
function X.InterceptStartDrag(self, delegate)
    local capture = rawget(self, "_frames8").dragCapture
    return capture and capture:transfer(self, delegate) or false
end
function X.AbortDrag(self)
    local capture = rawget(self, "_frames8").dragCapture
    if capture then capture:abort(self) end
end
local function scriptedFocus(event)
    return function(self, motion)
        if X.HasAnyForbiddenAspects(self, Enum.ForbiddenAspect.ScriptedInput) then
            error("Scripted input is forbidden", 2)
        end
        runScript(self, event, motion == nil or motion)
    end
end
local mouseMethods = {MouseDown=scriptedMouse("MouseDown"), MouseUp=scriptedMouse("MouseUp"),
    FocusEnter=scriptedFocus("OnEnter"), FocusExit=scriptedFocus("OnLeave")}
local function implementation(frames,k)
    if frames.returns and frames.returns[k] and mouseMethods[k] then return mouseMethods[k] end
    return X[k]
end
function X.SetPassThroughButtons(self, ...)
    record(self, "SetPassThroughButtons", ...)
    slots(self).passThrough = buttonSet(...)
end
function X.ShouldButtonPassThrough(self, button)
    local pass = slots(self).passThrough
    return pass and pass[tostring(button):lower()] or false
end
M._passThrough = X.ShouldButtonPassThrough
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
function X.ClearScripts(self)
    record(self, "ClearScripts")
    for event in pairs(self.scripts) do self.scripts[event] = H.eventScript(self, event, nil) end
    self.hooks = {}
end
function X.SetParentKey(self, key, clearOtherKeys)
    local p = parentOf(self)
    if type(p) ~= "table" or type(key) ~= "string" then return end
    if clearOtherKeys then
        for name, child in pairs(p) do
            if child == self and type(name) == "string" then rawset(p, name, nil) end
        end
    end
    slots(self).parentKey = key
    rawset(p, key, self)
end
function X.GetParentKey(self)
    local k = slots(self).parentKey
    local p = parentOf(self)
    if k and p and rawget(p, k) == self then return k end
    if type(p) == "table" then for key, v in pairs(p) do if v == self and type(key) == "string" then return key end end end
    return nil
end
function X.ClearParentKey(self)
    record(self, "ClearParentKey")
    local p, key = parentOf(self), X.GetParentKey(self)
    if key then rawset(p, key, nil) end
    slots(self).parentKey = nil
end
-- Object security (Blizzard_APIDocumentationGenerated SimpleFrameScriptObject, SimpleScriptRegion): a frame is forbidden once the
-- game's own code forbade it (AddForbiddenAspects with an aspect, SetForbidden(true)); an addon's frame never is. A forbidden
-- frame restricts anchoring, and CanBeAccessedInContext is false only for tainted code that meets a forbidden or restricted
-- object. Secret offsets belong to the anchor and disappear when it is replaced or cleared.
local function forbidden(self)
    local s = slots(self)
    return (s.forbiddenAspects and s.forbiddenAspects ~= 0) or (s["Forbidden!"] and s["Forbidden!"][1]) and true or false
end
function X.AddForbiddenAspects(self, aspects)
    record(self, "AddForbiddenAspects", aspects)
    local s, mask = slots(self), tonumber(aspects) or 0
    -- ForbiddenAspect.SetToDefaults is implied by every other aspect.
    if mask ~= 0 then s.forbiddenAspects = bit.bor(s.forbiddenAspects or 0, mask, 1) end
end
function X.HasAnyForbiddenAspects(self, mask)
    if mask == nil then return forbidden(self) end
    return bit.band(X.GetForbiddenAspects(self), mask) ~= 0
end
function X.IsAnchoringSecret(self)
    if _G.issecretvalue then
        for _, p in ipairs(pointsOf(self)) do
            if _G.issecretvalue(p.x) or _G.issecretvalue(p.y) then return true end
        end
    end
    return false
end
function X.GetObjectTable(self) return self end
function X.GetInheritableForbiddenAspects(self, path)
    -- ForbiddenAspectConstants: hierarchy inherits both execution flags and input propagation, layout only layout execution.
    return bit.band(X.GetForbiddenAspects(self), path == 0 and 44 or path == 1 and 8 or 0)
end
function X.GetAccessRestrictions(self) return slots(self).restrictions or 0 end
function X.AddAccessRestrictions(self, mask)
    record(self, "AddAccessRestrictions", mask)
    slots(self).restrictions = bit.bor(X.GetAccessRestrictions(self), mask)
end
function X.HasAnyAccessRestrictions(self, mask)
    return bit.band(X.GetAccessRestrictions(self), mask or -1) ~= 0
end
function X.HasAccessConstraints(self) return forbidden(self) or X.HasAnyAccessRestrictions(self) end
function X.AddSecretAspect(self, mask)
    record(self, "AddSecretAspect", mask)
    local s = slots(self)
    s.secretAspects = bit.bor(s.secretAspects or 0, mask)
end
function X.HasSecretAspect(self, mask) return bit.band(slots(self).secretAspects or 0, mask) ~= 0 end
function X.HasAnySecretAspect(self) return X.HasSecretAspect(self, -1) or X.IsAnchoringSecret(self) end

function X.SetDrawLayerEnabled(self, layer, enabled)
    record(self, "SetDrawLayerEnabled", layer, enabled)
    slots(self)["layer:" .. layer] = not not enabled
end
function X.EnableDrawLayer(self, layer)
    record(self, "EnableDrawLayer", layer)
    slots(self)["layer:" .. layer] = true
end
function X.DisableDrawLayer(self, layer)
    record(self, "DisableDrawLayer", layer)
    slots(self)["layer:" .. layer] = false
end
function X.IsDrawLayerEnabled(self, layer) return slots(self)["layer:" .. layer] ~= false end
function X.GetEffectivelyFlattensRenderLayers(self)
    local seen = {}
    while type(self) == "table" and not seen[self] do
        seen[self] = true
        local v = slots(self).FlattensRenderLayers
        if v and v[1] then return true end
        self = parentOf(self)
    end
    return false
end

local function addRole(tags, name)
    for _, tag in ipairs(tags) do if tag == name then return end end
    tags[#tags + 1] = name
end
function X.SetRolesets(self, names)
    record(self, "SetRolesets", names)
    local tags = {}
    for name in (names or ""):gmatch("[^,%s]+") do addRole(tags, name) end
    slots(self).roles = tags
end
function X.AddRoleset(self, name)
    record(self, "AddRoleset", name)
    local s = slots(self)
    s.roles = s.roles or {}
    addRole(s.roles, name)
end
function X.RemoveRoleset(self, name)
    record(self, "RemoveRoleset", name)
    local tags = slots(self).roles or {}
    for i, tag in ipairs(tags) do if tag == name then table.remove(tags, i); return end end
end
function X.GetRolesetNames(self)
    local tags = slots(self).roles
    return tags and #tags > 0 and { unpack(tags) } or { "roleless" }
end
function X.IsRolesetFiltered(self)
    local frames = rawget(self, "_frames8")
    return frames and frames.rolesetFilter and frames.rolesetFilter(self) or false
end

function X.GetForbiddenAspects(self) return slots(self).forbiddenAspects or 0 end
function X.IsForbidden(self) return forbidden(self) and true or false end
X.HasSecretValues = X.IsAnchoringSecret
function X.IsAnchoringRestricted(self) return forbidden(self) and true or false end
function X.CanBeAccessedInContext(self)
    local tainted = type(rawget(_G, "issecure")) == "function" and not _G.issecure()
    if not tainted then return true end
    if forbidden(self) then return false end
    return not (X.HasAnyAccessRestrictions(self, 1) and _G.C_Secrets and _G.C_Secrets.ShouldAurasBeSecret())
end
function X.CanChangeAttribute(self)
    local inCombat = type(rawget(_G, "InCombatLockdown")) == "function" and _G.InCombatLockdown()
    return not (type(self) == "table" and self.protected and inCombat)
end
function X.GetDebugName(self) return H.widgetName(self) or tostring(rawget(self, "kind") or "Frame") end
function X.CollapsesLayout(self)
    local flag = slots(self)["CollapsesLayout!"]
    return flag and flag[1] or false
end
function X.IsCollapsed(self) local v = slots(self).Collapsed; return v and v[1] and true or false end

-- Text
-- FriendsFrame checks message byte counts against the field capacity before assigning text.
function X.GetFieldSize(self) return (input(self).fieldSizes or {})[H.widgetName(self)] or (kindOf(self) == "fontstring" and 8191 or 0) end
function X.HasText(self) return (rawget(self, "text") or "") ~= "" end
function X.GetDisplayText(self)
    local text = tostring(rawget(self, "text") or "")
    if self:IsPassword() then text = string.rep("*", letters(text)) end
    local limit = self:GetVisibleTextByteLimit()
    if limit and limit > 0 and #text > limit then
        while limit > 0 and text:byte(limit + 1) >= 128 and text:byte(limit + 1) < 192 do limit = limit - 1 end
        text = text:sub(1, limit)
    end
    return text
end
-- SimpleHTML content consumed by CreditsFrame and NarrationHTML. Paragraphs and headings only.
function X.GetTextData(self)
    local nodes, source = {}, rawget(self, "text") or ""
    local function add(kind, attrs, text)
        local align = attrs:upper():match([[ALIGN%s*=%s*["']?(%a+)]]) or "LEFT"
        text = text:gsub("<[Bb][Rr]%s*/?>", "\n"):gsub("<[^>]*>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&")
        nodes[#nodes + 1] = { type = kind:upper(), text = text, align = align }
    end
    for kind, attrs, text in source:gmatch("<([PpHh][123]?)([^>]*)>(.-)</%1>") do
        if #kind == 2 or kind:lower() == "p" then add(kind, attrs, text) end
    end
    if #nodes == 0 and source ~= "" then add("P", "", source) end
    return nodes
end
-- ScrollingMessageFrame uses byte offsets and local rectangles. Share the
-- fixed cell approximation with GetStringWidth, without treating color tags
-- or UTF-8 continuation bytes as extra glyphs.
local function textRows(self)
    local s = tostring(rawget(self, "text") or "")
    local size = fontSize(self)
    if s == "" or size <= 0 then return end
    local width, height = self:GetWidth(), self:GetHeight()
    local cell = size/2
    local limit = width > 0 and wraps(self) and math.max(1,math.floor(width/cell)) or math.huge
    local row, rows, i = {}, {}, 1
    local function finish(after)
        row.after = after
        rows[#rows+1] = row
        row = {}
    end
    while i <= #s do
        local c = s:sub(i,i)
        local colorEnd = c == "|" and select(2, s:find("^"..NAMED_COLOR,i))
        if c == "\n" then
            finish(i)
            i = i+1
        elseif c == "|" and s:find("^|c%x%x%x%x%x%x%x%x",i) then i = i+10
        elseif colorEnd then i = colorEnd+1
        elseif c == "|" and s:sub(i,i+1) == "|r" then i = i+2
        else
            if #row >= limit then finish(i) end
            row[#row+1] = i
            i = i+1
            while s:byte(i) and s:byte(i) >= 128 and s:byte(i) < 192 do i = i+1 end
        end
    end
    finish(i)
    local horizontal, vertical = self:GetJustifyH(), self:GetJustifyV()
    local spacing = self:GetSpacing() or 0
    local pitch = size + spacing
    local slack = math.max(0,height-(#rows*pitch-spacing))
    local bottom = vertical == "TOP" and slack or vertical == "BOTTOM" and 0 or slack/2
    for j,r in ipairs(rows) do
        local extra = math.max(0,width-#r*cell)
        r.left = horizontal == "LEFT" and 0 or horizontal == "RIGHT" and extra or extra/2
        r.bottom = bottom + (#rows-j)*pitch
    end
    return rows,cell,size
end
function X.CalculateScreenAreaFromCharacterSpan(self,first,after)
    local rows,cell,size = textRows(self)
    if not rows or first >= after then return end
    local rects = {}
    for _,r in ipairs(rows) do
        local start,stop
        for j,byte in ipairs(r) do
            if byte >= after then break end
            if byte >= first then start,stop = start or j,j end
        end
        if start then
            rects[#rects+1] = {left=r.left+(start-1)*cell,bottom=r.bottom,width=(stop-start+1)*cell,height=size}
        end
    end
    if #rects > 0 then return rects end
end
function X.FindCharacterIndexAtCoordinate(self,x,y)
    local rows,cell,size = textRows(self)
    if not rows then return end
    local left,bottom = self:GetLeft(),self:GetBottom()
    if not left or not bottom then return end
    x,y = x-left,y-bottom
    local closest,distance
    for _,r in ipairs(rows) do
        local d = math.abs(y-r.bottom-size/2)
        if not distance or d < distance then closest,distance = r,d end
    end
    local col = (x-closest.left)/cell
    local offset = math.max(0,math.floor(col+.5))
    return closest[offset+1] or closest.after, distance <= size/2 and col >= 0 and col <= #closest
end
function X.GetTextWidth(self) return unbounded(self) end
function X.GetUnboundedStringWidth(self) return unbounded(self) end
X.GetStringWidth = X.GetUnboundedStringWidth
X.GetWrappedWidth = boundedWidth
function X.GetUnboundedStringWidthForText(self, text)
    return unbounded(self, tostring(text or ""))
end
function X.CopyFontObject(self, other)
    record(self, "CopyFontObject", other)
    local frames = rawget(self, "_frames8")
    if frames and frames.copyFontObject then frames.copyFontObject(self, other) end
end
-- EditBox offsets count bytes. Keep insertions on UTF-8 boundaries.
local function byteOffset(text, pos)
    pos = math.max(0, math.min(#text, math.floor(tonumber(pos) or 0)))
    while pos > 0 and text:sub(pos + 1, pos + 1):match("[\128-\191]") do pos = pos - 1 end
    return pos
end
-- ColorManager.GetFormattedStringForItemQuality uses |cnIQ<number>:.
-- Cache resolved RGB triples separately from the source text and base color.
function X.OnColorsUpdated(self)
    local frames = rawget(self, "_frames8")
    local st = frames and frames.st
    if not st then return end
    local text, colors, named = rawget(self, "text")
    if type(text) == "string" and text:find("|cn", 1, true) then
        for tag in text:gsub("||", " "):gmatch("|cn([%w_]+):") do
            local quality = tonumber(tag:match("^IQ(%d+)$"))
            local rgb = quality and st.itemQualityRGB and st.itemQualityRGB(quality)
            if rgb then
                colors = colors or {}
                colors[quality] = { rgb[1], rgb[2], rgb[3] }
            elseif not quality and st.uiColor then
                local c = st.uiColor(tag)
                if c then
                    named = named or {}
                    named[tag] = { c.r, c.g, c.b }
                end
            end
        end
    end
    if colors or W[self] and W[self].itemTextColors then ws(self).itemTextColors = colors end
    if named or W[self] and W[self].namedTextColors then ws(self).namedTextColors = named end
end
local function textColors(frames, font, key)
    assert(kindOf(font) == "fontstring" and rawget(font, "_frames8") == frames, "expected a FontString from this client")
    local result = {}
    for tag, rgb in pairs(ws(font)[key] or {}) do
        result[tag] = { rgb[1], rgb[2], rgb[3] }
    end
    return result
end
function M.itemTextColors(frames, font)
    assert(frames.surface.client == "forever", "itemTextColors needs Forever")
    return textColors(frames, font, "itemTextColors")
end
function M.namedTextColors(frames, font)
    return textColors(frames, font, "namedTextColors")
end
-- Button:SetText makes the label a button has none of yet, so GetFontString() answers it afterwards.
local function newLabel(self)
    local frames = rawget(self, "_frames8")
    if not frames then return end
    local label = H.makeRegion(frames, self, nil, "FontString")
    W[label].needsFont = nil -- SetText on a button without a font raises nothing
    local font = slots(self).NormalFontObject
    if font and font[1] then label:SetFontObject(font[1]) end
    label:SetPoint("CENTER")
    self:SetFontString(label)
    return label
end
-- Letters an edit box keeps (SetMaxLetters counts characters; 0 is no limit).
local function limited(self, v, used)
    local limit = slots(self).MaxLetters
    limit = limit and tonumber(limit[1]) or 0
    if limit <= 0 or type(v) ~= "string" and type(v) ~= "number" then return v end
    local out, n = {}, used or 0
    for ch in tostring(v):gmatch("[^\128-\191][\128-\191]*") do
        n = n + 1
        if n > limit then break end
        out[#out + 1] = ch
    end
    return table.concat(out)
end
-- Measured on both clients (CTProbeWidgets, gap W23): OnTextChanged waits for the next frame and a visible box, and several changes send
-- one event. Its second value is false after SetText and true after Insert.
-- ctx.type reports its own changes.
function textChanged(self, before, inserted)
    local t, frames = slots(self), rawget(self, "_frames8")
    if t.typing or tostring(rawget(self, "text") or "") == before then return end
    t.textInserted = inserted or nil
    if t.textDirty then return end
    if t.textNow then return runScript(self, "OnTextChanged", false) end
    if not frames then return end
    frames.textDirty = frames.textDirty or {}
    t.textDirty = true
    table.insert(frames.textDirty, self)
end
-- Stock dialogs whose models react to SetText at once, before a test moves the clock (chosen, gap W23).
function H.textNow(box) slots(box).textNow = true end
function H.textInserted(box) return slots(box).textInserted == true end
function H.takeChangedText(frames, visible)
    local due, wait = {}, {}
    for _, box in ipairs(frames.textDirty or {}) do
        local shown = visible(box)
        if shown then slots(box).textDirty = nil end
        table.insert(shown and due or wait, box)
    end
    frames.textDirty = wait[1] and wait or nil
    return due
end
-- Measured on both clients (CTProbe session of 2026-12-24, #1074): the text region of an edit box gets the text of SetText in the next
-- frame, and never in a box without a size. A hidden box waits until it is shown (chosen, gap W23).
function H.drawBoxText(boxes, visible)
    for _, box in ipairs(boxes) do
        local label, text = W[box].editBoxLabel, rawget(box, "text")
        if text ~= nil and rawget(label, "text") ~= text and visible(box) and box:GetWidth() > 0 and box:GetHeight() > 0 then
            rawset(label, "text", text)
        end
    end
end
function X.SetText(self, v)
    if type(v) == "number" and level10(self) then v = tostring(v) end -- GetText answers a text (measured on Forever 1.60.1.71619, #1108)
    if W[self] and W[self].buttonLabel then return W[self].buttonLabel:SetText(v) end
    local kind = kindOf(self)
    if (kind == "button" or kind == "checkbutton") and v ~= nil and v ~= "" then
        local label = newLabel(self)
        if label then return label:SetText(v) end
    end
    local before = kind == "editbox" and tostring(self.text or "")
    local setText = before and tostring(v or "") ~= before
    if before then
        v = limited(self, v)
        if self:IsNumeric() and tostring(v or ""):find("%D") then v = "" end -- measured: a numeric box drops the whole text (gap W23)
    end
    if kind == "fontstring" and v ~= nil and v ~= "" and W[self].needsFont and not W[self].font then
        local object = slots(self).FontObject
        if not (object and object[1]) then error("FontString:SetText(): Font not set", 2) end
    end
    self.text = v
    if kind == "fontstring" then X.OnColorsUpdated(self) end
    if kind == "editbox" then
        local t = slots(self)
        t.selection, t.cursor = nil, #tostring(v or "")
        textChanged(self, before)
        if setText and not t.typing then runScript(self, "OnTextSet") end -- measured: at once, also on a hidden box (gap W23)
    end
end
-- A frame passes between SetText and the player's next key, so a change that waits is reported before the first typed letter.
function M.setTyping(self, on)
    local t, frames = slots(self), rawget(self, "_frames8")
    local list = on and t.textDirty and frames and frames.textDirty
    if list then
        t.textDirty = nil
        for i = #list, 1, -1 do if list[i] == self then table.remove(list, i) end end
        runScript(self, "OnTextChanged", t.textInserted == true)
    end
    t.typing = on or nil
end
-- SimpleEditBoxAPI. GetHistoryLines is the capacity, independent of the stored lines.
local function trimHistory(t)
    t.recall, t.draft = nil, nil
    while t.history and #t.history > t.limit do table.remove(t.history, 1) end
end
function X.SetHistoryLines(self, n)
    record(self, "SetHistoryLines", n)
    local t = slots(self)
    t.limit = math.max(0, math.floor(n))
    trimHistory(t)
end
function X.GetHistoryLines(self) return slots(self).limit or 0 end
function X.ClearHistory(self)
    record(self, "ClearHistory")
    local t = slots(self)
    t.history, t.recall, t.draft = nil, nil, nil
end
function X.AddHistoryLine(self, line)
    record(self, "AddHistoryLine", line)
    local t = slots(self)
    if not t.limit or t.limit == 0 then return end
    t.history = t.history or {}
    table.insert(t.history, line)
    trimHistory(t)
end
function M.historyKey(self, key, alt)
    if self ~= focused or (key ~= "UP" and key ~= "DOWN") then return end
    local t = slots(self)
    if not t.history or #t.history == 0 or (self:GetAltArrowKeyMode() and not alt) then return end
    if not t.recall then
        if key == "DOWN" then return end
        t.draft = self:GetText() or ""
        t.recall = #t.history
    elseif key == "UP" then
        t.recall = math.max(1, t.recall - 1)
    else
        t.recall = t.recall + 1
    end
    local line = t.history[t.recall]
    X.SetText(self, line or t.draft)
    if not line then t.recall, t.draft = nil, nil end
end
function X.GetCursorPosition(self) return slots(self).cursor or 0 end
function X.SetCursorPosition(self, pos)
    record(self, "SetCursorPosition", pos)
    local t = slots(self)
    t.selection, t.cursor = nil, byteOffset(tostring(rawget(self, "text") or ""), pos)
end
function X.ClearHighlightText(self)
    record(self, "ClearHighlightText")
    slots(self).selection = nil
end
function X.HighlightText(self, first, last)
    record(self, "HighlightText", first, last)
    local text = tostring(rawget(self, "text") or "")
    first = byteOffset(text, first)
    last = byteOffset(text, (last == nil or last == -1) and #text or last)
    slots(self).selection = first < last and { first, last } or nil
end
function X.GetUTF8CursorPosition(self)
    return letters(tostring(rawget(self, "text") or ""):sub(1, self:GetCursorPosition()))
end
function X.GetLineHeight(self)
    if W[self] and W[self].needsFont and not W[self].font and not slots(self).FontObject then return 0 end
    return fontSize(self)
end
function X.GetStringHeight(self) return lineCount(self) * fontSize(self) end
function X.GetNumLetters(self) return letters(textOf(self)) end
-- The game keeps the count of a wrapped text after SetWordWrap(false) (#1234; fake_recorded.lua has the same rule for recorded sizes).
-- Not measured (gap W7): when it counts again. Here a new text, font size or width does it.
local function drawn(self) return table.concat({ tostring(rawText(self)), fontSize(self), W[self] and W[self].w or 0 }, "\1") end
function X.SetWordWrap(self, v)
    record(self, "SetWordWrap", v)
    local on, t = v ~= false and v ~= nil, slots(self)
    local lines = not on and wraps(self) and level10(self) and lineCount(self) or 0
    if on then t.keptLines = nil elseif lines > 1 then t.keptLines = { lines = lines, of = drawn(self) } end
    t.WordWrap = { on }
end
function X.GetNumLines(self)
    local kept = slots(self).keptLines
    return kept and kept.of == drawn(self) and kept.lines or lineCount(self)
end
function X.IsTruncated(self)
    local width = W[self] and W[self].w or 0
    return width > 0 and not wraps(self) and unbounded(self) > width
end
function X.SetFormattedText(self, fmt, ...)
    record(self, "SetFormattedText", fmt, ...)
    local parts, args, secret = self._frames8 and self._frames8.st and self._frames8.st.secretParts, { ... }, false
    for i = 1, parts and select("#", ...) or 0 do
        local row = parts.secrets[args[i]]
        if row then args[i], secret = row.value, true end
    end
    local ok, s = pcall(string.format, fmt, unpack(args, 1, select("#", ...)))
    s = ok and s or tostring(fmt)
    X.SetText(self, secret and parts.hide(s) or s)
end
function X.ClearText(self) record(self, "ClearText"); X.SetText(self, nil) end
function X.Insert(self, s)
    record(self, "Insert", s)
    local text = tostring(rawget(self, "text") or "")
    if kindOf(self) ~= "editbox" then self.text = text .. tostring(s); return end
    local t = slots(self)
    local first, last = t.cursor or 0, t.cursor or 0
    if t.selection then first, last = unpack(t.selection) end
    local head, tail = text:sub(1, first), text:sub(last + 1)
    s = limited(self, tostring(s), letters(head .. tail)) -- a full box takes no more and keeps what follows the cursor: chosen (gap W23)
    self.text = head .. s .. tail
    t.selection, t.cursor = nil, math.min(first + #s, #self.text)
    textChanged(self, text, true)
end
function X.SetNumber(self, n) record(self, "SetNumber", n); X.SetText(self, tostring(n)) end
function X.GetNumber(self)
    local text = rawget(self, "text")
    -- The game reads the number that the text starts with: "12abc" gives 12 (measured on Forever 1.60.1.71619, #1108).
    return tonumber(text) or level10(self) and tonumber(tostring(text or ""):match("^%s*[+-]?%d+")) or 0
end
-- SimpleMessageFrameAPI and UIErrorsMixin. The sixth argument identifies a message.
function X.AddMessage(self, text, r, g, b, alpha, id)
    record(self, "AddMessage", text, r, g, b, alpha, id)
    local t = slots(self)
    t.messages = t.messages or {}
    local msg = { text = text, r = r, g = g, b = b, alpha = alpha, id = id }
    t.messages[#t.messages + 1] = msg
    if id then
        msg.start = GetTime and GetTime()
        msg.font = H.makeRegion(rawget(self, "_frames8"), self, nil, "FontString")
        msg.font:SetText(text)
        msg.font:SetTextColor(r or 1, g or 1, b or 1, alpha or 1)
    end
end
local function messageByID(self, id)
    local messages = slots(self).messages or {}
    for i = #messages, 1, -1 do
        local msg = messages[i]
        if msg.id == id and msg.font then
            if not msg.start or not self:GetFading() or GetTime() - msg.start < self:GetTimeVisible() + self:GetFadeDuration() then
                return msg
            end
            msg.font:Hide()
            table.remove(messages, i)
        end
    end
end
function X.GetFontStringByID(self, id)
    local msg = messageByID(self, id)
    if msg then return msg.font end
end
function X.ResetMessageFadeByID(self, id)
    record(self, "ResetMessageFadeByID", id)
    local msg = messageByID(self, id)
    if msg and GetTime then msg.start = GetTime() end
end
function X.HasMessageByID(self, id) return X.GetFontStringByID(self, id) ~= nil end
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
function X.RegisterEvent(self, ev)
    record(self, "RegisterEvent", ev)
    eventsOf(self)[ev] = true
    local frames = rawget(self, "_frames8")
    if frames and H.noteEventFrame then H.noteEventFrame(frames, self) end
    return true
end
function X.RegisterUnitEvent(self, ev, ...)
    record(self, "RegisterUnitEvent", ev, ...)
    eventsOf(self)[ev] = true
    local frames = rawget(self, "_frames8")
    if frames and H.noteEventFrame then H.noteEventFrame(frames, self) end
    return true
end
-- Store the callback in the existing registration slot, so unregistration
-- and unit filtering use the same path as a normal frame event.
local function registerCallback(self, ev, cb, unit, ...)
    if type(cb) ~= "function" then error("frame event callback required", 3) end
    if unit then self:RegisterUnitEvent(ev, ...) else self:RegisterEvent(ev) end
    local events = eventsOf(self)
    events[events[ev] and ev or ev:upper()] = cb
    return true
end
function X.RegisterEventCallback(self, ev, cb) return registerCallback(self, ev, cb, false) end
function X.RegisterUnitEventCallback(self, ev, cb, ...) return registerCallback(self, ev, cb, true, ...) end
function X.UnregisterEvent(self, ev) record(self, "UnregisterEvent", ev); eventsOf(self)[ev] = nil; return true end
function X.UnregisterAllEvents(self) record(self, "UnregisterAllEvents"); rawset(self, "events", {}) end
function X.IsEventRegistered(self, ev)
    if ev == nil then error("Usage: IsEventRegistered(event)", 2) end
    return eventsOf(self)[ev] and true or false
end

-- Textures (wiki: API Texture SetTexCoord, GetTexCoord, SetAtlas, GetAtlas, AddMaskTexture)
function X.SetTexCoord(self, a, b, c, d, e, f, g, h)
    record(self, "SetTexCoord", a, b, c, d, e, f, g, h)
    if e ~= nil then slots(self).texCoord = { a, b, c, d, e, f, g, h }
    else slots(self).texCoord = { a, c, a, d, b, c, b, d } end -- left, right, top, bottom: UL, LL, UR, LR
end
function X.ResetTexCoord(self)
    record(self, "ResetTexCoord")
    slots(self).texCoord = nil
end
-- SimpleTextureBaseAPI returns a vector pivot. W23 on both clients shows the same result for Line.
-- Font strings and cooldowns only return radians.
local function isTexture(self)
    local kind = kindOf(self)
    return kind == "texture" or kind == "masktexture"
end
function X.SetRotation(self, radians, ...)
    record(self, "SetRotation", radians, ...)
    local point = isTexture(self) and ...
    slots(self).Rotation = { radians, point and point.x or .5, point and point.y or .5 }
end
function X.GetRotation(self)
    local r = slots(self).Rotation
    local angle = r and r[1] or 0
    if isTexture(self) or kindOf(self) == "line" then
        return angle, _G.CreateVector2D(r and r[2] or .5, r and r[3] or .5)
    end
    return angle
end
function X.DesaturateHierarchy(self, amount)
    record(self, "DesaturateHierarchy", amount)
    local seen = {}
    local function visit(frame)
        if seen[frame] then return end
        seen[frame] = true
        for _, region in ipairs({frame:GetRegions()}) do
            if isTexture(region) then region:SetDesaturation(amount) end
        end
        for _, child in ipairs({frame:GetChildren()}) do visit(child) end
    end
    visit(self)
end
-- SimpleFrameAPI and AnimaDiversionConnectionMixin.Setup rotate the frame's textures about a normalized point.
function X.RotateTextures(self, radians, ...)
    record(self, "RotateTextures", radians, ...)
    local x, y = ...
    for _, region in ipairs({ self:GetRegions() }) do
        if isTexture(region) then slots(region).Rotation = { radians, x or .5, y or .5 } end
    end
end
function X.GetTexCoord(self)
    local t = slots(self).texCoord or { 0, 0, 0, 1, 1, 0, 1, 1 }
    return unpack(t, 1, 8)
end
function X.SetAtlas(self, atlas, ...) record(self, "SetAtlas", atlas, ...); slots(self).atlas = atlas; if W[self] then W[self].picture = nil; H.paintOver(self) end; slots(self).atlasArgs = pack(...) end
function X.GetAtlas(self) return slots(self).atlas end
-- A clear can affect multiple getter slots or a hand-written setter.
local function clearSlots(method, ...)
    local keys = {...}
    X[method] = function(self)
        record(self, method)
        local state = slots(self)
        for _, key in ipairs(keys) do state[key] = nil end
    end
end
clearSlots("ClearTextureSlice", "TextureSliceMargins", "TextureSliceMode")
clearSlots("ClearRadialProgressBar", "RadialProgressBarStartOffset", "RadialProgressBarEndOffset",
    "RadialProgressBarFeather", "RadialProgressBarPercent", "RadialProgressBarReverse")
clearSlots("ClearSVG", "SVG!")
clearSlots("ClearVertexOffsets", "VertexOffsets")
clearSlots("ClearFog", "FogNear", "FogFar", "FogColor")
-- SimpleVectorGraphicsAPI tracks the SVG asset. Resolve known file paths through
-- the existing offline asset provider and keep the last successful assignment.
local vectorGraphics = { ClearSVG = X.ClearSVG }
function vectorGraphics.SetSVG(self, path)
    record(self, "SetSVG", path)
    if type(path) ~= "string" or (_G.issecretvalue and _G.issecretvalue(path)) or not path:lower():match("%.svg$") then
        return false
    end
    local id = _G.GetFileIDFromPath(path)
    if not id then return false end
    slots(self)["SVG!"] = { id }
    return true
end
function vectorGraphics.HasSVG(self) return slots(self)["SVG!"] ~= nil end
function vectorGraphics.GetSVGFileID(self)
    local svg = slots(self)["SVG!"]
    return svg and svg[1] or 0
end
M.vectorGraphics = vectorGraphics
function X.SetVertexOffset(self, index, x, y)
    record(self, "SetVertexOffset", index, x, y)
    local t = slots(self)
    t.VertexOffsets = t.VertexOffsets or {}
    t.VertexOffsets[index] = { x, y }
end
function X.IsBlockingLoadRequested(self)
    local flag = slots(self)["BlockingLoadsRequested!"]
    return flag and flag[1] or false
end
function X.GetVertexOffset(self, index)
    local p = (slots(self).VertexOffsets or {})[index]
    return p and p[1] or 0, p and p[2] or 0
end
function X.HasAlphaGradient(self) return slots(self).AlphaGradient ~= nil end

-- SimpleStatusBarAPI defines exponential ease-out. The rate and snap threshold are approximations.
function X.GetInterpolatedValue(self)
    local s = ws(self)
    if s.ease then
        local weight = math.exp(-10 * (_G.GetTime() - s.ease.start))
        if weight > 0.0001 then return s.value + (s.ease.from - s.value) * weight end
        s.ease = nil
    end
    local frames = rawget(self, "_frames8")
    if s.value == nil and frames and frames.st and frames.st.level10 then return s.lo or 0 end -- as GetValue answers (#1108)
    return s.value or 0
end
function X.IsInterpolating(self)
    X.GetInterpolatedValue(self)
    return ws(self).ease ~= nil
end
function M.setStatusValue(self, value, interpolation)
    local s, from = ws(self), X.GetInterpolatedValue(self)
    s.value, s.ease = H.inRange(self, tonumber(value) or 0), nil
    if interpolation == 1 and s.value ~= from then -- Enum.StatusBarInterpolation.ExponentialEaseOut
        s.ease = { from = from, start = _G.GetTime() }
    end
end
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
    X["Get" .. p .. "Texture"] = function(self)
        -- A bar CreateFrame made has no fill texture yet (W23). A stock bar's XML gave it one.
        local initial = not p:match("^Color") and (p ~= "StatusBar" or kindOf(self) ~= "statusbar" or W[self] and W[self].census)
        return M.getPart(self, p, initial)
    end
    X["Clear" .. p .. "Texture"] = function(self) record(self, "Clear" .. p .. "Texture"); M.setPart(self, p, false) end
    X["Set" .. p .. "Atlas"] = function(self, atlas, ...)
        record(self, "Set" .. p .. "Atlas", atlas, ...)
        local r = part(self, p, true)
        if r then r:SetAtlas(atlas, ...) end
    end
end
function X.GetCountdownFontString(self) return ws(self).countdown end
-- CTProbe measured view radii at zoom levels 0 through 5 on both clients.
function X.GetZoomLevels() return 6 end
function X.SetButtonState(self, state, lock) record(self, "SetButtonState", state, lock); slots(self).buttonState = state end
function X.GetButtonState(self)
    local frames = rawget(self, "_frames8")
    if frames and frames.st and frames.st.level10 and self.IsEnabled and not self:IsEnabled() then return "DISABLED" end -- wiki: API Button GetButtonState (#1108)
    return slots(self).buttonState or "NORMAL"
end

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
X.GetStartDelay = held("StartDelay!")
X.GetEndDelay = held("EndDelay!")
X.GetElapsed = held("Elapsed")
-- EffectFactory releases a pooled frame after StopAnimating. Bound iteration so
-- a group created by an OnStop callback is not part of the original stop.
function X.StopAnimating(self)
    record(self, "StopAnimating")
    local groups = ws(self).animationGroups or {}
    for i = 1, #groups do
        local g = groups[i]
        if g:IsPlaying() or g:IsPaused() then g:Stop() end
    end
end
function X.RemoveAnimations(self)
    record(self, "RemoveAnimations")
    local anims = slots(self).anims or {}
    for i = #anims, 1, -1 do
        anims[i]:SetParent(nil)
        anims[i] = nil
    end
    self:Stop()
end
function X.GetAnimationGroups(self) return unpack(ws(self).animationGroups or {}) end
-- FrameAPICooldownDocumentation and RuneFrame. Setters take seconds. Readback uses milliseconds.
-- Animation groups own their playback methods. Cooldown pause survives SetCooldown.
function X.Pause(self)
    record(self, "Pause")
    if kindOf(self) == "cooldown" then slots(self).paused = true end
end
function X.Resume(self)
    record(self, "Resume")
    if kindOf(self) == "cooldown" then slots(self).paused = false end
end
function X.IsPaused(self) return slots(self).paused == true end
local function cooldown(self, key, start, duration, rate, ...)
    record(self, key, ...)
    slots(self).cooldown = { start = start, duration = duration, rate = rate or 1 }
end
function X.SetCooldown(self, start, duration, rate)
    cooldown(self, "SetCooldown", start, duration, rate, start, duration, rate)
end
function X.SetCooldownDuration(self, duration, rate)
    cooldown(self, "SetCooldownDuration", _G.GetTime(), duration, rate, duration, rate)
end
function X.SetCooldownFromExpirationTime(self, expiration, duration, rate)
    cooldown(self, "SetCooldownFromExpirationTime", expiration - duration, duration, rate, expiration, duration, rate)
end
function X.SetCooldownUNIX(self, start, duration, rate)
    cooldown(self, "SetCooldownUNIX", _G.GetTime() + (start - _G.GetServerTime()), duration, rate, start, duration, rate)
end
function X.SetCooldownFromDurationObject(self, obj, ...)
    cooldown(self, "SetCooldownFromDurationObject", obj:GetStartTime(), obj:GetTotalDuration(), obj:GetModRate(), obj, ...)
end
function X.GetCooldownTimes(self)
    local c = slots(self).cooldown
    if not c then return 0, 0 end
    return c.start * 1000, c.duration * 1000
end
function X.GetCooldownDisplayDuration(self) return select(2, X.GetCooldownTimes(self)) end
function X.GetCooldownDuration(self)
    local c = slots(self).cooldown
    return c and c.duration * c.rate * 1000 or 0
end
function X.GetTimerDuration(self) local v = slots(self)["TimerDuration!"]; return v and v[1] end
-- SimpleHTML's content is its text, a line the font size high, wrapped to the frame's width (wiki: API SimpleHTML GetContentHeight).
function X.GetContentHeight(self)
    local frames = rawget(self, "_frames8")
    if rawget(self, "text") == nil and frames and frames.st and frames.st.onChosen then
        frames.st.onChosen("widgetMethods.GetContentHeight")
    end
    return lineCount(self) * fontSize(self)
end
-- A model shows one thing at a time: a display id, a creature, a file or a unit; each setter replaces the last and ClearModel ends it
-- (wiki: API Model SetModel, SetDisplayInfo, SetCreature, ClearModel). GetModelFileID answers a file id and nil for a path.
-- FrameAPIModelSceneFrame and OrbitCameraMixin use radians. Vector3D_CalculateNormalFromYawPitch
-- defines forward. Positive roll rotates the right/up pair about that direction.
local axes = { 1,0,0, 0,-1,0, 0,0,1 }
function X.SetCameraOrientationByAxisVectors(self, ...)
    record(self, "SetCameraOrientationByAxisVectors", ...)
    slots(self).axes = { ... }
end
function X.SetCameraOrientationByYawPitchRoll(self, yaw, pitch, roll)
    record(self, "SetCameraOrientationByYawPitchRoll", yaw, pitch, roll)
    local cy, sy, cp, sp, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll)
    slots(self).axes = { cp*cy, cp*sy, -sp,
        sy*cr - sp*cy*sr, -cy*cr - sp*sy*sr, -cp*sr,
        sp*cy*cr + sy*sr, sp*sy*cr - cy*sr, cp*cr }
end
function X.GetCameraForward(self) return unpack(slots(self).axes or axes, 1, 3) end
function X.GetCameraRight(self) return unpack(slots(self).axes or axes, 4, 6) end
function X.GetCameraUp(self) return unpack(slots(self).axes or axes, 7, 9) end

-- ModelSceneMixin anchors shadows from BOTTOMLEFT using projected pixels and depth.
-- Use a perspective camera with chosen defaults until the native projection is measured. (gap R5)
function X.Project3DPointTo2D(self, x, y, z)
    local s = slots(self)
    local basis, position = s.axes or axes, s.CameraPosition or {0, 0, 0}
    x, y, z = x - position[1], y - position[2], z - position[3]
    local forward = x*basis[1] + y*basis[2] + z*basis[3]
    local near = s.CameraNearClip and s.CameraNearClip[1] or .1
    local far = s.CameraFarClip and s.CameraFarClip[1] or 1000
    if forward <= 0 or forward < near or forward > far or far <= near then return end
    local fov = s.CameraFieldOfView and s.CameraFieldOfView[1] or math.pi/4
    local left, right, top, bottom = self:GetViewInsets()
    local offsetX, offsetY = self:GetViewTranslation()
    local width, height = self:GetSize()
    width, height = width - left - right, height - top - bottom
    if width <= 0 or height <= 0 or fov <= 0 or fov >= math.pi then return end
    local screenRight = x*basis[4] + y*basis[5] + z*basis[6]
    local screenUp = x*basis[7] + y*basis[8] + z*basis[9]
    local focal = height / (2 * forward * math.tan(fov/2))
    local scale = self:GetEffectiveScale()
    return (left + width/2 + offsetX + screenRight*focal)*scale,
        (bottom + height/2 + offsetY + screenUp*focal)*scale,
        far * (forward - near) / (forward * (far - near))
end

local MODEL = { "DisplayInfo!", "Creature!", "Model!", "Unit!", "Appearance!" }
local sources = { ["DisplayInfo!"] = "displays", ["Creature!"] = "creatures", ["Model!"] = "files", ["Appearance!"] = "appearances" }
local function character(self)
    local frames = rawget(self, "_frames8")
    local c = frames and frames.st and frames.st.character
    return c and c.state() or {}
end
local function modelInfo(self)
    local s, state = slots(self), character(self)
    local unit = s["Unit!"]
    if unit then return (state[unit[1]] or {}).model or {} end
    local models = state.screen and state.screen.models
    if models and s.source then return (models[sources[s.source]] or {})[s[s.source][1]] or {} end
    return {}
end
local function showModel(self, slot, ...)
    local t = slots(self)
    for _, s in ipairs(MODEL) do t[s] = nil end
    t[slot] = pack(...)
    t.source, t.outfit, t.iconTexture = (...) ~= nil and slot or nil, nil, nil
end
-- SimpleModelAPI takes a FileAsset. Keep the requested override local to this preview.
function X.ReplaceIconTexture(self, asset)
    if type(asset) ~= "string" and type(asset) ~= "number" then
        error("Usage: ReplaceIconTexture(asset: FileAsset)", 2)
    end
    record(self, "ReplaceIconTexture", asset)
    slots(self).iconTexture = asset
end
-- SimpleModelAPIDocumentation: selecting an ordinary camera replaces the custom camera.
function X.SetCustomCamera(self, index) record(self, "SetCustomCamera", index); slots(self).customCamera = index end
function X.HasCustomCamera(self) return slots(self).customCamera ~= nil end
function X.SetCamera(self, index)
    record(self, "SetCamera", index)
    local s = slots(self)
    s.camera, s.customCamera = index, nil
end
-- Camera poses and transforms are asset data. Missing geometry stays a reported default.
local function cameraFallback(self)
    local frames = rawget(self, "_frames8")
    return frames and frames.st and frames.st.onDefault
end
local function numbers(row, n)
    if type(row) ~= "table" then return false end
    for i = 1, n do
        if type(row[i]) ~= "number" or not (math.abs(row[i]) < math.huge) then return false end
    end
    return true
end
function X.RefreshCamera(self)
    record(self, "RefreshCamera")
    local s, cameras = slots(self), modelInfo(self).cameras
    local index = type(s.customCamera) == "number" and s.customCamera or s.camera or 0
    local pose = type(cameras) == "table" and cameras[index]
    if type(pose) ~= "table" or not numbers(pose.position, 3) or not numbers(pose.target, 3) then
        local fallback = cameraFallback(self)
        if fallback then fallback("widgetMethods.RefreshCamera") end
        return
    end
    s.CameraPosition, s.CameraTarget = pack(unpack(pose.position, 1, 3)), pack(unpack(pose.target, 1, 3))
end
function X.TransformCameraSpaceToModelSpace(self, v)
    record(self, "TransformCameraSpaceToModelSpace", v)
    local matrix = modelInfo(self).cameraToModel
    if type(matrix) ~= "table" or not numbers(matrix[1], 4) or not numbers(matrix[2], 4) or not numbers(matrix[3], 4) then
        local fallback = cameraFallback(self)
        if fallback then fallback("widgetMethods.TransformCameraSpaceToModelSpace") end
        return _G.CreateVector3D(0, 0, 0)
    end
    local function component(row)
        return row[1]*v.x + row[2]*v.y + row[3]*v.z + row[4]
    end
    return _G.CreateVector3D(component(matrix[1]), component(matrix[2]), component(matrix[3]))
end
function X.MakeCurrentCameraCustom(self)
    record(self, "MakeCurrentCameraCustom")
    local s = slots(self)
    s.customCamera = s.customCamera or s.camera or true
end
function X.SetDisplayInfo(self, id) record(self, "SetDisplayInfo", id); showModel(self, "DisplayInfo!", id) end
function X.SetCreature(self, id) record(self, "SetCreature", id); showModel(self, "Creature!", id) end
function X.SetModel(self, file) record(self, "SetModel", file); showModel(self, "Model!", file) end
function X.SetItemAppearance(self, id, ...)
    record(self, "SetItemAppearance", id, ...)
    showModel(self, "Appearance!", id)
end
function X.SetModelByCreatureDisplayID(self, id) X.SetDisplayInfo(self, id); return id ~= nil end
function X.SetModelByFileID(self, id) X.SetModel(self, id); return id ~= nil end
X.SetModelByPath = X.SetModelByFileID
function X.CanSetUnit(self, unit) return _G.IsUnitModelReadyForUI(unit) end
function X.SetUnit(self, unit, ...)
    record(self, "SetUnit", unit, ...)
    if not X.CanSetUnit(self, unit) then return false end
    showModel(self, "Unit!", unit, ...)
    if kindOf(self) == "dressupmodel" and slots(self).autoDress ~= false then X.Dress(self) end
    return true
end
-- Inspect and Wardrobe refresh the selected unit on UNIT_MODEL_CHANGED.
function X.RefreshUnit(self)
    record(self, "RefreshUnit")
    local unit = slots(self)["Unit!"]
    if unit then X.SetUnit(self, unpack(unit, 1, unit.n)) end
end
function X.SetModelByUnit(self, unit, sheathe, dress, hide)
    if not X.SetUnit(self, unit) then return false end
    X.SetSheathed(self, sheathe, hide)
    if dress ~= false then X.Dress(self) end
    return true
end
function X.ClearModel(self) record(self, "ClearModel"); showModel(self, "Model!"); slots(self)["Model!"] = nil end
function X.GetDisplayInfo(self) local v = slots(self)["DisplayInfo!"]; return v and v[1] or nil end
function X.GetModelFileID(self) local v = slots(self)["Model!"]; return v and type(v[1]) == "number" and v[1] or nil end
function X.GetModelUnitGUID(self)
    local v = slots(self)["Unit!"]
    local f = v and rawget(_G, "UnitGUID")
    return f and f(v[1]) or nil
end
-- SimpleModel and PlayerModel. Geometry and animation capabilities are asset metadata,
-- not consequences of selecting a sequence (Blizzard_ArtifactPerks and TransmogUtil.CanEnchantSource).
function X.SetModelDrawLayer(self, layer) record(self, "SetModelDrawLayer", layer); slots(self).modelLayer = layer end
function X.GetModelDrawLayer(self) return slots(self).modelLayer or "ARTWORK", 0 end
function X.UseModelCenterToTransform(self, on) record(self, "UseModelCenterToTransform", on); slots(self).center = on end
function X.IsUsingModelCenterToTransform(self) return slots(self).center == true end
function X.SetTransform(self, translation, rotation, scale)
    record(self, "SetTransform", translation, rotation, scale)
    slots(self).transformScale = scale
end
function X.ClearTransform(self) record(self, "ClearTransform"); slots(self).transformScale = nil end
function X.SetModelScale(self, value) record(self, "SetModelScale", value); slots(self).modelScale = value end
function X.GetModelScale(self) return slots(self).modelScale or 1 end
function X.GetWorldScale(self)
    return (modelInfo(self).worldScale or 1) * X.GetModelScale(self) * (slots(self).transformScale or 1)
end
function X.HasAnimation(self, id) return (modelInfo(self).animations or {})[id] == true end
function X.HasAttachmentPoints(self) return modelInfo(self).hasAttachmentPoints == true end
-- Model_ApplyUICamera selects either a frozen pose or SetAnimation. Reuse the
-- generated SetAnimation slot so playback replaces the frozen pose.
function X.FreezeAnimation(self, ...)
    record(self, "FreezeAnimation", ...)
    slots(self)["Animation!"] = pack(...)
end
-- CharacterModelBase records the request with the documented one-shot default.
function X.ApplySpellVisualKit(self, spellVisualKitID, oneShot)
    record(self, "ApplySpellVisualKit", spellVisualKitID, oneShot == true)
end
-- TalkingHeadFrameModelMixin stops the current kit before switching lines.
function X.PlayAnimKit(self, ...)
    record(self, "PlayAnimKit", ...)
    local id, loop = ...
    slots(self).animationKit = { id, loop == true }
end
function X.StopAnimKit(self)
    record(self, "StopAnimKit")
    slots(self).animationKit = nil
end
function M.modelIconTexture(self) return slots(self).iconTexture end
function M.modelAnimationState(self)
    local s = slots(self)
    return s["Animation!"], s.animationKit
end

-- CollectionsUtil checks geometry, eligibility and visibility separately. DressUpFrames indexes
-- its list by inventory slot. Keep each preview independent of equipment and other actors.
function X.IsGeoReady(self)
    local s = slots(self)
    return s.source ~= nil and (not s["Unit!"] or X.CanSetUnit(self, s["Unit!"][1])) and modelInfo(self).geoReady ~= false
end
local function validSlot(id) return type(id) == "number" and id >= 1 and id <= 19 and id % 1 == 0 end
function X.IsSlotAllowed(self, id) return validSlot(id) and (modelInfo(self).allowed or {})[id] ~= false end
function X.IsSlotVisible(self, id)
    if slots(self).hideWeapons and (id == 16 or id == 17 or id == 18) then return false end
    return X.IsSlotAllowed(self, id) and (modelInfo(self).visible or {})[id] ~= false
end
function X.SetSheathed(self, on, hide)
    record(self, "SetSheathed", on, hide)
    local s = slots(self)
    s.sheathed, s.hideWeapons = on, hide
end
function X.GetSheathed(self) return slots(self).sheathed == true end
function X.SetAutoDress(self, on) record(self, "SetAutoDress", on); slots(self).autoDress = on end
function X.GetAutoDress(self) return slots(self).autoDress ~= false end
local function appearance(info)
    if not info then return nil end
    return setmetatable({ appearanceID = info.appearanceID or 0, secondaryAppearanceID = info.secondaryAppearanceID or 0,
        illusionID = info.illusionID or 0 }, { __index = rawget(_G, "ItemTransmogInfoMixin") })
end
function X.Undress(self) record(self, "Undress"); slots(self).outfit = {} end
function X.UndressSlot(self, id)
    record(self, "UndressSlot", id)
    local outfit = slots(self).outfit
    if outfit then outfit[id] = nil end
end
function X.Dress(self)
    record(self, "Dress")
    local s = slots(self)
    s.outfit = {}
    local unit = s["Unit!"] and s["Unit!"][1] or "player"
    local state = character(self)
    for id, item in pairs((state[unit] or {}).equipment or (unit == "player" and state.equipment) or {}) do
        if item.transmog and X.IsSlotAllowed(self, id) then
            local info = appearance(item.transmog.base or {})
            for k, v in pairs(item.transmog.applied or {}) do if v ~= 0 then info[k] = v end end
            s.outfit[id] = info
        end
    end
end
function X.SetItemTransmogInfo(self, info, id, ignoreChild)
    record(self, "SetItemTransmogInfo", info, id, ignoreChild)
    local reason = _G.Enum.ItemTryOnReason
    if not id then
        local api = rawget(_G, "C_TransmogCollection")
        local src = api and api.GetSourceInfo and api.GetSourceInfo(info.appearanceID)
        if not src then return reason.DataPending end
        id = src.slotID
    end
    if not X.IsSlotAllowed(self, id) then return reason.NotEquippable end
    local s = slots(self)
    s.outfit = s.outfit or {}
    s.outfit[id] = appearance(info)
    return reason.Success
end
function X.TryOn(self, value, hand, enchant)
    local id = value
    if type(value) == "string" then
        local api = rawget(_G, "C_TransmogCollection")
        if not (api and api.GetItemInfo) then return _G.Enum.ItemTryOnReason.DataPending end
        id = select(2, api.GetItemInfo(value))
    end
    local slot = hand == "MainHandSlot" and 16 or hand == "SecondaryHandSlot" and 17 or nil
    return X.SetItemTransmogInfo(self, { appearanceID = id, illusionID = enchant }, slot)
end
function X.GetItemTransmogInfo(self, id) return appearance((slots(self).outfit or {})[id]) end
function X.GetItemTransmogInfoList(self)
    local out = {}
    for id, info in pairs(slots(self).outfit or {}) do out[id] = appearance(info) end
    return out
end
function X.GetItemModifiedAppearanceID(self, id) return ((slots(self).outfit or {})[id] or {}).appearanceID or 0 end
function X.GetSpellItemEnchantmentID(self, id) return ((slots(self).outfit or {})[id] or {}).illusionID or 0 end

-- Measured (gap W23): a new widget answers true to CanChangeProtectedState (false only for a protected frame in combat) and IsObjectLoaded.
X.CanChangeProtectedState = function(self)
    local inCombat = type(rawget(_G, "InCombatLockdown")) == "function" and _G.InCombatLockdown()
    return not (inCombat and type(self.IsProtected) == "function" and self:IsProtected())
end
X.IsObjectLoaded = function() return true end
X.GetHighestFrameLevel = highestFrameLevel
X.GetOnUpdateMode = function() return 1 end
-- Every stock font is a family, so it answers for each alphabet. The fake client holds one font for them all (chosen, gap W23).
X.GetFontObjectForAlphabet = function(self)
    local v = slots(self).FontObject
    return v and v[1] or kindOf(self) == "font" and self or nil
end
-- Measured on both clients (CTSample scroll, #1108): frames inside the frames of the child count too, and nothing in a hidden one. Assumed (gap W23):
-- the same for more than two levels, for a hidden scroll child and for a scroll frame inside the child.
local deepBounds
function deepBounds(memo, l, b, right, top, ...)
    l, b, right, top = includeBounds(memo, l, b, right, top, ...)
    for i = 1, select("#", ...) do
        local f = select(i, ...)
        if rawget(f, "shown") ~= false and not memo[deepBounds][f] then -- parents can form a circle here
            memo[deepBounds][f] = true
            l, b, right, top = includeBounds(memo, l, b, right, top, f:GetRegions())
            l, b, right, top = deepBounds(memo, l, b, right, top, f:GetChildren())
        end
    end
    return l, b, right, top
end
local function scrollRange(self, h)
    local child = W[self] and W[self].scrollChild
    if type(child) ~= "table" then return 0 end
    local frames, t = rawget(self, "_frames8"), slots(self)
    if t.rangeTick and frames and t.rangeTick == (frames.tick9 or 0) then return 0 end -- measured: 0 until the next frame (gap W23)
    local cs, ss = (W[child] and (h and W[child].h or W[child].w)) or 0, (W[self] and (h and W[self].h or W[self].w)) or 0
    if frames and frames.st and frames.st.level10 then -- the size that two anchors give, as GetWidth and GetHeight answer it (#1108)
        local rw, rh = M.resolvedSize(self)
        ss = (h and rh or not h and rw) or ss
        rw, rh = M.resolvedSize(child)
        cs = (h and rh or not h and rw) or cs
        -- Measured on both clients (CTSample scroll, #1108): the range covers the child with the frames in it, in the child's own units.
        local memo = { [deepBounds] = {} }
        if not rectOf(self, 0, memo) then return 0 end -- measured: a scroll frame without a place has no range
        local r = rectOf(child, 0, memo)
        if r then
            local l, b, right, top = deepBounds(memo, r.l, r.b, r.l + r.w, r.b + r.h, child)
            cs = math.max(cs, (h and top - b or right - l) / effScale(child))
        end
    end
    return math.max(0, cs - ss)
end
function X.GetVerticalScrollRange(self) return scrollRange(self, true) end
function X.GetHorizontalScrollRange(self) return scrollRange(self, false) end
-- Measured on both clients (CTProbeWidgets scroll.*, gap W23): the child gets one anchor at the top left and loses its own.
function M.scrollChildSet(self, child)
    slots(self).rangeTick = (rawget(self, "_frames8") or {}).tick9 or 0
    if type(child) == "table" and child.ClearAllPoints and child.SetPoint then
        child:ClearAllPoints()
        child:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
    end
end
function X.UpdateScrollChildRect(self)
    record(self, "UpdateScrollChildRect")
    slots(self).rangeTick = nil
    local t, x, y = slots(self), scrollRange(self, false), scrollRange(self, true)
    if x == (t.rangeX or 0) and y == (t.rangeY or 0) then return end
    t.rangeX, t.rangeY = x, y
    runScript(self, "OnScrollRangeChanged", x, y)
end

-- Methods the harness itself models (tests/harness.lua member and REAL8, the animation group, the Create* methods), counted for the coverage report.
local OTHER = {}
for name in ([[SetScript HookScript GetScript HasScript SetAttribute GetAttribute ClearAttribute ClearAttributes Show Hide IsShown IsVisible GetText SetText SetShown
    CreateFontString CreateTexture CreateMaskTexture CreateLine CreateVectorGraphics CreateAnimationGroup GetProgress IsDelaying GetRegionParent Play Stop Pause Finish Resume Restart IsPlaying IsPaused
    IsDone IsStopped IsPendingFinish GetLoopState SetLooping GetLooping SetScale GetScale GetEffectiveScale SetAlpha GetAlpha SetID GetID SetChecked GetChecked SetValue GetValue
    SetMinMaxValues GetMinMaxValues SetTexture GetTexture SetFont GetFont SetSize GetSize SetWidth GetWidth SetHeight GetHeight
    SetParent GetParent GetName GetObjectType IsObjectType SetTextColor GetTextColor SetScrollChild GetScrollChild]]):gmatch("%S+") do
    OTHER[name] = true
end

-- W23 measured these getters before any setters. Inventory.lua independently
-- checks the two Frame results without a parent. No raised-stack value is inferred.
local idleBuild = { ["1.15.9.71313"] = "era", ["1.60.1.71427"] = "forever", ["1.60.1.71542"] = "forever",
    ["1.60.1.71619"] = "forever" }
local idleKinds = { frame=true, button=true, checkbutton=true, colorselect=true, cooldown=true, editbox=true,
    messageframe=true, scrollframe=true, simplehtml=true, slider=true, statusbar=true }
local idleRegions = { texture=true, fontstring=true, line=true }
function M.idleClass(frames, k)
    if k ~= "GetRaisedFrameLevel" and k ~= "IsPreventingSecretValues" then return false end
    local surface = frames.surface
    if surface and surface.client and idleBuild[surface.build] == surface.client then
        -- W23 originally ran on Forever 71309. The 71427 focused reader omits these two getters.
        return surface.client == "era" and "measured" or "modeled"
    end
end
local function idleRead(frames, k, fallback)
    return function(self, ...)
        local kind, s, parent = kindOf(self), slots(self), parentOf(self)
        local region = idleRegions[kind] and k == "IsPreventingSecretValues"
        local plain = idleKinds[kind] and (parent == _G.UIParent or (not parent and kind == "frame"))
        if (plain or (region and kindOf(parent) == "frame" and parentOf(parent) == _G.UIParent))
            and not (H.widgetName(self) or rawget(self, "template") or s.stackOrder or s.FrameLevel or s.FrameStrata
                or X.HasAccessConstraints(self) or X.HasAnySecretAspect(self)) and select("#", ...) == 0 then
            if k == "GetRaisedFrameLevel" then return 0 end
            return false
        end
        if frames.st and frames.st.onDefault then frames.st.onDefault("widgetMethods." .. k) end
        return fallback(self, ...)
    end
end

function M._clickRegistered(self, button) return X._clickRegistered(self, button) end
function M._dragRegistered(self, button) return X._dragRegistered(self, button) end
-- The level 9 function for method k, or nil when the state model has none (the typed default answers).
function M.member(frames, k)
    -- Getters close over frames. A global weak-key cache would retain its own key in LuaJIT.
    local c = frames.widgetMembers
    if not c then c = {}; frames.widgetMembers = c end
    local fn = c[k]
    if fn ~= nil then return fn or nil end
    fn = implementation(frames,k)
    local spec = frames.state9 and frames.state9[k]
    if not fn and spec then
        local role, slot, defaults = spec[1], spec[2], spec[3]
        if role == "g" then fn = getter(frames, k, slot, defaults) else fn = setter(frames, k, role, slot, defaults) end
    end
    if M.idleClass(frames, k) then fn = idleRead(frames, k, fn or getter(frames, k, k)) end
    c[k] = fn or false
    return fn
end
-- Does the level 9 model keep or use state for method k (the coverage report)?
function M.modeled(frames, k)
    if implementation(frames,k) or OTHER[k] or (frames.measured9 and frames.measured9[k]) then return true end
    local spec = frames.state9 and frames.state9[k]
    -- A name alone cannot establish that a clear reaches the setter.
    if spec and spec[1] == "clr" then
        local writer = frames.state9["Set" .. spec[2]]
        return writer ~= nil and writer[1] == "s" and writer[2] == spec[2]
    end
    -- Generic actions only record calls and return typed defaults. Clear also resets cooldowns and messages.
    return spec ~= nil and (spec[1] ~= "a" or k == "Clear")
end
-- Mouse focus (wiki: API GetMouseFoci; Frame EnableMouse): the visible, mouse-enabled frame whose rectangle holds the point (x, y in
-- UI units), the topmost first: a higher strata wins, then a higher level, then stack order, then creation order. Rectangles come from the
-- anchors (rectOf); a frame with no rectangle takes no focus. Unmeasured: the real client also skips regions and mouse-disabled parents (gap W17).
local function hitInfo(f,i)
    return { f = f, strata = STRATA[strataOf(f)] or 4, level = levelOf(f), stack = stackOf(f), order = i }
end
local function sortHits(hits)
    table.sort(hits, function(a, b)
        if a.strata ~= b.strata then return a.strata > b.strata end
        if a.level ~= b.level then return a.level > b.level end
        if a.stack or b.stack then
            local na, nb = a.stack and #a.stack or 0, b.stack and #b.stack or 0
            for i = 0, math.max(na, nb) - 1 do
                local left, right = a.stack and a.stack[na - i] or 0, b.stack and b.stack[nb - i] or 0
                if left ~= right then return left > right end
            end
        end
        return a.order > b.order
    end)
end
function M.topVisual(list)
    local hits = {}
    for i,f in ipairs(list) do hits[i] = hitInfo(f,i) end
    sortHits(hits)
    return hits[1] and hits[1].f
end
-- Rank exported frame owners with the same comparator used for mouse focus.
-- Capture supplies their original creation order, including when only a region is exported.
function M.visualStack(owners)
    local hits = {}
    for f, i in pairs(owners) do hits[#hits + 1] = hitInfo(f, i) end
    sortHits(hits)
    local ranks = {}
    for i, hit in ipairs(hits) do ranks[hit.f] = #hits - i + 1 end
    return ranks
end
local function holds(r, x, y) return r and x >= r.l and x <= r.l + r.w and y >= r.b and y <= r.b + r.h end
-- A scroll frame shows only the part of its child inside its own rectangle, so the rest takes no mouse (unmeasured, chosen, gap W17).
local function scrolledAway(f, x, y)
    local up, steps = W[f] and W[f].parent, 0
    while up and W[up] and steps < 50 do
        if W[up].scrollChild == f and not holds(rectOf(up), x, y) then return true end
        f, up, steps = up, W[up].parent, steps + 1
    end
end
function M.framesAt(list, x, y, includePassive)
    local hits = {}
    local function look(f, i)
        if type(f) == "table" and f ~= rawget(_G, "UIParent") then
            local ok, on = pcall(function() return (includePassive or f:IsMouseEnabled()) and f:IsVisible() end)
            local r = ok and on and rectOf(f)
            if holds(r, x, y) and not scrolledAway(f, x, y) then
                hits[#hits + 1] = hitInfo(f,i)
            end
        end
    end
    if list and list == frameList then
        for f, i in pairs(H.shownFrames(list)) do look(f, i) end
    else
        for i, f in ipairs(list or {}) do look(f, i) end
    end
    sortHits(hits)
    local out = {}
    for _, h in ipairs(hits) do out[#out + 1] = h.f end
    return out
end
-- The edit box that holds the keyboard (wiki: API GetCurrentKeyBoardFocus), or nil.
function M.keyboardFocus() return focused end
-- Supply the same rectangle solver to the opt-in inspector without billing its work to the test.
function M.inspect(callback)
    local before = work.rectsComputed
    local ok, value = pcall(callback, W, rectOf, effScale, levelOf, strataOf, fontSize, DEFAULT9.IsMouseEnabled)
    work.rectsComputed = before
    if not ok then error(value, 0) end
    return value
end
M.X = X
return M
