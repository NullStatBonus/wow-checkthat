-- Run the same small scenario for each hand-written copy of a Blizzard function and print what it does (#1129).
--   luajit tools/level_gaps.lua <era|forever>      one line per scenario, split by tabs:
--     name, ok|weak|error|absent, provider, reading
-- tools/level_gaps.py runs it with and without Blizzard's UI code and compares the readings. A reading holds results and visible
-- effects, never a table address or a file path.
local client = ...
local Runner = dofile("tools/entry_runner.lua")
local TOC = { era = "tests/fixtures/MockAddon/Hook.toc", forever = "tests/fixtures/MockAddon/MockAddon_Camelot.toc" }

local function show(v, depth)
    if type(v) == "number" then return ("%.5g"):format(v) end
    if type(v) == "string" then return v end
    if type(v) ~= "table" then return type(v) == "function" and "function" or tostring(v) end
    if type(rawget(v, 0)) == "userdata" or type(v.GetObjectType) == "function" then return "<" .. v:GetObjectType() .. ">" end
    if (depth or 0) > 3 then return "{...}" end
    local out = {}
    for k, x in pairs(v) do if type(x) ~= "function" then out[#out + 1] = tostring(k) .. "=" .. show(x, (depth or 0) + 1) end end
    table.sort(out)
    return "{" .. table.concat(out, ",") .. "}"
end
local function J(...)
    local out = {}
    for i = 1, select("#", ...) do out[i] = show((select(i, ...))) end
    return table.concat(out, " | ")
end
-- Which of the methods an addon can call on this object are missing. pcall: some objects raise for an unknown name.
local POOL = "Acquire Release ReleaseAll GetNumActive IsActive EnumerateActive GetNextActive DoesObjectBelongToPool"
local PROVIDER = "Enumerate GetSize IsEmpty GetCollection Insert InsertTable InsertAtIndex Remove RemoveIndex RemoveByPredicate RemoveIndexRange Flush Find FindIndex FindByPredicate FindElementDataByPredicate FindIndexByPredicate ContainsByPredicate ForEach ReverseForEach SetSortComparator ClearSortComparator HasSortComparator Sort MoveElementDataToIndex"
local VIEW = "SetElementExtent SetElementExtentCalculator SetElementInitializer SetElementFactory SetElementResetter SetPadding GetPadding GetFrames FindFrame ForEachFrame GetDataProvider HasDataProvider"
local function lacks(object, methods)
    local out = {}
    for m in methods:gmatch("%S+") do
        local ok, v = pcall(function() return object[m] end)
        if not ok or type(v) ~= "function" then out[#out + 1] = m end
    end
    return "lacks " .. (out[1] and table.concat(out, ",") or "nothing")
end
local function F(kind, template) local f = CreateFrame(kind or "Frame", nil, UIParent, template); f:SetPoint("CENTER"); f:SetSize(100, 20); return f end
local function points(f)
    local out = {}
    for i = 1, f:GetNumPoints() do
        local p, rel, r, x, y = f:GetPoint(i)
        out[i] = J(p, rel == UIParent and "UIParent" or rel and "other" or "nil", r, x, y)
    end
    return table.concat(out, "; ")
end
-- Whether a call raises. On Era the client's guard hides an error inside Blizzard's code, and `hidden` holds it.
local hidden
local function raises(fn, ...)
    local ok = pcall(fn, ...)
    local bad = not ok or hidden ~= nil
    hidden = nil
    return bad
end
-- Calls to a method while fn runs: each argument list, without self.
local function calls(object, method, fn)
    local old, own, seen = object[method], rawget(object, method), {}
    object[method] = function(self, ...) seen[#seen + 1] = J(...); return old(self, ...) end
    local ok, err = pcall(fn)
    object[method] = own
    if not ok then error(err, 0) end
    return "[" .. table.concat(seen, "; ") .. "]"
end
local function try(fn, ...)
    local function read(ok, ...) return ok and J(...) or "raises" end
    return read(pcall(fn, ...))
end
local function tip(fn)
    local t = GameTooltip
    t:SetOwner(UIParent, "ANCHOR_NONE"); t:ClearLines()
    local r = J(fn(t))
    local out = {}
    for i = 1, t:NumLines() do
        local l = _G["GameTooltipTextLeft" .. i]
        out[i] = J(l:GetText(), l:GetTextColor())
    end
    local shown = t:IsShown()
    t:Hide()
    return J(r, shown, table.concat(out, "; "))
end
local function pool(make, more)
    return function()
        local p = make()
        local a, new = p:Acquire()
        local b = p:Acquire()
        local active = p:GetNumActive()
        if a.Show then a:Show(); a:SetPoint("CENTER") end
        local released = p:Release(a)
        local again, fresh = p:Acquire()
        local n = 0
        for _ in p:EnumerateActive() do n = n + 1 end
        local shown = a.IsShown and a:IsShown()
        local set = a.GetNumPoints and a:GetNumPoints()
        local second = p:Release(b) and try(p.Release, p, b)
        p:ReleaseAll()
        return J(lacks(p, POOL .. (more or "")), new, active, released, again == a, fresh, n, shown, set, second, p:GetNumActive(), p:IsActive(a))
    end
end
local function anchor(make)
    return function()
        local a, f = make("TOPLEFT", UIParent, "CENTER", 3, 4), F()
        a:SetPoint(f, true)
        local set = points(f)
        a:SetPoint(f, false)
        local p, rel, r, x, y = a:Get()
        return J(set, points(f), p, rel == UIParent, r, x, y, points((function() local g = F(); make():SetPoint(g, true); return g end)()))
    end
end
local function timed(fn)
    return function(ctx)
        local f = F(); f:SetAlpha(1); f:Hide()
        fn(f, 0.5, 0.2, 0.8)
        local out = { J(f:IsShown(), f:GetAlpha()) }
        for _ = 1, 3 do ctx.advance(0.25); out[#out + 1] = J(f:IsShown(), f:GetAlpha()) end
        return table.concat(out, "; ")
    end
end
local function cooldown(clear)
    return function()
        local c, out = F("Cooldown", "CooldownFrameTemplate"), {}
        local function add() out[#out + 1] = J(c:IsShown(), c:GetCooldownTimes()) end
        CooldownFrame_Set(c, 10, 30, 1); add()
        if clear then CooldownFrame_Clear(c); add()
        else
            CooldownFrame_Set(c, 10, 30, 0); add()
            CooldownFrame_Set(c, 10, 30, true, true, 2); add(); out[#out + 1] = J(c:GetDrawEdge())
            CooldownFrame_Set(c, 0, 30, 1); add()
        end
        return table.concat(out, "; ")
    end
end
-- A 40-row list in a 200 px box. It reads what an addon sees: rows, their place, scrolling and the bar.
local function list(ctx, build)
    local box, bar = F("Frame", "WowScrollBoxList"), F("EventFrame", "MinimalScrollBar")
    box:SetSize(200, 200)
    local inits, live = 0, {}
    local view = build(function(row, data)
        inits = inits + 1
        row.id = data.id; live[row] = true
    end, box, bar)
    local data = CreateDataProvider()
    for i = 1, 40 do data:Insert({ id = i }) end
    box:SetDataProvider(data)
    ctx.advance(0.1)
    local function rows()
        local ids, n = {}, 0
        box:ForEachFrame(function(row) n = n + 1; ids[#ids + 1] = row.id or -1 end)
        table.sort(ids)
        return J(n, ids[1], ids[#ids])
    end
    local out = { lacks(view, VIEW), rows(), J(inits) }
    box:ScrollToEnd(); ctx.advance(0.1)
    out[#out + 1] = rows()
    box:ScrollToBegin(); ctx.advance(0.1)
    local first = box:FindFrame(data:Find(1))
    local top = first and first:GetTop() and box:GetTop() and box:GetTop() - first:GetTop()
    data:Insert({ id = 41 }); ctx.advance(0.1)
    out[#out + 1] = J("top", top, "row kept", first ~= nil and first == box:FindFrame(data:Find(1)), first and first:IsShown())
    out[#out + 1] = J("scrollable", box:HasScrollableExtent(), "pct", box:GetScrollPercentage())
    return table.concat(out, "; "), box, bar, view, data
end
local function plain() return function(init, box, bar)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(20); view:SetElementInitializer("Frame", init)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    return view
end end
local function scrollChild(connect)
    return function(ctx)
        local box, bar = F("Frame", "WowScrollBox"), F("EventFrame", "MinimalScrollBar")
        box:SetSize(200, 200)
        local child = CreateFrame("Frame", nil, box); child:SetSize(200, 600); child.scrollable = true
        local view = CreateScrollBoxLinearView(1, 2, 3, 4, 5)
        view:SetPanExtent(50)
        connect(box, bar, view)
        ctx.advance(0.1)
        local out = { J(box:HasScrollableExtent(), box:GetScrollPercentage(), box:GetVisibleExtentPercentage()) }
        box:ScrollToEnd(); ctx.advance(0.1)
        out[2] = J(box:GetScrollPercentage(), box:GetDerivedScrollOffset(), bar:GetScrollPercentage())
        bar:SetScrollPercentage(0.5); ctx.advance(0.1)
        out[3] = J(box:GetScrollPercentage())
        return table.concat(out, "; ")
    end
end
local function faux()
    if not LevelGapFaux then
        local f = CreateFrame("ScrollFrame", "LevelGapFaux", UIParent, "FauxScrollFrameTemplate")
        f:SetSize(200, 100); f:SetPoint("CENTER")
    end
    return LevelGapFaux
end
local function difficulty(fn)
    return function(ctx)
        ctx.character({ player = { level = 30 } })
        local out = {}
        for _, level in ipairs({ 1, 20, 24, 28, 30, 33, 35, 60, -1 }) do
            local c, font = fn(level)
            out[#out + 1] = J(level, c and c.r, c and c.g, c and c.b, type(font))
        end
        return table.concat(out, "; ")
    end
end
local function toggle(run, frame)
    return function(ctx)
        local out = {}
        for _ = 1, 2 do run(); ctx.advance(0.1); local f = frame(); out[#out + 1] = J(f ~= nil, f and f:IsShown()) end
        return table.concat(out, "; ")
    end
end
local function auras(ctx)
    ctx.character({ auras = { player = {
        { name = "One", spellId = 101, instanceID = 11, count = 2, helpful = true }, { name = "Two", spellId = 102, instanceID = 12, helpful = true },
        { name = "Three", spellId = 103, instanceID = 13, helpful = true } } } })
end

local C = {}
C["AnchorUtil.CreateAnchor"] = anchor(function(...) return AnchorUtil.CreateAnchor(...) end)
C.CreateAnchor = anchor(function(...) return CreateAnchor(...) end)
C.ApproximatelyEqual = function() return J(ApproximatelyEqual(1, 1), ApproximatelyEqual(1, 1.0000001), ApproximatelyEqual(1, 1.05), ApproximatelyEqual(1, 1.05, 0.1), ApproximatelyEqual(-1, 1)) end
C["AuraUtil.ForEachAura"] = function(ctx)
    auras(ctx)
    local out = {}
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function(name, _, count, _, _, _, _, _, _, id) out[#out + 1] = J(name, count, id) end)
    AuraUtil.ForEachAura("player", "HELPFUL", 1, function(aura) out[#out + 1] = J(aura.name, aura.auraInstanceID); return aura.name == "Two" end, true)
    AuraUtil.ForEachAura("player", "HELPFUL", 2, function(name) out[#out + 1] = J("max", name) end)
    AuraUtil.ForEachAura("player", "HELPFUL", 0, function(name) out[#out + 1] = J("zero", name) end)
    return table.concat(out, "; ")
end
C["AuraUtil.UnpackAuraData"] = function()
    return J(select("#", AuraUtil.UnpackAuraData(nil)), AuraUtil.UnpackAuraData({ name = "N", icon = 1, applications = 2, dispelName = "Magic", duration = 3, expirationTime = 4,
        sourceUnit = "player", isStealable = true, nameplateShowPersonal = false, spellId = 5, canApplyAura = true, isBossAura = false, isFromPlayerOrPlayerPet = true, nameplateShowAll = false, timeMod = 6, points = { 7, 8 } }))
end
C["CallbackRegistryMixin.OnLoad"] = function()
    local r, out, owner = CreateFromMixins(CallbackRegistryMixin), {}, {}
    r:OnLoad()
    out[1] = J("ready", type(r.callbackTables))
    r:GenerateCallbackEvents({ "A", "B" })
    r:RegisterCallback("A", function(o, v) out[#out + 1] = J(o == owner, v) end, owner, nil)
    r:RegisterCallback("A", function(o, bound, v) out[#out + 1] = J(bound, v) end, {}, "bound")
    r:TriggerEvent("A", 1)
    local had = r:HasRegistrantsForEvent("A")
    r:UnregisterCallback("A", owner); r:TriggerEvent("A", 2)
    table.sort(out)
    return J(had, r:HasRegistrantsForEvent("B"), try(r.RegisterCallback, r, "None", function() end, owner), try(r.TriggerEvent, r, "None"), table.concat(out, "; "))
end
C.CooldownFrame_Set, C.CooldownFrame_Clear = cooldown(), cooldown(true)
C.CreateAtlasMarkup = function() return J(CreateAtlasMarkup("x", 16, 18, 1, 2), CreateAtlasMarkup("x"), CreateAtlasMarkup("x", 16, 16, 0, 0, 255, 128, 0)) end
C.CreateTextureMarkup = function() return J(CreateTextureMarkup("Interface/X", 64, 32, 16, 18, 0.25, 0.75, 0.5, 1, 1, 2), CreateTextureMarkup("Interface/X", 64, 64, 0, 0, 0, 1, 0, 1)) end
C.CreateColorFromHexString = function()
    local function c(s) local v = CreateColorFromHexString(s); if v then return J(v:GetRGBA()) end return "nil" end
    return J(c("ff336699"), c("80336699"), try(c, "336699"))
end
C.CreateDataProvider = function()
    local d, out = CreateDataProvider({ { v = 3 }, { v = 1 } }), {}
    d:RegisterCallback("OnSizeChanged", function(_, pending) out[#out + 1] = J("size", pending) end, out)
    d:RegisterCallback("OnInsert", function(_, index, data) out[#out + 1] = J("insert", index, data.v) end, out)
    d:RegisterCallback("OnRemove", function(_, data, index) out[#out + 1] = J("remove", index, data.v) end, out)
    d:Insert({ v = 2 }, { v = 5 })
    d:SetSortComparator(function(a, b) return a.v < b.v end)
    d:Insert({ v = 4 })
    d:RemoveIndex(1)
    local order = {}
    d:ForEach(function(x) order[#order + 1] = x.v end)
    local index = d:FindIndex(d:Find(2))
    local byTest = d:FindByPredicate(function(x) return x.v == 5 end)
    d:Flush()
    return J(lacks(d, PROVIDER), table.concat(order, ","), index, byTest, d:GetSize(), d:IsEmpty(), table.concat(out, "; "))
end
C.CreateFramePool = pool(function() return CreateFramePool("Button", UIParent, "UIPanelButtonTemplate") end, " GetTemplate")
C.CreateTexturePool = pool(function() return CreateTexturePool(F(), "ARTWORK") end, " GetTemplate")
C.CreateObjectPool = pool(function() return CreateObjectPool(function() return {} end, function(_, o) o.reset = (o.reset or 0) + 1 end) end)
C.CreateUnsecuredObjectPool = pool(function() return CreateUnsecuredObjectPool(function() return {} end, function(_, o) o.reset = (o.reset or 0) + 1 end) end)
C.CreateUnsecuredRegionPoolInstance = pool(function() return CreateUnsecuredRegionPoolInstance("UIPanelButtonTemplate", function() return F("Button", "UIPanelButtonTemplate") end) end, " GetTemplate")
C.CreateScrollBoxListLinearView = function(ctx) return (list(ctx, plain())) end
C["ScrollUtil.InitScrollBoxListWithScrollBar"] = function(ctx)
    local text, box, bar = list(ctx, plain())
    bar:SetScrollPercentage(1); ctx.advance(0.1)
    local moved = box:GetScrollPercentage()
    box:SetScrollPercentage(0); ctx.advance(0.1)
    return J(moved, bar:GetScrollPercentage(), bar:HasScrollableExtent())
end
C["ScrollUtil.AddManagedScrollBarVisibilityBehavior"] = function(ctx)
    local _, box, bar, _, data = list(ctx, plain())
    ScrollUtil.AddManagedScrollBarVisibilityBehavior(box, bar, { CreateAnchor("TOPLEFT", UIParent, "TOPLEFT", 1, -1) }, { CreateAnchor("TOPLEFT", UIParent, "TOPLEFT", 2, -2) })
    ctx.advance(0.1)
    local out = J(bar:IsShown(), points(box))
    data:Flush(); data:Insert({ id = 1 }); ctx.advance(0.1)
    return J(out, bar:IsShown(), points(box))
end
C.CreateScrollBoxLinearView = scrollChild(function(box, bar, view) ScrollUtil.InitScrollBoxWithScrollBar(box, bar, view) end)
C["ScrollUtil.InitScrollBoxWithScrollBar"] = C.CreateScrollBoxLinearView
C["ScrollUtil.RegisterScrollBoxWithScrollBar"] = scrollChild(function(box, bar, view)
    box:Init(view); bar:Init(box:GetVisibleExtentPercentage(), box:CalculatePanExtentPercentage())
    ScrollUtil.RegisterScrollBoxWithScrollBar(box, bar)
end)
C.CreateVector2D = function()
    local a, b = CreateVector2D(3, 4), CreateVector2D(1, 2)
    local len, dot = a:GetLength(), a:Dot(b)
    a:Add(b); local sum = J(a:GetXY()); a:Subtract(b); a:ScaleBy(2); local scaled = J(a:GetXY()); a:Normalize()
    return J(len, dot, sum, scaled, a:GetXY())
end
C.CursorUpdate = function()
    local seen = {}
    local reset, inspect = ResetCursor, ShowInspectCursor
    ResetCursor = function() seen[#seen + 1] = "reset" end
    ShowInspectCursor = function() seen[#seen + 1] = "inspect" end
    local f = F("Button"); f.hasItem = true
    local ok, err = pcall(function() CursorUpdate(f); CursorUpdate(F("Button")) end)
    ResetCursor, ShowInspectCursor = reset, inspect
    return J(ok or err, table.concat(seen, ","))
end
C.DeltaLerp = function() return J(DeltaLerp(0, 10, 0.1, 1 / 60), DeltaLerp(0, 10, 0.1, 1), DeltaLerp(5, 5, 0.5, 0.1)) end
C.FrameDeltaLerp = function(ctx) ctx.advance(0.1); return J(FrameDeltaLerp(0, 10, 0.1), FrameDeltaLerp(5, 5, 0.5)) end
C.DevTools_Dump = function()
    return calls(DEFAULT_CHAT_FRAME, "AddMessage", function() DevTools_Dump({ 1, "two", { a = true } }, "value"); DevTools_Dump(nil); DevTools_Dump("text") end)
end
C.EditBox_ClearFocus = function() local e = F("EditBox"); e:SetFocus(); local had = e:HasFocus(); EditBox_ClearFocus(e); return J(had, e:HasFocus()) end
C["EventUtil.ContinueOnAddOnLoaded"] = function(ctx)
    local out = {}
    EventUtil.ContinueOnAddOnLoaded("LevelGapLater", function(...) out[#out + 1] = J("later", ...) end)
    ctx.fire("ADDON_LOADED", "Other", false); out[#out + 1] = "other"
    ctx.fire("ADDON_LOADED", "LevelGapLater", false); ctx.fire("ADDON_LOADED", "LevelGapLater", false)
    return table.concat(out, "; ")
end
C["EventUtil.RegisterOnceFrameEventAndCallback"] = function(ctx)
    local out = {}
    EventUtil.RegisterOnceFrameEventAndCallback("ZONE_CHANGED", function(...) out[#out + 1] = J("zone", ...) end)
    EventUtil.RegisterOnceFrameEventAndCallback("UNIT_AURA", function(...) out[#out + 1] = J("aura", ...) end, "target")
    ctx.fire("ZONE_CHANGED"); ctx.fire("ZONE_CHANGED"); ctx.fire("UNIT_AURA", "player", {}); ctx.fire("UNIT_AURA", "target", {}); ctx.fire("UNIT_AURA", "target", {})
    return table.concat(out, "; ")
end
C.ExecuteFrameScript = function()
    local f, out = F(), {}
    f:SetScript("OnEvent", function(self, ...) out[#out + 1] = J(self == f, ...) end)
    return J(ExecuteFrameScript(f, "OnEvent", "X", 1), ExecuteFrameScript(f, "OnUpdate", 1), table.concat(out, "; "))
end
C.FCF_SetChatWindowFontSize = function()
    FCF_SetChatWindowFontSize(nil, ChatFrame1, 18)
    local _, size = ChatFrame1:GetFont()
    return J(size, (select(2, GetChatWindowInfo(1))))
end
C.FCF_SetWindowName = function()
    local old = GetChatWindowInfo(1)
    FCF_SetWindowName(ChatFrame1, "Gap"); local a = J(ChatFrame1.name, ChatFrame1Tab:GetText(), (GetChatWindowInfo(1)))
    FCF_SetWindowName(ChatFrame1, "Quiet", true); local b = J(ChatFrame1.name, ChatFrame1Tab:GetText(), (GetChatWindowInfo(1)))
    FCF_SetWindowName(ChatFrame1, old)
    return J(a, b)
end
C.FauxScrollFrame_Update = function()
    local f, out = faux(), {}
    for _, n in ipairs({ 3, 20 }) do
        local shown = FauxScrollFrame_Update(f, n, 5, 16)
        out[#out + 1] = J(shown, f:IsShown(), LevelGapFauxScrollBar:GetMinMaxValues())
        out[#out + 1] = J(LevelGapFauxScrollBar:GetValueStep(), LevelGapFauxScrollBar:GetStepsPerPage(), LevelGapFauxScrollChildFrame and LevelGapFauxScrollChildFrame:GetHeight(),
            LevelGapFauxScrollBarScrollUpButton:IsEnabled(), LevelGapFauxScrollBarScrollDownButton:IsEnabled())
    end
    return table.concat(out, "; ")
end
C.FauxScrollFrame_SetOffset = function() local f = faux(); FauxScrollFrame_SetOffset(f, 4); return J(f.offset, FauxScrollFrame_GetOffset(f)) end
C.FauxScrollFrame_GetOffset = function() local f = faux(); f.offset = nil; local a = FauxScrollFrame_GetOffset(f); f.offset = 7; return J(a, FauxScrollFrame_GetOffset(f)) end
C.FauxScrollFrame_OnVerticalScroll = function()
    local f, n = faux(), 0
    FauxScrollFrame_Update(f, 20, 5, 16)
    FauxScrollFrame_OnVerticalScroll(f, 40, 16, function(self) n = n + 1 end)
    return J(n, FauxScrollFrame_GetOffset(f), LevelGapFauxScrollBar:GetValue())
end
C.GameTooltip_AddBlankLineToTooltip = function() return tip(function(t) GameTooltip_SetTitle(t, "T"); return GameTooltip_AddBlankLineToTooltip(t) end) end
C.GameTooltip_AddColoredLine = function() return tip(function(t) GameTooltip_AddColoredLine(t, "Line", CreateColor(1, 0, 0), true) end) end
C.GameTooltip_AddInstructionLine = function() return tip(function(t) GameTooltip_AddInstructionLine(t, "Line") end) end
C.GameTooltip_AddNormalLine = function() return tip(function(t) GameTooltip_AddNormalLine(t, "Line", true) end) end
C.GameTooltip_SetTitle = function() return J(tip(function(t) GameTooltip_SetTitle(t, "Title") end), tip(function(t) t:AddLine("Old"); GameTooltip_SetTitle(t, "Title", CreateColor(0, 1, 0)) end)) end
C.GameTooltip_SetDefaultAnchor = function()
    local t = GameTooltip
    GameTooltip_SetDefaultAnchor(t, UIParent)
    local r = J(t:GetAnchorType(), t:GetOwner() == UIParent, t.default, (points(t):gsub("other", "frame")))
    t:Hide()
    return r
end
C.GameTooltip_ShowCompareItem = function(ctx)
    ctx.character({ equipment = { [16] = { id = 991101, name = "Main", stats = { Strength = 5 } } },
        bags = { [0] = { slots = { { id = 991103, name = "New", equipLoc = "INVTYPE_WEAPONMAINHAND", stats = { Strength = 10 } } } } } })
    local t = GameTooltip
    t:SetOwner(UIParent, "ANCHOR_NONE"); t:SetBagItem(0, 1)
    GameTooltip_ShowCompareItem(t, UIParent); ctx.advance(0.1)
    local r = J(ShoppingTooltip1:IsShown(), (ShoppingTooltip1:GetItem()), ShoppingTooltip2:IsShown())
    t:Hide(); ctx.advance(0.1)
    return J(r, ShoppingTooltip1:IsShown())
end
C.GetAppropriateTooltip = function() return J(GetAppropriateTooltip() == GameTooltip) end
C.GetBindingFromClick = function(ctx)
    ctx.character({ bindings = { list = { { command = "GAPLEFT", category = "BINDING_HEADER_MOVEMENT", key1 = "BUTTON1" }, { command = "GAPTHREE", category = "BINDING_HEADER_MOVEMENT", key1 = "BUTTON3" } } } })
    return J(GetBindingFromClick("LeftButton"), GetBindingFromClick("RightButton"), GetBindingFromClick("MiddleButton"))
end
C.GetCVar = function() return J(GetCVar("nameplateShowEnemies"), GetCVar("LevelGapNone")) end
C.GetCVarBool = function() SetCVar("nameplateShowEnemies", "1"); local a = GetCVarBool("nameplateShowEnemies"); SetCVar("nameplateShowEnemies", "0"); return J(a, GetCVarBool("nameplateShowEnemies"), GetCVarBool("LevelGapNone")) end
C.GetCVarDefault = function() return J(GetCVarDefault("nameplateShowEnemies"), GetCVarDefault("LevelGapNone")) end
C.SetCVar = function() return J(SetCVar("nameplateShowEnemies", true), GetCVar("nameplateShowEnemies"), SetCVar("nameplateShowEnemies", false), GetCVar("nameplateShowEnemies"), try(SetCVar, "LevelGapNone", 1)) end
C.GetClassAtlas = function() return J(GetClassAtlas("warrior"), try(GetClassAtlas, "none")) end
C.GetQuestDifficultyColor = difficulty(function(l) return GetQuestDifficultyColor(l) end)
C.GetCreatureDifficultyColor = difficulty(function(l) return GetCreatureDifficultyColor(l) end)
C.GetRelativeDifficultyColor = difficulty(function(l) return GetRelativeDifficultyColor(30, l) end)
C.GetDifficultyColor = function()
    local out = {}
    for _, name in ipairs({ "Trivial", "Easy", "Fair", "Difficult", "Impossible" }) do
        local c, font = GetDifficultyColor(assert(Enum.RelativeContentDifficulty[name], name))
        out[#out + 1] = J(name, c and c.r, c and c.g, c and c.b, font and font.r, font and font.g, font and font.b)
    end
    return table.concat(out, "; ")
end
C.GetValueOrCallFunction = function()
    local called = 0
    local t = { v = 5, f = function(...) called = called + 1; return J("called", ...) end }
    local function read(...) return select("#", ...) .. ": " .. J(...) end
    return J(read(GetValueOrCallFunction(t, "v")), read(GetValueOrCallFunction(t, "f", 7)), called, read(GetValueOrCallFunction(t, "none")), read(GetValueOrCallFunction(nil, "v")))
end
C.IsSecureCmd = function() return J(try(IsSecureCmd, "/cast"), try(IsSecureCmd, "/say"), try(IsSecureCmd, "/levelgap")) end
C.GetMoneyString = function() return J(GetMoneyString(0), GetMoneyString(12345678), GetMoneyString(12345678, true), GetMoneyString(10000)) end
C.GetWeaponEnchantInfo = function(ctx)
    local none = J(GetWeaponEnchantInfo())
    ctx.character({ player = { weaponEnchants = { main = { expires = 600000, charges = 3, id = 1 } } } })
    local main = J(GetWeaponEnchantInfo())
    ctx.character({ player = { weaponEnchants = false } })
    return none .. "; " .. main
end
C.MergeTable = function() local t = { a = 1, b = 2 }; local r = MergeTable(t, { b = 3, c = 4 }); return J(t, r == t) end
C["NineSliceUtil.ApplyLayout"] = function()
    local f = F()
    NineSliceUtil.ApplyLayout(f, { TopLeftCorner = { atlas = "gap-corner", x = -3, y = 4 }, TopEdge = { atlas = "_gap-edge" }, Center = { layer = "BACKGROUND", atlas = "gap-center", x = 1, y = -1, x1 = 2, y1 = -2 } })
    local out = {}
    for _, k in ipairs({ "TopLeftCorner", "TopEdge", "Center", "BottomEdge" }) do
        local p = f[k]
        out[#out + 1] = J(k, p ~= nil and p:GetDrawLayer(), p and (points(p):gsub("other", "frame")))
    end
    return table.concat(out, "; ")
end
C["PixelUtil.GetNearestPixelSize"] = function() return J(PixelUtil.GetNearestPixelSize(10.3, 1), PixelUtil.GetNearestPixelSize(0.1, 1, 1), PixelUtil.GetNearestPixelSize(0, 1, 1), PixelUtil.GetNearestPixelSize(-0.1, 0.7, 2)) end
C["PixelUtil.GetPixelToUIUnitFactor"] = function() return J(PixelUtil.GetPixelToUIUnitFactor()) end
C["PixelUtil.SetHeight"] = function() local f = F(); PixelUtil.SetHeight(f, 10.37); local a = f:GetHeight(); PixelUtil.SetHeight(f, 0.01, 2); return J(a, f:GetHeight()) end
C["PixelUtil.SetWidth"] = function() local f = F(); PixelUtil.SetWidth(f, 10.37); local a = f:GetWidth(); PixelUtil.SetWidth(f, 0.01, 2); return J(a, f:GetWidth()) end
C["PixelUtil.SetSize"] = function() local f = F(); PixelUtil.SetSize(f, 10.37, 5.61); local a = J(f:GetSize()); PixelUtil.SetSize(f, 0.01, 0.01, 2, 3); return J(a, f:GetSize()) end
C["PixelUtil.SetPoint"] = function() local f = F(); f:ClearAllPoints(); PixelUtil.SetPoint(f, "TOPLEFT", UIParent, "CENTER", 1.37, -2.61); return points(f) end
C.QuestLog_Update = function(ctx)
    ctx.character({ quests = { { id = 501, title = "Gap quest", level = 10 } } })
    ShowUIPanel(QuestLogFrame); QuestLog_Update(); ctx.advance(0.1)
    local r = J(QuestLogFrame:IsShown(), EmptyQuestLogFrame and EmptyQuestLogFrame:IsShown(), QuestLogFrameAbandonButton and QuestLogFrameAbandonButton:IsEnabled(), GetQuestLogSelection())
    HideUIPanel(QuestLogFrame)
    return r
end
C.RaidNotice_AddMessage = function(ctx)
    if not RaidWarningFrame.slot1 then -- Forever hands the message to the frame's own method
        return calls(RaidWarningFrame, "AddMessage", function() RaidNotice_AddMessage(RaidWarningFrame, "First", { r = 1, g = 0, b = 0 }, 3) end)
    end
    RaidNotice_AddMessage(RaidWarningFrame, "First", { r = 1, g = 0, b = 0 }); RaidNotice_AddMessage(RaidWarningFrame, "Second", { r = 0, g = 1, b = 0 }, 3)
    local function read() return J(RaidWarningFrame.slot1:GetText(), RaidWarningFrame.slot1:IsShown(), RaidWarningFrame.slot2:GetText(), RaidWarningFrame.slot2:IsShown()) end
    local a = read(); ctx.advance(20)
    return J(a, read())
end
C["RaidWarningUtil.AddMessage"] = function() return calls(RaidWarningFrame, "AddMessage", function() RaidWarningUtil.AddMessage("First", CreateColor(1, 0, 0), 3) end) end
C.RoundToSignificantDigits = function() return J(RoundToSignificantDigits(1.23456, 2), RoundToSignificantDigits(1234.5, 0), RoundToSignificantDigits(-1.55, 1)) end
C.RunNextFrame = function(ctx) local n = 0; RunNextFrame(function(...) n = n + 1 + select("#", ...) end); local now = n; ctx.advance(0.1); return J(now, n) end
C.SafeUnpack = function() return J(try(SafeUnpack, { n = 3, 1, nil, 3 }), try(SafeUnpack, { 1, 2 }), try(SafeUnpack, { n = 3, 1, 2, 3 }, 2)) end
C.ScrollingEdit_OnCursorChanged = function() local e = F("EditBox"); ScrollingEdit_OnCursorChanged(e, 1, -20, 3, 14); return J(e.cursorOffset, e.cursorHeight, e.handleCursorChange) end
C.SearchBoxTemplate_OnTextChanged = function()
    local e = F("EditBox", "SearchBoxTemplate")
    local function read() return J(e.Instructions:IsShown(), e.clearButton:IsShown(), e.searchIcon:GetVertexColor()) end
    e:SetText("abc"); SearchBoxTemplate_OnTextChanged(e); local a = read()
    e:SetText(""); SearchBoxTemplate_OnTextChanged(e)
    return J(a, read())
end
C.SecondsToTime = function() local out = {}; for _, s in ipairs({ 0, 1, 59, 60, 3661, 90061, 200000 }) do out[#out + 1] = J(SecondsToTime(s), SecondsToTime(s, true), SecondsToTime(s, false, true), SecondsToTime(s, false, false, 1), SecondsToTime(s, false, false, 2, true)) end return table.concat(out, "; ") end
C.SecondsToTimeAbbrev = function() local out = {}; for _, s in ipairs({ 0, 1, 59, 60, 90, 3661, 90061, 200000 }) do out[#out + 1] = J(SecondsToTimeAbbrev(s)) end return table.concat(out, "; ") end
C.SelectGossipOption = function(ctx)
    ctx.character({ gossip = { options = { { gossipOptionID = 7, name = "First" }, { gossipOptionID = 8, name = "Second" } } } })
    ShowUIPanel(GossipFrame); ctx.advance(0.1)
    local shown = GossipFrame:IsShown()
    local seen = calls(GossipFrame, "SelectGossipOption", function() SelectGossipOption(2) end)
    HideUIPanel(GossipFrame)
    return J(shown, seen, calls(GossipFrame, "SelectGossipOption", function() SelectGossipOption(1) end))
end
C.SetClampedTextureRotation = function()
    local t, out = F():CreateTexture(), {}
    t:SetSize(32, 16)
    for _, d in ipairs({ 0, 90, 180, 270, 0 }) do SetClampedTextureRotation(t, d); out[#out + 1] = J(t.rotationDegrees, J(t:GetSize()), t:GetTexCoord()) end
    return J(table.concat(out, "; "), try(SetClampedTextureRotation, t, 45))
end
C.SetItemRef = function(ctx)
    SetItemRef("item:19019", "|Hitem:19019|h[x]|h", "LeftButton"); ctx.advance(0.1)
    local a = J(ItemRefTooltip:IsShown(), (select(2, ItemRefTooltip:GetItem())) ~= nil)
    SetItemRef("item:19019", "|Hitem:19019|h[x]|h", "LeftButton"); ctx.advance(0.1)
    local b = J(ItemRefTooltip:IsShown()); ItemRefTooltip:Hide()
    return J(a, b)
end
C.SetUIPanelAttribute = function() local f = F(); SetUIPanelAttribute(f, "width", 123); local a = f:GetAttribute("UIPanelLayout-width"); SetUIPanelAttribute(CharacterFrame, "extraWidth", 7); return J(a, f:GetAttribute("UIPanelLayout-defined"), CharacterFrame:GetAttribute("UIPanelLayout-extraWidth")) end
C["TextureLoadingGroupMixin.RemoveTexture"] = function()
    local g, a, b = CreateFromMixins(TextureLoadingGroupMixin), F():CreateTexture(), F():CreateTexture()
    local function count() local n = 0; for _ in g:EnumerateTextures() do n = n + 1 end return n end
    g:RemoveTexture(a); g:AddTexture(a); g:AddTexture(b)
    local two = count(); g:RemoveTexture(a); local one = count(); g:RemoveTexture(b)
    return J(two, one, count(), g:IsFullyLoaded())
end
C.ToggleBag = toggle(function() ToggleBag(0) end, function() return ContainerFrame1 end)
C.ToggleCharacter = toggle(function() ToggleCharacter("PaperDollFrame") end, function() return CharacterFrame end)
C.ToggleQuestLog = toggle(function() ToggleQuestLog() end, function() return client == "era" and QuestLogFrame or QuestMapFrame end)
C["TooltipUtil.GetDisplayedItem"] = function()
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE"); GameTooltip:SetHyperlink("item:19019")
    local name, link, id = TooltipUtil.GetDisplayedItem(GameTooltip)
    GameTooltip:Hide()
    return J(name, link ~= nil, id, TooltipUtil.GetDisplayedItem(GameTooltip))
end
C.UIFrameFadeIn, C.UIFrameFadeOut = timed(function(...) UIFrameFadeIn(...) end), timed(function(...) UIFrameFadeOut(...) end)
C.UIParentLoadAddOn = function() return J(UIParentLoadAddOn("Blizzard_MacroUI"), C_AddOns.IsAddOnLoaded("Blizzard_MacroUI"), try(UIParentLoadAddOn, "LevelGapNone")) end
C["UiMapPoint.CreateFromCoordinates"] = function() local p = UiMapPoint.CreateFromCoordinates(1429, 0.4, 0.6, 7); local x, y = p.position:GetXY(); return J(p.uiMapID, x, y, p.z) end
C["UnitFrameUtil.GetArenaOpponentSpecDisplayInfo"] = function() return try(UnitFrameUtil.GetArenaOpponentSpecDisplayInfo, 1) end
C["UnitFrameUtil.UpdateUnitFrameRoleIcon"] = function(ctx)
    local f, out = F(), {}
    f.unit, f.optionTable, f.roleIcon = "player", { displayRoleIcon = true, displayRaidRoleIcon = true }, f:CreateTexture()
    f.roleIcon:SetSize(12, 12)
    for _, role in ipairs({ "NONE", "HEALER" }) do
        local old = UnitGroupRolesAssigned
        UnitGroupRolesAssigned = function() return role end
        local ok, err = pcall(UnitFrameUtil.UpdateUnitFrameRoleIcon, f)
        UnitGroupRolesAssigned = old
        out[#out + 1] = J(ok or err, f.roleIcon:IsShown(), f.roleIcon:GetAtlas(), f.roleIcon:GetSize())
    end
    return table.concat(out, "; ")
end
C["UnitFrameUtil.UpdateUnitPvPIndicator"] = function(ctx)
    local f, out = F(), {}
    local e = { prestigePortrait = f:CreateTexture(), prestigeBadge = f:CreateTexture(), pvpIcon = f:CreateTexture() }
    for _, on in ipairs({ false, true }) do
        local old = UnitIsPVP
        UnitIsPVP = function() return on end
        local ok, err = pcall(UnitFrameUtil.UpdateUnitPvPIndicator, e, "player")
        UnitIsPVP = old
        out[#out + 1] = J(ok or err, e.prestigePortrait:IsShown(), e.prestigeBadge:IsShown(), e.pvpIcon:IsShown(), e.pvpIcon:GetAtlas())
    end
    return table.concat(out, "; ")
end
C.Wrap = function() return J(Wrap(5, 4), Wrap(0, 4), Wrap(4, 4), Wrap(-1, 4), Wrap(9, 4)) end
C.WrapTextInColorCode = function() return J(WrapTextInColorCode("text", "ff112233")) end

-- Names used by two addon families. A scenario may overwrite a global: each one runs in its own copy of the client.
local function record(seen, tag) return function(...) seen[#seen + 1] = J(tag, ...) end end
local function joined(seen) return "[" .. table.concat(seen, "; ") .. "]" end
local function anchors(f) return (points(f):gsub("other", "frame")) end
local function textures(f)
    local out = {}
    for _, r in ipairs({ f:GetRegions() }) do
        if r:GetObjectType() == "Texture" then out[#out + 1] = J(r:GetTexture(), r:GetAtlas(), r:IsShown(), r:GetSize()) end
    end
    table.sort(out)
    return table.concat(out, ",")
end
local function color(object, method) if object then return J(object[method or "GetVertexColor"](object)) end return "nil" end

C["AuraUtil.CreateFilterString"] = function() return J(AuraUtil.CreateFilterString("HELPFUL", "PLAYER", "RAID"), AuraUtil.CreateFilterString("HARMFUL"), AuraUtil.CreateFilterString()) end
C["AuraUtil.FindAura"] = function(ctx)
    auras(ctx)
    local function find(want, filter)
        local seen = {}
        local name, _, count, _, _, _, _, _, _, id = AuraUtil.FindAura(function(a, b, c, n) seen[#seen + 1] = J(a, b, c, n); return n == want end, "player", filter, "x", "y", "z")
        return J(name, count, id, joined(seen))
    end
    return J(find("Two", "HELPFUL"), find("None", "HELPFUL"), find("Two", "HARMFUL"))
end
local function border(method)
    return function()
        local t, out = F():CreateTexture(), {}
        for _, kind in ipairs({ "Magic", "Curse", "none", "LevelGap", false }) do
            for _, show in ipairs({ false, true }) do
                t:SetVertexColor(0.1, 0.2, 0.3)
                AuraUtil[method](t, kind or nil, show)
                out[#out + 1] = J(t:GetAtlas(), t:GetVertexColor())
            end
        end
        return table.concat(out, "; ")
    end
end
C["AuraUtil.SetAuraBorderAtlas"], C["AuraUtil.SetAuraBorderColor"] = border("SetAuraBorderAtlas"), border("SetAuraBorderColor")
C["AuraUtil.GetAuraBorderColor"] = function()
    local out = {}
    for _, kind in ipairs({ "Magic", "Curse", "Disease", "Poison", "LevelGap", false }) do
        local c = AuraUtil.GetAuraBorderColor(kind or nil)
        out[#out + 1] = c and J(c:GetRGBA()) or "nil"
    end
    return table.concat(out, "; ")
end
C.BonusRollFrame_StartBonusRoll = function()
    local count = 0
    C_CurrencyInfo.GetCurrencyInfo = function(id) return id ~= 9 and { quantity = count, iconFileID = 134, name = "Seal" } or nil end
    local function read()
        local f = BonusRollFrame
        return J(f:IsShown(), f.state, f.spellID, f.remaining, f.PromptFrame:IsShown(), f.PromptFrame.Timer:GetValue(), f.PromptFrame.Timer:GetMinMaxValues())
    end
    BonusRollFrame_StartBonusRoll(11, "", 30, 5); local none = read()
    count = 3
    BonusRollFrame_StartBonusRoll(12, "", 45, 0)
    return J(none, read(), BonusRollFrame.CurrentCountFrame.Text:GetText())
end
C.BuildColoredListString = function()
    return J(BuildColoredListString(), BuildColoredListString("A", true), BuildColoredListString("A", false), BuildColoredListString("A", nil, "B", true, "C", false))
end
C.CinematicFrame_CancelCinematic = function()
    local seen, can = {}, true
    StopCinematic, CancelScene, VehicleExit = record(seen, "stop"), record(seen, "scene"), record(seen, "vehicle")
    CanCancelScene = function() return can end
    CinematicFrame.isRealCinematic = true; CinematicFrame_CancelCinematic()
    CinematicFrame.isRealCinematic = false; CinematicFrame_CancelCinematic()
    can = false; CinematicFrame_CancelCinematic()
    return joined(seen)
end
C.ConfirmOrLeaveBattlefield = function()
    local seen, winner, rated = {}, nil, true
    GetBattlefieldWinner = function() return winner end
    LeaveBattlefield, StaticPopup_Show = record(seen, "leave"), record(seen, "popup")
    if C_PvP.IsInRatedMatchWithDeserterPenalty then C_PvP.IsInRatedMatchWithDeserterPenalty = function() return rated end end
    local dialog = StaticPopupDialogs.CONFIRM_LEAVE_BATTLEFIELD
    ConfirmOrLeaveBattlefield(); seen[#seen + 1] = J(dialog and dialog.acceptDelay)
    rated = false; ConfirmOrLeaveBattlefield(); seen[#seen + 1] = J(dialog and dialog.acceptDelay)
    winner = 0; ConfirmOrLeaveBattlefield()
    return joined(seen)
end
C.ContainsIf = function()
    local seen = {}
    local function is(want) return function(v) seen[#seen + 1] = v; return v == want end end
    return J(ContainsIf({ 1, 2, 3 }, is(2)), #seen, ContainsIf({ 1, 2 }, is(9)), ContainsIf({}, is(1)), ContainsIf({ a = false }, is(false)))
end
C.FindInTableIf = function()
    local function is(want) return function(v) return v == want end end
    return J(J(FindInTableIf({ 5, 6, 7 }, is(6))), J(FindInTableIf({ a = "x" }, is("x"))), J(FindInTableIf({ 1 }, is(9))), J(FindInTableIf({}, is(1))))
end
C.FCFTab_UpdateColors = function()
    local tab = ChatFrame1Tab
    local function read()
        local left = tab.leftSelectedTexture or tab.ActiveLeft
        return J(left:IsShown(), color(left), color(tab.glow), color(tab.leftHighlightTexture or tab.HighlightLeft), color(tab:GetFontString(), "GetTextColor"))
    end
    FCFTab_UpdateColors(tab, true); local a = read()
    tab.selectedColorTable = { r = 0.2, g = 0.4, b = 0.6 }
    FCFTab_UpdateColors(tab, false)
    return J(a, read())
end
C.FloatingChatFrame_Update = function()
    local function read(id)
        local f, tab = _G["ChatFrame" .. id], _G["ChatFrame" .. id .. "Tab"]
        return J(f.name, tab:GetText(), f:IsShown(), tab:IsShown(), f.isLocked, f.isUninteractable, f.oldAlpha, color(_G["ChatFrame" .. id .. "Background"]))
    end
    local function set(id, name, r, g, b, alpha, shown, locked, mute)
        SetChatWindowName(id, name); SetChatWindowColor(id, r, g, b); SetChatWindowAlpha(id, alpha)
        SetChatWindowShown(id, shown); SetChatWindowLocked(id, locked); SetChatWindowUninteractable(id, mute)
    end
    set(1, "Gap", 1, 0, 0, 0.5, true, true, true)
    FloatingChatFrame_Update(1, true); local a = read(1)
    set(3, "Away", 0, 1, 0, 0.25, false, false, false)
    FloatingChatFrame_Update(3, true); local b = read(3)
    set(3, "Back", 0, 0, 1, 0.75, true, false, false)
    FloatingChatFrame_Update(3); return J(a, b, read(3))
end
C["FrameUtil.RegisterFrameForEvents"] = function(ctx)
    local f, seen = F(), {}
    f:SetScript("OnEvent", function(_, event) seen[#seen + 1] = event end)
    FrameUtil.RegisterFrameForEvents(f, { "ZONE_CHANGED", "BAG_UPDATE" })
    FrameUtil.RegisterFrameForEvents(f, {})
    ctx.fire("ZONE_CHANGED"); ctx.fire("BAG_UPDATE", 0); ctx.fire("PLAYER_MONEY")
    return J(f:IsEventRegistered("ZONE_CHANGED"), f:IsEventRegistered("BAG_UPDATE"), f:IsEventRegistered("PLAYER_MONEY"), joined(seen))
end
C.GetBindingName = function()
    BINDING_NAME_LEVELGAP = "Level gap"
    local function read(...) return select("#", ...) .. ": " .. J(...) end
    return J(read(GetBindingName("LEVELGAP")), read(GetBindingName("LEVELGAPNONE")), read(GetBindingName("JUMP")), read(GetBindingName("")))
end
C.GetQuestIDFromLogIndex = function(ctx)
    ctx.character({ quests = { { id = 501, title = "One", level = 10 }, { id = 502, title = "Two", level = 12 } } })
    return J(GetQuestIDFromLogIndex(1), GetQuestIDFromLogIndex(2), GetQuestIDFromLogIndex(20), try(GetQuestIDFromLogIndex, "1"), try(GetQuestIDFromLogIndex, nil))
end
C.GetTexCoordsByGrid = function() return J(J(GetTexCoordsByGrid(1, 1, 256, 128, 64, 32)), J(GetTexCoordsByGrid(3, 2, 256, 128, 32, 32))) end
local function regions()
    local parent, out = F(), {}
    for i = 1, 5 do out[i] = CreateFrame("Frame", nil, parent); out[i]:SetSize(10, 8) end
    return parent, out
end
local function grid(columns)
    local parent, list = regions()
    local layout = GridLayoutUtil.CreateStandardGridLayout(2, 3, 4, 1, -1, columns)
    GridLayoutUtil.ApplyGridLayout(list, CreateAnchor("TOPLEFT", parent, "TOPLEFT", 5, -6), layout)
    local out = { J(layout and layout.stride, layout and layout.primarySizePadding, layout and layout.secondarySizePadding, layout and layout.primaryMultiplier, layout and layout.secondaryMultiplier, layout and layout.isColumnBased) }
    for i, r in ipairs(list) do out[i + 1] = anchors(r) end
    return table.concat(out, "; ")
end
C["GridLayoutUtil.ApplyGridLayout"] = function()
    local parent = F()
    return J(grid(), grid(true), try(GridLayoutUtil.ApplyGridLayout, {}, CreateAnchor("TOPLEFT", parent, "TOPLEFT"), {}))
end
C["GridLayoutUtil.CreateStandardGridLayout"] = function()
    local plainLayout = GridLayoutUtil.CreateStandardGridLayout(3)
    return J(plainLayout and J(plainLayout.stride, plainLayout.primarySizePadding, plainLayout.secondarySizePadding, plainLayout.primaryMultiplier), try(grid))
end
C.GroupLootContainer_RemoveFrame = function()
    local box, a, b, other = GroupLootContainer, F(), F(), F()
    GroupLootContainer_AddFrame(box, a); GroupLootContainer_AddFrame(box, b)
    local function read()
        local n = 0
        for _ in pairs(box.rollFrames) do n = n + 1 end
        return J(a:IsShown(), b:IsShown(), box:IsShown(), box.maxIndex, n, anchors(a))
    end
    GroupLootContainer_RemoveFrame(box, b); local one = read()
    GroupLootContainer_RemoveFrame(box, other); local stranger = J(other:IsShown(), read())
    GroupLootContainer_RemoveFrame(box, a)
    return J(one, stranger, read())
end
C.HybridScrollFrame_GetOffset = function() return J(J(HybridScrollFrame_GetOffset({ offset = 3.7 })), J(HybridScrollFrame_GetOffset({})), J(HybridScrollFrame_GetOffset({ offset = -1.5 }))) end
C.IsBagOpen = function(ctx)
    local a = J(IsBagOpen(0))
    ToggleBag(0); ctx.advance(0.1)
    local b = J(IsBagOpen(0), IsBagOpen(1))
    ToggleBag(0); ctx.advance(0.1)
    return J(a, b, IsBagOpen(0))
end
local function utility(name)
    return function()
        local row = F("Button")
        row.AttachTemplate = function(self, template) return CreateFrame("Button", nil, self, template) end
        local b = MenuTemplates[name](row)
        if not b then return "nil" end
        local out = { J(b:GetObjectType(), b:GetParent() == row, b:IsShown(), b:GetSize()), textures(b) }
        if row.OnEnter then row.OnEnter() end
        out[3] = J(b:IsShown(), b.Texture and b.Texture:GetTexture(), b.Texture and b.Texture:GetAtlas())
        if row.OnLeave then row.OnLeave() end
        out[4] = J(b:IsShown())
        return table.concat(out, "; ")
    end
end
C["MenuTemplates.AttachAutoHideCancelButton"] = utility("AttachAutoHideCancelButton")
C["MenuTemplates.AttachAutoHideGearButton"] = utility("AttachAutoHideGearButton")
local function element(name, attach, read)
    return function()
        local f = F()
        local r = MenuVariants[name]({ [attach] = function() return f["Create" .. attach:sub(7)](f, nil, "ARTWORK", "GameFontNormal") end })
        if not r then return "nil" end
        return J(r:GetObjectType(), anchors(r), r:GetHeight(), read(r))
    end
end
C["MenuVariants.CreateDivider"] = element("CreateDivider", "AttachTexture", function(r) return r:GetTexture() end)
C["MenuVariants.CreateFontString"] = element("CreateFontString", "AttachFontString", function(r) return r:GetText() end)
C.MoneyFrame_SetMaxDisplayWidth = function()
    local f = {}
    MoneyFrame_SetMaxDisplayWidth(f, 120); local a = f.maxDisplayWidth
    MoneyFrame_SetMaxDisplayWidth(f, nil)
    return J(a, f.maxDisplayWidth)
end
C["NineSliceUtil.ApplyLayoutByName"] = function()
    local out = {}
    for _, name in ipairs({ "TooltipDefaultLayout", "Dialog", "LevelGapNone" }) do
        local f = F()
        local ok = not raises(NineSliceUtil.ApplyLayoutByName, f, name)
        local corner, center = f.TopLeftCorner, f.Center
        out[#out + 1] = J(name, ok, corner and J(corner:GetAtlas(), corner:GetTexture(), anchors(corner)), center ~= nil, f.TopEdge and f.TopEdge:GetDrawLayer())
    end
    return table.concat(out, "; ")
end
C.PlayerFrame_UpdateStatus = function()
    local resting = false
    IsResting = function() return resting end
    local function parts()
        if PlayerStatusTexture then return PlayerStatusTexture, PlayerAttackIcon, PlayerRestIcon end
        local content = PlayerFrame_GetPlayerFrameContentContextual()
        return PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.StatusTexture, content.AttackIcon, content.PlayerPortraitCornerIcon
    end
    local out = {}
    for _, case in ipairs({ { false, false, false }, { true, false, false }, { false, true, false }, { false, false, true } }) do
        resting, PlayerFrame.inCombat, PlayerFrame.onHateList = case[1], case[2], case[3]
        PlayerFrame_UpdateStatus()
        local status, attack, rest = parts()
        out[#out + 1] = J(status:IsShown(), color(status), attack:IsShown(), rest:IsShown())
    end
    return table.concat(out, "; ")
end
C.PutKeyInKeyRing = function(ctx)
    local seen = {}
    C_Container.PickupContainerItem = record(seen, "pickup")
    UIErrorsFrame.AddMessage = function(_, ...) seen[#seen + 1] = J("error", ...) end
    local function ring(size, filled)
        local slots = {}
        for i = 1, filled do slots[i] = { id = 991200 + i, name = "Key " .. i } end
        ctx.character({ bags = { [KEYRING_CONTAINER] = { size = size, slots = slots } } })
        PutKeyInKeyRing()
    end
    ring(8, 1); ring(8, 4); ring(4, 4)
    return joined(seen)
end
C.QuestFrameGreetingPanel_OnShow = function()
    local active, available = 1, 1
    GetNumActiveQuests, GetNumAvailableQuests = function() return active end, function() return available end
    GetActiveTitle, GetAvailableTitle = function(i) return "Active " .. i, false end, function(i) return "New " .. i end
    GetGreetingText = function() return "Hello there" end
    GetActiveQuestID, GetAvailableQuestInfo = function(i) return 500 + i end, function(i) return false, 1, false, false, 600 + i end
    local function read()
        local titles = {}
        if QuestFrameGreetingPanel.titleButtonPool then
            for b in QuestFrameGreetingPanel.titleButtonPool:EnumerateActive() do titles[#titles + 1] = J(b:GetText(), b:GetID(), b.isActive, b:IsShown()) end
        else
            for i = 1, 3 do local b = _G["QuestTitleButton" .. i]; if b:IsShown() then titles[#titles + 1] = J(b:GetText(), b:GetID(), b.isActive) end end
        end
        table.sort(titles)
        return J(GreetingText:GetText(), CurrentQuestsText:IsShown(), AvailableQuestsText:IsShown(), QuestGreetingFrameHorizontalBreak:IsShown(), anchors(AvailableQuestsText), table.concat(titles, ","))
    end
    QuestFrameDetailPanel:Show()
    QuestFrameGreetingPanel_OnShow(); local a = J(QuestFrameDetailPanel:IsShown(), read())
    active, available = 0, 2
    QuestFrameGreetingPanel_OnShow()
    return J(a, read())
end
C.QuestInfo_GetRewardButton = function()
    local f = CreateFrame("Frame", "LevelGapRewards", UIParent)
    f.RewardButtons, f.buttonTemplate = {}, QuestInfoRewardsFrame.buttonTemplate
    local a = QuestInfo_GetRewardButton(f, 1)
    if not a then return "nil" end
    a:Show()
    local again, b = QuestInfo_GetRewardButton(f, 1), QuestInfo_GetRewardButton(f, 2)
    return J(a:GetName(), a:GetObjectType(), a:GetParent() == f, again == a, again:IsShown(), b:GetName(), #f.RewardButtons)
end
C.SafePack = function() return J(SafePack(), SafePack(1, nil, 3), SafePack(nil, nil)) end
local function scrolling(update)
    return function()
        local at, seen = 0, {}
        local scroll = { GetHeight = function() return 100 end, GetVerticalScrollRange = function() return 200 end,
            GetVerticalScroll = function() return at end, SetVerticalScroll = function(_, v) at = v; seen[#seen + 1] = v end }
        local e = { cursorOffset = -260, cursorHeight = 14 }
        if update then
            ScrollingEdit_OnUpdate(e, 0, scroll); seen[#seen + 1] = "idle"
            e.handleCursorChange = true; ScrollingEdit_OnUpdate(e, 0, scroll); seen[#seen + 1] = J(e.handleCursorChange)
            e.cursorOffset, e.handleCursorChange = -10, true
            e.GetParent = function() return scroll end
            ScrollingEdit_OnUpdate(e, 0)
        else
            ScrollingEdit_OnTextChanged(e, scroll); seen[#seen + 1] = J(e.handleCursorChange)
            e.cursorOffset = -10; ScrollingEdit_OnTextChanged(e, scroll)
        end
        return J(joined(seen), e.handleCursorChange)
    end
end
C.ScrollingEdit_OnTextChanged, C.ScrollingEdit_OnUpdate = scrolling(), scrolling(true)
C.SharedTooltip_SetBackdropStyle = function()
    local f, padding = F(), {}
    f.NineSlice = CreateFrame("Frame", nil, f, "NineSlicePanelTemplate")
    f.TopOverlay, f.BottomOverlay = f:CreateTexture(), f:CreateTexture()
    f.SetPadding = function(_, ...) padding[#padding + 1] = J(...) end
    local function read()
        local top = f.TopOverlay
        return J(f.NineSlice:IsShown(), color(f.NineSlice.Center), f.NineSlice.TopLeftCorner and f.NineSlice.TopLeftCorner:GetAtlas(), top:IsShown(), top:GetAtlas(), top:GetScale(), anchors(top), f.BottomOverlay:IsShown())
    end
    SharedTooltip_SetBackdropStyle(f, { overlayAtlasTop = "gap-top", overlayAtlasTopScale = 2, overlayAtlasTopYOffset = 3, padding = { right = 1, bottom = 2, left = 3, top = 4 } })
    local a = read()
    SharedTooltip_SetBackdropStyle(f); local b = read()
    SharedTooltip_SetBackdropStyle(f, nil, true)
    return J(a, b, read(), joined(padding))
end
C.ShouldShowName = function()
    local shouldDisplay, target = false, false
    UnitShouldDisplayName = function() return shouldDisplay end
    UnitIsUnit = function() return target end
    local out = {}
    local function ask(options, extra)
        local f = { unit = "target", optionTable = options }
        for k, v in pairs(extra or {}) do f[k] = v end
        out[#out + 1] = J(ShouldShowName(f))
    end
    ask({}); ask({ displayName = true })
    ask({ displayName = true, displayNameByPlayerNameRules = true })
    ask({ displayName = true, displayNameByPlayerNameRules = true }, { forceShowUnitName = true })
    shouldDisplay = true
    ask({ displayName = true, displayNameByPlayerNameRules = true })
    ask({ displayName = true, displayNameByPlayerNameRules = true }, { IsSimplified = function() return true end })
    SetCVar("UnitNameFocused", "1")
    ask({ displayName = true, displayNameWhenSelected = true }); target = true
    ask({ displayName = true, displayNameWhenSelected = true })
    return table.concat(out, ",")
end
C.TaxiNodeOnButtonEnter = function(ctx)
    ctx.character({ location = { mapID = 1, taxiMapID = 1, maps = { [1] = { taxiNodes = {
        { name = "Start", type = "CURRENT", position = { x = 0.2, y = 0.2 } }, { name = "Stop", type = "DISTANT", position = { x = 0.4, y = 0.1 } },
        { name = "End", type = "REACHABLE", cost = 123, route = { 1, 2, 3 }, position = { x = 0.8, y = 0.7 } },
        { name = "Near", type = "REACHABLE", cost = 13, position = { x = 0.6, y = 0.6 } }, { name = "Locked", type = "UNREACHABLE", position = { x = 0.6, y = 0.2 } },
    } } } } })
    TaxiFrame_OnShow(TaxiFrame)
    local out = {}
    for _, i in ipairs({ 3, 4, 5, 1 }) do
        TaxiNodeOnButtonEnter(_G["TaxiButton" .. i])
        local lines = {}
        for n = 1, GameTooltip:NumLines() do lines[n] = _G["GameTooltipTextLeft" .. n]:GetText() end
        out[#out + 1] = J(GameTooltip:GetOwner() == _G["TaxiButton" .. i], table.concat(lines, ","), TaxiButton2:IsShown(),
            TaxiRoute1 and TaxiRoute1:IsShown(), TaxiRoute2 and TaxiRoute2:IsShown(), TaxiRoute2 and TaxiRoute2:GetNumPoints())
    end
    return table.concat(out, "; ")
end
C.ToggleAllBags = function(ctx)
    local out = {}
    local function press() ToggleAllBags(); ctx.advance(0.1); out[#out + 1] = J(IsBagOpen(0), IsBagOpen(1), ContainerFrame1:IsShown()) end
    press(); press(); UIParent:Hide(); press()
    return table.concat(out, "; ")
end
C.UIDropDownMenu_JustifyText = function()
    local f = CreateFrame("Frame", "LevelGapDrop", UIParent, "UIDropDownMenuTemplate")
    local out = {}
    for _, how in ipairs({ "LEFT", "RIGHT", "CENTER", "NONE" }) do
        UIDropDownMenu_JustifyText(f, how, 9, 7)
        out[#out + 1] = J(how, anchors(LevelGapDropText), LevelGapDropText:GetJustifyH())
    end
    return table.concat(out, "; ")
end
local function flash(stop)
    return function(ctx)
        local f, out = F(), {}
        f:Hide(); f:SetAlpha(0.5)
        local function read() out[#out + 1] = J(f:IsShown(), f:GetAlpha(), UIFrameIsFlashing(f) and true or false) end
        UIFrameFlash(f, 0.2, 0.2, 1, stop and true or false, 0.1, 0.1); read()
        for _ = 1, 3 do ctx.advance(0.15); read() end
        if stop then UIFrameFlashStop(f) else UIFrameFlash(f, 1, 1, 9, true); ctx.advance(2) end
        read()
        return table.concat(out, "; ")
    end
end
C.UIFrameFlash, C.UIFrameFlashStop = flash(), flash(true)
C.UnitFramePortrait_Update = function()
    local seen, replace = {}, false
    local t = F():CreateTexture()
    SetPortraitTexture = function(texture, unit, mask) seen[#seen + 1] = J(texture == t, unit, mask) end
    if UnitFrame_ShouldReplacePortrait then UnitFrame_ShouldReplacePortrait = function() return replace end end
    UnitFramePortrait_Update({ portrait = t, unit = "player" })
    UnitFramePortrait_Update({ unit = "player" })
    UnitFramePortrait_Update({ portrait = t, unit = "target", disablePortraitMask = true })
    replace = true
    UnitFramePortrait_Update({ portrait = t, unit = "player" })
    return J(joined(seen), t:GetAtlas())
end
C.UnitHasMana = function()
    local max = 100
    UnitPowerMax = function(unit, kind) return unit == "player" and kind == Enum.PowerType.Mana and max or 0 end
    local a, b = UnitHasMana("player"), UnitHasMana("target")
    max = 0
    return J(a, b, UnitHasMana("player"))
end
C.tCompare = function()
    local a = { x = 1, n = { y = 2, m = { z = 3 } } }
    local b = { x = 1, n = { y = 2, m = { z = 4 } } }
    return J(tCompare(a, a, 3), tCompare(a, b), tCompare(a, b, 2), tCompare(a, b, 3), tCompare({}, { 1 }), tCompare({ 1 }, {}), tCompare({ {} }, { 1 }), tCompare({}, {}))
end

-- Forever only.
C["AuraContainerInbound.GetDefaultAuraDurationFormatter"] = function()
    local f = AuraContainerInbound.GetDefaultAuraDurationFormatter()
    if not f then return "nil" end
    local out = { J(f == AuraContainerInbound.GetDefaultAuraDurationFormatter()) }
    for _, s in ipairs({ 0, 5, 90, 91, 5400, 5401, 200000 }) do out[#out + 1] = J(try(f.Format, f, s)) end
    return table.concat(out, "; ")
end
C.BNet_GetBNetAccountName = function()
    return J(select("#", BNet_GetBNetAccountName()), BNet_GetBNetAccountName({ accountName = "Name" }), try(BNet_GetBNetAccountName, { accountName = "", battleTag = "Gap#1234" }))
end
C.CalculateAngleBetween = function() return J(CalculateAngleBetween(0, 0, 1, 1), CalculateAngleBetween(1, 2, -3, 2), CalculateAngleBetween(0, 0, 0, -1)) end
C.CalculateDistance = function() return J(CalculateDistance(1, 2, 4, 6), CalculateDistance(0, 0, 0, 0), CalculateDistance(-1, -1, 1, 1)) end
C.CalculateDistanceSq = function() return J(CalculateDistanceSq(1, 2, 4, 6), CalculateDistanceSq(3, 3, 3, 3), CalculateDistanceSq(-1, -1, 1, 1)) end
C.ClampDegrees = function() return J(ClampDegrees(0), ClampDegrees(360), ClampDegrees(725), ClampDegrees(-90)) end
C.ClampMod = function() return J(ClampMod(7, 5), ClampMod(5, 5), ClampMod(-1, 5), ClampMod(2.5, 5)) end
C.ClearActionButtonCooldowns = function()
    local seen = {}
    local function cd(tag) return { Clear = record(seen, tag) } end
    ClearActionButtonCooldowns(cd("normal"), cd("charge"), cd("control"))
    ClearActionButtonCooldowns(cd("normal2"), cd("charge2"))
    return J(#seen, joined(seen):gsub("table: %x+", "cooldown"))
end
C.CreateColorFromRGBAHexString = function()
    local c = CreateColorFromRGBAHexString("33669980")
    return J(c and J(c:GetRGBA()), try(function() return CreateColorFromRGBAHexString("336699") end))
end
C.CreateIndexRangeDataProvider = function()
    local d = CreateIndexRangeDataProvider(4)
    if not d then return "nil" end
    local out, seen = {}, {}
    d:RegisterCallback("OnSizeChanged", function(_, pending) seen[#seen + 1] = J("size", pending) end, out)
    for _, v in d:Enumerate() do out[#out + 1] = v end
    for _, v in d:Enumerate(2, 3) do out[#out + 1] = v end
    local a = J(d:GetSize(), d:Find(2), d:Find(9))
    d:SetSize(-3); local b = J(d:GetSize())
    d:SetSize(2); d:Flush()
    return J(a, b, d:GetSize(), table.concat(out, ","), joined(seen), CreateIndexRangeDataProvider():GetSize())
end
C.CreateMinimalSliderFormatter = function()
    local out = {}
    for _, value in ipairs({ false, "fixed", function(v) return v * 2 end }) do
        local f = CreateMinimalSliderFormatter(1, value or nil)
        out[#out + 1] = f and J(f(5)) or "nil"
    end
    return table.concat(out, "; ")
end
C.CreateTreeDataProvider = function()
    local d = CreateTreeDataProvider()
    if not d then return "nil" end
    local a = d:Insert({ n = "a" }); a:Insert({ n = "a1" }); a:Insert({ n = "a2" }); d:Insert({ n = "b" })
    local function read()
        local names = {}
        for _, node in d:Enumerate(1, d:GetSize(false), false) do names[#names + 1] = node:GetData().n end
        local shown = {}
        for _, node in d:Enumerate(1, d:GetSize(true), true) do shown[#shown + 1] = node:GetData().n end
        return J(table.concat(names, ","), table.concat(shown, ","), d:GetSize(false), d:GetSize(true), d:IsEmpty())
    end
    local open = read()
    a:SetCollapsed(true); local closed = read()
    a:SetCollapsed(false)
    d:Remove(a); local removed = read()
    d:Flush()
    return J(open, closed, removed, read())
end
C.CreateVector3D = function()
    local v = CreateVector3D(1, 2, 2)
    if not v then return "nil" end
    local a = J(v:GetXYZ())
    local length = v:GetLength()
    v:ScaleBy(2); local b = J(v:GetXYZ())
    v:Add(CreateVector3D(1, 1, 1))
    return J(a, length, b, v:GetXYZ())
end
C.CursorOnUpdate = function()
    local seen = {}
    ResetCursor, ShowInspectCursor = record(seen, "reset"), record(seen, "inspect")
    if InputUtil and InputUtil.ShowInspectCursor then InputUtil.ShowInspectCursor = record(seen, "inspect") end
    IsModifiedClick = function() return true end
    local owned, other = F("Button"), F("Button"); owned.hasItem = true
    GameTooltip:SetOwner(owned, "ANCHOR_RIGHT")
    CursorOnUpdate(other); seen[#seen + 1] = "other"
    CursorOnUpdate(owned); owned.hasItem = false; CursorOnUpdate(owned)
    return joined(seen)
end
local function highlight(run)
    return function()
        local e, seen = F("EditBox"), {}
        e:SetText("abcdef")
        e.HighlightText = record(seen, "highlight")
        run(e)
        return J(#seen, joined(seen):gsub("<%a+>", "box"))
    end
end
C.EditBox_ClearHighlight = highlight(function(e) EditBox_ClearHighlight(e) end)
C.EditBox_HighlightText = highlight(function(e) EditBox_HighlightText(e) end)
C["ExportUtil.MakeExportDataStream"] = function()
    local s = ExportUtil.MakeExportDataStream()
    if not s then return "nil" end
    local empty = s:GetExportString()
    s:AddValue(8, 200); s:AddValue(6, 33); s:AddValue(16, 4097)
    return J(empty, s:GetExportString(), ExportUtil.MakeExportDataStream():GetExportString())
end
C.FCF_SavePositionAndDimensions = function()
    local seen = {}
    SetChatWindowSavedPosition, SetChatWindowSavedDimensions = record(seen, "position"), record(seen, "size")
    GetScreenWidth, GetScreenHeight = function() return 1000 end, function() return 800 end
    local function frame(left, bottom)
        return { GetID = function() return 3 end, GetWidth = function() return 100 end, GetHeight = function() return 50 end,
            GetLeft = function() return left end, GetBottom = function() return bottom end, GetRight = function() return left + 100 end, GetTop = function() return bottom + 50 end }
    end
    FCF_SavePositionAndDimensions(frame(10, 20)); FCF_SavePositionAndDimensions(frame(850, 700))
    return joined(seen)
end
local function flyout(method)
    return function()
        local b = CreateFromMixins(FlyoutButtonMixin)
        local seen = {}
        ButtonStateBehaviorMixin.OnEnter = function(self) seen[#seen + 1] = J("enter", self == b) end
        ButtonStateBehaviorMixin.OnLeave = function(self) seen[#seen + 1] = J("leave", self == b) end
        b.OnButtonStateChanged = record(seen, "changed")
        b.IsEnabled = function() return true end
        b[method](b)
        return J(b.over, b.isOver, joined(seen):gsub("table: %x+", "button"))
    end
end
C["FlyoutButtonMixin.OnEnter"], C["FlyoutButtonMixin.OnLeave"] = flyout("OnEnter"), flyout("OnLeave")
C.FormatLargeNumber = function() return J(FormatLargeNumber(0), FormatLargeNumber(999), FormatLargeNumber(1000), FormatLargeNumber(123456), FormatLargeNumber(12345678), FormatLargeNumber("4200")) end
C.GameLimitedMode_IsActive = function()
    local trial, veteran = false, false
    IsTrialAccount, IsVeteranTrialAccount = function() return trial end, function() return veteran end
    local a = GameLimitedMode_IsActive()
    trial = true; local b = GameLimitedMode_IsActive()
    trial, veteran = false, true
    return J(a, b, GameLimitedMode_IsActive())
end
C.GameTooltip_AddColoredDoubleLine = function()
    return tip(function(t)
        GameTooltip_AddColoredDoubleLine(t, "Left", "Right", CreateColor(1, 0, 0), CreateColor(0, 1, 0))
        return J(GameTooltipTextRight1 and GameTooltipTextRight1:GetText(), color(GameTooltipTextRight1, "GetTextColor"))
    end)
end
C.GameTooltip_AddErrorLine = function() return tip(function(t) GameTooltip_AddErrorLine(t, "Line", false) end) end
C.GameTooltip_AddHighlightLine = function() return tip(function(t) GameTooltip_AddHighlightLine(t, "Line") end) end
C["GamepadMode.AddGamepadIconToButton"] = function()
    local b = F("Button"); b:SetSize(100, 40)
    local enabled = 0
    b:SetScript("OnEnable", function() enabled = enabled + 1 end)
    local icon = GamepadMode.AddGamepadIconToButton(b, "PAD1")
    if not icon then return "nil" end
    local a = J(icon:GetParent() == b, icon:IsShown(), icon:GetSize())
    b:Disable(); local off = J(icon:IsShown(), anchors(icon))
    b:Enable()
    return J(a, off, icon:IsShown(), anchors(icon), enabled, try(GamepadMode.AddGamepadIconToButton, nil, "PAD1"))
end
C.GetCVarNumberOrDefault = function()
    SetCVar("nameplateShowEnemies", "7"); local a = GetCVarNumberOrDefault("nameplateShowEnemies")
    SetCVar("nameplateShowEnemies", "word")
    return J(a, GetCVarNumberOrDefault("nameplateShowEnemies"), try(GetCVarNumberOrDefault, "LevelGapNone"))
end
C.IsWatchingHonorAsXP = function()
    SetCVar("showHonorAsExperience", "1"); local a = IsWatchingHonorAsXP()
    SetCVar("showHonorAsExperience", "0")
    return J(a, IsWatchingHonorAsXP())
end
C["LinkUtil.ExtractLink"] = function() return J(J(LinkUtil.ExtractLink("|Hitem:1:2|h[x]|h")), J(LinkUtil.ExtractLink("a |Hgap:|h|h b")), J(LinkUtil.ExtractLink("plain"))) end
C["LinkUtil.RegisterLinkHandler"] = function()
    local seen = {}
    LinkUtil.RegisterLinkHandler("levelgap", function(link) seen[#seen + 1] = J("first", link) end)
    local again = try(LinkUtil.RegisterLinkHandler, "levelgap", function() seen[#seen + 1] = "second" end)
    SetItemRef("levelgap:7", "[x]", "LeftButton")
    return J(LinkUtil.IsLinkHandlerRegistered and LinkUtil.IsLinkHandlerRegistered("levelgap"), again, joined(seen))
end
C["MinimapUtil.SetTrackingFilterByFilterIndex"] = function()
    local seen = {}
    C_Minimap.GetTrackingFilter = function(i) if i == 1 then return { filterID = Enum.MinimapTrackingFilter.Target or 1 } end end
    C_Minimap.SetTracking = record(seen, "tracking")
    local get = C_Minimap.SetTracking
    MinimapUtil.SetTrackingFilterByFilterIndex(1, true); MinimapUtil.SetTrackingFilterByFilterIndex(2, false)
    return joined(seen)
end
C.NegateIf = function() return J(NegateIf(5, true), NegateIf(5, false), NegateIf(-5, 1), NegateIf(5, nil)) end
C.PVPReadyDialog_Display = function()
    local d, out = PVPReadyDialog, {}
    if not d.label then -- Era has one line of text for a battlefield
        PVPReadyDialog_Display(d, 2, "Gap")
        local a = J(d.activeIndex, d.text:GetText(), d:GetHeight(), d:IsShown())
        d:Hide()
        PVPReadyDialog_Display(d, 3, "Other")
        return J(a, d.activeIndex, d.text:GetText(), d:IsShown())
    end
    PVPHelper_QueueNeedsRoles = function(queue, rated) return queue == "BATTLEGROUND" and not rated end
    for _, case in ipairs({ { "BATTLEGROUND", false }, { "BATTLEGROUND", true }, { "ARENA", false }, { "WARGAME", false } }) do
        PVPReadyDialog_Display(d, 2, "Gap", case[2], case[1], nil, "HEALER")
        out[#out + 1] = J(d.activeIndex, d.label:GetText(), d.roleIcon:IsShown(), d.roleLabel:GetText(), d.leaveButton:IsShown(), d.instanceInfo:IsShown(), d:GetHeight(), anchors(d.enterButton))
    end
    return table.concat(out, "; ")
end
C["PartyUtil.GetPhasedReasonString"] = function()
    local out, warMode = {}, false
    C_PvP.IsWarModeDesired = function() return warMode end
    local keys = {}
    for name in pairs(Enum.PhaseReason) do keys[#keys + 1] = name end
    table.sort(keys)
    for _, name in ipairs(keys) do out[#out + 1] = J(name, try(PartyUtil.GetPhasedReasonString, Enum.PhaseReason[name], "player")) end
    warMode = true
    out[#out + 1] = J(PartyUtil.GetPhasedReasonString(Enum.PhaseReason.WarMode, "player"), PartyUtil.GetPhasedReasonString(-1))
    return table.concat(out, "; ")
end
C["PlayerMovementFrameFader.RemoveFrame"] = function(ctx)
    local f, other = F(), F()
    PlayerMovementFrameFader.AddFrame(f, 0.2, 0.8, 0.1)
    f:SetAlpha(0.3); other:SetAlpha(0.4)
    PlayerMovementFrameFader.RemoveFrame(f); PlayerMovementFrameFader.RemoveFrame(other)
    local a = J(f:GetAlpha(), other:GetAlpha())
    f:SetAlpha(0.1); PlayerMovementFrameFader.RemoveFrame(f); ctx.advance(1)
    return J(a, f:GetAlpha())
end
C["PlayerUtil.GetCurrentSpecID"] = function()
    local index
    C_SpecializationInfo.GetSpecialization = function() return index end
    C_SpecializationInfo.GetSpecializationInfo = function(i) return 100 + i, "Gap" end
    local a = PlayerUtil.GetCurrentSpecID()
    index = 2
    return J(a, PlayerUtil.GetCurrentSpecID())
end
C.RandomFloatInRange = function()
    math.random = function() return 0.25 end
    return J(RandomFloatInRange(10, 20), RandomFloatInRange(-4, 4), RandomFloatInRange(3, 3))
end
C.ScrollFrame_OnLoad = function(ctx)
    local function make(noBar, height)
        local f = CreateFrame("ScrollFrame", nil, UIParent); f:SetPoint("CENTER"); f:SetSize(100, 100)
        local child = CreateFrame("Frame", nil, f); child:SetSize(100, height); f:SetScrollChild(child)
        f.noScrollBar, f.scrollBarHideIfUnscrollable = noBar, true
        ScrollFrame_OnLoad(f); f:UpdateScrollChildRect(); ctx.advance(0.1)
        local bar = f.ScrollBar
        return J(bar ~= nil, bar and bar:IsShown(), bar and anchors(bar), bar and bar.HasScrollableExtent and bar:HasScrollableExtent())
    end
    return J(make(true, 400), make(false, 400), make(false, 50))
end
C["ScrollUtil.AddAcquiredFrameCallback"] = function(ctx)
    local text, box, _, _, data = list(ctx, plain())
    local seen, owner = 0, {}
    local ids = {}
    ScrollUtil.AddAcquiredFrameCallback(box, function(a, b) seen = seen + 1 end, owner, true)
    local existing = seen
    data:Insert({ id = 0 }); box:ScrollToEnd(); ctx.advance(0.1)
    return J(existing, seen)
end
C.SecondsToClock = function() return J(SecondsToClock(0), SecondsToClock(61), SecondsToClock(61, true), SecondsToClock(3725), SecondsToClock(-5)) end
C.Sign = function() return J(Sign(5), Sign(-0.5), Sign(0)) end
C.Square = function() return J(Square(5), Square(-1.5), Square(0)) end
C["TextureLoadingGroupMixin.AddTexture"] = function()
    local g, a, b = CreateFromMixins(TextureLoadingGroupMixin), F():CreateTexture(), F():CreateTexture()
    local function count() local n = 0; for _ in pairs(g.textures or {}) do n = n + 1 end return n end
    local none = count()
    g:AddTexture(a); g:AddTexture(a); local one = count(); g:AddTexture(b)
    return J(none, one, count(), g.textures and g.textures[a], g.textures and g.textures[b])
end
C["UnitFrameUtil.UpdateArenaOpponentSpecDisplay"] = function()
    local f = F()
    local e = { specNameText = f:CreateFontString(nil, "ARTWORK", "GameFontNormal"), classNameText = f:CreateFontString(nil, "ARTWORK", "GameFontNormal"),
        specPortrait = f:CreateTexture(), roleIcon = f:CreateTexture(), barTexture = f:CreateTexture() }
    local spec = 0
    GetArenaOpponentSpec = function() return spec, 2 end
    GetSpecializationInfoByID = function() return 62, "Arcane", "", 135, "DAMAGER", "MAGE", "Mage" end
    local out = {}
    for _, id in ipairs({ 0, 62 }) do
        spec = id
        local has = J(try(UnitFrameUtil.UpdateArenaOpponentSpecDisplay, e, 1))
        out[#out + 1] = J(has, e.specNameText:GetText(), e.classNameText:GetText(), e.specPortrait:GetTexture(), e.roleIcon:IsShown(), e.roleIcon:GetSize())
    end
    return table.concat(out, "; ")
end
C.UnitFrame_OnEnter = function()
    local f = F("Button"); f.unit = "player"
    local t = GameTooltip
    UnitFrame_OnEnter(f)
    local lines = {}
    for i = 1, t:NumLines() do lines[i] = _G["GameTooltipTextLeft" .. i]:GetText() end
    local a = J(t:IsShown(), t:GetOwner() == f and "button" or t:GetOwner() == UIParent and "UIParent" or "other", t:GetAnchorType(), points(t), table.concat(lines, ","), type(f.UpdateTooltip))
    f.unit, f.UpdateTooltip = "none", print
    UnitFrame_OnEnter(f)
    return J(a, type(f.UpdateTooltip))
end
C.WithinRange = function() return J(WithinRange(1, 1, 3), WithinRange(3, 1, 3), WithinRange(2, 1, 3), WithinRange(0, 1, 3), WithinRange(4, 1, 3)) end
C.WithinRangeExclusive = function() return J(WithinRangeExclusive(1, 1, 3), WithinRangeExclusive(3, 1, 3), WithinRangeExclusive(2, 1, 3), WithinRangeExclusive(0, 1, 3)) end

-- Whole windows, compared as well. Their names start with "window ".
C["window GameMenuFrame"] = function(ctx)
    ShowUIPanel(GameMenuFrame); ctx.advance(0.1)
    local placed = 0
    for _, b in ipairs({ GameMenuFrame:GetChildren() }) do if b:GetObjectType() == "Button" and b:IsShown() and b:GetTop() then placed = placed + 1 end end
    local r = J(GameMenuFrame:IsShown(), GameMenuFrame:GetHeight(), placed)
    HideUIPanel(GameMenuFrame)
    return r
end
C["window SettingsPanel"] = function(ctx)
    SettingsPanel:Open(); ctx.advance(0.1)
    local open = SettingsPanel:IsShown()
    SettingsPanel:Close(); ctx.advance(0.1)
    local r = J(open, SettingsPanel:IsShown(), GameMenuFrame:IsShown())
    HideUIPanel(GameMenuFrame)
    return r
end

-- Each scenario runs in its own copy of the client, so none sees what another left behind. A second copy runs it with the function
-- replaced by an empty one: when the reading stays the same, the scenario proves nothing ("weak").
local Fork = dofile("tools/fork_tests.lua")
assert(Fork.available, "tools/level_gaps.lua needs fork (macOS or Linux)")
local file = os.tmpname()
local planted = os.getenv("CT_LEVEL_GAPS_PLANT") -- tools/test_level_gaps.py makes this function answer wrongly
local names = {}
for name in pairs(C) do names[#names + 1] = name end
table.sort(names)

local function target(name)
    local owner = _G
    local path, last = name:match("^(.*)%.([^.]+)$")
    for part in (path or ""):gmatch("[^.]+") do owner = type(owner) == "table" and owner[part] or nil end
    return owner, last or name
end
local client_state
local function run(name, ctx, empty)
    return Fork.call(function()
        -- Blizzard's code runs behind a guard that turns an error into no result. Such a reading proves nothing.
        local before = client_state.onUIFailure
        hidden = nil
        client_state.onUIFailure = function(path, ...) hidden = hidden or path; if before then return before(path, ...) end end
        local owner, key = target(name)
        local window = name:sub(1, 7) == "window "
        if not window and (type(owner) ~= "table" or owner[key] == nil) then return { "absent", "" } end
        if empty then owner[key] = function() end elseif planted == name then owner[key] = function() return "planted" end end
        local ok, value = pcall(C[name], ctx)
        if ok and hidden and not empty then ok, value = false, "Blizzard's code raised an error in " .. hidden end
        value = tostring(value):gsub("[\t\r\n]", " ")
        return { ok and "ok" or "error", value }
    end, file)
end

local readings, from = {}, nil
local result = Runner.run({ toc = assert(TOC[client], "era or forever"), level = 9, steps = { { hook = "all" } } }, {
    loaded = function(_, st) from, client_state = st.installedFrom, st end,
    hooks = { all = function(ctx)
        for _, name in ipairs(names) do
            local r = run(name, ctx) or { "error", "the copy did not answer" }
            if r[1] == "ok" and name:sub(1, 7) ~= "window " then
                local other = run(name, ctx, true)
                if not other then r = { "error", "the copy with the empty function did not answer" }
                elseif other[1] == "ok" and other[2] == r[2] then r[1] = "weak" end
            end
            readings[name] = r
        end
    end } })
os.remove(file)
if result.loadError then error(result.loadError) end
for _, name in ipairs(names) do
    local r = readings[name] or { "error", "the scenario did not run" }
    io.write(name, "\t", r[1], "\t", tostring(from and from[name] or "-"), "\t", r[2], "\n")
end
