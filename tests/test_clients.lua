-- CheckThat under each client's real surface (tools/clients/*.json, issue 145): only the game functions that client has,
-- its real build, and frames with only their widget type's methods. Each client loads its own TOC.
local ns0, test, T, finish, H = dofile("tests/harness.lua")()
local restore = H.snapshot()
local dofile = dofile -- read once: a strict client removes it, as the game has none

local function planText()
    local f = assert(io.open("build/plans/keepthat.ct")); local s = f:read("*a"); f:close()
    return s
end

for client, toc in pairs({ era = "CheckThat/CheckThat_Vanilla.toc", forever = "CheckThat/CheckThat_Camelot.toc" }) do
    test(client .. ": CheckThat loads, enables, runs a plan and exports under the client's surface", function()
        restore()
        local st = H.stubClient({ client = client, widgets = true, gameData = true, level8 = true, level9 = true })
        local ns = {}
        H.loadToc(ns, toc)
        T.ok(ns.addon, "AceAddon created")
        CheckThatDB = nil
        ns.addon:OnInitialize()
        ns.addon:OnEnable()
        T.eq(_G.CheckThat.API_VERSION, 5)
        T.ok(ns.App.ImportPlan(planText()))
        local lines = ns.Slash.Run("start KeepThat", { card = function() ns.Card.Show() end })
        T.ok(lines[1]:find("Started"), lines[1])
        for _ = 1, 3 do ns.Card.Refresh(); ns.App.Verdict("skip") end
        ns.Card.Refresh(); ns.Card.ApplyAppearance(); ns.Card.MakeMacro()
        T.ok(ns.App.Export())
        T.ok(ns.Log.Report():find("CheckThat"))
        T.eq(select(4, GetBuildInfo()), st.surface.interface)
    end)
end

for _, client in ipairs({ "era", "forever" }) do
    test(client .. ": AceDB-3.0 builds the regional character key from Enum.GameRule (#288)", function()
        restore()
        H.stubClient({ client = client })
        T.eq(type(Enum.GameRule.RPRuleset), "number")
        T.eq(C_GameRules.IsGameRuleActive(Enum.GameRule.RPRuleset), nil, "no rule is active by default")
        _G.RegionalUniqueNamesEnabled = function() return true end
        _G.UnitNameUnmodified = function() return "Ana", "Belle" end
        _G.C_GameRules.IsGameRuleActive = function(rule) return rule == Enum.GameRule.RPRuleset end -- an RP realm
        _G.LibStub = nil
        dofile("CheckThat/Libs/LibStub/LibStub.lua")
        dofile("CheckThat/Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua")
        dofile("CheckThat/Libs/AceDB-3.0/AceDB-3.0.lua")
        local db = LibStub("AceDB-3.0"):New("GameRuleTestDB")
        T.eq(db.keys.realm, "RP"); T.eq(db.keys.char, "Ana Belle")
    end)
end

test("level 7 game data: the census's values, strings, enums, tables and frames (2026-11-28)", function()
    restore()
    H.stubClient({ client = "era", gameData = true })
    T.eq(WOW_PROJECT_ID, 2); T.eq(WOW_PROJECT_CLASSIC, 2); T.eq(NUM_BAG_SLOTS, 4)
    T.eq(ERR_NOT_IN_COMBAT, "You can't do that while in combat")
    T.eq(Enum.GameRule.RPRuleset, nil, "Era has no RP rule: measured"); T.eq(Enum.GameRule.HardcoreRuleset, 10)
    T.eq(type(SOUNDKIT), "table"); T.eq(type(SOUNDKIT.IG_MAINMENU_OPEN), "number")
    T.eq(type(RAID_CLASS_COLORS.WARRIOR.r), "number", "a field one level down")
    T.eq(type(ITEM_QUALITY_COLORS[0]), "table", "a number key")
    T.eq(type(Minimap), "table", "a named frame, made when it is read")
    T.eq(Minimap.kind, "Minimap"); T.eq(rawget(_G, "Minimap"), Minimap, "then kept")
    T.eq(type(ChatFrame1), "table")
    T.eq(Minimap:HasScript("OnUpdate"), true); T.eq(CreateFrame("Frame"):HasScript("OnNoSuchScript"), false)
    ChatFrame1:AddMessage("hello") -- Blizzard adds AddMessage in Lua: a named frame takes any method
    Minimap:GetZoom()
    T.eq(RAID_CLASS_COLORS.WARRIOR:WrapTextInColorCode("x"):sub(1, 4), "|cff", "a colour has ColorMixin's methods")
    T.eq(type(SlashCmdList), "table")
    restore()
    H.stubClient({ client = "forever", gameData = true })
    T.eq(WOW_PROJECT_ID, 18, "Forever's own project id"); T.eq(Enum.GameRule.RPRuleset, 214)
    T.eq(math.clamp(5, 1, 3), 3, "Forever's math.clamp is the real one, not a stub")
    T.eq(table.contains({ 1 }, 1), true)
    T.eq(RAID_CLASS_COLORS.WARRIOR:WrapTextInColorCode("x"):sub(1, 4), "|cff", "Forever's measured colour gets ColorMixin's methods")
    restore()
    H.stubClient({ client = "era" }) -- below level 7 nothing of this is there
    T.eq(rawget(_G, "WOW_PROJECT_ID"), nil); T.eq(Minimap, nil); T.eq(rawget(_G, "SOUNDKIT"), nil)
    T.eq(getmetatable(_G) and getmetatable(_G).__index and "set" or nil, nil, "restore put _G's metatable back")
end)

test("the surfaces differ where the clients differ", function()
    restore()
    _G.GetItemInfo = function() return "left over" end -- as an earlier fake client or a test left it
    H.stubClient({ client = "forever" })
    T.eq(rawget(_G, "GetItemInfo"), nil, "Forever has only C_Item.GetItemInfo")
    T.eq(type(C_Item.GetItemInfo), "function")
    restore()
    H.stubClient({ client = "era" })
    T.eq(type(GetItemInfo), "function")
    T.eq(select(2, GetBuildInfo()), "71313")
end)

test("under a client surface GameTooltip records the lines an addon adds, and a plain frame is no tooltip", function()
    restore()
    H.stubClient()
    T.eq(rawget(_G, "GameTooltip"), nil, "a stub with no surface has no GameTooltip")
    restore()
    H.stubClient({ client = "era" })
    local tip = GameTooltip
    T.ok(tip, "the client has GameTooltip")
    tip:SetOwner(UIParent, "ANCHOR_RIGHT")
    tip:SetText("Title"); tip:AddLine("one"); tip:AddDoubleLine("left", "right")
    T.eq(tip:NumLines(), 3)
    T.same(H.tooltipLines(tip), { { left = "Title" }, { left = "one" }, { left = "left", right = "right" } })
    T.eq(tip:IsShown(), false, "the game's tooltip starts hidden")
    tip:AddLine("red", 1, 0, 0, true); T.same(H.tooltipLines(tip)[4], { left = "red", color = { 1, 0, 0 }, wrap = true })
    tip:AddDoubleLine("a", "b", 1, 1, 1, 0, 1, 0); T.same(H.tooltipLines(tip)[5].rightColor, { 0, 1, 0 })
    tip:ClearLines(); tip:SetText("Title"); tip:AddLine("one"); tip:AddDoubleLine("left", "right")
    local odd = CreateFrame("gametooltip"); odd:AddLine("cased"); T.eq(#H.tooltipLines(odd), 1, "the kind is matched without regard to case")
    tip:SetOwner(UIParent, "ANCHOR_LEFT")
    T.eq(tip:NumLines(), 0, "SetOwner clears the lines"); T.eq(tip:GetOwner(), UIParent)
    tip:AddLine("x"); tip:ClearLines()
    T.same(H.tooltipLines(tip), {})
    local own = CreateFrame("GameTooltip", "MyTip", nil, "GameTooltipTemplate")
    own:AddLine("mine"); T.eq(#H.tooltipLines(own), 1); T.eq(#H.tooltipLines(tip), 0, "each tooltip has its own lines")
    T.eq(H.tooltipLines(CreateFrame("Frame")), nil); T.eq(CreateFrame("Frame").AddLine, nil, "a plain frame has no AddLine")
end)

test("Forever item tooltip pre-calls isolate errors and stop dispatch on cancellation", function()
    restore()
    H.stubClient({ client = "forever", widgets = true })
    local proc, item = TooltipDataProcessor, Enum.TooltipDataType.Item
    local order, stop = {}, true
    local function log(value) order[#order + 1] = value end
    rawset(_G, "geterrorhandler", function() return log end)
    T.eq(proc.AllTypes, "ALL")
    T.raises(function() proc.AddTooltipPreCall(item, "bad") end, "Usage")
    proc.AddTooltipPreCall(item, function() error("broken pre", 0) end)
    proc.AddTooltipPreCall(item, function() log("item"); return stop end)
    proc.AddTooltipPreCall(item, function() log("next") end)
    proc.AddTooltipPreCall(12345, function() log("wrong type") end)
    proc.AddTooltipPreCall(proc.AllTypes, function(_, d) d.marker = "shared"; log("all") end)
    proc.AddTooltipPostCall(item, function(_, d) log(d.marker) end)
    proc.AddTooltipPostCall(proc.AllTypes, function() log("post"); return true end)
    GameTooltip:Hide()
    GameTooltip:SetHyperlink("item:6948")
    T.eq(GameTooltip:IsShown(), false)
    T.eq(table.concat(order, ","), "all,broken pre,item")
    order, stop = {}, false
    GameTooltip:SetHyperlink("item:6948")
    T.eq(GameTooltip:IsShown(), true)
    T.eq(table.concat(order, ","), "all,broken pre,item,next,post,shared")
    restore()
end)

test("the tooltip hook path follows the client: Era runs the OnTooltipSetItem script, Forever the TooltipDataProcessor post call", function()
    local function itemLink() return "|cffffffff|Hitem:6948::::::::10::::::::::|h[Hearthstone]|h|r" end
    restore()
    H.stubClient({ client = "era" })
    T.eq(rawget(_G, "TooltipDataProcessor"), nil, "Era has no TooltipDataProcessor")
    local fired = { script = 0, other = 0 }
    GameTooltip:HookScript("OnTooltipSetItem", function(tip) fired.script = fired.script + 1; fired.tip = tip end)
    GameTooltip:SetHyperlink("item:6948")
    T.eq(fired.script, 1, "the script hook runs at once"); T.eq(fired.tip, GameTooltip)
    GameTooltip:SetHyperlink(itemLink()); T.eq(fired.script, 2, "a full item link too")
    GameTooltip:SetHyperlink("spell:2061"); T.eq(fired.script, 2, "a spell link is no item")
    GameTooltip:SetItemByID(6948); T.eq(fired.script, 3)
    restore()
    H.stubClient({ client = "forever" })
    T.eq(type(TooltipDataProcessor), "table"); T.eq(type(Enum.TooltipDataType.Item), "number")
    T.raises(function() GameTooltip:HookScript("OnTooltipSetItem", function() end) end, "OnTooltipSetItem", "Forever has no such script to hook")
    GameTooltip:HookScript("OnShow", function() end) -- other scripts still hook
    local calls, data = 0, nil
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, d) calls = calls + 1; data = d end)
    TooltipDataProcessor.AddTooltipPostCall(12345, function() calls = calls + 100 end)
    GameTooltip:SetHyperlink("item:6948")
    T.eq(calls, 1, "the item post call runs at once, and a call for another type does not"); T.eq(data.type, "item")
    GameTooltip:SetHyperlink("spell:2061"); T.eq(calls, 1)
    T.raises(function() TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, "no") end, "Usage")
    local handled = {}
    rawset(_G, "geterrorhandler", function() return function(e) handled[#handled + 1] = e end end)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function() error("post call broke", 0) end)
    local ranAfter = 0
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function() ranAfter = ranAfter + 1 end)
    GameTooltip:SetHyperlink("item:6948")
    T.eq(handled[1], "post call broke", "a throwing post call goes to the error handler"); T.ok(ranAfter >= 1, "and the next one still runs")
    restore()
    T.eq(rawget(_G, "TooltipDataProcessor"), nil, "restore removes it"); T.eq(rawget(_G, "Enum"), nil, "and the Enum table the client made")
    H.stubClient({ client = "era" })
    local scripted = 0
    GameTooltip:SetScript("OnTooltipSetItem", function() scripted = scripted + 1 end)
    GameTooltip:SetHyperlink("item:6948"); T.eq(scripted, 1, "a script set with SetScript runs too")
    restore()
    local old = H.clientSurface("era"); old.tooltipHooks = nil -- a surface file from before the key: the script path, no processor
    H.stubClient({ client = old })
    local n = 0
    GameTooltip:HookScript("OnTooltipSetItem", function() n = n + 1 end); GameTooltip:SetHyperlink("item:1"); T.eq(n, 1)
end)

test("a frame of a listed type has only its type's methods, plus those of its listed templates", function()
    restore()
    H.stubClient({ client = "era" })
    local f = CreateFrame("Frame")
    T.eq(f.SetPointt, nil, "a typo reads nil")
    T.raises(function() f:SetPointt("CENTER") end, "SetPointt", "and calling it fails")
    T.eq(type(f.SetPoint), "function")
    T.eq(type(CreateFrame("Button").SetText), "function")
    T.eq(CreateFrame("Frame").SetText, nil, "a plain Frame has no SetText")
    local b = CreateFrame("Frame", nil, nil, "BackdropTemplate")
    T.eq(type(b.SetBackdrop), "function", "the template's mixin method"); T.eq(b.SetBackdropp, nil, "a typo on a templated frame reads nil")
    T.raises(function() b:SetBackdropp({}) end, "SetBackdropp", "and calling it fails")
    T.eq(type(b.SetPoint), "function", "the type's own methods stay")
    local ok = CreateFrame("Button", nil, nil, "UIPanelButtonTemplate")
    T.eq(type(ok.SetText), "function"); T.ok(ok.Text, "a template's child key"); ok.Text:SetText("x"); T.eq(ok.Text, ok.Text, "and it is one child, not a new one per read"); T.ok(ok.Text.SetAnything, "that takes any method"); T.eq(ok.SetTextt, nil)
    local two = CreateFrame("Frame", nil, nil, "BackdropTemplate, UICheckButtonTemplate")
    T.ok(two.SetBackdrop and two.Text, "a list of templates adds each one's names")
    T.ok(CreateFrame("Button", nil, nil, "SecureActionButtonTemplate,UIPanelButtonTemplate").AnyMethodAtAll, "a template the surface does not list lets any method through")
    T.ok(CreateFrame("Frame", nil, nil, "MyAddonTemplate").AnyMethodAtAll, "so does an addon's own")
    local old = H.clientSurface("era"); old.templates = {}   -- a surface file from before templates were listed
    H.stubClient({ client = old })
    T.ok(CreateFrame("Frame", nil, nil, "BackdropTemplate").SetBackdropp, "an older surface keeps the old rule: a templated frame takes any method")
    T.eq(UIParent:CreateTexture().SetText, nil, "a texture has no SetText")
end)

test("Lua aliases are the real functions, and other missing functions are stubs that return nothing", function()
    restore()
    local st = H.stubClient({ client = "era" })
    T.eq(strsub("abc", 2), "bc"); T.eq(tinsert, table.insert); T.eq(mod(7, 3), 1)
    T.ok(st.generated.GetHaste, "GetHaste is generated"); T.eq(GetHaste(), nil)
    T.eq(st.generated.UnitName, nil, "hand-written behaviour stays")
end)

test("the client lacks what the game lacks: dofile, load, loadfile, module and require", function()
    restore()
    H.stubClient({ client = "era" })
    for _, n in ipairs({ "dofile", "load", "loadfile", "module", "require" }) do T.eq(rawget(_G, n), nil, n) end
    T.eq(type(pcall), "function"); T.eq(type(setmetatable), "function")
    restore()
    T.eq(type(loadfile), "function", "restore brings them back")
end)

test("a C_ table an earlier fake client made is not changed in place", function()
    restore()
    local mine = { GetItemCount = function() return 7 end }
    _G.C_Item = mine
    local snap = H.snapshot()
    H.stubClient({ client = "era" })
    T.ok(C_Item ~= mine and type(C_Item.GetItemInfo) == "function")
    snap()
    T.eq(C_Item, mine); T.eq(mine.GetItemInfo, nil, "the earlier table keeps only its own members")
    T.eq(mine.GetItemCount(), 7)
end)

test("game helpers work: degrees for trig, Mixin, CopyTable, strtrim, strjoin, tContains", function()
    restore()
    H.stubClient({ client = "forever" })
    T.ok(math.abs(sin(90) - 1) < 1e-9); T.ok(math.abs(atan2(1, 1) - 45) < 1e-9)
    local o = CreateFromMixins({ a = 1 }, { b = 2 }); T.eq(o.a + o.b, 3)
    local t = { x = { 1 } }; local c = CopyTable(t); T.ok(c.x ~= t.x and c.x[1] == 1)
    T.eq(strtrim("  hi  "), "hi"); T.eq(strtrim("xxhixx", "x"), "hi"); T.eq(strjoin(",", "a", "b"), "a,b")
    T.eq(tContains({ "a" }, "a"), true); T.eq(type(date("%Y")), "string")
end)

test("CreateFrame types are matched without regard to case, and a misspelled client fails", function()
    restore()
    H.stubClient({ client = "era" })
    T.eq(CreateFrame("frame").SetPointt, nil)
    restore()
    T.raises(function() H.stubClient({ client = "Era" }) end, "no client surface for Era", "a client name with no surface is an error")
end)

test("without a client the fake client is unchanged", function()
    restore()
    H.stubClient()
    T.eq(select(4, GetBuildInfo()), 11507)
    T.eq(type(CreateFrame("Frame").SetPointt), "function")
end)

finish()
