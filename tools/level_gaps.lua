-- Run the same small scenario for each hand-written copy of a Blizzard function and print what it does (#1129).
--   luajit tools/level_gaps.lua <era|forever>      one "name<TAB>ok|error|absent<TAB>provider<TAB>reading" line per scenario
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
local function F(kind, template) local f = CreateFrame(kind or "Frame", nil, UIParent, template); f:SetPoint("CENTER"); f:SetSize(100, 20); return f end
local function points(f)
    local out = {}
    for i = 1, f:GetNumPoints() do
        local p, rel, r, x, y = f:GetPoint(i)
        out[i] = J(p, rel == UIParent and "UIParent" or rel and "other" or "nil", r, x, y)
    end
    return table.concat(out, "; ")
end
-- Calls to a method while fn runs: each argument list, without self and without a last nil.
local function calls(object, method, fn)
    local old, own, seen = object[method], rawget(object, method), {}
    object[method] = function(self, ...) seen[#seen + 1] = (J(...):gsub(" | nil$", "")); return old(self, ...) end
    local ok, err = pcall(fn)
    object[method] = own
    if not ok then error(err, 0) end
    return "[" .. table.concat(seen, "; ") .. "]"
end
local function try(fn, ...)
    local r = { pcall(fn, ...) }
    return r[1] and J(unpack(r, 2, table.maxn(r))) or "raises"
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
local function pool(make)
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
        return J(new, active, released, again == a, fresh, n, shown, set, second, p:GetNumActive(), p:IsActive(a))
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
    local out = { rows(), J(inits) }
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
    r:OnLoad(); r:GenerateCallbackEvents({ "A", "B" })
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
    return J(table.concat(order, ","), index, byTest, d:GetSize(), d:IsEmpty(), table.concat(out, "; "))
end
C.CreateFramePool = pool(function() return CreateFramePool("Button", UIParent, "UIPanelButtonTemplate") end)
C.CreateTexturePool = pool(function() return CreateTexturePool(F(), "ARTWORK") end)
C.CreateObjectPool = pool(function() return CreateObjectPool(function() return {} end, function(_, o) o.reset = (o.reset or 0) + 1 end) end)
C.CreateUnsecuredObjectPool = pool(function() return CreateUnsecuredObjectPool(function() return {} end, function(_, o) o.reset = (o.reset or 0) + 1 end) end)
C.CreateUnsecuredRegionPoolInstance = pool(function() return CreateUnsecuredRegionPoolInstance("UIPanelButtonTemplate", function() return F("Button", "UIPanelButtonTemplate") end) end)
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
    ctx.character({ equipment = { [16] = 19019 } })
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE"); GameTooltip:SetHyperlink("item:19019")
    GameTooltip_ShowCompareItem(GameTooltip); ctx.advance(0.1)
    local r = J(ShoppingTooltip1:IsShown(), ShoppingTooltip2:IsShown())
    GameTooltip:Hide(); ctx.advance(0.1)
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
    for _, d in ipairs({ 0, 90, 180, 270 }) do SetClampedTextureRotation(t, d); out[#out + 1] = J(t.rotationDegrees, t:GetTexCoord()) end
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

-- Whole windows, compared as well. Their names start with "window ".
C["window GameMenuFrame"] = function(ctx)
    ShowUIPanel(GameMenuFrame); ctx.advance(0.1)
    local placed = 0
    for _, b in ipairs({ GameMenuFrame:GetChildren() }) do if b:GetObjectType() == "Button" and b:IsShown() and b:GetTop() then placed = placed + 1 end end
    local r = J(GameMenuFrame:IsShown(), GameMenuFrame:GetHeight() > 100, placed > 0)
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

-- A planted difference: tools/test_level_gaps.py proves that the comparison sees one.
local planted = os.getenv("CT_LEVEL_GAPS_PLANT")
local names, steps, hooks = {}, {}, {}
for name in pairs(C) do names[#names + 1] = name end
table.sort(names)
local readings, from = {}, nil
for i, name in ipairs(names) do
    local owner = name:match("^([^.]+)")
    steps[i] = { hook = "h" .. i }
    hooks["h" .. i] = function(ctx)
        if owner:sub(1, 7) ~= "window " and rawget(_G, owner) == nil then readings[name] = { "absent", "" }; return end
        local ok, value = pcall(C[name], ctx)
        if planted == name then value = tostring(value) .. " planted" end
        readings[name] = { ok and "ok" or "error", (tostring(value):gsub("[\t\r\n]", " ")) }
    end
end
local result = Runner.run({ toc = assert(TOC[client], "era or forever"), level = 9, steps = steps }, { hooks = hooks, loaded = function(_, st) from = st.installedFrom end })
if result.loadError then error(result.loadError) end
for _, name in ipairs(names) do
    local r = readings[name] or { "error", "the scenario did not run" }
    io.write(name, "\t", r[1], "\t", tostring(from and from[name] or "-"), "\t", r[2], "\n")
end
