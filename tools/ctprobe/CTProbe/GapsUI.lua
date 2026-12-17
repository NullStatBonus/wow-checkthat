-- CTProbe v19 gap readers: frames, templates and widgets (gaps W of tools/ctprobe/gaps.json). See Gaps.lua for the rules every reader follows.
local ns = select(2, ...) or {}
local G = ns.gaps
local function pk(...) return { n = select("#", ...), ... } end

-- Small helpers shared by the readers. Everything the game answers goes through pcall; a value is reduced to a number, a boolean, game
-- text, or the object type of a frame or region. Nothing here calls a function that acts.
local function nilv() return { isNil = true } end
local function objType(v)
    local ok, t = pcall(function() return v:GetObjectType() end)
    if ok and type(t) == "string" then return t end
end
local function isObject(v) return (type(v) == "table" or type(v) == "userdata") and objType(v) ~= nil end
local function scalar(v)
    if v == nil then return nilv() end
    local t = type(v)
    if t == "string" then return G.text(v) end
    if t == "table" or t == "userdata" then return { object = objType(v) or t } end
    if t == "function" then return { fn = true } end
    return G.keep(v)
end
-- obj:name(...) as { n = count, v = { values } }, { missing = true } or { err = text }
local function callm(obj, name, ...)
    local okf, fn = pcall(function() return obj[name] end)
    if not okf or type(fn) ~= "function" then return { missing = true } end
    local r = pk(pcall(fn, obj, ...))
    if not r[1] then return { err = G.text(tostring(r[2]):sub(1, 100)) } end
    local out = {}
    for i = 2, r.n do out[i - 1] = scalar(r[i]) end
    return { n = r.n - 1, v = out }
end
-- the same, one value when the method returns one
local function compact(r)
    if r.missing or r.err then return r end
    if r.n == 1 then return r.v[1] end
    return r.v
end
local function first(obj, name, ...) local r = callm(obj, name, ...); return r.v and r.v[1] or r end
local function sortedKeys(t, keep)
    local names = {}
    for k, v in pairs(t) do if type(k) == "string" and k:find("^[%a_][%w_]*$") and (not keep or keep(k, v)) then names[#names + 1] = k end end
    table.sort(names)
    return names
end
local function reduce(v)
    local t = type(v)
    if t == "table" or t == "userdata" then local ot = objType(v); return ot and ("table:" .. ot) or t end
    return t
end
-- own keys of a frame as { name = "type" or "table:ObjectType" }, at most cap
local function ownKeys(f, cap, skip)
    local out, n = {}, 0
    local ok = pcall(function()
        for _, k in ipairs(sortedKeys(f)) do
            if n >= cap then break end
            if not (skip and skip[k]) then out[k] = reduce(f[k]); n = n + 1 end
        end
    end)
    if not ok then out.pairsFailed = true end
    return out
end
local function keyOf(parent, child)
    local ok, k = pcall(function()
        for key, v in pairs(parent) do if v == child and type(key) == "string" then return key end end
    end)
    return ok and k or nil
end
-- regions and children of a frame in the order the game lists them, each with its type and the key it sits under on the frame
local function shape(f)
    local out = { regions = {}, children = {} }
    local ok, regs = pcall(function() return pk(f:GetRegions()) end)
    if ok then
        for i = 1, regs.n do
            local r = regs[i]
            out.regions[i] = { type = objType(r), layer = first(r, "GetDrawLayer"), key = G.text(keyOf(f, r) or "") }
        end
    else out.regions = { missing = true } end
    local ok2, kids = pcall(function() return pk(f:GetChildren()) end)
    if ok2 then
        for i = 1, kids.n do out.children[i] = { type = objType(kids[i]), key = G.text(keyOf(f, kids[i]) or "") } end
    else out.children = { missing = true } end
    return out
end
local function typesOf(f)
    local out = { regions = {}, children = {} }
    local ok, regs = pcall(function() return pk(f:GetRegions()) end)
    if ok then for i = 1, regs.n do out.regions[i] = objType(regs[i]) or "?" end end
    local ok2, kids = pcall(function() return pk(f:GetChildren()) end)
    if ok2 then for i = 1, kids.n do out.children[i] = objType(kids[i]) or "?" end end
    return out
end
local function mk(kind, template)
    local ok, f = pcall(CreateFrame, kind, nil, UIParent, template)
    if ok and f then
        if type(f.SetAutoFocus) == "function" then pcall(f.SetAutoFocus, f, false) end -- an EditBox made from Lua would take the keyboard
        return f
    end
    return nil, G.text(tostring(f):sub(1, 100))
end
local function countFrames()
    if type(EnumerateFrames) ~= "function" then return nil end
    local n, f = 0, nil
    for _ = 1, 40000 do
        local ok, nxt = pcall(EnumerateFrames, f)
        if not ok or not nxt then break end
        f = nxt; n = n + 1
    end
    return n
end

-- Gap W1: SetAlpha out of range. Calls SetAlpha on a frame, a texture and a font string, then GetAlpha.
G.idle("W1", function()
    local out = {}
    local f = CreateFrame("Frame", nil, UIParent)
    local objs = { frame = f, texture = f:CreateTexture(), fontString = f:CreateFontString() }
    for kind, o in pairs(objs) do
        local r = {}
        for _, v in ipairs({ -1, 2, 0.5, 0, 1 }) do
            local e = G.errText(o.SetAlpha, o, v)
            r[#r + 1] = { set = v, err = e, got = first(o, "GetAlpha") }
        end
        out[kind] = r
    end
    out.effective = first(f, "GetEffectiveAlpha")
    return out
end)

-- Gap W7: font metrics. Calls SetFont, GetStringWidth, GetStringHeight, GetUnboundedStringWidth, GetWrappedWidth, GetNumLines and
-- IsTruncated on a font string for four fonts, three sizes and two strings, then again with a narrow width (wrap).
local W7_FONTS = { "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF", "Fonts\\MORPHEUS.TTF", "Fonts\\SKURRI.TTF" }
local W7_TEXTS = { "Hello", "The quick brown fox jumps over the lazy dog" }
G.idle("W7", function()
    local f = CreateFrame("Frame", nil, UIParent)
    local fs = f:CreateFontString(nil, "OVERLAY")
    local out = { samples = {} }
    for _, path in ipairs(W7_FONTS) do
        for _, size in ipairs({ 8, 12, 24 }) do
            local s = { font = path, size = size, set = first(fs, "SetFont", path, size, "") }
            s.fontBack = callm(fs, "GetFont")
            s.texts = {}
            for _, text in ipairs(W7_TEXTS) do
                pcall(fs.SetWidth, fs, 0)
                pcall(fs.SetText, fs, text)
                local t = { len = #text, width = first(fs, "GetStringWidth"), height = first(fs, "GetStringHeight"),
                    unbounded = first(fs, "GetUnboundedStringWidth") }
                pcall(fs.SetWidth, fs, 60)
                pcall(fs.SetWordWrap, fs, true)
                t.wrapHeight = first(fs, "GetStringHeight")
                t.wrapWidth = first(fs, "GetStringWidth")
                t.wrapped = first(fs, "GetWrappedWidth")
                t.lines = first(fs, "GetNumLines")
                t.truncated = first(fs, "IsTruncated")
                s.texts[#s.texts + 1] = t
            end
            out.samples[#out.samples + 1] = s
        end
    end
    return out
end)

-- Gap W9: animation group timing. A 0.5 second Alpha animation on an own frame, played once and then looping; calls Play, Stop,
-- GetElapsed, GetProgress, IsPlaying, IsDone, and records the order of OnPlay, OnLoop, OnFinished and OnStop with frame counts.
G.async("W9", function(finish)
    local out = { events = {}, samples = {} }
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(10, 10)
    f:SetPoint("CENTER")
    local grp = f:CreateAnimationGroup()
    local a = grp:CreateAnimation("Alpha")
    out.setup = { from = G.errText(a.SetFromAlpha, a, 1), to = G.errText(a.SetToAlpha, a, 0), duration = G.errText(a.SetDuration, a, 0.5) }
    local frame, t0, phase, loops, done = 0, nil, 1, 0, false
    local drv = CreateFrame("Frame", nil, UIParent)
    local function note(ev)
        out.events[#out.events + 1] = { ev = ev, phase = phase, frame = frame, t = t0 and (GetTime() - t0) or nil }
    end
    local function stop()
        if done then return end
        done = true
        drv:SetScript("OnUpdate", nil)
        out.looping = first(grp, "GetLooping")
        if first(grp, "IsPlaying") == true then pcall(grp.Stop, grp) end
        pcall(f.Hide, f)
        finish(out)
    end
    for _, ev in ipairs({ "OnPlay", "OnLoop", "OnFinished", "OnStop", "OnPause" }) do
        pcall(grp.SetScript, grp, ev, function()
            if done then return end
            note(ev)
            if ev == "OnFinished" and phase == 1 then
                phase, loops = 2, 0
                pcall(grp.SetLooping, grp, "REPEAT")
                t0 = GetTime()
                pcall(grp.Play, grp)
            elseif ev == "OnLoop" and phase == 2 then
                loops = loops + 1
                if loops >= 2 then pcall(grp.Stop, grp) end
            elseif ev == "OnStop" and phase == 2 then
                C_Timer.After(0, stop)
            end
        end)
    end
    drv:SetScript("OnUpdate", function()
        frame = frame + 1
        if #out.samples < 14 and t0 then
            out.samples[#out.samples + 1] = { phase = phase, frame = frame, t = GetTime() - t0, elapsed = first(a, "GetElapsed"),
                progress = first(a, "GetProgress"), smooth = first(a, "GetSmoothProgress"), playing = first(grp, "IsPlaying"),
                done = first(grp, "IsDone"), alpha = first(f, "GetAlpha") }
        end
    end)
    t0 = GetTime()
    out.play = G.errText(grp.Play, grp)
    out.duration = first(grp, "GetDuration")
    C_Timer.After(6, stop)
end)

-- Gap W10: NineSliceUtil pieces. For each name of NineSliceLayouts: ApplyLayout on an own frame, then the pieces it made (own keys that
-- are frames or regions), the number of regions and the number of entries of the layout.
G.async("W10", function(finish)
    local layouts = _G.NineSliceLayouts
    local out = { layouts = {} }
    if type(layouts) ~= "table" then out.noLayouts = true; finish(out); return end
    local names = sortedKeys(layouts, function(_, v) return type(v) == "table" end)
    out.count = #names
    local util = _G.NineSliceUtil
    out.hasApply = type(util) == "table" and type(util.ApplyLayout) == "function"
    local i = 0
    local function step()
        for _ = 1, 8 do
            i = i + 1
            local name = names[i]
            if not name or i > 80 then finish(out); return end
            local f = CreateFrame("Frame", nil, UIParent)
            local entry = { err = G.errText(function() util.ApplyLayout(f, layouts[name]) end) }
            local pieces = ownKeys(f, 40)
            entry.pieces = pieces
            entry.regions = first(f, "GetNumRegions")
            entry.children = first(f, "GetNumChildren")
            local n = 0
            for _ in pairs(layouts[name]) do n = n + 1 end
            entry.layoutEntries = n
            pcall(f.Hide, f)
            out.layouts[name] = entry
        end
        C_Timer.After(0, step)
    end
    step()
end)

-- Gap W11: region and child order. An EditBox, a Button, an ItemButton and the same three from their Blizzard templates: GetRegions,
-- GetChildren (type, draw layer and the key each sits under).
G.idle("W11", function()
    local out = {}
    local specs = { { "editBox", "EditBox" }, { "button", "Button" }, { "itemButton", "ItemButton" },
        { "editBoxInput", "EditBox", "InputBoxTemplate" }, { "buttonPanel", "Button", "UIPanelButtonTemplate" },
        { "itemButtonTemplate", "Button", "ItemButtonTemplate" } }
    for _, s in ipairs(specs) do
        local f, err = mk(s[2], s[3])
        if f then out[s[1]] = shape(f); pcall(f.Hide, f) else out[s[1]] = { err = err } end
    end
    return out
end)

-- Gap W12: census templates with no source (templates.json has no definition for the name). CreateFrame(kind, nil, UIParent, name)
-- for each, then regions and children in order, own keys, and the functions the frame owns beyond a plain frame of the same kind.
local W12 = {
    era = {
        { "AuthChallengeButtonTemplate", "Button" },
        { "AuthChallengeEditBoxTemplate", "EditBox" },
        { "CompactDispelDebuffTemplate", "Texture" },
        { "CompactUnitFrameDispelOverlayTemplate", "Frame" },
        { "GoldBorderFrameTemplate", "Frame" },
        { "PrivateAuraTemplate", "Frame" },
        { "PrivateAuraUnitWatcherTemplate", "Frame" },
        { "SecureTransferButtonTemplate", "Button" },
        { "StoreAutoCompleteButtonTemplate", "Button" },
        { "StoreBulletPointTemplate", "Frame" },
        { "StoreButtonSmallTemplate", "Button" },
        { "StoreButtonTemplate", "Button" },
        { "StoreCategoryTemplate", "Button" },
        { "StoreCheckButtonTemplate", "CheckButton" },
        { "StoreDropdownListTemplate", "Button" },
        { "StoreDropdownMenuButtonTemplate", "Button" },
        { "StoreDropdownMenuTemplate", "Frame" },
        { "StoreEditBoxTemplate", "EditBox" },
        { "StoreGoldButtonTemplate", "Button" },
        { "StoreInsetFrameTemplate", "Frame" },
        { "StoreProductCardSpecialMagnifierTemplate", "Button" },
        { "StoreProductCardTemplate", "Button" },
        { "StoreQuantitySelectionTemplate", "CheckButton" },
        { "StoreSplashPairCardTemplate", "Button" },
        { "StoreSplashPrimaryCardTemplate", "Button" },
        { "StoreSplashSecondaryCardTemplate", "Button" },
        { "StoreSplashSingleCardTemplate", "Button" },
        { "StoreTooltipBackdrop", "Frame" },
        { "StoreVASRaceFactionIconFrameTemplate", "Frame" },
        { "WowTokenButtonTemplate", "Button" },
    },
    -- Third field marks a recorded forbidden-frame error on Forever 71309.
    forever = {
        { "AuthChallengeButtonTemplate", "Button", true },
        { "AuthChallengeEditBoxTemplate", "EditBox", true },
        { "CompactDispelDebuffTemplate", "Texture" },
        { "CompactUnitFrameAnimatedDispelBorderTemplate", "Frame", true },
        { "CompactUnitFrameDispelOverlayTemplate", "Frame", true },
        { "CustomAuraButtonTemplate", "AuraButton" },
        { "CustomAuraContainerTemplate", "AuraContainer" },
        { "CustomBuyButtonTemplate", "Button", true },
        { "DefaultStoreCardTemplate", "Button", true },
        { "ForbiddenTargetFrameAuraButtonTemplate", "AuraButton", true },
        { "ForbiddenTargetFrameBuffButtonTemplate", "AuraButton", true },
        { "ForbiddenTargetFrameDebuffButtonTemplate", "AuraButton", true },
        { "GoldBorderFrameTemplate", "Frame", true },
        { "HorizontalFullStoreCardWithBuyButtonTemplate", "Button", true },
        { "HorizontalFullStoreCardWithNydusLinkButtonTemplate", "Button", true },
        { "HorizontalLargeStoreCardTemplate", "Button", true },
        { "HorizontalLargeStoreCardWithBuyButtonTemplate", "Button", true },
        { "LargeStoreCardBuyButtonTemplate", "Button", true },
        { "LargeStoreCardNydusLinkButtonTemplate", "Button", true },
        { "LargeStoreCardTemplate", "Button", true },
        { "MediumStoreCardTemplate", "Button", true },
        { "MediumStoreCardWithBuyButtonTemplate", "Button", true },
        { "NydusLinkButtonTemplate", "Button", true },
        { "PingPinFrameTemplate", "Frame", true },
        { "PingSpotFrameTemplate", "Frame", true },
        { "PrivateAuraTemplate", "Frame", true },
        { "PrivateAuraUnitWatcherTemplate", "Frame", true },
        { "SecureTransferButtonTemplate", "Button", true },
        { "SmallStoreCardTemplate", "Button", true },
        { "StoreAutoCompleteButtonTemplate", "Button", true },
        { "StoreBulletPointTemplate", "Frame", true },
        { "StoreButtonSmallTemplate", "Button", true },
        { "StoreButtonTemplate", "Button", true },
        { "StoreCategoryTemplate", "Button", true },
        { "StoreCheckButtonTemplate", "CheckButton", true },
        { "StoreCheckButtonWithLabelTemplate", "CheckButton", true },
        { "StoreDropdownListTemplate", "Button", true },
        { "StoreDropdownMenuButtonTemplate", "Button", true },
        { "StoreDropdownMenuTemplate", "Frame", true },
        { "StoreEditBoxBaseTemplate", "EditBox", true },
        { "StoreEditBoxHorizontalLabelTemplate", "EditBox", true },
        { "StoreEditBoxTemplate", "EditBox", true },
        { "StoreEditBoxWithAutoCompleteTemplate", "EditBox", true },
        { "StoreGoldButtonTemplate", "Button", true },
        { "StoreInsetFrameTemplate", "Frame", true },
        { "StoreProductCardSpecialMagnifierTemplate", "Button", true },
        { "StoreQuantitySelectionTemplate", "CheckButton", true },
        { "StoreSubCategoryTemplate", "Button", true },
        { "StoreTooltipBackdrop", "Frame", true },
        { "StoreVASRaceFactionIconFrameTemplate", "Frame", true },
        { "TargetFrameAuraButtonTemplate", "AuraButton" },
        { "TargetFrameAuraContainerTemplate", "AuraContainer" },
        { "TargetFrameBuffButtonTemplate", "AuraButton" },
        { "TargetFrameDebuffButtonTemplate", "AuraButton" },
        { "UnitPingIconFrameTemplate", "Frame", true },
        { "VerticalFullStoreCardWithBuyButtonTemplate", "Button", true },
        { "VerticalLargePageableStoreCardWithBuyButtonTemplate", "Button", true },
        { "VerticalLargeStoreCardTemplate", "Button", true },
        { "VerticalLargeStoreCardWithBuyButtonTemplate", "Button", true },
        { "WowTokenButtonTemplate", "Button", true },
    },
}
G.async("W12", function(finish)
    local list = W12[G.client()] or {}
    if G.pendingBatch == finish then
        local batch, index = G.batch, 0
        local out = { count = 0, templates = {} }
        local function step()
            if batch ~= G.batch or finish ~= G.pendingBatch or InCombatLockdown() then finish(nil) return end
            repeat index = index + 1 until not list[index] or list[index][3]
            local item = list[index]
            if not item then finish(out); return end
            local frame, err = mk(item[2], item[1])
            if frame then
                pcall(frame.Hide, frame)
                ns.say("templates: unexpected creation of " .. item[1])
                finish(nil)
                return
            end
            out.templates[item[1]] = { err = err }
            out.count = out.count + 1
            C_Timer.After(0.05, step)
        end
        step()
        return
    end
    local out = { count = #list, templates = {} }
    local base = {}
    local i = 0
    local function baseline(kind)
        if base[kind] == nil then
            local f = mk(kind)
            base[kind] = f and ownKeys(f, 400) or false
            if f then pcall(f.Hide, f) end
        end
        return base[kind]
    end
    local function step()
        for _ = 1, 4 do
            i = i + 1
            local item = list[i]
            if not item or i > 100 then finish(out); return end
            local name, kind = item[1], item[2]
            local entry
            if kind == "Texture" or kind == "FontString" then
                entry = { skipped = kind }
            else
                local used = kind
                local f, err = mk(kind, name)
                if not f and kind ~= "Frame" and kind ~= "Button" then used = kind == "AuraContainer" and "Frame" or "Button"; f, err = mk(used, name) end
                if f then
                    local own = ownKeys(f, 400)
                    local bl = baseline(used) or {}
                    local methods, keys = {}, {}
                    for k, t in pairs(own) do
                        if bl[k] == nil then if t == "function" then methods[#methods + 1] = k else keys[k] = t end end
                    end
                    table.sort(methods)
                    entry = { kind = kind, usedKind = used, shape = typesOf(f), keys = keys, methods = methods, objType = objType(f) }
                    pcall(f.Hide, f)
                else
                    entry = { err = err }
                end
            end
            out.templates[name] = entry
        end
        C_Timer.After(0, step)
    end
    step()
end)

-- Gap W13: parent name and own table keys one level down for every named frame of _G (v21, #399/#468). Calls GetParent, GetName
-- and GetObjectType in parts of G.W13_PART frames (G.W13_FRAME per frame-slice), packing each frame entry as a string and resuming
-- over /reload by name. CTProbeDB.w13Pos records progress. A frame whose name holds a forbidden name is skipped.
G.W13_PART = 3000
G.W13_FRAME = 150
-- The list can change across reloads. Keep prior observations by name and sort only unread frames.
local function w13Pending()
    local rec = G.db().W13
    local previous = CTProbeDB.w13Pos and type(rec) == "table" and type(rec.v) == "table"
        and not rec.v.complete and rec.v.frames
    local names, frames, total = {}, {}, 0
    local ok = pcall(function()
        for name, v in pairs(_G) do
            if type(name) == "string" and type(v) == "table" and not name:find("^CTProbe") and isObject(v) and G.text(name) == name then
                total = total + 1
                if type(previous) == "table" and previous[name] then frames[name] = previous[name]
                else names[#names + 1] = name end
            end
        end
    end)
    if not ok or total == 0 then return nil end
    return names, frames, total
end
local function w13Read(name)
    local f = _G[name]
    local e = { type = objType(f) }
    local okp, parent = pcall(function() return f:GetParent() end)
    if okp and parent then
        local okn, pn = pcall(function() return parent:GetName() end)
        if okn and type(pn) == "string" then e.parent = G.text(pn) else e.parentAnonymous = true end
    elseif okp then e.root = true else e.parentErr = true end
    e.keys = ownKeys(f, 30)
    local nested = {}
    for _, k in ipairs(sortedKeys(e.keys, nil)) do
        if e.keys[k] == "table" then
            local okk, sub = pcall(function() return ownKeys(f[k], 12) end)
            if okk and next(sub) then nested[k] = sub end
        end
    end
    if next(nested) then e.nested = nested end
    return ns.packRow and ns.packRow(e) or e
end
local function w13Complete()
    local rec = G.db().W13
    return type(rec) == "table" and type(rec.v) == "table" and rec.v.complete == true
end
local function w13RunPart(onDone, onMore)
    G.refresh()
    local names, frames, total = w13Pending()
    if not names then
        if ns.say then ns.say("gaps: W13 frame list unavailable; previous readings kept") end
        onDone(G.WAIT)
        return
    end
    table.sort(names)
    local pos = 1
    local rec = { v = { total = total, frames = frames, complete = false } }
    G.db().W13 = rec
    local partSize = G.W13_PART or 3000
    local sliceSize = G.W13_FRAME or 150
    local stop = math.min(pos + partSize - 1, #names)
    local function step()
        for _ = 1, sliceSize do
            if pos > stop then break end
            local name = names[pos]
            if name then frames[name] = w13Read(name) end
            pos = pos + 1
        end
        if pos <= stop then
            C_Timer.After(0, step)
            return
        end
        if pos > #names then
            rec.v.complete = true
            if CTProbeDB then CTProbeDB.w13Pos = nil end
            G.rebuildStatus()
            if ns.say then ns.say(("gaps: W13 complete (%d of %d); /reload to save"):format(total, total)) end
            onDone(rec.v)
        else
            local read = total - #names + pos - 1
            CTProbeDB.w13Pos = read + 1
            if ns.say then ns.say(("gaps: W13 part saved (%d of %d); /reload then /ctp gaps read W13"):format(read, total)) end
            if onMore then onMore() else onDone(G.WAIT) end
        end
    end
    step()
end
G.async("W13", function(finish) w13RunPart(finish, nil) end)
G.frameParentsStage = {
    "frameparents",
    function(_, done, again)
        if w13Complete() then done(true); return end
        w13RunPart(function(result) done(result == G.WAIT) end, again)
    end,
    part = true,
    parts = function()
        if w13Complete() then return 0 end
        local partSize = G.W13_PART or 3000
        local names = w13Pending()
        if not names then return 0 end
        local left = CTProbeDB.w13Pos and #names or math.max(0, #names - partSize)
        return math.ceil(left / partSize)
    end,
}
if ns.addCollectStage then ns.addCollectStage(G.frameParentsStage) end

-- Gap W15: dropdown, menu and slider. MenuUtil.CreateContextMenu on an own owner (the frames it made, the return), then
-- UIDropDownMenu_Initialize + UIDropDownMenu_AddButton + ToggleDropDownMenu on an own frame (DropDownList1 and its first button), and the
-- children of three slider templates. The menus close again after 0.3 s.
G.async("W15", function(finish)
    local out = {}
    local focused = G.pendingBatch == finish
    local owner, framesBefore, opened, dd
    if focused then
        if not DropDownList1 or DropDownList1:IsShown() or UIDROPDOWNMENU_OPEN_MENU then finish(nil) return end
    else
        owner = CreateFrame("Frame", nil, UIParent)
        owner:SetSize(40, 20)
        owner:SetPoint("CENTER")
        framesBefore = countFrames()
        local menu = { calls = 0 }
        menu.err = G.errText(function()
            opened = MenuUtil.CreateContextMenu(owner, function(_, root)
                menu.calls = menu.calls + 1
                menu.rootType = type(root)
                if type(root) == "table" then menu.rootMethods = sortedKeys(root, function(_, v) return type(v) == "function" end) end
                pcall(function() root:CreateTitle("CTProbe") end)
                pcall(function() root:CreateButton("CTProbe A", function() end) end)
                pcall(function() root:CreateCheckbox("CTProbe B", function() return false end, function() end) end)
            end)
        end)
        menu.returnType = type(opened)
        menu.returnObject = isObject(opened) and objType(opened) or nil
        if type(opened) == "table" then menu.returnKeys = sortedKeys(opened, function(_, v) return type(v) == "function" end) end
        out.menu = menu
    end
    local drop = { events = {}, inits = 0 }
    local events = drop.events
    local okd = pcall(function()
        dd = CreateFrame("Frame", nil, UIParent, "UIDropDownMenuTemplate")
        drop.template = shape(dd)
        local list = _G.DropDownList1
        if list and list.HookScript then
            pcall(list.HookScript, list, "OnShow", function() if events then events[#events + 1] = "OnShow" end end)
            pcall(list.HookScript, list, "OnHide", function() if events then events[#events + 1] = "OnHide" end end)
        end
        drop.initialize = G.errText(function()
            UIDropDownMenu_Initialize(dd, function(self, level)
                drop.inits = drop.inits + 1
                drop.level = level
                drop.selfIsFrame = self == dd
                local info = UIDropDownMenu_CreateInfo()
                drop.infoKeys = sortedKeys(info)
                info.text = "CTProbe A"
                info.value = 1
                info.func = function() end
                UIDropDownMenu_AddButton(info, level)
                local info2 = UIDropDownMenu_CreateInfo()
                info2.text = "CTProbe B"
                info2.checked = true
                info2.func = function() end
                UIDropDownMenu_AddButton(info2, level)
            end)
        end)
        drop.toggle = G.errText(function() ToggleDropDownMenu(1, nil, dd, "cursor", 0, 0) end)
        drop.initsAfterToggle = drop.inits
        if list then
            drop.shown = first(list, "IsShown")
            drop.numButtons = list.numButtons
            drop.points = first(list, "GetNumPoints")
            drop.strata = first(list, "GetFrameStrata")
            drop.width = first(list, "GetWidth")
            drop.height = first(list, "GetHeight")
            drop.owner = UIDROPDOWNMENU_OPEN_MENU == dd
            drop.menuLevel = UIDROPDOWNMENU_MENU_LEVEL
            local b = _G.DropDownList1Button1
            if b then
                drop.button1 = { text = first(b, "GetText"), keys = ownKeys(b, 60), shape = typesOf(b), enabled = first(b, "IsEnabled") }
            end
        end
    end)
    if focused then
        if dd and UIDROPDOWNMENU_OPEN_MENU == dd then pcall(CloseDropDownMenus) end
        events = nil
        if dd then pcall(dd.Hide, dd) end
        if not okd or not drop.owner or DropDownList1:IsShown() then finish(nil) return end
    end
    drop.ran = okd
    out.dropdown = drop
    out.framesMade = framesBefore and countFrames() and (countFrames() - framesBefore) or nil
    local sliders = {}
    for _, tmpl in ipairs({ "OptionsSliderTemplate", "MinimalSliderTemplate", "UISliderTemplate" }) do
        local f, err = mk("Slider", tmpl)
        if f then sliders[tmpl] = { shape = shape(f), keys = ownKeys(f, 40), orientation = first(f, "GetOrientation"), minmax = callm(f, "GetMinMaxValues") }
        else sliders[tmpl] = { err = err } end
        if f then pcall(f.Hide, f) end
    end
    out.sliders = sliders
    if focused then finish(out) return end
    C_Timer.After(0.3, function()
        pcall(function() if type(opened) == "table" and opened.Close then opened:Close() end end)
        pcall(CloseDropDownMenus)
        pcall(owner.Hide, owner)
        finish(out)
    end)
end)

-- Gap W16: StaticPopup details. Registers one dialog of its own, StaticPopup_Show, then which, data, timeleft, button text, the order of
-- OnShow and OnHide, GetItemFrame, and StaticPopup_Hide.
G.async("W16", function(finish)
    local out = { events = {} }
    local dialogs = _G.StaticPopupDialogs
    if type(dialogs) ~= "table" then out.noDialogs = true; finish(out); return end
    dialogs.CTPROBE_W16 = {
        text = "CTProbe dialog %s", button1 = "CTProbe OK", button2 = "CTProbe Cancel", timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnShow = function(self, data) out.events[#out.events + 1] = { ev = "OnShow", dataType = type(data), selfWhich = self and self.which } end,
        OnHide = function(self, data) out.events[#out.events + 1] = { ev = "OnHide", dataType = type(data) } end,
        OnAccept = function() end,
    }
    local dlg
    out.show = G.errText(function() dlg = StaticPopup_Show("CTPROBE_W16", "one", "two", { probe = 1 }) end)
    out.returnType = type(dlg)
    out.returnObject = isObject(dlg) and objType(dlg) or nil
    if isObject(dlg) then
        out.which = G.text(tostring(dlg.which))
        out.dataType = type(dlg.data)
        out.timeleft = type(dlg.timeleft) == "number" and dlg.timeleft or reduce(dlg.timeleft)
        out.shown = first(dlg, "IsShown")
        out.strata = first(dlg, "GetFrameStrata")
        out.points = first(dlg, "GetNumPoints")
        out.size = callm(dlg, "GetSize")
        out.name = G.text(tostring(first(dlg, "GetName")))
        out.hasItemFrame = type(dlg.GetItemFrame) == "function"
        out.itemFrame = callm(dlg, "GetItemFrame")
        local name = type(dlg.GetName) == "function" and dlg:GetName()
        local function child(key, suffix)
            local c = dlg[key] or (name and _G[name .. suffix])
            return c
        end
        local b1, b2 = child("button1", "Button1"), child("button2", "Button2")
        out.button1 = b1 and { text = first(b1, "GetText"), shown = first(b1, "IsShown"), enabled = first(b1, "IsEnabled") } or { missing = true }
        out.button2 = b2 and { text = first(b2, "GetText"), shown = first(b2, "IsShown") } or { missing = true }
        local tx = child("text", "Text")
        out.text = tx and first(tx, "GetText") or { missing = true }
        out.visibleFn = G.ret("StaticPopup_Visible", "CTPROBE_W16")
        out.findVisible = G.ret("StaticPopup_FindVisible", "CTPROBE_W16")
    end
    out.hide = G.errText(function() StaticPopup_Hide("CTPROBE_W16") end)
    C_Timer.After(0.2, function()
        out.eventsAfterHide = #out.events
        dialogs.CTPROBE_W16 = nil
        finish(out)
    end)
end)

-- Gap W17 (scene): hover and mouse focus. A visible probe frame (100 x 40, centre left, black, "CTProbe: point here"); when the player
-- points at it, OnEnter records GetMouseFoci / GetMouseFocus, IsMouseOver of the frame, of a mouse-disabled child and of a region, then
-- the frame hides itself.
local function foci(list)
    local out = {}
    if type(list) == "table" then
        for i, f in ipairs(list) do
            if i > 8 then break end
            local ok, name = pcall(function() return f:GetName() end)
            out[i] = { type = objType(f), name = ok and type(name) == "string" and G.text(name) or nil }
        end
    end
    return out
end
local function hoverReading(f, child, region)
    G.refresh()
    local out = {}
    local r = pk(pcall(function() return GetMouseFoci() end))
    out.mouseFoci = r[1] and { n = r.n - 1, list = foci(r[2]) } or { missing = true }
    local one = pk(pcall(function() return GetMouseFocus() end))
    out.mouseFocus = one[1] and (one[2] ~= nil and foci({ one[2] })[1] or nilv()) or { missing = true }
    out.self = callm(f, "IsMouseOver")
    out.child = callm(child, "IsMouseOver")
    out.region = callm(region, "IsMouseOver")
    out.selfOffsets = callm(f, "IsMouseOver", 5, -5, -5, 5)
    out.selfMotion = callm(f, "IsMouseMotionFocus")
    out.childMotion = callm(child, "IsMouseMotionFocus")
    out.selfIsFocus = false
    if r[1] and type(r[2]) == "table" then for _, x in ipairs(r[2]) do if x == f then out.selfIsFocus = true end end end
    out.childMouseEnabled = first(child, "IsMouseEnabled")
    return out
end
-- The frame shows only while the session needs it: scenes on, no hover read yet, and a character above level 1 (a fresh character
-- reads the C gaps only). It hides once read, and it takes the mouse for hover only, never for a click.
local function hoverWanted()
    if not G.sceneEnabled("W17") or G.has("W17", "hover") then return false end
    local ok, level = pcall(UnitLevel, "player")
    return ok and type(level) == "number" and level > 1
end
local function hoverUpdate()
    local f = G.hoverFrame
    if not f then return end
    if hoverWanted() then f:Show() else f:Hide() end
end
G.hoverUpdate = hoverUpdate
G.scene("W17", {
    events = { "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP" },
    read = function() hoverUpdate(); return nil end,
    setup = function()
        if G.hoverFrame then return hoverUpdate() end
        local f = CreateFrame("Frame", "CTProbeHoverFrame", UIParent)
        f:SetSize(100, 40)
        f:SetPoint("LEFT", UIParent, "LEFT", 200, 0)
        f:SetFrameStrata("DIALOG")
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 1)
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("CENTER")
        fs:SetText("CTProbe: point here")
        local child = CreateFrame("Frame", nil, f)
        child:SetSize(40, 20)
        child:SetPoint("LEFT", f, "LEFT", 4, 0)
        child:EnableMouse(false)
        f:EnableMouse(true)
        if type(f.SetMouseClickEnabled) == "function" then pcall(f.SetMouseClickEnabled, f, false) end -- hover only
        local seen = false
        f:SetScript("OnEnter", function()
            if seen or not hoverWanted() then return end
            seen = true
            local ok, v = pcall(hoverReading, f, child, bg)
            if ok then G.sceneRead("W17", "hover", v) else G.fail("W17", v) end
            f:Hide()
        end)
        G.hoverFrame = f
        hoverUpdate()
    end,
})

-- Gap W18 (scene): chat edit box link insertion. Hooks ChatEdit_ActivateChat (and ChatFrameUtil.ActivateChat, the name the deprecated
-- alias points to); when the box opens, reads ChatEdit_GetActiveWindow, calls ChatEdit_InsertLink with one fixed item link and
-- records the return and how the text changed, then puts the box text back as it was.
local CHAT_LINK = "|cffffffff|Hitem:6948::::::::1:::::::|h[Hearthstone]|h|r"
local function chatReading(box)
    G.refresh()
    local out = {}
    local active = pk(pcall(function() return ChatEdit_GetActiveWindow() end))
    if not (active[1] and isObject(box) and active[2] == box) then return nil end
    if type(box.GetText) ~= "function" or type(box.SetText) ~= "function" then return nil end
    out.getActive = active[1] and (isObject(active[2]) and { object = objType(active[2]), name = G.text(tostring(first(active[2], "GetName"))), isThisBox = active[2] == box } or scalar(active[2])) or { missing = true }
    local ut = G.resolve("ChatFrameUtil.GetActiveWindow")
    out.frameUtilActive = type(ut) == "function" and (select(2, pcall(ut)) == active[2]) or { missing = true }
    for _, m in ipairs({ "Insert", "SetText", "GetText", "SetFocus", "HasFocus", "GetCursorPosition", "SetCursorPosition", "AddHistoryLine", "GetNumLetters", "HighlightText" }) do
        out[m] = type(box[m]) == "function"
    end
    out.shown = first(box, "IsShown")
    out.hasFocus = first(box, "HasFocus")
    out.chatType = first(box, "GetAttribute", "chatType")
    if out.shown ~= true or out.hasFocus ~= true then return nil end
    local readable, before = pcall(box.GetText, box)
    if not readable or before ~= "" then return nil end
    local fn = G.resolve("ChatEdit_InsertLink") or G.resolve("ChatFrameUtil.InsertLink")
    if type(fn) == "function" then
        local r = pk(pcall(fn, CHAT_LINK))
        -- A hook can replace the draft during insertion. Only remove our exact link.
        local ok, after_s = pcall(box.GetText, box)
        if not ok or (after_s ~= CHAT_LINK and after_s ~= "") then return nil end
        if after_s == CHAT_LINK then
            if not pcall(box.SetText, box, "") then return nil end
            local checked, remaining = pcall(box.GetText, box)
            if not checked or remaining ~= "" then return nil end
        end
        if not r[1] then return nil end
        out.insert = { n = r.n - 1, v = { scalar(r[2]) } }
        out.textBefore = 0
        out.textAfter = #after_s
        out.hasLink = after_s:find("item:6948", 1, true) ~= nil
        out.hasHyperlinkMarkup = after_s:find("|H", 1, true) ~= nil
        out.firstCharIsSlash = after_s:sub(1, 1) == "/"
        out.sameAsLink = after_s == CHAT_LINK
    else
        out.insert = { missing = true }
    end
    return out
end
G.chatReading = chatReading
local chatHooked = {}
local function chatHook(box)
    return function(arg)
        local b = isObject(arg) and arg or box
        C_Timer.After(0.1, function()
            if not G.sceneEnabled("W18") or G.has("W18", "open") then return end
            local ok, v = pcall(chatReading, b)
            if not ok then G.fail("W18", v) elseif v ~= nil then G.sceneRead("W18", "open", v) end
        end)
    end
end
local function chatHookAll()
    if not chatHooked.activate and type(ChatEdit_ActivateChat) == "function" then
        chatHooked.activate = pcall(hooksecurefunc, "ChatEdit_ActivateChat", chatHook())
    end
    if not chatHooked.util and type(_G.ChatFrameUtil) == "table" and type(_G.ChatFrameUtil.ActivateChat) == "function" then
        chatHooked.util = pcall(hooksecurefunc, _G.ChatFrameUtil, "ActivateChat", chatHook())
    end
    local box = _G.ChatFrame1EditBox
    if box and not chatHooked.show and type(box.HookScript) == "function" then
        chatHooked.show = pcall(box.HookScript, box, "OnShow", chatHook(box))
    end
end
G.scene("W18", { events = { "PLAYER_ENTERING_WORLD", "ADDON_LOADED" }, read = function() chatHookAll(); return nil end, setup = chatHookAll })

-- Gap W19: the restricted environment. A SecureHandlerBaseTemplate frame runs Execute on snippets that set an attribute for every
-- name that exists in the restricted environment, and on snippets that raise; also issecure() from an addon chunk and through
-- securecall, issecurevariable, and the methods of the handler frame. Calls nothing that acts: PickupSpell is only tested for existence.
local W19_NAMES = { "newtable", "table", "string", "math", "pairs", "ipairs", "next", "type", "tostring", "tonumber", "select", "unpack",
    "wipe", "tinsert", "tremove", "strsplit", "strjoin", "format", "floor", "GetBindingKey", "GetBindingAction", "PickupSpell",
    "PickupItem", "PickupAction", "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown", "GetTime", "UnitExists", "UnitName",
    "InCombatLockdown", "SecureCmdOptionParse", "GetNumGroupMembers", "GetActionInfo", "RegisterStateDriver", "ClearBindings",
    "SetBindingClick", "CallMethod", "issecure", "print", "error", "pcall", "loadstring", "_G", "getmetatable", "rawget", "setmetatable",
    "copytable", "tContains", "random", "GetCursorInfo", "ClearOverrideBindings", "SetOverrideBindingClick", "control", "owner", "self" }
G.idle("W19", function()
    local out = {}
    local f, err = mk("Frame", "SecureHandlerBaseTemplate")
    if not f then out.err = err; return out end
    if G.batch then
        out.protected = callm(f, "IsProtected")
        pcall(f.Hide, f)
        return out
    end
    local lines = {}
    for i, name in ipairs(W19_NAMES) do
        lines[#lines + 1] = ("if %s ~= nil then self:SetAttribute('ct%d', type(%s)) end"):format(name, i, name)
    end
    out.exec = { hasExecute = type(f.Execute) == "function" }
    out.exec.err = G.errText(function() f:Execute(table.concat(lines, "\n")) end)
    local present = {}
    for i, name in ipairs(W19_NAMES) do
        local v = callm(f, "GetAttribute", "ct" .. i)
        present[name] = v.v and v.v[1] or v
    end
    out.names = present
    out.errors = {
        raise = G.errText(function() f:Execute("error('ctprobe')") end),
        index = G.errText(function() f:Execute("local x = ctprobenothing.y") end),
        syntax = G.errText(function() f:Execute("this is not lua") end),
        global = G.errText(function() f:Execute("ctprobeglobal = 1") end),
        forbidden = G.errText(function() f:Execute("local t = {}; setmetatable(t, {})") end),
    }
    out.issecure = G.ret("issecure")
    out.securecall = G.ret("securecall", _G.issecure)
    out.securecallfunction = G.ret("securecallfunction", _G.issecure)
    out.issecurevariableReload = G.ret("issecurevariable", "ReloadUI")
    out.issecurevariableOwn = G.ret("issecurevariable", "CTProbeDB")
    out.handlerFrames = { SecureHandlerExecute = type(_G.SecureHandlerExecute) == "function", SecureHandlerSetFrameRef = type(_G.SecureHandlerSetFrameRef) == "function",
        WrapScript = type(f.WrapScript) == "function", SetFrameRef = type(f.SetFrameRef) == "function", GetFrameHandle = type(_G.GetFrameHandle) == "function" }
    out.shape = shape(f)
    out.protected = callm(f, "IsProtected")
    pcall(f.Hide, f)
    return out
end)

-- Gap W21: the Settings API. Reads which Settings functions and SettingsPanel exist, SETTINGS_SUBCATEGORY_FMT, and builds two
-- SettingsCategoryMixin objects that are never registered: GetQualifiedName of a child and of a parent.
G.idle("W21", function()
    local out = {}
    local S = _G.Settings
    out.settings = type(S)
    if type(S) == "table" then out.functions = sortedKeys(S, function(_, v) return type(v) == "function" end) end
    out.panel = type(_G.SettingsPanel) == "table" and (objType(_G.SettingsPanel) or "table") or type(_G.SettingsPanel)
    out.format = G.text(_G.SETTINGS_SUBCATEGORY_FMT == nil and "" or tostring(_G.SETTINGS_SUBCATEGORY_FMT))
    out.formatIsNil = _G.SETTINGS_SUBCATEGORY_FMT == nil
    out.mixin = type(_G.SettingsCategoryMixin)
    if type(_G.SettingsCategoryMixin) == "table" then
        out.mixinMethods = sortedKeys(_G.SettingsCategoryMixin, function(_, v) return type(v) == "function" end)
        local parent, child = CreateFromMixins(_G.SettingsCategoryMixin), CreateFromMixins(_G.SettingsCategoryMixin)
        -- Init is never called: it takes the next number of Blizzard's own category counter, which an add-on call would taint.
        -- The tables get the fields Init sets (name, subcategories, ID, order), numbered with negative ids of our own.
        out.init = "not called (it taints the category id counter)"
        parent.subcategories, parent.ID, parent.order, parent.name = {}, -1, -1, "CTProbe Parent"
        child.subcategories, child.ID, child.order, child.name = {}, -2, -2, "CTProbe Child"
        out.parentName = G.ret("SettingsCategoryMixin.GetQualifiedName", parent)
        pcall(function() child:SetParentCategory(parent) end)
        out.childName = G.retText("SettingsCategoryMixin.GetQualifiedName", child)
        out.hasParent = callm(child, "HasParentCategory")
        out.id = callm(parent, "GetID")
        out.order = callm(parent, "GetOrder")
    end
    return out
end)

-- Gap W22 (scene): WorldMapFrame. When the map opens: the numbers the frame owns (questLogWidth and the like), GetCanvasScale of the
-- frame and its scroll container, the data providers and the pin pools (counts and pool names).
local function mapReading(m)
    G.refresh()
    local out = { numbers = {}, objType = objType(m) }
    for _, k in ipairs(sortedKeys(m)) do
        local v = m[k]
        if type(v) == "number" or type(v) == "boolean" then out.numbers[k] = v end
    end
    out.canvasScale = callm(m, "GetCanvasScale")
    local sc = m.ScrollContainer
    out.hasScrollContainer = isObject(sc)
    if isObject(sc) then
        out.containerScale = callm(sc, "GetCanvasScale")
        out.containerScrollScale = callm(sc, "GetCanvasScale")
        out.zoom = callm(sc, "GetCurrentZoom")
    end
    out.size = callm(m, "GetSize")
    out.mapIDKnown = first(m, "GetMapID") ~= nil
    out.maximized = callm(m, "IsMaximized")
    out.questLogShown = isObject(m.QuestLog) and first(m.QuestLog, "IsShown") or nil
    local dp, n = {}, 0
    if type(m.dataProviders) == "table" then
        for p in pairs(m.dataProviders) do n = n + 1; if n <= 60 then dp[#dp + 1] = reduce(p) end end
    end
    out.dataProviders = { count = n, types = dp, kind = type(m.dataProviders) }
    local pools, pn = {}, 0
    if type(m.pinPools) == "table" then
        for name, pool in pairs(m.pinPools) do
            pn = pn + 1
            if pn <= 80 and type(name) == "string" then
                pools[G.text(name)] = { active = type(pool) == "table" and type(pool.GetNumActive) == "function" and select(2, pcall(pool.GetNumActive, pool)) or nil }
            end
        end
    end
    out.pinPools = { count = pn, pools = pools, kind = type(m.pinPools) }
    out.overlayFrames = type(m.overlayFrames) == "table" and #m.overlayFrames or type(m.overlayFrames)
    return out
end
G.mapReading = mapReading
local mapHooked
local function mapHook()
    local m = _G.WorldMapFrame
    if mapHooked or not m or type(m.HookScript) ~= "function" then return end
    mapHooked = pcall(m.HookScript, m, "OnShow", function()
        C_Timer.After(0.3, function()
            if not G.sceneEnabled("W22") or G.has("W22", "open") then return end
            local ok, v = pcall(mapReading, m)
            if ok then G.sceneRead("W22", "open", v) else G.fail("W22", v) end
        end)
    end)
end
G.scene("W22", { events = { "PLAYER_ENTERING_WORLD", "ADDON_LOADED" }, read = function() mapHook(); return nil end, setup = mapHook })

-- Gap W6 (scene): ScrollBox and list layout of the panels the player opens. When ReputationFrame, FriendsFrame or SpellBookFrame
-- shows: for each ScrollBox found below it (GetExtent, GetVisibleExtent, GetPanExtent, the data provider size, GetFrames and how many are
-- shown), each ScrollFrame (scroll range, height), and the number of shown buttons. Counts only: no row text is read.
local SCROLLBOX = { "GetExtent", "GetVisibleExtent", "GetPanExtent", "GetDerivedExtent", "GetDerivedScrollRange", "GetScrollPercentage",
    "GetVisibleExtentPercentage", "HasScrollableExtent", "GetUpperPadding", "GetLowerPadding", "GetFrameCount", "GetHeight", "GetWidth" }
-- Camelot ReputationFrame uses these flags to choose the row template.
-- Do not copy provider rows, which include faction names and standing.
local function reputationKinds(provider, size)
    if type(size) ~= "number" or size < 1 or size > 500 then return end
    local rows = provider:GetCollection()
    if #rows ~= size then return end
    local kinds = {}
    for i, row in ipairs(rows) do
        if type(row.isHeader) ~= "boolean" or type(row.isChild) ~= "boolean" then return end
        kinds[i] = row.isHeader and (row.isChild and "S" or "H") or "E"
    end
    return table.concat(kinds)
end
local function scrollReading(root)
    G.refresh()
    local out = { boxes = {}, scrollFrames = {}, buttons = { total = 0, shown = 0 } }
    local nodes = 0
    local function visit(fr, depth)
        nodes = nodes + 1
        if nodes > 700 or depth > 5 then return end
        local isBox = type(fr.GetDataProvider) == "function" and type(fr.GetExtent) == "function"
        if isBox and #out.boxes < 12 then
            local b = { depth = depth }
            local okn, nm = pcall(fr.GetName, fr)
            b.name = okn and type(nm) == "string" and G.text(nm) or nil
            for _, m in ipairs(SCROLLBOX) do b[m] = compact(callm(fr, m)) end
            local okd, dp = pcall(fr.GetDataProvider, fr)
            if okd and type(dp) == "table" then b.dataProviderSize = compact(callm(dp, "GetSize")) else b.dataProvider = okd and type(dp) or "err" end
            if root == _G.ReputationFrame and fr == root.ScrollBox and G.client() == "forever" then
                local ok, kinds = pcall(reputationKinds, dp, b.dataProviderSize)
                if ok then b.rowKinds = kinds end
            end
            local okf, frames = pcall(fr.GetFrames, fr)
            if okf and type(frames) == "table" then
                local shown, total = 0, 0
                for _, x in pairs(frames) do total = total + 1; if isObject(x) and first(x, "IsShown") == true then shown = shown + 1 end end
                b.frames = { total = total, shown = shown }
            end
            local okv, view = pcall(fr.GetView, fr)
            if okv and type(view) == "table" then b.viewKind = type(view.GetElementExtent) == "function" and "extent" or "other" end
            out.boxes[#out.boxes + 1] = b
        end
        local ot = objType(fr)
        if ot == "ScrollFrame" and #out.scrollFrames < 12 then
            local okn, nm = pcall(fr.GetName, fr)
            out.scrollFrames[#out.scrollFrames + 1] = { name = okn and type(nm) == "string" and G.text(nm) or nil, range = compact(callm(fr, "GetVerticalScrollRange")),
                offset = compact(callm(fr, "GetVerticalScroll")), height = compact(callm(fr, "GetHeight")) }
        end
        if ot == "Button" or ot == "CheckButton" then
            out.buttons.total = out.buttons.total + 1
            if first(fr, "IsShown") == true then out.buttons.shown = out.buttons.shown + 1 end
        end
        local ok, kids = pcall(function() return pk(fr:GetChildren()) end)
        if ok then for i = 1, kids.n do if isObject(kids[i]) then visit(kids[i], depth + 1) end end end
    end
    visit(root, 0)
    out.visited = nodes
    if type(_G.FauxScrollFrame_GetOffset) == "function" then out.fauxOffsetFn = true end
    return out
end
G.scrollReading = scrollReading
local W6_FRAMES = { "ReputationFrame", "FriendsFrame", "SpellBookFrame" }
local w6hooked = {}
local function w6hook()
    for _, name in ipairs(W6_FRAMES) do
        local f = _G[name]
        if f and not w6hooked[name] and type(f.HookScript) == "function" then
            w6hooked[name] = pcall(f.HookScript, f, "OnShow", function()
                C_Timer.After(0.3, function()
                    if not G.sceneEnabled("W6", name) or G.has("W6", name) then return end
                    local ok, v = pcall(scrollReading, f)
                    if ok then G.sceneRead("W6", name, v) else G.fail("W6", v) end
                end)
            end)
        end
    end
end
G.scene("W6", { events = { "PLAYER_ENTERING_WORLD", "ADDON_LOADED" }, read = function() w6hook(); return nil end, setup = w6hook })

-- Gap W23: widget getters. One widget of each type: the methods of its metatable (names), every getter (Get, Is, Has, Can) with no
-- arguments, then about 40 setter and getter pairs: the getter before, the setter error, the getter after.
local W23_TYPES = { "Frame", "Button", "CheckButton", "EditBox", "Slider", "StatusBar", "ScrollFrame", "Cooldown", "MessageFrame",
    "ColorSelect", "SimpleHTML", "Texture", "FontString", "Line" }
local W23_SETTERS = {
    { "SetAlpha", "GetAlpha", { 0.5 } }, { "SetScale", "GetScale", { 2 } }, { "SetWidth", "GetWidth", { 100 } }, { "SetHeight", "GetHeight", { 50 } },
    { "SetSize", "GetSize", { 30, 40 } }, { "SetFrameStrata", "GetFrameStrata", { "HIGH" } }, { "SetFrameLevel", "GetFrameLevel", { 7 } },
    { "SetID", "GetID", { 5 } }, { "SetToplevel", "IsToplevel", { true } }, { "SetMovable", "IsMovable", { true } },
    { "SetResizable", "IsResizable", { true } }, { "EnableMouse", "IsMouseEnabled", { true } }, { "EnableKeyboard", "IsKeyboardEnabled", { true } },
    { "SetClampedToScreen", "IsClampedToScreen", { true } }, { "SetHitRectInsets", "GetHitRectInsets", { 1, 2, 3, 4 } },
    { "SetText", "GetText", { "probe" } }, { "SetMaxLetters", "GetMaxLetters", { 5 } }, { "SetNumeric", "IsNumeric", { true } },
    { "SetMultiLine", "IsMultiLine", { true } }, { "SetValue", "GetValue", { 0.5 } }, { "SetMinMaxValues", "GetMinMaxValues", { 0, 10 } },
    { "SetValueStep", "GetValueStep", { 2 } }, { "SetOrientation", "GetOrientation", { "VERTICAL" } }, { "SetEnabled", "IsEnabled", { false } },
    { "SetIgnoreParentAlpha", "IsIgnoringParentAlpha", { true } }, { "SetIgnoreParentScale", "IsIgnoringParentScale", { true } },
    { "SetDrawLayer", "GetDrawLayer", { "OVERLAY", 2 } }, { "SetVertexColor", "GetVertexColor", { 0.1, 0.2, 0.3, 0.4 } },
    { "SetTextColor", "GetTextColor", { 0.1, 0.2, 0.3, 0.4 } }, { "SetJustifyH", "GetJustifyH", { "RIGHT" } }, { "SetJustifyV", "GetJustifyV", { "TOP" } },
    { "SetWordWrap", "CanWordWrap", { false } }, { "SetNonSpaceWrap", "CanNonSpaceWrap", { true } }, { "SetMaxLines", "GetMaxLines", { 3 } },
    { "SetTexCoord", "GetTexCoord", { 0, 0.5, 0, 0.5 } }, { "SetRotation", "GetRotation", { 1 } }, { "SetBlendMode", "GetBlendMode", { "ADD" } },
    { "SetStatusBarColor", "GetStatusBarColor", { 0.1, 0.2, 0.3, 0.4 } }, { "SetChecked", "GetChecked", { true } },
    { "SetCursorPosition", "GetCursorPosition", { 0 } }, { "SetFontObject", "GetFontObject", { "GameFontNormal" } },
}
-- A widget made from Lua starts shown, and an EditBox grabs the keyboard: switch the focus off at once and hide everything when done.
local function makeWidget(kind)
    local host = CreateFrame("Frame", nil, UIParent)
    if kind == "Texture" then return host:CreateTexture(), host end
    if kind == "FontString" then return host:CreateFontString(), host end
    if kind == "Line" then return host:CreateLine(), host end
    local w = CreateFrame(kind, nil, UIParent)
    if type(w) == "table" and type(w.SetAutoFocus) == "function" then pcall(w.SetAutoFocus, w, false) end
    return w, host
end
local function quietWidget(w, host)
    if type(w) == "table" then
        if type(w.ClearFocus) == "function" then pcall(w.ClearFocus, w) end
        if type(w.EnableKeyboard) == "function" then pcall(w.EnableKeyboard, w, false) end
        if type(w.Hide) == "function" then pcall(w.Hide, w) end
    end
    if type(host) == "table" and type(host.Hide) == "function" then pcall(host.Hide, host) end
end
G.quietWidget = quietWidget
local function plain(value, kind)
    return type(value) == kind and (type(issecretvalue) ~= "function" or not issecretvalue(value))
end

-- #899: isolate the remaining W23 readings without scanning methods or touching a player's edit box.
function G.quickWidgets()
    local build = G.build()
    local saved = CTProbeDB.quickWidgets or {}
    if saved[build] then ns.say("quick: already complete on " .. build .. ". /reload to save.") return end
    if InCombatLockdown() then ns.say("quick: try again outside combat.") return end
    local row, frames = { cursor = {} }, {}
    local function number(v)
        assert(plain(v, "number") and v > -math.huge and v < math.huge)
        return v
    end
    local function widget(kind)
        local f = CreateFrame(kind, nil, UIParent)
        frames[#frames+1] = f
        if kind == "EditBox" then f:SetAutoFocus(false) end
        return f
    end
    local ok = pcall(function()
        local box = widget("EditBox")
        -- Keep the W23 text setter order, including disabling the widget before the cursor write.
        for _, spec in ipairs(W23_SETTERS) do
            local name = spec[1]
            if name == "SetText" or name == "SetMaxLetters" or name == "SetNumeric"
                    or name == "SetMultiLine" or name == "SetEnabled" or name == "SetCursorPosition" then
                box[name](box, unpack(spec[3]))
                row.cursor[name] = number(box:GetCursorPosition())
            end
        end
        local label = widget("Frame"):CreateFontString()
        local _, height = label:GetFont()
        row.height, row.fontHeight, row.lineHeight = number(height), number(label:GetFontHeight()), number(label:GetLineHeight())
        for _, kind in ipairs({ "Button", "CheckButton" }) do
            local x, y = widget(kind):GetPushedTextOffset()
            row[kind] = { number(x), number(y) }
        end
        row.htmlHeight = number(widget("SimpleHTML"):GetContentHeight())
    end)
    for _, f in ipairs(frames) do quietWidget(f) end
    if not ok then ns.say("quick: widget check failed. No sample saved.") return end
    saved[build] = row
    CTProbeDB.quickWidgets = saved
    ns.say("quick: complete on " .. build .. ". /reload to save.")
end
-- Only methods with a per-kind calibration assertion. No metatable discovery,
-- setter trials or calls to unknown getters during the focused refresh.
local sharedReads = { "GetLeft", "GetRight", "GetTop", "GetBottom", "GetName", "GetParentKey",
    "GetPointByName", "GetScript", "HasScript", "IsObjectType", "GetInheritableForbiddenAspects",
    "CanChangeProtectedState", "IsProtected" }
local frameReads = { "GetBoundsRect", "GetAttribute", "IsEventRegistered" }
G.async("W23", function(finish)
    local out = { types = {} }
    local batch = G.pendingBatch == finish and G.batch
    local i = 0
    local function step()
        if batch and (G.batch ~= batch or G.pendingBatch ~= finish or InCombatLockdown()) then finish(nil) return end
        i = i + 1
        local kind = W23_TYPES[i]
        if not kind then finish(out); return end
        local ok, w, host = pcall(makeWidget, kind)
        if batch then
            if not ok or not w then finish(nil) return end
            local getters = {}
            for _, m in ipairs(sharedReads) do getters[m] = compact(callm(w, m)) end
            if kind ~= "Texture" and kind ~= "FontString" and kind ~= "Line" then
                for _, m in ipairs(frameReads) do getters[m] = compact(callm(w, m)) end
            end
            quietWidget(w, host)
            out.types[kind] = { getters = getters }
            C_Timer.After(0, step)
            return
        end
        if not ok or not w then quietWidget(nil, type(host) == "table" and host or nil); out.types[kind] = { err = G.text(tostring(w):sub(1, 100)) }; C_Timer.After(0, step); return end
        local e = { getters = {}, setters = {} }
        local okm, mt = pcall(getmetatable, w)
        local idx = okm and type(mt) == "table" and mt.__index or nil
        local names = {}
        if type(idx) == "table" then for k, v in pairs(idx) do if type(k) == "string" and type(v) == "function" then names[#names + 1] = k end end end
        table.sort(names)
        e.methodCount = #names
        e.methods = names
        for _, m in ipairs(names) do
            if m:find("^Get") or m:find("^Is") or m:find("^Has") or m:find("^Can") then e.getters[m] = compact(callm(w, m)) end
        end
        local trackCursor = false
        for _, s in ipairs(W23_SETTERS) do
            if type(w[s[1]]) == "function" then
                local rec = { before = compact(callm(w, s[2])) }
                rec.err = G.errText(w[s[1]], w, unpack(s[3]))
                rec.after = compact(callm(w, s[2]))
                if kind == "EditBox" and s[1] == "SetText" then trackCursor = true end
                if s[1] == "SetCursorPosition" then trackCursor = false end
                if trackCursor then rec.cursorAfter = compact(callm(w, "GetCursorPosition")) end
                e.setters[s[1]] = rec
            end
        end
        e.size = callm(w, "GetSize")
        quietWidget(w, host)
        out.types[kind] = e
        C_Timer.After(0, step)
    end
    step()
end)

-- Gap W24: panel openers. ShowUIPanel and HideUIPanel on an own panel frame registered in UIPanelWindows (its points, strata, level and
-- shown state before and after), and SetItemRef with one fixed item link (what ItemRefTooltip does), then PixelUtil.SetStatusBarValue on an
-- own status bar if PixelUtil has it.
local function w24Rest(out, finish)
    local PU = _G.PixelUtil
    out.statusBarUtil = type(PU) == "table" and type(PU.SetStatusBarValue) == "function"
    if out.statusBarUtil then
        local sb = CreateFrame("StatusBar", nil, UIParent)
        sb:SetMinMaxValues(0, 10)
        sb:SetSize(100, 10)
        local r = {}
        for _, v in ipairs({ 7, 6.123456, 0, 11 }) do
            r[#r + 1] = { set = v, err = G.errText(PU.SetStatusBarValue, sb, v), got = first(sb, "GetValue") }
        end
        out.statusBar = r
    end
    C_Timer.After(0.1, function() finish(out) end)
end
G.async("W24", function(finish)
    local focused = G.pendingBatch == finish
    if focused then
        if _G.CTProbePanel or not UIPanelWindows or UIPanelWindows.CTProbePanel then finish(nil) return end
        for _, slot in ipairs({ "left", "center", "right", "doublewide", "fullscreen" }) do
            if GetUIPanel(slot) then finish(nil) return end
        end
    end
    local out = {}
    local panel = CreateFrame("Frame", "CTProbePanel", UIParent)
    panel:SetSize(200, 100)
    panel:SetPoint("CENTER")
    local windows = _G.UIPanelWindows
    out.hasWindows = type(windows) == "table"
    if out.hasWindows then windows.CTProbePanel = { area = "left", pushable = 3, whileDead = 1 } end
    local function state(f)
        return { shown = first(f, "IsShown"), points = first(f, "GetNumPoints"), point = callm(f, "GetPoint", 1), strata = first(f, "GetFrameStrata"),
            level = first(f, "GetFrameLevel"), parent = scalar(f:GetParent()), layout = first(f, "GetAttribute", "UIPanelLayout-defined") }
    end
    pcall(panel.Hide, panel) -- CreateFrame returns a shown frame, and ShowUIPanel returns early for a frame that is shown already
    out.before = state(panel)
    out.show = G.errText(function() ShowUIPanel(panel) end)
    out.afterShow = state(panel)
    out.hide = G.errText(function() HideUIPanel(panel) end)
    out.afterHide = state(panel)
    if out.hasWindows then windows.CTProbePanel = nil end
    pcall(panel.Hide, panel)
    if focused then
        if out.show or out.hide or out.afterShow.shown ~= true then finish(nil) else finish(out) end
        return
    end
    local tip = _G.ItemRefTooltip
    local link = "|cffffffff|Hitem:6948::::::::1:::::::|h[Hearthstone]|h|r"
    -- SetItemRef with Shift or Ctrl down would open the dressing room or link to chat: it waits (up to 12 s) until no modifier key is down.
    local tries = 0
    local function modifierDown() return type(IsModifierKeyDown) == "function" and IsModifierKeyDown() end
    local function itemRef()
        if modifierDown() and tries < 48 then tries = tries + 1; C_Timer.After(0.25, itemRef) return end
        if modifierDown() then out.itemRef = { skipped = "a modifier key stayed down" } else
            out.itemRef = { err = G.errText(function() SetItemRef("item:6948::::::::1:::::::", link, "LeftButton") end) }
        end
        if out.itemRef.skipped then
        elseif tip then
            out.itemRef.shown = first(tip, "IsShown")
            out.itemRef.lines = first(tip, "NumLines")
            out.itemRef.title = first(_G.ItemRefTooltipTextLeft1 or {}, "GetText")
            out.itemRef.owner = first(tip, "GetOwner")
            out.itemRef.points = first(tip, "GetNumPoints")
            pcall(tip.Hide, tip)
        else out.itemRef.noTooltip = true end
        out.itemRef.waits = tries
        w24Rest(out, finish)
    end
    itemRef()
end)

-- I17 focused capture. The stock Encounter Timeline owns its Edit Mode preview events.
local EDIT_ENTER = "EditMode.Enter"
local EDIT_FIELDS = { "id", "source", "spellID", "iconFileID", "duration", "maxQueueDuration", "icons", "severity", "isApproximate" }
local EDIT_CVARS = { "combatWarningsEnabled", "encounterTimelineEnabled" }
local editCapture

local function editModeSnapshot(open)
    local frame = EditModeManagerFrame
    if not frame or InCombatLockdown() or frame:IsShown() ~= open then return end
    local timeline = C_EncounterTimeline
    local list = timeline.GetEventList()
    if not plain(list, "table") then return end
    local count = #list
    if count > 6 or not open and count > 0 then return end
    local out = { list = { count = count }, events = {} }
    if open then
        for i = 1, count do
            local id = list[i]
            if not plain(id, "number") then return end
            local info = timeline.GetEventInfo(id)
            -- EncounterTimelineEventSource.EditMode (2). Skip captures with unrelated active events.
            if not plain(info, "table") or not plain(info.source, "number") or info.source ~= 2 then return end
            local row = {}
            for _, key in ipairs(EDIT_FIELDS) do
                local value = info[key]
                if plain(value, key == "isApproximate" and "boolean" or "number") then row[key] = value end
            end
            if row.id ~= id or not row.duration or row.duration < 0 or row.duration >= math.huge
                or row.duration ~= row.duration then return end
            out.events[i] = row
        end
        out.cvars = {}
        for _, name in ipairs(EDIT_CVARS) do
            local ok, value = pcall(C_CVar.GetCVar, name)
            if ok and plain(value, "string") and (value == "0" or value == "1") then
                out.cvars[name] = { n = 1, v = { value } }
            end
        end
    end
    return out
end

function G.editModeSnapshot(open)
    local ok, value = pcall(editModeSnapshot, open)
    if ok then return value end
end

function G.stopEditMode()
    local capture = editCapture
    if not capture then return end
    editCapture = nil
    if G.batch == capture then G.batch = nil end
    pcall(capture.registry.UnregisterCallback, capture.registry, EDIT_ENTER, capture)
    return true
end

function G.readEditMode()
    local build = G.refreshBuild()
    if G.batch or not build then return end
    local registry = EventRegistry
    local saved = G.db().I17
    if saved and saved.v and saved.v.readOnly and saved.v.closed and saved.v.open then
        ns.say("I17: already saved")
        return
    end
    local closed = G.editModeSnapshot(false)
    if not closed or not registry or type(registry.RegisterCallback) ~= "function"
        or type(registry.UnregisterCallback) ~= "function" then
        ns.say("I17: start outside combat with Edit Mode closed and an empty Encounter Timeline")
        return
    end
    local capture = { registry = registry }
    local key = G.charKey()
    local function onEnter()
        if G.batch ~= capture or capture.entered then return end
        capture.entered = true
        C_Timer.After(0.5, function()
            if G.batch ~= capture then return end
            G.stopEditMode()
            if G.refreshBuild() ~= build or G.charKey() ~= key then return end
            local open = G.editModeSnapshot(true)
            if not open then
                ns.say("I17: open timeline could not be read. Repeat the command with Edit Mode closed")
                return
            end
            G.put("I17", { readOnly = true, closed = closed, open = open })
            ns.say("I17: closed and open timeline saved. Close Edit Mode, then /reload to save")
        end)
    end
    editCapture, G.batch = capture, capture
    if not pcall(registry.RegisterCallback, registry, EDIT_ENTER, onEnter, capture) then
        G.stopEditMode()
        ns.say("I17: could not watch Edit Mode")
        return
    end
    C_Timer.After(60, function()
        if G.batch ~= capture then return end
        G.stopEditMode()
        ns.say("I17: timed out waiting for Edit Mode")
    end)
    ns.say("I17: open Edit Mode within 60 seconds and leave it open for one second")
end
