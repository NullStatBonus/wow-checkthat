-- Offline level 9: the idle character (money, channels, spellbook, currency), animation groups, nine-slice panels, undocumented globals, census frame fields and the second batch of Blizzard Lua ports.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok, helpers2 = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok, W.helpers2
local helpers, snippet, HB = W.helpers, W.snippet, W.HB

-- === fix/l9-idle2: idle character's money, channels, spellbook, currency; ItemButton regions; ChatFrame hash tables; ScrollFrame pan extent ===
test("level 9: GetMoneyString builds the gold, silver and copper texture string; level 8 answers nothing", function()
    local function f()
        return GetMoneyString(1234567, true), GetMoneyString(0), GetMoneyString(0, false, false, true), GetMoneyString(100000000, true, true)
    end
    local d = ok(9, f, FOREVER)
    T.ok(d:find("123|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 45|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 67|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t", 1, true), d)
    T.ok(d:find("0|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t, 0|TInterface\\MoneyFrame\\UI-GoldIcon", 1, true), d) -- zero: copper alone, then gold
    T.eq((ok(8, function() return GetMoneyString(1234567, true) end, FOREVER)), "returned []")
end)

test("level 9: GetMoneyString separates thousands of gold with commas", function()
    local d = ok(9, function() return (GetMoneyString(12345670000, true):match("^([%d,]+)|T")) end, FOREVER)
    T.eq(d, "returned [1,234,567]")
end)

test("level 9: an idle character has no channel and no currency; level 8 answers nothing", function()
    local f = function() return GetNumDisplayChannels(), GetCurrencyListSize and GetCurrencyListSize() end
    T.eq(ok(9, f, ERA), "returned [0, 0]")
    T.eq(ok(8, f, ERA), "returned [nil, nil]")
end)

test("level 9: a spell the idle character has not learned is in no spellbook slot", function()
    local f = function() return C_SpellBook.FindSpellBookSlotForSpell(1234) == nil end
    T.eq(ok(9, f, FOREVER), "returned [true]")
end)

test("level 9: an ItemButton has the icon, Count and overlay regions of Blizzard's template; level 8 has none", function()
    local f = function()
        local b = CreateFrame("ItemButton", "CTL9Item", UIParent)
        local t = { type(b.icon), type(b.Count), type(b.IconBorder), type(b.IconOverlay2), type(b.searchOverlay) }
        if type(b.icon) == "table" then b.icon:SetAlpha(1) end
        return table.concat(t, ","), tostring(CTL9ItemIconTexture == b.icon)
    end
    T.eq(ok(9, f, FOREVER), "returned [table,table,table,table,table, true]")
    local d = ok(8, f, FOREVER)
    T.ok(not d:find("^returned %[table,"), d)
end)

test("level 9: an ItemButton lists the regions CTProbe measured, a Mask on Forever only (gap W11)", function()
    local f = function()
        local b = CreateFrame("ItemButton", nil, UIParent)
        local keys = {}
        for i = 1, select("#", b:GetRegions()) do keys[#keys + 1] = tostring((select(i, b:GetRegions()):GetParentKey())) end
        return table.concat(keys, ",")
    end
    T.eq(ok(9, f, FOREVER), "returned [Mask,icon,Count,Stock,searchOverlay,ItemContextOverlay,IconBorder,IconOverlay,IconOverlay2,NormalTexture,PushedTexture,HighlightTexture]")
    T.eq(ok(9, f, ERA), "returned [icon,Count,Stock,searchOverlay,ItemContextOverlay,IconBorder,IconOverlay,IconOverlay2,NormalTexture,PushedTexture,HighlightTexture]")
end)

test("level 9: a plain Button has no regions and no children, as measured (gap W11)", function()
    local f = function()
        local b = CreateFrame("Button", nil, UIParent)
        return select("#", b:GetRegions()), select("#", b:GetChildren())
    end
    T.eq(ok(9, f, FOREVER), "returned [0, 0]")
    T.eq(ok(9, f, ERA), "returned [0, 0]")
end)

test("level 9: CreateFrame with a census template that has no UI source fails as the game does (gap W12)", function()
    local f = function(name)
        return function()
            local made, err = pcall(CreateFrame, "Frame", nil, UIParent, name)
            return tostring(made), tostring(err):match("^[^\n]*CreateFrame%(%): [%w ]+") or "made"
        end
    end
    T.eq(ok(9, f("StoreButtonTemplate"), ERA), "returned [false, CreateFrame(): Cannot create a forbidden frame from a tainted context]")
    T.eq(ok(9, f("PrivateAuraTemplate"), FOREVER), "returned [false, CreateFrame(): Cannot create a forbidden frame from a tainted context]")
    T.eq(ok(9, f("StoreCardTemplate_NoSuchThing"), FOREVER), "returned [true, made]")
end)

test("level 9: an ItemButton made with an addon template keeps its icon region", function()
    local f = function()
        local b = CreateFrame("ItemButton", nil, UIParent, "BackdropTemplate")
        return type(b.icon)
    end
    T.eq(ok(9, f, FOREVER), "returned [table]")
end)

test("level 9: hash_ChatTypeInfoList maps a slash command's upper-case text to its key, hash_EmoteTokenList an emote", function()
    local f = function()
        return type(hash_ChatTypeInfoList), hash_ChatTypeInfoList["/S"], type(hash_EmoteTokenList), type(hash_SlashCmdList), next(hash_SlashCmdList) == nil
    end
    local d = ok(9, f, FOREVER)
    T.eq(d, "returned [table, SAY, table, table, true]")
    T.eq(ok(8, function() return type(hash_ChatTypeInfoList) end, FOREVER), "returned [nil]")
end)

test("level 9: a ScrollFrameTemplate frame has a ScrollBar, GetPanExtent (30) and SetPanExtent; level 8 has no SetPanExtent", function()
    local f = function()
        local s = CreateFrame("ScrollFrame", nil, UIParent, "ScrollFrameTemplate")
        local first = s:GetPanExtent()
        s:SetPanExtent(7)
        return type(s.ScrollBar), first, s:GetPanExtent()
    end
    T.eq(ok(9, f, FOREVER), "returned [table, 30, 7]")
    local _, s8 = at(8, f, FOREVER)
    T.ok(not s8.ok, "level 8 raises")
end)

test("level 9: every frame carries [0], its userdata handle", function()
    local f = function() return type(CreateFrame("Frame")[0]), type(UIParent:CreateTexture()[0]) end
    T.eq(ok(9, f, FOREVER), "returned [userdata, userdata]")
    T.eq(ok(8, f, FOREVER), "returned [nil, nil]")
end)

test("level 9: a census frame's key that ends in Button is a child button, not a method", function()
    local f = function() return type(WorldMapFrame.BorderFrame.CloseButton) end
    T.eq(ok(9, f, FOREVER), "returned [table]")
end)

-- fix/l9-idle2 (cont.): animation groups, nine-slice panels, quest info, world map fields, secure drivers, widget metatables
test("level 9: an animation group keeps whether it plays; level 8 answers a frame", function()
    local f = function()
        local g = UIParent:CreateAnimationGroup()
        local log = {}
        g:SetScript("OnPlay", function() log[#log + 1] = "play" end)
        g:SetScript("OnFinished", function(_, requested) log[#log + 1] = "fin" .. tostring(requested) end)
        local a = tostring(g:IsPlaying())
        g:Play()
        local b = tostring(g:IsPlaying())
        g:Stop()
        local c = tostring(g:IsPlaying())
        g:Play(); g:Pause()
        local d = tostring(g:IsPaused())
        g:Finish()
        return a .. "," .. b .. "," .. c .. "," .. d .. "," .. tostring(g:IsDone()) .. " " .. table.concat(log, ",")
    end
    T.eq(ok(9, f, FOREVER), "returned [false,true,false,true,true play,fintrue,play,finfalse]")
    T.eq(ok(8, function() local g = UIParent:CreateAnimationGroup(); g:Play(); return tostring(g:IsPlaying()) end, FOREVER), "returned [false]")
end)

test("level 9: the XML reader keeps an AnimationGroup and its animations as children only when asked", function()
    local X = dofile("tests/fake_xml.lua")
    local xml = [[<Ui><Button name="B" virtual="true"><Animations><AnimationGroup parentKey="flashAnim"><Alpha parentKey="a1"/><Alpha/></AnimationGroup></Animations></Button></Ui>]]
    local function kids(on)
        local d = X.items(X.parse(xml), nil, on)[1].def
        return d.children
    end
    T.eq(#kids(false), 0)
    T.eq(X.animations, nil, "no module flag: the argument decides")
    local c = kids(true)
    T.eq(#c, 1); T.eq(c[1].type, "AnimationGroup"); T.eq(c[1].parentKey, "flashAnim"); T.eq(#c[1].children, 2); T.eq(c[1].children[1].parentKey, "a1")
end)

test("level 9: Blizzard's ContainerFrameItemButtonTemplate has flashAnim and newitemglowAnim (era)", function()
    local f = function()
        local b = CreateFrame("Button", "CTL9Cont", UIParent, "ContainerFrameItemButtonTemplate")
        local before = tostring(b.flashAnim and b.flashAnim:IsPlaying())
        b.flashAnim:Play()
        return type(b.flashAnim), type(b.newitemglowAnim), before, tostring(b.flashAnim:IsPlaying())
    end
    T.eq(ok(9, f, ERA), "returned [table, table, false, true]")
    local d = ok(8, function() return type(CreateFrame("Button", "CTL9Cont", UIParent, "ContainerFrameItemButtonTemplate").flashAnim) end, ERA)
    T.ok(d ~= "returned [table]", d)
end)

test("level 9: a panel with a layout type makes its nine-slice pieces, so GetRegions is not nil", function()
    local f = function()
        local p = CreateFrame("Frame", nil, UIParent)
        p.layoutType = "TestLayout"
        local n = CreateFrame("Frame", nil, p, "NineSlicePanelTemplate")
        return tostring(select("#", n:GetRegions()) >= 9), type(n.TopLeftCorner), type(n.Center)
    end
    T.eq(ok(9, f, FOREVER), "returned [true, table, table]")
    local g = function() return tostring(CreateFrame("Frame", nil, UIParent, "NineSlicePanelTemplate"):GetRegions() == nil) end
    T.eq(ok(9, g, FOREVER), "returned [true]")
end)

test("level 9: a nine-slice layout CTProbe measured without a Center makes eight pieces (gap W10)", function()
    local f = function(layout)
        return function()
            local p = CreateFrame("Frame", nil, UIParent)
            p.layoutType = layout
            local n = CreateFrame("Frame", nil, p, "NineSlicePanelTemplate")
            return tostring(n:GetNumRegions()), type(n.TopLeftCorner), type(n.Center), tostring(n:GetNumChildren())
        end
    end
    T.eq(ok(9, f("Dialog"), ERA), "returned [8, table, nil, 0]")
    T.eq(ok(9, f("Dialog"), FOREVER), "returned [8, table, nil, 0]")
    T.eq(ok(9, f("TooltipDefaultLayout"), ERA), "returned [9, table, table, 0]")
    -- the same name differs by client: ButtonFrameTemplateNoPortrait has a Center on Forever only
    T.eq(ok(9, f("ButtonFrameTemplateNoPortrait"), ERA), "returned [8, table, nil, 0]")
    T.eq(ok(9, f("ButtonFrameTemplateNoPortrait"), FOREVER), "returned [9, table, table, 0]")
end)

test("level 9: an empty container slot has a quest info table with no quest", function()
    local f = function() local q = C_Container.GetContainerItemQuestInfo(0, 1); return tostring(q.isQuestItem), tostring(q.isActive), tostring(q.questID) end
    T.eq(ok(9, f, ERA), "returned [false, false, nil]")
end)

test("level 9: WorldMapFrame has questLogWidth 333 (forever), overlayFrames and measured canvas scale (gap W22)", function()
    local f = function() return tostring(WorldMapFrame.questLogWidth), type(WorldMapFrame.overlayFrames), string.format("%.3f", WorldMapFrame:GetCanvasScale()) end
    T.eq(ok(9, f, FOREVER), "returned [333, table, 0.696]")
    T.eq(ok(9, f, ERA), "returned [nil, nil, 0.579]") -- measured (gap W22): Era 1.15.9 has neither questLogWidth nor overlayFrames
    local d = ok(8, function() return type(WorldMapFrame.questLogWidth) end, FOREVER)
    T.ok(d ~= "returned [number]", d)
end)

test("#425 level 9: GetNumLanguages and GetLanguageByIndex answer measured defaults (gap M15)", function()
    local f = function() local n = GetNumLanguages(); local l1, id1 = GetLanguageByIndex(1); return n, l1, id1 end
    T.eq(ok(9, f, ERA), "returned [2, Common, 7]")
    T.eq(ok(9, f, FOREVER), "returned [2, Common, 7]")
end)

test("level 9: a secure snippet can call RegisterAttributeDriver on a frame handle", function()
    local f = function()
        local got
        local old = RegisterAttributeDriver
        RegisterAttributeDriver = function(frame, attr, values) got = { frame, attr, values } end
        local a = CreateFrame("Frame", "CTL9Drv", UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ RegisterAttributeDriver(self, "state-x", "[combat] a; b") ]])
        RegisterAttributeDriver = old
        return tostring(got and got[1] == a), got and got[2], got and got[3]
    end
    T.eq(ok(9, f, FOREVER), "returned [true, state-x, [combat] a; b]")
end)

test("level 9: the restricted environment answers the types CTProbe measured (gap W19)", function()
    local f = function()
        local a = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ self:SetAttribute("t", type(math) .. "," .. type(string) .. "," .. type(table) .. "," .. type(self) .. "," .. type(owner) .. "," .. type(control)
                .. "," .. type(print) .. "," .. type(GetBindingKey) .. "," .. type(GetActionInfo) .. "," .. type(newtable()) .. "," .. type(error) .. "," .. type(PickupSpell)) ]])
        return a:GetAttribute("t")
    end
    local want = "returned [userdata,userdata,userdata,userdata,userdata,userdata,function,function,function,table,nil,nil]"
    T.eq(ok(9, f, ERA), want)
    T.eq(ok(9, f, FOREVER), want)
end)

test("level 9: a new widget answers the per-type getter defaults CTProbe measured (gap W23)", function()
    local f = function()
        local host = CreateFrame("Frame", nil, UIParent)
        local s, e, c, m, h = CreateFrame("Slider", nil, UIParent), CreateFrame("EditBox", nil, UIParent), CreateFrame("Cooldown", nil, UIParent),
            CreateFrame("MessageFrame", nil, UIParent), CreateFrame("SimpleHTML", nil, UIParent)
        e:SetAutoFocus(false)
        local out = { s:GetOrientation(), e:GetJustifyH(), s:GetValueStep(), tostring(e:IsKeyboardEnabled()), tostring(host:IsKeyboardEnabled()),
            tostring(c:GetDrawSwipe()), c:GetCountdownAbbrevThreshold(), m:GetFadeDuration(), m:GetInsertMode(), tostring(h:GetHyperlinksEnabled()),
            tostring(host:GetHyperlinksEnabled()), tostring(host:CanChangeProtectedState()), tostring(host:IsObjectLoaded()), host:GetHighestFrameLevel(),
            tostring(CreateFrame("Button", nil, UIParent):IsMouseClickEnabled()), tostring(host:IsMouseMotionEnabled()), e:GetInputLanguage() }
        return unpack(out)
    end
    local want = "returned [VERTICAL, LEFT, 0.0010000000474975, true, false, true, 120, 3, BOTTOM, true, false, true, true, 1, true, false, ROMAN]"
    T.eq(ok(9, f, ERA), want)
    T.eq(ok(9, f, FOREVER), want)
end)

test("level 9: a widget type's metatable __index lists every method, so next() sees SetWidth", function()
    local f = function()
        local idx = getmetatable(CreateFrame("Frame")).__index
        return tostring(type(idx) == "table" and rawget(idx, "SetWidth") ~= nil and rawget(idx, "SetPoint") ~= nil)
    end
    T.eq(ok(9, f, FOREVER), "returned [true]")
    T.eq(ok(8, f, FOREVER), "returned [false]")
end)
-- === end of fix/l9-idle2 (cont.) ===
-- === end of fix/l9-idle2 ===
-- === feat/l9-undoc2: more undocumented globals and the GameTooltip widget methods ===
test("level 9: UnitStat answers the base stats of the profile's level, level 8 answers nothing (feat/l9-undoc2)", function()
    local function f()
        local lvl = UnitLevel("player")
        local s1, e1, p1, n1 = UnitStat("player", 1)
        local s3 = UnitStat("player", 3)
        return lvl, s1, e1, p1, n1, s3 > 0, UnitStat("target", 1), UnitStat("player", 9)
    end
    local d = ok(9, f)
    local lvl = tonumber(d:match("returned %[(%d+),"))
    T.eq(d, ("returned [%d, %d, %d, 0, 0, true, nil]"):format(lvl, math.floor(23 + 1.5 * (lvl - 1)), math.floor(23 + 1.5 * (lvl - 1))))
    T.eq(ok(8, function() return UnitStat("player", 1) end), "returned []")
    -- gap U2: Era's UnitDefense answers five for each level above the first, at least 1 (two readings, CTProbe v19: 1 at level 1, 45 at level 10)
    T.eq(ok(9, function() return UnitDefense("player") end), "returned [295, 0]")
    T.eq(ok(9, function() return type(UnitDefense) end, W.FOREVER), "returned [nil]") -- Forever has no UnitDefense
end)

test("level 9: an idle character has no new mail, no ready check, no title, no focus and no meta key (feat/l9-undoc2)", function()
    local function f()
        return HasNewMail(), IsMetaKeyDown(), GetCurrentKeyBoardFocus(), GetReadyCheckStatus("player"), UnitBuff("player", 1), UnitDebuff("player", 1),
            GetActiveTitle and GetActiveTitle(1), GetAvailableTitle and GetAvailableTitle(1), GetQuestLogSelection(), GetNumGuildBankTabs()
    end
    T.eq(ok(9, f), "returned [false, false, nil, nil, nil, nil, nil, nil, 0, 0]")
    T.eq(ok(8, function() return HasNewMail() end), "returned []")
end)

test("level 9: an undocumented action that returns nothing counts as answered (feat/l9-undoc2)", function()
    for _, name in ipairs({ "AbandonSkill", "AcceptTrade", "SetChatWindowAlpha" }) do
        local _, r = ok(9, function() return _G[name](1) end)
        local found
        for _, e in ipairs(r.emptyCalls or {}) do if e.name == name then found = e end end
        T.ok(found and found.defaulted, name .. " is a defaulted entry")
    end
end)

test("level 9: EnumerateFrames walks the frames in the order they were made and ends with nil (feat/l9-undoc2)", function()
    local function f()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        local f1, seenA, seenB, n = EnumerateFrames(), false, false, 0
        while f1 do
            n = n + 1
            if f1 == a then seenA = true elseif f1 == b then seenB = true end
            f1 = EnumerateFrames(f1)
        end
        return seenA, seenB, n >= 2, EnumerateFrames(b)
    end
    T.eq(ok(9, f), "returned [true, true, true, nil]")
    T.eq(ok(8, function() return EnumerateFrames() end), "returned []")
end)

test("level 9: undocumented list and string helpers answer tables and compares (feat/l9-undoc2)", function()
    withRealData()
    local function f()
        local parts = strsplittable(",", "a,b,c")
        local limited = strsplittable(",", "a,b,c", 2)
        local t = FillLocalizedClassList({})
        return #GetSpellPowerCost(133), #parts, parts[3], #limited, limited[2], strcmputf8i("ABC", "abc"), strcmputf8i("a", "b"), strcmputf8i("b", "a"),
            type(t), next(GetQuestsCompleted()), #GetCategoryList(), difftime(10, 4)
    end
    T.eq(ok(9, f), "returned [1, 3, c, 2, b,c, 0, -1, 1, table, nil, 0, 6]") -- GetSpellPowerCost(133): the recorded Era cost of Fireball
end)

local TIPSPELL = { mocks = { GetSpellInfo = { args = { 133 }, returns = { "Fireball" } } } }
test("level 9: GameTooltip:SetSpellByID fills the first line with the spell name and GetSpell answers name, id (feat/l9-undoc2)", function()
    local function f()
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        GameTooltip:SetSpellByID(133)
        local n, id = GameTooltip:GetSpell()
        local line, count, shown = GameTooltip:GetName() and _G[GameTooltip:GetName() .. "TextLeft1"]:GetText(), GameTooltip:NumLines(), GameTooltip:IsShown()
        GameTooltip:SetSpellByID(999999)
        return n, id, line, count, shown, GameTooltip:GetSpell(), GameTooltip:NumLines()
    end
    T.eq(ok(9, f, nil, TIPSPELL), "returned [Fireball, 133, Fireball, 1, true, nil, 0]")
end)

test("level 9: an empty slot, bag slot, action or aura shows nothing in the tooltip and GetUnit answers nil, nil (feat/l9-undoc2)", function()
    local function f()
        GameTooltip:SetText("old")
        local has = GameTooltip:SetInventoryItem("player", 16)
        local a = GameTooltip:NumLines()
        GameTooltip:SetText("old")
        GameTooltip:SetBagItem(0, 1)
        local b = GameTooltip:NumLines()
        GameTooltip:SetText("old")
        GameTooltip:SetAction(1)
        GameTooltip:SetText("old")
        GameTooltip:SetUnitAura("player", 1)
        GameTooltip:SetUnitBuffByAuraInstanceID("player", 1)
        GameTooltip:SetUnitDebuffByAuraInstanceID("player", 1)
        return has, a, b, GameTooltip:NumLines(), select("#", GameTooltip:GetUnit()), (GameTooltip:GetUnit())
    end
    T.eq(ok(9, f), "returned [nil, 0, 0, 0, 2, nil]") -- gap T2: an empty slot answers nil, nil, 0 on Era 1.15.9 (measured)
    T.eq(ok(9, f, W.FOREVER), "returned [false, 0, 0, 0, 2, nil]") -- and false on Forever 1.60.1
end)

test("level 9: a character's gear, bag item and aura show their tooltip lines, name first (gap T3)", function()
    local function f(ctx)
        ctx.character({
            equipment = { [7] = { id = 3000, name = "Journeyman's Pants", quality = 2, tooltip = { "Soulbound", { left = "Legs", right = "Cloth" }, "17 Armor" } } },
            bags = { [0] = { slots = { [2] = { id = 118, name = "Minor Healing Potion", tooltip = { { left = "Use: Restores 88 to 112 health.", color = { 0, 1, 0 } } } } } } },
            auras = { player = { { name = "Power Word: Fortitude", spellId = 1243, dispelName = "Magic", tooltip = { "Increases Stamina by 10." } } } },
        })
        local out = {}
        local function dump(label, tip)
            local parts = {}
            for i = 1, tip:NumLines() do
                local l, r = _G[tip:GetName() .. "TextLeft" .. i], _G[tip:GetName() .. "TextRight" .. i]
                local c = { l:GetTextColor() }
                parts[#parts + 1] = (l:GetText() or "") .. (r:IsShown() and ("/" .. r:GetText()) or "") .. "@" .. ("%.2f,%.2f,%.2f"):format(c[1], c[2], c[3])
            end
            out[#out + 1] = label .. "=" .. table.concat(parts, ";")
        end
        GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
        local has = GameTooltip:SetInventoryItem("player", 7)
        dump("gear", GameTooltip)
        GameTooltip:SetBagItem(0, 2)
        dump("bag", GameTooltip)
        local a = GameTooltip:SetUnitAura("player", 1)
        dump("aura", GameTooltip)
        GameTooltip:SetUnitBuff("player", 1)
        local buff = GameTooltip:NumLines()
        GameTooltip:SetUnitDebuff("player", 1)
        local debuff = GameTooltip:NumLines()
        GameTooltip:SetInventoryItem("player", 8)
        return tostring(has), tostring(a), buff, debuff, GameTooltip:NumLines(), table.concat(out, " | ")
    end
    local gear = "gear=Journeyman's Pants@0.12,1.00,0.00;Soulbound@1.00,1.00,1.00;Legs/Cloth@1.00,1.00,1.00;17 Armor@1.00,1.00,1.00"
    local bag = "bag=Minor Healing Potion@1.00,1.00,1.00;Use: Restores 88 to 112 health.@0.00,1.00,0.00"
    T.eq(ok(9, f, ERA), "returned [true, nil, 2, 0, 0, " .. gear .. " | " .. bag
        .. " | aura=Power Word: Fortitude@1.00,0.82,0.00;Increases Stamina by 10.@1.00,1.00,1.00]")
    T.eq(ok(9, f, FOREVER), "returned [true, true, 2, 0, 0, " .. gear .. " | " .. bag
        .. " | aura=Power Word: Fortitude/Magic@1.00,0.82,0.00;Increases Stamina by 10.@1.00,1.00,1.00]")
end)

test("level 9: GameTooltip keeps its padding and anchor type, appends to the title and fades out (feat/l9-undoc2)", function()
    local function f()
        local p0 = { GameTooltip:GetPadding() }
        GameTooltip:SetPadding(1, 2, 3, 4)
        local r, b, l, t = GameTooltip:GetPadding()
        local anchor0 = GameTooltip:GetAnchorType()
        GameTooltip:SetAnchorType("ANCHOR_CURSOR", 5, 6)
        local anchor1 = GameTooltip:GetAnchorType()
        GameTooltip:AppendText("x")
        local none = GameTooltip:NumLines()
        GameTooltip:SetText("Title")
        GameTooltip:AppendText(" (rank 2)")
        GameTooltip:AddLine("body")
        GameTooltip:AddTexture("icon")
        local title = _G[GameTooltip:GetName() .. "TextLeft1"]:GetText()
        GameTooltip:FadeOut()
        return #p0, r, b, l, t, anchor0, anchor1, none, title, GameTooltip:IsShown()
    end
    -- gap T1: Era's GetPadding answers two numbers and FadeOut leaves a shown tooltip shown (measured, CTProbe v19)
    T.eq(ok(9, f), "returned [2, 1, 2, nil, nil, ANCHOR_NONE, ANCHOR_CURSOR, 0, Title (rank 2), true]")
    T.eq(ok(9, f, W.FOREVER), "returned [4, 1, 2, 3, 4, ANCHOR_NONE, ANCHOR_CURSOR, 0, Title (rank 2), true]")
end)

test("level 9: SetOwner sets the anchor type of the tooltip (feat/l9-undoc2)", function()
    T.eq(ok(9, function() GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT"); return GameTooltip:GetAnchorType() end), "returned [ANCHOR_RIGHT]")
end)

test("level 8: the GameTooltip widget methods keep answering as stub widgets (feat/l9-undoc2)", function()
    T.eq(ok(8, function() return type(GameTooltip:GetSpell()), type(GameTooltip:SetInventoryItem("player", 1)) end), "returned [table, table]")
end)
-- === end of feat/l9-undoc2 ===
-- === census frames: fields and nested keys from Blizzard's source (fix/l9-399) === #399
test("fix/l9-399 level 9: SkillsFrame.SkillDetailFrame has the rowPools its OnLoad makes; level 8 has none", function()
    local function f()
        local d = SkillsFrame.SkillDetailFrame
        local n = 0
        for _ in d.rowPools:EnumerateActiveByTemplate("CharacterFrameSidePaneCategoryTemplate") do n = n + 1 end
        return type(d.rowPools), n, d.layoutIndex
    end
    local detail = ok(9, f, FOREVER)
    T.ok(detail:find("table, 0", 1, true), detail)
    T.eq(ok(8, function() return type(SkillsFrame.SkillDetailFrame.rowPools) end, FOREVER), "returned [function]")
end)

test("fix/l9-399 level 9: a parentKey chain of the XML is real frames and regions of their type", function()
    T.eq(ok(9, function()
        local d = SkillsFrame.SkillDetailFrame
        return d.Content:GetObjectType(), d.Title:GetObjectType(), d.Divider:GetObjectType(), d.Description.ScrollBox:GetObjectType()
    end, FOREVER), "returned [Frame, FontString, Texture, Frame]")
end)

test("fix/l9-399: a frame pool collection has CreatePool, HasPool and the by-template calls of Pools.lua", function()
    T.eq(ok(9, function()
        local c = CreateFramePoolCollection()
        c:CreatePool("Frame", UIParent, nil)
        local n = 0
        for _ in c:EnumerateActiveByTemplate("NoSuchTemplate") do n = n + 1 end
        c:ReleaseAllByTemplate("NoSuchTemplate")
        local f = c:Acquire(nil)
        return n, c:GetNumActive(), type(f)
    end), "returned [0, 1, table]")
end)

test("fix/l9-399 level 9: frame.CloseButton is a key, not a method, and GetChildren leaves out a guessed key", function()
    T.eq(ok(9, function()
        local f = SkillsFrame
        local before = f:GetNumChildren()
        local cb, sb = f.CloseButton, f.SearchBox
        return type(cb), type(sb), f:GetNumChildren() == before
    end, FOREVER), "returned [table, table, true]")
    T.eq(ok(8, function() return type(SkillsFrame.CloseButton) end, FOREVER), "returned [function]")
end)

test("fix/l9-399: SetParent moves a frame in GetChildren", function()
    T.eq(ok(9, function()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        local c = CreateFrame("Frame", nil, a)
        local x = a:GetNumChildren()
        c:SetParent(b)
        return x, a:GetNumChildren(), b:GetNumChildren(), select(1, b:GetChildren()) == c
    end), "returned [1, 0, 1, true]")
end)

test("fix/l9-399 level 9: GetParent of a census frame is its XML parent or the census frame it is named after", function()
    T.eq(ok(9, function() return rawequal(AddonListClearButton:GetParent(), AddonList), rawequal(AddFriendFrame:GetParent(), UIParent) end, FOREVER), "returned [true, true]")
    T.eq(ok(8, function() return ChatFrame2EditBox:GetParent() == nil end, FOREVER), "returned [true]")
end)

test("level 9 (#399, gap W13): GetParent of a census frame the probe read is the parent it had in game, not the name-prefix guess", function()
    local f = function()
        return rawequal(ActionButton1:GetParent(), MainActionBarButtonContainer1), -- the prefix rule would find no frame
            ActionBarActionEventsFrame:GetParent() == nil, -- a root in game
            rawequal(AddonListClearButton:GetParent(), AddonList) -- not in the measured map: the prefix rule still answers
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, true]")
    T.eq(ok(9, f, ERA), "returned [true, true, true]")
    T.eq(ok(8, function() return ActionButton1:GetParent() == nil end, FOREVER), "returned [true]")
end)

test("level 9 (#399, gap W13): frame-fields.json keeps format 1 and adds parents (a name, or \"\" for none) per client", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
    local data = jns.Json.Decode(fh:read("*a")); fh:close()
    T.eq(data.format, 1)
    T.eq(data.parents.era.ActionButton10, "MainActionBarButtonContainer10")
    T.eq(data.parents.forever.ActionBarActionEventsFrame, "")
    T.eq(data.parents.forever.ChatFrame2EditBox, "UIParent") -- measured, where the prefix rule said ChatFrame2
    local eraN, forN = 0, 0
    for _ in pairs(data.parents.era) do eraN = eraN + 1 end
    for _ in pairs(data.parents.forever) do forN = forN + 1 end
    T.ok(eraN > 14000, "full Era W13 parents imported: " .. eraN)
    T.ok(forN > 7000, "full Forever W13 parents imported: " .. forN)
end)

test("level 9 (#418, gaps C1 and C2): ConsoleGetAllCommands and GetMacroIcons return the full CTProbe v21 lists", function()
    T.eq(ok(9, function()
        local cmds = ConsoleGetAllCommands()
        local icons, items = GetMacroIcons({}), GetMacroItemIcons({})
        return #cmds >= 1644, #icons, icons[1], #items
    end, ERA), "returned [true, 1106, 132089, 4532]")
    T.eq(ok(9, function()
        local cmds = ConsoleGetAllCommands()
        local icons, items = GetMacroIcons({}), GetMacroItemIcons({})
        return #cmds >= 1876, #icons, icons[1], #items
    end, FOREVER), "returned [true, 2688, 236285, 25038]")
end)

test("fix/l9-399: frame-fields.json keeps format 1, a node is a type or { t, f, c }", function()
    local f = assert(io.open("tools/clients/frame-fields.json", "r"))
    local m = dofile("tests/harness.lua") and nil
    f:close()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
    local data = jns.Json.Decode(fh:read("*a")); fh:close()
    T.eq(data.format, 1)
    local node = data.clients.forever.SkillsFrame.c.SkillDetailFrame
    T.eq(type(node), "table")
    T.eq(node.f.rowPools[1], "CreateFramePoolCollection")
    T.eq(node.c.Content.f.spacing, 2)
    T.eq(data.clients.forever.SkillsFrame.c.ScrollBox ~= nil, true)
end)
-- === end of census frame fields ===
-- === Blizzard Lua ports, second batch (feat/l9-blizzlua) ===
-- CooldownFrame_*, SetDesaturation, SetRaidTargetIconTexture, difficulty colors, color and math helpers, drop-down toggling, the deprecated
-- action bar answers and the no-op hook targets. Level 8 keeps the stubs.
helpers("level 9: CooldownFrame_Set starts the cooldown and CooldownFrame_Clear clears it", function()
    local log = {}
    local f = { SetDrawEdge = function(_, e) log[#log + 1] = "edge" .. tostring(e) end, SetCooldown = function(_, s, d) log[#log + 1] = "cd" .. s .. "/" .. d end,
        Clear = function() log[#log + 1] = "clear" end }
    CooldownFrame_Set(f, 5, 10, 1, true)
    CooldownFrame_Set(f, 0, 10, 1)
    CooldownFrame_Clear(f)
    return table.concat(log, ",")
end, "returned [edgetrue,cd5/10,clear,clear]", "returned []")

helpers2("level 9: SetDesaturation and SetRaidTargetIconTexture set the texture", "SetDesaturation", function()
    local got = {}
    local t = { SetDesaturated = function(_, v) got.d = v end, SetTexCoord = function(_, ...) got.c = table.concat({ ... }, ",") end }
    SetDesaturation(t, true)
    SetRaidTargetIconTexture(t, 6)
    return got.d, got.c
end, "returned [true, 0.25,0.5,0.25,0.5]", "returned [nil, nil]")

helpers2("level 9: WrapTextInColorCode, CreateColorFromHexString, Wrap, MergeTable, GetClassAtlas", "WrapTextInColorCode", function()
    local c = CreateColorFromHexString("ff0000ff")
    local t = { a = 1 }
    MergeTable(t, { b = 2 })
    return WrapTextInColorCode("hi", "ffff0000"), c and c.r, c and c.b, c and c.a, Wrap(5, 4), Wrap(0, 4), t.b, GetClassAtlas("MAGE")
end, "returned [|cffff0000hi|r, 0, 1, 1, 1, 4, 2, classicon-MAGE]", "returned [nil, nil, nil, nil, nil, nil, nil]")

helpers2("level 9: SecondsToTimeAbbrev picks the unit and GetMoneyString joins the coins", "SecondsToTimeAbbrev", function()
    local a1, n1 = SecondsToTimeAbbrev(30)
    local a2, n2 = SecondsToTimeAbbrev(7200)
    local money = GetMoneyString(10203) or ""
    return n1, n2, money:find("1|T", 1, true) ~= nil and money:find("2|T", 1, true) ~= nil and money:find("3|T", 1, true) ~= nil, (GetMoneyString(0, false, false, true) or ""):find("0|T", 1, true) ~= nil
end, "returned [30, 2, true, true]", "returned [nil, nil, false, false]")

helpers2("level 9: the difficulty colors follow the level gap", "GetRelativeDifficultyColor", function()
    local imp = GetRelativeDifficultyColor(10, 15)
    local very = GetRelativeDifficultyColor(10, 13)
    local diff = GetRelativeDifficultyColor(10, 10)
    local triv = GetRelativeDifficultyColor(60, 1)
    local c1, c2 = GetQuestDifficultyColor(1), GetCreatureDifficultyColor(1)
    return imp == QuestDifficultyColors.impossible, very == QuestDifficultyColors.verydifficult, diff == QuestDifficultyColors.difficult,
        triv == QuestDifficultyColors.trivial, c1 ~= nil and c2 ~= nil
end, "returned [true, true, true, true, true]", "returned [false, false, false, false, false]")

helpers2("level 9: ToggleDropDownMenu opens a menu and fills its buttons, a second call closes it, CloseDropDownMenus closes it", "ToggleDropDownMenu", function()
    local menu = CreateFrame("Frame")
    menu.initialize = function(_, level) UIDropDownMenu_AddButton({ text = "One", value = 1 }, level) end
    ToggleDropDownMenu(1, nil, menu)
    local open, count = UIDROPDOWNMENU_OPEN_MENU == menu, menu.dropDownButtons and #menu.dropDownButtons[1]
    ToggleDropDownMenu(1, nil, menu)
    local closed = UIDROPDOWNMENU_OPEN_MENU == nil
    ToggleDropDownMenu(1, nil, menu)
    CloseDropDownMenus()
    return open, count, closed, UIDROPDOWNMENU_OPEN_MENU == nil
end, "returned [true, 1, true, true]", "returned [false, nil, true, true]")

helpers2("level 9: an idle character has no action, no weapon enchant and no encounter", "HasAction", function()
    local usable, nomana = IsUsableAction(1)
    return HasAction(1), usable, nomana, GetActionTexture(1), GetActionCount(1), IsActionInRange(1), GetBonusBarOffset(), IsEncounterInProgress()
end, "returned [false, false, false, nil, 0, nil, 0, false]", "returned [nil, nil, nil, nil, nil, nil, nil]")

helpers2("level 9: hook targets and SetItemRef answer without opening anything", "SetItemRef", function()
    ContainerFrameItemButton_OnClick({}, "LeftButton")
    SetItemRef("item:6948", "|Hitem:6948|h[Hearthstone]|h", "LeftButton")
    ToggleCharacter("PaperDollFrame")
    local ran
    RunNextFrame(function() ran = true end)
    return ran, ChatEdit_GetActiveWindow(), HandleModifiedItemClick("x"), type(MergeTable)
end, "returned [nil, nil, false, function]", "returned [nil, nil, nil, function]")

test("level 9: GetWeaponEnchantInfo answers false for each slot in forever", function()
    T.eq(ok(9, function() return select("#", GetWeaponEnchantInfo()), (GetWeaponEnchantInfo()) end, FOREVER), "returned [12, false]")
end)
-- === end of Blizzard Lua ports, second batch ===

-- === fix/l9-last: ScrollFrame scroll child, restricted tables, restricted-environment functions, UnitNameUnmodified ===
test("fix/l9-last level 9: a census ScrollFrame answers GetScrollChild with its XML ScrollChild frame, level 8 with nothing", function()
    local function f()
        local c = ItemTextScrollFrame:GetScrollChild()
        return c ~= nil and c:GetName(), c ~= nil and rawequal(c:GetParent(), ItemTextScrollFrame)
    end
    T.eq(ok(9, f, FOREVER), "returned [ItemTextPageScrollChild, true]")
    T.eq(ok(8, function() return ItemTextScrollFrame:GetScrollChild() == nil end, FOREVER), "returned [true]")
    T.eq(ok(9, function()
        local other = CreateFrame("Frame")
        ItemTextScrollFrame:SetScrollChild(other)
        return rawequal(ItemTextScrollFrame:GetScrollChild(), other)
    end, FOREVER), "returned [true]")
end)

test("fix/l9-last: frame-fields.json records the ScrollChild name (s), also for a ScrollFrame nested in another frame", function()
    local jns = {}
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", jns)
    local fh = assert(io.open("tools/clients/frame-fields.json", "r"))
    local data = jns.Json.Decode(fh:read("*a")); fh:close()
    T.eq(data.format, 1)
    T.eq(data.clients.forever.ItemTextScrollFrame.s, "ItemTextPageScrollChild")
    T.eq(data.clients.forever.ItemTextScrollFrame.t, "ScrollFrame")
    T.eq(data.clients.era.QuestLogDetailScrollFrame.s, "QuestLogDetailScrollChildFrame")
end)

test("fix/l9-last: a ScrollBar answers GetTrack and GetThumb from its Track and Thumb keys", function()
    T.eq(ok(9, function()
        local bar = CreateFrame("Frame")
        bar.Track = CreateFrame("Frame"); bar.Track.Thumb = CreateFrame("Frame")
        for k, v in pairs(ScrollBarMixin) do bar[k] = v end
        return rawequal(bar:GetTrack(), bar.Track), rawequal(bar:GetThumb(), bar.Track.Thumb)
    end, FOREVER), "returned [true, true]")
end)


test("fix/l9-last level 9: newtable() makes a restricted table, a userdata outside the environment and a table inside", function()
    T.eq(ok(9, function()
        local f, env = snippet("T = newtable(10, 20, 30); N = type(T); L = #T; S = strmatch('ab1', '%d')")
        return type(env.T), env.N, env.L, env.T[2], env.S, rtable.type(env.T)
    end, FOREVER), "returned [userdata, table, 3, 20, 1, table]")
end)

test("fix/l9-last level 9: restricted tables work with the restricted pairs, ipairs, next, unpack, wipe, insert and rtgsub", function()
    T.eq(ok(9, function()
        local f, env = snippet([[T = newtable("a", "b"); tinsert(T, "c"); local s = ""
            for i, v in ipairs(T) do s = s .. i .. v end
            for k in pairs(newtable(1)) do s = s .. "k" .. k end
            R = s .. select("#", unpack(T)) .. tostring(next(T) == 1)
            C = copytable(T); C[1] = "z"; W = wipe(newtable(1, 2))
            local map = newtable(); map.x = "1"; G = rtgsub("x-y", "%a", map)]])
        return env.R, env.T[1], env.C[1], rtable.next(env.W), env.G, type(env.C)
    end, FOREVER), "returned [1a2b3ck13true, a, z, nil, 1-y, userdata]")
end)

test("fix/l9-last level 9: a Ware-style handle writes into the restricted table it reads back (a table, not the function written)", function()
    T.eq(ok(9, function()
        local f, env = snippet("A = newtable(); A.inner = newtable(1)")
        local inner = env.A.inner
        return type(inner), inner[1]
    end, FOREVER), "returned [userdata, 1]")
end)

-- gap U7 (measured, CTProbe v19): Era 1.15.9 answers nil for the server, Forever 1.60.1 a non-empty realm string
test("fix/l9-last: UnitNameUnmodified answers nil for the server on Era and the realm on Forever at level 9, nil at level 8", function()
    T.eq(ok(9, function() local n, r = UnitNameUnmodified("player"); return n, r end), "returned [Tester, nil]")
    T.eq(ok(9, function() local n, r = UnitNameUnmodified("player"); return n, r end, FOREVER), "returned [Tester, Realm]")
    T.eq(ok(8, function() local n, r = UnitNameUnmodified("player"); return n, r end), "returned [Tester, nil]")
end)
-- === end of fix/l9-last ===
W.finish()
