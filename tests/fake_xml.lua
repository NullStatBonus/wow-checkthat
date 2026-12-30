-- Offline level 8 (#374): reads the UI XML of Blizzard's templates and of an addon. parse(text) gives the element tree;
-- widgets(tree) gives each widget element as a definition the fake client builds a frame from:
--   { type, name, parentKey, parentArray, inherits, virtual, intrinsic, parent, mixin = {..}, keyValues = { {key, value, type} },
--     scripts = { {handler, body, func, method, inherit} }, children = { definitions }, font = {..} }
-- Children are the elements under <Frames> and the textures and font strings under <Layers>. Layout (<Anchors>, <Size>) is
-- not kept. Lua 5.1 only: the module runs in the fake client and in the maintainer tool.
local M = {}
local visual = ... == "visual" -- separate parser instance used only by the optional renderer
local runtime = visual or ... == "runtime" -- preserve ButtonText in live XML definitions

local ENT = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'" }
local function unescape(s)
    return (s:gsub("&(#?x?%w+);", function(e)
        if ENT[e] then return ENT[e] end
        local n = e:match("^#x(%x+)$")
        if n then return string.char(tonumber(n, 16) % 256) end
        n = e:match("^#(%d+)$")
        if n then return string.char(tonumber(n) % 256) end
    end))
end

-- An element: { tag, attrs = {name = value}, children = {elements}, text }. Comments, the declaration and DOCTYPE are skipped;
-- CDATA is text. Returns the root's children, or nil and an error.
-- ci (offline level 9, #405): the game reads element and attribute names without regard to case (parentkey=, <frame>), so a name
-- is read as its canonical spelling and an attribute is found under any case. Levels 1-8 read the exact case only.
local CANON
local function canon(tag)
    if not CANON then
        CANON = {}
        for w in ("Ui UI Frames Layers Layer Scripts KeyValues KeyValue Anchors Anchor Size Script Include Animations Attributes "
            .. "ButtonText NormalTexture PushedTexture DisabledTexture HighlightTexture NormalFont HighlightFont DisabledFont ThumbTexture BarTexture "
            .. "ScrollChild CheckedTexture DisabledCheckedTexture PushedTextOffset"):gmatch("%S+") do CANON[w:lower()] = w end
        for w in pairs(M.WIDGETS) do CANON[w:lower()] = w end
    end
    return CANON[tag:lower()] or tag
end
local function ciAttrs(attrs)
    return setmetatable(attrs, { __index = function(t, k)
        if type(k) ~= "string" then return nil end
        local lk = k:lower()
        for name, v in pairs(t) do if name:lower() == lk then return v end end
    end })
end
local function ciWalk(children)
    for _, el in ipairs(children) do
        el.tag = canon(el.tag); ciAttrs(el.attrs); ciWalk(el.children)
    end
end

-- One client start reads most of Blizzard's files several times (templates, load order, windows), each time with its own copy of this
-- module. So the process keeps each parsed text, packed, and every caller gets a tree of its own that it can change (#1277).
local host = type(package) == "table" and package.loaded or {}
local store = host["checkthat.parsedXml"]
if not store then
    local ok, buffer = pcall(require, "string.buffer") -- only the first copy sees require. LuaJIT builds without this module parse each time
    store = { buffer = ok and type(buffer) == "table" and buffer or nil, trees = {} }
    host["checkthat.parsedXml"] = store
end
function M.parse(text, ci)
    local out
    local buffer, packed = store.buffer, store.trees[text]
    if packed then out = buffer.decode(packed)
    else
        out = M.parseExact(text)
        local ok, tree = pcall(buffer and buffer.encode, out) -- string.buffer refuses more than 100 levels: such a text parses each time
        if ok then store.trees[text] = tree end
    end
    if ci then ciWalk(out) end
    return out
end
function M.parseExact(text)
    local root = { tag = "#root", attrs = {}, children = {} }
    local stack, pos, n = { root }, 1, #text
    while pos <= n do
        local lt = text:find("<", pos, true)
        local top = stack[#stack]
        if not lt then
            local t = text:sub(pos)
            if t:match("%S") then top.text = (top.text or "") .. unescape(t) end
            break
        end
        if lt > pos then
            local t = text:sub(pos, lt - 1)
            if t:match("%S") then top.text = (top.text or "") .. unescape(t) end
        end
        if text:sub(lt, lt + 3) == "<!--" then
            local e = text:find("-->", lt + 4, true)
            pos = (e or n) + 3
        elseif text:sub(lt, lt + 8) == "<![CDATA[" then
            local e = text:find("]]>", lt + 9, true)
            top.text = (top.text or "") .. text:sub(lt + 9, (e or n + 1) - 1)
            pos = (e or n) + 3
        elseif text:sub(lt, lt + 1) == "<?" or text:sub(lt, lt + 1) == "<!" then
            local e = text:find(">", lt, true)
            pos = (e or n) + 1
        elseif text:sub(lt, lt + 1) == "</" then
            local e = text:find(">", lt, true)
            local tag = text:sub(lt + 2, (e or n) - 1):match("^%s*([%w_:%.%-]+)")
            if #stack > 1 then
                -- close up to the matching tag (a stray close tag is skipped)
                for i = #stack, 2, -1 do
                    if stack[i].tag == tag then for _ = #stack, i, -1 do stack[#stack] = nil end; break end
                end
            end
            pos = (e or n) + 1
        else
            -- a start tag: attribute values may hold ">" inside quotes
            local p, tag = lt + 1, nil
            tag = text:match("^([%w_:%.%-]+)", p)
            if not tag then pos = lt + 1
            else
                p = p + #tag
                local el = { tag = tag, attrs = {}, children = {} }
                local selfClose = false
                while p <= n do
                    local ws = text:match("^%s+", p)
                    if ws then p = p + #ws end
                    local c = text:sub(p, p)
                    if c == ">" then p = p + 1; break end
                    if text:sub(p, p + 1) == "/>" then selfClose = true; p = p + 2; break end
                    local k = text:match("^([%w_:%.%-]+)", p)
                    if not k then p = p + 1
                    else
                        p = p + #k
                        local eq = text:match("^%s*=%s*", p)
                        if eq then
                            p = p + #eq
                            local q = text:sub(p, p)
                            if q == '"' or q == "'" then
                                local e = text:find(q, p + 1, true) or n
                                el.attrs[k] = unescape(text:sub(p + 1, e - 1))
                                p = e + 1
                            else
                                local v = text:match("^[^%s>]+", p) or ""
                                el.attrs[k] = unescape(v); p = p + #v
                            end
                        else el.attrs[k] = "true" end
                    end
                end
                top.children[#top.children + 1] = el
                if not selfClose then stack[#stack + 1] = el end
                pos = p
            end
        end
    end
    return root.children
end

local WIDGETS = {}
for w in ("Frame Button CheckButton EditBox ScrollFrame Slider StatusBar GameTooltip Cooldown ColorSelect MessageFrame "
    .. "ScrollingMessageFrame SimpleHTML Model PlayerModel DressUpModel ModelScene Browser Minimap MovieFrame EventFrame "
    .. "DropdownButton ItemButton ContainerFrameItemButton UnitButton WorldFrame CinematicModel TabardModel "
    .. "Texture FontString MaskTexture Line Font FontFamily OffScreenFrame ArchaeologyDigSiteFrame QuestPOIFrame ScenarioPOIFrame"):gmatch("%S+") do
    WIDGETS[w] = true
end
M.WIDGETS = WIDGETS
local events9 = { EventEditBox = true, EventScrollFrame = true, EventButton = true }
local function isWidget(tag, level9)
    return WIDGETS[tag] or (level9 and events9[tag])
end
local REGION = { Texture = true, FontString = true, MaskTexture = true, Line = true }
local PARTS_ON = false -- set by M.items(tree, caseless, animations, parts): level 9 reads a button's parts under their own tags
local PART = { NormalTexture = "Normal", PushedTexture = "Pushed", HighlightTexture = "Highlight", DisabledTexture = "Disabled",
    CheckedTexture = "Checked", DisabledCheckedTexture = "DisabledChecked", BarTexture = "StatusBar", ThumbTexture = "Thumb" }

local function list(s)
    local out = {}
    for v in tostring(s or ""):gmatch("[^,%s]+") do out[#out + 1] = v end
    return out
end
local function bool(v) return v == "true" end

-- A widget element (and its children) as a definition.
local function readScripts(def, node)
    for _, s in ipairs(node.children) do
        def.scripts[#def.scripts + 1] = { handler = s.tag, body = s.text, func = s.attrs["function"], method = s.attrs.method,
            inherit = s.attrs.inherit, intrinsicOrder = s.attrs.intrinsicOrder }
    end
end
-- The text color of a font or a text: its own <Color>, or in a family the one of its first member that has one. { r, g, b, a } or { name = constant }.
function M.colorOf(el)
    for _, c in ipairs(el.children) do
        if c.tag == "Color" then
            local v = c.attrs
            return v.color and { name = v.color } or { tonumber(v.r) or 0, tonumber(v.g) or 0, tonumber(v.b) or 0, tonumber(v.a) or 1 }
        end
        local found = (c.tag == "Member" or c.tag == "Font") and M.colorOf(c)
        if found then return found end
    end
end
local function widget(el, anim)
    local a = el.attrs
    local d = { type = el.tag, name = a.name, parentKey = a.parentKey, parentArray = a.parentArray, inherits = a.inherits,
        virtual = bool(a.virtual), intrinsic = bool(a.intrinsic), parent = a.parent, mixin = list(a.mixin),
        secureMixin = list(a.secureMixin), keyValues = {}, scripts = {}, children = {}, hidden = bool(a.hidden),
        text = a.text, id = a.id and tonumber(a.id) or nil,
        atlas = PARTS_ON and PART[el.tag] and a.atlas or nil,
        orientation = anim and el.tag == "Slider" and a.orientation or nil,
        minValue = anim and el.tag == "Slider" and tonumber(a.minValue) or nil,
        maxValue = anim and el.tag == "Slider" and tonumber(a.maxValue) or nil,
        valueStep = anim and el.tag == "Slider" and tonumber(a.valueStep) or nil,
        defaultValue = anim and el.tag == "Slider" and tonumber(a.defaultValue) or nil,
        historyLines = anim and el.tag == "EditBox" and tonumber(a.historyLines) or nil,
        -- #405: set only when the element writes it, so an inheriting instance can tell "not set" from false
        hiddenSet = a.hidden ~= nil or nil, setAllPoints = a.setAllPoints ~= nil and bool(a.setAllPoints) or nil }
    if visual and (el.tag == "Texture" or PART[el.tag]) then
        d.atlas = a.atlas
        d.art = { file = a.file, useAtlasSize = bool(a.useAtlasSize), alpha = tonumber(a.alpha) }
        for _, region in ipairs(el.children) do
            if region.tag == "TexCoords" then
                local v = region.attrs
                d.art.uv = {tonumber(v.left) or 0, tonumber(v.right) or 1, tonumber(v.top) or 0, tonumber(v.bottom) or 1}
            end
        end
    end
    if anim and el.tag == "ThumbTexture" then d.drawLayer = "OVERLAY" end
    if runtime and PARTS_ON and el.tag == "FontString" then d.buttonText = false end
    for _, m in ipairs(d.secureMixin) do d.mixin[#d.mixin + 1] = m end
    if runtime then -- read for level 10 (H.xmlLook)
        d.clampedToScreen = a.clampedToScreen ~= nil and bool(a.clampedToScreen) or nil
        if el.tag == "Font" or el.tag == "FontFamily" or el.tag == "FontString" then d.color = M.colorOf(el) end
    end
    if el.tag == "Font" or el.tag == "FontString" then d.font = { font = a.font, height = a.height, outline = a.outline } end
    for _, c in ipairs(el.children) do
        if anim and (c.tag == "Size" or c.tag == "PushedTextOffset") then
            -- Level 9 (fix/final-regress): <Size x= y=> or <Size><AbsDimension x= y=/></Size> (Blizzard UI.xsd: SizeType). Read only
            -- for level 9; levels 1-8 keep no layout.
            local ab = c.children[1] and c.children[1].tag == "AbsDimension" and c.children[1].attrs or c.attrs
            d[c.tag == "Size" and "size" or "pushedTextOffset"] = { tonumber(ab.x) or 0, tonumber(ab.y) or 0 }
        elseif anim and c.tag == "Anchors" then
            d.anchors = {}
            for _, an in ipairs(c.children) do
                if an.tag == "Anchor" then
                    local off
                    for _, o in ipairs(an.children) do
                        if o.tag == "Offset" then off = o.children[1] and o.children[1].tag == "AbsDimension" and o.children[1].attrs or o.attrs end
                    end
                    off = off or an.attrs
                    d.anchors[#d.anchors + 1] = { point = an.attrs.point, relativeTo = an.attrs.relativeTo, relativeKey = an.attrs.relativeKey,
                        relativePoint = an.attrs.relativePoint, x = tonumber(off.x) or 0, y = tonumber(off.y) or 0 }
                end
            end
        elseif c.tag == "KeyValues" then
            for _, kv in ipairs(c.children) do
                if kv.tag == "KeyValue" then d.keyValues[#d.keyValues + 1] = { kv.attrs.key, kv.attrs.value, kv.attrs.type, kv.attrs.keyType } end
            end
        elseif c.tag == "Scripts" then
            readScripts(d, c)
        elseif c.tag == "Animations" then
            -- Offline level 9 (fix/l9-idle2): an <AnimationGroup parentKey="flashAnim"> is a child of its frame, its <Alpha>,
            -- <Translation> ... children are animations under their own parentKey (Blizzard_ItemButton ContainerFrameItemButtonTemplate).
            -- Levels 1-8 skip Animations, as before (M.items(tree, caseless, animations) turns them on: the template tool and level 9 addon XML do).
            if anim then
                for _, g in ipairs(c.children) do
                    if g.tag == "AnimationGroup" then
                        local gd = { type = "AnimationGroup", name = g.attrs.name, parentKey = g.attrs.parentKey, parentArray = g.attrs.parentArray,
                            inherits = g.attrs.inherits, mixin = {}, keyValues = {}, scripts = {}, children = {} }
                        gd.looping, gd.mixin = g.attrs.looping, list(g.attrs.mixin)
                        for _, an in ipairs(g.children) do
                            if an.tag == "Scripts" then readScripts(gd, an)
                            elseif an.tag ~= "KeyValues" then
                                local ad = { type = an.tag, name = an.attrs.name, parentKey = an.attrs.parentKey, inherits = an.attrs.inherits,
                                    duration = tonumber(an.attrs.duration), startDelay = tonumber(an.attrs.startDelay),
                                    endDelay = tonumber(an.attrs.endDelay), order = tonumber(an.attrs.order),
                                    mixin = {}, keyValues = {}, scripts = {}, children = {} }
                                for _, part in ipairs(an.children) do if part.tag == "Scripts" then readScripts(ad, part) end end
                                gd.children[#gd.children + 1] = ad
                            end
                        end
                        d.children[#d.children + 1] = gd
                    end
                end
            end
        elseif c.tag == "Frames" then
            for _, f in ipairs(c.children) do if isWidget(f.tag, anim) then d.children[#d.children + 1] = widget(f, anim) end end
        elseif c.tag == "Layers" then
            for _, layer in ipairs(c.children) do
                for _, r in ipairs(layer.children) do
                    if WIDGETS[r.tag] then
                        local region = widget(r, anim)
                        if anim then region.drawLayer = layer.attrs.level end
                        d.children[#d.children + 1] = region
                    end
                end
            end
        elseif anim and el.tag == "EditBox" and c.tag == "FontString" then
            d.editBoxFont = c.attrs.inherits
        elseif PARTS_ON and PART[c.tag] and not c.attrs.parentKey then
            -- Level 9: a button's <NormalTexture file=.../> with no parentKey is the button's own part (GetNormalTexture), under no key.
            local r = widget(c, anim); r.type = "Texture"; r.part = PART[c.tag]
            if c.tag == "HighlightTexture" then r.drawLayer = "HIGHLIGHT" end
            d.children[#d.children + 1] = r
        elseif REGION[c.tag] or (c.tag:match("Texture$") and WIDGETS[c.tag] == nil and c.attrs.parentKey) then
            -- a button's NormalTexture, HighlightTexture and the like: a region under its own tag (and its button part at level 9)
            local r = widget(c, anim); r.type = "Texture"; r.parentKey = r.parentKey or c.tag
            if PARTS_ON and PART[c.tag] then r.part = PART[c.tag] end
            if anim and c.tag == "HighlightTexture" then r.drawLayer = "HIGHLIGHT" end
            d.children[#d.children + 1] = r
        elseif visual and (c.tag == "NormalFont" or c.tag == "DisabledFont" or c.tag == "HighlightFont") then
            d[c.tag] = c.attrs.style
        elseif c.tag == "ButtonText" or c.tag == "NormalFont" then
            if runtime and c.tag == "NormalFont" then d.normalFont10 = c.attrs.style end
            local r = widget(c, anim); r.type = "FontString"; r.parentKey = r.parentKey or (c.tag == "ButtonText" and "Text" or nil)
            if c.tag == "ButtonText" then
                if runtime and PARTS_ON then r.buttonText = true end
                d.children[#d.children + 1] = r
            end
        elseif c.tag == "ScrollChild" then
            -- Level 9: keep both scrollChildName (for census frames) and the child widget (for addon XML templates with parentKey/children).
            for _, f in ipairs(c.children) do
                if isWidget(f.tag, anim) then
                    if f.attrs.name and not d.scrollChildName then d.scrollChildName = f.attrs.name end
                    local sc = widget(f, anim)
                    sc.scrollChild = true
                    d.children[#d.children + 1] = sc
                end
            end
        elseif isWidget(c.tag, anim) and c.tag ~= "Font" then
            d.children[#d.children + 1] = widget(c, anim) -- a scroll child, a thumb texture
        end
    end
    return d
end

-- The widget elements at the top of a file, in order, with the file's <Script> and <Include> elements between them:
-- { kind = "widget", def } or { kind = "script", file = path or nil, body = text or nil } or { kind = "include", file }.
-- caseless (offline level 9, #406): <ui>, <script> and <include> in lower case are read too. DBM's LibLatency.xml and
-- LibDurability.xml are written <script file=...> and DBM needs both libraries in the game. Level 8 and below skip them.
-- scoped (offline level 10): the frames inside <ScopedModifier> too, unless the modifier keeps them from addons.
local PRIVATE = { "forbidden", "hideFromGlobalEnv", "fullLockdown", "useForbiddenObjectTable" }
function M.items(tree, caseless, animations, parts, scoped)
    local out = {}
    PARTS_ON = parts or false
    local anim = animations or caseless or false -- level 9 reads <Animations>
    local function walk(children)
        for _, el in ipairs(children) do
            local tag = caseless and ({ ui = "Ui", script = "Script", include = "Include" })[el.tag:lower()] or el.tag
            if tag == "Ui" or tag == "UI" then walk(el.children)
            elseif tag == "ScopedModifier" and scoped then
                local private = false
                for _, name in ipairs(PRIVATE) do private = private or bool(el.attrs[name]) end
                if not private then walk(el.children) end
            elseif tag == "Script" then out[#out + 1] = { kind = "script", file = el.attrs.file, body = el.text }
            elseif tag == "Include" then out[#out + 1] = { kind = "include", file = el.attrs.file }
            elseif isWidget(el.tag, anim) then out[#out + 1] = { kind = "widget", def = widget(el, anim) }
            end
        end
    end
    walk(tree)
    PARTS_ON = false
    return out
end

return M
